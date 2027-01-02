;;; SRFI 266: The expr syntax
;;;
;;; The macro is in (srfi 266 syntax). The operators are bound identifiers, so a local
;;; variable with the name of one is not an operator; those that are not procedures or
;;; syntax of the system, like fx+, can only be used in expr. Where the sample
;;; implementation does not agree with the text, this is as the text says: a < b <= c or d
;;; is (a < b <= c) or d.

(define-library (srfi 266)
  (import (srfi 266 syntax))
  (export
    expr
    @ @. @@ ** ? // % != implies as in ~ << >> & ^ : ~& ~^ ~:
    fx+ fx- fx* fx~ fx// fx% fx<< fx>> fx< fx> fx<= fx>= fx= fx!= fx& fx^ fx:
    fl+ fl- fl* fl/ fl// fl% fl< fl> fl<= fl>= fl= fl!=))
