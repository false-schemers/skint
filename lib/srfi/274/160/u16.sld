;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 160 u16) [cco]

(define-library (srfi 274 160 u16)
  (import (only (srfi 274 160 base) list->u16vector))
  (export list->u16vector))
