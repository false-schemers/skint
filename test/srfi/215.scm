;;; Tests for SRFI 215 [cco]

(import (scheme base) (srfi 215))
(include "test.scm")

(test-begin "srfi-215")

(define log '())
(define (add! msg) (set! log (cons msg log)))
(define (take-log!) (let ((l (reverse log))) (set! log '()) l))
(define (ref key msg) (let ((p (assq key msg))) (and p (cdr p))))
(define (messages) (map (lambda (msg) (ref 'MESSAGE msg)) (take-log!)))

(test-group "Messages logged before there is a callback"
  (send-log INFO "one" 'K 1)
  (send-log DEBUG "two")
  (parameterize ((current-log-callback add!))
    (test '("one" "two") (messages))
    (send-log INFO "three")
    (test '("three") (messages)))
  ;; the default callback is back, with an empty buffer
  (send-log INFO "four")
  (test '() (messages))
  (parameterize ((current-log-callback add!))
    (test '("four") (messages)))
  (parameterize ((current-log-callback add!))
    (test '() (messages)))
  ;; the last ones are kept, in the same order
  (do ((i 0 (+ i 1))) ((= i 1050)) (send-log INFO (number->string i)))
  (parameterize ((current-log-callback add!))
    (let ((l (messages)))
      (test 100 (length l))
      (test '("950" "951") (list (car l) (cadr l)))
      (test "1049" (list-ref l 99))))
  ;; a callback that logs itself
  (send-log INFO "a")
  (send-log INFO "b")
  (parameterize ((current-log-callback
                   (lambda (msg)
                     (add! msg)
                     (send-log DEBUG "nested"))))
    (test '("a" "b") (messages)))
  (parameterize ((current-log-callback add!))
    (test '("nested" "nested") (messages)))
  (test-error (parameterize ((current-log-callback 1)) 1)))

(define default-callback (current-log-callback))
(current-log-callback add!)

(test-group "Severities"
  (test '(0 1 2 3 4 5 6 7)
    (list EMERGENCY ALERT CRITICAL ERROR WARNING NOTICE INFO DEBUG))
  (send-log DEBUG "Test message")
  (let ((l (take-log!)))
    (test 1 (length l))
    (test 7 (ref 'SEVERITY (car l)))
    (test "Test message" (ref 'MESSAGE (car l)))
    (test 2 (length (car l)))))

(test-group "Fields"
  (define (sent . fields)
    (apply send-log INFO "m" fields)
    (car (take-log!)))
  (let ((msg (sent 'STRING "s" 'BYTES (bytevector 1 2) 'INT -5 'SYMBOL 'sym
                   'REAL 1.5 'LIST '(1 "a" #\b) 'FALSE #f)))
    (test '("s" #u8(1 2) -5 "sym" "1.5" "(1 \"a\" #\\b)" "#f")
      (map (lambda (k) (ref k msg)) '(STRING BYTES INT SYMBOL REAL LIST FALSE))))
  (let ((ex (guard (x (#t x)) (error "msg" 1))))
    (test-assert (eq? ex (ref 'EX (sent 'EX ex)))))
  ;; an error found by SKINT itself is not an error object
  (let ((ex (guard (x (#t x)) (car "a"))))
    (test "argument is not a pair: \"a\"" (ref 'EX (sent 'EX ex))))
  (parameterize ((current-log-fields '(FACILITY 3 TOPIC topic)))
    (let ((msg (sent 'K "v")))
      (test '("v" 3 "topic") (map (lambda (k) (ref k msg)) '(K FACILITY TOPIC)))))
  (test '() (current-log-fields))
  (test #f (ref 'FACILITY (sent))))

(test-group "Errors"
  (test-error (send-log INFO "m" 'K))
  (test-error (send-log INFO "m" "K" 1))
  (test-error (send-log INFO "m" 1 1))
  (test-error (send-log 8 "m"))
  (test-error (send-log 'INFO "m"))
  (test-error (send-log INFO 'm))
  (test-error (parameterize ((current-log-fields '(K))) (send-log INFO "m")))
  (test '() (take-log!)))

;;; Tests of the sample implementation
;;;
;; © 2020 Gwen Weinholt

;; Permission is hereby granted, free of charge, to any person
;; obtaining a copy of this software and associated documentation files
;; (the "Software"), to deal in the Software without restriction,
;; including without limitation the rights to use, copy, modify, merge,
;; publish, distribute, sublicense, and/or sell copies of the Software,
;; and to permit persons to whom the Software is furnished to do so,
;; subject to the following conditions:
;;
;; The above copyright notice and this permission notice (including the
;; next paragraph) shall be included in all copies or substantial
;; portions of the Software.
;;
;; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
;; EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
;; MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
;; NONINFRINGEMENT.  IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS
;; BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN
;; ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
;; CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
;; SOFTWARE.
;;;
;;; The first ones need the callback which keeps messages. What is missing is an error in
;;; the original, and a failed test here. [cco]

(current-log-callback default-callback)

(current-log-fields '(FACILITY 1))

(define (find proc list)
  (if (null? list)
      #f
      (if (proc (car list))
          #t
          (find proc (cdr list)))))

;; This log message should be buffered until the callback is set
(send-log DEBUG "first message")
(let ((msgs '()))
  (parameterize ((current-log-callback
                  (lambda (msg)
                    (set! msgs (cons msg msgs)))))
    ;; This should should also be handled by the callback
    (send-log INFO "second message" 'FOO 'bar)
    (test-assert (find (lambda (msg)
                    (and (eqv? 7 (cdr (assq 'SEVERITY msg)))
                         (string=? "first message"
                                   (cdr (assq 'MESSAGE msg)))))
                  msgs))
    (test-assert (find (lambda (msg)
                    (and (eqv? 6 (cdr (assq 'SEVERITY msg)))
                         (string=? "second message"
                                   (cdr (assq 'MESSAGE msg)))
                         (equal? "bar"
                                 (cond ((assq 'FOO msg) => cdr)
                                       (else #f)))))
                  msgs))))

;; Check that the example from the document works
(current-log-callback
 (lambda (msg)
   (let ((p (current-error-port)))
     (display "<" p)
     (display (cdr (assq 'SEVERITY msg)) p)
     (display ">" p)
     (display (cdr (assq 'MESSAGE msg)) p)
     (newline p))))

(test "<7>Log callback configured\n"
  (let ((p (open-output-string)))
    (parameterize ((current-error-port p))
      (send-log DEBUG "Log callback configured"))
    (get-output-string p)))

(test-end)
