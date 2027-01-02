;;; SRFI 101: Purely Functional Random-Access Pairs and Lists, the procedures
;;;
;;; Adapted for SKINT from the sample implementation by David Van Horn. Here every procedure
;;; checks its arguments, list-tail skips whole trees, for-each goes through several lists in
;;; order, and there are equal? and length<=?, which are in the text only. [cco]
;;;
;;; Copyright (c) 2009 David Van Horn
;;;
;;; Permission is hereby granted, free of charge, to any person obtaining a copy of this
;;; software and associated documentation files (the "Software"), to deal in the
;;; Software without restriction, including without limitation the rights to use, copy,
;;; modify, merge, publish, distribute, sublicense, and/or sell copies of the Software,
;;; and to permit persons to whom the Software is furnished to do so, subject to the
;;; following conditions:
;;;
;;; The above copyright notice and this permission notice shall be included in all
;;; copies or substantial portions of the Software.
;;;
;;; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,
;;; INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A
;;; PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
;;; HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF
;;; CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE
;;; OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

(define-library (srfi 101 random-access-lists procedures)
  (import (rename (only (scheme base) pair? cons car cdr null? reverse map for-each memq equal?)
            (pair? base:pair?) (cons base:cons) (car base:car) (cdr base:cdr)
            (null? base:null?) (reverse base:reverse) (map base:map)
            (for-each base:for-each) (memq base:memq) (equal? base:equal?))
          (only (scheme base)
            define define-record-type define-syntax syntax-rules _ ... lambda quote
            if cond else and or let let* unless begin set! not eq? eqv? null?
            + - = < > <= >= quotient exact-integer? string-append error apply values
            vector? vector-length vector-ref)
          (scheme case-lambda)
          (only (skint eqtab) make-eqtab eqtab-get! eqtab-put!))
  (export
    equal? pair? cons car cdr
    caar cadr cdar cddr
    caaar caadr cadar caddr cdaar cdadr cddar cdddr
    caaaar caaadr caadar caaddr cadaar cadadr caddar cadddr
    cdaaar cdaadr cdadar cdaddr cddaar cddadr cdddar cddddr
    null? list? list make-list length length<=? append reverse
    list-tail list-ref list-set list-ref/update map for-each
    random-access-list->linear-access-list linear-access-list->random-access-list)

(begin

;; A chain of pairs is kept as a list of complete binary trees. Each kons has the number
;; of elements in its tree, the tree, and the rest of the chain: another kons, or whatever
;; is at the end. Trees have the first element at the top, and a tree of one element is
;; the element itself. The sizes never decrease along the chain, and only the first two
;; of them can be equal, so there are O(log n) trees, and chains of the same length have
;; trees of the same sizes.

(define-record-type <random-access-pair>
  (make-kons size tree rest)
  pair?
  (size kons-size)
  (tree kons-tree)
  (rest kons-rest))

(define-record-type <node>
  (make-node val left right)
  node?
  (val node-val)
  (left node-left)
  (right node-right))

;; number of elements in each of the two subtrees of a tree of the given size
(define (half size) (quotient size 2))

(define (tree-val t) (if (node? t) (node-val t) t))

(define (check-pair who x)
  (unless (pair? x) (error (string-append who ": not a random-access pair") x)))

(define (check-index who k)
  (unless (and (exact-integer? k) (<= 0 k))
    (error (string-append who ": not an index") k)))

;;; Pairs

(define (cons x ls)
  (if (pair? ls)
      (let ((size (kons-size ls)) (rest (kons-rest ls)))
        (if (and (pair? rest) (= (kons-size rest) size))
            (make-kons (+ 1 size size)
                       (make-node x (kons-tree ls) (kons-tree rest))
                       (kons-rest rest))
            (make-kons 1 x ls)))
      (make-kons 1 x ls)))

(define (car p)
  (check-pair "car" p)
  (tree-val (kons-tree p)))

(define (cdr p)
  (check-pair "cdr" p)
  (let ((t (kons-tree p)))
    (if (node? t)
        (let ((size (half (kons-size p))))
          (make-kons size (node-left t) (make-kons size (node-right t) (kons-rest p))))
        (kons-rest p))))

(define-syntax define-compositions
  (syntax-rules ()
    ((_ (name outer inner) ...)
     (begin (define (name x) (outer (inner x))) ...))))

(define-compositions
  (caar car car) (cadr car cdr) (cdar cdr car) (cddr cdr cdr)
  (caaar car caar) (caadr car cadr) (cadar car cdar) (caddr car cddr)
  (cdaar cdr caar) (cdadr cdr cadr) (cddar cdr cdar) (cdddr cdr cddr)
  (caaaar car caaar) (caaadr car caadr) (caadar car cadar) (caaddr car caddr)
  (cadaar car cdaar) (cadadr car cdadr) (caddar car cddar) (cadddr car cdddr)
  (cdaaar cdr caaar) (cdaadr cdr caadr) (cdadar cdr cadar) (cdaddr cdr caddr)
  (cddaar cdr cdaar) (cddadr cdr cdadr) (cdddar cdr cddar) (cddddr cdr cdddr))

;;; Lists

(define (list? x)
  (if (pair? x) (list? (kons-rest x)) (null? x)))

(define (list . xs)
  (linear-access-list->random-access-list xs))

;; the largest number of the form 2^i-1 that is not above n
(define (largest-size n)
  (let loop ((size 1))
    (let ((next (+ 1 size size)))
      (if (> next n) size (loop next)))))

;; all subtrees of the same size are the same tree
(define make-list
  (case-lambda
    ((k) (make-list k #f))
    ((k obj)
     (check-index "make-list" k)
     (let loop ((k k) (ls '()))
       (if (= k 0)
           ls
           (let ((size (largest-size k)))
             (let grow ((i 1) (t obj))
               (if (< i size)
                   (grow (+ 1 i i) (make-node obj t t))
                   (loop (- k size) (make-kons size t ls))))))))))

(define (length ls)
  (let loop ((x ls) (n 0))
    (cond ((pair? x) (loop (kons-rest x) (+ n (kons-size x))))
          ((null? x) n)
          (else (error "length: not a random-access list" ls)))))

;; Despite the name, the number of pairs has to be k or more, as the SRFI has it.
(define (length<=? x k)
  (check-index "length<=?" k)
  (let loop ((x x) (k k))
    (or (<= k 0)
        (and (pair? x) (loop (kons-rest x) (- k (kons-size x)))))))

;; calls proc with the elements of a list, in order, and its state; returns the last one
(define (fold-tree proc state t)
  (if (node? t)
      (fold-tree proc
                 (fold-tree proc (proc (node-val t) state) (node-left t))
                 (node-right t))
      (proc t state)))

(define (fold proc state ls)
  (if (pair? ls)
      (fold proc (fold-tree proc state (kons-tree ls)) (kons-rest ls))
      state))

(define (check-list who ls)
  (unless (list? ls) (error (string-append who ": not a random-access list") ls)))

(define (reverse ls)
  (check-list "reverse" ls)
  (fold cons '() ls))

;; time is linear in the number of elements in all lists but the last one
(define (append . lss)
  (if (base:null? lss)
      '()
      (let ((lss (base:reverse lss)))
        (let loop ((lss (base:cdr lss)) (result (base:car lss)))
          (cond ((base:null? lss) result)
                (else
                 (check-list "append" (base:car lss))
                 (loop (base:cdr lss)
                       (if (null? result)
                           (base:car lss)
                           (fold cons result (fold cons '() (base:car lss)))))))))))

;;; Access by index

(define (out-of-range who x k)
  (error (string-append who ": index out of range") x k))

(define (list-tail x k)
  (check-index "list-tail" k)
  (let loop ((ls x) (i k))
    (cond ((= i 0) ls)
          ((not (pair? ls)) (out-of-range "list-tail" x k))
          ((>= i (kons-size ls)) (loop (kons-rest ls) (- i (kons-size ls))))
          (else
           (let down ((size (kons-size ls)) (t (kons-tree ls)) (rest (kons-rest ls)) (i i))
             (if (= i 0)
                 (make-kons size t rest)
                 (let ((size (half size)))
                   (if (<= i size)
                       (down size (node-left t) (make-kons size (node-right t) rest) (- i 1))
                       (down size (node-right t) rest (- i 1 size))))))))))

(define (list-ref x k)
  (check-index "list-ref" k)
  (let loop ((ls x) (i k))
    (cond ((not (pair? ls)) (out-of-range "list-ref" x k))
          ((>= i (kons-size ls)) (loop (kons-rest ls) (- i (kons-size ls))))
          (else
           (let down ((size (kons-size ls)) (t (kons-tree ls)) (i i))
             (if (= i 0)
                 (tree-val t)
                 (let ((size (half size)))
                   (if (<= i size)
                       (down size (node-left t) (- i 1))
                       (down size (node-right t) (- i 1 size))))))))))

;; copy of x where obj is in place of element k, which is known to exist
(define (replace x k obj)
  (let loop ((ls x) (i k))
    (let ((size (kons-size ls)) (t (kons-tree ls)) (rest (kons-rest ls)))
      (if (>= i size)
          (make-kons size t (loop rest (- i size)))
          (make-kons size
            (let down ((size size) (t t) (i i))
              (cond ((not (node? t)) obj)
                    ((= i 0) (make-node obj (node-left t) (node-right t)))
                    (else
                     (let ((size (half size)))
                       (if (<= i size)
                           (make-node (node-val t)
                                      (down size (node-left t) (- i 1))
                                      (node-right t))
                           (make-node (node-val t)
                                      (node-left t)
                                      (down size (node-right t) (- i 1 size))))))))
            rest)))))

(define (check-place who x k)
  (check-index who k)
  (unless (length<=? x (+ k 1)) (out-of-range who x k)))

(define (list-set x k obj)
  (check-place "list-set" x k)
  (replace x k obj))

(define (list-ref/update x k proc)
  (check-place "list-ref/update" x k)
  (let ((obj (list-ref x k)))
    (values obj (replace x k (proc obj)))))

;;; Mapping

;; Lists of the same length have trees of the same sizes, so the trees of several lists
;; are walked together.
(define (check-lists who lss)
  (let ((n (length (base:car lss))))
    (base:for-each
      (lambda (ls)
        (unless (= (length ls) n)
          (error (string-append who ": lists of different lengths") lss)))
      (base:cdr lss))))

(define map
  (case-lambda
    ((proc ls)
     (check-list "map" ls)
     (let loop ((ls ls))
       (if (pair? ls)
           (let ((t (let down ((t (kons-tree ls)))
                      (if (node? t)
                          (let* ((val (proc (node-val t))) (left (down (node-left t))))
                            (make-node val left (down (node-right t))))
                          (proc t)))))
             (make-kons (kons-size ls) t (loop (kons-rest ls))))
           '())))
    ((proc . lss)
     (check-lists "map" lss)
     (let loop ((lss lss))
       (if (pair? (base:car lss))
           (let ((t (let down ((ts (base:map kons-tree lss)))
                      (if (node? (base:car ts))
                          (let* ((val (apply proc (base:map node-val ts)))
                                 (left (down (base:map node-left ts))))
                            (make-node val left (down (base:map node-right ts))))
                          (apply proc ts)))))
             (make-kons (kons-size (base:car lss)) t (loop (base:map kons-rest lss))))
           '())))))

(define for-each
  (case-lambda
    ((proc ls)
     (check-list "for-each" ls)
     (fold (lambda (x state) (proc x) state) #t ls))
    ((proc . lss)
     (check-lists "for-each" lss)
     (let loop ((lss lss))
       (or (null? (base:car lss))
           (begin
             (let down ((ts (base:map kons-tree lss)))
               (cond ((node? (base:car ts))
                      (apply proc (base:map node-val ts))
                      (down (base:map node-left ts))
                      (down (base:map node-right ts)))
                     (else (apply proc ts))))
             (loop (base:map kons-rest lss))))))))

;;; Conversion

(define (random-access-list->linear-access-list ls)
  (check-list "random-access-list->linear-access-list" ls)
  (base:reverse (fold base:cons '() ls)))

(define (linear-access-list->random-access-list xs)
  (let loop ((xs (base:reverse xs)) (ls '()))
    (if (base:null? xs)
        ls
        (loop (base:cdr xs) (cons (base:car xs) ls)))))

;;; Equivalence

;; Pairs of both kinds and vectors are compared by their contents, and a random-access
;; pair is not equal to a linear-access one. A cycle has to go through a vector or a
;; linear-access pair. After many steps those that are being compared are put in a table,
;; and taken for equal when met again. [cco]
(define (equal? x y)
  (define steps 10000)
  (define table #f)
  (define (seen? x y)
    (cond ((> steps 0) (set! steps (- steps 1)) #f)
          (else
           (unless table (set! table (make-eqtab)))
           (let ((others (eqtab-get! table x '())))
             (or (and (base:memq y others) #t)
                 (begin (eqtab-put! table x (base:cons y others)) #f))))))
  (define (same-trees? x y)
    (or (eq? x y)
        (if (node? x)
            (and (same? (node-val x) (node-val y))
                 (same-trees? (node-left x) (node-left y))
                 (same-trees? (node-right x) (node-right y)))
            (same? x y))))
  (define (same? x y)
    (cond ((eqv? x y) #t)
          ((pair? x)
           (and (pair? y)
                (= (kons-size x) (kons-size y))
                (same-trees? (kons-tree x) (kons-tree y))
                (same? (kons-rest x) (kons-rest y))))
          ((base:pair? x)
           (and (base:pair? y)
                (or (seen? x y)
                    (and (same? (base:car x) (base:car y))
                         (same? (base:cdr x) (base:cdr y))))))
          ((vector? x)
           (and (vector? y)
                (= (vector-length x) (vector-length y))
                (or (seen? x y)
                    (let loop ((i 0))
                      (or (= i (vector-length x))
                          (and (same? (vector-ref x i) (vector-ref y i))
                               (loop (+ i 1))))))))
          (else (base:equal? x y))))
  (same? x y))

))
