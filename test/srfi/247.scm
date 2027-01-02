;;; Tests for SRFI 247 [cco]

(import (scheme base) (scheme case-lambda) (srfi 247))
(include "test.scm")

(test-begin "srfi-247")

(define-syntax values->list
  (syntax-rules () ((_ e) (call-with-values (lambda () e) list))))

(test-group "The short examples of the SRFI"
  (let ()
    (define-syntactic-monad $ a b)
    ($ define (f c d) (list a b c d))
    (test '(1 2 3) (($ lambda (c) (list a b c)) 1 2 3))
    (test '(1 2 3 4) (f 1 2 3 4))
    (test '(1 2) (($ case-lambda (() (list a b))) 1 2))
    (test '(1 5) ($ let*-values (((c) (values 1 2 3)) (() (values a (+ b c)))) (list a b)))
    (test '(1 2 4) (let ((a 1)) ($ list ((b 2)) 4)))
    (test '(1 6) (let ((a 1) (b 6)) ($ list)))
    (test '(2 8 10) (let ((a 1))
      ($ let loop ((c 3) (b 2))
        (if (= a 2) (list a b c) (loop 2 (+ b 6) (+ c 7))))))))

(test-group "Forms"
  (define-syntactic-monad $ a b)
  (define a 'a) (define b 'b)
  ($ define (f . r) (define s (list a b r)) s)
  ($ define (g c . r) (list a b c r))
  (test '(1 2 ()) (f 1 2))
  (test '(1 2 (3)) (f 1 2 3))
  (test '(1 2 3 (4 5)) (g 1 2 3 4 5))
  (test '(1 2 (3 4)) (($ lambda r (list a b r)) 1 2 3 4))
  (let ((h ($ case-lambda (() (list a b)) ((c) (list a b c)) ((c . r) (list a b c r)))))
    (test '(1 2) (h 1 2))
    (test '(1 2 3) (h 1 2 3))
    (test '(1 2 3 (4)) (h 1 2 3 4)))
  (test '(1 2 (3 4)) ($ let*-values ((r (values 1 2 3 4))) (list a b r)))
  (test '(a b) ($ let*-values () (define l (list a b)) l))
  (test '(a b) ($ list ()))
  (test '(a b 1 2) ($ list () 1 2))
  (test '(x y 1) ($ list ((b 'y) (a 'x)) 1)) ; any order
  (test '((a b) b) ($ list ((a (list a b))))) ; of the old values
  ; so are the other arguments, by the text; in the sample implementation they see new values
  (test '(1 b a) ($ list ((a 1)) a))
  (test '(1 b a) ($ let loop ((a 1) (c a)) (list a b c)))
  (test '(a b) (($ lambda () ((if #t values values) ($ list))) a b))
  (test '(1 (2 3)) (values->list ($ (lambda (a b . r) (values a r)) ((a 1)) 2 3)))
  (test '(a b 3 4) ($ let loop ((d 3) (e 4)) (list a b d e)))
  (test '(a 2 1 3) ($ let loop ((c 1) (b 2) (d 3)) (list a b c d)))
  (test '(a b) ($ let loop () (list a b)))
  (test '(0 10) ($ let loop ((a 10) (b 0)) (if (= a 0) ($ list) ($ loop ((a (- a 1)) (b (+ b 1)))))))
  ; names are compared as variables, whatever is bound
  (let ((list vector) (let 1) (lambda 2))
    (test '#(a b 1 2) ($ list () let lambda))))

(test-group "Monads with one variable and with none"
  (let ()
    (define-syntactic-monad $ n)
    (define-syntactic-monad $0)
    (define n 5)
    (test '(5) ($ list))
    (test '(6 7) ($ list ((n 6)) 7))
    (test '() ($0 list))
    (test '(1) ($0 list () 1))
    (test '(1 2) ($0 let loop ((a 1) (b 2)) (list a b)))
    (test 3 (($0 lambda (x) x) 3))))

(test-group "Scope"
  (define a 'outer-a) (define b 'outer-b)
  (define-syntactic-monad $ a b)
  ; variables are those of the place where the keyword is used
  (let ((a 1))
    (test '(1 outer-b) ($ list))
    (let ((b 2)) (test '(1 2) ($ list)) (test '(1 3) ($ list ((b 3))))))
  (test '(1 outer-b) (let-syntax ((with (syntax-rules () ((_ e) (let ((a 1)) e))))) (let ((a 1)) (with ($ list)))))
  ; macros which use the keyword have variables of their own
  (let-syntax ((m (syntax-rules () ((_ x) (let ((a 1) (b 2)) ($ list ((a x)) a))))))
    (test '(outer-a 2 1) (m a)))
  ; a variable from elsewhere is another one, even if it has the same name
  (let-syntax ((m (syntax-rules () ((_ k) (k let loop ((a 1)) (list a))))))
    (test '(1) (m $)))
  (let-syntax ((m (syntax-rules () ((_ k l) (k let loop ((a 1)) (l a))))))
    (let-syntax ((l (syntax-rules () ((_ x) (list a b x))))) (test '(outer-a outer-b 1) (m $ l))))
  ; monads defined by macros
  (let-syntax ((def (syntax-rules () ((_ name x) (define-syntactic-monad name a x)))))
    (def $$ b)
    (test '(7 outer-b) (let ((a 7)) ($$ list))))
  ; of two monads, each has its own
  (let ()
    (define-syntactic-monad $1 b c)
    (define c 'c)
    (test '(outer-a (outer-b c)) ($ list ((b ($1 list)))))
    (test '(1 2 3) (($ lambda () (($1 lambda () (list a b c)) 2 3)) 1 0))))

(test-group "Calls are tail calls"
  (define-syntactic-monad $ n acc)
  ($ define (even) (if (= n 0) acc ($ odd ((n (- n 1))))))
  ($ define (odd) (if (= n 0) (- acc) ($ even ((n (- n 1)) (acc (+ acc 1))))))
  (test 50000 (even 100000 0)))

;;; Tests of the sample implementation
;;;
;; Copyright (C) Marc Nieper-Wißkirchen (2023).  All Rights Reserved.
;;
;; SPDX-License-Identifier: MIT

;; Permission is hereby granted, free of charge, to any person
;; obtaining a copy of this software and associated documentation
;; files (the "Software"), to deal in the Software without
;; restriction, including without limitation the rights to use, copy,
;; modify, merge, publish, distribute, sublicense, and/or sell copies
;; of the Software, and to permit persons to whom the Software is
;; furnished to do so, subject to the following conditions:

;; The above copyright notice and this permission notice shall be
;; included in all copies or substantial portions of the Software.

;; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
;; EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
;; MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
;; NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS
;; BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN
;; ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
;; CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
;; SOFTWARE.

;; the form of the sample implementation's tests
(define-syntax assert
  (syntax-rules (equal?)
    ((_ (equal? expected e)) (test expected e))
    ((_ e) (test-assert e))))

(assert (equal? '(3 2 4)
                (let ()
                  (define-syntactic-monad $ a b)
                  (letrec ([f ($ lambda (c)
                                ($ list ([a (+ a b)]) c))])
                    (f 1 2 4)))))

(assert (equal? '(3 2 4)
                (let ()
                  (define-syntactic-monad $ a b)
                  (letrec ([f ($ case-lambda
                                [(c)
                                 ($ list ([a (+ a b)]) c)])])
                    (f 1 2 4)))))

(assert (equal? '(3 2 4)
                (let ()
                  (define-syntactic-monad $ a b)
                  ($ define (f c)
                    ($ list ([a (+ a b)]) c))
                  (f 1 2 4))))

(assert (equal? '(3 2 4)
                (let ()
                  (define-syntactic-monad $ a b)
                  ($ let f ([a 1] [b 2] [c 4])
                    ($ list ([a (+ a b)]) c)))))

(define partition
  (lambda (pred ls)
    (define-syntactic-monad $ in out)
    (let f ([ls ls])
      (if (null? ls)
          ($ values ([in '()] [out '()]))
          ($ let*-values ([() (f (cdr ls))])
            (let ([x (car ls)])
              (if (pred x)
                  ($ values ([in (cons x in)]))
                  ($ values ([out (cons x out)])))))))))

(assert (equal? '((one four five) (2 3 6))
                (let-values ([(in out)
                              (partition symbol? '(one 2 3 four five 6))])
                  (list in out))))

(define factor
  (lambda (n)
    (define-syntactic-monad $ n i)
    ($ let f ([i 2])
      (cond
        [(>= i n) (list n)]
        [(integer? (/ n i))
         (cons i ($ f [(n (/ n i))]))]
        [else ($ f [(i (+ i 1))])]))))

(assert (equal? '(2 2 2 2 2 2 2 2 3 3 3 3 5 5 7)
                (factor 3628800)))

(define run1
  (lambda (prog a b c)
    (define a->b
      (lambda (prog a b c)
        (run1 prog (cdr a) (cons (car a) b) c)))
    (define a->c
      (lambda (prog a b c)
        (run1 prog (cdr a) b (cons (car a) c))))
    (define b->a
      (lambda (prog a b c)
        (run1 prog (cons (car b) a) (cdr b) c)))
    (define b->c
      (lambda (prog a b c)
        (run1 prog a (cdr b) (cons (car b) c))))
    (define c->a
      (lambda (prog a b c)
        (run1 prog (cons (car c) a) b (cdr c))))
    (define c->b
      (lambda (prog a b c)
        (run1 prog a (cons (car c) b) (cdr c))))
    (if (null? prog)
        (values a b c)
        (let ([ins (car prog)] [prog (cdr prog)])
          (case ins
            [(a->b) (a->b prog a b c)]
            [(a->c) (a->c prog a b c)]
            [(b->a) (b->a prog a b c)]
            [(b->c) (b->c prog a b c)]
            [(c->a) (c->a prog a b c)]
            [(c->b) (c->b prog a b c)])))))

(assert (equal? '(() () (1 2))
                (let-values ([(a b c)
                              (run1 '(a->b b->c a->c) '(2 1) '() '())])
                  (list a b c))))

(define-syntactic-monad $ prog a b c)
(define run2
  ($ lambda ()
    ($ define (a->b)
      ($ run2 ([a (cdr a)] [b (cons (car a) b)])))
    ($ define (a->c)
      ($ run2 ([a (cdr a)] [c (cons (car a) c)])))
    ($ define (b->a)
      ($ run2 ([a (cons (car b) a)] [b (cdr b)])))
    ($ define (b->c)
      ($ run2 ([b (cdr b)] [c (cons (car b) c)])))
    ($ define (c->a)
      ($ run2 ([a (cons (car c) a)] [c (cdr c)])))
    ($ define (c->b)
      ($ run2 ([b (cons (car c) b)] [c (cdr c)])))
    (if (null? prog)
        (values a b c)
        (let ([ins (car prog)] [prog (cdr prog)])
          (case ins
            [(a->b) ($ a->b)]
            [(a->c) ($ a->c)]
            [(b->a) ($ b->a)]
            [(b->c) ($ b->c)]
            [(c->a) ($ c->a)]
            [(c->b) ($ c->b)])))))

(assert (equal? '(() () (1 2))
                (let-values ([(a b c)
                              (run2 '(a->b b->c a->c) '(2 1) '() '())])
                  (list a b c))))

(test-end)
