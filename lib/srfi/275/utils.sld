;; SRFI 275: utilities [cco]

(define-library (srfi 275 utils)
  (import (scheme base) (srfi 14) (srfi 275 internal) (srfi 275 char-sets))
  (export encode-string decode-string
          user-settable? host-settable? port-settable? path-settable?)

(begin

(define default-encoded (char-set-complement char-set:iri-unreserved))

(define (string-and-set who str set default)
  (unless (string? str) (fail who "argument is not a string" str))
  (cond ((null? set) default)
        ((char-set? (car set)) (car set))
        (else (fail who "argument is not a character set" (car set)))))

(define (encode-string str . set)
  (let ((set (string-and-set "encode-string" str set default-encoded))
        (op (open-output-string)))
    (string-for-each
      (lambda (c)
        (if (or (char=? c #\%) (char-set-contains? set c))
            (write-escaped c op)
            (write-char c op)))
      str)
    (get-output-string op)))

(define (decode-string str . set)
  (let* ((set (string-and-set "decode-string" str set char-set:full))
         (op (open-output-string))
         (n (string-length str)))
    (define (all-in? s) ; one character, or its bytes in an 8-bit build
      (let loop ((i 0))
        (or (= i (string-length s))
            (and (char-set-contains? set (string-ref s i)) (loop (+ i 1))))))
    (let loop ((i 0))
      (cond ((= i n) (get-output-string op))
            ((char=? (string-ref str i) #\%)
             (let* ((e (canon-end "decode-string" str i n))
                    (octets (octets-at str i e))
                    (char (utf8->string octets)))
               (if (all-in? char) (write-string char op) (write-octets octets op))
               (loop e)))
            (else (write-char (string-ref str i) op) (loop (+ i 1)))))))

(define (check who x)
  (unless (ident? x) (fail who "argument is neither a URI nor an IRI" x)))

(define (authority-fits? x set?)
  (path-fits? (ident-path x) (ident-scheme x) set?))

(define (user-settable? x obj)
  (check "user-settable?" x)
  (authority-fits? x (or obj (ident-host x) (ident-port x))))

(define (host-settable? x obj)
  (check "host-settable?" x)
  (authority-fits? x (or obj (ident-user x) (ident-port x))))

(define (port-settable? x obj)
  (check "port-settable?" x)
  (authority-fits? x (or obj (ident-user x) (ident-host x))))

(define (path-settable? x path)
  (check "path-settable?" x)
  (ident-path-fits? x (check-path "path-settable?" path)))

))
