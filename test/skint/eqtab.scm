(import (scheme base) (skint eqtab))
(import (only (skint hidden) %gc))

(include "test.scm")

(define (iota n) (let loop ((i (- n 1)) (l '())) (if (< i 0) l (loop (- i 1) (cons i l)))))
(define (ref tab key) (eqtab-get! tab key 'none))
(define add! eqtab-put!)
(define (sum l) (apply + (map cdr l)))

(display "\n--- entries ---\n")

(test '() (eqtab->list (make-eqtab)))
(test '(#f none) (list (eqtab-get! (make-eqtab) 'a) (eqtab-get! (make-eqtab) 'a 'none)))
(test #f (eqtab-unlink! (make-eqtab) 'a))
(test-error (make-eqtab #f -1))
(test-error (eqtab-get! '() 'a))
(test-error (eqtab-get! (vector) 'a))
(test-error (eqtab-optimize! '()))
(test-error (eqtab-move! (make-eqtab) #f))

(define t (make-eqtab))
(add! t 'a 1)
(add! t 'b 3)
(add! t 'a 2)
(test '(2 3 none) (map (lambda (k) (ref t k)) '(a b c)))
(test '(a . 2) (eqtab-unlink! t 'a))
(test '((b . 3)) (eqtab->list t))
(test '(none 3 #f) (list (ref t 'a) (ref t 'b) (eqtab-unlink! t 'a)))

(define p (make-eqtab))
(define pair (list 1))
(eqtab-put! p pair 1)
(eqtab-put! p 'b 2)
(test '(1 2) (map (lambda (k) (ref p k)) (list pair 'b)))
(set-car! pair 2)
(%gc)
(eqtab-put! p pair 3) ; the same entry, though the key has moved and its contents changed
(eqtab-put! p (list 2) 4)
(test '(3 2 3) (list (ref p pair) (ref p 'b) (length (eqtab->list p))))
(test-error (eqtab-put! '() 'a 1))

(display "\n--- keys ---\n")

;; what keys are the same: found under another copy of the key
(define (same? tab k1 k2) (add! tab k1 'found) (ref tab k2))
(test '(found found found found)
  (map (lambda (k) (same? (make-eqtab) k k)) (list '() #t (if #f #f) (eof-object))))
(test '(none none none)
  (map (lambda (k1 k2) (same? (make-eqtab #t) k1 k2))
       (list "a" (list 1) (vector 1)) (list (string #\a) (list 1) (vector 1))))
(test '(found found found none none)
  (map (lambda (k1 k2) (same? (make-eqtab #t) k1 k2))
       (list 1000 #\a 2.5 2 0.) (list (* 10 100) (integer->char 97) (/ 5. 2) 2. (- 0.))))
(test 'found (same? (make-eqtab #t) (expt 10 30) (* (expt 10 15) (expt 10 15))))
(cond-expand
  (full-numeric-tower
    (test 'found (same? (make-eqtab #t) (/ 1 3) (/ 2 6)))
    (let ((t (make-eqtab #t)) (f (make-eqtab #f))) ; put! goes by the kind of the table
      (for-each (lambda (t) (eqtab-put! t (expt 10 30) 1) (eqtab-put! t (* (expt 10 15) (expt 10 15)) 2)) (list t f))
      (test '(1 2) (map (lambda (t) (length (eqtab->list t))) (list t f))))
    (test 'none (same? (make-eqtab) (expt 10 30) (* (expt 10 15) (expt 10 15)))))
  (else))

(display "\n--- keys that move ---\n")

(define keys
  (append (map list (iota 40)) (map number->string (iota 40)) (map (lambda (i) (lambda () i)) (iota 40))
          (iota 40) (map (lambda (i) (/ i 7.)) (iota 40))))
(define (fill! tab) (for-each (lambda (k i) (add! tab k i)) keys (iota 200)) tab)
(define (all? tab) (equal? (iota 200) (map (lambda (k) (ref tab k)) keys)))

(for-each
  (lambda (make)
    (let ((tab (fill! (make))))
      (test #t (all? tab))
      (%gc)
      (test '(none #t) (let ((r (ref tab (list 1)))) (list r (all? tab))))
      (%gc)
      (test #t (all? tab))
      (set-car! (car keys) 'changed)
      (test 0 (ref tab (car keys)))
      (%gc)
      (add! tab 'new 1000) ; into a table that is out of date
      (let ((key (list 'new))) (add! tab key 2000) (test '(2000 1000) (list (ref tab key) (ref tab 'new))) (eqtab-unlink! tab key))
      (test 1000 (cdr (eqtab-unlink! tab 'new)))
      (test #t (all? tab))
      (test 19900 (sum (eqtab->list tab)))
      (%gc)
      (for-each (lambda (k) (eqtab-unlink! tab k)) keys)
      (test '() (eqtab->list tab))))
  (list make-eqtab (lambda () (make-eqtab #t)) (lambda () (make-eqtab #f 1)) (lambda () (make-eqtab #t 1000))))

(display "\n--- moving ---\n")

(let ((old (fill! (make-eqtab))) (new (make-eqtab #f 200)))
  (%gc)
  (eqtab-move! old new)
  (test '() (eqtab->list old))
  (test #t (all? new))
  (test 200 (length (eqtab->list new))))

;; into a table that has entries, and is out of date
(let ((to (fill! (make-eqtab))) (from (make-eqtab)) (key (list 'x)))
  (add! from 'symbol 1)
  (%gc)
  (eqtab-move! from to)
  (test '(#t 1) (let ((a (all? to))) (list a (ref to 'symbol))))
  (add! from key 2)
  (%gc)
  (eqtab-move! from to)
  (test '(#t 1 2) (let ((a (all? to))) (list a (ref to 'symbol) (ref to key))))
  (test 202 (length (eqtab->list to))))

(display "\n--- copies ---\n")

(for-each
  (lambda (old?) ; a copy of a table that is out of date, or not
    (let* ((tab (fill! (make-eqtab))) (copy (begin (if old? (%gc)) (eqtab-copy tab))) (l (eqtab->list tab)))
      (test '(#t #t) (let* ((a (all? copy)) (b (all? tab))) (list a b)))
      (for-each (lambda (k) (eqtab-put! tab k 'x)) keys)
      (test #t (all? copy))
      (test 19900 (sum l)) ; nor does the list change
      (for-each (lambda (p) (set-car! p #f) (set-cdr! p #f)) l)
      (for-each (lambda (k) (eqtab-unlink! tab k)) keys)
      (%gc)
      (test '(#t 0) (let* ((a (all? copy)) (b (length (eqtab->list tab)))) (list a b)))))
  '(#f #t))
(test 1 (let* ((a (make-eqtab #t)) (b (eqtab-copy a))) (eqtab-put! b 1.5 1) (eqtab-get! b (/ 3. 2))))

(display "\n--- growing ---\n")

(let* ((tab (make-eqtab)) (same (eqtab-optimize! tab)))
  (test #t (eq? tab same))
  (add! tab 'a 1)
  (test #t (eq? tab (eqtab-optimize! tab))))
(for-each
  (lambda (size)
    ;; the second call comes before any search, as rehashing changes the number of buckets in use
    (let* ((tab (fill! (make-eqtab #t size))) (new (begin (%gc) (eqtab-optimize! tab))) (again (eqtab-optimize! new)))
      (test '(#f #t 200 0 #t)
        (let ((a (all? new)))
          (list (eq? tab new) a (length (eqtab->list new)) (length (eqtab->list tab))
                (eq? new again))))
      (test #t (< 200 (vector-length new) 1700))
      (eqtab-put! new (expt 10 30) 1)
      (test 1 (eqtab-get! new (* (expt 10 15) (expt 10 15))))))
  '(1 17 100))

;; the variant that leaves its argument as it was
(let ((tab (make-eqtab))) (add! tab 'a 1) (test #t (eq? tab (eqtab-optimize tab))))
(for-each
  (lambda (old?)
    (let* ((tab (fill! (make-eqtab #t))) (before (begin (if old? (%gc)) (vector-map (lambda (x) x) tab)))
           (new (eqtab-optimize tab)) (again (eqtab-optimize new)))
      (test '(#f #t #t) (list (eq? tab new) (eq? new again) (equal? (vector->list before) (vector->list tab))))
      (test '(#t #t) (let* ((a (all? new)) (b (all? tab))) (list a b)))
      (for-each (lambda (k) (eqtab-put! new k 'x)) keys)
      (test #t (all? tab))
      (for-each (lambda (k) (eqtab-unlink! tab k)) keys)
      (%gc)
      (test '(x 200 0) (let ((a (ref new (car keys)))) (list a (length (eqtab->list new)) (length (eqtab->list tab)))))))
  '(#f #t))

;; a bucket with something else in it is a mistake, but it is survived
(let ((tab (vector #f #f '(1 2 3))))
  (test '(#f #f) (let* ((a (eqtab-get! tab 1)) (b (begin (eqtab-move! tab tab) (eqtab-get! tab 'a)))) (list a b))))

(test-end)
