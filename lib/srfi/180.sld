;;; SRFI 180: JSON
;;;
;;; SPDX-FileCopyrightText: 2020 Amirouche Boubekki
;;; SPDX-License-Identifier: MIT
;;;
;;; The interface and the json-read fold are those of the sample implementation
;;; by Amirouche Boubekki; the reader and the writer are rewritten as state
;;; machines over a character source or sink. [cco]
;;;
;;; The sample differs from the published text, which is what this library
;;; follows:
;;;   - json-accumulator takes a port as well as an accumulator, accepts the
;;;     events json-generator produces, and raises a json error for any other;
;;;   - json-generator and its clients take generators of characters;
;;;   - json-nesting-depth-limit limits the depth, not the number of structures;
;;;   - a premature end of file, a bad escape and an unescaped control character
;;;     in a string are json errors, as is an improper list given to json-write.
;;;
;;; A limit is exceeded when the text needs more than it allows: with a depth
;;; limit of 1, [1] is read and [[1]] is an error.
;;;
;;; Dependence on the build:
;;;   - numbers: integers that are not fixnums are read as flonums in a build with
;;;     no numeric tower;
;;;   - strings: characters of an 8-bit build are bytes, so a \u escape of a
;;;     non-ASCII character gives its UTF-8 encoding there, the same bytes the
;;;     character itself gives in a UTF-8 text.
;;; A \u escape of a surrogate that has no pair gives U+FFFD.

(define-library (srfi 180)
  (import (scheme base)
          (scheme case-lambda)
          (only (scheme inexact) finite?))
  (export json-number-of-character-limit
          json-nesting-depth-limit
          json-null?
          json-error?
          json-error-reason
          json-fold
          json-generator
          json-read
          json-lines-read
          json-sequence-read
          json-accumulator
          json-write)

;; (write-code-point n port) adds a character given by its code point to a string port
(cond-expand
  (full-unicode
   (begin
     (define (write-code-point n port)
       (write-char (integer->char n) port))))
  (else
   (begin
     (define (write-code-point n port)
       (define (put n) (write-char (integer->char n) port))
       (define (put-rest n) (put (+ 128 (remainder n 64))))
       (cond ((< n #x80) (put n))
             ((< n #x800)
              (put (+ #xC0 (quotient n 64)))
              (put-rest n))
             ((< n #x10000)
              (put (+ #xE0 (quotient n 4096)))
              (put-rest (quotient n 64))
              (put-rest n))
             (else
              (put (+ #xF0 (quotient n 262144)))
              (put-rest (quotient n 4096))
              (put-rest (quotient n 64))
              (put-rest n)))))))

;; (decimal->integer str) converts a JSON number that has neither fraction nor exponent
(cond-expand
  (full-numeric-tower
   (begin
     (define (decimal->integer str) (string->number str))))
  (else
   (begin
     (define (decimal->integer str)
       (or (string->number str)
           (string->number (string-append str ".0")))))))

(begin

(define json-number-of-character-limit (make-parameter +inf.0))

(define json-nesting-depth-limit (make-parameter +inf.0))

(define (json-null? obj) (eq? obj 'null))

(define-record-type <json-error>
  (make-json-error reason)
  json-error?
  (reason json-error-reason))

(define (json-error reason) (raise (make-json-error reason)))

;;;; Character sources
;;;
;;; A source is a pair of thunks, read and peek. Peeking at a port leaves the
;;; character there for whoever reads the port next.

(define (make-source read peek)
  (let ((limit (json-number-of-character-limit)) (count 0))
    (cons (lambda ()
            (let ((c (read)))
              (unless (eof-object? c)
                (set! count (+ count 1))
                (when (> count limit)
                  (json-error "maximum number of characters reached")))
              c))
          peek)))

(define (port-or-generator->source in)
  (cond ((procedure? in)
         (let ((c #f)) ; the character that was peeked at, or #f
           (make-source
             (lambda () (let ((res (or c (in)))) (set! c #f) res))
             (lambda () (unless c (set! c (in))) c))))
        ((and (textual-port? in) (input-port? in))
         (make-source (lambda () (read-char in)) (lambda () (peek-char in))))
        (else (error "textual input port or generator expected" in))))

(define (next src) ((car src)))
(define (peek src) ((cdr src)))

(define (next/no-eof src)
  (let ((c (next src)))
    (when (eof-object? c) (json-error "unexpected end of file"))
    c))

(define (whitespace? c) ; can be an eof object
  (memv c '(#\space #\tab #\newline #\return)))

(define (next/skip-whitespace src)
  (let ((c (next src)))
    (if (whitespace? c) (next/skip-whitespace src) c)))

;; text in UTF-8 can start with an encoded U+FEFF
(define (skip-byte-order-mark src)
  (define (skip codes)
    (when (pair? codes)
      (unless (eqv? (char->integer (next/no-eof src)) (car codes))
        (json-error "unexpected character"))
      (skip (cdr codes))))
  (let ((c (peek src)))
    (unless (eof-object? c)
      (cond-expand
        (full-unicode
         (when (= (char->integer c) #xFEFF) (next src)))
        (else
         (when (= (char->integer c) #xEF) (skip '(#xEF #xBB #xBF))))))))

;;;; Tokens

(define (read-literal rest value src)
  (string-for-each
    (lambda (c)
      (unless (char=? (next/no-eof src) c)
        (json-error "unexpected character")))
    rest)
  value)

(define (read-hex4 src)
  (let loop ((i 0) (n 0))
    (if (= i 4)
        n
        (let* ((c (next/no-eof src))
               (d (cond ((char<=? #\0 c #\9) (- (char->integer c) 48))
                        ((char<=? #\a c #\f) (- (char->integer c) 87))
                        ((char<=? #\A c #\F) (- (char->integer c) 55))
                        (else (json-error "invalid code point")))))
          (loop (+ i 1) (+ (* 16 n) d))))))

(define (high-surrogate? n) (<= #xD800 n #xDBFF))
(define (low-surrogate? n) (<= #xDC00 n #xDFFF))

;; reads the rest of a string that starts with a double quote
(define (read-json-string src)
  (define out (open-output-string))
  (define (put n)
    (write-code-point (if (<= #xD800 n #xDFFF) #xFFFD n) out))
  (define (read-escape c)
    (case c
      ((#\" #\\ #\/) (write-char c out))
      ((#\b) (write-char #\backspace out))
      ((#\f) (write-char #\x0C out))
      ((#\n) (write-char #\newline out))
      ((#\r) (write-char #\return out))
      ((#\t) (write-char #\tab out))
      ((#\u) (read-unicode-escape (read-hex4 src)))
      (else (json-error "unexpected escape sequence"))))
  (define (read-unicode-escape n)
    (if (and (high-surrogate? n) (eqv? (peek src) #\\))
        (let* ((backslash (next src)) (c (next/no-eof src)))
          (if (char=? c #\u)
              (let ((n2 (read-hex4 src)))
                (if (low-surrogate? n2)
                    (put (+ #x10000 (* 1024 (- n #xD800)) (- n2 #xDC00)))
                    (begin (put n) (read-unicode-escape n2))))
              (begin (put n) (read-escape c))))
        (put n)))
  (let loop ()
    (let ((c (next/no-eof src)))
      (cond ((char=? c #\") (get-output-string out))
            ((char=? c #\\) (read-escape (next/no-eof src)) (loop))
            ((char<? c #\space) (json-error "unescaped control character"))
            (else (write-char c out) (loop))))))

;; reads the rest of a number that starts with c
(define (read-json-number c src)
  (define out (open-output-string))
  (define (digit? c) (and (char? c) (char<=? #\0 c #\9)))
  (define (take) (write-char (next src) out))
  (define (take-digits) ; one or more
    (unless (digit? (peek src)) (json-error "invalid number"))
    (let loop ()
      (when (digit? (peek src)) (take) (loop))))
  (write-char c out)
  (when (char=? c #\-)
    (set! c (next/no-eof src))
    (unless (digit? c) (json-error "invalid number"))
    (write-char c out))
  (when (and (digit? (peek src)))
    (when (char=? c #\0) (json-error "invalid number"))
    (take-digits))
  (let* ((fraction? (eqv? (peek src) #\.))
         (exponent? (begin (when fraction? (take) (take-digits))
                           (memv (peek src) '(#\e #\E)))))
    (when exponent?
      (take)
      (when (memv (peek src) '(#\+ #\-)) (take))
      (take-digits))
    (let ((c (peek src)) (str (get-output-string out)))
      (unless (or (eof-object? c) (whitespace? c) (memv c '(#\, #\] #\})))
        (json-error "invalid number"))
      (if (or fraction? exponent?)
          (string->number str)
          (decimal->integer str)))))

;;;; Generator

(define json-generator
  (case-lambda
    (() (json-generator (current-input-port)))
    ((in) (make-json-generator (port-or-generator->source in)))))

(define (make-json-generator src)
  (define depth-limit (json-nesting-depth-limit))
  (define depth 0)
  (define open '()) ; array or object for each structure that has not ended
  ;; what comes next: start, done, value, first-value (or the end of an array),
  ;; first-key (or the end of an object), rest (of the structure)
  (define state 'start)

  (define (value-done!)
    (set! state (if (null? open) 'done 'rest)))

  (define (start-structure type event first)
    (set! depth (+ depth 1))
    (when (> depth depth-limit)
      (json-error "maximum nesting depth reached"))
    (set! open (cons type open))
    (set! state first)
    event)

  (define (end-structure event)
    (set! depth (- depth 1))
    (set! open (cdr open))
    (value-done!)
    event)

  (define (read-value c)
    (case c
      ((#\[) (start-structure 'array 'array-start 'first-value))
      ((#\{) (start-structure 'object 'object-start 'first-key))
      (else
       (let ((value
              (case c
                ((#\") (read-json-string src))
                ((#\n) (read-literal "ull" 'null src))
                ((#\t) (read-literal "rue" #t src))
                ((#\f) (read-literal "alse" #f src))
                ((#\- #\0 #\1 #\2 #\3 #\4 #\5 #\6 #\7 #\8 #\9)
                 (read-json-number c src))
                (else
                 (json-error (if (eof-object? c)
                                 "unexpected end of file"
                                 "unexpected character"))))))
         (value-done!)
         value))))

  (define (read-key c)
    (unless (eqv? c #\") (json-error "object key expected"))
    (let ((key (read-json-string src)))
      (unless (eqv? (next/skip-whitespace src) #\:)
        (json-error "colon expected after an object key"))
      (set! state 'value)
      key))

  (define (read-rest c)
    (if (eq? (car open) 'array)
        (case c
          ((#\,) (read-value (next/skip-whitespace src)))
          ((#\]) (end-structure 'array-end))
          (else (json-error "comma or the end of an array expected")))
        (case c
          ((#\,) (read-key (next/skip-whitespace src)))
          ((#\}) (end-structure 'object-end))
          (else (json-error "comma or the end of an object expected")))))

  (lambda ()
    (if (eq? state 'done)
        (eof-object)
        (begin
          (when (eq? state 'start) (skip-byte-order-mark src))
          (let ((c (next/skip-whitespace src)))
            (case state
              ((start)
               (if (eof-object? c)
                   (begin (set! state 'done) c)
                   (read-value c)))
              ((value) (read-value c))
              ((first-value)
               (if (eqv? c #\]) (end-structure 'array-end) (read-value c)))
              ((first-key)
               (if (eqv? c #\}) (end-structure 'object-end) (read-key c)))
              (else (read-rest c))))))))

;;;; Fold and readers

(define json-fold
  (case-lambda
    ((proc array-start array-end object-start object-end seed)
     (json-fold proc array-start array-end object-start object-end seed
                (current-input-port)))
    ((proc array-start array-end object-start object-end seed in)
     (let ((events (json-generator in)))
       ;; outer: seeds of the structures around the current one
       (let loop ((seed seed) (outer '()))
         (let ((event (events)))
           (cond ((eof-object? event) seed)
                 ((eq? event 'array-start)
                  (loop (array-start seed) (cons seed outer)))
                 ((eq? event 'object-start)
                  (loop (object-start seed) (cons seed outer)))
                 ((eq? event 'array-end)
                  (loop (proc (array-end seed) (car outer)) (cdr outer)))
                 ((eq? event 'object-end)
                  (loop (proc (object-end seed) (car outer)) (cdr outer)))
                 (else (loop (proc event seed) outer)))))))))

(define json-read
  (case-lambda
    (() (json-read (current-input-port)))
    ((in)
     (define root (list 'root))
     (define (start seed) '())
     (define (array-end items) (list->vector (reverse items)))
     ;; the items are values and keys, last first
     (define (object-end items)
       (let loop ((items items) (res '()))
         (if (null? items)
             res
             (loop (cddr items)
                   (cons (cons (string->symbol (cadr items)) (car items))
                         res)))))
     (define (proc obj seed)
       (if (eq? seed root) obj (cons obj seed)))
     (let ((res (json-fold proc start array-end start object-end root in)))
       (if (eq? res root) (eof-object) res)))))

(define json-lines-read
  (case-lambda
    (() (json-lines-read (current-input-port)))
    ((in) (lambda () (json-read in)))))

;; In a JSON text sequence (RFC 7464) a record separator comes before each text.
;; A text that cannot be read is skipped up to the next separator.
(define json-sequence-read
  (case-lambda
    (() (json-sequence-read (current-input-port)))
    ((in)
     (define read
       (if (procedure? in) in (lambda () (read-char in))))
     (define at-end? #f) ; no more characters in the current text
     (define eof? #f)    ; nor in the sequence
     (define (read-text-char)
       (if at-end?
           (eof-object)
           (let ((c (read)))
             (cond ((eof-object? c) (set! at-end? #t) (set! eof? #t) c)
                   ((char=? c #\x1E) (set! at-end? #t) (eof-object))
                   (else c)))))
     (define (skip-text blank?) ; => #f if something other than whitespace is skipped
       (let ((c (read-text-char)))
         (if (eof-object? c)
             blank?
             (skip-text (and blank? (whitespace? c) #t)))))
     (lambda ()
       (let loop ()
         (if eof?
             (eof-object)
             (let ((obj (begin
                          (set! at-end? #f)
                          (guard (ex ((json-error? ex) (eof-object)))
                            (json-read read-text-char)))))
               (if (and (skip-text #t) (not (eof-object? obj)))
                   obj
                   (loop)))))))))

;;;; Writers

(define (port-or-accumulator->sink out)
  (cond ((procedure? out) out)
        ((and (textual-port? out) (output-port? out))
         (lambda (obj)
           (if (char? obj) (write-char obj out) (write-string obj out))))
        (else (error "textual output port or accumulator expected" out))))

(define (json-number? obj)
  (and (number? obj)
       (real? obj)
       (if (exact? obj) (integer? obj) (finite? obj))))

(define (write-json-string str sink)
  (define (write-json-char c)
    (case c
      ((#\") (sink "\\\""))
      ((#\\) (sink "\\\\"))
      ((#\backspace) (sink "\\b"))
      ((#\x0C) (sink "\\f"))
      ((#\newline) (sink "\\n"))
      ((#\return) (sink "\\r"))
      ((#\tab) (sink "\\t"))
      (else
       (if (char<? c #\space)
           (let ((n (char->integer c)))
             (sink (if (< n 16) "\\u000" "\\u00"))
             (sink (number->string n 16)))
           (sink c)))))
  (sink #\")
  (string-for-each write-json-char str)
  (sink #\"))

(define (json-accumulator out)
  (define sink (port-or-accumulator->sink out))
  (define open '()) ; array or object for each structure that has not ended
  ;; what comes next: start, done, value (of a key), first, rest (of the structure)
  (define state 'start)

  (define (value-done!)
    (set! state (if (null? open) 'done 'rest)))

  (define (write-value event)
    (case event
      ((array-start) (sink #\[) (set! open (cons 'array open)) (set! state 'first))
      ((object-start) (sink #\{) (set! open (cons 'object open)) (set! state 'first))
      (else
       (cond ((eq? event 'null) (sink "null"))
             ((eq? event #t) (sink "true"))
             ((eq? event #f) (sink "false"))
             ((string? event) (write-json-string event sink))
             ((json-number? event) (sink (number->string event)))
             (else (json-error "unexpected event")))
       (value-done!))))

  (define (end-structure bracket)
    (sink bracket)
    (set! open (cdr open))
    (value-done!))

  (define (write-item event)
    (if (eq? (car open) 'array)
        (if (eq? event 'array-end)
            (end-structure #\])
            (begin
              (check-value event)
              (when (eq? state 'rest) (sink #\,))
              (write-value event)))
        (cond ((eq? event 'object-end) (end-structure #\}))
              ((string? event)
               (when (eq? state 'rest) (sink #\,))
               (write-json-string event sink)
               (sink #\:)
               (set! state 'value))
              (else (json-error "object key expected")))))

  ;; so that nothing is written for an event that is an error
  (define (check-value event)
    (unless (or (memq event '(array-start object-start null #t #f))
                (string? event)
                (json-number? event))
      (json-error "unexpected event")))

  (lambda (event)
    (case state
      ((start value) (write-value event))
      ((first rest) (write-item event))
      (else ; json-generator ends its events with an eof object
       (unless (eof-object? event)
         (json-error "JSON text has already ended"))))))

(define json-write
  (case-lambda
    ((obj) (json-write obj (current-output-port)))
    ((obj out)
     (define (check obj)
       (cond ((vector? obj) (vector-for-each check obj))
             ((pair? obj)
              (unless (list? obj) (json-error "association list expected"))
              (for-each (lambda (entry)
                          (unless (and (pair? entry) (symbol? (car entry)))
                            (json-error "association list with symbols as keys expected"))
                          (check (cdr entry)))
                        obj))
             ((or (null? obj) (json-null? obj) (boolean? obj) (string? obj)
                  (json-number? obj))
              #t)
             (else (json-error "object that has no JSON representation"))))
     (define (write-json obj acc)
       (cond ((vector? obj)
              (acc 'array-start)
              (vector-for-each (lambda (obj) (write-json obj acc)) obj)
              (acc 'array-end))
             ((or (pair? obj) (null? obj))
              (acc 'object-start)
              (for-each (lambda (entry)
                          (acc (symbol->string (car entry)))
                          (write-json (cdr entry) acc))
                        obj)
              (acc 'object-end))
             (else (acc obj))))
     (check obj)
     (write-json obj (json-accumulator out)))))

))
