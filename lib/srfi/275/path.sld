;; SRFI 275: basic paths [cco]

(define-library (srfi 275 path)
  (import (scheme base) (scheme case-lambda) (srfi 14) (srfi 275 internal) (srfi 275 char-sets))
  (export
    empty-path empty-absolute-path build-path
    list->relative-path list->absolute-path
    string->path string->relative-path string->absolute-path
    path? path-string? relative-path? absolute-path? empty-path?
    rfc3987-path-rootless? rfc3987-path-noscheme?
    rfc3987-path-abempty? rfc3987-path-absolute?
    path-length path-ref path-update path=?
    remove-dot-segments merge-paths path->string path-segments
    char-set:path)

(begin

(define (empty-path) (relative '()))
(define (empty-absolute-path) (absolute '()))

(define (relative-path? x) (and (path? x) (not (path-absolute? x))))
(define (absolute-path? x) (and (path? x) (path-absolute? x)))
(define (empty-path? x) (and (relative-path? x) (null? (path-list x))))

(define (rfc3987-path-rootless? x)
  (and (relative-path? x) (pair? (path-list x))))

(define (rfc3987-path-noscheme? x)
  (and (rfc3987-path-rootless? x) (path-fits? x #f #f)))

(define (rfc3987-path-abempty? x)
  (or (absolute-path? x) (empty-path? x)))

(define (rfc3987-path-absolute? x)
  (and (absolute-path? x) (path-fits? x #f #f)))

(define (path-length path)
  (length (path-list (check-path "path-length" path))))

(define (path-segments path)
  (list-copy (path-list (check-path "path-segments" path))))

(define (path-ref path k)
  (let ((segments (path-list (check-path "path-ref" path))))
    (if (and (exact-integer? k) (<= 0 k) (< k (length segments)))
        (list-ref segments k)
        (fail "path-ref" "index is out of range" k path))))

(define (path-update path k str)
  (update-segment "path-update" (check-path "path-update" path) k str
    (lambda (str) (segment-canon "path-update" str))))

(define path=?
  (n-ary (lambda (x) (check-path "path=?" x))
         (lambda (x y)
           (and (eq? (path-absolute? x) (path-absolute? y))
                (equal? (path-list x) (path-list y))))))

(define (path->string path) (path-string (check-path "path->string" path)))

(define (path-string? x)
  (or (path? x)
      (and (string? x)
           (let loop ((i 0))
             (or (= i (string-length x))
                 (and (char-set-contains? char-set:path (string-ref x i))
                      (loop (+ i 1))))))))

(define (check-string who x)
  (if (string? x) x (fail who "argument is not a string" x)))

(define (parse who str)
  (path-from who str 0 (string-length str) spec:path #t))

(define (string->path str)
  (parse "string->path" (check-string "string->path" str)))

;; A relative path that could be taken for one with a scheme gets a dot first
(define (relative* segments noscheme?)
  (let ((path (relative segments)))
    (if (and noscheme? (not (path-fits? path #f #f)))
        (relative (cons "." segments))
        path)))

(define (string->relative-path str . noscheme?)
  (define path (parse "string->relative-path" (check-string "string->relative-path" str)))
  (if (path-absolute? path)
      (fail "string->relative-path" "path starts with a slash" str))
  (relative* (path-list path) (and (pair? noscheme?) (car noscheme?))))

(define (string->absolute-path str . nonempty-init?)
  (define path (parse "string->absolute-path" (check-string "string->absolute-path" str)))
  (unless (path-absolute? path)
    (fail "string->absolute-path" "path does not start with a slash" str))
  (if (and (pair? nonempty-init?) (car nonempty-init?) (not (rfc3987-path-absolute? path)))
      (fail "string->absolute-path" "first segment is empty" str))
  path)

;; IRRITANTS follow the segment and its position
(define (segments who lst nonempty? . irritants)
  (unless (list? lst) (fail who "argument is not a list" lst))
  (let loop ((l lst) (i 0) (acc '()))
    (cond ((null? l) (reverse acc))
          ((not (string? (car l)))
           (apply fail who "segment is not a string" (car l) i irritants))
          ((and nonempty? (eqv? i 0) (string=? (car l) ""))
           (apply fail who "first segment is empty" (car l) i irritants))
          (else (loop (cdr l) (+ i 1) (cons (segment-canon who (car l)) acc))))))

(define (list->relative-path lst . noscheme?)
  (relative* (segments "list->relative-path" lst #t lst)
             (and (pair? noscheme?) (car noscheme?))))

(define (list->absolute-path lst . nonempty-init?)
  (absolute (segments "list->absolute-path" lst
                      (and (pair? nonempty-init?) (car nonempty-init?)) lst)))

(define (but-last l) ; of a list which may be empty
  (if (pair? l) (reverse (cdr (reverse l))) '()))

(define (merge base list)
  (append (but-last (path-list base)) list))

;; With nothing to add, the base is the answer
(define build-path
  (case-lambda
    (() (empty-path))
    ((base . more)
     (cond ((string? base) (relative (segments "build-path" (cons base more) #t)))
           ((not (path? base))
            (fail "build-path" "argument is neither a path nor a string" base))
           ((null? more) base)
           ((path-absolute? base)
            (absolute (merge base (segments "build-path" more #f))))
           (else
             (let ((first? (null? (but-last (path-list base)))))
               (relative (merge base (segments "build-path" more first?)))))))))

(define (remove-dot-segments path)
  (remove-dots (check-path "remove-dot-segments" path)))

(define (merge-paths base path . base-has-authority?)
  (check-path "merge-paths" base)
  (check-path "merge-paths" path)
  (cond ((empty-path? base)
         (if (and (pair? base-has-authority?) (car base-has-authority?))
             (absolute (path-list path))
             path))
        ((path-absolute? base) (absolute (merge base (path-list path))))
        (else
          (let ((l (merge base (path-list path))))
            (if (and (pair? l) (string=? (car l) ""))
                (absolute (cdr l))
                (relative l))))))

))
