;;; The macro of SRFI 266. This library is not a part of the SRFI: besides what that
;;; exports, here is expr-form, which the tests use to look at the result of expr.
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; This is a parser of expressions with priorities, as macros that call each other. It
;;; goes through the items once, with a stack of what is not complete yet; the first
;;; element of the stack is the last one that was put there. Elements of the stack begin
;;; with the number of their kind, a priority p, and a code c, which is a number that
;;; tells operators of the kinds 3 and 4 from each other, and is 0 in the other ones:
;;;
;;;   (0 1000 0 k ...)           the bottom; k is what to apply to the result, if any
;;;   (1 p 0 operation)          prefix operator
;;;   (2 p 0 operation x)        operator that takes two arguments
;;;   (3 p c operation x ...)    operator of the type list
;;;   (4 p c operation pending x ...)  comparison; pending are the parts of a chain of
;;;                              different ones, (variable value comparison), last first
;;;   (5 1000 0 x)               if, before its else
;;;   (6 p 0 x y)                if, after its else
;;;   (7 p 0 x names)            as, after its in
;;;
;;; An operator first completes elements of the stack with the same or a lower number of
;;; priority, so 1000 is for the ones that no operator can complete.
;;;
;;; The system compares an identifier with every literal of a macro, and goes through a
;;; pattern from its end. This is why operators are only looked for in tables, which are
;;; small, have those of (scheme base) first, and have the operator at the end of a
;;; pattern.
(define-library (srfi 266 syntax)
  (import
    (scheme base) (scheme inexact)
    (only (skint) id? <= ; an escape of patterns, and one of templates
      unbox bitwise-not bitwise-and bitwise-ior bitwise-xor arithmetic-shift
      fx+ fx- fx* fxneg fxnot fxquotient fxremainder fxsll fxsra fxand fxior fxxor
      fx<? fx>? fx<=? fx>=? fx=?
      fl+ fl- fl* fl/ flquotient flremainder fl<? fl>? fl<=? fl>=? fl=?))
  (export
    expr expr-form
    @ @. @@ ** ? // % != implies as in ~ << >> & ^ : ~& ~^ ~:
    fx+ fx- fx* fx~ fx// fx% fx<< fx>> fx< fx> fx<= fx>= fx= fx!= fx& fx^ fx:
    fl+ fl- fl* fl/ fl// fl% fl< fl> fl<= fl>= fl= fl!=)

(begin

;;; Operators that are not bound elsewhere have no use outside of expr

(define-syntax define-operators
  (syntax-rules ()
    ((_ op ...)
     (begin
       (define-syntax op
         (syntax-rules () ((_ . rest) (syntax-error "operator is not in expr" op))))
       ...))))

(define-operators
  @ @. @@ ** ? // % != implies as in ~ << >> & ^ : ~& ~^ ~:
  fx~ fx// fx% fx<< fx>> fx< fx> fx<= fx>= fx= fx!= fx& fx^ fx:
  fl// fl% fl< fl> fl<= fl>= fl= fl!=)

;;; Operations that are not bound elsewhere

(define-syntax define-operations
  (syntax-rules ()
    ((_ ((name arg ...) form) ...)
     (begin (define-syntax name (syntax-rules () ((_ arg ...) form))) ...))))

(define-operations
  ((bool->int x) (if x 1 0))
  ((not= x y) (not (= x y)))
  ((fxnot= x y) (not (fx=? x y)))
  ((flnot= x y) (not (fl=? x y)))
  ((implies-or x y) (or (not x) y))
  ((shift-left x n) (arithmetic-shift x n))
  ((shift-right x n) (arithmetic-shift x (- n)))
  ((bitwise-nand x y) (bitwise-not (bitwise-and x y)))
  ((bitwise-eqv x y) (bitwise-not (bitwise-xor x y)))
  ((bitwise-nor x y) (bitwise-not (bitwise-ior x y))))

;;; The syntax

(define-syntax expr
  (syntax-rules ()
    ((_ item ...) (operand ((0 1000 0)) item ...))))

(define-syntax expr-form ; => (k result)
  (syntax-rules ()
    ((_ k item ...) (operand ((0 1000 0 k)) item ...))))

;; (operand stack item ...), where an operand or a prefix operator has to be
(define-syntax operand
  (syntax-rules ()
    ((_ s ((e ...)) . r) (arguments s ((e ...)) . r))
    ((_ s () . r) (syntax-error "expr: operand expected, not ()"))
    ((_ s (e ...) . r) (arguments s ((expr e ...)) . r))
    ((_ s (a . d) . r) (syntax-error "expr: invalid operand" (a . d)))
    ((_ s x . r) (prefix (s . r) . x))
    ((_ s) (syntax-error "expr: operand expected at the end of expression"))))

(define-syntax prefix
  (syntax-rules (- + not @ ? ~ fx- fx~ fl-)
    ((_ (s . r) . -) (operand ((1 30 0 -) . s) . r))
    ((_ (s . r) . +) (operand ((1 30 0 +) . s) . r))
    ((_ (s . r) . not) (operand ((1 30 0 not) . s) . r))
    ((_ (s . r) . @) (operand ((1 10 0 unbox) . s) . r))
    ((_ (s . r) . ?) (operand ((1 30 0 bool->int) . s) . r))
    ((_ (s . r) . ~) (operand ((1 30 0 bitwise-not) . s) . r))
    ((_ (s . r) . fx-) (operand ((1 30 0 fxneg) . s) . r))
    ((_ (s . r) . fx~) (operand ((1 30 0 fxnot) . s) . r))
    ((_ (s . r) . fl-) (operand ((1 30 0 fl-) . s) . r))
    ((_ (s . r) . x) (atom s x . r))))

(define-syntax atom
  (syntax-rules ()
    ((_ s (... id? x) . r) (arguments s (x) . r))
    ((_ s x . r) (operator s x . r))))

;; (arguments stack (callee argument ...) item ...); there can be no arguments at all
(define-syntax arguments
  (syntax-rules ()
    ((_ s (f a ...) ((e ...)) . r) (arguments s (f a ... (e ...)) . r))
    ((_ s (f) () . r) (operator s (f) . r))
    ((_ s call () . r) (syntax-error "expr: argument expected, not ()" call))
    ((_ s (f a ...) (e ...) . r) (arguments s (f a ... (expr e ...)) . r))
    ((_ s (f) . r) (operator s f . r))
    ((_ s call . r) (operator s call . r))))

;; (operator stack x item ...), where x is an operand that is complete, and an operator or
;; the end has to be next
(define-syntax operator
  (syntax-rules ()
    ((_ s x i . r) (base-infix (s x i . r) . i))
    ((_ ((0 p c)) x) x)
    ((_ ((0 p c k)) x) (k x))
    ((_ s x) (complete s x))))

(define-syntax define-infix
  (syntax-rules ::: ()
    ((_ table other (op . element) :::)
     (define-syntax table
       (syntax-rules (op :::)
         ((_ k . op) (infix element . k)) :::
         ((_ k . i) (other k . i)))))))

(define-infix base-infix base-syntax
  (+ 3 50 1 +) (- 3 50 2 -) (* 3 40 3 *) (/ 3 40 4 /) (and 3 130 5 and) (or 3 140 6 or)
  (= 4 80 1 =) (< 4 80 2 <) (> 4 80 3 >) (<= 4 80 4 <=) (>= 4 80 5 >=))

(define-syntax base-syntax
  (syntax-rules (if else as in)
    ((_ k . if) (infix (5 160 0) . k))
    ((_ k . else) (else-part . k))
    ((_ k . as) (infix (7 160 0) . k))
    ((_ k . in) (syntax-error "expr: in without as"))
    ((_ k . i) (more-infix k . i))))

(define-infix more-infix fx-infix
  (@ 2 10 0 vector-ref) (@. 2 10 0 list-ref) (@@ 2 10 0 bytevector-u8-ref) (** 2 20 0 expt)
  (// 2 40 0 quotient) (% 2 40 0 remainder) (!= 2 90 0 not=) (implies 2 150 0 implies-or)
  (<< 2 60 0 shift-left) (>> 2 60 0 shift-right) (& 3 100 7 bitwise-and)
  (^ 3 110 8 bitwise-xor) (: 3 120 9 bitwise-ior) (~& 2 100 0 bitwise-nand)
  (~^ 2 110 0 bitwise-eqv) (~: 2 120 0 bitwise-nor))

(define-infix fx-infix fl-infix
  (fx+ 2 50 0 fx+) (fx- 2 50 0 fx-) (fx* 2 40 0 fx*) (fx// 2 40 0 fxquotient)
  (fx% 2 40 0 fxremainder) (fx= 4 80 6 fx=?) (fx< 4 80 7 fx<?) (fx> 4 80 8 fx>?)
  (fx<= 4 80 9 fx<=?) (fx>= 4 80 10 fx>=?) (fx!= 2 90 0 fxnot=) (fx<< 2 60 0 fxsll)
  (fx>> 2 60 0 fxsra) (fx& 3 100 10 fxand) (fx^ 3 110 11 fxxor) (fx: 3 120 12 fxior))

(define-infix fl-infix no-infix
  (fl+ 2 50 0 fl+) (fl- 2 50 0 fl-) (fl* 2 40 0 fl*) (fl/ 2 40 0 fl/) (fl// 2 40 0 flquotient)
  (fl% 2 40 0 flremainder) (fl= 4 80 11 fl=?) (fl< 4 80 12 fl<?) (fl> 4 80 13 fl>?)
  (fl<= 4 80 14 fl<=?) (fl>= 4 80 15 fl>=?) (fl!= 2 90 0 flnot=))

(define-syntax no-infix
  (syntax-rules ()
    ((_ k . i) (syntax-error "expr: operator expected" i))))

;; (infix (kind p c operation ...) stack x item ...), where the first item is the operator
;; that the numbers are of: see how it compares to the top of the stack
(define-syntax infix
  (syntax-rules ()
    ((_ (n p c . o) ((m q d . f) . s) x . items)
     (place (n p c . o) ((m q d . f) . s) x items
       (... <= c d) (... <= d c) (... <= q p)))))

(define-syntax place
  (syntax-rules ()
    ;; the one on the stack is not complete yet
    ((_ (2 p c o) s x (i . r) b1 b2 #f) (operand ((2 p c o x) . s) . r))
    ((_ (3 p c o) s x (i . r) b1 b2 #f) (operand ((3 p c o x) . s) . r))
    ((_ (4 p c o) s x (i . r) b1 b2 #f) (operand ((4 p c o () x) . s) . r))
    ((_ (5 p c) s x (i . r) b1 b2 #f) (operand ((5 1000 0 x) . s) . r))
    ((_ (7 p c) s x (i . r) b1 b2 #f) (names s x () . r))
    ;; the same operator again, and another comparison after one
    ((_ (3 . e) ((3 p c o x ...) . s) y (i . r) #t #t #t) (operand ((3 p c o x ... y) . s) . r))
    ((_ (4 . e) ((4 p c o w x ...) . s) y (i . r) #t #t #t)
     (operand ((4 p c o w x ... y) . s) . r))
    ((_ (4 q d a) ((4 p c o w x ...) . s) y (i . r) b1 b2 #t)
     (operand ((4 p d a ((t y (o x ... t)) . w) t) . s) . r))
    ((_ e s x items b1 b2 #t) (complete s x . items))))

(define-syntax else-part
  (syntax-rules ()
    ((_ ((5 p c x) . s) y i . r) (operand ((6 160 0 x y) . s) . r))
    ((_ ((0 . f)) x i . r) (syntax-error "expr: else without if"))
    ((_ s x i . r) (complete s x i . r))))

(define-syntax names
  (syntax-rules (in)
    ((_ s x l in . r) (operand ((7 160 0 x l) . s) . r))
    ((_ s x (n ...) (... id? i) . r) (names s x (n ... i) . r))
    ((_ s x l) (syntax-error "expr: as without in"))
    ((_ s x l i . r) (syntax-error "expr: invalid name after as" i))))

;; (complete stack x item ...): x is the last operand for the top of the stack
(define-syntax complete
  (syntax-rules ()
    ((_ ((2 p c o x) . s) y . r) (operator s (o x y) . r))
    ((_ ((3 p c o x ...) . s) y . r) (operator s (o x ... y) . r))
    ((_ ((1 p c o) . s) x . r) (operator s (o x) . r))
    ((_ ((4 p c o w x ...) . s) y . r) (chain w (o x ... y) s . r))
    ((_ ((5 . f) . s) y . r) (syntax-error "expr: if without else"))
    ((_ ((6 p c x y) . s) z . r) (operator s (if y x z) . r))
    ((_ ((7 p c x l) . s) y . r) (operator s (let-values ((l x)) y) . r))))

(define-syntax chain
  (syntax-rules ()
    ((_ () x s . r) (operator s x . r))
    ((_ ((t y comparison) . w) x s . r)
     (chain w (let ((t y)) (and comparison x)) s . r))))

))
