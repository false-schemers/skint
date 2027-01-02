;;; SRFI 279: In(tro)spection Protocol
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; The SRFI recommends names for the properties and requires none of them; here are
;;; those that the system can tell. In particular, objects have no id, hash, location
;;; or size, as they move in memory. What a procedure consists of is found out by
;;; (skint disasm), so the names of variables in it are not those of the source.
;;; Fields of a record have names only if it is made by (srfi 99).

(define-library (srfi 279)
  (import (scheme base) (scheme case-lambda) (scheme char) (scheme complex) (scheme file) (scheme inexact)
          (scheme write)
          (only (skint) record-length record-ref
                failure-object? failure-object-message failure-object-irritants)
          (rename (only (skint) record? record-type-descriptor)
            (record? base:record?) (record-type-descriptor base:record-rtd))
          (only (skint disasm) da)
          (srfi 4) (srfi 14) (only (srfi 69) hash-table? hash-table-size hash-table->alist
                         hash-table-equivalence-function hash-table-hash-function)
          (srfi 99 records procedural) (srfi 99 records inspection)
          (only (srfi 111) box? unbox)
          (only (srfi 126) hashtable? hashtable-size hashtable-map->lset
                hashtable-mutable? hashtable-equivalence-function
                hashtable-hash-function)
          (only (srfi 144) flnormalized-fraction-exponent flcopysign)
          (only (srfi 229) procedure/tag? procedure-tag)
          (srfi 282 environment) (srfi 282 parameter))
  (cond-expand
    (full-numeric-tower
      (import (only (srfi 160 c64) c64vector? c64vector->list)
              (only (srfi 160 c128) c128vector? c128vector->list)))
    (else))
  (export inspect-properties inspect-property inspect-describe)

(begin

;;; Type of an object

(define (object-type obj)
  (cond ((number? obj)
         (cond ((not (real? obj)) 'complex)
               ((inexact? obj) 'real)
               ((integer? obj) 'integer)
               (else 'rational)))
        ((boolean? obj) 'boolean)
        ((pair? obj) 'pair)
        ((null? obj) 'null)
        ((symbol? obj) 'symbol)
        ((char? obj) 'char)
        ((string? obj) 'string)
        ((vector? obj) 'vector)
        ((bytevector? obj) 'bytevector)
        ((eof-object? obj) 'eof-object)
        ((port? obj) 'port)
        ((box? obj) 'box)
        ((failure-object? obj) 'failure-object) ; these three are procedures too
        ((environment? obj) 'environment)
        ((parameter? obj) 'parameter)
        ((procedure? obj) 'procedure)
        ((error-object? obj) 'error-object)
        ((hash-table? obj) 'hash-table)
        ((hashtable? obj) 'hashtable)
        ((char-set? obj) 'char-set)
        ((rtd? obj) 'record-type)
        ((numeric-vector-tag obj) 'numeric-vector)
        ((base:record? obj) 'record)
        (else #f)))

(define (type-properties obj type)
  (case type
    ((integer rational real complex) (number-properties obj type))
    ((pair) (pair-properties obj))
    ((symbol) (list (list 'symbol->string (symbol->string obj))))
    ((char) (char-properties obj))
    ((string) (string-properties obj))
    ((vector)
     (cons (list 'vector-length (vector-length obj)) (index (vector->list obj))))
    ((bytevector) (bytevector-properties obj))
    ((port) (port-properties obj))
    ((box) (list (list 'unbox (call-with-values (lambda () (unbox obj)) list))))
    ((failure-object)
     (list (list 'error-object-message (failure-object-message obj))
           (list 'error-object-irritants (failure-object-irritants obj))))
    ((procedure parameter) (procedure-properties obj))
    ((error-object)
     (list (list 'error-object-message (error-object-message obj))
           (list 'error-object-irritants (error-object-irritants obj))
           (list 'error-rtd (base:record-rtd obj))))
    ((hash-table)
     (append
       (table-properties (hash-table-size obj) #t
         (hash-table-equivalence-function obj) (hash-table-hash-function obj))
       (map entry->property (hash-table->alist obj))))
    ((hashtable)
     (append
       (table-properties (hashtable-size obj) (hashtable-mutable? obj)
         (hashtable-equivalence-function obj) (hashtable-hash-function obj))
       (hashtable-map->lset obj list)))
    ((char-set) (char-set-properties obj))
    ((record-type) (rtd-properties obj))
    ((numeric-vector) (numeric-vector-properties obj))
    ((record) (record-properties obj))
    (else '())))

;;; What several types have in common

;; the objects keyed by their indexes
(define (index l)
  (let loop ((i 0) (l l) (r '()))
    (if (null? l)
        (reverse r)
        (loop (+ i 1) (cdr l) (cons (list i (car l)) r)))))

(define (entry->property entry) (list (car entry) (cdr entry)))

;; list of the property, or the empty list if thunk returns #f or fails
(define (optional key thunk)
  (let ((value (guard (e (#t #f)) (thunk))))
    (if value (list (list key value)) '())))

(define (output-string write obj)
  (let ((port (open-output-string)))
    (write obj port)
    (get-output-string port)))

;;; Numbers

(define (number-properties x type)
  (append
    (if (eq? type 'complex)
        (list (list 'real-part (real-part x)) (list 'imag-part (imag-part x)))
        '())
    (if (memq type '(integer rational))
        (list (list 'numerator (numerator x)) (list 'denominator (denominator x)))
        '())
    (if (eq? type 'integer)
        (append
          (list (list 'integer-length (integer-length x)))
          (optional 'integer->char (lambda () (and (char-code? x) (integer->char x)))))
        '())
    (if (eq? type 'real) (flonum-properties x) '())
    (if (exact? x)
        (list (list 'display-2 (number->string x 2))
              (list 'display-8 (number->string x 8))
              (list 'display-16 (number->string x 16)))
        '())))

(define (integer-length x)
  (let ((x (if (< x 0) (- -1 x) x)))
    (if (zero? x) 0 (string-length (number->string x 2)))))

(cond-expand
  (full-unicode
    (define (char-code? x) (or (<= 0 x #xD7FF) (<= #xE000 x #x10FFFF))))
  (else
    (define (char-code? x) (<= 0 x #xFF))))

;; the number is sign * mantissa * 2^exponent; without the tower the mantissa is too
;; great for an exact integer
(define (flonum-properties x)
  (append
    (if (finite? x)
        (let-values (((fraction exponent) (flnormalized-fraction-exponent (abs x))))
          (list (list 'real-sign (cond ((zero? x) 0) ((< x 0) -1) (else 1)))
                (list 'real-exponent (if (zero? x) 0 (- exponent 53)))
                (list 'real-mantissa (whole (* fraction 9007199254740992.0)))))
        (if (nan? x) '() (list (list 'real-sign (if (< x 0) -1 1)))))
    '((real-exponent-length 11) (real-mantissa-length 52) (real-base 2)
      (real-precision 53))))

(cond-expand
  (full-numeric-tower (define (whole x) (exact x)))
  (else (define (whole x) x)))

;;; Pairs

;; the pair that the cycle begins with, or #f if the list ends
(define (cycle-start l)
  (let loop ((slow l) (fast l))
    (and (pair? fast) (pair? (cdr fast))
         (let ((slow (cdr slow)) (fast (cddr fast)))
           (if (eq? slow fast)
               (let loop ((a l) (b slow))
                 (if (eq? a b) a (loop (cdr a) (cdr b))))
               (loop slow fast))))))

(define (pair-properties p)
  (let ((start (cycle-start p)))
    (let loop ((l p) (last p) (r '()))
      (if (and (pair? l) (not (eq? l start)))
          (loop (cdr l) l (cons (car l) r))
          (let ((elements (reverse r)))
            (append
              (list (list 'car (car p)) (list 'cdr (cdr p)))
              (cond (start '())
                    (else (list (list 'last (car last)) (list 'last-pair last))))
              (cond (start '())
                    ((null? l)
                     (let ((length (length elements)))
                       (list (list 'length length) (list 'length+ length))))
                    (else (list (list 'dotted-last l))))
              (index elements)
              (if (and (null? l) (every-pair? elements))
                  (map entry->property elements)
                  '())))))))

(define (every-pair? l)
  (or (null? l) (and (pair? (car l)) (every-pair? (cdr l)))))

;;; Characters, strings, bytevectors

(define (char-properties c)
  (append
    (list (list 'char->integer (char->integer c)))
    (optional 'digit-value (lambda () (digit-value c)))
    (list (list 'char-alphabetic? (char-alphabetic? c))
          (list 'char-numeric? (char-numeric? c))
          (list 'char-whitespace? (char-whitespace? c))
          (list 'char-upper-case? (char-upper-case? c))
          (list 'char-lower-case? (char-lower-case? c)))))

(define (string-properties s)
  (let ((bytes (string->utf8 s)))
    (append
      (list (list 'string-length (string-length s))
            (list 'string-byte-length (bytevector-length bytes))
            (list 'string->symbol (string->symbol s))
            (list 'string->utf8 bytes))
      (optional 'string->number (lambda () (string->number s)))
      (list (list 'file-exists? (guard (e (#t #f)) (file-exists? s))))
      (index (string->list s)))))

(define (bytevector->list b)
  (let loop ((i (- (bytevector-length b) 1)) (l '()))
    (if (< i 0) l (loop (- i 1) (cons (bytevector-u8-ref b i) l)))))

(define (bytevector-properties b)
  (append
    (list (list 'bytevector-length (bytevector-length b)))
    (optional 'utf8->string ; if it is valid, the conversion loses nothing
      (lambda ()
        (let ((s (utf8->string b)))
          (and (equal? (string->utf8 s) b) s))))
    (index (bytevector->list b))))

;;; Ports

(define (port-properties p)
  (append
    (list (list 'port-open? (if (input-port? p) (input-port-open? p) (output-port-open? p)))
          (list 'input-port? (input-port? p))
          (list 'output-port? (output-port? p))
          (list 'textual-port? (textual-port? p))
          (list 'binary-port? (binary-port? p)))
    (if (output-port? p)
        (append
          (optional 'get-output-string
            (lambda () (and (textual-port? p)
                            (let ((s (get-output-string p))) (and (string? s) s)))))
          (optional 'get-output-bytevector
            (lambda () (and (binary-port? p)
                            (let ((b (get-output-bytevector p))) (and (bytevector? b) b))))))
        '())))

;;; Procedures

(define (procedure-properties p)
  (append
    (form-properties (guard (e (#t #f)) (da p)))
    (if (procedure/tag? p) (list (list 'procedure-tag (procedure-tag p))) '())))

;; of what da gives for a procedure: its name if it is built in; or a lambda or a
;; case-lambda, in a let with its closure if it has one
(define (form-properties form)
  (cond ((symbol? form) (list (list 'procedure-name form)))
        ((not (and (pair? form) (list? form))) '())
        ((memq (car form) '(lambda case-lambda))
         (let ((arglists (if (eq? (car form) 'lambda)
                             (list (cadr form))
                             (map car (cdr form)))))
           (append
             (optional 'procedure-arity-mask (lambda () (arity-mask arglists)))
             (list (list 'procedure-arglists arglists)
                   (list 'procedure-lambda form)))))
        ((and (eq? (car form) 'let) (= (length form) 3) (list? (cadr form)))
         (append
           (form-properties (car (cddr form)))
           (list (list 'procedure-closure (map binding->entry (cadr form))))))
        (else '())))

(define (binding->entry binding)
  (let ((value (cadr binding)))
    (cons (car binding)
          (if (and (pair? value) (eq? (car value) 'quote)) (cadr value) value))))

;; bit n is for n arguments, and the sign for all numbers that are greater; #f if
;; they do not fit in a fixnum
(define (arity-mask arglists)
  (define (pairs l) (if (pair? l) (+ 1 (pairs (cdr l))) 0))
  (let ((fixed (map pairs arglists)))
    (and (< (apply max 0 fixed) 28)
         (let loop ((n 28) (mask (if (let any-rest? ((l arglists))
                                       (and (pair? l) (or (not (list? (car l))) (any-rest? (cdr l)))))
                                     -1 0)))
           (if (< n 0)
               mask
               (loop (- n 1)
                     (+ (* 2 mask)
                        (if (let accepts? ((l arglists) (f fixed))
                              (and (pair? l)
                                   (or (= (car f) n)
                                       (and (< (car f) n) (not (list? (car l))))
                                       (accepts? (cdr l) (cdr f)))))
                            1 0))))))))

;;; Hash tables

(define known-procedures
  (list (cons eq? 'eq?) (cons eqv? 'eqv?) (cons equal? 'equal?) (cons = '=)
        (cons string=? 'string=?) (cons string-ci=? 'string-ci=?)
        (cons char=? 'char=?) (cons char-ci=? 'char-ci=?)))

(define (table-properties size mutable? equiv hash)
  (append
    (list (list 'hash-table-size size) (list 'hash-table-mutable? mutable?))
    (procedure-name-property 'hash-table-equivalence-function equiv)
    (procedure-name-property 'hash-table-hash-function hash)))

(define (procedure-name-property key proc)
  (optional key
    (lambda ()
      (cond ((assq proc known-procedures) => cdr)
            (else (let ((name (da proc))) (and (symbol? name) name)))))))

;;; Character sets

(define known-char-sets
  (list (cons char-set:lower-case 'char-set:lower-case)
        (cons char-set:upper-case 'char-set:upper-case)
        (cons char-set:title-case 'char-set:title-case)
        (cons char-set:letter 'char-set:letter) (cons char-set:digit 'char-set:digit)
        (cons char-set:letter+digit 'char-set:letter+digit)
        (cons char-set:graphic 'char-set:graphic)
        (cons char-set:printing 'char-set:printing)
        (cons char-set:whitespace 'char-set:whitespace)
        (cons char-set:iso-control 'char-set:iso-control)
        (cons char-set:punctuation 'char-set:punctuation)
        (cons char-set:symbol 'char-set:symbol)
        (cons char-set:hex-digit 'char-set:hex-digit)
        (cons char-set:blank 'char-set:blank) (cons char-set:ascii 'char-set:ascii)
        (cons char-set:empty 'char-set:empty) (cons char-set:full 'char-set:full)))

(define (char-set-properties cs)
  (let ((name (assq cs known-char-sets)))
    (append
      (list (list 'char-set-size (char-set-size cs)))
      (if name (list (list 'char-set-name (cdr name))) '())
      (map (lambda (c) (list c c)) (reverse (char-set->list cs))))))

;;; Records

(define (rtd-properties rtd)
  (let ((names (vector->list (rtd-field-names rtd))))
    (append
      (list (list 'rtd-name (rtd-name rtd))
            (list 'rtd-field-names names)
            (list 'rtd-fields-mutable? (map (lambda (name) (rtd-field-mutable? rtd name)) names)))
      (optional 'rtd-parent (lambda () (rtd-parent rtd))))))

(define (record-properties r)
  (if (record? r)
      (let* ((rtd (record-rtd r)) (names (vector->list (rtd-all-field-names rtd))))
        (cons* (list 'record-rtd rtd) (list 'rtd-name (rtd-name rtd))
          (let loop ((names names) (i 0))
            (if (null? names)
                '()
                (cons (list (car names) (record-ref r i)) (loop (cdr names) (+ i 1)))))))
      (let ((rtd (base:record-rtd r)))
        (cons (list 'record-rtd rtd)
          (append
            (optional 'rtd-name (lambda () (record-type-name rtd)))
            (let loop ((i (- (record-length r) 1)) (l '()))
              (if (< i 0) l (loop (- i 1) (cons (list i (record-ref r i)) l)))))))))

(define (cons* a b l) (cons a (cons b l)))

;; type of a record made by define-record-type is a symbol like rtd://point:1
(define (record-type-name rtd)
  (let* ((s (symbol->string rtd)) (end (string-length s)))
    (and (> end 6) (string=? (substring s 0 6) "rtd://")
         (let loop ((i (- end 1)))
           (cond ((= i 5) #f)
                 ((char=? (string-ref s i) #\:) (string->symbol (substring s 6 i)))
                 (else (loop (- i 1))))))))

;;; Numeric vectors

(define numeric-vector-types
  (append
    (list (list s8vector? 's8 s8vector->list) (list s16vector? 's16 s16vector->list)
          (list u16vector? 'u16 u16vector->list) (list f32vector? 'f32 f32vector->list)
          (list f64vector? 'f64 f64vector->list))
    (cond-expand
      (full-numeric-tower
        (list (list s32vector? 's32 s32vector->list) (list u32vector? 'u32 u32vector->list)
              (list s64vector? 's64 s64vector->list) (list u64vector? 'u64 u64vector->list)
              (list c64vector? 'c64 c64vector->list)
              (list c128vector? 'c128 c128vector->list)))
      (else '()))))

(define (numeric-vector-type obj)
  (let loop ((l numeric-vector-types))
    (and (pair? l) (if ((caar l) obj) (cdar l) (loop (cdr l))))))

(define (numeric-vector-tag obj)
  (let ((type (numeric-vector-type obj))) (and type (car type))))

(define (numeric-vector-properties v)
  (let* ((type (numeric-vector-type v)) (tag (car type)) (l ((cadr type) v)))
    (cons* (list 'vector-tag tag)
           (list (string->symbol (string-append (symbol->string tag) "vector-length"))
                 (length l))
           (index l))))

;;; The three procedures

(define (inspect-properties obj)
  (let ((type (object-type obj)))
    (append
      (if type (list (list 'type type)) '())
      (list (list 'write (output-string write obj))
            (list 'display (output-string display obj)))
      (type-properties obj type))))

(define (inspect-property obj key)
  (let ((property (assoc key (inspect-properties obj))))
    (if property
        (values (cadr property) #t)
        (values #f #f))))

(define line-width 72)
(define line-count 24)

(define (shorten s width)
  (if (> (string-length s) width)
      (string-append (substring s 0 (- width 3)) "...")
      s))

;; the type and the object on the first line, and then the properties, one on a line;
;; only the beginning of what is long
(define inspect-describe
  (case-lambda
    ((obj) (inspect-describe obj (current-output-port)))
    ((obj port)
     (let ((type (object-type obj)))
       (write-string (if type (symbol->string type) "object") port)
       (write-string ": " port)
       (write-string (shorten (output-string write obj) line-width) port)
       (newline port)
       (let loop ((l (type-properties obj type)) (n 0))
         (cond ((null? l))
               ((= n line-count)
                (write-string "  ... and " port)
                (write (length l) port)
                (write-string " more\n" port))
               (else
                 (let ((key (shorten (output-string write (caar l)) 40)))
                   (write-string "  " port)
                   (write-string key port)
                   (write-string ": " port)
                   (write-string
                     (shorten (output-string write (car (cdar l)))
                              (- line-width (string-length key)))
                     port)
                   (newline port)
                   (loop (cdr l) (+ n 1))))))))))

))
