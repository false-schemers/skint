;;; Tests for SRFI 260 [cco]

(import (scheme base) (scheme read) (scheme write) (srfi 260))
(include "test.scm")

(test-begin "srfi-260")

(define (read-back obj)
  (let ((port (open-output-string)))
    (write obj port)
    (read (open-input-string (get-output-string port)))))

(test-assert (symbol? (generate-symbol)))
(test-assert (symbol? (generate-symbol "a")))
(test #t (let ((s (generate-symbol))) (symbol=? s s)))
(test #f (let* ((s1 (generate-symbol)) (s2 (generate-symbol))) (symbol=? s1 s2)))
(test #f (let* ((s1 (generate-symbol "g1")) (s2 (generate-symbol "g1"))) (symbol=? s1 s2)))
(test #f (symbol=? (generate-symbol "g1") 'g1))
(test #f (string=? (symbol->string (generate-symbol "g1")) "g1"))
(test #t (let ((s (generate-symbol))) (symbol=? (string->symbol (symbol->string s)) s)))

;; they are written and read as any other symbol, whatever the name is
(test #t (let ((s (generate-symbol))) (symbol=? s (read-back s))))
(test '(#t #t #t #t #t)
  (map (lambda (name) (let ((s (generate-symbol name))) (symbol=? s (read-back s))))
       '("" "1" "a b" "|" "#Aa")))

(test-error (generate-symbol 'g1))
(test-error (generate-symbol "a" "b"))

(define (name-list n) (let loop ((n n) (l '())) (if (= n 0) l (loop (- n 1) (cons (symbol->string (generate-symbol)) l)))))

(test #t
  (let loop ((l (name-list 500)))
    (or (null? l) (and (not (member (car l) (cdr l))) (loop (cdr l))))))

;; every character of a name takes most of its 32 values
(test #t
  (let ((names (name-list 500)) (len (string-length (symbol->string (generate-symbol)))))
    (let loop ((i 2)) ; after g-
      (or (= i len)
          (let count ((l names) (seen '()))
            (cond ((null? l) (and (> (length seen) 25) (loop (+ i 1))))
                  ((memv (string-ref (car l) i) seen) (count (cdr l) seen))
                  (else (count (cdr l) (cons (string-ref (car l) i) seen)))))))))

;;; Tests of the sample implementation
;;;
;;; SPDX-FileCopyrightText: 2025 Marc Nieper-Wißkirchen
;;; SPDX-License-Identifier: MIT

(define-syntax assert
  (syntax-rules (equal? eqv?)
    ((_ (equal? expected e)) (test expected e))
    ((_ (eqv? expected e)) (test-eqv expected e))
    ((_ e) (test-assert e))))

(assert (eqv? #t
          (let ([s (generate-symbol)])
                (symbol=? s s))))

(assert (eqv? #f
          (let ([s1 (generate-symbol)] [s2 (generate-symbol)])
            (symbol=? s1 s2))))

(assert (eqv? #f
          (let ([s1 (generate-symbol "g1")] [s2 (generate-symbol "g1")])
            (symbol=? s1 s2))))

(assert (eqv? #f
          (let ([s1 (generate-symbol "g1")] [s2 'g1])
            (symbol=? s1 s2))))

(assert (eqv? #f
          (let ([s (generate-symbol "g1")])
            (string=? (symbol->string s) "g1"))))

(assert (eqv? #t
          (let ([s (generate-symbol)])
            (symbol=? (string->symbol (symbol->string s)) s))))

(test-end)
