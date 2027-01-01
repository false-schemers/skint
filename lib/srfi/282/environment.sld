;;; SRFI 282: Additional R7RS (Type) Predicates, environment?
;;;
;;; Written for SKINT from the published text of the SRFI. An environment is a
;;; closure here, so what it is can be told by its code only. The code is compared
;;; with eq?: a procedure that happens to have equal code is not an environment. [cco]

(define-library (srfi 282 environment)
  (import (scheme base)
          (only (skint hidden) closure? closure-ref
                root-environment repl-environment r5rs-environment))
  (export environment?)

(begin

;; one of each kind: what environment returns, what interaction-environment returns,
;; and what scheme-report-environment and null-environment return
(define codes
  (map (lambda (env) (closure-ref env 0))
       (list root-environment repl-environment r5rs-environment)))

(define (environment? obj)
  (and (closure? obj) (memq (closure-ref obj 0) codes) #t))

))
