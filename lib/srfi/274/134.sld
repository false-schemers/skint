;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 134)
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]

(define-library (srfi 274 134)
  (import (scheme base)
          (rename (only (srfi 134) list->ideque) (list->ideque convert))
          (srfi 274 range))
  (export list->ideque)
  (begin
    (define-list-converter list->ideque convert)))
