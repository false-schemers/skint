;;; SRFI 247: Syntactic Monads
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]

(define-library (srfi 247 syntactic-monads)
  (import (scheme base) (scheme case-lambda)
          (only (skint) id? id->string string->id))
  (export define-syntactic-monad)

(begin

;; state variables are made from their names where the keyword is used, with its context
(define-syntax define-syntactic-monad
  (syntax-rules ()
    ((_ (... id? name) (... id? formal) ...)
     (define-syntax name
       (syntax-rules ::: ()
         (((::: k) . x) (monad 0 k ((... id->string formal) ...) . x)))))))

;; The first argument is a state; s* is the list of state variables, and bs has bindings of
;; the form (variable expression). States 2 and 3 continue with state t and its arguments a*.
;; Two identifiers are the same variable if one of them as a pattern variable of syntax-rules
;; stands for the other one in the template; literals of syntax-rules are compared in another
;; way, and would not do.
(define-syntax monad
  (syntax-rules (lambda define case-lambda let*-values let)
    ; 0: makes state variables
    ((_ 0 k (n ...) . x) (monad 1 ((... string->id n k) ...) . x))
    ; 1: x is the rest of the form
    ((_ 1 (s ...) lambda formals b . b*)
     (lambda (s ... . formals) b . b*))
    ((_ 1 (s ...) define ((... id? name) . formals) b . b*)
     (define name (lambda (s ... . formals) b . b*)))
    ((_ 1 s* case-lambda (formals b . b*) ...)
     (monad 7 s* (formals ...) ((b . b*) ...)))
    ((_ 1 s* let*-values ((formals e) ...) b . b*)
     (monad 8 s* (formals ...) (e ...) (b . b*)))
    ((_ 1 (s ...) let (... id? loop) ((v e) ...) b . b*)
     (let-syntax ((q (syntax-rules () ((_ s ... . a*) (monad 5 (v ...) . a*)))))
       (q (s) ... ((v e) ...) () () (s ...) loop (b . b*))))
    ((_ 1 s* lambda . x) (syntax-error "syntactic monad: invalid form" (lambda . x)))
    ((_ 1 s* define . x) (syntax-error "syntactic monad: invalid form" (define . x)))
    ((_ 1 s* case-lambda . x) (syntax-error "syntactic monad: invalid form" (case-lambda . x)))
    ((_ 1 s* let*-values . x) (syntax-error "syntactic monad: invalid form" (let*-values . x)))
    ((_ 1 s* let . x) (syntax-error "syntactic monad: invalid form" (let . x)))
    ((_ 1 (s ...) f) (f s ...))
    ((_ 1 s* f ((v e) ...) . args) (monad 2 ((v e) ...) s* 4 f args))
    ((_ 1 s* . x) (syntax-error "syntactic monad: invalid form" x))
    ; 2: makes a list of values for state variables, replacing these in bs by their bindings;
    ; 3: takes expressions from bindings; each element of bs has to be there
    ((_ 2 () s* t . a*) (monad t s* . a*))
    ((_ 2 ((v e) ...) (s ...) t . a*)
     (let-syntax ((q (syntax-rules () ((_ (v ...) . x) (monad 3 (s ...) . x)))))
       (q ((v e) ...) () ((v e) ...) (v ...) t . a*)))
    ((_ 3 ((v e) . i*) (i ...) (b . bs) v* t . a*) (monad 3 i* (i ... e) bs v* t . a*))
    ((_ 3 (s . i*) (i ...) bs v* t . a*) (monad 3 i* (i ... s) bs v* t . a*))
    ((_ 3 () i* () v* t . a*) (monad t i* . a*))
    ((_ 3 () i* bs v* t . a*)
     (syntax-error "syntactic monad: a variable appears twice or is not a state variable" v*))
    ; 4: call
    ((_ 4 (i ...) f args) (f i ... . args))
    ; 5: divides bindings of let to those of state variables, marked as (s), and the others
    ((_ 5 ((s) . m*) (b . b*) (c ...) o* . a*) (monad 5 m* b* (c ... b) o* . a*))
    ((_ 5 (v . m*) (b . b*) c* (o ...) . a*) (monad 5 m* b* c* (o ... b) . a*))
    ((_ 5 () () c* o* s* loop body) (monad 2 c* s* 6 o* s* loop body))
    ; 6: let
    ((_ 6 (i ...) (o ...) (s ...) loop body) (let loop ((s i) ... o ...) . body))
    ; 7: case-lambda; 8: let*-values
    ((_ 7 s* (formals ...) (body ...))
     (monad 9 s* (formals ...) () case-lambda (body ...)))
    ((_ 8 s* (formals ...) (e ...) body)
     (monad 9 s* (formals ...) () let*-values (e ...) body))
    ; 9: adds state variables to each of formals
    ((_ 9 (s ...) (f . f*) (g ...) . a*) (monad 9 (s ...) f* (g ... (s ... . f)) . a*))
    ((_ 9 s* () (g ...) case-lambda (body ...)) (case-lambda (g . body) ...))
    ((_ 9 s* () (g ...) let*-values (e ...) body) (let*-values ((g e) ...) . body))))

))
