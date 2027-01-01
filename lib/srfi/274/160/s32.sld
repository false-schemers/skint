;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 160 s32) [cco]

(define-library (srfi 274 160 s32)
  (import (only (srfi 274 160 base) list->s32vector))
  (export list->s32vector))
