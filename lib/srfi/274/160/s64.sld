;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 160 s64) [cco]

(define-library (srfi 274 160 s64)
  (import (only (srfi 274 160 base) list->s64vector))
  (export list->s64vector))
