;;
;; Tests of thread switching (OPT_THREADS); (srfi 18) has its own in test/srfi/18.scm
;;

(import (skint) (srfi 18))
(import (only (skint hidden) %set-quantum! %set-preempt-handler! %system %command-line
  file-resolve-relative-to-current))

(define *tests-run* 0)
(define *tests-passed* 0)

(define-syntax test
  (syntax-rules ()
    [(_ expect expr)
     (let ([res expr])
       (set! *tests-run* (+ *tests-run* 1))
       (write *tests-run*) (display ". ") (write 'expr)
       (cond [(equal? res expect)
              (set! *tests-passed* (+ *tests-passed* 1))
              (display " .......... [PASS]\n")]
             [else
              (display " .......... [FAIL]\n")
              (display "********** expected ") (write expect)
              (display " but got ") (write res) (newline)]))]))

(define (spawn thunk) (thread-start! (make-thread thunk)))
(define (join-all . thunks) (map thread-join! (map spawn thunks)))
(define-syntax caught
  (syntax-rules () [(_ x) (guard (e [#t e]) (list x))]))

; work of several kinds; the results must not depend on where it is interrupted

(define (fib n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))
(define (deep n) (if (= n 0) 0 (+ 1 (deep (- n 1)))))

(define (make-garbage n) ; the collector runs while threads are suspended
  (let loop ([i 0] [l '()])
    (if (= i n)
        (length l)
        (loop (+ i 1) (cons (make-vector 100 i) (if (= (modulo i 50) 0) '() l))))))

(define (escapes n)
  (let loop ([i 0] [s 0])
    (if (= i n) s
        (loop (+ i 1)
          (+ s (call/cc (lambda (k) (for-each (lambda (x) (when (= x 2) (k x))) '(1 2 3)))))))))

(define (winders n)
  (let ([l 0])
    (do ([i 0 (+ i 1)]) [(= i n) l]
      (guard (e [#t (set! l (+ l 1))])
        (dynamic-wind (lambda () (set! l (+ l 1)))
                      (lambda () (raise 'x))
                      (lambda () (set! l (+ l 1))))))))

(define p (make-parameter 0))
(define (nested n) (if (= n 0) (p) (+ (p) (parameterize ([p n]) (nested (- n 1))))))
(define (failures n)
  (let loop ([i 0] [s 0])
    (if (= i n) s
        (loop (+ i 1) (+ s (guard (e [#t 1]) (vector-ref (vector 1) 5)))))))
(define (iota n) (let loop ([i n] [l (quote ())]) (if (= i 0) l (loop (- i 1) (cons (- i 1) l)))))
(define (many-values)
  (call-with-values (lambda () (apply values (iota 20))) +))
(define (big-apply) (apply + (iota 100)))
(define (strings n)
  (let ([o (open-output-string)])
    (parameterize ([current-output-port o])
      (do ([i 0 (+ i 1)]) [(= i n)] (write i)))
    (string-length (get-output-string o))))

(define (work)
  (list (fib 12) (deep 300) (make-garbage 200) (escapes 20) (winders 20) (nested 20) (failures 20)
        (many-values) (big-apply) (strings 50)))

(define expected (work))

(for-each
  (lambda (quantum)
    (%set-quantum! quantum)
    (test (list expected expected expected) (join-all work work work))
    (test 0 (p)))
  '(1 2 3 5 11 97 1000 10000))

(test '(60000 60000) ; deep recursion in two threads
  (begin (%set-quantum! 10000) (join-all (lambda () (deep 60000)) (lambda () (deep 60000)))))
(test '(1 1)           ; and too deep
  (join-all (lambda () (failures 1)) (lambda () (guard (e [#t 1]) (let f () (+ 1 (f)))))))

; every kind of true parameter keeps the values of a thread

(define pc (make-parameter 0 (lambda (x) (* x 2))))

(define (keeps v)
  (lambda ()
    (let ([in (open-input-string "")] [out (open-output-string)] [err (open-output-string)])
      (define (mine?)
        (and (eqv? (p) v) (eqv? (pc) (* v 2)) (eq? (current-input-port) in)
             (eq? (current-output-port) out) (eq? (current-error-port) err)))
      (parameterize ([p v] [pc v] [current-input-port in] [current-output-port out]
                     [current-error-port err])
        (let loop ([i 0])
          (cond [(= i 50) v]
                [(begin (fib 5) (thread-yield!) (mine?)) (loop (+ i 1))]
                [else 'wrong]))))))

(define in0 (current-input-port))
(define out0 (current-output-port))
(define err0 (current-error-port))
(for-each
  (lambda (quantum)
    (%set-quantum! quantum)
    (test '(1 2 3) (join-all (keeps 1) (keeps 2) (keeps 3)))
    (test '(0 0) (let* ([x (p)] [y (pc)]) (list x y)))
    (test #t (and (eq? (current-input-port) in0) (eq? (current-output-port) out0)
                  (eq? (current-error-port) err0))))
  '(1 7 50 10000))

(test '(8 4) ; a value set in a thread stays there, and goes through the converter
  (join-all (lambda () (parameterize ([pc 1]) (pc 4) (thread-yield!) (fib 10) (pc)))
            (lambda () (parameterize ([pc 2]) (thread-yield!) (fib 10) (pc)))))

; other procedures that follow the protocol of parameters are called when a
; binding is entered and left, and never by the scheduler; new threads do not
; inherit such bindings, they see the change like all the others

(define q-calls '())
(define q-state 0)
(define q
  (case-lambda
    [() (set! q-calls (cons 'get q-calls)) q-state]
    [(x) (q x #t)]
    [(x set?)
     (when set? (set! q-calls (cons x q-calls)) (set! q-state x))
     x]))

(test '((1 1) 0 (0 1 get))
  (let* ([seen (join-all
                 (lambda ()
                   (parameterize ([q 1])
                     (let ([t (spawn (lambda () (thread-yield!) q-state))])
                       (fib 15) (thread-yield!) (thread-sleep! 0.01)
                       (list q-state (thread-join! t))))))])
    (list (car seen) q-state q-calls)))

(define cwd (current-directory))
(test '(#t #t #t)
  (let* ([m (make-mutex)]
         [t (begin (mutex-lock! m)
              (spawn (lambda ()
                (parameterize ([current-directory "test"]) (mutex-lock! m) (current-directory)))))])
    (thread-yield!)
    (let ([here (current-directory)]) 
      (mutex-unlock! m)
      (let ([there (thread-join! t)])
        (list (equal? here there) (not (equal? here cwd)) (equal? (current-directory) cwd))))))

; without a quantum threads run until they stop by themselves
(%set-quantum! 0)
(test '(3 2 1)
  (let ([l '()])
    (join-all (lambda () (fib 15) (set! l (cons 1 l)))
              (lambda () (fib 15) (set! l (cons 2 l)))
              (lambda () (fib 15) (set! l (cons 3 l))))
    l))
(%set-quantum! 10000)

; bindings that threads inherit do not pile up
(test 'done
  (let loop ([n 300])
    (if (= n 0) 'done
        (thread-join! (spawn (lambda () (parameterize ([p n]) (loop (- n 1)))))))))

(test #t (failure-object? (uncaught-exception-reason (caught (thread-join! (spawn (lambda () (%set-quantum! -1))))))))
(test #t (failure-object? (caught (%set-preempt-handler! 1))))

; the ways a program can end

(define (skint) ; the command line, up to this file
  (let loop ([l (%command-line)] [b ""])
    (if (null? (cdr l)) b (loop (cdr l) (string-append b (car l) " ")))))

(define (status name) ; the exit status of one of the cases below, run on its own
  (%system (string-append (skint) (file-resolve-relative-to-current "threads-exit.scm") " " name)))

(test 7 (status "exit"))
(test 0 (status "winders"))
(test 1 (status "terminate"))
(test 0 (status "end"))
(test 4 (status "emergency"))
(test 1 (status "uncaught"))
(test 1 (status "deadlock"))

(write *tests-passed*) (display " out of ") (write *tests-run*) (display " passed\n")
(exit (- *tests-run* *tests-passed*))
