;;; SRFI 215: Central Log Exchange
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; The default log callback keeps the last 100 messages for the callback that
;;; replaces it; older ones are dropped.
;;;
;;; An error that SKINT itself detects, as in (car 1), is not an error object. Such
;;; an object in a field is converted to a string with its message and irritants.

(define-library (srfi 215)
  (import (scheme base) (scheme write)
          (only (skint) failure-object? failure-object-message failure-object-irritants)
          (only (skint hidden) failure-message-string))
  (export send-log current-log-fields current-log-callback
          EMERGENCY ALERT CRITICAL ERROR WARNING NOTICE INFO DEBUG)

(begin

(define EMERGENCY 0)
(define ALERT 1)
(define CRITICAL 2)
(define ERROR 3)
(define WARNING 4)
(define NOTICE 5)
(define INFO 6)
(define DEBUG 7)

(define buffer-size 100)

;; the messages in the buffer, the newest first, and the number of them; there
;; can be up to twice as many as are kept
(define pending '())
(define pending-count 0)

(define (oldest-first)
  (let loop ((l pending) (n buffer-size) (res '()))
    (if (or (null? l) (= n 0))
        res
        (loop (cdr l) (- n 1) (cons (car l) res)))))

(define (buffer-message msg)
  (set! pending (cons msg pending))
  (set! pending-count (+ pending-count 1))
  (when (= pending-count (* 2 buffer-size))
    (set! pending (reverse (oldest-first)))
    (set! pending-count buffer-size)))

(define current-log-callback
  (make-parameter buffer-message
    (lambda (callback)
      (unless (procedure? callback)
        (error "current-log-callback: not a procedure" callback))
      (unless (eq? callback buffer-message)
        ;; the buffer is empty by the time the callback is called, for it may
        ;; log something itself
        (let ((messages (oldest-first)))
          (set! pending '())
          (set! pending-count 0)
          (for-each callback messages)))
      callback)))

(define current-log-fields (make-parameter '()))

(define (field-value obj)
  (cond ((or (string? obj)
             (bytevector? obj)
             (and (number? obj) (exact-integer? obj))
             (error-object? obj))
         obj)
        ((failure-object? obj)
         (let ((irritants (failure-object-irritants obj)) (port (open-output-string)))
           (write-string (failure-message-string (failure-object-message obj) irritants) port)
           (unless (null? irritants) (write-char #\: port))
           (for-each (lambda (x) (write-char #\space port) (write x port)) irritants)
           (get-output-string port)))
        (else
         (let ((port (open-output-string)))
           (write obj port)
           (get-output-string port)))))

(define (send-log severity message . fields)
  (unless (and (number? severity) (exact-integer? severity) (<= 0 severity 7))
    (error "send-log: not a severity" severity))
  (unless (string? message)
    (error "send-log: the message is not a string" message))
  (let loop ((l (append fields (current-log-fields)))
             (msg (list (cons 'MESSAGE message) (cons 'SEVERITY severity))))
    (cond ((null? l) ((current-log-callback) (reverse msg)))
          ((not (symbol? (car l)))
           (error "send-log: the key is not a symbol" (car l)))
          ((null? (cdr l))
           (error "send-log: the key has no value" (car l)))
          (else
           (loop (cddr l) (cons (cons (car l) (field-value (cadr l))) msg))))))

))
