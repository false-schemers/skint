;;; SRFI 269: Portable Test Definitions
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; This library defines tests; what is done with them is up to a test runner, and
;;; until one is set, it is an error to use the forms that need it. There is a simple
;;; one in (srfi 269 runner). The locations of the source are not known, so the
;;; entities do not have them. Suite loaders are tagged procedures of SRFI 259.

(define-library (srfi 269)
  (import (scheme base) (scheme case-lambda) (only (skint) id?) (srfi 259))
  (export is testing metadata test test-loader suite suite-loader define-suite
          current-test-runner set-default-test-runner!
          test? suite? suite-loader?)

(begin

;;; Test runner

(define (no-test-runner message)
  (error "no test runner is set: see set-default-test-runner! in SRFI 269"
         (cdr (assq 'type message))))

(define default-test-runner no-test-runner)

;; The default runner applies wherever there is no parameterize around, even if it is set
;; inside of one. So it is not the value of the parameter, but what that calls.
(define current-test-runner
  (make-parameter (lambda (message) (default-test-runner message))))

(define (set-default-test-runner! runner) ; => the previous one
  (unless (procedure? runner) (error "test runner is not a procedure" runner))
  (let ((previous default-test-runner))
    (set! default-test-runner runner)
    previous))

(define (send-message type key entity . rest)
  ((current-test-runner) (cons (cons 'type type) (cons (cons key entity) rest))))

(define (check-description description)
  (unless (string? description) (error "description is not a string" description)))

;;; Assertions

(define assertion-context (make-parameter '()))

(define-syntax is
  (syntax-rules ()
    ((_ expression)
     (run-assertion (lambda () expression) 'expression '()))
    ((_ expression description)
     (run-assertion (lambda () expression) 'expression (list description)))))

(define (run-assertion thunk body descriptions)
  (for-each check-description descriptions)
  (let ((context (assertion-context)))
    (send-message 'runner/run-assertion 'assertion
      (append
        (list (cons 'assertion/body-thunk
                    (lambda () (parameterize ((assertion-context context)) (thunk))))
              (cons 'assertion/body body)
              (cons 'assertion/context context))
        (map (lambda (d) (cons 'assertion/description d)) descriptions)))))

(define-syntax testing
  (syntax-rules ()
    ((_ description body1 body2 ...)
     (call-testing description (lambda () body1 body2 ...)))))

(define (call-testing description thunk)
  (check-description description)
  (parameterize ((assertion-context (append (assertion-context) (list description))))
    (thunk)))

;;; Tests and suites

(define-syntax metadata
  (syntax-rules ()
    ((_ . rest) (syntax-error "metadata is not in its place" (metadata . rest)))))

;; body of a procedure, which may have nothing in it
(define-syntax lambda-body
  (syntax-rules ()
    ((_ formals) (lambda formals (if #f #f)))
    ((_ formals body ...) (lambda formals body ...))))

(define-syntax test-loader
  (syntax-rules (metadata)
    ((_ description () (metadata alist) body ...)
     (make-test-loader (lambda-body (context) body ...) description alist))
    ((_ description () body ...)
     (make-test-loader (lambda-body (context) body ...) description '()))
    ((_ description ((... id? context)) (metadata alist) body ...)
     (make-test-loader (lambda-body (context) body ...) description alist))
    ((_ description ((... id? context)) body ...)
     (make-test-loader (lambda-body (context) body ...) description '()))))

(define-syntax test
  (syntax-rules ()
    ((_ . rest) ((test-loader . rest)))))

(define-syntax suite-loader
  (syntax-rules (metadata)
    ((_ description (metadata alist) body ...)
     (make-suite-loader (lambda-body () body ...) description alist))
    ((_ description body ...)
     (make-suite-loader (lambda-body () body ...) description '()))))

(define-syntax suite
  (syntax-rules ()
    ((_ . rest) ((suite-loader . rest)))))

(define-syntax define-suite
  (syntax-rules ()
    ((_ (name) . rest)
     (define name (suite-loader (symbol->string 'name) . rest)))))

(define (make-loader type key entity)
  (define (load alist) (send-message type key entity (cons 'load/metadata alist)))
  (case-lambda (() (load '())) ((alist) (load alist))))

(define (make-test-loader procedure description alist)
  (check-description description)
  (make-loader 'runner/load-test 'test
    (list (cons 'test/body-procedure procedure)
          (cons 'test/description description)
          (cons 'test/metadata alist))))

(define-procedure-tag tag-suite-loader suite-loader? suite-loader-entity)

(define (make-suite-loader thunk description alist)
  (check-description description)
  (let ((entity (list (cons 'suite/body-thunk thunk)
                      (cons 'suite/description description)
                      (cons 'suite/metadata alist))))
    (tag-suite-loader entity (make-loader 'runner/load-suite 'suite entity))))

;;; Predicates

(define (alist-with? obj key1 key2)
  (and (list? obj)
       (let loop ((l obj) (found1 #f) (found2 #f))
         (if (null? l)
             (and found1 found2)
             (and (pair? (car l))
                  (loop (cdr l)
                        (or found1 (eq? (caar l) key1))
                        (or found2 (eq? (caar l) key2))))))))

(define (test? obj) (alist-with? obj 'test/body-procedure 'test/description))
(define (suite? obj) (alist-with? obj 'suite/body-thunk 'suite/description))

))
