(import (scheme base) (scheme write) (scheme file) (skint compile))

(include "test.scm")

;;; Programs compiled without full-unicode: their characters are bytes, in
;;; the runtime they are linked with and in their source files.  What such a
;;; program does when it runs is for a test with a toolchain; this one looks
;;; at the module.  Source files are written here byte by byte, so that
;;; this file is ASCII and means the same in any Skint.  [cco]

(define *unicode* '(r7rs skint full-unicode debug))
(define *8bit* '(r7rs skint debug))
(define *file* "compile-8bit.tmp")

(define (write-source file . parts) ; strings and bytes
  (let ([p (open-binary-output-file file)])
    (for-each (lambda (x)
                (if (string? x) (write-bytevector (string->utf8 x) p) (write-u8 x p)))
              parts)
    (close-port p)))

(define (compiled features) ; the module as text, or the message of the error
  (guard (e [(error-object? e)
             (let ([o (open-output-string)])
               (display (error-object-message e) o)
               (for-each (lambda (x) (display " " o) (display x o)) (error-object-irritants e))
               (get-output-string o))])
    (let ([o (open-output-string)])
      (compile-program *file* o cp-features features)
      (get-output-string o))))

(define (has? text part)
  (let ([n (string-length part)])
    (let loop ([i 0])
      (cond [(> (+ i n) (string-length text)) #f]
            [(string=? (substring text i (+ i n)) part) #t]
            [else (loop (+ i 1))]))))

(define *start* "(import (scheme base) (scheme write))\n")

(test-begin "compile-8bit")

(test-group "the runtime"
  (write-source *file* *start* "(display \"abc\")")
  (test #t (has? (compiled *8bit*) "(include system $srtc)"))
  (test #f (has? (compiled *8bit*) "$unicode"))
  (test #t (has? (compiled *unicode*) "(include system $unicode $srtc)")))

(test-group "bytes of a source"
  ;; an e-acute, as UTF-8 and as an escape
  (write-source *file* *start* "(display \"" 195 169 "\") (display \"\\xe9;\") (display '|" 195 169 "|)")
  (let ([m (compiled *8bit*)])
    (test #t (has? m "s2:%c3%a9"))
    (test #t (has? m "s1:%e9"))
    (test #t (has? m "y2:%c3%a9")))
  ;; a byte that is not UTF-8, and two that Unicode has for spaces
  (write-source *file* *start* "(display \"" 233 "\") (display \"" 160 133 "\")")
  (let ([m (compiled *8bit*)])
    (test #t (has? m "s1:%e9"))
    (test #t (has? m "s2:%a0%85")))
  ;; a byte order mark is three bytes like any others
  (write-source *file* 239 187 191 *start* "(display \"abc\")")
  (test #t (has? (compiled *8bit*) "compile-8bit.tmp:1:0: invalid token")))

(test-group "an included file"
  (write-source "compile-8bit-inc.tmp" "(DISPLAY \"" 195 137 "\")")
  (write-source *file* *start* "(include-ci \"compile-8bit-inc.tmp\")")
  (test #t (has? (compiled *8bit*) "s2:%c3%89"))
  (delete-file "compile-8bit-inc.tmp"))

(test-group "what an 8-bit program cannot have"
  (write-source *file* *start* "(display #\\" 195 169 ")")
  (let ([m (compiled *8bit*)])
    (test #t (has? m "compile-8bit.tmp:2:12: invalid token")))
  ;; columns are counted in bytes
  (write-source *file* *start* "(display \"" 195 169 195 169 "\" #\\" 195 169 ")")
  (test #t (has? (compiled *8bit*) "compile-8bit.tmp:2:19: invalid token"))
  (write-source *file* *start* "(display \"\\x100;\")")
  (test #f (has? (compiled *8bit*) "s1:"))
  ;; but it may have it where it is not taken
  (write-source *file* *start*
    "(cond-expand (no-such-feature (display \"" 206 187 "\")) (else (display \"else\")))")
  (test #t (has? (compiled *8bit*) "s4:else")))

(test-group "libraries of one compilation are not another's"
  (write-source *file* "(import (scheme base) (scheme read)) (read)")
  (let* ([u (compiled *unicode*)] [b (compiled *8bit*)])
    (test #f (equal? u b))
    (test #t (equal? u (compiled *unicode*)))
    (test #t (equal? b (compiled *8bit*)))
    ;; the greatest character code, as (scheme read) has it
    (test #t (has? u "(i64.const 4456447)"))
    (test #f (has? b "(i64.const 4456447)"))))

(delete-file *file*)
(test-end)
