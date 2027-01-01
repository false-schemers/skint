;;; Hash tables for eq? and eqv? as plain vectors, over the operations that are built into
;;; SKINT. None of the pairs in a table is given out: a search may relink them. [cco]

(define-library (skint eqtab)
  (import (scheme base) (scheme case-lambda)
          (only (skint hidden)
            %eqtab-find %eqtab-link! %eqtab-unlink! %eqtab-move!))
  (export
    make-eqtab eqtab-get! eqtab-put!
    (rename %eqtab-unlink! eqtab-unlink!)
    (rename %eqtab-move! eqtab-move!)
    eqtab-optimize eqtab-optimize! eqtab-copy eqtab->list)

(begin

;; The first slot is for the system, and the second one tells if numbers are compared by
;; value, as eqv? does it. The number of buckets has to be odd: addresses have common
;; divisors.
(define make-eqtab
  (case-lambda
    (() (make-eqtab #f 17))
    ((by-value?) (make-eqtab by-value? 17))
    ((by-value? size)
     (let ((tab (make-vector (+ size (if (even? size) 3 2)) '())))
       (vector-set! tab 0 #f)
       (vector-set! tab 1 (and by-value? #t))
       tab))))

(define eqtab-get!
  (case-lambda
    ((tab key) (eqtab-get! tab key #f))
    ((tab key default)
     (let ((entry (%eqtab-find tab key)))
       (if entry (cdr entry) default)))))

(define (eqtab-put! tab key value)
  (let ((entry (%eqtab-find tab key)))
    (if entry
        (set-cdr! entry value)
        (%eqtab-link! tab (list (cons key value))))))

;; in percents; half of the buckets are in use when there are about 0.7 entries for each
(define greatest-use 50)

(define (crowded? tab)
  (let* ((size (- (vector-length tab) 2)) (limit (quotient (* size greatest-use) 100)))
    (let loop ((i (+ size 1)) (used 0))
      (cond ((> used limit) #t)
            ((< i 2) #f)
            (else (loop (- i 1) (if (pair? (vector-ref tab i)) (+ used 1) used)))))))

(define (eqtab-optimize! tab)
  (if (crowded? tab)
      (let ((new (make-eqtab (vector-ref tab 1) (+ (* 2 (- (vector-length tab) 2)) 1))))
        (%eqtab-move! tab new)
        (eqtab-optimize! new))
      tab))

(define (eqtab-optimize tab)
  (if (crowded? tab) (eqtab-optimize! (eqtab-copy tab)) tab))

(define (copy-entry entry) (cons (car entry) (cdr entry)))

;; the copy is as much up to date as the original, as its first slot tells
(define (eqtab-copy tab)
  (vector-map (lambda (slot) (if (pair? slot) (map copy-entry slot) slot)) tab))

(define (eqtab->list tab)
  (let loop ((i (- (vector-length tab) 1)) (entries '()))
    (if (< i 2)
        entries
        (loop (- i 1) (append (map copy-entry (vector-ref tab i)) entries)))))

))
