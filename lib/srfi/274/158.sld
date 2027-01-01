;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 158)
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]

(define-library (srfi 274 158)
  (import (scheme base)
          (rename (only (srfi 158) list->generator) (list->generator convert))
          (srfi 274 range))
  (export list->generator)
  (begin
    (define-list-converter list->generator convert)))
