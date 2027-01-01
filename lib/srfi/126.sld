;;; SRFI 126: R6RS-based hashtables
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; Weak and ephemeral hashtables and the external representation, all optional, are
;;; not supported: a weakness other than #f is an error.
;;;
;;; A key of a table for eq? or eqv? is hashed by its address, if it can move, and the table is
;;; rehashed when a key is not found and there was a garbage collection since the last
;;; time; (skint hidden) has the operations for that. So a search may change the order in
;;; such a table, and what calls a procedure of the user for each association has to take a
;;; list of them first.

(define-library (srfi 126)
  (import (scheme base) (scheme case-lambda) (scheme char) (scheme inexact)
          (scheme process-context) (scheme time)
          (only (skint) fixnum? fxmodulo fxxor id? id->string)
          (only (skint hidden) immediate-hash
                %eqtab-find %eqtab-link! %eqtab-unlink! %eqtab-move!)
          (only (srfi 69) hash string-hash))
  (export
    make-eq-hashtable make-eqv-hashtable make-hashtable
    alist->eq-hashtable alist->eqv-hashtable alist->hashtable weakness
    hashtable? hashtable-size hashtable-ref hashtable-set! hashtable-delete!
    hashtable-contains? hashtable-lookup hashtable-update! hashtable-intern!
    hashtable-copy hashtable-clear! hashtable-empty-copy
    hashtable-keys hashtable-values hashtable-entries
    hashtable-key-list hashtable-value-list hashtable-entry-lists
    hashtable-walk hashtable-update-all! hashtable-prune! hashtable-merge!
    hashtable-sum hashtable-map->lset hashtable-find
    hashtable-empty? hashtable-pop! hashtable-inc! hashtable-dec!
    hashtable-equivalence-function hashtable-hash-function hashtable-weakness
    hashtable-mutable?
    hash-salt equal-hash string-hash string-ci-hash symbol-hash)

(begin

;;; Hash functions

(define equal-hash hash) ; ends on a circular object too

(define (string-ci-hash string) (string-hash (string-foldcase string)))

(define (symbol-hash symbol)
  (unless (symbol? symbol) (error "not a symbol" symbol))
  (immediate-hash symbol))

(define salt
  (let ((seed (get-environment-variable "SRFI_126_HASH_SEED")))
    (if (and seed (not (string=? seed "")))
        (string-hash seed)
        (fxxor (immediate-hash (inexact (current-second)))
               (immediate-hash (inexact (current-jiffy)))))))

(define-syntax hash-salt
  (syntax-rules ()
    ((_) salt)))

;;; Representation

;; Buckets is a vector of association lists after two other slots, which are for the
;; %eqtab procedures: #f or a number in the first one, and in the second one #f if the
;; equivalence is eq?. In a table for eq? or eqv?, hash and find are #f. In another table,
;; hash is the hash function in use, and find is assq, assv, assoc, or a procedure like
;; them. Given is what hashtable-hash-function returns. No bucket after the one with index
;; last has anything in it, as far as hashtable-pop! knows.
(define-record-type <hashtable>
  (%make-hashtable buckets size last find hash equiv given mutable?)
  hashtable?
  (buckets buckets set-buckets!)
  (size %size set-size!)
  (last last-bucket set-last-bucket!)
  (find find-procedure)
  (hash hash-procedure)
  (equiv %equivalence-function)
  (given %hash-function)
  (mutable? %mutable?))

(define (check-hashtable obj)
  (unless (hashtable? obj) (error "not a hashtable" obj)))

(define (check-mutable ht)
  (check-hashtable ht)
  (unless (%mutable? ht) (error "hashtable is immutable" ht)))

(define (check-weakness weakness)
  (if weakness (error "weak and ephemeral hashtables are not supported" weakness)))

;; the length is always odd: the last bits are the same in the hashes of many flonums
(define default-length 17)
(define greatest-length 1048575) ; to start with

(define (capacity->length capacity)
  (cond ((not capacity) default-length)
        ((and (exact-integer? capacity) (>= capacity 0))
         (let ((length (min capacity greatest-length)))
           (if (even? length) (+ length 1) length)))
        (else (error "invalid capacity" capacity))))

(define header 2)

(define (make-buckets length equiv)
  (let ((v (make-vector (+ header length) '())))
    (vector-set! v 0 #f)
    (vector-set! v 1 (eq? equiv eqv?))
    v))

(define (new-hashtable length find hash equiv given)
  (%make-hashtable (make-buckets length equiv) 0 0 find hash equiv given #t))

(define (count-buckets v) (- (vector-length v) header))

(define (bucket-index ht key v)
  (let ((h ((hash-procedure ht) key)) (length (count-buckets v)))
    (+ header (if (fixnum? h) (fxmodulo h length) (exact (modulo h length))))))

(define (find-entry ht key)
  (let ((v (buckets ht)))
    (if (hash-procedure ht)
        ((find-procedure ht) key (vector-ref v (bucket-index ht key v)))
        (%eqtab-find v key))))

(define (add-to-bucket! ht entry)
  (let* ((v (buckets ht)) (i (bucket-index ht (car entry) v)))
    (vector-set! v i (cons entry (vector-ref v i)))
    (if (> i (last-bucket ht)) (set-last-bucket! ht i))))

(define (add-entry! ht key value)
  (let ((size (+ (%size ht) 1)))
    (if (> size (count-buckets (buckets ht))) (grow! ht))
    (set-size! ht size)
    (let ((entry (cons key value)))
      (if (hash-procedure ht)
          (add-to-bucket! ht entry)
          (%eqtab-link! (buckets ht) (list entry))))))

(define (grow! ht)
  (let* ((old (buckets ht))
         (new (make-buckets (+ 1 (* 2 (count-buckets old))) (%equivalence-function ht))))
    (set-buckets! ht new)
    (cond ((hash-procedure ht)
           (set-last-bucket! ht 0)
           (for-each-entry (lambda (entry) (add-to-bucket! ht entry)) old))
          (else (%eqtab-move! old new)))))

;; proc must not search in the table
(define (for-each-entry proc v)
  (let ((length (vector-length v)))
    (do ((i header (+ i 1)))
        ((= i length))
      (for-each proc (vector-ref v i)))))

(define (entry-list ht)
  (let ((entries '()))
    (for-each-entry (lambda (entry) (set! entries (cons entry entries))) (buckets ht))
    entries))

;; for procedures of the user, which may search in it
(define (walk-entries proc ht)
  (if (vector-ref (buckets ht) 0)
      (for-each proc (entry-list ht))
      (for-each-entry proc (buckets ht))))

(define (remove-entry entry l)
  (if (eq? (car l) entry)
      (cdr l)
      (cons (car l) (remove-entry entry (cdr l)))))

;;; Constructors

(define make-eq-hashtable
  (case-lambda
    (() (make-eq-hashtable #f #f))
    ((capacity) (make-eq-hashtable capacity #f))
    ((capacity weakness)
     (check-weakness weakness)
     (new-hashtable (capacity->length capacity) #f #f eq? #f))))

(define make-eqv-hashtable
  (case-lambda
    (() (make-eqv-hashtable #f #f))
    ((capacity) (make-eqv-hashtable capacity #f))
    ((capacity weakness)
     (check-weakness weakness)
     (new-hashtable (capacity->length capacity) #f #f eqv? #f))))

(define make-hashtable
  (case-lambda
    ((hash equiv) (make-hashtable hash equiv #f #f))
    ((hash equiv capacity) (make-hashtable hash equiv capacity #f))
    ((hash equiv capacity weakness)
     (cond ((and (not hash) (eq? equiv eq?)) (make-eq-hashtable capacity weakness))
           ((and (not hash) (eq? equiv eqv?)) (make-eqv-hashtable capacity weakness))
           (else
             (check-weakness weakness)
             (let ((hash (if (pair? hash) (car hash) hash)))
               (unless (procedure? hash) (error "invalid hash function" hash))
               (unless (procedure? equiv) (error "invalid equivalence function" equiv))
               (new-hashtable (capacity->length capacity)
                 (cond ((eq? equiv eq?) assq)
                       ((eq? equiv eqv?) assv)
                       ((eq? equiv equal?) assoc)
                       (else (make-find equiv)))
                 hash equiv hash)))))))

(define (make-find equiv)
  (lambda (key l)
    (let loop ((l l))
      (cond ((null? l) #f)
            ((equiv key (caar l)) (car l))
            (else (loop (cdr l)))))))

(define (fill-hashtable! ht alist)
  (for-each (lambda (entry) (hashtable-set! ht (car entry) (cdr entry)))
            (reverse alist))
  ht)

(define alist->eq-hashtable
  (case-lambda
    ((alist) (alist->eq-hashtable #f #f alist))
    ((capacity alist) (alist->eq-hashtable capacity #f alist))
    ((capacity weakness alist)
     (fill-hashtable! (make-eq-hashtable capacity weakness) alist))))

(define alist->eqv-hashtable
  (case-lambda
    ((alist) (alist->eqv-hashtable #f #f alist))
    ((capacity alist) (alist->eqv-hashtable capacity #f alist))
    ((capacity weakness alist)
     (fill-hashtable! (make-eqv-hashtable capacity weakness) alist))))

(define alist->hashtable
  (case-lambda
    ((hash equiv alist) (alist->hashtable hash equiv #f #f alist))
    ((hash equiv capacity alist) (alist->hashtable hash equiv capacity #f alist))
    ((hash equiv capacity weakness alist)
     (fill-hashtable! (make-hashtable hash equiv capacity weakness) alist))))

(define-syntax weakness
  (syntax-rules ()
    ((_ (... id? symbol)) (check-symbol (... id->string symbol) symbol))))

;; by name, as the symbol is a datum, whatever it may be bound to
(define-syntax check-symbol
  (syntax-rules ()
    ((_ "weak-key" symbol) 'symbol)
    ((_ "weak-value" symbol) 'symbol)
    ((_ "weak-key-and-value" symbol) 'symbol)
    ((_ "ephemeral-key" symbol) 'symbol)
    ((_ "ephemeral-value" symbol) 'symbol)
    ((_ "ephemeral-key-and-value" symbol) 'symbol)
    ((_ name symbol) (syntax-error "invalid weakness attribute" symbol))))

;;; Procedures

(define (hashtable-size ht) (check-hashtable ht) (%size ht))

(define (hashtable-empty? ht) (zero? (hashtable-size ht)))

(define (no-association key)
  (error "no association for the key in the hashtable" key))

(define hashtable-ref
  (case-lambda
    ((ht key)
     (check-hashtable ht)
     (let ((entry (find-entry ht key)))
       (if entry (cdr entry) (no-association key))))
    ((ht key default)
     (check-hashtable ht)
     (let ((entry (find-entry ht key)))
       (if entry (cdr entry) default)))))

(define (hashtable-set! ht key obj)
  (check-mutable ht)
  (let ((entry (find-entry ht key)))
    (if entry
        (set-cdr! entry obj)
        (add-entry! ht key obj))))

(define (hashtable-delete! ht key)
  (check-mutable ht)
  (let ((v (buckets ht)))
    (if (if (hash-procedure ht)
            (let* ((i (bucket-index ht key v)) (l (vector-ref v i))
                   (entry ((find-procedure ht) key l)))
              (if entry (vector-set! v i (remove-entry entry l)))
              entry)
            (%eqtab-unlink! v key))
        (set-size! ht (- (%size ht) 1)))))

(define (hashtable-contains? ht key)
  (check-hashtable ht)
  (and (find-entry ht key) #t))

(define (hashtable-lookup ht key)
  (check-hashtable ht)
  (let ((entry (find-entry ht key)))
    (if entry
        (values (cdr entry) #t)
        (values #f #f))))

(define hashtable-update!
  (case-lambda
    ((ht key proc)
     (check-mutable ht)
     (let ((entry (find-entry ht key)))
       (if entry
           (update-entry! entry proc)
           (no-association key))))
    ((ht key proc default)
     (check-mutable ht)
     (let ((entry (find-entry ht key)))
       (if entry
           (update-entry! entry proc)
           (let ((value (proc default)))
             (add-entry! ht key value)
             value))))))

(define (update-entry! entry proc)
  (let ((value (proc (cdr entry))))
    (set-cdr! entry value)
    value))

(define (hashtable-intern! ht key default-proc)
  (check-mutable ht)
  (let ((entry (find-entry ht key)))
    (if entry
        (cdr entry)
        (let ((value (default-proc)))
          (add-entry! ht key value)
          value))))

(define hashtable-copy
  (case-lambda
    ((ht) (hashtable-copy ht #f #f))
    ((ht mutable) (hashtable-copy ht mutable #f))
    ((ht mutable weakness)
     (check-hashtable ht)
     (check-weakness weakness)
     (%make-hashtable
       (copy-buckets (buckets ht))
       (%size ht) (last-bucket ht) (find-procedure ht) (hash-procedure ht)
       (%equivalence-function ht) (%hash-function ht) (and mutable #t)))))

(define (copy-buckets old)
  (let* ((length (vector-length old)) (new (make-vector length)))
    (vector-set! new 0 (vector-ref old 0)) ; when that was right, so was the copy
    (vector-set! new 1 (vector-ref old 1))
    (do ((i header (+ i 1)))
        ((= i length) new)
      (vector-set! new i
        (map (lambda (entry) (cons (car entry) (cdr entry))) (vector-ref old i))))))

(define hashtable-clear!
  (case-lambda
    ((ht) (hashtable-clear! ht #f))
    ((ht capacity)
     (check-mutable ht)
     (let ((length (if capacity (capacity->length capacity) (count-buckets (buckets ht)))))
       (set-buckets! ht (make-buckets length (%equivalence-function ht)))
       (set-last-bucket! ht 0)
       (set-size! ht 0)))))

(define hashtable-empty-copy
  (case-lambda
    ((ht) (hashtable-empty-copy ht #f))
    ((ht capacity)
     (check-hashtable ht)
     (new-hashtable (capacity->length (if (eq? capacity #t) (%size ht) capacity))
       (find-procedure ht) (hash-procedure ht)
       (%equivalence-function ht) (%hash-function ht)))))

(define (hashtable-sum ht init proc)
  (check-hashtable ht)
  (let ((acc init))
    (walk-entries (lambda (entry) (set! acc (proc (car entry) (cdr entry) acc))) ht)
    acc))

(define (hashtable-map->lset ht proc)
  (hashtable-sum ht '() (lambda (key value l) (cons (proc key value) l))))

(define (hashtable-key-list ht)
  (hashtable-sum ht '() (lambda (key value l) (cons key l))))

(define (hashtable-value-list ht)
  (hashtable-sum ht '() (lambda (key value l) (cons value l))))

(define (hashtable-entry-lists ht) ; in the same order
  (values (hashtable-key-list ht) (hashtable-value-list ht)))

(define (hashtable-keys ht) (list->vector (hashtable-key-list ht)))

(define (hashtable-values ht) (list->vector (hashtable-value-list ht)))

(define (hashtable-entries ht)
  (values (hashtable-keys ht) (hashtable-values ht)))

(define (hashtable-walk ht proc)
  (check-hashtable ht)
  (walk-entries (lambda (entry) (proc (car entry) (cdr entry))) ht))

(define (hashtable-update-all! ht proc)
  (check-mutable ht)
  (walk-entries (lambda (entry) (set-cdr! entry (proc (car entry) (cdr entry)))) ht))

(define (hashtable-prune! ht proc)
  (check-mutable ht)
  (let* ((v (buckets ht)) (moving? (vector-ref v 0))
         (prune-list
           (lambda (l remove!)
             (for-each (lambda (entry)
                         (when (proc (car entry) (cdr entry))
                           (remove! entry)
                           (set-size! ht (- (%size ht) 1))))
                       l))))
    (if moving?
        (prune-list (entry-list ht) (lambda (entry) (%eqtab-unlink! v (car entry))))
        (do ((i header (+ i 1)))
            ((= i (vector-length v)))
          (prune-list (vector-ref v i)
            (lambda (entry) (vector-set! v i (remove-entry entry (vector-ref v i)))))))))

(define (hashtable-merge! dest source)
  (check-mutable dest)
  (hashtable-walk source (lambda (key value) (hashtable-set! dest key value)))
  dest)

(define (hashtable-find ht proc)
  (check-hashtable ht)
  (let* ((v (buckets ht)) (moving? (vector-ref v 0)) (length (if moving? 1 (count-buckets v))))
    (let bucket-loop ((i 0))
      (if (= i length)
          (values #f #f #f)
          (let loop ((l (if moving? (entry-list ht) (vector-ref v (+ header i)))))
            (cond ((null? l) (bucket-loop (+ i 1)))
                  ((proc (caar l) (cdar l)) (values (caar l) (cdar l) #t))
                  (else (loop (cdr l)))))))))

(define (pop-start ht v)
  (if (zero? (last-bucket ht)) (- (vector-length v) 1) (last-bucket ht)))

(define (hashtable-pop! ht)
  (check-mutable ht)
  (if (zero? (%size ht)) (error "hashtable is empty" ht))
  (let ((v (buckets ht)))
    (let loop ((i (if (hash-procedure ht) (last-bucket ht) (pop-start ht v))))
      (let ((l (if (< i header) '() (vector-ref v i))))
        (cond ((< i header) (loop (- (vector-length v) 1))) ; they have moved
              ((null? l) (loop (- i 1)))
              (else
                (vector-set! v i (cdr l))
                (set-last-bucket! ht i)
                (set-size! ht (- (%size ht) 1))
                (values (caar l) (cdar l))))))))

(define hashtable-inc!
  (case-lambda
    ((ht key) (hashtable-inc! ht key 1))
    ((ht key number) (hashtable-update! ht key (lambda (v) (+ v number)) 0))))

(define hashtable-dec!
  (case-lambda
    ((ht key) (hashtable-dec! ht key 1))
    ((ht key number) (hashtable-update! ht key (lambda (v) (- v number)) 0))))

;;; Inspection

(define (hashtable-equivalence-function ht) (check-hashtable ht) (%equivalence-function ht))
(define (hashtable-hash-function ht) (check-hashtable ht) (%hash-function ht))
(define (hashtable-weakness ht) (check-hashtable ht) #f)
(define (hashtable-mutable? ht) (check-hashtable ht) (%mutable? ht))

))
