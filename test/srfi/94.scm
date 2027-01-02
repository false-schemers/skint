;;; Tests for SRFI 94 [cco]
;;;
;;; Numbers that builds without the full numerical tower cannot read are made of
;;; strings.

(import (except (scheme base) abs quotient remainder modulo) (srfi 94)
        (only (scheme complex) real-part imag-part))
(include "test.scm")

(test-begin "srfi-94")

(define (n str) (string->number str))
(define pi 3.141592653589793)

(define-syntax test-close
  (syntax-rules ()
    ((_ expected expr) (test #t (let ((x expr)) (or (< (abs (- x expected)) 1e-14) x))))))

(test-group "Real functions of one argument"
  (test-close 2.718281828459045 (real-exp 1))
  (test-close 0.6931471805599453 (real-ln 2))
  (test-close 0.8414709848078965 (real-sin 1))
  (test-close 0.5403023058681398 (real-cos 1))
  (test-close 1.5574077246549023 (real-tan 1))
  (test-close (/ pi 2) (real-asin 1))
  (test-close pi (real-acos -1.0))
  (test-close (/ pi 4) (real-atan 1))
  (test-close (/ pi 2) (real-atan +inf.0))
  (test '(3 1.5) (map real-sqrt '(9 2.25)))
  (test '(+inf.0 0.0 +inf.0 -inf.0 +inf.0)
    (list (real-exp +inf.0) (real-exp -inf.0) (real-ln +inf.0) (real-ln 0.0) (real-sqrt +inf.0)))
  ;; not in the domain
  (test-error (real-ln -1))
  (test-error (real-ln -0.5))
  (test-error (real-sqrt -1))
  (test-error (real-sqrt -1.0))
  (test-error (real-sqrt -inf.0))
  (test-error (real-asin 1.5))
  (test-error (real-asin -2))
  (test-error (real-acos 2))
  (test-error (real-sin +inf.0))
  ;; not real numbers
  (for-each
    (lambda (proc)
      (test-error (proc 'a))
      (test-error (proc +nan.0)))
    (list real-exp real-ln real-sin real-cos real-tan real-asin real-acos real-atan real-sqrt abs))
  (cond-expand
    (full-numeric-tower
     (for-each
       (lambda (proc) (test-error (proc (n "1+i"))) (test-error (proc (n "1.0+0.0i"))))
       (list real-exp real-ln real-sin real-cos real-tan real-asin real-acos real-atan real-sqrt abs))
     (test (n "1/2") (real-sqrt (n "1/4"))))
    (else)))

(test-group "Logarithms and powers"
  (test-close 3.0 (real-log 2 8))
  (test-close 3.0 (real-log 10 1000.0))
  (test-close -2.0 (real-log 0.5 4))
  (test-error (real-log 2 -8))
  (test-error (real-log -2 8))
  (test '(+inf.0 +inf.0 -inf.0) (list (real-log 1 8) (real-log 1.0 8) (real-log 1 0.5)))
  (test-error (real-log 1 1))
  (test-error (real-log 1.0 1))
  (test-error (real-log 'a 8))
  (test-error (real-log 2 +nan.0))
  (test '(8 8.0 -8.0 4.0 1.0 0.0) 
    (list (real-expt 2 3) (real-expt 2.0 3) (real-expt -2.0 3) (real-expt -2 2.0) (real-expt 5 0.0) (real-expt 2 -inf.0)))
  (test-close 1.4142135623730951 (real-expt 2 0.5))
  (test '(1.0 1.0 0.0 0.0 0.0)
    (list (real-expt 0.0 0.0) (real-expt 0.0 0) (real-expt 0.0 2) (real-expt 0.0 0.5) (real-expt 0.0 +inf.0)))
  (test '(1 0) (list (real-expt 0 0) (real-expt 0 2)))
  (test-error (real-expt 0.0 -1))
  (test-error (real-expt 0.0 -0.5))
  (test-error (real-expt 0 -1))
  (test-error (real-expt 0 -1.5))
  (test-error (real-expt -2 0.5))
  (test-error (real-expt -2.0 0.5))
  (test-error (real-expt 'a 1))
  (test-error (real-expt 1 +nan.0))
  (test '(8 1 -8 1 -1 1 1 0)
    (list (integer-expt 2 3) (integer-expt 2 0) (integer-expt -2 3) (integer-expt 1 -5)
          (integer-expt -1 -5) (integer-expt -1 -4) (integer-expt 0 0) (integer-expt 0 3)))
  (test-error (integer-expt 2 -1))
  (test-error (integer-expt 0 -1))
  (test-error (integer-expt 2.0 3))
  (test-error (integer-expt 2 3.0))
  (cond-expand
    (full-numeric-tower
     (test (n "1267650600228229401496703205376") (integer-expt 2 100))
     (test (n "1/2") (real-expt 2 -1)))
    (else ; the result is not exact
     (test-error (integer-expt 2 100))
     (test 0.5 (real-expt 2 -1)))))

(test-group "Integer functions"
  (test '(0 1 1 1 2 3 23170) (map integer-sqrt '(0 1 2 3 4 15 536870911)))
  (test-error (integer-sqrt -1))
  (test-error (integer-sqrt 4.0))
  (test-error (integer-sqrt 'a))
  (test '(0 0 1 3 3 9 28) (map (lambda (k) (integer-log 2 k)) '(1 1 2 8 15 1000 536870911)))
  (test '(0 1 1) (map (lambda (k) (integer-log 536870910 k)) '(1 536870910 536870911)))
  (test #t
    (let loop ((b 2) (k 1))
      (cond ((> b 12) #t)
            ((> k 300) (loop (+ b 1) 1))
            (else (let ((e (integer-log b k)))
                    (and (exact-integer? e) (<= (expt b e) k) (> (expt b (+ e 1)) k) (loop b (+ k 1))))))))
  (test-error (integer-log 1 5))
  (test-error (integer-log 0 5))
  (test-error (integer-log 2 0))
  (test-error (integer-log -2 5))
  (test-error (integer-log 2 5.0))
  (test-error (integer-log 2.0 5))
  (cond-expand
    (full-numeric-tower
     (test '(99 100) (list (integer-log 10 (- (expt 10 100) 1)) (integer-log 10 (expt 10 100))))
     (test (- (expt 10 50) 1) (integer-sqrt (- (expt 10 100) 1))))
    (else)))

(test-group "Division"
  (test '((1 1) (3 -1) (-3 1) (-1 -1))
    (map (lambda (a b) (list (modulo a b) (remainder a b))) '(13 -13 13 -13) '(4 4 -4 -4)))
  (test '(3 -3 -3 3) (map quotient '(13 -13 13 -13) '(4 4 -4 -4)))
  (for-each
    (lambda (proc)
      (test-error (proc -13 -4.0))
      (test-error (proc 13.0 4))
      (test-error (proc 13 0))
      (test-error (proc 13 'a)))
    (list quotient remainder modulo))
  (test 3.0 (quo .666 0.2))
  (test-close 65.99999999999995e-3 (mod .666 0.2))
  (test '(1.5 1.5 -1.5 -1.5) (map rem '(5.5 5.5 -5.5 -5.5) '(2 -2 2 -2)))
  (test '(1.5 -0.5 0.5 -1.5) (map mod '(5.5 5.5 -5.5 -5.5) '(2 -2 2 -2)))
  (test '(2.0 -2.0 -2.0 2.0) (map quo '(5.5 5.5 -5.5 -5.5) '(2 -2 2 -2)))
  (test-error (quo 'a 1))
  (test-error (rem 1 +nan.0))
  (test-error (mod 1 0))
  (cond-expand
    (full-numeric-tower
     (let ((a (n "2/3")) (b (n "1/5")))
       (test (list 3 (n "1/15") (n "1/15")) (list (quo a b) (mod a b) (rem a b)))
       (test (list -3 (n "2/15") (n "-1/15")) (list (quo (- a) b) (mod (- a) b) (rem (- a) b)))
       (test 3.0 (quo .666 b))
       (test-close 65.99999999999995e-3 (mod .666 b)))
     (test-error (quo (n "1+i") 2)))
    (else)))

(test-group "Changed and added procedures"
  (test '(7 7 1.5 +inf.0) (map abs '(-7 7 -1.5 -inf.0)))
  (test-close 0.6931471805599453 (ln 2))
  (test-close (/ pi 4) (atan 1))
  (test-close (* 0.75 pi) (atan 1 -1))
  (test-close (* 0.75 pi) (real-atan 1 -1))
  (test-error (atan 1 'a))
  (test-error (atan +nan.0 1))
  (test-error (real-atan 'a 1))
  (test 5 (make-rectangular 5 0))
  (test-error (make-rectangular 1 'a))
  (test-error (make-rectangular +nan.0 1))
  (test-error (make-polar 1 'a))
  (cond-expand
    (full-numeric-tower
     (test (n "1+2i") (make-rectangular 1 2))
     (test-close pi (imag-part (ln -1)))
     (test-close -2.0 (real-part (make-polar 2 pi)))
     (test-error (atan 1 (n "+i")))
     (test-error (make-rectangular 1 (n "+i")))
     (test-error (make-polar (n "+i") 1)))
    (else)))

(test-end)
