;; SRFI 275: the URI interface [cco]

(define-library (srfi 275 uri)
  (import (scheme base) (srfi 275 internal) (srfi 275 char-sets))
  (export
    string->uri string->non-relative-uri string->rfc3986-absolute-uri
    get-uri get-non-relative-uri get-rfc3986-absolute-uri
    empty-uri uri? relative-uri? non-relative-uri? rfc3986-absolute-uri?
    uri=? uri->string
    uri-scheme uri-user uri-host uri-port uri-authority uri-username+password
    uri-path uri-query uri-fragment
    update-uri-scheme update-uri-user update-uri-host update-uri-port
    update-uri-authority update-uri-path update-uri-query update-uri-fragment
    uri-path-segment-ref uri-path-segment-update
    char-set:uri char-set:uri-unreserved
    char-set:gen-delims char-set:sub-delims char-set:reserved
    char-set:scheme char-set:uri-userinfo char-set:uri-reg-name
    char-set:uri-segment char-set:uri-query char-set:uri-fragment)

(begin

(define (check who x) (check-ident who 'uri x))

(define string->uri (string-parser "string->uri" 'uri #f))
(define string->non-relative-uri
  (string-parser "string->non-relative-uri" 'uri 'scheme))
(define string->rfc3986-absolute-uri
  (string-parser "string->rfc3986-absolute-uri" 'uri 'absolute))

(define get-uri (port-parser "get-uri" 'uri #f))
(define get-non-relative-uri (port-parser "get-non-relative-uri" 'uri 'scheme))
(define get-rfc3986-absolute-uri
  (port-parser "get-rfc3986-absolute-uri" 'uri 'absolute))

(define (uri->string uri) (ident-string (check "uri->string" uri)))

(define (empty-uri) (make-ident 'uri #f #f #f #f (relative '()) #f #f))

(define (uri? x) (and (ident? x) (eq? (ident-kind x) 'uri)))
(define (relative-uri? x) (and (uri? x) (not (ident-scheme x))))
(define (non-relative-uri? x) (and (uri? x) (string? (ident-scheme x))))
(define (rfc3986-absolute-uri? x)
  (and (non-relative-uri? x) (not (ident-fragment x))))

(define uri=? (n-ary (lambda (x) (check "uri=?" x)) same-ident?))

(define (uri-scheme uri)
  (or (ident-scheme (check "uri-scheme" uri))
      (fail "uri-scheme" "relative reference has no scheme" uri)))
(define (uri-user uri) (ident-user (check "uri-user" uri)))
(define (uri-host uri) (ident-host (check "uri-host" uri)))
(define (uri-port uri) (ident-port (check "uri-port" uri)))
(define (uri-path uri) (ident-path (check "uri-path" uri)))
(define (uri-query uri) (ident-query (check "uri-query" uri)))
(define (uri-fragment uri) (ident-fragment (check "uri-fragment" uri)))

(define (uri-authority uri)
  (check "uri-authority" uri)
  (values (ident-user uri) (ident-host uri) (ident-port uri)))

(define (uri-username+password uri)
  (split-user (ident-user (check "uri-username+password" uri))))

(define (update-uri-scheme uri str)
  (check "update-uri-scheme" uri)
  (if (ident-scheme uri)
      (with-scheme uri (scheme-canon "update-uri-scheme" str uri))
      (fail "update-uri-scheme" "relative reference has no scheme" uri)))

(define (check-port who obj)
  (if (or (not obj) (and (exact-integer? obj) (>= obj 0)))
      obj
      (fail who "port is neither a non-negative integer nor #f" obj)))

;; IRRITANTS are the arguments of the setter
(define (set-authority who uri user host port . irritants)
  (let* ((user (string-canon who user (spec:user 'uri)))
         (host (host-canon who 'uri host))
         (port (check-port who port)))
    (if (path-fits? (ident-path uri) (ident-scheme uri) (or user host port))
        (with-authority uri user host port)
        (apply fail who "authority is in conflict with the path" irritants))))

(define (update-uri-user uri obj)
  (check "update-uri-user" uri)
  (set-authority "update-uri-user" uri obj (ident-host uri) (ident-port uri) uri obj))

(define (update-uri-host uri obj)
  (check "update-uri-host" uri)
  (set-authority "update-uri-host" uri (ident-user uri) obj (ident-port uri) uri obj))

(define (update-uri-port uri obj)
  (check "update-uri-port" uri)
  (set-authority "update-uri-port" uri (ident-user uri) (ident-host uri) obj uri obj))

(define (update-uri-authority uri user host port)
  (check "update-uri-authority" uri)
  (set-authority "update-uri-authority" uri user host port uri user host port))

(define (canon-segment who str)
  (string-canon who str (spec:segment 'uri)))

(define (fitted who uri path . irritants)
  (if (ident-path-fits? uri path)
      (with-path uri path)
      (apply fail who "path is in conflict with the other components" irritants)))

(define (update-uri-path uri path)
  (check "update-uri-path" uri)
  (check-path "update-uri-path" path)
  (fitted "update-uri-path" uri
    (make-path (path-absolute? path)
               (map (lambda (s) (canon-segment "update-uri-path" s)) (path-list path)))
    uri path))

(define (update-uri-query uri obj)
  (check "update-uri-query" uri)
  (with-query uri (string-canon "update-uri-query" obj (spec:query 'uri))))

(define (update-uri-fragment uri obj)
  (check "update-uri-fragment" uri)
  (with-fragment uri (string-canon "update-uri-fragment" obj (spec:fragment 'uri))))

(define (uri-path-segment-ref uri i)
  (let ((segments (path-list (ident-path (check "uri-path-segment-ref" uri)))))
    (if (and (exact-integer? i) (<= 0 i) (< i (length segments)))
        (list-ref segments i)
        (fail "uri-path-segment-ref" "index is out of range" i uri))))

(define (uri-path-segment-update uri i str)
  (check "uri-path-segment-update" uri)
  (fitted "uri-path-segment-update" uri
    (update-segment "uri-path-segment-update" (ident-path uri) i str
      (lambda (str) (canon-segment "uri-path-segment-update" str)))
    uri i str))

))
