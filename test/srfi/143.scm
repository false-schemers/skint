(import (srfi 143))
(include "test.scm")

(test-begin "srfi-143")

(test (- fx-width 1) (fxlength fx-least))
(test (- fx-width 1) (fxlength fx-greatest))
(test 0 (fxlength  0))
(test 1 (fxlength  1))
(test 0 (fxlength -1))
(test 3 (fxlength  7))
(test 3 (fxlength -7))
(test 4 (fxlength  8))
(test 3 (fxlength -8))

;[esl] tests, specifically generated to check current (30-bit) carry ops
(when (= fx-width 30)
(test-values (values 536870909 1) (fx+/carry 536870911 536870911 536870911))
(test-values (values -536870912 -1) (fx+/carry -536870912 -536870912 -536870912))
(test-values (values 536870870 -1) (fx+/carry -536870911 -42 -1))
(test-values (values 536870872 -1) (fx+/carry -42 -536870911 1))
(test-values (values -536870910 0) (fx+/carry 1 -536870912 1))
(test-values (values 536870828 -1) (fx+/carry -42 -536870912 -42))
(test-values (values 268435456 -1) (fx+/carry -268435456 0 -536870912))
(test-values (values 0 0) (fx+/carry 0 0 0))
(test-values (values 536870909 0) (fx+/carry 268435455 536870910 -268435456))
(test-values (values -268435497 0) (fx+/carry -268435456 -42 1))
(test-values (values 44 0) (fx+/carry 1 42 1))
(test-values (values 1 0) (fx+/carry 0 1 0))
(test-values (values 0 -1) (fx+/carry -536870911 -536870912 -1))
(test-values (values -46 1) (fx+/carry 536870910 -42 536870910))
(test-values (values -42 0) (fx+/carry 0 0 -42))
(test-values (values -4 1) (fx+/carry 0 536870910 536870910))
(test-values (values -268435459 1) (fx+/carry 536870911 536870910 -268435456))
(test-values (values -42 0) (fx+/carry -42 0 0))
(test-values (values -43 0) (fx+/carry -42 268435455 -268435456))
(test-values (values 536870910 0) (fx+/carry 0 0 536870910))
(test-values (values 268435457 0) (fx+/carry 1 1 268435455))
(test-values (values -536870870 1) (fx+/carry 1 536870911 42))

(test-values (values -536870910 -1) (fx-/carry -536870912 536870911 536870911))
(test-values (values 536870911 1) (fx-/carry 536870911 -536870912 -536870912))
(test-values (values -1 0) (fx-/carry 268435455 1 268435455))
(test-values (values -268435456 0) (fx-/carry -536870912 268435455 -536870911))
(test-values (values 84 0) (fx-/carry 42 -42 0))
(test-values (values 1 0) (fx-/carry 0 -1 0))
(test-values (values -536870911 0) (fx-/carry 536870910 536870910 536870911))
(test-values (values 268435457 0) (fx-/carry 536870911 536870910 -268435456))
(test-values (values 536870869 0) (fx-/carry -42 1 -536870912))
(test-values (values -268435455 0) (fx-/carry 0 536870911 -268435456))
(test-values (values 2 0) (fx-/carry 536870911 -1 536870910))
(test-values (values -268435498 0) (fx-/carry -268435456 0 42))
(test-values (values 1 -1) (fx-/carry -536870912 536870910 1))
(test-values (values -536870911 0) (fx-/carry -536870912 -1 0))
(test-values (values 3 -1) (fx-/carry 1 536870911 536870911))
(test-values (values 2 -1) (fx-/carry 0 536870911 536870911))
(test-values (values 44 0) (fx-/carry 1 -42 -1))
(test-values (values 268435460 -1) (fx-/carry 1 536870910 268435455))
(test-values (values -268435455 0) (fx-/carry 42 42 268435455))
(test-values (values 43 0) (fx-/carry -536870911 -42 -536870912))
(test-values (values -536870912 1) (fx-/carry 268435455 -1 -268435456))
(test-values (values -536870870 0) (fx-/carry -536870912 0 -42))

(test-values (values -536870912 268435456) (fx*/carry 536870911 536870911 536870911))
(test-values (values -536870912 268435456) (fx*/carry -536870912 -536870912 -536870912))
(test-values (values 268435455 0) (fx*/carry -42 0 268435455))
(test-values (values 536870911 67108864) (fx*/carry -268435456 -268435456 536870911))
(test-values (values -3 1) (fx*/carry 536870910 1 536870911))
(test-values (values -268435459 1) (fx*/carry 1 268435455 536870910))
(test-values (values 536870870 268435455) (fx*/carry -536870912 -536870911 -42))
(test-values (values -42 0) (fx*/carry 1 0 -42))
(test-values (values 0 0) (fx*/carry -1 268435455 268435455))
(test-values (values -268435457 1) (fx*/carry -1 -536870912 268435455))
(test-values (values -44 11) (fx*/carry 268435455 42 536870910))
(test-values (values 268435497 0) (fx*/carry 268435455 1 42))
(test-values (values -41 0) (fx*/carry -1 42 1))
(test-values (values 0 0) (fx*/carry 42 0 0))
(test-values (values -536870909 268435455) (fx*/carry 536870910 536870910 536870911))
(test-values (values 41 -21) (fx*/carry -42 536870911 -1))
(test-values (values -1 0) (fx*/carry 0 0 -1))
(test-values (values -536870911 -268435455) (fx*/carry 536870911 -536870912 1))
(test-values (values -2 1) (fx*/carry -1 -536870911 536870911))
(test-values (values 536870868 0) (fx*/carry 536870910 1 -42))
(test-values (values 536870911 268435455) (fx*/carry -536870912 -536870911 -1))
(test-values (values 268435457 -134217728) (fx*/carry -268435456 536870911 1))
)

;;; Copyright (C) John Cowan (2016).  All Rights Reserved.
;;; 
;;; 
;;;   Permission is hereby granted, free of charge, to any person
;;;   obtaining a copy of this software and associated documentation files
;;;   (the "Software"), to deal in the Software without restriction,
;;;   including without limitation the rights to use, copy, modify, merge,
;;;   publish, distribute, sublicense, and/or sell copies of the Software,
;;;   and to permit persons to whom the Software is furnished to do so,
;;;   subject to the following conditions:</p>
;;; 
;;; 
;;;   The above copyright notice and this permission notice shall be
;;;   included in all copies or substantial portions of the Software.
;;; 
;;; 
;;;   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
;;;   EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
;;;   MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
;;;   NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS
;;;   BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN
;;;   ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
;;;   CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
;;;   SOFTWARE.

(test #t (fixnum? 32767))
(test #f (fixnum? 1.1))

(test #t (fx=? 1 1 1))
(test #f (fx=? 1 2 2))
(test #f (fx=? 1 1 2))
(test #f (fx=? 1 2 3))

(test #t (fx<? 1 2 3))
(test #f (fx<? 1 1 2))
(test #t (fx>? 3 2 1))
(test #f (fx>? 2 1 1))
(test #t (fx<=? 1 1 2))
(test #f (fx<=? 1 2 1))
(test #t (fx>=? 2 1 1))
(test #f (fx>=? 1 2 1))
(test '(#t #f) (list (fx<=? 1 1 2) (fx<=? 2 1 3)))

(test #t (fxzero? 0))
(test #f (fxzero? 1))

(test #f (fxpositive? 0))
(test #t (fxpositive? 1))
(test #f (fxpositive? -1))

(test #f (fxnegative? 0))
(test #f (fxnegative? 1))
(test #t (fxnegative? -1))

(test #f (fxodd? 0))
(test #t (fxodd? 1))
(test #t (fxodd? -1))
(test #f (fxodd? 102))

(test #t (fxeven? 0))
(test #f (fxeven? 1))
(test #t (fxeven? -2))
(test #t (fxeven? 102))

(test 4 (fxmax 3 4))
(test 5 (fxmax 3 5 4))
(test 3 (fxmin 3 4))
(test 3 (fxmin 3 5 4))

(test 7 (fx+ 3 4))
(test 12 (fx* 4 3))

(test -1 (fx- 3 4))
(test -3 (fxneg 3))

(test 7 (fxabs -7))
(test 7 (fxabs 7))

(test 1764 (fxsquare 42))
(test 4 (fxsquare 2))

(test 2 (fxquotient 5 2))
(test -2 (fxquotient -5 2))
(test -2 (fxquotient 5 -2))
(test 2 (fxquotient -5 -2))

(test 1 (fxremainder 13 4))
(test -1 (fxremainder -13 4))
(test 1 (fxremainder 13 -4))
(test -1 (fxremainder -13 -4))

(let*-values (((root rem) (fxsqrt 32)))
  (test 35 (* root rem)))

(test "test-1" -1 (fxnot 0))
(test "test-2" 0 (fxand #b0 #b1))
(test "test-115" 6 (fxand 14 6))
(test "test-117" 14 (fxior 10 12))
(test "test-119" 6 (fxxor 10 12))
(test "test-122" 0 (fxnot -1))
(test "test-125" 9 (fxif 3 1 8))
(test "test-126" 0 (fxif 3 8 1))
(test "test-135" 2 (fxbit-count 12))
(test "test-137" 0 (fxlength 0))
(test "test-138" 8 (fxlength 128))
(test "test-139" 8 (fxlength 255))
(test "test-140" 9 (fxlength 256))
(test "test-141" -1 (fxfirst-set-bit 0))
(test "test-142" 0 (fxfirst-set-bit 1))
(test "test-143" 0 (fxfirst-set-bit 3))
(test "test-144" 2 (fxfirst-set-bit 4))
(test "test-145" 1 (fxfirst-set-bit 6))
(test "test-146" 0 (fxfirst-set-bit -1))
(test "test-147" 1 (fxfirst-set-bit -2))
(test "test-148" 0 (fxfirst-set-bit -3))
(test "test-149" 2 (fxfirst-set-bit -4))
(test "test-160" #t (fxbit-set? 0 1))
(test "test-161" #f (fxbit-set? 1 1))
(test "test-162" #f (fxbit-set? 1 8))

;; SRFI 143 does not allow the first argument to be "larger than
;; or equal to fx-width."

; (test "test-163" #t (fxbit-set? 10000 -1))    ; ERROR: index too large
; (test "test-167" #t (fxbit-set? 1000 -1))     ; ERROR: index too large

;; corrected tests

(test "test-163" #t (fxbit-set? 10 -1))
(test "test-167" #t (fxbit-set? 1 -1))

(test "test-168" 0 (fxcopy-bit 0 0 #f))
(test "test-174" -1 (fxcopy-bit 0 -1 #t))
(test "test-180" 1 (fxcopy-bit 0 0 #t))
(test "test-181" #x106 (fxcopy-bit 8 6 #t))
(test "test-182" 6 (fxcopy-bit 8 6 #f))
(test "test-183" -2 (fxcopy-bit 0 -1 #f))
(test "test-189" 0 (fxbit-field 6 0 1))
(test "test-190" 3 (fxbit-field 6 1 3))
(test "test-196" 2 (fxarithmetic-shift 1 1))
(test "test-197" 0 (fxarithmetic-shift 1 -1))
(test "test-200" #b110  (fxbit-field-rotate #b110 1 1 2))
(test "test-201" #b1010 (fxbit-field-rotate #b110 1 2 4))
(test "test-202" #b1011 (fxbit-field-rotate #b0111 -1 1 4))
(test "test-208" #b110 (fxbit-field-rotate #b110 0 0 10))
(test "test-211" 6 (fxbit-field-reverse 6 1 3))
(test "test-212" 12 (fxbit-field-reverse 6 1 4))
(test "test-248" -11 (fxnot 10))
(test "test-249" 36 (fxnot -37))
(test "test-250" 11 (fxior 3  10))
(test "test-251" 10 (fxand 11 26))
(test "test-252" 9 (fxxor 3 10))
(test "test-254" 4 (fxand 37 12))
(test "test-255" 32 (fxarithmetic-shift 8 2))
(test "test-256" 4 (fxarithmetic-shift 4 0))
(test "test-257" 4 (fxarithmetic-shift 8 -1))
(test "test-263" 0 (fxlength  0))
(test "test-264" 1 (fxlength  1))
(test "test-265" 0 (fxlength -1))
(test "test-266" 3 (fxlength  7))
(test "test-267" 3 (fxlength -7))
(test "test-268" 4 (fxlength  8))
(test "test-269" 3 (fxlength -8))
(test "test-272" #t (fxbit-set? 3 10))
(test "test-273" #t (fxbit-set? 2 6))
(test "test-274" #f (fxbit-set? 0 6))
(test "test-276" #b100 (fxcopy-bit 2 0 #t))
(test "test-277" #b1011 (fxcopy-bit 2 #b1111 #f))
(test "test-280" 1 (fxfirst-set-bit 2))
(test "test-282" 3 (fxfirst-set-bit 40))
(test "test-283" 2 (fxfirst-set-bit -28))
(test "test-288" 1 (fxand #b1 #b1))
(test "test-289" 0 (fxand #b1 #b10))
(test "test-290" #b10 (fxand #b11 #b10))
(test "test-291" #b101 (fxand #b101 #b111))
(test "test-292" #b111 (fxand -1 #b111))
(test "test-293" #b110 (fxand -2 #b111))
(test "test-331" 1 (fxarithmetic-shift 1 0))
(test "test-333" 4 (fxarithmetic-shift 1 2))
(test "test-334" 8 (fxarithmetic-shift 1 3))
(test "test-335" 16 (fxarithmetic-shift 1 4))
(test "test-346" -1 (fxarithmetic-shift -1 0))
(test "test-347" -2 (fxarithmetic-shift -1 1))
(test "test-348" -4 (fxarithmetic-shift -1 2))
(test "test-349" -8 (fxarithmetic-shift -1 3))
(test "test-350" -16 (fxarithmetic-shift -1 4))
(test "test-363" #b1010 (fxbit-field #b1101101010 0 4))
(test "test-364" #b101101 (fxbit-field #b1101101010 3 9))
(test "test-365" #b10110 (fxbit-field #b1101101010 4 9))
(test "test-366" #b110110 (fxbit-field #b1101101010 4 10))
(test "test-373" 3 (fxif 1 1 2))
(test "test-378" #b00110011 (fxif #b00111100 #b11110000 #b00001111))
(test "test-379" #b1 (fxcopy-bit 0 0 #t))

(test 2 (fxbit-count 12))
(test 2 (fxbit-count 12))
(test 0 (fxbit-count 0))
(test 1 (fxbit-count 1))
(test 1 (fxbit-count 2))
(test 2 (fxbit-count 3))
(test 1 (fxbit-count 4))
(test 2 (fxbit-count 5))
(test 3 (fxbit-count 7))
(test 4 (fxbit-count 15))
(test 5 (fxbit-count 31))
(test 1 (fxbit-count 16))
(test 1 (fxbit-count 256))
(test 1 (fxbit-count 268435456))
(test 29 (fxbit-count 536870911))
(test 28 (fxbit-count -536870911))
(test 0 (fxbit-count -1))
(test 1 (fxbit-count -2))
(test 1 (fxbit-count -3))
(test 2 (fxbit-count -4))
(test 1 (fxbit-count -5))
(test 3 (fxbit-count -8))
(test 1 (fxbit-count -9))
(test 4 (fxbit-count -16))
(test 29 (fxbit-count -536870912))
(test 28 (fxbit-count -536870911))

(test #b110 (fxbit-field-rotate #b110 1 2 2))

(test-end)

