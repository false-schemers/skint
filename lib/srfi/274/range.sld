;;; Ranges of possibly improper lists: what the sublibraries of SRFI 274 have in
;;; common. This library is not a part of the SRFI. [cco]

(define-library (srfi 274 range)
  (import (scheme base) (scheme case-lambda))
  (export check-finite list-drop list-segment define-list-converter)

(begin

(define (check-index k)
  (unless (and (number? k) (exact-integer? k) (>= k 0))
    (error "not a valid list index" k)))

(define (list-drop l start)
  (check-index start)
  (let loop ((l l) (k start))
    (cond ((= k 0) l)
          ((pair? l) (loop (cdr l) (- k 1)))
          (else (error "list index is out of range" start)))))

;; l, if it is a list
(define (check-proper l)
  (unless (list? l) (error "not a proper list")) ; it can be circular: not shown
  l)

;; l, if it is not circular
(define (check-finite l)
  (let loop ((slow l) (fast l))
    (if (and (pair? fast) (pair? (cdr fast)))
        (let ((slow (cdr slow)) (fast (cddr fast)))
          (if (eq? slow fast)
              (error "circular list")
              (loop slow fast)))
        l)))

;; call (proc! i x) for all elements between start and end, after (init n); the
;; cdr of the last pair is not looked at
(define (for-each-in-range init proc! l start end)
  (check-index end)
  (let ((l (list-drop l start)) (n (- end start)))
    (when (< n 0) (error "list range ends before its start" start end))
    ;; check the length first: nothing is allocated for a wrong one
    (let check ((l l) (k n))
      (when (> k 0)
        (unless (pair? l) (error "list index is out of range" end))
        (if (> k 1) (check (cdr l) (- k 1)))))
    (let ((obj (init n)))
      (let loop ((l l) (i 0))
        (when (< i n)
          (proc! obj i (car l))
          (if (< (+ i 1) n) (loop (cdr l) (+ i 1)))))
      obj)))

;; new list of the elements between start and end
(define (list-segment l start end)
  (let ((head (list #f)))
    (let ((last head))
      (for-each-in-range (lambda (n) #f)
        (lambda (obj i x)
          (let ((pair (list x))) (set-cdr! last pair) (set! last pair)))
        l start end))
    (cdr head)))

;; (define-list-converter name convert) makes a procedure with optional start and
;; end arguments of convert, which takes a proper list. With make and set!, which
;; take a length and an object, an index and a value, the range is not copied to
;; a list first.
(define-syntax define-list-converter
  (syntax-rules ()
    ((_ name convert)
     (define name
       (case-lambda
         ((l) (convert (check-proper l)))
         ((l start) (convert (check-proper (list-drop l start))))
         ((l start end) (convert (list-segment l start end))))))
    ((_ name convert make put!)
     (define name
       (case-lambda
         ((l) (convert (check-proper l)))
         ((l start) (convert (check-proper (list-drop l start))))
         ((l start end)
          (for-each-in-range (lambda (n) (make n))
                             (lambda (obj i x) (put! obj i x))
                             l start end)))))))

))
