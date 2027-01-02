;;; Tests for SRFI 269 [cco]

(import (except (scheme base) define-values) (scheme write)
        (rename (srfi 269) (test t:test) (metadata meta) (is check)))
(import (srfi 269 runner))
(include "test.scm")

(test-begin "srfi-269")

(define (key k alist) (cdr (assq k alist)))
(define (keys alist) (map car alist))

;; a runner that keeps the messages, and does what f says
(define log '())
(define (logger f) (lambda (message) (set! log (append log (list message))) (f message)))
(define-syntax logged
  (syntax-rules ()
    ((_ f body ...)
     (begin (set! log '())
            (parameterize ((current-test-runner (logger f))) body ...)
            log))))
(define (nothing message) 'result)

;;; Runner

(define (run what) ((current-test-runner) what))
(test-error (set-default-test-runner! 'runner))
(define (r1 m) (list 1 m))
(define (r2 m) (list 2 m))
(define (r3 m) (list 3 m))
(test '(#t #t (2 m)) ; the result is the previous one
  (let* ((old (set-default-test-runner! r1)) (previous (set-default-test-runner! r2)) (v (run 'm)))
    (set-default-test-runner! old)
    (list (eq? old simple-test-runner) (eq? previous r1) v)))
(test '((1 a) (3 b) (3 c) (2 d)) ; set inside of parameterize, it is for the outside
  (let* ((old (set-default-test-runner! r1)) (a (run 'a))
         (l (parameterize ((current-test-runner r3))
              (let ((b (run 'b))) (set-default-test-runner! r2) (list b (run 'c)))))
         (d (run 'd)))
    (set-default-test-runner! old)
    (cons a (append l (list d)))))

;;; Assertions

(define m (car (logged nothing (check (= 4 (+ 2 2))))))
(test '(type assertion) (keys m))
(test 'runner/run-assertion (key 'type m))
(test '((assertion/body-thunk assertion/body assertion/context) (= 4 (+ 2 2)) () #t)
  (let ((a (key 'assertion m)))
    (list (keys a) (key 'assertion/body a) (key 'assertion/context a) ((key 'assertion/body-thunk a)))))
(test '("about" 42)
  (let ((a (key 'assertion (car (logged nothing (check 42 (string-append "ab" "out")))))))
    (list (key 'assertion/description a) ((key 'assertion/body-thunk a)))))
(test-error (check 1 'not-a-string))
(test 'result (parameterize ((current-test-runner nothing)) (check #f)))

;;; Contexts

(define n 0)
(test '(("a" "b") ("a") () 1)
  (let ((l (logged nothing
             (testing (begin (set! n (+ n 1)) "a") (define x 1) (testing "b" (check x)) (check x))
             (check 1))))
    (append (map (lambda (m) (key 'assertion/context (key 'assertion m))) l) (list n))))
(test '(1 2) (call-with-values (lambda () (testing "a" (values 1 2))) list))
(test-error (testing 'a 1))

;; the context is back when the body is evaluated later
(test '(("arithmetic") ("arithmetic"))
  (let ((l (logged nothing (testing "arithmetic" (check (= 7 (check (+ 3 4))))))))
    (map (lambda (m) (key 'assertion/context (key 'assertion m)))
         (append l (logged (lambda (m) 7) ((key 'assertion/body-thunk (key 'assertion (car l)))))))))

;;; Tests

(define t1 (car (logged nothing (t:test "one" () 1 2))))
(test '((type test load/metadata) runner/load-test) (list (keys t1) (key 'type t1)))
(test '((test/body-procedure test/description test/metadata) "one" () 2 #t)
  (let ((t (key 'test t1)))
    (list (keys t) (key 'test/description t) (key 'test/metadata t) ((key 'test/body-procedure t) 'c) (test? t))))
(test '(((slow . #t)) ((db . 1)))
  (let ((t (key 'test (car (logged nothing (t:test "two" (ctx) (meta (list (cons 'slow #t))) (define c ctx) c))))))
    (list (key 'test/metadata t) ((key 'test/body-procedure t) '((db . 1))))))
(test '(1 2) ; the body is evaluated each time, and the metadata once
  (let* ((count 0) (t (key 'test (car (logged nothing (t:test "x" () (meta (begin (set! count (+ count 1)) '())) (check 1))))))
         (p (key 'test/body-procedure t)))
    (list count (length (logged nothing (p '()) (p '()))))))
(test #t (procedure? (key 'test/body-procedure (key 'test (car (logged nothing (t:test "empty" ())))))))

(define loader (test-loader "later" () (meta '((a . 1))) (check #t)))
(test '(0 (type test load/metadata) () ((b . 2)) ((a . 1)) #t)
  (let ((l0 (logged nothing #t)) (l1 (logged nothing (loader))) (l2 (logged nothing (loader '((b . 2))))))
    (list (length l0) (keys (car l1)) (key 'load/metadata (car l1)) (key 'load/metadata (car l2))
          (key 'test/metadata (key 'test (car l2)))
          (eq? (key 'test (car l1)) (key 'test (car l2))))))

;;; Suites

(define s1 (car (logged nothing (suite "s" (meta '((k . v))) (t:test "one" () 1) (suite "inner")))))
(test '((type suite load/metadata) runner/load-suite) (list (keys s1) (key 'type s1)))
(test '((suite/body-thunk suite/description suite/metadata) "s" ((k . v)) #t #f)
  (let ((s (key 'suite s1))) (list (keys s) (key 'suite/description s) (key 'suite/metadata s) (suite? s) (test? s))))
(test '(runner/load-test runner/load-suite)
  (map (lambda (m) (key 'type m)) (logged nothing ((key 'suite/body-thunk (key 'suite s1))))))

(define-suite (my-suite) (t:test "one" () (check 1)))
(define-suite (my-suite-2) (meta '((a . 1))) (t:test "one" () (check 1)))
(test '("my-suite" () "my-suite-2" ((a . 1)) ((b . 2)))
  (let ((l (append (logged nothing (my-suite)) (logged nothing (my-suite-2 '((b . 2)))))))
    (append (apply append (map (lambda (m) (let ((s (key 'suite m))) (list (key 'suite/description s) (key 'suite/metadata s)))) l))
            (list (key 'load/metadata (cadr l))))))
(test '(#t #t #f #f #f)
  (map suite-loader? (list my-suite (suite-loader "x" 1) loader (lambda () 1) 1)))

(test '(#f #f #f #t) (map test? (list 1 '(1 2) '((test/description . "a")) '((x . 1) (test/description . "a") (test/body-procedure . 1)))))
(test '(#f #f) (map suite? (list '() '(a . b))))

;;; The simple runner

(define (report thunk)
  (let ((port (open-output-string)))
    (parameterize ((current-output-port port)) (thunk))
    (get-output-string port)))

(test '(7 #f 0) (let* ((old (test-failures)) (v (check (+ 3 4))) (s (report (lambda () (check (= 7 (check (+ 3 4))))))))
                  (list v (not (string=? s "")) (- (test-failures) old))))
(test "FAIL (= 1 2) => false\n" (report (lambda () (check (= 1 2)))))
(test "FAIL s: t: ctx: why: #f => false\nFAIL s: u: error: bad 1\ns: 2 passed, 2 failed\n"
  (report (lambda ()
            (suite "s"
              (t:test "t" () (check 1) (testing "ctx" (check #f "why")) (check 2))
              (t:test "u" () (raise-continuable (guard (e (#t e)) (error "bad" 1))) (check 3)))
            )))
(test "FAIL t: (error \"no\" (quote x)) => error: no x\nt: 1 passed, 1 failed\n"
  (report (lambda () (t:test "t" () (check (error "no" 'x)) (check 1)))))
(test 4 (test-failures))
(test-error (suite "s" (check 1)))
(test "FAIL t: error: test or suite inside a test \"u\"\nt: 0 passed, 1 failed\n"
  (report (lambda () (t:test "t" () (t:test "u" () 1)))))

(test-end)
