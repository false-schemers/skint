;;; SRFI 101: Purely Functional Random-Access Pairs and Lists, the syntax [cco]

(define-library (srfi 101 random-access-lists syntax)
  (import (rename (scheme base) (quote base:quote))
          (prefix (only (srfi 101 random-access-lists procedures) cons) ra:))
  (export quote)

(begin

;; A datum with pairs is converted when it is used for the first time, and the result is
;; kept in the constant, to return the same object every time. Nothing else has access
;; to that constant.
(define-syntax quote
  (syntax-rules ()
    ((_ (x . y)) (convert-once (base:quote #(#f (x . y)))))
    ((_ #(x ...)) (convert-once (base:quote #(#f #(x ...)))))
    ((_ x) (base:quote x))))

(define (convert-once constant)
  (unless (vector-ref constant 0)
    (vector-set! constant 1 (convert (vector-ref constant 1)))
    (vector-set! constant 0 #t))
  (vector-ref constant 1))

(define (convert x)
  (cond ((pair? x)
         (let loop ((x x) (items (base:quote ())))
           (if (pair? x)
               (loop (cdr x) (cons (convert (car x)) items))
               (let build ((items items) (chain (convert x)))
                 (if (null? items)
                     chain
                     (build (cdr items) (ra:cons (car items) chain)))))))
        ((vector? x) (vector-map convert x))
        (else x)))

))
