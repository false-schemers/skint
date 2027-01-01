;;; SRFI 99: ERR5RS Records, the procedural layer

(define-library (srfi 99 records procedural)
  (import (srfi 99 records base))
  (export make-rtd rtd? rtd-constructor rtd-predicate rtd-accessor rtd-mutator))
