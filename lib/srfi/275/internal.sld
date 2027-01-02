;; SRFI 275: the parts shared by the sublibraries of (srfi 275) [cco]

;; Written for Skint from the text of the SRFI.  A component is kept as a
;; canonical string: characters stand for themselves, and a percent sign always
;; starts an escape, %XX with upper-case digits.  Escapes outside of ASCII are
;; always parts of complete UTF-8 sequences.  So equal components are equal
;; strings, and a getter returns what is stored.
;;
;; In an 8-bit build, the characters from #x80 up are the bytes of UTF-8.  They
;; are accepted wherever an IRI admits characters outside of ASCII, so a literal
;; character that an IRI does not admit, such as U+202E, is not noticed there.
;; In an escape it is.

(define-library (srfi 275 internal)
  (import (scheme base) (scheme char) (only (skint) fxand))
  (export
    fail bad-at canon string-canon canon-end octets-at octets-code
    write-octets write-escaped unreserved-octet? ucs-code? iri-code? private-code?
    path? make-path path-absolute? path-list relative absolute path-from
    check-path segment-canon remove-dots
    ident? ident-kind ident-scheme ident-user ident-host ident-port ident-path
    ident-query ident-fragment make-ident with-scheme with-authority with-path
    with-query with-fragment check-ident same-ident? kind-specs
    spec:user spec:host spec:segment spec:query spec:fragment spec:path
    path-fits? ident-path-fits? update-segment host-canon
    string-parser port-parser path-string ident-string split-user scheme-canon
    n-ary)

(begin

(define (fail who message . irritants)
  (apply error (string-append who ": " message) irritants))

;;; Characters

;; ASCII characters by the sets of RFC 3986 they belong to
(define c:unreserved 1)
(define c:sub-delim 2)
(define c:colon 4)
(define c:at 8)
(define c:question 16)
(define c:other-delim 32) ; # [ ]
(define c:scheme 64)

(define classes
  (let ((table (make-bytevector 128 0)))
    (define (add! str class)
      (string-for-each
        (lambda (c)
          (let ((i (char->integer c)))
            (bytevector-u8-set! table i (+ class (bytevector-u8-ref table i)))))
        str))
    (define letters "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
    (add! letters (+ c:unreserved c:scheme))
    (add! "0123456789-." (+ c:unreserved c:scheme))
    (add! "_~" c:unreserved)
    (add! "+" c:scheme)
    (add! "!$&'()*+,;=" c:sub-delim)
    (add! ":" c:colon)
    (add! "@" c:at)
    (add! "?" c:question)
    (add! "#[]" c:other-delim)
    table))

(define (ascii-in? code mask)
  (not (eqv? 0 (fxand mask (bytevector-u8-ref classes code)))))

(define (unreserved-octet? b)
  (and (< b 128) (ascii-in? b c:unreserved)))

;; the ranges of RFC 3987: ucschar and iprivate
(define (ucs-code? n)
  (or (<= #xA0 n #xD7FF) (<= #xF900 n #xFDCF) (<= #xFDF0 n #xFFEF)
      (and (<= #x10000 n #xEFFFD)
           (<= (modulo n #x10000) #xFFFD)
           (not (<= #xE0000 n #xE0FFF)))))

(define (private-code? n)
  (or (<= #xE000 n #xF8FF) (<= #xF0000 n #xFFFFD) (<= #x100000 n #x10FFFD)))

;; section 4.1 excludes the bidirectional formatting characters
(define (iri-code? n)
  (and (ucs-code? n) (not (<= #x200E n #x200F)) (not (<= #x202A n #x202E))))

(define (iri-query-code? n) (or (iri-code? n) (private-code? n)))

;; A spec says what may stand literally in a component: a mask for ASCII, and
;; for the rest a predicate on code points, or #f.  A kind, uri or iri, has a
;; vector of specs.
(define pchar (+ c:unreserved c:sub-delim c:colon c:at))

(define (make-specs code? query-code?)
  (vector (cons (+ c:unreserved c:sub-delim c:colon) code?)
          (cons (+ c:unreserved c:sub-delim) code?)
          (cons pchar code?)
          (cons (+ pchar c:question) query-code?) ; the slash is added below
          (cons (+ pchar c:question) code?)))

(define uri-specs (make-specs #f #f))
(define iri-specs (make-specs iri-code? iri-query-code?))
(define (kind-specs kind) (if (eq? kind 'uri) uri-specs iri-specs))

(define (spec:user kind) (vector-ref (kind-specs kind) 0))
(define (spec:host kind) (vector-ref (kind-specs kind) 1))
(define (spec:segment kind) (vector-ref (kind-specs kind) 2))
(define (spec:query kind) (vector-ref (kind-specs kind) 3))
(define (spec:fragment kind) (vector-ref (kind-specs kind) 4))

;; a segment of a path which is in no URI or IRI yet: char-set:path less the slash
(define spec:path
  (cons (+ pchar c:question c:other-delim) ucs-code?))

(define (literal? c spec)
  (let ((n (char->integer c)))
    (cond ((< n 128)
           (or (ascii-in? n (car spec))
               ;; only a query and a fragment admit the question mark and not #
               (and (eqv? n 47)
                    (eqv? (fxand (car spec) (+ c:question c:other-delim)) c:question))))
          ((cdr spec) =>
           (lambda (code?)
             (cond-expand (full-unicode (code? n)) (else #t))))
          (else #f))))

;;; Escapes

(define (bad-at who s i)
  (if (< i (string-length s))
      (fail who "character is not allowed here" (string-ref s i) i)
      (fail who "text ends too early" (eof-object) i)))

(define (hex-value c)
  (cond ((char<=? #\0 c #\9) (- (char->integer c) 48))
        ((char<=? #\A c #\F) (- (char->integer c) 55))
        ((char<=? #\a c #\f) (- (char->integer c) 87))
        (else #f)))

;; the octet of the escape at I, in the part of S which ends at J
(define (octet-at who s i j)
  (define (digit k)
    (or (and (< k j) (hex-value (string-ref s k)))
        (bad-at who s k)))
  (let* ((hi (digit (+ i 1))) (lo (digit (+ i 2))))
    (+ (* 16 hi) lo)))

;; The end of the UTF-8 sequence of escapes that starts at I.  Overlong forms,
;; surrogates, and codes over #x10FFFF are errors, and so are stray octets.
(define (canon-end who s i j)
  (define (bad octet k) (fail who "escaped octet is not valid UTF-8" octet k))
  (let ((b (octet-at who s i j)))
    (define (more n lo hi)
      (let loop ((n n) (k (+ i 3)) (lo lo) (hi hi))
        (cond ((eqv? n 0) k)
              ((and (< k j) (char=? (string-ref s k) #\%))
               (let ((o (octet-at who s k j)))
                 (if (<= lo o hi)
                     (loop (- n 1) (+ k 3) #x80 #xBF)
                     (bad o k))))
              (else (bad b i)))))
    (cond ((< b #x80) (+ i 3))
          ((< b #xC2) (bad b i))
          ((< b #xE0) (more 1 #x80 #xBF))
          ((eqv? b #xE0) (more 2 #xA0 #xBF))
          ((eqv? b #xED) (more 2 #x80 #x9F))
          ((< b #xF0) (more 2 #x80 #xBF))
          ((eqv? b #xF0) (more 3 #x90 #xBF))
          ((< b #xF4) (more 3 #x80 #xBF))
          ((eqv? b #xF4) (more 3 #x80 #x8F))
          (else (bad b i)))))

;; the octets of the escapes from I to E, which are known to be good
(define (octets-at s i e)
  (let* ((n (quotient (- e i) 3)) (bv (make-bytevector n)))
    (do ((k 0 (+ k 1)))
        ((= k n) bv)
      (bytevector-u8-set! bv k (octet-at "" s (+ i (* 3 k)) e)))))

(define (octets-code bv)
  (let ((n (bytevector-length bv)) (b (bytevector-u8-ref bv 0)))
    (let loop ((k 1)
               (code (case n ((1) b) ((2) (- b #xC0)) ((3) (- b #xE0)) (else (- b #xF0)))))
      (if (= k n)
          code
          (loop (+ k 1) (+ (* 64 code) (- (bytevector-u8-ref bv k) #x80)))))))

(define (write-octets bv op)
  (define digits "0123456789ABCDEF")
  (do ((k 0 (+ k 1)))
      ((= k (bytevector-length bv)))
    (let ((b (bytevector-u8-ref bv k)))
      (write-char #\% op)
      (write-char (string-ref digits (quotient b 16)) op)
      (write-char (string-ref digits (remainder b 16)) op))))

(define (write-escaped c op) (write-octets (string->utf8 (string c)) op))

;; The canonical string for the part of S from I to J.  A character which SPEC
;; does not admit is escaped if ESCAPE? is true, otherwise it is an error.
(define (canon who s i j spec escape?)
  (let scan ((k i))
    (cond ((= k j) (if (and (eqv? i 0) (= j (string-length s))) s (substring s i j)))
          ((literal? (string-ref s k) spec) (scan (+ k 1)))
          (else
            (let ((op (open-output-string)))
              (write-string s op i k)
              (let loop ((k k))
                (if (= k j)
                    (get-output-string op)
                    (let ((c (string-ref s k)))
                      (cond ((char=? c #\%)
                             (let ((e (canon-end who s k j)))
                               (write-octets (octets-at s k e) op)
                               (loop e)))
                            (else
                              (cond ((literal? c spec) (write-char c op))
                                    (escape? (write-escaped c op))
                                    (else (bad-at who s k)))
                              (loop (+ k 1))))))))))))

;; for the setters: #f, or a string to escape where needed
(define (string-canon who obj spec)
  (cond ((not obj) #f)
        ((string? obj) (canon who (string-copy obj) 0 (string-length obj) spec #t))
        (else (fail who "argument is not a string or #f" obj))))

;;; Paths

;; The path "/" has no segments and the path "/a/" has two, the last one empty.
;; The first segment of a relative path is never empty.
(define-record-type path
  (make-path absolute? list)
  path?
  (absolute? path-absolute?)
  (list path-list))

(define (relative segments) (make-path #f segments))
(define (absolute segments) (make-path #t segments))

(define (check-path who obj)
  (if (path? obj) obj (fail who "argument is not a path" obj)))

(define (segment-canon who str)
  (canon who (string-copy str) 0 (string-length str) spec:path #t))

(define (path-from who s i j spec escape?)
  (define (segments i)
    (let loop ((i i) (k i) (acc '()))
      (cond ((= k j) (reverse (cons (canon who s i k spec escape?) acc)))
            ((char=? (string-ref s k) #\/)
             (loop (+ k 1) (+ k 1) (cons (canon who s i k spec escape?) acc)))
            (else (loop i (+ k 1) acc)))))
  (cond ((= i j) (relative '()))
        ((not (char=? (string-ref s i) #\/)) (relative (segments i)))
        ((= (+ i 1) j) (absolute '()))
        (else (absolute (segments (+ i 1))))))

(define (remove-dots path)
  (let loop ((in (path-list path)) (slash? #f) (acc '()))
    (cond ((pair? in)
           (cond ((string=? (car in) ".") (loop (cdr in) #t acc))
                 ((string=? (car in) "..")
                  (loop (cdr in) #t (if (pair? acc) (cdr acc) acc)))
                 (else (loop (cdr in) #f (cons (car in) acc)))))
          (slash? (loop '() #f (cons "" acc)))
          (else
            (let ((out (reverse acc)) (abs? (path-absolute? path)))
              (cond ((or (null? out) (equal? out '(""))) (make-path abs? '()))
                    ((or abs? (not (string=? (car out) ""))) (make-path abs? out))
                    ((equal? (cdr out) '("")) (absolute '()))
                    (else (absolute (cdr out)))))))))

(define (colon? str)
  (let loop ((i 0))
    (and (< i (string-length str))
         (or (char=? (string-ref str i) #\:) (loop (+ i 1))))))

;; whether PATH may stand next to an authority, or to none; see "Error
;; behaviour of setters" in the SRFI
(define (path-fits? path scheme? authority?)
  (let ((segments (path-list path)))
    (cond ((null? segments) #t)
          (authority? (path-absolute? path))
          ((string=? (car segments) "") #f)
          ((path-absolute? path) #t)
          (scheme? #t)
          (else (not (colon? (car segments)))))))

;;; URIs and IRIs

;; KIND is uri or iri; PORT is an integer, the rest are canonical strings;
;; what is not there is #f
(define-record-type uri-or-iri
  (make-ident kind scheme user host port path query fragment)
  ident?
  (kind ident-kind)
  (scheme ident-scheme)
  (user ident-user)
  (host ident-host)
  (port ident-port)
  (path ident-path)
  (query ident-query)
  (fragment ident-fragment))

(define (with-scheme x scheme)
  (make-ident (ident-kind x) scheme (ident-user x) (ident-host x) (ident-port x)
              (ident-path x) (ident-query x) (ident-fragment x)))

(define (with-authority x user host port)
  (make-ident (ident-kind x) (ident-scheme x) user host port
              (ident-path x) (ident-query x) (ident-fragment x)))

(define (with-path x path)
  (make-ident (ident-kind x) (ident-scheme x) (ident-user x) (ident-host x)
              (ident-port x) path (ident-query x) (ident-fragment x)))

(define (with-query x query)
  (make-ident (ident-kind x) (ident-scheme x) (ident-user x) (ident-host x)
              (ident-port x) (ident-path x) query (ident-fragment x)))

(define (with-fragment x fragment)
  (make-ident (ident-kind x) (ident-scheme x) (ident-user x) (ident-host x)
              (ident-port x) (ident-path x) (ident-query x) fragment))

(define (check-ident who kind x)
  (cond ((and (ident? x) (eq? (ident-kind x) kind)) x)
        ((eq? kind 'uri) (fail who "argument is not a URI" x))
        (else (fail who "argument is not an IRI" x))))

(define (same-ident? x y)
  (define (same? get) (equal? (get x) (get y)))
  (and (same? ident-scheme) (same? ident-user) (same? ident-host) (same? ident-port)
       (same? ident-query) (same? ident-fragment)
       (let ((p (ident-path x)) (q (ident-path y)))
         (and (eq? (path-absolute? p) (path-absolute? q))
              (equal? (path-list p) (path-list q))))))

(define (ident-path-fits? x path)
  (path-fits? path (ident-scheme x)
              (or (ident-user x) (ident-host x) (ident-port x))))

(define (n-ary check same?)
  (lambda (x y . rest)
    (check x)
    (check y)
    (for-each check rest)
    (let loop ((x x) (rest (cons y rest)))
      (or (null? rest)
          (and (same? x (car rest)) (loop (car rest) (cdr rest)))))))

(define (update-segment who path k str canon-segment)
  (let ((segments (path-list path)))
    (unless (and (exact-integer? k) (<= 0 k) (< k (length segments)))
      (fail who "index is out of range" k path))
    (unless (string? str) (fail who "argument is not a string" str))
    (let ((segment (canon-segment str)))
      (if (and (eqv? k 0) (string=? segment "") (not (path-absolute? path)))
          (fail who "first segment of a relative path cannot be empty" str k path))
      (make-path (path-absolute? path)
                 (let loop ((l segments) (k k))
                   (if (eqv? k 0)
                       (cons segment (cdr l))
                       (cons (car l) (loop (cdr l) (- k 1)))))))))

(define (split-user user)
  (if user
      (let loop ((i 0))
        (cond ((= i (string-length user)) (values user #f))
              ((char=? (string-ref user i) #\:)
               (values (substring user 0 i) (substring user (+ i 1) (string-length user))))
              (else (loop (+ i 1)))))
      (values #f #f)))

;;; The parser

(define (find-char s i j . chars)
  (let loop ((i i))
    (if (or (= i j) (memv (string-ref s i) chars)) i (loop (+ i 1)))))

;; the first place in the part up to J that cannot be in a scheme, or J
(define (scheme-end s j)
  (let loop ((i 0))
    (if (= i j)
        j
        (let* ((c (string-ref s i)) (n (char->integer c)))
          (if (and (< n 128)
                   (ascii-in? n c:scheme)
                   (or (> i 0) (char-alphabetic? c)))
              (loop (+ i 1))
              i)))))

(define (scheme-canon who str x)
  (unless (string? str) (fail who "argument is not a string" str))
  (let ((n (string-length str)))
    (if (eqv? n 0) (fail who "scheme is empty" str x))
    (let ((i (scheme-end str n)))
      (if (< i n) (fail who "character is not allowed in a scheme" (string-ref str i) i x))
      (string-copy str))))

;; IP-literal: S has a left bracket at I; the answer is the place after the
;; right one
(define (ip-literal-end who s i j)
  (define end (find-char s i j #\]))
  (define (at? k c) (and (< k end) (char=? (string-ref s k) c)))
  (define (hex? k) (and (< k end) (hex-value (string-ref s k))))
  (define (digit? k) (and (< k end) (char<=? #\0 (string-ref s k) #\9)))
  (define (run ok? k limit) ; the end of the run of at most LIMIT characters
    (if (and (ok? k) (not (eqv? limit 0))) (run ok? (+ k 1) (and limit (- limit 1))) k))
  (define (v4 k)
    (let loop ((k k) (n 1))
      (let ((e (run digit? k 3)))
        (cond ((or (= e k)
                   (and (> e (+ k 1)) (at? k #\0))
                   (> (string->number (substring s k e)) 255))
               (bad-at who s k))
              ((eqv? n 4) (if (= e end) 'ok (bad-at who s e)))
              ((at? e #\.) (loop (+ e 1) (+ n 1)))
              (else (bad-at who s e))))))
  (define (v6 k n short?) ; at a group, N groups before it, SHORT? after a ::
    (let ((e (run hex? k 4)))
      (cond ((= e k) (bad-at who s k))
            ((at? e #\.) (v4 k) (v6-end (+ n 2) short?))
            ((= e end) (v6-end (+ n 1) short?))
            ((not (at? e #\:)) (bad-at who s e))
            ((not (at? (+ e 1) #\:)) (v6 (+ e 1) (+ n 1) short?))
            (short? (bad-at who s (+ e 1)))
            ((= (+ e 2) end) (v6-end (+ n 1) #t))
            (else (v6 (+ e 2) (+ n 1) #t)))))
  (define (v6-end n short?)
    (if (if short? (< n 8) (= n 8)) 'ok (bad-at who s end)))
  (define (future k)
    (let ((e (run hex? k #f)))
      (if (or (= e k) (not (at? e #\.))) (bad-at who s e))
      (if (= (+ e 1) end) (bad-at who s end))
      (do ((k (+ e 1) (+ k 1)))
          ((= k end))
        (unless (literal? (string-ref s k) (spec:user 'uri)) (bad-at who s k)))))
  (cond ((= end j) ; no right bracket: the last good place is not known, so the end
         (bad-at who s j))
        ((or (at? (+ i 1) #\v) (at? (+ i 1) #\V)) (future (+ i 2)))
        ((and (at? (+ i 1) #\:) (at? (+ i 2) #\:))
         (if (= (+ i 3) end) 'ok (v6 (+ i 3) 0 #t)))
        (else (v6 (+ i 1) 0 #f)))
  (+ end 1))

(define (host-canon who kind obj)
  (if (and (string? obj) (> (string-length obj) 0) (char=? (string-ref obj 0) #\[))
      (let* ((n (string-length obj)) (e (ip-literal-end who obj 0 n)))
        (if (< e n) (bad-at who obj e) (string-copy obj)))
      (string-canon who obj (spec:host kind))))

(define (port-from who s i j)
  (do ((k i (+ k 1)))
      ((= k j))
    (unless (char<=? #\0 (string-ref s k) #\9) (bad-at who s k)))
  (and (< i j)
       (let ((n (string->number (substring s i j))))
         (if (exact-integer? n) n (fail who "port number is too large" (substring s i j) i)))))

;; NEED is #f, scheme, or absolute: a scheme and no fragment
(define (parse who kind s need)
  (define n (string-length s))
  (define (colon-at? i) (and (< i n) (char=? (string-ref s i) #\:)))
  (define first (find-char s 0 n #\: #\/ #\? #\#))
  (define good (scheme-end s first))
  (define scheme?
    (cond ((and (> first 0) (= good first) (colon-at? first)) #t)
          (need (bad-at who s (if (eqv? first 0) 0 good)))
          ((colon-at? first) ; not a scheme, and a first segment has no colon
           (canon who s 0 first (spec:segment kind) #f)
           (bad-at who s first))
          (else #f)))
  (define (authority i j receive)
    (let* ((at (find-char s i j #\@))
           (user (and (< at j) (canon who s i at (spec:user kind) #f)))
           (i (if user (+ at 1) i))
           (literal? (and (< i j) (char=? (string-ref s i) #\[)))
           (e (if literal? (ip-literal-end who s i j) (find-char s i j #\:)))
           (host (if literal? (substring s i e) (canon who s i e (spec:host kind) #f)))
           (port (cond ((= e j) #f)
                       ((colon-at? e) (port-from who s (+ e 1) j))
                       (else (bad-at who s e)))))
      ;; an empty host is there only if nothing else is
      (receive user (if (and (string=? host "") (or user port)) #f host) port)))
  (define (rest i user host port)
    (let* ((p (find-char s i n #\? #\#))
           (path (path-from who s i p (spec:segment kind) #f))
           (query? (and (< p n) (char=? (string-ref s p) #\?)))
           (q (if query? (find-char s p n #\#) p))
           (query (and query? (canon who s (+ p 1) q (spec:query kind) #f))))
      (if (and (< q n) (eq? need 'absolute)) (bad-at who s q))
      (make-ident kind (and scheme? (substring s 0 first)) user host port path query
        (and (< q n) (canon who s (+ q 1) n (spec:fragment kind) #f)))))
  (let ((i (if scheme? (+ first 1) 0)))
    (if (and (< (+ i 1) n)
             (char=? (string-ref s i) #\/)
             (char=? (string-ref s (+ i 1)) #\/))
        (let ((e (find-char s (+ i 2) n #\/ #\? #\#)))
          (authority (+ i 2) e
            (lambda (user host port) (rest e user host port))))
        (rest i #f #f #f))))

(define (string-parser who kind need)
  (lambda (str)
    (if (string? str)
        (parse who kind (string-copy str) need)
        (fail who "argument is not a string" str))))

;; A place in an error is counted from where the reading started.  Reading stops
;; at a character which cannot be in a URI or an IRI at all.
(define (port-parser who kind need)
  (define any
    (cons (+ pchar c:question c:other-delim) (cdr (spec:query kind))))
  (define (possible? c)
    (or (char=? c #\/) (char=? c #\%) (literal? c any)))
  (lambda (port . stop)
    (unless (and (input-port? port) (textual-port? port))
      (fail who "argument is not a textual input port" port))
    (let ((stop (if (pair? stop) (car stop) (eof-object))) (op (open-output-string)))
      (define (stop? c) (or (eqv? c stop) (and (eof-object? c) (eof-object? stop))))
      (let loop ((c (peek-char port)))
        (cond ((stop? c) (parse who kind (get-output-string op) need))
              ((eof-object? c)
               (let ((s (get-output-string op)))
                 (parse who kind s need)
                 (bad-at who s (string-length s))))
              ((possible? c)
               (write-char (read-char port) op)
               (loop (peek-char port)))
              (else ; an error, here or before
                (write-char c op)
                (parse who kind (get-output-string op) need)))))))

(define (path-string path)
  (let ((op (open-output-string)) (segments (path-list path)))
    (if (path-absolute? path) (write-char #\/ op))
    (when (pair? segments)
      (write-string (car segments) op)
      (for-each (lambda (s) (write-char #\/ op) (write-string s op)) (cdr segments)))
    (get-output-string op)))

(define (ident-string x)
  (define (part before get after)
    (if (get x) (string-append before (get x) after) ""))
  (string-append
    (part "" ident-scheme ":")
    (if (or (ident-user x) (ident-host x) (ident-port x)) "//" "")
    (part "" ident-user "@")
    (part "" ident-host "")
    (if (ident-port x) (string-append ":" (number->string (ident-port x))) "")
    (path-string (ident-path x))
    (part "?" ident-query "")
    (part "#" ident-fragment "")))

))
