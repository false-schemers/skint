;;; SRFI 241: Match -- Simple Pattern-Matching Syntax to Express Catamorphisms on Scheme Data
;;;
;;; Written for SKINT from the published text of the SRFI. The patterns are those of cm-match
;;; in (srfi 257 misc), but the code is not made by the matcher of SRFI 257: there, bodies
;;; get into templates of other macros, and could not have ellipses of their own. [cco]

(define-library (srfi 241 match)
  (import (except (scheme base) quasiquote)
          (only (skint) id? string->id)
          (only (srfi 241 match quasiquote) quasiquote-template))
  (export match unquote unquote-splicing ... _ guard ->)

(begin

(define-syntax ->
  (syntax-rules ()
    ((_ . x) (syntax-error "misplaced ->" (-> . x)))))

;;; Run time

;; number of pairs in a list, which may be improper; -1 if it is circular
(define (count-pairs x)
  (let loop ((x x) (slow x) (n 0))
    (cond ((not (pair? x)) n)
          ((not (pair? (cdr x))) (+ n 1))
          (else
           (let ((x (cddr x)) (slow (cdr slow)))
             (if (and (eq? x slow) (pair? x)) -1 (loop x slow (+ n 2))))))))

;; calls f for the value matched by a cata pattern, which is a list if there is an
;; ellipsis after it, and so on; returns n values, lists in the same way
(define (call-cata n depth f x)
  (if (= depth 0)
      (f x)
      (let loop ((x x) (lists (make-list n '())))
        (if (null? x)
            (apply values (map reverse lists))
            (call-with-values
              (lambda () (call-cata n (- depth 1) f (car x)))
              (lambda results
                (if (not (= (length results) n))
                    (error "match: wrong number of values from a recursive call" n results))
                (loop (cdr x) (map cons results lists))))))))

(define (no-match x)
  (error "match: no clause matches" x))

(define-syntax match
  (syntax-rules ()
    (((... k) exp clause ...)
     (let loop ((x exp)) (clauses k loop x clause ...)))))

(define-syntax clauses
  (syntax-rules (guard)
    ((_ k loop x) (no-match x))
    ((_ k loop x (p (guard g ...) b . b*) . more)
     (let ((next (lambda () (clauses k loop x . more))))
       (pattern 0 () () () p 6 x (next) (and g ...) loop k (b . b*))))
    ((_ k loop x (p b . b*) . more)
     (let ((next (lambda () (clauses k loop x . more))))
       (pattern 0 () () () p 6 x (next) #t loop k (b . b*))))))

;; Translates patterns to nodes. The first argument is a state, and the last ones are a
;; stack: a state s to continue with, and its arguments a*. It gets lists vs and cs, and a
;; node. Temporaries t stand for values that are matched by variables and cata patterns; vs
;; has (variable t) for each variable, and cs has (t d (operator) variables) for each cata
;; pattern, or (t d () variables). Here, d is a list with an element for each ellipsis that
;; applies. The nodes are:
;;   any, (var t), (nil), (const x), (pair node node), (vec node)
;;   (etc node (t ...) (1 ...) node)   the 1s are for the elements after the ellipsis
(define-syntax pattern
  (syntax-rules ::: (_ ... unquote ->)
    ; 0: pattern x
    ((_ 0 vs cs d ,(f -> v :::) s . a*) (pattern s vs ((t d (f) (v :::)) . cs) (var t) . a*))
    ((_ 0 vs cs d ,(v :::) s . a*) (pattern s vs ((t d () (v :::)) . cs) (var t) . a*))
    ((_ 0 vs cs d ,_ s . a*) (pattern s vs cs any . a*))
    ((_ 0 vs cs d ,... s . a*) (syntax-error "match: ... is not a variable"))
    ((_ 0 vs cs d ,(::: id? x) s . a*) (pattern s ((x t) . vs) cs (var t) . a*))
    ((_ 0 vs cs d (unquote . x) s . a*) (syntax-error "match: invalid pattern" (unquote . x)))
    ((_ 0 vs cs d () s . a*) (pattern s vs cs (nil) . a*))
    ((_ 0 vs cs d (x ... . y) s . a*) (pattern 0 () () (1 . d) x 1 vs cs d y s . a*))
    ((_ 0 vs cs d (x . y) s . a*) (pattern 0 vs cs d x 3 d y s . a*))
    ((_ 0 vs cs d #(x :::) s . a*) (pattern 0 vs cs d (x :::) 5 s . a*))
    ((_ 0 vs cs d x s . a*) (pattern s vs cs (const x) . a*))
    ; 1: x before the ellipsis is ready, adds y; 2: y is ready, counts elements in z
    ((_ 1 ((v t) :::) ((u . c) :::) x vs cs d y s . a*)
     (pattern 0 ((v t) ::: . vs) ((u . c) ::: . cs) d y 2 y x (t ::: u :::) () s . a*))
    ((_ 2 vs cs y ,v x ts n s . a*) (pattern s vs cs (etc x ts n y) . a*))
    ((_ 2 vs cs y (e ... . z) x ts n s . a*) (syntax-error "match: more than one ... in a list"))
    ((_ 2 vs cs y (e . z) x ts n s . a*) (pattern 2 vs cs y z x ts (1 . n) s . a*))
    ((_ 2 vs cs y z x ts n s . a*) (pattern s vs cs (etc x ts n y) . a*))
    ; 3: x is ready, adds y; 4: y is ready, too
    ((_ 3 vs cs x d y s . a*) (pattern 0 vs cs d y 4 x s . a*))
    ((_ 4 vs cs y x s . a*) (pattern s vs cs (pair x y) . a*))
    ; 5: list of elements of a vector is ready
    ((_ 5 vs cs x s . a*) (pattern s vs cs (vec x) . a*))
    ; 6: end
    ((_ 6 ((v t) :::) cs node x no test loop k b*)
     (code x node
       (let ((v t) :::) (if (and (same? (v t) :::) test) (recur cs loop () k b*) no))
       no))))

;; A test that values of temporaries are equal, where a variable v is repeated. In q, the
;; first one of variables with the same name gets its temporary, so these are the same
;; temporaries as before, if nothing is repeated, and there is nothing to test.
(define-syntax same?
  (syntax-rules ()
    ((_) #t)
    ((_ (v t)) #t)
    ((_ (v t) ...)
     (let-syntax ((q (syntax-rules () ((_ k v ...) (k v ...))))
                  (k (syntax-rules (t ...) ((_ t ...) #t) ((_ . t*) (equal-all? (t ...) t*)))))
       (q k t ...)))))

(define-syntax equal-all?
  (syntax-rules ()
    ((_ (t ...) (u ...)) (and (equal? t u) ...))))

;; (code x node yes no) is yes if the value of variable x matches the node, with its
;; temporaries bound, or no, which can be duplicated
(define-syntax code
  (syntax-rules (any var nil const pair vec etc)
    ((_ x any yes no) yes)
    ((_ x (var t) yes no) (let ((t x)) yes))
    ((_ x (nil) yes no) (if (null? x) yes no))
    ((_ x (const (... id? c)) yes no) (if (eq? x 'c) yes no))
    ((_ x (const c) yes no) (if (equal? x 'c) yes no))
    ((_ x (pair a d) yes no)
     (if (pair? x)
         (let ((y (car x)) (z (cdr x))) (code y a (code z d yes no) no))
         no))
    ((_ x (vec a) yes no)
     (if (vector? x) (let ((y (vector->list x))) (code y a yes no)) no))
    ((_ x (etc a ts n d) yes no)
     (let ((i (- (count-pairs x) (length 'n))))
       (if (< i 0) no (elements ts () x i a d yes no))))))

;; the first i elements of x match a, and the rest matches d; each temporary in a gets a list,
;; for which a new variable u is made
(define-syntax elements
  (syntax-rules ()
    ((_ (t . ts) (tu ...) x i a d yes no)
     (elements ts (tu ... (t u)) x i a d yes no))
    ((_ () ((t u) ...) x i a d yes no)
     (let loop ((i i) (x x) (u '()) ...)
       (if (= i 0)
           (let ((t (reverse u)) ...) (code x d yes no))
           (let ((y (car x)))
             (code y a (loop (- i 1) (cdr x) (cons t u) ...) no)))))))

;; makes the recursive calls, then goes to the body
(define-syntax recur
  (syntax-rules ()
    ((_ () loop () k b*) (body k b*))
    ((_ () loop vs k b*) (let-values vs (body k b*)))
    ((_ ((t d () r) . cs) loop vs k b*) (recur ((t d (loop) r) . cs) loop vs k b*))
    ((_ ((t () (f) r) . cs) loop vs k b*) (recur cs loop ((r (f t)) . vs) k b*))
    ((_ ((t d (f) r) . cs) loop vs k b*)
     (recur cs loop ((r (call-cata (length 'r) (length 'd) f t)) . vs) k b*))))

;; k is the keyword match as it is in the program: quasiquote has to be from there, too
(define-syntax body
  (syntax-rules ()
    ((_ k (b ...))
     (letrec-syntax
       ((q? (syntax-rules ((... string->id "quasiquote" k))
              ((_ (... string->id "quasiquote" k) yes no) yes)
              ((_ x yes no) no)))
        ((... string->id "quasiquote" k)
         (syntax-rules () ((_ x) (quasiquote-template q? x)))))
       (let () b ...)))))

))
