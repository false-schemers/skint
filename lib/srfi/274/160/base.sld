;;; SRFI 274: Extended List Conversion Procedures, the part for (srfi 160 base)
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; The vector types that need the full numerical tower are left out without it,
;;; as are their libraries, (srfi 274 160 u32) and so on: see lib/mask.slm.

(define-library (srfi 274 160 base)
  (import (scheme base)
          (prefix (srfi 160 base) base:)
          (srfi 274 range))
  (export list->u8vector list->s8vector list->u16vector list->s16vector
          list->f32vector list->f64vector)
  (cond-expand
    (full-numeric-tower
     (export list->u32vector list->s32vector list->u64vector list->s64vector
             list->c64vector list->c128vector))
    (else))

(begin

(define-list-converter list->u8vector
  base:list->u8vector base:make-u8vector base:u8vector-set!)
(define-list-converter list->s8vector
  base:list->s8vector base:make-s8vector base:s8vector-set!)
(define-list-converter list->u16vector
  base:list->u16vector base:make-u16vector base:u16vector-set!)
(define-list-converter list->s16vector
  base:list->s16vector base:make-s16vector base:s16vector-set!)
(define-list-converter list->f32vector
  base:list->f32vector base:make-f32vector base:f32vector-set!)
(define-list-converter list->f64vector
  base:list->f64vector base:make-f64vector base:f64vector-set!)

(cond-expand
  (full-numeric-tower
   (define-list-converter list->u32vector
     base:list->u32vector base:make-u32vector base:u32vector-set!)
   (define-list-converter list->s32vector
     base:list->s32vector base:make-s32vector base:s32vector-set!)
   (define-list-converter list->u64vector
     base:list->u64vector base:make-u64vector base:u64vector-set!)
   (define-list-converter list->s64vector
     base:list->s64vector base:make-s64vector base:s64vector-set!)
   (define-list-converter list->c64vector
     base:list->c64vector base:make-c64vector base:c64vector-set!)
   (define-list-converter list->c128vector
     base:list->c128vector base:make-c128vector base:c128vector-set!))
  (else))

))
