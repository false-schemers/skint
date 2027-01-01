;;; SRFI 99: ERR5RS Records, the inspection layer

(define-library (srfi 99 records inspection)
  (import (srfi 99 records base))
  (export record? record-rtd rtd-name rtd-parent rtd-field-names rtd-all-field-names
          rtd-field-mutable?))
