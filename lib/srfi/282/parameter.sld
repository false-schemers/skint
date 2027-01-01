;;; SRFI 282: Additional R7RS (Type) Predicates, parameter?
;;;
;;; Written for SKINT from the published text of the SRFI. A parameter is a closure
;;; here, so what it is can be told by its code only. The code is compared with eq?:
;;; a procedure that happens to have equal code is not a parameter.
;;;
;;; Besides the results of make-parameter, these are the procedures of SKINT that
;;; are made for use in parameterize: the three current ports, features, and the
;;; non-standard current-directory and current-failure-handler. [cco]

(define-library (srfi 282 parameter)
  (import (scheme base)
          (only (skint) current-directory)
          (only (skint hidden) closure? closure-ref
                %current-failure-handler-parameter))
  (export parameter?)

(begin

;; the two results of make-parameter are without and with a converter
(define codes
  (map (lambda (param) (closure-ref param 0))
       (list (make-parameter #f) (make-parameter #f (lambda (x) x))
             current-input-port current-output-port current-error-port
             features current-directory %current-failure-handler-parameter)))

(define (parameter? obj)
  (and (closure? obj) (memq (closure-ref obj 0) codes) #t))

))
