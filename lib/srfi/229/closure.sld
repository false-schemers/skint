;;; Closures with tags: what (srfi 229) and (srfi 259) have in common. This library
;;; is not a part of either SRFI. [cco]
;;;
;;; A tagged procedure is a copy of a closure with one more slot at the end of its
;;; display. The code of a closure finds its variables by their index, so the copy
;;; runs as the original does, at the same cost. What is in the slot is a record of
;;; a type that is known only here, which is how a tagged procedure is recognized.
;;;
;;; A continuation is a closure too, and the system knows it by its code, so its
;;; tagged copy has to be a continuation as well. Its display is the dynamic state
;;; and then an image of the stack, oldest word first. The words at the end are
;;; popped when it is called, so its slot is the one before the oldest word: the
;;; record goes to the bottom of the stack, below everything that is in use.

(define-library (srfi 229 closure)
  (import (scheme base)
          (only (skint hidden) closure closure? closure-ref closure-length
                deserialize-code))
  (export add-procedure-tag find-procedure-tag)

(begin

;; owner is the procedure that has the tags. The record that a tagged continuation
;; leaves at the bottom of the stack gets into the continuations captured after
;; that; they are not its owner, and so are not tagged.
;; alist is from keys, compared by eq?, to tags; it is never changed.
(define-record-type <tags>
  (make-tags owner alist)
  tags?
  (owner tags-owner set-tags-owner!)
  (alist tags-alist))

;; the code of all continuations, and also of the errors that the system raises
(define continuation-code
  (closure-ref (call-with-current-continuation (lambda (k) k)) 0))

(define (continuation? proc)
  (eq? (closure-ref proc 0) continuation-code))

;; index of the slot where the record is, if there is one
(define (tags-index proc)
  (if (continuation? proc)
      2
      (- (closure-length proc) 1)))

;; the alist of obj, or #f if it is not a tagged procedure
(define (tagged-alist obj)
  (and (closure? obj)
       (let ((tags (closure-ref obj (tags-index obj))))
         (and (tags? tags)
              (eq? (tags-owner tags) obj)
              (tags-alist tags)))))

;; Procedure that makes a closure of its n arguments, the first of which is the
;; code. The instruction that does that, closure, has the number of them in it, so
;; its code is made here: check for n arguments, make a closure, return.
(define (make-closure-maker n)
  (let ((n (if (< n 10)
               (number->string n)
               (string-append "(i" (number->string n) ")"))))
    (closure (deserialize-code (string-append "%" n "U9" n "]0")))))

(define closure-makers (make-vector 32 #f))

(define (closure-maker n)
  (if (< n (vector-length closure-makers))
      (or (vector-ref closure-makers n)
          (let ((maker (make-closure-maker n)))
            (vector-set! closure-makers n maker)
            maker))
      (make-closure-maker n)))

;; the slots of proc from start to end, in front of those in the list
(define (add-slots proc start end slots)
  (let loop ((i (- end 1)) (slots slots))
    (if (< i start)
        slots
        (loop (- i 1) (cons (closure-ref proc i) slots)))))

;; copy of proc with the given tags; a record that is there already, its own or one
;; left by another continuation, is replaced, so that they do not pile up
(define (copy-closure proc alist)
  (let* ((len (closure-length proc))
         (index (tags-index proc))
         (there? (tags? (closure-ref proc index)))
         (start (if (or there? (continuation? proc)) index len))
         (end (if there? (+ index 1) start))
         (tags (make-tags #f alist))
         (slots (add-slots proc 0 start
                  (cons tags (add-slots proc end len '()))))
         (copy (apply (closure-maker (+ len (if there? 0 1))) slots)))
    (set-tags-owner! tags copy)
    copy))

(define (remove-key key alist)
  (cond ((null? alist) '())
        ((eq? (caar alist) key) (cdr alist))
        (else (cons (car alist) (remove-key key (cdr alist))))))

;; new procedure that does what proc does and has the tags of proc, with the given
;; one added or replaced
(define (add-procedure-tag key tag proc)
  (copy-closure proc
    (cons (cons key tag)
          (remove-key key (or (tagged-alist proc) '())))))

;; pair of the key and the tag, or #f
(define (find-procedure-tag key obj)
  (let ((alist (tagged-alist obj)))
    (and alist (assq key alist))))

))
