;;; SRFI 100: define-lambda-object
;;;
;;; Adapted for SKINT from the sample implementation by Joo ChurlSoo. An object is a
;;; tagged procedure, see (srfi 229 closure), so the predicate does not depend on the
;;; names of procedures. [cco]
;;;
;;; Copyright (c) 2009 Joo ChurlSoo
;;;
;;; Permission is hereby granted, free of charge, to any person obtaining a copy of this
;;; software and associated documentation files (the "Software"), to deal in the
;;; Software without restriction, including without limitation the rights to use, copy,
;;; modify, merge, publish, distribute, sublicense, and/or sell copies of the Software,
;;; and to permit persons to whom the Software is furnished to do so, subject to the
;;; following conditions:
;;;
;;; The above copyright notice and this permission notice shall be included in all
;;; copies or substantial portions of the Software.
;;;
;;; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,
;;; INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A
;;; PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
;;; HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF
;;; CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE
;;; OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

(define-library (srfi 100)
  (import (scheme base) (scheme case-lambda)
          (only (skint) id? string->id id->string) ; escapes of syntax-rules
          (only (srfi 229 closure) add-procedure-tag find-procedure-tag))
  (export define-lambda-object)

(begin

(define (signal message . irritants)
  (apply error (string-append "define-lambda-object: " message) irritants))

;;; Groups

;; stands for a group as the tag of its objects; parents are group procedures
(define-record-type <group>
  (make-group parents)
  group?
  (parents group-parents))

(define object-key (list 'lambda-object))
(define group-key (list 'lambda-object-group))

;; is object made by a constructor of the group, or of one that has it for an ancestor?
(define (object-of-group? object group)
  (let ((tag (find-procedure-tag object-key object)))
    (and tag
         (let loop ((g (cdr tag)))
           (or (eq? g group)
               (let try ((parents (group-parents g)))
                 (and (pair? parents)
                      (or (loop (cdr (find-procedure-tag group-key (car parents))))
                          (try (cdr parents))))))))))

(define (check-duplicates message names)
  (let loop ((l names))
    (when (pair? l)
      (if (memq (car l) (cdr l)) (signal message (car l)))
      (loop (cdr l)))))

(define (check-parent parent name)
  (unless (find-procedure-tag group-key parent)
    (signal "parent is not a group" name)))

;; every item of the parent has to be among those of the new group
(define (check-items message name equal? items all)
  (for-each (lambda (item) (unless (member item all equal?) (signal message name item)))
            items))

(define (names items) (map car items))

;; These two return procedures that check one parent.
(define (check-unamendable writable readable required optional automatic common virtual hidden)
  (lambda (parent name)
    (define (check message equal? key all)
      (check-items message name equal? (parent key) all))
    (define (check-names message key all)
      (check-items message name eq? (names (parent key)) (names all)))
    (check-parent parent name)
    (check "incompatible read-write field" eq? 'read-write-field writable)
    (check "incompatible read-only field" eq? 'read-only-field readable)
    (check "incompatible required field" eq? 'required-field required)
    (check "incompatible optional field" equal? 'optional-field optional)
    (check "incompatible automatic field" equal? 'automatic-field automatic)
    (check-names "incompatible common field" 'common-field common)
    (check-names "incompatible virtual field" 'virtual-field virtual)
    (check-names "incompatible hidden field" 'hidden-field hidden)))

(define (check-amendable all)
  (lambda (parent name)
    (define (check items)
      (check-items "field of the parent is missing" name eq? items all))
    (check-parent parent name)
    (check (parent 'read-write-field))
    (check (parent 'read-only-field))
    (check (names (parent 'hidden-field)))))

(define (no-such-information key)
  (signal "groups have no such information" key))

;;; Arguments of constructors

(define (too-many-arguments args)
  (signal "too many arguments" args))

;; args without the name, and the value that comes after it, if it is there
(define (take-by-name name args default)
  (let loop ((l args) (head '()))
    (cond ((null? l) (values (default) args))
          ((not (and (symbol? (car l)) (pair? (cdr l))))
           (signal "argument is not a field name with a value after it" (car l)))
          ((eq? (car l) name) (values (cadr l) (append (reverse head) (cddr l))))
          (else (loop (cddr l) (cons (cadr l) (cons (car l) head)))))))

;; (constructor kind (required ...) ((optional default) ...) body)
(define-syntax constructor
  (syntax-rules ()
    ((_ kind (r ...) () body)
     (lambda (r ...) body))
    ((_ kind (r ...) optional body)
     (lambda (r ... . args) (take kind args optional body)))))

(define-syntax take
  (syntax-rules (by-position)
    ((_ kind args () body)
     (if (null? args) body (too-many-arguments args)))
    ((_ by-position args ((n default) . optional) body)
     (let ((n (if (pair? args) (car args) default))
           (args (if (pair? args) (cdr args) args)))
       (take by-position args optional body)))
    ((_ kind args ((n default) . optional) body)
     (let-values (((n args) (take-by-name 'n args (lambda () default))))
       (take kind args optional body)))))

;;; Objects

(define (absent field) (signal "absent field" field))

(define (not-writable field readable)
  (if (memq field readable) (signal "read-only field" field) (absent field)))

(define-syntax make-object
  (syntax-rules ()
    ((_ group (writable ...) ((readable value) ...))
     (add-procedure-tag object-key group
       (case-lambda
         ((field)
          (case field
            ((writable) writable) ...
            ((readable) value) ...
            (else (absent field))))
         ((field new)
          (case field
            ((writable) (set! writable new)) ...
            (else (not-writable field '(readable ...))))))))))

;;; The form

;; Groups are sorted into unamendable and amendable ones.
(define-syntax define-lambda-object
  (syntax-rules ()
    ((_ (name . parents) . fields) (sort-groups name () () parents fields))
    ((_ name . fields) (sort-fields (name () ()) () () () () () () () () fields))))

(define-syntax sort-groups
  (syntax-rules ()
    ((_ name fixed (g ...) ((p) . parents) fields)
     (sort-groups name fixed (g ... p) parents fields))
    ((_ name (g ...) amendable (p . parents) fields)
     (sort-groups name (g ... p) amendable parents fields))
    ((_ name fixed amendable () fields)
     (sort-fields (name fixed amendable) () () () () () () () () fields))))

;; The lists are of read-write fields; read-only ones, with the expressions for the value;
;; required ones; and, with the defaults, optional, automatic, common, virtual and hidden
;; ones. Required fields go first, then optional ones, and then the other three kinds.
(define-syntax sort-fields
  (syntax-rules (quote unquote quasiquote)
    ((_ g (w ...) ro r o a (c ...) v h (((,,n) d) . f))
     (sort-fields g (w ... n) ro r o a (c ... (n d)) v h f))
    ((_ g w (ro ...) r o a (c ...) v h ((,,n d) . f))
     (sort-fields g w (ro ... (n n)) r o a (c ... (n d)) v h f))
    ((_ g w ro r o (a ...) c v (h ...) ((',n d) . f))
     (sort-fields g w ro r o (a ... (n d)) c v (h ... (n d)) f))
    ((_ g w (ro ...) r o a c (v ...) h ((`,n d) . f))
     (sort-fields g w (ro ... (n d)) r o a c (v ... (n d)) h f))
    ((_ g (w ...) ro r o (a ...) c v h (((,n) d) . f))
     (sort-fields g (w ... n) ro r o (a ... (n d)) c v h f))
    ((_ g w (ro ...) r o (a ...) c v h ((,n d) . f))
     (sort-fields g w (ro ... (n n)) r o (a ... (n d)) c v h f))
    ((_ g w ro r (o ...) () () () (h ...) (('n d) . f))
     (sort-fields g w ro r (o ... (n d)) () () () (h ... (n d)) f))
    ((_ g (w ...) ro r (o ...) () () () h (((n) d) . f))
     (sort-fields g (w ... n) ro r (o ... (n d)) () () () h f))
    ((_ g w (ro ...) r (o ...) () () () h ((n d) . f))
     (sort-fields g w (ro ... (n n)) r (o ... (n d)) () () () h f))
    ((_ g (w ...) ro (r ...) () () () () () ((n) . f))
     (sort-fields g (w ... n) ro (r ... n) () () () () () f))
    ((_ g w (ro ...) (r ...) () () () () () ((... id? n) . f))
     (sort-fields g w (ro ... (n n)) (r ... n) () () () () () f))
    ((_ g w ro r o a c v h ())
     (define-group g w ro r o a c v h))
    ((_ g w ro r o a c v h (field . f))
     (syntax-error "define-lambda-object: invalid or misplaced field" field))))

(define-syntax define-group
  (syntax-rules ()
    ((_ (name (fixed ...) (amendable ...)) (w ...) ((ro value) ...) (r ...)
        ((o od) ...) ((a ad) ...) ((c cd) ...) ((v vd) ...) ((h hd) ...))
     (define-values
       (name
        (... string->id (... string-append "make-" (... id->string name)) name)
        (... string->id (... string-append "make-" (... id->string name) "-by-name") name)
        (... string->id (... string-append (... id->string name) "?") name))
       (let ()
         (define parents
           (begin
             (check-duplicates "duplicate group" '(name fixed ... amendable ...))
             (check-duplicates "duplicate field" '(w ... ro ... h ...))
             (let ((check ; no repeated list may be in a repeated template
                    (check-unamendable '(w ...) '(ro ...) '(r ...) '((o od) ...)
                      '((c cd) ... (v vd) ... (a ad) ...) '((c cd) ...) '((v vd) ...) '((h hd) ...))))
               (check fixed 'fixed) ... #t)
             (let ((check (check-amendable '(w ... ro ... h ...))))
               (check amendable 'amendable) ... #t)
             (list fixed ... amendable ...)))
         (define group (make-group parents))
         (define constructors
           (let* ((c cd) ...)
             (list (constructor by-position (r ...) ((o od) ...)
                     (let* ((a ad) ...)
                       (make-object group (w ...) ((ro value) ...))))
                   (constructor by-name (r ...) ((o od) ...)
                     (let* ((a ad) ...)
                       (make-object group (w ...) ((ro value) ...)))))))
         (define (predicate object) (object-of-group? object group))
         (values
           (add-procedure-tag group-key group
             (lambda (key)
               (case key
                 ((parent) parents)
                 ((constructor) constructors)
                 ((predicate) predicate)
                 ((read-write-field) '(w ...))
                 ((read-only-field) '(ro ...))
                 ((required-field) '(r ...))
                 ((optional-field) '((o od) ...))
                 ((automatic-field) '((c cd) ... (v vd) ... (a ad) ...))
                 ((common-field) '((c cd) ...))
                 ((virtual-field) '((v vd) ...))
                 ((hidden-field) '((h hd) ...))
                 (else (no-such-information key)))))
           (car constructors) (cadr constructors) predicate))))))

))
