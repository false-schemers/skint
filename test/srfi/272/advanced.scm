(import (srfi 272 advanced))
(import (scheme base) (scheme read) (scheme write))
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

(test-end)
