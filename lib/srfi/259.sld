;;; SRFI 259: Tagged procedures with type safety
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; The tags are kept in the closure: see (srfi 229 closure). Each protocol has a
;;; key of its own, and only its three procedures have access to that. So the tags
;;; made here cannot be read or copied with (srfi 229), whose tag is one more that
;;; a procedure can have, and keeps.

(define-library (srfi 259)
  (import (scheme base) (srfi 229 closure))
  (export define-procedure-tag)

(begin

;; the constructor, the predicate and the accessor of a new protocol
(define (make-protocol name)
  (define key (list name)) ; a new object
  (values
    (lambda (tag proc)
      (unless (procedure? proc) (error "not a procedure" proc))
      (add-procedure-tag key tag proc))
    (lambda (obj)
      (and (find-procedure-tag key obj) #t))
    (lambda (proc)
      (cond ((find-procedure-tag key proc) => cdr)
            (else (error "not a procedure tagged by" name proc))))))

(define-syntax define-procedure-tag
  (syntax-rules ()
    ((_ constructor predicate accessor)
     (define-values (constructor predicate accessor)
       (make-protocol 'constructor)))))

))
