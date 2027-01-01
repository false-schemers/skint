;;; SRFI 263: Prototype Object System
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; An object is a procedure, made with (srfi 229 closure) so that the record with
;;; its slots can be found from it. Where the text leaves a choice:
;;;
;;; - A slot that is reached through several parents is one slot, so sending its
;;;   message is not ambiguous. All objects with two parents need this: both parents
;;;   lead to the slots of the root object.
;;; - A message goes to message-not-understood and ambiguous-message-send with two
;;;   arguments: the selector and the list of the arguments.
;;; - The setters of all three types of slots work on the object that receives the
;;;   message, as the text says of value slots. If the slot is inherited, the object
;;;   gets one of its own.
;;; - A new slot replaces the one with the same getter, and its setter. Deleting a
;;;   setter leaves the slot.
;;; - derive does not add a slot for the mirror. It is made when it is asked for, and
;;;   is the same object each time.

(define-library (srfi 263)
  (import (scheme base) (scheme case-lambda) (srfi 229 closure))
  (export *the-root-object* slot? slot-getter slot-setter slot-type)

(begin

(define-record-type slot
  (make-slot getter setter type value)
  slot?
  (getter slot-getter)
  (setter slot-setter set-slot-setter!) ; #f if there is none
  (type slot-type)                      ; value, method or parent
  (value slot-value set-slot-value!))

;; what the procedure of an object is tagged with
(define-record-type rep
  (make-rep slots mirror)
  rep?
  (slots rep-slots set-rep-slots!)      ; in the order in which they were added
  (mirror rep-mirror set-rep-mirror!))  ; #f until it is asked for

(define key (list 'object))

(define (object? obj)
  (and (find-procedure-tag key obj) #t))

(define (object-rep obj)
  (cond ((find-procedure-tag key obj) => cdr)
        (else (error "not an object" obj))))

(define (object-slots obj)
  (rep-slots (object-rep obj)))

(define (make-object slots)
  (define self
    (add-procedure-tag key (make-rep slots #f)
      (lambda (selector . args)
        (send self selector args))))
  self)

(define (parent-slot? slot)
  (eq? (slot-type slot) 'parent))

(define (filter pred list)
  (cond ((null? list) '())
        ((pred (car list)) (cons (car list) (filter pred (cdr list))))
        (else (filter pred (cdr list)))))

;; the objects in the parent slots of obj
(define (parents obj)
  (map slot-value (filter parent-slot? (object-slots obj))))

;; Finding slots

;; slot of obj itself that has the getter or the setter
(define (find-slot obj name)
  (let loop ((slots (object-slots obj)))
    (cond ((null? slots) #f)
          ((or (eq? (slot-getter (car slots)) name)
               (and (slot-setter (car slots)) (eq? (slot-setter (car slots)) name)))
           (car slots))
          (else (loop (cdr slots))))))

;; The first slots for the message on all the ways from the given objects up. Calls
;; found with one slot and the object that it is in, none, or many. Each object is
;; looked at once, so there can be several ways to it, and even cycles.
(define (search objs name found none many)
  (let loop ((todo objs) (seen '()) (slot #f) (owner #f))
    (cond ((null? todo)
           (if slot (found slot owner) (none)))
          ((memq (car todo) seen)
           (loop (cdr todo) seen slot owner))
          ((find-slot (car todo) name) =>
           (lambda (new)
             (if slot
                 (many)
                 (loop (cdr todo) (cons (car todo) seen) new (car todo)))))
          (else
           (loop (append (parents (car todo)) (cdr todo))
                 (cons (car todo) seen)
                 slot
                 owner)))))

;; Sending messages

(define (send self name args)
  (let ((slot (find-slot self name))) ; the usual case
    (if slot
        (receive-message self slot self name args)
        (send-to (parents self) self name args))))

;; self gets the message through the slots of objs, or of their ancestors
(define (send-to objs self name args)
  (search objs name
    (lambda (slot owner) (receive-message self slot owner name args))
    (lambda () (complain self 'message-not-understood name args))
    (lambda () (complain self 'ambiguous-message-send name args))))

(define (receive-message self slot owner name args)
  (cond ((not (eq? (slot-getter slot) name))
         (if (and (pair? args) (null? (cdr args)))
             (use-setter self slot (car args))
             (error "setter needs one argument" name args)))
        ((eq? (slot-type slot) 'method)
         (apply (slot-value slot) self (make-resend self owner name) args))
        ((null? args) (slot-value slot))
        (else (error "slot with no method gets arguments" name args))))

(define (make-resend self owner name)
  (lambda (target . args)
    (send-to (if target (list target) (parents owner)) self name args)))

;; the messages for errors can have no single slot themselves
(define (complain self problem name args)
  (if (memq name '(message-not-understood ambiguous-message-send))
      (error "object has no single slot for the message" name args)
      (send self problem (list name args))))

;; Changing slots

(define (use-setter self slot value)
  (let* ((getter (slot-getter slot)) (own (find-slot self getter)))
    (check-value (slot-type slot) value)
    (if (and own
             (eq? (slot-getter own) getter)
             (eq? (slot-type own) (slot-type slot)))
        (set-slot-value! own value)
        (add-slot! self (slot-type slot) getter (slot-setter slot) value))))

(define (check-value type value)
  (case type
    ((method) (unless (procedure? value) (error "method is not a procedure" value)))
    ((parent) (unless (object? value) (error "parent is not an object" value)))))

(define (delete-slot! self name)
  (let ((rep (object-rep self)))
    (set-rep-slots! rep
      (filter (lambda (slot) (not (eq? (slot-getter slot) name))) (rep-slots rep)))
    (for-each
      (lambda (slot)
        (when (eq? (slot-setter slot) name) (set-slot-setter! slot #f)))
      (rep-slots rep))))

(define (add-slot! self type getter setter value)
  (check-value type value)
  (delete-slot! self getter)
  (when setter (delete-slot! self setter))
  (let ((rep (object-rep self)))
    (set-rep-slots! rep
      (append (rep-slots rep) (list (make-slot getter setter type value))))))

;; method for (getter value) and (getter setter value)
(define (slot-adder type)
  (case-lambda
    ((self resend getter value) (add-slot! self type getter #f value))
    ((self resend getter setter value) (add-slot! self type getter setter value))))

;; The root object

(define (method name proc)
  (make-slot name #f 'method proc))

(define (derive self . slots)
  (make-object (cons (make-slot 'parent #f 'parent self) slots)))

(define (copy-slot slot)
  (make-slot (slot-getter slot) (slot-setter slot) (slot-type slot) (slot-value slot)))

(define *the-root-object*
  (make-object
    (list
      (method 'derive (lambda (self resend) (derive self)))
      (method 'copy
        (lambda (self resend) (make-object (map copy-slot (object-slots self)))))
      (method 'mirror (lambda (self resend) (mirror self)))
      (method 'set-value-slot! (slot-adder 'value))
      (method 'set-method-slot! (slot-adder 'method))
      (method 'set-parent-slot! (slot-adder 'parent))
      (method 'delete-slot! (lambda (self resend name) (delete-slot! self name)))
      (method 'message-not-understood
        (lambda (self resend message args)
          (error "message not understood" message args)))
      (method 'ambiguous-message-send
        (lambda (self resend message args)
          (error "ambiguous message send" message args))))))

;; Mirrors. The mirrored object is in a slot of the mirror with a name that is not
;; available elsewhere. Objects derived from a mirror inherit it.

(define mirrored (list 'mirrored))

;; A mirror is derived from that of the first parent. An object that is among its own
;; ancestors has its mirror by the time it is looked at again.
(define (mirror obj)
  (let ((rep (object-rep obj)))
    (or (rep-mirror rep)
        (let ((new (derive base-mirror (make-slot mirrored #f 'value obj)))
              (parents (parents obj)))
          (set-rep-mirror! rep new)
          (when (pair? parents)
            (set-slot-value! (find-slot new 'parent) (mirror (car parents))))
          new))))

;; all ancestors of obj, each of them once
(define (ancestors obj)
  (let loop ((todo (parents obj)) (found '()))
    (cond ((null? todo) (reverse found))
          ((memq (car todo) found) (loop (cdr todo) found))
          (else
           (loop (append (parents (car todo)) (cdr todo))
                 (cons (car todo) found))))))

(define base-mirror
  (derive *the-root-object*
    (method 'has-ancestor
      (lambda (self resend obj) (and (memq obj (ancestors (self mirrored))) #t)))
    (method 'immediate-ancestor-list
      (lambda (self resend) (parents (self mirrored))))
    (method 'full-ancestor-list
      (lambda (self resend) (ancestors (self mirrored))))
    (method 'immediate-slot-list
      (lambda (self resend) (map copy-slot (object-slots (self mirrored)))))
    (method 'full-slot-list
      (lambda (self resend)
        (let* ((obj (self mirrored)) (ancestors (ancestors obj)))
          (map copy-slot
            (apply append (object-slots obj)
              (map object-slots (filter (lambda (a) (not (eq? a obj))) ancestors)))))))))

))
