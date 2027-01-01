;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 160 f64) [cco]

(define-library (srfi 274 160 f64)
  (import (only (srfi 274 160 base) list->f64vector))
  (export list->f64vector))
