;;; A simple test runner for SRFI 269. This library is not a part of the SRFI, which
;;; leaves the runner to others. [cco]
;;;
;;; When it is loaded, simple-test-runner becomes the default runner. That runs the
;;; tests as they are loaded, in order, with an empty context; writes the assertions
;;; that fail to the current output port; and after a suite or a test that is not in
;;; another one, writes how many assertions passed in it. Metadata is not used.
;;; (test-failures) is the number of all failures so far, for the exit code.

(define-library (srfi 269 runner)
  (import (scheme base) (scheme write) (srfi 269))
  (export simple-test-runner test-failures)

(begin

(define passes 0)
(define failures 0)
(define (test-failures) failures)

(define path (make-parameter '())) ; descriptions, innermost first
(define place (make-parameter #f)) ; what we are in: #f, suite, or test

(define (simple-test-runner message)
  (define (part key) (cdr (assq key message)))
  (case (part 'type)
    ((runner/run-assertion) (run-assertion (part 'assertion)))
    ((runner/load-test)
     (let ((test (part 'test)))
       (run-body 'test (cdr (assq 'test/description test))
         (lambda () ((cdr (assq 'test/body-procedure test)) '())))))
    ((runner/load-suite)
     (let ((suite (part 'suite)))
       (run-body 'suite (cdr (assq 'suite/description suite))
         (cdr (assq 'suite/body-thunk suite)))))
    (else (error "unknown message to the test runner" (part 'type)))))

;; An error in a test is a failure of that test, and the next ones are run. One in a
;; suite is a mistake in the definitions, and is not caught.
(define (run-body kind description thunk)
  (if (eq? (place) 'test)
      (error "test or suite inside a test" description))
  (let ((old-passes passes) (old-failures failures) (top? (not (place))))
    (parameterize ((path (cons description (path))) (place kind))
      (if (eq? kind 'test)
          (guard (e (#t (report-failure '() "error" e)))
            (thunk))
          (thunk)))
    (when top?
      (let ((passed (- passes old-passes)) (failed (- failures old-failures)))
        (write-all description ": " passed " passed, " failed " failed\n")))))

(define (run-assertion assertion)
  (if (eq? (place) 'suite)
      (error "assertion in a suite but not in a test" (cdr (assq 'assertion/body assertion))))
  (let* ((ok? #f)
         (value (guard (e (#t (report-failure assertion "error" e) #f))
                  (let ((value ((cdr (assq 'assertion/body-thunk assertion)))))
                    (set! ok? #t)
                    value))))
    (cond (value (set! passes (+ passes 1)))
          (ok? (report-failure assertion "false" #f)))
    value))

(define (write-all . l)
  (for-each (lambda (obj) (if (string? obj) (write-string obj) (write obj))) l))

(define (report-failure assertion what e)
  (define (part key) (let ((p (assq key assertion))) (if p (cdr p) '())))
  (set! failures (+ failures 1))
  (write-string "FAIL ")
  (for-each (lambda (description) (write-all description ": "))
            (append (reverse (path)) (part 'assertion/context)))
  (let ((description (part 'assertion/description)))
    (if (string? description) (write-all description ": ")))
  (if (pair? assertion) (write-all (part 'assertion/body) " => "))
  (write-string what)
  (cond ((error-object? e)
         (write-all ": " (error-object-message e))
         (for-each (lambda (obj) (write-all " ") (write obj)) (error-object-irritants e)))
        (e (write-string ": ") (write e)))
  (newline))

(set-default-test-runner! simple-test-runner)

))
