;;; SRFI 278: Supplemental Numerics
;;;
;;; Written for SKINT from the published text of the SRFI; the inverse hyperbolic
;;; functions of complex numbers follow the paper by W. Kahan it refers to. [cco]
;;;
;;; Without the full numerical tower, there are no complex numbers, so acosh and
;;; atanh are NaN for the real numbers they give a complex number for with it;
;;; the results that are ratios are inexact; and exact integers are fixnums.
;;;
;;; With the tower, the parts of a complex number are both exact or both inexact.
;;; So (real-part +1.0i) is 0.0, and imaginary? is #t for exact numbers only. The
;;; recommendations of the SRFI for arithmetic on numbers of mixed exactness are
;;; about the standard procedures, which are not in this library.
;;;
;;; sign-negative? is #f for any NaN.

(define-library (srfi 278)
  (import (rename (except (scheme base) real?)
            (rational? base:rational?) (integer? base:integer?)
            (exact-integer? base:exact-integer?) (rationalize base:rationalize))
          (rename (scheme inexact) (nan? base:nan?))
          (scheme complex) (scheme case-lambda)
          (only (srfi 144) flsinh flcosh fltanh flasinh flacosh flatanh
                fllog1+ flcopysign))
  (export conjugate round-away imaginary? real? rational? integer? exact-integer?
          rationalize exact-integer-nth-root exact-integer-log nan?
          ordered? unordered? != sign-negative? nonnegative? nonpositive? nonzero?
          sinh cosh tanh asinh acosh atanh)

(begin

;;; Predicates

(define (exact-integer? obj) (and (number? obj) (base:exact-integer? obj)))
(define (nan? obj) (and (number? obj) (base:nan? obj)))

(define (imaginary? obj) (and (complex? obj) (eqv? (real-part obj) 0)))
(define (real? obj) (and (complex? obj) (eqv? (imag-part obj) 0)))
(define (rational? obj) (and (real? obj) (base:rational? obj)))
(define (integer? obj) (and (real? obj) (base:integer? obj)))

(define (sign-negative? x) (or (< x 0) (eqv? x -0.0)))

(define (ordered? x1 x2) (not (unordered? x1 x2)))
(define (unordered? x1 x2)
  (check-real 'unordered? x1)
  (check-real 'unordered? x2)
  (or (nan? x1) (nan? x2)))

(define (!= z1 z2 . rest)
  (let ((l (cons z1 (cons z2 rest))))
    (and (not (apply = l))
         (let loop ((l l))
           (or (null? l) (and (not (nan? (car l))) (loop (cdr l))))))))

(define (nonnegative? x) (>= x 0))
(define (nonpositive? x) (<= x 0))
(define (nonzero? z) (!= z 0))

(define (check-real who x)
  (unless (real? x) (error "not a real number in" who x)))

(define (check-integer who k least)
  (unless (and (exact-integer? k) (>= k least))
    (error "not an exact integer in the range of" who k)))

;;; Rounding and conversion

(define (conjugate z)
  (if (real? z)
      z
      (make-rectangular (real-part z) (- (imag-part z)))))

(define (round-away x)
  (check-real 'round-away x)
  (let ((t (truncate x)))
    (cond ((>= (* 2 (abs (- x t))) 1) (if (negative? x) (- t 1) (+ t 1)))
          (else t)))) ; also if x is an infinity or a NaN

;; The simplest rational between lo and hi, where 0 <= lo; hi is #f if there is no
;; upper bound. lo? and hi? tell if the bounds are in the interval.
(define (simplest lo hi lo? hi?)
  (if (and hi (>= lo hi))
      lo
      (let* ((fl (floor lo))
             (n (if (and lo? (= fl lo)) fl (+ fl 1))))
        (if (or (not hi) (< n hi) (and hi? (= n hi)))
            n
            (+ fl (/ 1 (simplest (/ 1 (- hi fl))
                                 (if (= lo fl) #f (/ 1 (- lo fl)))
                                 hi? lo?)))))))

;; lo is #f if there is no lower bound
(define (simplest/signed lo hi lo? hi?)
  (cond ((and (or (not lo) (< lo 0) (and lo? (= lo 0)))
              (or (not hi) (> hi 0) (and hi? (= hi 0))))
         0)
        ((and lo (>= lo 0)) (simplest lo hi lo? hi?))
        (else (- (simplest (- hi) (and lo (- lo)) hi? lo?)))))

;; What an inexact number is computed as: with the tower, the bounds are exact.
(define (number->bound x)
  (cond-expand (full-numeric-tower (exact x)) (else x)))

(define (rationalize/bounds x lower upper lo? hi?)
  (for-each (lambda (x) (check-real 'rationalize x)) (list x lower upper))
  (unless (finite? x) (error "rationalize: not a finite number" x))
  (if (or (nan? lower) (nan? upper))
      +nan.0
      (let* ((x* (number->bound x))
             (lo (and (finite? lower) (- x* (abs (number->bound lower)))))
             (hi (and (finite? upper) (+ x* (abs (number->bound upper)))))
             (r (cond ((not (and lo hi (= lo hi))) (simplest/signed lo hi lo? hi?))
                      ((or lo? hi?) x*)
                      (else (error "rationalize: empty interval" x lower upper)))))
        (if (and (exact? x) (exact? lower) (exact? upper)) r (inexact r)))))

(define rationalize
  (case-lambda
    ((x y) (base:rationalize x y))
    ((x lower upper) (rationalize/bounds x lower upper #t #t))
    ((x lower upper lo? hi?) (rationalize/bounds x lower upper lo? hi?))))

;;; Exact integers; no intermediate result is greater than k, or than n times
;;; twice the root, so that fixnums are enough if k is one

;; s and the quotient of k by the s-th power of b
(define (integer-log k b)
  (cond ((< k b) (values 0 k))
        ((> b (quotient k b)) (values 1 (quotient k b)))
        (else
         (let-values (((s q) (integer-log k (* b b))))
           (if (< q b)
               (values (* 2 s) q)
               (values (+ (* 2 s) 1) (quotient q b)))))))

(define (exact-integer-log k b)
  (check-integer 'exact-integer-log k 1)
  (check-integer 'exact-integer-log b 2)
  (let-values (((s q) (integer-log k b)))
    (values s (- k (expt b s)))))

(define (exact-integer-nth-root k n)
  ;; the quotient of k by s to the power of m
  (define (divide k s m)
    (if (or (= m 0) (= k 0)) k (divide (quotient k s) s (- m 1))))
  (define (root)
    (let-values (((e q) (integer-log k 2)))
      (if (> n e)
          1
          ;; Newton's method, from a power of two that is not less than the root
          (let loop ((s (expt 2 (+ (quotient e n) 1))))
            (let ((t (quotient (+ (* (- n 1) s) (divide k s (- n 1))) n)))
              (if (< t s) (loop t) s))))))
  (check-integer 'exact-integer-nth-root k 0)
  (check-integer 'exact-integer-nth-root n 1)
  (if (or (< k 2) (= n 1))
      (values k 0)
      (let ((s (root)))
        (values s (- k (expt s n))))))

;;; Hyperbolic functions

;; i*z and -i*z: the parts only change places and signs
(define (i* z) (make-rectangular (- (imag-part z)) (real-part z)))
(define (-i* z) (make-rectangular (imag-part z) (- (real-part z))))

(define (sinh z)
  (cond ((eqv? z 0) 0)
        ((real? z) (flsinh (inexact z)))
        (else (-i* (sin (i* z))))))

(define (cosh z)
  (cond ((eqv? z 0) 1)
        ((real? z) (flcosh (inexact z)))
        (else (cos (i* z)))))

(define (tanh z)
  (cond ((eqv? z 0) 0)
        ((real? z) (fltanh (inexact z)))
        (else (-i* (tan (i* z))))))

;; the parts of the result have the signs of the parts of z; asin does not always
;; keep the sign of a zero
(define (asinh z)
  (cond ((eqv? z 0) 0)
        ((real? z) (flasinh (inexact z)))
        (else
         (let* ((z (inexact z)) (w (-i* (asin (i* z)))))
           (make-rectangular (flcopysign (real-part w) (real-part z))
                             (flcopysign (imag-part w) (imag-part z)))))))

(define (acosh z)
  (cond ((eqv? z 1) 0)
        ((not (real? z))
         (complex-acosh (inexact (real-part z)) (inexact (imag-part z))))
        (else
         (let ((x (inexact z)))
           (cond-expand
             (full-numeric-tower
              (if (< x 1.0) (complex-acosh x 0.0) (flacosh x)))
             (else (flacosh x)))))))

(define (atanh z)
  (cond ((eqv? z 0) 0)
        ((or (eqv? z 1) (eqv? z -1)) (error "atanh: not defined for" z))
        ((not (real? z))
         (complex-atanh (inexact (real-part z)) (inexact (imag-part z))))
        (else
         (let ((x (inexact z)))
           (cond-expand
             (full-numeric-tower
              ;; the sides of the branch cuts that they are continuous with
              (cond ((> x 1.0) (complex-atanh x -0.0))
                    ((< x -1.0) (complex-atanh x 0.0))
                    (else (flatanh x))))
             (else (flatanh x)))))))

(cond-expand
  (full-numeric-tower

   (define pi/2 (acos 0.0))
   (define huge 1e150)

   (define (complex-acosh x y)
     (let ((s1 (inexact-sqrt (- x 1.0) y)) (s2 (inexact-sqrt (+ x 1.0) y)))
       (let ((a1 (real-part s1)) (b1 (imag-part s1))
             (a2 (real-part s2)) (b2 (imag-part s2)))
         (make-rectangular (flasinh (+ (* a1 a2) (* b1 b2)))
                           (* 2.0 (atan b1 a2))))))

   (define (inexact-sqrt x y) (sqrt (make-rectangular x y)))

   ;; computed for the right half-plane and the conjugate of z
   (define (complex-atanh x y)
     (let* ((sign (flcopysign 1.0 x)) (x (abs x)) (y (- (* sign y))) (ay (abs y)))
       (define (result re im) (make-rectangular (* sign re) (- (* sign im))))
       (cond ((or (> x huge) (> ay huge))
              ;; the real part is that of 1/z
              (result (cond ((or (infinite? x) (infinite? ay)) 0.0)
                            ((> x ay) (let ((r (/ ay x))) (/ 1.0 x (+ 1.0 (* r r)))))
                            (else (let ((r (/ x ay))) (/ r ay (+ 1.0 (* r r))))))
                      (flcopysign pi/2 y)))
             ((= x 1.0)
              (result (if (= ay 0.0)
                          +inf.0
                          (log (/ (sqrt (sqrt (+ 4.0 (* y y)))) (sqrt ay))))
                      (flcopysign (/ (+ pi/2 (atan (/ ay 2.0))) 2.0) y)))
             (else
              (let ((d (- 1.0 x)))
                (result (/ (fllog1+ (/ (* 4.0 x) (+ (* d d) (* y y)))) 4.0)
                        (/ (atan (* 2.0 y) (- (* d (+ 1.0 x)) (* y y))) 2.0))))))))
  (else))

))
