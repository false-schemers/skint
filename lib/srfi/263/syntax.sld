;;; SRFI 263: Prototype Object System, the syntax
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; copy-object takes slots after the parents, as derive-object does.

(define-library (srfi 263 syntax)
  (import (scheme base))
  (export define-method define-object derive-object copy-object)

(begin

(define-syntax define-method
  (syntax-rules ()
    ((_ (obj message self resend . args) body1 body2 ...)
     (obj 'set-method-slot! 'message
       (lambda (self resend . args) body1 body2 ...)))))

(define-syntax define-object
  (syntax-rules ()
    ((_ name (parent other-parent ...) slot ...)
     (define name (derive-object (parent other-parent ...) slot ...)))))

(define-syntax derive-object
  (syntax-rules ()
    ((_ (parent other-parent ...) slot ...)
     (extend-object (parent 'derive) (other-parent ...) slot ...))))

(define-syntax copy-object
  (syntax-rules ()
    ((_ (parent other-parent ...) slot ...)
     (extend-object (parent 'copy) (other-parent ...) slot ...))))

(define-syntax extend-object
  (syntax-rules ()
    ((_ expr ((name parent) ...) slot ...)
     (let ((obj expr))
       (obj 'set-parent-slot! 'name parent) ...
       (add-slot obj slot) ...
       obj))))

(define-syntax add-slot
  (syntax-rules ()
    ((_ obj ((name self resend . args) body1 body2 ...))
     (define-method (obj name self resend . args) body1 body2 ...))
    ((_ obj (getter value))
     (obj 'set-value-slot! 'getter value))
    ((_ obj (getter setter value))
     (obj 'set-value-slot! 'getter 'setter value))))

))
