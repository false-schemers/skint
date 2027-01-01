;;; Tests for SRFI 259; the transcript of the SRFI and some more [cco]

(import (scheme base) (srfi 229) (srfi 259)
        (only (skint) failure-object? failure-object-message failure-object-irritants))
(include "test.scm")

(test-begin "srfi-259")

(define (greet whom) (list 'hello whom))

(define-procedure-tag make-a-tagged a-tagged? a-tag)
(define-procedure-tag make-b-tagged b-tagged? b-tag)

(define greet-a (make-a-tagged 12 greet))
(define greet-a* (make-a-tagged 12 greet))
(define greet-b (make-b-tagged 34 greet))
(define greet-ab (make-b-tagged 56 greet-a))
(define greet-ab* (make-a-tagged 1234 greet-ab))

(test-group "One tag"
  (test '(#t #f #f) (map a-tagged? (list greet-a greet 'a)))
  (test 12 (a-tag greet-a))
  (test-error (a-tag greet))
  (test-error (a-tag 'a))
  (test '(hello world) (greet 'world))
  (test '(hello world) (greet-a 'world))
  (test-assert (procedure? greet-a))
  (test '(#f #f #f)
    (list (eqv? greet-a greet-a*) (eq? greet-a greet-a*) (equal? greet-a greet-a*)))
  (test '(hello world) (greet-a* 'world))
  (test-error (greet-a))
  (test-error (greet-a 1 2))
  (test #f (a-tag (make-a-tagged #f greet)))
  (test-assert (a-tagged? (make-a-tagged #f greet)))
  (test-error (make-a-tagged 1 'greet)))

(test-group "Two tags"
  (test '(#f #t) (list (a-tagged? greet-b) (b-tagged? greet-b)))
  (test 34 (b-tag greet-b))
  (test-error (a-tag greet-b))
  (test '(#t #t 12 56)
    (list (a-tagged? greet-ab) (b-tagged? greet-ab) (a-tag greet-ab) (b-tag greet-ab)))
  (test '(#t #t 1234 56)
    (list (a-tagged? greet-ab*) (b-tagged? greet-ab*) (a-tag greet-ab*) (b-tag greet-ab*)))
  (test 12 (a-tag greet-ab))
  (test #f (b-tagged? greet-a))
  (test '(hello world) (greet-ab* 'world)))

(test-group "define-procedure-tag is generative"
  (let ()
    (define (make-procedure-tag)
      (define-procedure-tag make is-a? ref)
      (values make is-a? ref))
    (define-values (make-c-tagged c-tagged? c-tag) (make-procedure-tag))
    (define-values (make-d-tagged d-tagged? d-tag) (make-procedure-tag))
    (define greet-c (make-c-tagged 'alpha greet))
    (define greet-d (make-d-tagged 'beta greet))
    (test '(#t #f #f #t)
      (list (c-tagged? greet-c) (d-tagged? greet-c) (c-tagged? greet-d) (d-tagged? greet-d)))
    (test '(alpha beta) (list (c-tag greet-c) (d-tag greet-d)))))

(test-group "The procedures of SRFI 229 give no access to the tags"
  (test #f (procedure/tag? greet-a))
  (test-error (procedure-tag greet-a))
  ;; the tag of SRFI 229 is one more tag
  (let ((f (make-a-tagged 1 (lambda/tag 2 () 3))))
    (test '(#t #t 1 2 3) (list (a-tagged? f) (procedure/tag? f) (a-tag f) (procedure-tag f) (f)))
    (test #f (a-tagged? (lambda/tag 2 () 3)))))

(test-group "Any procedure can be tagged"
  (define (tagged proc) (make-b-tagged 2 (make-a-tagged 1 proc)))
  (define (tags proc) (list (a-tag proc) (b-tag proc)))
  (define-record-type point (make-point x y) point? (x point-x) (y point-y))
  ;; built-in ones, and those with no variables, which are not copied for each use
  (test '(1 (1 2) #(1 2) 3)
    (list ((tagged car) '(1 2)) ((tagged list) 1 2) ((tagged vector) 1 2) ((tagged apply) + '(1 2))))
  (test 5 (point-x ((tagged make-point) 5 6)))
  (test #f (a-tagged? car))
  ;; parameters
  (let* ((p (make-parameter 1 (lambda (x) (* x 10)))) (q (tagged p)))
    (test '(10 (1 2) 20 10) (list (q) (tags q) (parameterize ((p 2)) (q)) (q)))
    (test 30 (parameterize ((q 3)) (p))))
  ;; continuations; they are tagged and used twice
  (test '(1 2 (1 2))
    (let* ((n 0) (k #f) (x (call/cc (lambda (c) (set! k (tagged c)) 1))))
      (set! n (+ n 1))
      (if (= n 1) (k (+ x 1)) (list (- x 1) n (tags k)))))
  (test '(1 2) (call-with-values (lambda () (call/cc (lambda (k) ((tagged k) 1 2)))) list))
  ;; one that is captured after a tagged one was called is not tagged, but can be
  (let* ((k1 #f) (k2 #f) (x (call/cc (lambda (k) (set! k1 (tagged k)) (k1 5)))))
    (call/cc (lambda (k) (set! k2 k)))
    (test '(5 #t #f) (list x (a-tagged? k1) (a-tagged? k2)))
    (test-error (a-tag k2))
    (test '(3 #f (1 2))
      (let ((k3 (make-a-tagged 3 k2))) (list (a-tag k3) (b-tagged? k3) (tags k1)))))
  ;; with dynamic-wind and parameterize
  (let ((p (make-parameter 0)) (log '()))
    (define (note x) (set! log (cons (list x (p)) log)))
    (let ((k #f) (n 0))
      (dynamic-wind
        (lambda () (note 'in))
        (lambda ()
          (parameterize ((p 1))
            (note (call/cc (lambda (c) (set! k (tagged c)) 'first)))))
        (lambda () (note 'out)))
      (set! n (+ n 1))
      (if (= n 1) (k 'again)))
    (test '((in 0) (first 1) (out 0) (in 0) (again 1) (out 0)) (reverse log)))
  ;; a loop where each turn captures, tags and calls a continuation runs in constant
  ;; space: it is long enough to run out of stack otherwise
  (test 500000
    (let loop ((n 0))
      (if (= n 500000)
          n
          (loop (call/cc (lambda (k) ((make-a-tagged n k) (+ n 1))))))))
  ;; a tagged continuation is still one to the system: call-with-values does not
  ;; have to return to call it, so this loop is in constant space as well
  (test '(1 2)
    (call-with-values
      (lambda ()
        (call/cc
          (lambda (k)
            (let ((k (tagged k)))
              (let loop ((n 0))
                (if (= n 500000)
                    (values 1 2)
                    (call-with-values (lambda () (loop (+ n 1))) k)))))))
      list))
  ;; an error that SKINT raises looks like a continuation
  (let* ((e (guard (x (#t x)) (car 1))) (f (tagged e)))
    (test '((1 2) #f) (list (tags f) (a-tagged? e)))
    (test #t (equal? (list (failure-object? e) (failure-object-message e) (failure-object-irritants e))
                     (list (failure-object? f) (failure-object-message f) (failure-object-irritants f)))))
  ;; variables are shared with the untagged procedure
  (let* ((n 0) (f (lambda () (set! n (+ n 1)) n)) (g (tagged f)))
    (test '(1 2 3 3) (let* ((a (f)) (b (g)) (c (f))) (list a b c n))))
  ;; many variables
  (let* ((f ((lambda l (apply (lambda (a b c d e f g h i j k l m n o p q r s t u v w x y z a1 b1 c1 d1 e1 f1)
                                (lambda () (list a b c d e f g h i j k l m n o p q r s t u v w x y z a1 b1 c1 d1 e1 f1)))
                              l))
             1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32))
         (g (tagged f)))
    (test #t (equal? (f) (g)))
    (test '(1 2 32) (append (tags g) (list (length (g)))))))

(test-group "The object system of the SRFI"
  (define-procedure-tag make-object object? object-vtable)
  (define-syntax object
    (syntax-rules ()
      ((_ proc-expr ((operation . formals) body_0 body_1 ...) ...)
       (make-object
         (lambda (op)
           (cond ((eqv? op operation) (lambda formals body_0 body_1 ...)) ...
                 (else #f)))
         (or proc-expr (lambda ignored (error "object not callable")))))))
  (define (make-operation default)
    (letrec ((op (make-object (lambda (op) #f)
                   (lambda (obj . args)
                     (let ((method (and (object? obj) ((object-vtable obj) op))))
                       (if method (apply method obj args) (apply default obj args)))))))
      op))
  (define area (make-operation (lambda (obj) 'none)))
  (define scale (make-operation (lambda (obj k) 'none)))
  (define (square a)
    (object #f ((area self) (* a a)) ((scale self k) (square (* a k)))))
  (test 9 (area (square 3)))
  (test 36 (area (scale (square 3) 2)))
  (test 'none (area 1))
  (test-error ((square 3))))

(test-end)
