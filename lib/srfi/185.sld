;;; SRFI 185: Linear adjustable-length strings
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; The strings of SKINT have a fixed length, so the result is always a new
;;; string, and the first argument is left as it was.

(define-library (srfi 185)
  (import (scheme base) (scheme case-lambda))
  (export string-append-linear! string-replace-linear!
          string-append! string-replace!)

(begin

(define (string-append-linear! dst . args)
  (apply string-append dst
         (map (lambda (x) (if (char? x) (string x) x)) args)))

(define string-replace-linear!
  (case-lambda
    ((dst dst-start dst-end src)
     (string-replace-linear! dst dst-start dst-end src 0 (string-length src)))
    ((dst dst-start dst-end src src-start)
     (string-replace-linear! dst dst-start dst-end src src-start (string-length src)))
    ((dst dst-start dst-end src src-start src-end)
     (unless (<= dst-start dst-end)
       (error "string-replace-linear!: invalid range" dst-start dst-end))
     (string-append (substring dst 0 dst-start)
                    (substring src src-start src-end)
                    (substring dst dst-end (string-length dst))))))

(define-syntax string-append!
  (syntax-rules ()
    ((_ place arg ...)
     (set! place (string-append-linear! place arg ...)))))

(define-syntax string-replace!
  (syntax-rules ()
    ((_ place dst-start dst-end src arg ...)
     (set! place (string-replace-linear! place dst-start dst-end src arg ...)))))

))
