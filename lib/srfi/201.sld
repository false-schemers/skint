;;; SRFI 201: Syntactic Extensions to the Core Scheme Bindings
;;;
;;; Written for SKINT from the published text of the SRFI, over the matcher of SRFI 257,
;;; whose patterns can be used here; to have more of them than quasiquote, quote, and
;;; literals, import (srfi 257) too. [cco]
;;;
;;; The forms have the names of those of (scheme base), which cannot be imported from both
;;; libraries. Where only variables are bound, they are the forms of (scheme base). In a
;;; let without a name, several bindings can have multiple values.

(define-library (srfi 201)
  (import
    (rename (scheme base)
      (define core-define) (lambda core-lambda) (let core-let) (let* core-let*) (or core-or))
    (only (skint) id?) (scheme case-lambda) (srfi 257))
  (export define lambda let let* or)

(begin

;; pattern for a list that matches a list of patterns
(define-match-pattern ~args ()
  ((_ ()) ())
  ((_ (p . rest)) (~cons p (~args rest)))
  ((_ p) p))

(define-syntax values->list
  (syntax-rules ()
    ((_ expression) (call-with-values (core-lambda () expression) list))))

;;; lambda

(define-syntax lambda
  (syntax-rules ()
    ((_ patterns)
     (core-lambda args (match args ((~args patterns) #t) (_ #f))))
    ((_ patterns . body)
     (lambda-formals patterns () patterns . body))))

;; (lambda-formals patterns (variable ...) all-patterns . body)
(define-syntax lambda-formals
  (syntax-rules (_)
    ((_ () vars all . body) (core-lambda vars . body))
    ((_ (_ . rest) (var ...) all . body) (lambda-formals rest (var ... ignored) all . body))
    ((_ ((... id? id) . rest) (var ...) all . body) (lambda-formals rest (var ... id) all . body))
    ((_ (p . rest) vars all . body)
     (core-lambda args
       (match args
         ((~args all) . body)
         (_ (error "arguments do not match the patterns of lambda" 'all args)))))
    ((_ _ (var ...) all . body) (core-lambda (var ... . ignored) . body))
    ((_ (... id? id) (var ...) all . body) (core-lambda (var ... . id) . body))
    ((_ p vars all . body) (syntax-error "lambda: invalid rest argument" p))))

;;; define

(define-syntax define
  (syntax-rules ()
    ((_ (prototype . patterns))
     (define-predicate (prototype . patterns) #t))
    ((_ ((head . tail) . patterns) . body)
     (define (head . tail) (lambda patterns . body)))
    ((_ (name . patterns) . body)
     (core-define name (lambda patterns . body)))
    ((_ . rest)
     (core-define . rest))))

;; (define-predicate prototype result arg ...): the last arg is for the innermost list of
;; patterns; they are only looked at when all the arguments are there
(define-syntax define-predicate
  (syntax-rules ()
    ((_ (prototype . patterns) result arg ...)
     (define-predicate prototype
       (match args ((~args patterns) result) (_ #f))
       args arg ...))
    ((_ name result) (core-define name result))
    ((_ name result arg ... last)
     (define-predicate name (core-lambda last result) arg ...))))

;;; let

(define-syntax let
  (syntax-rules ()
    ((_ () . body) (core-let () . body))
    ((_ (binding ...) . body)
     (let-variables (binding ...) () (binding ...) . body))
    ((_ (... id? name) (binding ...) . body)
     (named-let-variables (binding ...) name (binding ...) . body))))

;; (let-variables bindings (new-binding ...) all-bindings . body)
(define-syntax let-variables
  (syntax-rules (_)
    ((_ () bindings all . body) (core-let bindings . body))
    ((_ ((_ expression) . rest) (b ...) all . body)
     (let-variables rest (b ... (ignored expression)) all . body))
    ((_ (((... id? id) expression) . rest) (b ...) all . body)
     (let-variables rest (b ... (id expression)) all . body))
    ((_ rest bs (binding) . body) (let-one binding . body))
    ((_ rest bs all . body) (let-several all () () . body))))

(define-syntax let-one
  (syntax-rules (values)
    ((_ ((values . patterns) expression) . body)
     (call-with-values (core-lambda () expression) (lambda patterns . body)))
    ((_ (pattern expression) . body)
     (match expression
       (pattern . body)
       (value (error "value does not match the pattern of let" 'pattern value))))
    ((_ (pattern ... expression) . body)
     (call-with-values (core-lambda () expression) (lambda (pattern ... . _) . body)))))

;; (let-several bindings (pattern ...) (expression ...) . body)
(define-syntax let-several
  (syntax-rules (values)
    ((_ () (pattern ...) (expression ...) . body)
     ((lambda (pattern ...) . body) expression ...))
    ((_ (((values . patterns) expression) . rest) (p ...) (e ...) . body)
     (let-several rest (p ... (~args patterns)) (e ... (values->list expression)) . body))
    ((_ ((pattern expression) . rest) (p ...) (e ...) . body)
     (let-several rest (p ... pattern) (e ... expression) . body))
    ((_ ((pattern ... expression) . rest) (p ...) (e ...) . body)
     (let-several rest (p ... (~args (pattern ... . _))) (e ... (values->list expression)) . body))))

(define-syntax named-let-variables
  (syntax-rules ()
    ((_ () name all . body) (core-let name all . body))
    ((_ (((... id? id) expression) . rest) name all . body)
     (named-let-variables rest name all . body))
    ((_ rest name (binding) . body) (named-let-one binding name . body))
    ((_ rest name all . body) (named-let-several all name () () . body))))

(define-syntax named-lambda ; recursive procedure, whose name is only seen in the body
  (syntax-rules ()
    ((_ name patterns . body)
     (letrec ((name (lambda patterns . body))) name))))

(define-syntax named-let-one
  (syntax-rules (values)
    ((_ ((values . patterns) expression) name . body)
     (call-with-values (core-lambda () expression) (named-lambda name patterns . body)))
    ((_ (pattern expression) name . body)
     ((named-lambda name (pattern) . body) expression))
    ((_ (pattern ... expression) name . body)
     (call-with-values (core-lambda () expression) (named-lambda name (pattern ...) . body)))))

(define-syntax named-let-several
  (syntax-rules (values)
    ((_ () name patterns (expression ...) . body)
     ((named-lambda name patterns . body) expression ...))
    ((_ (((values . patterns) expression) . rest) name ps es . body)
     (syntax-error "named let: a binding of multiple values has to be the only one" (values . patterns)))
    ((_ ((pattern expression) . rest) name (p ...) (e ...) . body)
     (named-let-several rest name (p ... pattern) (e ... expression) . body))
    ((_ (binding . rest) name ps es . body)
     (syntax-error "named let: a binding of multiple values has to be the only one" binding))))

(define-syntax let*
  (syntax-rules ()
    ((_ () . body) (core-let () . body))
    ((_ (binding) . body) (let (binding) . body))
    ((_ (binding . bindings) . body) (let (binding) (let* bindings . body)))))

;;; or

(define-syntax or
  (syntax-rules ()
    ((_) #f)
    ((_ expression) expression)
    ((_ expression . rest)
     (core-let ((next (core-lambda () (or . rest))))
       (call-with-values (core-lambda () expression)
         (case-lambda
           ((value) (if value value (next)))
           (() (next))
           ((value . more) (if value (apply values value more) (next)))))))))

))
