;; SRFI 275: character sets [cco]

(define-library (srfi 275 char-sets)
  (import (scheme base) (srfi 14))
  (export
    char-set:path char-set:scheme
    char-set:gen-delims char-set:sub-delims char-set:reserved
    char-set:uri char-set:uri-unreserved char-set:uri-userinfo char-set:uri-reg-name
    char-set:uri-segment char-set:uri-query char-set:uri-fragment
    char-set:iri char-set:iri-unreserved char-set:ucschar char-set:iri-private
    char-set:iri-userinfo char-set:iri-reg-name
    char-set:iri-segment char-set:iri-query char-set:iri-fragment)

(begin

(define union char-set-union)
(define alphanumeric
  (char-set-intersection char-set:letter+digit char-set:ascii))

(define char-set:gen-delims (string->char-set ":/?#[]@"))
(define char-set:sub-delims (string->char-set "!$&'()*+,;="))
(define char-set:reserved (union char-set:gen-delims char-set:sub-delims))
(define char-set:scheme (union alphanumeric (string->char-set "+-.")))

(define char-set:uri-unreserved (union alphanumeric (string->char-set "-._~")))
(define char-set:uri (union char-set:reserved char-set:uri-unreserved))

;; In an 8-bit build, the bytes of UTF-8 stand for the characters outside of
;; ASCII; the private ones cannot be told from the rest
(define char-set:ucschar
  (cond-expand
    (full-unicode
      (let loop ((plane 14)
                 (set (union (ucs-range->char-set #xA0 #xD800)
                         (ucs-range->char-set #xF900 #xFDD0)
                         (ucs-range->char-set #xFDF0 #xFFF0))))
        (if (eqv? plane 0)
            set
            (let ((start (* plane #x10000)))
              (loop (- plane 1)
                    (union set (ucs-range->char-set (if (eqv? plane 14) #xE1000 start)
                                                (+ start #xFFFE))))))))
    (else (ucs-range->char-set #x80 #x100))))

(define char-set:iri-private
  (cond-expand
    (full-unicode
      (union (ucs-range->char-set #xE000 #xF900)
         (ucs-range->char-set #xF0000 #xFFFFE)
         (ucs-range->char-set #x100000 #x10FFFE)))
    (else char-set:empty)))

(define char-set:iri-unreserved
  (let ((set (union char-set:uri-unreserved char-set:ucschar)))
    (cond-expand
      (full-unicode ; section 4.1 of RFC 3987: no bidirectional formatting
        (char-set-difference set (ucs-range->char-set #x200E #x2010)
                                 (ucs-range->char-set #x202A #x202F)))
      (else set))))

(define char-set:iri (union char-set:reserved char-set:iri-unreserved char-set:iri-private))

(define char-set:path (union char-set:uri char-set:ucschar))

(define (reg-name unreserved) (union unreserved char-set:sub-delims))
(define (userinfo unreserved) (char-set-adjoin (reg-name unreserved) #\:))
(define (segment unreserved) (char-set-adjoin (reg-name unreserved) #\: #\@))
(define (query unreserved) (char-set-adjoin (segment unreserved) #\/ #\?))

(define char-set:uri-userinfo (userinfo char-set:uri-unreserved))
(define char-set:uri-reg-name (reg-name char-set:uri-unreserved))
(define char-set:uri-segment (segment char-set:uri-unreserved))
(define char-set:uri-query (query char-set:uri-unreserved))
(define char-set:uri-fragment char-set:uri-query)

(define char-set:iri-userinfo (userinfo char-set:iri-unreserved))
(define char-set:iri-reg-name (reg-name char-set:iri-unreserved))
(define char-set:iri-segment (segment char-set:iri-unreserved))
(define char-set:iri-query (union (query char-set:iri-unreserved) char-set:iri-private))
(define char-set:iri-fragment (query char-set:iri-unreserved))

))
