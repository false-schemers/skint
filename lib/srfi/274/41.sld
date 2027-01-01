;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 41)
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]

(define-library (srfi 274 41)
  (import (scheme base)
          (rename (only (srfi 41) list->stream) (list->stream convert))
          (srfi 274 range))
  (export list->stream)
  (begin
    (define-list-converter list->stream convert)))
