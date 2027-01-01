;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 160 c128) [cco]

(define-library (srfi 274 160 c128)
  (import (only (srfi 274 160 base) list->c128vector))
  (export list->c128vector))
