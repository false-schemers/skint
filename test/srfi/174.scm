;;; Tests for SRFI 174 [cco]
;;;
;;; 2^29 and above are written as inexact numbers, for these are not fixnums.

(import (scheme base) (scheme inexact) (srfi 174))
(include "test.scm")

(test-begin "srfi-174")

;; an integer out of the fixnum range, exact if the build can have it
(define (big x) (cond-expand (full-numeric-tower (exact x)) (else x)))

(define (parts t) (list (timespec-seconds t) (timespec-nanoseconds t)))

(test-group "Constructor and accessors"
  (define t (timespec 1 2))
  (test-assert (timespec? t))
  (test-not (timespec? '(1 . 2)))
  (test-not (timespec? 1))
  (test '(1 2) (parts t))
  (test '(-1 0) (parts (timespec -1 0)))
  (test (list (big 1577836800.0) (big 999999999.0))
    (parts (timespec (big 1577836800.0) (big 999999999.0))))
  ;; the minimum range of seconds: -2^39 to 2^39
  (test (big 549755813887.0) (timespec-seconds (timespec (big 549755813887.0) 0)))
  (test (big -549755813888.0) (timespec-seconds (timespec (big -549755813888.0) 0)))
  (test-error (timespec 1 -1))
  (test-error (timespec 1 (big 1e9)))
  (test-error (timespec 1.5 0))
  (test-error (timespec 1 1.5))
  (test-error (timespec 'a 0))
  (test-error (timespec 0 "0"))
  (test-error (timespec +inf.0 0))
  (test-error (timespec 0 +nan.0))
  (test-error (timespec-seconds '(1 . 2)))
  (cond-expand
    (full-numeric-tower
     (test-error (timespec 1.0 0))
     (test-error (timespec 1 0.0)))
    (else
     (test '(1.0 0.0) (parts (timespec 1.0 0.0))))))

(test-group "Inexact numbers"
  (test '(0 0) (parts (inexact->timespec 0.0)))
  (test '(1 500000000) (parts (inexact->timespec 1.5)))
  (test '(-1 500000000) (parts (inexact->timespec -1.5)))
  (test '(-3 0) (parts (inexact->timespec -3.0)))
  (test (list 0 (big 750000000.0)) (parts (inexact->timespec 0.75)))
  (test '(2 0) (parts (inexact->timespec 1.9999999999)))
  (test '(-2 0) (parts (inexact->timespec -1.9999999999)))
  (test (list (big 1577836800.0) 250000000) (parts (inexact->timespec 1577836800.25)))
  (test (list (big -549755813888.0) 0) (parts (inexact->timespec -549755813888.0)))
  ;; nothing is between -1 and 0
  (test '(0 0) (parts (inexact->timespec -0.25)))
  (test '(-1 0) (parts (inexact->timespec -0.75)))
  (test-error (inexact->timespec +inf.0))
  (test-error (inexact->timespec +nan.0))
  (test 1.5 (timespec->inexact (timespec 1 500000000)))
  (test -1.5 (timespec->inexact (timespec -1 500000000)))
  (test 3.0 (timespec->inexact (timespec 3 0)))
  (test 1577836800.25 (timespec->inexact (timespec (big 1577836800.0) 250000000)))
  (test #t
    (let loop ((x -500.0))
      (or (> x 500.0)
          (and (or (< -1.0 x 0.0) (= x (timespec->inexact (inexact->timespec x))))
               (loop (+ x 0.125)))))))

(test-group "Comparison and hash"
  (define ordered
    (list (timespec (big -549755813888.0) 5)
          (timespec -2 1) (timespec -2 0)
          (timespec -1 500000000) (timespec -1 1) (timespec -1 0)
          (timespec 0 0) (timespec 0 1) (timespec 1 0) (timespec 1 500000000)
          (timespec (big 1577836800.0) 0) (timespec (big 1577836800.0) 1)))
  (test #t
    (let outer ((l1 ordered) (i 0))
      (or (null? l1)
          (and (let inner ((l2 ordered) (j 0))
                 (or (null? l2)
                     (and (eq? (timespec<? (car l1) (car l2)) (< i j))
                          (eq? (timespec=? (car l1) (car l2)) (= i j))
                          (inner (cdr l2) (+ j 1)))))
               (outer (cdr l1) (+ i 1))))))
  (test-assert (timespec=? (timespec 1 2) (timespec 1 2)))
  (test #t (let loop ((l ordered))
             (or (null? l)
                 (let ((h (timespec-hash (car l))))
                   (and (exact-integer? h) (>= h 0) (loop (cdr l)))))))
  (test (timespec-hash (timespec 5 7)) (timespec-hash (timespec 5 7)))
  (test-not (= (timespec-hash (timespec 5 7)) (timespec-hash (timespec 7 5))))
  (cond-expand
    (full-numeric-tower)
    (else
     (test-assert (timespec=? (timespec -5 7) (timespec -5.0 7.0)))
     (test (timespec-hash (timespec -5 7)) (timespec-hash (timespec -5.0 7.0))))))

;;; Tests of the sample implementation

(define ts1 (timespec 1 2))
(define ts2 (timespec 1 2))
(define ts3 (timespec 1 3))
(define ts4 (timespec 2 2))
(define ts-neg1 (timespec -1 2))
(define ts-neg2 (timespec -1 5))
(define ts-neg3 (timespec -2 0))

(test-group "srfi-174"

(test-assert "timespec?" (timespec? ts1))
(test-assert "not timespec?" (not (timespec? #f)))
(test "seconds" 1 (timespec-seconds ts1))
(test "nanos" 2 (timespec-nanoseconds ts1))
(test-assert "equal" (timespec=? ts1 ts2))
(test-assert "less nanos" (timespec<? ts1 ts3))
(test-assert "less seconds" (timespec<? ts1 ts4))
(test-assert "less -nanos" (timespec<? ts-neg2 ts-neg1))
(test-assert "less -seconds" (timespec<? ts-neg3 ts-neg2))
(test-assert "positive hash" (positive? (timespec-hash ts-neg1)))
(test "to inexact" #i1.1 (timespec->inexact (timespec 1 #e1e8)))
(let ((t (timespec 1 1))
      (u (inexact->timespec #i1.000000001)))
  (test "from inexact" t u))
)

(test-end)
