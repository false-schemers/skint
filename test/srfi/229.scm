;;; Tests for SRFI 229 [cco]

(import (scheme base) (srfi 229))
(include "test.scm")

(test-begin "srfi-229")

(test-group "The examples of the SRFI"
  (define f (lambda/tag 42 (x) (* x x)))
  (define f* (lambda/tag 43 (x) (* x x)))
  (define y 10)
  (define g (let ((y 10)) (lambda/tag y () (set! y (+ y 1)) y)))
  (define h
    (let ((box (vector #f)))
      (case-lambda/tag box
        (() (vector-ref box 0))
        ((val) (vector-set! box 0 val)))))
  (test #t (procedure/tag? f))
  (test 9 (f 3))
  (test 42 (procedure-tag f))
  (test #f (eqv? f f*))
  (test 10 (procedure-tag g))
  (test 10 (let ((y 9)) (procedure-tag g)))
  (test 11 (g))
  (test 10 (procedure-tag g))
  (h 1)
  (test 1 (vector-ref (procedure-tag h) 0))
  (test 1 (h)))

(test-group "procedure/tag?"
  (test '(#f #f #f #f #f #f #f #f)
    (map procedure/tag?
         (list car (lambda args args) (let ((x (list 1))) (lambda () x)) procedure/tag?
               (make-parameter 1) (call/cc (lambda (k) k)) 'a '(1 . 2))))
  (test #t (procedure? (lambda/tag 1 () 1)))
  (test #t (let ((f (lambda/tag 1 () 1))) (eqv? f f)))
  (test #f (let ((f (lambda () (lambda/tag 1 () 1)))) (eqv? (f) (f))))
  ;; the error that (car 1) raises is a procedure to SKINT
  (test #f (procedure/tag? (guard (x (#t x)) (car 1))))
  (test-error (procedure-tag car))
  (test-error (procedure-tag 1)))

(test-group "Calls"
  (test '(1 2 (3 4)) ((lambda/tag #f (a b . c) (list a b c)) 1 2 3 4))
  (test '() ((lambda/tag #f args args)))
  (test '(1 2) (call-with-values (lambda/tag #f () (values 1 2)) list))
  (test '(one two more)
    (let ((f (case-lambda/tag #f ((a) 'one) ((a b) 'two) ((a . l) 'more))))
      (list (f 1) (f 1 2) (f 1 2 3))))
  (test-error ((lambda/tag #f (x) x)))
  (test-error ((lambda/tag #f (x) x) 1 2))
  (test '(2 3 4) (map (lambda/tag 'add1 (x) (+ x 1)) '(1 2 3)))
  ;; definitions in the body, and a loop through tail calls
  (test 100000
    (letrec ((f (lambda/tag 'loop (n acc)
                  (define m (- n 1))
                  (if (< m 0) acc (f m (+ acc 1))))))
      (f 100000 0)))
  ;; a tagged procedure made of a tagged procedure has its own tag
  (test '(a b) (let* ((f (lambda/tag 'a () 1)) (g (lambda/tag 'b () (f))))
                 (map procedure-tag (list f g)))))

(test-group "Application hooks"
  (define-record-type tag (make-tag procedure extra) tag?
    (procedure tag-procedure set-tag-procedure!)
    (extra tag-extra))
  (define (make-entity proc obj)
    (let ((tag (make-tag proc obj)))
      (define f (lambda/tag tag arg* (apply (tag-procedure tag) f arg*)))
      f))
  (define e (make-entity (lambda (self x) (+ x (tag-extra (procedure-tag self)))) 10))
  (test 15 (e 5))
  (set-tag-procedure! (procedure-tag e) (lambda (self x) (* x (tag-extra (procedure-tag self)))))
  (test 50 (e 5)))

(test-end)
