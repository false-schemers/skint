;;; SRFI 241: Match, ellipsis-aware quasiquotation
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]

(define-library (srfi 241 match quasiquote)
  (import (except (scheme base) quasiquote))
  (export quasiquote unquote unquote-splicing ...
          quasiquote-template) ; for (srfi 241 match)

(begin

;; maps over lists of equal length
(define (qq-map f l . l*)
  (define (check l)
    (if (not (list? l)) (error "quasiquote: not a list before ..." l)))
  (check l)
  (if (pair? l*)
      (let ((len (length l)))
        (for-each
          (lambda (l)
            (check l)
            (if (not (= (length l) len)) (error "quasiquote: lists before ... differ in length")))
          l*)
        (apply map f l l*))
      (map f l)))

(define-syntax quasiquote
  (syntax-rules ()
    ((_ x) (quasiquote-template quasiquote? x))))

(define-syntax quasiquote?
  (syntax-rules (quasiquote)
    ((_ quasiquote yes no) yes)
    ((_ x yes no) no)))

;; q? is a macro that tells if an identifier is the same quasiquote
(define-syntax quasiquote-template
  (syntax-rules ()
    ((_ q? x) (qq 0 q? () () #t x 13))))

;; The first argument is a state, and the last ones are a stack: a state s to continue with,
;; and its arguments a*. It gets a list ts and code, which is 'x if there is nothing to
;; calculate. Unquoted expressions are bound to temporaries outside of all the code, as those
;; before an ellipsis make lists to map over; ts has (temporary expression) for each.
;; Other arguments are: d, a list with an element for each quasiquote around; e, #f if
;; ellipses have no special meaning; m, a list with an element for each ellipsis.
(define-syntax qq
  (syntax-rules ::: (unquote unquote-splicing ... quote)
    ; 0: template x
    ((_ 0 q? ts () e ,x s . a*) (qq s q? ((t x) . ts) t . a*))
    ((_ 0 q? ts () e ,@x s . a*) (qq s q? ((t x) . ts) t . a*)) ; popular extension
    ((_ 0 q? ts (1 . d) e (unquote . x) s . a*) (qq 0 q? ts d e x 1 unquote s . a*))
    ((_ 0 q? ts (1 . d) e (unquote-splicing . x) s . a*) (qq 0 q? ts d e x 1 unquote-splicing s . a*))
    ((_ 0 q? ts () #t (... x) s . a*) (qq 0 q? ts () #f x s . a*))
    ((_ 0 q? ts d e (x y) s . a*)
     (q? x (qq 0 q? ts (1 . d) e (y) 1 x s . a*)
           (qq 2 q? ts d e x (y) s . a*)))
    ((_ 0 q? ts d e (x . y) s . a*) (qq 2 q? ts d e x y s . a*))
    ((_ 0 q? ts d e #(x :::) s . a*) (qq 0 q? ts d e (x :::) 5 s . a*))
    ((_ 0 q? ts d e x s . a*) (qq s q? ts 'x . a*))
    ; 1: y is ready; adds keyword x
    ((_ 1 q? ts 'y x s . a*) (qq s q? ts '(x . y) . a*))
    ((_ 1 q? ts y x s . a*) (qq s q? ts (cons 'x y) . a*))
    ; 2: element x and the rest y; 3: y is ready; 4: x is ready, too
    ((_ 2 q? ts () e x y s . a*) (qq 6 q? ts e x y () s . a*))
    ((_ 2 q? ts d e x y s . a*) (qq 0 q? ts d e y 3 d e x s . a*))
    ((_ 3 q? ts y d e x s . a*) (qq 0 q? ts d e x 4 y s . a*))
    ((_ 4 q? ts 'x 'y s . a*) (qq s q? ts '(x . y) . a*))
    ((_ 4 q? ts x y s . a*) (qq s q? ts (cons x y) . a*))
    ; 5: elements of a vector are ready
    ((_ 5 q? ts '(x :::) s . a*) (qq s q? ts '#(x :::) . a*))
    ((_ 5 q? ts x s . a*) (qq s q? ts (list->vector x) . a*))
    ; 6: element x, where unquoted things and ellipses work, and the rest y
    ((_ 6 q? ts #t x (... . y) m s . a*) (qq 6 q? ts #t x y (1 . m) s . a*))
    ((_ 6 q? ts e (unquote . x) y m s . a*) (qq 0 q? ts () e y 7 x m s . a*))
    ((_ 6 q? ts e (unquote-splicing . x) y m s . a*) (qq 0 q? ts () e y 7 x (1 . m) s . a*))
    ((_ 6 q? ts e x y () s . a*) (qq 0 q? ts () e y 3 () e x s . a*))
    ((_ 6 q? ts e x y m s . a*) (qq 0 q? ts () e y 9 e x m s . a*))
    ; 7: y is ready; adds all expressions in x, the last one first; 8: adds x
    ((_ 7 q? ts y () m s . a*) (qq s q? ts y . a*))
    ((_ 7 q? ts y (x . x*) m s . a*) (qq 7 q? ts y x* m 8 x m s . a*))
    ((_ 8 q? ts y x () s . a*) (qq s q? ((t x) . ts) (cons t y) . a*))
    ((_ 8 q? ts y x (1 . m) s . a*) (qq 11 q? ((t x) . ts) t m y s . a*))
    ; 9: y is ready; adds x with ellipses m; 10: x is ready, and has to be mapped; 12: is a list
    ((_ 9 q? ts y e x m s . a*) (qq 0 q? () () e x 10 m y ts s . a*))
    ((_ 10 q? () x m y ts s . a*)
     (syntax-error "quasiquote: nothing is unquoted before ..."))
    ((_ 10 q? ((t x) :::) c (1 . m) y ts s . a*)
     (qq 12 q? ((t x) :::) (qq-map (lambda (t :::) c) t :::) m y ts s . a*))
    ((_ 12 q? ((t x) :::) c () y ts s . a*)
     (qq 11 q? ((t x) ::: . ts) c () y s . a*))
    ((_ 12 q? ((t x) :::) c (1 . m) y ts s . a*) ; lists made by c are joined
     (qq 12 q? ((t x) :::) (apply append (qq-map (lambda (t :::) c) t :::)) m y ts s . a*))
    ; 11: appends list x to y, with more lists inside for each of m
    ((_ 11 q? ts x (1 . m) y s . a*) (qq 11 q? ts (apply append x) m y s . a*))
    ((_ 11 q? ts x () '() s . a*) (qq s q? ts x . a*))
    ((_ 11 q? ts x () y s . a*) (qq s q? ts (append x y) . a*))
    ; 13: end
    ((_ 13 q? () x) x)
    ((_ 13 q? ts x) (let ts x))))

))
