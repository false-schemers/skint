;;; Tests for SRFI 180
;;;
;;; SPDX-FileCopyrightText: 2016 Nicolas Seriot
;;; SPDX-FileCopyrightText: 2020 Amirouche Boubekki
;;; SPDX-License-Identifier: MIT
;;;
;;; The valid and the invalid texts are those of JSONTestSuite by Nicolas Seriot, as
;;; distributed with the sample implementation by Amirouche Boubekki, without the
;;; long ones and the ones with more text after a complete first value, which is not
;;; read. [cco]

(import (scheme base) (scheme write) (only (srfi 1) iota make-list)
        (only (srfi 158) generator->list list->generator) (srfi 180))
(include "test.scm")

(define (read-text str) (json-read (open-input-string str)))

(define (write-text obj)
  (let ((port (open-output-string)))
    (json-write obj port)
    (get-output-string port)))

;; the reason of a json error that expr raises, or its value
(define-syntax catch
  (syntax-rules ()
    ((_ expr) (guard (ex ((json-error? ex) 'json-error)) expr))))

;; A text with characters out of the ASCII range is given by its UTF-8 bytes. An
;; 8-bit build reads them as they are, and that is what an escape gives there too.
(define (bytes . l) (utf8->string (apply bytevector l)))

(define (char-generator str) (list->generator (string->list str)))

(define (events str) (generator->list (json-generator (open-input-string str))))

(test-begin "srfi-180")

(define-syntax test-valid
  (syntax-rules ()
    ((_ (text obj) ...)
     (begin
       (begin
         (test obj (read-text text))
         (test obj (json-read (char-generator text)))
         (test obj (read-text (write-text (read-text text)))))
       ...))))

(define-syntax test-invalid
  (syntax-rules ()
    ((_ text ...)
     (begin (test 'json-error (catch (read-text text))) ...))))

(test-group "valid texts"
  (test-valid
    ("[[]   ]" '#(#()))
    ("[\"\"]" '#(""))
    ("[]" '#())
    (" [] " '#())
    ("[\"a\"]\n" '#("a"))
    ("[null, 1, \"1\", {}]" '#(null 1 "1" ()))
    ("[1\n]" '#(1))
    ("[1,null,null,null,2]" '#(1 null null null 2))
    ("[123e65]" '#(1.23e67))
    ("[0e+1]" '#(0.0))
    ("[0e1]" '#(0.0))
    ("[ 4]" '#(4))
    ("[-0.000000000000000000000000000000000000000000000000000000000000000000000000000001]\n"
     '#(-1e-78))
    ("[20e1]" '#(200.0))
    ("[-0]" '#(0))
    ("[-123]" '#(-123))
    ("[1E22]" '#(1e22))
    ("[1E-2]" '#(0.01))
    ("[1E+2]" '#(100.0))
    ("[123.456e78]" '#(1.23456e80))
    ("[123.456789]" '#(123.456789))
    ("{\"asd\":\"sdf\", \"dfg\":\"fgh\"}" '((asd . "sdf") (dfg . "fgh")))
    ("{\"a\":\"b\",\"a\":\"c\"}" '((a . "b") (a . "c")))
    ("{}" '())
    ("{\"\":0}" '((|| . 0)))
    ("{\"foo\\u0000bar\": 42}" (list (cons (string->symbol "foo\x0;bar") 42)))
    ("{ \"min\": -1.0e+28, \"max\": 1.0e+28 }" '((min . -1e28) (max . 1e28)))
    ("{\n \"abc\":\n [{\n \"def\": \"x\"\n }],\n \"ijk\": \"y\"\n}\n"
     '((abc . #(((def . "x")))) (ijk . "y")))
    ("{ \"outer\": { \"inner\": 1 } }\n" '((outer (inner . 1))))
    ("{\"a\":[]}" '((a . #())))
    ("[\"\\\"\\\\\\/\\b\\f\\n\\r\\t\"]" '#("\"\\/\b\xc;\n\r\t"))
    ("[\"\\\\u0000\"]" '#("\\u0000"))
    ("[\"a/*b*/c/*d//e\"]" '#("a/*b*/c/*d//e"))
    ("[\"\\\\a\"]" '#("\\a"))
    ("[\"\\u0012\"]" '#("\x12;"))
    ("[\"\\u0000\"]" '#("\x0;"))
    ("[\"\\u002c\"]" '#(","))
    ("[\"new\\u000Aline\"]" '#("new\nline"))
    ("[\"\\u005C\\u0022\"]" '#("\\\""))
    ("[\"\x7f;\"]" '#("\x7f;"))
    ("\" \"" " ")
    ("\"\"" "")
    ("false" #f)
    ("true" #t)
    ("null" 'null)
    ("42" 42)
    ("-0.1" -0.1)
    (" \t\r\n[true]" '#(#t))
    ;; the two sides of the fixnum range
    ("[536870911, -536870912]" '#(536870911 -536870912))
    ;; characters out of the ASCII range, escaped
    ("[\"\\u0060\\u012a\\u12AB\"]" (vector (bytes #x60 #xc4 #xaa #xe1 #x8a #xab)))
    ("[\"\\uD801\\udc37\"]" (vector (bytes #xf0 #x90 #x90 #xb7)))
    ("[\"\\ud83d\\ude39\\ud83d\\udc8d\"]"
     (vector (bytes #xf0 #x9f #x98 #xb9 #xf0 #x9f #x92 #x8d)))
    ("[\"\\uDBFF\\uDFFF\"]" (vector (bytes #xf4 #x8f #xbf #xbf)))
    ("[\"\\uD834\\uDd1e\"]" (vector (bytes #xf0 #x9d #x84 #x9e)))
    ("[\"new\\u00A0line\"]"
     (vector (string-append "new" (bytes #xc2 #xa0) "line")))
    ("[\"\\uFFFF\\u0821\\u0123\"]"
     (vector (bytes #xef #xbf #xbf #xe0 #xa0 #xa1 #xc4 #xa3)))
    ("{\"\\u043f\\u0430\" : 1}"
     (list (cons (string->symbol (bytes #xd0 #xbf #xd0 #xb0)) 1)))
    ;; and as they are
    ((bytes 34 #xe2 #x82 #xac #xf0 #x9d #x84 #x9e 34)
     (bytes #xe2 #x82 #xac #xf0 #x9d #x84 #x9e))
    ((bytes 34 #xcf #x80 #xe2 #x80 #xa8 34) (bytes #xcf #x80 #xe2 #x80 #xa8))
    ;; surrogates without a pair
    ("\"\\uDFAA\"" (bytes #xef #xbf #xbd))
    ("\"\\uD800\\n\"" (string-append (bytes #xef #xbf #xbd) "\n"))
    ("\"\\uD800\\uD800\\n\"" (string-append (bytes #xef #xbf #xbd #xef #xbf #xbd) "\n"))
    ("\"\\uD888\\u1234\"" (bytes #xef #xbf #xbd #xe1 #x88 #xb4))
    ("\"\\uD800\\uD834\\uDd1e\"" (bytes #xef #xbf #xbd #xf0 #x9d #x84 #x9e))
    ("\"\\ud800abc\"" (string-append (bytes #xef #xbf #xbd) "abc"))
    ;; byte order mark
    ((bytes #xef #xbb #xbf 123 125) '())))

(test-group "invalid texts"
  (test-invalid
    "[1 true]"
    (bytes 91 97 229 93)
    "[\"\": 1]"
    "[,1]"
    "[1,,2]"
    "[\"x\",,]"
    "[\"\",]"
    "[\"x\""
    "[x"
    "[3[4]]"
    (bytes 91 255 93)
    "[1:2]"
    "[,]"
    "[-]"
    "[   , \"\"]"
    "[\"a\",\xa;4\xa;,1,"
    "[1,]"
    "[1,,]"
    "[\"\xb;a\"\\f]"
    "[*]"
    "[\"\""
    "[1,"
    "[1,\xa;1\xa;,1"
    "[{}"
    "fxyz\xa;"
    "txyz\xa;"
    "[fals]"
    "[nul]"
    "[tru]"
    "123\x0;"
    "nxyz\xa;"
    "[++1234]"
    "[+1]"
    "[+Inf]"
    "[-01]"
    "[-1.0.]"
    "[-2.]"
    "[-NaN]"
    "[.-1]"
    "[.2e-3]"
    "[0.1.2]"
    "[0.3e+]"
    "[0.3e]"
    "[0.e1]"
    "[0E+]"
    "[0E]"
    "[0e+]"
    "[0e]"
    "[1.0e+]"
    "[1.0e-]"
    "[1.0e]"
    "[1 000.0]"
    "[1eE2]"
    "[2.e+3]"
    "[2.e-3]"
    "[2.e3]"
    "[9.e+]"
    "[Inf]"
    "[NaN]"
    (bytes 91 239 188 145 93)
    "[1+2]"
    "[0x1]"
    "[0x42]"
    "[Infinity]"
    "[0e+-1]"
    "[-123.123foo]"
    (bytes 91 49 50 51 229 93)
    (bytes 91 49 101 49 229 93)
    (bytes 91 48 229 93 10)
    "[-Infinity]"
    "[-foo]"
    "[- 1]"
    "[-012]"
    "[-.123]"
    "[-1x]"
    "[1ea]"
    (bytes 91 49 101 229 93)
    "[1.]"
    "[.123]"
    "[1.2a-3]"
    "[1.8011670033376514H-308]"
    "[012]"
    "[\"x\", truth]"
    "{[: \"x\"}\xa;"
    "{\"x\", null}"
    "{\"x\"::\"b\"}"
    (bytes 123 240 159 135 168 240 159 135 173 125)
    "{\"a\":\"a\" 123}"
    "{key: 'value'}"
    (bytes 123 34 185 34 58 34 48 34 44 125)
    "{\"a\" b}"
    "{:\"b\"}"
    "{\"a\" \"b\"}"
    "{\"a\":"
    "{\"a\""
    "{1:1}"
    "{9999E9999:1}"
    "{null:null,null:null}"
    "{\"id\":0,,,,,}"
    "{'a':0}"
    "{\"id\":0,}"
    "{\"a\":\"b\",,\"c\":\"d\"}"
    "{a: \"b\"}"
    "{\"a\":\"a"
    "{ \"foo\" : \"bar\", \"a\" }"
    "[\"\\uD800\\\"]"
    "[\"\\uD800\\u\"]"
    "[\"\\uD800\\u1\"]"
    "[\"\\uD800\\u1x\"]"
    (bytes 91 195 169 93)
    "[\"\\\x0;\"]"
    "[\"\\x00\"]"
    "[\"\\\\\\\"]"
    "[\"\\\x9;\"]"
    (bytes 91 34 92 240 159 140 128 34 93)
    "[\"\\\"]"
    "[\"\\u00A\"]"
    "[\"\\uD834\\uDd\"]"
    "[\"\\uD800\\uD800\\x\"]"
    (bytes 91 34 92 117 229 34 93)
    "[\"\\a\"]"
    "[\"\\uqqqq\"]"
    (bytes 91 34 92 229 34 93)
    "[\\u0020\"asd\"]"
    "[\\n]"
    "\""
    "['single quote']"
    "abc"
    "[\"\\"
    "[\"a\x0;a\"]"
    "[\"new\xa;line\"]"
    "[\"\x9;\"]"
    "\"\\UA66D\""
    (bytes 91 226 129 160 93)
    "<.>"
    "[<null>]"
    "[\"asd]"
    (bytes 97 195 165)
    "[True]"
    "{\"x\": true,"
    "]"
    (bytes 239 187 123 125)
    (bytes 229)
    "["
    "[\x0;]"
    "2@"
    "{\"\":"
    "{\"a\":/*comment*/\"b\"}"
    "['"
    "[,"
    "[{"
    "[\"a"
    "[\"a\""
    "{"
    "{]"
    "{,"
    "{["
    "{\"a"
    "{'a'"
    "[\"\\{[\"\\{[\"\\{[\"\\{"
    (bytes 233)
    "*"
    "[\\u000A\"\"]"
    "[1"
    "[ false, nul"
    "[ true, fals"
    "[ false, tru"
    "{\"asd\":\"asd\""
    (bytes 195 165)
    (bytes 91 226 129 160 93)
    "[\xc;]"
    "\"\\uD834\\" "\"\\uD834" "\"\\u+123\"" "\"\\u12\"" "\"a\x1f;b\"" "nul" "nulL" "-" "-a" "1e" "1." "01"
    "{\"a\"" "{\"a\":" "{\"a\":1" "{\"a\":1," "{\"a\":1,}"))

(test-group "numbers"
  ;; an integer that is not a fixnum is exact if the build can have it
  (test #t (let ((n (read-text "123456789012345678")))
             (cond-expand
               (full-numeric-tower
                (equal? n (+ (* 123456789 (expt 10 9)) 12345678)))
               (else (= n 123456789012345678.0)))))
  (test "-123456789012.0" (write-text (- (read-text "123456789012.0"))))
  (test #t (= 536870912.0 (read-text "536870912")))
  (test '#(1.5 2 -3) (read-text "[1.5,2,-3]"))
  (test "[0.5,-2.0,100,1e100]" (write-text '#(0.5 -2.0 100 1e100)))
  (test 'json-error (catch (write-text +inf.0)))
  (test 'json-error (catch (write-text -inf.0)))
  (test 'json-error (catch (write-text +nan.0)))
  (cond-expand
    (ratios (test 'json-error (catch (write-text (/ 1 2)))))
    (else (test "0.5" (write-text (/ 1 2)))))
  (cond-expand
    (exact-complex
     (test 'json-error (catch (write-text (string->number "1+2i")))))
    (else)))

(test-group "json-generator"
  (test '(42) (events "42 101 1337"))
  (test '(array-start 42 array-end) (events "[42] 101 1337"))
  (test '(object-start "a" array-start 1 array-start array-end array-end "b"
          object-start object-end "null" null object-end)
    (events "{\"a\":[1,[]],\"b\":{},\"null\":null}"))
  (test '() (events ""))
  (test '() (events " \n"))
  (let ((next (json-generator (open-input-string "1"))))
    (test 1 (next))
    (test #t (eof-object? (next)))
    (test #t (eof-object? (next))))
  ;; events come before the text that follows is read
  (let* ((port (open-input-string "[1,2,x"))
         (next (json-generator port)))
    (test '(array-start 1 2) (let* ((a (next)) (b (next)) (c (next))) (list a b c)))
    (test 'json-error (catch (next))))
  ;; what comes after a value stays in the port
  (let ((port (open-input-string "1[2]\"3\"{}4 5")))
    (test 'json-error (catch (json-read port)))
    (test '#(2) (json-read port))
    (test "3" (json-read port))
    (test '() (json-read port))
    (test 4 (json-read port))
    (test #\space (read-char port)))
  (test #t (parameterize ((current-input-port (open-input-string "[true]")))
             (equal? '#(#t) (json-read))))
  (test-error (json-generator "[]")))

(test-group "limits"
  (test 'json-error
    (catch (parameterize ((json-number-of-character-limit 1)) (read-text "3.14159"))))
  (test '#(1)
    (parameterize ((json-number-of-character-limit 3)) (read-text "[1] ")))
  (test 'json-error
    (catch (parameterize ((json-number-of-character-limit 2)) (read-text "[1]"))))
  (test 'json-error
    (catch (parameterize ((json-nesting-depth-limit 1)) (read-text "[[3.14159]]"))))
  (test '#(3)
    (parameterize ((json-nesting-depth-limit 1)) (read-text "[3]")))
  ;; the depth counts, not the number of structures
  (test '#(#() () #(#()))
    (parameterize ((json-nesting-depth-limit 3)) (read-text "[[],{},[[]]]")))
  (test 'json-error
    (catch (parameterize ((json-nesting-depth-limit 2)) (read-text "[[],{},[[]]]"))))
  (test 'json-error
    (catch (parameterize ((json-nesting-depth-limit 1000))
             (read-text (make-string 100000 #\[)))))
  (test 20000
    (let loop ((v (read-text (string-append (make-string 20000 #\[) (make-string 20000 #\]))))
               (n 1))
      (if (equal? v '#()) n (loop (vector-ref v 0) (+ n 1))))))

(test-group "json-fold"
  (define (count-objects str)
    (json-fold (lambda (obj seed) (if (number? obj) (+ obj seed) seed))
               (lambda (seed) 0)
               values
               (lambda (seed) 0)
               (lambda (seed) (+ seed 1000))
               0
               (open-input-string str)))
  (test 5 (count-objects "5"))
  (test 0 (count-objects ""))
  (test 6 (count-objects "[1,2,3] 4"))
  (test 1013 (count-objects "{\"a\":[1,2],\"b\":10}"))
  (test '(#(1 2) done)
    (json-fold (lambda (obj seed) (if (eq? seed 'root) (list obj 'done) (cons obj seed)))
               (lambda (seed) '())
               (lambda (seed) (list->vector (reverse seed)))
               (lambda (seed) '())
               reverse
               'root
               (char-generator "[1,2]"))))

(test-group "sequences of texts"
  (test '(1 2 3)
    (generator->list (json-lines-read (open-input-string "1\n2\n3\n"))))
  (test '(#(1) #(2) ((a . 3)))
    (generator->list (json-lines-read (open-input-string "[1]\r\n[2]\r\n{\"a\":3}"))))
  (test '(1 #(2) 3)
    (generator->list (json-lines-read (char-generator "1\n[2]\n3"))))
  (test '(#(1) ((a . 2)) 3)
    (generator->list (json-sequence-read (open-input-string "\x1e;[1]\n\x1e;{\"a\":2}\n\x1e;3\n"))))
  (test '(#(1) 3)
    (generator->list (json-sequence-read (char-generator "\x1e;[1]\n\x1e;\x1e;3\n"))))
  ;; texts that cannot be read are skipped, up to the next separator
  (test '(1 5)
    (generator->list (json-sequence-read
      (open-input-string "\x1e;1\n\x1e;{\"a\": [2, 3}\n\x1e;{\"a\": \x1e;[4\n\x1e;5\n\x1e;6 7\n\x1e;\"8"))))
  (test '() (generator->list (json-sequence-read (open-input-string "")))))

(test-group "json-accumulator"
  (define (write-events . l)
    (let ((port (open-output-string)))
      (for-each (json-accumulator port) l)
      (get-output-string port)))
  (test "[1,[],{},\"a\",null,true,false]"
    (write-events 'array-start 1 'array-start 'array-end 'object-start 'object-end
                  "a" 'null #t #f 'array-end))
  (test "{\"a\":1,\"b\":{\"c\":[]}}"
    (write-events 'object-start "a" 1 "b" 'object-start "c" 'array-start 'array-end
                  'object-end 'object-end))
  (test "1" (write-events 1 (eof-object)))
  (test "{\"a\":[1,{\"b\":null}]}"
    (apply write-events (events " {\"a\" : [ 1, { \"b\" : null } ] } ")))
  (test '(json-error json-error json-error json-error json-error json-error
          json-error json-error json-error json-error json-error)
    (map (lambda (l) (catch (apply write-events l)))
         (list '(1 2) '(array-end) '(object-start 1) '(object-start "a" object-end)
               '(array-start object-end) '(object-start array-end) '(foo)
               '(array-start foo) '(array-start #\a) (list 'array-start (eof-object))
               '((json-value . 1)))))
  ;; an accumulator of characters and strings
  (let* ((port (open-output-string))
         (acc (json-accumulator (lambda (x) (display x port)))))
    (for-each acc '(object-start "a\n" 1.5 object-end))
    (test "{\"a\\n\":1.5}" (get-output-string port)))
  (test-error (json-accumulator "a")))

(test-group "json-write"
  (test "[1,[true,false,null],{},{\"a\":{\"b\":[]}}]"
    (write-text '#(1 #(#t #f null) () ((a . ((b . #())))))))
  (test "\"\\\"\\\\/\\b\\f\\n\\r\\t\\u0001\\u001f\x7f;\""
    (write-text "\"\\/\b\xc;\n\r\t\x1;\x1f;\x7f;"))
  (test "{\"\\u0000\":1}" (write-text (list (cons (string->symbol "\x0;") 1))))
  (let ((str (bytes #xc3 #xa9 #xf0 #x9d #x84 #x9e)))
    (test (string-append "\"" str "\"") (write-text str)))
  (test-output "[1]" (json-write '#(1)))
  (test "[1]" (let ((port (open-output-string)))
                (json-write '#(1) (lambda (x) (display x port)))
                (get-output-string port)))
  (test '(json-error json-error json-error json-error json-error json-error json-error json-error)
    (map (lambda (obj) (catch (write-text obj)))
         (list 'foo #\a '(1 2) '(("a" . 1)) '((a . 1) . b) '#(1 foo) '((a . foo)) (eof-object))))
  ;; nothing is written for an object that has no representation
  (test "" (let ((port (open-output-string)))
             (catch (json-write '#(1 2 foo) port))
             (get-output-string port))))

(test-group "errors"
  (test #t (json-null? 'null))
  (test #f (json-null? '()))
  (test #f (json-error? 'null))
  (test #t (guard (ex ((json-error? ex) (string? (json-error-reason ex))))
             (read-text "[1"))))

(test-end)
