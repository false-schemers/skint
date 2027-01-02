;;; Tests for SRFI 274 [cco]

(import (except (scheme base) list-copy list->string list->vector)
        (srfi 274 base)
        (only (srfi 41) stream->list)
        (srfi 274 41)
        (only (srfi 134) ideque->list) (srfi 274 134)
        (only (srfi 158) generator->list) (srfi 274 158)
        (scheme complex) (srfi 160 base)
        (prefix (srfi 274 160 base) x:)
        (prefix (srfi 274 160 u8) u8:) (prefix (srfi 274 160 f64) f64:))

(cond-expand
  (full-numeric-tower
   (import (prefix (srfi 274 160 u32) u32:) (prefix (srfi 274 160 s32) s32:)
           (prefix (srfi 274 160 u64) u64:) (prefix (srfi 274 160 s64) s64:)
           (prefix (srfi 274 160 c64) c64:) (prefix (srfi 274 160 c128) c128:)))
  (else))

(include "test.scm")

(test-begin "srfi-274")

(define (circular . l)
  (let loop ((p l)) (if (null? (cdr p)) (begin (set-cdr! p l) l) (loop (cdr p)))))

(test-group "list-copy"
  (test '(1 2 3 4 5 . 6) (list-copy '(1 2 3 4 5 . 6)))
  (test '(3 4 5 . 6) (list-copy '(1 2 3 4 5 . 6) 2))
  (test '(3 4 5) (list-copy '(1 2 3 4 5 . 6) 2 5))
  (test '(3 4 5) (list-copy '(1 2 3 4 5) 2 5))
  (test '(2 1 2 1 2 1 2) (list-copy (circular 1 2) 1 8))
  (test '() (list-copy '()))
  (test 'a (list-copy 'a))
  (test 'a (list-copy 'a 0))
  (test '() (list-copy 'a 0 0))
  (test 6 (list-copy '(1 . 6) 1))
  (test '() (list-copy '(1 2) 2 2))
  (let* ((l (list 1 2 3)) (c (list-copy l)) (d (list-copy l 0 3)))
    (test '((1 2 3) (1 2 3) #f #f) (list c d (eq? l c) (eq? l d))))
  ;; elements are not copied
  (let ((x (list 1))) (test-assert (eq? x (car (list-copy (list x) 0 1)))))
  ;; it can be circular in an element
  (let ((c (circular 1))) (test-assert (eq? c (cadr (list-copy (list 1 c))))))
  (test-error (list-copy (circular 1)))
  (test-error (list-copy (circular 1 2 3) 2))
  (test-error (list-copy '(1 2) 3))
  (test-error (list-copy '(1 2) 0 3))
  (test-error (list-copy '(1 2 . 3) 0 3))
  (test-error (list-copy '(1 2) 2 1))
  (test-error (list-copy '(1 2) -1))
  (test-error (list-copy '(1 2) 0 -1))
  (test-error (list-copy '(1 2) 1.0))
  (test-error (list-copy '(1 2) 'a 2)))

(test-group "list->string"
  (test "abc" (list->string '(#\a #\b #\c)))
  (test "bc" (list->string '(#\a #\b #\c) 1))
  (test "b" (list->string '(#\a #\b #\c) 1 2))
  (test "bc" (list->string '(#\a #\b #\c . #\d) 1 3))
  (test "ababa" (list->string (circular #\a #\b) 0 5))
  (test "" (list->string '()))
  ;; only the elements in the range have to be characters
  (test "b" (list->string '(1 #\b 2) 1 2))
  (test-error (list->string '(1 #\b 2) 1))
  (test-error (list->string '(1 #\b 2) 0 2))
  (test-error (list->string '(#\a . #\b)))
  (test-error (list->string (circular #\a))))

(test-group "list->vector"
  (test '#(dah) (list->vector '(dah dah didah) 1 2))
  (test '#(do be doo) (list->vector '(do be do be doo . dah) 2 5))
  (test '#(3 4 5) (list->vector '(1 2 3 4 5) 2 5))
  (test '#(3 4 5) (list->vector '(1 2 3 4 5) 2))
  (test '#() (list->vector '(1 2) 1 1))
  (test '#(1 2) (list->vector '(1 2)))
  (test-error (list->vector '(1 2 3 4 5 . 6)))
  (test-error (list->vector '(1 2 3 4 5 . 6) 2))
  (test-error (list->vector (circular 1 2)))
  (test-error (list->vector '(1 2) 1 3)))

(define-syntax test-converter
  (syntax-rules ()
    ((_ convert back x ...)
     (let* ((l (list x ...)) (n (length l)) (dotted (append l 'end)))
       (test l (back (convert l)))
       (test (cdr l) (back (convert l 1)))
       (test (list (cadr l)) (back (convert l 1 2)))
       (test l (back (convert dotted 0 n)))
       (test (append l l) (back (convert (circular x ...) n (* 3 n))))
       (test '() (back (convert l n)))
       (test '() (back (convert l 1 1)))
       (test-error (convert dotted))
       (test-error (convert (circular x ...) 1))
       (test-error (convert l 0 (+ n 1)))
       (test-error (convert l (+ n 1)))
       (test-error (convert l 2 1))))))

(test-group "list->stream" (test-converter list->stream stream->list 1 'a 3))
(test-group "list->ideque" (test-converter list->ideque ideque->list 1 'a 3))
(test-group "list->generator" (test-converter list->generator generator->list 1 'a 3))

(test-group "Numeric vectors"
  (test-converter x:list->u8vector u8vector->list 1 2 255)
  (test-converter x:list->s8vector s8vector->list 1 2 -128)
  (test-converter x:list->u16vector u16vector->list 1 2 65535)
  (test-converter x:list->s16vector s16vector->list 1 2 -32768)
  (test-converter x:list->f32vector f32vector->list 1.0 -2.5 0.0)
  (test-converter x:list->f64vector f64vector->list 1.0 -2.5 1e300)
  (test-assert (eq? x:list->u8vector u8:list->u8vector))
  (test-assert (eq? x:list->f64vector f64:list->f64vector))
  (test-error (x:list->u8vector '(1 2 300) 0 3))
  (cond-expand
    (full-numeric-tower
     (test-converter x:list->u32vector u32vector->list 1 2 (- (expt 2 32) 1))
     (test-converter x:list->s32vector s32vector->list 1 2 (- (expt 2 31)))
     (test-converter x:list->u64vector u64vector->list 1 2 (- (expt 2 64) 1))
     (test-converter x:list->s64vector s64vector->list 1 2 (- (expt 2 63)))
     ;; the elements are always complex numbers
     (let ((a (make-rectangular 1.0 -2.5)) (b (make-rectangular 2.0 0.0)) (c (make-rectangular 0.0 3.0)))
       (test-converter x:list->c64vector c64vector->list a b c)
       (test-converter x:list->c128vector c128vector->list a b c))
     (test-assert (eq? x:list->u32vector u32:list->u32vector))
     (test-assert (eq? x:list->c128vector c128:list->c128vector)))
    (else)))

;;; Tests of the sample implementation
;;;
;;; SPDX-FileCopyrightText: 2026 Peter McGoron
;;; SPDX-License-Identifier: MIT
;;;
;;; Circular lists are made by a procedure, as literals cannot be circular here; complex
;;; numbers are made of real ones, and types that need the full numerical tower are apart,
;;; so that any build can read this. [cco]

(import (srfi 274 160 base))

(test-group "scheme base"
  (test-group "list-copy"
    (test-equal "on proper list"
                '(1 2 3 4 5)
                (list-copy '(1 2 3 4 5)))
    (test-equal "on improper list"
                '(1 2 3 4 5 . 6)
                (list-copy '(1 2 3 4 5 . 6)))
    (test-equal "on object"
                10
                (list-copy 10))
    (test-equal "start on proper list"
                '(3 4 5)
                (list-copy '(1 2 3 4 5) 2))
    (test-equal "start and end on proper list, 1"
                '(3 4)
                (list-copy '(1 2 3 4 5) 2 4))
    (test-equal "start and end on proper list, 2"
                '(3 4 5)
                (list-copy '(1 2 3 4 5) 2 5))
    (test-equal "start on improper list"
                '(3 4 5 . 6)
                (list-copy '(1 2 3 4 5 . 6) 2))
    (test-equal "start and end on improper list"
                '(3 4 5)
                (list-copy '(1 2 3 4 5 . 6) 2 5))
    (test-equal "start is length"
                6
                (list-copy '(1 2 3 4 5 . 6) 5))
    (test-equal "start and end are length"
                '()
                (list-copy '(1 2 3 4 5 . 6) 5 5))
    (test-equal "start and end on circular list"
                '(2 1 2 1 2 1 2)
                (list-copy (circular 1 2) 1 8)))
  (test-group "list->string"
    (test-equal "on proper list"
                "asdfg"
                (list->string '(#\a #\s #\d #\f #\g)))
    (test-equal "start on proper list"
                "dfg"
                (list->string '(#\a #\s #\d #\f #\g) 2))
    (test-equal "start and end on proper list, 1"
                "df"
                (list->string '(#\a #\s #\d #\f #\g) 2 4))
    (test-equal "start and end on proper list"
                "dfg"
                (list->string '(#\a #\s #\d #\f #\g) 2 5))
    (test-equal "start and end on improper list"
                "dfg"
                (list->string '(#\a #\s #\d #\f #\g . #\h) 2 5))
    (test-equal "start is length"
                ""
                (list->string '(#\a #\b #\c #\d #\e) 5))
    (test-equal "start and end are length"
                ""
                (list->string '(#\a #\b #\c #\d #\e) 5 5))
    (test-equal "start and end on circular list"
                "2121212"
                (list->string (circular #\1 #\2) 1 8)))
  (test-group "list->vector"
    (test-equal "on proper list"
                '#(1 2 3 4 5)
                (list->vector '(1 2 3 4 5)))
    (test-equal "start on proper list"
                '#(3 4 5)
                (list->vector '(1 2 3 4 5) 2))
    (test-equal "start and end on proper list, 1"
                '#(3 4)
                (list->vector '(1 2 3 4 5) 2 4))
    (test-equal "start and end on proper list, 2"
                '#(3 4 5)
                (list->vector '(1 2 3 4 5) 2 5))
    (test-equal "start and end on improper list"
                '#(3 4 5)
                (list->vector '(1 2 3 4 5 . 6) 2 5))
    (test-equal "start is length"
                '#()
                (list->vector '(1 2 3 4 5) 5))
    (test-equal "start and end are length"
                '#()
                (list->vector '(1 2 3 4 5) 5 5))
    (test-equal "start and end on circular list"
                '#(2 1 2 1 2 1 2)
                (list->vector (circular 1 2) 1 8))))

(define (test-to-from list->* *->list)
  (test-equal "start and end on proper list, 1"
              '(3 4)
              (*->list (list->* '(1 2 3 4 5) 2 4)))
  (test-equal "start and end on proper list, 2"
              '(3 4 5)
              (*->list (list->* '(1 2 3 4 5) 2 5)))
  (test-equal "start and end on improper list"
              '(3 4 5)
              (*->list
               (list->* '(1 2 3 4 5 . 6) 2 5)))
  (test-equal "start is length"
              '()
              (*->list
               (list->* '(1 2 3 4 5) 5)))
  (test-equal "start and end are length"
              '()
              (*->list
               (list->* '(1 2 3 4 5) 5 5)))
  (test-equal "start and end on circular list"
              '(2 1 2 1 2 1 2)
              (*->list
               (list->* (circular 1 2) 1 8))))

(define (test-to-from/floats list->* *->list)
  (test-equal "start and end on proper list, 1"
              '(3.0 4.0)
              (*->list (list->* '(1.0 2.0 3.0 4.0 5.0) 2 4)))
  (test-equal "start and end on proper list, 2"
              '(3.0 4.0 5.0)
              (*->list (list->* '(1.0 2.0 3.0 4.0 5.0) 2 5)))
  (test-equal "start and end on improper list"
              '(3.0 4.0 5.0)
              (*->list
               (list->* '(1.0 2.0 3.0 4.0 5.0 . 6) 2 5)))
  (test-equal "start is length"
              '()
              (*->list (list->* '(1.0 2.0 3.0 4.0 5.0) 5)))
  (test-equal "start and end are length"
              '()
              (*->list (list->* '(1.0 2.0 3.0 4.0 5.0) 5 5)))
  (test-equal "start and end on circular list"
              '(2.0 1.0 2.0 1.0 2.0 1.0 2.0)
              (*->list
               (list->* (circular 1.0 2.0)
                        1 8))))


(define (cplx l) ; 1.0+1.0i for 1.0
  (if (pair? l) (cons (make-rectangular (car l) (car l)) (cplx (cdr l))) l))

(define (test-to-from/cplx list->* *->list)
  (test-equal "start and end on proper list, 1"
              (cplx '(3.0 4.0))
              (*->list (list->* (cplx '(1.0 2.0 3.0 4.0 5.0)) 2 4)))
  (test-equal "start and end on proper list, 2"
              (cplx '(3.0 4.0 5.0))
              (*->list (list->* (cplx '(1.0 2.0 3.0 4.0 5.0)) 2 5)))
  (test-equal "start and end on improper list"
              (cplx '(3.0 4.0 5.0))
              (*->list
               (list->* (cplx '(1.0 2.0 3.0 4.0 5.0 . 6)) 2 5)))
  (test-equal "start is length"
              '()
              (*->list (list->* (cplx '(1.0 2.0 3.0 4.0 5.0)) 5)))
  (test-equal "start and end are length"
              '()
              (*->list (list->* (cplx '(1.0 2.0 3.0 4.0 5.0)) 5 5)))
  (test-equal "start and end on circular list"
              (cplx '(2.0 1.0 2.0 1.0 2.0 1.0 2.0))
              (*->list
               (list->* (apply circular (cplx '(1.0 2.0)))
                        1 8))))

(test-group "srfi 41"
  (test-to-from list->stream stream->list))

(test-group "srfi 134"
  (test-to-from list->ideque ideque->list))

(test-group "srfi 158"
  (test-to-from list->generator generator->list))

(test-group "srfi 160"
  (test-group "s8vector"
    (test-to-from list->s8vector s8vector->list))
  (test-group "u8vector"
    (test-to-from list->u8vector u8vector->list))
  (test-group "s16vector"
    (test-to-from list->s16vector s16vector->list))
  (test-group "u16vector"
    (test-to-from list->u16vector u16vector->list))
  (test-group "f32vector"
    (test-to-from/floats list->f32vector f32vector->list))
  (test-group "f64vector"
    (test-to-from/floats list->f64vector f64vector->list)))

(cond-expand
  (full-numeric-tower
   (test-group "srfi 160, the other types"
     (test-group "s32vector"
       (test-to-from list->s32vector s32vector->list))
     (test-group "u32vector"
       (test-to-from list->u32vector u32vector->list))
     (test-group "s64vector"
       (test-to-from list->s64vector s64vector->list))
     (test-group "u64vector"
       (test-to-from list->u64vector u64vector->list))
     (test-group "c64vector"
       (test-to-from/cplx list->c64vector c64vector->list))
     (test-group "c128vector"
       (test-to-from/cplx list->c128vector c128vector->list))))
  (else))

(test-end)
