;;; Tests for SRFI 201 [cco]

(import (except (scheme base) define lambda let let* or) (scheme eval) (srfi 201)
        (only (srfi 1) filter) (only (srfi 257) ~list* ~number? ~etc))
(include "test.scm")

(test-begin "srfi-201")

(define-syntax values->list
  (syntax-rules () ((_ e) (call-with-values (lambda () e) list))))
(define env
  (environment '(except (scheme base) define lambda let let* or) '(srfi 201)))
(define-syntax test-invalid ; an error while the form is expanded
  (syntax-rules ()
    ((_ form ...)
     (begin (test 'invalid (guard (e (#t 'invalid)) (eval '(lambda () form) env) 'valid)) ...))))

(test-group "lambda"
  (test '((1 2) (1 (2 3)) (1 2)) (list ((lambda (a b) (list a b)) 1 2) ((lambda (a . b) (list a b)) 1 2 3) ((lambda l l) 1 2)))
  (test '(2 3 ok) (list ((lambda (_ b _) b) 1 2 3) ((lambda (a . _) a) 3 4) ((lambda _ 'ok) 1 2)))
  (test '(1 2 3) ((lambda (`(,a . ,b) c) (list a b c)) '(1 . 2) 3))
  (test '(1 2 (3 4)) ((lambda (a `(,b) . c) (list a b c)) 1 '(2) 3 4))
  (test 6 ((lambda (1 (~list* _ (~number? x) _)) (define y 5) (+ x y)) 1 '(0 1)))
  (test '(1 1) ((lambda (`(,a) a) (list a a)) '(1) 1))
  (test-error ((lambda (`(,a) a) (list a a)) '(1) 2))
  (test-error ((lambda (`(,a)) a) 1))
  (test-error ((lambda (`(,a)) a) '(1) 2))
  (test '(#t #f #f #t #f) (list ((lambda (1 x)) 1 2) ((lambda (1 x)) 2 2) ((lambda (1 x)) 1) ((lambda ())) ((lambda ()) 1)))
  (test '(#t #f) (list ((lambda (a . b)) 1 2 3) ((lambda (a . b)))))
  (test '(1 2 3) ; an ellipsis in the body
    ((lambda (`(,a ,b) c) (let-syntax ((m (syntax-rules () ((_ x ...) (list x ...))))) (m a b c))) '(1 2) 3))
  (test 3 ((lambda (`(,x)) (set! x (+ x 1)) x) '(2))))

(test-group "define"
  (define x 1)
  (define (f a . b) (list x a b))
  (define (g `(,a ,b) c) (define d 4) (list a b c d))
  (define (((h a) `(,b) . c) d) (list a b c d))
  (define (p? 1 (~number? _)))
  (define (((q? 1) 2) 3))
  (test '((1 2 (3)) (1 2 3 4) (1 2 (3) 4)) (list (f 2 3) (g '(1 2) 3) (((h 1) '(2) 3) 4)))
  (test '(#t #f #f) (list (p? 1 2) (p? 1 'a) (p? 1)))
  (test '(#t #f #f #f) (list (((q? 1) 2) 3) (((q? 0) 2) 3) (((q? 1) 0) 3) (((q? 1) 2) 0)))
  (test #t (let () (define (even? n) (or (= n 0) (odd? (- n 1)))) (define (odd? n) (and (> n 0) (even? (- n 1)))) (even? 1000))))

(test-group "let"
  (test '(1 2) (let ((a 1) (b 2)) (define c (list a b)) c))
  (test 3 (let () 3))
  (test '(2 1) (let ((a 1) (b 2)) (let ((a b) (b a)) (list a b))))
  (test '(1 2 3) (let ((`(,a ,b) '(1 2)) (c 3)) (list a b c)))
  (test '(2 1 0) (let ((a 1) (b 2)) (let ((`(,a) (list b)) (b a) (_ 5)) (list a b 0))))
  (test '(1 2 3) (let ((a b (values 1 2)) (c 3)) (list a b c)))
  (test '((1 2) 3 4 (5)) (let (((values . a) (values 1 2)) (b 3) (`(,c) d (values '(4) '(5) 6))) (list a b c d)))
  (test '() (let (((values) (values))) '()))
  (test-error (let ((`(,a) 1)) a))
  (test-error (let ((a b (values 1))) a))
  (test-error (let ((1 2)) 3))
  (test '(1 2 3) (let ((`(,a ,b) '(1 2)) (c 3)) (let-syntax ((m (syntax-rules () ((_ x ...) (list x ...))))) (m a b c)))))

(test-group "named let"
  (test '(3 2 1) (let loop ((l '(1 2 3)) (r '())) (if (null? l) r (loop (cdr l) (cons (car l) r)))))
  (test '(4 3) (let loop ((`(,a . ,b) '(1 . 0)) (n 3)) (if (= n 0) (list a b) (loop (cons (+ a 1) a) (- n 1)))))
  (test '(0 (0 . 5)) (let loop ((n `(,a . ,b) (values 5 '(5 . 0)))) (if (= n 0) (list n (cons a b)) (loop (- n 1) (cons (- a 1) (+ b 1))))))
  (test '(10 9) (let f ((x (let f ((x 9)) x)) (`(,y) (list 9))) (list (+ x 1) y)))
  (test 'outer (let ((f (lambda () 'outer))) (let f ((`(,x) (list (f)))) x))) ; f is not seen in the expressions
  (test 'outer (let ((f (lambda () 'outer))) (let f (((values x) (f))) x)))
  (test-invalid (let f ((a b (values 1 2)) (c 3)) 1) (let f (((values a) 1) (c 3)) 1) (let f ((c 3) ((values a) 1)) 1)))

(test-group "let*"
  (test '(1 2 (3) 4) (let* ((a 1) (`(,b . ,c) (list (+ a 1) 3)) (d e (values 4 5))) (list a b c d)))
  (test '(1 (1)) (let* ((a 1) (b (list a))) (define c (list a b)) c))
  (test 1 (let* () 1)))

(test-group "or"
  (test '(#f 1 #f 2) (list (or) (or 1) (or #f #f) (or #f 2 (car 1))))
  (test '(1 2) (values->list (or #f (values 1 2))))
  (test '(1 2) (values->list (or (values #f 7) (values) (values 1 2) 3)))
  (test '() (values->list (or #f (values))))
  (test 100000 (let loop ((i 0)) (or (and (= i 100000) i) (loop (+ i 1))))))

;;; Examples from the repository of the SRFI, which are its tests
;;;
;;; Copyright (c) 2020 Panicz Maciej Godek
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
;;; Change: e.g. is defined with the forms of our tests. [cco]

(define-syntax e.g.
  (syntax-rules (===> ===>! ===>?! syntax-error runtime-error)
    ((e.g. <example>)
     (test #t (if <example> #t #f)))
    ((e.g. <expression> ===> <values> ...)
     (test '(<values> ...) (values->list <expression>)))
    ((e.g. <expression> ===>! runtime-error)
     (test-error <expression>))
    ((e.g. <expression> ===>! syntax-error)
     (test-invalid <expression>))
    ((e.g. <expression> ===>?! reason) ; can be an error
     (test #t (guard (e (#t #t)) (eval '<expression> env) #t)))))

;; The ones presented here are built on top of Alex Shinn's
;; match macro, which is shipped with Guile as the
;; (ice-9 match) module. It is important to emphasize
;; that SRFI-201 is intended to work with whatever pattern
;; matcher is provided for a given Scheme implementation.

;; SRFI-201's let form allows to handle
;; multiple values and perform desttucturing
;; bindings
(e.g.
 (let ((`(,x) `(,y) (values '(1) '(2))))
   (list x y))
 ===> (1 2))

;; The additional values, if present, are ignored
(e.g.
 (let ((x y (values 1 2 3)))
   (list x y))
 ===> (1 2))

;; If there's one multiple-value binding in a let
;; form, it must be the only binding in that form.

;; While it would be possible to implement this,
;; preserving the semantics of the 'let' form,
;; it would require capturing the results into
;; heap-allocated lists, which might be inefficient.
;;
;; For this reason, we encourage to use multiple
;; multiple value bindings only inside of a let* form,
;; which allows to implement this facility more
;; efficiently and naturally.

(e.g.
 (let ((x y (values 1 2))
       (z 3))
   (list x y z)) ===>?! syntax-error)

(e.g.
 (let (((values x y) '(values 1 2))
       (z 3))
   (list x y z)) ===>?! syntax-error)

;; The 'values' keyword is treated specially
;; in the context of binding:
(e.g.
 (let (((values x y) (values 1 2)))
   (list x y))
 ===> (1 2))

;; This no longer allows us to ignore unused
;; values
(e.g.
 (let (((values x y) (values 1 2 3)))
   (list x y))
 ===>! runtime-error)

;; But, the remaining values can be captured
;; in a list:
(e.g.
 (let (((values x y . z) (values 1 2 3)))
   (values
    (list x y)
    z))
 ===> (1 2) (3))

;; The 'named-let' is of course supported
(e.g.
 (let loop ((x 0))
   (if (>= x 10)
       x
       (loop (+ x 1))))
 ===> 10)

;; and it is also capable of destructuring
(e.g.
 (let loop ((`(,x) '(0)))
   (if (>= x 10)
       x
       (loop `(,(+ x 1)))))
 ===> 10)

;; There is an option to use a named-let with multiple
;; values:

(e.g.
 (let loop ((`(,x) y (values '(1) 2)))
   (if (>= (+ x y) 10)
       (values x y)
       (loop `(,(+ x 1)) (+ y 1))))
 ===> 5 6)

;; It also works with the 'values' keyword:

(e.g.
 (let loop (((values x `(,y)) (values 1 '(2))))
   (if (>= (+ x y) 10)
       (values x y)
       (loop (+ x 1) `(,(+ y 1)))))
 ===> 5 6)

;; But like with unnamed let, if there's a multiple value
;; binding, it precludes all other bindings from the form:

(e.g.
 (let loop ((a b (values 1 2))
	    (c 3))
   'whatever) ===>! syntax-error)

;; and the 'values' keyword doesn't change that:

(e.g.
 (let loop (((values a b) (values 1 2))
	    (c 3))
   'whatever) ===>! syntax-error)

;; The let* form inherits most of the let form's
;; capabilities:
(e.g.
 (let* ((`(,x) y (values '(1) 2 3))
	(z `(,w) (values 4 '(5))))
   (list x y z w))
 ===> (1 2 4 5))

;; including the support for the "values"
;; keyword on left positions

(e.g.
 (let* (((values `(,x) y . _) (values '(1) 2 3))
	((values z `(,w)) (values 4 '(5))))
   (list x y z w))
 ===> (1 2 4 5))


;; The lambda keyword allows to destructure arguments

(e.g.
 (map (lambda (`(,l . ,r))
	(+ l r))
      '((1 . 2) (3 . 4) (5 . 6)))
 ===> (3 7 11))

;; But body-less lambdas can be used for filtering patterns:

(e.g.
 (filter (lambda (`(,_ ,_ ,_)))
	 '((1 2) (3 4 5) (6 7) (8 9 0)))
 ===> ((3 4 5) (8 9 0)))

;; This also allows to express a procedure that returns #t
;; for any argument as

(e.g.
 (lambda _))

;; and I think it's beautiful.

;; It is an error to apply a lambda to an object that cannot
;; be properly desctructured (just like it is an error
;; to apply a lambda to a larger or smaller number of arguments
;; than it supports, i.e. arity mismatch error)

(e.g.
 ((lambda (`(,x . ,y)) 'whatever) '()) ===>! runtime-error)

;; The 'define' keyword supports currying, and it
;; desugars to destructuring lambdas:

(e.g.
 (let ()
   (define ((f `(,a ,b)) `(,c ,d))
     `(,a ,b ,c ,d))
   ((f '(1 2)) '(3 4)))
 ===> (1 2 3 4))

;; Body-less curried definitions only test for validity
;; of patterns, so they don't throw 'invalid match' errors,
;; but return #t on successful

(e.g.
 (let ()
   (define ((f `(,a ,b)) `(,c ,d)))
   (and ((f '(1 2)) '(3 4))
	(not ((f 5) '(6 7))))))

;; The "or" form ought to perform short-circuiting
;; while still supporting multiple values. Only the
;; first value can account to short-circuiting:

(e.g.
 (or (values #f 5)
     (values 6 7 8))
 ===> 6 7 8)

(e.g.
 (or (values #t 5)
     (values 6 7 8))
 ===> #t 5)

;; As in thw context of if's condition, any value other than
;; #f is considered true:

(e.g.
 (or (values 4 5)
     (values 6 7 8))
 ===> 4 5)

(test-end)
