;;; SRFI 233: INI files
;;;
;;; Copyright (C) 2022 John Cowan, Arvydas Silanskas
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
;;; Adapted from the sample implementation by Arvydas Silanskas. [cco]
;;;
;;; The sample differs from the published text, which is what this library
;;; follows:
;;;   - the section before the first section line is #f, not ||;
;;;   - a line with no separator is a key whose value is #f, not a value with no key;
;;;   - a comment runs from its delimiter to the end of the line wherever it starts;
;;;   - whitespace is spaces and tabs, not spaces alone.

(define-library (srfi 233)
  (import (scheme base) (scheme case-lambda) (scheme write))
  (export make-ini-file-generator make-ini-file-accumulator)

(begin

(define make-ini-file-accumulator
  (case-lambda
    ((port) (make-accumulator port #\= #\;))
    ((port key-value-sep) (make-accumulator port key-value-sep #\;))
    ((port key-value-sep comment-delim)
     (make-accumulator port key-value-sep comment-delim))))

(define (make-accumulator port key-value-sep comment-delim)
  (define current-section #f)

  (define (write-comment str)
    (write-char comment-delim port)
    (write-char #\space port)
    (write-string str port)
    (newline port))

  (define (write-section section)
    (unless section ; the format has no line that leaves a section
      (error "section-less data has to come before all sections"))
    (write-char #\[ port)
    (display section port)
    (write-char #\] port)
    (newline port))

  (define (write-data section key value)
    (unless (eq? section current-section)
      (write-section section)
      (set! current-section section))
    (display key port)
    (when value
      (write-char key-value-sep port)
      (write-string value port))
    (newline port))

  (define (data? arg)
    (and (list? arg)
         (= 3 (length arg))
         (or (not (car arg)) (symbol? (car arg)))
         (symbol? (cadr arg))
         (or (not (list-ref arg 2)) (string? (list-ref arg 2)))))

  (lambda (arg)
    (cond
      ((eof-object? arg) arg)
      ((string? arg) (write-comment arg))
      ((data? arg) (apply write-data arg))
      (else (error "unexpected input for an INI file accumulator" arg)))))

(define make-ini-file-generator
  (case-lambda
    ((port) (make-generator port #\= #\;))
    ((port key-value-sep) (make-generator port key-value-sep #\;))
    ((port key-value-sep comment-delim)
     (make-generator port key-value-sep comment-delim))))

(define (make-generator port key-value-sep comment-delim)
  (define current-section #f)
  (define eof #f)

  ;; a line can keep the return of a two-character line ending
  (define (space? char)
    (or (char=? char #\space) (char=? char #\tab) (char=? char #\return)))

  ;; the part of str between start and end without the whitespace around it
  (define (trim str start end)
    (let loop ((start start) (end end))
      (cond ((= start end) "")
            ((space? (string-ref str start)) (loop (+ start 1) end))
            ((space? (string-ref str (- end 1))) (loop start (- end 1)))
            (else (substring str start end)))))

  ;; index of the first char in str, or #f
  (define (index str char)
    (let ((len (string-length str)))
      (let loop ((i 0))
        (cond ((= i len) #f)
              ((char=? (string-ref str i) char) i)
              (else (loop (+ i 1)))))))

  (define (section? line)
    (let ((len (string-length line)))
      (and (>= len 2)
           (char=? (string-ref line 0) #\[)
           (char=? (string-ref line (- len 1)) #\]))))

  (define (parse line)
    (let ((pos (index line key-value-sep)))
      (if pos
          (list current-section
                (string->symbol (trim line 0 pos))
                (trim line (+ pos 1) (string-length line)))
          (list current-section (string->symbol line) #f))))

  (lambda ()
    (let loop ()
      (let ((line (or eof (read-line port))))
        (if (eof-object? line)
            (begin (set! eof line) line)
            (let ((line (trim line 0 (or (index line comment-delim)
                                         (string-length line)))))
              (cond ((string=? line "") (loop))
                    ((section? line)
                     (set! current-section
                       (string->symbol
                         (substring line 1 (- (string-length line) 1))))
                     (loop))
                    (else (parse line)))))))))

))
