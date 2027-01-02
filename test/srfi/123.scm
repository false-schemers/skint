;;; Tests for SRFI 123 [cco]

(import (except (scheme base) define-record-type set!) (srfi 123) (srfi 4) (srfi 111) (srfi 126)
        (prefix (srfi 69) s69:) (prefix (srfi 125) s125:) (prefix (only (scheme base) define-record-type) base:)
        (only (srfi 128) make-default-comparator))
(include "test.scm")

(test-begin "srfi-123")

(define-record-type <foo> (make-foo a b) foo?
  (a foo-a set-foo-a!)
  (b foo-b))
(define-record-type <bar> (make-bar c) bar? (c bar-c set-bar-c!))
(base:define-record-type <plain> (make-plain a) plain? (a plain-a))

(test-group "Objects"
  (test '(b 1) (list (ref #(a b c) 1) (ref* #(a (x y #u8(1 2 3)) c) 1 2 0)))
  (test #(a (x y #u8(4 2 3)) c)
    (let ((struct (vector 'a (list 'x 'y (bytevector 1 2 3)) 'c))) (set! (~ struct 1 2 0) 4) struct))
  (test '((b c . d) a c) (let ((p '(a b c . d))) (list (ref p 'cdr) (ref p 'car) (ref p 2))))
  (test '(1 x 3) (let ((p (list 1 2 3))) (set! (ref (cdr p) 'car) 'x) p))
  (test '(0 1) (let ((p (list 0))) (set! (~ p 'cdr) '(1)) p))
  (test "axc" (let ((s (string #\a #\b #\c))) (set! (~ s 1) #\x) s))
  (test '(-2 1.5 200) (list (ref (s16vector 1 -2) 1) (ref (f64vector 0.5 1.5) 1) (ref (u8vector 100 200) 1)))
  (test #t (let ((v (f32vector 0.5 1.5))) (set! (ref v 0) 2.5) (equal? v (f32vector 2.5 1.5))))
  (test 'b (ref* (list 0 (vector (box (cons 'a 'b)))) 1 0 '* 'cdr))
  (test 7 (let ((b (box 1))) (set! (~ b '*) 7) (unbox b)))
  (test '(0 1 5) (let ((r (make-foo 0 1))) (let* ((old (list (ref r 'a) (ref r 'b)))) (set! (~ r 'a) 5) (append old (list (foo-a r))))))
  (test '(3 4) (let ((r (make-foo (make-bar 3) 1))) (let ((old (~ r 'a 'c))) (set! (~ r 'a 'c) 4) (list old (bar-c (foo-a r)))))))

(test-group "Hash tables"
  (let ((t (make-eqv-hashtable)))
    (test 'not-found (ref t "foo" 'not-found))
    (test '(1 #f) (begin (set! (~ t 'x) 1) (set! (~ t 'y) #f) (list (ref t 'x) (ref t 'y 'default))))
    (test-error (ref t 'z)) (test-error (ref* (list 0 1 t 3) 2 'z 'x))
    (test 2 (let ((l (list t))) (set! (~ l 0 'z) 2) (hashtable-ref t 'z #f))))
  (for-each
    (lambda (t)
      (test-error (ref t 'z))
      (test '(default 5 5) (let ((old (ref t 'z 'default))) (set! (ref t 'z) 5) (list old (ref t 'z) (~ (vector t) 0 'z)))))
    (list (s69:make-hash-table) (s125:make-hash-table (make-default-comparator)))))

(test-group "Errors"
  (test-error (ref '(0 1 2) 3 'default)) (test-error (ref (make-foo 1 2) 'a 'default)) (test-error (ref #(1) 0 1))
  (test-error (ref #(0 1 2) 3)) (test-error (ref '(0 1 2) 'cadr)) (test-error (ref '(0 1) 2))
  (test-error (ref (make-foo 1 2) 'c)) (test-error (set! (ref (make-foo 1 2) 'b) 2)) (test-error (ref (box 1) 'a))
  (test-error (ref 'symbol 0)) (test-error (ref '() 0)) (test-error (ref car 0)) (test-error (ref (make-plain 1) 'a))
  (test-error (set! (ref 5 0) 1)) (test-error (ref #(1))) (test-error (ref*)))

(test-group "Setters"
  (test #t (and (eq? ~ ref*) (eq? $bracket-apply$ ref*)))
  (test '(0 (1 9)) (let ((l (list 0 (list 1 2)))) ((setter ref*) l 1 1 9) l))
  (test '(0 (1 8)) (let ((l (list 0 (list 1 2)))) (apply (setter ~) (append (list l) '(1 1) '(8))) l))
  (test #(3 1 2) (let ((v (vector 0 1 2))) ((setter ref) v 0 3) v))
  (test '(1 . 5) (let ((p (cons 1 2))) (set! (cdr p) 5) p)))

(test-group "New types"
  (base:define-record-type <cell> (make-cell x) cell? (x cell-x set-cell-x!))
  (base:define-record-type <sparse> (make-sparse l) sparse? (l sparse-l set-sparse-l!))
  (test-error (ref (make-cell 1) 'any))
  (register-getter-with-setter! cell?
    (getter-with-setter (lambda (c f) (list f (cell-x c))) (lambda (c f v) (set-cell-x! c (list f v)))) #f)
  (test '(any 1) (ref (make-cell 1) 'any))
  (test '(a (b 2)) (let ((v (vector (make-cell 1)))) (set! (~ v 0 'b) 2) (~ v 0 'a)))
  (test-error (ref (make-cell 1) 'any 'default))
  (register-getter-with-setter! sparse?
    (getter-with-setter
      (lambda (s f default) (cond ((assv f (sparse-l s)) => cdr) (else default)))
      (lambda (s f v) (set-sparse-l! s (cons (cons f v) (sparse-l s))))) #t)
  (let ((s (make-sparse '((1 . one)))))
    (test '(one none two) (let ((old (ref s 2 'none))) (set! (ref s 2) 'two) (list (ref s 1) old (ref s 2))))
    (test-error (~ s 3))))

;;; Tests of the sample implementation
;;;
;;; Copyright (c) 2015 Taylan Ulrich Bayırlı/Kammer
;;;
;;; Permission is hereby granted, free of charge, to any person obtaining a copy of this
;;; software and associated documentation files (the "Software"), to deal in the
;;; Software without restriction, including without limitation the rights to use, copy,
;;; modify, merge, publish, distribute, sublicense, and/or sell copies of the Software,
;;; and to permit persons to whom the Software is furnished to do so, subject to the
;;; following conditions:
;;;
;;; The above copyright notice and this permission notice shall be included in all
;;; copies or substantial portions of the Software.
;;;
;;; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,
;;; INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A
;;; PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
;;; HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF
;;; CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE
;;; OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
;;;
;;; Changes: the forms are those of our tests; the library has everything that is
;;; tested, so nothing is skipped. [cco]

(define-syntax test-assert*
  (syntax-rules () ((_ name expr) (test name #t (and expr #t)))))

(test-group "ref"
(test-assert* "bytevector" (= 1 (ref (bytevector 0 1 2) 1)))
(test-assert* "hashtable" (let ((table (make-eqv-hashtable)))
                           (hashtable-set! table 'foo 0)
                           (= 0 (ref table 'foo))))
(test-assert* "hashtable default" (let ((table (make-eqv-hashtable)))
                                   (= 1 (ref table 0 1))))
(test-assert* "pair" (= 1 (ref (cons 0 1) 'cdr)))
(test-assert* "list" (= 1 (ref (list 0 1 2) 1)))
(test-assert* "string" (char=? #\b (ref "abc" 1)))
(test-assert* "vector" (= 1 (ref (vector 0 1 2) 1)))
(test-assert* "record" (= 1 (ref (make-foo 0 1) 'b)))
(test-assert* "srfi-4" (= 1 (ref (s16vector 0 1 2) 1)))
(test-assert* "srfi-111" (= 1 (ref (box 1) '*))))

(test-assert* "ref*" (= 1 (ref* '(_ #(_ (0 . 1) _) _) 1 1 'cdr)))

(test-group "ref setter"
(test-assert* "bytevector" (let ((bv (bytevector 0 1 2)))
                            (set! (ref bv 1) 3)
                            (= 3 (ref bv 1))))
(test-assert* "hashtable" (let ((ht (make-eqv-hashtable)))
                           (set! (ref ht 'foo) 0)
                           (= 0 (ref ht 'foo))))
(test-assert* "pair" (let ((p (cons 0 1)))
                      (set! (ref p 'cdr) 2)
                      (= 2 (ref p 'cdr))))
(test-assert* "list" (let ((l (list 0 1 2)))
                      (set! (ref l 1) 3)
                      (= 3 (ref l 1))))
(test-assert* "string" (let ((s (string #\a #\b #\c)))
                        (set! (ref s 1) #\d)
                        (char=? #\d (ref s 1))))
(test-assert* "vector" (let ((v (vector 0 1 2)))
                        (set! (ref v 1) 3)
                        (= 3 (ref v 1))))
(test-assert* "record" (let ((r (make-foo 0 1)))
                        (set! (ref r 'a) 2)
                        (= 2 (ref r 'a))))
(test-assert* "bad record assignment"
  (not (guard (err (else #f)) (set! (ref (make-foo 0 1) 'b) 2) #t)))
(test-assert* "srfi-4" (let ((s16v (s16vector 0 1 2)))
                        (set! (ref s16v 1) 3)
                        (= 3 (ref s16v 1))))
(test-assert* "srfi-111" (let ((b (box 0)))
                          (set! (ref b '*) 1)
                          (= 1 (ref b '*)))))

(test-assert* "ref* setter"
  (let ((obj (list '_ (vector '_ (cons 0 1) '_) '_)))
    (set! (ref* obj 1 1 'cdr) 2)
    (= 2 (ref* obj 1 1 'cdr))))

(test-end)
