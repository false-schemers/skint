;;; SRFI 266: The expr syntax, under the name that its text requires

(define-library (srfi srfi-266)
  (import (srfi 266))
  (export
    expr
    @ @. @@ ** ? // % != implies as in ~ << >> & ^ : ~& ~^ ~:
    fx+ fx- fx* fx~ fx// fx% fx<< fx>> fx< fx> fx<= fx>= fx= fx!= fx& fx^ fx:
    fl+ fl- fl* fl/ fl// fl% fl< fl> fl<= fl>= fl= fl!=))
