;; SRFI 275: the IRI interface [cco]

(define-library (srfi 275 iri)
  (import (scheme base) (srfi 275 internal) (srfi 275 char-sets))
  (export
    string->iri string->non-relative-iri string->rfc3987-absolute-iri
    get-iri get-non-relative-iri get-rfc3987-absolute-iri
    empty-iri iri? relative-iri? non-relative-iri? rfc3987-absolute-iri?
    iri=? iri->string
    iri-scheme iri-user iri-host iri-port iri-authority iri-username+password
    iri-path iri-query iri-fragment
    update-iri-scheme update-iri-user update-iri-host update-iri-port
    update-iri-authority update-iri-path update-iri-query update-iri-fragment
    iri-path-segment-ref iri-path-segment-update
    char-set:iri char-set:iri-unreserved char-set:ucschar char-set:iri-private
    char-set:gen-delims char-set:sub-delims char-set:reserved
    char-set:scheme char-set:iri-userinfo char-set:iri-reg-name
    char-set:iri-segment char-set:iri-query char-set:iri-fragment)

(begin

(define (check who x) (check-ident who 'iri x))

(define string->iri (string-parser "string->iri" 'iri #f))
(define string->non-relative-iri
  (string-parser "string->non-relative-iri" 'iri 'scheme))
(define string->rfc3987-absolute-iri
  (string-parser "string->rfc3987-absolute-iri" 'iri 'absolute))

(define get-iri (port-parser "get-iri" 'iri #f))
(define get-non-relative-iri (port-parser "get-non-relative-iri" 'iri 'scheme))
(define get-rfc3987-absolute-iri
  (port-parser "get-rfc3987-absolute-iri" 'iri 'absolute))

(define (iri->string iri) (ident-string (check "iri->string" iri)))

(define (empty-iri) (make-ident 'iri #f #f #f #f (relative '()) #f #f))

(define (iri? x) (and (ident? x) (eq? (ident-kind x) 'iri)))
(define (relative-iri? x) (and (iri? x) (not (ident-scheme x))))
(define (non-relative-iri? x) (and (iri? x) (string? (ident-scheme x))))
(define (rfc3987-absolute-iri? x)
  (and (non-relative-iri? x) (not (ident-fragment x))))

(define iri=? (n-ary (lambda (x) (check "iri=?" x)) same-ident?))

(define (iri-scheme iri)
  (or (ident-scheme (check "iri-scheme" iri))
      (fail "iri-scheme" "relative reference has no scheme" iri)))
(define (iri-user iri) (ident-user (check "iri-user" iri)))
(define (iri-host iri) (ident-host (check "iri-host" iri)))
(define (iri-port iri) (ident-port (check "iri-port" iri)))
(define (iri-path iri) (ident-path (check "iri-path" iri)))
(define (iri-query iri) (ident-query (check "iri-query" iri)))
(define (iri-fragment iri) (ident-fragment (check "iri-fragment" iri)))

(define (iri-authority iri)
  (check "iri-authority" iri)
  (values (ident-user iri) (ident-host iri) (ident-port iri)))

(define (iri-username+password iri)
  (split-user (ident-user (check "iri-username+password" iri))))

(define (update-iri-scheme iri str)
  (check "update-iri-scheme" iri)
  (if (ident-scheme iri)
      (with-scheme iri (scheme-canon "update-iri-scheme" str iri))
      (fail "update-iri-scheme" "relative reference has no scheme" iri)))

(define (check-port who obj)
  (if (or (not obj) (and (exact-integer? obj) (>= obj 0)))
      obj
      (fail who "port is neither a non-negative integer nor #f" obj)))

;; IRRITANTS are the arguments of the setter
(define (set-authority who iri user host port . irritants)
  (let* ((user (string-canon who user (spec:user 'iri)))
         (host (host-canon who 'iri host))
         (port (check-port who port)))
    (if (path-fits? (ident-path iri) (ident-scheme iri) (or user host port))
        (with-authority iri user host port)
        (apply fail who "authority is in conflict with the path" irritants))))

(define (update-iri-user iri obj)
  (check "update-iri-user" iri)
  (set-authority "update-iri-user" iri obj (ident-host iri) (ident-port iri) iri obj))

(define (update-iri-host iri obj)
  (check "update-iri-host" iri)
  (set-authority "update-iri-host" iri (ident-user iri) obj (ident-port iri) iri obj))

(define (update-iri-port iri obj)
  (check "update-iri-port" iri)
  (set-authority "update-iri-port" iri (ident-user iri) (ident-host iri) obj iri obj))

(define (update-iri-authority iri user host port)
  (check "update-iri-authority" iri)
  (set-authority "update-iri-authority" iri user host port iri user host port))

(define (canon-segment who str)
  (string-canon who str (spec:segment 'iri)))

(define (fitted who iri path . irritants)
  (if (ident-path-fits? iri path)
      (with-path iri path)
      (apply fail who "path is in conflict with the other components" irritants)))

(define (update-iri-path iri path)
  (check "update-iri-path" iri)
  (check-path "update-iri-path" path)
  (fitted "update-iri-path" iri
    (make-path (path-absolute? path)
               (map (lambda (s) (canon-segment "update-iri-path" s)) (path-list path)))
    iri path))

(define (update-iri-query iri obj)
  (check "update-iri-query" iri)
  (with-query iri (string-canon "update-iri-query" obj (spec:query 'iri))))

(define (update-iri-fragment iri obj)
  (check "update-iri-fragment" iri)
  (with-fragment iri (string-canon "update-iri-fragment" obj (spec:fragment 'iri))))

(define (iri-path-segment-ref iri i)
  (let ((segments (path-list (ident-path (check "iri-path-segment-ref" iri)))))
    (if (and (exact-integer? i) (<= 0 i) (< i (length segments)))
        (list-ref segments i)
        (fail "iri-path-segment-ref" "index is out of range" i iri))))

(define (iri-path-segment-update iri i str)
  (check "iri-path-segment-update" iri)
  (fitted "iri-path-segment-update" iri
    (update-segment "iri-path-segment-update" (ident-path iri) i str
      (lambda (str) (canon-segment "iri-path-segment-update" str)))
    iri i str))

))
