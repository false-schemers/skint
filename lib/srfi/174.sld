;;; SRFI 174: POSIX Timespecs
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; What the SRFI asks an implementation to document:
;;;
;;; A timespec is a record of a type of its own.
;;;
;;; With the full numerical tower, both components are exact integers, and there
;;; is no minimum or maximum for the seconds.
;;;
;;; Without it, exact integers are fixnums, which hold neither the range the SRFI
;;; asks for nor all nanoseconds. There, either component can also be an inexact
;;; integer, such as 1577836800.0, as in the time objects of (srfi 19). Seconds
;;; are precise from -9007199254740992.0 to 9007199254740992.0 (2^53).
;;; inexact->timespec gives exact components where they fit.
;;;
;;; If seconds are negative, nanoseconds go further back: (timespec -1 500000000)
;;; is a second and a half before the epoch. So no timespec is between -1 and 0
;;; seconds; inexact->timespec gives the nearest of the two for such numbers.

(define-library (srfi 174)
  (import (scheme base) (scheme inexact))
  (export timespec timespec? timespec-seconds timespec-nanoseconds
          inexact->timespec timespec->inexact
          timespec=? timespec<? timespec-hash)

(begin

(define-record-type <timespec>
  (make-timespec seconds nanoseconds)
  timespec?
  (seconds timespec-seconds)
  (nanoseconds timespec-nanoseconds))

(cond-expand
  (full-numeric-tower
   (define (component? obj)
     (and (number? obj) (exact-integer? obj)))
   ;; the component for an inexact integer
   (define (integer->component x) (exact x)))
  (else
   (define (component? obj)
     (and (number? obj) (or (exact-integer? obj) (and (finite? obj) (integer? obj)))))
   (define (integer->component x)
     (if (< -536870912.0 x 536870911.0) (exact x) x))))

(define (timespec seconds nanoseconds)
  (unless (component? seconds)
    (error "timespec: seconds are not an integer" seconds))
  (unless (and (component? nanoseconds) (<= 0 nanoseconds) (< nanoseconds 1e9))
    (error "timespec: nanoseconds are not an integer from 0 to 999999999" nanoseconds))
  (make-timespec seconds nanoseconds))

(define (inexact->timespec x)
  (let ((x (inexact x)))
    (unless (finite? x) (error "inexact->timespec: not a finite number" x))
    (if (< -1.0 x 0.0)
        (make-timespec (if (< x -0.5) -1 0) 0)
        (let* ((a (abs x))
               (s (floor a))
               (n (round (* (- a s) 1e9)))
               (carry? (>= n 1e9))
               (s (if carry? (+ s 1.0) s)))
          (make-timespec (integer->component (if (< x 0.0) (- s) s))
                         (if carry? 0 (integer->component n)))))))

(define (timespec->inexact t)
  (let ((s (inexact (timespec-seconds t)))
        (fraction (/ (inexact (timespec-nanoseconds t)) 1e9)))
    (if (< s 0.0) (- s fraction) (+ s fraction))))

(define (timespec=? t1 t2)
  (and (= (timespec-seconds t1) (timespec-seconds t2))
       (= (timespec-nanoseconds t1) (timespec-nanoseconds t2))))

(define (timespec<? t1 t2)
  (let ((s1 (timespec-seconds t1)) (s2 (timespec-seconds t2))
        (n1 (timespec-nanoseconds t1)) (n2 (timespec-nanoseconds t2)))
    (cond ((< s1 s2) #t)
          ((> s1 s2) #f)
          ((negative? s1) (> n1 n2))
          (else (< n1 n2)))))

;; Everything here fits a fixnum. Equal timespecs have equal hash codes, also if
;; one has exact components and the other has inexact ones.
(define (timespec-hash t)
  (let ((s (modulo (timespec-seconds t) 16777213))
        (n (modulo (timespec-nanoseconds t) 16777213)))
    (exact (modulo (+ (* s 31) n) 16777213))))

))
