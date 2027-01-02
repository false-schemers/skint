;;; Tests for SRFI 275 [cco]

(import (scheme base) (scheme char) (scheme write) (scheme cxr) (scheme case-lambda)
  (scheme process-context)
  (rename (only (srfi 1) take drop remove drop-right last map! cons* every any iota partition)
          (take list-take) (drop list-drop) (remove list-remove))
  (only (srfi 13) string-take string-drop string-null? string-join string-index
        string-concatenate string-concatenate-reverse reverse-list->string
        string-fold-right string-any)
  (srfi 14)
  (only (srfi 158) circular-generator gremove gmap gdrop)
  (only (srfi 194) make-random-integer-generator gsampling)
  (only (srfi 27) random-integer)
  (srfi 275)
  (only (skint) format flonum->string fx+ fx- fx* fx/ fx=? fx<? fx>? fx<=? fxzero?))
(include "test.scm")

(test-begin "srfi-275")

;; the irritants of an error
(define-syntax irritants
  (syntax-rules ()
    ((_ expr) (guard (x ((error-object? x) (error-object-irritants x))) (list 'value expr)))))

(define-syntax values->list
  (syntax-rules () ((_ e) (call-with-values (lambda () e) list))))

(define (uri s) (string->uri s))
(define (iri s) (string->iri s))

(test-group "Predicates and components"
  (define all
    (map iri '("http://example.org/ex?cond" "http://example.org/ex#title"
               "//example.org/ex?cond" "//example.org/ex#title")))
  (test '(#t #f #f #f) (map rfc3987-absolute-iri? all))
  (test '(#t #t #f #f) (map non-relative-iri? all))
  (test '(#f #f #t #t) (map relative-iri? all))
  (test '(#t #t #t #t) (map iri? all))
  (test '(#f #f #f #f) (map uri? all))
  (test '(#f #f #f) (map (lambda (p) (p "urn:a")) (list iri? relative-iri? non-relative-iri?)))
  (test '(#f #f #f) (map (lambda (p) (p (uri "urn:a")))
                         (list iri? rfc3987-absolute-iri? non-relative-iri?)))
  (test #t (iri=? (iri "") (empty-iri)))
  (test #t (uri=? (empty-uri) (uri "") (empty-uri)))
  (test "" (uri->string (empty-uri)))
  (test-error (iri-scheme (iri "a/b/c")))
  (test "urn" (iri-scheme (iri "urn:a/b/c")))
  (test '(#f "example.org" 8080) (values->list (iri-authority (iri "http://example.org:8080/x"))))
  (test '("foo%3Abar" "qux") (values->list (iri-username+password (iri "//foo%3Abar:qux@host"))))
  (test '("" #f) (values->list (uri-username+password (uri "//@host"))))
  (test-error (uri-host (iri "//a")))
  (test-error (iri-path (uri "//a")))
  (test #f (uri=? (uri "http://example.org?a") (uri "http://example.org?")))
  (test #t (uri=? (uri "http://example.org:") (uri "http://example.org")))
  (test #f (uri=? (uri "a") (uri "a") (uri "b")))
  (test #f (uri=? (uri "a") (uri "b") (uri "b")))
  (test-error (uri=? (uri "a") (iri "a"))))

(test-group "Parsing"
  (test '(#\space 8) (irritants (uri "http://a b")))
  (test '(#\space 8) (irritants (uri "http://a b:c")))
  (test '(#\: 2) (irritants (uri "1a:b")))
  (test '(#\: 0) (irritants (uri ":a")))
  (test '(#\^ 2) (irritants (uri "a?^")))
  (test '(#\# 1) (irritants (uri "##")))
  (test '(#\x 11) (irritants (uri "http://[1::x]")))
  (test '(#\[ 8) (irritants (uri "http://a[::]")))
  (test '(#\x 11) (irritants (uri "http://[::]x")))
  (test '(#\a 9) (irritants (uri "http://h:a")))
  (test '(#\% 2) (irritants (uri "a%%41")))
  (test #t (let ((l (irritants (uri "a%4")))) (and (eof-object? (car l)) (eqv? (cadr l) 3))))
  (test '(#\/ 3) (irritants (uri "a%4/b")))
  (test '(#xC0 1) (irritants (uri "a%C0%A0b")))
  (test '(#x80 4) (irritants (iri "a%E0%80%A9b")))
  (test '(#x80 4) (irritants (iri "a%F0%80%80%A0b")))
  (test '(#xA0 5) (irritants (iri "ab%ED%A0%80"))) ; a surrogate
  (test '(#xA9 1) (irritants (iri "a%A9")))
  (test '(#x90 4) (irritants (iri "a%F4%90%80%80")))
  (test "%F4%8F%BF%BF" (iri-query (iri "?%f4%8f%bf%bf")))
  (test "/a%2Fb" (uri->string (uri "/a%2fb")))
  (test "urn:/some/where/place" (uri->string (string->rfc3986-absolute-uri "urn:/some/where/place")))
  (test '(#\# 18) (irritants (string->rfc3987-absolute-iri "http://example.org#fragment")))
  (test "http://example.org#fragment"
        (iri->string (string->non-relative-iri "http://example.org#fragment")))
  (test '(#\/ 0) (irritants (string->non-relative-iri "/some/where/place")))
  (test #t (let ((l (irritants (string->non-relative-iri "some"))))
             (and (eof-object? (car l)) (eqv? (cadr l) 4))))
  (test #t (let ((l (irritants (string->rfc3986-absolute-uri ""))))
             (and (eof-object? (car l)) (eqv? (cadr l) 0))))
  (test '(#\_ 1) (irritants (string->non-relative-iri "a_b:c")))
  (test "[v1F.a:b]" (uri-host (uri "//[v1F.a:b]/")))
  (test-error (uri "//[v.a]"))
  (test-error (uri "//[v1.]"))
  (test-error (uri "//[1.2.3.4]"))
  (test-error (uri "//[::1.2.3.04]"))
  (test-error (uri "//[::1.2.3.256]"))
  (test-error (uri "//[1:2:3:4:5:6:7::8]"))
  (test "[1:2:3:4:5:6:7::]" (uri-host (uri "//[1:2:3:4:5:6:7::]")))
  (test-error (uri "//[:1]"))
  (test-error (uri "//[1:]"))
  (test '("u" #f #f) (values->list (uri-authority (uri "//u@:"))))
  (test-error (uri "http://a/é"))
  (test "é" (iri-host (iri "//é")))
  (test-error (uri 1)))

(test-group "Reading from a port"
  (define in (open-input-string "<http://example.org/a> <urn:b> <x y> <z"))
  (test #\< (read-char in))
  (test "http://example.org/a" (iri->string (get-iri in #\>)))
  (test '(#\> #\space #\<) (let* ((a (read-char in)) (b (read-char in)) (c (read-char in))) (list a b c)))
  (test "urn:b" (uri->string (get-rfc3986-absolute-uri in #\>)))
  (test " <" (begin (read-char in) (read-string 2 in)))
  (test '(#\space 1) (irritants (get-uri in #\>)))
  (test " y> <" (read-string 5 in))
  (test #t (let ((l (irritants (get-uri in #\>)))) (and (eof-object? (car l)) (eqv? (cadr l) 1))))
  (test "urn:/some/where/place"
        (iri->string (get-non-relative-iri (open-input-string "urn:/some/where/place"))))
  (test "" (uri->string (get-uri (open-input-string ""))))
  (test-error (get-uri (open-input-bytevector (bytevector)))))

(test-group "Setters"
  (define x (iri "http://example.org:80/ex#IRI"))
  (test "file://example.org:80/ex#IRI" (iri->string (update-iri-scheme x "file")))
  (test-error (update-iri-scheme x #f))
  (test-error (update-iri-scheme x ""))
  (test '(#\% 4) (let ((l (irritants (update-iri-scheme x "http%40a")))) (list (car l) (cadr l))))
  (test-error (update-iri-scheme (iri "/some/where") "file"))
  (test "urn://user@" (iri->string (update-iri-host (iri "urn://user@example.org") #f)))
  (test "urn:" (iri->string (update-iri-host (iri "urn://") #f)))
  (test "urn://:80" (iri->string (update-iri-host (iri "urn://example.org:80") #f)))
  (test-error (update-iri-host (iri "urn:some/where/place") "example.org"))
  (test-error (update-iri-host (iri "urn://example.org//some") #f))
  (test "//a%3Ab%40" (uri->string (update-uri-host (empty-uri) "a:b@")))
  (test "//[::1]" (uri->string (update-uri-host (empty-uri) "[::1]")))
  (test-error (update-uri-host (empty-uri) "[::1"))
  (test-error (update-uri-host (empty-uri) "[::1]:80"))
  (test-error (update-uri-host (empty-uri) 'a))
  (test "//u:p%2F@h:1" (uri->string (update-uri-authority (empty-uri) "u:p/" "h" 1)))
  (test "a:/b" (uri->string (update-uri-authority (uri "a://u@h:1/b") #f #f #f)))
  (test-error (update-uri-port (empty-uri) -1))
  (test-error (update-uri-port (empty-uri) 1.5))
  (test "http://example.org?" (iri->string (update-iri-query (iri "http://example.org?query") "")))
  (test "a?b%23c%C3%A9" (uri->string (update-uri-query (uri "a") "b#cé")))
  (test "a?b%23cé" (iri->string (update-iri-query (iri "a") "b#cé")))
  (test "a#b%23/?" (uri->string (update-uri-fragment (uri "a") "b#/?")))
  (test-error (update-uri-fragment (uri "a") "%zz"))
  (test-error (update-iri-query (iri "a") "%C0%A0"))
  (test "http://example.org//a%3F/b"
        (iri->string (update-iri-path (iri "http://example.org/c") (string->path "//a?/b"))))
  (test "urn:" (iri->string (update-iri-path (iri "urn:/c") (empty-path))))
  (test-error (update-iri-path (iri "a") (string->path "b:c")))
  (test "x:b:c" (iri->string (update-iri-path (iri "x:a") (string->path "b:c"))))
  (test-error (update-iri-path (iri "a") "b"))
  (test '(#t #f #t #f) (list (user-settable? (uri "a:/b") "u") (user-settable? (uri "a:b") "u")
                             (user-settable? (uri "a:b") #f) (user-settable? (uri "a://u@//b") #f)))
  (test '(#t #f #t) (list (host-settable? (uri "a://h:1//b") #f) (host-settable? (uri "a://h//b") #f)
                          (host-settable? (iri "a:") "h")))
  (test '(#t #f) (list (port-settable? (uri "/b") 1) (port-settable? (uri "b") 1)))
  (test '(#t #f #t #f) (list (path-settable? (uri "a:b") (string->path "c:d"))
                             (path-settable? (uri "b") (string->path "c:d"))
                             (path-settable? (uri "//b") (string->path "//c"))
                             (path-settable? (uri "//b") (string->path "c"))))
  (test-error (user-settable? "a" "b"))
  (test "b" (uri-path-segment-ref (uri "//x/a/b") 1))
  (test-error (uri-path-segment-ref (uri "//x/a/b") 2))
  (test "//x/a/%3F%2Fc" (uri->string (uri-path-segment-update (uri "//x/a/b") 1 "?/c"))))

(test-group "Paths"
  (define all (map string->path '("//some/where/place" "/some/where/place" "some:thing/where/place"
                                  "some/where/place" "" "/")))
  (test '(#t #t #f #f #f #t) (map absolute-path? all))
  (test '(#f #f #t #t #t #f) (map relative-path? all))
  (test '(#f #f #f #f #t #f) (map empty-path? all))
  (test '(#t #t #f #f #t #t) (map rfc3987-path-abempty? all))
  (test '(#f #t #f #f #f #t) (map rfc3987-path-absolute? all))
  (test '(#f #f #t #t #f #f) (map rfc3987-path-rootless? all))
  (test '(#f #f #f #t #f #f) (map rfc3987-path-noscheme? all))
  (test '(4 3 3 3 0 0) (map path-length all))
  (test #f (path? "/a"))
  (test #f (rfc3987-path-abempty? "/a"))
  (define-values (relative absolute) (values (string->path "a/b") (string->path "/a/b")))
  (test #f (path=? relative absolute))
  (test #f (path=? relative relative absolute))
  (test #f (path=? relative absolute relative))
  (test #t (path=? relative (string->path "a/b") (build-path "a" "b")))
  (test-error (path=? relative "a/b"))
  (test "b" (path-ref absolute 1))
  (test-error (path-ref absolute 2))
  (test-error (path-ref absolute -1))
  (test-error (path-ref (empty-path) 0))
  (test "/in%2Fany/b" (path->string (path-update absolute 0 "in/any")))
  (test "/a/b" (path->string absolute))
  (test "//b" (path->string (path-update absolute 0 "")))
  (test-error (path-update relative 0 ""))
  (test-error (path-update relative 2 "c"))
  (test '(#t #t #f #f) (map path-string? (list "a/b" relative "a b" 1)))
  (test "a%20b/%3C/#" (path->string (string->path "a b/</#")))
  (test "" (path->string (string->relative-path "")))
  (test "./some:where/place" (path->string (string->relative-path "some:where/place" #t)))
  (test "some:where/place" (path->string (string->relative-path "some:where/place")))
  (test '("/some") (irritants (string->relative-path "/some")))
  (test-error (string->absolute-path "some"))
  (test-error (string->absolute-path ""))
  (test "//some" (path->string (string->absolute-path "//some")))
  (test '("//some") (irritants (string->absolute-path "//some" #t)))
  (test '("." "some:where" "place") (path-segments (list->relative-path '("some:where" "place") #t)))
  (test '("%2Fa") (path-segments (list->relative-path '("/a"))))
  (test '("" 0 ("" "a")) (irritants (list->relative-path '("" "a"))))
  (test '(b 1 ("a" b)) (irritants (list->relative-path '("a" b))))
  (test '("" "a") (path-segments (list->absolute-path '("" "a"))))
  (test '("" 0 ("" "a")) (irritants (list->absolute-path '("" "a") #t)))
  (test-error (list->absolute-path '("a" . "b")))
  (test #t (empty-path? (build-path)))
  (test "//res" (path->string (build-path (empty-absolute-path) "" "res")))
  (test "/a/x" (path->string (build-path (string->path "/a/b") "x")))
  (test '("" 0) (irritants (build-path "" "res")))
  (test '("" 0) (irritants (build-path (string->path "a") "" "res")))
  (test '(c 1) (irritants (build-path (string->path "a/b") "b" 'c)))
  (test '("/" "/" "/" "e" "" "//g" "/")
        (map (lambda (s) (path->string (remove-dot-segments (string->path s))))
             '("/a/b/.././.././.." "/a/b/.././.././../" "/.." "a/b/../.././../../e" "a/.." "/a/..//g" "/.")))
  (test "/b/c/../../../g" (path->string (merge-paths (string->path "/b/c/d;p") (string->path "../../../g"))))
  (test "a/b/c" (path->string (merge-paths (empty-path) (string->path "a/b/c"))))
  (test "/a/b/c" (path->string (merge-paths (empty-path) (string->path "a/b/c") #t))))

(test-group "Encoding"
  (test "user%2540host" (encode-string "user%40host"))
  (test "user%40host" (encode-string "user@host"))
  (test "%75%73%65%72%40%68%6F%73%74" (encode-string "user@host" char-set:full))
  (test "%25a" (encode-string "%a")) ; a is not in the default set
  (test "%25%61" (encode-string "%a" (char-set-complement (char-set #\%))))
  (test "http://person%21pass@example.org/"
        (iri->string (update-iri-user (iri "http://example.org/") (encode-string "person!pass"))))
  (test "user%40host" (decode-string (encode-string "user%40host")))
  (for-each (lambda (s) (test-error (decode-string s)))
            '("a%C0%A0b" "a%E0%80%A0b" "a%E0%80%80%A0b" "a%E0%80%A9b" "a%C0b" "a%E2%99"
              "a%F0%9F%98" "a%F0%9F%98x" "a%A9" "a%" "a%4g")))

(define-syntax same
  (syntax-rules () ((_ expected proc str) (test expected (iri->string (proc (iri str)))))))

(test-group "Normalization"
  (same "http://crÊpes.example.org" normalize-iri-case "http://CRÊPES.example.org")
  (same "a://x%C3%8A" normalize-iri-case "A://X%c3%8a")
  (same "http://a.b/~x/%2F?é" normalize-iri "HTTP://%41.b/c/%2e%2e/%7ex/%2f?%C3%A9")
  (same "a/../b" normalize-iri "a/../%62") ; a relative reference keeps its dots
  (same "a:.///b" normalize-iri "a:/.//b")
  (same "a:.///b" normalize-iri (string-append "a:/x/.." "//b"))
  ;; U+202E may not be in an IRI, and a private character only in a query
  (same "x:%E2%80%AE" normalize-iri "x:%E2%80%AE")
  (same "x:%EE%80%80#%EE%80%80" normalize-iri "x:%EE%80%80#%EE%80%80")
  (test #f (string=? "%EE%80%80" (iri-query (normalize-iri (iri "x:?%EE%80%80")))))
  (test "http://[::a]:1/" (uri->string (normalize-uri (uri "http://[::A]:1/"))))
  ;; the argument stays as it was
  (let ((x (uri "a:%7E")))
    (test "a:~" (uri->string (normalize-uri-escape x)))
    (test "a:%7E" (uri->string x)))
  (test "http://%C3%A9/%C3%A9?%C3%A9#A" (uri->string (iri->uri (iri "http://é/é?é#A"))))
  (test #t (uri? (iri->uri (iri "é"))))
  (test #t (iri? (uri->iri (uri "a"))))
  (test "http://é/" (iri->string (uri->iri (uri "HTTP://%c3%a9/a/.."))))
  (test-error (uri->iri (iri "a")))
  (test-error (normalize-iri-path (uri "a"))))

(test-group "Resolution and relativization"
  (define (rel base x) (uri->string (relativize-uri (uri base) (uri x))))
  (test-error (resolve-uri (uri "a") (uri "b")))
  (test-error (resolve-uri (uri "a:b") (iri "b")))
  (test-error (relativize-uri (uri "a:/b") (uri "b")))
  (test "http://a/x" (uri->string (resolve-uri (uri "http://a") (uri "x"))))
  (test "//a" (rel "http://a/b" "http://a"))
  (test "?r" (rel "http://a/b?q" "http://a/b?r"))
  (test "./b:c" (rel "http://a/d" "http://a/b:c"))
  (test "./b:c" (rel "http://a/b:c" "http://a/b:c"))
  (test "/" (rel "http://a/?q" "http://a/"))
  (test "b" (rel "http://a/b?q" "http://a/b"))
  (test "//a" (rel "http://a?q" "http://a"))
  (test "" (rel "http://a" "http://a"))
  ;; a reference with no scheme would get the path or the query of the base
  (test "a:" (rel "a:?q" "a:"))
  (test "a:#f" (rel "a:/b" "a:#f"))
  (test "" (rel "a:" "a:"))
  (test "?q" (rel "a:" "a:?q"))
  (test ".//b" (rel "http://a" "http://a//b"))
  (test "http://a//b" (uri->string (resolve-uri (uri "http://a") (uri ".//b"))))
  (test-error (rel "a:b/c" "a:b/d"))
  (test-error (rel "a:b/c" "a:")))

;;; The rest is from the tests of the sample implementation, adapted: the names of
;;; SRFI 64, 252 and R6RS are replaced, and the macros that made names are
;;; procedures, which look them up [cco]

;; SPDX-FileCopyrightText: 2026 D. Guthrie <dguthrie@posteo.net>
;;
;; SPDX-License-Identifier: MIT
;;
;; Permission is hereby granted, free of charge, to any person
;; obtaining a copy of this software and associated documentation files
;; (the "Software"), to deal in the Software without restriction,
;; including without limitation the rights to use, copy, modify, merge,
;; publish, distribute, sublicense, and/or sell copies of the Software,
;; and to permit persons to whom the Software is furnished to do so,
;; subject to the following conditions:
;;
;; The above copyright notice and this permission notice (including the
;; next paragraph) shall be included in all copies or substantial
;; portions of the Software.
;;
;; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
;; EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
;; MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
;; NONINFRINGEMENT.  IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS
;; BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN
;; ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
;; CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
;; SOFTWARE.

(define (compose f . rest)
  (if (null? rest)
      f
      (let ((g (apply compose rest)))
        (lambda args (call-with-values (lambda () (apply g args)) f)))))

(define (list-set-with! lst k proc) (list-set! lst k (proc (list-ref lst k))))

(define (list-index-right pred? lst)
  (let loop ((rev (reverse lst)) (k (- (length lst) 1)))
    (cond ((null? rev) #f) ((pred? (car rev)) k) (else (loop (cdr rev) (- k 1))))))

(define (list-init+last lst) (values (drop-right lst 1) (last lst)))

(define (replicate n f) (if (eqv? n 0) '() (cons (f) (replicate (- n 1) f))))

(define (percent-encoding->string n)
  (string-append "%" (if (< n 16) "0" "") (string-upcase (number->string n 16))))

(define (char->percent-encoded-string char)
  (apply string-append
         (map percent-encoding->string (bytevector->u8-list (string->utf8 (string char))))))

(define (bytevector->u8-list bv)
  (let loop ((k (- (bytevector-length bv) 1)) (acc '()))
    (if (< k 0) acc (loop (- k 1) (cons (bytevector-u8-ref bv k) acc)))))

(define (path-ap path proc)
  (if (relative-path? path)
      (list->relative-path (proc (path-segments path)))
      (list->absolute-path (proc (path-segments path)))))

;; In an 8-bit build a character outside of ASCII is a few bytes, so the random
;; ones are all in ASCII there
(define char-limit (cond-expand (full-unicode #x110000) (else 128)))
(define random random-integer)
(define (random-char)
  (let ((n (random (if (eqv? (random 2) 0) 128 char-limit))))
    (if (<= #xD800 n #xDFFF) (random-char) (integer->char n))))

(define (char-set-generator cset)
  (if (< (char-set-size cset) 200)
      (let ((v (list->vector (char-set->list cset))))
        (lambda () (vector-ref v (random (vector-length v)))))
      (lambda ()
        (let loop ((c (random-char)))
          (if (char-set-contains? cset c) c (loop (random-char)))))))
(define (cset-generator cset)
  (char-set-generator
    (cond-expand (full-unicode cset) (else (char-set-intersection cset char-set:ascii)))))

(define (make-random-string-generator k cset)
  (let ((gen (cset-generator cset)))
    (lambda () (list->string (replicate (random k) gen)))))

;; the arguments of the first failure, or #f
(define (find-failure property generators n passes?)
  (let loop ((n n))
    (if (eqv? n 0)
        #f
        (let ((args (map (lambda (g) (g)) generators)))
          (if (eq? (guard (x (#t #f)) (and (apply property (list-copy args)) #t)) passes?)
              (loop (- n 1))
              args)))))

(define-syntax test-property
  (syntax-rules ()
    ((_ property generators) (test-property property generators 100))
    ((_ property generators n) (test #f (find-failure property generators n #t)))))
(define-syntax test-property-expect-fail
  (syntax-rules ()
    ((_ property generators n) (test #f (find-failure property generators n #f)))))

;;; test-misc

(test-begin "split username and password")

(define expected-user+pass?
  (case-lambda
   [(str user pass)
    (expected-user+pass? (compose uri-username+password string->uri)
                         str user pass)]
   [(op str user pass)
    (call-with-values (lambda () (op str))
      (lambda (user* pass*)
        (and (equal? user user*) (equal? pass pass*))))]))

(test-assert "//foo:bar:qux@host"   (expected-user+pass? "//foo:bar:qux@host"   "foo"       "bar:qux"))
(test-assert "//foo%3Abar:qux@host" (expected-user+pass? "//foo%3Abar:qux@host" "foo%3Abar" "qux"))
(test-assert "//@host"    (expected-user+pass? "//@host"    ""    #f))
(test-assert "//"         (expected-user+pass? "//"         #f    #f))
(test-assert "//foo@host" (expected-user+pass? "//foo@host" "foo" #f))

;;; test-parse

(define ip-address-segments
  `(;; :: alone
    ["IPv6 address (:: alone)"  "http://[::]" "http" #f "[::]" #f "" #f #f]
    ;; Full address of hex eight segments
    ["IPv6 address (eight segments)" "http://[AAAA:BBBB:CCCC:DDDD:EEEE:FFFF:1111:2222]" "http" #f "[AAAA:BBBB:CCCC:DDDD:EEEE:FFFF:1111:2222]" #f "" #f #f]
    ["IPv6 address (six segments : IPv4)" "http://[AAAA:BBBB:CCCC:DDDD:EEEE:FFFF:10.0.12.255]" "http" #f "[AAAA:BBBB:CCCC:DDDD:EEEE:FFFF:10.0.12.255]" #f "" #f #f]
    ;; :: exactly seven hex segments
    ["IPv6 address (seven segments)" "http://[::BBBB:CCCC:DDDD:EEEE:FFFF:1111:2222]" "http" #f "[::BBBB:CCCC:DDDD:EEEE:FFFF:1111:2222]" #f "" #f #f]
    ["IPv6 address (five segments : IPv4)" "http://[::BBBB:CCCC:DDDD:EEEE:FFFF:10.0.12.255]" "http" #f "[::BBBB:CCCC:DDDD:EEEE:FFFF:10.0.12.255]" #f "" #f #f]
    ;; at most one hex segment :: exactly six segments
    ["IPv6 address (zero :: six segments)" "http://[::CCCC:DDDD:EEEE:FFFF:1111:2222]"     "http" #f "[::CCCC:DDDD:EEEE:FFFF:1111:2222]"     #f "" #f #f]
    ["IPv6 address (one :: six segments)"  "http://[AAAA::CCCC:DDDD:EEEE:FFFF:1111:2222]" "http" #f "[AAAA::CCCC:DDDD:EEEE:FFFF:1111:2222]" #f "" #f #f]
    ["IPv6 address (zero :: four segments : IPv4)" "http://[::CCCC:DDDD:EEEE:FFFF:10.0.12.255]"     "http" #f "[::CCCC:DDDD:EEEE:FFFF:10.0.12.255]"     #f "" #f #f]
    ["IPv6 address (one :: four segments : IPv4)"  "http://[AAAA::CCCC:DDDD:EEEE:FFFF:10.0.12.255]" "http" #f "[AAAA::CCCC:DDDD:EEEE:FFFF:10.0.12.255]" #f "" #f #f]
    ;; at most two hex segments :: exactly five hex segments
    ["IPv6 address (zero :: five segments)" "http://[::DDDD:EEEE:FFFF:1111:2222]"          "http" #f "[::DDDD:EEEE:FFFF:1111:2222]"          #f "" #f #f]
    ["IPv6 address (one :: five segments)"  "http://[AAAA::DDDD:EEEE:FFFF:1111:2222]"      "http" #f "[AAAA::DDDD:EEEE:FFFF:1111:2222]"      #f "" #f #f]
    ["IPv6 address (two :: five segments)"  "http://[AAAA:BBBB::DDDD:EEEE:FFFF:1111:2222]" "http" #f "[AAAA:BBBB::DDDD:EEEE:FFFF:1111:2222]" #f "" #f #f]
    ["IPv6 address (zero :: three segments : IPv4)" "http://[::DDDD:EEEE:FFFF:10.0.12.255]"          "http" #f "[::DDDD:EEEE:FFFF:10.0.12.255]"          #f "" #f #f]
    ["IPv6 address (one :: three segments : IPv4)"  "http://[AAAA::DDDD:EEEE:FFFF:10.0.12.255]"      "http" #f "[AAAA::DDDD:EEEE:FFFF:10.0.12.255]"      #f "" #f #f]
    ["IPv6 address (two :: three segments : IPv4)"  "http://[AAAA:BBBB::DDDD:EEEE:FFFF:10.0.12.255]" "http" #f "[AAAA:BBBB::DDDD:EEEE:FFFF:10.0.12.255]" #f "" #f #f]
    ;; at most three hex segments :: exactly four hex segments
    ["IPv6 address (zero :: four segments)"  "http://[::EEEE:FFFF:1111:2222]"               "http" #f "[::EEEE:FFFF:1111:2222]"               #f "" #f #f]
    ["IPv6 address (one :: four segments)"   "http://[AAAA::EEEE:FFFF:1111:2222]"           "http" #f "[AAAA::EEEE:FFFF:1111:2222]"           #f "" #f #f]
    ["IPv6 address (two :: four segments)"   "http://[AAAA:BBBB::EEEE:FFFF:1111:2222]"      "http" #f "[AAAA:BBBB::EEEE:FFFF:1111:2222]"      #f "" #f #f]
    ["IPv6 address (three :: four segments)" "http://[AAAA:BBBB:CCCC::EEEE:FFFF:1111:2222]" "http" #f "[AAAA:BBBB:CCCC::EEEE:FFFF:1111:2222]" #f "" #f #f]
    ["IPv6 address (zero :: two segments : IPv4)"  "http://[::EEEE:FFFF:10.0.12.255]"               "http" #f "[::EEEE:FFFF:10.0.12.255]"               #f "" #f #f]
    ["IPv6 address (one :: two segments : IPv4)"   "http://[AAAA::EEEE:FFFF:10.0.12.255]"           "http" #f "[AAAA::EEEE:FFFF:10.0.12.255]"           #f "" #f #f]
    ["IPv6 address (two :: two segments : IPv4)"   "http://[AAAA:BBBB::EEEE:FFFF:10.0.12.255]"      "http" #f "[AAAA:BBBB::EEEE:FFFF:10.0.12.255]"      #f "" #f #f]
    ["IPv6 address (three :: two segments : IPv4)" "http://[AAAA:BBBB:CCCC::EEEE:FFFF:10.0.12.255]" "http" #f "[AAAA:BBBB:CCCC::EEEE:FFFF:10.0.12.255]" #f "" #f #f]
    ;; at most four hex segments :: exactly three hex segments
    ["IPv6 address (zero :: three segments)"  "http://[::FFFF:1111:2222]"                    "http" #f "[::FFFF:1111:2222]"                    #f "" #f #f]
    ["IPv6 address (one :: three segments)"   "http://[AAAA::FFFF:1111:2222]"                "http" #f "[AAAA::FFFF:1111:2222]"                #f "" #f #f]
    ["IPv6 address (two :: three segments)"   "http://[AAAA:BBBB::FFFF:1111:2222]"           "http" #f "[AAAA:BBBB::FFFF:1111:2222]"           #f "" #f #f]
    ["IPv6 address (three :: three segments)" "http://[AAAA:BBBB:CCCC::FFFF:1111:2222]"      "http" #f "[AAAA:BBBB:CCCC::FFFF:1111:2222]"      #f "" #f #f]
    ["IPv6 address (four :: three segments)"  "http://[AAAA:BBBB:CCCC:DDDD::FFFF:1111:2222]" "http" #f "[AAAA:BBBB:CCCC:DDDD::FFFF:1111:2222]" #f "" #f #f]
    ["IPv6 address (zero :: one segment : IPv4)"  "http://[::FFFF:10.0.12.255]"                    "http" #f "[::FFFF:10.0.12.255]"                    #f "" #f #f]
    ["IPv6 address (one :: one segment : IPv4)"   "http://[AAAA::FFFF:10.0.12.255]"                "http" #f "[AAAA::FFFF:10.0.12.255]"                #f "" #f #f]
    ["IPv6 address (two :: one segment : IPv4)"   "http://[AAAA:BBBB::FFFF:10.0.12.255]"           "http" #f "[AAAA:BBBB::FFFF:10.0.12.255]"           #f "" #f #f]
    ["IPv6 address (three :: one segment : IPv4)" "http://[AAAA:BBBB:CCCC::FFFF:10.0.12.255]"      "http" #f "[AAAA:BBBB:CCCC::FFFF:10.0.12.255]"      #f "" #f #f]
    ["IPv6 address (four :: one segment : IPv4)"  "http://[AAAA:BBBB:CCCC:DDDD::FFFF:10.0.12.255]" "http" #f "[AAAA:BBBB:CCCC:DDDD::FFFF:10.0.12.255]" #f "" #f #f]
    ;; at most five hex segments :: exactly two hex segments
    ["IPv6 address (zero :: two segments)"  "http://[::1111:2222]"                         "http" #f "[::1111:2222]"                         #f "" #f #f]
    ["IPv6 address (one :: two segments)"   "http://[AAAA::1111:2222]"                     "http" #f "[AAAA::1111:2222]"                     #f "" #f #f]
    ["IPv6 address (two :: two segments)"   "http://[AAAA:BBBB::1111:2222]"                "http" #f "[AAAA:BBBB::1111:2222]"                #f "" #f #f]
    ["IPv6 address (three :: two segments)" "http://[AAAA:BBBB:CCCC::1111:2222]"           "http" #f "[AAAA:BBBB:CCCC::1111:2222]"           #f "" #f #f]
    ["IPv6 address (four :: two segments)"  "http://[AAAA:BBBB:CCCC:DDDD::1111:2222]"      "http" #f "[AAAA:BBBB:CCCC:DDDD::1111:2222]"      #f "" #f #f]
    ["IPv6 address (five :: two segments)"  "http://[AAAA:BBBB:CCCC:DDDD:EEEE::1111:2222]" "http" #f "[AAAA:BBBB:CCCC:DDDD:EEEE::1111:2222]" #f "" #f #f]
    ["IPv6 address (zero :: IPv4)"  "http://[::10.0.12.255]"                         "http" #f "[::10.0.12.255]"                         #f "" #f #f]
    ["IPv6 address (one :: IPv4)"   "http://[AAAA::10.0.12.255]"                     "http" #f "[AAAA::10.0.12.255]"                     #f "" #f #f]
    ["IPv6 address (two :: IPv4)"   "http://[AAAA:BBBB::10.0.12.255]"                "http" #f "[AAAA:BBBB::10.0.12.255]"                #f "" #f #f]
    ["IPv6 address (three :: IPv4)" "http://[AAAA:BBBB:CCCC::10.0.12.255]"           "http" #f "[AAAA:BBBB:CCCC::10.0.12.255]"           #f "" #f #f]
    ["IPv6 address (four :: IPv4)"  "http://[AAAA:BBBB:CCCC:DDDD::10.0.12.255]"      "http" #f "[AAAA:BBBB:CCCC:DDDD::10.0.12.255]"      #f "" #f #f]
    ["IPv6 address (five :: IPv4)"  "http://[AAAA:BBBB:CCCC:DDDD:EEEE::10.0.12.255]" "http" #f "[AAAA:BBBB:CCCC:DDDD:EEEE::10.0.12.255]" #f "" #f #f]
    ;; at most six hex segments :: exactly one hex segment
    ["IPv6 address (zero :: one segment)"  "http://[::2222]"                              "http" #f "[::2222]"                              #f "" #f #f]
    ["IPv6 address (one :: one segment)"   "http://[AAAA::2222]"                          "http" #f "[AAAA::2222]"                          #f "" #f #f]
    ["IPv6 address (two :: one segment)"   "http://[AAAA:BBBB::2222]"                     "http" #f "[AAAA:BBBB::2222]"                     #f "" #f #f]
    ["IPv6 address (three :: one segment)" "http://[AAAA:BBBB:CCCC::2222]"                "http" #f "[AAAA:BBBB:CCCC::2222]"                #f "" #f #f]
    ["IPv6 address (four :: one segment)"  "http://[AAAA:BBBB:CCCC:DDDD::2222]"           "http" #f "[AAAA:BBBB:CCCC:DDDD::2222]"           #f "" #f #f]
    ["IPv6 address (five :: one segment)"  "http://[AAAA:BBBB:CCCC:DDDD:EEEE::2222]"      "http" #f "[AAAA:BBBB:CCCC:DDDD:EEEE::2222]"      #f "" #f #f]
    ["IPv6 address (six :: one segment)"   "http://[AAAA:BBBB:CCCC:DDDD:EEEE:FFFF::2222]" "http" #f "[AAAA:BBBB:CCCC:DDDD:EEEE:FFFF::2222]" #f "" #f #f]
    ;; positive cases suggested by Ivan Raikov
    ["IPv6 address (all-zeros unspecified address)" "http://[::]/" "http" #f "[::]" #f "/" #f #f]
    ["IPv6 address (loopback)"                      "http://[::1]/" "http" #f "[::1]" #f "/" #f #f]
    ["IPv6 address (trailing ::)"                   "http://[1::]/" "http" #f "[1::]" #f "/" #f #f]
    ["IPv6 address (trailing :: with prefix)"       "http://[2001:db8::]/" "http" #f "[2001:db8::]" #f "/" #f #f]
    ["IPv6 address (leading ::)"                    "http://[::2001:db8]/" "http" #f "[::2001:db8]" #f "/" #f #f]
    ["IPv6 address (IPv4-mapped)"                   "http://[::ffff:192.0.2.1]/"  "http" #f "[::ffff:192.0.2.1]" #f "/" #f #f]
    ["IPv6 address (IPv4-translated (RFC 6052))"    "http://[64:ff9b::192.0.2.1]/" "http" #f "[64:ff9b::192.0.2.1]" #f "/" #f #f]
    ;; IPv4 addresses
    ["IPv4 address (host only)"        "http://10.0.0.0/"   "http" #f  "10.0.0.0" #f "/" #f #f]
    ["IPv4 address (user+host)"        "http://a@10.0.0.0/" "http" "a" "10.0.0.0" #f "/" #f #f]
    ["IPv4 address (user+host+port)"   "http://a@10.0.0.0:8080/" "http" "a" "10.0.0.0" 8080 "/" #f #f]
    ["IPv4 address (max octets)"       "http://255.255.255.128/" "http" #f  "255.255.255.128" #f "/" #f #f]
    ["IPv4 address (min octets)"       "http://0.0.0.0/" "http" #f  "0.0.0.0" #f "/" #f #f]
    ["IPv4 address (mixed octets)"     "http://0.1.22.223/" "http" #f  "0.1.22.223" #f "/" #f #f]
    ;;;
    ))

(define relative-regular-segments
  '(;; Relative reference specific tests
    ["Empty URI"       ""     #f #f #f "" #f #f]
    ["Empty authority" "//"   #f "" #f "" #f #f]
    ["Empty user"      "//@"  "" #f #f "" #f #f]
    ["Empty port"      "//:"  #f "" #f "" #f #f]
    ["Empty query"     "?"    #f #f #f "" "" #f]
    ["Empty fragment"  "#"    #f #f #f "" #f ""]
    ["Path which looks like a hostname"   "example.org"            #f    #f #f "example.org"     #f #f]
    ["Path which looks like a URN"        "./urn:something"        #f    #f #f "./urn:something" #f #f]
    ["Relative reference, nil host"        "////g"    #f ""  #f "//g"     #f #f]
    ["Relative reference, path, nil host"  ".///g"    #f #f  #f ".///g"   #f #f]
    ["Relative reference, non-empty host"  "//g"      #f "g" #f ""       #f #f]
    ["Path which looks like a query"       "./p=q:r"  #f #f  #f "./p=q:r" #f #f]
    ["Relative reference, all components filled out"                 "//user@example.org:80/some/where/place?qua#ought" "user" "example.org" 80 "/some/where/place" "qua" "ought"]
    ["Relative reference, all components except user filled out"     "//example.org:80/some/where/place?qua#ought"      #f "example.org"     80 "/some/where/place" "qua" "ought"]
    ["Relative reference, all components except host filled out"     "//user@:80/some/where/place?qua#ought"            "user" #f            80 "/some/where/place" "qua" "ought"]
    ["Relative reference, all components except port filled out"     "//user@example.org:80/some/where/place?qua#ought" "user" "example.org" 80 "/some/where/place" "qua" "ought"]
    ["Relative reference, all components except path filled out"     "//user@example.org:80?qua#ought"                  "user" "example.org" 80 ""                  "qua" "ought"]
    ["Relative reference, all components except query filled out"    "//user@example.org:80/some/where/place#ought"     "user" "example.org" 80 "/some/where/place" #f    "ought"]
    ["Relative reference, all components except fragment filled out" "//user@example.org:80/some/where/place?qua"       "user" "example.org" 80 "/some/where/place" "qua" #f]
    ["Relative reference empty host, nil user/port"     "///some/where/place?qua#ought"  #f "" #f "/some/where/place" "qua" "ought"]
    ["Relative reference empty user, nil host/port"     "//@/some/where/place?qua#ought" "" #f #f "/some/where/place" "qua" "ought"]
    ["Relative reference empty port implies empty host" "//:/some/where/place?qua#ought" #f "" #f "/some/where/place" "qua" "ought"]))

(define non-relative-regular-segments
  `(["URN-like"                           "urn:something"   "urn"  #f    #f #f "something"       #f #f]
    ["URN-like, path looks like hostname" "urn:example.org" "urn"  #f    #f #f "example.org"     #f #f]
    ["User with colon segment"            "http://a:b@c:29" "http" "a:b" "c" 29 ""       #f #f]
    ["User-like component appears as path" "http::@c:29"    "http" #f    #f  #f ":@c:29" #f #f]
    ["Host-like component appears as user" "http://example.org:b@d/"   "http" "example.org:b" "d" #f "/" #f #f]
    ["Padded port as numeric value"        "http://example.org:000080" "http" #f    "example.org" 80 ""  #f #f]
    ["Query component with question mark"    "http://example.org/abcd?efgh?ijkl" "http" #f "example.org" #f "/abcd" "efgh?ijkl" #f]
    ["Fragment component with question mark" "http://example.org/abcd#efgh?ijkl" "http" #f "example.org" #f "/abcd" #f "efgh?ijkl"]
    ["Path where first segment looks like host" "http:///some/where/place" "http" #f "" #f "/some/where/place" #f #f]
    ;;;
    ["Scheme with nil host"          "foo:"      "foo" #f #f  #f ""      #f #f]
    ["Scheme with path, empty host"  "foo:////g" "foo" #f ""  #f "//g"   #f #f]
    ["Scheme with path, nil host"    "foo:.///g" "foo" #f #f  #f ".///g" #f #f]
    ["Scheme with non-empty host"    "foo://g"   "foo" #f "g" #f ""      #f #f]
    ["All components filled out"                 "http://user@example.org:80/some/where/place?qua#ought"  "user" "example.org" 80 "/some/where/place" "qua" "ought"]
    ["All components except user filled out"     "http://example.org:80/some/where/place?qua#ought"       #f "example.org"     80 "/some/where/place" "qua" "ought"]
    ["All components except host filled out"     "http://user@:80/some/where/place?qua#ought"             "user" #f            80 "/some/where/place" "qua" "ought"]
    ["All components except port filled out"     "http://user@example.org/some/where/place?qua#ought"     "user" "example.org" #f "/some/where/place" "qua" "ought"]
    ["All components except path filled out"     "http://user@example.org:80?qua#ought"                   "user" "example.org" 80 ""                  "qua" "ought"]
    ["All components except query filled out"    "http://user@example.org:80/some/where/place#ought"      "user" "example.org" 80 "/some/where/place" #f    "ought"]
    ["All components except fragment filled out" "http://user@example.org:80/some/where/place?qua"        "user" "example.org" 80 "/some/where/place" "qua" #f]
    ["Empty host, nil user/port"     "http:///some/where/place?qua#ought"   "http" #f "" #f "/some/where/place" "qua" "ought"]
    ["Empty user, nil host/port"     "http://@/some/where/place?qua#ought"  "http" "" #f #f "/some/where/place" "qua" "ought" ]
    ["Empty port implies empty host" "http://:/some/where/place?qua#ought"  "http" #f "" #f "/some/where/place" "qua" "ought"]))

(define absolute-regular-segments
  `(;; Largely duplicates `non-relative-regular-segments'
    ["Absolute, URN-like"                           "urn:something"   "urn"  #f    #f #f "something"       #f #f]
    ["Absolute, URN-like, path looks like hostname" "urn:example.org" "urn"  #f    #f #f "example.org"     #f #f]
    ["Absolute, user with colon segment"            "http://a:b@c:29" "http" "a:b" "c" 29 ""       #f #f]
    ["Absolute, user-like component appears as path" "http::@c:29"    "http" #f    #f  #f ":@c:29" #f #f]
    ["Absolute, host-like component appears as user" "http://example.org:b@d/"   "http" "example.org:b" "d" #f "/" #f #f]
    ["Absolute, padded port as numeric value"        "http://example.org:000080" "http" #f    "example.org" 80 ""  #f #f]
    ["Absolute, query component with question mark"    "http://example.org/abcd?efgh?ijkl" "http" #f "example.org" #f "/abcd" "efgh?ijkl" #f]
    ["Absolute, path where first segment looks like host" "http:///some/where/place" "http" #f "" #f "/some/where/place" #f #f]
    ;;;
    ["Absolute, scheme with nil host"          "foo:"      "foo" #f #f  #f ""      #f #f]
    ["Absolute, scheme with path, empty host"  "foo:////g" "foo" #f ""  #f "//g"   #f #f]
    ["Absolute, scheme with path, nil host"    "foo:.///g" "foo" #f #f  #f ".///g" #f #f]
    ["Absolute, scheme with non-empty host"    "foo://g"   "foo" #f "g" #f ""      #f #f]
    ["Absolute, all components filled out"                 "http://user@example.org:80/some/where/place?qua"  "user" "example.org" 80 "/some/where/place" "qua" #f]
    ["Absolute, all components except user filled out"     "http://example.org:80/some/where/place?qua"       #f "example.org"     80 "/some/where/place" "qua" #f]
    ["Absolute, all components except host filled out"     "http://user@:80/some/where/place?qua"             "user" #f            80 "/some/where/place" "qua" #f]
    ["Absolute, all components except port filled out"     "http://user@example.org/some/where/place?qua"     "user" "example.org" #f "/some/where/place" "qua" #f]
    ["Absolute, all components except path filled out"     "http://user@example.org:80?qua"                   "user" "example.org" 80 ""                  "qua" #f]
    ["Absolute, all components except query filled out"    "http://user@example.org:80/some/where/place"      "user" "example.org" 80 "/some/where/place" #f    #f]
    ["Absolute, empty host, nil user/port"     "http:///some/where/place?qua"   "http" #f "" #f "/some/where/place" "qua" #f]
    ["Absolute, empty user, nil host/port"     "http://@/some/where/place?qua"  "http" "" #f #f "/some/where/place" "qua" #f]
    ["Absolute, empty port implies empty host" "http://:/some/where/place?qua"  "http" #f "" #f "/some/where/place" "qua" #f]))

(define non-relative-escaped-segments
  `(["Completely percent-encoded" "http://%75%73%65%72@example.org:8080/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65?%71%75%65%72%79#%66%72%61%67%6D%65%6E%74"
     "http" "%75%73%65%72" "example.org" 8080 "/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65" "%71%75%65%72%79" "%66%72%61%67%6D%65%6E%74"]
    ["Mixed percent-encoded user" "http://a%75%73%65%72:pass@example.org:8080/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65?%71%75%65%72%79#%66%72%61%67%6D%65%6E%74"
     "http" "a%75%73%65%72:pass" "example.org" 8080 "/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65" "%71%75%65%72%79" "%66%72%61%67%6D%65%6E%74"]
    ["Mixed percent-encoded path" "http://%75%73%65%72@example.org:8080/%73%6F%6D%65/%77%68%65%72%65/%70%6C%61%63%65?%71%75%65%72%79#%66%72%61%67%6D%65%6E%74"
     "http" "%75%73%65%72" "example.org" 8080 "/%73%6F%6D%65/%77%68%65%72%65/%70%6C%61%63%65" "%71%75%65%72%79" "%66%72%61%67%6D%65%6E%74"]
    ["Mixed percent-encoded query" "http://%75%73%65%72@example.org:8080/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65?q%75e%72y#%66%72%61%67%6D%65%6E%74"
     "http" "%75%73%65%72" "example.org" 8080 "/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65" "q%75e%72y" "%66%72%61%67%6D%65%6E%74"]
    ["Mixed percent-encoded fragment" "http://%75%73%65%72@example.org:8080/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65?%71%75%65%72%79#fra%67%6D%65en%74"
     "http" "%75%73%65%72" "example.org" 8080 "/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65" "%71%75%65%72%79" "fra%67%6D%65en%74"]
    ["Percent-encoded user only" "http://a%75%73%65%72:pass@example.org:8080/some/where/place?query#fragment"
     "http" "a%75%73%65%72:pass" "example.org" 8080 "/some/where/place" "query" "fragment"]
    ["Percent-encoded path only" "http://auser:pass@example.org:8080/%73%6F%6D%65/%77%68%65%72%65/%70%6C%61%63%65?query#fragment"
     "http" "auser:pass" "example.org" 8080 "/%73%6F%6D%65/%77%68%65%72%65/%70%6C%61%63%65" "query" "fragment"]
    ["Percent-encoded query only" "http://auser:pass@example.org:8080/some/where/place?q%75e%72y#fragment"
     "http" "auser:pass" "example.org" 8080 "/some/where/place" "q%75e%72y" "fragment"]
    ["Percent-encoded fragment only" "http://auser:pass@example.org:8080/some/where/place?query#fra%67%6D%65en%74"
     "http" "auser:pass" "example.org" 8080 "/some/where/place" "query" "fra%67%6D%65en%74"]))

(define relative-escaped-segments
  `(["Relative reference, Completely percent-encoded" "//%75%73%65%72@example.org:8080/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65?%71%75%65%72%79#%66%72%61%67%6D%65%6E%74"
     "%75%73%65%72" "example.org" 8080 "/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65" "%71%75%65%72%79" "%66%72%61%67%6D%65%6E%74"]
    ["Relative reference, Mixed percent-encoded user" "//a%75%73%65%72:pass@example.org:8080/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65?%71%75%65%72%79#%66%72%61%67%6D%65%6E%74"
     "a%75%73%65%72:pass" "example.org" 8080 "/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65" "%71%75%65%72%79" "%66%72%61%67%6D%65%6E%74"]
    ["Relative reference, Mixed percent-encoded path" "//%75%73%65%72@example.org:8080/%73%6F%6D%65/%77%68%65%72%65/%70%6C%61%63%65?%71%75%65%72%79#%66%72%61%67%6D%65%6E%74"
     "%75%73%65%72" "example.org" 8080 "/%73%6F%6D%65/%77%68%65%72%65/%70%6C%61%63%65" "%71%75%65%72%79" "%66%72%61%67%6D%65%6E%74"]
    ["Relative reference, Mixed percent-encoded query" "//%75%73%65%72@example.org:8080/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65?q%75e%72y#%66%72%61%67%6D%65%6E%74"
     "%75%73%65%72" "example.org" 8080 "/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65" "q%75e%72y" "%66%72%61%67%6D%65%6E%74"]
    ["Relative reference, Mixed percent-encoded fragment" "//%75%73%65%72@example.org:8080/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65?%71%75%65%72%79#fra%67%6D%65en%74"
     "%75%73%65%72" "example.org" 8080 "/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65" "%71%75%65%72%79" "fra%67%6D%65en%74"]
    ["Relative reference, Percent-encoded user only" "//a%75%73%65%72:pass@example.org:8080/some/where/place?query#fragment"
     "a%75%73%65%72:pass" "example.org" 8080 "/some/where/place" "query" "fragment"]
    ["Relative reference, Percent-encoded path only" "//auser:pass@example.org:8080/%73%6F%6D%65/%77%68%65%72%65/%70%6C%61%63%65?query#fragment"
     "auser:pass" "example.org" 8080 "/%73%6F%6D%65/%77%68%65%72%65/%70%6C%61%63%65" "query" "fragment"]
    ["Relative reference, Percent-encoded query only" "//auser:pass@example.org:8080/some/where/place?q%75e%72y#fragment"
     "auser:pass" "example.org" 8080 "/some/where/place" "q%75e%72y" "fragment"]
    ["Relative reference, Percent-encoded fragment only" "//auser:pass@example.org:8080/some/where/place?query#fra%67%6D%65en%74"
     "auser:pass" "example.org" 8080 "/some/where/place" "query" "fra%67%6D%65en%74"]))

(define absolute-escaped-segments
  `(;; Largely duplicates `non-relative-escaped-segments'
    ["Completely percent-encoded" "http://%75%73%65%72@example.org:8080/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65?%71%75%65%72%79"
     "http" "%75%73%65%72" "example.org" 8080 "/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65" "%71%75%65%72%79" #f]
    ["Mixed percent-encoded user" "http://a%75%73%65%72:pass@example.org:8080/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65?%71%75%65%72%79"
     "http" "a%75%73%65%72:pass" "example.org" 8080 "/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65" "%71%75%65%72%79" #f]
    ["Mixed percent-encoded path" "http://%75%73%65%72@example.org:8080/%73%6F%6D%65/%77%68%65%72%65/%70%6C%61%63%65?%71%75%65%72%79"
     "http" "%75%73%65%72" "example.org" 8080 "/%73%6F%6D%65/%77%68%65%72%65/%70%6C%61%63%65" "%71%75%65%72%79" #f]
    ["Mixed percent-encoded query" "http://%75%73%65%72@example.org:8080/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65?q%75e%72y"
     "http" "%75%73%65%72" "example.org" 8080 "/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65" "q%75e%72y" #f]
    ["Mixed percent-encoded fragment" "http://%75%73%65%72@example.org:8080/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65?%71%75%65%72%79"
     "http" "%75%73%65%72" "example.org" 8080 "/%73%6F%6D%65%2F%77%68%65%72%65%2F%70%6C%61%63%65" "%71%75%65%72%79" #f]
    ["Percent-encoded user only" "http://a%75%73%65%72:pass@example.org:8080/some/where/place?query"
     "http" "a%75%73%65%72:pass" "example.org" 8080 "/some/where/place" "query" #f]
    ["Percent-encoded path only" "http://auser:pass@example.org:8080/%73%6F%6D%65/%77%68%65%72%65/%70%6C%61%63%65?query"
     "http" "auser:pass" "example.org" 8080 "/%73%6F%6D%65/%77%68%65%72%65/%70%6C%61%63%65" "query" #f]
    ["Percent-encoded query only" "http://auser:pass@example.org:8080/some/where/place?q%75e%72y"
     "http" "auser:pass" "example.org" 8080 "/some/where/place" "q%75e%72y" #f]
    ["Percent-encoded fragment only" "http://auser:pass@example.org:8080/some/where/place?query"
     "http" "auser:pass" "example.org" 8080 "/some/where/place" "query" #f]))

(define (make-uri-test-case-of ->uri)
  (define ap
    (case-lambda
     [(desc repr user host port path query fragment)
      (test-assert desc
        (let ([resource (->uri repr)])
          (and (equal? user (uri-user resource))
               (equal? host (uri-host resource))
               (equal? port (uri-port resource))
               (equal? path (path->string (uri-path resource)))
               (equal? query (uri-query resource))
               (equal? fragment (uri-fragment resource)))))]
    [(desc repr scheme user host port path query fragment)
     (test-assert desc
       (let ([resource (->uri repr)])
         (and (equal? scheme (uri-scheme resource))
              (equal? user (uri-user resource))
              (equal? host (uri-host resource))
              (equal? port (uri-port resource))
              (equal? path (path->string (uri-path resource)))
              (equal? query (uri-query resource))
              (equal? fragment (uri-fragment resource)))))]))
  (lambda (test-case)
    (apply ap test-case)))

(define (make-iri-test-case-of ->iri)
  (define ap
    (case-lambda
     [(desc repr user host port path query fragment)
      (test-assert desc
        (let ([resource (->iri repr)])
          (and (equal? user (iri-user resource))
               (equal? host (iri-host resource))
               (equal? port (iri-port resource))
               (equal? path (path->string (iri-path resource)))
               (equal? query (iri-query resource))
               (equal? fragment (iri-fragment resource)))))]
    [(desc repr scheme user host port path query fragment)
     (test-assert desc
       (let ([resource (->iri repr)])
         (and (equal? scheme (iri-scheme resource))
              (equal? user (iri-user resource))
              (equal? host (iri-host resource))
              (equal? port (iri-port resource))
              (equal? path (path->string (iri-path resource)))
              (equal? query (iri-query resource))
              (equal? fragment (iri-fragment resource)))))]))
  (lambda (test-case)
    (apply ap test-case)))

(define all-regular-segments (append non-relative-regular-segments relative-regular-segments absolute-regular-segments))
(define all-escaped-segments (append non-relative-escaped-segments relative-escaped-segments absolute-escaped-segments))

(test-begin "RFC 3986 parse expected segments")
(for-each (make-uri-test-case-of string->uri) all-regular-segments)

(test-begin "RFC 3987 parse expected segments")
(for-each (make-iri-test-case-of string->iri) all-regular-segments)

(test-begin "RFC 3986 parse escaped expected segments")
(for-each (make-uri-test-case-of string->uri) all-escaped-segments)

(test-begin "RFC 3987 parse escaped expected segments")
(for-each (make-iri-test-case-of string->iri) all-escaped-segments)

(test-begin "RFC 3986 parse IP address expected segments")
#;["IPv6 address (port, path, query, fragment)"   "http" #f "[2001:db8::1]" 8080 "/path" "query" "fragment"]

(test-assert "IPv6 address (port, path, query, fragment)"
  (let ([tgt (string->uri  "http://[2001:db8::1]:8080/path?query#fragment")])
    (and (equal? (uri-scheme tgt) "http")
         (equal? (uri-host tgt)   "[2001:db8::1]")
         (equal? (uri-port tgt)   8080)
         (equal? (path->string (uri-path tgt)) "/path")
         (equal? (uri-query tgt) "query")
         (equal? (uri-fragment tgt) "fragment")
         (not (uri-user tgt)))))

(for-each (make-uri-test-case-of string->uri) ip-address-segments)
(for-each (make-uri-test-case-of string->rfc3986-absolute-uri) ip-address-segments)
(for-each (make-uri-test-case-of string->non-relative-uri) ip-address-segments)

(test-error "reject more than one :: compression marker"
             (string->uri "http://[2001:db8:::1]/"))
(test-error "reject nine groups (maximum is eight)"
             (string->uri "http://[2001:db8:a:b:c:d:e:f:1]/"))
(test-error "reject seven groups with no :: (too few)"
             (string->uri "http://[2001:db8:a:b:c:d:e]/"))
(test-error "reject group exceeds four hex digits"
             (string->uri "http://[2001:db8::fffff]/"))
(test-error "reject same; leading zeros push group to five digits"
             (string->uri "http://[2001:00db8::0001]/"))
(test-error "reject incomplete IPv4 suffix (three octets, not four)"
             (string->uri "http://[2001:db8::192.0.2]/"))
(test-error "reject two separate :: markers"
             (string->uri "http://[2001:db8:a::b::c]/"))
(test-error "reject only two groups, no ::"
             (string->uri "http://[2001:db8]/"))
(test-error "reject unclosed bracket"
             (string->uri "http://[2001:db8"))

(test-begin "RFC 3987 parse IP address expected segments")

(test-assert "IPv6 address (port, path, query, fragment)"
  (let ([tgt (string->iri  "http://[2001:db8::1]:8080/path?query#fragment")])
    (and (equal? (iri-scheme tgt) "http")
         (equal? (iri-host tgt)   "[2001:db8::1]")
         (equal? (iri-port tgt)   8080)
         (equal? (path->string (iri-path tgt)) "/path")
         (equal? (iri-query tgt) "query")
         (equal? (iri-fragment tgt) "fragment")
         (not (iri-user tgt)))))

(for-each (make-iri-test-case-of string->iri) ip-address-segments)
(for-each (make-iri-test-case-of string->rfc3987-absolute-iri) ip-address-segments)
(for-each (make-iri-test-case-of string->non-relative-iri) ip-address-segments)

(test-error "reject more than one :: compression marker"
             (string->iri "http://[2001:db8:::1]/"))
(test-error "reject nine groups (maximum is eight)"
             (string->iri "http://[2001:db8:a:b:c:d:e:f:1]/"))
(test-error "reject seven groups with no :: (too few)"
             (string->iri "http://[2001:db8:a:b:c:d:e]/"))
(test-error "reject group exceeds four hex digits"
             (string->iri "http://[2001:db8::fffff]/"))
(test-error "reject same; leading zeros push group to five digits"
             (string->iri "http://[2001:00db8::0001]/"))
(test-error "reject incomplete IPv4 suffix (three octets, not four)"
             (string->iri "http://[2001:db8::192.0.2]/"))
(test-error "reject two separate :: markers"
             (string->iri "http://[2001:db8:a::b::c]/"))
(test-error "reject only two groups, no ::"
             (string->iri "http://[2001:db8]/"))
(test-error "reject unclosed bracket"
             (string->iri "http://[2001:db8"))

(test-begin "RFC 3986 parse absolute-URI production")

(for-each (make-uri-test-case-of string->rfc3986-absolute-uri) absolute-regular-segments)

(test-assert "string->rfc3986-absolute-uri accepts nil authority"
             (string->rfc3986-absolute-uri "urn:/some/where/place"))
(test-assert "string->rfc3986-absolute-uri accepts nil query"
             (string->rfc3986-absolute-uri "http://example.org/some/where/place"))
(test-assert "string->rfc3986-absolute-uri accepts fully-qualified URI minus fragment"
             (string->rfc3986-absolute-uri "http://example.org/some/where/place?a"))

(test-error "string->rfc3986-absolute-uri rejects nil scheme"
             (string->rfc3986-absolute-uri "//example.org/some/where/place?a"))
(test-error "string->rfc3986-absolute-uri rejects non-nil fragment"
             (string->rfc3986-absolute-uri "http://example.org/some/where/place?a#a"))

(test-begin "RFC 3987 parse absolute-IRI production")

(for-each (make-iri-test-case-of string->rfc3987-absolute-iri) absolute-regular-segments)

(test-assert "string->rfc3987-absolute-iri accepts nil authority"
             (string->rfc3987-absolute-iri "urn:/some/where/place"))
(test-assert "string->rfc3987-absolute-iri accepts nil query"
             (string->rfc3987-absolute-iri "http://example.org/some/where/place"))
(test-assert "string->rfc3987-absolute-iri accepts fully-qualified IRI minus fragment"
             (string->rfc3987-absolute-iri "http://example.org/some/where/place?a"))

(test-error "string->rfc3987-absolute-iri rejects nil scheme"
             (string->rfc3987-absolute-iri "//example.org/some/where/place?a"))
(test-error "string->rfc3987-absolute-iri rejects non-nil fragment"
             (string->rfc3987-absolute-iri "http://example.org/some/where/place?a#a"))

(test-begin "RFC 3986 parse non-relative URI")

(for-each (make-uri-test-case-of string->non-relative-uri) non-relative-regular-segments)

(test-assert "string->non-relative-uri accepts non-nil fragment"
             (string->non-relative-uri "http://example.org/some/where/place?a#a"))

(test-error "string->non-relative-uri rejects nil scheme"
             (string->non-relative-uri "//example.org/some/where/place?a"))

(test-begin "RFC 3986 parse non-relative IRI")

(for-each (make-iri-test-case-of string->non-relative-iri) non-relative-regular-segments)

(test-assert "string->non-relative-iri accepts non-nil fragment"
             (string->non-relative-iri "http://example.org/some/where/place?a#a"))

(test-error "string->non-relative-iri rejects nil scheme"
             (string->non-relative-iri "//example.org/some/where/place?a"))

;;; test-path

(test-begin "path definitions")

(define test-path0 (empty-path))
(define test-path1 (empty-absolute-path))
(define test-path2 (string->path "some/where/place"))
(define test-path3 (string->path "some:thing/where/place"))
(define test-path4 (string->path "some/where:there/place"))
(define test-path5 (string->path "/some/where/place"))
(define test-path6 (string->path "//some/where/place"))

(test-assert "empty path"
             (empty-path? test-path0))
(test-assert "absolute path with no segments not considered empty"
             (not (empty-path? test-path1)))

(test-assert "all absolute paths considered absolute"
             (every absolute-path? `(,test-path1 ,test-path5 ,test-path6)))
(test-assert "no relative path considered absolute"
             (not (any absolute-path? `(,test-path0 ,test-path2 ,test-path3 ,test-path4))))

(test-assert "all relative paths considered relative"
             (every relative-path? `(,test-path0 ,test-path2 ,test-path3)))
(test-assert "no absolute paths considered relative"
             (not (any relative-path? `(,test-path1 ,test-path5 ,test-path6))))

(test-assert "all relative paths without colons in initial segment are RFC 3986 path-noscheme"
             (every rfc3987-path-noscheme? `(,test-path2 ,test-path4)))
(test-assert "no absolute paths or paths with colons in initial segment are RFC 3986 path-noscheme"
             (not (any rfc3987-path-noscheme? `(,test-path0 ,test-path3 ,test-path5 ,test-path6))))

(test-assert "all absolute paths without empty initial segment are RFC 3986 path-absolute"
             (rfc3987-path-absolute? test-path5))
(test-assert "no relative path or absolute path with empty initial segment are RFC 3986 path-absolute"
             (not (any rfc3987-path-absolute? `(,test-path0 ,test-path2 ,test-path3 ,test-path4 ,test-path6))))

(test-begin "path construction")

(test-assert "build a relative path from segments"
 (path=? (build-path "some" "where" "place")
         (string->path "some/where/place")))

(test-error "reject path with empty initial segment"
             (build-path "" "some" "where" "place"))
(test-error "reject path with empty initial segment, empty base"
             (build-path (empty-path) "" "some" "where" "place"))

(test-assert "build an absolute path from segments"
 (path=? (build-path (empty-absolute-path) "some" "where" "place")
         (string->path "/some/where/place")))

(test-assert "build an absolute path with leading double slash"
 (path=? (build-path (empty-absolute-path) "" "some" "where" "place")
         (string->path "//some/where/place")))

(test-equal "escape slash in relative path segment string"
            '("a%2Fb" "c%2Fd" "e%2Ff")
            (path-segments (build-path "a/b" "c/d" "e/f")))

(test-equal "escape slash in absolute path segment string"
            '("a%2Fb" "c%2Fd" "e%2Ff")
            (path-segments (build-path "a/b" "c/d" "e/f")))

(test-begin "path serialisation")

(test-equal "serialise empty path"
            "" (path->string test-path0))
(test-equal "serialise absolute path with no segments"
            "/" (path->string test-path1))
(test-equal "serialise relative path"
            "some/where/place" (path->string test-path2))
(test-equal "serialise relative path with colon in initial segment"
            "some:thing/where/place" (path->string test-path3))
(test-equal "serialise relative path with colon in non-initial segment"
            "some/where:there/place" (path->string test-path4))
(test-equal "serialise absolute path"
            "/some/where/place" (path->string test-path5))
(test-equal "serialise absolute path with empty initial segment"
            "//some/where/place" (path->string test-path6))

(test-begin "path segments")

(test-equal '("" "bar") (path-segments (uri-path (string->uri "//foo//bar"))))
(test-equal '("" "" "bar") (path-segments (uri-path (string->uri "//foo///bar"))))
(test-equal '("foo" "" "bar") (path-segments (uri-path (string->uri "/foo//bar"))))
(test-equal '("foo" "" "bar") (path-segments (uri-path (string->uri "foo//bar"))))

;;; test-normalize

(define uri-case-normalization
  `(;; Mixed-case scheme and hostname are rendered lower-case.
    ["All lower-case preserved"        "http://example.org/ex#test" "http://example.org/ex#test" ,normalize-uri-case]
    ["Mixed-case scheme to lower-case" "HttP://example.org/ex#test" "http://example.org/ex#test" ,normalize-uri-case]
    ["Mixed-case user preserved"       "http://MySelf@example.org/Examp#test" "http://MySelf@example.org/Examp#test" ,normalize-uri-case]
    ["Mixed-case host to lower-case"   "http://Example.ORG/ex#test"           "http://example.org/ex#test"           ,normalize-uri-case]
    ["Mixed case path preserved"       "http://example.org/Examp#test"        "http://example.org/Examp#test"        ,normalize-uri-case]
    ["Mixed case query preserved"      "http://example.org/examp?Qua#test"    "http://example.org/examp?Qua#test"    ,normalize-uri-case]
    ["Mixed case fragment preserved"   "http://example.org/examp#TeSt"        "http://example.org/examp#TeSt"        ,normalize-uri-case]
    ["User percent-encodings to upper-case"     "http://%2e@%2E%2E%2E/some/where/place" "http://%2E@%2E%2E%2E/some/where/place" ,normalize-uri-case]
    ["Host percent-encodings to upper-case"     "http://%2e%2E%2e/some/where/place"     "http://%2E%2E%2E/some/where/place"     ,normalize-uri-case]
    ["Path percent-encodings to upper-case"     "http://myname@example.org/%2e/%2E/%2e"       "http://myname@example.org/%2E/%2E/%2E"       ,normalize-uri-case]
    ["Query percent-encodings to upper-case"    "http://myname@example.org/%2E/%2E/%2E?%2e"   "http://myname@example.org/%2E/%2E/%2E?%2E"   ,normalize-uri-case]
    ["Fragment percent-encodings to upper-case" "http://myname@example.org/%2E/%2E/%2E#%2e"   "http://myname@example.org/%2E/%2E/%2E#%2E"   ,normalize-uri-case]))

(define uri-escaped-normalization
  `(;; Reserved character(s) in the clear are not escaped (!)
    ["User reserved character not escaped"     "http://my!name@example.org/ex#test"   "http://my!name@example.org/ex#test"   ,normalize-uri-escape]
    ["Host reserved character not escaped"     "http://myname@!example.org/ex#test"   "http://myname@!example.org/ex#test"   ,normalize-uri-escape]
    ["Path reserved character not escaped"     "http://myname@example.org/ex!#test"   "http://myname@example.org/ex!#test"   ,normalize-uri-escape]
    ["Query reserved character not escaped"    "http://myname@example.org/ex?!a#test" "http://myname@example.org/ex?!a#test" ,normalize-uri-escape]
    ["Fragment reserved character not escaped" "http://myname@example.org/ex?a#!test" "http://myname@example.org/ex?a#!test" ,normalize-uri-escape]
    ;; Reserved character(s) escaped are not decoded (@)
    ["User reserved escape not decoded"     "http://my%40name@example.org/ex#test"   "http://my%40name@example.org/ex#test"   ,normalize-uri-escape]
    ["Host reserved escape not decoded"     "http://myname@ex%40ample.org/ex#test"   "http://myname@ex%40ample.org/ex#test"   ,normalize-uri-escape]
    ["Path reserved escape not decoded"     "http://myname@example.org/e%40x#test"   "http://myname@example.org/e%40x#test"   ,normalize-uri-escape]
    ["Query reserved escape not decoded"    "http://myname@example.org/ex?a%40#test" "http://myname@example.org/ex?a%40#test" ,normalize-uri-escape]
    ["Fragment reserved escape not decoded" "http://myname@example.org/ex?a#t%40est" "http://myname@example.org/ex?a#t%40est" ,normalize-uri-escape]
    ;; Other permissible character(s) escaped are decoded
    ["User permissible escape decoded"     "http://my%2Ename@example.org/ex?a#test"        "http://my.name@example.org/ex?a#test"      ,normalize-uri-escape]
    ["Host permissible escape decoded"     "http://myname@example%2Eorg/ex?a#test"         "http://myname@example.org/ex?a#test"       ,normalize-uri-escape]
    ["Path permissible escape decoded"     "http://myname@example.org/misc%2Etxt#test"     "http://myname@example.org/misc.txt#test"   ,normalize-uri-escape]
    ["Query permissible escape decoded"    "http://myname@example.org/misc.txt?%2E%2E%2E"  "http://myname@example.org/misc.txt?..."    ,normalize-uri-escape]
    ["Fragment permissible escape decoded" "http://myname@example.org/misc.txt#line%31%30" "http://myname@example.org/misc.txt#line10" ,normalize-uri-escape]))
(define uri-escaped-normalization/ge
  `(;; Illegal characters are escaped
    ["User illegal characters are escaped" "http://dosh£@crepes.example.org"      "http://dosh%C2%A3@crepes.example.org"     ,normalize-uri-escape]
    ["Host illegal characters are escaped" "http://crêpes.example.org"            "http://cr%C3%AApes.example.org"           ,normalize-uri-escape]
    ["Path illegal characters are escaped" "http://crepes.example.org/in/Rhône"  "http://crepes.example.org/in/Rh%C3%B4ne" ,normalize-uri-escape]
    ["Query illegal characters are escaped" "http://crepes.example.org/in/Rennes?Dim.‥Sam."  "http://crepes.example.org/in/Rennes?Dim.%E2%80%A5Sam." ,normalize-uri-escape]
    ["Fragment illegal characters are escaped" "http://crepes.example.org/in/Rennes#L'Étage"  "http://crepes.example.org/in/Rennes#L'%C3%89tage" ,normalize-uri-escape]))

(define uri-path-normalization
  `(;; Path without dotted segments is unchanged
    ["Absolute path without dotted segments unchanged"  "http://example.org/some/where/place" "http://example.org/some/where/place" ,normalize-uri-path]
    ["No authority absolute path without dotted segments unchanged"   "urn:/some/where/place" "urn:/some/where/place" ,normalize-uri-path]
    ["Relative path without dotted segments unchanged"                "urn:some/where/place"  "urn:some/where/place"  ,normalize-uri-path]
    ;; Single-dot segments only eliminates the dotted segments
    ["Absolute path eliminates single dotted segments"  "urn:/some/./where/././place/./"  "urn:/some/where/place/" ,normalize-uri-path]
    ["Relative path eliminates single dotted segments"  "urn:some/./where/././place/./"   "urn:some/where/place/"  ,normalize-uri-path]
    ;; Empty segments are treated identically to non-empty segments
    ["Absolute path empty segments treated like non-empty"  "urn:/some//where//place//" "urn:/some//where//place//" ,normalize-uri-path]
    ["Relative path empty segments treated like non-empty"  "urn:some//where//place//"  "urn:some//where//place//"  ,normalize-uri-path]
    ;; Relative references are not path normalized
    ["Single leading slash not normalized"      "/"  "/"   ,normalize-uri-path]
    ["Multiple leading slashes not normalized"  "//" "//"  ,normalize-uri-path]
    ["Absolute path reference not normalized (double-dot)"    "/a/b/../../c"    "/a/b/../../c"    ,normalize-uri-path]
    ["Absolute path reference not normalized (single-dot)"    "/a/b/././c"      "/a/b/././c"      ,normalize-uri-path]
    ["Absolute path reference not normalized (mixed dotted)"  "/a/b/../c/././d" "/a/b/../c/././d" ,normalize-uri-path]
    ["Relative path reference not normalized (double-dot)"    "a/b/../../c"     "a/b/../../c"     ,normalize-uri-path]
    ["Relative path reference not normalized (single-dot)"    "a/b/././c"       "a/b/././c"       ,normalize-uri-path]
    ["Relative path reference not normalized (mixed dotted)"  "a/b/../c/././d"  "a/b/../c/././d"  ,normalize-uri-path]
    ["1-segment path reference with leading dot not normalized"         "./def"     "./def"     ,normalize-uri-path]
    ["1-segment path reference with leading dot not normalized (colon)" "./abc:def" "./abc:def" ,normalize-uri-path]
    ["Additional relative path case not normalized"  "../../abc/./def" "../../abc/./def" ,normalize-uri-path]
    ;; Normalisation may not preserve relative path, in a non-relative URI
    ["Relative path must not be normalized to an absolute path" "foo:a/b/../.././../../e" "foo:e" ,normalize-uri-path]
    ;; Additional test cases from Webkit
    ["Empty segments eliminated like non-empty (1)"  "http://example.com////../.."       "http://example.com//"        ,normalize-uri-path]
    ["Empty segments eliminated like non-empty (2)"  "http://example.com/foo/bar//../.." "http://example.com/foo/"     ,normalize-uri-path]
    ["Empty segments eliminated like non-empty (3)"  "http://example.com/foo/bar//.."    "http://example.com/foo/bar/" ,normalize-uri-path]
    ;; From Haskell network-uri
    ["General test cases (1)"  "http://example/a/b/../../c"  "http://example/c"      ,normalize-uri-path]
    ["General test cases (2)"  "http://example/a/b/c/../../" "http://example/a/"     ,normalize-uri-path]
    ["General test cases (3)"  "http://example/a/b/c/./"     "http://example/a/b/c/" ,normalize-uri-path]
    ["General test cases (4)"  "http://example/a/b/c/.././"  "http://example/a/b/"   ,normalize-uri-path]
    ["General test cases (5)"  "http://example/a/b/c/d/../../../../e"   "http://example/e" ,normalize-uri-path]
    ["General test cases (6)"  "http://example/a/b/c/d/../.././../../e" "http://example/e" ,normalize-uri-path]
    ["General test cases (7)"  "http://example/a/b/../.././../../e"     "http://example/e" ,normalize-uri-path]))

(define (make-uri-case->iri-case norm)
  (lambda (test-case)
    (let ([desc (car test-case)]
          [action (cadr test-case)]
          [result (caddr test-case)]
          [op (cadddr test-case)])
      (let ([desc (string-append desc " (IRI)")])
        `(,desc ,action ,result ,norm)))))

;; Reuse the URI test cases for IRIs:
(define iri-case-normalization
  (map (make-uri-case->iri-case normalize-iri-case) uri-case-normalization))
(define iri-case-normalization/extra
  `(;; Only U.S. ASCII has a canonical lower-case representation
    ["Host non-U.S. ASCII is case-sensitive" "http://CRÊPES.example.org" "http://crÊpes.example.org" ,normalize-iri-case]))

(define iri-escaped-normalization
  (map (make-uri-case->iri-case normalize-iri-escape) uri-escaped-normalization))

(define iri-escaped-normalization/extra
  `(;; Other permissible character(s) escaped are decoded
    ["User permissible escape decoded"   "http://dosh%C2%A3@crepes.example.org" "http://dosh£@crepes.example.org" ,normalize-iri-escape]
    ["Host permissible escape decoded"    "http://cr%C3%AApes.example.org"      "http://crêpes.example.org"       ,normalize-iri-escape]
    ["Path permissible characters are decoded" "http://crepes.example.org/in/Rennes/Cr%C3%AAperie" "http://crepes.example.org/in/Rennes/Crêperie"   ,normalize-uri-escape]
    ["Query permissible characters are decoded" "http://crepes.example.org/in/Rennes?Dim.%E2%80%A5Sam." "http://crepes.example.org/in/Rennes?Dim.‥Sam."   ,normalize-iri-escape]
    ["Fragment permissible characters are decoded" "http://crepes.example.org/in/Rennes#L'%C3%89tage" "http://crepes.example.org/in/Rennes#L'Étage"   ,normalize-iri-escape]
    ["Wholly escaped wholly decoded"        "https://en.wiktionary.org/wiki/%E1%BF%AC%CF%8C%CE%B4%CE%BF%CF%82" "https://en.wiktionary.org/wiki/Ῥόδος" ,normalize-iri-escape]
    ["Partially normalized wholly decoded"  "https://example.org/ceol/%C3%89irigh'sCuirOrtDoChuid%C3%89adaigh" "https://example.org/ceol/Éirigh'sCuirOrtDoChuidÉadaigh" ,normalize-iri-escape]
    ["Wholly normalized not reencoded"       "https://en.wiktionary.org/wiki/Ῥόδος" "https://en.wiktionary.org/wiki/Ῥόδος" ,normalize-iri-escape]
    ["Repeated normalization is indepodent" "https://en.wiktionary.org/wiki/Ῥόδος"  "https://en.wiktionary.org/wiki/Ῥόδος" ,(compose normalize-iri-escape normalize-iri-escape)]))

(define iri-path-normalization
  (map (make-uri-case->iri-case normalize-iri-path) uri-path-normalization))

(define (make-test-case-of ->res =?)
  (lambda (test-case)
    (let ([desc (car test-case)]
          [action (cadr test-case)]
          [result (caddr test-case)]
          [norm (cadddr test-case)])
      (test-assert desc
        (let* ([acted-on (norm (->res action))]
               [expecting (->res result)])
          (=? acted-on expecting))))))

(define uri-test-case-of (make-test-case-of string->uri uri=?))
(define iri-test-case-of (make-test-case-of string->iri iri=?))

(test-begin "RFC 3986 URI case normalization")
(for-each uri-test-case-of uri-case-normalization)

(test-begin "RFC 3987 IRI case normalization")
(for-each iri-test-case-of iri-case-normalization)
(for-each iri-test-case-of iri-case-normalization/extra)

(test-begin "RFC 3986 URI escaped normalization")
(for-each uri-test-case-of uri-escaped-normalization)

(test-begin "RFC 3987 IRI escaped normalization")
(for-each iri-test-case-of iri-escaped-normalization)

(test-begin "RFC 3986 URI path segment normalization")
(for-each uri-test-case-of uri-path-normalization)
(test-begin "RFC 3987 IRI path segment normalization")
(for-each iri-test-case-of iri-path-normalization)

#|
   Normalisation test cases are tested slightly differently
|#
(define uri-to-iri-normalization
  `(["Wholly escaped path normalized" "https://en.wiktionary.org/wiki/%E1%BF%AC%CF%8C%CE%B4%CE%BF%CF%82" "https://en.wiktionary.org/wiki/Ῥόδος"]
    ["Partially escaped path normalized" "https://example.org/ceol/%C3%89irigh'sCuirOrtDoChuid%C3%89adaigh" "https://example.org/ceol/Éirigh'sCuirOrtDoChuidÉadaigh"]))

(define iri-to-uri-normalization
  `(["Wholly escapable path escaped" "https://en.wiktionary.org/wiki/Ῥόδος" "https://en.wiktionary.org/wiki/%E1%BF%AC%CF%8C%CE%B4%CE%BF%CF%82"]
    ["Partialy escapable path escaped" "https://example.org/ceol/Éirigh'sCuirOrtDoChuidÉadaigh" "https://example.org/ceol/%C3%89irigh'sCuirOrtDoChuid%C3%89adaigh"]))

(define (make-conversion-case-of ->action ->result conv =?)
  (lambda (test-case)
    (let ([desc (car test-case)]
          [action (cadr test-case)]
          [result (caddr test-case)])
      (test-assert desc
        (let* ([acted-on (conv (->action action))]
               [expecting (->result result)])
          (=? acted-on expecting))))))

(define uri-to-iri-case-of (make-conversion-case-of string->uri string->iri uri->iri iri=?))
(define iri-to-uri-case-of (make-conversion-case-of string->iri string->uri iri->uri uri=?))

(test-begin "URI to IRI")
(for-each uri-to-iri-case-of uri-to-iri-normalization)

(test-begin "IRI to URI")
(for-each iri-to-uri-case-of iri-to-uri-normalization)

;;; test-relative

(define turtle-common-cases
  '("g:h"
    "g"
    "./g"
    "g/"
    "/g"
    "//g"
    "?y"
    "g?y"
    "#s"
    "g#s"
    "g?y#s"
    ";x"
    "g;x"
    "g;x?y#s"
    ""
    "."
    "./"
    ".."
    "../"
    "../g"
    "../.."
    "../../"
    "../../g"
    "../../../g"
    "../../../../g"
    "/./g"
    "/../g"
    "g."
    ".g"
    "g.."
    "..g"
    "./../g"
    "./g/."
    "g/./h"
    "g/../h"
    "g;x=1/./y"
    "g;x=1/../y"
    "g?y/./x"
    "g?y/../x"
    "g#s/./x"
    "g#s/../x"))

(define turtle-base01 (string->iri"http://a/bb/ccc/d;p?q"))
(define turtle-expected01
  '("g:h"
    "http://a/bb/ccc/g"
    "http://a/bb/ccc/g"
    "http://a/bb/ccc/g/"
    "http://a/g"
    "http://g"
    "http://a/bb/ccc/d;p?y"
    "http://a/bb/ccc/g?y"
    "http://a/bb/ccc/d;p?q#s"
    "http://a/bb/ccc/g#s"
    "http://a/bb/ccc/g?y#s"
    "http://a/bb/ccc/;x"
    "http://a/bb/ccc/g;x"
    "http://a/bb/ccc/g;x?y#s"
    "http://a/bb/ccc/d;p?q"
    "http://a/bb/ccc/"
    "http://a/bb/ccc/"
    "http://a/bb/"
    "http://a/bb/"
    "http://a/bb/g"
    "http://a/"
    "http://a/"
    "http://a/g"
    "http://a/g"
    "http://a/g"
    "http://a/g"
    "http://a/g"
    "http://a/bb/ccc/g."
    "http://a/bb/ccc/.g"
    "http://a/bb/ccc/g.."
    "http://a/bb/ccc/..g"
    "http://a/bb/g"
    "http://a/bb/ccc/g/"
    "http://a/bb/ccc/g/h"
    "http://a/bb/ccc/h"
    "http://a/bb/ccc/g;x=1/y"
    "http://a/bb/ccc/y"
    "http://a/bb/ccc/g?y/./x"
    "http://a/bb/ccc/g?y/../x"
    "http://a/bb/ccc/g#s/./x"
    "http://a/bb/ccc/g#s/../x"))

(define turtle-base02 (string->iri"http://a/bb/ccc/d/"))
(define turtle-expected02
  '("g:h"
    "http://a/bb/ccc/d/g"
    "http://a/bb/ccc/d/g"
    "http://a/bb/ccc/d/g/"
    "http://a/g"
    "http://g"
    "http://a/bb/ccc/d/?y"
    "http://a/bb/ccc/d/g?y"
    "http://a/bb/ccc/d/#s"
    "http://a/bb/ccc/d/g#s"
    "http://a/bb/ccc/d/g?y#s"
    "http://a/bb/ccc/d/;x"
    "http://a/bb/ccc/d/g;x"
    "http://a/bb/ccc/d/g;x?y#s"
    "http://a/bb/ccc/d/"
    "http://a/bb/ccc/d/"
    "http://a/bb/ccc/d/"
    "http://a/bb/ccc/"
    "http://a/bb/ccc/"
    "http://a/bb/ccc/g"
    "http://a/bb/"
    "http://a/bb/"
    "http://a/bb/g"
    "http://a/g"
    "http://a/g"
    "http://a/g"
    "http://a/g"
    "http://a/bb/ccc/d/g."
    "http://a/bb/ccc/d/.g"
    "http://a/bb/ccc/d/g.."
    "http://a/bb/ccc/d/..g"
    "http://a/bb/ccc/g"
    "http://a/bb/ccc/d/g/"
    "http://a/bb/ccc/d/g/h"
    "http://a/bb/ccc/d/h"
    "http://a/bb/ccc/d/g;x=1/y"
    "http://a/bb/ccc/d/y"
    "http://a/bb/ccc/d/g?y/./x"
    "http://a/bb/ccc/d/g?y/../x"
    "http://a/bb/ccc/d/g#s/./x"
    "http://a/bb/ccc/d/g#s/../x"))

(define turtle-cases07 (append turtle-common-cases '("http:g")))
(define turtle-base07 (string->iri"file:///a/bb/ccc/d;p?q"))
(define turtle-expected07
  '("g:h"
    "file:///a/bb/ccc/g"
    "file:///a/bb/ccc/g"
    "file:///a/bb/ccc/g/"
    "file:///g"
    "file://g"
    "file:///a/bb/ccc/d;p?y"
    "file:///a/bb/ccc/g?y"
    "file:///a/bb/ccc/d;p?q#s"
    "file:///a/bb/ccc/g#s"
    "file:///a/bb/ccc/g?y#s"
    "file:///a/bb/ccc/;x"
    "file:///a/bb/ccc/g;x"
    "file:///a/bb/ccc/g;x?y#s"
    "file:///a/bb/ccc/d;p?q"
    "file:///a/bb/ccc/"
    "file:///a/bb/ccc/"
    "file:///a/bb/"
    "file:///a/bb/"
    "file:///a/bb/g"
    "file:///a/"
    "file:///a/"
    "file:///a/g"
    "file:///g"
    "file:///g"
    "file:///g"
    "file:///g"
    "file:///a/bb/ccc/g."
    "file:///a/bb/ccc/.g"
    "file:///a/bb/ccc/g.."
    "file:///a/bb/ccc/..g"
    "file:///a/bb/g"
    "file:///a/bb/ccc/g/"
    "file:///a/bb/ccc/g/h"
    "file:///a/bb/ccc/h"
    "file:///a/bb/ccc/g;x=1/y"
    "file:///a/bb/ccc/y"
    "file:///a/bb/ccc/g?y/./x"
    "file:///a/bb/ccc/g?y/../x"
    "file:///a/bb/ccc/g#s/./x"
    "file:///a/bb/ccc/g#s/../x"
    "http:g"))

;;;;

(define turtle-base08a (string->iri"http://abc/def/ghi"))
(define turtle-cases08a '("."
                   ".?a=b"
                   ".#a=b"
                   ".."
                   "..?a=b"
                   "..#a=b"))
(define turtle-expected08a '("http://abc/def/"
                      "http://abc/def/?a=b"
                      "http://abc/def/#a=b"
                      "http://abc/"
                      "http://abc/?a=b"
                      "http://abc/#a=b"))

(define turtle-base08b (string->iri"http://ab//de//ghi"))
(define turtle-cases08b '("xyz" "./xyz" "../xyz"))
(define turtle-expected08b '("http://ab//de//xyz"
                      "http://ab//de//xyz"
                      "http://ab//de/xyz"))

(define turtle-base08c (string->iri"http://abc/d:f/ghi"))
(define turtle-cases08c '("xyz"
                   "./xyz"
                   "../xyz"))
(define turtle-expected08c '("http://abc/d:f/xyz"
                      "http://abc/d:f/xyz"
                      "http://abc/xyz"))

(define (make-run-manual-case base-iri)
  (lambda (in out)
    (let ([expanded-input
           (resolve-iri base-iri (string->iri in))]
          [out-as-is (string->iri out)])
      (test-assert (format "~s <> ~s -> ~s" base-iri in out)
                   (iri=? expanded-input out-as-is)))))

(define (run-cases base-iri test-cases expected)
  (unless (null? test-cases)
    (for-each (make-run-manual-case base-iri)
              test-cases
              expected)))

(test-begin "RFC 3987 relative reference resolution (RDF/Turtle test cases)")

(run-cases turtle-base01 turtle-common-cases turtle-expected01)
(run-cases turtle-base02 turtle-common-cases turtle-expected02)
(run-cases turtle-base07 turtle-cases07 turtle-expected07)
(run-cases turtle-base08a turtle-cases08a turtle-expected08a)
(run-cases turtle-base08b turtle-cases08b turtle-expected08b)
(run-cases turtle-base08c turtle-cases08c turtle-expected08c)

(define swap-cases
  '(;; test cases from Python URI implementation
    ["foo:xyz" "bar:abc" "bar:abc"]
    ["http://example/x/y/z" "../abc" "http://example/x/abc"]
    ["http://example2/x/y/z" "//example/x/abc" "http://example/x/abc"]
    ["http://ex/x/y/z" "../r" "http://ex/x/r"]

    ["http://ex/x/y" "q/r" "http://ex/x/q/r"]
    ["http://ex/x/y" "q/r#s" "http://ex/x/q/r#s"]
    ["http://ex/x/y" "q/r#s/t" "http://ex/x/q/r#s/t"]
    ["http://ex/x/y" "ftp://ex/x/q/r" "ftp://ex/x/q/r"]
    ["http://ex/x/y" "y" "http://ex/x/y"]
    ["http://ex/x/y/" "." "http://ex/x/y/"]
    ["http://ex/x/y/pdq" "pdq" "http://ex/x/y/pdq"]
    ["http://ex/x/y/" "z/" "http://ex/x/y/z/"]
    ["file:/swap/test/animal.rdf" "animal.rdf#Animal" "file:/swap/test/animal.rdf#Animal"]
    ["file:/e/x/y/z" "../abc" "file:/e/x/abc"]
    ["file:/example2/x/y/z" "../../../example/x/abc" "file:/example/x/abc"]
    ["file:/ex/x/y/z" "../r" "file:/ex/x/r"]
    ["file:/ex/x/y/z" "../../../r" "file:/r"]
    ["file:/ex/x/y" "q/r" "file:/ex/x/q/r"]
    ["file:/ex/x/y" "q/r#s" "file:/ex/x/q/r#s"]
    ["file:/ex/x/y" "q/r#" "file:/ex/x/q/r#"]
    ["file:/ex/x/y" "q/r#s/t" "file:/ex/x/q/r#s/t"]
    ["file:/ex/x/y" "ftp://ex/x/q/r" "ftp://ex/x/q/r"]
    ["file:/ex/x/y" "y" "file:/ex/x/y"]
    ["file:/ex/x/y/" "." "file:/ex/x/y/"]
    ["file:/ex/x/y/pdq" "pdq" "file:/ex/x/y/pdq"]
    ["file:/ex/x/y/" "z/" "file:/ex/x/y/z/"]
    ["file:/devel/WWW/2000/10/swap/test/reluri-1.n3" "//meetings.example.com/cal#m1" "file://meetings.example.com/cal#m1"]
    ["file:/home/connolly/w3ccvs/WWW/2000/10/swap/test/reluri-1.n3" "//meetings.example.com/cal#m1" "file://meetings.example.com/cal#m1"]
    ["file:/some/dir/foo" ".#blort" "file:/some/dir/#blort"]
    ["file:/some/dir/foo" ".#" "file:/some/dir/#"]
    ;; Graham Klyne https://lists.w3.org/Archives/Public/uri/2003Feb/0016.html
    ["http://example/x/y%2Fz" "abc" "http://example/x/abc"]
    ["http://example/x/y/z" "../../x%2Fabc" "http://example/x%2Fabc"]
    ["http://example/x/y%2Fz" "../x%2Fabc" "http://example/x%2Fabc"]
    ["http://example/x%2Fy/z" "abc" "http://example/x%2Fy/abc"]
    #| Ryan Lee |#
    ["http://example/x/abc.efg" "." "http://example/x/"]))

#|
   The following extra cases were lifted directly form Haskell's network-uri.
   I identified these when I was looking for comprehensive test cases, and as far as
   I can tell, these cases are largely accounted for by the previous tests. The main
   point of difference with network-uri is in the final two test cases, which are
   explicitly part of the SRFI document's test suite.
|#
(define hs-network-uri-nonrel-cases
  `(;; Check handling of queries and fragments with non-relative paths
    ["mailto:local1@domain1?query1" "local2@domain2" "mailto:local2@domain2"]
    ["mailto:local1@domain1" "local2@domain2?query2" "mailto:local2@domain2?query2"]
    ["mailto:local1@domain1?query1" "local2@domain2?query2" "mailto:local2@domain2?query2"]
    ["mailto:local@domain?query1" "?query2" "mailto:local@domain?query2"]
    ["mailto:?query1" "local@domain?query2" "mailto:local@domain?query2"]
    ["mailto:local@domain?query1" "?query2" "mailto:local@domain?query2"]
    ["foo:bar" "http://example/a/b?c/../d" "http://example/a/b?c/../d"]
    ["foo:bar" "http://example/a/b#c/../d" "http://example/a/b#c/../d"]))

(define hs-network-uri-invertible-cases
  '(#| I'm quoting a comment in the Haskell network-uri test file verbatim:

       "These (78-81) are some awkward test cases thrown up by a question on the URI list:
        http://lists.w3.org/Archives/Public/uri/2005Jul/0013
        Note that RFC 3986 discards path segments after the final '/' only when merging two
        paths - otherwise the final segment in the base URI is maintained.  This leads to
        difficulty in constructing a reversible relativeTo/relativeFrom pair of functions."
    |#
    ["http://www.example.com/data/limit/.." "test.xml" "http://www.example.com/data/limit/test.xml"]
    ["file:/some/dir/foo" "./#blort" "file:/some/dir/#blort"]
    ["file:/some/dir/foo" "./#" "file:/some/dir/#"]
    ["file:/some/dir/.." "./#blort" "file:/some/dir/#blort"]
    ;; testRelative91 = testRelSplit "testRelative91" "http://example.org/base/uri" "http:this" "this"
    ["http://example.org/base/uri" "http:this" "http:this"]
    ["http:base" "http:this" "http:this"]
    ["f://example.org/base/a" "b/c//d/e" "f://example.org/base/b/c//d/e"]
    ["mid:m@example.ord/c@example.org" "m2@example.ord/c2@example.org" "mid:m@example.ord/m2@example.ord/c2@example.org"]
    ["file:///C:/DEV/Haskell/lib/HXmlToolbox-3.01/examples/" "mini1.xml" "file:///C:/DEV/Haskell/lib/HXmlToolbox-3.01/examples/mini1.xml"]
    ["foo:a/y/z" "../b/c" "foo:a/b/c"]))

(define all-hs-network-uri-cases
  (append hs-network-uri-nonrel-cases hs-network-uri-invertible-cases))

(define (run-misc test-case)
  (let ([base (car test-case)]
        [ref (cadr test-case)]
        [expect (caddr test-case)])
    (let ([base/iri (string->iri base)]
          [ref/iri (string->iri ref)]
          [expect/iri (string->iri expect)]
          [label (format "<~a> ++ <~a> => <~a>"
                         base
                         ref
                         expect)])
      (test-assert label
        (iri=? expect/iri
               (resolve-iri base/iri ref/iri))))))

(test-begin "RFC 3987 relative reference resolution (miscellaneous test cases)")
(for-each run-misc swap-cases)
(for-each run-misc all-hs-network-uri-cases)

(define abnormal-cases
  '(;; Over-deep `..' traversal is clamped at root, not an error:
    ["http://a/b/c/d;p?q" "../../../g"    "http://a/g"]
    ["http://a/b/c/d;p?q" "../../../../g" "http://a/g"]
    ["http://a/b/c/d;p?q" "../../../.."   "http://a/"]
    ["http://a/b/c/d;p?q" "../../../../"  "http://a/"]
    ;; Dotted segments in absolute paths are removed:
    ["http://a/b/c/d;p?q" "/./g"  "http://a/g"]
    ["http://a/b/c/d;p?q" "/../g" "http://a/g"]
    ;; These are NOT dot-segments; literal names, not traversal:
    ["http://a/b/c/d;p?q" "g.." "http://a/b/c/g.."]
    ["http://a/b/c/d;p?q" "..g" "http://a/b/c/..g"]
    ;; Dots do not affect query or fragment:
    ["http://a/b/c/d;p?q" "g?y/./x"  "http://a/b/c/g?y/./x"]
    ["http://a/b/c/d;p?q" "g?y/../x" "http://a/b/c/g?y/../x"]
    ["http://a/b/c/d;p?q" "g#s/./x"  "http://a/b/c/g#s/./x"]
    ["http://a/b/c/d;p?q" "g#s/../x" "http://a/b/c/g#s/../x"]
    #| The following two test cases test what happens if we normalize
       a path to be empty. Specifically an empty path can never be parsed
       as an empty internal representation (zero-length u16vector), so this
       must be normalized to #f in order to parse the equivalent <foo:>
       string representation to the same IRI record. |#
    ["foo:a" "." "foo:"]
    ["foo:a" ".." "foo:"]
    #|
       The following two normalization cases are numbered testRelative94 and testRelative99
       in Haskell network-uri test file. The string representation <f://g> is given as result
       of both.

       I don't think this is tenable, because this is parsed with `f' as scheme component and
       `g' as host, because `://' always separates a scheme and authority component. I believe
       this is a limitation of a string representation of URIs: there's no way to preserve
       the separation after normalization.

       RFC 3986 section 4.2 explicitly emphasises that `./some/path' is semantically equivalent
       to the bare, undotted path, and to use that for disambiguation of relative references
       with colons. Sufficiently robust normalization should thus make sure not to normalize a
       path which would have a different meaning when represented as a string and then re-parsed.
       That is, prefix such a path with `./'!

       In these two examples, relative reference resolution would elicit the path `//g'. There
       is no authority component defined, hence that path is invalid for the parser (since it
       has an empty segment with a leading slash, only admitted by the `path-abempty' production)
       Although this path /would/ be valid if we wrote e.g. <f:////g> (empty registered name
       component), the empty registered name portion would not be produced by the relative
       reference resolution or normalization procedure as described in RFC 3986.
    |#
    ["f:/a" ".//g" "f:.///g"]
    ["f:/a/" "..//g" "f:.///g"]))

(test-begin "RFC 3987 relative reference resolution (abnormal test cases)")
(for-each run-misc abnormal-cases)

(define (run-relativize test-case)
  (let ([base (car test-case)]
        [reference (cadr test-case)]
        [resolved (caddr test-case)])
    (let* ([base-iri (string->iri base)]
           [resolved-iri (string->iri resolved)]
           [expected-ref (string->iri reference)]
           [elicited-ref (relativize-iri base-iri resolved-iri)])
      (test-assert
       (format "~s > ~s    => ~s\n" base-iri resolved-iri expected-ref)
       (iri=? elicited-ref expected-ref)))))

(define (run-relativize-inversion test-case)
  (let ([base (car test-case)]
        [reference (cadr test-case)]
        [resolved (caddr test-case)])
    (let* ([base-iri (string->iri base)]
           [resolved-iri (string->iri resolved)]
           [expected-ref (string->iri reference)])
      (test-assert (format "relativize . resolve base(~s), resolved(~s), expected(~s)"
                           base resolved-iri expected-ref)
                   (iri=? (relativize-iri base-iri (resolve-iri base-iri expected-ref))
                          expected-ref))
      (test-assert (format "resolve . relativize base(~s), resolved(~s), expected(~s)"
                           base resolved-iri expected-ref)
                   (iri=? (resolve-iri base-iri (relativize-iri base-iri resolved-iri))
                          resolved-iri)))))

(define chicken-uri-generic-cases
  `(;; Chicken uri-generic `reverse-extra-cases'
    ["http://a/b/c/d;p?q" "d;p" "http://a/b/c/d;p?q"]
    ["http://a/b/c/d;p?q" "e" "http://a/b/c/e"]
    ["http://a/b/c/d;p?q" "." "http://a/b/c/"]
    ["http://a/b/c/d;p?q" "../e" "http://a/b/e"]
    ["http://a/b/c/d;p?q" "../c" "http://a/b/c"] ;; Slightly weird: dir in base, file in target
    ["http://a/b/c/d;p?q" ".." "http://a/b/"]
    ["http://a/b/c/d;p?q" "../.." "http://a/"] ;; or "/", but that's not convenient
    ["http://a/b/c/d;p?q" "//a" "http://a"] ; No relative representation possible
    ["http://a/b/c/d;p?q" "//b" "http://b"]
    ["http://a/b/c/d;p?q" "//b/" "http://b/"]
    ["http://a/b/c/d;p?q" "//b/c" "http://b/c"]
    ["http://a/b/c/d;p?q" "ftp://a/b/c/d;p?q" "ftp://a/b/c/d;p?q"]
    ["http://a/b/c/d;p?q" "ftp://x/y/z;a?b" "ftp://x/y/z;a?b"]))

(test-begin "non-RFC relativize-iri")

#|
   Need to test these two tricky cases explicitly:
|#
(test-assert "extract-iri-reference <f:/a> ++ <f:.///g> => <.//g>)"
  (iri=? (relativize-iri (string->iri "f:/a")
                         (string->iri "f:.///g"))
         (string->iri ".//g")))

(test-assert "extract-iri-reference <f:/a/> ++ <f:.///g> => <..//g>)"
  (iri=? (relativize-iri (string->iri "f:/a/")
                         (string->iri "f:.///g"))
         (string->iri "..//g")))

(for-each run-relativize swap-cases)
(for-each run-relativize chicken-uri-generic-cases)

;;; test-setters
#|
   Tests for in-place setters, namely with respect to preserving internal consistency
   with respect to setting authority components and path.
|#

(define-syntax test-authority
  (syntax-rules ()
    [(_ (user host port) expr)
     (test-equal (list user host port)
                 (call-with-values (lambda () expr)
                   (lambda auth auth)))]
    [(_ label (user host port) expr)
     (test-equal label
                 (list user host port)
                 (call-with-values (lambda () expr)
                   (lambda auth auth)))]))

(test-begin "set URI user")
#|
   User cases:
   a) Nil authority (all #f). Update to non-nil.
   b) Nil authority. Update user to nil. No effect.
   c) Non-nil user, nil host/port. Target user is nil. Expect user to be nil; hostname "".
   d) Non-nil user, non-nil host. Target user is nil. Expect user to be nil; hostname same
   e) Non-nil user, non-nil port. Target user is nil. Expect user to be nil; port same
   f) path-abempty, set authority to nil. Expect error.
   g) path-rootless, set authority. Expect error.

   With respect to (f) and (g), path-abempty generalises path-absolute, so setting the
   authority component for a path-absolute path (like in (a)) would succeed.
|#
(define sample-user-uri0 (string->uri "urn:/some/where/place"))
(define sample-user-uri1 (string->uri "urn:/some/where/place"))
(define sample-user-uri2 (string->uri "urn://user@"))
(define sample-user-uri3 (string->uri "urn://user@example.org"))
(define sample-user-uri4 (string->uri "urn://user@:80"))
(define sample-user-uri5 (string->uri "urn://user@//some/where/place"))
(define sample-user-uri6 (string->uri "urn:some/where/place"))

(test-assert "Persistence of update URI user"
 (and (equal? "persistent"
              (uri-user (update-uri-user sample-user-uri0 "persistent")))
      (not    (uri-user sample-user-uri0))))

(test-authority "URI nil authority, update user to non-nil"
                ("user" #f #f)
                (uri-authority (update-uri-user sample-user-uri0 "user")))

(test-authority "URI nil authority, update user to nil"
                (#f #f #f)
                (uri-authority (update-uri-user sample-user-uri1 #f)))

(test-authority "URI non-nil user, nil host/port, update user to nil"
                (#f #f #f)
                (uri-authority (update-uri-user sample-user-uri2 #f)))

(test-authority "URI non-nil user, non-nil host, nil port, update user to nil"
                (#f "example.org" #f)
                (uri-authority (update-uri-user sample-user-uri3 #f)))

(test-authority "URI non-nil user, non-nil port, nil host, update user to nil"
                (#f #f 80)
                (uri-authority (update-uri-user sample-user-uri4 #f)))

(test-error (update-uri-user sample-user-uri5 #f))
(test-error (update-uri-user sample-user-uri6 "user"))

(test-begin "set IRI user")

(define sample-user-iri0 (string->iri "urn:/some/where/place"))
(define sample-user-iri1 (string->iri "urn:/some/where/place"))
(define sample-user-iri2 (string->iri "urn://user@"))
(define sample-user-iri3 (string->iri "urn://user@example.org"))
(define sample-user-iri4 (string->iri "urn://user@:80"))
(define sample-user-iri5 (string->iri "urn://user@//some/where/place"))
(define sample-user-iri6 (string->iri "urn:some/where/place"))

(test-assert "Persistence of update IRI user"
 (and (equal? "persistent"
              (iri-user (update-iri-user sample-user-iri0 "persistent")))
      (not    (iri-user sample-user-iri0))))

(test-authority "IRI nil authority, update user to non-nil"
                ("user" #f #f)
                (iri-authority (update-iri-user sample-user-iri0 "user")))

(test-authority "IRI nil authority, update user to nil"
                (#f #f #f)
                (iri-authority (update-iri-user sample-user-iri1 #f)))

(test-authority "IRI non-nil user, nil host/port, update user to nil"
                (#f #f #f)
                (iri-authority (update-iri-user sample-user-iri2 #f)))

(test-authority "IRI non-nil user, non-nil host, nil port, update user to nil"
                (#f "example.org" #f)
                (iri-authority (update-iri-user sample-user-iri3 #f)))

(test-authority "IRI non-nil user, non-nil port, nil host, update user to nil"
                (#f #f 80)
                (iri-authority (update-iri-user sample-user-iri4 #f)))

(test-error (update-iri-user sample-user-iri5 #f))
(test-error (update-iri-user sample-user-iri6 "user"))

;;;

(test-begin "set URI host")
#|
   Host cases:
   a) Nil authority (all #f). Update host to non-nil
   b) Nil authority. Update host to nil. No effect.
   c) Non-nil host, nil user/port. Target host is nil. Expect hostname to be "".
   d) Non-nil host, non-nil user, nil port. Target host is nil. Expect hostname to be nil.
   e) Non-nil host, non-nil port, nil user. Target host is nil. Expect hostname to be nil.
   f) path-abempty, set authority to nil. Expect error.
   g) path-rootless, set authority. Expect error.
|#
(define sample-host-uri0 (string->uri "urn:/some/where/place"))
(define sample-host-uri1 (string->uri "urn:/some/where/place"))
(define sample-host-uri2 (string->uri "urn://"))
(define sample-host-uri3 (string->uri "urn://user@example.org"))
(define sample-host-uri4 (string->uri "urn://example.org:80"))
(define sample-host-uri5 (string->uri "urn://example.org//some/where/place"))
(define sample-host-uri6 (string->uri "urn:some/where/place"))

(test-assert "Persistence of update URI host"
 (and (equal? "persistent"
              (uri-host (update-uri-host sample-user-uri0 "persistent")))
      (not    (uri-host sample-user-uri0))))

(test-authority "URI nil authority, update host to non-nil"
                (#f "example.org" #f)
                (uri-authority (update-uri-host sample-host-uri0 "example.org")))

(test-authority "URI nil authority, update host to nil"
                (#f #f #f)
                (uri-authority (update-uri-host sample-host-uri1 #f)))

(test-authority "URI non-nil host, nil user/port, update host to nil"
                (#f #f #f)
                (uri-authority (update-uri-host sample-host-uri2 #f)))

(test-authority "URI non-nil host, non-nil user, nil port, update host to nil"
                ("user" #f #f)
                (uri-authority (update-uri-host sample-host-uri3 #f)))

(test-authority "URI non-nil host, non-nil port, nil user, upadte host to nil"
                (#f #f 80)
                (uri-authority (update-uri-host sample-host-uri4 #f)))

(test-error (update-uri-host sample-host-uri5 #f))
(test-error (update-uri-host sample-host-uri6 "example.org"))

(test-begin "set IRI host")

(define sample-host-iri0 (string->iri "urn:/some/where/place"))
(define sample-host-iri1 (string->iri "urn:/some/where/place"))
(define sample-host-iri2 (string->iri "urn://"))
(define sample-host-iri3 (string->iri "urn://user@example.org"))
(define sample-host-iri4 (string->iri "urn://example.org:80"))
(define sample-host-iri5 (string->iri "urn://example.org//some/where/place"))
(define sample-host-iri6 (string->iri "urn:some/where/place"))

(test-assert "Persistence of update IRI host"
 (and (equal? "persistent"
              (iri-host (update-iri-host sample-user-iri0 "persistent")))
      (not    (iri-host sample-user-iri0))))

(test-authority "IRI nil authority, update host to non-nil"
                (#f "example.org" #f)
                (iri-authority (update-iri-host sample-host-iri0 "example.org")))

(test-authority "IRI nil authority, update host to nil"
                (#f #f #f)
                (iri-authority (update-iri-host sample-host-iri1 #f)))

(test-authority "IRI non-nil host, nil user/port, update host to nil"
                (#f #f #f)
                (iri-authority (update-iri-host sample-host-iri2 #f)))

(test-authority "IRI non-nil host, non-nil user, nil port, update host to nil"
                ("user" #f #f)
                (iri-authority (update-iri-host sample-host-iri3 #f)))

(test-authority "IRI non-nil host, non-nil port, nil user, upadte host to nil"
                (#f #f 80)
                (iri-authority (update-iri-host sample-host-iri4 #f)))

(test-error (update-iri-host sample-host-iri5 #f))
(test-error (update-iri-host sample-host-iri6 "example.org"))

;;;

(test-begin "set URI port")
#|
   Port cases:
   a) Nil authority (all #f). Update port to non-nil.
   b) Nil authority. Update port to nil. No effect.
   c) Non-nil port, nil host/user. Target port is nil. Expect hostname to be "".
   d) Non-nil port, non-nil user, nil host. Target port is nil. Expect hostname to be nil.
   e) Non-nil port, non-nil host, nil user. Target port is nil. Expect hostname to be non-nil.
|#
(define sample-port-uri0 (string->uri "urn:/some/where/place"))
(define sample-port-uri1 (string->uri "urn:/some/where/place"))
(define sample-port-uri2 (string->uri "urn://:80"))
(define sample-port-uri3 (string->uri "urn://user@:80"))
(define sample-port-uri4 (string->uri "urn://example.org:80"))
(define sample-port-uri5 (string->uri "urn://:80//some/where/place"))
(define sample-port-uri6 (string->uri "urn:some/where/place"))

(test-assert "Persistence of update URI port"
 (and (equal? 8080
              (uri-port (update-uri-port sample-port-uri0 8080)))
      (not    (uri-port sample-port-uri0))))

(test-authority "URI nil authority, update port to non-nil"
                (#f #f 80)
                (uri-authority (update-uri-port sample-port-uri0 80)))

(test-authority "URI nil authority, update port to nil. No effect."
                (#f #f #f)
                (uri-authority (update-uri-port sample-port-uri1 #f)))

(test-authority "URI non-nil port, nil host/user, update port to nil"
                (#f #f #f)
                (uri-authority (update-uri-port sample-port-uri2 #f)))

(test-authority "URI non-nil port, non-nil user, nil host, update port to nil"
                ("user" #f #f)
                (uri-authority (update-uri-port sample-port-uri3 #f)))

(test-authority "URI non-nil port, nil user, non-nil host, update port to nil"
                (#f "example.org" #f)
                (uri-authority (update-uri-port sample-port-uri4 #f)))

(test-error (update-uri-port sample-port-uri5 #f))
(test-error (update-uri-port sample-port-uri6 19))

(test-begin "set IRI port")
#|
   Port cases:
   a) Nil authority (all #f). Update port to non-nil.
   b) Nil authority. Update port to nil. No effect.
   c) Non-nil port, nil host/user. Target port is nil. Expect hostname to be "".
   d) Non-nil port, non-nil user, nil host. Target port is nil. Expect hostname to be nil.
   e) Non-nil port, non-nil host, nil user. Target port is nil. Expect hostname to be non-nil.
|#
(define sample-port-iri0 (string->iri "urn:/some/where/place"))
(define sample-port-iri1 (string->iri "urn:/some/where/place"))
(define sample-port-iri2 (string->iri "urn://:80"))
(define sample-port-iri3 (string->iri "urn://user@:80"))
(define sample-port-iri4 (string->iri "urn://example.org:80"))
(define sample-port-iri5 (string->iri "urn://:80//some/where/place"))
(define sample-port-iri6 (string->iri "urn:some/where/place"))

(test-assert "Persistence of update IRI port"
 (and (equal? 8080
              (iri-port (update-iri-port sample-port-iri0 8080)))
      (not    (iri-port sample-port-iri0))))

(test-authority "IRI nil authority, update port to non-nil"
                (#f #f 80)
                (iri-authority (update-iri-port sample-port-iri0 80)))

(test-authority "IRI nil authority, update port to nil. No effect."
                (#f #f #f)
                (iri-authority (update-iri-port sample-port-iri1 #f)))

(test-authority "IRI non-nil port, nil host/user, update port to nil"
                (#f #f #f)
                (iri-authority (update-iri-port sample-port-iri2 #f)))

(test-authority "IRI non-nil port, non-nil user, nil host, update port to nil"
                ("user" #f #f)
                (iri-authority (update-iri-port sample-port-iri3 #f)))

(test-authority "IRI non-nil port, nil user, non-nil host, update port to nil"
                (#f "example.org" #f)
                (iri-authority (update-iri-port sample-port-iri4 #f)))

(test-error (update-iri-port sample-port-iri5 #f))
(test-error (update-iri-port sample-port-iri6 19))

;;;

(test-begin "set URI path")
#| In these test cases, we consider abempty paths which start with a double slash.
   path-absolute paths restrict this to a single slash.

   a) Authority is set, path is abempty. Set path to absolute. Expect success.
   b) Authority is set, path is abempty. Set path to empty. Expect success.
   c) Authority is set, path is abempty. Set path to noscheme. Expect failure.
   d) Authority is nil, path is absolute. Set path to abempty. Expect failure.
   e) Authority is nil, path is noscheme. Set path to abempty. Expect failure.
   f) Authority is nil, path is empty. Set path to abempty. Expect failure.
|#

(define sample-path-uri0 (string->uri "urn://example.org//some/where/place"))
(define sample-path-uri1 (string->uri "urn://example.org//some/where/place"))
(define sample-path-uri2 (string->uri "urn://example.org//some/where/place"))
(define sample-path-uri3 (string->uri "urn:/some/where/place"))
(define sample-path-uri4 (string->uri "urn:some/where/place"))
(define sample-path-uri5 (string->uri "urn:"))

(define path-absolute1 (build-path (empty-absolute-path) "some" "where" "place"))
(define path-empty (empty-path))
(define path-absolute2 (build-path (empty-absolute-path) "some" "where" "else"))
(define path-noscheme (build-path "some" "where" "place"))
(define path-abempty (build-path (empty-absolute-path) "" "some" "where" "place"))

(test-assert "Persistence of update URI path"
  (and (not (equal? (update-uri-path sample-path-uri0 path-absolute2)
                    sample-path-uri0))
       (path=? (uri-path sample-path-uri0)
               path-abempty)))

(test-assert (path=? path-absolute1 (uri-path (update-uri-path sample-path-uri1 path-absolute1))))
(test-assert (path=? path-empty (uri-path (update-uri-path sample-path-uri0 path-empty))))

(test-error (update-uri-path sample-path-uri2 path-noscheme))
(test-error (update-uri-path sample-path-uri3 path-abempty))
(test-error (update-uri-path sample-path-uri4 path-abempty))
(test-error (update-uri-path sample-path-uri5 path-abempty))

#|
   Test cases for character encoding of non-URI characters
|#
(define base-uri0 (string->uri "urn:/"))

(define test-uri-path0a (string->path "crêpes/in/Rhône"))
(define test-uri-path0b (string->path "/crêpes/in/Rhône"))
(define test-uri-path1a (string->path "The/Köln/Concert"))
(define test-uri-path1b (string->path "/The/Köln/Concert"))

(test-equal "escape relative path non-URI segment (1)"
            '("cr%C3%AApes" "in" "Rh%C3%B4ne")
            (path-segments (uri-path (update-uri-path base-uri0 test-uri-path0a))))
(test-equal "escape absolute path non-URI segment (1)"
            '("cr%C3%AApes" "in" "Rh%C3%B4ne")
            (path-segments (uri-path (update-uri-path base-uri0 test-uri-path0b))))
(test-equal "escape relative path non-URI segment (2)"
            '("The" "K%C3%B6ln" "Concert")
            (path-segments (uri-path (update-uri-path base-uri0 test-uri-path1a))))
(test-equal "escape absolute path non-URI segment (2)"
            '("The" "K%C3%B6ln" "Concert")
            (path-segments (uri-path (update-uri-path base-uri0 test-uri-path1b))))

;;;

(test-begin "set IRI path")

(define sample-path-iri0 (string->iri "urn://example.org//some/where/place"))
(define sample-path-iri1 (string->iri "urn://example.org//some/where/place"))
(define sample-path-iri2 (string->iri "urn://example.org//some/where/place"))
(define sample-path-iri3 (string->iri "urn:/some/where/place"))
(define sample-path-iri4 (string->iri "urn:some/where/place"))
(define sample-path-iri5 (string->iri "urn:"))

(define path-absolute1 (build-path (empty-absolute-path) "some" "where" "place"))
(define path-empty (empty-path))
(define path-absolute2 (build-path (empty-absolute-path) "some" "where" "else"))
(define path-noscheme (build-path "some" "where" "place"))
(define path-abempty (build-path (empty-absolute-path) "" "some" "where" "place"))

(test-assert "Persistence of update IRI path"
  (and (not (equal? (update-iri-path sample-path-iri0 path-absolute2)
                    sample-path-iri0))
       (path=? (iri-path sample-path-iri0)
               path-abempty)))

;; test case (a) again:
(test-assert (path=? path-absolute1 (iri-path (update-iri-path sample-path-iri1 path-absolute1))))
(test-assert (path=? path-empty (iri-path (update-iri-path sample-path-iri0 path-empty))))

(test-error (update-iri-path sample-path-iri2 path-noscheme))
(test-error (update-iri-path sample-path-iri3 path-abempty))
(test-error (update-iri-path sample-path-iri4 path-abempty))
(test-error (update-iri-path sample-path-iri5 path-abempty))

#|
   We start with the same test cases for URIs, but expect that they are
   not percent-encoded as they are permissible in IRIs.

   Then, we try the same trick with the U+202E (right to left override),
   which is not permitted within an IRI.
|#
(define base-iri0 (string->iri "urn:/"))

(define test-iri-path0a (string->path "crêpes/in/Rhône"))
(define test-iri-path0b (string->path "/crêpes/in/Rhône"))
(define test-iri-path1a (string->path "The/Köln/Concert"))
(define test-iri-path1b (string->path "/The/Köln/Concert"))

(test-equal "non-escape in IRI relative path (1)"
            '("crêpes" "in" "Rhône")
            (path-segments (iri-path (update-iri-path base-iri0 test-iri-path0a))))
(test-equal "non-escape in IRI absolute path (1)"
            '("crêpes" "in" "Rhône")
            (path-segments (iri-path (update-iri-path base-iri0 test-iri-path0b))))
(test-equal "non-escape in IRI relative path (2)"
            '("The" "Köln" "Concert")
            (path-segments (iri-path (update-iri-path base-iri0 test-iri-path1a))))
(test-equal "non-escape in IRI absolute path (2)"
            '("The" "Köln" "Concert")
            (path-segments (iri-path (update-iri-path base-iri0 test-iri-path1b))))

(cond-expand (full-unicode ; in an 8-bit build, this character is not recognized [cco]
(define test-iri-path2-input
  (list (string #\a (integer->char #x202E) #\b)
        (string #\c (integer->char #x202E) #\d)
        (string #\e (integer->char #x202E) #\f)))

(define test-iri-path2a (apply build-path (empty-path) test-iri-path2-input))
(define test-iri-path2b (apply build-path (empty-absolute-path) test-iri-path2-input))

(test-equal "escape relative path non-IRI segment"
            '("a%E2%80%AEb" "c%E2%80%AEd" "e%E2%80%AEf")
            (path-segments (iri-path (update-iri-path base-iri0 test-iri-path2a))))

(test-equal "escape relative path non-IRI segment"
            '("a%E2%80%AEb" "c%E2%80%AEd" "e%E2%80%AEf")
            (path-segments (iri-path (update-iri-path base-iri0 test-iri-path2b))))))

;;;

(test-begin "set URI path segment")
#|
   a) Authority is set, path is abempty. Make it absolute by setting first segment. Expect success.
   b) Authority is nil, path is absolute. Set path to abempty by unsetting first segment. Expect failure.
   c) Authority is nil, path is rootless. Make it noscheme by eliminating colon. Expect success.
   d) Authority is nil, path is noscheme. Make it rootless by adding colon. Expect failure.
|#

(define inplace-path-uri6 (string->uri "urn://example.org//some/where/place"))
(define inplace-path-uri7 (string->uri "urn:/some/where/place"))
(define inplace-path-uri8 (string->uri "urn:some:thing/where/place"))
(define inplace-path-uri9 (string->uri "some/where/place"))

(test-assert
 (let ([res6 (uri-path-segment-update inplace-path-uri6 0 "ini")])
   (equal? "ini" (uri-path-segment-ref res6 0) )))

(test-error (uri-path-segment-update inplace-path-uri7 0 ""))

(test-assert
 (let ([res8 (uri-path-segment-update inplace-path-uri8 0 "something")])
   (equal? "something" (uri-path-segment-ref res8 0))))

(test-error (uri-path-segment-update inplace-path-uri9 0 "some:thing"))

(test-begin "set IRI path segment")

(define inplace-path-iri6 (string->iri "urn://example.org//some/where/place"))
(define inplace-path-iri7 (string->iri "urn:/some/where/place"))
(define inplace-path-iri8 (string->iri "urn:some:thing/where/place"))
(define inplace-path-iri9 (string->iri "some/where/place"))

(test-assert
 (let ([res6 (iri-path-segment-update inplace-path-iri6 0 "ini")])
   (equal? "ini" (iri-path-segment-ref res6 0) )))

(test-error (iri-path-segment-update inplace-path-iri7 0 ""))

(test-assert
 (let ([res8 (iri-path-segment-update inplace-path-iri8 0 "something")])
   (equal? "something" (iri-path-segment-ref res8 0))))

(test-error (iri-path-segment-update inplace-path-iri9 0 "some:thing"))

;;;

(test-begin "set URI query")

(define inplace-query-uri0 (string->uri "urn://example.org/some/where/place"))
(define inplace-query-uri1 (string->uri "//example.org/some/where/place"))

(test-assert "Persistence of update URI query"
  (and (equal? "query" (uri-query (update-uri-query inplace-query-uri0 "query")))
       (not (uri-query inplace-query-uri0))))

(test-equal "query" (uri-query (update-uri-query inplace-query-uri0 "query")))
(test-equal "query" (uri-query (update-uri-query inplace-query-uri1 "query")))

(test-begin "set IRI query")

(define inplace-query-iri0 (string->iri "urn://example.org/some/where/place"))
(define inplace-query-iri1 (string->iri "//example.org/some/where/place"))

(test-assert "Persistence of update IRI query"
  (and (equal? "query" (iri-query (update-iri-query inplace-query-iri0 "query")))
       (not (iri-query inplace-query-iri0))))

(test-equal "query" (iri-query (update-iri-query inplace-query-iri0 "query")))
(test-equal "query" (iri-query (update-iri-query inplace-query-iri1 "query")))

;;;

(test-begin "set URI fragment")

(define inplace-fragment-uri0 (string->uri "urn://example.org/some/where/place"))
(define inplace-fragment-uri1 (string->uri "//example.org/some/where/place"))

(test-assert "Persistence of update URI fragment"
  (and (equal? "fragment" (uri-fragment (update-uri-fragment inplace-fragment-uri0 "fragment")))
       (not (uri-fragment inplace-fragment-uri0))))

(test-equal "fragment" (uri-fragment (update-uri-fragment inplace-fragment-uri0 "fragment")))
(test-equal "fragment" (uri-fragment (update-uri-fragment inplace-fragment-uri1 "fragment")))

(test-begin "set IRI fragment")

(define inplace-fragment-iri0 (string->iri "urn://example.org/some/where/place"))
(define inplace-fragment-iri1 (string->iri "//example.org/some/where/place"))

(test-assert "Persistence of update IRI fragment"
  (and (equal? "fragment" (iri-fragment (update-iri-fragment inplace-fragment-iri0 "fragment")))
       (not (iri-fragment inplace-fragment-iri0))))

(test-equal "fragment" (iri-fragment (update-iri-fragment inplace-fragment-iri0 "fragment")))
(test-equal "fragment" (iri-fragment (update-iri-fragment inplace-fragment-iri1 "fragment")))

;;; Properties: each is tried with a few random arguments

(define *length* 12)
(define *iterations* 8)

(define-syntax names->alist
  (syntax-rules () ((_ name ...) (list (cons 'name name) ...))))
(define (list-generator-of gen max-length)
  (lambda () (replicate (+ 1 (random (- max-length 1))) gen)))
(define (make-random-u32-generator) (make-random-integer-generator 0 65536))

(define (insert-somewhere str ins)
  (if (string-null? str)
      ins
      (let ([pos (fx+ 1 (random (string-length str)))])
        (string-append (string-take str pos)
                       ins
                       (string-drop str pos)))))

(define (if-exists field prefix suffix)
  (if field
      (string-append prefix field suffix)
      ""))

(define (flat-auth-string user host port)
  (if (and (not user) (not host) (not port))
      ""
      (let ([port (if (integer? port) (number->string port) port)])
        (string-append "//" (if-exists user "" "@")
                            (if-exists host "" "")
                            (if-exists port ":" "")))))

(define (flat-string scheme user host port path query fragment)
  (let ([flat-path (if (path? path) (path->string path) path)])
    (string-append (if-exists scheme   "" ":")
                   (flat-auth-string user host port)
                   flat-path
                   (if-exists query "?" "")
                   (if-exists fragment "#" ""))))

#|
   Miscellaneous generators
|#

(define char-set:alpha (char-set-intersection char-set:ascii char-set:letter))

(define letters char-set:letter)

(define (make-octets-generator gen-n)
  (let* ([gen-n (gremove fxzero? gen-n)]
         [gen-str (make-random-string-generator (gen-n) letters)])
    (gmap (lambda (str)
            (let* ([octets/bv (string->utf8 str)]
                   [octets (bytevector->u8-list octets/bv)]
                   [shifted (map percent-encoding->string octets)])
              (string-concatenate shifted)))
          gen-str)))

(define (make-flat-generator gen-char gen-n incl-escapes?)
  (if (not incl-escapes?)
      (lambda ()
        (let ([n (gen-n)])
          (do ([k 0 (fx+ k 1)]
               [acc '() (cons (string (gen-char)) acc)])
              ((fx=? k n)
               (string-concatenate-reverse acc)))))
      (let ([gen (gsampling gen-char (make-octets-generator gen-n))])
        (lambda ()
          (let ([n (gen-n)])
            (do ([k 0 (fx+ k 1)]
                 [acc '()
                      (let ([escs (gen)])
                        (cond [(char? escs)
                               (cons (string escs) acc)]
                              [(string-null? escs)
                               (cons (string (gen-char)) escs)]
                              [else
                               (cons escs acc)]))])
                ((fx=? k n)
                 (string-concatenate-reverse acc))))))))

(define (include-nil allow-nil? . generators)
  (if allow-nil?
      (apply gsampling (circular-generator #f) generators)
      (apply gsampling generators)))

#|
   Generators for correctly-formed components
|#

(define (make-scheme-generator gen-n)
  (let ([initgen (cset-generator char-set:alpha)]
        [restgen (cset-generator char-set:scheme)])
    (lambda ()
      (let* ([n (gen-n)]
             [n (if (fxzero? n) 1 n)])
        (do ([k 1 (fx+ k 1)]
             [acc `(,(initgen)) `(,(restgen) . ,acc)])
            ((fx=? k n) (reverse-list->string acc)))))))

(define (make-uri-user-generator gen-n allow-nil? incl-escapes?)
  (let ([gen-char (cset-generator char-set:uri-userinfo)])
    (include-nil allow-nil? (make-flat-generator gen-char gen-n incl-escapes?))))

(define (make-iri-user-generator gen-n allow-nil? incl-escapes?)
  (let ([gen-char (cset-generator char-set:iri-userinfo)])
    (include-nil allow-nil? (make-flat-generator gen-char gen-n incl-escapes?))))

(define (make-uri-reg-name-generator gen-n incl-escapes?)
  (let ([gen-char (cset-generator char-set:uri-reg-name)])
    (make-flat-generator gen-char gen-n incl-escapes?)))

(define (make-iri-reg-name-generator gen-n incl-escapes?)
  (let ([gen-char (cset-generator char-set:iri-reg-name)])
    (make-flat-generator gen-char gen-n incl-escapes?)))

(define (make-ipv4-generator)
  (let ([gen-octet (make-random-integer-generator 0 256)])
    (lambda ()
      (format "~a.~a.~a.~a" (gen-octet) (gen-octet) (gen-octet) (gen-octet)))))

(define (make-ipv6-segment-generator)
  (let ([gen (gmap list->string
                   (gdrop (list-generator-of (cset-generator char-set:hex-digit) 5)
                          1))])
    (lambda () (gen))))

(define (pre+post n-octets gen-segment)
  (let ([break-at (random n-octets)])
    (let-values ([(pre:: post::)
                  (partition (lambda (k) (fx<? k break-at))
                             (iota n-octets))])
      (values (map! (lambda _ (gen-segment)) pre::)
              (map! (lambda _ (gen-segment)) post::)))))

(define (make-ipv6-generator min-octets max-octets with-v4?)
  (let ([gen-segment (make-ipv6-segment-generator)]
        [gen-n (if (fx=? min-octets max-octets)
                   (lambda () max-octets)
                   (make-random-integer-generator min-octets max-octets))]
        [gen-ls32 (make-ipv4-generator)])
    (lambda ()
      (let ([n-octets (gen-n)])
        (cond [(fxzero? n-octets)
               "[::]"]
              [(fx=? n-octets 8)
               (string-append "[" (string-join (replicate 8 gen-segment) ":") "]")]
              [else
               #| Generate n octets, then split them at some point |#
               (let-values ([(pre:: post::) (pre+post n-octets gen-segment)])
                 (let ([pre:: (string-join pre:: ":")]
                       [post:: (cond [(and with-v4? (fx=? (length post::) 2))
                                      (gen-ls32)]
                                     [(and with-v4? (fx>? (length post::) 2))
                                      (string-append (string-join (list-tail post:: 2) ":")
                                                     ":"
                                                     (gen-ls32))]
                                     [else
                                      (string-join post:: ":")])])
                   (string-append "[" pre:: "::" post:: "]")))])))))

(define (make-ipvfuture-generator gen-n)
  (let* ([cs:addr-part (char-set-union char-set:uri-unreserved
                                       char-set:sub-delims
                                       (char-set #\:))]
         [gen-vsn (cset-generator char-set:hex-digit)]
         [gen-addr (make-flat-generator (cset-generator cs:addr-part) gen-n #f)])
    (lambda ()
      (format "[v~a.~a]" (gen-vsn) (gen-addr)))))

(define (make-uri-host-generator gen-len min-octets max-octets allow-nil? incl-ip-literals? incl-escapes?)
  (if (not incl-ip-literals?)
      (include-nil allow-nil? (make-uri-reg-name-generator gen-len incl-escapes?))
      (include-nil allow-nil? (make-ipv6-generator min-octets max-octets #t)
                              (make-ipvfuture-generator (gremove fxzero? gen-len)))))

(define (make-iri-host-generator gen-len min-octets max-octets allow-nil? incl-ip-literals? incl-escapes?)
  (if (not incl-ip-literals?)
      (include-nil allow-nil? (make-iri-reg-name-generator gen-len incl-escapes?))
      (include-nil allow-nil? (make-ipv6-generator min-octets max-octets #t)
                              (make-ipvfuture-generator (gremove fxzero? gen-len)))))

(define (make-port-generator allow-nil?)
  (include-nil allow-nil? (make-random-u32-generator)))

(define (make-uri-query-generator gen-n allow-nil? incl-escapes?)
  (let ([gen-char (cset-generator char-set:uri-query)])
    (include-nil allow-nil? (make-flat-generator gen-char gen-n incl-escapes?))))

(define (make-uri-fragment-generator gen-n allow-nil? incl-escapes?)
  (let ([gen-char (cset-generator char-set:uri-fragment)])
    (include-nil allow-nil? (make-flat-generator gen-char gen-n incl-escapes?))))

(define (make-iri-query-generator gen-n allow-nil? incl-escapes?)
  (let ([gen-char (cset-generator char-set:iri-query)])
    (include-nil allow-nil? (make-flat-generator gen-char gen-n incl-escapes?))))

(define (make-iri-fragment-generator gen-n allow-nil? incl-escapes?)
  (let ([gen-char (cset-generator char-set:iri-fragment)])
    (include-nil allow-nil? (make-flat-generator gen-char gen-n incl-escapes?))))

#|
   Generators for paths.

   path-abempty: leading slash or empty
   path-absolute: leading slash, non-empty initial segment
   path-rootless: non-leading slash
   path-noscheme: initial segment does not contain colon

   The generator of individual abempty segments is special cased as we aren't actually
   invoking the path conversion procedures, which never emit raw segments (#u16())
|#
(define (nonempty-segments-of base allow-nil?)
  (if allow-nil?
      base
      (gremove string-null? base)))

(define (make-segment-generator gen-char gen-seg-len allow-nil? incl-escapes? incl-dots?)
  (let ([base (make-flat-generator gen-char gen-seg-len incl-escapes?)])
    (if incl-dots?
        (nonempty-segments-of base allow-nil?)
        (nonempty-segments-of (gremove (lambda (seg) (member seg '("." ".."))) base)
                              allow-nil?))))

(define (make-abempty-segments-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)
  (let* ([gen-char (cset-generator cset)]
         [gen-segment (make-segment-generator gen-char gen-seg-len #t incl-escapes? incl-dots?)])
    (lambda ()
      (let ([res (replicate (gen-len) gen-segment)])
        (if (and (pair? res)
                 (string-null? (car res))
                 (null? (cdr res)))
            '()
            res)))))

(define (make-abempty-path-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)
  (gmap list->absolute-path
        (make-abempty-segments-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)))

(define (make-abempty-path-string-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)
  (gmap (lambda (lst) (string->absolute-path (string-append "/" (string-join lst "/"))))
        (make-abempty-segments-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)))

(define (make-absolute-segments-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)
  (let* ([gen-len (gremove fxzero? gen-len)]
         [gen-char (cset-generator cset)]
         [gen-segment0 (make-segment-generator gen-char gen-seg-len #f incl-escapes? incl-dots?)]
         [gen-segment (make-segment-generator gen-char gen-seg-len #t incl-escapes? incl-dots?)])
    (lambda ()
      (cons (gen-segment0)
            (replicate (fx- (gen-len) 1) gen-segment)))))

(define (make-absolute-path-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)
  (gmap list->absolute-path
        (make-absolute-segments-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)))

(define (make-absolute-path-string-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)
  (gmap (lambda (lst) (string->absolute-path (string-append "/" (string-join lst "/"))))
        (make-absolute-segments-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)))

(define (%make-relative-segments-generator gen-seg-len gen-len cset0 cset* incl-escapes? incl-dots?)
  (let* ([gen-len (gremove fxzero? gen-len)]
         [gen-char0 (cset-generator cset0)]
         [gen-char* (cset-generator cset*)]
         [gen-segment0 (make-segment-generator gen-char0 gen-seg-len #f incl-escapes? incl-dots?)]
         [gen-segment* (make-segment-generator gen-char* gen-seg-len #t incl-escapes? incl-dots?)])
    (lambda ()
      (cons (gen-segment0)
            (replicate (fx- (gen-len) 1) gen-segment*)))))

(define (make-rootless-segments-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)
  (%make-relative-segments-generator gen-seg-len gen-len cset cset incl-escapes? incl-dots?))

(define (make-rootless-path-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)
  (gmap list->relative-path
        (make-rootless-segments-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)))

(define (make-rootless-path-string-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)
  (gmap (lambda (lst) (string->relative-path (string-join lst "/")))
        (make-rootless-segments-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)))

(define (make-noscheme-segments-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)
  (%make-relative-segments-generator gen-seg-len gen-len (char-set-delete cset #\:) cset incl-escapes? incl-dots?))

(define (make-noscheme-path-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)
  (gmap list->relative-path
        (make-noscheme-segments-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)))

(define (make-noscheme-path-string-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)
  (gmap (lambda (lst) (string->relative-path (string-join lst "/")))
        (make-noscheme-segments-generator gen-seg-len gen-len cset incl-escapes? incl-dots?)))

(define (ensure-dotted-init/sg segments)
  (call-with-values (lambda () (list-init+last segments))
    (lambda (init last)
      `(,@(map (lambda (segment)
                 (if (fxzero? (random 2)) "." segment))
               init)
        ,last))))

(define (ensure-dotted-init segments)
  (call-with-values (lambda () (list-init+last segments))
    (lambda (init last)
      `(,@(map (lambda (segment)
                     (let ([throw (random 3)])
                       (cond [(fxzero? throw) "."]
                             [(fx=? throw 1) ".."]
                             [else        segment])))
                   init)
        ,last))))

(define (dotted? segment)
  (or (string=? segment ".") (string=? segment "..")))

(define (segment-maybe-to-nil segment)
  (cond [(dotted? segment)    segment]
        [(fxzero? (random 2)) ""]
        [else segment]))

(define (expected-with-nil? undotted some-nil)
  (every (lambda (seg1 seg2)
             (and (not (dotted? seg1))
                  (not (dotted? seg2))
                  (or (string=? seg1 seg2) (string-null? seg2))))
           (path-segments undotted)
           (path-segments some-nil)))
(define names
  (names->alist char-set:iri-fragment
    char-set:iri-query
    char-set:iri-reg-name
    char-set:iri-segment
    char-set:iri-userinfo
    char-set:uri-fragment
    char-set:uri-query
    char-set:uri-reg-name
    char-set:uri-segment
    char-set:uri-userinfo
    iri-authority
    iri-fragment
    iri-host
    iri-path
    iri-port
    iri-query
    iri-scheme
    iri-user
    iri=?
    make-iri-fragment-generator
    make-iri-host-generator
    make-iri-query-generator
    make-iri-user-generator
    make-uri-fragment-generator
    make-uri-host-generator
    make-uri-query-generator
    make-uri-user-generator
    non-relative-iri?
    non-relative-uri?
    normalize-iri-case
    normalize-iri-escape
    normalize-iri-path
    normalize-uri-case
    normalize-uri-escape
    normalize-uri-path
    relative-iri?
    relative-uri?
    relativize-iri
    relativize-uri
    resolve-iri
    resolve-uri
    string->iri
    string->uri
    update-iri-authority
    update-iri-fragment
    update-iri-host
    update-iri-path
    update-iri-port
    update-iri-query
    update-iri-scheme
    update-iri-user
    update-uri-authority
    update-uri-fragment
    update-uri-host
    update-uri-path
    update-uri-port
    update-uri-query
    update-uri-scheme
    update-uri-user
    uri-authority
    uri-fragment
    uri-host
    uri-path
    uri-port
    uri-query
    uri-scheme
    uri-user
    uri=?))
(define (named fmt typ)
  (cdr (assq (string->symbol (format #f fmt typ)) names)))

;;; test-parse-properties

(define (run-parse-tests typ n iter)
  (define from-string (named "string->~a" typ))
  (define =? (named "~a=?" typ))
  (define get-scheme (named "~a-scheme" typ))
  (define get-user (named "~a-user" typ))
  (define get-host (named "~a-host" typ))
  (define get-port (named "~a-port" typ))
  (define get-path (named "~a-path" typ))
  (define get-query (named "~a-query" typ))
  (define get-fragment (named "~a-fragment" typ))
  (define cs:userinfo (named "char-set:~a-userinfo" typ))
  (define cs:reg-name (named "char-set:~a-reg-name" typ))
  (define cs:segment (named "char-set:~a-segment" typ))
  (define cs:query (named "char-set:~a-query" typ))
  (define cs:fragment (named "char-set:~a-fragment" typ))
  (define user-generator (named "make-~a-user-generator" typ))
  (define host-generator (named "make-~a-host-generator" typ))
  (define query-generator (named "make-~a-query-generator" typ))
  (define fragment-generator (named "make-~a-fragment-generator" typ))

            (define label (string-upcase (symbol->string typ)))

            (define gen-range make-random-integer-generator)

            (define (expected-parse? scheme user host port path query fragment)
              (guard (ex [#t
                          #f])
                (let* ([str (flat-string scheme user host port path query fragment)]
                       [ident (from-string str)])
                  (and (or (not scheme) (equal? scheme (get-scheme ident)))
                       (equal? user (get-user ident))
                       (equal? host (get-host ident))
                       (equal? port (get-port ident))
                       (path=? path (get-path ident))
                       (equal? query (get-query ident))
                       (equal? fragment (get-fragment ident))))))

            (define (test-ipv6-components desc min-octets max-octets)
              (let ([gen-len (gen-range 0 n)])
                (test-begin (format desc label))
                (test-property expected-parse?
                               (list (make-scheme-generator gen-len)
                                     (user-generator gen-len #t #t)
                                     (make-ipv6-generator min-octets max-octets #t)
                                     (make-port-generator #t)
                                     (make-abempty-path-generator gen-len gen-len cs:segment #t #t)
                                     (query-generator gen-len #t #t)
                                     (fragment-generator gen-len #t #t))
                               iter)))

            (test-ipv6-components "~a IPv6 address (seven segments)" 7 7)
            (test-ipv6-components "~a IPv6 address (six segments)"   6 6)
            (test-ipv6-components "~a IPv6 address (five segments)"  5 5)
            (test-ipv6-components "~a IPv6 address (four segments)"  4 4)
            (test-ipv6-components "~a IPv6 address (three segments)" 3 3)
            (test-ipv6-components "~a IPv6 address (two segments)"   2 2)
            (test-ipv6-components "~a IPv6 address (one segment)"    1 1)
            (test-ipv6-components "~a IPv6 address (:: alone)"       0 0)
            (test-ipv6-components "~a IPv6 address (1-8 segments)"   1 8)
            (test-ipv6-components "~a IPv6 address (IPv4 address)"   0 0)

            (define (test-ipv6-components/fail desc min-octets max-octets)
              (let ([gen-len (gen-range 0 n)])
                (test-begin (format desc label))
                (test-property-expect-fail expected-parse?
                                           (list (make-scheme-generator gen-len)
                                                 (user-generator gen-len #t #t)
                                                 (make-ipv6-generator min-octets max-octets #t)
                                                 (make-port-generator #t)
                                                 (make-abempty-path-generator gen-len gen-len cs:segment #t #t)
                                                 (query-generator gen-len #t #t)
                                                 (fragment-generator gen-len #t #t))
                                           iter)))

            (test-ipv6-components/fail "~a reject more than nine IPv6 segments" 9 15)

            (test-begin (format "~a IPv4 address" label))
            (test-property expected-parse?
                           (list (make-scheme-generator (gen-range 0 n))
                                 (user-generator (gen-range 0 n) #t #f)
                                 (make-ipv4-generator)
                                 (make-port-generator #t)
                                 (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t)
                                 (query-generator (gen-range 0 n) #t #f)
                                 (fragment-generator (gen-range 0 n) #t #f))
                           iter)

            (test-begin (format "~a IPvFuture address" label))
            (test-property expected-parse?
                           (list (make-scheme-generator (gen-range 0 n))
                                 (user-generator (gen-range 0 n) #t #f)
                                 (make-ipvfuture-generator (gen-range 1 n))
                                 (make-port-generator #t)
                                 (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t)
                                 (query-generator (gen-range 0 n) #t #f)
                                 (fragment-generator (gen-range 0 n) #t #f))
                           iter)

            (define (test-with-non-component desc zero-this incl-escapes?)
              (let* ([gen-len (gen-range 0 12)]
                     [generators (list (make-scheme-generator gen-len)
                                       (user-generator gen-len #f incl-escapes?)
                                       (host-generator gen-len 0 8 #f #t incl-escapes?)
                                       (make-port-generator #f)
                                       (make-abempty-path-generator gen-len gen-len cs:segment incl-escapes? #t)
                                       (query-generator gen-len #t incl-escapes?)
                                       (fragment-generator gen-len #t incl-escapes?))])
                (case zero-this
                  [(user) (list-set! generators 1 (circular-generator #f))]
                  [(host) (list-set! generators 2 (circular-generator #f))]
                  [(port) (list-set! generators 3 (circular-generator #f))]
                  [(path) (list-set! generators 4 empty-path)]
                  [(query) (list-set! generators 5 (circular-generator #f))]
                  [(fragment) (list-set! generators 6 (circular-generator #f))]
                  [(#f) (void)]
                  [else (error #f "no component supplied")])
                (test-begin (format desc label))
                (test-property expected-parse? generators iter)))

            (test-with-non-component "all ~a components filled out" #f #f)
            (test-with-non-component "all ~a components except user filled out" 'user #f)
            (test-with-non-component "all ~a components except host filled out" 'host #f)
            (test-with-non-component "all ~a components except port filled out" 'port #f)
            (test-with-non-component "all ~a components except path filled out" 'path #f)
            (test-with-non-component "all ~a components except query filled out" 'query #f)
            (test-with-non-component "all ~a components except fragment filled out" 'fragment #f)

            (test-with-non-component "all ~a components filled out (escapes)" #f #t)
            (test-with-non-component "all ~a components except user filled out (escapes)" 'user #t)
            (test-with-non-component "all ~a components except host filled out (escapes)" 'host #t)
            (test-with-non-component "all ~a components except port filled out (escapes)" 'port #t)
            (test-with-non-component "all ~a components except path filled out (escapes)" 'path #t)
            (test-with-non-component "all ~a components except query filled out (escapes)" 'query #t)
            (test-with-non-component "all ~a components except fragment filled out (escapes)" 'fragment #t)

            (test-begin (format "~a empty host, nil user/port" label))
            (test-property expected-parse?
                           (list (make-scheme-generator (gen-range 0 n))
                                 (circular-generator #f)
                                 (circular-generator "")
                                 (circular-generator #f)
                                 (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t)
                                 (query-generator (gen-range 0 n) #t #f)
                                 (fragment-generator (gen-range 0 n) #t #f)))

            (test-begin (format "~a empty user, nil host/port" label))
            (test-property expected-parse?
                           (list (make-scheme-generator (gen-range 0 n))
                                 (circular-generator "")
                                 (circular-generator #f)
                                 (circular-generator #f)
                                 (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t)
                                 (query-generator (gen-range 0 n) #t #f)
                                 (fragment-generator (gen-range 0 n) #t #f)))

            (test-begin (format "~a empty port treated as #f and implies empty host" label))

            (define (expected-parse/nil-port? scheme path query fragment)
              (guard (ex [#t
                          #f])
                (let* ([str (flat-string scheme #f #f "" path query fragment)]
                       [ident (from-string str)])
                  (and
                   (or (not scheme) (equal? scheme (get-scheme ident)))
                   (not (get-user ident))
                   (equal? "" (get-host ident))
                   (not (get-port ident))
                   (path=? path (get-path ident))
                   (equal? query (get-query ident))
                   (equal? fragment (get-fragment ident))))))

            (test-property expected-parse/nil-port?
                           (list (make-scheme-generator (gen-range 0 n))
                                 (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t)
                                 (query-generator (gen-range 0 n) #t #f)
                                 (fragment-generator (gen-range 0 n) #t #f))
                           iter))

(run-parse-tests 'uri *length* *iterations*)
(run-parse-tests 'iri *length* *iterations*)

;;; test-escaped-properties

#|
   Generators for overlong encodings of arbitrary characters
|#
(define (overlong-2byte-generator _) (circular-generator "%C0%A0"))
(define (overlong-3byte-generator _) (circular-generator "%E0%80%A0" "%E0%80%A9"))
(define (overlong-4byte-generator _) (circular-generator "%E0%80%80%A0"))
(define (incomplete-2byte-generator _) (circular-generator "%C0"))
(define (incomplete-3byte-generator _) (circular-generator "%E2%99"))
(define (incomplete-4byte-generator _) (circular-generator "%F0%9F%98"))
(define (non-continuation-byte-generator _) (circular-generator "%F0%9F%98"))
(define (non-continuation-byte-generator* _) (circular-generator "%A9"))
(define (run-escaped-tests typ n iter)
  (define from-string (named "string->~a" typ))
  (define =? (named "~a=?" typ))
  (define get-scheme (named "~a-scheme" typ))
  (define get-user (named "~a-user" typ))
  (define get-host (named "~a-host" typ))
  (define get-port (named "~a-port" typ))
  (define get-path (named "~a-path" typ))
  (define get-query (named "~a-query" typ))
  (define get-fragment (named "~a-fragment" typ))
  (define update-scheme (named "update-~a-scheme" typ))
  (define update-user (named "update-~a-user" typ))
  (define update-host (named "update-~a-host" typ))
  (define update-port (named "update-~a-port" typ))
  (define update-path (named "update-~a-path" typ))
  (define update-query (named "update-~a-query" typ))
  (define update-fragment (named "update-~a-fragment" typ))
  (define cs:userinfo (named "char-set:~a-userinfo" typ))
  (define cs:reg-name (named "char-set:~a-reg-name" typ))
  (define cs:segment (named "char-set:~a-segment" typ))
  (define cs:query (named "char-set:~a-query" typ))
  (define cs:fragment (named "char-set:~a-fragment" typ))
  (define user-generator (named "make-~a-user-generator" typ))
  (define host-generator (named "make-~a-host-generator" typ))
  (define query-generator (named "make-~a-query-generator" typ))
  (define fragment-generator (named "make-~a-fragment-generator" typ))

            (define label (string-upcase (symbol->string typ)))

            (define gen-range make-random-integer-generator)

            (define (raises-on-sequence? insert-here path-shape)
              (lambda (seq . args)
                (define (ins str)
                  (insert-somewhere str seq))
                (case insert-here
                  [(user) (list-set-with! args 1 ins)]
                  [(host) (list-set-with! args 2 ins)]
                  [(path)
                   (let* ([segments (path-segments (list-ref args 4))]
                          [len (length segments)])
                     (if (fxzero? len)
                         (list-set! args 4 seq)
                         (let ([k (random len)])
                           (list-set-with! segments k ins)
                           (case path-shape
                             [(rfc3987-path-abempty)
                              (list-set! args 4 (string-append "/" (string-join segments "/")))]
                             [(rfc3987-path-absolute)
                              (list-set! args 4 (string-append "/" (string-join segments "/")))]
                             [(rfc3987-path-rootless)
                              (list-set! args 4 (string-join segments "/"))]
                             [(rfc3987-path-noscheme)
                              (list-set! args 4 (string-join segments "/"))]
                             [else
                              (error #f "invalid path type referenced in test invocation"
                                     path-shape)]))))]
                  [(query) (list-set-with! args 5 ins)]
                  [(fragment) (list-set-with! args 6 ins)]
                  [(#f) (void)]
                  [else
                   (error #f "invalid component referenced in test invocation"
                          insert-here )])
                (let ([string-repr (apply flat-string args)])
                  (guard (ex [#t
                              #t]
                             )
                    (not ; fail if this succeeds
                     (from-string string-repr))))))

            (define test-with-bad-escapes
              (case-lambda
                [(desc insert-here)
                 (test-with-bad-escapes desc insert-here 'rfc3987-path-abempty)]
                [(desc insert-here path-shape)
                 (let* ([gen-len (gen-range 0 n)]
                        [gen-path (case path-shape
                                    [(rfc3987-path-abempty)
                                     (make-abempty-path-generator gen-len gen-len cs:segment #f #t)]
                                    [(rfc3987-path-absolute)
                                     (make-absolute-path-generator gen-len gen-len cs:segment #f #t)]
                                    [(rfc3987-path-rootless)
                                     (make-rootless-path-generator gen-len gen-len cs:segment #f #t)]
                                    [(rfc3987-path-noscheme)
                                     (make-noscheme-path-generator gen-len gen-len cs:segment #f #t)]
                                    [else
                                     (error #f "invalid path type referenced in test invocation"
                                            path-shape)])]
                        [gen-comp* (list (make-scheme-generator gen-len)
                                         (user-generator gen-len #f #f)
                                         (host-generator gen-len 0 8 #f #f #f)
                                         (make-port-generator #f)
                                         gen-path
                                         (query-generator gen-len #f #f)
                                         (fragment-generator gen-len #f #f))])
                   (test-begin (format desc label))
                   (for-each (lambda (gen-olb)
                               (let ([generators (cons gen-olb gen-comp*)])
                                 (test-property (raises-on-sequence? insert-here path-shape)
                                                generators
                                                iter)))
                             (list (overlong-2byte-generator #f)
                                   (overlong-3byte-generator #f)
                                   (overlong-4byte-generator #f)
                                   (incomplete-2byte-generator #f)
                                   (incomplete-3byte-generator #f)
                                   (incomplete-4byte-generator #f)
                                   (non-continuation-byte-generator #f)
                                   (non-continuation-byte-generator* #f))))]))

            (test-with-bad-escapes "invalid percent sequences in ~a user" 'user)
            (test-with-bad-escapes "invalid percent sequences in ~a host" 'host)
            (test-with-bad-escapes "invalid percent sequences in ~a path" 'path 'rfc3987-path-abempty)
            (test-with-bad-escapes "invalid percent sequences in ~a path" 'path 'rfc3987-path-absolute)
            (test-with-bad-escapes "invalid percent sequences in ~a path" 'path 'rfc3987-path-rootless)
            (test-with-bad-escapes "invalid percent sequences in ~a path" 'path 'rfc3987-path-noscheme)
            (test-with-bad-escapes "invalid percent sequences in ~a query" 'query)
            (test-with-bad-escapes "invalid percent sequences in ~a fragment" 'fragment)

            (define-syntax raises-on-sequence?/setters
              (syntax-rules ()
                [(_ insert-here sub upd)
                 (lambda (seq . args)
                   (define (ins str)
                     (insert-somewhere str seq))
                   (let* ([string-repr (apply flat-string args)]
                          [ident (from-string string-repr)])
                     (guard (ex [#t
                                 #t]
                                )
                            (case 'insert-here
                              [(user host query fragment)
                               (let ([xs (sub ident)])
                                 (not (upd ident (insert-somewhere xs seq))))]
                              [(path #f)
                               #| Don't do anything for path because there's no way to construct a path
                                  to be inserted, which has an invalid sequence of percent encodings,
                                  in the first place: |#
                               #t]
                              [else
                               (error #f "invalid component referenced in test invocation"
                                      'insert-here)]))))]))

            (define-syntax test-with-bad-escapes/setters
              (syntax-rules ()
                [(_ desc insert-here sub upd)
                 (let* ([gen-len (gen-range 0 n)]
                        [gen-comp* (list (make-scheme-generator gen-len)
                                         (user-generator gen-len #f #f)
                                         (host-generator (gremove fxzero? gen-len) 0 8 #f #f #f);; special-cased
                                         (make-port-generator #f)
                                         (make-abempty-path-generator gen-len gen-len cs:segment #f #t)
                                         (query-generator gen-len #f #f)
                                         (fragment-generator gen-len #f #f))])
                   (test-begin (format desc label))
                   (for-each
                    (lambda (gen-olb)
                      (let ([generators (cons gen-olb gen-comp*)])
                        (test-property (raises-on-sequence?/setters insert-here sub upd)
                                       generators
                                       iter)))
                    (list (overlong-2byte-generator #f)
                          (overlong-3byte-generator #f)
                          (overlong-4byte-generator #f)
                          (incomplete-2byte-generator #f)
                          (incomplete-3byte-generator #f)
                          (incomplete-4byte-generator #f)
                          (non-continuation-byte-generator #f)
                          (non-continuation-byte-generator* #f))))]))

            (test-with-bad-escapes/setters "invalid percent sequences updating ~a user" user get-user update-user)
            (test-with-bad-escapes/setters "invalid percent sequences updating ~a host" host get-host update-host)
            (test-with-bad-escapes/setters "invalid percent sequences updating ~a query" query get-query update-query)
            (test-with-bad-escapes/setters "invalid percent sequences updating ~a fragment" fragment get-fragment update-fragment)

            (define (reserved-clear-property sub upd)
              (lambda (ins . args)
                (let* ([string-repr (apply flat-string args)]
                       [ident (from-string string-repr)]
                       [component (insert-somewhere (sub ident) (string ins))]
                       [ident/updated (upd ident component)])
                  (string=? (sub ident/updated)
                            component))))

            (define (other-escaped-property sub upd)
              (lambda (ins . args)
                (let* ([string-repr (apply flat-string args)]
                       [ident (from-string string-repr)]
                       [component0 (sub ident)])
                  (if (string-null? component0)
                      (let ([ident/updated (upd ident (string ins))]
                            [component/expected (char->percent-encoded-string ins)])
                        (string=? (sub ident/updated)
                                  component/expected))
                      (let* ([pos (fx+ 1 (random (string-length component0)))]
                             [lhs (string-take component0 pos)]
                             [rhs (string-drop component0 pos)]
                             [component1
                              (string-append lhs (string ins) rhs)]
                             [component/expected
                              (string-append lhs (char->percent-encoded-string ins) rhs)]
                             [ident/updated (upd ident component1)])
                        (string=? (sub ident/updated)
                                  component/expected))))))

            (test-begin (format "~a scheme character set not encoded" label))

            (test-property (reserved-clear-property get-scheme update-scheme)
                           (list (cset-generator char-set:scheme)
                                 (make-scheme-generator (gen-range 0 n))
                                 (user-generator (gen-range 0 n) #f #f)
                                 (host-generator (gen-range 0 n) 0 8 #f #f #f)
                                 (make-port-generator #f)
                                 (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t)
                                 (query-generator (gen-range 0 n) #f #f)
                                 (fragment-generator (gen-range 0 n) #f #f))
                           iter)

            (define (test-escaped desc sub upd cset)
              (let* ([gen-relevant-reserved
                      (cset-generator (char-set-difference cset char-set:reserved))]
                     [gen-component-all (cset-generator cset)]
                     [gen-non-component (cset-generator (char-set-delete (char-set-complement cset) #\%))]
                     [gen-len (make-random-integer-generator 0 n)]
                     [generators0
                      (list (make-scheme-generator gen-len)
                            (user-generator gen-len #f #f)
                            (host-generator (gremove fxzero? gen-len) 0 8 #f #f #f)
                            (make-port-generator #f)
                            (make-abempty-path-generator gen-len gen-len cs:segment #f #t)
                            (query-generator gen-len #f #f)
                            (fragment-generator gen-len #f #f))])
                (test-begin (format desc label))
                (test-property (reserved-clear-property sub upd) (cons gen-relevant-reserved generators0) iter)
                (test-property (reserved-clear-property sub upd) (cons gen-component-all generators0) iter)
                (test-property (other-escaped-property sub upd) (cons gen-non-component generators0) iter)))

            (test-escaped "~a user update encoding/decoding" get-user update-user cs:userinfo)
            (test-escaped "~a host update encoding/decoding" get-host update-host cs:reg-name)
            (test-escaped "~a query update encoding/decoding" get-query update-query cs:query)
            (test-escaped "~a fragment update encoding/decoding" get-fragment update-fragment cs:fragment))

(run-escaped-tests 'uri *length* *iterations*)
(run-escaped-tests 'iri *length* *iterations*)

#| Basic test cases for escaped (percent-encoded data)

   The first two sets of non-property test cases are via Ivan Raikov. |#

(test-begin "direct encoding and decoding")

(test-equal "Encode all four byte lengths in a single call"
            "a%20b%C3%A9c%E2%99%82d%F0%9F%98%8Ee"
            (encode-string "a béc♂d😎e" (char-set-difference char-set:full char-set:uri)))

(test-equal "Decode everything except ♂ (U+2642, encoded as %E2%99%82)"
            "a béc%E2%99%82d😎e"
            (decode-string "a%20b%C3%A9c%E2%99%82d%F0%9F%98%8Ee"
                           (char-set-complement (string->char-set "♂"))))

(test-equal "Direct encoding treats percent as character"
            "foo%2520bar"
            (encode-string "foo%20bar" (char-set-difference char-set:full char-set:uri)))

(test-equal "Escaped percent round trip during direct decoding"
            "foo%20bar"
            (decode-string "foo%2520bar" char-set:full))

#| For direct encoding, the test properties are a bit different, because the character set is a parameter:

   a) encode-string will not encode any character outside of the character set
   b) encode-string will encode any character in the character set, including reserved
   c) encode-string will potentially encode the percent sign, interpreting it as a character

   d) decode-string will not decode any character outside of the character set
   e) decode-string will decode any character in the character set
   f) decode-string will decode an escaped percent sign to a character |#

(define (encode-clear-property encode-this)
  (lambda (str)
    (string=? str (encode-string str encode-this))))

(define (encode-escaped-property encode-this)
  (lambda (ins str)
    (if (string-null? str)
        (let ([updated (encode-string (string ins) encode-this)]
              [expected (char->percent-encoded-string ins)])
          (string=? updated expected))
        (let* ([pos (fx+ 1 (random (string-length str)))]
               [lhs (string-take str pos)]
               [rhs (string-drop str pos)]
               [updated  (string-append lhs (string ins) rhs)]
               [expected (string-append lhs (char->percent-encoded-string ins) rhs)])
          (string=? (encode-string updated encode-this)
                    expected)))))

(define (test-encode-string desc cset iter)
  (let* ([excluding (char-set-complement (char-set-union cset (char-set #\%)))]
         [generator (make-random-string-generator 12 excluding)])
    (test-begin desc)
    ;; a) Just generate a string we expect to be completely in the clear.
    (test-property (encode-clear-property cset) (list generator) iter)

    ;; b) Insert a single character in the reserved set we expect to be encoded, rest unencoded
    (test-property (encode-escaped-property cset) (list (cset-generator char-set:reserved) generator) iter)

    ;; c) Like (b), but test inserting a percent-sign explicitly
    (test-property (encode-escaped-property cset) (list (circular-generator #\%) generator) iter)))

(define (decode-property decode-this)
  (lambda (str)
    (let* ([expected/chars
            ;; Start by going through the input string to generated data to be decoded:
            (string-fold-right (lambda (char acc)
                                 (if (char-set-contains? decode-this char)
                                     (cons char acc)
                                     (let ([str (char->percent-encoded-string char)])
                                       (append (string->list str) acc))))
                               '() str)]
           [expected
            (list->string expected/chars)]
           [all-encoded
            (string-concatenate
             (map char->percent-encoded-string
                  (string->list str)))]
           [some-decoded
            (decode-string all-encoded decode-this)])
      (string=? expected
                some-decoded))))

(define (test-decode-string desc cset iter)
  (let ([^cset (char-set-complement cset)])
    (test-begin desc)
    ;; (d)
    (test-property (decode-property cset)
                   (list (make-random-string-generator 12 ^cset))
                   iter)
    ;; (e)
    (test-property (decode-property ^cset)
                   (list (make-random-string-generator 12 cset))
                   iter)
    ;; Like (e), but test decoding a percent-sign explicitly
    (test-property (decode-property (char-set #\%))
                   (list (make-random-string-generator 12 (char-set-union cset (char-set #\%))))
                   iter)))

;;;
(test-encode-string "encode-string" char-set:uri *iterations*)
(test-encode-string "encode-string" char-set:iri *iterations*)
(test-decode-string "decode-string" char-set:uri *iterations*)
(test-decode-string "decode-string" char-set:iri *iterations*)

;;; test-path-properties

(define (run-path-tests cs:segment n iter)
         (define (insert-colon segment)
           (insert-somewhere segment ":"))

         (define gen-range make-random-integer-generator)

         (test-begin (format "rfc3987-path-abempty? predicate (~a)" "segment"))

         (test-property rfc3987-path-abempty?
                        (list (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)
         (test-property rfc3987-path-abempty?
                        (list (make-absolute-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         (test-property rfc3987-path-abempty?
                        (list (make-abempty-path-string-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)
         (test-property rfc3987-path-abempty?
                        (list (make-absolute-path-string-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         (test-begin (format "rfc3987-path-absolute? predicate (~a)" "segment"))

         (test-property rfc3987-path-absolute?
                        (list (make-absolute-path-generator (gen-range 0 n) (gen-range 0 n)cs:segment #t #t))
                        iter)
         (test-property-expect-fail rfc3987-path-absolute?
                                    (list (gmap (lambda (segs) (list->absolute-path (cons "" (cdr segs))))
                                                (make-absolute-segments-generator (gen-range 0 n) (gen-range 0 n)cs:segment #t #t)))
                                    iter)

         (test-property rfc3987-path-absolute?
                        (list (make-absolute-path-string-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)
         (test-property-expect-fail rfc3987-path-absolute?
                                    (list (gmap (lambda (segs) (list->absolute-path (cons "" (cdr segs))))
                                                (make-absolute-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t)))
                                    iter)

         (test-begin (format "rfc3987-path-rootless? predicate (~a)" "segment"))

         (test-property rfc3987-path-rootless?
                        (list (make-rootless-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)
         (test-property rfc3987-path-rootless?
                        (list (make-noscheme-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         (test-property rfc3987-path-rootless?
                        (list (make-rootless-path-string-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)
         (test-property rfc3987-path-rootless?
                        (list (make-noscheme-path-string-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         (test-begin (format "rfc3987-path-noscheme? predicate (~a)" "segment"))

         (test-property rfc3987-path-noscheme?
                        (list (make-noscheme-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)
         (test-property rfc3987-path-noscheme?
                        (list (make-noscheme-path-string-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)
         (test-property-expect-fail rfc3987-path-noscheme?
                                    (list (gmap (lambda (segs) (list->relative-path (cons (insert-colon (car segs)) (cdr segs))))
                                                (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n)
                                                                                  (char-set-delete cs:segment #\:) #f #t)))
                                    iter)
         (test-property rfc3987-path-noscheme?
                        (list (gmap (lambda (segs) (list->relative-path (cons (car segs) (map insert-colon (cdr segs)))))
                                    (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n)
                                                                      (char-set-delete cs:segment #\:) #f #t)))
                        iter)
         (test-property-expect-fail rfc3987-path-noscheme?
                                    (list (gmap (lambda (segs) (string->relative-path (string-join (cons (insert-colon (car segs)) (cdr segs)) "/")))
                                                (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n)
                                                                                  (char-set-delete cs:segment #\:) #f #t)))
                                    iter)
         (test-property rfc3987-path-noscheme?
                        (list (gmap (lambda (segs) (string->relative-path (string-join (cons (car segs) (map insert-colon (cdr segs))) "/")))
                                    (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n)
                                                                      (char-set-delete cs:segment #\:) #f #t)))
                        iter)

       ;;;

         (test-begin (format "build-path (~a)" "segment"))

         ;; call build-path on an arbitrary set of segments
         (test-property (lambda (lst) (equal? lst (path-segments (apply build-path lst))))
                        (list (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)
         ;; reject path with empty initial segment
         (test-property-expect-fail (lambda (lst) (apply build-path "" (cdr lst)))
                                    (list (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                                    iter)
         (test-property-expect-fail (lambda (lst) (apply build-path (empty-path) "" (cdr lst)))
                                    (list (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                                    iter)

         (test-begin (format "list->relative-path (~a)" "segment"))

         (test-property (lambda (lst) (equal? lst (path-segments (list->relative-path lst))))
                        (list (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         ;; reject empty initial segment (implies leading slash)
         (test-property-expect-fail (lambda (lst) (list->relative-path (cons "" lst)))
                                    (list (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                                    iter)

         (define (prefixed-dot-property lst)
           (let ([segs0 (cons (insert-colon (car lst)) (cdr lst))])
             (equal? (cons "." segs0)
                     (path-segments (list->relative-path segs0 #t)))))

         (define (nonini-dot-property lst)
           (let* ([segs0 (cons (car lst) (map insert-colon (cdr lst)))]
                  [repr (list->relative-path segs0 #t)])
             (equal? segs0 (path-segments repr))))

         (test-property prefixed-dot-property
                        (list (make-noscheme-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t))
                        iter)

         ;; accept any non-initial segments with colons in them
         (test-property nonini-dot-property
                        (list (make-noscheme-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t))
                        iter)

         (test-begin (format "list->absolute-path (~a)" "segment"))

         (test-property (lambda (lst) (equal? lst (path-segments (list->absolute-path lst))))
                        (list (make-abempty-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         ;; list->absolute-path when second argument is (default) #f permits empty initial segment
         (test-property (lambda (lst) (equal? (cons "" lst) (path-segments (list->absolute-path (cons "" lst)))))
                        (list (make-abempty-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         ;; whereas errors if second argument is #t
         (test-property-expect-fail (lambda (lst) (equal? (cons "" lst) (path-segments (list->absolute-path (cons "" lst) #t))))
                                    (list (make-abempty-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                                    iter)

         (test-begin (format "escape of slashes within segment (~a)" "segment"))

         (define (insert-slash segment)
           (if (fxzero? (random 2)) segment (insert-somewhere segment "/")))

         (define (segment-slash segment)
           (let ([a (string-fold-right (lambda (char prev)
                                         (if (char=? char #\/)
                                             (cons* #\% #\2 #\F prev)
                                             (cons char prev)))
                                       '() segment)])
             (list->string a)))

         (define (escaped-slash-property proc . args)
           (lambda (lst)
             (let* ([with-bare (map insert-slash lst)]
                    [with-nonbare (map segment-slash with-bare)]
                    [res (apply proc with-bare args)])
               (equal? (path-segments res)
                       with-nonbare))))

         (test-property (escaped-slash-property (lambda (lst) (apply build-path lst)))
                        (list (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t))
                        iter)

         (test-property (escaped-slash-property list->relative-path)
                        (list (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t))
                        iter)

         (test-property (escaped-slash-property list->relative-path #t)
                        (list (make-noscheme-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t))
                        iter)

         (test-property (escaped-slash-property list->absolute-path)
                        (list (make-abempty-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t))
                        iter)

         (test-property (escaped-slash-property list->absolute-path #t)
                        (list (make-absolute-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t))
                        iter)

         (test-begin (format "string->relative-path (~a)" "segment"))

         (define (string->relative-path-property lst . args)
           (let ([repr (apply string->relative-path (string-join lst "/") args)])
             (equal? lst (path-segments repr))))

         (test-property string->relative-path-property
                        (list (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         ;; reject empty initial segment (implies leading slash)
         (test-property-expect-fail (lambda (lst) (string->relative-path-property  (cons "" lst)))
                                    (list (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                                    iter)

         (define (noscheme-prefixed-property lst)
           (let* ([segs0 (cons (insert-colon (car lst)) (cdr lst))]
                  [repr (string->relative-path (string-join segs0 "/") #t)])
             (equal? (cons "." segs0) (path-segments repr))))

         (define (noscheme-nonini-property lst)
           (let* ([segs0 (cons (car lst) (map insert-colon (cdr lst)))]
                  [repr (string->relative-path (string-join segs0 "/") #t)])
             (equal? segs0 (path-segments repr))))

         (test-property noscheme-prefixed-property
                        (list (make-noscheme-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t))
                        iter)

         ;; accept any non-initial segments with colons in them
         (test-property noscheme-nonini-property
                        (list (make-noscheme-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t))
                        iter)

         (test-begin (format "string->absolute-path (~a)" "segment"))

         (define (string->absolute-path-property lst . args)
           (let* ([str (string-append "/" (string-join lst "/"))]
                  [repr (apply string->absolute-path str args)])
             (equal? lst (path-segments repr))))

         (define (rfc3987-absolute-path-property lst . args)
           (let* ([str (string-append "//" (string-join lst "/"))]
                  [repr (apply string->absolute-path str args)])
             #| This is special-cased for a null list of generated segments, as if the
                generated segments are non-null, the first segment is of that generated,
                not "". |#
             (if (null? lst)
                 (equal? (path-segments repr) '("" ""))
                 (equal? (path-segments repr) (cons "" lst)))))

         (test-property string->absolute-path-property
                        (list (make-abempty-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         ;; list->absolute-path when second argument is (default) #f permits empty initial segment
         (test-property rfc3987-absolute-path-property
                        (list (make-abempty-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         ;; whereas errors if second argument is #t
         (test-property-expect-fail (lambda (lst) (rfc3987-absolute-path-property lst #t))
                                    (list (make-abempty-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                                    iter)

         (test-begin (format "path serialisation (~a)" "segment"))

         (define (path-serialise-property lst . args)
           (let ([repr (apply list->relative-path lst args)]
                 [tgt (string-join lst "/")])
             (string=? tgt (path->string repr))))

         (define (path-serialise-property/abs lst . args)
           (let ([repr (apply list->absolute-path lst args)]
                 [tgt (string-append "/" (string-join lst "/"))])
             (string=? tgt (path->string repr))))

         (test-property path-serialise-property
                        (list (make-rootless-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         (test-property (lambda (lst) (path-serialise-property lst #t))
                        (list (make-noscheme-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         (test-property path-serialise-property/abs
                        (list (make-abempty-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         (test-property (lambda (lst) (path-serialise-property/abs lst #t))
                        (list (make-absolute-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         (test-begin (format "merge-paths (~a)" "segment"))

         (define (merge-base+empty-property ref)
           (let ([merged (merge-paths (empty-path) ref #t)])
             (and (absolute-path? merged)
                  (equal? (path-segments merged)
                          (path-segments ref)))))

         (test-property merge-base+empty-property
                        (list (make-rootless-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)
         (test-property merge-base+empty-property
                        (list (make-noscheme-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         (define (merge-other-property base ref)
           (let ([merged (merge-paths base ref)]
                 [target-segments (append (path-segments base) (path-segments ref))]
                 [up-to (if (null? (path-segments base))
                            0
                            (list-index-right string? (path-segments base)))])
             (if (not up-to)
                 (path=? merged ref)
                 (let ([lead (list-take (path-segments base) up-to)]
                       [rest (path-segments ref)])
                   (if (absolute-path? base)
                       (path=? merged (list->absolute-path (append lead rest)))
                       (path=? merged (list->relative-path (append lead rest))))))))

         (test-property merge-other-property
                        (list (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t)
                              (make-rootless-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #t))
                        iter)

         (test-begin (format "remove-dot-segments (~a)" "segment"))

         (define (rmdots-unchanged-property path)
           (path=? path (remove-dot-segments path)))

         #| Path without dotted segments remains unchanged |#
         (test-property rmdots-unchanged-property
                        (list (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #f))
                        iter)
         (test-property rmdots-unchanged-property
                        (list (make-rootless-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #t #f))
                        iter)

         #| Single-dot segments only eliminates the dotted segments |#

         (define (rmdots-sg-dot-property mkpath)
           (lambda (segments)
             (let* ([segments (ensure-dotted-init/sg segments)]
                    [expected (list-remove (lambda (seg) (string=? "." seg)) segments)]
                    [pruned (remove-dot-segments (mkpath segments))])
               (path=? pruned (mkpath expected)))))

         (test-property (rmdots-sg-dot-property list->absolute-path)
                        (list (make-abempty-segments-generator (gen-range 1 12) (gen-range 1 12) cs:segment #f #f))
                        iter)

         (test-property (rmdots-sg-dot-property list->relative-path)
                        (list (make-rootless-segments-generator (gen-range 1 12) (gen-range 1 12) cs:segment #f #f))
                        iter)

         #| Empty segments treated like non-empty segment segment (same number)

         FIXME: The relative case is special-cased as there doesn't seem to be a
         good way to deal with removal of dot segments with a non-empty initial
         segment. Will have to think about the right behaviour here.
         |#
         (define (rmdots-some-nil-property mkpath rel?)
           (lambda (segments)
             (call-with-values (lambda () (list-init+last segments))
               (lambda (init last)
                 (let* ([middle
                         (ensure-dotted-init (cdr segments))]
                        [middle/some-nil
                         (map segment-maybe-to-nil middle)]
                        [path
                         (mkpath (cons (car segments) (append middle (list last))))]
                        [path/some-nil
                         (mkpath (cons (car segments) (append middle/some-nil (list last))))]
                        [undotted
                         (remove-dot-segments path)]
                        [undotted/some-nil
                         (remove-dot-segments path/some-nil)]
                        [diff
                         (fx- (path-length undotted)
                              (path-length undotted/some-nil))])
                   (if (and rel? (fx=? diff 1))
                       (expected-with-nil? (path-ap undotted cdr) undotted/some-nil)
                       (and (fx=? (path-length undotted)
                                  (path-length undotted/some-nil))
                            (expected-with-nil? undotted undotted/some-nil))))))))

         (test-property (rmdots-some-nil-property list->absolute-path #f)
                        (list (make-abempty-segments-generator (gen-range 2 12) (gen-range 2 12) cs:segment #f #f))
                        iter)

         (test-property (rmdots-some-nil-property list->relative-path #t)
                        (list (make-rootless-segments-generator (gen-range 2 12) (gen-range 2 12) cs:segment #f #f))
                        iter)

         (define (rmdots-elim-sg-property mkpath)
           (lambda (segments rep)
             (let ([extra (replicate rep (lambda () ""))]
                   [dotted (replicate rep (lambda () "."))])
               (path=? (mkpath (append segments extra))
                       (remove-dot-segments (mkpath (append segments (cdr extra) dotted)))))))

         (test-property (rmdots-elim-sg-property list->absolute-path)
                        (list (make-abempty-segments-generator (gen-range 2 12) (gen-range 2 12) cs:segment #f #f)
                              (gen-range 1 12))
                        iter)

         (test-property (rmdots-elim-sg-property list->relative-path)
                        (list (make-rootless-segments-generator (gen-range 2 12) (gen-range 2 12) cs:segment #f #f)
                              (gen-range 1 12))
                        iter)

         (define (rmdots-final-property mkpath)
           (lambda (segments w rep)
             (let* ([interspersed
                     (append segments
                             (replicate rep (lambda ()
                                              (if (fxzero? (random 2)) "." "..")))
                             (list w))]
                    [pruned
                     (remove-dot-segments (mkpath interspersed))])
               (if (fxzero? (path-length pruned))
                   (string-null? w)
                   (string=? w (last (path-segments pruned)))))))

         (test-property (rmdots-final-property list->absolute-path)
                        (list (make-abempty-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #f)
                              (make-segment-generator (cset-generator cs:segment) (gen-range 0 n) #f #f #f)
                              (gen-range 0 24))
                        iter)

         (test-property (rmdots-final-property list->absolute-path)
                        (list (make-rootless-segments-generator (gen-range 1 12) (gen-range 1 12) cs:segment #f #f)
                              (make-segment-generator (cset-generator cs:segment) (gen-range 0 n) #f #f #f)
                              (gen-range 0 24))
                        iter)

         (test-begin (format "remove-dot-segments is clamped at root (~a)" "segment"))
         #|
            N.B. This is independent of empty segments described above
         |#
         (define (rmdots-clamped-property mkpath)
           (lambda (segments rep)
             (let* ([lhs (list-take segments rep)]
                    [rhs (list-drop segments rep)]
                    [some-dots (replicate (fx+ rep (random rep)) (lambda () ".."))]
                    [path (mkpath (append lhs some-dots rhs))])
               (path=? (remove-dot-segments path)
                       (mkpath rhs)))))

         (test-property (rmdots-clamped-property list->relative-path)
                        (list (make-rootless-segments-generator (gen-range (fx/ n 2) n) (gen-range (fx/ n 2) n) cs:segment #f #f)
                              (gen-range 1 (fx/ n 2)))
                        iter)

         (test-property (rmdots-clamped-property list->absolute-path)
                        (list (make-abempty-segments-generator (gen-range (fx/ n 2) n) (gen-range (fx/ n 2) n) cs:segment #f #f)
                              (gen-range 1 (fx/ n 2)))
                        iter))

(run-path-tests char-set:uri-segment *length* *iterations*)
(run-path-tests char-set:iri-segment *length* *iterations*)

;;; test-relative-properties

(define (run-relative-tests typ n iter)
  (define from-string (named "string->~a" typ))
  (define =? (named "~a=?" typ))
  (define relative? (named "relative-~a?" typ))
  (define non-relative? (named "non-relative-~a?" typ))
  (define get-scheme (named "~a-scheme" typ))
  (define get-user (named "~a-user" typ))
  (define get-host (named "~a-host" typ))
  (define get-port (named "~a-port" typ))
  (define get-path (named "~a-path" typ))
  (define get-query (named "~a-query" typ))
  (define get-fragment (named "~a-fragment" typ))
  (define get-authority (named "~a-authority" typ))
  (define update-scheme (named "update-~a-scheme" typ))
  (define update-user (named "update-~a-user" typ))
  (define update-host (named "update-~a-host" typ))
  (define update-port (named "update-~a-port" typ))
  (define update-path (named "update-~a-path" typ))
  (define update-query (named "update-~a-query" typ))
  (define update-fragment (named "update-~a-fragment" typ))
  (define update-authority (named "update-~a-authority" typ))
  (define cs:userinfo (named "char-set:~a-userinfo" typ))
  (define cs:reg-name (named "char-set:~a-reg-name" typ))
  (define cs:segment (named "char-set:~a-segment" typ))
  (define cs:query (named "char-set:~a-query" typ))
  (define cs:fragment (named "char-set:~a-fragment" typ))
  (define user-generator (named "make-~a-user-generator" typ))
  (define host-generator (named "make-~a-host-generator" typ))
  (define query-generator (named "make-~a-query-generator" typ))
  (define fragment-generator (named "make-~a-fragment-generator" typ))
  (define resolve (named "resolve-~a" typ))
  (define relativize (named "relativize-~a" typ))

           (define label (string-upcase (symbol->string typ)))

           (define gen-range make-random-integer-generator)

           (define (ensure-dotted-path path)
             (if (or (empty-path? path)
                     (and (absolute-path? path)
                          (fxzero? (path-length path))))
                 path
                 (path-ap path ensure-dotted-init)))

           (define (base-generator/authority allow-nil? incl-escapes?)
             (let ([gen-scheme (make-scheme-generator (gen-range 0 n))]
                   [gen-user (user-generator (gen-range 0 n) #f incl-escapes?)]
                   [gen-host (host-generator (gen-range 0 n) 0 8 #t #f incl-escapes?)]
                   [gen-port (make-port-generator #f)]
                   [gen-path (if allow-nil?
                                 (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment incl-escapes? #f)
                                 (make-abempty-path-generator (gen-range 1 n) (gen-range 1 n) cs:segment incl-escapes? #f))]
                   [gen-query (query-generator (gen-range 0 n) allow-nil? incl-escapes?)]
                   [gen-fragment (fragment-generator (gen-range 0 n) allow-nil? incl-escapes?)])
               (lambda ()
                 (from-string
                  (flat-string (gen-scheme)
                               (gen-user) (gen-host) (gen-port)
                               (gen-path)
                               (gen-query) (gen-fragment))))))

           (define (base-generator/rootless allow-nil? incl-escapes?)
             (let ([gen-scheme (make-scheme-generator (gen-range 0 n))]
                   [gen-path
                    (if allow-nil?
                        (gsampling empty-path
                                   (make-absolute-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment incl-escapes? #f)
                                   (make-rootless-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment incl-escapes? #f))
                        (gsampling empty-path
                                   (make-absolute-path-generator (gen-range 1 n) (gen-range 1 n) cs:segment incl-escapes? #f)
                                   (make-rootless-path-generator (gen-range 1 n) (gen-range 1 n) cs:segment incl-escapes? #f)))]
                   [gen-query (query-generator (gen-range 0 n) allow-nil? incl-escapes?)]
                   [gen-fragment (fragment-generator (gen-range 0 n) allow-nil? incl-escapes?)])
               (lambda ()
                 (from-string
                  (flat-string (gen-scheme)
                               #f #f #f
                               (gen-path)
                               (gen-query) (gen-fragment))))))

           (define (base-generator allow-nil? incl-escapes?)
             (gsampling (base-generator/authority allow-nil? incl-escapes?)
                        (base-generator/rootless allow-nil? incl-escapes?)))

           (define (reference-generator/authority allow-nil? incl-escapes?)
             (let ([gen-user (user-generator (gen-range 0 n) #f incl-escapes?)]
                   [gen-host (host-generator (gen-range 0 n) 0 8 #t #f incl-escapes?)]
                   [gen-port (make-port-generator #f)]
                   [gen-path (if allow-nil?
                                 (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment incl-escapes? #t)
                                 (make-abempty-path-generator (gen-range 1 n) (gen-range 1 n) cs:segment incl-escapes? #t))]
                   [gen-query (query-generator (gen-range 0 n) allow-nil? incl-escapes?)]
                   [gen-fragment (fragment-generator (gen-range 0 n) allow-nil? incl-escapes?)])
               (lambda ()
                 (from-string
                  (flat-string #f
                               (gen-user) (gen-host) (gen-port)
                               (ensure-dotted-path (gen-path))
                               (gen-query) (gen-fragment))))))

           (define (reference-generator/absolute allow-nil? incl-escapes?)
             (let ([gen-path (if allow-nil?
                                 (make-absolute-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment incl-escapes? #t)
                                 (make-absolute-path-generator (gen-range 1 n) (gen-range 1 n) cs:segment incl-escapes? #t))]
                   [gen-query (query-generator (gen-range 0 n) allow-nil? incl-escapes?)]
                   [gen-fragment (fragment-generator (gen-range 0 n) allow-nil? incl-escapes?)])
               (lambda ()
                 (from-string
                  (flat-string #f
                               #f #f #f
                               (ensure-dotted-path (gen-path))
                               (gen-query) (gen-fragment))))))

           (define (reference-generator/noscheme allow-nil? incl-escapes?)
             #| This generator as I'd previously implemented it chose between the empty
                path and a noscheme path using gsampling. This is wrong - since the reference
                resolution procedure behaves differently for empty and non-empty paths. |#
             (let ([gen-path (if allow-nil?
                                 (make-noscheme-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment incl-escapes? #t)
                                 (make-noscheme-path-generator (gen-range 1 n) (gen-range 1 n) cs:segment incl-escapes? #t))]
                   [gen-query (query-generator (gen-range 0 n) allow-nil? incl-escapes?)]
                   [gen-fragment (fragment-generator (gen-range 0 n) allow-nil? incl-escapes?)])
               (lambda ()
                 (from-string
                  (flat-string #f
                               #f #f #f
                               (ensure-dotted-path (gen-path))
                               (gen-query) (gen-fragment))))))

           (define (scheme=? ident1 ident2)
             (and (non-relative? ident1)
                  (non-relative? ident2)
                  (equal? (get-scheme ident1) (get-scheme ident2))))

           (define (^scheme=? ident1 ident2)
             (if (and (non-relative? ident1) (non-relative? ident2))
                 (not (equal? (get-scheme ident1) (get-scheme ident2)))
                 (or (and (non-relative? ident1) (relative? ident2))
                     (and (relative? ident1) (non-relative? ident2)))))

           (define (authority=? ident1 ident2)
             (and (equal? (get-host ident1) (get-host ident2))
                  (equal? (get-user ident1) (get-user ident2))
                  (eq? (get-port ident1) (get-port ident2))))

           (define (has-authority? ident)
             (call-with-values (lambda () (get-authority ident))
                               (lambda (u h p) (and u h p))))

           (define (shim-get-scheme ident)
             (if (relative? ident)
                 #f
                 (get-scheme ident)))

           (define (=?/excl-path ident1 ident2)
             (and (equal? (shim-get-scheme ident1) (shim-get-scheme ident2))
                  (authority=? ident1 ident2)
                  (equal? (get-query ident1) (get-query ident2))
                  (equal? (get-fragment ident1) (get-fragment ident2))))

           (define (=?/path-norm ident1 ident2)
             (or (=? ident1 ident2)
                 (and (=?/excl-path ident1 ident2)
                      (let ([orig-path1 (get-path ident1)]
                            [orig-path2 (get-path ident2)])
                        (path=? (remove-dot-segments orig-path1)
                                (remove-dot-segments orig-path2))))))

           #|
              Test properties for relative reference resolution
           |#

           (define (resolve-ref-scheme-property base ref)
             (=? ref (resolve base ref)))

           (test-begin (format "resolve-~a given non-nil reference scheme" typ))
           (test-property resolve-ref-scheme-property
                          (list (base-generator #t #f) (base-generator #t #f))
                          iter)

           (define (resolve-ref-authority-property base ref)
             (let ([target (resolve base ref)])
               (and (authority=? target ref)
                    (path=? (get-path target) (remove-dot-segments (get-path ref)))
                    (equal? (get-query target) (get-query ref))
                    (equal? (get-fragment target) (get-fragment ref)))))

           (test-begin (format "resolve-~a given non-nil reference authority" typ))
           (test-property resolve-ref-authority-property
                          (list (base-generator #t #f) (reference-generator/authority #t #f))
                          iter)

           (define (resolve-ref-path-property/nil base ref)
             (let* ([ref (update-path ref (empty-path))]
                    [target (resolve base ref)])
               (and (path=? (get-path target) (get-path base))
                    (if (get-query ref)
                        (equal? (get-query target) (get-query ref))
                        (equal? (get-query target) (get-query base)))
                    (equal? (get-fragment target) (get-fragment ref)))))

           (test-begin (format "resolve-~a given empty path" typ))
           (test-property resolve-ref-path-property/nil
                          (list (base-generator #t #f) (reference-generator/noscheme #t #f))
                          iter)

           (define (maybe-prefixed-path target expected-path)
             (let ([target-has-authority?
                    (or (get-host target) (get-user target) (get-port target))])
               (if (and (not target-has-authority?)
                        (absolute-path? expected-path)
                        (not (rfc3987-path-absolute? expected-path)))
                   (list->relative-path
                    (cons* "." "" (path-segments expected-path)))
                   expected-path)))

           (define (resolve-ref-path-property/absolute base ref)
             (let ([target (resolve base ref)]
                   [expected-path (remove-dot-segments (get-path ref))])
               (and (path=? (get-path target) (maybe-prefixed-path target expected-path))
                    (equal? (get-query target) (get-query ref)))))

           (test-begin (format "resolve-~a given absolute path" typ))
           (test-property resolve-ref-path-property/absolute
                          (list (base-generator #t #f) (reference-generator/absolute #t #f))
                          iter)

           (define (resolve-ref-path-property/noscheme base ref)
             (let* ([target (resolve base ref)]
                    [base-has-authority?
                     (or (get-host base) (get-user base) (get-port base))]
                    [expected-path
                     (remove-dot-segments
                      (merge-paths (get-path base)
                                   (get-path ref)
                                   base-has-authority?))])
               (and (path=? (get-path target) (maybe-prefixed-path target expected-path))
                    (equal? (get-query target) (get-query ref)))))

           (test-begin (format "resolve-~a given any other (noscheme) path" typ))
           (test-property resolve-ref-path-property/noscheme
                          (list (base-generator #t #f) (reference-generator/noscheme #t #f))
                          iter)

           #|
              Test properties for relativization
           |#
           (define (relativize-scheme-property base nonbase)
             (or (scheme=? base nonbase)
                 (=? nonbase (relativize base nonbase))))

           (test-begin (format "relativize-~a given differing scheme" typ))
           (test-property relativize-scheme-property
                          (list (base-generator/authority #t #f) (base-generator/authority #t #f))
                          iter)

           (define (relativize-authority-property base nonbase)
             (let ([nonbase
                    ;; first, ensure the schemes are the same
                    (update-scheme nonbase (get-scheme base))])
               (and (not (authority=? base nonbase))
                    (let ([ref (relativize base nonbase)])
                      (and (relative? ref)
                           (authority=? ref nonbase)
                           (path=? (get-path ref) (get-path nonbase))
                           (equal? (get-query ref) (get-query nonbase))
                           (equal? (get-fragment ref) (get-fragment nonbase)))))))

           (test-begin (format "relativize-~a given differing authority" typ))
           (test-property relativize-authority-property
                          (list (base-generator/authority #t #f) (base-generator/authority #t #f))
                          iter)

           (define (relativize-query-property base nonbase)
             (let* ([nonbase (update-scheme nonbase (get-scheme base))]
                    [nonbase (call-with-values (lambda () (get-authority base))
                                               (lambda (u h p) (update-authority nonbase u h p)))]
                    [nonbase (update-path nonbase (get-path base))]
                    [base (if (equal? (get-query base) (get-query nonbase))
                              (update-query base (string-append (get-query base) "-query"))
                              base)]
                    [ref (relativize base nonbase)])
               (and (relative? ref)
                    (not (has-authority? ref))
                    (empty-path? (get-path ref))
                    (equal? (get-query ref) (get-query nonbase))
                    (equal? (get-fragment ref) (get-fragment nonbase)))))

           (test-begin (format "relativize-~a given differing query" typ))
           (test-property relativize-query-property
                          (list (base-generator/authority #f #f) (base-generator/authority #f #f))
                          iter)

           (define (relativize-path=-property/sg base fragment)
             (let* ([base (update-path base (empty-absolute-path))]
                    [nonbase (update-fragment base fragment)]
                    [ref (relativize base nonbase)]
                    [ref-path (get-path ref)])
               ;; FIXME: check the fragment
               (and (relative? ref)
                    (not (has-authority? ref))
                    (rfc3987-path-abempty? ref-path)
                    (fxzero? (path-length ref-path)))))

           (test-begin (format "relativize-~a given equal path /" typ))
           (test-property relativize-path=-property/sg
                          (list (base-generator/authority #t #f)
                                (fragment-generator (gen-range 0 n) #t #f))
                          iter)

           (define (relativize-path=-property/trailing base fragment)
             (let* ([base-path (path-ap (get-path base)
                                        (lambda (segments) `(,@segments "")))]
                    [base (update-path base base-path)]
                    [nonbase (update-fragment base fragment)]
                    [ref (relativize base nonbase)]
                    [ref-path (get-path ref)])
               (and (relative? ref)
                    (not (has-authority? ref))
                    (relative-path? ref-path)
                    (equal? (path-segments ref-path) '(".")))))

           (test-begin (format "relativize-~a given equal path (trailing slash)" typ))
           (test-property relativize-path=-property/trailing
                          (list (base-generator/authority #t #f)
                                (fragment-generator (gen-range 0 n) #t #f))
                          iter)

           (define (relativize-path=-property base segment fragment)
             (let* ([base-path (get-path base)]
                    [base (if (string-null? (last (path-segments base-path)))
                              (update-path base
                                           (path-ap base-path (lambda (segments) `(,@segments ,segment))))
                              base)]
                    [nonbase (update-fragment base fragment)]
                    [final-segment (last (path-segments (get-path base)))]
                    [ref (relativize base nonbase)]
                    [ref-path (get-path ref)])
               (and (relative? ref)
                    (not (has-authority? ref))
                    (relative-path? ref-path)
                    ;; with a colon, the segment alone would be read as a scheme [cco]
                    (equal? (path-segments ref-path)
                            (if (string-index final-segment #\:)
                                `("." ,final-segment)
                                `(,final-segment))))))

           (test-begin (format "relativize-~a given equal path (any other path)" typ))
           (test-property relativize-path=-property
                          (list (gremove (lambda (base) (fxzero? (path-length (get-path base))))
                                         (base-generator/authority #t #f))
                                (make-segment-generator (cset-generator cs:segment)
                                                        (gen-range 1 n)
                                                        #f #f #f)
                                (fragment-generator (gen-range 0 n) #t #f))
                          iter)

           ;;;;

           (define (relativize-^path=-property/nil-base base path)
             (let* ([nonbase (update-path base path)]
                    [base (update-path base (empty-path))]
                    [ref (relativize base nonbase)])
               (and (relative? ref)
                    (not (has-authority? ref))
                    (path=? (get-path ref) (get-path nonbase))
                    (equal? (get-query ref) (get-query nonbase))
                    (equal? (get-fragment ref) (get-fragment nonbase)))))

           (test-begin (format "relativize-~a given non-equal path (empty base path)" typ))
           (test-property relativize-^path=-property/nil-base
                          (list (gremove (lambda (base) (fx<? (path-length (get-path base)) 2))
                                         (base-generator/authority #t #f))
                                (gremove empty-path?
                                         (make-abempty-path-generator (gen-range 1 n)
                                                                      (gen-range 1 n)
                                                                      cs:segment #f #f)))
                          iter)

           (define (relativize-^path=-property/nil-nonbase base path)
             (let* ([nonbase (update-path base (empty-path))]
                    [ref (relativize base nonbase)])
               (and (relative? ref)
                    (not (has-authority? ref))
                    (empty-path? (get-path ref))
                    (equal? (get-query ref) (get-query nonbase))
                    (equal? (get-fragment ref) (get-fragment nonbase)))))

           (test-begin (format "relativize-~a given non-equal path (empty non-base path)" typ))
           (test-property relativize-^path=-property/nil-base
                          (list (gremove (lambda (base) (fx<? (path-length (get-path base)) 2))
                                         (base-generator/authority #t #f))
                                (gremove empty-path?
                                         (make-abempty-path-generator (gen-range 1 n)
                                                                      (gen-range 1 n)
                                                                      cs:segment #f #f)))
                          iter)

           #|
               The complicated bit is partitioning the two paths into initial and final,
               and then looking to find the number of common segments in the initial sets.

               It is feasible for the number of common segments to be empty (i.e. the paths
               are completely unequal, but then for the final segments to be equal.

               Test cases:
               1a. No common initial segments, equal final segments => candidate path ""
               1b. No common initial segments, empty nonbase final segment => candidate path "."
               1c. No common initial segments, nonequal final segments => final nonbase segment
           |#
           (define (uncommon-final=-property nonbase)
             (call-with-values (lambda () (list-init+last (path-segments (get-path nonbase))))
               (lambda (init0 final0)
                 (let* ([base-path
                         (list->absolute-path `(,@init0 "base"))]
                        [base (update-path nonbase base-path)]
                        [ref (relativize base nonbase)]
                        [ref-path (get-path ref)])
                   (and (relative? ref)
                        (not (has-authority? ref))
                        (relative-path? ref-path)
                        (equal? (path-segments ref-path) `(,final0))
                        (equal? (get-query ref) (get-query nonbase))
                        (equal? (get-fragment ref) (get-fragment nonbase)))))))

           (define (uncommon-final-nil-property base)
             (let* ([path0 (get-path base)]
                    [nonbase-path
                     (path-ap
                      path0
                      (lambda (orig)
                        (call-with-values (lambda () (list-init+last orig))
                                          (lambda (init _) `(,@init "")))))]
                    [nonbase (update-path base nonbase-path)]
                    [ref (relativize base nonbase)]
                    [ref-path (get-path ref)])
               (and (relative? ref)
                    (not (has-authority? ref))
                    (relative-path? ref-path)
                    (equal? (path-segments ref-path) '("."))
                    (equal? (get-query ref) (get-query nonbase))
                    (equal? (get-fragment ref) (get-fragment nonbase)))))

           (define (uncommon-final-rest-property base)
             (let ([path0 (get-path base)])
               (call-with-values (lambda () (list-init+last (path-segments path0)))
                 (lambda (init0 last0)
                   (let* ([expected-last (string-append last0 "-fini")]
                          [nonbase-path (path-ap path0 (lambda _ `(,@init0 ,expected-last)))]
                          [nonbase (update-path base nonbase-path)]
                          [ref (relativize base nonbase)]
                          [ref-path (get-path ref)])
                     (and (relative-path? ref-path)
                          (equal? (path-segments ref-path)
                                  `(,expected-last))
                          (equal? (get-query ref) (get-query nonbase))
                          (equal? (get-fragment ref) (get-fragment nonbase))))))))

           (define (trailing-slash? path)
             (let ([segments (path-segments path)])
               (and (not (null? segments))
                    (string-null? (last segments)))))

           (define (trailing-slash/final-colon? path)
             (let ([segments (path-segments path)])
               (and (not (null? segments))
                    (let ([final (last segments)])
                      (or (string-null? final)
                          (string-any (lambda (char) (char=? char #\:)) final))))))

           (test-begin (format "relativize-~a: non-equal final segments" typ))
           (test-property uncommon-final=-property
                          (list (gremove (lambda (base)
                                           (let ([path (get-path base)])
                                             (or (fx<? (path-length path) 2)
                                                 (trailing-slash/final-colon? path))))
                                         (base-generator/authority #t #f)))
                          iter)
           (test-property uncommon-final-nil-property
                          (list (gremove (lambda (base)
                                           (let ([path (get-path base)])
                                             (or (fx<? (path-length path) 2)
                                                 (trailing-slash? path))))
                                         (base-generator/authority #t #f)))
                          iter)
           (test-property uncommon-final-rest-property
                          (list (gremove (lambda (base)
                                           (let ([path (get-path base)])
                                             (or (fx<? (path-length path) 2)
                                                 (trailing-slash/final-colon? path))))
                                         (base-generator/authority #t #f)))
                          iter)

           (define (common-trailing-property base base-extra)
             (let* ([path0 (get-path base)]
                    [len0 (length base-extra)]
                    [base-path (path-ap path0 (lambda (orig) `(,@orig ,@base-extra "base")))]
                    [nonbase-path (path-ap path0 (lambda (orig) `(,@orig "")))]
                    [candidate-sequence (replicate len0 (lambda () ".."))]
                    [expected-path (list->relative-path candidate-sequence)]
                    [base (update-path base base-path)]
                    [nonbase (update-path base nonbase-path)]
                    [ref (relativize base nonbase)])
               (and (relative? ref)
                    (path=? (get-path ref) expected-path)
                    (equal? (get-query ref) (get-query nonbase))
                    (equal? (get-fragment ref) (get-fragment nonbase)))))

           (define (common-rest-property base base-extra)
             (let* ([path0 (get-path base)]
                    [len0 (length base-extra)]
                    [base-path (path-ap path0 (lambda (orig) `(,@orig ,@base-extra "base")))]
                    [nonbase-path (path-ap path0 (lambda (orig) `(,@orig "nonbase")))]
                    [candidate-sequence (replicate len0 (lambda () ".."))]
                    [expected-path (list->relative-path `(,@candidate-sequence "nonbase"))]
                    [base (update-path base base-path)]
                    [nonbase (update-path base nonbase-path)]
                    [ref (relativize base nonbase)])
               (and (relative? ref)
                    (path=? (get-path ref) expected-path)
                    (equal? (get-query ref) (get-query nonbase))
                    (equal? (get-fragment ref) (get-fragment nonbase)))))

           (test-begin (format "relativize-~a: equal initial segments" typ))
           (test-property common-trailing-property
                          (list (gremove (lambda (base)
                                           (let ([path (get-path base)])
                                             (or (fx<? (path-length path) 3)
                                                 (trailing-slash? path))))
                                         (base-generator/authority #t #f))
                                (make-abempty-segments-generator (gen-range 3 n)
                                                                 (gen-range 1 n)
                                                                 cs:segment #f #f))
                          iter)
           (test-property common-rest-property
                          (list (gremove (lambda (base)
                                           (let ([path (get-path base)])
                                             (or (fx<? (path-length path) 3)
                                                 (trailing-slash? path))))
                                         (base-generator/authority #t #f))
                                (make-abempty-segments-generator (gen-range 3 n)
                                                                 (gen-range 1 n)
                                                                 cs:segment #f #f))
                          iter)

           #|
              Variants of the previous two properties, except we have have more than one
              segment in non-base which isn't in the base path.
           |#
           (define (common-trailing-property+ base base-extra nonbase-extra)
             (let* ([path0 (get-path base)]
                    [len0 (length base-extra)]
                    [base-path (path-ap path0 (lambda (orig) `(,@orig ,@base-extra "base")))]
                    [nonbase-path (path-ap path0 (lambda (orig) `(,@orig ,@nonbase-extra "")))]
                    [candidate-sequence
                     `(,@(replicate len0 (lambda () ".."))
                       ,@nonbase-extra
                       "")]
                    [expected-path (list->relative-path candidate-sequence)]
                    [base (update-path base base-path)]
                    [nonbase (update-path base nonbase-path)]
                    [ref (relativize base nonbase)])
               (and (relative? ref)
                    (path=? (get-path ref) expected-path)
                    (equal? (get-query ref) (get-query nonbase))
                    (equal? (get-fragment ref) (get-fragment nonbase)))))

           (define (common-rest-property+ base base-extra nonbase-extra)
             (let* ([path0 (get-path base)]
                    [len0 (length base-extra)]
                    [base-path (path-ap path0 (lambda (orig) `(,@orig ,@base-extra "base")))]
                    [nonbase-path (path-ap path0 (lambda (orig) `(,@orig ,@nonbase-extra "nonbase")))]
                    [candidate-sequence
                     (append (replicate len0 (lambda () ".."))
                             nonbase-extra)]
                    [expected-path (list->relative-path `(,@candidate-sequence "nonbase"))]
                    [base (update-path base base-path)]
                    [nonbase (update-path base nonbase-path)]
                    [ref (relativize base nonbase)])
               (and (relative? ref)
                    (path=? (get-path ref) expected-path)
                    (equal? (get-query ref) (get-query nonbase))
                    (equal? (get-fragment ref) (get-fragment nonbase)))))

           (test-begin (format "relativize-~a: equal initial segments, more than one uncommon segments in non-base" typ))
           (test-property common-trailing-property+
                          (list (gremove (lambda (base)
                                           (let ([path (get-path base)])
                                             (or (fx<? (path-length path) 3)
                                                 (trailing-slash? path))))
                                         (base-generator/authority #t #f))
                                (make-abempty-segments-generator (gen-range 3 n)
                                                                 (gen-range 1 n)
                                                                 cs:segment #f #f)
                                (make-abempty-segments-generator (gen-range 3 n)
                                                                 (gen-range 1 n)
                                                                 cs:segment #f #f))
                          iter)
           (test-property common-rest-property+
                          (list (gremove (lambda (base)
                                           (let ([path (get-path base)])
                                             (or (fx<? (path-length path) 3)
                                                 (trailing-slash? path))))
                                         (base-generator/authority #t #f))
                                (make-abempty-segments-generator (gen-range 3 n)
                                                                 (gen-range 1 n)
                                                                 cs:segment #f #f)
                                (make-abempty-segments-generator (gen-range 3 n)
                                                                 (gen-range 1 n)
                                                                 cs:segment #f #f))
                          iter)

           #|
              Now, the properties that relativization is the inverse of resolution,
              and vice versa.

              From Java:

              u.relativize(u.resolve(v)).equals(v)

               u.resolve(u.relativize(v)).equals(v)
           |#
           (define (relativize-cf-resolve-property base ident)
             (let ([ref (relativize base ident)])
               (=? ident (resolve base ref))))

           (define (resolve-cf-relativize-property base ref)
             (let* ([ident (resolve base ref)]
                    [ref* (relativize base ident)])
               (or (=?/path-norm ref ref*)
                   (=?/path-norm ident (resolve base ref*)))))

           (test-begin (format "relativize-~a is the inverse of resolve-~a" typ typ))

           (test-property relativize-cf-resolve-property
                          (list (base-generator/authority #t #f)
                                (base-generator/authority #t #f))
                          iter)

           (test-property resolve-cf-relativize-property
                          (list (base-generator/authority #t #f)
                                (reference-generator/authority #t #f))
                          iter)

           (test-property resolve-cf-relativize-property
                          (list (base-generator/authority #t #f)
                                (reference-generator/noscheme #t #f))
                          iter)

           (test-property resolve-cf-relativize-property
                          (list (base-generator/authority #t #f)
                                (gremove (lambda (base)
                                           (fx<? (path-length (get-path base)) 2))
                                         (reference-generator/absolute #t #f)))
                          iter))

(run-relative-tests 'uri *length* *iterations*)
(run-relative-tests 'iri *length* *iterations*)

;;; test-normalize-properties

(define (modify-case str ci?)
  #| This is a basic test helper which simply assumes that input
     percent-encodings are well-formed |#
  (and str
       (let ([port (open-input-string str)])
         (let loop ([acc '()])
           (let ([curr (read-char port)])
             (cond [(eof-object? curr)
                    (reverse-list->string acc)]
                   [(char=? curr #\%)
                    (let* ([b (read-char port)]
                           [a (read-char port)])
                      (loop (cons* (char-upcase a)
                                   (char-upcase b)
                                   #\%
                                   acc)))]
                   [(and ci? (char-set-contains? char-set:ascii curr))
                    (loop (cons (char-downcase curr) acc))]
                   [else
                    (loop (cons curr acc))]))))))
(define (run-normalization-tests typ n iter)
  (define from-string (named "string->~a" typ))
  (define ident=? (named "~a=?" typ))
  (define ident-path (named "~a-path" typ))
  (define normalize-case (named "normalize-~a-case" typ))
  (define normalize-escape (named "normalize-~a-escape" typ))
  (define normalize-path (named "normalize-~a-path" typ))
  (define cs:userinfo (named "char-set:~a-userinfo" typ))
  (define cs:reg-name (named "char-set:~a-reg-name" typ))
  (define cs:segment (named "char-set:~a-segment" typ))
  (define cs:query (named "char-set:~a-query" typ))
  (define cs:fragment (named "char-set:~a-fragment" typ))
  (define user-generator (named "make-~a-user-generator" typ))
  (define host-generator (named "make-~a-host-generator" typ))
  (define query-generator (named "make-~a-query-generator" typ))
  (define fragment-generator (named "make-~a-fragment-generator" typ))

           (define label (string-upcase (symbol->string typ)))

           (define gen-range make-random-integer-generator)

           (define cs:userinfo/reserved (char-set-intersection cs:userinfo char-set:reserved))
           (define cs:reg-name/reserved (char-set-intersection cs:reg-name char-set:reserved))
           (define cs:query/reserved (char-set-intersection cs:query char-set:reserved))
           (define cs:fragment/reserved (char-set-intersection cs:fragment char-set:reserved))

           (define cs:userinfo^reserved (char-set-difference cs:userinfo char-set:reserved))
           (define cs:reg-name^reserved (char-set-difference cs:reg-name char-set:reserved))
           (define cs:query^reserved (char-set-difference cs:query char-set:reserved))
           (define cs:fragment^reserved (char-set-difference cs:fragment char-set:reserved))

           (define (preserved-property normalize)
             (lambda (scheme user host port path query fragment)
               (let* ([string-repr  (flat-string scheme user host port path query fragment)]
                      [encoded-repr (from-string string-repr)]
                      [normalized (normalize encoded-repr)])
                 (ident=? encoded-repr normalized))))

           (define (case-normalization-property scheme user host port path query fragment)
             (let* ([verbatim (flat-string scheme user host port path query fragment)]
                    [updated (flat-string (modify-case scheme #t)
                                          (modify-case user #f)
                                          (modify-case host #t)
                                          port
                                          path
                                          (modify-case query #f)
                                          (modify-case fragment #f))]
                    [expected (from-string updated)]
                    [normalized (normalize-case (from-string verbatim))])
               (ident=? expected normalized)))

           (test-begin (format "~a case normalization" label))
           (test-property case-normalization-property
                          (list (make-scheme-generator (gen-range 0 n))
                                (user-generator (gen-range 0 n) #f #f)
                                (host-generator (gen-range 0 n) 0 8 #f #f #f)
                                (make-port-generator #f)
                                (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)

           (define (ins/clear cset)
             (let ([gen-reserved (cset-generator cset)])
               (lambda (str)
                 (insert-somewhere str (string (gen-reserved))))))

           (define (ins/esc cset)
             (let ([gen-reserved (cset-generator cset)])
               (lambda (str)
                 (insert-somewhere str (char->percent-encoded-string (gen-reserved))))))

           (test-begin (format "~a reserved characters preserve both clear/escaped" label))
           (test-property (preserved-property normalize-escape)
                          (list (make-scheme-generator (gen-range 0 n))
                                (gmap (ins/clear cs:userinfo/reserved) (user-generator (gen-range 0 n) #f #f))
                                (gmap (ins/clear cs:reg-name/reserved) (host-generator (gen-range 0 n) 0 8 #f #f #f))
                                (make-port-generator #f)
                                (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t)
                                (gmap (ins/clear cs:query/reserved) (query-generator (gen-range 0 n) #f #f))
                                (gmap (ins/clear cs:fragment/reserved) (fragment-generator (gen-range 0 n) #f #f)))
                          iter)
           (test-property (preserved-property normalize-escape)
                          (list (make-scheme-generator (gen-range 0 n))
                                (gmap (ins/esc cs:userinfo/reserved) (user-generator (gen-range 0 n) #f #f))
                                (gmap (ins/esc cs:reg-name/reserved) (host-generator (gen-range 0 n) 0 8 #f #f #f))
                                (make-port-generator #f)
                                (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t)
                                (gmap (ins/esc cs:query/reserved) (query-generator (gen-range 0 n) #f #f))
                                (gmap (ins/esc cs:fragment/reserved) (fragment-generator (gen-range 0 n) #f #f)))
                          iter)

           #| Insert some escape, expect it to be decoded
              Perhaps we also need a more involved property which inserts a large number of escapes which may be decoded |#

           (define (inserted-escape str cset)
             (let ([gen-char (cset-generator cset)])
               (if (string-null? str)
                   (values "" "")
                   (let* ([pos (fx+ 1 (random (string-length str)))]
                          [lhs (string-take str pos)]
                          [rhs (string-drop str pos)]
                          [ins (gen-char)]
                          [pcts (char->percent-encoded-string ins)])
                     (values (string-append lhs pcts rhs)
                             (string-append lhs (string ins) rhs))))))

           (define (decode-permissible-property on-this)
             (lambda args
               (let*-values ([(args*) (list-copy args)]
                             [(k cset) (case on-this
                                         [(user) (values 1 cs:userinfo^reserved)]
                                         [(host) (values 2 cs:reg-name^reserved)]
                                         [(query) (values 5 cs:query^reserved)]
                                         [(fragment) (values 6 cs:fragment^reserved)]
                                         [else (values #f #f)])])
                 (or (not k)
                     (call-with-values (lambda () (inserted-escape (list-ref args k) cset))
                       (lambda (inserted expected)
                         (list-set! args k inserted)
                         (list-set! args* k expected)
                         (let ([inserted (from-string (apply flat-string args))]
                               [expected (from-string (apply flat-string args*))])
                           (ident=? (normalize-escape inserted)
                                    expected))))))))

           (define (decode-preserved-property on-this cs:comp-with)
             (lambda args
               (let-values ([(k cset)
                             (case on-this
                               [(user)     (values 1 (char-set-difference cs:comp-with cs:userinfo))]
                               [(host)     (values 2 (char-set-difference cs:comp-with cs:reg-name))]
                               [(query)    (values 5 (char-set-difference cs:comp-with cs:query))]
                               [(fragment) (values 6 (char-set-difference cs:comp-with cs:fragment))]
                               [else (values #f #f)])])
                 (or (not k)
                     (call-with-values (lambda () (inserted-escape (list-ref args k) cset))
                       (lambda (inserted _)
                         (list-set! args k inserted)
                         (let* ([string-repr (apply flat-string args)]
                                [inserted (from-string string-repr)]
                                [expected (from-string string-repr)]
                                [normalized (normalize-escape inserted)])
                           (define res
                             (ident=? normalized expected))
                           (unless res
                             (display (format "Expected: ~s\nNormalized: ~s\n"
                                              expected normalized)))
                           res)))))))

           (test-begin (format "~a other permissible characters" label))
           (let* ([generators0
                   (list (make-scheme-generator (gen-range 0 n))
                         (user-generator (gen-range 0 n) #f #f)
                         (host-generator (gen-range 0 n) 0 8 #f #f #f)
                         (make-port-generator #f)
                         (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t)
                         (query-generator (gen-range 0 n) #f #f)
                         (fragment-generator (gen-range 0 n) #f #f))])

             ;; valid in the clear characters not in reserved are decoded
             (test-property (decode-permissible-property 'user) generators0 iter)
             (test-property (decode-permissible-property 'host) generators0 iter)
             (test-property (decode-permissible-property 'query) generators0 iter)
             (test-property (decode-permissible-property 'fragment) generators0 iter)

             ;; invalid in the clear characters in U.S. ASCII remain escaped
             (test-property (decode-preserved-property 'user char-set:ascii) generators0 iter)
             (test-property (decode-preserved-property 'host char-set:ascii) generators0 iter)
             (test-property (decode-preserved-property 'query char-set:ascii) generators0 iter)
             (test-property (decode-preserved-property 'fragment char-set:ascii) generators0 iter)

             ;; invalid in the clear characters in ucschar remain escaped
             (cond-expand
               (full-unicode (test-property (decode-preserved-property 'user char-set:ucschar) generators0 iter)
             (test-property (decode-preserved-property 'host char-set:ucschar) generators0 iter)
             (test-property (decode-preserved-property 'query char-set:ucschar) generators0 iter)
             (test-property (decode-preserved-property 'fragment char-set:ucschar) generators0 iter))
               (else #t))) ; no such characters in an 8-bit build [cco]

           (test-begin (format "~a bare path references are not normalized at all" label))

           (define (path-generator mkgen mkpath)
             (let ([gen-segs (mkgen (gen-range 0 n) (gen-range 0 n) cs:segment #f #t)])
               (gmap (lambda (segments)
                       (mkpath (map (lambda (seg)
                                      (let ([throw (random 3)])
                                        (cond [(fxzero? throw) seg]
                                              [(fx=? throw 1)  "."]
                                              [else           ".."])))
                                    segments)))
                     gen-segs)))

           (test-property (preserved-property normalize-path)
                          (list (circular-generator #f)
                                (user-generator (gen-range 0 n) #f #f)
                                (host-generator (gen-range 0 n) 0 8 #f #f #f)
                                (make-port-generator #f)
                                (path-generator make-abempty-segments-generator list->absolute-path)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)

           (test-property (preserved-property normalize-path)
                          (list (circular-generator #f)
                                (circular-generator #f)
                                (circular-generator #f)
                                (circular-generator #f)
                                (path-generator make-noscheme-segments-generator list->relative-path)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)

           (test-begin (format "~a path with dotted segments only eliminates those dots" label))

           (define (norm-sg-dot-property mkpath)
             (lambda (scheme user host port segments query fragment)
               (let* ([segments
                       (ensure-dotted-init/sg segments)]
                      [segments/expected
                       (list-remove (lambda (seg) (string=? "." seg)) segments)]
                      [expected
                       (from-string (flat-string scheme user host port (mkpath segments/expected) query fragment))]
                      [pruned
                       (normalize-path
                        (from-string
                         (flat-string scheme user host port (mkpath segments) query fragment)))])
                 (ident=? expected
                          pruned))))

           (test-property (norm-sg-dot-property list->absolute-path)
                          (list (make-scheme-generator (gen-range 0 n))
                                (user-generator (gen-range 0 n) #f #f)
                                (host-generator (gen-range 0 n) 0 8 #f #f #f)
                                (make-port-generator #f)
                                (make-abempty-segments-generator (gen-range 2 n) (gen-range 2 n) cs:segment #f #f)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)

           (test-property (norm-sg-dot-property list->relative-path)
                          (list (make-scheme-generator (gen-range 0 n))
                                (circular-generator #f)
                                (circular-generator #f)
                                (circular-generator #f)
                                (make-noscheme-segments-generator (gen-range 2 n) (gen-range 2 n) cs:segment #f #f)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)

           (test-begin (format "~a empty segments treated like non-empty segments" label))

           (define (norm-some-nil-property mkpath rel?)
             (lambda (scheme user host port segments query fragment)
               (call-with-values (lambda () (list-init+last segments))
                 (lambda (init last)
                   (let* ([middle
                           (ensure-dotted-init (cdr segments))]
                          [middle/some-nil
                           (map segment-maybe-to-nil middle)]
                          [path
                           (mkpath (cons (car segments) (append middle (list last))))]
                          [path/some-nil
                           (mkpath (cons (car segments) (append middle/some-nil (list last))))]
                          [undotted
                           (normalize-path (from-string (flat-string scheme user host port path query fragment)))]
                          [undotted/some-nil
                           (normalize-path (from-string (flat-string scheme user host port path/some-nil query fragment)))]
                          [diff
                           (fx- (path-length (ident-path undotted))
                                (path-length (ident-path undotted/some-nil)))])
                     (cond [(and rel? (fx=? diff 1))
                            (expected-with-nil? (path-ap (ident-path undotted) cdr)
                                                (ident-path undotted/some-nil))]
                           [(fx=? diff 0)
                            (expected-with-nil? (ident-path undotted)
                                                (ident-path undotted/some-nil))]
                           [else
                            #f]))))))

           (test-property (norm-some-nil-property list->absolute-path #f)
                          (list (make-scheme-generator (gen-range 0 n))
                                (user-generator (gen-range 0 n) #f #f)
                                (host-generator (gen-range 0 n) 0 8 #f #f #f)
                                (make-port-generator #f)
                                (make-abempty-segments-generator (gen-range 2 n) (gen-range 2 n) cs:segment #f #t)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)

           (define (norm-elim-sg-property mkpath)
             (lambda (rep scheme user host port segments query fragment)
               (let* ([extra (replicate rep (lambda () ""))]
                      [dotted (replicate rep (lambda () "."))]
                      [path (mkpath (append segments extra))]
                      [path/dotted (mkpath (append segments (cdr extra) dotted))])
                 (ident=?
                  (from-string (flat-string scheme user host port path query fragment))
                  (normalize-path
                   (from-string (flat-string scheme user host port path/dotted query fragment)))))))

           (test-property (norm-elim-sg-property list->absolute-path)
                          (list (gen-range 1 12)
                                (make-scheme-generator (gen-range 0 n))
                                (user-generator (gen-range 0 n) #f #f)
                                (host-generator (gen-range 0 n) 0 8 #f #f #f)
                                (make-port-generator #f)
                                (make-abempty-segments-generator (gen-range 2 n) (gen-range 2 n) cs:segment #f #f)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)

           (test-property (norm-elim-sg-property list->relative-path)
                          (list (gen-range 1 12)
                                (make-scheme-generator (gen-range 0 n))
                                (circular-generator #f)
                                (circular-generator #f)
                                (circular-generator #f)
                                (make-noscheme-segments-generator (gen-range 2 n) (gen-range 2 n) cs:segment #f #f)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)

           (define (norm-final-property mkpath)
             (lambda (w rep scheme user host port segments query fragment)
               (let* ([interspersed
                       (append segments
                               (replicate rep (lambda ()
                                              (if (fxzero? (random 2)) "." "..")))
                               (list w))]
                      [ident
                       (from-string
                        (flat-string scheme user host port (mkpath interspersed) query fragment))]
                      [pruned
                       (normalize-path ident)])
                 (if (fxzero? (path-length (ident-path pruned)))
                     (string-null? w)
                     (string=? w (last (path-segments (ident-path pruned))))))))

           (test-property (norm-final-property list->absolute-path)
                          (list (make-segment-generator (cset-generator cs:segment)
                                                        (gen-range 0 n)
                                                        #f #f #f)
                                (gen-range 0 (fx* 2 n))
                                (make-scheme-generator (gen-range 0 n))
                                (user-generator (gen-range 0 n) #f #f)
                                (host-generator (gen-range 0 n) 0 8 #f #f #f)
                                (make-port-generator #f)
                                (make-abempty-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #f)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)

           (test-property (norm-final-property list->relative-path)
                          (list (make-segment-generator (cset-generator cs:segment)
                                                        (gen-range 0 n)
                                                        #f #f #f)
                                (gen-range 0 (fx* 2 n))
                                (make-scheme-generator (gen-range 0 n))
                                (circular-generator #f)
                                (circular-generator #f)
                                (circular-generator #f)
                                (make-noscheme-segments-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #f)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter); Empty segments treated like non-empty segments

           (test-begin (format "~a normalization is clamped at root" label))

           (define (norm-clamped-property mkpath)
             (lambda (rep scheme user host port segments query fragment)
               (let* ([lhs (list-take segments rep)]
                      [rhs (list-drop segments rep)]
                      [some-dots (replicate (fx+ rep (random rep)) (lambda () ".."))]
                      [path (mkpath rhs)]
                      [path/some-dots (mkpath (append lhs some-dots rhs))]
                      [ident (from-string (flat-string scheme user host port path query fragment))]
                      [ident/some-dots (from-string (flat-string scheme user host port path/some-dots query fragment))])
                 (ident=? ident (normalize-path ident)))))

           (test-property (norm-clamped-property list->absolute-path)
                          (list (gen-range 1 (fx/ n 2))
                                (make-scheme-generator (gen-range 0 n))
                                (user-generator (gen-range 0 n) #f #f)
                                (host-generator (gen-range 0 n) 0 8 #f #f #f)
                                (make-port-generator #f)
                                (make-abempty-segments-generator (gen-range (fx/ n 2) n) (gen-range (fx/ n 2) n) cs:segment #f #f)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)

           (test-property (norm-clamped-property list->relative-path)
                          (list (gen-range 1 (fx/ n 2))
                                (make-scheme-generator (gen-range 0 n))
                                (circular-generator #f)
                                (circular-generator #f)
                                (circular-generator #f)
                                (make-noscheme-segments-generator (gen-range (fx/ n 2) n) (gen-range (fx/ n 2) n) cs:segment #f #f)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)

           (test-begin (format "~a normalization is indepodent" label))

           (define (indepodence-property normalize)
             (lambda (rep . args)
               (or (fxzero? rep)
                   (let* ([ident0 (from-string (apply flat-string args))]
                          [norm0 (normalize ident0)])
                     (let loop ([k 1] [prev norm0])
                       (or (fx=? k rep)
                           (let ([norm1 (normalize prev)])
                             (and (ident=? norm0 norm1)
                                  (loop (fx+ k 1) norm1)))))))))

           (test-property (indepodence-property normalize-case)
                          (list (gen-range 2 8)
                                (make-scheme-generator (gen-range 0 n))
                                (user-generator (gen-range 0 n) #f #f)
                                (host-generator (gen-range 0 n) 0 8 #f #f #f)
                                (make-port-generator #f)
                                (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)
           (test-property (indepodence-property normalize-escape)
                          (list (gen-range 2 8)
                                (make-scheme-generator (gen-range 0 n))
                                (user-generator (gen-range 0 n) #f #f)
                                (host-generator (gen-range 0 n) 0 8 #f #f #f)
                                (make-port-generator #f)
                                (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter)
           (test-property (indepodence-property normalize-path)
                          (list (gen-range 2 8)
                                (make-scheme-generator (gen-range 0 n))
                                (user-generator (gen-range 0 n) #f #f)
                                (host-generator (gen-range 0 n) 0 8 #f #f #f)
                                (make-port-generator #f)
                                (make-abempty-path-generator (gen-range 0 n) (gen-range 0 n) cs:segment #f #t)
                                (query-generator (gen-range 0 n) #f #f)
                                (fragment-generator (gen-range 0 n) #f #f))
                          iter))

(run-normalization-tests 'uri *length* *iterations*)
(run-normalization-tests 'iri *length* *iterations*)
(test-end)
