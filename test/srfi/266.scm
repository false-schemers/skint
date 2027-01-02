;;; Tests for SRFI 266 [cco]

(import (scheme base) (scheme eval) (scheme inexact) (srfi 111) (srfi 266)
        (only (srfi 266 syntax) expr-form) (prefix (srfi 266) m:)
        (rename (only (srfi srfi-266) expr %) (expr expr2) (% rem)))
(include "test.scm")

(test-begin "srfi-266")

(define env (environment '(scheme base) '(srfi 111) '(srfi 266) '(srfi 266 syntax)))
(define-syntax test-invalid ; an error while the form is expanded
  (syntax-rules ()
    ((_ form ...) (begin (test 'invalid (guard (e (#t 'invalid)) (eval '(lambda () form) env))) ...))))

(test-group "Operators"
  (test '(7 #\b 98 53)
    (list (expr ((vector 5 6 7)) @ 1 + 1 as i in i) (expr ((list #\a #\b)) @. 1)
          (expr ((bytevector 97 98)) @@ 1) (expr @ ((box 53)))))
  (test '(8 -7 7 #f 1 0) (list (expr 2 ** 3) (expr - 7) (expr + 7) (expr not 7) (expr ? 7) (expr ? #f)))
  (test '(6 3 3 -1 5 -1) (list (expr 2 * 3) (expr 6 / 2) (expr 7 // 2) (expr -7 % 2) (expr 2 + 3) (expr 2 - 3)))
  (test '(#t #f #t #f #t #f #f #t)
    (list (expr 1 < 2) (expr 1 > 2) (expr 1 <= 1) (expr 1 >= 2) (expr 1 = 1) (expr 1 = 2) (expr 1 != 1) (expr 1 != 2)))
  (test '(2 #f 1 #f #t) (list (expr 1 and 2) (expr #f and 2) (expr 1 or 2) (expr 1 implies #f) (expr #f implies #f)))
  (test '(-6 20 -2 1 6 7) (list (expr ~ 5) (expr 5 << 2) (expr -8 >> 2) (expr 5 & 3) (expr 5 ^ 3) (expr 5 : 3)))
  (test '(-2 -7 -8) (list (expr 5 ~& 3) (expr 5 ~^ 3) (expr 5 ~: 3)))
  (test '(-5 -6 15 2 1 8 2 20 -2)
    (list (expr fx- 5) (expr fx~ 5) (expr 5 fx* 3) (expr 5 fx// 2) (expr 5 fx% 2) (expr 5 fx+ 3) (expr 5 fx- 3)
          (expr 5 fx<< 2) (expr -8 fx>> 2)))
  (test '(#t #f #t #f #f #t 1 6 7)
    (list (expr 1 fx< 2) (expr 1 fx> 2) (expr 1 fx<= 2) (expr 1 fx>= 2) (expr 1 fx= 2) (expr 1 fx!= 2)
          (expr 5 fx& 3) (expr 5 fx^ 3) (expr 5 fx: 3)))
  (test '(-5. 10. 2.5 2. 1. 7. 3.)
    (list (expr fl- 5.) (expr 5. fl* 2.) (expr 5. fl/ 2.) (expr 5. fl// 2.) (expr 5. fl% 2.) (expr 5. fl+ 2.) (expr 5. fl- 2.)))
  (test '(#t #f #t #f #f #t)
    (list (expr 1. fl< 2.) (expr 1. fl> 2.) (expr 1. fl<= 2.) (expr 1. fl>= 2.) (expr 1. fl= 2.) (expr 1. fl!= 2.)))
  (test 'small (expr ('x) if #f else ('small)))
  (test 7 (expr ((values 3 4)) as x y in x + y)))

(define-syntax form (syntax-rules () ((_ item ...) (expr-form quote item ...))))

(test-group "Priorities"
  (test '(- (+ a (* b c)) d) (form a + b * c - d))
  (test '(* (- (expt a b)) c) (form - a ** b * c))
  (test '(expt (expt a b) c) (form a ** b ** c)) ; associates to the left, as in the table
  (test '(expt a (- b)) (form a ** - b))
  (test '(+ (- (unbox a)) (vector-ref b i)) (form - @ a + b @ i))
  (test '(and (= (not a) b) c) (form not a = b and c))
  (test '(or (and a b c) d (and e f)) (form a and b and c or d or e and f))
  (test '(* (quotient (* a b) c) d e) (form a * b // c * d * e))
  (test '(- (+ (- a b) c) d e) (form a - b + c - d - e))
  (test '(bitwise-ior (bitwise-xor (bitwise-and a b) c d) e) (form a & b ^ c ^ d : e))
  (test '(if d (if b a c) e) (form a if b else c if d else e))
  (test '(if (if c b d) a e) (form a if b if c else d else e))
  (test '(let-values (((v) (+ a b))) (* v v)) (form a + b as v in v * v))
  (test '(if c (let-values (((v) a)) (or v b)) d) (form a as v in v or b if c else d))
  (test '(let-values ((() a)) b) (form a as in b)))

(test-group "Calls and subexpressions"
  (define (f . l) (cons 'f l))
  (define (twice g) (lambda (x) (g (g x))))
  (test '((f) (f 1) (f 3 (f) 5)) (list (expr f()) (expr f(1)) (expr f(1 + 2)(f())(5))))
  (test '(f (1 2) (f)) (expr f((list 1 2))((f))))
  (test '(f (f 1)) (expr (twice(f))(1)))
  (test -4 (expr - abs(-3) - 1))
  (test '(f x "a" #(1) #t #\a) (expr f((quote x))("a")(#(1))(#t)(#\a)))
  (test 9 (expr ((1 + 2) * (3))))
  (test 10 (let ((apply-to (lambda (g a b) (g a b)))) (expr apply-to(*)(2)(5)))))

(test-group "Comparisons"
  (let* ((log '()) (n (lambda (x) (set! log (cons x log)) x))
         (times (lambda (x) (let loop ((l log) (k 0)) (if (null? l) k (loop (cdr l) (if (= (car l) x) (+ k 1) k)))))))
    (test '(#t 1 1 1) ; each operand is evaluated once
      (let ((r (expr n(1) < n(2) <= n(3)))) (cons r (map times '(1 2 3)))))
    (set! log '())
    (test '(#f 1 1 0) ; and only as many of them as needed
      (let ((r (expr n(2) < n(1) <= n(3)))) (cons r (map times '(1 2 3))))))
  (test '(#t #f #f #f) (map (lambda (a b c d) (expr a < b <= c = d)) '(1 2 1 1) '(2 2 3 2) '(3 3 2 3) '(3 3 2 4)))
  ;; what follows a chain of them is not a part of it
  (test '(#t #t #f) (map (lambda (a d) (expr a < 1 <= 2 or d)) '(0 5 5) '(#f #t #f)))
  (test '(yes no) (map (lambda (a) (expr ('yes) if a < 1 <= 2 else ('no))) '(0 5)))
  (test '(#f #t) (map (lambda (a) (expr #f if 0 < a <= 2 else #t)) '(1 3))))

(test-group "Operators are bindings"
  (test '(1 3) (list (expr2 5 rem 2) (expr 5 m:fx- 2)))
  (test 8 (let ((- 3)) (expr 5 + -)))
  (test '(1 2) (let ((in 1) (as 2)) (expr list(in)(as))))
  (test 5 (let-syntax ((m (syntax-rules () ((_ x op y) (let ((+ 1)) (expr x op y)))))) (m 2 + 3)))
  (test 12 (let-syntax ((plus (syntax-rules () ((_ x y) (expr (x + y) * 2))))) (plus 2 4))))

(test-group "Invalid expressions"
  (test-invalid (expr) (expr ()) (expr 1 +) (expr -) (expr 1 2) (expr 1 (2)) (expr car() ((1))) (expr car (1) ())
    (expr 1 if 2) (expr 1 else 2) (expr 1 if 2 and else 3) (expr 1 in 2) (expr 1 as x) (expr 1 as 2 in 3)
    (expr (1 . 2)) (expr 1 + (2 3)) (% 1 2) (fx< 1 2)))

;;; Tests of the sample implementation
;;;
;;; SPDX-FileCopyrightText: 2026 José Bollo
;;; SPDX-License-Identifier: MIT
;;;
;;; Permission is hereby granted, free of charge, to any person obtaining a copy of this
;;; software and associated documentation files (the "Software"), to deal in the
;;; Software without restriction, including without limitation the rights to use, copy,
;;; modify, merge, publish, distribute, sublicense, and/or sell copies of the Software,
;;; and to permit persons to whom the Software is furnished to do so, subject to the
;;; following conditions:
;;;
;;; The above copyright notice and this permission notice shall be included in all
;;; copies or substantial portions of the Software.
;;;
;;; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,
;;; INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A
;;; PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
;;; HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF
;;; CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE
;;; OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
;;;
;;; The two programs there, one for the values and one for the expansion, are one here.
;;; In the expansion, subexpressions are expanded too; names of temporary variables are
;;; not compared; and the forms of this implementation are changed to those that the
;;; tests have. [cco]

(define (bitwise-arithmetic-shift-left x n) (* x (expt 2 n)))
(define (bitwise-arithmetic-shift-right x n) (floor-quotient x (expt 2 n)))

(define (expand form)
  (define (args) (map expand (cdr form)))
  (if (not (pair? form))
      form
      (case (car form)
        ((expr) (expand (eval `(expr-form quote . ,(cdr form)) env)))
        ((bool->int) `(if ,@(args) 1 0))
        ((not=) `(not (= ,@(args))))
        ((implies-or) `(or (not ,(expand (cadr form))) ,(expand (car (cddr form)))))
        ((shift-left) `(bitwise-arithmetic-shift-left ,@(args)))
        ((shift-right) `(bitwise-arithmetic-shift-right ,@(args)))
        ((let-values)
         (let ((binding (car (cadr form))))
           `(call-with-values (lambda () ,(expand (cadr binding)))
              (lambda ,(car binding) ,(expand (car (cddr form)))))))
        (else (cons (expand (car form)) (args))))))

(define (rename-temporaries form)
  (cond ((pair? form) (cons (rename-temporaries (car form)) (rename-temporaries (cdr form))))
        ((memq form '(temporary-1 temporary-2)) 't)
        (else form)))

(define-syntax values->list ; one of the tests has two values
  (syntax-rules () ((_ e) (call-with-values (lambda () e) list))))

(define-syntax test-set
  (syntax-rules ()
    ((_ title ((ex ...) re) ...)
     (test-group title
       (begin
         (test (values->list re) (values->list (expr ex ...)))
         (test (rename-temporaries 're) (expand '(expr ex ...))))
       ...))))

(define a 10)
(define b 100)
(define c 1000)
(define d 10000)
(define e 100000)
(define f 1000000)
(define i 4)
(define j 7)
(define u 20)
(define v 30)
(define w 40)
(define x 50)
(define y 60)
(define z 70)
(define (f0) 500)
(define (f1 x) (* 2 x))
(define (f2 x y) (+ (* 2 x) (* 3 y)))
(define (f3 x y z) (+ (* 2 x) (* 3 y) (* 5 z)))
(define (g1 x) (* 7 x))
(define (ff p) (lambda (x) (+ 13 (p x))))
(define B (box 53))
(define (ff1 p x) (* 103 (p x)))
(define dx 0.000005)
(set! x 1)
(define (g x) (- (* x x) 1))
(define (deriv p) (lambda (x) (/ (- (p (+ x dx)) (p x)) dx)))
(define (square x) (* x x))

;--------------------------------------------------------
; standard operations
(test-set "test expr syntax (standard operators)"
        ((1)              1)
        ((a)              a)
        (((a))            a)
        ((((f0)))         (f0))
        ((- a)            (- a))
        ((- a + b)        (+ (- a) b))
        ((+ a)            (+ a))
        ((+ - a)          (+ (- a)))
        ((? a)            (if a 1 0))
        ((a + b)          (+ a b))
        ((a + b + c)      (+ a b c))
        ((a - b)          (- a b))
        ((a - b - c)      (- a b c))
        ((a + b - c - d - e + 4 + 5 * f)
                          (+ (- (+ a b) c d e) 4 (* 5 f)))
        ((a / b)          (/ a b))
        ((a / b / c)      (/ a b c))
        ((a * b)          (* a b))
        ((a * b * c)      (* a b c))
        ((- a ** (i + j)) (- (expt a (+ i j))))
        ((- a * (i + j))  (* (- a) (+ i j)))
        ((a + b * c * d)  (+ a (* b c d)))
        ((a * b + c * d)  (+ (* a b) (* c d)))
        ((a // b)         (quotient a b))
        ((a // b // c)    (quotient (quotient a b) c))
        ((a % b)          (remainder a b))
        ((a % b % c)      (remainder (remainder a b) c))
        ((1 << a % 8)     (bitwise-arithmetic-shift-left 1 (remainder a 8)))
        ((65536 >> a % 8) (bitwise-arithmetic-shift-right 65536 (remainder a 8)))
        ((f0())           (f0))
        ((f1(a))          (f1 a))
        ((f1(a) + b)      (+ (f1 a) b))
        ((f1(a) * b)      (* (f1 a) b))
        ((f1(a + b))      (f1 (+ a b)))
        ((f1(a * b))      (f1 (* a b)))
        ((f3(a)(b + c)(d)) (f3 a (+ b c) d))
        ((f2(a + b)(c))   (f2 (+ a b) c))
        ((f1(g1(a)))      (f1 (g1 a)))
        (((ff(g1))(a))    ((ff g1) a))
        ((ff1(g)(a))      (ff1 g a))
        ((cos(2 * a) + sin(3 * b))
                          (+ (cos (* 2 a)) (sin (* 3 b))))
        ((square(cos(a)) + square(sin(b)))
                          (+ (square (cos a)) (square (sin b))))
        ((a < b < c)      (< a b c))
        ((a < b <= c)     (let ((temporary-1 b))
                            (and (< a temporary-1)
                                 (<= temporary-1 c))))
        ((a < b <= c < d) (let ((temporary-1 b))
                            (and (< a temporary-1)
                                 (let ((temporary-2 c))
                                   (and (<= temporary-1 temporary-2)
                                        (< temporary-2 d))))))
        ((a = b = c < d < e)
                          (let ((temporary-1 c))
                            (and (= a b temporary-1)
                                 (< temporary-1 d e))))
;        ((@ B != 78)      (not (= (unbox B) 78)))
        ((u implies z)    (or (not u) z))
        ((a and b and c or u or v and not i)
                          (or (and a b c) u (and v (not i))))
        (((a and b and c) or u or (v and not i))
                          (or (and a b c) u (and v (not i))))
        ((a and b and (c or u or v) and not i)
                          (and a b (or c u v) (not i)))
        ((45 if a else 28)
                          (if a 45 28))
        ((a + b if x implies y else 7 * b + a)
                          (if (or (not x) y) (+ a b) (+ (* 7 b) a)))
        ((a if (b if c else d) else e)
                          (if (if c b d) a e))
        ((a if b if c else d else e)
                          (if (if c b d) a e))
        ((a + b as c in c * d)
                          ;(let-values (((c) (+ a b))) (* c d)))
                          (call-with-values (lambda () (+ a b)) (lambda (c) (* c d))))
        ((a + b as v in 4 * v ** 2 + 5 * v + 34)
                          ;(let-values (((v) (+ a b))) (+ (* 4 (expt v 2)) (* 5 v) 34)))
                          (call-with-values (lambda () (+ a b)) (lambda (v) (+ (* 4 (expt v 2)) (* 5 v) 34))))
        ((a + b as v in 4 * v ** 2 + 5 * v - 34)
                          ;(let-values (((v) (+ a b))) (- (+ (* 4 (expt v 2)) (* 5 v)) 34)))
                          (call-with-values (lambda () (+ a b)) (lambda (v) (- (+ (* 4 (expt v 2)) (* 5 v)) 34))))
        ((a + b as v in 4 * v ** 2 - 5 * v + 34)
                          ;(let-values (((v) (+ a b))) (+ (- (* 4 (expt v 2)) (* 5 v)) 34)))
                          (call-with-values (lambda () (+ a b)) (lambda (v) (+ (- (* 4 (expt v 2)) (* 5 v)) 34))))
        ((floor/ (a)(b) as q r in q + ? positive?(r))
                          ;(let-values (((q r) (floor/ a b))) (+ q (if (positive? r) 1 0))))
                          (call-with-values (lambda () (floor/ a b)) (lambda (q r) (+ q (if (positive? r) 1 0)))))
        ((a if (b if (u as v in w) else d) else e)
                          ;(if (if (let-values (((v) u)) w) b d) a e))
                          (if (if (call-with-values (lambda () u) (lambda (v) w)) b d) a e))
        ((a if b if u as v in w else d else e)
                          ;(if (if (let-values (((v) u)) w) b d) a e))
                          (if (if (call-with-values (lambda () u) (lambda (v) w)) b d) a e))
   )

;--------------------------------------------------------

(test-set "test expr syntax (sample expressions)"

        ((sqrt(b * b - 4 * a * c) as delta in
           values ((- b + delta) / (2 * a))
                  ((- b - delta) / (2 * a)))
;         (let-values (((delta) (sqrt (- (* b b) (* 4 a c)))))
;           (values (/ (+ (- b) delta) (* 2 a))
;                   (/ (- (- b) delta) (* 2 a)))))
          (call-with-values (lambda () (sqrt (- (* b b) (* 4 a c)))) (lambda (delta) (values (/ (+ (- b) delta) (* 2 a)) (/ (- (- b) delta) (* 2 a))))))

        (((g(x + dx) - g(x)) / dx)
         (/ (- (g (+ x dx)) (g x)) dx))

        (( x - g(x) / (deriv(g))(x))
         (- x (/ (g x) ((deriv g) x))))

        ((a < 1 and b + c != 9)
         (and (< a 1) (not (= (+ b c) 9))))

        ((a + b + c < d <= x - y - z)
         (let ((temporary-1 d)) (and (< (+ a b c) temporary-1) (<= temporary-1 (- x y z)))))
  )

(let* ((+ 10)
       (r (expr 5 - +)))
    (test -5 r))

(test-end)
