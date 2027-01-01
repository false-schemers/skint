(import (srfi 43))
(include "test.scm")

(test-begin "srfi-43")

; the procedures get the index first
(test #((0 a d) (1 b e)) (vector-map (lambda (i x y) (list i x y)) #(a b c) #(d e)))
(test #(1 4 9) (vector-map (lambda (i x) (* x x)) #(1 2 3)))
(test '((1 b e) (0 a d))
  (let ((l '()))
    (vector-for-each (lambda (i x y) (set! l (cons (list i x y) l))) #(a b c) #(d e))
    l))
(test '((0 a) (1 b))
  (let ((l '()))
    (vector-for-each (lambda (i x) (set! l (cons (list i x) l))) #(a b))
    (reverse l)))
(test #(0 2 6) (let ((v (vector 1 2 3))) (vector-map! (lambda (i x) (* i x)) v) v))
(test '((1 b e) (0 a d)) (vector-fold (lambda (i s x y) (cons (list i x y) s)) '() #(a b c) #(d e)))
(test '((0 a d) (1 b e)) (vector-fold-right (lambda (i s x y) (cons (list i x y) s)) '() #(a b c) #(d e)))
(test 3 (vector-count (lambda (i elt) (even? elt)) #(3 1 4 1 5 9 2 5 6)))
(test 2 (vector-count (lambda (i x y) (< x y)) #(1 3 6 9) #(2 4 6 8 10 12)))

(test-end)

