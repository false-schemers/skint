(define-library (srfi 18)
  ; needs a Skint built with OPT_THREADS; lib/mask.slm hides it from the others [cco]
  (import (scheme base) (scheme case-lambda) (only (skint) exit unbox set-box!)
    (only (skint hidden)
      current-exception-handler %set-exit! closure-ref
      %current-output-port-parameter %current-input-port-parameter
      %current-error-port-parameter %current-failure-handler-parameter
      %param-bindings %set-param-bindings!
      %set-preempt-handler! %set-quantum! %thread-launch %thread-resume
      %sleep-ms %microtime))
  (export
    current-thread thread? make-thread thread-name thread-specific thread-specific-set!
    thread-start! thread-yield! thread-sleep! thread-terminate! thread-join!
    mutex? make-mutex mutex-name mutex-specific mutex-specific-set! mutex-state
    mutex-lock! mutex-unlock!
    condition-variable? make-condition-variable condition-variable-name
    condition-variable-specific condition-variable-specific-set!
    condition-variable-signal! condition-variable-broadcast!
    current-time time? time->seconds seconds->time
    current-exception-handler with-exception-handler raise
    join-timeout-exception? abandoned-mutex-exception? terminated-thread-exception?
    uncaught-exception? uncaught-exception-reason)

(begin

; Threads take turns on one processor. A thread runs until it blocks, yields, or
; has made as many calls as the quantum allows; the vm then calls the handler set
; below. A thread that is not running is a continuation, its parameter bindings,
; and a place in some queue. Runnable threads run in the order they became
; runnable, and threads waiting for one object get it in the order they came.
; See doc/internals/notes.md [51]


; queues

(define-record-type <queue>
  (new-queue head tail)
  queue?
  (head queue-head queue-head-set!)
  (tail queue-tail queue-tail-set!))

(define (make-queue) (new-queue '() '()))
(define (queue-empty? q) (null? (queue-head q)))
(define (queue-first q) (car (queue-head q)))

(define (queue-put! q x)
  (let ([p (list x)])
    (if (queue-empty? q) (queue-head-set! q p) (set-cdr! (queue-tail q) p))
    (queue-tail-set! q p)))

(define (queue-remove! q x)
  (if (and (pair? (queue-head q)) (eq? (queue-first q) x))
      (begin
        (queue-head-set! q (cdr (queue-head q)))
        (when (queue-empty? q) (queue-tail-set! q '()))) ; let go of x
      (let loop ([p (queue-head q)])
        (cond [(or (null? p) (null? (cdr p)))]
              [(eq? (cadr p) x)
               (when (eq? (cdr p) (queue-tail q)) (queue-tail-set! q p))
               (set-cdr! p (cddr p))]
              [else (loop (cdr p))]))))


; objects

(define-record-type <thread>
  (create-thread name state thunk bindings joiners mutexes) ; the rest are #f
  thread?
  (name thread-name)
  (specific thread-specific thread-specific-set!)
  (state th-state th-state-set!)              ; new, live, dead
  (thunk th-thunk th-thunk-set!)
  (bindings th-bindings th-bindings-set!)     ; while not running
  (k th-k th-k-set!)                          ; where to go on, #f if not started
  (escape th-escape th-escape-set!)           ; the initial continuation
  (action th-action th-action-set!)           ; thunk to call when it goes on, or #f
  (result th-result th-result-set!)
  (exception th-exception th-exception-set!)
  (joiners th-joiners)
  (mutexes th-mutexes th-mutexes-set!)        ; the ones it owns
  (queue th-queue th-queue-set!)              ; the one it waits in, or #f
  (until th-until th-until-set!)              ; when to stop waiting, or #f
  (value th-value th-value-set!)              ; what the wait gave; #f: timeout
  (owner th-owner th-owner-set!))             ; for the mutex it waits for

(define-record-type <mutex>
  (new-mutex name specific state waiters)
  mutex?
  (name mutex-name)
  (specific mutex-specific mutex-specific-set!)
  (state mutex-state mutex-state-set!)
  (waiters mutex-waiters))

(define-record-type <condition-variable>
  (new-condition-variable name specific waiters)
  condition-variable?
  (name condition-variable-name)
  (specific condition-variable-specific condition-variable-specific-set!)
  (waiters condition-variable-waiters))

(define-record-type <time>
  (seconds->time seconds)
  time?
  (seconds time->seconds))

(define-record-type <join-timeout-exception>
  (make-join-timeout-exception) join-timeout-exception?)

(define-record-type <abandoned-mutex-exception>
  (make-abandoned-mutex-exception) abandoned-mutex-exception?)

(define-record-type <terminated-thread-exception>
  (make-terminated-thread-exception) terminated-thread-exception?)

(define-record-type <uncaught-exception>
  (make-uncaught-exception reason) uncaught-exception?
  (reason uncaught-exception-reason))


; time

(define (now) (/ (%microtime) 1000000.0))
(define (current-time) (seconds->time (now)))

(define (timeout->seconds x)
  (cond [(not x) #f]
        [(time? x) (time->seconds x)]
        [(real? x) (+ (now) x)]
        [else (error "invalid timeout" x)]))


; scheduler; its procedures expect locked to be set, which keeps the running
; thread from being interrupted, and switch! clears it when it returns

(define locked #f)
(define primordial (create-thread 'primordial 'live #f '() (make-queue) '()))
(define current primordial)
(define runnable (make-queue))
(define sleepers '()) ; threads waiting with a timeout, the earliest first

(define (current-thread) current)

; A parameter keeps the value of the running thread; for the others each binding
; keeps the value it has in the thread, and gets back the one it hides. This is
; for true parameters only: those that make-parameter makes, whose value is in a
; box, and those that keep it in a register of the vm. Exchanging it runs no
; code of the program. Any other procedure can be used as a parameter too, but
; it may do anything to anything, as winders may, and is left alone as they are

(define (closure-code p) (closure-ref p 0))
(define parameter-code (closure-code (make-parameter #f)))
(define parameter/converter-code (closure-code (make-parameter #f (lambda (x) x))))

(define (parameter-box p) ; its first clause is the getter, and has nothing else
  (let ([code (closure-code p)])
    (and (or (eq? code parameter-code) (eq? code parameter/converter-code))
         (closure-ref (closure-ref p 1) 1))))

(define register-parameters
  (list %current-output-port-parameter %current-input-port-parameter
        %current-error-port-parameter %current-failure-handler-parameter))

(define (swap-binding! b)
  (let* ([p (car b)] [box (parameter-box p)])
    (cond [box
           (let ([value (unbox box)])
             (set-box! box (cdr b))
             (set-cdr! b value))]
          [(memq p register-parameters)
           (let ([value (p)])
             (p (cdr b) #t)
             (set-cdr! b value))])))

(define (leave-thread!)
  (for-each swap-binding! (%param-bindings))
  (th-bindings-set! current (%param-bindings))
  (%set-param-bindings! '()))

; no calls after unlocking: a thread interrupted again before it could go on
; would keep adding frames to its stack
(define (enter-thread!)
  (let ([bs (th-bindings current)] [action (th-action current)])
    (th-bindings-set! current '())
    (for-each swap-binding! (reverse bs))
    (%set-param-bindings! bs)
    (th-action-set! current #f)
    (set! locked #f)
    (if action (action))))

(define (add-sleeper! t)
  (let ([until (th-until t)])
    (let loop ([l sleepers] [prev #f])
      (if (and (pair? l) (<= (th-until (car l)) until))
          (loop (cdr l) l)
          (let ([p (cons t l)])
            (if prev (set-cdr! prev p) (set! sleepers p)))))))

(define (remq x l)
  (cond [(null? l) l] [(eq? (car l) x) (cdr l)] [else (cons (car l) (remq x (cdr l)))]))

(define (stop-waiting! t)
  (when (th-queue t)
    (queue-remove! (th-queue t) t)
    (th-queue-set! t #f))
  (when (th-until t)
    (set! sleepers (remq t sleepers))
    (th-until-set! t #f)))

(define (wake! t value)
  (stop-waiting! t)
  (th-value-set! t value)
  (queue-put! runnable t))

(define (wake-all! q value)
  (unless (queue-empty? q)
    (wake! (queue-first q) value)
    (wake-all! q value)))

(define (wake-sleepers!)
  (when (pair? sleepers)
    (let ([t (now)])
      (let loop ()
        (when (and (pair? sleepers) (<= (th-until (car sleepers)) t))
          (wake! (car sleepers) #f)
          (loop))))))

; make a thread other than the current one call thunk as soon as it can
(define (interrupt! t thunk)
  (th-action-set! t thunk)
  (when (or (th-queue t) (th-until t)) (wake! t #f)))

; run the next thread; the current one is in some queue, or dead
(define (run-next!)
  (wake-sleepers!)
  (cond [(not (queue-empty? runnable))
         (let* ([t (queue-first runnable)] [k (th-k t)])
           (queue-remove! runnable t)
           (th-k-set! t #f)
           (set! current t)
           (if k (%thread-resume k) (%thread-launch run-thread)))]
        [(pair? sleepers)
         (let ([s (- (th-until (car sleepers)) (now))])
           (when (> s 0) (%sleep-ms (exact (ceiling (* 1000 (min s 1))))))
           (run-next!))]
        [else
         (interrupt! primordial
           (lambda () (error "deadlock: all threads are blocked")))
         (run-next!)]))

(define (switch!)
  (leave-thread!)
  (call/cc (lambda (k) (th-k-set! current k) (run-next!)))
  (enter-thread!))

(define (yield!)
  (wake-sleepers!)
  (cond [(queue-empty? runnable) (set! locked #f)]
        [else (queue-put! runnable current) (switch!)]))

; wait in a queue, until some time, or both; #f if it is the time that has come
(define (wait! q until)
  (cond [(and until (<= until (now))) (set! locked #f) #f]
        [else
         (when q (th-queue-set! current q) (queue-put! q current))
         (when until (th-until-set! current until) (add-sleeper! current))
         (switch!)
         (th-value current)]))

; the life of a thread; calling the continuation runs its outstanding winders
(define (run-thread)
  (enter-thread!)
  (let ([exit-args
         (call/cc
           (lambda (k)
             (th-escape-set! current k)
             (th-result-set! current ((th-thunk current)))
             #f))])
    (set! locked #t)
    (cond [exit-args
           (interrupt! primordial (lambda () (apply primordial-exit exit-args)))
           (end-current-thread! (make-terminated-thread-exception))]
          [else (end-current-thread! #f)])))

(define (end-current-thread! exception)
  (leave-thread!)
  (end-thread! current exception)
  (run-next!))

(define (end-thread! t exception)
  (th-state-set! t 'dead)
  (th-exception-set! t exception)
  (th-thunk-set! t #f)
  (th-k-set! t #f)
  (th-escape-set! t #f)
  (th-bindings-set! t '())
  (for-each (lambda (m) (release! m 'abandoned)) (th-mutexes t))
  (wake-all! (th-joiners t) #t))

(define primordial-exit exit)

(define (thread-exit . args)
  (if (eq? current primordial)
      (apply primordial-exit args)
      ((th-escape current) args)))


; threads

; a new thread starts with the values the parameters have in the current one; a
; parameter bound many times over is taken once, or bindings would pile up when
; threads start threads
(define (inherited-bindings handler)
  (let loop ([bs (%param-bindings)] [l (list (cons current-exception-handler handler))])
    (cond [(null? bs) l]
          [(and (or (parameter-box (caar bs)) (memq (caar bs) register-parameters))
                (not (assq (caar bs) l)))
           (loop (cdr bs) (cons (cons (caar bs) ((caar bs))) l))]
          [else (loop (cdr bs) l)])))

(define (make-thread thunk . ?name)
  (define initial-handler
    (case-lambda
      [() initial-handler] ; the handler it is called under
      [(obj)
       (set! locked #t)
       (end-current-thread! (make-uncaught-exception obj))]))
  (unless (procedure? thunk) (error "make-thread: not a procedure" thunk))
  (create-thread (and (pair? ?name) (car ?name)) 'new thunk
    (inherited-bindings initial-handler) (make-queue) '()))

(define (thread-start! t)
  (unless (eq? (th-state t) 'new) (error "thread-start!: not a new thread" (thread-name t)))
  (set! locked #t)
  (th-state-set! t 'live)
  (queue-put! runnable t)
  (set! locked #f)
  t)

(define (thread-yield!)
  (set! locked #t)
  (yield!))

(define (thread-sleep! timeout)
  (let ([until (timeout->seconds timeout)])
    (unless until (error "thread-sleep!: invalid timeout" timeout))
    (set! locked #t)
    (wait! #f until)
    (if #f #f)))

(define (thread-terminate! t)
  (cond [(eq? (th-state t) 'dead)]
        [(eq? t primordial) ; ends the program
         (if (eq? t current) (exit #f) (thread-exit #f))]
        [else
         (set! locked #t)
         (when (eq? t current)
           (end-current-thread! (make-terminated-thread-exception)))
         (stop-waiting! t)
         (queue-remove! runnable t)
         (end-thread! t (make-terminated-thread-exception))
         (set! locked #f)]))

(define thread-join!
  (let ([join
         (lambda (t timeout on-timeout)
           (let ([until (timeout->seconds timeout)] [q (th-joiners t)])
             (set! locked #t)
             (cond [(eq? (th-state t) 'dead) (set! locked #f)]
                   [else (wait! q until)])
             (cond [(not (eq? (th-state t) 'dead)) (on-timeout)]
                   [(th-exception t) => raise]
                   [else (th-result t)])))])
    (case-lambda
      [(t) (join t #f #f)]
      [(t timeout) (join t timeout (lambda () (raise (make-join-timeout-exception))))]
      [(t timeout value) (join t timeout (lambda () value))])))


; mutexes; one that is given up goes straight to the first thread waiting for it

(define (make-mutex . ?name)
  (new-mutex (and (pair? ?name) (car ?name)) #f 'not-abandoned (make-queue)))

(define (unlocked? m) (memq (mutex-state m) '(not-abandoned abandoned)))

(define (acquire! m owner)
  (cond [(not owner) (mutex-state-set! m 'not-owned)]
        [(eq? (th-state owner) 'dead) (mutex-state-set! m 'abandoned)]
        [else (mutex-state-set! m owner)
              (th-mutexes-set! owner (cons m (th-mutexes owner)))]))

(define (release! m state)
  (let ([owner (mutex-state m)] [q (mutex-waiters m)])
    (when (thread? owner) (th-mutexes-set! owner (remq m (th-mutexes owner))))
    (mutex-state-set! m state)
    (unless (queue-empty? q)
      (let ([t (queue-first q)])
        (wake! t state)
        (acquire! m (th-owner t))
        (th-owner-set! t #f)
        ; the thread it was to belong to is dead: try the next one
        (when (unlocked? m) (release! m (mutex-state m)))))))

(define mutex-lock!
  (let ([lock
         (lambda (m timeout owner)
           (let* ([until (timeout->seconds timeout)] [state (mutex-state m)])
             (unless (or (not owner) (thread? owner))
               (error "mutex-lock!: not a thread" owner))
             (set! locked #t)
             ; the state is read again: other threads could run until now
             (let ([state (cond [(unlocked? m)
                                 (let ([state (mutex-state m)])
                                   (acquire! m owner)
                                   (set! locked #f)
                                   state)]
                                [else
                                 (th-owner-set! current owner)
                                 (wait! (mutex-waiters m) until)])])
               (when (eq? state 'abandoned) (raise (make-abandoned-mutex-exception)))
               (and state #t))))])
    (case-lambda
      [(m) (lock m #f current)]
      [(m timeout) (lock m timeout current)]
      [(m timeout owner) (lock m timeout owner)])))

(define mutex-unlock!
  (let ([unlock
         (lambda (m q timeout)
           (let ([until (timeout->seconds timeout)] [state (mutex-state m)])
             (set! locked #t)
             (unless (unlocked? m) (release! m 'not-abandoned))
             (cond [q (wait! q until)]
                   [else (set! locked #f) #t])))])
    (case-lambda
      [(m) (unlock m #f #f)]
      [(m cv) (unlock m (and cv (condition-variable-waiters cv)) #f)]
      [(m cv timeout) (unlock m (and cv (condition-variable-waiters cv)) timeout)])))


; condition variables

(define (make-condition-variable . ?name)
  (new-condition-variable (and (pair? ?name) (car ?name)) #f (make-queue)))

(define (condition-variable-signal! cv)
  (let ([q (condition-variable-waiters cv)])
    (set! locked #t)
    (unless (queue-empty? q) (wake! (queue-first q) #t))
    (set! locked #f)))

(define (condition-variable-broadcast! cv)
  (let ([q (condition-variable-waiters cv)])
    (set! locked #t)
    (wake-all! q #t)
    (set! locked #f)))


; the vm calls this in place of a procedure being called, when the quantum is up

(%set-preempt-handler!
  (lambda ()
    (unless locked
      (set! locked #t)
      (yield!))))
(%set-exit! thread-exit)
(%set-quantum! 10000)

))
