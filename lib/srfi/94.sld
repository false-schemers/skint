;;; SRFI 94: Type-Restricted Numerical Functions
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; The library also exports the names of (scheme base), (scheme inexact) and
;;; (scheme complex) that the SRFI changes: abs, quotient, remainder, modulo, atan,
;;; make-rectangular and make-polar. A program has to take them from one place only:
;;; (import (except (scheme base) abs quotient remainder modulo) (srfi 94)).
;;;
;;; Here a NaN is not a real number, as the SRFI says, and infinities are. So a
;;; real-only procedure signals an error for a NaN, and where it would return one:
;;; (real-sin +inf.0). Checking the result also finds the arguments that have no real
;;; one; without the full numeric tower the result is a NaN then, and not a complex
;;; number.

(define-library (srfi 94)
  (import
    (rename (scheme base)
      (abs r7:abs) (quotient r7:quotient) (remainder r7:remainder) (modulo r7:modulo))
    (rename (scheme inexact) (atan r7:atan))
    (rename (scheme complex)
      (make-rectangular r7:make-rectangular) (make-polar r7:make-polar)))
  (export
    real-exp real-ln real-log real-sin real-cos real-tan real-asin real-acos real-atan
    atan real-sqrt integer-sqrt integer-log integer-expt real-expt quo rem mod ln
    make-rectangular make-polar abs quotient remainder modulo)

(begin

(define (type-error name . args)
  (apply error
    (string-append (symbol->string name) ": argument or result is not in the domain")
    args))

(define (real-number? obj)
  (and (real? obj) (not (nan? obj))))

(define (natural? obj)
  (and (exact-integer? obj) (>= obj 0)))

(define (real-only name proc)
  (lambda (x)
    (let ((r (and (real-number? x) (proc x))))
      (if (real-number? r) r (type-error name x)))))

(define (real-only2 name proc)
  (lambda (x1 x2)
    (let ((r (and (real-number? x1) (real-number? x2) (proc x1 x2))))
      (if (real-number? r) r (type-error name x1 x2)))))

(define ln log)

(define abs (real-only 'abs r7:abs))
(define real-exp (real-only 'real-exp exp))
(define real-ln (real-only 'real-ln log))
(define real-sin (real-only 'real-sin sin))
(define real-cos (real-only 'real-cos cos))
(define real-tan (real-only 'real-tan tan))
(define real-asin (real-only 'real-asin asin))
(define real-acos (real-only 'real-acos acos))
(define real-sqrt (real-only 'real-sqrt sqrt))

(define atan2 (real-only2 'atan r7:atan))
(define real-atan1 (real-only 'real-atan r7:atan))
(define real-atan2 (real-only2 'real-atan r7:atan))

(define (atan y . rest)
  (if (null? rest) (r7:atan y) (apply atan2 y rest)))

;; the second argument is allowed by the implementation in the SRFI
(define (real-atan y . rest)
  (if (null? rest) (real-atan1 y) (apply real-atan2 y rest)))

;; logarithm of x to the base y; the quotient that defines it is infinite for the base 1
(define real-log
  (real-only2 'real-log
    (lambda (y x) (if (= y 1) (/ (log x) 0.0) (log x y)))))

(define real-expt
  (real-only2 'real-expt
    (lambda (x1 x2)
      (cond ((not (= x1 0)) (expt x1 x2))
            ((> x2 0) (expt x1 x2))
            ((= x2 0) (if (exact? x1) (expt x1 x2) 1.0))
            (else #f)))))

(define (integer-sqrt n)
  (if (natural? n)
      (let-values (((s r) (exact-integer-sqrt n))) s)
      (type-error 'integer-sqrt n)))

;; the number of times k2 can be divided by k1; there is no limit to it for 1
(define (integer-log k1 k2)
  (define (divide b k) ; => their number for b, and what remains of k
    (if (< k b)
        (values 0 k)
        (let-values (((n q) (divide (* b b) k)))
          (if (< q b)
              (values (* 2 n) q)
              (values (+ (* 2 n) 1) (r7:quotient q b))))))
  (if (and (natural? k1) (natural? k2) (> k1 1) (> k2 0))
      (let-values (((n q) (divide k1 k2))) n)
      (type-error 'integer-log k1 k2)))

(define (integer-expt n1 n2)
  (let ((r (and (exact-integer? n1)
                (exact-integer? n2)
                (or (>= n2 0) (= n1 1) (= n1 -1))
                (expt n1 n2))))
    (if (exact-integer? r) r (type-error 'integer-expt n1 n2))))

(define (integer-only2 name proc)
  (lambda (n1 n2)
    (if (and (exact-integer? n1) (exact-integer? n2) (not (= n2 0)))
        (proc n1 n2)
        (type-error name n1 n2))))

(define quotient (integer-only2 'quotient r7:quotient))
(define remainder (integer-only2 'remainder r7:remainder))
(define modulo (integer-only2 'modulo r7:modulo))

;; inexact results are rounded in the same places as those shown in the SRFI
(define quo
  (real-only2 'quo (lambda (x1 x2) (truncate (/ x1 x2)))))
(define rem
  (real-only2 'rem (lambda (x1 x2) (- x1 (* x2 (truncate (/ x1 x2)))))))
(define mod
  (real-only2 'mod (lambda (x1 x2) (- x1 (* x2 (floor (/ x1 x2)))))))

(define (make-rectangular x1 x2)
  (if (and (real-number? x1) (real-number? x2))
      (r7:make-rectangular x1 x2)
      (type-error 'make-rectangular x1 x2)))

(define (make-polar x3 x4)
  (if (and (real-number? x3) (real-number? x4))
      (r7:make-polar x3 x4)
      (type-error 'make-polar x3 x4)))

))
