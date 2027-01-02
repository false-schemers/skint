;;; Tests for SRFI 101 [cco]

(define-library (test forms) ; where the names replaced below have their usual meaning
  (import (scheme base) (scheme write) (only (skint) format exit flonum->string))
  (export test test-error test-group test-begin test-end current-test-comparator)
  (include "test.scm"))

(import
  (test forms)
  (except (scheme base)
    quote pair? cons car cdr caar cadr cddr cdar null? list? list make-list length append
    reverse list-tail list-ref map for-each equal?)
  (prefix (scheme base) r6:)
  (srfi 101) (prefix (srfi 101 random-access-lists) a:) (prefix (srfi 101 random-access-lists procedures) b:)
  (prefix (srfi 101 random-access-lists syntax) c:))
(test-begin "srfi-101")
(current-test-comparator equal?)

(define (->la x) ; to linear-access pairs, everywhere
  (cond ((pair? x) (r6:cons (->la (car x)) (->la (cdr x))))
        ((vector? x) (vector-map ->la x))
        (else x)))
(define-syntax test-la ; expected is a constant with linear-access pairs
  (syntax-rules () ((_ expected expr) (test (r6:quote expected) (->la expr)))))
(define (iota n) (let loop ((i n) (l '())) (if (= i 0) l (loop (- i 1) (cons (- i 1) l)))))
(define (la-iota n) (random-access-list->linear-access-list (iota n)))
(define sizes (r6:list 0 1 2 3 4 5 6 7 8 9 14 15 16 17 30 31 32 100))

(test-group "Examples of the text"
  (test-la (+ 1 2) '(+ 1 2))
  (test-la (quote a) ''a)
  (test-la #(a b c) '#(a b c))
  (test-la #(a (b . c) #((d))) '#(a (b . c) #((d))))
  (test '("abc" 145932 a ()) (list '"abc" '145932 'a '()))
  (test #t (equal? '(a (b) c) '(a (b) c)))
  (test #t (equal? (make-vector 5 'a) (make-vector 5 'a)))
  (test #t (equal? (bytevector 1 2 3) (bytevector 1 2 3)))
  (test-la (#t #t) (let* ((x (list 'a)) (y (list 'a)) (z (list x y))) (list (equal? z (list y x)) (equal? z (list x x)))))
  (test-la (#t #t #f #f) (map pair? (list '(a . b) '(a b c) '() '#(a b))))
  (test-la ((a) ((a) b c d) ("a" b c) (a . 3) ((a b) . c))
    (list (cons 'a '()) (cons '(a) '(b c d)) (cons "a" '(b c)) (cons 'a 3) (cons '(a b) 'c)))
  (test-la (a (a) 1 (b c d) 2) (list (car '(a b c)) (car '((a) b c d)) (car '(1 . 2)) (cdr '((a) b c d)) (cdr '(1 . 2))))
  (test-la (#t #t #f) (map list? (list '(a b c) '() '(a . b))))
  (test-la (0 0 0 0 0) (make-list 5 0))
  (test-la (3 3 0) (map length '((a b c) (a (b) (c)) ())))
  (test-la (#t #t #t #f) (list (length<=? 'not-a-list 0) (length<=? '(a . b) 0) (length<=? '(a . b) 1) (length<=? '(a . b) 2)))
  (test-la ((x y) (a b c d) (a (b) (c)) (a b c . d) a)
    (list (append '(x) '(y)) (append '(a) '(b c d)) (append '(a (b)) '((c))) (append '(a b) '(c . d)) (append '() 'a)))
  (test-la ((c b a) ((e (f)) 'd (b c) a)) (list (reverse '(a b c)) (reverse '(a (b c) 'd (e (f))))))
  (test-la ((a b c d) (c d) not-a-list) (list (list-tail '(a b c d) 0) (list-tail '(a b c d) 2) (list-tail 'not-a-list 0)))
  (test-la (c (a b x d)) (list (list-ref '(a b c d) 2) (list-set '(a b c d) 2 'x)))
  (test-la (9 (7 8 -9 10)) (call-with-values (lambda () (list-ref/update '(7 8 9 10) 2 -)) list))
  (test-la ((b e h) (5 7 9)) (list (map cadr '((a b) (d e) (g h))) (map + '(1 2 3) '(4 5 6))))
  (test #(0 1 4 9 16) (let ((v (make-vector 5))) (for-each (lambda (i) (vector-set! v i (* i i))) '(0 1 2 3 4)) v)))

(test-group "All sizes"
  (r6:for-each
    (lambda (n)
      (define l (iota n))
      (define la (la-iota n))
      (test (r6:list n #t (r6:reverse la)) (r6:list (length l) (list? l) (->la (reverse l))))
      (test #t (r6:equal? la (->la (linear-access-list->random-access-list la))))
      (test #t (equal? l (linear-access-list->random-access-list la)))
      (test #t (equal? (make-list n 'x) (map (lambda (i) 'x) l)))
      (test #t
        (let loop ((k 0) (tail la) (rest l))
          (and (r6:equal? tail (->la (list-tail l k)))
               (equal? rest (list-tail l k))
               (length<=? l k)
               (or (= k n)
                   (and (eqv? (list-ref l k) k)
                        (r6:equal? (->la (list-set l k 'x))
                                   (r6:append (la-iota k) (r6:cons 'x (r6:list-tail la (+ k 1)))))
                        (loop (+ k 1) (r6:cdr tail) (cdr rest)))))))
      (test #f (length<=? l (+ n 1)))
      (test-error (list-tail l (+ n 1))) (test-error (list-ref l n)) (test-error (list-set l n 0))
      (test-error (list-ref/update l n -))
      (test #t (r6:equal? (->la (append l l 'end)) (r6:append la (r6:append la 'end))))
      (test #t (r6:equal? (->la (map r6:list l l l)) (r6:map r6:list la la la)))
      (let ((seen (r6:quote ())))
        (for-each (lambda (x) (set! seen (r6:cons x seen))) l)
        (for-each (lambda (x y) (set! seen (r6:cons x seen))) l l)
        (test #t (r6:equal? (r6:reverse seen) (r6:append la la)))))
    sizes))

(test-group "Arguments"
  (test-error (cdr '(1) 2)) (test-error (cadr '(1))) (test-error (car (r6:list 1)))
  (test-error (length '(1 2 . 3))) (test-error (length 5)) (test-error (reverse '(1 . 2)))
  (test-error (append '(1 . 2) '(3))) (test-error (append 1 '(3))) (test-error (map - '(1 . 2)))
  (test-error (map + '(1 2) '(1))) (test-error (for-each + '(1) '(1 2))) (test-error (for-each + 5))
  (test-error (list-ref '(1 2) -1)) (test-error (list-tail '(1 2) 1.0)) (test-error (make-list -1 0))
  (test-la (() 5 (1 2)) (list (append) (append 5) (append '(1 2) '())))
  (test '(#f #f #t) (list (pair? (r6:list 1)) (list? (r6:list 1)) (list? '())))
  (test-la (2 1) (let ((p '(1 . 2))) (list (list-tail p 1) (list-ref p 0)))))

(test-group "Sharing and equivalence"
  (test 500000000 (length (make-list 500000000 'x))) ; takes no time
  (test 'y (let ((l (list-set (make-list 500000000 'x) 400000000 'y))) (list-ref l 400000000)))
  (test '(#t #f #f) (let ((p (list 1)) (f (lambda () '(x)))) (list (eq? (f) (f)) (eqv? p (list 1)) (equal? '(1 2) '(1 3)))))
  (test '(#f #f #f) (list (equal? '(1 2) '(1 2 . 3)) (equal? '(1) (r6:list 1)) (equal? '#((1) 2) '#((1) 2 3))))
  (let ((cycle (lambda () (let ((v (vector 1 #f 3))) (vector-set! v 1 (list 1 v 2)) v))))
    (test '(#t #f) (list (equal? (cycle) (cycle)) (equal? (cycle) (let ((v (cycle))) (vector-set! v 2 4) v)))))
  (test '(1 2 3) (let* ((l (list 1 2 3)) (m (list-set l 0 5)) (n (cons 0 l))) l)))

(test-group "Libraries"
  (test #t (and (a:pair? (c:quote (1))) (b:pair? (a:quote (1)))))
  (test #t (eq? a:cons cons)))

;;; Tests of the sample implementation
;;;
;;; Copyright (c) 2009 David Van Horn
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
;;; Changes: equal? is not imported from (scheme base), since there is one in this
;;; library; the check of (eq? null? r6:null?) is left as it is, and passes. [cco]

(define-syntax check-expect
  (syntax-rules () ((_ expr expected) (test #t (equal? expr expected)))))

(define-syntax check-error
  (syntax-rules () ((_ expr) (test-error expr))))

; quote  

(check-expect (quote 5) (r6:quote 5))
(check-expect (quote x) (r6:quote x))

(check-expect (let ((f (lambda () '(x))))
                (eq? (f) (f)))
              #t)

(check-expect '(1 2 3) (list 1 2 3))

; pair?
(check-expect (pair? (cons 'a 'b)) #t)
(check-expect (pair? (list 'a 'b 'c)) #t)
(check-expect (pair? '()) #f)
(check-expect (pair? '#(a b)) #f)

; cons
(check-expect (cons 'a '()) (list 'a))
(check-expect (cons (list 'a) (list 'b 'c 'd))
              (list (list 'a) 'b 'c 'd))
(check-expect (cons "a" (list 'b 'c))
              (list "a" 'b 'c))
(check-expect (cons 'a 3)
              (cons 'a 3))
(check-expect (cons (list 'a 'b) 'c)
              (cons (list 'a 'b) 'c))

; car
(check-expect (car (list 'a 'b 'c))
              'a)
(check-expect (car (list (list 'a) 'b 'c 'd))
              (list 'a))
(check-expect (car (cons 1 2)) 1)
(check-error (car '()))

; cdr
(check-expect (cdr (list (list 'a) 'b 'c 'd))
              (list 'b 'c 'd))
(check-expect (cdr (cons 1 2))
              2)
(check-error (cdr '()))

; null?
(check-expect (eq? null? r6:null?) #t)
(check-expect (null? '()) #t)
(check-expect (null? (cons 1 2)) #f)
(check-expect (null? 4) #f)

; list?
(check-expect (list? (list 'a 'b 'c)) #t)
(check-expect (list? '()) #t)
(check-expect (list? (cons 'a 'b)) #f)

; list
(check-expect (list 'a (+ 3 4) 'c)
              (list 'a 7 'c))
(check-expect (list) '())

; make-list
(check-expect (length (make-list 5)) 5)
(check-expect (make-list 5 0)
              (list 0 0 0 0 0))

; length
(check-expect (length (list 'a 'b 'c)) 3)
(check-expect (length (list 'a (list 'b) (list 'c))) 3)
(check-expect (length '()) 0)

; append
(check-expect (append (list 'x) (list 'y)) (list 'x 'y))
(check-expect (append (list 'a) (list 'b 'c 'd)) (list 'a 'b 'c 'd))
(check-expect (append (list 'a (list 'b)) (list (list 'c))) 
              (list 'a (list 'b) (list 'c)))
(check-expect (append (list 'a 'b) (cons 'c 'd)) 
              (cons 'a (cons 'b (cons 'c 'd))))
(check-expect (append '() 'a) 'a)

; reverse
(check-expect (reverse (list 'a 'b 'c))
              (list 'c 'b 'a))
(check-expect (reverse (list 'a (list 'b 'c) 'd (list 'e (list 'f))))
              (list (list 'e (list 'f)) 'd (list 'b 'c) 'a))

; list-tail
(check-expect (list-tail (list 'a 'b 'c 'd) 2)
              (list 'c 'd))

; list-ref
(check-expect (list-ref (list 'a 'b 'c 'd) 2) 'c)

; list-set
(check-expect (list-set (list 'a 'b 'c 'd) 2 'x)
              (list 'a 'b 'x 'd))

; list-ref/update
(let-values (((a b) 
              (list-ref/update (list 7 8 9 10) 2 -)))
  (check-expect a 9)
  (check-expect b (list 7 8 -9 10)))

; map
(check-expect (map cadr (list (list 'a 'b) (list 'd 'e) (list 'g 'h)))
              (list 'b 'e 'h))
(check-expect (map (lambda (n) (expt n n))
                   (list 1 2 3 4 5))
              (list 1 4 27 256 3125))
(check-expect (map + (list 1 2 3) (list 4 5 6))
              (list 5 7 9))

; for-each
(check-expect (let ((v (make-vector 5)))
                (for-each (lambda (i)
                            (vector-set! v i (* i i)))
                          (list 0 1 2 3 4))
                v)
              '#(0 1 4 9 16))

; random-access-list->linear-access-list
; linear-access-list->random-access-list
(check-expect (random-access-list->linear-access-list '()) '())
(check-expect (linear-access-list->random-access-list '()) '())

(check-expect (random-access-list->linear-access-list (list 1 2 3))
              (r6:list 1 2 3))

(check-expect (linear-access-list->random-access-list (r6:list 1 2 3))
              (list 1 2 3))

(test-end)
