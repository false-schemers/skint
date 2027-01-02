;;; Tests for SRFI 126 [cco]

(import (scheme base) (scheme char) (scheme write) (srfi 126) (only (skint hidden) %gc-count))
(include "test.scm")

(test-begin "srfi-126")

(define (sorted l) ; of numbers
  (let sort ((l l))
    (if (null? l) '()
        (let insert ((x (car l)) (l (sort (cdr l))))
          (if (or (null? l) (<= x (car l))) (cons x l) (cons (car l) (insert x (cdr l))))))))
(define (iota n) (let loop ((i (- n 1)) (l '())) (if (< i 0) l (loop (- i 1) (cons i l)))))
(define-syntax values->list
  (syntax-rules () ((_ e) (call-with-values (lambda () e) list))))

;;; Constructors

(test '(#t #t #t #t #t #t #t)
  (map hashtable?
    (list (make-eq-hashtable) (make-eq-hashtable 10) (make-eq-hashtable #f #f)
          (make-eqv-hashtable) (make-eqv-hashtable 0)
          (make-hashtable string-hash string=?) (make-hashtable equal-hash equal? 100 #f))))
(test '(#f #f #f #f) (map hashtable? (list '() '#() car "a")))
(test-error (make-eq-hashtable -1))
(test-error (make-eq-hashtable 1.5))
(test-error (make-eq-hashtable 10 'weak-key))
(test-error (make-hashtable #f equal?))
(test (list eq? eqv? eq? eqv? equal?)
  (map hashtable-equivalence-function
    (list (make-eq-hashtable) (make-eqv-hashtable) (make-hashtable #f eq?)
          (make-hashtable #f eqv?) (make-hashtable equal-hash equal?))))
(test (list #f #f #f #f equal-hash string-hash)
  (map hashtable-hash-function
    (list (make-eq-hashtable) (make-eqv-hashtable) (make-hashtable #f eq?)
          (make-hashtable #f eqv?) (make-hashtable equal-hash equal?)
          (make-hashtable (cons string-hash string-hash) string=?))))

(test '(1 2 (3 1))
  (let ((ht (alist->eq-hashtable '((a . 1) (b . 2) (a . 3))))) ; the first one counts
    (list (hashtable-ref ht 'a) (hashtable-size ht)
          (let ((ht (alist->eq-hashtable 5 '((a . 3))))) (list (hashtable-ref ht 'a) (hashtable-size ht))))))
(test '(1 2 3)
  (list (hashtable-ref (alist->eqv-hashtable '((1.5 . 1))) 1.5)
        (hashtable-ref (alist->eqv-hashtable 5 #f '((#\a . 2))) #\a)
        (hashtable-ref (alist->hashtable equal-hash equal? 5 #f '(((1 "a") . 3))) (list 1 "a"))))
(test '(weak-key ephemeral-key-and-value) (list (weakness weak-key) (weakness ephemeral-key-and-value)))

;;; Access

(define ht (make-eq-hashtable))
(hashtable-set! ht 'a 1)
(hashtable-set! ht 'b 2)
(hashtable-set! ht 'a 3)
(test '(3 2 2 none) (list (hashtable-ref ht 'a) (hashtable-ref ht 'b) (hashtable-size ht) (hashtable-ref ht 'c 'none)))
(test-error (hashtable-ref ht 'c))
(test '((3 #t) #f) (list (values->list (hashtable-lookup ht 'a)) (cadr (values->list (hashtable-lookup ht 'c)))))
(test '(#t #f) (list (hashtable-contains? ht 'a) (hashtable-contains? ht 'c)))
(hashtable-delete! ht 'a)
(hashtable-delete! ht 'zz)
(test '(1 #f #f) (list (hashtable-size ht) (hashtable-contains? ht 'a) (hashtable-empty? ht)))
(test-error (hashtable-set! '((a . 1)) 'a 1))

(test '(20 20) (let ((v (hashtable-update! ht 'b (lambda (x) (* x 10))))) (list v (hashtable-ref ht 'b))))
(test '(6 6) (let ((v (hashtable-update! ht 'c (lambda (x) (+ x 1)) 5))) (list v (hashtable-ref ht 'c))))
(test-error (hashtable-update! ht 'd (lambda (x) x)))
(test '(20 7 7) (let* ((a (hashtable-intern! ht 'b (lambda () (error "called")))) (b (hashtable-intern! ht 'e (lambda () 7)))) (list a b (hashtable-ref ht 'e))))
(test '(1 11 10 -5)
  (let* ((a (hashtable-inc! ht 'n)) (b (hashtable-inc! ht 'n 10)) (c (hashtable-dec! ht 'n)))
    (list a b c (hashtable-dec! ht 'm 5))))

;;; What keys are the same, and that they are found when their contents change

(define (found? ht key1 key2) (hashtable-set! ht key1 #t) (hashtable-ref ht key2 #f))
(test '(#t #f #t #f #t #f)
  (list (found? (make-eqv-hashtable) 1000000 (* 1000 1000))
        (found? (make-eqv-hashtable) 2 2.0)
        (found? (make-eqv-hashtable) 2.5 (/ 5. 2))
        (found? (make-eqv-hashtable) 0. -0.)
        (found? (make-eqv-hashtable) (expt 10 30) (* (expt 10 15) (expt 10 15)))
        (found? (make-eqv-hashtable) "a" (string #\a))))
(cond-expand
  (full-numeric-tower
    (test '(#t #t) (list (found? (make-eqv-hashtable) (/ 1 3) (/ 2 6))
                         (found? (make-eqv-hashtable) (string->number "1+2i") (sqrt (string->number "-3+4i"))))))
  (else))
(test '(#t #t #t #t)
  (let ((ht (make-eq-hashtable)) (p (list 1 2)) (s (string #\a)) (v (vector 1)) (b (bytevector 1)))
    (for-each (lambda (k) (hashtable-set! ht k #t)) (list p s v b))
    (set-car! p 5) (string-set! s 0 #\b) (vector-set! v 0 p) (bytevector-u8-set! b 0 7)
    (map (lambda (k) (hashtable-ref ht k #f)) (list p s v b))))
;; keys that move: after garbage collections, and when a procedure of the user searches
(define (collect!) (do ((n (%gc-count))) ((> (%gc-count) n)) (make-vector 1000 0)))
(define moving (append (map list (iota 50)) (map number->string (iota 50)) (map (lambda (i) (lambda () i)) (iota 50))))
(define (all-found? ht) (let loop ((l moving) (i 0)) (or (null? l) (and (eqv? (hashtable-ref ht (car l) #f) i) (loop (cdr l) (+ i 1))))))
(define (fill-moving! ht) (let loop ((l moving) (i 0)) (when (pair? l) (hashtable-set! ht (car l) i) (loop (cdr l) (+ i 1)))) ht)
(define mt (fill-moving! (make-eqv-hashtable)))
(test '(#t #t #t) (let* ((a (all-found? mt)) (b (begin (collect!) (all-found? mt))) (c (begin (collect!) (all-found? (hashtable-copy mt))))) (list a b c)))
(test '(150 none #t) ; set after a collection: the same keys, and not new ones
  (begin (collect!) (fill-moving! mt) (collect!)
         (list (hashtable-size mt) (hashtable-ref mt (list 0) 'none) (all-found? mt))))
(test '(150 #t) ; the table is rehashed during a walk
  (let ((n 0) (ok #t))
    (hashtable-walk mt (lambda (k v) (if (= (modulo n 40) 0) (collect!)) (set! n (+ n 1))
                                     (if (hashtable-contains? mt (list v)) (set! ok #f))
                                     (if (not (eqv? (hashtable-ref mt k #f) v)) (set! ok #f))))
    (list n ok)))
(test '(75 #f #t)
  (begin (hashtable-prune! mt (lambda (k v) (if (= (modulo v 40) 0) (collect!)) (hashtable-ref mt (list v) #f) (odd? v)))
         (collect!)
         (list (hashtable-size mt) (hashtable-contains? mt (list-ref moving 149)) (hashtable-contains? mt (list-ref moving 148)))))
(test '(74 #f) (begin (collect!) (hashtable-delete! mt (car moving)) (list (hashtable-size mt) (hashtable-contains? mt (car moving)))))
(test '(74 0) (let loop ((n 0)) (if (hashtable-empty? mt) (list n (hashtable-size mt))
                (begin (if (= (modulo n 30) 0) (collect!)) (hashtable-pop! mt) (loop (+ n 1))))))
(define-record-type point (make-point x) point? (x point-x set-point-x!))
(test '(1 2 3 none)
  (let ((ht (make-eqv-hashtable)) (p1 (make-point 1)) (p2 (make-point 1)))
    (hashtable-set! ht p1 1) (hashtable-set! ht p2 2) (hashtable-set! ht car 3)
    (set-point-x! p1 10)
    (list (hashtable-ref ht p1) (hashtable-ref ht p2) (hashtable-ref ht car) (hashtable-ref ht cdr 'none))))
(test '(1 1) (let ((ht (make-hashtable string-ci-hash string-ci=?)))
               (hashtable-set! ht "aBc" 1) (list (hashtable-ref ht "AbC") (hashtable-size ht))))
(cond-expand
  (full-unicode ; two forms of the small sigma
    (test 1 (let ((ht (make-hashtable string-ci-hash string-ci=?)))
              (hashtable-set! ht (utf8->string (bytevector #xcf #x82)) 1)
              (hashtable-ref ht (utf8->string (bytevector #xcf #x83)) #f))))
  (else))

;; a hash function with results that are greater than a fixnum
(test 2 (let ((ht (make-hashtable (lambda (x) (* (abs x) 1000000 1000)) =)))
          (hashtable-set! ht 3 1) (hashtable-set! ht 5 2) (hashtable-ref ht 5)))

;;; The whole table

(define big (make-eqv-hashtable))
(for-each (lambda (i) (hashtable-set! big i (* i i))) (iota 1000))
(test '(1000 #t) (list (hashtable-size big)
                       (let loop ((i 0)) (or (= i 1000) (and (= (hashtable-ref big i) (* i i)) (loop (+ i 1)))))))
(test '(#t #t #t)
  (list (equal? (iota 1000) (sorted (vector->list (hashtable-keys big))))
        (equal? (iota 1000) (sorted (hashtable-key-list big)))
        (equal? (map (lambda (i) (* i i)) (iota 1000)) (sorted (hashtable-value-list big)))))
(define (squares? k v) (or (null? k) (and (= (car v) (* (car k) (car k))) (squares? (cdr k) (cdr v)))))
(test '(#t #t #t)
  (list (call-with-values (lambda () (hashtable-entries big)) (lambda (k v) (squares? (vector->list k) (vector->list v))))
        (call-with-values (lambda () (hashtable-entry-lists big)) squares?)
        (= 1000 (vector-length (hashtable-values big)))))
(test '(499500 499500)
  (list (hashtable-sum big 0 (lambda (k v acc) (+ k acc)))
        (let ((n 0)) (hashtable-walk big (lambda (k v) (set! n (+ n k)))) n)))
(test '((a . 1) (b . 2))
  (let ((l (hashtable-map->lset (alist->eq-hashtable '((a . 1) (b . 2))) cons)))
    (if (eq? (caar l) 'a) l (reverse l))))
(test '((7 49 #t) #f)
  (list (values->list (hashtable-find big (lambda (k v) (= v 49))))
        (car (cddr (values->list (hashtable-find big (lambda (k v) #f)))))))

(define c (hashtable-copy big #t))
(hashtable-update-all! c (lambda (k v) (- v)))
(test '(-49 49) (list (hashtable-ref c 7) (hashtable-ref big 7)))
(hashtable-prune! c (lambda (k v) (odd? k)))
(test '(500 #f #t) (list (hashtable-size c) (hashtable-contains? c 7) (hashtable-contains? c 8)))
(test '(#t 1000 -64 49) (let ((d (hashtable-copy big #t)))
                     (let ((same (eq? d (hashtable-merge! d c)))) (list same (hashtable-size d) (hashtable-ref d 8) (hashtable-ref d 7)))))

(define (drain! ht) (let loop ((l '())) (if (hashtable-empty? ht) l (call-with-values (lambda () (hashtable-pop! ht)) (lambda (k v) (loop (cons k l)))))))
(test '(500 0) (let ((n (length (drain! c)))) (list n (hashtable-size c))))
(test-error (hashtable-pop! c))
(hashtable-set! c 1 1)
(hashtable-set! c 900 2)
(test '(1 900) (sorted (drain! c))) ; also after it was empty
(hashtable-set! c 1 1)
(hashtable-clear! c)
(test '(0 none) (list (hashtable-size c) (hashtable-ref c 1 'none)))
(hashtable-clear! c 50)
(hashtable-set! c 1 1)
(test '(1) (drain! c))

;;; Copies, and immutable tables

(define i (hashtable-copy ht))
(test '(#f #t #t #t #f)
  (list (hashtable-mutable? i) (hashtable-mutable? ht) (hashtable-mutable? (hashtable-copy i 1))
        (= (hashtable-size i) (hashtable-size ht)) (hashtable-weakness i)))
(hashtable-set! ht 'b 'new)
(test '(new 20) (list (hashtable-ref ht 'b) (hashtable-ref i 'b)))
(test '(#t #t #t #t #t #t #t #t)
  (map (lambda (proc) (guard (e (#t #t)) (proc i) #f))
    (list (lambda (i) (hashtable-set! i 'x 1)) (lambda (i) (hashtable-delete! i 'b))
          (lambda (i) (hashtable-update! i 'b -)) (lambda (i) (hashtable-intern! i 'b -))
          hashtable-clear! hashtable-pop!
          (lambda (i) (hashtable-prune! i eq?)) (lambda (i) (hashtable-merge! i i)))))
(test '(0 #t #t #t)
  (let ((e (hashtable-empty-copy i)) (f (hashtable-empty-copy (make-hashtable string-hash string=?) #t)))
    (list (hashtable-size e) (hashtable-mutable? e)
          (eq? eq? (hashtable-equivalence-function e)) (eq? string=? (hashtable-equivalence-function f)))))

;;; Hash functions

(define (hash? x) (and (exact-integer? x) (>= x 0)))
(test '(#t #t #t #t #t)
  (map hash? (list (hash-salt) (equal-hash '(1 "a" #(2.5))) (string-hash "abc") (string-ci-hash "abc") (symbol-hash 'abc))))
(test #t (= (hash-salt) (hash-salt)))
(test '(#t #t #t) (list (= (equal-hash (list 1 "a")) (equal-hash (list 1 (string #\a))))
                        (= (string-ci-hash "aBC") (string-ci-hash "Abc"))
                        (= (symbol-hash 'abc) (symbol-hash (string->symbol "abc")))))
(test #t (let ((l (list 1 2))) (set-cdr! (cdr l) l) (hash? (equal-hash l))))

;;; Tests of the sample implementation
;;;
;;; SPDX-FileCopyrightText: 2015 - 2016 Taylan Kammer <taylan.kammer@gmail.com>
;;;
;;; SPDX-License-Identifier: MIT
;;;
;;; lset= and lset-adjoin are from (srfi 1). [cco]

(import (only (srfi 1) lset= lset-adjoin))

(define-syntax test-eq
  (syntax-rules ()
    ((_ expected e) (test #t (eq? expected e)))
    ((_ name expected e) (test #t (eq? expected e)))))

(test-group "constructors & inspection"
  (test-group "eq"
    (let ((tables (list (make-eq-hashtable)
                        (make-eq-hashtable 10)
                        (make-eq-hashtable #f #f)
                        (make-hashtable #f eq?)
                        (alist->eq-hashtable '((a . b) (c . d)))
                        (alist->eq-hashtable 10 '((a . b) (c . d)))
                        (alist->eq-hashtable #f #f '((a . b) (c . d))))))
      (do ((tables tables (cdr tables))
           (i 0 (+ i 1)))
          ((null? tables))
        (let ((table (car tables))
              (label (number->string i)))
          (test-assert label (hashtable? table))
          (test-eq label #f (hashtable-hash-function table))
          (test-eq label eq? (hashtable-equivalence-function table))
          (test-eq label #f (hashtable-weakness table))
          (test-assert label (hashtable-mutable? table))))))
  (test-group "eqv"
    (let ((tables (list (make-eqv-hashtable)
                        (make-eqv-hashtable 10)
                        (make-eqv-hashtable #f #f)
                        (make-hashtable #f eqv?)
                        (alist->eqv-hashtable '((a . b) (c . d)))
                        (alist->eqv-hashtable 10 '((a . b) (c . d)))
                        (alist->eqv-hashtable #f #f '((a . b) (c . d))))))
      (do ((tables tables (cdr tables))
           (i 0 (+ i 1)))
          ((null? tables))
        (let ((table (car tables))
              (label (number->string i)))
          (test-assert label (hashtable? table))
          (test-eq label #f (hashtable-hash-function table))
          (test-eq label eqv? (hashtable-equivalence-function table))
          (test-eq label #f (hashtable-weakness table))
          (test-assert label (hashtable-mutable? table))))))
  (test-group "equal"
    (let ((tables (list (make-hashtable equal-hash equal?)
                        (make-hashtable equal-hash equal? 10)
                        (make-hashtable equal-hash equal? #f #f)
                        (alist->hashtable equal-hash equal?
                                          '((a . b) (c . d)))
                        (alist->hashtable equal-hash equal? 10
                                          '((a . b) (c . d)))
                        (alist->hashtable equal-hash equal? #f #f
                                          '((a . b) (c . d))))))
      (do ((tables tables (cdr tables))
           (i 0 (+ i 1)))
          ((null? tables))
        (let ((table (car tables))
              (label (number->string i)))
          (test-assert label (hashtable? table))
          (test-eq label equal-hash (hashtable-hash-function table))
          (test-eq label equal? (hashtable-equivalence-function table))
          (test-eq label #f (hashtable-weakness table))
          (test-assert label (hashtable-mutable? table))))
      (let ((table (make-hashtable (cons equal-hash equal-hash) equal?)))
        (let ((hash (hashtable-hash-function table)))
          (test-assert (or (eq? equal-hash hash)
                           (and (eq? equal-hash (car hash))
                                (eq? equal-hash (cdr hash)))))))))
  (test-group "alist"
    (let ((tables (list (alist->eq-hashtable '((a . b) (a . c)))
                        (alist->eqv-hashtable '((a . b) (a . c)))
                        (alist->hashtable equal-hash equal?
                                          '((a . b) (a . c))))))
      (do ((tables tables (cdr tables))
           (i 0 (+ i 1)))
          ((null? tables))
        (let ((table (car tables))
              (label (number->string i)))
          (test-eq label 'b (hashtable-ref table 'a)))))))

(test-group "procedures"
  (test-group "basics"
    (let ((table (make-eq-hashtable)))
      (test-group "ref"
        (test-error (hashtable-ref table 'a))
        (test-eq 'b (hashtable-ref table 'a 'b))
        (test-assert (not (hashtable-contains? table 'a)))
        (test-eqv 0 (hashtable-size table)))
      (test-group "set"
        (hashtable-set! table 'a 'c)
        (test-eq 'c (hashtable-ref table 'a))
        (test-eq 'c (hashtable-ref table 'a 'b))
        (test-assert (hashtable-contains? table 'a))
        (test-eqv 1 (hashtable-size table)))
      (test-group "delete"
        (hashtable-delete! table 'a)
        (test-error (hashtable-ref table 'a))
        (test-eq 'b (hashtable-ref table 'a 'b))
        (test-assert (not (hashtable-contains? table 'a)))
        (test-eqv 0 (hashtable-size table)))))
  (test-group "advanced"
    (let ((table (make-eq-hashtable)))
      (test-group "lookup"
        (let-values (((x found?) (hashtable-lookup table 'a)))
          (test-assert (not found?))))
      (test-group "update"
        (test-error (hashtable-update! table 'a (lambda (x) (+ x 1))))
        (hashtable-update! table 'a (lambda (x) (+ x 1)) 0)
        (let-values (((x found?) (hashtable-lookup table 'a)))
          (test-eqv 1 x)
          (test-assert found?))
        (hashtable-update! table 'a (lambda (x) (+ x 1)))
        (let-values (((x found?) (hashtable-lookup table 'a)))
          (test-eqv x 2)
          (test-assert found?))
        (hashtable-update! table 'a (lambda (x) (+ x 1)) 0)
        (let-values (((x found?) (hashtable-lookup table 'a)))
          (test-eqv x 3)
          (test-assert found?)))
      (test-group "intern"
        (test-eqv 0 (hashtable-intern! table 'b (lambda () 0)))
        (test-eqv 0 (hashtable-intern! table 'b (lambda () 1))))))
  (test-group "copy/clear"
    (let ((table (alist->hashtable equal-hash equal? '((a . b)))))
      (test-group "copy"
        (let ((table2 (hashtable-copy table)))
          (test-eq equal-hash (hashtable-hash-function table2))
          (test-eq equal? (hashtable-equivalence-function table2))
          (test-eq 'b (hashtable-ref table2 'a))
          (test-error (hashtable-set! table2 'a 'c)))
        (let ((table2 (hashtable-copy table #f)))
          (test-eq equal-hash (hashtable-hash-function table2))
          (test-eq equal? (hashtable-equivalence-function table2))
          (test-eq 'b (hashtable-ref table2 'a))
          (test-error (hashtable-set! table2 'a 'c)))
        (let ((table2 (hashtable-copy table #t)))
          (test-eq equal-hash (hashtable-hash-function table2))
          (test-eq equal? (hashtable-equivalence-function table2))
          (test-eq 'b (hashtable-ref table2 'a))
          (hashtable-set! table2 'a 'c)
          (test-eq 'c (hashtable-ref table2 'a)))
        (let ((table2 (hashtable-copy table #f #f)))
          (test-eq equal-hash (hashtable-hash-function table2))
          (test-eq equal? (hashtable-equivalence-function table2))
          (test-eq #f (hashtable-weakness table2))))
      (test-group "clear"
        (let ((table2 (hashtable-copy table #t)))
          (hashtable-clear! table2)
          (test-eqv 0 (hashtable-size table2)))
        (let ((table2 (hashtable-copy table #t)))
          (hashtable-clear! table2 10)
          (test-eqv 0 (hashtable-size table2))))
      (test-group "empty-copy"
        (let ((table2 (hashtable-empty-copy table)))
          (test-eq equal-hash (hashtable-hash-function table2))
          (test-eq equal? (hashtable-equivalence-function table2))
          (test-eqv 0 (hashtable-size table2)))
        (let ((table2 (hashtable-empty-copy table 10)))
          (test-eq equal-hash (hashtable-hash-function table2))
          (test-eq equal? (hashtable-equivalence-function table2))
          (test-eqv 0 (hashtable-size table2))))))
  (test-group "keys/values"
    (let ((table (alist->eq-hashtable '((a . b) (c . d)))))
      (test-assert (lset= eq? '(a c) (vector->list (hashtable-keys table))))
      (test-assert (lset= eq? '(b d) (vector->list (hashtable-values table))))
      (let-values (((keys values) (hashtable-entries table)))
        (test-assert (lset= eq? '(a c) (vector->list keys)))
        (test-assert (lset= eq? '(b d) (vector->list values))))
      (test-assert (lset= eq? '(a c) (hashtable-key-list table)))
      (test-assert (lset= eq? '(b d) (hashtable-value-list table)))
      (let-values (((keys values) (hashtable-entry-lists table)))
        (test-assert (lset= eq? '(a c) keys))
        (test-assert (lset= eq? '(b d) values)))))
  (test-group "iteration"
    (test-group "walk"
      (let ((keys '())
            (values '()))
        (hashtable-walk (alist->eq-hashtable '((a . b) (c . d)))
          (lambda (k v)
            (set! keys (cons k keys))
            (set! values (cons v values))))
        (test-assert (lset= eq? '(a c) keys))
        (test-assert (lset= eq? '(b d) values))))
    (test-group "update-all"
      (let ((table (alist->eq-hashtable '((a . b) (c . d)))))
        (hashtable-update-all! table
          (lambda (k v)
            (string->symbol (string-append (symbol->string v) "x"))))
        (test-assert (lset= eq? '(a c) (hashtable-key-list table)))
        (test-assert (lset= eq? '(bx dx) (hashtable-value-list table)))))
    (test-group "prune"
      (let ((table (alist->eq-hashtable '((a . b) (c . d)))))
        (hashtable-prune! table (lambda (k v) (eq? k 'a)))
        (test-assert (not (hashtable-contains? table 'a)))
        (test-assert (hashtable-contains? table 'c))))
    (test-group "merge"
      (let ((table (alist->eq-hashtable '((a . b) (c . d))))
            (table2 (alist->eq-hashtable '((a . x) (e . f)))))
        (hashtable-merge! table table2)
        (test-assert (lset= eq? '(a c e) (hashtable-key-list table)))
        (test-assert (lset= eq? '(x d f) (hashtable-value-list table)))))
    (test-group "sum"
      (let ((table (alist->eq-hashtable '((a . b) (c . d)))))
        (test-assert (lset= eq? '(a b c d)
                            (hashtable-sum table '()
                              (lambda (k v acc)
                                (lset-adjoin eq? acc k v)))))))
    (test-group "map->lset"
      (let ((table (alist->eq-hashtable '((a . b) (c . d)))))
        (test-assert (lset= equal? '((a . b) (c . d))
                            (hashtable-map->lset table cons)))))
    (test-group "find"
      (let ((table (alist->eq-hashtable '((a . b) (c . d)))))
        (let-values (((k v f?) (hashtable-find table
                                 (lambda (k v)
                                   (eq? k 'a)))))
          (test-assert (and f? (eq? k 'a) (eq? v 'b))))
        (let-values (((k v f?) (hashtable-find table (lambda (k v) #f))))
          (test-assert (not f?)))))
    (test-group "misc"
      (test-group "empty?"
        (test-assert (hashtable-empty? (alist->eq-hashtable '())))
        (test-assert (not (hashtable-empty? (alist->eq-hashtable '((a . b)))))))
      (test-group "pop!"
        (test-error (hashtable-pop! (make-eq-hashtable)))
        (let ((table (alist->eq-hashtable '((a . b)))))
          (let-values (((k v) (hashtable-pop! table)))
            (test-eq 'a k)
            (test-eq 'b v)
            (test-assert (hashtable-empty? table)))))
      (test-group "inc!"
        (let ((table (alist->eq-hashtable '((a . 0)))))
          (hashtable-inc! table 'a)
          (test-eqv 1 (hashtable-ref table 'a))
          (hashtable-inc! table 'a 2)
          (test-eqv 3 (hashtable-ref table 'a))))
      (test-group "dec!"
        (let ((table (alist->eq-hashtable '((a . 0)))))
          (hashtable-dec! table 'a)
          (test-eqv -1 (hashtable-ref table 'a))
          (hashtable-dec! table 'a 2)
          (test-eqv -3 (hashtable-ref table 'a)))))))

(test-group "hashing"
  (test-assert (and (exact-integer? (hash-salt))))
  (test-assert (not (negative? (hash-salt))))
  (test-assert (= (equal-hash (list "foo" 'bar 42))
                  (equal-hash (list "foo" 'bar 42))))
  (test-assert (= (string-hash (string-copy "foo"))
                  (string-hash (string-copy "foo"))))
  (test-assert (= (string-ci-hash (string-copy "foo"))
                  (string-ci-hash (string-copy "FOO"))))
  (test-assert (= (symbol-hash (string->symbol "foo"))
                  (symbol-hash (string->symbol "foo")))))

(test-end)
