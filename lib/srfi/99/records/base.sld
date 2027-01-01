;;; What the procedural and the inspection layer of SRFI 99 have in common. This
;;; library is not a part of the SRFI.
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; A record is a record of the system whose type is the rtd itself. The fields of
;;; the parent come first. After all the fields there is one more slot, with a number
;;; that no other record has: the SRFI requires that equal? tells two records apart,
;;; and equal? of SKINT compares records by their contents.
;;;
;;; Only the records made here are records for record?, not those of R7RS. Types that
;;; are sealed, opaque or nongenerative, an optional extension, are not supported.

(define-library (srfi 99 records base)
  (import (rename (scheme base) (define-record-type define-base-record-type))
          (scheme case-lambda)
          (rename (only (skint) record? make-record record-ref record-set!
                        record-type-descriptor)
            (record? base:record?)))
  (export make-rtd rtd? rtd-constructor rtd-predicate rtd-accessor rtd-mutator
          record? record-rtd rtd-name rtd-parent rtd-field-names rtd-all-field-names
          rtd-field-mutable?)

(begin

;; fields is a list of (name . mutable?), for the fields of this type only;
;; size is the number of all fields, and start the index of the first of these
(define-base-record-type <rtd>
  (%make-rtd name parent fields start size)
  rtd?
  (name %rtd-name)
  (parent %rtd-parent)
  (fields rtd-fields)
  (start rtd-start)
  (size rtd-size))

(define (check-rtd rtd)
  (unless (rtd? rtd) (error "not a record-type descriptor" rtd)))

(define (parse-field spec)
  (cond ((symbol? spec) (cons spec #t))
        ((and (list? spec) (= (length spec) 2) (symbol? (cadr spec))
              (memq (car spec) '(mutable immutable)))
         (cons (cadr spec) (eq? (car spec) 'mutable)))
        (else (error "invalid field specifier" spec))))

(define (check-distinct names)
  (unless (null? names)
    (if (memq (car names) (cdr names))
        (error "field is specified more than once" (car names)))
    (check-distinct (cdr names))))

(define make-rtd
  (case-lambda
    ((name fieldspecs) (make-rtd name fieldspecs #f))
    ((name fieldspecs parent)
     (unless (symbol? name) (error "name of a record type is not a symbol" name))
     (unless (vector? fieldspecs) (error "field specifiers are not a vector" fieldspecs))
     (if parent (check-rtd parent))
     (let ((fields (map parse-field (vector->list fieldspecs)))
           (start (if parent (rtd-size parent) 0)))
       (check-distinct (map car fields))
       (%make-rtd name parent fields start (+ start (length fields)))))))

(define (rtd-name rtd) (check-rtd rtd) (%rtd-name rtd))
(define (rtd-parent rtd) (check-rtd rtd) (%rtd-parent rtd))

(define (rtd-field-names rtd)
  (check-rtd rtd)
  (list->vector (map car (rtd-fields rtd))))

(define (rtd-all-field-names rtd)
  (check-rtd rtd)
  (let loop ((rtd rtd) (names '()))
    (if rtd
        (loop (%rtd-parent rtd) (append (map car (rtd-fields rtd)) names))
        (list->vector names))))

;; calls proc with the index of the field and whether it is mutable; a field of the
;; type itself shadows a field of its parent
(define (find-field rtd name proc)
  (check-rtd rtd)
  (let type-loop ((type rtd))
    (if type
        (let loop ((fields (rtd-fields type)) (index (rtd-start type)))
          (cond ((null? fields) (type-loop (%rtd-parent type)))
                ((eq? (caar fields) name) (proc index (cdar fields)))
                (else (loop (cdr fields) (+ index 1)))))
        (error "no such field in the record type" name (%rtd-name rtd)))))

(define (rtd-field-mutable? rtd field)
  (find-field rtd field (lambda (index mutable?) mutable?)))

(define (record? obj)
  (and (base:record? obj) (rtd? (record-type-descriptor obj))))

(define (record-rtd record)
  (unless (record? record) (error "not a record" record))
  (record-type-descriptor record))

(define (instance? obj rtd)
  (and (base:record? obj)
       (let ((type (record-type-descriptor obj)))
         (or (eq? type rtd)
             (and (rtd? type)
                  (let loop ((type (%rtd-parent type)))
                    (and type
                         (or (eq? type rtd) (loop (%rtd-parent type))))))))))

(define (check-instance obj rtd)
  (unless (instance? obj rtd)
    (error "not a record of the type" obj (%rtd-name rtd))))

(define record-count 0)

(define (new-record rtd)
  (let* ((size (rtd-size rtd)) (record (make-record rtd (+ size 1) #f)))
    (set! record-count (+ record-count 1))
    (record-set! record size record-count)
    record))

(define (check-count ok? rtd args)
  (unless ok?
    (error "wrong number of arguments for a constructor" (%rtd-name rtd) args)))

(define rtd-constructor
  (case-lambda
    ((rtd)
     (check-rtd rtd)
     (let ((size (rtd-size rtd)))
       (lambda args
         (let ((record (new-record rtd)))
           (let loop ((index 0) (l args))
             (cond ((pair? l)
                    (check-count (< index size) rtd args)
                    (record-set! record index (car l))
                    (loop (+ index 1) (cdr l)))
                   (else (check-count (= index size) rtd args))))
           record))))
    ((rtd fieldspecs)
     (let* ((names (vector->list fieldspecs))
            (index-of (lambda (name) (find-field rtd name (lambda (index mutable?) index))))
            (indexes (map index-of names)))
       (check-distinct names)
       (lambda args
         (let ((record (new-record rtd)))
           (let loop ((indexes indexes) (l args))
             (cond ((and (pair? l) (pair? indexes))
                    (record-set! record (car indexes) (car l))
                    (loop (cdr indexes) (cdr l)))
                   (else (check-count (and (null? l) (null? indexes)) rtd args))))
           record))))))

(define (rtd-predicate rtd)
  (check-rtd rtd)
  (lambda (obj) (instance? obj rtd)))

(define (rtd-accessor rtd field)
  (find-field rtd field
    (lambda (index mutable?)
      (lambda (record)
        (check-instance record rtd)
        (record-ref record index)))))

(define (rtd-mutator rtd field)
  (find-field rtd field
    (lambda (index mutable?)
      (unless mutable? (error "field is immutable" field (%rtd-name rtd)))
      (lambda (record value)
        (check-instance record rtd)
        (record-set! record index value)))))

))
