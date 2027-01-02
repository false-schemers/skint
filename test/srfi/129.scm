;;; Tests for SRFI 129 [cco]
;;;
;;; Characters out of ASCII are made of numbers, so that any build can read this.

(import (scheme base) (scheme char) (srfi 129))
(include "test.scm")

(test-begin "srfi-129")

(test-group "ASCII"
  (test '(#f #f #f #f) (map char-title-case? '(#\a #\A #\1 #\space)))
  (test '(#\A #\A #\1 #\space) (map char-titlecase '(#\a #\A #\1 #\space)))
  (test "" (string-titlecase ""))
  (test "Hello World" (string-titlecase "hello WORLD"))
  (test "A" (string-titlecase "a"))
  (test "  Two  Spaces " (string-titlecase "  two  spaces "))
  ;; a character after one with no case is the first of a word
  (test "R6Rs 3Rd Can'T X-Ray" (string-titlecase "r6rs 3rd can't x-ray"))
  (test #t (let loop ((c 0))
             (or (= c 128)
                 (and (eqv? (char-titlecase (integer->char c)) (char-upcase (integer->char c)))
                      (not (char-title-case? (integer->char c)))
                      (loop (+ c 1))))))
  (let* ((s (string #\a #\b)) (t (string-titlecase s)))
    (test '("ab" "Ab") (list s t)))
  (test-error (char-title-case? 1))
  (test-error (char-titlecase "a"))
  (test-error (string-titlecase #\a)))

(cond-expand
 (full-unicode
  (test-group "Unicode"
    (define (chars . l) (list->string (map integer->char l)))
    (define (codes str) (map char->integer (string->list str)))
    (define-syntax test-title
      (syntax-rules ()
        ((_ (to ...) from ...) (test '(to ...) (codes (string-titlecase (chars from ...)))))))
    ;; there are 31 titlecase letters
    (test '(#x1C5 #x1C8 #x1CB #x1F2
            #x1F88 #x1F89 #x1F8A #x1F8B #x1F8C #x1F8D #x1F8E #x1F8F
            #x1F98 #x1F99 #x1F9A #x1F9B #x1F9C #x1F9D #x1F9E #x1F9F
            #x1FA8 #x1FA9 #x1FAA #x1FAB #x1FAC #x1FAD #x1FAE #x1FAF #x1FBC #x1FCC #x1FFC)
      (let loop ((c #x10FFFF) (l '()))
        (cond ((< c 0) l)
              ((<= #xD800 c #xDFFF) (loop #xD7FF l))
              ((char-title-case? (integer->char c)) (loop (- c 1) (cons c l)))
              (else (loop (- c 1) l)))))
    (test '(#x1C5 #x1C5 #x1C5 #x1C8 #x1C8 #x1C8 #x1CB #x1CB #x1CB #x1CD)
      (map (lambda (c) (char->integer (char-titlecase (integer->char c))))
           '(#x1C4 #x1C5 #x1C6 #x1C7 #x1C8 #x1C9 #x1CA #x1CB #x1CC #x1CE)))
    (test '(#x1F2 #x1F2 #x1F2 #x1F4 #x1F88 #x1F88 #x1FBC #x10D0 #x10FF #x1C90 #x410 #xDF #xFB02)
      (map (lambda (c) (char->integer (char-titlecase (integer->char c))))
           '(#x1F1 #x1F2 #x1F3 #x1F5 #x1F80 #x1F88 #x1FB3 #x10D0 #x10FF #x1C90 #x430 #xDF #xFB02)))
    ;; the example of the SRFI: a ligature is the same as its two letters
    (test "Floo Powder" (string-titlecase (string-append (chars #xFB02) "oo powDER")))
    (test "Ssa" (string-titlecase (chars #xDF #x41)))
    (test-title (#x41 #xDF) #x61 #xDF)
    (test-title (#x46 #x66 #x69 #x78) #xFB03 #x58)
    (test-title (#x3A5 #x308 #x301 #x3B1) #x3B0 #x391)
    ;; the word of two letters that are one character
    (test-title (#x1C5 #x61) #x1C4 #x41)
    (test-title (#x41 #x1C6) #x61 #x1C4)
    ;; capital I with a dot becomes two characters
    (test-title (#x130 #x78) #x130 #x58)
    (test-title (#x58 #x69 #x307) #x78 #x130)
    ;; the final sigma
    (test-title (#x39F #x3B4 #x3C5 #x3C3 #x3C2) #x3BF #x394 #x3A5 #x3A3 #x3A3)
    (test-title (#x391 #x3C2 #x20 #x3A3) #x391 #x3A3 #x20 #x3C3)
    (test-title (#x3A3) #x3A3)
    (test-title (#x391 #x3C2 #x2E) #x391 #x3A3 #x2E)
    (test-title (#x391 #x3C3 #x2E #x391) #x391 #x3A3 #x2E #x3B1)
    (test-title (#x391 #x3C3 #x301 #x392) #x391 #x3A3 #x301 #x3B2)
    (test-title (#x391 #x3C2 #x301 #x20 #x392) #x391 #x3A3 #x301 #x20 #x3B2)))
 (else))

;;; Tests of the sample implementation
;;;
;;; They are for Chicken; characters out of ASCII are made of numbers. [cco]

(cond-expand
 (full-unicode
  (define (u . l)
    (apply string-append (map (lambda (x) (if (string? x) x (string (integer->char x)))) l)))

  (test-group "titlecase"
    (test-group "titlecase/predicate"
      (test-assert (char-title-case? (integer->char #x01C5)))
      (test-assert (char-title-case? (integer->char #x1FFC)))
      (test-assert (not (char-title-case? #\Z)))
      (test-assert (not (char-title-case? #\z)))
    ) ; end titlecase/predicate

    (test-group "titlecase/char"
      (test (integer->char #x01C5) (char-titlecase (integer->char #x01C4)))
      (test (integer->char #x01C5) (char-titlecase (integer->char #x01C6)))
      (test #\Z (char-titlecase #\Z))
      (test #\Z (char-titlecase #\z))
    ) ; end titlecase/char

    (test-group "titlecase/string"
      (test (u #x01C5) (string-titlecase (u #x01C5)))
      (test (u #x01C5) (string-titlecase (u #x01C4)))
      (test "Ss" (string-titlecase (u #x00DF)))
      (test (u "Xi" #x0307) (string-titlecase (u "x" #x0130)))
      (test (u #x1F88) (string-titlecase (u #x1F80)))
      (test (u #x1F88) (string-titlecase (u #x1F88)))
      (define Floo (u #xFB02 "oo"))
      (define Floo-bar (u #xFB02 "oo bar"))
      (define Baffle (u "Ba" #xFB04 "e"))
      (define LJUBLJANA (u #x01C7 "ub" #x01C7 "ana"))
      (define Ljubljana (u #x01C8 "ub" #x01C9 "ana"))
      (define ljubljana (u #x01C9 "ub" #x01C9 "ana"))
      (test "Bar Baz" (string-titlecase "bAr baZ"))
      (test "Floo" (string-titlecase "floo"))
      (test "Floo" (string-titlecase "FLOO"))
      (test "Floo" (string-titlecase Floo))
      (test "Floo Bar" (string-titlecase "floo bar"))
      (test "Floo Bar" (string-titlecase "FLOO BAR"))
      (test "Floo Bar" (string-titlecase Floo-bar))
      (test Baffle (string-titlecase Baffle))
      (test Ljubljana (string-titlecase LJUBLJANA))
      (test Ljubljana (string-titlecase Ljubljana))
      (test Ljubljana (string-titlecase ljubljana))
    ) ; end titlecase/string

  ) ; end titlecase
 )
 (else))

(test-end)
