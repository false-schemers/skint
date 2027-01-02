;;; SRFI 202: Pattern-matching Variant of the and-let* Form that Supports Multiple Values
;;;
;;; Written for SKINT from the published text of the SRFI, over the matcher of SRFI 257,
;;; whose patterns can be used here; to have more of them than quasiquote, quote, and
;;; literals, import (srfi 257) too. [cco]
;;;
;;; An and-let* that is valid in SRFI 2 means here what it means there, as the text says.
;;; So without a body, the value of the last claw is the result if that has a variable or
;;; no pattern, where the sample implementation has #t. An underscore is not a variable: it
;;; matches #f too.

(define-library (srfi 202)
  (import (scheme base) (only (skint) id?) (srfi 257))
  (export and-let*)

(begin

;; pattern for the list of values that a list of patterns is for
(define-match-pattern ~values ()
  ((_ ()) ())
  ((_ (p . rest)) (~cons p (~values rest)))
  ((_ p) p))

;; the same, but there can be more values than patterns
(define-match-pattern ~values+ ()
  ((_ ()) _)
  ((_ (p . rest)) (~cons p (~values+ rest))))

(define-syntax values->list
  (syntax-rules ()
    ((_ expression) (call-with-values (lambda () expression) list))))

(define-syntax and-let*
  (syntax-rules (values _)
    ((_ ()) #t)
    ((_ () body ...) (let () body ...))
    ;; values
    ((_ (((values . patterns) expression) . claws) . body)
     (match (values->list expression)
       ((~values patterns) (and-let* claws . body))
       (_ #f)))
    ;; one pattern, which can be a variable
    ((_ ((_ expression) . claws) . body)
     (begin expression (and-let* claws . body)))
    ((_ (((... id? variable) expression)))
     expression)
    ((_ (((... id? variable) expression) . claws) . body)
     (let ((variable expression))
       (and variable (and-let* claws . body))))
    ((_ ((pattern expression) . claws) . body)
     (match expression
       (pattern (and-let* claws . body))
       (_ #f)))
    ;; no pattern
    ((_ ((expression))) expression)
    ((_ ((expression) . claws) . body)
     (and expression (and-let* claws . body)))
    ((_ ((... id? variable))) variable)
    ((_ ((... id? variable) . claws) . body)
     (and variable (and-let* claws . body)))
    ;; more patterns
    ((_ ((pattern1 pattern2 ... expression) . claws) . body)
     (several pattern1 (pattern1 pattern2 ...) expression claws . body))))

(define-syntax several
  (syntax-rules (_)
    ((_ _ . rest) (several #f . rest))
    ((_ (... id? variable) patterns expression claws . body)
     (match (values->list expression)
       ((~values+ patterns) (and variable (and-let* claws . body)))
       (_ #f)))
    ((_ pattern patterns expression claws . body)
     (match (values->list expression)
       ((~values+ patterns) (and-let* claws . body))
       (_ #f)))))

))
