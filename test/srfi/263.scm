;;; Tests for SRFI 263 [cco]

(import (scheme base) (srfi 263) (srfi 263 syntax))
(include "test.scm")

(test-begin "srfi-263")

(define root *the-root-object*)

(define (message-of thunk)
  (guard (x ((error-object? x) (cons (error-object-message x) (error-object-irritants x))))
    (thunk)))

(test-group "The examples of the SRFI"
  (let ((o (root 'derive)))
    (o 'set-value-slot! 'constant 'set-constant! 5)
    (o 'set-method-slot! 'add (lambda (self resend summand) (+ summand (self 'constant))))
    (test '(5 7) (list (o 'constant) (o 'add 2)))
    (o 'set-constant! 10)
    (test '(10 12) (list (o 'constant) (o 'add 2))))
  (let ()
    (define-object o (*the-root-object*)
      (constant set-constant! 5)
      ((add self resend summand)
       (+ summand (self 'constant))))
    (test 7 (o 'add 2))
    (define-method (o average self resend a b)
      (/ (+ a b) 2))
    (test 3 (o 'average 2 4))))

(define-object point (*the-root-object*)
  (x set-x! 0)
  (y set-y! 0)
  ((where self resend) (list (self 'x) (self 'y)))
  ((move self resend dx dy)
   (self 'set-x! (+ (self 'x) dx))
   (self 'set-y! (+ (self 'y) dy))
   self))

(test-group "Objects and slots"
  (test #t (procedure? point))
  (let ((p (point 'derive)))
    (test '(0 0) (p 'where))
    (p 'set-x! 50)
    ;; the setter has made a slot in p
    (test '((50 0) (0 0)) (list (p 'where) (point 'where)))
    (test #t (eq? p (p 'move 1 2)))
    (test '((51 2) (0 0)) (list (p 'where) (point 'where)))
    (point 'set-y! 7)
    (test '((51 2) (0 7)) (list (p 'where) (point 'where)))
    (p 'delete-slot! 'x)
    (test '(0 2) (p 'where))
    (point 'set-y! 0)
    (test #t (eq? point (p 'parent))))
  ;; the kinds of slots
  (let ((o (root 'derive)))
    (o 'set-value-slot! 'v 1)
    (test 1 (o 'v))
    (test-error (o 'v 1))
    (test-error (o 'set-v! 1))
    (o 'set-value-slot! 'f car) ; a value, though it is a procedure
    (test #t (eq? car (o 'f)))
    (o 'set-method-slot! 'm 'set-m! (lambda (self resend . args) (cons 'old args)))
    (test '(old 1 2) (o 'm 1 2))
    (o 'set-m! (lambda (self resend . args) (cons 'new args)))
    (test '(new 1 2) (o 'm 1 2))
    (test-error (o 'set-m!))
    (test-error (o 'set-m! 1))
    (test-error (o 'set-method-slot! 'm 1))
    (test-error (o 'set-parent-slot! 'p 1))
    (test-error (o 'set-parent-slot! 'p car))
    ;; several values
    (o 'set-method-slot! 'two (lambda (self resend) (values 1 2)))
    (test '(1 2) (call-with-values (lambda () (o 'two)) list)))
  ;; a slot is replaced, and its setter with it
  (let ((o (root 'derive)))
    (o 'set-value-slot! 'v 'set-v! 1)
    (o 'set-value-slot! 'v 2)
    (test 2 (o 'v))
    (test-error (o 'set-v! 3))
    (o 'set-value-slot! 'v 'set-v! 1)
    (o 'delete-slot! 'v)
    (test-error (o 'v))
    (test-error (o 'set-v! 3))
    ;; but not the other way round
    (o 'set-value-slot! 'v 'set-v! 1)
    (o 'delete-slot! 'set-v!)
    (test 1 (o 'v))
    (test-error (o 'set-v! 3))
    ;; a method instead of the setter
    (o 'set-value-slot! 'v 'set-v! 1)
    (o 'set-method-slot! 'set-v! (lambda (self resend x) (self 'set-value-slot! 'v (* 2 x))))
    (o 'set-v! 4)
    (test 8 (o 'v))
    (o 'delete-slot! 'no-such-slot))
  ;; message names are compared by eq?
  (let ((o (root 'derive)) (secret (list 'secret)))
    (o 'set-value-slot! secret 1)
    (test 1 (o secret))
    (test-error (o (list 'secret)))))

(test-group "copy"
  (let* ((p (point 'derive)) (q (begin (p 'set-x! 3) (p 'copy))))
    (test '((3 0) #f #t) (list (q 'where) (eq? p q) (eq? (q 'parent) (p 'parent))))
    (q 'set-x! 4)
    (p 'set-value-slot! 'z 1)
    (test '((3 0) (4 0)) (list (p 'where) (q 'where)))
    (test-error (q 'z))))

(test-group "Errors"
  (test '("message not understood" foo (1 2)) (message-of (lambda () (point 'foo 1 2))))
  (let ((o (point 'derive)))
    (define-method (o message-not-understood self resend message args)
      (list 'what message args (eq? self o)))
    (test '(what foo (1 2) #t) (o 'foo 1 2))
    (test '(what foo () #f) ((o 'derive) 'foo))
    ;; a setter of a slot that has none
    (test '(what set-foo! (1) #t) (o 'set-foo! 1)))
  ;; an object that has lost its parent knows only its own slots
  (let ((o (root 'derive)))
    (o 'set-value-slot! 'v 1)
    (o 'delete-slot! 'parent)
    (test 1 (o 'v))
    (test-error (o 'foo))))

(define-object animal (*the-root-object*)
  ((speak self resend) 'nothing)
  ((name self resend) (list (self 'kind))))
(define-object fish (animal) (kind 'fish) ((home self resend) 'water))
(define-object bird (animal) (kind 'bird) ((home self resend) 'air) ((speak self resend) 'chirp))

(test-group "Inheritance from several parents"
  (let ()
    (define-object flying-fish (fish (other bird)) (own 1))
    ;; the two ways to the root object are not ambiguous, and there is one for 'name
    (flying-fish 'set-value-slot! 'kind 'both)
    (test '(both) (flying-fish 'name))
    (test '(1 #t #t) (list (flying-fish 'own) (eq? (flying-fish 'parent) fish) (eq? (flying-fish 'other) bird)))
    (test '("ambiguous message send" home ()) (message-of (lambda () (flying-fish 'home))))
    ;; one of them is from the common ancestor
    (test '("ambiguous message send" speak ()) (message-of (lambda () (flying-fish 'speak))))
    (define-method (flying-fish home self resend)
      (list (resend fish) (resend bird)))
    (test '(water air) (flying-fish 'home))
    (define-method (flying-fish ambiguous-message-send self resend message args)
      (list 'many message args))
    (test '(many speak ()) (flying-fish 'speak))
    (flying-fish 'delete-slot! 'other)
    (test 'nothing (flying-fish 'speak)))
  ;; a setter for a parent
  (let ((o (animal 'derive)))
    (o 'set-parent-slot! 'parent 'set-parent! fish)
    (test 'water (o 'home))
    (o 'set-parent! bird)
    (test 'air (o 'home)))
  ;; a cycle
  (let* ((a (root 'derive)) (b (a 'derive)))
    (a 'set-parent-slot! 'b b)
    (b 'set-value-slot! 'v 1)
    (test 1 (a 'v))
    (test-error (a 'foo))
    (test #t ((a 'mirror) 'has-ancestor a))))

(test-group "resend"
  (let* ((a (root 'derive)) (b (a 'derive)) (c (b 'derive)) (d (c 'derive)))
    (define (show name)
      (lambda (self resend . args) (list name (eq? self d) args)))
    (a 'set-method-slot! 'm (show 'a))
    (b 'set-method-slot! 'm (lambda (self resend . args) (cons 'b (apply resend #f args))))
    (c 'set-method-slot! 'm (lambda (self resend . args) (list 'c (resend #f 1) (apply resend a args) (resend b))))
    (test '(c (b a #t (1)) (a #t (x y)) (b a #t ())) (d 'm 'x 'y))
    (test '(b a #f (x)) (b 'm 'x))
    ;; nothing to resend to
    (a 'set-method-slot! 'n (lambda (self resend . args) (apply resend #f args)))
    (test '("message not understood" n (1)) (message-of (lambda () (d 'n 1))))
    (d 'set-method-slot! 'message-not-understood (lambda (self resend message args) (list message args)))
    (test '(n (1)) (d 'n 1))
    (a 'set-method-slot! 'bad (lambda (self resend) (resend 'b)))
    (test-error (d 'bad)))
  ;; a value slot
  (let ((o (point 'derive)))
    (o 'set-method-slot! 'x (lambda (self resend) (+ 1 (resend #f))))
    (test 1 (o 'x))))

(test-group "Mirrors"
  (define (getters slots) (map slot-getter slots))
  (let* ((p (point 'derive)) (m (p 'mirror)))
    (p 'set-value-slot! 'z 'set-z! 1)
    (p 'set-value-slot! 'w 1)
    (p 'set-method-slot! 'm (lambda (self resend) 1))
    (let ((slots (m 'immediate-slot-list)))
      (test '(parent z w m) (getters slots))
      (test '(#f set-z! #f #f) (map slot-setter slots))
      (test '(parent value value method) (map slot-type slots))
      (test '(#t #t #t #t) (map slot? slots)))
    (test '(#f #f) (list (slot? p) (slot? 'z)))
    (test #t (let ((all (getters (m 'full-slot-list))))
               (and (memq 'z all) (memq 'move all) (memq 'derive all) #t)))
    (test #t (equal? (m 'immediate-ancestor-list) (list point)))
    (test #t (equal? (m 'full-ancestor-list) (list point root)))
    (test '(#t #t #f #f #f)
      (map (lambda (x) (m 'has-ancestor x)) (list point root p fish 1)))
    (test '(() ()) (list ((root 'mirror) 'immediate-ancestor-list) ((root 'mirror) 'full-ancestor-list)))
    ;; a mirror is an object, derived from that of the parent
    (test #t (eq? m (p 'mirror)))
    (test #t ((m 'mirror) 'has-ancestor (point 'mirror)))
    (test #t ((m 'mirror) 'has-ancestor (root 'mirror)))
    ((point 'mirror) 'set-method-slot! 'count
      (lambda (self resend) (length (self 'immediate-slot-list))))
    (test '(4 5) (list (m 'count) ((point 'mirror) 'count)))
    (test 4 ((m 'derive) 'count)))
  (let ((c (fish 'copy)))
    (c 'set-value-slot! 'extra 1)
    (test '((parent kind home extra) (parent kind home))
      (list (getters ((c 'mirror) 'immediate-slot-list)) (getters ((fish 'mirror) 'immediate-slot-list)))))
  ;; each ancestor is listed once
  (let ((o (derive-object (fish (other bird)))))
    (test #t (equal? (list fish animal root bird) ((o 'mirror) 'full-ancestor-list)))))

(test-group "Syntax"
  (let* ((n 0)
         (o (derive-object ((begin (set! n (+ n 1)) fish) (other point))
              (a 1) (b set-b! 2) ((c self resend . args) (define x 1) (cons x args)))))
    (o 'set-b! 3)
    (test '(1 1 3 (1 2 3) fish 0) (list n (o 'a) (o 'b) (o 'c 2 3) (o 'kind) (o 'x))))
  (let ((c (copy-object (fish) (a 1))))
    (test #t (equal? (list animal) ((c 'mirror) 'immediate-ancestor-list)))
    (test '(1 fish) (list (c 'a) (c 'kind))))
  (let ((c (copy-object (fish (other point)))))
    (test '(0 water) (list (c 'x) (c 'home)))))

;;; Tests of the sample implementation
;;;
; SPDX-FileCopyrightText: 2026 Daniel Ziltener
;
; SPDX-License-Identifier: MIT
;;;
;;; Changed to follow the text of the SRFI:
;;; - set-method! is define-method there;
;;; - immediate-message-alist is not there, so messages are counted by immediate-slot-list;
;;; - the slot for the mirror is optional, and there is none here: one message less;
;;; - full-ancestor-list is of the mirrored object, not of the mirror: one ancestor less. [cco]

(import (only (srfi 1) filter))

(define-syntax assert
  (syntax-rules (equal? eqv?)
    ((_ (equal? expected e)) (test expected e))
    ((_ (eqv? expected e)) (test-eqv expected e))
    ((_ e) (test-assert e))))

(define (add1 x) (+ x 1))

(define (message-count obj) ; getters and setters
  (let ((slots ((obj 'mirror) 'immediate-slot-list)))
    (+ (length slots) (length (filter slot-setter slots)))))

(define testmethod
  (lambda (self resend) 'success))

;;; Basic Functionality

(assert (null? ((*the-root-object* 'mirror) 'immediate-ancestor-list)))
(assert (= 9 (message-count *the-root-object*)))

(let ((class (*the-root-object* 'derive)))
  (assert (eq? *the-root-object* (car ((class 'mirror) 'immediate-ancestor-list))))

  (class 'set-method-slot! 'testmethod testmethod)
  (assert (eq? 'success (class 'testmethod)))

  (class 'set-value-slot! 'val 'set-val! 10)
  (assert (eq? 10 (class 'val)))
  (class 'set-val! 20)
  (assert (eq? 20 (class 'val)))
  (assert (= 4 (message-count class)))
  (class 'set-value-slot! 'val 40)
  (assert (eq? 40 (class 'val)))
  (assert (= 3 (message-count class)))
  ;; Deleting the setter keeps the getter
  (class 'set-value-slot! 'val 'set-val! 10)
  (class 'delete-slot! 'set-val!)
  (assert (= 3 (message-count class)))
  ;; Deleting the getter also deletes the setter
  (class 'set-value-slot! 'val 'set-val! 10)
  (class 'delete-slot! 'val)
  (assert (= 2 (message-count class)))
  )

;;; Inheritance

(let* ((firstlevel (*the-root-object* 'derive))
       (secondlevel (firstlevel 'derive)))
  (firstlevel 'set-method-slot! 'testmethod testmethod)
  (assert (eq? 'success (secondlevel 'testmethod)))
  (firstlevel 'set-value-slot! 'val 'set-val! 10)
  (assert (eq? 10 (secondlevel 'val)))
  (secondlevel 'set-val! 20)
  (assert (eq? 10 (firstlevel 'val)))
  (assert (eq? 20 (secondlevel 'val)))
  (firstlevel 'set-value-slot! 'val #f 30)
  (assert (eq? 30 (firstlevel 'val)))
  (assert (eq? 20 (secondlevel 'val)))

  (assert (= 1 (length ((firstlevel 'mirror) 'full-ancestor-list))))
  (assert (= 2 (length ((secondlevel 'mirror) 'full-ancestor-list)))))

;;;; Multiple Inheritance

(let* ((adderclass (*the-root-object* 'derive))
       (squareclass (*the-root-object* 'derive))
       (mathclass (squareclass 'derive)))
  (adderclass 'set-method-slot! 'add1
              (lambda (self resend val)
                (add1 val)))
  (squareclass 'set-method-slot! 'square
               (lambda (self resend val)
                 (* val val)))
  (mathclass 'set-parent-slot! 'adder adderclass)
  (assert (= 10 (adderclass 'add1 9)))
  (assert (= 9 (squareclass 'square 3)))
  (assert (= 9 (mathclass 'add1 8)))

  (assert
   (call-with-current-continuation
    (lambda (cont)
      (with-exception-handler
          (lambda (exc) (cont #t))
        (lambda () (adderclass 'sub1 10)
           (cont #f))))
    ))

  (adderclass 'set-method-slot! 'reset (lambda (self resend x) 5))
  (squareclass 'set-method-slot! 'reset (lambda (self resend x) 5))

  (assert
   (call-with-current-continuation
    (lambda (cont)
      (with-exception-handler
          (lambda (exc) (cont #t))
        (lambda () (mathclass 'reset 1)
           (cont #f))))))

  (assert (= 2 (length ((mathclass 'mirror) 'immediate-ancestor-list))))
  (mathclass 'delete-slot! 'adder)
  (assert (= 1 (length ((mathclass 'mirror) 'immediate-ancestor-list))))
  )

;;; Syntax
(define-object testobject (*the-root-object*)
  (testmethod (self resend) 'success)
  (val 10)
  (testval set-testval! 50))

(assert (eq? 'success (testobject 'testmethod)))
(assert (eq? 10 (testobject 'val)))
(assert (eq? 50 (testobject 'testval)))
(testobject 'set-testval! 20)
(assert (eq? 20 (testobject 'testval)))

(define-method (testobject methodslot self resend a b)
  (+ a b))
(assert (eq? 50 (testobject 'methodslot 20 30)))

(test-end)
