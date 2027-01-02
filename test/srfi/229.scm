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

;;; Tests of the sample implementation
;;;
;; Copyright (C) Marc Nieper-Wißkirchen (2021).  All Rights Reserved.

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

(define f
  (lambda/tag 42
      (x)
    (* x x)))

(test-eqv #t (procedure/tag? f))
(test-eqv 9 (f 3))
(test-eqv 42 (procedure-tag f))

(define f*
  (lambda/tag 43
      (x)
    (* x x)))

(test-eqv #f (eqv? f f*))

(define g
  (let ((y 10))
    (lambda/tag y ()
        (set! y (+ y 1))
        y)))

(test-eqv 10 (procedure-tag g))
(test-eqv 10 (let ((y 9)) (procedure-tag g)))
(test-eqv 11 (g))
(test-eqv 10 (procedure-tag g))

(define h
  (let ((box (vector #f)))
    (case-lambda/tag box
      (() (vector-ref box 0))
      ((val) (vector-set! box 0 val)))))

(h 1)
(test-eqv 1 (vector-ref (procedure-tag h) 0))
(test-eqv 1 (h))

;;; Its library of application hooks and entities, and the tests of it

(test-group "Application Hooks"
  (define-record-type apply-hook-tag
    (make-apply-hook-tag procedure extra)
    apply-hook-tag?
    (procedure apply-hook-tag-procedure apply-hook-tag-set-procedure!)
    (extra apply-hook-tag-extra apply-hook-tag-set-extra!))

  (define (make-apply-hook proc obj)
    (let ((tag (make-apply-hook-tag proc obj)))
      (lambda/tag tag arg*
        (apply (apply-hook-tag-procedure tag) arg*))))

  (define (apply-hook? obj)
    (and (procedure/tag? obj)
         (apply-hook-tag? (procedure-tag obj))))

  (define (apply-hook-procedure hook)
    (apply-hook-tag-procedure (procedure-tag hook)))

  (define (set-apply-hook-procedure! hook proc)
    (apply-hook-tag-set-procedure! (procedure-tag hook) proc))

  (define (apply-hook-extra hook)
    (apply-hook-tag-extra (procedure-tag hook)))

  (define (set-apply-hook-extra! hook obj)
    (apply-hook-tag-set-extra! (procedure-tag hook) obj))

  (define-record-type entity-tag
    (make-entity-tag procedure extra)
    entity-tag?
    (procedure entity-tag-procedure entity-tag-set-procedure!)
    (extra entity-tag-extra entity-tag-set-extra!))

  (define (make-entity proc obj)
    (let ((tag (make-entity-tag proc obj)))
      (define f
        (lambda/tag tag arg*
          (apply (entity-tag-procedure tag) f arg*)))
      f))

  (define (entity? obj)
    (and (procedure/tag? obj)
         (entity-tag? (procedure-tag obj))))

  (define (entity-procedure hook)
    (entity-tag-procedure (procedure-tag hook)))

  (define (set-entity-procedure! hook proc)
    (entity-tag-set-procedure! (procedure-tag hook) proc))

  (define (entity-extra hook)
    (entity-tag-extra (procedure-tag hook)))

  (define (set-entity-extra! hook obj)
    (entity-tag-set-extra! (procedure-tag hook) obj))

  (define h (make-apply-hook (lambda (x) (* x x)) 42))

  (test-eqv #t (apply-hook? h))
  (test-eqv 4 (h 2))
  (test-eqv 9 ((apply-hook-procedure h) 3))

  (set-apply-hook-procedure! h (lambda (x) (* x x x)))
  (test-eqv 27 (h 3))

  (test-eqv 42 (apply-hook-extra h))

  (set-apply-hook-extra! h 43)
  (test-eqv 43 (apply-hook-extra h))

  (define e (make-entity (lambda (e x) (+ (entity-extra e) x)) 42))

  (test-eqv #t (entity? e))
  (test-eqv 44 (e 2))
  (test-eqv 45 ((entity-procedure e) e 3))

  (set-entity-procedure! e (lambda (e x) (* (entity-extra e) x)))
  (test-eqv 126 (e 3))

  (test-eqv 42 (entity-extra e))

  (set-entity-extra! e 43)
  (test-eqv 43 (entity-extra e))
  (test-eqv 86 (e 2))
)

(test-end)
