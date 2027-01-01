;;; SRFI 250: Insertion-ordered hash tables
;;;
;;; SPDX-FileCopyrightText: 2025 Daphne Preston-Kendal
;;; SPDX-License-Identifier: MIT
;;;
;;; Adapted from the sample implementation by Daphne Preston-Kendal. [cco]
;;;
;;; The associations are in two parallel vectors, keys and values, in insertion
;;; order. An open-addressed index with linear probing maps the hash of a key to
;;; the position of its association. Deletion leaves a marker in the keys vector
;;; and the number of the index bucket in the values vector; markers are removed
;;; from time to time by moving the associations that follow them.
;;;
;;; Changes against the sample: the index is an ordinary vector, which is faster
;;; here than packed numeric ones and does not need the 32- and 64-bit ones that
;;; only builds with the numeric tower have; sizes are computed in fixnums;
;;; hash-table= walks its second table with its own cursor; the second argument of
;;; hash-table-copy is optional, as in the text, and copying leaves the source and
;;; its cursors alone; the size stays right if hash-table-delete! stops half way
;;; with an error; hash-table-cursor-last takes constant time; the keys of an
;;; immutable empty table are an empty vector; hash-table-xor! can be given the
;;; same table twice.

(define-library (srfi 250)
  (import (scheme base)
          (scheme case-lambda)
          (srfi 128)
          (only (skint) fixnum?))
  (export
   ;; Constructors
   make-hash-table
   (rename prefilled-hash-table hash-table)
   hash-table-unfold
   alist->hash-table
   ;; Predicates
   hash-table?
   hash-table-contains?
   hash-table-empty?
   hash-table-mutable?
   ;; Accessors
   hash-table-ref
   hash-table-ref/default
   hash-table-comparator
   ;; Mutators
   hash-table-add!
   hash-table-replace!
   hash-table-set!
   hash-table-delete!
   hash-table-intern!
   hash-table-update!
   hash-table-update!/default
   hash-table-pop!
   hash-table-clear!
   ;; The whole hash table
   hash-table-size
   hash-table=
   hash-table-find
   hash-table-count
   hash-table-keys
   hash-table-values
   hash-table-entries
   ;; Low-level iteration
   hash-table-cursor-first
   hash-table-cursor-last
   hash-table-cursor-for-key
   hash-table-cursor-next
   hash-table-cursor-previous
   hash-table-cursor-key
   hash-table-cursor-value
   hash-table-cursor-key+value
   hash-table-cursor-value-set!
   hash-table-cursor-at-end?
   ;; Mapping and folding
   hash-table-map
   hash-table-map!
   hash-table-for-each
   hash-table-map->list
   hash-table-fold
   hash-table-fold-left
   hash-table-fold-right
   hash-table-prune!
   ;; Copying and conversion
   hash-table-copy
   hash-table-empty-copy
   hash-table->alist
   ;; Hash tables as sets
   hash-table-union!
   hash-table-intersection!
   hash-table-difference!
   hash-table-xor!)

(begin

(define-record-type <hash-table>
  (%make-hash-table comparator type-test hash same?
                    size next-entry index max-fill keys vals mutable?)
  hash-table?
  (comparator hash-table-comparator)
  (type-test ht-type-test)
  (hash ht-hash-function)
  (same? ht-same?)
  (size hash-table-size ht-size-set!)       ; number of associations
  (next-entry ht-next-entry ht-next-entry-set!) ; first unused position in keys and vals
  (index ht-index ht-index-set!)            ; vector of positions, or #f for a free bucket
  (max-fill ht-max-fill ht-max-fill-set!)   ; number of entries the index can have
  (keys ht-keys ht-keys-set!)
  (vals ht-vals ht-vals-set!)
  (mutable? hash-table-mutable? ht-mutable?-set!))

(define *deletion* (list 'deletion)) ; marks a deleted association in keys
(define (deletion? obj) (eq? obj *deletion*))

(define default-k 7)

;; sizes of the index are odd, and at least a third of its buckets is free
(define (n-buckets-for k)
  (+ 3 (* 2 (quotient (* 3 k) 4))))

(define (max-fill-for n-buckets)
  (quotient (* 2 n-buckets) 3))

;;;; Checks

(define (check-mutable who ht)
  (unless (hash-table-mutable? ht)
    (error (string-append who ": hash table is immutable") ht)))

(define (check-key who ht key)
  (unless ((ht-type-test ht) key)
    (error (string-append who ": not the right type for a key in this hash table")
           key)))

(define (check-pairs who keys-values)
  (unless (even? (length keys-values))
    (error (string-append who ": there must be as many keys as values")
           keys-values)))

;;;; Constructors

(define make-hash-table
  (case-lambda
    ((comparator) (make-hash-table comparator default-k))
    ((comparator k)
     (unless (and (comparator? comparator) (comparator-hashable? comparator))
       (error "make-hash-table: not a hashable comparator" comparator))
     (unless (and (exact-integer? k) (not (negative? k)))
       (error "make-hash-table: size is not an exact nonnegative integer" k))
     (let ((n-buckets (n-buckets-for k)))
       (%make-hash-table comparator
                         (comparator-type-test-predicate comparator)
                         (comparator-hash-function comparator)
                         (comparator-equality-predicate comparator)
                         0
                         0
                         (make-vector n-buckets #f)
                         (max-fill-for n-buckets)
                         (make-vector k #f)
                         (make-vector k #f)
                         #t)))))

(define (prefilled-hash-table comparator . keys-values)
  (check-pairs "hash-table" keys-values)
  (let ((ht (make-hash-table comparator (quotient (length keys-values) 2))))
    (apply hash-table-set! ht keys-values)
    ht))

(define alist->hash-table
  (case-lambda
    ((alist comparator) (alist->hash-table alist comparator (length alist)))
    ((alist comparator k)
     (let ((ht (make-hash-table comparator k)))
       (for-each (lambda (entry) (hash-table-set! ht (car entry) (cdr entry)))
                 (reverse alist))
       ht))))

(define hash-table-unfold
  (case-lambda
    ((stop? mapper successor seed comparator)
     (hash-table-unfold stop? mapper successor seed comparator default-k))
    ((stop? mapper successor seed comparator k)
     (let ((ht (make-hash-table comparator k)))
       (let loop ((seed seed))
         (if (stop? seed)
             ht
             (let-values (((key value) (mapper seed)))
               (hash-table-set! ht key value)
               (loop (successor seed)))))))))

(define (hash-table-empty-copy ht)
  (make-hash-table (hash-table-comparator ht) (hash-table-size ht)))

;;;; The index

;; the bucket a hash belongs to; in a build with no numeric tower a hash that is
;; not a fixnum is an inexact integer
(define (home-bucket hash n-buckets)
  (let ((bucket (modulo hash n-buckets)))
    (if (fixnum? bucket) bucket (exact bucket))))

;; the bucket for a key: either that of its association or the free one where it
;; would be added
(define (find-bucket ht key)
  (let* ((index (ht-index ht))
         (keys (ht-keys ht))
         (same? (ht-same? ht))
         (n-buckets (vector-length index)))
    (let loop ((bucket (home-bucket ((ht-hash-function ht) key) n-buckets)))
      (let ((pos (vector-ref index bucket)))
        (if (and pos
                 (let ((found (vector-ref keys pos)))
                   (or (deletion? found) (not (same? key found)))))
            (loop (next-bucket bucket n-buckets))
            bucket)))))

(define (next-bucket bucket n-buckets)
  (let ((next (+ bucket 1)))
    (if (= next n-buckets) 0 next)))

;; the position of the association of a key, or #f
(define (find-position ht key)
  (vector-ref (ht-index ht) (find-bucket ht key)))

;; Frees a bucket, moving into it the first of the following ones whose key is
;; then looked for there; its own bucket is freed in the same way.
(define (free-bucket! ht freed)
  (let* ((index (ht-index ht)) (n-buckets (vector-length index)))
    (vector-set! index freed #f)
    (let loop ((freed freed) (bucket (next-bucket freed n-buckets)))
      (let ((pos (vector-ref index bucket)))
        (when pos
          (let ((key (vector-ref (ht-keys ht) pos)))
            (if (and (not (deletion? key)) (= (find-bucket ht key) freed))
                (begin
                  (vector-set! index freed pos)
                  (vector-set! index bucket #f)
                  (loop bucket (next-bucket bucket n-buckets)))
                (loop freed (next-bucket bucket n-buckets)))))))))

;;;; Removing the markers of deleted associations

;; if reindex? is #f, the caller is going to fill the index anew
(define (remove-deletions! ht reindex?)
  (let ((keys (ht-keys ht))
        (vals (ht-vals ht))
        (next-entry (ht-next-entry ht)))
    (unless (= (hash-table-size ht) next-entry)
      (let loop ((from 0) (to 0))
        (if (= from next-entry)
            (begin
              (vector-fill! keys #f to next-entry)
              (vector-fill! vals #f to next-entry)
              (ht-next-entry-set! ht to))
            (let ((key (vector-ref keys from)) (value (vector-ref vals from)))
              (cond ((deletion? key)
                     (when reindex? (free-bucket! ht value))
                     (loop (+ from 1) to))
                    ((= from to) (loop (+ from 1) (+ to 1)))
                    (else
                     (let ((bucket (and reindex? (find-bucket ht key))))
                       (vector-set! keys to key)
                       (vector-set! vals to value)
                       (when bucket (vector-set! (ht-index ht) bucket to))
                       (loop (+ from 1) (+ to 1)))))))))))

;; The bucket of the last association is the last one in the chain of any other
;; key that reaches it, so it can be freed with nothing moved.
(define (remove-deletions-at-end! ht)
  (let loop ((pos (- (ht-next-entry ht) 1)))
    (when (and (>= pos 0) (deletion? (vector-ref (ht-keys ht) pos)))
      (vector-set! (ht-index ht) (vector-ref (ht-vals ht) pos) #f)
      (vector-set! (ht-keys ht) pos #f)
      (vector-set! (ht-vals ht) pos #f)
      (ht-next-entry-set! ht pos)
      (loop (- pos 1)))))

;;;; Growing

(define (grow-entries! ht)
  (let ((len (vector-length (ht-keys ht))))
    (define (grow vec)
      (let ((new (make-vector (+ len (quotient len 2) 1) #f)))
        (vector-copy! new 0 vec)
        new))
    ;; removing the deleted entries is enough if they are more than a third
    (when (>= (* 3 (hash-table-size ht)) (* 2 len))
      (ht-keys-set! ht (grow (ht-keys ht)))
      (ht-vals-set! ht (grow (ht-vals ht))))
    (remove-deletions! ht #t)))

(define (grow-index! ht)
  (remove-deletions! ht #f)
  (let* ((n-buckets (+ 1 (* 2 (vector-length (ht-index ht)))))
         (index (make-vector n-buckets #f))
         (next-entry (ht-next-entry ht)))
    (ht-index-set! ht index)
    (ht-max-fill-set! ht (max-fill-for n-buckets))
    (let loop ((pos 0))
      (when (< pos next-entry)
        (vector-set! index (find-bucket ht (vector-ref (ht-keys ht) pos)) pos)
        (loop (+ pos 1))))))

(define (add-entry! ht bucket key value)
  (let* ((full? (= (ht-next-entry ht) (vector-length (ht-keys ht))))
         (bucket (if full?
                     (begin (grow-entries! ht) (find-bucket ht key))
                     bucket))
         (bucket (if (>= (ht-next-entry ht) (ht-max-fill ht))
                     (begin (grow-index! ht) (find-bucket ht key))
                     bucket))
         (pos (ht-next-entry ht)))
    (vector-set! (ht-keys ht) pos key)
    (vector-set! (ht-vals ht) pos value)
    (vector-set! (ht-index ht) bucket pos)
    (ht-size-set! ht (+ (hash-table-size ht) 1))
    (ht-next-entry-set! ht (+ pos 1))))

;;;; Accessors

(define (hash-table-empty? ht) (zero? (hash-table-size ht)))

(define (hash-table-contains? ht key)
  (check-key "hash-table-contains?" ht key)
  (if (find-position ht key) #t #f))

(define hash-table-ref
  (case-lambda
    ((ht key)
     (hash-table-ref ht key
                     (lambda () (error "hash-table-ref: key not in table" key))))
    ((ht key failure)
     (check-key "hash-table-ref" ht key)
     (let ((pos (find-position ht key)))
       (if pos (vector-ref (ht-vals ht) pos) (failure))))
    ((ht key failure success)
     (check-key "hash-table-ref" ht key)
     (let ((pos (find-position ht key)))
       (if pos (success (vector-ref (ht-vals ht) pos)) (failure))))))

(define (hash-table-ref/default ht key default)
  (check-key "hash-table-ref/default" ht key)
  (let ((pos (find-position ht key)))
    (if pos (vector-ref (ht-vals ht) pos) default)))

;;;; Mutators

;; makes a mutator that takes any number of keys and values from one for a single
;; pair, which gets the table, the key, its value, bucket and position
(define (make-setter who set-one!)
  (define (set-pair! ht key value)
    (check-key who ht key)
    (let ((bucket (find-bucket ht key)))
      (set-one! ht key value bucket (vector-ref (ht-index ht) bucket))))
  (case-lambda
    ((ht key value)
     (check-mutable who ht)
     (set-pair! ht key value))
    ((ht . keys-values)
     (check-mutable who ht)
     (check-pairs who keys-values)
     (let loop ((rest keys-values))
       (when (pair? rest)
         (set-pair! ht (car rest) (cadr rest))
         (loop (cddr rest)))))))

(define hash-table-add!
  (make-setter "hash-table-add!"
    (lambda (ht key value bucket pos)
      (when pos (error "hash-table-add!: key already in table" key))
      (add-entry! ht bucket key value))))

(define hash-table-replace!
  (make-setter "hash-table-replace!"
    (lambda (ht key value bucket pos)
      (unless pos (error "hash-table-replace!: key not in table" key))
      (vector-set! (ht-vals ht) pos value))))

(define hash-table-set!
  (make-setter "hash-table-set!"
    (lambda (ht key value bucket pos)
      (if pos
          (vector-set! (ht-vals ht) pos value)
          (add-entry! ht bucket key value)))))

(define (delete-at! ht bucket pos)
  (vector-set! (ht-keys ht) pos *deletion*)
  (vector-set! (ht-vals ht) pos bucket)
  (ht-size-set! ht (- (hash-table-size ht) 1))
  (remove-deletions-at-end! ht))

(define (remove-deletions-if-many! ht)
  (let ((size (hash-table-size ht)))
    (when (> (* 3 (- (ht-next-entry ht) size)) size)
      (remove-deletions! ht #t))))

(define (hash-table-delete! ht . keys)
  (check-mutable "hash-table-delete!" ht)
  (let loop ((keys keys) (count 0))
    (if (null? keys)
        (begin (remove-deletions-if-many! ht) count)
        (begin
          (check-key "hash-table-delete!" ht (car keys))
          (let* ((bucket (find-bucket ht (car keys)))
                 (pos (vector-ref (ht-index ht) bucket)))
            (when pos (delete-at! ht bucket pos))
            (loop (cdr keys) (if pos (+ count 1) count)))))))

(define (hash-table-intern! ht key failure)
  (check-mutable "hash-table-intern!" ht)
  (hash-table-ref ht key
    (lambda ()
      (let ((value (failure)))
        (hash-table-set! ht key value)
        value))))

(define (hash-table-update! ht key updater . failure+success)
  (check-mutable "hash-table-update!" ht)
  (hash-table-set! ht key
                   (updater (apply hash-table-ref ht key failure+success))))

(define (hash-table-update!/default ht key updater default)
  (check-mutable "hash-table-update!/default" ht)
  (hash-table-set! ht key (updater (hash-table-ref/default ht key default))))

(define (hash-table-pop! ht)
  (check-mutable "hash-table-pop!" ht)
  (when (hash-table-empty? ht)
    (error "hash-table-pop!: hash table is empty" ht))
  (let* ((pos (- (ht-next-entry ht) 1)) ; the last entry is never a deleted one
         (key (vector-ref (ht-keys ht) pos))
         (value (vector-ref (ht-vals ht) pos)))
    (delete-at! ht (find-bucket ht key) pos)
    (values key value)))

(define (hash-table-clear! ht)
  (check-mutable "hash-table-clear!" ht)
  (vector-fill! (ht-index ht) #f)
  (vector-fill! (ht-keys ht) #f)
  (vector-fill! (ht-vals ht) #f)
  (ht-size-set! ht 0)
  (ht-next-entry-set! ht 0))

;;;; Cursors
;;;
;;; A cursor is the position of an association; positions out of range are ends.

(define (hash-table-cursor-first ht)
  (hash-table-cursor-next ht -1))

(define (hash-table-cursor-last ht)
  (- (ht-next-entry ht) 1))

(define (hash-table-cursor-for-key ht key)
  (check-key "hash-table-cursor-for-key" ht key)
  (or (find-position ht key) -1))

(define (hash-table-cursor-next ht cur)
  (let ((keys (ht-keys ht)) (next-entry (ht-next-entry ht)))
    (let loop ((cur (+ cur 1)))
      (if (and (< cur next-entry) (deletion? (vector-ref keys cur)))
          (loop (+ cur 1))
          cur))))

(define (hash-table-cursor-previous ht cur)
  (let ((keys (ht-keys ht)))
    (let loop ((cur (- cur 1)))
      (if (and (>= cur 0) (deletion? (vector-ref keys cur)))
          (loop (- cur 1))
          cur))))

(define (hash-table-cursor-at-end? ht cur)
  (not (< -1 cur (ht-next-entry ht))))

(define (hash-table-cursor-key ht cur)
  (vector-ref (ht-keys ht) cur))

(define (hash-table-cursor-value ht cur)
  (vector-ref (ht-vals ht) cur))

(define (hash-table-cursor-key+value ht cur)
  (values (hash-table-cursor-key ht cur) (hash-table-cursor-value ht cur)))

(define (hash-table-cursor-value-set! ht cur value)
  (check-mutable "hash-table-cursor-value-set!" ht)
  (vector-set! (ht-vals ht) cur value))

;;;; The whole hash table

;; an immutable table has no deleted associations and its vectors have no spare
;; room, so they can be given out as they are
(define (entries->vector ht entries)
  (if (hash-table-mutable? ht)
      (let ((vec (make-vector (hash-table-size ht))))
        (let loop ((i 0) (cur (hash-table-cursor-first ht)))
          (if (hash-table-cursor-at-end? ht cur)
              vec
              (begin
                (vector-set! vec i (vector-ref entries cur))
                (loop (+ i 1) (hash-table-cursor-next ht cur))))))
      entries))

(define (hash-table-keys ht) (entries->vector ht (ht-keys ht)))

(define (hash-table-values ht) (entries->vector ht (ht-vals ht)))

(define (hash-table-entries ht)
  (values (hash-table-keys ht) (hash-table-values ht)))

(define (hash-table-fold-left proc seed ht)
  (let loop ((cur (hash-table-cursor-first ht)) (acc seed))
    (if (hash-table-cursor-at-end? ht cur)
        acc
        (loop (hash-table-cursor-next ht cur)
              (proc acc
                    (hash-table-cursor-key ht cur)
                    (hash-table-cursor-value ht cur))))))

(define (hash-table-fold proc seed ht)
  (hash-table-fold-left (lambda (acc key value) (proc key value acc)) seed ht))

(define (hash-table-fold-right proc seed ht)
  (let loop ((cur (hash-table-cursor-last ht)) (acc seed))
    (if (hash-table-cursor-at-end? ht cur)
        acc
        (loop (hash-table-cursor-previous ht cur)
              (proc (hash-table-cursor-key ht cur)
                    (hash-table-cursor-value ht cur)
                    acc)))))

(define (hash-table-for-each proc ht)
  (hash-table-fold-left (lambda (acc key value) (proc key value) acc) #f ht))

(define (hash-table-map proc ht)
  (let ((new (hash-table-empty-copy ht)))
    (hash-table-for-each
      (lambda (key value) (hash-table-add! new key (proc key value)))
      ht)
    new))

(define (hash-table-map! proc ht)
  (check-mutable "hash-table-map!" ht)
  (let loop ((cur (hash-table-cursor-first ht)))
    (if (hash-table-cursor-at-end? ht cur)
        ht
        (begin
          (hash-table-cursor-value-set! ht cur
            (proc (hash-table-cursor-key ht cur)
                  (hash-table-cursor-value ht cur)))
          (loop (hash-table-cursor-next ht cur))))))

(define (hash-table-map->list proc ht)
  (reverse
    (hash-table-fold-left (lambda (acc key value) (cons (proc key value) acc))
                          '() ht)))

(define (hash-table->alist ht)
  (hash-table-fold-left (lambda (acc key value) (cons (cons key value) acc))
                        '() ht))

(define (hash-table-find proc ht failure)
  (let loop ((cur (hash-table-cursor-first ht)))
    (if (hash-table-cursor-at-end? ht cur)
        (failure)
        (or (proc (hash-table-cursor-key ht cur)
                  (hash-table-cursor-value ht cur))
            (loop (hash-table-cursor-next ht cur))))))

(define (hash-table-count pred ht)
  (hash-table-fold-left
    (lambda (count key value) (if (pred key value) (+ count 1) count))
    0 ht))

(define (hash-table-prune! proc ht)
  (check-mutable "hash-table-prune!" ht)
  (let loop ((cur (hash-table-cursor-first ht)) (count 0))
    (cond ((hash-table-cursor-at-end? ht cur)
           (remove-deletions-if-many! ht)
           count)
          ((proc (hash-table-cursor-key ht cur) (hash-table-cursor-value ht cur))
           (delete-at! ht (find-bucket ht (hash-table-cursor-key ht cur)) cur)
           (loop (hash-table-cursor-next ht cur) (+ count 1)))
          (else (loop (hash-table-cursor-next ht cur) count)))))

;;;; Copying

(define hash-table-copy
  (case-lambda
    ((ht) (hash-table-copy ht #f))
    ((ht mutable?)
     (if mutable?
         (%make-hash-table (hash-table-comparator ht)
                           (ht-type-test ht)
                           (ht-hash-function ht)
                           (ht-same? ht)
                           (hash-table-size ht)
                           (ht-next-entry ht)
                           (vector-copy (ht-index ht))
                           (ht-max-fill ht)
                           (vector-copy (ht-keys ht))
                           (vector-copy (ht-vals ht))
                           #t)
         (let ((new (hash-table-empty-copy ht)))
           (hash-table-for-each
             (lambda (key value) (hash-table-add! new key value))
             ht)
           (ht-mutable?-set! new #f)
           new)))))

;;;; Hash tables as sets

(define (hash-table-union! ht1 ht2)
  (check-mutable "hash-table-union!" ht1)
  (hash-table-for-each
    (lambda (key value)
      (unless (hash-table-contains? ht1 key)
        (hash-table-set! ht1 key value)))
    ht2)
  ht1)

(define (hash-table-intersection! ht1 ht2)
  (hash-table-prune! (lambda (key value) (not (hash-table-contains? ht2 key))) ht1)
  ht1)

(define (hash-table-difference! ht1 ht2)
  (if (eq? ht1 ht2)
      (hash-table-clear! ht1)
      (hash-table-prune! (lambda (key value) (hash-table-contains? ht2 key)) ht1))
  ht1)

(define (hash-table-xor! ht1 ht2)
  (check-mutable "hash-table-xor!" ht1)
  (if (eq? ht1 ht2)
      (hash-table-clear! ht1)
      (hash-table-for-each
        (lambda (key value)
          (when (zero? (hash-table-delete! ht1 key))
            (hash-table-set! ht1 key value)))
        ht2))
  ht1)

(define (hash-table= same? ht1 ht2)
  (and (= (hash-table-size ht1) (hash-table-size ht2))
       (let loop ((cur (hash-table-cursor-first ht1)))
         (or (hash-table-cursor-at-end? ht1 cur)
             (let ((pos (find-position ht2 (hash-table-cursor-key ht1 cur))))
               (and pos
                    (same? (hash-table-cursor-value ht1 cur)
                           (vector-ref (ht-vals ht2) pos))
                    (loop (hash-table-cursor-next ht1 cur))))))))

))
