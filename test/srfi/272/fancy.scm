(import (srfi 272 fancy))
(import (scheme base) (scheme file) (scheme read) (scheme write))
(import (only (skint) make-numvector numvector-set!))
(include "../test.scm")

(test-begin "srfi-272-fancy")

(define (printed obj . kv)
  (let ((p (open-output-string)))
    (apply pp obj p kv)
    (get-output-string p)))

(define (contents fn)
  (call-with-input-file fn
    (lambda (p)
      (let loop ((acc '()))
        (let ((c (read-char p)))
          (if (eof-object? c)
              (list->string (reverse acc))
              (loop (cons c acc))))))))

(define (contains? s sub)
  (let ((n (string-length s)) (m (string-length sub)))
    (let loop ((i 0))
      (cond ((> (+ i m) n) #f)
            ((string=? (substring s i (+ i m)) sub) #t)
            (else (loop (+ i 1)))))))

;; ------------------------------------------ everything advanced does, and more

(test "(a b)\n" (printed '(a b)))
(test "(let ([a 1]) a)\n" (printed '(let ((a 1)) a) pp-code #t pp-brackets #t))
(test "(1 2 3 ...)\n" (printed '(1 2 3 4 5 6) pp-length 3))

; the extended numerical vector hooks are here too
(define (filled type n)
  (let ((v (make-numvector type n)))
    (when (< type 10)
      (let loop ((i 0)) (when (< i n) (numvector-set! v i 1) (loop (+ i 1)))))
    v))
;[cco] the wide integer and the complex types exist only under OPT_TOWER
(define tower? (and (memq 'full-numeric-tower (features)) #t))
(test "#u16(1 1 1 1\n     1 1)\n" (printed (filled 2 6) pp-width 12))
(when tower?
  (test "#u64(1 1 1 1\n     1 1)\n" (printed (filled 6 6) pp-width 12))
  (test "#c64(0.0+0.0i\n     0.0+0.0i\n     0.0+0.0i)\n" (printed (filled 14 3) pp-width 20))
  (test "#c128(0.0+0.0i\n      0.0+0.0i\n      0.0+0.0i)\n" (printed (filled 15 3) pp-width 20)))

;; --------------------------------------------- pprint-file preserves comments

(define in-name "272-fancy-in.tmp")
(define out-name "272-fancy-out.tmp")
(define html-name "272-fancy-out.html")

(for-each (lambda (f) (when (file-exists? f) (delete-file f)))
          (list in-name out-name html-name))

(call-with-output-file in-name
  (lambda (p)
    (display ";; -*- pp-width: 30 -*-" p) (newline p)
    (display "; a leading comment" p) (newline p)
    (display "(define (f x)" p) (newline p)
    (display "  (if (> x 0) (* x 2) (- x)))" p) (newline p)))

(pprint-file in-name out-name)
(define out-text (contents out-name))

; unlike the intermediate library, this one keeps the comments
(test #t (contains? out-text "; a leading comment"))
(test #t (contains? out-text ";; -*- pp-width: 30 -*-"))
(test #t (contains? out-text "(define (f x)"))

; and the code still reads back
(test #t (let ((p (open-input-string out-text)))
           (let loop ((last #f))
             (let ((x (read p)))
               (if (eof-object? x)
                   (equal? last '(define (f x) (if (> x 0) (* x 2) (- x))))
                   (loop x))))))

;; ----------------------------------------------------------- html output

(pprint-file/html in-name html-name)
(define html-text (contents html-name))

(test #t (contains? html-text "<!DOCTYPE html>"))
(test #t (contains? html-text "<pre"))
(test #t (contains? html-text "define"))

; same for atoms
(define commented-atoms
  (string-append
    "(define (f a ; first\n"
    "          b) ; second\n"
    "  (if ; check\n"
    "      a\n"
    "      ; no\n"
    "      b))\n"
    "(let ((x 1) ; one\n"
    "      (y ; two\n"
    "       2))\n"
    "  '(x ; three\n"
    "    () ; nil\n"
    "    y))\n"))

; comments inside of forms are kept as well, and closing parens stay together
(define commented-text
  (string-append
    "(define (f x) ; tail of head\n"
    "  ; before if\n"
    "  (if (null? x) ; tested\n"
    "      (begin\n"
    "        (foo x) ; one\n"
    "        (bar x)) ; last one\n"
    "      ; else part\n"
    "      (baz x)))\n"
    "(define y '(1 2)) ; about y\n"
    "(foo 'x ; after x\n"
    "     (bar) '(y z)\n"
    "     ; on its own line\n"
    "     (baz) 'x\n"
    "     ; on its own line, too\n"
    "     (baz))\n"))

(call-with-output-file in-name (lambda (p) (display commented-text p)))
(pprint-file in-name out-name)
(test commented-text (contents out-name))

(delete-file out-name)
(call-with-output-file in-name (lambda (p) (display commented-atoms p)))
(pprint-file in-name out-name)
(test commented-atoms (contents out-name))

; original notation of numbers is kept, even if the host does not support them
(define (reprinted s . kv)
  (when (file-exists? in-name) (delete-file in-name))
  (when (file-exists? out-name) (delete-file out-name))
  (call-with-output-file in-name (lambda (p) (display s p)))
  (apply pprint-file in-name out-name kv)
  (contents out-name))
(define numbers
  (string-append
    "(f #xFF #b-101 #o17 #d10 #e1.5 #i1/2 #x#e10 007 +5 1. .5 -.5)\n"
    "(f 1/2 2/4 +i -i 1-2.50i 1@2 +inf.0 -NaN.0 +inf.0-nan.0i)\n"
    "(f 123456789012345678901234567890 1e999 #x1.8p3 1E3 1.50)\n"
    "'(#x10 #(#x20) . #x30)\n"
    "(define v #u8(#x00 #xff 10))\n"
    "(define w #f32(1.50 -0.0))\n"
    "(f - + ... -x +x .x #f #t #\\1)\n"))
(test numbers (reprinted numbers))
(test numbers (reprinted numbers pp-radix #t))
(test numbers (parameterize ((pp-radix #t)) (reprinted numbers)))
(define some-numbers "(f #xFF #b101 1.50 #u8(#x10))\n")
(test "(f 255 5 1.5 #u8(16))\n" (reprinted some-numbers pp-radix 10))
(test "(f #xff #x5 1.5 #u8(#x10))\n" (reprinted some-numbers pp-radix 16))
; comments and notation are independent
(test "(f 255 5 1.5 #u8(16))\n" (reprinted some-numbers pp-decorate #f))
(test some-numbers
  (reprinted some-numbers pp-decorate #f pp-radix #t))
; they can have comments as other atoms do
(define commented-numbers "(f #x10 ; one\n   ; two\n   1.50)\n")
(test commented-numbers (reprinted commented-numbers))

; datum comments are kept as elements of lists, with their own comments
(define datum-comments
  (string-append
    "#;(define (old-way x) ; not used\n"
    "    (if (null? x)\n"
    "        (begin (display \"a long string\") (newline))\n"
    "        (old-way (cdr x))))\n"
    "\n"
    "(define (f x)\n"
    "  #;(display x)\n"
    "  (g x #;#xFF 2) ; two\n"
    "  ; about it\n"
    "  #;(h x) ; note\n"
    "  #;foo)\n"
    "(a #;b . c)\n"
    "`#(1 #;2 #u8(3 #;4) ,(c #;(d e)))\n"
    "#;42 ; last\n"))
(test datum-comments (reprinted datum-comments pp-width 60))
(test "(a #;b #u8(1 #;2))" (reprinted "(a #;b #u8(#x1 #;2))" pp-radix 10))
(test "(a #u8(1))" (reprinted "(a #;b #u8(1 #;2))" pp-decorate #f))
; there is no place for these
(test "('b (a . b) (c . d))" (reprinted "('#;a b (a . #;x b) (c . d #;y))"))

; numerical vectors are not built, so the host does not have to support them
(define vectors
  "(f #u8(#xFF 1) #S16(-1) #u64(18446744073709551615))\n(f #f32(1.50) #c128(1+2i) #*0101 #*)\n")
(test vectors (reprinted vectors))
(test "(f #u8(#xff #x1) #u8() #f32(1.5) #*0101)"
  (reprinted "(f #u8(255 1) #u8() #f32(1.50) #*0101)" pp-radix 16))

; comments of atoms inside of vectors are kept as in lists
(define commented-vectors
  (string-append
    "(define v\n"
    "  #(a ; first\n"
    "    b c ; third\n"
    "    ; about d\n"
    "    d #;e f))\n"
    "(define t\n"
    "  #u8(1 2 3 4 ; row one\n"
    "      5 6 7 8 ; row two\n"
    "      ; row three\n"
    "      #xFF 10 #;11 12))\n"
    "'(#(x ; one\n"
    "    y)\n"
    "  z)\n"
    "#(top ; two\n"
    "  x)\n"))
(test commented-vectors (reprinted commented-vectors))
(test "#(a ; one\n  #x10)" (reprinted "#(a ; one\n16)" pp-radix 16))
(test "#(a b)" (reprinted "#(a ; one\nb)" pp-decorate #f))

; all of the token should be used; input file is left open after an error, and
; some systems cannot delete it until the port is collected
(define bad-name "272-fancy-bad.tmp")
(define (reprint-bad s)
  (define (delete-bad n)
    (when (file-exists? bad-name)
      (guard (ex ((> n 0) (make-vector 100000 0) (delete-bad (- n 1))))
        (delete-file bad-name))))
  (delete-bad 1000)
  (when s
    (call-with-output-file bad-name (lambda (p) (display s p)))
    (pprint-file bad-name out-name)))
(test-error (reprint-bad "(a{b c)"))
(test-error (reprint-bad "(#\\a{b c)"))
(reprint-bad #f)
(test "(#\\{ #\\( #\\A #\\space)" (reprinted "(#\\{ #\\( #\\A #\\space)"))

; input can be a port; pp-indent tells where the first line of the output starts,
; so only the lines after it are padded
(define (from-port s . kv)
  (let ((ip (open-input-string s)) (op (open-output-string)))
    (parameterize ((current-output-port op)) (apply pprint-file ip kv))
    (get-output-string op)))
(test "; a\n(f #x10)\nb" (from-port "; a\n(f #x10)\nb"))
(test "; a\n  (define (f)\n    ; b\n    c)\n  d"
  (from-port "; a\n(define (f)\n; b\nc)\nd" pp-indent 2))
(test "(define f 1)\n\n  d"
  (from-port "; a\n(define f 1)\nd" pp-indent 2 pp-decorate #f))

; everything outside top-level expressions is copied as is; in particular, there
; is no newline at the end if the input does not have it
(define (same? s) (equal? (from-port s) s))
(test #t (same? ""))
(test #t (same? "\n\n"))
(test #t (same? "a"))
(test #t (same? "(a)"))
(test #t (same? "(a) \n\n"))
(test #t (same? "(a) (b)(c) d 'e\n"))
(test #t (same? "(a)   ;c"))
(test #t (same? ";c\n\n  ;d"))
(test #t (same? "#| a | # #|b|# ||#\n(a) #|c|# #;(b)\n#|d|#"))
(test "(a)\n" (from-port "#!no-fold-case\n(a)\n"))
(test "" (from-port "" pp-newline #t))
(test "a\n" (from-port "a" pp-newline #t))
(test "a\n" (from-port "a\n" pp-newline #t))
(test "(a) ;c\n" (from-port "(a) ;c" pp-newline #t))
(test "(a)" (from-port "(a)" pp-newline #f))
(test "a\n\n(b)" (from-port "a ;c\n\n\n\n(b)" pp-decorate #f))
(test "a\n\n(b)\n" (from-port "a (b) ;c\n" pp-decorate #f))
(test "a\n\n(b)\n" (from-port "a (b)" pp-decorate #f pp-newline #t))
(test "a\n\n(b)" (from-port "a (b)\n" pp-decorate #f pp-newline #f))

(test "(define (f)\n    ; b\n    c)\n\n  ;d\n  #| e\n   f |# g\n  (h) ; i\n"
  (from-port "(define (f)\n; b\nc)\n\n;d\n#| e\n f |# g\n(h) ; i\n" pp-indent 2))
(test "a (define (f)\n      ; b\n      c) (define (g)\n           ; d\n           e)\n  h"
  (from-port "a (define (f)\n; b\nc) (define (g)\n; d\ne)\nh" pp-indent 2))
(test "#| a\n   b |#\n" (from-port "#| a\n b |#" pp-indent 2 pp-newline #t))

; expressions that do not start the line are aligned accordingly
(test "(a) (define (f)\n      ; b\n      c)\n" (from-port "(a) (define (f)\n; b\nc)\n"))
(test "  (define (f)\n    ; b\n    c) (define (g)\n         ; d\n         e)"
  (from-port "  (define (f)\n; b\nc) (define (g)\n; d\ne)"))

; comments of top-level atoms are kept, too
(define top-atoms "#xFF ; one\n; two\nfoo\n\"bar\" ; three\n\n'baz ; four\n")
(test top-atoms (reprinted top-atoms))
(test "255\n\nfoo" (reprinted "255 ; one\n; two\nfoo" pp-decorate #f))

; there can be no space before quotes
(test "(a ,b 'c 1 ,d #x10 'e #\\a `f #t ,@g)"
  (reprinted "(a,b'c 1,d #x10'e #\\a`f #t,@g)"))

(for-each (lambda (f) (when (file-exists? f) (delete-file f)))
          (list in-name out-name html-name))

(test-end)
