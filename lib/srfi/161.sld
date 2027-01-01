;;; SRFI 161: Unifiable Boxes
;;;
;;; Written for SKINT from the published text of the SRFI: a disjoint-set forest
;;; with path compression and union by rank. [cco]

(define-library (srfi 161)
  (import (scheme base))
  (export ubox ubox? ubox-ref ubox-set! ubox=?
          ubox-unify! ubox-union! ubox-link!)

(begin

;; In the root of a tree, rank is an integer and link is the value of all boxes
;; of the tree; in any other box, rank is #f and link is the parent.
(define-record-type <ubox>
  (make-ubox rank link)
  ubox?
  (rank ubox-rank set-ubox-rank!)
  (link ubox-link set-ubox-link!))

(define (ubox value) (make-ubox 0 value))

;; The depth of a tree does not exceed the rank of its root, and that is at most
;; the binary logarithm of the number of boxes, so the recursion is not deep.
(define (root box)
  (if (ubox-rank box)
      box
      (let ((r (root (ubox-link box))))
        (set-ubox-link! box r)
        r)))

(define (ubox-ref box) (ubox-link (root box)))

(define (ubox-set! box value) (set-ubox-link! (root box) value))

(define (ubox=? box1 box2) (eq? (root box1) (root box2)))

;; make two boxes equal, with the given value
(define (join! box1 box2 value)
  (let* ((root1 (root box1)) (root2 (root box2))
         (rank1 (ubox-rank root1)) (rank2 (ubox-rank root2)))
    (define (attach! child parent)
      (set-ubox-rank! child #f)
      (set-ubox-link! child parent)
      (set-ubox-link! parent value))
    (cond ((eq? root1 root2) (set-ubox-link! root1 value))
          ((< rank1 rank2) (attach! root1 root2))
          (else
           (if (= rank1 rank2) (set-ubox-rank! root1 (+ rank1 1)))
           (attach! root2 root1)))))

;; proc may itself unite boxes, so the roots are looked for after the call
(define (ubox-unify! proc box1 box2)
  (let ((value (proc (ubox-ref box1) (ubox-ref box2))))
    (join! box1 box2 value)))

(define (ubox-union! box1 box2) (join! box1 box2 (ubox-ref box2)))

(define (ubox-link! box1 box2) (join! box1 box2 (ubox-ref box2)))

))
