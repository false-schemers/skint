(import (srfi 69))

;[esl] count errors
(define *error-count* 0)

; Larceny Test suite for SRFI 69
;

(define (writeln . xs)
  (for-each display xs)
  (newline))

(define (fail token . more)
  (writeln "Error: test failed: " token)
  (set! *error-count* (+ *error-count* 1)) ;[esl]+
  #f)

(define ht1equal (make-hash-table))
(define ht2equal (make-hash-table equal?))
(define ht3equal (make-hash-table equal? hash))

(define ht2eqv (make-hash-table eqv?))
(define ht3eqv (make-hash-table eqv? hash))

(define ht2eq (make-hash-table eq?))
(define ht3eq (make-hash-table eq? hash))

(define ht3string= (make-hash-table string=? string-hash))

(define ht3string-ci= (make-hash-table string-ci=? string-ci-hash))

(define ht3fx= (make-hash-table fx=? values))


(define ht4equal (alist->hash-table '()))
(define ht5equal (alist->hash-table '() equal?))
(define ht6equal (alist->hash-table '() equal? hash))

(define ht5eqv (alist->hash-table '() eqv?))
(define ht6eqv (alist->hash-table '() eqv? hash))

(define ht5eq (alist->hash-table '() eq?))
(define ht6eq (alist->hash-table '() eq? hash))

(define ht6string= (alist->hash-table '() string=? string-hash))

(define ht6string-ci= (alist->hash-table '() string-ci=? string-ci-hash))

(define ht6fx= (alist->hash-table '() fx=? values))


(define (test-tables)
  (list ht1equal ht2equal ht3equal
                 ht2eqv   ht3eqv
                 ht2eq    ht3eq
        ht3string= ht3string-ci= ht3fx=
        ht4equal ht5equal ht6equal
                 ht5eqv   ht6eqv
                 ht5eq    ht6eq
        ht6string= ht6string-ci= ht6fx=))

(define (test-tables-general&nonempty)
  (list ht4equal ht5equal ht6equal
                 ht5eqv   ht6eqv
                 ht5eq    ht6eq))

(or (equal? (map hash-table? (test-tables))
            (map (lambda (x) #t) (test-tables)))
    (fail 'hash-table?))

(or (equal? (map hash-table-size (test-tables))
            (map (lambda (x) 0) (test-tables)))
    (fail 'alist->hash-table:1))

(set! ht4equal (alist->hash-table '((a 11) ("b" 12) (cee 13)  (47.8 14))))

(set! ht5equal (alist->hash-table '((a 11) ("b" 12) (cee 13)  (47.8 14))
                                  equal?))

(set! ht6equal (alist->hash-table '((a 11) ("b" 12) (cee 13)  (47.8 14))
                                  equal? hash))

(set! ht5eqv (alist->hash-table '((a 11) ("b" 12) (cee 13)  (47.8 14))
                                eqv?))

(set! ht6eqv (alist->hash-table '((a 11) ("b" 12) (cee 13)  (47.8 14))
                                eqv? hash))

(set! ht5eq (alist->hash-table '((a 11) ("b" 12) (cee 13)  (47.8 14))
                               eq?))

(set! ht6eq (alist->hash-table '((a 11) ("b" 12) (cee 13)  (47.8 14))
                               eq? hash))

(set! ht6string=
      (alist->hash-table '(("a" 11) ("b" 12) ("cee" 13)  ("d" 14))
                         string=? string-hash))

(set! ht6string-ci=
      (alist->hash-table '(("a" 11) ("b" 12) ("CeE" 13)  ("d" 14))
                         string-ci=? string-ci-hash))

(set! ht6fx= (alist->hash-table '((101 201) (102 202) (103 203) (104 204))
                                 fx=? values))

(or (equal? (map hash-table-size (test-tables))
            '(0 0 0 0 0 0 0 0 0 0 4 4 4 4 4 4 4 4 4 4))
    (fail 'alist->hash-table:2))

(or (equal? (map hash-table-equivalence-function (test-tables))
            (list equal? equal? equal? eqv? eqv? eq? eq?
                  string=? string-ci=? fx=?
                  equal? equal? equal? eqv? eqv? eq? eq?
                  string=? string-ci=? fx=?))
    (fail 'hash-table-equivalence-function:1))

(or (equal? (map hash-table-hash-function
                 (list ht1equal ht2equal ht3equal
                       ht3eqv ht3eq ht3string= ht3string-ci= ht3fx=))
            (list hash hash hash hash hash
                  string-hash string-ci-hash values))
    (fail 'hash-table-hash-function:1))

(or (equal? (map (lambda (ht)
                   (hash-table-ref ht 'cee))
                 (test-tables-general&nonempty))
            '((13) (13) (13) (13) (13) (13) (13)))
    (fail 'hash-table-ref:1))

(or (equal? (map (lambda (ht)
                   (hash-table-ref ht 47.8))
                 (list ht4equal ht5equal ht6equal ht5eqv ht6eqv))
            '((14) (14) (14) (14) (14)))
    (fail 'hash-table-ref:2))

(or (equal? (map (lambda (ht)
                   (hash-table-ref ht "cee" (lambda () #f)))
                 (append (test-tables-general&nonempty)
                         (list ht6string= ht6string-ci=)))
            '(#f #f #f #f #f #f #f (13) (13)))
    (fail 'hash-table-ref:3))

(or (equal? (map (lambda (ht)
                   (hash-table-ref ht "CeE" (lambda () 99)))
                 (append (test-tables-general&nonempty)
                         (list ht6string= ht6string-ci=)))
            '(99 99 99 99 99 99 99 99 (13)))
    (fail 'hash-table-ref:4))

(or (equal? (map (lambda (ht)
                   (hash-table-ref/default ht "CeE" 97))
                 (append (test-tables-general&nonempty)
                         (list ht6string= ht6string-ci=)))
            '(97 97 97 97 97 97 97 97 (13)))
    (fail 'hash-table-ref:5))

(for-each (lambda (ht) (hash-table-set! ht "cee" 'see))
          (append (test-tables-general&nonempty)
                  (list ht6string= ht6string-ci=)))

(or (equal? (map hash-table-size
                 (append (test-tables-general&nonempty)
                         (list ht6string= ht6string-ci=)))
            '(5 5 5 5 5 5 5 4 4))
    (fail 'hash-table-set!:1))

(for-each (lambda (ht) (hash-table-delete! ht (string #\b)))
          (append (test-tables-general&nonempty)
                  (list ht6string= ht6string-ci=)))

(or (equal? (map hash-table-size
                 (append (test-tables-general&nonempty)
                         (list ht6string= ht6string-ci=)))
            '(4 4 4 5 5 5 5 3 3))
    (fail 'hash-table-delete!:1))

(or (equal? (map (lambda (ht) (hash-table-exists? ht "om"))
                 (append (test-tables-general&nonempty)
                         (list ht6string= ht6string-ci=)))
            '(#f #f #f #f #f #f #f #f #f))
    (fail 'hash-table-exists?:1))

(or (equal? (map (lambda (ht) (hash-table-exists? ht "cee"))
                 (append (test-tables-general&nonempty)
                         (list ht6string= ht6string-ci=)))
            '(#t #t #t #f #f #f #f #t #t))
    (fail 'hash-table-exists?:2))

(for-each (lambda (ht) (hash-table-update! ht 'a car))
          (test-tables-general&nonempty))

(or (equal? (map (lambda (ht) (hash-table-ref/default ht 'a #f))
                 (test-tables-general&nonempty))
            '(11 11 11 11 11 11 11))
    (fail 'hash-table-update!:1))

(or (equal? (map hash-table-size (test-tables))
            '(0 0 0 0 0 0 0 0 0 0 4 4 4 5 5 5 5 3 3 4))
    (fail 'hash-table-size:1))

;;; [esl] adding missing list-sort
(define (atom? x) (not (pair? x)))
(define (split! lst)
  (if (null? lst)
      lst
      (let loop ([hd lst] [tl (cdr lst)])
        (if (or (null? tl) (null? (cdr tl)))
            (let ([x (cdr hd)]) (set-cdr! hd '()) x)
            (loop (cdr hd) (cddr tl))))))
(define (sort! lst lss)
  (if (or (null? lst) (null? (cdr lst)))
      lst 
      (let ([lst2 (split! lst)])
        (merge! (sort! lst lss) (sort! lst2 lss) lss))))
(define (merge! lst1 lst2 lss) 
  (cond [(atom? lst1) lst2]
        [(atom? lst2) lst1]
        [(lss (car lst2) (car lst1))
         (set-cdr! lst2 (merge! lst1 (cdr lst2) lss))
         lst2]
        [else 
         (set-cdr! lst1 (merge! (cdr lst1) lst2 lss)) 
         lst1]))  
(define (list-sort less? lst)
  (sort! (list-copy lst) less?))

;;; This is slightly flaky, because hash might hash two keys
;;; to the same value.  In particular, a symbol might be hashed
;;; the same as its print string.

(define (canonical-order? x y)
  (let ((i (hash x))
        (j (hash y)))
    (or (< i j)
        (and (= i j) (symbol? x) (string? y)))))

(define (canonical-order lis)
  (list-sort canonical-order? lis))

(or (equal? (map canonical-order
                 (map hash-table-keys (test-tables)))
            (map canonical-order
                 '(() () () () () () () () () ()
                   (a cee 47.8 "cee")
                   (a cee 47.8 "cee")
                   (a cee 47.8 "cee")
                   (a "b" cee 47.8 "cee")
                   (a "b" cee 47.8 "cee")
                   (a "b" cee 47.8 "cee")
                   (a "b" cee 47.8 "cee")
                   ("a" "cee" "d")
                   ("a" "CeE" "d")
                   (101 102 103 104))))
    (fail 'hash-table-keys:1))

(or (equal? (map canonical-order
                 (map hash-table-values (test-tables)))
            (map canonical-order
                 '(() () () () () () () () () ()
                   (see 11 (13) (14))
                   (see 11 (13) (14))
                   (see 11 (13) (14))
                   (see 11 (12) (13) (14))
                   (see 11 (12) (13) (14))
                   (see 11 (12) (13) (14))
                   (see 11 (12) (13) (14))
                   (see (11) (14))
                   (see (11) (14))
                   ((201) (202) (203) (204)))))
    (fail 'hash-table-values:1))

(let ((keys '())
      (vals '()))
  (hash-table-walk ht4equal
                   (lambda (key val)
                     (set! keys (cons key keys))
                     (set! vals (cons val vals))))
  (or (and (equal? (canonical-order keys)
                   (canonical-order (hash-table-keys ht4equal)))
           (equal? (canonical-order vals)
                   (canonical-order (hash-table-values ht4equal))))
      (fail 'hash-table-walk:1)))

(or (and (equal? (canonical-order
                  (hash-table-fold ht4equal
                                   (lambda (key val x) (cons key x))
                                   '()))
                 (canonical-order (hash-table-keys ht4equal)))
         (equal? (canonical-order
                  (hash-table-fold ht4equal
                                   (lambda (key val x) (cons val x))
                                   '()))
                 (canonical-order (hash-table-values ht4equal))))
    (fail 'hash-table-fold:1))

;[esl]+ hash on structures that contain cycles
;
; hash walks pairs and vectors, so anything cyclic used to run until the stack
; overflowed.  The walk is depth-limited now, and these are the shapes that
; used to fall over; what the values are does not matter, only that they come.

(define (make-cyclic-cdr) (let ((x (list 1 2))) (set-cdr! (cdr x) x) x))
(define (make-cyclic-car) (let ((x (list 'a))) (set-car! x x) x))
(define (make-cyclic-vector) (let ((v (vector 1 #f))) (vector-set! v 1 v) v))
(define (make-mixed-cycle)
  (let* ((v (vector 2 #f)) (x (list 1 v))) (vector-set! v 1 x) x))
(define (make-deep n)
  (let loop ((n n) (x '())) (if (= n 0) x (loop (- n 1) (list x)))))

(define (hashes? obj) (exact-integer? (hash obj)))
(define (hashes-within? obj bound)
  (let ((h (hash obj bound)))
    (and (exact-integer? h) (>= h 0) (< h bound))))

(or (hashes? (make-cyclic-cdr)) (fail 'hash:cyclic-cdr))
(or (hashes? (make-cyclic-car)) (fail 'hash:cyclic-car))
(or (hashes? (make-cyclic-vector)) (fail 'hash:cyclic-vector))
(or (hashes? (make-mixed-cycle)) (fail 'hash:cycle-through-a-vector))
(or (hashes? (make-deep 500)) (fail 'hash:deeply-nested))

(or (hashes-within? (make-cyclic-cdr) 97) (fail 'hash:cyclic-bounded))
(or (hashes-within? (make-deep 500) 97) (fail 'hash:deep-bounded))

; equal structures still hash alike, cyclic or not
(or (= (hash '(1 (2 3) #(4 5))) (hash (list 1 (list 2 3) (vector 4 5))))
    (fail 'hash:equal-structures-agree))
(or (= (hash (make-cyclic-cdr)) (hash (make-cyclic-cdr)))
    (fail 'hash:equal-cycles-agree))

; and a cyclic key can be put in a table and found again
(let ((ht (make-hash-table equal?))
      (key (make-cyclic-cdr)))
  (hash-table-set! ht key 'found)
  (or (eq? 'found (hash-table-ref/default ht key 'missing))
      (fail 'hash:cyclic-key-in-a-table)))


; Not yet tested:
;
; hash-table->alist
; hash-table-copy
; hash-table-merge!
;
; string-hash
; string-ci-hash
; hash-by-identity

; procedures as keys
(let ((h (make-hash-table eq?)))
  (hash-table-set! h car 1)
  (hash-table-set! h cdr 2)
  (or (equal? (list (hash-table-ref/default h car 0) (hash-table-ref/default h cdr 0)
                    (hash-table-ref/default h cons 0))
              '(1 2 0))
      (fail 'procedure-keys)))

; hashing has to end soon, whatever is shared
(or (let loop ((i 0) (x '()))
      (if (= i 100) (exact-integer? (hash x)) (loop (+ i 1) (cons x x))))
    (fail 'hash:shared))

; string-ci-hash goes with string-ci=?, also for the two small sigmas
(cond-expand
  (full-unicode
    (let ((s1 (utf8->string (bytevector #xcf #x82))) (s2 (utf8->string (bytevector #xcf #x83)))
          (h (make-hash-table string-ci=?)))
      (hash-table-set! h s1 'found)
      (or (and (string-ci=? s1 s2) (= (string-ci-hash s1) (string-ci-hash s2))
               (eq? (hash-table-ref/default h s2 #f) 'found))
          (fail 'string-ci-hash:sigma))))
  (else))

;[cco] tables for eq? and eqv? find keys of all kinds, also if they move or change
(define (collect! n) (do ((i 0 (+ i 1))) ((= i n)) (make-vector 10000 0)))
(define (numbers n) (let loop ((i n) (l '())) (if (= i 0) l (loop (- i 1) (cons i l)))))
(define (make-keys)
  (append (map list (numbers 100)) (map number->string (numbers 100))
          (map (lambda (i) (lambda () i)) (numbers 100)) (numbers 100)
          (map (lambda (i) (+ i 0.5)) (numbers 100))))
(for-each
  (lambda (eq)
    (define h (make-hash-table eq))
    (define keys (make-keys))
    (define (all? h)
      (let loop ((l keys) (i 0))
        (or (null? l)
            (and (eqv? (hash-table-ref/default h (car l) #f) i) (loop (cdr l) (+ i 1))))))
    (let loop ((l keys) (i 0))
      (when (pair? l) (hash-table-set! h (car l) i) (loop (cdr l) (+ i 1))))
    (or (and (= (hash-table-size h) 500) (all? h)) (fail 'moving:1 eq))
    (collect! 1000)
    (or (and (not (hash-table-exists? h (list 1))) (all? h)) (fail 'moving:2 eq))
    (set-car! (car keys) 'changed)
    (or (all? h) (fail 'moving:3 eq))
    (let ((copy (hash-table-copy h)) (n 0) (sum 0))
      (hash-table-walk h ; searches in the process are ok
        (lambda (k v)
          (if (= (modulo n 100) 0) (collect! 300))
          (set! n (+ n 1))
          (set! sum (+ sum v))
          (or (and (eqv? (hash-table-ref h k) v) (not (hash-table-exists? h (list v))))
              (fail 'moving:4 k))))
      (or (and (= n 500) (= sum 124750)) (fail 'moving:5 (list eq n sum)))
      (collect! 300)
      (for-each (lambda (k) (hash-table-delete! h k)) keys)
      (or (and (= (hash-table-size h) 0) (null? (hash-table->alist h))) (fail 'moving:6 eq))
      (or (and (= (hash-table-size copy) 500) (all? copy)) (fail 'moving:7 eq))
      (hash-table-merge! h copy)
      (or (all? h) (fail 'moving:8 eq))
      (or (and (eq? (hash-table-equivalence-function copy) eq)
               (eq? (hash-table-hash-function (hash-table-copy (make-hash-table eq hash))) hash))
          (fail 'moving:9 eq))))
  (list eq? eqv?))

; numbers that are not eq?
(let ((h (make-hash-table eqv?)))
  (hash-table-set! h (expt 10 30) 1)
  (hash-table-set! h (* (expt 10 15) (expt 10 15)) 2)
  (or (equal? (hash-table-values h) '(2)) (fail 'eqv-numbers)))

; the first association for a key counts
(or (equal? (hash-table->alist (alist->hash-table '((a . 1) (a . 2)) eq?)) '((a . 1)))
    (fail 'alist->hash-table:first))

; update! is set! with the result of the function, even if that uses the same table
(for-each
  (lambda (eq)
    (define (fill! h) (for-each (lambda (i) (hash-table-set! h (+ i 1000) i)) (numbers 300)))
    (define (result h) (list (hash-table-ref/default h 1 'none) (hash-table-size h) (length (hash-table-keys h))))
    (let ((h (make-hash-table eq)))
      (hash-table-set! h 1 'old)
      (hash-table-update! h 1 (lambda (x) (fill! h) (list x 'new)))
      (or (equal? (result h) '((old new) 301 301)) (fail 'update!:1 eq)))
    (let ((h (make-hash-table eq)))
      (hash-table-update! h 1 (lambda (x) (fill! h) (list x 'new)) (lambda () 'default))
      (or (equal? (result h) '((default new) 301 301)) (fail 'update!:2 eq)))
    (let ((h (make-hash-table eq)))
      (hash-table-update! h 1 (lambda (x) (hash-table-set! h 1 'inner) 'outer) (lambda () 0))
      (or (equal? (result h) '(outer 1 1)) (fail 'update!:3 eq))))
  (list eq? eqv? equal? =))

(writeln "Done (but these tests are incomplete).")
(exit *error-count*) ;[esl]+