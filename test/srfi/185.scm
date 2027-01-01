;;; Tests for SRFI 185 [cco]

(import (scheme base) (srfi 185))
(include "test.scm")

(test-begin "srfi-185")

(test-group "string-append-linear!"
  (test "abc" (string-append-linear! (string #\a) #\b "c"))
  (test "abcde" (string-append-linear! (string) "abc" "" #\d #\e))
  (test "ab" (string-append-linear! (string #\a #\b)))
  (test "aa" (let ((s (string #\a))) (string-append-linear! s s)))
  (test-error (string-append-linear! "a" 'b))
  (test-error (string-append-linear! #\a "b")))

(test-group "string-replace-linear!"
  (define (s) (string-copy "abcdef"))
  (test "aXYZdef" (string-replace-linear! (s) 1 3 "XYZ"))
  (test "aZdef" (string-replace-linear! (s) 1 3 "XYZ" 2))
  (test "aYdef" (string-replace-linear! (s) 1 3 "XYZ" 1 2))
  (test "abXYZcdef" (string-replace-linear! (s) 2 2 "XYZ"))
  (test "adef" (string-replace-linear! (s) 1 3 "XYZ" 2 2))
  (test "XYZ" (string-replace-linear! (s) 0 6 "XYZ"))
  (test "abcdefXYZ" (string-replace-linear! (s) 6 6 "XYZ"))
  (test "abcdbcdef" (let ((x (s))) (string-replace-linear! x 1 1 x 1 4)))
  (test "bcdeff" (let ((x (s))) (string-replace-linear! x 0 5 x 1)))
  (test-error (string-replace-linear! (s) 3 1 "XYZ"))
  (test-error (string-replace-linear! (s) 0 7 "XYZ"))
  (test-error (string-replace-linear! (s) -1 2 "XYZ"))
  (test-error (string-replace-linear! (s) 0 1 "XYZ" 2 1))
  (test-error (string-replace-linear! (s) 0 1 "XYZ" 0 4)))

(test-group "Macros"
  (let ((s (string #\a)))
    (string-append! s #\b "cd" s)
    (test "abcda" s)
    (string-replace! s 1 3 "XYZ")
    (test "aXYZda" s)
    (string-replace! s 0 1 "123" 1)
    (test "23XYZda" s)
    (string-replace! s 2 5 "123" 1 2)
    (test "232da" s))
  ;; the example of the SRFI
  (let ()
    (define (translate-space-to-newline str)
      (let ((result (make-string 0)))
        (string-for-each
          (lambda (ch)
            (cond ((char=? ch #\space) (string-append! result #\newline))
                  ((char=? ch #\return))
                  (else (string-append! result ch))))
          str)
        result))
    (test "a\nbc\n\nd" (translate-space-to-newline "a bc\r  d"))))

(test-end)
