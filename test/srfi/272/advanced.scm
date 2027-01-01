(import (srfi 272 advanced))
(import (scheme base) (scheme read) (scheme write) (scheme file))
(import (only (skint print) print-width))
(import (only (skint) make-numvector numvector-set!))
(include "../test.scm")

(test-begin "srfi-272-advanced")

(define (printed obj . kv)
  (let ((p (open-output-string)))
    (apply pp obj p kv)
    (get-output-string p)))

;; --------------------------------------------------- a separate implementation

; the first three libraries are (skint print) repackaged and share its
; parameters; this one is the portable printer and shares nothing with it
(test #f (eq? pp-width print-width))

(test "(a b)\n" (printed '(a b)))
(test "(1 2 3 4 5 6\n 7 8)\n" (printed '(1 2 3 4 5 6 7 8) pp-width 12))

;; ---------------------------------------------------------------- parameters

(test "(let ([a 1]) a)\n" (printed '(let ((a 1)) a) pp-code #t pp-brackets #t))
(test "(let ((a 1)) a)\n" (printed '(let ((a 1)) a) pp-code #t pp-brackets #f))
(test "(1 (2 (...)))\n" (printed '(1 (2 (3 (4)))) pp-level 2))
(test "(1 2 3 ...)\n" (printed '(1 2 3 4 5 6) pp-length 3))
(test "#xff\n" (printed 255 pp-radix 16))

; pp-lines stops after the given number of lines and marks the cut
(test "(a (b c)\n (d (e f)) ..)\n\n" (printed '(a (b c) (d (e f)) g) pp-width 10 pp-lines 2))

;; -------------------------------------------------------- sharing and cycles

(define (shared-pair) (let ((y (list 1 2))) (list y y)))
(define (cyclic) (let ((c (list 1 2))) (set-cdr! (cdr c) c) c))

(test "((1 2) (1 2))\n" (printed (shared-pair)))
(test "#0=(1 2 . #0#)\n" (printed (cyclic)))
(test "(#0=(1 2) #0#)\n" (printed (shared-pair) pp-graph #t))
(test "(#0=(1 2) #0#)\n" (let ((p (open-output-string)))
                           (pprint-shared (shared-pair) p)
                           (get-output-string p)))

;; ---------------------------------------------------------- numerical vectors

; this library knows every numerical vector type skint has
(define (filled type n)
  (let ((v (make-numvector type n)))
    (when (< type 10)
      (let loop ((i 0)) (when (< i n) (numvector-set! v i 1) (loop (+ i 1)))))
    v))

;[cco] u32, s32, u64, s64, c64 and c128 exist only under OPT_TOWER, so a
; towerless build cannot make one at all and skips these cases entirely
(define tower? (and (memq 'full-numeric-tower (features)) #t))

(when tower?
  (test "#u32(1 1 1 1\n     1 1)\n" (printed (filled 4 6) pp-width 12))
  (test "#s32(1 1 1 1\n     1 1)\n" (printed (filled 5 6) pp-width 12))
  (test "#u64(1 1 1 1\n     1 1)\n" (printed (filled 6 6) pp-width 12))
  (test "#s64(1 1 1 1\n     1 1)\n" (printed (filled 7 6) pp-width 12))
  (test "#c64(0.0+0.0i\n     0.0+0.0i\n     0.0+0.0i)\n" (printed (filled 14 3) pp-width 20))
  (test "#c128(0.0+0.0i\n      0.0+0.0i\n      0.0+0.0i)\n" (printed (filled 15 3) pp-width 20)))

; and the ones it already knew, which are there in every build
(test "#s8(1 1 1 1\n    1 1)\n" (printed (filled 1 6) pp-width 12))
(test "#u16(1 1 1 1\n     1 1)\n" (printed (filled 2 6) pp-width 12))

; each of them reads back as what was printed
(define (roundtrips? type)
  (let ((v (filled type 3)))
    (equal? v (read (open-input-string (printed v))))))
(test #t (roundtrips? 3))
(test #t (roundtrips? 11))
(when tower?
  (test #t (roundtrips? 4))
  (test #t (roundtrips? 5))
  (test #t (roundtrips? 6))
  (test #t (roundtrips? 7))
  (test #t (roundtrips? 14))
  (test #t (roundtrips? 15)))

;; ------------------------------------------------------- internal comments

(define l1 '(b 1))
(define l2 '(c 2))
(define (deco . l) ; object, its comments, ...
  (lambda (x)
    (let loop ((l l))
      (cond ((null? l) #f) ((eq? (car l) x) (cadr l)) (else (loop (cddr l)))))))

; a line is broken around a comment, even if everything fits
(test "(a (b 1) ; x\n   (c 2))\n"
  (printed (list 'a l1 l2) pp-decorate (deco l1 '("; x"))))
(test "(a (b 1)\n   ; y\n   (c 2))\n"
  (printed (list 'a l1 l2) pp-decorate (deco l2 '(#f "; y"))))
(test "(a\n  ; y\n  (b 1) (c 2))\n"
  (printed (list 'a l1 l2) pp-decorate (deco l1 '(#f "; y"))))
(test "(define x\n  ; y\n  (b 1)\n  (c 2))\n"
  (printed (list 'define 'x l1 l2) pp-decorate (deco l1 '(#f "; y"))))
(test "(cond\n  ((b 1) ; x\n   (c 2)))\n"
  (printed `(cond (,l1 ,l2)) pp-decorate (deco l1 '("; x"))))
(test "#((b 1) ; x\n  (c 2))\n"
  (printed (vector l1 l2) pp-decorate (deco l1 '("; x"))))
(test "((b 1) ; x\n . a)\n"
  (printed (cons l1 'a) pp-decorate (deco l1 '("; x"))))

; comment on the line of an operator does not move its arguments
(test "(if ; x\n    (b 1)\n    (c 2))\n"
  (printed (list 'if l1 l2) pp-decorate (deco 'if '("; x"))))
(test "(or ; x\n    (b 1) (c 2))\n"
  (printed (list 'or l1 l2) pp-decorate (deco 'or '("; x"))))
(test "(if\n  ; x\n  (b 1)\n  (c 2))\n"
  (printed (list 'if l1 l2) pp-decorate (deco l1 '(#f "; x"))))

; closing parens go before the comment of the last element
(test "(a (d (c 2))) ; y\n"
  (printed (list 'a (list 'd l2)) pp-decorate (deco l2 '("; y"))))
(test "(a (d (c 2)) ; y\n   (b 1))\n"
  (printed (list 'a (list 'd l2) l1) pp-decorate (deco l2 '("; y"))))
(let ((l3 (list 'd l2)))
  (test "(a (d (c 2)) ; y\n   ; z\n   (b 1))\n"
    (printed (list 'a l3 l1) pp-decorate (deco l2 '("; y") l3 '("; z")))))

; comments of a quoted datum belong to the whole
(test "(a\n  ; y\n  '(b 1) ; x\n  (c 2))\n"
  (printed `(a ',l1 ,l2) pp-decorate (deco l1 '("; x" "; y"))))

; shared parts keep their comments, and show them once
(test "(a #0=(b 1) ; x\n   #0# (c 2))\n"
  (printed (list 'a l1 l1 l2) pp-graph #t pp-decorate (deco l1 '("; x"))))

; comments of atoms are found by the pairs that hold them; the first procedure
; is not called for atoms then
(define (deco/atoms ld . l) ; decorator for the rest, cell, its comments, ...
  (cons (lambda (x) (if (symbol? x) (error "atom" x) (ld x))) (apply deco l)))
(let ((x (list 'a 'b 'b 'c)))
  (test "(a b ; x\n   b c)\n"
    (printed x pp-decorate (deco/atoms (deco) (cdr x) '("; x"))))
  (test "(a b\n   ; x\n   b c)\n"
    (printed x pp-decorate (deco/atoms (deco) (cddr x) '(#f "; x"))))
  (test "(a b b c) ; x\n"
    (printed x pp-decorate (deco/atoms (deco) (cdddr x) '("; x"))))
  (test "(#0=(b 1) #0# a b ; x\n  b c)\n" ; cells are copied here
    (printed (cons l1 (cons l1 x)) pp-graph #t
      pp-decorate (deco/atoms (deco) (cdr x) '("; x")))))
(test-error (printed '(a) pp-decorate (cons (deco) 1)))

; same for all objects printed by hooks as atoms, unless they can be labeled
(define-record-type <thing> (make-thing name) thing? (name thing-name))
(define (thing-hooks sh?)
  (add-pp-hook (pp-hooks) thing?
    (atom-pp-hook sh? (lambda (x) (string-length (thing-name x)))
      (lambda (x radix) (list 'number (thing-name x))))))
(let* ((t (make-thing "<t>")) (x (list 'a t 'b)))
  (define (no-things x) (if (thing? x) (error "atom" x) #f))
  (test "(a <t> ; x\n   b)\n"
    (printed x pp-hooks (thing-hooks #f)
      pp-decorate (cons no-things (deco (cdr x) '("; x")))))
  (test "(a <t> ; x\n   b)\n"
    (printed x pp-hooks (thing-hooks #t)
      pp-decorate (cons (deco t '("; x")) (lambda (x) #f)))))

; read macros defined by hooks do not change the way their elements are printed
(let* ((mac (lambda (x) (make-thing x)))
       (hs (add-pp-hook (pp-hooks) thing? (rmac-pp-hook "#;" thing-name mac)))
       (x (mac '(if (aaaa) (bbbb) (cccc)))))
  (test "(f #;(if (aaaa) (bbbb) (cccc)))\n" (printed (list 'f x) pp-hooks hs pp-code #t))
  (test "#;(if (aaaa)\n      (bbbb)\n      (cccc))\n"
    (printed x pp-hooks hs pp-code #t pp-width 20 pp-miser-width #f))
  (test "'(#;a `(b ,#;c))\n"
    (printed (list 'quote (list (mac 'a) (list 'quasiquote (list 'b (list 'unquote (mac 'c))))))
      pp-hooks hs pp-code #t)))

; registry of hooks: hook objects, #t for tests that return hooks, #f to remove
(let* ((t (make-thing "abc")) (hs0 (pp-hooks))
       (hook (lambda (s) (atom-pp-hook #f (lambda (x) (string-length s)) (lambda (x r) (list s)))))
       (h1 (hook "<1>")) (h2 (hook "<2>"))
       (test2 (lambda (x) (and (thing? x) h2)))
       (hs1 (add-pp-hook hs0 thing? h1)) (hs2 (add-pp-hook hs1 test2 #t)))
  (define (show hs) (printed t pp-hooks hs))
  (test "<1>\n" (show hs1))
  (test "<2>\n" (show hs2)) ; new ones are tested first
  (test #t (eq? h1 (lookup-pp-hook hs2 thing?)))
  (test #t (lookup-pp-hook hs2 test2))
  (test #f (lookup-pp-hook hs1 test2)) ; not modified
  (test "<1>\n" (show (add-pp-hook hs2 test2 #f)))
  (test #f (lookup-pp-hook (add-pp-hook hs2 test2 #f) test2))
  (test "<2>\n" (show (add-pp-hook hs2 thing? h2)))
  (test "<2>\n" (show (add-pp-hook (add-pp-hook hs2 thing? #f) test2 #t)))
  (test #t (equal? hs1 (add-pp-hook hs1 test2 #f))) ; nothing to remove
  (test-error (add-pp-hook hs0 thing? 42))
  ; the global one
  (pretty-hook thing? h1)
  (test #t (eq? h1 (pretty-hook thing?)))
  (test "<1>\n" (printed t))
  (pretty-hook test2 #t)
  (test #t (pretty-hook test2))
  (test "<2>\n" (printed t))
  (pretty-hook test2 #f)
  (test #f (pretty-hook test2))
  (test "<1>\n" (printed t))
  (pretty-hook thing? #f)
  (test #f (pretty-hook thing?))
  (test #t (equal? hs0 (pp-hooks))))
; same for styles
(let ((ss (add-pp-style (pp-styles) 'foo '(_ e . body))))
  (test #t (equal? ss (add-pp-style ss 'no-such-style #f)))
  (test #f (lookup-pp-style (add-pp-style (add-pp-style ss 'no-such-style #f) 'foo #f) 'foo)))

; colors that come from hooks are used outside of colored regions only
(define (tags sc start?)
  (if start? (string-append "<" (symbol->string sc) ">") "</>"))
(let ((t (make-thing "42")))
  (test "(f <number>42</> <number>1</>)\n"
    (printed (list 'f t 1) pp-code #t pp-color tags pp-hooks (thing-hooks #f)))
  (test "<literal>'(42</> <literal>1</> <literal>a)</>\n"
    (printed (list 'quote (list t 1 'a)) pp-code #t pp-color tags pp-hooks (thing-hooks #f))))

; there is no notation to keep here
(test "(255 1.5)\n" (printed '(255 1.5) pp-radix #t))
(test "255\n" (parameterize ((pp-radix #t)) (printed 255)))
(test-error (printed 255 pp-radix 'hex))

; what fits without comments stays on the same line
(let* ((hd (list 'f 'a 'b)) (x (list 'define hd 'b)))
  (test "(define (f a ; x\n          b)\n  b)\n"
    (printed x pp-decorate (deco/atoms (deco) (cdr hd) '("; x"))))
  (test "(define (f a b) ; x\n  b)\n"
    (printed x pp-decorate (deco/atoms (deco) (cddr hd) '("; x")))))
(test "(let ((b 1) ; x\n      (c 2))\n  a)\n"
  (printed (list 'let (list l1 l2) 'a) pp-decorate (deco l1 '("; x"))))

; no place for comments
(test "(a (b 1) (c 2))"
  (printed (list 'a l1 l2) pp-pretty #f pp-decorate (deco l1 '("; x"))))
(test "(a (b 1))"
  (printed (list 'a l1) pp-newline #f pp-decorate (deco l1 '("; x"))))

;; -------------------------------------------------------------- odd shapes

; an atom where the style of the form expects a list
(test "(guard \"x\")\n" (printed '(guard "x")))
(test "(guard #(1 2) y)\n" (printed '(guard #(1 2) y)))
(test "(guard () y)\n" (printed '(guard () y)))

; empty vector next to shared parts and cycles
(test "(#0=(b 1) #0# #())\n" (printed (list l1 l1 (vector)) pp-graph #t))
(test "#0=(1 #() . #0#)\n"
  (printed (let ((x (list 1 (vector)))) (set-cdr! (cdr x) x) x)))

; long lists of formals are aligned after the paren, and definition heads
; use standard indent, like applications
(test "(lambda\n  (alpha beta gamma\n   delta epsilon)\n  (bar))\n"
  (printed '(lambda (alpha beta gamma delta epsilon) (bar)) pp-width 24))
(test "(define\n  (foo alpha beta gamma\n    delta epsilon)\n  (bar))\n"
  (printed '(define (foo alpha beta gamma delta epsilon) (bar)) pp-width 24))
(test "(define\n   (foo alpha beta gamma\n      delta epsilon)\n   (bar))\n"
  (printed '(define (foo alpha beta gamma delta epsilon) (bar)) pp-width 26 pp-tab 2))

; elements of f32 and c64 vectors are written as write does it, with the digits of
; a float, and not with those of the double numvector-ref gives
(define (as-written? s)
  (let ((v (read (open-input-string s))) (p (open-output-string)))
    (write v p)
    (and (equal? s (get-output-string p)) (equal? s (printed v pp-newline #f)))))
(test-assert (as-written? "#f32()"))
(test-assert (as-written? "#f32(0.1 2.0 -0.0 1e10 1e30 1e-45 +inf.0 -inf.0 +nan.0)"))
(test-assert (as-written? "#f64(0.1 2.0 -0.0 10000000000.0 1e30)"))
(test-assert (as-written? "(1 #f32(0.1) #(#f32(0.3 0.7)) 0.1)"))
(when tower?
  (test-assert (as-written? "#c64(0.1+1e10i 2.0-0.0i 1e-45+inf.0i)"))
  (test-assert (as-written? "#c128(0.1+1e30i 2.0-0.0i)")))
(test "#f32(0.1 0.2\n     0.3 0.4)\n"
  (printed (read (open-input-string "#f32(0.1 0.2 0.3 0.4)")) pp-width 13))

; pprint-file applies pp-indent to the whole file: all lines but the first are
; shifted by it
(define in-name "272-adv.tmp")
(define (reprinted s . kv)
  (let ((op (open-output-string)))
    (when (file-exists? in-name) (delete-file in-name))
    (call-with-output-file in-name (lambda (p) (write-string s p)))
    (parameterize ((current-output-port op)) (apply pprint-file in-name kv))
    (delete-file in-name)
    (get-output-string op)))
(define top-forms "; a\n(define (f alpha beta) (body gamma delta))\n\n; c\n(g) ; d\nh")
(test top-forms (reprinted top-forms))
(test "; a\n    (define (f alpha beta)\n      (body gamma delta))\n\n    ; c\n    (g) ; d\n    h"
  (reprinted top-forms pp-indent 4 pp-width 40))
(test "(define (f alpha beta)\n      (body gamma delta))\n\n    (g)\n\n    h\n\n"
  (reprinted top-forms pp-indent 4 pp-width 40 pp-decorate #f))

; a larger object: all shared parts are marked, and only they are, also if garbage
; is collected in the process; reading it back gives the same structure
(define (shared-list n)
  (let loop ((i 0) (l '()))
    (if (= i n) l (loop (+ i 1) (cons (let ((x (list i))) (list x x (list i))) l)))))
(define (same-sharing? l n)
  (or (and (null? l) (= n 0))
      (let ((x (car l)))
        (and (eq? (car x) (cadr x)) (not (eq? (car x) (caddr x)))
             (equal? x (list (list (- n 1)) (list (- n 1)) (list (- n 1))))
             (same-sharing? (cdr l) (- n 1))))))
(test #t (same-sharing?
  (read (open-input-string (printed (shared-list 2000) pp-graph #t pp-code #f))) 2000))
(test #f (memv #\= (string->list (printed (shared-list 2000) pp-circle #t pp-code #f))))

; comments are found by the original object, though there are shared parts inside
(define commented (shared-list 200))
(define (count-char c s)
  (let loop ((l (string->list s)) (n 0))
    (if (null? l) n (loop (cdr l) (if (char=? (car l) c) (+ n 1) n)))))
(test 200
  (count-char #\;
    (printed commented pp-graph #t
      pp-decorate (lambda (x) (and (memq x commented) '("; c"))))))

(test-end)
