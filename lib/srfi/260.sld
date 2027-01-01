;;; SRFI 260: Generated Symbols
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; The names end in 26 random characters, which makes 130 bits. They come from a
;;; generator that gets its key from /dev/urandom if the system has it. Elsewhere,
;;; as on Windows, the key is made of the time, the environment, the address of an
;;; object and the times that short loops take. That makes the names unique, but
;;; they are not meant to be kept from someone who wants to guess them.

(define-library (srfi 260)
  (import (scheme base) (scheme file) (scheme write)
          (scheme time) (scheme process-context))
  (export generate-symbol)

(begin

;;; Key

(define (system-random-bytes)
  (guard (ex (#t #f))
    (and (file-exists? "/dev/urandom")
         (call-with-port (open-binary-input-file "/dev/urandom")
           (lambda (port)
             (let ((bv (read-bytevector 64 port)))
               (and (bytevector? bv) (= (bytevector-length bv) 64) bv)))))))

;; the number of times a loop runs until the clock changes
(define (ticks)
  (let ((start (current-jiffy)))
    (let loop ((n 0))
      (if (and (= (current-jiffy) start) (< n 1000000)) (loop (+ n 1)) n))))

(define (collected-bytes)
  (let ((port (open-output-string)))
    (define (add! obj) (write obj port) (write-char #\space port))
    (do ((i 0 (+ i 1))) ((= i 32)) (add! (ticks)))
    (add! (current-jiffy))
    (add! (current-second))
    (add! (lambda () port)) ; with its address
    (add! (command-line))
    (add! (get-environment-variables))
    (string->utf8 (get-output-string port))))

;;; Generator: RC4, which needs byte arithmetic only

(define state #f)
(define i 0)
(define j 0)

(define (swap! a b)
  (let ((x (bytevector-u8-ref state a)))
    (bytevector-u8-set! state a (bytevector-u8-ref state b))
    (bytevector-u8-set! state b x)))

(define (random-byte)
  (set! i (modulo (+ i 1) 256))
  (set! j (modulo (+ j (bytevector-u8-ref state i)) 256))
  (swap! i j)
  (bytevector-u8-ref state
    (modulo (+ (bytevector-u8-ref state i) (bytevector-u8-ref state j)) 256)))

(define (initialize!)
  (let* ((key (or (system-random-bytes) (collected-bytes)))
         (len (bytevector-length key)))
    (set! state (make-bytevector 256))
    (do ((k 0 (+ k 1))) ((= k 256)) (bytevector-u8-set! state k k))
    ;; all of the key is used, and it goes around three times at least
    (do ((k 0 (+ k 1)) (end (max 768 (* 3 len)))) ((= k end))
      (set! i (modulo k 256))
      (set! j (modulo (+ j (bytevector-u8-ref state i)
                         (bytevector-u8-ref key (modulo k len)))
                      256))
      (swap! i j))
    (set! i 0)
    (set! j 0)
    ;; the beginning of the output is the weak part of it
    (do ((k 0 (+ k 1))) ((= k 1024)) (random-byte))))

(define digits "abcdefghijklmnopqrstuvwxyz234567")

(define (random-name)
  (unless state (initialize!))
  (let ((str (make-string 26)))
    (do ((k 0 (+ k 1))) ((= k 26) str)
      (string-set! str k (string-ref digits (modulo (random-byte) 32))))))

(define (generate-symbol . opt)
  (let ((prefix (if (pair? opt) (car opt) "g")))
    (unless (and (string? prefix) (or (null? opt) (null? (cdr opt))))
      (error "generate-symbol: the only argument is a string" opt))
    (string->symbol (string-append prefix "-" (random-name)))))

))
