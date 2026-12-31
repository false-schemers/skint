; ways to end a program with threads, one for each name; run by test-threads.scm

(import (skint) (srfi 18))

(define (spawn thunk) (thread-start! (make-thread thunk)))
(define (forever) (let loop () (loop)))
(define primordial (current-thread))
(define log '())
(define (note x) (set! log (cons x log)))

(case (string->symbol (cadr (command-line)))
  [(exit) (spawn (lambda () (exit 7))) (forever)]
  [(winders) ; those of the thread run first, then those of the primordial thread
   (dynamic-wind
     void
     (lambda ()
       (spawn (lambda ()
         (dynamic-wind void (lambda () (exit 9)) (lambda () (note 'thread)))))
       (thread-sleep! 60))
     (lambda () 
       (note 'primordial)
       (emergency-exit (equal? log '(primordial thread)))))]
  [(terminate) (spawn (lambda () (thread-terminate! primordial))) (forever)]
  [(end) (spawn forever)]
  [(emergency) (spawn (lambda () (emergency-exit 4))) (forever)]
  [(uncaught) (thread-join! (spawn (lambda () (raise 'expected))))]
  [(deadlock) (let ([m (make-mutex)]) (mutex-lock! m) (mutex-lock! m))]
  [else (exit 100)])
