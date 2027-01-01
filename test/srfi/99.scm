;;; Tests for SRFI 99 [cco]

(import (rename (scheme base) (define-record-type define-base-record-type))
        (scheme write) (srfi 99)
        (prefix (srfi 99 records) r:) (prefix (srfi 99 records procedural) p:)
        (prefix (srfi 99 records inspection) i:)
        (rename (srfi 99 records syntactic) (define-record-type s:define-record-type)))
(include "test.scm")

(test-begin "srfi-99")

(test '(#t #t #t) (list (eq? make-rtd r:make-rtd) (eq? make-rtd p:make-rtd)
                        (eq? record? i:record?)))

;;; The examples of the SRFI

(define rtd1 (make-rtd 'rtd1 '#((immutable x1) (immutable x2))))
(define rtd2 (make-rtd 'rtd2 '#((immutable x3) (immutable x4)) rtd1))
(define rtd3 (make-rtd 'rtd3 '#((immutable x5) (immutable x6)) rtd2))
(define (values-of rtd record)
  (map (lambda (name) ((rtd-accessor rtd name) record))
       (vector->list (rtd-all-field-names rtd))))

(define protocol1
  (lambda (p) (lambda (a b c) (p (+ a b) (+ b c)))))
(define protocol2
  (lambda (n) (lambda (a b c d e f) (let ((p (n a b c))) (p (+ d e) (+ e f))))))
(define protocol3
  (lambda (n)
    (lambda (a b c d e f g h i) (let ((p (n a b c d e f))) (p (+ g h) (+ h i))))))
(define make-rtd3
  (let ((maker3 (rtd-constructor rtd3)))
    (protocol3 (protocol2 (protocol1
      (lambda (x1 x2) (lambda (x3 x4) (lambda (x5 x6) (maker3 x1 x2 x3 x4 x5 x6)))))))))
(test '(3 5 9 11 15 17) (values-of rtd3 (make-rtd3 1 2 3 4 5 6 7 8 9)))

(define :point (make-rtd 'point '#((mutable x) (mutable y))))
(define make-point (rtd-constructor :point))
(define point? (rtd-predicate :point))
(define point-x (rtd-accessor :point 'x))
(define point-y (rtd-accessor :point 'y))
(define point-x-set! (rtd-mutator :point 'x))
(define p1 (make-point 1 2))
(test '(#t 1 2) (list (point? p1) (point-x p1) (point-y p1)))
(test 5 (begin (point-x-set! p1 5) (point-x p1)))

(define :point2 (make-rtd 'point2 '#((mutable x) (mutable y)) :point))
(define make-point2 (rtd-constructor :point2))
(define point2-xx (rtd-accessor :point2 'x))
(define point2-yy (rtd-accessor :point2 'y))
(define p2 (make-point2 1 2 3 4))
(test '(#t 1 2 3 4)
  (list (point? p2) (point-x p2) (point-y p2) (point2-xx p2) (point2-yy p2)))
(test #f ((rtd-predicate :point2) p1))

(define :cpoint (make-rtd 'cpoint '#((mutable rgb)) :point))
(define make-cpoint/abs
  (let ((maker (rtd-constructor :cpoint)))
    (lambda (x y c) (maker (abs x) (abs y) (cons 'rgb c)))))
(test '(1 (rgb . red))
  (let ((p (make-cpoint/abs -1 -3 'red))) (list (point-x p) ((rtd-accessor :cpoint 'rgb) p))))

;;; Procedural layer

(define m (make-rtd 'm '#(a (mutable b) (immutable c))))
(test '(#t #t #f) (map (lambda (f) (rtd-field-mutable? m f)) '(a b c)))
(test-error (rtd-mutator m 'c))
(test-error (rtd-accessor m 'd))
(test-error (rtd-field-mutable? m 'd))
(test-error (make-rtd 'm '#(a a)))
(test-error (make-rtd 'm '#((constant a))))
(test-error (make-rtd 'm '#(a) 'n))
(test-error (make-rtd "m" '#(a)))
(test '(#t #f #f) (list (rtd? m) (rtd? p1) (rtd? 'm)))

(test '(3 1) (let ((r ((rtd-constructor m '#(c a)) 1 3)))
               (list ((rtd-accessor m 'a) r) ((rtd-accessor m 'c) r))))
(test '(10 20) ; a field of the parent, and the one that shadows another
  (let ((r ((rtd-constructor (make-rtd 'n '#(a d) m) '#(b a)) 10 20)))
    (list ((rtd-accessor m 'b) r) ((rtd-accessor (record-rtd r) 'a) r))))
(test-error ((rtd-constructor m) 1 2))
(test-error ((rtd-constructor m) 1 2 3 4))
(test-error ((rtd-constructor m '#(a)) 1 2))
(test-error ((rtd-constructor m '#(a))))
(test-error (rtd-constructor m '#(a a)))
(test-error (rtd-constructor m '#(z)))
(test #t (record? ((rtd-constructor (make-rtd 'empty '#())))))
(test-error (point-x 1))
(test-error (point-x ((rtd-constructor m) 1 2 3)))
(test-error (point-x-set! ((rtd-constructor m) 1 2 3) 1))

;;; Inspection layer

(define-base-record-type base (make-base x) base? (x base-x))
(test '(#t #t #f #f #f #f) (map record? (list p1 p2 :point (make-base 1) '#(1) car)))
(test '(#t #t) (list (eq? (record-rtd p1) :point) (eq? (record-rtd p2) :point2)))
(test-error (record-rtd (make-base 1)))
(test '(point2 #t #f) (list (rtd-name :point2) (eq? (rtd-parent :point2) :point) (rtd-parent :point)))
(test '#(x y) (rtd-field-names :point2))
(test '#(x1 x2 x3 x4 x5 x6) (rtd-all-field-names rtd3))
(test '#(x y x y) (rtd-all-field-names :point2))

;;; Syntactic layer

(define-record-type pare (kons x y) pare? (x kar) (y kdr set-kdr!) )
(test '(#t 1 3) (let ((p (kons 1 2))) (set-kdr! p 3) (list (pare? p) (kar p) (kdr p))))
(test '(pare #(x y) #f #t)
  (list (rtd-name pare) (rtd-field-names pare) (rtd-field-mutable? pare 'x)
        (rtd-field-mutable? pare 'y)))

(define-record-type person #t #t name (age)) ; names that are not given
(test '(#t "a" 5 6)
  (let* ((p (make-person "a" 5)) (age (person-age p)))
    (person-age-set! p 6)
    (list (person? p) (person-name p) age (person-age p))))
(test '(#f #t) (list (rtd-field-mutable? person 'name) (rtd-field-mutable? person 'age)))

(define-record-type (employee person) #t #t (salary) (name employee-nickname))
(define e1 (make-employee "b" 30 100 "bb"))
(test '(#t #t "b" 30 100 "bb")
  (list (person? e1) (employee? e1) (person-name e1) (person-age e1)
        (employee-salary e1) (employee-nickname e1)))
(test #f (employee? (make-person "c" 1)))

(define-record-type (boss employee) (make-boss name age) #f)
(test '("d" 50) (let ((b (make-boss "d" 50))) (list (employee-nickname b) (person-age b))))
(define-record-type (root #f) #f root? (a)) ; no constructor
(test '(#f ok) (list (root? 1) (guard (e (#t 'ok)) (make-root 1))))
(define-record-type (leaf root) new-leaf leaf?)
(test '(#t 7) (let ((l (new-leaf 7))) (list (root? l) (root-a l))))

;; as a definition in a body, and each time a new type
(define (local)
  (define-record-type t #t #t (v))
  (list (make-t 1) t?))
(test '(#t #f) (let ((l1 (local)) (l2 (local)))
                 (list ((cadr l1) (car l1)) ((cadr l1) (car l2)))))

;; made by a macro: the names are in the context of that of the type
(define-syntax define-cell
  (syntax-rules () ((_ name) (define-record-type name #t #t (content)))))
(define-cell cell)
(test 3 (cell-content (make-cell 3)))

;;; Identity

(define a1 (make-point 1 2))
(define a2 (make-point 1 2))
(test '(#t #t #t) (list (eq? a1 a1) (eqv? a1 a1) (equal? a1 a1)))
(test '(#f #f #f) (list (eq? a1 a2) (eqv? a1 a2) (equal? a1 a2)))
(test #f (equal? (list a1) (list a2)))

(test-end)
