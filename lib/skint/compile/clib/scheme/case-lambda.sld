;;; case-lambda.sld -- (scheme case-lambda) as a real library, for compiled programs.
;;;
;;; Shadow counterpart of Skint's predefined (scheme case-lambda): the predefined
;;; library exports bare bindings to Skint-initialized globals, which a
;;; standalone executable does not have.  Here every procedure name is
;;; either
;;;   * a cover macro: a call in matching position expands to the Skint
;;;     builtin (imported renamed as %builtin-<name>), a bare identifier
;;;     expands to %residual-<name>, an ordinary definition in this
;;;     library (so the compiled program owns a real closure); or
;;;   * a definition copied from Skint's pre/s.scm (the macro/procedure
;;;     library the interpreter itself is built from), adapted only to
;;;     refer to this library's own bindings; or
;;;   * core syntax / an auxiliary identifier re-exported unchanged --
;;;     expansion-time machinery, not a runtime global.
;;; Only builtin denotations are taken from Skint, via (skint) and, for
;;; %-prefixed builtin operations (skint) does not export, (skint hidden).

(define-library (scheme case-lambda)
  (import (only (scheme base)
            define-syntax syntax-rules lambda if let error
            null? pair? car cdr _ ...))
  (export case-lambda)
  (begin
    ;; case-lambda, spelled without lambda* (Skint's multi-arity
    ;; core form, which the back end does not have as a value).  The
    ;; shape of the argument list is tested first, and a clause's
    ;; parameters are bound only once it has been chosen, all together:
    ;; a clause is expanded once, and outside of the bindings of the
    ;; others. [cco]
    (define-syntax %cl-match?
      (syntax-rules ()
        [(_ () a) (null? a)]
        [(_ (p . rest) a) (if (pair? a) (%cl-match? rest (cdr a)) #f)]
        [(_ p a) #t]))

    (define-syntax %cl-bind
      (syntax-rules ()
        [(_ () a (b ...) body) (let (b ...) . body)]
        [(_ (p . rest) a (b ...) body)
         (%cl-bind rest (cdr a) (b ... [p (car a)]) body)]
        [(_ p a (b ...) body) (let (b ... [p a]) . body)]))

    (define-syntax %cl-chain
      (syntax-rules ()
        [(_ a) (error "case-lambda: no matching clause" a)]
        [(_ a (fmls . body) . rest)
         (if (%cl-match? fmls a)
             (%cl-bind fmls a () body)
             (%cl-chain a . rest))]))

    (define-syntax case-lambda
      (syntax-rules ()
        [(_ (fmls . body) ...)
         (lambda args (%cl-chain args (fmls . body) ...))]))

))
