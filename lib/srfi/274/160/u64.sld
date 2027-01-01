;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 160 u64) [cco]

(define-library (srfi 274 160 u64)
  (import (only (srfi 274 160 base) list->u64vector))
  (export list->u64vector))
