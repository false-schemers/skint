;;; Tests for SRFI 279 [cco]

(import (except (scheme base) define-record-type) (scheme char) (scheme complex) (scheme eval) (scheme inexact)
        (rename (only (scheme base) define-record-type) (define-record-type define-base-record-type))
        (scheme write) (srfi 4) (srfi 14) (srfi 69) (srfi 99) (srfi 111) (only (srfi 126) alist->eq-hashtable)
        (srfi 229) (srfi 279))
(include "test.scm")

(test-begin "srfi-279")

;; values of the properties; none for one that is not there
(define (get obj . keys)
  (map (lambda (key) (call-with-values (lambda () (inspect-property obj key))
                       (lambda (value found?) (if found? value 'none))))
       keys))

(define (good? l) (or (null? l) (and (pair? (car l)) (pair? (cdar l)) (good? (cdr l)))))

(define-base-record-type point (make-point x y) point? (x point-x) (y point-y))
(define-record-type person #t #t name (age))
(define-record-type (boss person) #t #t (team))
(define the-error (guard (e (#t e)) (error "message" 1 'a)))
(define the-failure (guard (e (#t e)) (car 1)))

(define objects
  (list 1 -5 1.5 #t #f '() '(1 2) '(1 . 2) 'a #\a "abc" '#(1 2) '#u8(1 2) (eof-object) (if #f #f)
        (current-output-port) (open-input-string "a") (open-output-string) (open-output-bytevector)
        car map (lambda (x) x) (make-parameter 1) (environment '(scheme base)) the-error the-failure
        (make-point 1 2) person (make-person 1 2) (make-hash-table) (alist->eq-hashtable '((a . 1)))
        (box 1) '#s8(1 2) (call-with-current-continuation (lambda (k) k))))

(test #t (let loop ((l objects)) (or (null? l) (and (good? (inspect-properties (car l))) (loop (cdr l))))))
(test '(integer integer real boolean boolean null pair pair symbol char string vector bytevector eof-object)
  (map (lambda (obj) (car (get obj 'type)))
       (list 1 -5 1.5 #t #f '() '(1 2) '(1 . 2) 'a #\a "abc" '#(1 2) '#u8(1 2) (eof-object))))
(test '(port procedure procedure parameter environment error-object failure-object record record-type record hash-table hashtable box numeric-vector)
  (map (lambda (obj) (car (get obj 'type)))
       (list (current-output-port) car (lambda (x) x) (make-parameter 1) (environment '(scheme base)) the-error the-failure
             (make-point 1 2) person (make-person 1 2) (make-hash-table) (alist->eq-hashtable '((a . 1))) (box 1) '#s8(1 2))))

(test '((#f #f) (#f #t))
  (list (call-with-values (lambda () (inspect-property 1 'nothing)) list)
        (call-with-values (lambda () (inspect-property #\a 'char-numeric?)) list)))
(test '("\"a\"" "a") (get "a" 'write 'display))

;;; Numbers

(test '(65 1 7 #\A "1000001" "101" "41") (get 65 'numerator 'denominator 'integer-length 'integer->char 'display-2 'display-8 'display-16))
(test '(0 3 3 4) (map (lambda (n) (car (get n 'integer-length))) '(0 7 -8 8)))
(test '(none none) (append (get -1 'integer->char) (get #xD800 'integer->char)))
(cond-expand (full-unicode) (else (test '(none) (get 1000 'integer->char))))
(define (rebuild x)
  (apply (lambda (sign exponent mantissa base) (* sign mantissa (expt (inexact base) exponent)))
         (get x 'real-sign 'real-exponent 'real-mantissa 'real-base)))
(test '(#t #t #t #t #t #t)
  (map (lambda (x) (= x (rebuild x))) (list 1.5 -6.5 0.1 1e100 -1e-100 0.)))
(test '(-1 none) (get (- (/ 1. 0.)) 'real-sign 'real-mantissa))
(test '(none) (get (- (/ 1. 0.) (/ 1. 0.)) 'real-sign))
(cond-expand
  (full-numeric-tower
    (test '(rational 2 3) (get (/ 4 6) 'type 'numerator 'denominator))
    (test '(complex 1 -2) (get (make-rectangular 1 -2) 'type 'real-part 'imag-part))
    (test '(71) (get (expt 2 70) 'integer-length))
    (test (list (exact (* 1.5 (expt 2. 52)))) (get 1.5 'real-mantissa)))
  (else))

;;; Pairs

(test '(1 (2 3) 3 (3) none 3 1 2 3 none) (get '(1 2 3) 'car 'cdr 'last 'last-pair 'dotted-last 'length 0 1 2 3))
(test '(1 2 1 (1 . 2) 2 none 1 none) (get '(1 . 2) 'car 'cdr 'last 'last-pair 'dotted-last 'length 0 1))
(test '(1 "x" none) (get '((a . 1) ("b" . "x")) 'a "b" 'c))
(define c (list 1 2 3 4))
(set-cdr! (cdr (cddr c)) (cddr c)) ; 1 2 (3 4 ...)
(test '(1 2 none none none "(1 2 . #0=(3 4 . #0#))") (get c 0 1 2 'length 'last 'write))
(define d (list 1)) (set-cdr! d d)
(test '(1 none none) (get d 'car 0 'length))

;;; Other types of R7RS

(test '("a b") (get '|a b| 'symbol->string))
(test '(53 5 #f #t) (get #\5 'char->integer 'digit-value 'char-alphabetic? 'char-numeric?))
(test '(none #t #f #t #f) (get #\A 'digit-value 'char-alphabetic? 'char-whitespace? 'char-upper-case? 'char-lower-case?))
(test '(2 2 |12| #u8(49 50) 12 #\1 #\2 none) (get "12" 'string-length 'string-byte-length 'string->symbol 'string->utf8 'string->number 0 1 2))
(test '(none) (get "ab" 'string->number))
(test '(2 a (b) none) (get '#(a (b)) 'vector-length 0 1 2))
(test '(2 "ab" 97 98) (get '#u8(97 98) 'bytevector-length 'utf8->string 0 1))
(cond-expand (full-unicode (test '(none 255) (get '#u8(255 65) 'utf8->string 0))) (else))

(define ip (open-input-string "abc"))
(test '(#t #t #f #t #f none) (get ip 'port-open? 'input-port? 'output-port? 'textual-port? 'binary-port? 'get-output-string))
(close-port ip)
(test '(#f) (get ip 'port-open?))
(define op (open-output-string)) (write 'abc op)
(define bp (open-output-bytevector)) (write-u8 7 bp)
(test '("abc" none #u8(7) none) (append (get op 'get-output-string 'get-output-bytevector) (get bp 'get-output-bytevector 'get-output-string)))

;;; Procedures

(test '(car none) (get car 'procedure-name 'procedure-lambda))
(test '(2 1 lambda) (let ((l (get (lambda (x) x) 'procedure-arity-mask 'procedure-arglists 'procedure-lambda)))
                      (list (car l) (length (car (cadr l))) (car (car (cddr l))))))
(test '(-2 -1 1 10 -3)
  (map (lambda (p) (car (get p 'procedure-arity-mask)))
       (list (lambda (a . b) (cons a b)) (lambda a a) (lambda () 1)
             (case-lambda ((a) a) ((a b c) (list a b c)))
             (case-lambda (() 1) ((a b c . d) (list a b c d)) ((a b) b)) )))
(test '((7)) (let ((n 7)) (map (lambda (l) (map cdr l)) (get (lambda (x) (+ x n)) 'procedure-closure))))
(test '((a . b) none) (append (get (lambda/tag '(a . b) (x) x) 'procedure-tag) (get car 'procedure-tag)))

;;; Records, boxes, hash tables, numeric vectors

(test '(point 1 2 none) (get (make-point 1 2) 'rtd-name 0 1 2))
(test '(boss "a" 50 (x)) (get (make-boss "a" 50 '(x)) 'rtd-name 'name 'age 'team))
(test '(boss (team) #t) (let ((l (get boss 'rtd-name 'rtd-field-names 'rtd-parent))) (list (car l) (cadr l) (eq? person (car (cddr l))))))
(test '("message" (1 a)) (get the-error 'error-object-message 'error-object-irritants))
(test '(#t) (map string? (get the-failure 'error-object-message)))
(test '((1) (1 2) ()) (append (get (box 1) 'unbox) (get (box (values 1 2)) 'unbox) (get (box (values)) 'unbox)))
(define ht (make-hash-table equal?))
(hash-table-set! ht "a" 1) (hash-table-set! ht 'b 2)
(test '(2 #t equal? 1 2) (get ht 'hash-table-size 'hash-table-mutable? 'hash-table-equivalence-function "a" 'b))
(test '(1 eq? 1) (get (alist->eq-hashtable '((a . 1))) 'hash-table-size 'hash-table-equivalence-function 'a))
(test '(s8 2 -1 2) (get '#s8(-1 2) 'vector-tag 's8vector-length 0 1))
(test '(f64 1 2.5) (get (f64vector 2.5) 'vector-tag 'f64vector-length 0))

;; character sets, and files
(test '(char-set 3 none #\a #\b #\c none) (get (string->char-set "cab") 'type 'char-set-size 'char-set-name #\a #\b #\c #\d))
(test '(10 char-set:digit #\7) (if (char-set-contains? char-set:digit (integer->char 255)) '() (cons 10 (get char-set:digit 'char-set-name #\7))))
(test '(char-set:empty 0) (get char-set:empty 'char-set-name 'char-set-size))
(test '(#t #f #f) (map (lambda (s) (car (get s 'file-exists?))) '("test/srfi/279.scm" "test/srfi/no such file" "")))

;;; Description

(define (description obj) (let ((p (open-output-string))) (inspect-describe obj p) (get-output-string p)))
(test "vector: #(a \"b\")\n  vector-length: 2\n  0: a\n  1: \"b\"\n" (description '#(a "b")))
(test "boolean: #t\n" (description #t))
(test "boolean: #f\n" (let ((p (open-output-string))) (parameterize ((current-output-port p)) (inspect-describe #f)) (get-output-string p)))
(test #t (let ((s (description (make-vector 1000 'abcdefghij)))) (< 500 (string-length s) 2500)))
(test #t (string? (description c)))

(test-end)
