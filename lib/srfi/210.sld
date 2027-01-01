;;; SRFI 210: Procedures and Syntax for Multiple Values
;;;
;;; Written for SKINT from the published text of the SRFI, where each form is given a
;;; definition. Here they go through call-with-values, which passes the values on the
;;; stack; so the last producer of a form is evaluated before its other operands,
;;; the order of which is unspecified. [cco]
;;;
;;; A box has one value in SKINT, and box takes one argument, as in SRFI 111. To hold
;;; more of them, box/mv puts in it the object that stands for several values where
;;; one is expected (see doc/internals/stack.md). So unbox returns these values, and
;;; box-values and bind/box work too, though there is no (box 1 2 3) of SRFI 195.

(define-library (srfi 210)
  (import (scheme base) (scheme case-lambda) (only (srfi 111) box unbox))
  (export apply/mv call/mv list/mv vector/mv box/mv value/mv coarity set!-values
          with-values case-receive bind/mv
          list-values vector-values box-values value identity
          compose-left compose-right map-values bind/list bind/box bind)

(begin

;;; Syntax

(define-syntax with-values
  (syntax-rules ()
    ((_ producer consumer)
     (call-with-values (lambda () producer) consumer))))

(define-syntax values->list
  (syntax-rules ()
    ((_ producer) (with-values producer list))))

(define-syntax apply/mv
  (syntax-rules ()
    ((_ operator producer) (with-values producer operator))
    ((_ operator operand ... producer)
     (with-values producer (lambda l (apply operator operand ... l))))))

(define-syntax call/mv
  (syntax-rules ()
    ((_ consumer) (consumer))
    ((_ consumer producer) (with-values producer consumer))
    ((_ consumer producer ...)
     (apply consumer (append (values->list producer) ...)))))

(define-syntax list/mv
  (syntax-rules ()
    ((_ producer) (values->list producer))
    ((_ element1 element2 ... producer)
     (cons element1 (list/mv element2 ... producer)))))

(define-syntax vector/mv
  (syntax-rules ()
    ((_ element ... producer) (apply/mv vector element ... producer))))

(define-syntax box/mv
  (syntax-rules ()
    ((_ element ... producer) (box (apply/mv values element ... producer)))))

(define-syntax value/mv
  (syntax-rules ()
    ((_ index operand ... producer) (apply/mv value index operand ... producer))))

(define-syntax coarity
  (syntax-rules ()
    ((_ producer) (with-values producer (lambda l (length l))))))

(define-syntax set!-values
  (syntax-rules ()
    ((_ formals producer) (set-formals formals () () producer))))

;; a temporary for each variable, and then the assignments
(define-syntax set-formals
  (syntax-rules ()
    ((_ (var . formals) (temp ...) (set ...) producer)
     (set-formals formals (temp ... t) (set ... (var t)) producer))
    ((_ () temps ((var temp) ...) producer)
     (with-values producer (lambda temps (set! var temp) ... (if #f #f))))
    ((_ var (temp ...) (set ...) producer)
     (set-rest (temp ... . t) (set ... (var t)) producer))))

(define-syntax set-rest
  (syntax-rules ()
    ((_ temps ((var temp) ...) producer)
     (with-values producer (lambda temps (set! var temp) ... (if #f #f))))))

(define-syntax case-receive
  (syntax-rules ()
    ((_ producer clause ...)
     (with-values producer (case-lambda clause ...)))))

(define-syntax bind/mv
  (syntax-rules ()
    ((_ producer transducer ...)
     (bind/list (values->list producer) transducer ...))))

;;; Procedures

(define (list-values list) (apply values list))
(define (vector-values vec) (apply values (vector->list vec)))
(define (box-values box) (unbox box))
(define (value index . objs) (list-ref objs index))
(define identity values)

(define (compose-2 first second)
  (lambda args (call-with-values (lambda () (apply first args)) second)))

(define (compose-left . transducers)
  (if (null? transducers)
      identity
      (let loop ((first (car transducers)) (rest (cdr transducers)))
        (if (null? rest)
            first
            (compose-2 first (loop (car rest) (cdr rest)))))))

(define (compose-right . transducers)
  (apply compose-left (reverse transducers)))

(define (map-values proc)
  (case-lambda
    ((obj) (proc obj))
    (objs (apply values (map proc objs)))))

(define (bind/list list . transducers)
  (if (null? transducers)
      (apply values list)
      (call-with-values (lambda () (apply values list))
                        (apply compose-left transducers))))

(define (bind/box box . transducers)
  (apply bind/list (values->list (unbox box)) transducers))

(define (bind obj . transducers)
  ((apply compose-left transducers) obj))

))
