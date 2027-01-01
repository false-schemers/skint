;;; SRFI 274: Extended List Conversion Procedures, the part for (scheme base)
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; These are not the procedures of (scheme base), which have no start and end.

(define-library (srfi 274 base)
  (import (rename (scheme base)
            (list-copy base:list-copy)
            (list->string base:list->string)
            (list->vector base:list->vector))
          (scheme case-lambda)
          (srfi 274 range))
  (export list-copy list->string list->vector)

(begin

(define list-copy
  (case-lambda
    ((l) (base:list-copy (check-finite l)))
    ((l start) (base:list-copy (check-finite (list-drop l start))))
    ((l start end) (list-segment l start end))))

(define-list-converter list->string base:list->string make-string string-set!)

(define-list-converter list->vector base:list->vector make-vector vector-set!)

))
