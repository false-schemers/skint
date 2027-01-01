;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 160 s16) [cco]

(define-library (srfi 274 160 s16)
  (import (only (srfi 274 160 base) list->s16vector))
  (export list->s16vector))
