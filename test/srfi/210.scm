;;; Tests for SRFI 210 [cco]

(import (scheme base) (scheme write) (srfi 111) (srfi 210))
(include "test.scm")

(test-begin "srfi-210")

(define-syntax results
  (syntax-rules () ((_ e) (call-with-values (lambda () e) list))))

;;; The examples of the SRFI; (box 'a 'b 'c) is (box/mv 'a (values 'b 'c)) here

(test "abc" (apply/mv string #\a (values #\b #\c)))
(test "abcd" (call/mv string (values #\a #\b) (values #\c #\d)))
(test '(a b c) (list/mv 'a (values 'b 'c)))
(test '#(a b c) (vector/mv 'a (values 'b 'c)))
(test '(a b c) (results (unbox (box/mv 'a (values 'b 'c)))))
(test 'b (value/mv 1 'a (values 'b 'c)))
(test 3 (coarity (values 'a 'b 'c)))
(test '(a (b)) (let ((x #f) (y #f)) (set!-values (x . y) (values 'a 'b)) (list x y)))
(test 5 (with-values (values 4 5) (lambda (a b) b)))
(test '(a (b)) (case-receive (values 'a 'b) ((x) #f) ((x . y) (list x y))))
(test '(3 5 7) (results (bind/mv (values 1 2 3) (map-values (lambda (x) (* 2 x))) (map-values (lambda (x) (+ 1 x))))))
(test '(a b c) (results (list-values '(a b c))))
(test '(a b c) (results (vector-values '#(a b c))))
(test '(a b c) (results (box-values (box/mv 'a (values 'b 'c)))))
(test 'b (value 1 'a 'b 'c))
(test '(1 2 3) (results (identity 1 2 3)))
(define f (map-values (lambda (x) (* 2 x))))
(define g (map-values (lambda (x) (+ x 1))))
(test '(3 5 7) (results ((compose-left f g) 1 2 3)))
(test '(4 6 8) (results ((compose-right f g) 1 2 3)))
(test '(#t #f #t) (results ((map-values odd?) 1 2 3)))
(test '(3 6 9) (results (bind/list '(1 2 3) (map-values (lambda (x) (* 3 x))))))
(test '(3 6 9) (results (bind/box (box/mv (values 1 2 3)) (map-values (lambda (x) (* 3 x))))))
(test '(3 2) (results (bind 1 (lambda (x) (values (* 3 x) (+ 1 x))))))

;;; No values, and one

(test '(() (1) 0 1) (list (list/mv (values)) (list/mv 1) (coarity (values)) (coarity 1)))
(test '(1 2) (list/mv 1 2 (values)))
(test '((1 2) (1) () (7)) (list (call/mv list (values) (values 1 2) (values)) (call/mv list 1) (call/mv list) (apply/mv list 7)))
(test '#() (vector/mv (values)))
(test '(() (1)) (list (results (unbox (box/mv (values)))) (results (unbox (box/mv 1)))))
(test '(1 (1)) (list (unbox (box 1)) (results (box-values (box 1)))))
(test '(() () (1)) (list (results (list-values '())) (results (vector-values '#())) (results (identity 1))))
(test '(() (5)) (list (results ((map-values -))) (results ((map-values -) -5))))
(test '((1 2) (1 2) (1 2)) (list (results ((compose-left) 1 2)) (results ((compose-right) 1 2)) (results ((compose-left values) 1 2))))
(test '((1 2) (1 2) (1) (1 2))
  (list (results (bind/list '(1 2))) (results (bind/mv (values 1 2))) (results (bind 1)) (results (bind/box (box/mv 1 2)))))

;;; Forms of set!-values

(test '(1 2 (1 2) () 3)
  (let ((a 0) (b 0) (c 0) (d 0) (e 0))
    (set!-values (a b) (values 1 2))
    (set!-values c (values a b))
    (set!-values () (values))
    (set!-values (e . d) 3)
    (list a b c d e)))
(test '(2 1) (let ((a 1) (b 2)) (set!-values (a b) (values b a)) (list a b)))
(test '(2 1 5) (let ((v 5) (temp 1) (t 2)) (set!-values (temp t) (values t temp)) (list temp t v)))
(test-error (let ((a 1)) (set!-values (a) (values 1 2))))

;;; Three steps, in order; expressions are evaluated once

(test '((c (b (a 1)))) (results (bind 1 (lambda (x) (list 'a x)) (lambda (x) (list 'b x)) (lambda (x) (list 'c x)))))
(test '((a (b (c 1)))) (results ((compose-right (lambda (x) (list 'a x)) (lambda (x) (list 'b x)) (lambda (x) (list 'c x))) 1)))
(test '(6 (1 2 3) 4)
  (let* ((n 0) (next (lambda (x) (set! n (+ n 1)) x)))
    (let ((l (apply/mv (next list) (next 1) (next 2) (next 3))))
      (list (apply + l) l n))))
(test '(none (1 . 2)) (list (case-receive (values) (() 'none) (x x)) (case-receive (values 1 2) ((x) x) ((x y) (cons x y)))))
(test-error (value 3 'a 'b 'c))

;; consumers and last transducers are called in tail position
(define (count n) (if (= n 0) 'done (with-values (values (- n 1)) count)))
(define (count2 n) (if (= n 0) 'done (bind/list (list n) (lambda (n) (- n 1)) count2)))
(define (count3 n m) (if (= n 0) 'done (apply/mv count3 (- n 1) m)))
(test '(done done done) (list (count 300000) (count2 300000) (count3 300000 1)))

;;; Tests of the sample implementation
;;;
;; Copyright © Marc Nieper-Wißkirchen (2020).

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
;;;
;;; Boxes of several values, which (srfi 195) makes by box, are made by box/mv. [cco]

(test-group "SRFI 210"
  (define-syntax test-values
    (syntax-rules ()
      ((test-values (expected ...) test-expr)
       (test-equal (list expected ...) (list/mv test-expr)))
      ((test-values test-name (expected ...) test-expr)
       (test-equal test-name (list expected ...) (list/mv test-expr)))))

  (test-equal "abc" (apply/mv string #\a (values #\b #\c)))

  (test-equal "abcd" (call/mv string (values #\a #\b) (values #\c #\d)))

  (test-equal '(a b c) (list/mv 'a (values 'b 'c)))

  (test-equal #(a b c) (vector/mv 'a (values 'b 'c)))

  (test-values ('a 'b 'c) (unbox (box/mv 'a (values 'b 'c))))

  (test-equal 'b (value/mv 1 'a (values 'b 'c)))

  (test-equal 3 (coarity (values 'a 'b 'c)))

  (test-equal '(a (b))
    (let ((x #f) (y #f))
      (set!-values (x . y) (values 'a 'b))
      (list x y)))

  (test-equal 5
    (with-values (values 4 5)
      (lambda (a b) b)))

  (test-equal '(a (b))
    (case-receive (values 'a 'b)
      ((x) #f)
      ((x . y) (list x y))))

  (test-values (3 5 7) (bind/mv (values 1 2 3)
                                (map-values (lambda (x) (* 2 x)))
                                (map-values (lambda (x) (+ 1 x)))))

  (test-values ('a 'b 'c)
    (list-values '(a b c)))

  (test-values ('a 'b 'c)
    (vector-values #(a b c)))

  (test-values ('a 'b 'c)
    (box-values (box/mv 'a 'b 'c)))

  (test-equal 'b (value 1 'a 'b 'c))

  (test-values (1 2 3) (identity 1 2 3))

  (test-values (3 5 7)
    (let ((f (map-values (lambda (x) (* 2 x))))
          (g (map-values (lambda (x) (+ x 1)))))
      ((compose-left f g) 1 2 3)))

  (test-values (4 6 8)
    (let ((f (map-values (lambda (x) (* 2 x))))
          (g (map-values (lambda (x) (+ x 1)))))
      ((compose-right f g) 1 2 3)))

  (test-values (#t #f #t) ((map-values odd?) 1 2 3))

  (test-values (3 6 9)
    (bind/list '(1 2 3) (map-values (lambda (x) (* 3 x)))))

  (test-values (3 6 9)
    (bind/box (box/mv 1 2 3) (map-values (lambda (x) (* 3 x)))))

  (test-values (3 2)
    (bind 1 (lambda (x) (values (* 3 x) (+ 1 x))))))

(test-end)
