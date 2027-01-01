;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 160 u32) [cco]

(define-library (srfi 274 160 u32)
  (import (only (srfi 274 160 base) list->u32vector))
  (export list->u32vector))
