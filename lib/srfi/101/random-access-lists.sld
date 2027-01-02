;;; SRFI 101: Purely Functional Random-Access Pairs and Lists [cco]

(define-library (srfi 101 random-access-lists)
  (import (srfi 101 random-access-lists procedures) (srfi 101 random-access-lists syntax))
  (export
    quote equal? pair? cons car cdr
    caar cadr cdar cddr
    caaar caadr cadar caddr cdaar cdadr cddar cdddr
    caaaar caaadr caadar caaddr cadaar cadadr caddar cadddr
    cdaaar cdaadr cdadar cdaddr cddaar cddadr cdddar cddddr
    null? list? list make-list length length<=? append reverse
    list-tail list-ref list-set list-ref/update map for-each
    random-access-list->linear-access-list linear-access-list->random-access-list))
