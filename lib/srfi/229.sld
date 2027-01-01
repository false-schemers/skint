;;; SRFI 229: Tagged Procedures
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; The tag is kept in the closure: see (srfi 229 closure). No list of tagged
;;; procedures is needed, and calling one costs the same as calling an untagged one.
;;; Procedures made in any other way are not tagged.

(define-library (srfi 229)
  (import (scheme base) (scheme case-lambda) (srfi 229 closure))
  (export case-lambda/tag lambda/tag procedure/tag? procedure-tag)

(begin

(define key (list 'srfi-229))

(define (make-procedure/tag tag proc)
  (add-procedure-tag key tag proc))

(define (procedure/tag? obj)
  (and (find-procedure-tag key obj) #t))

(define (procedure-tag proc)
  (cond ((find-procedure-tag key proc) => cdr)
        (else (error "procedure-tag: not a tagged procedure" proc))))

(define-syntax case-lambda/tag
  (syntax-rules ()
    ((_ expr (formals body1 body2 ...) ...)
     (make-procedure/tag expr (case-lambda (formals body1 body2 ...) ...)))))

(define-syntax lambda/tag
  (syntax-rules ()
    ((_ expr formals body1 body2 ...)
     (make-procedure/tag expr (lambda formals body1 body2 ...)))))

))
