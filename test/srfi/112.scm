;;; Tests for SRFI 112 [cco]

(import (scheme base) (scheme write) (srfi 112))
(include "test.scm")

(test-begin "srfi-112")

(define (string-or-false? obj)
  (or (not obj) (and (string? obj) (> (string-length obj) 0))))

(test "SKINT" (implementation-name))
(test #t (and (memq (string->symbol (string-append "skint-" (implementation-version)))
                    (features))
              #t))
(test-assert (string-or-false? (cpu-architecture)))
(test-assert (string-or-false? (machine-name)))
(test-assert (string-or-false? (os-name)))
(test-assert (string-or-false? (os-version)))

(cond-expand
  (windows
   (test "Windows" (os-name))
   (test-assert (string? (cpu-architecture)))
   (test-assert (string? (machine-name))))
  (linux
   (test "Linux" (os-name))
   (test-assert (string? (cpu-architecture)))
   (test-assert (string? (machine-name)))
   (test-assert (string? (os-version))))
  (else))

(for-each (lambda (name proc) (display name) (display ": ") (write (proc)) (newline))
  '(implementation-name implementation-version cpu-architecture
    machine-name os-name os-version)
  (list implementation-name implementation-version cpu-architecture
        machine-name os-name os-version))

(test-end)
