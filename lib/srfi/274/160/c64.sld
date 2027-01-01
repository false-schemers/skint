;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 160 c64) [cco]

(define-library (srfi 274 160 c64)
  (import (only (srfi 274 160 base) list->c64vector))
  (export list->c64vector))
