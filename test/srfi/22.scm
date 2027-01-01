(import (srfi 22))
(include "test.scm")

(test-begin "srfi-22")

; each script is run by another copy of this interpreter; exit codes as they come back
(import (only (skint hidden) %system %command-line))
(define script-name "srfi-22-test.tmp")
(define (run-script . lines)
  (when (file-exists? script-name) (delete-file script-name))
  (call-with-output-file script-name
    (lambda (p) (for-each (lambda (l) (write-string l p) (newline p)) lines)))
  (let ((res (%system (string-append (car (%command-line)) " " script-name " one two"))))
    (delete-file script-name)
    res))
(define r7 "#! /usr/bin/env scheme-r7rs")
(define r5 "#! /usr/bin/env scheme-r5rs")

; main gets the arguments, and its result is the exit status
(test 3 (run-script r7 "(define (main args) (length args))"))
(test 3 (run-script r5 "(define (main args) (length args))"))
(test 5 (run-script r7 "(import (scheme base))" "(define main (lambda args 5))"))
(test 6 (run-script r7 "(define-syntax main (syntax-rules () ((_ x) 6)))"))
(test 7 (run-script r7 
  "(define-library (m) (import (scheme base)) (export main) (begin (define (main a) 7)))"
  "(import (m))"))

; main is optional
(test 0 (run-script r7 "(define x 1)"))
(test 0 (run-script r5 "(define x 1)"))
(test 0 (run-script r7))
(test 0 (run-script r7 "(define (start) (main 1))"))
(test 4 (run-script r7 "(import (scheme base) (scheme process-context))" "(exit 4)"))
(test 0 (run-script r7 "(if (not (= 3 (length (command-line)))) (exit 9))"))
(test #f (= 0 (run-script r7 "(car 1)")))
(test #f (= 0 (run-script r7 "(define (main args) (car 1))")))

; there is no call without the #! line
(test 0 (run-script "(define (main args) 5)"))

(test-end)

