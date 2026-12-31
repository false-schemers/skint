;;
;; R7RS and Skint tests (OPT_UNICODE)
;; 


(define *tests-run* 0)
(define *tests-passed* 0)

(define-syntax test
  (syntax-rules ()
    ((test name expect expr)
     (test expect expr))
    ((test expect expr)
     (begin
       (set! *tests-run* (+ *tests-run* 1))
       (let ((display-str
              (lambda ()
                (write *tests-run*)
                (display ". ")
                (write 'expr)))
             (res expr))
         (display-str)
         (write-char #\space)
         (display (make-string 10 #\.))
         ;(flush-output)
         (cond
          ((equal? res expect)
           (set! *tests-passed* (+ *tests-passed* 1))
           (display " [PASS]\n"))
          (else
           (display " [FAIL]\n")
           (display "********** expected ") (write expect)
           (display " but got ") (write res) (newline))))))))

(define-syntax test-assert
  (syntax-rules ()
    ((test-assert expr) (test #t expr))
    ((test-assert name expr) (test name #t expr))))

(define-syntax test-values
  (syntax-rules ()
    ((test-values vals expr) 
     (test (call-with-values (lambda () vals) list) (call-with-values (lambda () expr) list)))))

(define-syntax test~=
  (syntax-rules ()
    ((test~= val expr) (test (number->string val) (number->string expr)))))


(define (test-begin . name)
  #f)

(define (test-end)
  (write *tests-passed*)
  (display " out of ")
  (write *tests-run*)
  (display " passed (")
  (write (/ (floor (* (/ *tests-passed* *tests-run*) 10000)) 100))
  (display "%)")
  (newline)
  (exit (- *tests-run* *tests-passed*)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(test-begin "r7rs-unicode")

(test 65 (char->integer #\A))
(test #\A (integer->char 65))
(test #\λ (integer->char 955)) ; Greek lambda

(test #t (char=? #\λ #\λ))
(test #f (char=? #\A #\λ))


(test "" (string))
(test 0 (string-length (string)))
(test 3 (string-length "λμν"))

(test "λλλ" (make-string 3 #\λ))
(test "" (make-string 0 #\λ))

(test '(#\H #\e #\λ #\λ #\o) (string->list "Heλλo"))
(test "Heλλo" (list->string '(#\H #\e #\λ #\λ #\o)))

(test "AλB" (string-append "A" "λ" "B"))
(test "" (string-append))

(test "Heλlo" (string-copy "Heλlo"))
(test "λ" (string-copy "λμν" 0 1))

(let ((s (string-copy "cat")))
  (string-set! s 1 #\λ)
  (test "cλt" s))

(test #t (string=? "λμν" "λμν"))
(test #f (string=? "λμν" "abc"))

(test #t (string<? "abc" "λμν"))
(test #f (string<? "λμν" "abc"))
(test #t (string<=? "abc" "abc"))
(test #t (string<=? "abc" "λμν"))

(test #t (string>? "λμν" "abc"))
(test #f (string>? "abc" "λμν"))
(test #t (string>=? "λμν" "λμν"))
(test #t (string>=? "λμν" "abc"))

(test 'λ (string->symbol "λ"))
(test "λ" (symbol->string 'λ))

(test #u8(206 187) (string->utf8 "λ"))
(test "λ" (utf8->string #u8(206 187)))

(test #t (string<? "α" "β"))            ; Greek alpha < beta
(test #f (string<? "β" "α"))
(test #t (string<=? "α" "α"))
(test #t (string<=? "α" "β"))

(test #t (string<? "Б" "В"))            ; Cyrillic BE < VE
(test #f (string<? "В" "Б"))
(test #t (string>=? "Ж" "Б"))
(test #f (string>=? "Б" "Ж"))

(test #t (string<? "你" "好"))           ; CJK ideographs
(test #f (string<? "好" "你"))
(test #t (string<=? "你" "你"))

(test #t (string<? "🌈" "🌟"))          ; 4-byte emoji
(test #f (string<? "🌟" "🌈"))
(test #t (string>=? "🌟" "🌈"))
(test #t (string>? "🌟" "🌈"))

;; 2-byte UTF-8
(let ((s (string-copy "ab")))
  (string-set! s 1 #\λ)                 ; λ = CE BB
  (test "aλ" s))

;; 3-byte UTF-8
(let ((s (string-copy "xy")))
  (string-set! s 0 #\你)                ; 你 = E4 BD A0
  (test "你y" s))

;; 4-byte UTF-8
(let ((s (string-copy "12")))
  (string-set! s 1 #\🌈)                ; 🌈 = F0 9F 8C 88
  (test "1🌈" s))

;; overwrite in longer string
(let ((s (string-copy "AБВГ")))
  (string-set! s 2 #\Ж)                 ; replace В with Ж
  (test "AБЖГ" s))


;;; More string->utf8 / utf8->string + lexicographical order tests

(test #u8() (string->utf8 ""))
(test #u8(65) (string->utf8 "A"))
(test #u8(206 187) (string->utf8 "λ")) ; 2-byte
(test #u8(228 189 160) (string->utf8 "你")) ; 3-byte
(test #u8(240 159 140 136) (string->utf8 "🌈")) ; 4-byte

(test #u8(65 206 187 240 159 140 136) (string->utf8 "Aλ🌈")) ; mixed

(test ""  (utf8->string #u8()))
(test "A" (utf8->string #u8(65)))
(test "λ" (utf8->string #u8(206 187)))
(test "你" (utf8->string #u8(228 189 160)))
(test "🌈" (utf8->string #u8(240 159 140 136)))
(test "Aλ🌈" (utf8->string #u8(65 206 187 240 159 140 136)))

(test #t (string<? "" "α")) ; empty < anything
(test #f (string<? "α" ""))

(test #t (string<? "α" "αβ")) ; proper prefix is smaller
(test #f (string<? "αβ" "α"))
(test #t (string<=? "α" "αβ"))
(test #f (string<=? "αβ" "α"))

(test #t (string<? "abc" "абв")) ; Latin < Cyrillic
(test #f (string<? "абв" "abc"))

(test #t (string<? "你好" "你好吗")) ; shorter CJK string first
(test #f (string<? "你好吗" "你好"))
(test #t (string>=? "你好吗" "你好"))
(test #f (string>=? "你好" "你好吗"))

(test #t (string<? "🌈" "🌈🌟")) ; emoji prefix test
(test #f (string<? "🌈🌟" "🌈"))

; equal characters of different lengths in UTF-8
(test '(#t #t #t #t) (list (string-ci=? "\x212A;" "k") (string-ci=? "\x17F;x" "Sx") (string-ci=? "a\x212B;" "A\xe5;") (string-ci<? "\x212A;" "ka")))
(test '(#f #f #f) (list (string-ci=? "\x212A;" "ka") (string-ci<? "\x212A;" "k") (string-ci>? "\x212A;" "k")))

; the Lowercase property is wider than the category Ll
(test '(#t #t #t #f #f) (map char-lower-case? '(#\xAA #\xBA #\x2B0 #\x5D0 #\x13A0)))
; simple folding: these have a lowercase, but do not fold to it
(test '(#\x130 #\x13A0 #\x13F5) (map char-foldcase '(#\x130 #\x13A0 #\x13F5)))
(test '(#\x13A0 #\x13F0) (map char-foldcase '(#\xAB70 #\x13F8)))
(test #t (string-ci=? "\x13A0;\x13F0;" "\xAB70;\x13F8;"))

; procedures that change the length in bytes
(define (mutated s f) (let ((s (string-copy s))) (f s) s))
(test "a\x3BB;\x20AC;de" (mutated "abcde" (lambda (s) (string-copy! s 1 "\x3BB;\x20AC;"))))
(test "\x3BB;bc\x3BB;" (mutated "\x3BB;\x20AC;\x1F600;\x3BB;" (lambda (s) (string-copy! s 1 "abcd" 1 3))))
(test "\x3BB;\x3BB;\x20AC;" (mutated "\x3BB;\x20AC;\x1F600;" (lambda (s) (string-copy! s 1 s 0 2))))
(test "a\x20AC;\x20AC;d" (mutated "a\x3BB;cd" (lambda (s) (string-fill! s #\x20AC 1 3))))
(test '(#\x3BB #\x20AC) (string->list "a\x3BB;\x20AC;b" 1 3))
(test "\x39B;B" (string-map char-upcase "\x3BB;b"))
(test "\x3BB;\x20AC;" (read-string 2 (open-input-string "\x3BB;\x20AC;b")))
; four bytes over the last character
(test '(#\xFFFD #\xFFFD #\xFFFD #\xFFFD) (string->list (utf8->string (bytevector #xF4 #x90 #x80 #x80))))

(test-end)
