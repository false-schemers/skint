;;; Tests for SRFI 161 [cco]

(import (scheme base) (srfi 161))
(include "test.scm")

(test-begin "srfi-161")

(test-group "One box"
  (define a (ubox 1))
  (test-assert (ubox? a))
  (test-not (ubox? 1))
  (test-not (ubox? (vector 0 1)))
  (test 1 (ubox-ref a))
  (ubox-set! a 2)
  (test 2 (ubox-ref a))
  (test-assert (ubox=? a a))
  (test-not (ubox=? (ubox 1) (ubox 1)))
  ;; any value, a box or #f too
  (test-assert (ubox? (ubox-ref (ubox a))))
  (test #f (ubox-ref (ubox #f)))
  (test-error (ubox-ref 1))
  (test-error (ubox=? a 1)))

(test-group "Union"
  (let ((a (ubox 1)) (b (ubox 2)) (c (ubox 3)))
    (ubox-link! a b)
    (test '(#t 2 2) (list (ubox=? a b) (ubox-ref a) (ubox-ref b)))
    (test-not (ubox=? a c))
    (ubox-link! a c)
    (test '(3 3 3) (map ubox-ref (list a b c)))
    (ubox-set! b 4)
    (test '(4 4 4) (map ubox-ref (list a b c)))
    (ubox-link! c a)
    (test '(4 4 4) (map ubox-ref (list a b c))))
  ;; the value is that of the second box whatever the sizes of the sets are
  (let ((a (ubox 1)) (b (ubox 2)) (c (ubox 3)) (d (ubox 4)))
    (ubox-link! a b)
    (ubox-link! c a)
    (test 2 (ubox-ref c))
    (ubox-link! a d)
    (test '(4 4 4 4) (map ubox-ref (list a b c d))))
  (let ((a (ubox 1)) (b (ubox 2)))
    (ubox-union! a b)
    (test-assert (ubox=? a b))
    (test-assert (memv (ubox-ref a) '(1 2)))
    (test-assert (eqv? (ubox-ref a) (ubox-ref b))))
  (let ((a (ubox 1)) (b (ubox 2)))
    (ubox-unify! - a b)
    (test '(#t -1 -1) (list (ubox=? a b) (ubox-ref a) (ubox-ref b)))
    ;; boxes that are equal already
    (ubox-unify! + a b)
    (test '(-2 -2) (list (ubox-ref a) (ubox-ref b)))
    (ubox-unify! * a a)
    (test 4 (ubox-ref b)))
  ;; an error in the procedure leaves the boxes as they are
  (let ((a (ubox 1)) (b (ubox 'b)))
    (test-error (ubox-unify! + a b))
    (test '(#f 1 b) (list (ubox=? a b) (ubox-ref a) (ubox-ref b)))))

(test-group "A procedure that unites boxes"
  (let ((a (ubox 1)) (b (ubox 2)) (c (ubox 3)) (d (ubox 4)))
    (ubox-link! c d)
    (ubox-unify! (lambda (x y) (ubox-link! a c) (ubox-link! d b) (list x y)) a b)
    (test '((1 2) (1 2) (1 2) (1 2)) (map ubox-ref (list a b c d)))
    (ubox-set! d 5)
    (test '(5 5 5 5) (map ubox-ref (list a b c d)))))

(test-group "Many boxes"
  ;; boxes 0 .. n-1 joined with the box k apart are equal if equal modulo k
  (define n 3000)
  (define boxes (make-vector n #f))
  (define k 7)
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! boxes i (ubox i)))
  (do ((i (- n k 1) (- i 1))) ((< i 0))
    (ubox-unify! min (vector-ref boxes i) (vector-ref boxes (+ i k))))
  (test #t
    (let loop ((i 0))
      (or (= i n)
          (and (= (ubox-ref (vector-ref boxes i)) (modulo i k))
               (eq? (ubox=? (vector-ref boxes i) (vector-ref boxes (modulo (* i 5) n)))
                    (= (modulo i k) (modulo (modulo (* i 5) n) k)))
               (loop (+ i 1))))))
  (do ((i 1 (+ i 1))) ((= i k))
    (ubox-union! (vector-ref boxes i) (vector-ref boxes (- n i))))
  (ubox-set! (vector-ref boxes 8) 'last)
  (test #t (eq? 'last (ubox-ref (vector-ref boxes (- n 1))))))

(test-end)
