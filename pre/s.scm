
;---------------------------------------------------------------------------------------------
; SCHEME LIBRARY
;---------------------------------------------------------------------------------------------


;---------------------------------------------------------------------------------------------
; Derived expression types
;---------------------------------------------------------------------------------------------

; builtins:
;
; (quote const)
; (set! id expr)
; (set& id)
; (if expr1 expr2)
; (if expr1 expr2 expr3)
; (begin expr ...)
; (lambda args expr ...)
; (lambda* [arity expr] ...)
; (body expr ...) -- lexical scope for definitions
; (letcc id expr) 
; (withcc expr expr ...) 
; (define id expr)
; (define (id . args) expr ...)
; (define-syntax kw form)
; (syntax-lambda (id ...) form ...) 
; (syntax-rules (lit ...) [pat templ] ...) 
; (syntax-rules ellipsis (lit ...) [pat templ] ...)
; (cond-expand [ftest exp ...] ...) 

(define-syntax let-syntax
  (syntax-rules ()
    [(_ ([kw init] ...))
     (begin)]
    [(_ ([kw init] ...) . forms)
     ((syntax-lambda (kw ...) . forms)
      init ...)]))

(define-syntax letrec-syntax
  (syntax-rules ()
    [(_ ([key trans] ...) . forms) 
     (body (define-syntax key trans) ... . forms)]))

(define-syntax letrec
  (syntax-rules ()
    [(_ ([var init] ...) . forms)
     (body (define var init) ... . forms)]))

(define-syntax letrec*
  (syntax-rules ()
    [(_ ([var expr] ...) . forms)
     (let ([var #f] ...)
       (set! var expr)
       ...
       (body . forms))]))

(define-syntax let
  (syntax-rules ()
    [(_ () . forms) (body . forms)]
    [(_ ([var init] ...) . forms)
     ((lambda (var ...) . forms) init ...)]
    [(_ name ([var init] ...) . forms)
     ((letrec ((name (lambda (var ...) . forms))) name) init ...)]))

(define-syntax let*
  (syntax-rules ()
    [(_ () . forms) 
     (body . forms)]
    [(_ (first . more) . forms)
     (let (first) (let* more . forms))]))

(define-syntax let*-values
  (syntax-rules ()
    [(_ () . forms) (body . forms)]
    [(_ ([(a) x] . b*) . forms) (let ([a x]) (let*-values b* . forms))]
    [(_ ([aa x] . b*) . forms) (call-with-values (lambda () x) (lambda aa (let*-values b* . forms)))]))

(define-syntax %let-values-loop
  (syntax-rules ()
    [(_ (new-b ...) new-aa x map-b* () () . forms)
     (let*-values (new-b ... [new-aa x]) (let map-b* . forms))]
    [(_ (new-b ...) new-aa old-x map-b* () ([aa x] . b*) . forms)
     (%let-values-loop (new-b ... [new-aa old-x]) () x map-b* aa b* . forms)]
    [(_ new-b* (new-a ...) x (map-b ...) (a . aa) b* . forms)
     (%let-values-loop new-b* (new-a ... tmp-a) x (map-b ... [a tmp-a]) aa b* . forms)]
    [(_ new-b* (new-a ...) x (map-b ...) a b* . forms) 
     (%let-values-loop new-b* (new-a ... . tmp-a) x (map-b ... [a tmp-a]) () b* . forms)]))

(define-syntax let-values
  (syntax-rules ()
    [(_ () . forms) (let () . forms)]
    [(_ ([aa x] . b*) . forms)
     (%let-values-loop () () x () aa b* . forms)]))

(define-syntax %define-values-loop
  (syntax-rules ()
    [(_ new-aa ([a tmp-a] ...) () x)
     (begin
       (define a (begin)) ...
       (define () (call-with-values (lambda () x) (lambda new-aa (set! a tmp-a) ...))))]
    [(_ (new-a ...) (map-a ...) (a . aa) x) 
     (%define-values-loop (new-a ... tmp-a) (map-a ... [a tmp-a]) aa x)]
    [(_ (new-a ...) (map-a ...) a x) 
     (%define-values-loop (new-a ... . tmp-a) (map-a ... [a tmp-a]) () x)]))

(define-syntax define-values
  (syntax-rules ()
    [(_ () x) (define () (call-with-values (lambda () x) (lambda ())))] ; use idless define
    [(_ aa x) (%define-values-loop () () aa x)]))

(define-syntax and
  (syntax-rules ()
    [(_) #t]
    [(_ test) test]
    [(_ test . tests) (if test (and . tests) #f)]))

(define-syntax or
  (syntax-rules ()
    [(_) #f]
    [(_ test) test]
    [(_ test . tests) (let ([x test]) (if x x (or . tests)))]))

(define-syntax cond ; + body support
  (syntax-rules (else =>)
    [(_) #f]
    [(_ (else . exps)) (body . exps)]
    [(_ (x) . rest) (or x (cond . rest))]
    [(_ (x => proc) . rest) (let ([tmp x]) (cond [tmp (proc tmp)] . rest))]
    [(_ (x . exps) . rest) (if x (body . exps) (cond . rest))]))

(define-syntax %case-test
  (syntax-rules () 
    [(_ k ()) #f]
    [(_ k (datum)) (eqv? k 'datum)] 
    [(_ k data) (memv k 'data)]))

(define-syntax %case ; + body support
  (syntax-rules (else =>)
    [(_ key) (begin)]
    [(_ key (else => resproc))
     (resproc key)]
    [(_ key (else expr ...))
     (body expr ...)]
    [(_ key ((datum ...) => resproc) . clauses)
     (if (%case-test key (datum ...))
         (resproc key)
         (%case key . clauses))]
    [(_ key ((datum ...) expr ...) . clauses)
     (if (%case-test key (datum ...))
         (body expr ...)
         (%case key . clauses))]))

(define-syntax case ; + body support
  (syntax-rules ()
    [(_ x . clauses) (let ([key x]) (%case key . clauses))]))

(define-syntax %do-step 
  (syntax-rules () 
    [(_ x) x] [(_ x y) y]))

(define-syntax do ; + body support
  (syntax-rules ()
    [(_ ([var init step ...] ...)
       [test expr ...]
       command ...)
     (let loop ([var init] ...)
       (if test
           (body expr ...)
           (let () command ... 
             (loop (%do-step var step ...) ...))))]))

(define-syntax quasiquote
  (syntax-rules (unquote unquote-splicing quasiquote quote)
    [(_ x) (quasiquote 0 () x 7)]
    [(_ 0 () ,x s . a*) (quasiquote s x . a*)]
    [(_ 0 () (,@x) s . a*) (quasiquote s x . a*)] ; popular extension
    [(_ 0 () (,@x . y) s . a*) (quasiquote 0 () y 1 x s . a*)]
    [(_ 0 d `x s . a*) (quasiquote 0 (d) (x) 2 quasiquote s . a*)]
    [(_ 0 (d) ,x s . a*) (quasiquote 0 d (x) 2 unquote s . a*)]
    [(_ 0 (d) ,@x s . a*) (quasiquote 0 d (x) 2 unquote-splicing s . a*)]
    [(_ 0 d (x . y) s . a*) (quasiquote 0 d x 3 d y s . a*)]
    [(_ 0 d #(x ...) s . a*) (quasiquote 0 d (x ...) 5 s . a*)]
    [(_ 0 d #&x s . a*) (quasiquote 0 d x 6 s . a*)]
    [(_ 0 d x s . a*) (quasiquote s 'x . a*)]
    [(_ 1 'y '(x ...) s . a*) (quasiquote s '(x ... . y) . a*)]
    [(_ 1 y x s . a*) (quasiquote s (append x y) . a*)]
    [(_ 2 'y c s . a*) (quasiquote s '(c . y) . a*)]
    [(_ 2 y c s . a*) (quasiquote s (cons 'c y) . a*)]
    [(_ 3 x d y s . a*) (quasiquote 0 d y 4 x s . a*)]
    [(_ 4 'y 'x s . a*) (quasiquote s '(x . y) . a*)]
    [(_ 4 y x s . a*) (quasiquote s (cons x y) . a*)]
    [(_ 5 '(x ...) s . a*) (quasiquote s '#(x ...) . a*)]
    [(_ 5 x s . a*) (quasiquote s (list->vector x) . a*)]
    [(_ 6 'x s . a*) (quasiquote s '#&x . a*)]
    [(_ 6 x s . a*) (quasiquote s (box x) . a*)]
    [(_ 7 x) x]))

(define-syntax when ; + body support
  (syntax-rules ()
    [(_ test . rest) (if test (body . rest))]))

(define-syntax unless ; + body support
  (syntax-rules ()
    [(_ test . rest) (if (not test) (body . rest))]))

(define-syntax case-lambda
  (syntax-rules ()
    [(_ [args . forms] ...) (lambda* [args (lambda args . forms)] ...)]))

;---------------------------------------------------------------------------------------------
; Delayed evaluation
;---------------------------------------------------------------------------------------------

(define promise? box?)

; [cco] R7RS 4.2.5: make-promise returns its argument when that argument is
; already a promise, so the exported procedure tests before it wraps, and
; delay uses the private constructor.  See doc/internals/notes.md, note 14.
(define (make-eager-promise o) (box (cons #t o)))
(define (make-lazy-promise o) (box (cons #f o)))

(define (make-promise o) (if (box? o) o (make-eager-promise o)))

(define (force p)
  (let ([pc (unbox p)])
    (if (car pc)
        (cdr pc)
        (let* ([newp ((cdr pc))] [pc (unbox p)])
          (unless (car pc)
            (set-car! pc (car (unbox newp)))
            (set-cdr! pc (cdr (unbox newp)))
            (set-box! newp pc))
          (force p)))))

(define-syntax delay-force
  (syntax-rules () [(_ x) (make-lazy-promise (lambda () x))]))

(define-syntax delay
  (syntax-rules () [(_ x) (delay-force (make-eager-promise x))]))


;---------------------------------------------------------------------------------------------
; Dynamic bindings
;---------------------------------------------------------------------------------------------

(define make-parameter
  (case-lambda
    [(value) 
     (case-lambda 
       [() value]
       [(x) (set! value x)]
       [(x s) (if s (set! value x) x)])]
    [(init converter)
     (let ([value (converter init)])
       (case-lambda 
         [() value]
         [(x) (set! value (converter x))]
         [(x s) (if s (set! value x) (converter x))]))]))

; bindings in effect in the running thread, innermost first, for the scheduler of
; (srfi 18); see doc/internals/notes.md [51]. A binding is a pair of a parameter
; and the value it hides. Any procedure that follows the protocol of parameters
; can be bound, so (p) and (p v #t) can run any code, and can fail. A binding is on the
; list only after its value is set, and leaves it together with those above it,
; which are there if setting something back has failed. It holds the parameter
; itself until the hidden value is known: if (p) fails, there is nothing to set
; back when the winder is left [cco]
(define *param-bindings* '())
(define (%param-bindings) *param-bindings*)
(define (%set-param-bindings! l) (set! *param-bindings* l))

(define (%bind-param! b new)
  (let ([p (car b)])
    (set-cdr! b (p))
    (p new #t)
    (set! *param-bindings* (cons b *param-bindings*))))

(define (%unbind-param! b)
  (unless (eq? (cdr b) (car b))
    ((car b) (cdr b) #t)
    (let ([l (memq b *param-bindings*)])
      (if l (set! *param-bindings* (cdr l))))))

(define-syntax %parameterize-loop
  (syntax-rules ()
    [(_ ([b new param value] ...) (last-b ...) () body)
     (let ([b (let ([p param]) (cons p p))] ...)
       (let ([new ((car b) value #f)] ...)
         (dynamic-wind
           (lambda () (%bind-param! b new) ...)
           (lambda () . body)
           (lambda () (%unbind-param! last-b) ...))))]
    [(_ (arg ...) bs ([param value] . rest) body)
     (%parameterize-loop (arg ... [b new param value]) (b . bs) rest body)]))

(define-syntax parameterize
  (syntax-rules ()
    [(_ ([param value] ...) . body)
     (%parameterize-loop () () ([param value] ...) body)]))


;---------------------------------------------------------------------------------------------
; Record type definitions
;---------------------------------------------------------------------------------------------

; integrables:
;
; (record? x (rtd))
; (make-record rtd n (fill #f))
; (record-length r)
; (record-ref r i)
; (record-set! r i v)

(define *rtd-count* 0) 
(define (new-record-type name fields)
  ; an rtd may be any object but #f -- records are told apart by eq? on it -- so this
  ; could be (cons name fields); a symbol is kept because it prints readably, and the
  ; :count in it shows which of several record types of that name this one is
  ; NOTE: R7RS requires d-r-t records to be generative, so we have to "gensym" rtds
  (set! *rtd-count* (+ *rtd-count* 1))
  (string->symbol (string-append "rtd://" (symbol->string name) 
                                 ":" (number->string *rtd-count*))))
  
; see http://okmij.org/ftp/Scheme/macro-symbol-p.txt
(define-syntax %id-eq?? 
  (syntax-rules ()
    [(_ id b kt kf)
     ((syntax-lambda (id ok) ((syntax-rules () [(_ b) (id)]) ok))
      (syntax-rules () [(_) kf]) (syntax-rules () [(_) kt]))]))

(define-syntax %id-assq??
  (syntax-rules ()
    [(_ id () kt kf) 
     kf]
    [(_ id ([id0 . r0] . idr*) kt kf) 
     (%id-eq?? id id0 (kt . r0) (%id-assq?? id idr* kt kf))]))
 
(define-syntax %drt-init
  (syntax-rules ()
    [(_  r () fi* (x ...)) 
     (begin x ... r)]
    [(_  r (id0 . id*) fi* (x ...))
     (%id-assq?? id0 fi* 
       (syntax-rules () [(_ i0) (%drt-init r id* fi* (x ... (record-set! r i0 id0)))]) 
       (syntax-error "id in define-record-type constructor is not a field:" id0))]))

(define-syntax %drt-unroll
  (syntax-rules ()
    [(_ rtn (consn id ...) predn () ([f i] ...) ([a ia] ...) ([m im] ...))
     (begin
       (define rtn 
         (new-record-type 'rtn '(f ...)))
       (define consn 
         (lambda (id ...) 
           (let ([r (make-record rtn (syntax-length (f ...)))])
             (%drt-init r (id ...) ([f i] ...) ()))))
       (define predn 
         (lambda (obj) (record? obj rtn)))
       (define a 
         (lambda (obj) (record-ref obj ia)))
       ...
       (define m 
         (lambda (obj val) (record-set! obj im val)))
       ...)]
    ; an index is the count of the names before it; counting the [f i] pairs
    ; would put copies of all the earlier indices into every new one [cco]
    [(_ rtn cf* predn ([fn accn] fam ...) ([f i] ...) (ai ...) (mi ...))
     (%drt-unroll rtn cf* predn (fam ...) 
       ([f i] ... [fn (syntax-length (f ...))]) 
       (ai ... [accn (syntax-length (f ...))]) 
       (mi ...))]
    [(_  rtn cf* predn ([fn accn modn] fam ...) ([f i] ...) (ai ...) (mi ...))
     (%drt-unroll rtn cf* predn (fam ...) 
       ([f i] ... [fn (syntax-length (f ...))]) 
       (ai ... [accn (syntax-length (f ...))]) 
       (mi ... [modn (syntax-length (f ...))]))]))

(define-syntax define-record-type
  (syntax-rules ()
    [(_ rtn (consn id ...) predn (fn . am) ...)
     (%drt-unroll rtn (consn id ...) predn ((fn . am) ...) () () ())]))


;---------------------------------------------------------------------------------------------
; Equivalence predicates
;---------------------------------------------------------------------------------------------

; integrables:
;
; (eq? x y)
; (eqv? x y)
; (equal? x y)


;---------------------------------------------------------------------------------------------
; Boxes, aka cells
;---------------------------------------------------------------------------------------------

; integrables:
;
; (box? x)
; (box x)
; (unbox x)
; (set-box! x y)


;---------------------------------------------------------------------------------------------
; Exact integer numbers (fixnums)
;---------------------------------------------------------------------------------------------

; integrables:
;
; (fixnum? o)
; (fxzero? x)
; (fxpositive? x)
; (fxnegative? x)
; (fxeven? x)
; (fxodd? x)
; (fx+ x ...)
; (fx* x ...)
; (fx- x y ...)
; (fx/ x y ...)
; (fxquotient x y)
; (fxremainder x y)
; (fxmodquo x y) +
; (fxmodulo x y) 
; (fxeucquo x y) + a.k.a. euclidean-quotient, R6RS div
; (fxeucrem x y) + a.k.a. euclidean-remainder, R6RS mod
; (fxneg x)
; (fxabs x)
; (fx<? x y z ...)
; (fx<=? x y z ...)
; (fx>? x y z ...)
; (fx>=? x y z ...)
; (fx=? x y z ...)
; (fx!=? x y) +
; (fxmin x y)
; (fxmax x y)
; (fxneg x)
; (fxabs x)
; (fxgcd x y)
; (fxexpt x y)
; (%fxsqrt x (box #f))
; (fxnot x)
; (fxand x ...)
; (fxior x ...)
; (fxxor x ...)
; (fxsll x y)
; (fxsra x y)
; (fxsrl x y)
; (fxlength x)
; (fxbit-count x)
; (fixnum->flonum x)
; (fixnum->string x (radix 10))
; (string->fixnum s (radix 10))

;TBD:
;
;fx-greatest
;fx-least


;---------------------------------------------------------------------------------------------
; Inexact floating-point numbers (flonums)
;---------------------------------------------------------------------------------------------

; integrables:
;
; (flonum? o)
; (flzero? x)
; (flpositive? x)
; (flnegative? x)
; (flinteger? x)
; (flnan? x)
; (flinfinite? x)
; (flfinite? x)
; (fleven? x)
; (flodd? x)
; (fl+ x ...)
; (fl* x ...)
; (fl- x y ...)
; (fl/ x y ...)
; (flneg x)
; (flabs x)
; (flgcd x y)
; (flexpt x y)
; (flsqrt x)
; (flfloor x)
; (flceiling x)
; (fltruncate x)
; (flround x)
; (flexp x)
; (fllog x (base fl-e))
; (flsin x)
; (flcos x)
; (fltan x)
; (flasin x)
; (flacos x)
; (flatan (y) x)
; (fl<? x y z ...)
; (fl<=? x y z ...)
; (fl>? x y z ...)
; (fl>=? x y z ...)
; (fl=? x y z ...)
; (fl!=? x y) +
; (flmin x y)
; (flmax x y)
; (flonum->fixnum x)
; (flonum->string x)
; (string->flonum s)


;---------------------------------------------------------------------------------------------
; Numbers (fixnums, flonums, ...)
;---------------------------------------------------------------------------------------------

; integrables:
;
; (number? x)
; (complex? x)
; (real? x)
; (rational? x)
; (integer? x)
; (exact? x)
; (inexact? x)
; (exact-integer? x)
; (finite? x)
; (infinite? x)
; (nan? x)
; (= x y z ...)
; (< x y z ...)
; (> x y z ...)
; (<= x y z ...)
; (>= x y z ...)
; (zero? x)
; (positive? x)
; (negative? x)
; (odd? x)
; (even? x)
; (max x y ...) 
; (min x y ...) 
; (+ x ...)
; (* x ...)
; (- x y ...)
; (/ x y ...)
; (abs x)
; (floor-quotient x y)
; (floor-remainder x y)
; (truncate-quotient x y)
; (truncate-remainder x y)
; (quotient x y) == truncate-quotient
; (remainder x y) == truncate-remainder
; (modulo x y) == floor-remainder
; (gcd x y)
; (floor x)
; (ceiling x)
; (truncate x)
; (round x)
; (exp x)
; (log x (base fl-e))
; (sin x)
; (cos x)
; (tan x)
; (asin x)
; (acos x)
; (atan (y) x)
; (sqrt x)
; (expt x y)
; (inexact x)
; (exact x)
; (numerator x)
; (denominator x)
; (magnitude x)
; (angle x)
; (make-rectangular r i)
; (make-polar m a)
; (%gsqrt x (box #f)) +
; (bitwise-not x) +
; (bitwise-and x ...) +
; (bitwise-ior x ...) +
; (bitwise-xor x ...) +
; (arithmetic-shift x y) +
; (integer-length x) +
; (bit-count) +
; (bignum? x) +
; (ratnum? x) +
; (compnum? x) +
; (rectnum? x) +
; (number->string x (radix 10))
; (string->number x (radix 10))

(define (floor/ x y)
  (values (floor-quotient x y) (floor-remainder x y)))

(define (truncate/ x y)
  (values (truncate-quotient x y) (truncate-remainder x y)))

; abs on the way IN leaves the fixnum range for the least fixnum, and a towerless
; build has no bignum behind it, so (lcm -536870912 0) came out 0.0 where it is 0.
; A zero argument makes the result zero whatever the other is, so that case never
; needs the gcd; the sign is taken once at the end.  Both builds answer the same.
; The shortcut carries exactness, so that an inexact argument still gives 0.0:
; 6.2.2 permits the exact zero, but (lcm 32.0 -36) is inexact there and the
; compiled library's copy answers the same way.
(define (lcm . args)
  (if (null? args) 1
      (let loop ([x (car args)] [args (cdr args)])
        (if (null? args) (abs x)
            (let ([y (car args)])
              (if (or (zero? x) (zero? y))
                  (loop (if (and (exact? x) (exact? y)) 0 0.0) (cdr args))
                  (let ([g (gcd x y)])
                    (loop (* (quotient x g) y) (cdr args)))))))))

(define rationalize ; Alan Bawden's algorithm
  (letrec
    ([rat1 (lambda (x y)
             (cond [(> x 0) (rat2 x y)]
                   [(< y 0) (- (rat2 (- y) (- x)))]
                   [else (if (and (exact? x) (exact? y)) 0 0.0)]))]
     [rat2 (lambda (x y)
             (let ([fx (floor x)] [fy (floor y)])
               (cond [(= fx x) fx]
                     [(= fx fy) (+ fx (/ (rat2 (/ (- y fy)) (/ (- x fx)))))]
                     [else (+ fx 1)])))])
    (lambda (x e)
      (unless (real? x) (error "rationalize: not a real number" x))
      (unless (real? e) (error "rationalize: not a real number" e))
      (let ([x (- x e)] [y (+ x e)])
        (cond [(< x y) (rat1 x y)] [(< y x) (rat1 y x)] [else x])))))

(define (square x) (* x x))

(define (exact-integer-sqrt x)
  (let* ([rem 0] [srt (%gsqrt x (set& rem))])
    (values srt rem)))


;---------------------------------------------------------------------------------------------
; Booleans
;---------------------------------------------------------------------------------------------

; integrables:
;
; (boolean? x)
; (not x)
; (boolean=? x y z ...)


;---------------------------------------------------------------------------------------------
; Null and Pairs
;---------------------------------------------------------------------------------------------

; integrables:
;
; (null? x)
; (pair? x)
; (cons x y)
; (car p)
; (cdr p)
; (set-car! p v)
; (set-cdr! p v)
; (caar p)
; ...
; (cddddr p)


;---------------------------------------------------------------------------------------------
; Lists
;---------------------------------------------------------------------------------------------

; integrables:
;
; (list? x)
; (list x ...)
; (make-list n (i #f))
; (length l)
; (list-ref l i)
; (list-set! l i x)
; (list-cat l1 l2)  + 2-arg append
; (memq v l)  ; TODO: make sure memq doesn't fail on improper/circular list
; (memv v l)  ; TODO: make sure memv doesn't fail on improper/circular list
; (meme v l)  + 2-arg member; TODO: make sure meme checks list ^
; (assq v y)   
; (assv v y) ; TODO: make sure assv checks list
; (asse v y) + 2-arg assoc; TODO: make sure asse checks list ^
; (list-tail l i)
; (last-pair l)
; (reverse l)
; (reverse! l) +
; (list-copy l) ; TODO: make sure list-copy checks list for circularity
; (circular? x) +

(define (%append . args)
  (let loop ([args args])
    (cond [(null? args) '()]
          [(null? (cdr args)) (car args)]
          [else (list-cat (car args) (loop (cdr args)))])))

(define-syntax append
  (syntax-rules ()
    [(_) '()] [(_ x) x]
    [(_ x y) (list-cat x y)]
    [(_ x y z ...) (list-cat x (append y z ...))]
    [_ %append]))

(define (%member v l . ?eq)
  (if (null? ?eq) 
      (meme v l)
      (let loop ([v v] [l l] [eq (car ?eq)])
        (and (pair? l) 
             (if (eq v (car l)) 
                 l 
                 (loop v (cdr l) eq))))))

(define-syntax member
  (syntax-rules ()
    [(_ v l) (meme v l)] 
    [(_ . args) (%member . args)]
    [_ %member]))

(define (%assoc v al . ?eq)
  (if (null? ?eq) 
      (asse v al)
      (let loop ([v v] [al al] [eq (car ?eq)])
        (and (pair? al) 
             (if (eq v (caar al)) 
                 (car al) 
                 (loop v (cdr al) eq))))))

(define-syntax assoc
  (syntax-rules ()
    [(_ v al) (asse v al)] 
    [(_ . args) (%assoc . args)]
    [_ %assoc]))

; [cco] This is the RESIDUAL list-copy: a call in call position becomes the
; lcpy instruction, which is iterative C, so the recursion here was reached
; only through a reference -- (map list-copy ls), (apply list-copy ...), or
; binding the name to a variable.  It still overflowed between 50,000 and
; 100,000 elements, which is worse than the compiled clib managed, and it was
; invisible precisely because the common path never goes through it.  Copy
; forward and close each cell with set-cdr! over a pair this loop allocated
; itself: no stack, and the contract is unchanged -- the cars are shared, an
; improper tail arrives as itself, a non-list comes back as it was.
; See doc/internals/notes.md, note 27.
(define (list-copy obj)
  (if (pair? obj)
      (let ([head (cons (car obj) '())])
        (let loop ([src (cdr obj)] [last head])
          (if (pair? src)
              (let ([cell (cons (car src) '())])
                (set-cdr! last cell)
                (loop (cdr src) cell))
              (begin (set-cdr! last src) head))))
      obj))

; [cco] iterative for the reason list-copy above is: the index is a count,
; so a caller may legitimately ask for a long prefix
(define (list-head list index) ; +
  (if (zero? index)
      '()
      (let ([head (cons (car list) '())])
        (let loop ([src (cdr list)] [index (- index 1)] [last head])
          (if (zero? index)
              head
              (let ([cell (cons (car src) '())])
                (set-cdr! last cell)
                (loop (cdr src) (- index 1) cell)))))))

(define (%list* x . l)
  (let loop ([x x] [l l])
    (if (null? l) x (cons x (loop (car l) (cdr l))))))

(define-syntax list*
  (syntax-rules ()
    [(_ x) x]
    [(_ x y) (cons x y)]
    [(_ x y z ...) (cons x (list* y z ...))]
    [(_ . args) (%list* . args)]
    [_ %list*]))

(define-syntax cons* list*)

; [cco] iterative, as list-copy and list-head above
(define (list-diff l t) ; +
  (if (or (null? l) (eq? l t))
      '()
      (let ([head (cons (car l) '())])
        (let loop ([src (cdr l)] [last head])
          (if (or (null? src) (eq? src t))
              head
              (let ([cell (cons (car src) '())])
                (set-cdr! last cell)
                (loop (cdr src) cell)))))))

(define (andmap p l) ; +
  (if (pair? l) (and (p (car l)) (andmap p (cdr l))) #t))

(define (ormap p l) ; +
  (if (pair? l) (or (p (car l)) (ormap p (cdr l))) #f))

(define (memp p l) ; +
  (and (pair? l) (if (p (car l)) l (memp p (cdr l))))) 

(define (assp p l) ; +
  (and (pair? l) (if (p (caar l)) (car l) (assp p (cdr l))))) 

(define (posq x l) ; +
  (let loop ([l l] [n 0])
    (cond [(null? l) #f]
          [(eq? x (car l)) n]
          [else (loop (cdr l) (fx+ n 1))])))

(define (rassq x al) ; +
  (and (pair? al)
        (let ([a (car al)])
          (if (eq? x (cdr a)) a (rassq x (cdr al))))))


;---------------------------------------------------------------------------------------------
; Symbols
;---------------------------------------------------------------------------------------------

; integrables:
;
; (symbol? x)
; (symbol->string y)
; (string->symbol s)
; (symbol=? x y z ...)

(define (string-ci->symbol s) ; + for r5rs environment
  (string->symbol (string-foldcase s)))

(define (symbol-append . syms) ; +
  (string->symbol (apply-to-list string-append (%map1 symbol->string syms))))


;---------------------------------------------------------------------------------------------
; Characters
;---------------------------------------------------------------------------------------------

; integrables:
;
; (char? x)
; (char-cmp c1 c2) +
; (char=? c1 c2 c ...)
; (char<? c1 c2 c ...)
; (char>? c1 c2 c ...)
; (char<=? c1 c2 c ...)
; (char>=? c1 c2 c ...)
; (char-ci-cmp c1 c2) +
; (char-ci=? c1 c2 c ...)
; (char-ci<? c1 c2 c ...)
; (char-ci>? c1 c2 c ...)
; (char-ci<=? c1 c2 c ...)
; (char-ci>=? c1 c2 c ...)
; (char-alphabetic? c)
; (char-numeric? x)
; (char-whitespace? c)
; (char-upper-case? c)
; (char-lower-case? c)
; (char-upcase c)
; (char-downcase c)
; (char-foldcase c)
; (digit-value c)
; (char->integer c) 
; (integer->char n)


;---------------------------------------------------------------------------------------------
; Strings
;---------------------------------------------------------------------------------------------

; integrables:
;
; (string? x)
; (string c ...)
; (make-string n (i #\space))
; (string-length s)
; (string-ref x i)
; (string-set! x i v)
; (list->string l)
; (%string->list1 s) + 
; (string-cat s1 s2) +
; (string-append s ...)
; (substring s from to)
; (string-position s c) +
; (string-cmp s1 s2) +
; (string=? s1 s2 s ...)
; (string<? s1 s2 s ...)
; (string>? s1 s2 s ...)
; (string<=? s1 s2 s ...)
; (string>=? s1 s2 s ...)
; (string-ci-cmp s1 s2) +
; (string-ci=? s1 s2 s ...)
; (string-ci<? s1 s2 s ...)
; (string-ci>? s1 s2 s ...)
; (string-ci<=? s1 s2 s ...)
; (string-ci>=? s1 s2 s ...)
; (string-upcase s)
; (string-downcase s)
; (string-foldcase s)

; [cco] string-ref and string-set! have to count characters from the start of
; a non-ASCII string, so a loop over a string goes through a list instead:
; string->list, list->string, substring, and string-splice! take one pass each
(define (substring->list str start end)
  (%string->list1 (substring str start end)))

(define %string->list
  (case-lambda
     [(str) (%string->list1 str)]
     [(str start) (substring->list str start (string-length str))]
     [(str start end) (substring->list str start end)]))

(define-syntax string->list
  (syntax-rules ()
    [(_ x) (%string->list1 x)]
    [(_ . r) (%string->list . r)]
    [_ %string->list]))

(define (substring-copy! to at from start end)
  (let ([limit (fxmin end (fx+ start (fx- (string-length to) at)))])
    (when (fx<? start limit)
      (string-splice! to at (substring from start limit)))))

(define string-copy!
  (case-lambda
     [(to at from) (substring-copy! to at from 0 (string-length from))]
     [(to at from start) (substring-copy! to at from start (string-length from))]
     [(to at from start end) (substring-copy! to at from start end)]))

(define string-copy 
  (case-lambda
     [(str) (substring str 0 (string-length str))]  ; TODO: %scpy ?
     [(str start) (substring str start (string-length str))]
     [(str start end) (substring str start end)]))

(define (substring-fill! str c start end)
  (when (fx<? start end)
    (string-splice! str start (make-string (fx- end start) c))))

(define string-fill!
  (case-lambda
     [(str c) (substring-fill! str c 0 (string-length str))]
     [(str c start) (substring-fill! str c start (string-length str))]
     [(str c start end) (substring-fill! str c start end)]))

(define (substring->vector str start end)
  (list->vector (substring->list str start end)))

(define string->vector
  (case-lambda
     [(str) (substring->vector str 0 (string-length str))]
     [(str start) (substring->vector str start (string-length str))]
     [(str start end) (substring->vector str start end)]))

(define (string-trim-whitespace s) ; +
  (let floop ([from 0] [len (string-length s)])
    (if (and (< from len) (char-whitespace? (string-ref s from)))
        (floop (+ from 1) len)
        (let tloop ([to len])
          (if (and (> to from) (char-whitespace? (string-ref s (- to 1))))
              (tloop (- to 1))
              (if (and (= from 0) (= to len)) 
                  s
                  (substring s from to)))))))   


;---------------------------------------------------------------------------------------------
; Vectors
;---------------------------------------------------------------------------------------------

; integrables:
;
; (vector? x)
; (vector x ...)
; (make-vector n (i #f))
; (vector-append v ...)
; (vector-length v)
; (vector-ref v i)
; (vector-set! v i x)
; (%vector->list1 v) +
; (list->vector l)
; (vector-cat v1 v2) +

(define (subvector->list vec start end)
  (let loop ([i (fx- end 1)] [l '()])
    (if (fx<? i start) l (loop (fx- i 1) (cons (vector-ref vec i) l)))))

(define %vector->list
  (case-lambda
     [(vec) (%vector->list1 vec)]
     [(vec start) (subvector->list vec start (vector-length vec))]
     [(vec start end) (subvector->list vec start end)]))

(define-syntax vector->list
  (syntax-rules ()
    [(_ x) (%vector->list1 x)]
    [(_ . r) (%vector->list . r)]
    [_ %vector->list]))

(define (subvector-copy! to at from start end)
  (let ([limit (fxmin end (fx+ start (fx- (vector-length to) at)))])
    (if (fx<=? at start)
        (do ([i at (fx+ i 1)] [j start (fx+ j 1)]) 
          [(fx>=? j limit)]
          (vector-set! to i (vector-ref from j)))
        (do ([i (fx+ at (fx- (fx- end start) 1)) (fx- i 1)] [j (fx- limit 1) (fx- j 1)])
          [(fx<? j start)]
          (vector-set! to i (vector-ref from j))))))

(define vector-copy!
  (case-lambda
     [(to at from) (subvector-copy! to at from 0 (vector-length from))]
     [(to at from start) (subvector-copy! to at from start (vector-length from))]
     [(to at from start end) (subvector-copy! to at from start end)]))

(define (subvector vec start end)  ; TODO: %vsub?
  (let ([v (make-vector (fx- end start))])
    (subvector-copy! v 0 vec start end)
    v))

(define vector-copy
  (case-lambda
     [(vec) (subvector vec 0 (vector-length vec))] ; TODO: %vcpy ?
     [(vec start) (subvector vec start (vector-length vec))]
     [(vec start end) (subvector vec start end)]))

(define (subvector-fill! vec x start end)
  (do ([i start (fx+ i 1)]) [(fx>=? i end)] (vector-set! vec i x)))

(define vector-fill!
  (case-lambda
     [(vec x) (subvector-fill! vec x 0 (vector-length vec))]
     [(vec x start) (subvector-fill! vec x start (vector-length vec))]
     [(vec x start end) (subvector-fill! vec x start end)]))

(define (subvector->string vec start end)
  (list->string (subvector->list vec start end)))

(define vector->string
  (case-lambda
     [(vec) (subvector->string vec 0 (vector-length vec))]
     [(vec start) (subvector->string vec start (vector-length vec))]
     [(vec start end) (subvector->string vec start end)]))


;---------------------------------------------------------------------------------------------
; Bytevectors
;---------------------------------------------------------------------------------------------

; integrables:
;
; (bytevector? x)
; (make-bytevector n (u8 0))
; (bytevector-append b ...)
; (bytevector u8 ...)
; (bytevector-length b)
; (bytevector-u8-ref b i)
; (bytevector-u8-set! b i u8)
; (list->bytevector l) +
; (subbytevector b from to) +
; (bytevector=? b1 b2 b ...)
; (subutf8->string b from to) +
; (substring->utf8 s from to) +

(define (subbytevector->list bvec start end)
  (let loop ([i (fx- end 1)] [l '()])
    (if (fx<? i start) l (loop (fx- i 1) (cons (bytevector-u8-ref bvec i) l)))))

(define bytevector->list
  (case-lambda
     [(bvec) (subbytevector->list bvec 0 (bytevector-length bvec))]
     [(bvec start) (subbytevector->list bvec start (bytevector-length bvec))]
     [(bvec start end) (subbytevector->list bvec start end)]))

(define (subbytevector-copy! to at from start end)
  (let ([limit (fxmin end (fx+ start (fx- (bytevector-length to) at)))])
    (if (fx<=? at start)
        (do ([i at (fx+ i 1)] [j start (fx+ j 1)]) 
          [(fx>=? j limit)]
          (bytevector-u8-set! to i (bytevector-u8-ref from j)))
        (do ([i (fx+ at (fx- end start 1)) (fx- i 1)] [j (fx- limit 1) (fx- j 1)])
          [(fx<? j start)]
          (bytevector-u8-set! to i (bytevector-u8-ref from j))))))

(define bytevector-copy!
  (case-lambda
     [(to at from) (subbytevector-copy! to at from 0 (bytevector-length from))]
     [(to at from start) (subbytevector-copy! to at from start (bytevector-length from))]
     [(to at from start end) (subbytevector-copy! to at from start end)]))

(define bytevector-copy
  (case-lambda
     [(bvec) (subbytevector bvec 0 (bytevector-length bvec))]
     [(bvec start) (subbytevector bvec start (bytevector-length bvec))]
     [(bvec start end) (subbytevector bvec start end)]))

(define (subbytevector-fill! bvec b start end)
  (do ([i start (fx+ i 1)]) [(fx>=? i end)] (bytevector-u8-set! bvec i b)))

(define bytevector-fill!
  (case-lambda
     [(bvec b) (subbytevector-fill! bvec b 0 (bytevector-length bvec))]
     [(bvec b start) (subbytevector-fill! bvec b start (bytevector-length bvec))]
     [(bvec b start end) (subbytevector-fill! bvec b start end)]))

(define utf8->string
  (case-lambda
    [(bvec) (subutf8->string bvec 0 (bytevector-length bvec))]
    [(bvec start) (subutf8->string bvec start (bytevector-length bvec))]
    [(bvec start end) (subutf8->string bvec start end)]))

(define string->utf8
  (case-lambda
    [(str) (substring->utf8 str 0 (string-length str))]
    [(str start) (substring->utf8 str start (string-length str))]
    [(str start end) (substring->utf8 str start end)]))


;---------------------------------------------------------------------------------------------
; Control features
;---------------------------------------------------------------------------------------------

; integrables:
;
; (procedure? x)
; (values x ...)
; (call-with-values thunk receiver)

; builtins:
;
; (dynamic-wind before during after)


(define (%apply p x . l)
  (apply-to-list p 
    (let loop ([x x] [l l])
      (if (null? l) x (cons x (loop (car l) (cdr l)))))))

(define-syntax apply
  (syntax-rules ()
    [(_ p l) (apply-to-list p l)]
    [(_ p a b ... l) (apply-to-list p (list* a b ... l))]
    [(_ . args) (%apply . args)]
    [_ %apply]))

; call/cc and dynamic-wind

(define (%call/cc p) (letcc k (p k)))

(define-syntax call/cc
  (syntax-rules ()
    [(_ p) (letcc k (p k))]
    [(_ . args) (%call/cc . args)]
    [_ %call/cc])) 

(define-syntax call-with-current-continuation call/cc)

(define (%map1 p l)
  (let loop ([l l] [r '()])
    (if (pair? l) 
        (loop (cdr l) (cons (p (car l)) r)) 
        (reverse r))))

(define (%map2 p l1 l2)
  (let loop ([l1 l1] [l2 l2] [r '()])
    (if (and (pair? l1) (pair? l2))
        (loop (cdr l1) (cdr l2) (cons (p (car l1) (car l2)) r))
        (reverse r))))

(define (%map p l . l*)
  (cond [(null? l*) (%map1 p l)]
        [(null? (cdr l*)) (%map2 p l (car l*))] 
        [else
         (let loop ([l* (cons l l*)] [r '()])
           (if (let lp ([l* l*]) 
                 (or (null? l*) (and (pair? (car l*)) (lp (cdr l*)))))
               (loop (%map1 cdr l*) (cons (apply p (%map1 car l*)) r))
               (reverse r)))]))

(define-syntax map
  (syntax-rules ()
    [(_ p l) (%map1 p l)]
    [(_ p l1 l2) (%map2 p l1 l2)]
    [(_ . args) (%map . args)]
    [_ %map])) 

(define (%for-each1 p l)
  (let loop ([l l]) 
    (if (pair? l) 
        (begin (p (car l))
               (loop (cdr l))))))

(define (%for-each2 p l1 l2)
  (let loop ([l1 l1] [l2 l2]) 
    (if (and (pair? l1) (pair? l2)) 
        (begin (p (car l1) (car l2)) 
               (loop (cdr l1) (cdr l2))))))

(define (%for-each p l . l*)
  (cond [(null? l*) (%for-each1 p l)]
        [(null? (cdr l*)) (%for-each2 p l (car l*))]
        [else
         (let loop ([l* (cons l l*)])
           (if (let lp ([l* l*]) 
                 (or (null? l*) (and (pair? (car l*)) (lp (cdr l*)))))
               (begin (apply p (map car l*)) (loop (map cdr l*)))))]))

(define-syntax for-each
  (syntax-rules ()
    [(_ p l) (%for-each1 p l)]
    [(_ p l1 l2) (%for-each2 p l1 l2)]
    [(_ . args) (%for-each . args)]
    [_ %for-each]))

; [cco] R7RS 6.7 and 6.8 say of string-map and vector-map, in the same words
; as of map, that if multiple returns occur from them the values returned by
; earlier returns are not mutated.  So the filled buffer may not BE the result:
; a continuation captured inside p re-enters the loop and writes over what the
; first return already handed back.  vector-append copies in one builtin, which
; is what makes the rule cheap to keep here; see doc/internals/notes.md, note 20.
(define (string-map p s . s*)
  (if (null? s*)
      (list->string (%map1 p (%string->list1 s)))
      (list->string (apply map p (map string->list (cons s s*))))))

(define (vector-map p v . v*)
  (if (null? v*)
      (let* ([len (vector-length v)] [res (make-vector len)])
        (do ([i 0 (fx+ i 1)]) [(fx>=? i len) (vector-append res)]
          (vector-set! res i (p (vector-ref v i)))))
      (list->vector (apply map p (map vector->list (cons v v*))))))

(define (string-for-each p s . s*)
  (if (null? s*) 
      (%for-each1 p (%string->list1 s))
      (apply for-each p (map string->list (cons s s*)))))

(define (vector-for-each p v . v*)
  (if (null? v*)
      (let ([len (vector-length v)])
        (do ([i 0 (fx+ i 1)]) [(fx>=? i len)] (p (vector-ref v i))))
      (apply for-each p (map vector->list (cons v v*)))))


;---------------------------------------------------------------------------------------------
; Exceptions
;---------------------------------------------------------------------------------------------

(define (abort) (%abort))

; Recovering from an error: back to the top-level loop when there is one, out of
; the interpreter with a failure code when there is not. The handler lives in a
; parameter rather than in this variable, so that it obeys the usual dynamic
; scoping -- a parameterize around some computation is undone when control leaves
; it, by the same dynamic-wind machinery that unwinding to the top level runs.
; Batch and program runs keep the default, which is why they exit rather than
; dropping into a prompt.
(define current-reset-handler (make-parameter (lambda () (%exit 1))))

(define (reset) ((current-reset-handler)))

; A failure is an error the vm itself detects -- not one signalled by calling
; error, so it is deliberately not an error object and error-object? stays #f.
;
; Its object is shaped as an ordinary CONTINUATION: the same adapter code at 0,
; the dynamic state at 1, and a stack image from 2 on -- so closure->vector and
; anything that walks a continuation works on it unchanged. What sets it apart,
; and what failure-object? tests for in constant time, is the return frame at
; the top of that image: the vm's distinguished halt closure, so that calling
; one resets cleanly rather than resuming a computation whose stack is dead.
;
; Reading from the END of the closure: [n-1] the return offset, [n-2] the halt
; closure, [n-3] the message, [n-4] the irritant count, then that many
; irritants, and everything below them is the stack of the failing computation.
;
; failure-object? is an instruction (i.h); it cannot be written here because the
; two objects it compares against are vm globals.

(define (failure-object-message x)
  (closure-ref x (- (closure-length x) 3)))

(define (failure-object-irritants x)
  (let* ([n (closure-length x)] [k (closure-ref x (- n 4))])
    (let loop ([i 0] [r '()])
      (if (>= i k) r (loop (+ i 1) (cons (closure-ref x (- n 5 i)) r))))))

; the message of a failure names the wanted type when there are irritants,
; and is the whole message when there are none
(define (failure-message-string msg args)
  (if (null? args) msg (string-append "argument is not a " msg)))

; irritants are written, except that writing a simple-failure object would dump the
; whole captured stack, so it is abbreviated to its message and its irritants
(define (write-irritant x p)
  (cond [(failure-object? x)
         (let ([args (failure-object-irritants x)])
           (write-string "#<failure " p)
           (write (failure-message-string (failure-object-message x) args) p)
           (for-each (lambda (a) (write-char #\space p) (write a p)) args)
           (write-char #\> p))]
        [else (write x p)]))

(define (print-error-message prefix args ep)
  (define (pr-where args ep)
    (when (pair? args) 
      (cond [(not (car args)) 
             (write-string ": " ep)
             (pr-msg (cdr args) ep)]
            [(symbol? (car args)) 
             (write-string " in " ep) (write (car args) ep) (write-string ": " ep)
             (pr-msg (cdr args) ep)]
            [else 
             (write-string ": " ep)
             (pr-msg args ep)]))) 
  (define (pr-msg args ep)
    (when (pair? args) 
      (cond [(string? (car args))
             (display (car args) ep)
             (pr-rest (cdr args) ep)]
            [else (write-irritant (car args) ep) (pr-rest (cdr args) ep)])))
   (define (pr-rest args ep)
     (when (pair? args)
       (write-char #\space ep) (write-irritant (car args) ep)
       (pr-rest (cdr args) ep)))
   (cond [(or (string? prefix) (symbol? prefix)) 
          (display prefix ep)]
         [else (write-string "Error" ep)])
   (pr-where args ep)
   (newline ep))


;---------------------------------------------------------------------------------------------
; Debugger hooks
;---------------------------------------------------------------------------------------------

; Nothing here changes behaviour until *debugger-available* is true, and only the
; startup code in t.scm sets it -- once, after the library search directories are in
; place and before the repl runs, by looking for (skint debug) on the path. The flag
; is a prediction; loading the library confirms it by installing a real debugger.

(define *debugger-available* #f)
(define (set-debugger-available! x) (set! *debugger-available* (and x #t)))

; What the last error left behind, for the debugger to work on: a failure object as
; it stands, or (continuation . error-object) for an ordinary error, whose stack is
; still live and has to be captured to be kept. Overwritten by each error, and
; cleared after each successful top-level form.
(define *last-error* #f)
(define (set-last-error! x) (set! *last-error* x))
(define (clear-last-error!) (set! *last-error* #f))

; Replaced at startup by a version that can load the library, and by the library
; itself once it is loaded.
(define (%no-debugger . args)
  (let ([ep (%current-error-port)])
    (write-string "Error: (skint debug) library is not available" ep)
    (newline ep))
  (void))

(define current-debugger (make-parameter %no-debugger))

; what the ,db repl command runs; not a name at the prompt
(define (debug) ((current-debugger) *last-error*))

; Called by whatever is about to report an error, before it reports. Keeping the
; continuation is the whole reason this runs at raise time rather than in the
; reporter: by the time a guard clause runs, the erroring stack is gone.
(define (note-error! obj)
  (when *debugger-available*
    (set-last-error!
      (if (failure-object? obj)
          obj
          (cons (call-with-current-continuation (lambda (k) k)) obj)))))

(define (print-debugger-hint ep)
  (when *debugger-available*
    (write-string "Type ,db to enter the debugger." ep)
    (newline ep)))

(define (simple-error . args)
  (let ([ep (%current-error-port)])
    (newline ep)
    (print-error-message "Error" args ep)
    (print-debugger-hint ep)
    (reset)))

(define (assertion-violation . args)
  (let ([ep (%current-error-port)])
    (newline ep)
    (print-error-message "Assertion violation" args ep)
    (reset)))

(define-record-type <error-object>
  (error-object kind message irritants)
  error-object?
  (kind error-object-kind)
  (message error-object-message)
  (irritants error-object-irritants))

(define (error msg . args)
  (raise (error-object #f msg args)))

(define (print-failure obj ep)
  (let ([msg (failure-object-message obj)]
        [args (failure-object-irritants obj)])
    (print-error-message "Failure"
      (cons #f (cons (if (null? args)
                         (failure-message-string msg args)
                         (string-append (failure-message-string msg args) ":"))
                     args))
      ep)))

; the shortcut around the exception mechanism, straight to printing and reset;
; internal, not exposed to the user -- the sibling of simple-error
(define (simple-failure obj)
  (let ([ep (%current-error-port)])
    (newline ep)
    (print-failure obj ep)
    (print-debugger-hint ep)
    (reset)))

(define current-exception-handler 
  (make-parameter
    (letrec 
      ([default-handler
        (case-lambda 
          [() default-handler] ; make this one its own parent 
          [(obj)
           (note-error! obj)
           (cond 
              [(error-object? obj)
               (apply simple-error (error-object-kind obj) (error-object-message obj) (error-object-irritants obj))]
              [(failure-object? obj) (simple-failure obj)]
              [else (simple-error #f "unhandled exception" obj)])])])
      default-handler)))

(define (with-exception-handler handler thunk)
  (let ([eh (current-exception-handler)])
    (parameterize ([current-exception-handler (case-lambda [() eh] [(obj) (handler obj)])])
      (thunk)))) 

(define (raise obj)
  (let ([eh (current-exception-handler)])
    (parameterize ([current-exception-handler (eh)])
      (eh obj)
      (raise (error-object 'raise "exception handler returned" (list eh obj))))))

; From here on a vm failure is an ordinary raise.
;
; Between detecting a failure and reaching here the vm holds off calling this
; again -- its recursion guard -- and installing a handler is what lifts the
; hold. We lift it only AFTER handling is over, on the way out, which is why
; the raise sits inside a dynamic-wind: control leaves this handler either by a
; guard escaping to its own continuation or by the reporting path reaching
; reset, and the after thunk covers both.
;
; It used to re-arm BEFORE the raise, which left the reporting path itself
; unprotected: a failure raised while reporting a failure re-entered here
; forever, snapshotting the whole stack each time. Now a failure in the
; reporting path finds the guard still up and takes the vm's own fallback --
; a plain message and an unwind -- and the next top-level run re-arms.
(define (%default-failure-handler obj)
  (dynamic-wind
    (lambda () #f)
    (lambda () (raise obj))
    (lambda () (%set-failure-handler! %default-failure-handler))))

(%set-failure-handler! %default-failure-handler)

(define (raise-continuable obj)
  (let ([eh (current-exception-handler)])
    (parameterize ([current-exception-handler (eh)])
      (eh obj))))

(define-syntax %guard-aux ; + body support
  (syntax-rules (else =>)
    [(_ reraise (else result1 result2 ...))
     (body result1 result2 ...)]
    [(_ reraise (test => result))
     (let ([temp test]) (if temp (result temp) reraise))]
    [(_ reraise (test => result) clause1 clause2 ...)
     (let ([temp test])
       (if temp
           (result temp)
           (%guard-aux reraise clause1 clause2 ...)))]
    [(_ reraise (test)) (or test reraise)]
    [(_ reraise (test) clause1 clause2 ...)
     (let ([temp test])
       (if temp temp (%guard-aux reraise clause1 clause2 ...)))]
    [(_ reraise (test result1 result2 ...))
     (if test (body result1 result2 ...) reraise)]
    [(_ reraise (test result1 result2 ...) clause1 clause2 ...)
     (if test
         (body result1 result2 ...)
         (%guard-aux reraise clause1 clause2 ...))]))

(define-syntax guard
  (syntax-rules ()
    [(guard (var clause ...) e1 e2 ...)
    ((call/cc
      (lambda (guard-k)
        (with-exception-handler
          (lambda (condition)
            ((call/cc
                (lambda (handler-k)
                  (guard-k
                    (lambda ()
                      (let ([var condition])
                        (%guard-aux
                          (handler-k
                            (lambda ()
                              (raise-continuable condition)))
                          clause
                          ...))))))))
          (lambda ()
            (call-with-values
              (lambda () e1 e2 ...)
              (lambda args
                (guard-k (lambda () (apply values args))))))))))]))

(define (read-error port msg . args)
  (define fn #f) (define lno #f) 
  (define line #f) (define pfx #f)
  (cond [(%port-location port (set& fn) (set& lno) (set& line) (set& pfx))
         (set! msg (format "~a:~a:~a: ~a~%~a~%~a^" fn lno (string-length pfx) msg line pfx))]
        [(tty-port? port)
         (set! msg (format "-: ~a" msg))])
  (raise (error-object 'read msg args)))

(define (read-error? obj)
  (and (error-object? obj) (eq? (error-object-kind obj) 'read))) 

(define (file-error msg . args)
  (raise (error-object 'file msg args)))

(define (file-error? obj)
  (and (error-object? obj) (eq? (error-object-kind obj) 'file))) 


;---------------------------------------------------------------------------------------------
; Environments and evaluation
;---------------------------------------------------------------------------------------------

; defined in t.scm:
;
; (scheme-report-environment 5)
; (null-environment 5)
; (interaction-environment)
; (environment iset ...)
; (eval exp (env (interaction-environment))) 


;---------------------------------------------------------------------------------------------
; I/O Ports
;---------------------------------------------------------------------------------------------

; integrables:
;
; (%port? x (andmask 15)) +
; (output-port? x)
; (input-port-open? p)
; (output-port-open? p)
; (tty-port? p)
; (%current-input-port) +
; (%current-output-port) +
; (%current-error-port) +
; (%set-current-input-port! p) +
; (%set-current-output-port! p) +
; (%set-current-error-port! p) +
; (standard-input-port) +
; (standard-output-port) +
; (standard-error-port) +
; (%open-input-file s) +
; (%open-binary-input-file s) +
; (%open-output-file x) +
; (%open-binary-output-file x) +
; (set-port-prompt! p str) +
; (close-input-port p)
; (close-output-port p)
; (open-input-string s)
; (open-output-string)
; (get-output-string p)
; (open-input-bytevector b)
; (open-output-bytevector)
; (get-output-bytevector p)

(define (port? x) (fixnum? (%port? x)))
(define (textual-port? x) (eqv? (%port? x 8) 8))
(define (binary-port? x) (eqv? (%port? x 4) 4))

(define %current-failure-handler-parameter
  (case-lambda 
    [() (%failure-handler)]
    [(p) (%set-failure-handler! p)]
    [(p s) (if s (%set-failure-handler! p) p)]))

(define-syntax current-failure-handler
  (syntax-rules ()
    [(_) (%failure-handler)]
    [(_ p) (%set-failure-handler! p)]
    [(_ . r) (%current-failure-handler-parameter . r)]
    [_ %current-failure-handler-parameter]))

(define %current-input-port-parameter
  (case-lambda 
    [() (%current-input-port)]
    [(p) (%set-current-input-port! p)]
    [(p s) (if s (%set-current-input-port! p) p)]))

(define-syntax current-input-port
  (syntax-rules ()
    [(_) (%current-input-port)]
    [(_ p) (%set-current-input-port! p)]
    [(_ . r) (%current-input-port-parameter . r)]
    [_ %current-input-port-parameter]))

(define %current-output-port-parameter
  (case-lambda 
    [() (%current-output-port)]
    [(p) (%set-current-output-port! p)]
    [(p s) (if s (%set-current-output-port! p) p)]))

(define-syntax current-output-port
  (syntax-rules ()
    [(_) (%current-output-port)]
    [(_ p) (%set-current-output-port! p)]
    [(_ . r) (%current-output-port-parameter . r)]
    [_ %current-output-port-parameter]))

(define %current-error-port-parameter
  (case-lambda 
    [() (%current-error-port)]
    [(p) (%set-current-error-port! p)]
    [(p s) (if s (%set-current-error-port! p) p)]))

(define-syntax current-error-port
  (syntax-rules ()
    [(_) (%current-error-port)]
    [(_ p) (%set-current-error-port! p)]
    [(_ . r) (%current-error-port-parameter . r)]
    [_ %current-error-port-parameter]))

(define (open-input-file fn)
  (or (%open-input-file fn)
      (file-error "cannot open input file" fn)))

(define (open-output-file fn)
  (or (%open-output-file fn)
      (file-error "cannot open output file" fn)))

(define (open-binary-input-file fn)
  (or (%open-binary-input-file fn)
      (file-error "cannot open binary input file" fn)))

(define (open-binary-output-file fn)
  (or (%open-binary-output-file fn)
      (file-error "cannot open binary output file" fn)))

(define (close-port p)
  (if (input-port? p) (close-input-port p))
  (if (output-port? p) (close-output-port p)))

(define (call-with-port port proc)
  (call-with-values (lambda () (proc port))
    (lambda vals (close-port port) (apply values vals))))

(define (call-with-input-file fname proc)
  (call-with-port (open-input-file fname) proc)) 

(define (call-with-output-file fname proc)
  (call-with-port (open-output-file fname) proc)) 

(define (with-input-from-port port thunk) ; +
  (parameterize ([current-input-port port]) (thunk)))

(define (with-output-to-port port thunk) ; +
  (parameterize ([current-output-port port]) (thunk)))

(define (with-input-from-file fname thunk)
  (call-with-input-file fname (lambda (p) (with-input-from-port p thunk))))

(define (with-output-to-file fname thunk)
  (call-with-output-file fname (lambda (p) (with-output-to-port p thunk))))


;---------------------------------------------------------------------------------------------
; Input
;---------------------------------------------------------------------------------------------

; integrables:
;
; (read-char (p (current-input-port)))
; (read-line (p (current-input-port)))
; (peek-char (p (current-input-port)))
; (char-ready? (p (current-input-port)))
; (read-u8 (p (current-input-port)))
; (peek-u8 (p (current-input-port)))
; (u8-ready? (p (current-input-port)))
; (clear-input-port (p (current-input-port))) +
; (set-port-fold-case! p fold?) +
; (port-fold-case? p) +
; (eof-object? x)
; (eof-object)
; (%read-ahead fold-case? p) +

(define (read-substring! str start end p)
  (let ([s (read-substring (fxmax 0 (fx- end start)) p)])
    (if (eof-object? s) s
        (begin (string-splice! str start s) (string-length s)))))

(define (read-substring k p)
  (let loop ([i 0] [l '()])
    (if (fx>=? i k) (list->string (reverse! l))
        (let ([c (read-char p)])
          (cond [(not (eof-object? c)) (loop (fx+ i 1) (cons c l))]
                [(fx=? i 0) c]
                [else (list->string (reverse! l))])))))

(define read-string!
  (case-lambda
    [(str) (read-substring! str 0 (string-length str) (current-input-port))]
    [(str p) (read-substring! str 0 (string-length str) p)]
    [(str p start) (read-substring! str start (string-length str) p)]
    [(str p start end) (read-substring! str start end p)]))

(define read-string
  (case-lambda
    [(k) (read-substring k (current-input-port))]
    [(k p) (read-substring k p)]))

(define (read-subbytevector! bvec start end p)
  (let loop ([i start])
    (if (fx>=? i end) (fx- i start)
        (let ([u8 (read-u8 p)])
          (cond [(eof-object? u8) (if (fx=? i start) u8 (fx- i start))]
                [else (bytevector-u8-set! bvec i u8) (loop (fx+ i 1))])))))

(define (read-subbytevector k p)
  (let ([bvec (make-bytevector k)])
    (let ([r (read-subbytevector! bvec 0 k p)])
      (if (eof-object? r) r
          (if (fx=? r k) bvec (subbytevector bvec 0 r))))))

(define read-bytevector!
  (case-lambda
    [(bvec) (read-subbytevector! bvec 0 (bytevector-length bvec) (current-input-port))]
    [(bvec p) (read-subbytevector! bvec 0 (bytevector-length bvec) p)]
    [(bvec p start) (read-subbytevector! bvec start (bytevector-length bvec) p)]
    [(bvec p start end) (read-subbytevector! bvec start end p)]))

(define read-bytevector
  (case-lambda
    [(k) (read-subbytevector k (current-input-port))]
    [(k p) (read-subbytevector k p)]))

(define (symbol-downcase x)
  (if (symbol? x)
      (string->symbol (string-downcase (symbol->string x)))
      x))

(define (%read port simple? ci?)
  (define-syntax r-error
    (syntax-rules () [(_ p msg a ...) (read-error p msg a ...)]))
  (define fold-case? (or ci? (port-fold-case? port)))
  (define shared #f)
  ; labels are kept in a tree by their digits, made at the first label; see notes.md [42]
  ; a node is (ref . ((digit . node) ...)), where ref is #f if there is no such label [cco]
  (define (label-node l) ; l: the digits, last one first
    (unless shared (set! shared (list #f)))
    (let loop ([n shared] [l l])
      (cond [(null? l) n]
            [(assv (car l) (cdr n)) => (lambda (p) (loop (cdr p) (cdr l)))]
            [else (let ([c (list #f)])
                    (set-cdr! n (cons (cons (car l) c) (cdr n)))
                    (loop c (cdr l)))])))
  (define (make-shared-ref loc) (lambda () (unbox loc)))
  (define (shared-ref? form) (procedure? form))
  (define (patch-ref! form) (if (procedure? form) (patch-ref! (form)) form))
  (define (patch-shared! form)
    (cond [(pair? form)
           (if (procedure? (car form)) 
               (set-car! form (patch-ref! (car form)))
               (patch-shared! (car form)))
           (if (procedure? (cdr form)) 
               (set-cdr! form (patch-ref! (cdr form)))
               (patch-shared! (cdr form)))]
          [(vector? form)
           (let loop ([i 0])
             (when (fx<? i (vector-length form))
               (let ([fi (vector-ref form i)])
                 (if (procedure? fi) 
                     (vector-set! form i (patch-ref! fi))
                     (patch-shared! fi)))
               (loop (fx+ i 1))))]
          [(box? form)
           (if (procedure? (unbox form))
               (set-box! form (patch-ref! (unbox form)))
               (patch-shared! (unbox form)))]))
  (define (patch-shared form) (patch-shared! form) form)

  (define max-char-code (if opt-unicode #x10FFFF #xFF))
  (define max-char-hex-digits (if opt-unicode 6 2))
  (define reader-token-marker #f)
  (define close-paren #f)
  (define close-bracket #f)
  (define dot #f)
  (define () ; idless
    (let ([rtm (list 'reader-token)])
          (set! reader-token-marker rtm)
          (set! close-paren (cons rtm "right parenthesis"))
          (set! close-bracket (cons rtm "right bracket"))
          (set! dot (cons rtm "\" . \""))))

  (define (reader-token? form)
    (and (pair? form) (eq? (car form) reader-token-marker)))

  (define (char-hex-digit? c)
    (let ([scalar-value (char->integer c)])
      (or (and (>= scalar-value 48) (<= scalar-value 57))
          (and (>= scalar-value 65) (<= scalar-value 70))
          (and (>= scalar-value 97) (<= scalar-value 102)))))

  ;; End of input ends a token, so it counts as a delimiter.  Without this,
  ;; #\x as the last thing in a port handed the eof object to char=? below:
  ;; reading #\x peeks at what follows to tell the character x from the start
  ;; of a hex escape, and at end of input there is nothing to peek at.  The
  ;; shadow reader in clib/scheme/read.sld already tests this first. [cco]
  (define (char-delimiter? c)
    (or (eof-object? c)
        (char-whitespace? c)
        (char=? c #\)) (char=? c #\()
        (char=? c #\]) (char=? c #\[)
        (char=? c #\") (char=? c #\|)
        (char=? c #\;)))

  (define (sub-read-carefully p)
    (let ([form (sub-read p)])
      (cond [(eof-object? form)
             (r-error p "unexpected end of file")]
            [(reader-token? form) 
             (r-error p "unexpected token:" (cdr form))]
            [else form])))

  (define (sub-read-shebang p)
    (if (eqv? (peek-char p) #\space)
        (string->symbol (string-trim-whitespace (read-line p)))
        (sub-read-carefully p)))

  (define (sub-read p)
    ; bumped code using %read-ahead builtin/instruction
    (let ([c (%read-ahead fold-case? p)])
      (cond [(not (char? c)) c] ; handled by %read-ahead
            [(char=? c #\() (sub-read-list c p close-paren #t)]
            [(char=? c #\)) close-paren]
            [(char=? c #\[) (sub-read-list c p close-bracket #t)]
            [(char=? c #\]) close-bracket]
            [(char=? c #\.) dot]
            [(char=? c #\') (list 'quote (sub-read-carefully p))]
            [(char=? c #\`) (list 'quasiquote (sub-read-carefully p))]
            [(char=? c #\n) (r-error p "unsupported number syntax (implementation restriction)")]
            [(char=? c #\d) (r-error p "invalid delimiter")]
            [(char=? c #\y) (r-error p "unsupported symbol syntax")]
            [(char=? c #\z) (r-error p "invalid token")]
            [(char=? c #\,)
             (let ([next (peek-char p)])
               (cond [(eof-object? next)
                      (r-error p "end of file after ,")]
                     [(char=? next #\@)
                      (read-char p)
                      (list 'unquote-splicing (sub-read-carefully p))]
                     [else (list 'unquote (sub-read-carefully p))]))]
            [(char=? c #\")
             (let loop ([l '()])
               (let ([c (read-char p)])
                 (cond [(eof-object? c)
                        (r-error p "end of file within a string")]
                       [(char=? c #\\)
                        (let ([e (sub-read-strsym-char-escape p 'string)])
                          (loop (if e (cons e l) l)))]
                       [(char=? c #\") (list->string (reverse! l))]
                       [else (loop (cons c l))])))]
            [(char=? c #\|)
             (let loop ([l '()])
               (let ([c (read-char p)])
                 (cond [(eof-object? c)
                        (r-error p "end of file within a |symbol|")]
                       [(char=? c #\\)
                        (let ([e (sub-read-strsym-char-escape p 'symbol)])
                          (loop (if e (cons e l) l)))]
                       [(char=? c #\|) (string->symbol (list->string (reverse! l)))]
                       [else (loop (cons c l))])))]
            [(char=? c #\#)
             (let ([c (peek-char p)])
               (cond [(eof-object? c) (r-error p "end of file after #")]
                     [(char=? c #\!)
                      (read-char p)
                      (let ([name (sub-read-shebang p)])
                        (case name
                          [(fold-case no-fold-case) 
                           (set! fold-case? (eq? name 'fold-case)) 
                           (set-port-fold-case! p fold-case?)
                           (sub-read p)]
                          [else (if (symbol? name) 
                                    (symbol->shebang name)
                                    (r-error p "unexpected name after #!" name))]))]
                     [(or (char-ci=? c #\t) (char-ci=? c #\f) (char-ci=? c #\s) (char-ci=? c #\u) (char-ci=? c #\c))
                      (let* ([n (sub-read-carefully p)] [name (symbol-downcase n)])
                        (case name 
                          [(t true) #t] 
                          [(f false) #f]
                          [(u8)  (list->numvector (sub-read-numerical-list p name) 0)]
                          [(s8)  (list->numvector (sub-read-numerical-list p name) 1)]
                          [(u16) (list->numvector (sub-read-numerical-list p name) 2)]
                          [(s16) (list->numvector (sub-read-numerical-list p name) 3)]
                          [(u32) (list->numvector (sub-read-numerical-list p name) 4)]
                          [(s32) (list->numvector (sub-read-numerical-list p name) 5)]
                          [(u64) (list->numvector (sub-read-numerical-list p name) 6)]
                          [(s64) (list->numvector (sub-read-numerical-list p name) 7)]
                          [(f32) (list->numvector (sub-read-numerical-list p name) 10)]
                          [(f64) (list->numvector (sub-read-numerical-list p name) 11)]
                          [(c64) (list->numvector (sub-read-numerical-list p name) 14)]
                          [(c128) (list->numvector (sub-read-numerical-list p name) 15)]
                          [else (r-error p "unexpected name after #" n)]))]
                     [(char=? c #\&)
                      (read-char p)
                      (box (sub-read-carefully p))]
                     [(char=? c #\;)
                      (read-char p)
                      (sub-read-carefully p) 
                      (sub-read p)]
                     [(char=? c #\|)
                      (read-char p)
                      (let recur () ;starts right after opening #|
                        (let ([next (read-char p)])
                          (cond
                            [(eof-object? next)
                             (r-error p "end of file in #| comment")]
                            [(char=? next #\|)
                             (let ([next (peek-char p)])
                               (cond
                                 [(eof-object? next)
                                  (r-error p "end of file in #| comment")]
                                 [(char=? next #\#) (read-char p)]
                                 [else (recur)]))]
                            [(char=? next #\#)
                             (let ([next (peek-char p)])
                               (cond
                                 [(eof-object? next)
                                  (r-error p "end of file in #| comment")]
                                 [(char=? next #\|) (read-char p) (recur) (recur)]
                                 [else (recur)]))]
                            [else (recur)])))
                      (sub-read p)]
                     [(char=? c #\() ;)
                      (read-char p)
                      (list->vector (sub-read-list c p close-paren #f))]
                     [(char=? c #\\)
                      (read-char p)
                      (let ([c (peek-char p)])
                        (cond
                          [(eof-object? c)
                           (r-error p "end of file after #\\")]
                          [(char=? #\x c)
                           (read-char p)
                           (if (char-delimiter? (peek-char p))
                               c
                               (sub-read-x-char-escape p #f))]
                          [(char-alphabetic? c)
                           (let ([name (sub-read-carefully p)])
                             (if (= (string-length (symbol->string name)) 1)
                                 c
                                 (case name
                                   [(null) (integer->char #x00)]
                                   [(space) #\space]
                                   [(alarm) #\alarm]
                                   [(backspace) #\backspace]
                                   [(delete) (integer->char #x7F)] ; todo: support by SFC
                                   [(escape) (integer->char #x1B)]
                                   [(tab) #\tab]
                                   [(newline linefeed) #\newline]
                                   [(vtab) #\vtab]
                                   [(page) #\page]
                                   [(return) #\return]
                                   [else (r-error p "unknown #\\ name" name)])))]
                          [else (read-char p) c]))]
                     [(char-numeric? c)
                      (when simple? (r-error p "#N=/#N# notation is not allowed in this mode")) 
                      (let loop ([l '()])
                        (let ([c (read-char p)])
                          (cond [(eof-object? c)
                                 (r-error p "end of file within a #N notation")]
                                [(char-numeric? c) ; ignore leading 0s following CL
                                 (loop (if (and (null? l) (char=? c #\0)) l (cons c l)))]
                                [(char=? c #\#) 
                                 (let* ([n (label-node l)] [s (if (null? l) "0" (list->string (reverse! l)))])
                                   (cond [(car n)]
                                         [else (r-error p "unknown #n# reference:" s)]))]   
                                [(char=? c #\=) 
                                 (let* ([n (label-node l)] [s (if (null? l) "0" (list->string (reverse! l)))])
                                   (when (car n) (r-error p "duplicate #n= tag:" s))
                                   (let* ([loc (box #f)] [ref (make-shared-ref loc)])
                                     (set-car! n ref)
                                     (let ([form (sub-read-carefully p)])
                                       (cond [(eq? form ref) (r-error p "#n= has itself as target" s)]
                                             [else (set-box! loc form) form]))))]
                                [else (r-error p "invalid terminator for #N notation")])))]
                     [else (r-error p "unknown # syntax" c)]))]
            [else (r-error p "illegal character read" c)])))

  ; [cco] Forward accumulation, not (cons form (recur (sub-read p))).  The
  ; recursion was a frame per element, so neither the reader nor anything
  ; built on it could take a long flat list: reading back a 5e5-element list
  ; that write had just produced overflowed the stack, and so did compiling a
  ; program with a quoted literal of 90,000 elements, which is this reader
  ; reading the program.  The cells the loop closes with set-cdr! are its own,
  ; allocated one ahead of the reader, so no half-built list is reachable from
  ; anywhere else.  The empty list and the dotted tail both fall out of the
  ; header cell.  See doc/internals/notes.md, note 28.
  (define (sub-read-list c p close-token dot?)
    (let ([form (sub-read p)])
      (if (eq? form dot)
          (r-error p "missing car -- ( immediately followed by .") ;)
          (let ([head (cons '() '())])
            (let loop ([form form] [last head])
              (cond [(eof-object? form)
                     (r-error p "eof inside list -- unbalanced parentheses")]
                    [(eq? form close-token) (cdr head)]
                    [(eq? form dot)
                     (if dot?
                         (let* ([last-form (sub-read-carefully p)]
                                [another-form (sub-read p)])
                           (if (eq? another-form close-token)
                               (begin (set-cdr! last last-form) (cdr head))
                               (r-error p "randomness after form after dot" another-form)))
                         (r-error p "dot in #(...)"))]
                    [(reader-token? form)
                     (r-error p "error inside list --" (cdr form))]
                    [else
                     (let ([cell (cons form '())])
                       (set-cdr! last cell)
                       (loop (sub-read p) cell))]))))))

  (define (sub-read-numerical-list p ts)
    (when (and (memq ts '(u32 s32 u64 s64 c64 c128)) (not opt-tower))
      (r-error p "unsupported numerical vector type" ts))
    (unless (eq? (read-char p) #\()
      (r-error p (format "invalid ~avector syntax" ts)))
    ;; [cco] iterative for the reason sub-read-list above is
    (let ([head (cons '() '())])
     (let loop ([form (sub-read p)] [last head])
      (cond [(eof-object? form)
             (r-error p (format "eof inside ~avector" ts))]
            [(eq? form close-paren) (cdr head)]
            [(reader-token? form)
             (r-error p (format "error inside ~avector --" ts) (cdr form))]
            [(or (and (eq? ts 'u8)  (fixnum? form) (fx<=? 0 form 255))
                 (and (eq? ts 's8)  (fixnum? form) (fx<=? -128 form 127))
                 (and (eq? ts 'u16) (fixnum? form) (fx<=? 0 form 65535))
                 (and (eq? ts 's16) (fixnum? form) (fx<=? -32768 form 32767))
                 (and (eq? ts 'u32) (integer? form) (exact? form) (>= form 0) (fx<=? (integer-length form) 32))
                 (and (eq? ts 's32) (integer? form) (exact? form) (fx<? (integer-length form) 32))
                 (and (eq? ts 'u64) (integer? form) (exact? form) (>= form 0) (fx<=? (integer-length form) 64))
                 (and (eq? ts 's64) (integer? form) (exact? form) (fx<? (integer-length form) 64))
                 (and (eq? ts 'f32) (flonum? form))
                 (and (eq? ts 'f64) (flonum? form))
                 (and (eq? ts 'c64) (number? form) (inexact? form))
                 (and (eq? ts 'c128) (number? form) (inexact? form)))
             (let ([cell (cons form '())])
               (set-cdr! last cell)
               (loop (sub-read p) cell))]
            [else (r-error p (format "invalid ~a inside ~avector --" ts ts) form)]))))

  (define (sub-read-strsym-char-escape p what)
    (let ([c (read-char p)])
      (if (eof-object? c)
          (r-error p "end of file within a" what))
      (cond [(or (char=? c #\\) (char=? c #\") (char=? c #\|)) c]
            [(char=? c #\a) #\alarm]
            [(char=? c #\b) #\backspace]
            [(char=? c #\t) #\tab]
            [(char=? c #\n) #\newline]
            [(char=? c #\v) #\vtab]
            [(char=? c #\f) #\page]
            [(char=? c #\r) #\return]
            [(char=? c #\x) (sub-read-x-char-escape p #t)]
            [(and (eq? what 'string) (char-whitespace? c))
             (let loop ([gotnl (char=? c #\newline)] [nc (peek-char p)])
               (cond [(or (eof-object? nc) (not (char-whitespace? nc)))
                      (if gotnl #f (r-error p "no newline in line ending escape"))]
                     [(and gotnl (char=? nc #\newline)) #f]
                     [else (read-char p) (loop (or gotnl (char=? nc #\newline)) (peek-char p))]))]
            [else (r-error p "invalid char escape in" what ': c)])))

  (define (sub-read-x-char-escape p in-string?)
    (define (rev-digits->char l)
      (if (null? l) (r-error p "\\x escape sequence is too short")
          (let ([n (string->fixnum (list->string (reverse! l)) 16)])
            (if (> n max-char-code) (r-error p "\\x escape sequence overflow")
                (integer->char n)))))
    (let loop ([c (peek-char p)] [l '()] [cc 0])
      (cond [(eof-object? c)
             (if in-string?
               (r-error p "end of file within a string")
               (rev-digits->char l))]
            [(and in-string? (char=? c #\;))
             (read-char p)
             (rev-digits->char l)]
            [(and (not in-string?) (char-delimiter? c))
             (rev-digits->char l)]
            [(not (char-hex-digit? c))
             (r-error p "unexpected char in \\x escape sequence" c)]
            [(> cc max-char-hex-digits)
             (r-error p "\\x escape sequence is too long")]
            ;; a leading zero is not a digit of the value, so it is kept in l for
            ;; \x0; to read as nul, but not counted against the length limit
            [else (read-char p)
                  (loop (peek-char p) (cons c l)
                        (if (and (eqv? cc 0) (char=? c #\0)) cc (+ cc 1)))])))
            
  ; body of %read
  (let ([form (sub-read port)])
    (if (not (reader-token? form))
        (if shared (patch-shared form) form)
        (r-error port "unexpected token:" (cdr form)))))

(define read
  (case-lambda
    [() (%read (current-input-port) #f #f)]
    [(p) (%read p #f #f)]))

(define read-simple
  (case-lambda
    [() (%read (current-input-port) #t #f)]
    [(p) (%read p #t #f)]))

(define read-simple-ci ; + r5rs compatibility
  (case-lambda
    [() (%read (current-input-port) #t #t)]
    [(p) (%read p #t #t)]))



;---------------------------------------------------------------------------------------------
; Output
;---------------------------------------------------------------------------------------------
 
; integrables:
;
; (write x (p (current-output-port)))
; (write-shared x (p (current-output-port)))
; (write-simple x (p (current-output-port)))
; (display x (p (current-output-port)))
; (newline (p (current-output-port)))
; (write-char c (p (current-output-port)))
; (%write-string1 s p) +
; (write-u8 u8 (p (current-output-port)))
; (%write-bytevector1 b p) +
; (flush-output-port (p (current-output-port)))

(define (write-substring from start end p)
  (%write-string1 (substring from start end) p))

(define write-string
  (case-lambda
    [(str) (%write-string1 str (current-output-port))]
    [(str p) (%write-string1 str p)]
    [(str p start) (write-substring str start (string-length str) p)]
    [(str p start end) (write-substring str start end p)]))

(define (write-subbytevector from start end p)
  (do ([i start (fx+ i 1)]) [(fx>=? i end)] (write-u8 (bytevector-u8-ref from i) p)))

(define write-bytevector
  (case-lambda
    [(bvec) (%write-bytevector1 bvec (current-output-port))]
    [(bvec p) (%write-bytevector1 bvec p)]
    [(bvec p start) (write-subbytevector bvec start (bytevector-length bvec) p)]
    [(bvec p start end) (write-subbytevector bvec start end p)]))


;---------------------------------------------------------------------------------------------
; System interface
;---------------------------------------------------------------------------------------------

; integrables:
;
; (file-exists? s)
; (%delete-file s) +
; (rename-file sold snew) +
; (%argv-ref i) +
; (get-environment-variable s)
; (current-second)
; (current-jiffy)
; (jiffies-per-second)
; (%system s) +
; (%host-sig) +

; defined in t.scm:
;
; (load s (env (interaction-environment))) 

(define *host-sig* (%host-sig))

(define (directory-separator) (string-ref *host-sig* 6))
(define (path-separator) (string-ref *host-sig* 7))
(define c99-math-available (case (string-ref *host-sig* 8) [(#\9) 'c99-math] [else #f]))
(define xsi-math-available (case (string-ref *host-sig* 9) [(#\x) 'xsi-math] [else #f]))
(define skint-host-os (case (string-ref *host-sig* 0) [(#\w) 'windows] [(#\m) 'macosx] [(#\l) 'linux] [(#\u) 'unix] [else #f]))
(define skint-host-endianness (case (string-ref *host-sig* 4) [(#\l) 'little-endian] [(#\b) 'big-endian] [else #f]))
(define opt-unicode (case (string-ref *host-sig* 11) [(#\u) 'full-unicode] [else #f]))
(define opt-enhtty (case (string-ref *host-sig* 12) [(#\e) 'enhanced-tty] [else #f]))
(define opt-tower (case (string-ref *host-sig* 13) [(#\t) 'full-numeric-tower] [else #f]))
(define opt-threads (case (string-ref *host-sig* 14) [(#\g) 'threads] [else #f]))
(define current-language (make-parameter (string->symbol (substring *host-sig* 16 18))))
(define current-country (make-parameter (string->symbol (substring *host-sig* 18 20))))
(define current-locale-details (make-parameter (cond [(%host-facet 1) => (lambda (s) (list (string->symbol s)))] [else '()])))
(define enhanced-tty-library (%host-facet 3))

(define current-directory
  (case-lambda 
    [() (%cwd)]
    [(d) (or (%set-cwd! d) (error "cannot change directory to" d))]
    [(d s) (if s (current-directory d) d)]))

(define (%command-line)
  (let loop ([r '()] [i 0])
    (let ([arg (%argv-ref i)])
      (if arg 
          (loop (cons arg r) (fx+ i 1))
          (reverse r)))))

(define command-line (make-parameter (%command-line))) ; can be changed later in (main)

(define *features* (list r7rs skint))
(if skint-host-os (set! *features* (cons skint-host-os *features*)))
(if skint-host-endianness (set! *features* (cons skint-host-endianness *features*)))
(if c99-math-available (set! *features* (cons c99-math-available *features*)))
(if xsi-math-available (set! *features* (cons xsi-math-available *features*)))
(if opt-tower (set! *features* (cons 'ratios *features*)))
(if opt-tower (set! *features* (cons 'complex *features*)))
(if opt-tower (set! *features* (cons 'exact-complex *features*)))
(if opt-tower (set! *features* (cons 'exact-closed *features*)))
(if opt-tower (set! *features* (cons opt-tower *features*)))
(if opt-unicode (set! *features* (cons opt-unicode *features*)))
(if opt-enhtty (set! *features* (cons opt-enhtty *features*)))
(if opt-threads (set! *features* (cons opt-threads *features*)))
(set! *features* (reverse *features*))

(define features
  (case-lambda 
    [() *features*]
    [(f) (if (list? f) (set! *features* f) (error "cannot change features to" f))]
    [(f s) (if s (features f) f)]))

(define (feature-available? f) (and (symbol? f) (memq f (features))))

(define get-environment-variables
  (let ([evl #f])
    (lambda ()
      (or evl
        (let loop ([r '()] [i 0])
          (let ([kvs (%envv-ref i)])
            (if kvs
                (let* ([p (string-position #\= kvs)] ; should be there?
                       [key (if p (substring kvs 0 p) kvs)]
                       [val (if p (substring kvs (fx+ p 1) (string-length kvs)) "")])
                  (loop (cons (cons key val) r) (fx+ i 1)))
                (begin (set! evl (reverse r)) evl))))))))

; [cco] R7RS 6.14: delete-file signals an error satisfying file-error? when
; the file does not exist or cannot be deleted.  The builtin answers a boolean,
; as %open-input-file and its relatives do, and the wrapper raises.
(define (delete-file fn)
  (or (%delete-file fn)
      (file-error "cannot delete file" fn)))

(define (emergency-exit . ?obj)
  (if (null? ?obj) (%exit) (%exit (car ?obj))))

(define exit emergency-exit)

(define (%make-exit k)
  (lambda ?obj (if (null? ?obj) (k #t) (k (car ?obj)))))

; for (srfi 18): a thread cannot use the continuation exit goes to [cco]
(define (%set-exit! p) (set! exit p))

(let ([status (call/cc (lambda (k) (set! exit (%make-exit k)) 'continue))])
  (unless (eq? status 'continue) (emergency-exit status)))
  

;---------------------------------------------------------------------------------------------
; Selected extras
;---------------------------------------------------------------------------------------------

; SRFI-48 compatible intermediate formatting (advanced functionality accessible via params)

(define format-pretty-print 
  (make-parameter write))
(define (make-inexact-formatter mc)
  (define (num->string n md pr)
    (cond [pr (inexact->string (inexact n) 10 md pr)]
          [else (number->string n)])) 
  (lambda (arg wd dd p)
    (define md (and (>= dd 0) mc))
    (define pr (and (>= dd 0) (<= dd 100) dd))
    (define s (if (number? arg) (num->string arg md pr) arg))
    (define l (and (string? s) (string-length s)))
    (when (and l (> wd l)) (display (make-string (- wd l) #\space) p))
    (display s p)))
(define format-fixed-print (make-parameter (make-inexact-formatter #\f)))
(define format-exponential-print (make-parameter (make-inexact-formatter #\e)))
(define format-general-print (make-parameter (make-inexact-formatter #\g)))

(define format-fresh-line ; TODO: add (fresh-line [p]) instruction for source ports
  (make-parameter newline))
(define format-help-string 
  (make-parameter "supported directives: ~~ ~% ~& ~t ~_ ~a ~s ~w ~y ~c ~b ~o ~d ~x ~e ~f ~g ~? ~k ~* ~N@* ~!"))

(define (fprintf p fs . allargs)
  (define (hd args)
    (if (pair? args) (car args) (error "format: no argument for ~ directive")))
  (define (tl args)
    (if (pair? args) (cdr args) (error "format: not enough arguments for ~ directive")))
  (define (fhd fl)
    (if (pair? fl) (car fl) (error "format: incomplete ~ directive")))
  (define (write-num rx arg p)
    (if (number? arg) (display (number->string arg rx) p) (display arg p)))
  (define (memd fl &w &d &at)
    (let loop ([fl fl] [c (fhd fl)] [&n &w])
      (cond [(char-numeric? c) 
             (when (< (unbox &n) 0) (set-box! &n 0))
             (set-box! &n (+ (* (unbox &n) 10) (digit-value c)))
             (loop (cdr fl) (fhd (cdr fl)) &n)]
            [(char=? c #\,) (loop (cdr fl) (fhd (cdr fl)) &d)]
            [(char=? c #\@) (set-box! &at #t) (cdr fl)]
            [else fl])))
  (let lp ([fl (string->list fs)] [args allargs])
    (cond [(null? fl) args] ; formally unspecified, but useful value
          [(char=? (car fl) #\~)
           (when (null? (cdr fl)) (error "format: incomplete escape sequence"))
           (let* ([w -1] [d -1] [at #f] [fl (memd (cdr fl) (set& w) (set& d) (set& at))])
             (case (char-downcase (car fl))
               [(#\~) (write-char #\~ p) (lp (cdr fl) args)]
               [(#\%) (newline p) (lp (cdr fl) args)]
               [(#\t) (write-char #\tab p) (lp (cdr fl) args)]
               [(#\_) (write-char #\space p) (lp (cdr fl) args)]
               [(#\&) ((format-fresh-line) p) (lp (cdr fl) args)]
               [(#\!) (flush-output-port p) (lp (cdr fl) args)] ;+ common
               [(#\s) (write (hd args) p) (lp (cdr fl) (tl args))]
               [(#\a) (display (hd args) p) (lp (cdr fl) (tl args))]
               [(#\w) (write-shared (hd args) p) (lp (cdr fl) (tl args))]
               [(#\c) (write-char (hd args) p) (lp (cdr fl) (tl args))]
               [(#\b) (write-num 2 (hd args) p) (lp (cdr fl) (tl args))]
               [(#\o) (write-num 8 (hd args) p) (lp (cdr fl) (tl args))]
               [(#\d) (write-num 10 (hd args) p) (lp (cdr fl) (tl args))]
               [(#\x) (write-num 16 (hd args) p) (lp (cdr fl) (tl args))]
               [(#\h) (display (format-help-string) p) (lp (cdr fl) args)]
               [(#\y) ((format-pretty-print) (hd args) p) (lp (cdr fl) (tl args))]
               [(#\e) ((format-exponential-print) (hd args) w d p) (lp (cdr fl) (tl args))]
               [(#\f) ((format-fixed-print) (hd args) w d p) (lp (cdr fl) (tl args))]
               [(#\g) ((format-general-print) (hd args) w d p) (lp (cdr fl) (tl args))]
               [(#\? #\k) (lp (string->list (hd args)) (hd (tl args))) (lp (cdr fl) (tl (tl args)))]
               [(#\*) (cond [(and at (<= 0 w (length allargs))) (lp (cdr fl) (list-tail allargs w))]
                            [(<= 0 w (length args)) (lp (cdr fl) (list-tail args w))]
                            [(= w -1) (lp (cdr fl) (tl args))]
                            [else (error "format: invalid ~* directive")])]
               [else  (error "format: unrecognized ~ directive" (car fl))]))]
          [else (write-char (car fl) p) (lp (cdr fl) args)])))

(define (printf fs . allargs)
  (apply fprintf (current-output-port) fs allargs) (void))

(define (format arg . args)
  (cond [(or (eq? arg #f) (string? arg))
         (let ([args (if arg (cons arg args) args)] [p (open-output-string)]) 
           (apply fprintf p args) (get-output-string p))]
        [(eq? arg #t) (apply fprintf (current-output-port) args) (void)]
        [else (apply fprintf arg args) (void)]))

(define (write-to-string obj)
  (let ([p (open-output-string)])
    (write obj p)
    (let ([s (get-output-string p)])
      (close-output-port p)
      s)))

(define (read-from-string str)
  (let* ([p (open-input-string str)]
         [obj (guard (err [else (eof-object)]) (read p))])
    (close-input-port p)
    obj))

; simple AT&T-like command-line options parser
; calls (return keysym optarg restargs) where opt is #f on end-of-options
; optmap is a list of the following opt info records:
; ([keysym "-f" "--foo" needsarg? "foo help"] ...)

(define (get-next-command-line-option args optmap return)
  (define opterr error)
  (define (opt-lookup opt optmap) ;=> #f | (needsarg? keysym)
    (define iref (if (= (string-length opt) 2) cadr caddr))
    (let ([r (memp (lambda (i) (equal? (iref i) opt)) optmap)])
      (and r (cons (cadddr (car r)) (caar r)))))
  (define (ssref s i) ; safe-string-ref
    (and i (< -1 i (string-length s)) (string-ref s i)))
  (cond [(null? args) (return #f #f args)]
        [(string=? (car args) "--") (return #f #f (cdr args))]
        [(string=? (car args) "-") (return #f #f args)]
        [(not (eqv? (ssref (car args) 0) #\-)) (return #f #f args)]
        [(and (eqv? (ssref (car args) 0) #\-) (eqv? (ssref (car args) 1) #\-))
         (let* ([s (car args)] [p (string-position #\= s)])
           (define opt (if p (string-copy s 0 p) s)) ; "--longopt"
           (define ank (opt-lookup opt optmap)) ; #f or (needarg? . keysym)
           (cond [(and ank (car ank) p) ; needs arg, and it is in s
                  (return (cdr ank) (string-copy s (+ 1 p)) (cdr args))]
                 [(and ank (car ank) (pair? (cdr args)))
                  (return (cdr ank) (cadr args) (cddr args))]
                 [(and ank (car ank))
                  (opterr "missing option argument" opt)]
                 [(and ank (not (car ank)) (not p))
                  (return (cdr ank) #f (cdr args))]
                 [(and ank (not (car ank)) p)
                  (opterr "unexpected option argument" s)]
                 [else (opterr "unknown option" opt)]))]
        [else ; char option (with arg or joined with next one)
         (let* ([s (car args)] [l (string-length s)])
           (define opt (string-copy s 0 2)) ; "-o"
           (define ank (opt-lookup opt optmap)) ; #f or (needarg? . keysym)
           (cond [(and ank (car ank) (> l 2)) ; needs arg, and it is in s
                  (return (cdr ank) (string-copy s 2) (cdr args))]
                 [(and ank (car ank) (= l 2) (pair? (cdr args)))
                  (return (cdr ank) (cadr args) (cddr args))]
                 [(and ank (car ank))
                  (opterr "missing option argument" opt)]
                 [(and ank (not (car ank)) (> l 2))
                  (return (cdr ank) #f ; form option string without opt
                     (cons (string-append "-" (string-copy s 2)) (cdr args)))]
                 [(and ank (not (car ank)))
                  (return (cdr ank) #f (cdr args))]
                 [else (opterr "unknown option" opt)]))]))

; printer for optmap options used for --help; returns offset of help lines
(define (print-command-line-options optmap . ?port)
  (define port (if (pair? ?port) (car ?port) (current-output-port)))
  (define (optlen i)
    (let ([co (cadr i)] [lo (caddr i)] [oa (cadddr i)])
      (define colen (if co (string-length co) 0))
      (define lolen (if lo (string-length lo) 0))
      (define oalen (if oa (string-length oa) 0))
      (when (= (+ colen lolen) 0) (error "invalid options record" i))
      (+ (if (and (> colen 0) (> lolen 0)) (+ colen lolen 2) (+ colen lolen))
         (if (= oalen 0) 0 (+ oalen 1)))))
  (define optlens (map optlen optmap))
  (define max-optlen (apply max (cons 0 optlens)))
  (let loop ([optmap optmap] [optlens optlens])
    (unless (null? optmap)
      (let ([i (car optmap)] [optlen (car optlens)])
        (display "  " port)
        (let ([co (cadr i)] [lo (caddr i)] [oa (cadddr i)] [hl (car (cddddr i))])
          (cond [(and co lo) 
                 (display co port) (display ", " port) (display lo port)
                 (when oa (display "=" port) (display oa port))]
                [co (display co port) (when oa (display " " port) (display oa port))]
                [lo (display lo port) (when oa (display "=" port) (display oa port))])
          (display (make-string (- max-optlen optlen) #\space) port)
          (display "    " port) (display hl port) (newline port)
          (loop (cdr optmap) (cdr optlens))))))
  (+ 2 max-optlen 4))


