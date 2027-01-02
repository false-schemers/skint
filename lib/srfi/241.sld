;;; SRFI 241: Match -- Simple Pattern-Matching Syntax to Express Catamorphisms on Scheme Data
;;;
;;; Same as (srfi 241 match); quasiquote is in (srfi 241 match quasiquote). [cco]

(define-library (srfi 241)
  (import (srfi 241 match))
  (export match unquote unquote-splicing ... _ guard ->))
