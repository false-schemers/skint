;;; Tests for SRFI 202 [cco]

(import (scheme base) (srfi 202) (only (srfi 257) ~or ~list* ~number?)
        (prefix (only (srfi 2) and-let*) old:))
(include "test.scm")

(test-begin "srfi-202")

(define-syntax values->list
  (syntax-rules () ((_ e) (call-with-values (lambda () e) list))))

(test-group "Forms of SRFI 2"
  (test #t (and-let* ()))
  (test '(3 4) (values->list (and-let* () (define x 3) (values x 4))))
  (define-syntax same ; as in SRFI 2
    (syntax-rules () ((_ result rest ...) (begin (test result (and-let* rest ...)) (test result (old:and-let* rest ...))))))
  (define one 1)
  (define none #f)
  (same 5 ((x 5)))
  (same #f ((x #f)))
  (same 1 (one))
  (same #f (none) 'body)
  (same 'body (one (one) (y one)) 'body)
  (same 7 (((+ one 6))))
  (same 3 ((x 1) ((odd? x)) (y (+ x 1))) (+ x y))
  (same #f ((x 1) ((even? x)) (y (car x))) (+ x y)))

(test-group "Patterns"
  (test '(2 (3)) (and-let* ((`(1 ,x . ,y) '(1 2 3))) (list x y)))
  (test #f (and-let* ((`(1 ,x . ,y) '(2 2 3))) (list x y)))
  (test 'not-null (and-let* ((l '(1)) (#f (null? l))) 'not-null))
  (test #f (and-let* ((l '()) (#f (null? l))) 'not-null))
  (test 'yes (and-let* (('a (car '(a))) ("s" (string #\s)) (`#(1 ,x) (vector 1 #f))) 'yes))
  (test #t (and-let* ((`(,x) '(5)))))
  (test '(1 1) (and-let* ((`(,x ,x) '(1 1))) (list x x))) ; as in SRFI 257
  (test #f (and-let* ((`(,x ,x) '(1 2))) (list x x)))
  (test 5 (and-let* (((~list* 1 (~number? x) _) '(1 5 7))) x))
  (test 'ok (and-let* ((_ #f) ((values _ . _) (values #f 1)) (_ x (values #f 2))) 'ok)))

(test-group "Multiple values"
  (test '(1 2) (and-let* ((a b (values 1 2 3))) (list a b)))
  (test #f (and-let* ((a b (values 1))) (list a b)))
  (test #f (and-let* ((a b (values #f 2))) (list a b)))
  (test '(1 #f) (and-let* ((a b (values 1 #f))) (list a b)))
  (test '(#f 2) (and-let* (((values a b) (values #f 2))) (list a b)))
  (test '(1 (2 3)) (and-let* (((values a . b) (values 1 2 3))) (list a b)))
  (test '(1 2 3) (and-let* (((values . b) (values 1 2 3))) b))
  (test #f (and-let* (((values a b . c) (values 1))) (list a b c)))
  (test '() (and-let* (((values) (values))) '()))
  (test '(1 (2) 3) (and-let* ((1 `(,x . ,y) z (values 1 '(1 2) 3 4))) (list x y z)))
  (test #f (and-let* ((1 `(,x . ,y) z (values 1 2 3))) (list x y z))))

(test-group "Scope and order"
  (let* ((log '()) (see (lambda (x) (set! log (cons x log)) x)))
    (test #f (and-let* ((a (see 1)) (b c (values (see 2) (see 3))) (#f (see 4)) (d (see 5))) 'no))
    (test '(1 4) (list (car (reverse log)) (car log)))
    (test 4 (length log)))
  (test '(1 2 3) ; an ellipsis in the body
    (and-let* ((`(,a . ,b) '(1 2)) (c d (values 3 4)))
      (let-syntax ((m (syntax-rules () ((_ x ...) (list x ...))))) (m a (car b) c)))))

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
;;; Changes: e.g. is defined with the forms of our tests; (or a) is a pattern of another
;;; matcher, here it is (~or a); and one result is as in SRFI 2, see there. [cco]

(define-syntax e.g.
  (syntax-rules (===>)
    ((e.g. <expression> ===> <values> ...)
     (test '(<values> ...) (values->list <expression>)))))

;; The SRFI-202 should be backwards compatible with
;; SRFI-2, including the following use cases:

;; if the 'claws' do not stand on the way, the empty
;; body evaluates to #t

(e.g.
 (and-let* ()) ===> #t)

(e.g.
 (and-let* ((even-two (even? 2)))) ===> #t)

(e.g.
 (and-let* ((b+ (memq 'b '(a b c))))) ===> (b c)) ; #t there

;; presence of a false binding evaluates to #f:

(e.g.
 (and-let* ((even-one (even? 1))) 'body) ===> #f)

;; if we don't want to use the result, we can skip
;; the variable name:

(e.g.
 (and-let* (((even? 1))) 'body) ===> #f)

;; successfully passing the claws causes the and-let*
;; expression to have the value(s) of its body:

(e.g.
 (and-let* ((even-two (even? 2)))
   'body) ===> body)

(e.g.
 (and-let* ((b+ (memq 'b '(a b c))))
   b+) ===> (b c))

(e.g.
 (and-let* ((abc '(a b c))
	    (b+ (memq 'b abc))
	    (c+ (memq 'c abc))
	    ((eq? (cdr b+) c+)))
   (values b+ c+)) ===> (b c) (c))

(e.g.
 (and-let* () (values 1 2)) ===> 1 2)

;; The novel parts of SRFI-202 compared to
;; SRFI-2 are: the support for multiple values
;; combined with the support for pattern matching.

;; Multiple values can be handled in two ways:
;; either by passing the additional idenifiers/patterns
;; directly after the first one

(e.g.
 (and-let* ((a b (values 1 2)))) ===> #t)

;; or by using the "values" keyword

(e.g.
 (and-let* (((values a b) (values 1 2)))) ===> #t)

;; (mind that the result of combining those two methods
;; is unspecified, and in principle they should not be
;; combined)

;; The key difference between those two methods is that
;; in the first, the additional return values are simply
;; ignored

(e.g.
 (and-let* ((a b (values 1 2 3)))) ===> #t)

;; whereas in the second, the presence of additional
;; values causes the form to "short-circuit":

(e.g.
 (and-let* (((values a b) (values 1 2 3)))) ===> #f)

;; However, the second method allows to capture the
;; remaining values in a list:

(e.g.
 (and-let* (((values a b . c) (values 1 2 3)))
   (values a b c)) ===> 1 2 (3))

;; Another, more subtle difference is that, if the
;; first method of capturing multiple values is used,
;; and the first pattern is an identifier, then
;; the value of the variable represented by
;; that identifier must be non-#f to succeed

(e.g.
 (and-let* ((a b (values #f #t)))) ===> #f)

;; whereas, if the "values" keyword is used, this is
;; not the case:

(e.g.
 (and-let* (((values a b) (values #f #t)))) ===> #t)

;; If one finds this behavior undesirable, then
;; in the first case, one can either use a trivial
;; pattern in the position of the first received value

(e.g.
 (and-let* ((`,a b (values #f #t)))) ===> #t)

;; or

(e.g.
 (and-let* (((~or a) b (values #f #t)))) ===> #t)

;; or -- if the value is known to be #f -- to express
;; that explicitly without making a binding

(e.g.
 (and-let* ((#f b (values #f #t)))) ===> #t)

;; and in the second case, one needs to add a guard
;; if they want to short-circuit the sequence:

(e.g.
 (and-let* (((values a b) (values #f #t))
	    (a))) ===> #f)

;; This SRFI doesn't specify the pattern matcher
;; to be used for destructuring. Here, we assume
;; Guile's (ice-9 match) module that was used for
;; the underlying implementation (the Wright-Cartwright
;; -Shinn matcher, described by SRFI-200 and SRFI-204),
;; but any matcher that comes with a particular Scheme
;; implementation or that is widely recognized by some
;; Scheme community should be fine.

;; SRFI-202 assumes that a match failure causes
;; the form to short-circuit/fail:

(e.g.
 (and-let* ((`(,x . ,y) '()))) ===> #f)

(e.g.
 (and-let* ((`(,x ,y) '(1 2 3)))) ===> #f)

(e.g.
 (and-let* ((5 (+ 2 2)))) ===> #f)

(e.g.
 (and-let* ((#t #f #t (values #f #t #f)))) ===> #f)

;; on the other hand, a successful match causes
;; the variables to be bound at later scopes:

(e.g.
 (and-let* ((`(,x ,y) '(2 3))
	    (x+y (+ x y))
	    ((odd? x+y))
	    (5 x+y))
   x) ===> 2)

(test-end)
