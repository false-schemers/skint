;; SRFI 0: cond-expand is that of (scheme base), with the words that it knows [cco]
(define-library (srfi 0)
  (import (only (scheme base) cond-expand and or not else library))
  (export cond-expand and or not else library))
