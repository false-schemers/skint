;;; SRFI 207: String-notated bytevectors
;;;
;;; Copyright (C) 2020 Wolfgang Corcoran-Mathe
;;;
;;; Permission is hereby granted, free of charge, to any person obtaining a
;;; copy of this software and associated documentation files (the
;;; "Software"), to deal in the Software without restriction, including
;;; without limitation the rights to use, copy, modify, merge, publish,
;;; distribute, sublicense, and/or sell copies of the Software, and to
;;; permit persons to whom the Software is furnished to do so, subject to
;;; the following conditions:
;;;
;;; The above copyright notice and this permission notice shall be included
;;; in all copies or substantial portions of the Software.
;;;
;;; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
;;; OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
;;; MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
;;; IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY
;;; CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,
;;; TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE
;;; SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
;;;
;;; Adapted from the sample implementation by Wolfgang Corcoran-Mathe; the
;;; base64 and textual I/O parts are written anew. [cco]
;;;
;;; The #u8"..." notation is not read by the Scheme reader of SKINT (neither
;;; does the sample provide it); read-textual-bytestring reads it from a port.
;;;
;;; The sample differs from the published text, which is what this library
;;; follows:
;;;   - \x escapes can have any number of leading zeros;
;;;   - bytestring-split drops one delimiter from the end the grammar names,
;;;     not all of them;
;;;   - bytestring->list gives the byte 127 as a character;
;;;   - hexadecimal strings are made of digits: "+1" is not one;
;;;   - base64 strings that end in a lone digit, or have digits after the
;;;     padding, are not in base64 format.

(define-library (srfi 207)
  (import (scheme base)
          (scheme case-lambda)
          (only (scheme char) char-whitespace?))
  (export bytestring bytevector->hex-string bytestring->list
          make-bytestring make-bytestring!
          hex-string->bytevector bytevector->base64 base64->bytevector
          make-bytestring-generator
          bytestring-pad bytestring-pad-right bytestring-trim
          bytestring-trim-right bytestring-trim-both bytestring-replace
          bytestring-index bytestring-index-right bytestring-break
          bytestring-span
          bytestring>? bytestring<? bytestring<=? bytestring>=?
          bytestring-error? bytestring-error-message bytestring-error-irritants
          bytestring-join bytestring-split
          read-textual-bytestring write-textual-bytestring
          write-binary-bytestring)

(begin

;;;; Errors

(define-record-type <bytestring-error>
  (raw-bytestring-error message irritants)
  bytestring-error?
  (message bytestring-error-message)
  (irritants bytestring-error-irritants))

(define (bytestring-error message . irritants)
  (raise (raw-bytestring-error message irritants)))

;;;; Utility

(define (byte? obj)
  (and (number? obj) (exact-integer? obj) (<= 0 obj 255)))

(define (check-argument ok? msg . irritants)
  (unless ok? (apply error msg irritants)))

;; the range start .. end has to be in bv
(define (check-range bv start end)
  (check-argument (<= 0 start end (bytevector-length bv)) "invalid range" start end))

(define (ascii-char? obj)
  (and (char? obj) (char<=? obj #\delete)))

(define (ascii-string? obj)
  (and (string? obj)
       (let ((len (string-length obj)))
         (let loop ((i 0))
           (or (= i len)
               (and (ascii-char? (string-ref obj i)) (loop (+ i 1))))))))

(define (segment? obj)
  (or (bytevector? obj) (byte? obj) (ascii-char? obj) (ascii-string? obj)))

(define (check-segments objs)
  (for-each (lambda (obj)
              (unless (segment? obj)
                (bytestring-error "invalid bytestring element" obj)))
            objs))

(define (write-segment obj port)
  (cond ((char? obj) (write-u8 (char->integer obj) port))
        ((bytevector? obj) (write-bytevector obj port))
        ((string? obj)
         (string-for-each (lambda (c) (write-u8 (char->integer c) port)) obj))
        (else (write-u8 obj port))))

(define (char-or-u8->u8 obj)
  (check-argument (or (ascii-char? obj) (byte? obj))
                  "not a byte or an ASCII character" obj)
  (if (char? obj) (char->integer obj) obj))

(define (negate pred)
  (lambda (obj) (not (pred obj))))

;; value of a hexadecimal digit, or #f
(define (hex-digit c)
  (cond ((not (char? c)) #f)
        ((char<=? #\0 c #\9) (- (char->integer c) 48))
        ((char<=? #\a c #\f) (- (char->integer c) 87))
        ((char<=? #\A c #\F) (- (char->integer c) 55))
        (else #f)))

;;;; Constructors

(define (make-bytestring lis)
  (check-segments lis)
  (let ((out (open-output-bytevector)))
    (for-each (lambda (obj) (write-segment obj out)) lis)
    (get-output-bytevector out)))

(define (make-bytestring! bvec at lis)
  (check-argument (bytevector? bvec) "not a bytevector" bvec)
  (bytevector-copy! bvec at (make-bytestring lis)))

(define (bytestring . args) (make-bytestring args))

;;;; Conversion

(define (bytevector->hex-string bv)
  (let* ((len (bytevector-length bv)) (str (make-string (* 2 len))))
    (define (digit n) (string-ref "0123456789abcdef" n))
    (let loop ((i 0))
      (if (= i len)
          str
          (let ((b (bytevector-u8-ref bv i)))
            (string-set! str (* 2 i) (digit (quotient b 16)))
            (string-set! str (+ (* 2 i) 1) (digit (remainder b 16)))
            (loop (+ i 1)))))))

(define (hex-string->bytevector str)
  (let ((len (string-length str)))
    (unless (even? len)
      (bytestring-error "incomplete hexadecimal string" str))
    (let ((bv (make-bytevector (quotient len 2))))
      (let loop ((i 0))
        (if (= i len)
            bv
            (let ((hi (hex-digit (string-ref str i)))
                  (lo (hex-digit (string-ref str (+ i 1)))))
              (unless (and hi lo)
                (bytestring-error "invalid hexadecimal sequence"
                                  (substring str i (+ i 2))))
              (bytevector-u8-set! bv (quotient i 2) (+ (* 16 hi) lo))
              (loop (+ i 2))))))))

(define base64-digits
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")

(define (check-digits digits)
  (check-argument (and (string? digits) (= (string-length digits) 2))
          "two-character string expected" digits))

(define bytevector->base64
  (case-lambda
    ((bv) (bytevector->base64 bv "+/"))
    ((bv digits)
     (check-digits digits)
     (let* ((len (bytevector-length bv))
            (str (make-string (* 4 (quotient (+ len 2) 3)) #\=)))
       (define (digit n)
         (if (< n 62) (string-ref base64-digits n) (string-ref digits (- n 62))))
       (define (byte i)
         (if (< i len) (bytevector-u8-ref bv i) 0))
       (let loop ((i 0) (j 0))
         (when (< i len)
           (let ((b1 (byte i)) (b2 (byte (+ i 1))) (b3 (byte (+ i 2))))
             (string-set! str j (digit (quotient b1 4)))
             (string-set! str (+ j 1)
                          (digit (+ (* 16 (remainder b1 4)) (quotient b2 16))))
             (when (< (+ i 1) len)
               (string-set! str (+ j 2)
                            (digit (+ (* 4 (remainder b2 16)) (quotient b3 64)))))
             (when (< (+ i 2) len)
               (string-set! str (+ j 3) (digit (remainder b3 64))))
             (loop (+ i 3) (+ j 4)))))
       str))))

(define base64->bytevector
  (case-lambda
    ((str) (base64->bytevector str "+/"))
    ((str digits)
     (check-digits digits)
     (let ((len (string-length str)) (out (open-output-bytevector)))
       (define (fail) (bytestring-error "string is not in base64 format" str))
       (define (digit c)
         (cond ((char=? c (string-ref digits 0)) 62)
               ((char=? c (string-ref digits 1)) 63)
               ((char<=? #\A c #\Z) (- (char->integer c) 65))
               ((char<=? #\a c #\z) (- (char->integer c) 71))
               ((char<=? #\0 c #\9) (+ (char->integer c) 4))
               (else #f)))
       ;; n digits of an unfinished group of four are in acc
       (define (flush n acc)
         (case n
           ((0) #t)
           ((1) (fail))
           ((2) (write-u8 (quotient acc 16) out))
           ((3) (write-u8 (quotient acc 1024) out)
                (write-u8 (remainder (quotient acc 4) 256) out)))
         (get-output-bytevector out))
       (define (skip-padding i left)
         (when (< i len)
           (let ((c (string-ref str i)))
             (cond ((char-whitespace? c) (skip-padding (+ i 1) left))
                   ((and (char=? c #\=) (> left 0)) (skip-padding (+ i 1) (- left 1)))
                   (else (fail))))))
       (let loop ((i 0) (n 0) (acc 0))
         (if (= i len)
             (flush n acc)
             (let ((c (string-ref str i)))
               (cond ((digit c) =>
                      (lambda (d)
                        (let ((acc (+ (* acc 64) d)))
                          (if (< n 3)
                              (loop (+ i 1) (+ n 1) acc)
                              (begin
                                (write-u8 (quotient acc 65536) out)
                                (write-u8 (remainder (quotient acc 256) 256) out)
                                (write-u8 (remainder acc 256) out)
                                (loop (+ i 1) 0 0))))))
                     ((char=? c #\=) (skip-padding i 2) (flush n acc))
                     ((char-whitespace? c) (loop (+ i 1) n acc))
                     (else (fail))))))))))

(define bytestring->list
  (case-lambda
    ((bv) (bytestring->list bv 0 (bytevector-length bv)))
    ((bv start) (bytestring->list bv start (bytevector-length bv)))
    ((bv start end)
     (check-range bv start end)
     (let loop ((i end) (res '()))
       (if (= i start)
           res
           (let ((b (bytevector-u8-ref bv (- i 1))))
             (loop (- i 1)
                   (cons (if (<= 32 b 127) (integer->char b) b) res))))))))

(define (make-bytestring-generator . objs)
  (check-segments objs)
  ;; i is an index into the first object, if it is a bytevector or a string
  (let ((objs objs) (i 0))
    (define (next-object!)
      (set! objs (cdr objs))
      (set! i 0))
    (define (element len get)
      (if (= i len)
          (begin (next-object!) (next))
          (let ((b (get (car objs) i)))
            (set! i (+ i 1))
            b)))
    (define (next)
      (if (null? objs)
          (eof-object)
          (let ((obj (car objs)))
            (cond ((bytevector? obj)
                   (element (bytevector-length obj) bytevector-u8-ref))
                  ((string? obj)
                   (element (string-length obj)
                            (lambda (s i) (char->integer (string-ref s i)))))
                  (else
                   (next-object!)
                   (char-or-u8->u8 obj))))))
    next))

;;;; Selection

(define (pad bv len char-or-u8 right?)
  (let ((pad-len (- len (bytevector-length bv)))
        (pad-byte (char-or-u8->u8 char-or-u8)))
    (if (<= pad-len 0)
        (bytevector-copy bv)
        (let ((padded (make-bytevector len pad-byte)))
          (bytevector-copy! padded (if right? 0 pad-len) bv)
          padded))))

(define (bytestring-pad bv len char-or-u8)
  (pad bv len char-or-u8 #f))

(define (bytestring-pad-right bv len char-or-u8)
  (pad bv len char-or-u8 #t))

(define (bytestring-trim bv pred)
  (let ((start (bytestring-index bv (negate pred))))
    (if start (bytevector-copy bv start) (bytevector))))

(define (bytestring-trim-right bv pred)
  (let ((last (bytestring-index-right bv (negate pred))))
    (if last (bytevector-copy bv 0 (+ last 1)) (bytevector))))

(define (bytestring-trim-both bv pred)
  (let ((start (bytestring-index bv (negate pred))))
    (if start
        (bytevector-copy bv start
                         (+ (bytestring-index-right bv (negate pred)) 1))
        (bytevector))))

;;;; Replacement

(define bytestring-replace
  (case-lambda
    ((bv1 bv2 start1 end1)
     (bytestring-replace bv1 bv2 start1 end1 0 (bytevector-length bv2)))
    ((bv1 bv2 start1 end1 start2 end2)
     (check-range bv1 start1 end1)
     (check-range bv2 start2 end2)
     (let* ((len1 (bytevector-length bv1))
            (sub-len (- end2 start2))
            (res (make-bytevector (+ (- len1 (- end1 start1)) sub-len))))
       (bytevector-copy! res 0 bv1 0 start1)
       (bytevector-copy! res start1 bv2 start2 end2)
       (bytevector-copy! res (+ start1 sub-len) bv1 end1 len1)
       res))))

;;;; Comparison

;; negative, zero or positive, as bv1 is less than, equal to or greater than bv2
(define (compare bv1 bv2)
  (let* ((len1 (bytevector-length bv1))
         (len2 (bytevector-length bv2))
         (end (min len1 len2)))
    (let loop ((i 0))
      (if (= i end)
          (- len1 len2)
          (let ((d (- (bytevector-u8-ref bv1 i) (bytevector-u8-ref bv2 i))))
            (if (zero? d) (loop (+ i 1)) d))))))

(define (bytestring<? bv1 bv2) (< (compare bv1 bv2) 0))
(define (bytestring>? bv1 bv2) (> (compare bv1 bv2) 0))
(define (bytestring<=? bv1 bv2) (<= (compare bv1 bv2) 0))
(define (bytestring>=? bv1 bv2) (>= (compare bv1 bv2) 0))

;;;; Searching

(define bytestring-index
  (case-lambda
    ((bv pred) (bytestring-index bv pred 0 (bytevector-length bv)))
    ((bv pred start) (bytestring-index bv pred start (bytevector-length bv)))
    ((bv pred start end)
     (check-range bv start end)
     (let loop ((i start))
       (and (< i end)
            (if (pred (bytevector-u8-ref bv i)) i (loop (+ i 1))))))))

(define bytestring-index-right
  (case-lambda
    ((bv pred) (bytestring-index-right bv pred 0 (bytevector-length bv)))
    ((bv pred start)
     (bytestring-index-right bv pred start (bytevector-length bv)))
    ((bv pred start end)
     (check-range bv start end)
     (let loop ((i (- end 1)))
       (and (>= i start)
            (if (pred (bytevector-u8-ref bv i)) i (loop (- i 1))))))))

(define (bytestring-break bv pred)
  (let ((end (or (bytestring-index bv pred) (bytevector-length bv))))
    (values (bytevector-copy bv 0 end) (bytevector-copy bv end))))

(define (bytestring-span bv pred)
  (bytestring-break bv (negate pred)))

;;;; Joining and splitting

(define (check-grammar grammar)
  (unless (memq grammar '(infix strict-infix prefix suffix))
    (bytestring-error "invalid grammar" grammar)))

(define bytestring-join
  (case-lambda
    ((bvs delimiter) (bytestring-join bvs delimiter 'infix))
    ((bvs delimiter grammar)
     (check-grammar grammar)
     (let ((delimiter (bytestring delimiter)) (out (open-output-bytevector)))
       (when (and (null? bvs) (eq? grammar 'strict-infix))
         (bytestring-error "empty list with strict-infix grammar"))
       (let loop ((bvs bvs) (before? (eq? grammar 'prefix)))
         (when (pair? bvs)
           (when before? (write-bytevector delimiter out))
           (write-bytevector (car bvs) out)
           (when (eq? grammar 'suffix) (write-bytevector delimiter out))
           (loop (cdr bvs) (not (eq? grammar 'suffix)))))
       (get-output-bytevector out)))))

(define bytestring-split
  (case-lambda
    ((bv delimiter) (bytestring-split bv delimiter 'infix))
    ((bv delimiter grammar)
     (check-grammar grammar)
     (let* ((byte (char-or-u8->u8 delimiter))
            (delimiter? (lambda (b) (= b byte)))
            (len (bytevector-length bv)))
       (define (delimiter-at? i) (delimiter? (bytevector-u8-ref bv i)))
       (if (zero? len)
           '()
           (let ((start (if (and (eq? grammar 'prefix) (delimiter-at? 0)) 1 0)))
             (let loop ((end (if (and (eq? grammar 'suffix)
                                      (delimiter-at? (- len 1)))
                                 (- len 1)
                                 len))
                        (res '()))
               (let ((i (bytestring-index-right bv delimiter? start end)))
                 (if i
                     (loop i (cons (bytevector-copy bv (+ i 1) end) res))
                     (cons (bytevector-copy bv start end) res))))))))))

;;;; Input and output

(define read-textual-bytestring
  (case-lambda
    ((prefix) (read-textual-bytestring prefix (current-input-port)))
    ((prefix in)
     (when prefix
       (expect #\# in)
       (expect #\u in)
       (expect #\8 in))
     (expect #\" in)
     (let ((out (open-output-bytevector)))
       (let loop ()
         (let ((c (next-char in)))
           (cond ((char=? c #\") (get-output-bytevector out))
                 ((char=? c #\\)
                  (let ((b (read-escape in)))
                    (when b (write-u8 b out))
                    (loop)))
                 ((char<=? #\space c #\~)
                  (write-u8 (char->integer c) out)
                  (loop))
                 (else (bytestring-error "invalid character" c)))))))))

(define (next-char in)
  (let ((c (read-char in)))
    (when (eof-object? c) (bytestring-error "unexpected end of file"))
    c))

(define (expect char in)
  (let ((c (next-char in)))
    (unless (char=? c char)
      (bytestring-error "unexpected character" c))))

;; the byte an escape sequence stands for, or #f for an escaped line ending
(define (read-escape in)
  (let ((c (next-char in)))
    (case c
      ((#\a) 7)
      ((#\b) 8)
      ((#\t) 9)
      ((#\n) 10)
      ((#\r) 13)
      ((#\") 34)
      ((#\\) 92)
      ((#\|) 124)
      ((#\x) (read-hex-escape in))
      ((#\space #\tab)
       (skip-blanks in)
       (read-line-ending (next-char in) in))
      (else (read-line-ending c in)))))

(define (read-hex-escape in)
  (let loop ((c (next-char in)) (n #f))
    (cond ((and n (char=? c #\;)) n)
          ((hex-digit c) =>
           (lambda (d)
             (let ((n (+ (* 16 (or n 0)) d)))
               (if (< n 256)
                   (loop (next-char in) n)
                   (bytestring-error "hexadecimal escape is too big")))))
          (else (bytestring-error "invalid hexadecimal escape" c)))))

(define (read-line-ending c in)
  (case c
    ((#\newline) #f)
    ((#\return) (when (eqv? (peek-char in) #\newline) (read-char in)))
    (else (bytestring-error "invalid escape sequence" c)))
  (skip-blanks in)
  #f)

(define (skip-blanks in)
  (when (memv (peek-char in) '(#\space #\tab))
    (read-char in)
    (skip-blanks in)))

(define mnemonics
  '((7 . #\a) (8 . #\b) (9 . #\t) (10 . #\n) (13 . #\r)
    (34 . #\") (92 . #\\) (124 . #\|)))

(define write-textual-bytestring
  (case-lambda
    ((bv) (write-textual-bytestring bv (current-output-port)))
    ((bv port)
     (let ((len (bytevector-length bv)))
       (write-string "#u8\"" port)
       (let loop ((i 0))
         (when (< i len)
           (let ((b (bytevector-u8-ref bv i)))
             (cond ((assv b mnemonics) =>
                    (lambda (p)
                      (write-char #\\ port)
                      (write-char (cdr p) port)))
                   ((<= 32 b 126) (write-char (integer->char b) port))
                   (else
                    (write-string "\\x" port)
                    (write-string (number->string b 16) port)
                    (write-char #\; port))))
           (loop (+ i 1))))
       (write-char #\" port)))))

(define (write-binary-bytestring port . args)
  (check-segments args)
  (for-each (lambda (obj) (write-segment obj port)) args))

))
