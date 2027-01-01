;;; Tests for SRFI 282 [cco]

(import (scheme base) (scheme case-lambda) (scheme char) (scheme eval) (scheme repl)
        (scheme r5rs) (scheme write) (only (scheme process-context) command-line)
        (only (skint) current-directory) (only (srfi 39) parameterize)
        (srfi 229) (srfi 282 environment) (srfi 282 parameter))
(include "test.scm")

(test-begin "srfi-282")

;; the use that the SRFI gives as an example
(test '(yes yes)
  (list (cond-expand ((library (srfi 282 environment)) 'yes) (else 'no))
        (cond-expand ((library (srfi 282 parameter)) 'yes) (else 'no))))

(test #t (environment? (environment '(scheme base))))
(test #t (environment? (environment '(only (scheme base) car) '(prefix (scheme char) c:))))
(test #t (environment? (environment)))
(test #t (environment? (interaction-environment)))
(test #t (environment? (scheme-report-environment 5)))
(test #t (environment? (null-environment 5)))

(define p1 (make-parameter 1))
(define p2 (make-parameter 2 (lambda (x) (* x 10))))

(test #t (parameter? p1))
(test #t (parameter? p2))
(test #t (parameter? (make-parameter p1 parameter?)))
(test '(#t #t #t)
  (map parameter? (list current-input-port current-output-port current-error-port)))
(test '(#t #t #t) (map parameter? (list command-line features current-directory)))

;; made by way of a variable, by eval, and while another value is in effect
(test #t (let ((make make-parameter)) (parameter? (make 1))))
(test #t (parameter? (eval '(make-parameter 1) (environment '(scheme base)))))
(test '(#t 5 #t 1) (let* ((l (parameterize ((p1 5)) (list (parameter? p1) (p1)))))
                     (append l (list (parameter? p1) (p1)))))

;; the same text as in the system's definition of make-parameter, and so equal code
(define (like-parameter value)
  (case-lambda
    (() value)
    ((x) (set! value x))
    ((x s) (if s (set! value x) x))))

(define others
  (list #t #f '() 0 1.5 #\a 'a "a" '(a) (vector p1) (bytevector 1) (if #f #f)
        (eof-object) (current-output-port) car map (lambda () 1) (lambda (name at) #f)
        make-parameter environment eval parameter? environment?
        (like-parameter 1) (call-with-current-continuation (lambda (k) k))
        (guard (e (#t e)) (error "a")) (lambda/tag 1 () 1)))

(test 0 (length (let loop ((l others) (r '()))
                  (if (null? l) r (loop (cdr l) (if (parameter? (car l)) (cons (car l) r) r))))))
(test 0 (length (let loop ((l others) (r '()))
                  (if (null? l) r (loop (cdr l) (if (environment? (car l)) (cons (car l) r) r))))))

;; they are disjoint
(test #f (parameter? (environment '(scheme base))))
(test #f (parameter? (interaction-environment)))
(test '(#f #f #f) (map environment? (list p1 p2 current-output-port)))

(test-end)
