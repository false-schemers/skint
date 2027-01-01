;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 160 u8) [cco]

(define-library (srfi 274 160 u8)
  (import (only (srfi 274 160 base) list->u8vector))
  (export list->u8vector))
