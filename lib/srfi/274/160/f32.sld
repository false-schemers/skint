;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 160 f32) [cco]

(define-library (srfi 274 160 f32)
  (import (only (srfi 274 160 base) list->f32vector))
  (export list->f32vector))
