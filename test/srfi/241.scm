;;; Tests for SRFI 241 [cco]

(import (except (scheme base) quasiquote)
        (srfi 241) (srfi 241 match quasiquote))
(include "test.scm")

(test-begin "srfi-241")

(define-syntax values->list
  (syntax-rules () ((_ e) (call-with-values (lambda () e) list))))

(test-group "The examples of the SRFI: patterns"
  (define (three x)
    (match x ((a ,x) 1) ((b ,x ,y) 2) ((a ,x ,y) 3)))
  (test 3 (three '(a 17 37)))
  (test 629 (match '(a 17 37) ((a ,x) (- x)) ((b ,x ,y) (+ x y)) ((a ,x ,y) (* x y))))
  (test '(17 37) (match '(a 17 37) ((a ,x* ...) x*)))
  (test '(1 2 3 4 5 6 7 8)
    (match '(begin (1 5) (2 6) (3 7) (4 8)) ((begin (,x* ,y*) ...) (append x* y*))))
  (test '((a e h j) ((b c d) (f g) (i) ()))
    (match '((a b c d) (e f g) (h i) (j)) (((,x* ,y** ...) ...) (list x* y**))))
  (let ()
    (define (len lst) (match lst (() 0) ((,x ,x* ...) (+ 1 (len x*)))))
    (test 4 (len '(a b c d))))
  (let ()
    (define (len lst) (match lst (() 0) ((,x . ,(y)) (+ 1 y))))
    (test 4 (len '(a b c d))))
  (let ()
    (define (split lis)
      (match lis
        (() (values '() '()))
        ((,x) (values `(,x) '()))
        ((,x ,y . ,(odds evens)) (values `(,x . ,odds) `(,y . ,evens)))))
    (test '((a c e) (b d f)) (values->list (split '(a b c d e f)))))
  (let ()
    (define (split lis)
      (match lis
        (() (values '() '()))
        ((,x) (values `(,x) '()))
        ((,x ,y . ,(split -> odds evens)) (values `(,x . ,odds) `(,y . ,evens)))))
    (test '((a c e) (b d f)) (values->list (split '(a b c d e f))))))

(test-group "The examples of the SRFI: evaluator and translators"
  (define (simple-eval x)
    (match x
      (,i (guard (integer? i)) i)
      ((+ ,(x*) ...) (apply + x*))
      ((* ,(x*) ...) (apply * x*))
      ((- ,(x) ,(y)) (- x y))
      (,x (error "invalid expression" x))))
  (define (translate x)
    (match x
      ((let ((,var* ,expr*) ...) ,body ,body* ...)
       `((lambda ,var* ,body ,body* ...) ,expr* ...))
      (,x (error "invalid expression" x))))
  (define (Prog x)
    (match x
      ((program ,(Stmt -> s*) ... ,((Expr '()) -> e)) `(begin ,s* ... ,e))
      (,x (error "invalid program" x))))
  (define (Stmt x)
    (match x
      ((if ,((Expr '()) -> e) ,(Stmt -> s1) ,(Stmt -> s2)) `(if ,e ,s1 ,s2))
      ((set! ,v ,((Expr '()) -> e)) (guard (symbol? v)) `(set! ,v ,e))
      (,x (error "invalid statement" x))))
  (define (Expr env)
    (lambda (x)
      (match x
        (,v (guard (symbol? v)) (cond ((assq v env) => cdr) (else v)))
        (,n (guard (integer? n)) n)
        ((if ,(e1) ,(e2) ,(e3)) (guard (not (assq 'if env))) `(if ,e1 ,e2 ,e3))
        ((let ((,v ,(e))) ,((Expr (cons (cons v '*) env)) -> b)) `(let ((,v ,e)) ,b))
        ((,(rator) ,(rand*) ...) `(,rator ,rand* ...))
        (,x (error "invalid expression" x)))))
  (test 4 (simple-eval '(+ (- 0 1) (+ 2 3))))
  (test 6 (simple-eval '(+ 1 2 3)))
  (test-error (simple-eval '(+ 1 b)))
  (test '((lambda (a b) (f a) (g b)) 1 2) (translate '(let ((a 1) (b 2)) (f a) (g b))))
  (test '((lambda () 1)) (translate '(let () 1)))
  (test-error (translate '(let ((a 1)))))
  (test '(begin (set! x 3) (+ x 4)) (Prog '(program (set! x 3) (+ x 4))))
  ; the operator uses a variable of the pattern
  (test '(begin (let ((x (f x))) (+ * y))) (Prog '(program (let ((x (f x))) (+ x y))))))

(test-group "Patterns"
  (define (con x)
    (match x
      (a 'symbol) (1 'number) ("s" 'string) (#\c 'char) (#t 'true) (() 'null)
      (#() 'empty) (#(a (1) "s") 'vector) ((a . b) 'pair) ((quote ,x) (list 'quote x)) (,_ 'other)))
  (test '(symbol number string char true null empty vector pair '5 other other other)
    (map con (list 'a 1 (string #\s) #\c #t '() (vector) (vector 'a (list 1) (string #\s))
      '(a . b) ''5 'b #f '(a b))))
  (test '(1 3) (match '(1 2 3) ((,x ,_ ,y) (list x y))))
  (test 'any (match '(1 2) ((,_ ...) 'any)))
  (test '((1 2) 3 4) (match '(1 2 3 4) ((,x ... ,y ,z) (list x y z))))
  (test '(() 3 4) (match '(3 4) ((,x ... ,y ,z) (list x y z))))
  (test 'no (match '(4) ((,x ... ,y ,z) (list x y z)) (,_ 'no)))
  (test '((1 2) 3 4) (match '(1 2 3 . 4) ((,x ... ,y . ,z) (list x y z))))
  (test '((1 2 3) ()) (match '(1 2 3) ((,x ... . ,z) (list x z))))
  (test '((1 2) 3) (match '(1 2 . 3) ((,x ... . ,z) (list x z))))
  (test '(() 3) (match 3 ((,x ... . ,z) (list x z))))
  (test '((1 2)) (match '(1 2 . end) ((,x ... . end) (list x)) (,_ 'no)))
  (test 'no (match '(1 2 . 3) ((,x ...) x) (,_ 'no)))
  (test 'no (match 1 ((,x ...) x) (,_ 'no)))
  (test '(1 (2 3) 4) (match (vector 1 2 3 4) (#(,x ,y ... ,z) (list x y z))))
  (test '(((1) (2 3)) (a b)) (match '#(#(1 a) #(2 3 b)) (#(#(,x ... ,y) ...) (list x y))))
  (test 'no (match '(1 2) (#(,x ...) x) (,_ 'no)))
  (test 'no (match (vector 1 2) ((,x ...) x) (,_ 'no)))
  (test 'no (match '((a 1) (b 2)) (((a ,x) ...) x) (,_ 'no)))
  (test '(((1 2) ()) ((3) (4 5)) (x y))
    (match '(((1 2) (3) x) (() (4 5) y)) ((((,a ...) (,b ...) ,c) ...) (list a b c))))
  (let ((ring (list 1 2 3)))
    (set-cdr! (cddr ring) ring)
    (test 'circular (match ring ((,x ...) x) ((,x ... . ,y) y) (,_ 'circular))))
  (test-error (match '(1 2) ((,x) x)))
  (test-error (match 1))
  ; names of things inside the library
  (test '(1 2 3) (match '(1 2 3) ((,x ,loop ,next) (list x loop next))))
  (test '(any (var t)) (match '(any (var t) nil) ((,t (var t) nil) (list t '(var t))))))

(test-group "Guards"
  (define trace '())
  (define (note x r) (set! trace (cons x trace)) r)
  (test 'second (match 5 (,x (guard (> x 5)) 'first) (,x (guard (> x 4) (< x 6)) 'second) (,x 'third)))
  (test 'yes (match 5 (,x (guard) 'yes)))
  ; fail before the next ones, and before recursive calls
  (test 7 (match '(1 2)
    ((,a ,((lambda (x) (note 'call x)) -> b)) (guard (note 1 #t) (note 2 #f) (note 3 #t)) b)
    (,x 7)))
  (test '(1 2) (reverse trace))
  ; variables of cata patterns are not visible
  (let ((b 'outer))
    (test '(outer 2) (let ((seen #f))
      (match '(1 2) ((,a ,((lambda (x) x) -> b)) (guard (begin (set! seen b) #t)) (list seen b))))))
  ; the one of R7RS, if there is nothing after it
  (test '(caught 5) (match 5 (,x (guard (e (#t (list e x))) (raise 'caught))))))

(test-group "Recursive calls"
  (define (two x) (values x (* x x)))
  (test '((1 2 3) (1 4 9)) (match '(1 2 3) ((,(two -> a b) ...) (list a b))))
  (test '(((1 2) () (3)) ((1 4) () (9)))
    (match '((1 2) () (3)) (((,(two -> a b) ...) ...) (list a b))))
  (test '(() ()) (match '() ((,(two -> a b) ...) (list a b))))
  (test '(0 () 1) (match '(0 1) ((,x ,(two -> a b) ... ,y) (list x a y))))
  (let* ((count 0) (none (lambda (x) (set! count (+ count x)) (values))))
    (test 'done (match '(1 (2 3)) ((,(none ->) (,(none ->) ...)) 'done)))
    (test 6 count))
  (test-error (match '(1 2) ((,(two -> a) ...) a)))
  ; variables of the pattern are visible in operators, and may be shadowed
  (test '(10 20 30) (match '(10 1 2 3) ((,n ,((lambda (x) (* n x)) -> x) ...) x)))
  (test 3 (match '(1 2) ((,x ,((lambda (y) (+ x y)) -> x1)) x1)))
  ; fresh locations
  (test '((1 2) (0 2)) (let ((l (list 1 2)))
    (match l ((,x ,y) (set! x 0) (let ((r (list x y))) (list l r))))))
  ; body is a body in tail position
  (test 3 (match '(1 2) ((,x ,y) (define z (+ x y)) z)))
  (test 'done (let loop ((n 100000)) (match n (0 'done) (,n (loop (- n 1))))))
  ; the expression is evaluated once
  (test '(1 x) (let ((n 0))
    (match (begin (set! n (+ n 1)) 'x) (a 1) (b 2) (,x (guard #f) 3) (,x (list n x))))))

(test-group "The examples of the SRFI: quasiquote"
  (test '(list 3 4) `(list ,(+ 1 2) 4))
  (test '(list a (quote a)) (let ((name 'a)) `(list ,name ',name)))
  (test '(a 3 4 5 6 b) `(a ,(+ 1 2) ,@(map abs '(4 -5 6)) b))
  (test '(a 3 4 5 6 b) `(a ,(+ 1 2) ,(map abs '(4 -5 6)) ... b))
  (test '((1 . a) (2 . b) (3 . c)) `((,'(1 2 3) . ,'(a b c)) ...))
  (test '(((a x) (a 1)) ((a x) (a 2)) ((a x) (a 3))) `(((a ,'((x 1) (x 2) (x 3))) ...) ...))
  (test '((a x) (a 1) (a x) (a 2) (a x) (a 3)) `((a ,'((x 1) (x 2) (x 3))) ... ...))
  (test '((a x 1) (a x 2) (a x 3)) `((a ,@'((x 1) (x 2) (x 3))) ...))
  (test '((1 2 3) ...) `(... (,'(1 2 3) ...)))
  (test '(a `(b ,(list 1 2) ... ,(foo 1 3 d) e) f)
    `(a `(b ,(list 1 2) ... ,(foo ,(list 1 3) ... d) e) f)))

(test-group "Quasiquote"
  (test 'x `x)
  (test 3 `,(+ 1 2))
  (test '(1 2 . 3) `(,@'(1 2) . 3))
  (test '(a 1 2) `(a . ,'(1 2)))
  (test '(a . 5) `(a . ,(+ 2 3)))
  (test '#(a 1 2 #(b 3 4) #(c d)) `#(a ,@'(1 2) #(b ,'(3 4) ...) #(c d)))
  (test '(1 2 3 4 5 6 7 8 . 9)
    `(1 (unquote 2 3) (unquote) (unquote-splicing '(4) '(5 6)) (unquote '(7) '(8)) ... . ,9))
  (test '((x 1 3) (x 2 4)) `((x (unquote '(1 2) '(3 4))) ...))
  (test '(1 2 3 4) `(,'(((1) (2 3)) ((4))) ... ... ...))
  (test '(1 2 3) `(,@'((1 2) (3)) ...))
  (test '((x 1 y) (x 2 y) . z) `((x ,'(1 2) y) ... . z))
  (test '((a (1 2)) (b (3))) (let ((n '((1 2) (3))) (m '(a b))) `((,m (,n ...)) ...)))
  (test '() `((a ,'()) ...))
  (test '(a `(b ,(c ,(+ 1 2)))) `(a `(b ,(c ,',(+ 1 2)))) )
  (test '(a `(b ,(c 3 3 4))) `(a `(b ,(c ,(+ 1 2) ,@'(3 4)))))
  (test '(1 `,5) `(1 `,,(+ 2 3)))
  (test '(... 1 2) `((... ...) ,'(1 2) ...))
  (test '(a (b 1 2 ...) 1) `(a (... (b ,@'(1 2) ...)) ,1))
  (test '(1 ((unquote x) (unquote-splicing x))) `(1 ,'((unquote x) (unquote-splicing x))))
  (test-error `((,'(1 2) ,'(1 2 3)) ...))
  ; names of things inside the library
  (test '((1 x) (2 x)) (let ((t '(1 2)) (x 'x)) `((,t ,(list x x)) ...))))

(test-group "Quasiquote in the body"
  (define-syntax swap
    (syntax-rules () ((_ exp) (match exp (((,a ,b) (... ...)) `((,b . ,a) (... ...)))))))
  (test '((2 . 1) (4 . 3)) (swap '((1 2) (3 4))))
  (test '((1 3) (2 4)) (match '((1 2) (3 4)) ((,x ,y) `((,x ,y) ...))))
  (test '(1 `(,x ... ,(1 2)))
    (match '(1 2) ((,x ...) `(,(car x) `(,x ... ,(,x ...))))))
  (test '((a 1 2) (b 3)) ; inner match in the body of another one
    (match '((a (1 2)) (b (3)))
      (((,n ,l) ...) (map (lambda (n l) (match l ((,x ...) `(,n ,x ...)))) n l)))))

(test-end)
