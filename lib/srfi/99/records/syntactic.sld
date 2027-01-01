;;; SRFI 99: ERR5RS Records, the syntactic layer
;;;
;;; Written for SKINT from the published text of the SRFI. The names that are made of
;;; the name of the type are in the same context as that name. [cco]

(define-library (srfi 99 records syntactic)
  (import (except (scheme base) define-record-type) (srfi 99 records base)
          (only (skint) id? string->id id->string)) ; escapes of syntax-rules
  (export define-record-type)

(begin

(define-syntax define-record-type
  (syntax-rules ()
    ((_ (name parent) constructor predicate field ...)
     (define-type name parent constructor predicate field ...))
    ((_ name constructor predicate field ...)
     (define-type name #f constructor predicate field ...))))

(define-syntax define-type
  (syntax-rules ()
    ((_ name parent constructor predicate field ...)
     (begin
       (define name (make-rtd 'name (vector (field-specifier field) ...) parent))
       (define-constructor name constructor)
       (define-predicate name predicate)
       (define-field name field) ...))))

(define-syntax field-specifier
  (syntax-rules ()
    ((_ (field)) '(mutable field))
    ((_ (field accessor)) '(immutable field))
    ((_ (field accessor mutator)) '(mutable field))
    ((_ (... id? field)) '(immutable field))
    ((_ field) (syntax-error "invalid field specifier" field))))

(define-syntax define-constructor
  (syntax-rules ()
    ((_ name #f) (begin))
    ((_ name #t)
     (define (... string->id (... string-append "make-" (... id->string name)) name)
       (rtd-constructor name)))
    ((_ name (constructor field ...))
     (define constructor (rtd-constructor name '#(field ...))))
    ((_ name constructor)
     (define constructor (rtd-constructor name)))))

(define-syntax define-predicate
  (syntax-rules ()
    ((_ name #f) (begin))
    ((_ name #t)
     (define (... string->id (... string-append (... id->string name) "?") name)
       (rtd-predicate name)))
    ((_ name predicate)
     (define predicate (rtd-predicate name)))))

(define-syntax define-field
  (syntax-rules ()
    ((_ name (field))
     (begin
       (define-field name field)
       (define (... string->id
                 (... string-append (... id->string name) "-" (... id->string field) "-set!")
                 name)
         (rtd-mutator name 'field))))
    ((_ name (field accessor))
     (define accessor (rtd-accessor name 'field)))
    ((_ name (field accessor mutator))
     (begin
       (define accessor (rtd-accessor name 'field))
       (define mutator (rtd-mutator name 'field))))
    ((_ name field)
     (define (... string->id
               (... string-append (... id->string name) "-" (... id->string field))
               name)
       (rtd-accessor name 'field)))))

))
