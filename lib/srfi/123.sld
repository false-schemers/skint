;;; SRFI 123: Generic accessor and modifier operators
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; A record has names for its fields only if its type is defined with the form of
;;; (srfi 99), so that one is exported from here; it has everything that the form of
;;; (scheme base) has. Programs should exclude set! and define-record-type from
;;; (scheme base).
;;;
;;; Hash tables are those of (srfi 126), and also those of (srfi 69) and (srfi 125).
;;; Of the numeric vectors, all kinds that the system has are supported.

(define-library (srfi 123)
  (import (except (scheme base) set! define-record-type)
          (scheme case-lambda)
          (srfi 17)
          (only (srfi 69) hash-table? hash-table-ref/default hash-table-set!)
          (only (srfi 99) define-record-type record? record-rtd rtd-accessor rtd-mutator)
          (only (srfi 111) box? unbox set-box!)
          (only (srfi 126) hashtable? hashtable-ref hashtable-set!)
          (only (skint) numvector? numvector-ref numvector-set!))
  (export ref ref* ~ $bracket-apply$ register-getter-with-setter!
          set! setter getter-with-setter define-record-type)

(begin

;;; Types

;; getter takes one more argument if the type is sparse: what to return if there is
;; no such field
(define-record-type <type>
  (make-type predicate getter setter sparse?)
  type?
  (predicate type-predicate)
  (getter type-getter)
  (setter type-setter)
  (sparse? type-sparse?))

(define (no-field object field)
  (error "object has no such field" object field))

(define pair-type
  (make-type pair?
    (lambda (pair field)
      (case field
        ((car) (car pair))
        ((cdr) (cdr pair))
        (else (list-ref pair field))))
    (lambda (pair field value)
      (case field
        ((car) (set-car! pair value))
        ((cdr) (set-cdr! pair value))
        (else (list-set! pair field value))))
    #f))

(define (check-box-field box field)
  (unless (eq? field '*) (no-field box field)))

;; A box may be a record, and a bytevector is a numeric vector, so the order matters.
(define standard-types
  (list
    pair-type
    (make-type vector? vector-ref vector-set! #f)
    (make-type string? string-ref string-set! #f)
    (make-type hashtable? hashtable-ref hashtable-set! #t)
    (make-type hash-table? hash-table-ref/default hash-table-set! #t)
    (make-type numvector? numvector-ref numvector-set! #f)
    (make-type box?
      (lambda (box field) (check-box-field box field) (unbox box))
      (lambda (box field value) (check-box-field box field) (set-box! box value))
      #f)
    (make-type record?
      (lambda (record field) ((rtd-accessor (record-rtd record) field) record))
      (lambda (record field value) ((rtd-mutator (record-rtd record) field) record value))
      #f)))

(define types standard-types) ; those that are registered go first

(define (register-getter-with-setter! type getter sparse?)
  (set! types (cons (make-type type getter (setter getter) sparse?) types)))

(define (type-of object)
  (let loop ((l types))
    (cond ((null? l) (error "objects of this type have no fields" object))
          (((type-predicate (car l)) object) (car l))
          (else (loop (cdr l))))))

;;; Operators

(define absent (list 'absent))

(define (get object field)
  (let* ((type (type-of object)) (getter (type-getter type)))
    (if (type-sparse? type)
        (let ((value (getter object field absent)))
          (if (eq? value absent) (no-field object field) value))
        (getter object field))))

(define (put! object field value)
  ((type-setter (type-of object)) object field value))

(define ref
  (getter-with-setter
    (case-lambda
      ((object field) (get object field))
      ((object field default)
       (let ((type (type-of object)))
         (unless (type-sparse? type)
           (error "ref: default value for an object that always has its fields" object field))
         ((type-getter type) object field default))))
    put!))

(define ref*
  (getter-with-setter
    (case-lambda
      ((object field) (get object field))
      ((object field . fields)
       (let loop ((object (get object field)) (fields fields))
         (if (null? fields)
             object
             (loop (get object (car fields)) (cdr fields))))))
    (case-lambda
      ((object field value) (put! object field value))
      ((object field next . rest) ; the last one of the rest is the value
       (let loop ((object (get object field)) (field next) (rest rest))
         (if (null? (cdr rest))
             (put! object field (car rest))
             (loop (get object field) (car rest) (cdr rest))))))))

(define ~ ref*)

(define $bracket-apply$ ref*)

))
