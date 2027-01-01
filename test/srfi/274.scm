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

(test-end)
