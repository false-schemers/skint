(define-library (srfi 162)
  (import (only (scheme base) define begin) (srfi 128))
  (export comparator-max comparator-min
          comparator-max-in-list comparator-min-in-list)
  (export default-comparator boolean-comparator real-comparator
          char-comparator char-ci-comparator
          string-comparator string-ci-comparator
          pair-comparator list-comparator vector-comparator
          eq-comparator eqv-comparator equal-comparator)
  (begin
    ; the others are exported by (srfi 128)
    (define pair-comparator
      (make-pair-comparator default-comparator default-comparator))))
