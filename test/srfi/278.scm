;;; Tests for SRFI 278 [cco]
;;;
;;; Numbers that builds without the full numerical tower cannot read are made of
;;; strings.

(import (except (scheme base) real? rational? integer? exact-integer? rationalize)
        (except (scheme inexact) nan?) (scheme complex) (srfi 278))
(include "test.scm")

(test-begin "srfi-278")

(define (n str) (string->number str))

(define pi (* 4.0 (atan 1.0)))

(define (close? a b)
  (cond ((not (= (imag-part b) 0)) (and (close? (real-part a) (real-part b)) (close? (imag-part a) (imag-part b))))
        ((infinite? b) (eqv? a b))
        ((= b 0) (and (eqv? a b)))
        (else (and (number? a) (< (abs (- a b)) (* 1e-14 (max 1.0 (abs b))))))))

(define-syntax test-close
  (syntax-rules ()
    ((_ expected expr) (test #t (let ((x expr)) (or (close? x expected) x))))))

(define-syntax test-two
  (syntax-rules ()
    ((_ (s r) expr) (test '(s r) (call-with-values (lambda () expr) list)))))

(test-group "Predicates"
  (define objects (list 1 1.0 -0.0 1.5 +inf.0 +nan.0 'a '() "1"))
  (test '(#t #t #t #t #t #t #f #f #f) (map real? objects))
  (test '(#t #t #t #t #f #f #f #f #f) (map rational? objects))
  (test '(#t #t #t #f #f #f #f #f #f) (map integer? objects))
  (test '(#t #f #f #f #f #f #f #f #f) (map exact-integer? objects))
  (test '(#f #f #f #f #f #t #f #f #f) (map nan? objects))
  (test #t (imaginary? 0))
  (test '(#f #f #f) (map imaginary? '(1 0.0 a)))
  (test '(#f #t #t #f #f #t) (map sign-negative? '(0.0 -0.0 -1 1 +inf.0 -inf.0)))
  (test-assert (boolean? (sign-negative? +nan.0)))
  (test '(#t #f #f #f) (map ordered? '(1 1 +nan.0 +nan.0) '(2.0 +nan.0 1 +nan.0)))
  (test '(#f #t #t #t) (map unordered? '(1 1 +nan.0 +nan.0) '(+inf.0 +nan.0 1 +nan.0)))
  (test '(#f #t #f #f #f) (map != '(1 1 1 +nan.0 +nan.0) '(1.0 2 +nan.0 1 +nan.0)))
  (test '(#t #t #f #f) (list (!= 1 1 2) (!= 1 2 1) (!= 1 1 1) (!= 1 2 +nan.0)))
  (test '(#t #t #t #f #f) (map nonnegative? '(0 -0.0 1 -1 +nan.0)))
  (test '(#t #t #f #t #f) (map nonpositive? '(0 -0.0 1 -1 +nan.0)))
  (test '(#f #f #t #t #f) (map nonzero? '(0 -0.0 1 -1 +nan.0)))
  (cond-expand
    (full-numeric-tower
     (test '(#t #f #f #f #t) (map real? (map n '("1+0i" "1.0+0.0i" "1.0-0.0i" "+i" "1/2"))))
     (test '(#f #f #t) (map rational? (map n '("1.0+0.0i" "+i" "1/2"))))
     (test '(#f #f #f) (map integer? (map n '("1.0+0.0i" "+i" "1/2"))))
     (test '(#t #f #f #f) (map imaginary? (map n '("+2i" "0.0+1.0i" "-0.0+1.0i" "1+i"))))
     (test #t (nan? (make-rectangular 1.0 +nan.0)))
     (test #f (!= (n "1+i") (make-rectangular 1.0 +nan.0)))
     (test #t (exact-integer? (expt 2 100)))
     (test #t (nonzero? (n "+i"))))
    (else)))

(test-group "conjugate and round-away"
  (test '(1.0 2 -3.5) (map conjugate '(1.0 2 -3.5)))
  (test '(3.0 2.0 -3.0 4.0 4.0 3.0 1.0 0.0) (map round-away '(2.5 2.4 -2.5 3.6 3.5 3.4 0.5 0.25)))
  (test '(3 -3 0) (map round-away '(3 -3 0)))
  (test '(+inf.0 -inf.0) (map round-away '(+inf.0 -inf.0)))
  (test #t (nan? (round-away +nan.0)))
  (test '(0.0 1e300) (map round-away '(0.49999999999999994 1e300)))
  (cond-expand
    (full-numeric-tower
     (test '(3 -3 2 0) (map round-away (map n '("5/2" "-5/2" "12/5" "1/3"))))
     (test #t (eqv? (n "1-2i") (conjugate (n "1+2i"))))
     (test #t (eqv? (n "1.0-0.0i") (conjugate (n "1.0+0.0i"))))
     (test #t (eqv? (n "1.0+0.0i") (conjugate (n "1.0-0.0i"))))
     (test-error (round-away (n "1+i"))))
    (else)))

(test-group "Exact integers"
  (test-two (3 13) (exact-integer-nth-root 40 3))
  (test-two (0 0) (exact-integer-nth-root 0 5))
  (test-two (1 0) (exact-integer-nth-root 1 5))
  (test-two (40 0) (exact-integer-nth-root 40 1))
  (test-two (1 39) (exact-integer-nth-root 40 1000000))
  (test-two (2 8) (exact-integer-nth-root 40 5))
  (test-two (23170 22011) (exact-integer-nth-root 536870911 2))
  (test-two (3 0) (exact-integer-log 8 2))
  (test-two (3 3) (exact-integer-log 11 2))
  (test-two (0 0) (exact-integer-log 1 2))
  (test-two (28 268435455) (exact-integer-log 536870911 2))
  (test-two (1 1) (exact-integer-log 536870911 536870910))
  (test-two (0 4) (exact-integer-log 5 6))
  ;; the definitions, for all small arguments
  (test #t
    (let loop ((k 1) (b 2))
      (cond ((> k 300) #t)
            ((> b 20) (loop (+ k 1) 2))
            (else
             (let-values (((s r) (exact-integer-log k b)) ((s2 r2) (exact-integer-nth-root k b)))
               (and (>= r 0) (= k (+ (expt b s) r)) (< k (expt b (+ s 1)))
                    (>= r2 0) (= k (+ (expt s2 b) r2)) (< k (expt (+ s2 1) b))
                    (loop k (+ b 1))))))))
  (test-error (exact-integer-nth-root -1 2))
  (test-error (exact-integer-nth-root 8 0))
  (test-error (exact-integer-nth-root 8.0 2))
  (test-error (exact-integer-log 0 2))
  (test-error (exact-integer-log 8 1))
  (cond-expand
    (full-numeric-tower
     (test #t
       (let loop ((m 2) (b (n "12345678901")))
         (or (> m 12)
             (let ((k (- (expt b m) 1)))
               (let-values (((s r) (exact-integer-nth-root k m))
                            ((s2 r2) (exact-integer-nth-root (+ k 1) m))
                            ((e q) (exact-integer-log k b)))
                 (and (= s (- b 1)) (= r (- k (expt s m))) (= s2 b) (= r2 0)
                      (= e (- m 1)) (= q (- k (expt b e)))
                      (loop (+ m 1) b))))))))
    (else)))

(test-group "rationalize"
  (test 2 (rationalize 3 1))
  (test 0.3333333333333333 (rationalize 0.3 0.1))
  (test '(2 2 3 3) (list (rationalize 3 1 1) (rationalize 3 -1 1) (rationalize 3 1 1 #f #t) (rationalize 3 1 1 #f #f)))
  (test '(-2 -3) (list (rationalize -3 1 1) (rationalize -3 1 1 #t #f)))
  (test '(0 1 -1 0) (list (rationalize 1 1 1) (rationalize 1 1 1 #f #t) (rationalize -1 1 1 #t #f) (rationalize 0 1 1 #f #f)))
  (test '(3 3 3) (list (rationalize 3 0 0) (rationalize 3 0 0 #t #f) (rationalize 3 0 0 #f #t)))
  (test-error (rationalize 3 0 0 #f #f))
  (test 0.3333333333333333 (rationalize 0.3 0.1 0.1))
  (test 0.5 (rationalize 0.5 0.1 0.1))
  (test 3.5 (rationalize 3.5 0.4 0.4))
  (test '(4.0 0.0 0.0) (list (rationalize 5 1 +inf.0) (rationalize 5 +inf.0 1) (rationalize 5.0 +inf.0 +inf.0)))
  (test -4.0 (rationalize -5 +inf.0 1))
  (test #t (nan? (rationalize 1 +nan.0 1)))
  (test-error (rationalize +inf.0 1 1))
  (test-error (rationalize +nan.0 1 1))
  (cond-expand
    (full-numeric-tower
     (test #t (equal? (map n '("1/3" "1/2" "5/2" "-5/2" "3/10"))
                      (list (rationalize (n "3/10") (n "1/10") (n "1/10"))
                            (rationalize (n "1/2") (n "1/2") (n "1/2") #f #f)
                            (rationalize (n "5/2") (n "1/2") (n "1/2") #f #f)
                            (rationalize (n "-5/2") (n "1/2") (n "1/2") #f #f)
                            (rationalize (n "3/10") 0 0))))
     ;; against a search over the denominators
     (test #t
       (let ((search
               (lambda (lo hi lo? hi?)
                 (let loop ((d 1))
                   (let* ((m (ceiling (* lo d))) (m (if (and (not lo?) (= m (* lo d))) (+ m 1) m)) (q (/ m d)))
                     (if (or (< q hi) (and hi? (= q hi))) q (loop (+ d 1))))))))
         (let loop ((a 1) (b 1))
           (cond ((> a 40) #t)
                 ((> b 12) (loop (+ a 1) 1))
                 (else
                  (let* ((x (/ (+ 30 a) 17)) (d1 (/ b 19)) (d2 (/ 1 (+ a b))) (lo (- x d1)) (hi (+ x d2)))
                    (and (= (search lo hi #t #t) (rationalize x d1 d2))
                         (= (search lo hi #f #f) (rationalize x d1 d2 #f #f))
                         (= (search lo hi #t #f) (rationalize x d1 d2 #t #f))
                         (= (search lo hi #f #t) (rationalize x d1 d2 #f #t))
                         (= (- (search lo hi #f #t)) (rationalize (- x) d2 d1 #t #f))
                         (loop a (+ b 1)))))))))
     ;; the two-argument one agrees, where the bounds are inclusive
     (test #t
       (let loop ((a -50))
         (or (> a 50)
             (and (= (rationalize (/ a 7) (/ 1 5)) (rationalize (/ a 7) (/ 1 5) (/ 1 5)))
                  (loop (+ a 1)))))))
    (else
     (test 3.5 (rationalize 3.5 0.5 0.5 #f #f)))))

(test-group "Hyperbolic functions"
  (test '(0 1 0 0 0 0)
    (map (lambda (x) (if (and (exact-integer? x)) x 'inexact))
         (list (sinh 0) (cosh 0) (tanh 0) (asinh 0) (acosh 1) (atanh 0))))
  (test '(+inf.0 -inf.0 +inf.0 +inf.0 1.0 -1.0)
    (list (sinh +inf.0) (sinh -inf.0) (cosh +inf.0) (cosh -inf.0) (tanh +inf.0) (tanh -inf.0)))
  (test-close 1.1752011936438014 (sinh 1))
  (test-close 1.5430806348152437 (cosh 1))
  (test-close 0.7615941559557649 (tanh 1))
  (test-close 0.881373587019543 (asinh 1))
  (test-close 1.3169578969248166 (acosh 2))
  (test-close 0.5493061443340549 (atanh 0.5))
  (test '(-0.0 -0.0 -0.0) (list (sinh -0.0) (tanh -0.0) (asinh -0.0)))
  (test '(+inf.0 -inf.0) (list (atanh 1.0) (atanh -1.0)))
  (test-error (atanh 1))
  (test-error (atanh -1))
  (test #t (let loop ((x -5.0))
             (or (> x 5.0)
                 (and (< (abs (- x (asinh (sinh x)))) 1e-12)
                      (< (abs (- (abs x) (acosh (cosh x)))) 1e-7)
                      (< (abs (- (tanh x) (/ (sinh x) (cosh x)))) 1e-14)
                      (loop (+ x 0.25))))))
  (cond-expand
    (full-numeric-tower
     (let ((r make-rectangular))
       (test-close (r 0.0 0.8414709848078965) (sinh (n "+1.0i")))
       (test-close (r 0.6349639147847361 1.2984575814159773) (sinh (n "1+i")))
       (test-close (r 0.8337300251311491 0.9888977057628651) (cosh (n "1+i")))
       (test-close (r 1.0839233273386946 0.2717525853195118) (tanh (n "1+i")))
       ;; the sides of the branch cuts
       (test-close (r 0.5493061443340549 (/ pi 2)) (atanh (n "2.0+0.0i")))
       (test-close (r 0.5493061443340549 (/ pi -2)) (atanh (n "2.0-0.0i")))
       (test-close (r +inf.0 (/ pi 4)) (atanh (n "1.0+0.0i")))
       (test-close (r +inf.0 (/ pi -4)) (atanh (n "1.0-0.0i")))
       (test-close (r -inf.0 (/ pi 4)) (atanh (n "-1.0+0.0i")))
       (test-close (r -inf.0 (/ pi -4)) (atanh (n "-1.0-0.0i")))
       (test-close (r 0.0 (/ pi 4)) (atanh (n "0.0+1.0i")))
       (test-close (r 0.0 (/ pi -4)) (atanh (n "0.0-1.0i")))
       (test-close (r 0.0 (/ pi 2)) (acosh (n "0.0+0.0i")))
       (test-close (r 0.0 (/ pi -2)) (acosh (n "0.0-0.0i")))
       (test-close (r 0.0 pi) (acosh (n "-1.0+0.0i")))
       (test-close (r 0.0 (- pi)) (acosh (n "-1.0-0.0i")))
       (test-close (r 1.3169578969248166 (/ pi 2)) (asinh (n "0.0+2.0i")))
       (test-close (r -1.3169578969248166 (/ pi 2)) (asinh (n "-0.0+2.0i")))
       ;; signs of zeros, off the branch cuts too
       (for-each
         (lambda (x)
           (test (list x (r x 0.5)) (list x (r (real-part (asinh (r x 0.5))) 0.5)))
           (test (list x (r 0.5 x)) (list x (r 0.5 (imag-part (asinh (r 0.5 x))))))
           (test (list x (r x 0.5)) (list x (r (real-part (atanh (r x 0.5))) 0.5)))
           (test (list x (r 0.5 x)) (list x (r 0.5 (imag-part (atanh (r 0.5 x))))))
           (test (list x (r x 0.5)) (list x (r (real-part (sinh (r x 0.5))) 0.5)))
           (test (list x (r 0.5 x)) (list x (r 0.5 (imag-part (sinh (r 0.5 x))))))
           (test (list x (r x 0.5)) (list x (r (real-part (tanh (r x 0.5))) 0.5)))
           (test (list x (r 0.5 x)) (list x (r 0.5 (imag-part (tanh (r 0.5 x))))))
           (test (list x (r 0.5 x)) (list x (r 0.5 (imag-part (cosh (r 0.5 x))))))
           (test (list x (r 0.5 x)) (list x (r 0.5 (imag-part (acosh (r 1.5 x)))))))
         (list 0.0 -0.0))
       ;; real numbers out of the real domain
       (test-close (r 0.5493061443340549 (/ pi -2)) (atanh 2.0))
       (test-close (r -0.5493061443340549 (/ pi 2)) (atanh -2))
       (test-close (r 1.3169578969248166 pi) (acosh -2.0))
       (test-close (r 0.0 (/ pi 2)) (acosh 0))
       (test-close (r 0.0 (/ pi 2)) (atanh (r 0.0 +inf.0)))
       (test-close (r 5e-201 (/ pi 2)) (atanh (r 1e200 1e200))))
     (let ((values '(-30.0 -3.0 -1.5 -1.0 -0.5 -0.01 0.01 0.5 1.0 1.5 3.0 30.0)) (count 0))
       (define (near? a b) (< (magnitude (- a b)) 1e-12))
       (define (check z)
         (set! count (+ count 1))
         (and (near? (asinh z)
                     (let ((s (sqrt (+ 1 (* z z)))))
                       (if (> (real-part z) 0) (log (+ z s)) (- (log (- s z))))))
              (near? (acosh z) (* 2 (log (+ (sqrt (/ (+ z 1) 2)) (sqrt (/ (- z 1) 2))))))
              (near? (atanh z) (/ (- (log (+ 1 z)) (log (- 1 z))) 2))
              (near? (/ (- (exp z) (exp (- z))) (* 2 (sinh z))) 1)
              (near? (/ (+ (exp z) (exp (- z))) (* 2 (cosh z))) 1)
              (near? (tanh z) (/ (sinh z) (cosh z)))
              (eqv? (acosh (conjugate z)) (conjugate (acosh z)))
              (eqv? (atanh (conjugate z)) (conjugate (atanh z)))))
       (define bad '())
       (for-each (lambda (x) (for-each (lambda (y) (let ((z (make-rectangular x y))) (if (not (check z)) (set! bad (cons z bad))))) values)) values)
       (test '() bad)
       (test 144 count)))
    (else
     (test '(#t #t) (map nan? (list (acosh 0.5) (atanh 2.0)))))))

;;; Tests of the sample implementation
;;;
;;; SPDX-FileCopyrightText: 2026 Peter McGoron
;;; SPDX-License-Identifier: MIT
;;;
;;; Numbers that need the full numerical tower are made of strings, and the tests with them
;;; are apart. [cco]

(define-syntax skip-unless
  (syntax-rules () ((_ test e) (if test e))))

(define-syntax test-approximate
  (syntax-rules ()
    ((_ expected e error) (test #t (let ((x e)) (or (<= (abs (- x expected)) error) x))))
    ((_ name expected e error) (test-approximate expected e error))))

(define signed-zero? #t)

(test-group "exact-integer?"
  (test-assert (exact-integer? 1))
  (test-assert (exact-integer? 0))
  (test-assert (not (exact-integer? 0.0)))
  (test-assert (not (exact-integer? "0.0"))))

(test-group "nan?"
  (test-assert (nan? +nan.0))
  (test-assert (not (nan? +inf.0)))
  (test-assert (not (nan? "NaN"))))

(test-group "nonnegative?"
  (test-assert (nonnegative? 1))
  (test-assert (nonnegative? 0))
  (test-assert (nonnegative? -0.0))
  (test-assert (not (nonnegative? -1)))
  (test-assert (not (nonnegative? +nan.0))))

(test-group "nonpositive?"
  (test-assert (nonpositive? -1))
  (test-assert (nonpositive? 0))
  (test-assert (nonpositive? -0.0))
  (test-assert (not (nonpositive? +1)))
  (test-assert (not (nonpositive? +nan.0))))

(test-group "nonzero?"
  (test-assert (nonzero? -1))
  (test-assert (nonzero? 1))
  (test-assert (not (nonzero? 0)))
  (test-assert (not (nonzero? 0.0)))
  (test-assert (not (nonzero? -0.0)))
  (test-assert (not (nonzero? +nan.0))))

(test-group "sign-negative?"
  (skip-unless
   signed-zero?
   (test-assert (sign-negative? -0.0)))
  (test-assert (not (sign-negative? 0)))
  (test-assert (not (sign-negative? +0.0)))
  (test-assert (sign-negative? -inf.0))
  (test-assert (not (sign-negative? +inf.0)))
  (test-assert (sign-negative? -1))
  (test-assert (not (sign-negative? 1))))

(test-group "ordered? and unordered?"
  (test-assert (ordered? 0 1))
  (test-assert (not (unordered? 0 1)))
  (test-assert (unordered? +nan.0 0))
  (test-assert (not (ordered? +nan.0 0)))
  (test-assert (unordered? 0 +nan.0))
  (test-assert (not (ordered? 0 +nan.0))))

(test-group "!="
  (test-assert (!= 1 2))
  (skip-unless
   signed-zero?
   (test-assert (not (!= -0.0 +0.0))))
  (test-assert (not (!= 0 0)))
  (test-assert (!= 1 1 2))
  (test-assert (not (!= 0.0 -0.0 0.0 0 -0.0)))
  (test-assert (!= 0.0 -0.0 0.0 0 -0.0 1))
  (let ((nan +nan.0))
    (test-assert (not (!= nan nan)))))

(cond-expand
  (full-numeric-tower
   (define (r5rs:real? x) (and (number? x) (eqv? 0 (imag-part x))))

   (define signed-imaginary-zero?
     ;; Some tests discriminate based on the sign of the imaginary
     ;; zero. This is used to skip those tests.
     ;;
     ;; NOTE: This test suite assumes that real inexact zero still has a
     ;; sign.
     (not (eqv? (make-rectangular 0.0 0.0)
                (make-rectangular 0.0 -0.0))))

   (define exact-complex-numbers?
     (exact? (n "1+2i")))

   (define mixed-exactness-complex-numbers?
     (let ((z (n "1+2.0i")))
       (and (exact? (real-part z))
            (inexact? (imag-part z)))))

   (define signed-zero?
     (not (eqv? -0.0 +0.0)))

   (define needs-strict-definition?
     (cond
       ((not (r5rs:real? (n "0.0+0.0i"))) #f)    ; Already stricter definition
       (signed-imaginary-zero? #t)
       ((exact? (imag-part 0.0)) #t)
       (else #f)))


   (test-group "real?"
     (test-assert (real? 1.0))
     (skip-unless (not (memq 'chicken (features)))
                  (test-assert (real? (n "1.0+0i"))))
     (skip-unless needs-strict-definition?
                  (test-assert (not (real? (n "1.0+0.0i")))))
     (skip-unless needs-strict-definition?
                  (test-assert (not (real? (n "1.0-0.0i"))))))

   (test-group "rational?"
     (test-assert (rational? (n "1/2")))
     (test-assert (rational? (n "1/2+0i")))
     (test-assert (rational? 0.5))
     (skip-unless needs-strict-definition?
       (test-assert (not (rational? (n "0.5+0.0i")))))
     (skip-unless needs-strict-definition?
       (test-assert (not (rational? (n "0.5-0.0i"))))))

   (test-group "integer?"
     (test-assert (integer? 1.0))
     (test-assert (integer? 1))
     (test-assert (integer? (n "1+0i")))
     (test-assert (integer? (n "1-0i")))
     (skip-unless needs-strict-definition?
       (test-assert (not (integer? (n "1+0.0i")))))
     (skip-unless needs-strict-definition?
       (test-assert (not (integer? (n "1-0.0i"))))))

   (test-group "rationalize"
     (test-eqv 0 (rationalize 1 1))
     ;; From the Gauche test suite
     (test-eqv (n "1/3") (rationalize (n "3/10") (n "1/10") (n "1/10") #f #f))
     (test-eqv (n "2/3") (rationalize (n "24/35") (n "4/35") (n "4/35") #f #f))
     (test-eqv 1 (rationalize 1 (n "1/2")))
     (test-eqv 2 (rationalize 5 3))
     (test-eqv 0 (rationalize 1 3))
     (test-eqv -1 (rationalize -1 (n "1/2")))
     (test-eqv -2 (rationalize -5 3))
     (test-eqv 0 (rationalize -1 3))
     (test-assert (exact? (rationalize (n "1/2") (n "1/3"))))
     (test-assert (inexact? (rationalize 0.5 (n "1/3"))))
     (test-assert (inexact? (rationalize (n "1/2") 0.1)))
     (test-assert (inexact? (rationalize 0.5 0.1)))
     (test-eqv (n "53/10") (rationalize (n "5967269506265907/1125899906842624")
                                  (expt 2 -51)
                                  (expt 2 -51)
                                  #f
                                  #f)))

   (test-group "round-away"
     (test-eqv +inf.0 (round-away +inf.0))
     (test-eqv -inf.0 (round-away -inf.0))
     (test-assert (nan? (round-away +nan.0)))
     (test-approximate 4.0
                       (round-away 3.5)
                       1e-6)
     (test-approximate 3.0
                       (round-away 2.5)
                       1e-6)
     (test-approximate 3.0
                       (round-away 2.6)
                       1e-6)
     (test-approximate 2.0
                       (round-away 2.4)
                       1e-6)
     (test-eqv 3 (round-away (n "5/2")))
     (test-approximate -4.0
                       (round-away -3.5)
                       1e-6)
     (test-approximate -3.0
                       (round-away -2.5)
                       1e-6))

   (test-group "conjugate"
     (test-eqv 1 (conjugate 1))
     (test-eqv -1 (conjugate -1))
     (test-eqv (n "1-2i") (conjugate (n "1+2i")))
     (skip-unless signed-imaginary-zero?
       (test-eqv -0.0 (imag-part (conjugate (n "1.0+0.0i")))))
     (test-eqv (n "+i") (conjugate (n "-i"))))

   (test-group "sinh"
     (test-eqv "(sinh 0)" 0 (sinh 0))
     (test-eqv "(sinh 0.0)" 0.0 (sinh 0.0))
     (test-eqv "(sinh -0.0)" -0.0 (sinh -0.0))
     (test-eqv "(sinh +inf.0)" +inf.0 (sinh +inf.0))
     (test-eqv "(sinh -inf.0)" -inf.0 (sinh -inf.0))
     (test-eqv "(sinh 1e-30+1e-40i)"
               (n "1e-30+1e-40i")
               (sinh (n "1e-30+1e-40i")))
     (test-approximate (/ (- (exp 1) (exp -1)) 2)
                       (sinh 1)
                       1e-6))

   (test-group "cosh"
     (test-eqv "(cosh 0)" 1 (cosh 0))
     (test-eqv "(cosh +inf.0)" +inf.0 (cosh +inf.0))
     (test-eqv "(cosh -inf.0)" +inf.0 (cosh -inf.0))
     (let ((v (cosh (n "+i"))))
       (test-assert "(imag-part (cosh +i))" (= (imag-part v) 0))
       (test-approximate "(real-part (cosh +i))" .5403023058681398 (real-part v) 1e-6))
     (test-approximate "(cosh 1)"
                       (/ (+ (exp 1) (exp -1)) 2)
                       (cosh 1)
                       1e-6))

   (test-group "tanh"
     (test-eqv 0 (tanh 0))
     (test-eqv "(tanh 0.0)" 0.0 (tanh 0.0))
     (test-eqv "(tanh -0.0)" -0.0 (tanh -0.0))
     (test-eqv "(tanh +inf.0)" 1.0 (tanh +inf.0))
     (test-eqv "(tanh -inf.0)" -1.0 (tanh -inf.0))
     (test-eqv "(tanh 1e-30+1e-40i)"
               (n "1e-30+1e-40i")
               (tanh (n "1e-30+1e-40i")))
     (test-assert "(tanh 300+20i)" (nonzero? (imag-part (tanh (n "300+20i")))))
     (test-assert (rational? (imag-part (tanh (n "266.42844752772896+1.3482698511467367e308i")))))
     (test-approximate (/ (sinh 10) (cosh 10))
                       (tanh 10)
                       1e-6))

   (define (naive-atanh z)
     (/ (- (log (+ 1 z)) (log (- 1 z)))
        2))

   (define (test-approximate/special expect actual error)
     (cond
       ((and (not exact-complex-numbers?) (zero? expect))
        (test-assert (zero? actual)))
       ((eqv? expect +0.0)
        (test-assert (or (eqv? actual 0.0)
                         (eqv? actual 0))))
       ((eqv? expect -0.0)
        (test-assert (eqv? actual -0.0)))
       ((infinite? expect)
        (test-eqv expect actual))
       ((nan? expect)
        (test-assert (nan? actual)))
       (else (test-approximate expect actual error))))

   (define (test-real-and-imag z-expect z-actual)
     (test-approximate/special (real-part z-expect)
                               (real-part z-actual)
                               1e-6)
     (test-approximate/special (imag-part z-expect)
                               (imag-part z-actual)
                               1e-6))

   (test-group "atanh"
     ;; In Kahan’s version for unsigned zero, the returned value is the
     ;; value that is approached counter-clockwise.
     (test-eqv 0 (atanh 0))
     (test-group "(atanh 1.0+0.0i)"
       (test-real-and-imag (if signed-imaginary-zero?
                               (n "+inf.0+.7853981633974483i")
                               (n "+inf.0-.7853981633974483i"))
                           (atanh (n "1.0+0.0i"))))
     (test-group "(atanh 1.0-0.0i)"
       (test-real-and-imag (n "+inf.0-.7853981633974483i")
                           (atanh (n "1.0-0.0i"))))
     (test-group "(atanh -1.0+0.0i)"
       (test-real-and-imag (n "-inf.0+.7853981633974483i")
                           (atanh (n "-1.0+0.0i"))))
     (test-group "(atanh -1.0-0.0i)"
       (test-real-and-imag (if signed-imaginary-zero?
                               (n "-inf.0-.7853981633974483i")
                               (n "-inf.0+.7853981633974483i"))
                           (atanh (n "-1.0-0.0i"))))
     (test-group "(atanh 2.0+0.0i)"
       (test-real-and-imag (if signed-imaginary-zero?
                               (n ".5493061443340549+1.5707963267948966i")
                               (n ".5493061443340549-1.5707963267948966i"))
                           (atanh (n "2.0+0.0i"))))
     (test-group "(atanh 2.0-0.0i)"
       (test-real-and-imag (n ".5493061443340549-1.5707963267948966i")
                           (atanh (n "2.0-0.0i"))))
     (test-group "(atanh 0.0+1.0i)"
       (test-real-and-imag (n "0.0+0.7853981633974483i")
                           (atanh (n "0.0+1.0i"))))
     (test-group "(atanh 0.0-1.0i)"
       (test-real-and-imag (n "0.0-.7853981633974483i")
                           (atanh (n "0.0-1.0i"))))
     (test-approximate "(atanh 0.5)"
                       (naive-atanh 0.5)
                       (atanh 0.5)
                       1e-6)
     (test-approximate "(atanh 0.99)"
                       (naive-atanh 0.99)
                       (atanh 0.99)
                       1e-6)
     (let ((w (atanh (n "0-1.0i"))))
       (skip-unless mixed-exactness-complex-numbers?
         (test-eqv 0 (real-part w)))
       (test-approximate -.7853981633974483
                         (imag-part w)
                         1e-6))
     (test-group "(atanh 2.0)"
       (test-real-and-imag (naive-atanh 2.0)
                           (atanh 2.0)))
     (test-group "(atanh 5+10i)"
       (test-real-and-imag (n ".03976617365742184+1.490839765215787i")
                           (atanh (n "5+10i")))))

   (test-group "acosh"
     (test-eqv 0 (acosh 1))
     (test-group "(acosh 1.0+0.0i)"
       (test-real-and-imag (n "0.0+0.0i")
                           (acosh (n "1.0+0.0i"))))
     (test-group "(acosh 1.0-0.0i)"
       (test-real-and-imag (if signed-imaginary-zero?
                               (n "0.0-0.0i")
                               (n "0.0+0.0i"))
                           (acosh (n "1.0-0.0i"))))
     (test-group "(acosh 0.0+0.0i)"
       (test-real-and-imag (n "0.+1.5707963267948966i")
                           (acosh (n "0.0+0.0i"))))
     (test-group "(acosh 0.0-0.0i)"
       (test-real-and-imag (if signed-imaginary-zero?
                               (n "0.-1.5707963267948966i")
                               (n "0.+1.5707963267948966i"))
                           (acosh (n "0.0-0.0i"))))
     (test-group "(acosh 1.0+inf.0i)"
       (test-real-and-imag (n "+inf.0+1.5707963267948966i")
                           (acosh (n "1.0+inf.0i"))))
     (test-group "(acosh -inf.0+1.0i)"
       (test-real-and-imag (n "+inf.0+3.141592653589793i")
                           (acosh (n "-inf.0+1.0i"))))
     (test-group "(acosh +inf.0+1.0i)"
       (test-real-and-imag (n "+inf.0+3.141592653589793i")
                           (acosh (n "-inf.0+1.0i"))))
     (test-group "(acosh -1+0.0i)"
       (test-real-and-imag (n "0.0+3.141592653589793i")
                           (acosh (n "-1+0.0i"))))
     (test-group "(acosh -1-0.0i)"
       (test-real-and-imag (if signed-imaginary-zero?
                               (n "0.0-3.141592653589793i")
                               (n "0.0+3.141592653589793i"))
                           (acosh (n "-1-0.0i"))))
     (test-group "(acosh 3+4i)"
       (test-real-and-imag (n "2.305509031243477+.9368124611557198i")
                           (acosh (n "3+4i")))))

   (define (naive-asinh z)
     (log (+ z (sqrt (+ 1 (square z))))))

   (test-group "asinh"
     (test-eqv 0 (asinh 0))
     (test-group "(asinh 0.0+2.0i)"
       (test-real-and-imag (n "1.3169578969248166+1.5707963267948966i")
                           (asinh (n "0.0+2.0i"))))
     (test-group "(asinh -0.0+2.0i)"
       (let ((input (make-rectangular -0.0 2.0)))
         (test-real-and-imag (n "-1.3169578969248166+1.5707963267948966i")
                             (asinh input))))
     (test-group "(asinh 0.0-2.0i)"
       (test-real-and-imag (n "1.3169578969248166-1.5707963267948966i")
                           (asinh (n "0.0-2.0i"))))
     (test-group "(asinh -0.0-2.0i)"
       (let ((input (make-rectangular -0.0 -2.0)))
         (test-real-and-imag (n "-1.3169578969248166-1.5707963267948966i")
                             (asinh input))))
     (test-group "(asinh +inf.0+2.0i)"
       (test-real-and-imag (n "+inf.0+0.0i")
                           (asinh (n "+inf.0+2.0i"))))
     (test-group "(asinh +inf.0+inf.0i)"
       (test-real-and-imag (n "+inf.0+0.7853981633974483i")
                           (asinh (n "+inf.0+inf.0i"))))
     (test-group "(asinh 2.0+nan.0i)"
       (test-real-and-imag (make-rectangular +nan.0 +nan.0)
                           (asinh (make-rectangular 2.0 +nan.0))))
     (test-group "(asinh +i)"
       (test-real-and-imag (n "+1.5707963267948966i")
                           (asinh (n "+i"))))
     (test-group "(asinh 5)"
       (test-approximate (naive-asinh 5)
                         (asinh 5)
                         1e-6))
     (test-group "(asinh 1+2i)"
       (test-real-and-imag (naive-asinh (n "1+2i"))
                           (asinh (n "1+2i")))))

   (test-group "exact integer nth root"
     (let-values (((e i) (exact-integer-nth-root 40 3)))
       (test-equal 3 e)
       (let ((expected (- 40 27)))
         (test-equal expected i))))

   (test-group "exact integer log"
     (let-values (((e i) (exact-integer-log 8 2)))
       (test-equal 3 e)
       (test-equal 0 i))
     (let-values (((e i) (exact-integer-log 11 2)))
       (test-equal 3 e)
       (test-equal 3 i))))
  (else))

(test-end)
