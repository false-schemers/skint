;; SRFI 275: normalization, resolution and conversion [cco]

(define-library (srfi 275 normalize)
  (import (scheme base) (scheme char) (srfi 275 internal))
  (export
    iri->uri uri->iri
    resolve-iri relativize-iri resolve-uri relativize-uri
    normalize-iri normalize-iri-case normalize-iri-escape normalize-iri-path
    normalize-uri normalize-uri-case normalize-uri-escape normalize-uri-path)

(begin

;;; Case: only ASCII letters, and not the digits of escapes, which are in upper
;;; case already

(define (lower str)
  (and str
       (let ((op (open-output-string)) (n (string-length str)))
         (let loop ((i 0))
           (cond ((= i n) (get-output-string op))
                 ((char=? (string-ref str i) #\%)
                  (write-string str op i (+ i 3))
                  (loop (+ i 3)))
                 (else
                   (let ((c (string-ref str i)))
                     (write-char (if (char<=? #\A c #\Z) (char-downcase c) c) op)
                     (loop (+ i 1)))))))))

(define (case-norm x)
  (with-authority (with-scheme x (lower (ident-scheme x)))
                  (ident-user x) (lower (ident-host x)) (ident-port x)))

;;; Escapes

;; the same URI or IRI, or one of the other KIND, with CHANGE applied to the
;; components; it takes a string and the spec of the component
(define (map-components change kind x)
  (define (change* str spec) (and str (change str (spec kind))))
  (make-ident kind (ident-scheme x)
              (change* (ident-user x) spec:user)
              (let ((host (ident-host x)))
                (if (and host (> (string-length host) 0) (char=? (string-ref host 0) #\[))
                    host ; an IP literal has no escapes
                    (change* host spec:host)))
              (ident-port x)
              (let ((path (ident-path x)))
                (make-path (path-absolute? path)
                           (map (lambda (s) (change* s spec:segment)) (path-list path))))
              (change* (ident-query x) spec:query)
              (change* (ident-fragment x) spec:fragment)))

;; Escapes of unreserved ASCII characters are decoded, and in an IRI, escapes
;; of the other characters which its component admits.  Characters in the clear
;; are all admitted where they are, so none of them is to be escaped.
(define (unescape str spec)
  (define n (string-length str))
  (define code? (cdr spec))
  (define (decoded? octets)
    (if (eqv? (bytevector-length octets) 1)
        (unreserved-octet? (bytevector-u8-ref octets 0))
        (and code? (code? (octets-code octets)))))
  (let ((op (open-output-string)))
    (let loop ((i 0))
      (cond ((= i n) (get-output-string op))
            ((char=? (string-ref str i) #\%)
             (let* ((e (canon-end "" str i n)) (octets (octets-at str i e)))
               (if (decoded? octets)
                   (write-string (utf8->string octets) op)
                   (write-octets octets op))
               (loop e)))
            (else (write-char (string-ref str i) op) (loop (+ i 1)))))))

(define (escape-norm x) (map-components unescape (ident-kind x) x))

;;; Paths

;; After the dots are gone, a path without an authority may start with two
;; slashes, as if it had one; a dot segment goes before it then
(define (fitting x path)
  (if (ident-path-fits? x path)
      path
      (let ((segments (path-list path)))
        (relative (cons "." (if (path-absolute? path) (cons "" segments) segments))))))

(define (path-norm x)
  (if (ident-scheme x)
      (with-path x (fitting x (remove-dots (ident-path x))))
      x))

(define (norm x) (path-norm (case-norm (escape-norm x))))

(define (normalizer who kind change)
  (lambda (x) (change (check-ident who kind x))))

(define normalize-iri (normalizer "normalize-iri" 'iri norm))
(define normalize-iri-case (normalizer "normalize-iri-case" 'iri case-norm))
(define normalize-iri-escape (normalizer "normalize-iri-escape" 'iri escape-norm))
(define normalize-iri-path (normalizer "normalize-iri-path" 'iri path-norm))
(define normalize-uri (normalizer "normalize-uri" 'uri norm))
(define normalize-uri-case (normalizer "normalize-uri-case" 'uri case-norm))
(define normalize-uri-escape (normalizer "normalize-uri-escape" 'uri escape-norm))
(define normalize-uri-path (normalizer "normalize-uri-path" 'uri path-norm))

;;; Conversion

(define (iri->uri iri)
  (map-components
    (lambda (str spec) (canon "iri->uri" str 0 (string-length str) spec #t))
    'uri (check-ident "iri->uri" 'iri iri)))

(define (uri->iri uri)
  (norm (map-components (lambda (str spec) str) 'iri (check-ident "uri->iri" 'uri uri))))

;;; Resolution: RFC 3986, 5.2.2

(define (authority? x) (or (ident-user x) (ident-host x) (ident-port x)))

(define (check-base who kind x)
  (check-ident who kind x)
  (if (ident-scheme x) x (fail who "argument is a relative reference" x)))

(define (resolve base x)
  (define path (ident-path x))
  (define (on-base path query)
    (with-query
      (with-path (with-authority (with-scheme x (ident-scheme base))
                                 (ident-user base) (ident-host base) (ident-port base))
                 path)
      query))
  (cond ((ident-scheme x) (path-norm x))
        ((authority? x) (path-norm (with-scheme x (ident-scheme base))))
        ((path-absolute? path) (path-norm (on-base path (ident-query x))))
        ((null? (path-list path))
         (on-base (ident-path base) (or (ident-query x) (ident-query base))))
        (else
          (path-norm (on-base (merged (ident-path base) path (authority? base))
                              (ident-query x))))))

(define (merged base path authority?) ; PATH is relative and not empty
  (let ((segments (path-list base)))
    (if (null? segments)
        (make-path (if authority? #t (path-absolute? base)) (path-list path))
        (make-path (path-absolute? base)
                   (append (reverse (cdr (reverse segments))) (path-list path))))))

(define (resolver who kind)
  (lambda (base x)
    (resolve (check-base who kind base) (check-ident who kind x))))

(define resolve-iri (resolver "resolve-iri" 'iri))
(define resolve-uri (resolver "resolve-uri" 'uri))

;;; Relativization

;; the segments that lead from one list of segments to the other
(define (route from to)
  (let loop ((from from) (to to))
    (cond ((and (pair? (cdr from)) (pair? (cdr to)) (string=? (car from) (car to)))
           (loop (cdr from) (cdr to)))
          ((and (null? (cdr from)) (null? (cdr to))) ; only the last ones are left
           (cond ((string=? (car from) (car to)) '())
                 ((string=? (car to) "") '("."))
                 (else to)))
          ((and (null? (cdr to)) (string=? (car to) ""))
           (map (lambda (s) "..") (cdr from)))
          (else (append (map (lambda (s) "..") (cdr from)) to)))))

(define (relativize who base x)
  (define (reference path query)
    (make-ident (ident-kind x) #f #f #f #f path query (ident-fragment x)))
  (define (fitting-relative segments) ; no scheme, and no slash at the start
    (let ((path (relative segments)))
      (if (path-fits? path #f #f) path (relative (cons "." segments)))))
  (define (steps path x)
    (let* ((path (remove-dots path)) (segments (path-list path)))
      (cond ((not (or (path-absolute? path) (null? segments)))
             (fail who "path is neither absolute nor empty" path x))
            ((null? segments) '(""))
            (else segments))))
  (define (same? get) (equal? (get base) (get x)))
  (define path (ident-path x))
  (define base-path (ident-path base))
  (define (empty? path) (and (null? (path-list path)) (not (path-absolute? path))))
  (define same-path?
    (and (eq? (path-absolute? path) (path-absolute? base-path))
         (equal? (path-list path) (path-list base-path))))
  ;; A reference with no path and no query gets the query of the base
  (define lost-query? (and (ident-query base) (not (ident-query x))))
  ;; An empty path cannot be reached from another one, or without the query of
  ;; the base, by a reference that has only a path
  (define unreachable? (and (empty? path) (or (not same-path?) lost-query?)))
  (cond ((not (same? ident-scheme)) x)
        ((and unreachable? (not (authority? x))) (steps base-path base) x) ; or an error
        ((or unreachable?
             (not (and (same? ident-user) (same? ident-host) (same? ident-port))))
         (with-scheme
           (if (path-fits? path #f (authority? x))
               x
               (with-path x (fitting-relative (path-list path))))
           #f))
        ((not same-path?)
         (let* ((from (steps base-path base)) (to (steps path x)))
           (reference
             (cond ((empty? base-path)
                    (let ((path (remove-dots path)))
                      (if (path-fits? path #f #f) ; no double slash at the start
                          path
                          (relative (cons "." (path-list path))))))
                   (else (fitting-relative (route from to))))
             (ident-query x))))
        ((not (or lost-query? (same? ident-query))) (reference (relative '()) (ident-query x)))
        ((null? (path-list path)) (reference path #f))
        ((path-absolute? path)
         (let ((last (car (reverse (path-list path)))))
           (reference (fitting-relative (list (if (string=? last "") "." last))) #f)))
        (else (fail who "path is neither absolute nor empty" path x))))

(define (relativizer who kind)
  (lambda (base x)
    (relativize who (check-base who kind base) (check-base who kind x))))

(define relativize-iri (relativizer "relativize-iri" 'iri))
(define relativize-uri (relativizer "relativize-uri" 'uri))

))
