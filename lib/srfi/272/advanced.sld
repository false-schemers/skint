; SPDX-FileCopyrightText: 2026 Sergei Egorov
;
; SPDX-License-Identifier: MIT

; Advanced Pretty Printing library

(define-library (srfi 272 advanced)
  (import (scheme base) (scheme char) (scheme cxr)
    (scheme case-lambda) (scheme inexact) (scheme file)
    (scheme read) (scheme write))

  ; we need to be able to modify global parameters
  (import (srfi 39))

  ; char-width, returning #f 0 1 2
  (import (srfi 272 measure))
  ; color support
  (import (srfi 272 colorize))

  ; extra imports depending on library availability
  ; TODO: add num vector srfis here
  ; programs compiled by Skomp are also skint, but have no numerical vectors other
  ; than bytevectors; they don't claim byte order, while the interpreter always does
  (cond-expand
    (skint (import (only (skint) box? box unbox)))
    (else))
  (cond-expand
    ((and skint (or little-endian big-endian))
     (import (only (skint) numvector? numvector-length numvector-ref
       make-numvector numvector-set!)))
    (else))
  ; hash tables for eq?, if there are any; see make-eq-table below
  (cond-expand
    ((library (skint eqtab))
     (import (only (skint eqtab) make-eqtab eqtab-get! eqtab-put! eqtab-optimize!)))
    (else))


  ; procedures
  (export pp pp* pprint pprint-shared pprint-simple pprint-file
    make-pprint-generator)

  ; configuration
  (export pretty-style lookup-pp-style add-pp-style pretty-hook
    lookup-pp-hook add-pp-hook rmac-pp-hook glst-pp-hook
    bvec-pp-hook atom-pp-hook)

  ; parameters
  (export pp-width pp-circle pp-graph pp-radix pp-length
    pp-level pp-lines pp-indent pp-tab pp-max-tab pp-miser-width
    pp-inline-width pp-brackets pp-code pp-pretty pp-newline
    pp-color pp-emit pp-tint pp-decorate pp-styles pp-hooks)

  (begin
    (define (cv-width x)
      (if (and (number? x) (exact? x) (> x 0))
          x
          (error "invalid value for pp-width" x)))
    (define pp-width (make-parameter 80 cv-width))

    ; detect and mark cyclic substructure
    (define (cv-boolean x) (not (not x)))
    (define pp-circle (make-parameter #t cv-boolean))

    ; detect and mark shared/cyclic substructure
    (define pp-graph (make-parameter #f cv-boolean))

    ; radix for (at least) exact integers; 2, 8, 10, 16 are supported
    ; if not 10, prefix is printed when needed to keep numbers readable
    ; inexact numbers printed in a system-dependent machine-readable way
    ; #f value allows implementation to use different radices as it sees fit
    ; #t asks for the original notation of numbers read from a file if it is known;
    ; it is up to the reader to keep it, so there is no difference from #f here
    (define (cv-radix x)
      (case x
        ((2 8 10 16 #f #t) x)
        (else (error "invalid value for pp-radix" x))))
    (define pp-radix (make-parameter #f cv-radix))

    ; #f or max numbers of subitems to display in a sequence
    (define (cv-length x)
      (if (or (not x) (and (number? x) (exact? x) (>= x 0)))
          x
          (error "invalid value for pp-length" x)))
    (define pp-length (make-parameter #f cv-length)) ; no limit

    ; a string to display when a sequence is cut short
    (define (cv-length-stub x)
      (if (string? x)
          x
          (error "invalid value for pp-length-stub" x)))
    (define pp-length-stub
      (make-parameter "..." cv-length-stub))

    ; #f or max depth of subitems to display in a sequence
    (define (cv-level x)
      (if (or (not x) (and (number? x) (exact? x) (>= x 0)))
          x
          (error "invalid value for pp-level" x)))
    (define pp-level (make-parameter #f cv-level)) ; no limit

    ; a string to display when a nested element is cut short
    ; #t value means "use Chez-like object shells"
    (define (cv-level-stub x)
      (if (or (string? x) (eq? x #t))
          x
          (error "invalid value for pp-level-stub" x)))
    (define pp-level-stub (make-parameter #t cv-level-stub))

    ; if not #f, cut the printing when N lines are printed
    (define (cv-lines x)
      (if (or (not x) (and (number? x) (exact? x) (>= x 1)))
          x
          (error "invalid value for pp-lines" x)))
    (define pp-lines (make-parameter #f cv-lines)) ; no limit

    ; a string to display when printing is cut short
    ; #t value means "use pp-length-stub with CL-like closers"
    (define (cv-lines-stub x)
      (if (or (string? x) (eq? x #t))
          x
          (error "invalid value for pp-lines-stub" x)))
    (define pp-lines-stub (make-parameter ".." cv-lines-stub))

    ; initial indent (first line assumption) -- call it pp-indent?
    (define (cv-indent x)
      (if (and (number? x) (exact? x) (>= x 0))
          x
          (error "invalid value for pp-indent" x)))
    (define pp-indent (make-parameter 0 cv-indent))

    ; standard indentation within special forms in spaces
    ; from the start of the first subform after form's open paren
    ; if 0, all subforms are aligned vertically as in data printing
    (define (cv-tab x)
      (if (and (number? x) (exact? x) (>= x 0))
          x
          (error "invalid value for pp-tab" x)))
    (define pp-tab (make-parameter 1 cv-tab))

    ; custom if-style aligned indentation for short symbols
    ; e.g. 4 allows vertically align args of 'if', 'or', 'and' but not 'cond'
    (define (cv-max-tab x)
      (if (and (number? x) (exact? x) (>= x 0))
          x
          (error "invalid value for pp-max-tab" x)))
    (define pp-max-tab (make-parameter 4 cv-max-tab))

    ; #f or remaining amount of space before width to switch to the
    ; compact ('miser') printing mode with minimal indents
    (define (cv-miser-width x)
      (if (or (not x) (and (number? x) (exact? x) (>= x 0)))
          x
          (error "invalid value for pp-miser-width" x)))
    (define pp-miser-width (make-parameter 20 cv-miser-width))

    ; #f or max. length of an inline expression from its first char to last;
    ; if its length is longer than that, expression will print on multiple lines
    ; cf. Chez: pretty-one-line-limit, 50
    (define (cv-inline-width x)
      (if (or (not x) (and (number? x) (exact? x) (>= x 0)))
          x
          (error "invalid value for pp-inline-width" x)))
    (define pp-inline-width (make-parameter 60 cv-inline-width))

    ; print square brackets around selected subforms
    (define pp-brackets (make-parameter #f cv-boolean))

    ; print argument obj as code, opposed to data
    (define pp-code (make-parameter #t cv-boolean))

    ; if false, prints in a single line with 1 space for separation, observing all flags
    ; other than those related to spacing and line wrapping (pp-width and others)
    (define pp-pretty (make-parameter #t cv-boolean))

    ; if #f, newline is NOT added to the last char of printed representation (cf. write)
    (define pp-newline (make-parameter #t cv-boolean))

    ; #f (no color), #t (default color), or semantic color mapper
    (define (cv-color x)
      (cond ((or (not x) (semantic-color-mapper? x)) x)
            ((eq? x #t) default-semantic-color-mapper)
            (else (error "invalid value for pp-color" x))))
    (define pp-color (make-parameter #f cv-color))

    (define (cv-emit x)
      (if (procedure? x) x (error "invalid value for pp-emit" x)))
    (define pp-emit (make-parameter write-string cv-emit))

    (define (cv-tint x)
      (if (procedure? x) x (error "invalid value for pp-tint" x)))
    (define pp-tint (make-parameter write-string cv-tint))

    ; a procedure that finds comments of an object; as atoms can't be told apart,
    ; it can be paired with a procedure that finds comments of an atom by the
    ; pair that holds it in its car, e.g. a cell of the enclosing list
    (define (cv-decorate x)
      (if (or (boolean? x) (procedure? x)
              (and (pair? x) (procedure? (car x)) (procedure? (cdr x))))
          x
          (error "invalid value for pp-decorate" x)))
    (define pp-decorate (make-parameter #t cv-decorate))

    ; formatting style registry (opaque object)
    (define pp-styles (make-parameter '()))

    (define (lookup-pp-style styles key)
      (cond ((assq key styles) => cdr) (else #f)))

    ; style object validator
    (define (valid-style? obj)
      (define (valid-fmt-tail? x)
        (or (and (memq x '(body spread fill h* dc* ec* fc* lc*)) #t)
            (and (pair? x) (eq? (car x) 'i?) (valid-fmt-tail? (cdr x)))
            (and (pair? x) (valid-fmt? (car x)) (valid-fmt-tail? (cdr x)))))
      (define (valid-fmt? x)
        (or (and (memq x '(k i h d dc e ec f fc l lc)) #t)
            (valid-fmt-tail? x)))
      (and (pair? obj) (eq? (car obj) '_)
           (valid-fmt-tail? (cdr obj))))

    ; adding a style to the explicit hook registry
    (define (add-pp-style styles key style)
      (if style
          (if (valid-style? style)
              (alist-addv key style styles)
              (error "invalid style object" style))
          (alist-remv key styles)))

    ; public interface to formatting style registry
    (define pretty-style
      (case-lambda
        ((key) (lookup-pp-style (pp-styles) key))
        ; ability to change global parameter is in SRFI 39, we rely on it here
        ((key style)
         (pp-styles (add-pp-style (pp-styles) key style)))))


    ; predicate-based hooks for nonstandard data
    (define pp-hooks (make-parameter '()))

    (define (lookup-pp-hook hooks test)
      (cond ((assv test hooks) => cdr) (else #f)))

    ; adding a hook to the explicit hook registry; #t (the default) means that test
    ; is a procedure that returns a hook, #f removes the association
    (define (add-pp-hook hooks test . opt-hook)
      (define hook (if (null? opt-hook) #t (car opt-hook)))
      (cond ((not hook) (alist-remv test hooks))
            ((not (or (eq? hook #t) (pair? hook)))
             (error "invalid hook object" hook))
            ((assv test hooks)
             (alist-addv test hook hooks)) ; replaces at its original pos
            (else (cons (cons test hook) hooks)))) ; adds to front

    ; generalized list hook constructor
    (define (glst-pp-hook pfx tolf toxf sfx)
      (list 'gl pfx tolf toxf sfx))

    ; binary vector hook constructor
    (define (bvec-pp-hook pfx lenf reff sfx)
      (list 'bv pfx lenf reff sfx))

    ; atomic hook constructor
    (define (atom-pp-hook sh? widf wrtf)
      (list 'at sh? widf wrtf))

    ; generalized read macro hook constructor
    (define (rmac-pp-hook pfx reff tomf)
      (list 'rm pfx reff tomf))

    ; convenient lookup/installation of hooks
    (define (pretty-hook pred . args)
      (let ((hooks (pp-hooks)))
        (if (null? args)
            (lookup-pp-hook hooks pred)
            (pp-hooks (add-pp-hook hooks pred (car args))))))


    ; eq table, similar to R6RS(?) eq-hashtable; the portable one is an alist
    ; NB: better use native eq hash table if available!
    ) ; begin

  (cond-expand
    ((library (skint eqtab))
     (begin
       ; eqtab with the number of additions left before it is checked for size
       (define (make-eq-table) (cons 17 (make-eqtab)))

       (define (table-ref ht key default) (eqtab-get! (cdr ht) key default))

       (define (table-set! ht key val)
         (eqtab-put! (cdr ht) key val)
         (set-car! ht (- (car ht) 1))
         (when (= (car ht) 0)
           (set-cdr! ht (eqtab-optimize! (cdr ht)))
           (set-car! ht (quotient (vector-length (cdr ht)) 2))))))
    (else
     (begin
       (define (make-eq-table) (cons 'table '()))

       (define (table-ref ht key default)
         (cond ((assq key (cdr ht)) => cdr) (else default)))

       (define (table-set! ht key val)
         (let ((pair (assq key (cdr ht))))
           (if pair
               (set-cdr! pair val)
               (set-cdr! ht (cons (cons key val) (cdr ht))))))))) ; else, cond-expand

  (begin

    ; functional modifications of alists

    (define (alist-addv key val alist)
      (let loop ((l alist))
        (cond ((null? l) (list (cons key val)))
              ((eqv? key (caar l))
               (if (equal? val (cdar l)) l (cons (cons key val) (cdr l))))
              (else
               (let ((rest (loop (cdr l))))
                 (if (eq? rest (cdr l)) l (cons (car l) rest)))))))

    (define (alist-remv key alist)
      (let loop ((l alist))
        (cond ((null? l) l)
              ((eqv? key (caar l)) (cdr l))
              (else
               (let ((rest (loop (cdr l))))
                 (if (eq? rest (cdr l)) l (cons (car l) rest)))))))

    ; in Unicode setting takes 0-wide and 2-wide chars into account
    (define (string-width s)
      (define char-width (char-width-procedure))
      (define n (string-length s))
      (let loop ((i 0) (w 0))
        (if (= i n)
            w
            (let* ((ch (string-ref s i)) (cw (char-width ch)))
              (loop (+ i 1) (+ w (or cw (if (char<? ch #\space) 2 7))))))))

    (define (quoted-string-width s) (+ 2 (string-width s)))

    ; width of written representation (slow but exact)
    ; TODO: use write-simple for chars? Old chibi fails to write
    ; control chars using their names
    (define (written-width x)
      (let* ((p (open-output-string)) ; slow but exact
             (s (begin (write x p) (get-output-string p))))
        (close-output-port p)
        (string-width s)))

    ; check if printing x without spacing would interfere with read macro
    (define (interferes-with-splicing-macro? x)
      (and (symbol? x)
           (let ((s (symbol->string x)))
             (and (> (string-length s) 0) (char=? (string-ref s 0) #\@)))))

    ; this list should contain rmacs supported by the reader by default
    ; dde is a change of quasiquotation depth inside; #f for macros defined by hooks
    ; means that the element is printed the same way as what is around the macro
    ; NB: last boolean param is hsv, "has splicing variant"
    (define builtin-read-macros
      '((quote "'" 0 #f)
        (quasiquote "`" 1 #f)
        (unquote "," -1 #t)
        (unquote-splicing ",@" -1 #f)))

    ; the body of the formatter is embeded into pp to allow direct
    ; access to the external parameters through the local environment
    ; instead of threading them through the code
    (define (pp sexp . rest)
      (define-values (*port* kv*)
        (if (and (pair? rest) (output-port? (car rest)))
            (values (car rest) (cdr rest))
            ; if port is not given as optional, look for the kw
            (values (current-output-port) rest)))

      ; we use parameters themselves as keys: they are unique procedures
      ; note: pp only searches for and calls parameters it *knows*, not
      ; arbitrary args!!
      (define (kval args param . oconv)
        (define conv (if (pair? oconv) (car oconv) (lambda (x) x)))
        (let loop ((a args))
          (cond ((null? a) (param)) ; already converted, no need for conv
                ((and (pair? (cdr a)) (eq? (car a) param)) (conv (cadr a)))
                ((and (pair? (cdr a)) (procedure? (car a))) (loop (cddr a)))
                (else (error "invalid pp parameter list" a)))))

      ; bring in all external parameters as lexical vars
      (define *width* (kval kv* pp-width cv-width))
      (define *circle* (kval kv* pp-circle cv-boolean))
      (define *graph* (kval kv* pp-graph cv-boolean))
      (define *radix*
        (let ((r (kval kv* pp-radix cv-radix))) (if (number? r) r 10)))
      (define *length* (kval kv* pp-length cv-length))
      (define *level* (kval kv* pp-level cv-level))
      (define *lines* (kval kv* pp-lines cv-lines))
      (define *indent* (kval kv* pp-indent cv-indent))
      (define *tab* (kval kv* pp-tab cv-tab))
      (define *max-tab* (kval kv* pp-max-tab cv-max-tab))
      (define *miser-width*
        (kval kv* pp-miser-width cv-miser-width))
      (define *inline-width*
        (kval kv* pp-inline-width cv-inline-width))
      (define *brackets* (kval kv* pp-brackets cv-boolean))
      (define *code* (kval kv* pp-code cv-boolean))
      (define *pretty* (kval kv* pp-pretty cv-boolean))
      (define *newline*
        (and *pretty* (kval kv* pp-newline cv-boolean)))
      (define *color* (kval kv* pp-color cv-color))
      (define *length-stub*
        (kval kv* pp-length-stub cv-length-stub))
      (define *level-stub* (kval kv* pp-level-stub cv-level-stub))
      (define *lines-stub* (kval kv* pp-lines-stub cv-lines-stub))
      (define *emit* (kval kv* pp-emit cv-emit))
      (define *tint* (kval kv* pp-tint cv-tint))
      (define *decorate* (kval kv* pp-decorate cv-decorate))
      (define *styles* (kval kv* pp-styles)) ; todo: conv- check!
      (define *hooks* (kval kv* pp-hooks)) ; todo: conv- check!

      ; number of newlines produced so far (used by *lines* limit)
      (define newline-count 0)
      ; #f or exit handler (used by *lines* limit)
      (define exit-handler #f)
      ; #f or currently applied semantic color
      (define current-sc #f)

      ; params to be zeroed if we are within *miser-width* from *width*
      (define (std-indent-miser ind)
        (if (and ind (>= (+ ind *miser-width*) *width*)) 0 *tab*))
      (define std-indent
        (if *miser-width* std-indent-miser (lambda (ind) *tab*)))
      (define (alt-indent-miser ind)
        (if (and ind (>= (+ ind *miser-width*) *width*))
            0
            *max-tab*))
      (define alt-indent
        (if *miser-width* alt-indent-miser (lambda (ind) *max-tab*)))

      ; indentation ind is either an exact nonnegative integer or #f meaning
      ; "we are printing inline code, so it doesn't matter"
      ; safe increment for indentation (handles #f)
      (define (ind+ i n) (and i (+ i n)))

      ; initial environment and cutoff machinery
      ; level/length environment is #f or a pair (cur-index . cur-level)
      (define nop (lambda (v) v))
      (define non (if *length* (lambda (v) (cons 0 (cdr v))) nop))
      (define step
        (if *length* (lambda (v) (cons (+ (car v) 1) (cdr v))) nop))
      (define incp
        (lambda (v)
          (cons 0 (cons (+ (cadr v) 1) (cons ")" (cddr v))))))
      (define incb
        (lambda (v)
          (cons 0 (cons (+ (cadr v) 1) (cons "]" (cddr v))))))
      (define nest (if (or *level* *lines*) incp non))
      (define nestb (if (or *level* *lines*) incb non))
      ; improper tail is not a step ahead of the previous element!
      (define back (lambda (v) (cons (- (car v) 1) (cdr v))))
      (define nocut (lambda (v) #f))
      (define cuti?
        (if *length* (lambda (v) (>= (car v) *length*)) nocut))
      (define cutd?
        (if *level* (lambda (v) (>= (cadr v) *level*)) nocut))
      (define env (list 0 0)) ; ignored if no cutoffs are set
      (define cuti-wid (string-width *length-stub*))
      (define cutd-widf
        (if (string? *level-stub*)
            (let ((w (string-width *level-stub*)))
              (lambda (x)
                (dispatch-on-type x (lambda (pfx reff tomf dde hsv) w)
                  (lambda (pfx tolf toxf sfx) w)
                  (lambda (pfx lenf reff sfx) w)
                  (lambda (sh? widf wrtf) (widf x))))) ; atom
            (lambda (x)
              (dispatch-on-type x
                (lambda (pfx reff tomf dde hsv)
                  (+ (string-width pfx) cuti-wid))
                (lambda (pfx tolf toxf sfx)
                  (+ (string-width pfx) cuti-wid (string-width sfx)))
                (lambda (pfx lenf reff sfx)
                  (+ (string-width pfx) cuti-wid (string-width sfx)))
                (lambda (sh? widf wrtf) (widf x)))))) ; atom

      ; pp-decorate procedure expects an S-expression and returns either #f or
      ; a pair (tail-comment head-comment ...) where tail comment can be #f
      ; if there is at least one head-comment. Comments are strings that
      ; start with a semicolon and contain no newline chars; empty string
      ; in place of a head comment stands for an empty line
      ; an optional second procedure does the same for an atom, given a pair that
      ; holds it; if it is there, the first procedure is not called for atoms
      (define decorate
        (and *pretty*
             (if (pair? *decorate*)
                 (car *decorate*)
                 (and (procedure? *decorate*) *decorate*))))
      (define decorate-atom
        (and *pretty* (pair? *decorate*) (cdr *decorate*)))
      ; can different occurrences of x be the same object?
      (define (atomic? x)
        (cond ((pair? x) #f)
              ((string? x) (= (string-length x) 0))
              ((vector? x) (= (vector-length x) 0))
              ((bytevector? x) (= (bytevector-length x) 0))
              ((or (null? x) (not-shareable? x)) #t)
              (else ; hooks know the answer
               (dispatch-on-type x (lambda (pfx reff tomf dde hsv) #f)
                 (lambda (pfx tolf toxf sfx) #f)
                 (lambda (pfx lenf reff sfx) #f)
                 (lambda (sh? widf wrtf) (not sh?))))))
      ; copies made by mark-shared, paired with the original objects
      (define origins (make-eq-table))
      (define (add-origin! copy x)
        (when decorate (table-set! origins copy x))
        copy)
      ; printed as a prefix followed by a single element?
      (define (prefix-list? lst sfx)
        (and (string=? sfx "") (pair? lst) (null? (cdr lst))))
      ; if x is printed as a prefix (e.g. quote) followed by a single element,
      ; returns a list of that element, otherwise returns an empty list
      (define (prefixed x)
        (cond ((or (string? x)
                   (and (pair? x) ; most of the lists are not like (quote x)
                        (not (and (symbol? (car x)) (pair? (cdr x)) (null? (cddr x))))))
               '())
              ((shared-mark? x)
               (let-values (((first? id val) (shared-unmark x)))
                 (if first? (prefixed val) '())))
              (else
               (dispatch-on-type x
                 (lambda (pfx reff tomf dde hsv) (list (reff x)))
                 (lambda (pfx tolf toxf sfx)
                   (if (string=? sfx "")
                       (let ((l (tolf x))) (if (prefix-list? l sfx) l '()))
                       '()))
                 (lambda (pfx lenf reff sfx) '())
                 (lambda (sh? widf wrtf) '())))))
      ; comments of a prefixed element are treated as if they belong to the
      ; whole; this is a list of such elements inside of the current one
      (define hoisted '())
      ; set to measure things as if there are no comments
      (define no-comments? #f)
      ; this procedure returns either #f or a pair of lists of comments
      ; (tails . heads); cell is a pair that has x in its car, or #f
      (define (original x)
        (table-ref origins x x))
      (define (decorations x cell)
        (cond ((or (not decorate) no-comments?) #f)
              ((and decorate-atom (atomic? x)) ; most of the elements go here
               (let ((d (and cell (decorate-atom (original cell)))))
                 (and (pair? d)
                      (cons (if (car d) (list (car d)) '()) (cdr d)))))
              ((memq x hoisted) #f)
              ((shared-mark? x)
               (let-values (((first? id val) (shared-unmark x)))
                 (and first? (decorations val cell))))
              (else
               (let*
                 ((d (decorate (original x)))
                  (ts (if (and (pair? d) (car d)) (list (car d)) '()))
                  (hs (if (pair? d) (cdr d) '()))
                  (l (prefixed x))
                  (di (and (pair? l) (decorations (car l) #f))))
                 (cond ((and (not d) (not di)) #f)
                       (di (cons (append (car di) ts) (append hs (cdr di))))
                       ((pair? d) (cons ts hs))
                       (else #f))))))
      (define (tails d) (if d (car d) '()))
      ; head comments, if there are any; empty lines alone do not count
      (define (heads d)
        (let loop ((l (if d (cdr d) '())))
          (cond ((null? l) '())
                ((string=? (car l) "") (loop (cdr l)))
                (else (cdr d)))))
      ; tail comments of already printed elements; they wait for the end of
      ; the line, so closing parens can be added before them
      (define pending '())
      ; prints element decorated with d; its head comments are already printed
      (define (print-element x ind v d print)
        (cond ((not d) (print x ind v))
              (else
               (let ((saved hoisted))
                 (set! hoisted
                   (let loop ((l (prefixed x)))
                     (if (pair? l) (cons (car l) (loop (prefixed (car l)))) '())))
                 (print x ind v)
                 (set! hoisted saved)
                 (set! pending (append pending (tails d)))))))
      ; is line break needed before the next element, decorated with d?
      (define (break? d) (or (pair? pending) (pair? (heads d))))

      ; shortcut output routines used below
      ; note that all output logically goes through emit or tint
      (define (emit s) (*emit* s *port*)) ; ~ (write-string s *port*))
      (define (tint s) (*tint* s *port*)) ; ~ (write-string s *port*))
      (define emit-written
        (if (eq? *emit* write-string) ; default not changed?
            (lambda (x) (write x *port*)) ; no funny stuff
            (lambda (x)
              (let* ((p (open-output-string))
                     (s (begin (write x p) (get-output-string p))))
                (*emit* s *port*)))))
      (define (emit-atom x)
        (if (and (number? x) (exact? x) (not (= *radix* 10)))
            (let ((s (number->string x *radix*)))
              (emit "#")
              (emit (case *radix* ((2) "b") ((8) "o") ((16) "x")))
              (emit s))
            (emit-written x)))
      (define (emit-newline v)
        (set! newline-count (+ newline-count 1))
        (cond ((and exit-handler (eqv? newline-count *lines*))
               (when *lines-stub*
                 (emit " ")
                 (emit (if (string? *lines-stub*) *lines-stub* *length-stub*))
                 (do ((t (cddr v) (cdr t))) ((null? t)) (emit (car t))))
               (emit "\n")
               (exit-handler #f))
              (else (emit "\n"))))
      (define (indent ind)
        (do ((i 0 (+ i 1))) ((>= i ind)) (emit " ")))
      (define (emit-comment c) (emit-px (list 'comment c)))
      ; first pending comment ends the current line, the rest go below
      (define (emit-pending ind v)
        (when (pair? pending)
          (let ((ts pending))
            (set! pending '())
            (emit " ")
            (emit-comment (car ts))
            (for-each
              (lambda (c) (emit-newline v) (indent ind) (emit-comment c))
              (cdr ts)))))
      ; head comments start at ind and take a line each
      (define (emit-heads ind v hs)
        (for-each
          (lambda (c) (emit-comment c) (emit-newline v) (indent ind))
          hs))
      ; inserts single space if ind is #f; otherwise prints newline and indents to ind
      ; optional arg is a list of head comments of the next element; if there are
      ; any, or there are pending comments, ind should not be #f
      (define (space ind v . opt)
        (define hs (if (pair? opt) (car opt) '()))
        (define csc current-sc)
        (when csc (emit/sc-end csc))
        (cond ((not ind) (emit " "))
              (else
               (emit-pending ind v)
               (emit-newline v)
               (indent ind)
               (emit-heads ind v hs)))
        (when csc (emit/sc-start csc)))
      ; prints head comments of the first element: they go right after the paren
      (define (space-first ind v d)
        (let loop ((hs (heads d)))
          (cond ((or (not ind) (null? hs)))
                ((string=? (car hs) "") (loop (cdr hs)))
                (else
                 (let ((csc current-sc))
                   (when csc (emit/sc-end csc))
                   (emit-heads ind v hs)
                   (when csc (emit/sc-start csc)))))))
      (define (emit-lpar) (emit "("))
      (define (emit-rpar) (emit ")"))
      (define (emit-lbra) (emit (if *brackets* "[" "(")))
      (define (emit-rbra) (emit (if *brackets* "]" ")")))
      (define (emit-cuti) (emit *length-stub*))
      (define print-cutd
        (if (string? *level-stub*) ; CL-like model
            (lambda (x bk?)
              (dispatch-on-type x
                (lambda (pfx reff tomf dde hsv) (emit *level-stub*))
                (lambda (pfx tolf toxf sfx) (emit *level-stub*))
                (lambda (pfx lenf reff sfx) (emit *level-stub*))
                (lambda (sh? widf wrtf) (emit/wrtf wrtf x)))) ; atoms
            ; Chez-like model: print "shell" of the object
            (lambda (x bk?)
              (cond ((and bk? (pair? x)) (emit-lbra) (emit-cuti) (emit-rbra))
                    (else
                     (dispatch-on-type x
                       (lambda (pfx reff tomf dde hsv) (emit pfx) (emit-cuti))
                       (lambda (pfx tolf toxf sfx)
                         (emit pfx)
                         (emit-cuti)
                         (emit sfx))
                       (lambda (pfx lenf reff sfx)
                         (emit pfx)
                         (emit-cuti)
                         (emit sfx))
                       (lambda (sh? widf wrtf) (emit/wrtf wrtf x))))))))
      ; colorized versions of emit primitives
      (define (emit/sc-start-nop sc) 42)
      (define (emit/sc-end-nop sc) 42)
      (define (emit/sc-start-real sc)
        (set! current-sc sc)
        (tint (semantic-color->start-string sc *color*)))
      (define (emit/sc-end-real sc)
        (set! current-sc #f)
        (tint (semantic-color->end-string sc *color*)))
      (define emit/sc-start
        (if *color* emit/sc-start-real emit/sc-start-nop))
      (define emit/sc-end
        (if *color* emit/sc-end-real emit/sc-end-nop))
      (define (emit-atom/sc-stub x sc) (emit-atom x))
      (define (emit-atom/sc-real x sc)
        (emit/sc-start-real sc)
        (emit-atom x)
        (emit/sc-end-real sc))
      (define emit-atom/sc
        (if *color* emit-atom/sc-real emit-atom/sc-stub))
      (define (emit-px px)
        (let loop ((px px))
          (cond ((and (pair? px) (string? (car px)))
                 (emit (car px))
                 (loop (cdr px)))
                ((and (pair? px) (symbol? (car px)) (pair? (cdr px))
                      (string? (cadr px)))
                 (cond (current-sc (emit (cadr px))) ; e.g. in quoted data
                       (else
                        (emit/sc-start (car px))
                        (emit (cadr px))
                        (emit/sc-end (car px))))
                 (loop (cddr px))))))
      (define (emit/wrtf wrtf x)
        (define px (wrtf x *radix*))
        (if (pair? px) (emit-px px) (emit-atom x)))
      ; same, but uses sc if x does not come with its own colors; sc can be #f
      (define (emit/wrtf/sc wrtf x sc)
        (define px (wrtf x *radix*))
        (cond ((and (pair? px) (symbol? (car px))) (emit-px px))
              (else
               (when sc (emit/sc-start sc))
               (if (pair? px) (emit-px px) (emit-atom x))
               (when sc (emit/sc-end sc)))))

      ; locating hooks and calling handlers
      ; 'normalizes' input objects to simplify and sync all phases
      (define (dispatch-on-type x retm retl retv reta)
        (let loop ((al *hooks*))
          (cond ((null? al) ; dispatch on builtins
                 (cond ((and (pair? x) (symbol? (car x)) (pair? (cdr x)) (null? (cddr x))
                             (assq (car x) builtin-read-macros))
                        =>
                        (lambda (l)
                          (retm (cadr l) cadr (lambda (x) (list (car l) x)) (caddr l)
                                (cadddr l))))
                       ((pair? x) (retl "(" (lambda (x) x) (lambda (x) x) ")"))
                       ((vector? x) (retl "#(" vector->list list->vector ")"))
                       ((string? x) ; shareable atomic
                        (reta #t quoted-string-width (lambda (x radix) x)))
                       ((bytevector? x) ; NB: contents non-markable!
                        (retv "#u8(" bytevector-length bytevector-u8-ref ")"))
                       (else (reta #f atom-width (lambda (x radix) x)))))
                (((caar al) x) =>
                 (lambda (res)
                   (let ((hk (if (eq? (cdar al) #t) res (cdar al))))
                     (unless (pair? hk) (error "invalid hook!"))
                     (case (car hk)
                       ; read macro: rmac-pp-hook pfx reff tomf
                       ((rm) (apply retm (append (cdr hk) '(#f #f))))
                       ; list-like: glst-pp-hook pfx tolf toxf sfx
                       ((gl) (apply retl (cdr hk)))
                       ; binary vector: bvec-pp-hook pfx lenf reff sfx
                       ((bv) (apply retv (cdr hk)))
                       ; atomic: atom-pp-hook sh? widf wrtf
                       ((at) (apply reta (cdr hk)))
                       ; todo: pre-check, this shouldn't happen!
                       (else (error "invalid hook!"))))))
                (else (loop (cdr al))))))

      ; graph sharing/cycles detection
      ; NB: if pp-graph is off, pp-circle determines if it is called with cycles-only? #t
      ; or not at all. If pp-graph is on, mark-shared is called with cycles-only? #f
      (define unique (list 'shared-mark))
      (define (shared-mark? x)
        (and (vector? x) (= (vector-length x) 4)
             (eq? (vector-ref x 0) unique)))
      (define (shared-mark first? count x)
        (vector unique first? count x))
      (define (shared-unmark m)
        (values (vector-ref m 1) (vector-ref m 2) (vector-ref m 3)))
      (define (not-shareable? x)
        (or (symbol? x) (number? x) (boolean? x) (char? x)))
      (define (mark-shared sexp env cycles-only?)
        (let ((counts (make-eq-table)) (marks? #f))
          (let scan ((x sexp) (v env))
            (unless (not-shareable? x)
              (dispatch-on-type x
                (lambda (pfx reff tomf dde hsv)
                  (unless (cutd? v)
                    (let ((c (table-ref counts x 0)))
                      (table-set! counts x (+ c 1))
                      ; Caveat: surprisingly, no v nesting is done here!
                      ; That's how CL and Chez treat their abbreviations
                      (if (= c 0) (scan (reff x) v) (set! marks? #t)))))
                (lambda (pfx tolf toxf sfx)
                  (unless (cutd? v)
                    (let ((c (table-ref counts x 0)))
                      (table-set! counts x (+ c 1))
                      (if (= c 0)
                          (let ((l (tolf x)))
                            (when (pair? l)
                              (scan (car l) (nest v))
                              (let ((l (cdr l)) (v (step v)))
                                (unless (and (cuti? v) (pair? l)) (scan l v)))))
                          (set! marks? #t)))))
                (lambda (pfx lenf reff sfx)
                  (let ((c (table-ref counts x 0)))
                    (table-set! counts x (+ c 1))
                    (if (> c 0) (set! marks? #t))))
                (lambda (sh? widf wrtf)
                  (when sh?
                    (let ((c (table-ref counts x 0)))
                      (table-set! counts x (+ c 1))
                      (if (> c 0) (set! marks? #t))))))))
          ; optionally detect cycles in O(N)
          (when (and marks? cycles-only?)
            (set! marks? #f)
            (let find-cycles ((x sexp) (v env) (up '()))
              (unless (not-shareable? x)
                (let ((c (table-ref counts x 0)))
                  (cond ((eq? c 'cycle))
                        ((memq x up)
                         (table-set! counts x 'cycle)
                         (set! marks? #t))
                        ((eq? c 'visited))
                        (else
                         (let ((up (if (> c 1) (cons x up) up)))
                           (table-set! counts x 'visited)
                           (dispatch-on-type x
                             (lambda (pfx reff tomf dde hsv)
                               (unless (cutd? v) (find-cycles (reff x) v up)))
                             (lambda (pfx tolf toxf sfx)
                               (unless (cutd? v)
                                 (let ((l (tolf x)))
                                   (when (pair? l)
                                     (find-cycles (car l) (nest v) up)
                                     (let ((l (cdr l)) (v (step v)))
                                       (unless (and (cuti? v) (pair? l))
                                         (find-cycles l v up)))))))
                             (lambda (pfx lenf reff sfx) 42) (lambda (sh? widf wrtf) 42)))))))))
          ; rebuild x with sharing marks as needed in O(N)
          (if marks?
              (let ((ids (make-eq-table)) (next-id 0))
                (define (rebuild x v)
                  (if (not-shareable? x)
                      x
                      (let ((c (table-ref counts x 0)))
                        (if (if cycles-only? (eq? c 'cycle) (> c 1))
                            (cond ((table-ref ids x #f) =>
                                   (lambda (id) (shared-mark #f id x)))
                                  (else
                                   (let ((id next-id))
                                     (set! next-id (+ next-id 1))
                                     (table-set! ids x id)
                                     (shared-mark #t id (recur x v)))))
                            (recur x v)))))
                (define (recur x v)
                  (dispatch-on-type x
                    (lambda (pfx reff tomf dde hsv)
                      (if (cutd? v)
                          x
                          (let* ((e (reff x)) (ne (rebuild e v)))
                            (if (eq? e ne) x (add-origin! (tomf ne) x)))))
                    (lambda (pfx tolf toxf sfx)
                      (if (cutd? v)
                          x
                          (let ((l (tolf x)))
                            (if (pair? l)
                                (let*
                                  ((h (rebuild (car l) (nest v)))
                                   (t
                                    (let ((l (cdr l)) (v (step v)))
                                      (if (and (cuti? v) (pair? l)) l (rebuild l v)))))
                                  (if (and (eq? h (car l)) (eq? t (cdr l)))
                                      x
                                      (add-origin! (toxf (cons h t)) x)))
                                x))))
                    (lambda (pfx lenf reff sfx) x) (lambda (sh? widf wrtf) x)))
                (rebuild sexp env))
              sexp)))

      ; guess print length of atoms -- better be fast than exact
      ; call directly only in cases that don't need override
      ; TODO: we can cache some non-trivial cases
      (define ln-of-10 2.302585092994046)
      (define (atom-width x)
        (cond ((or (null? x) (boolean? x)) 2)
              ((symbol? x) (string-width (symbol->string x))) ; inexact
              ((string? x) (quoted-string-width x)) ; may be inexact
              ((and (char? x) (char<=? #\! x #\~)) 3)
              ((and (= *radix* 10) (integer? x) (exact? x)) ; don't print bignums
               (cond ((<= 0 x 9) 1)
                     ((<= -9 x 99) 2)
                     ((<= -99 x 999) 3)
                     ((> x 0) (exact (ceiling (/ (log (+ x 0.1)) ln-of-10))))
                     (else
                      (+ 1 (exact (ceiling (/ (log (- 0.1 x)) ln-of-10)))))))
              ((and (= *radix* 10) (rational? x) (exact? x))
               (+ (atom-width (numerator x)) 1 (atom-width (denominator x))))
              ((assv x '((#\tab . 5) (#\newline . 9) (#\space . 7))) => cdr)
              ((and (number? x) (exact? x) (not (= *radix* 10)))
               (+ 2 (string-length (number->string x *radix*))))
              (else (written-width x))))

      ; we calculate width on S-exps directly; this is far from exact,
      ; but should do for our purposes. Stops early if cap is reached,
      ; returning a value larger than cap. Doing it this way helps to
      ; keep fit-ind width calculations O(1) by input size
      ; make counter from an indent, considering width and inline limit
      (define cmake
        (let ((il (if *inline-width* *inline-width* *width*)))
          (lambda (ind)
            (let ((n (if ind (min (- *width* ind) il) +inf.0)))
              (list n #f (if ind (+ ind n) 0))))))
      ; subtract n from c in-place, returning false if we felll below 0
      (define (csub c n)
        (>= (begin (set-car! c (- (car c) n)) (car c)) 0))
      (define (cdup c) (list (car c) #f (caddr c)))
      ; line comments: nothing fits on the same line after a tail comment, but closing
      ; parens can be moved before it; counters are marked when this happens
      (define (cfail c)
        (set-car! c -1)
        (set-car! (cdr c) 'failed)
        #f)
      (define (cmark! c d)
        (when (pair? (tails d)) (set-car! (cdr c) 'marked))
        #t)
      (define (cmarked? c) (eq? (cadr c) 'marked))
      ; comments inside of x should not move it to another line; if it is only them
      ; that made x not fit into n columns after a space, returns the column to print
      ; x at, and leaves no space after it
      (define (stay-column x c n v)
        (and (eq? (cadr c) 'failed)
             (begin (set-car! c n) (set-car! (cdr c) #f) (csub c 1))
             (let ((col (- (caddr c) (car c))))
               (set! no-comments? #t)
               (let ((fits? (fits? x c v)))
                 (set! no-comments? #f)
                 (set-car! c -1)
                 (and fits? col)))))
      (define (fits-mark? x c v)
        (let-values (((first? id val) (shared-unmark x)))
          (and (csub c (+ (atom-width id) 2))
               (if first? (fits? val c v) (csub c 0)))))
      (define (fits-read-macro? x c v pfx elt)
        (and (csub c (string-width pfx)) (fits? elt c v))) ; caveat: no nesting here!
      (define (fits-element? x cell c v)
        (let ((d (decorations x cell)))
          (if (pair? (heads d)) (cfail c) (and (fits? x c v) (cmark! c d)))))
      (define (fits-tail? lst c v)
        (let loop ((sep 0) (l lst) (v v))
          (cond ((null? l) #t)
                ((cmarked? c) (cfail c))
                ((not (pair? l)) (and (csub c 3) (fits-element? l #f c (back v))))
                ((cuti? v) (csub c (+ sep cuti-wid)))
                (else
                 (and (csub c sep) (fits-element? (car l) l c v)
                      (loop 1 (cdr l) (step v)))))))
      (define (fits-list-like? x c v pfx lst sfx)
        (and (csub c (+ (string-width pfx) (string-width sfx)))
             (if (and (prefix-list? lst sfx) (not (cuti? (nest v))))
                 (fits? (car lst) c (nest v)) ; comments go before the prefix
                 (fits-tail? lst c (nest v)))))
      (define (fits-vector-like? x c v pfx lenf reff sfx)
        (and (csub c (+ (string-width pfx) (string-width sfx)))
             (let loop ((sep 0) (i 0) (v (nest v)) (n (lenf x)))
               (cond ((= i n) #t)
                     ((cuti? v) (csub c (+ sep cuti-wid)))
                     (else
                      (and (csub c sep) (fits? (reff x i) c v)
                           (loop 1 (+ i 1) (step v) n)))))))
      ; NB: comments of x itself do not count, they are up to the caller
      (define (fits? x c v)
        (cond ((shared-mark? x) (fits-mark? x c v))
              ((cutd? v) (csub c (cutd-widf x)))
              (else
               (dispatch-on-type x
                 (lambda (pfx reff tomf dde hsv)
                   (fits-read-macro? x c v pfx (reff x)))
                 (lambda (pfx tolf toxf sfx)
                   (fits-list-like? x c v pfx (tolf x) sfx))
                 (lambda (pfx lenf reff sfx)
                   (fits-vector-like? x c v pfx lenf reff sfx))
                 (lambda (sh? widf wrtf) (csub c (widf x)))))))
      (define (fits-flat-or-stacked? x c v sr)
        (define c0 (cdup c))
        (define (fits*/stack? l v)
          (cond ((null? l) (set-car! c 0) sr)
                ((fits? (car l) (cdup c0) v)
                 (fits*/stack? (cdr l) (step v)))
                (else #f)))
        (or (fits? x c v)
            (and (not (cutd? v)) (list? x) (csub c0 1)
                 (fits*/stack? x (nest v)))))
      (define (fit-ind x ind v)
        (if (or (not ind) (fits? x (cmake ind) v)) #f ind))

      (define (print-mark x ind v print)
        (let-values (((first? id x) (shared-unmark x)))
          (emit "#")
          (emit (number->string id))
          (emit (if first? "=" "#"))
          (when first?
            (let ((ilen (atom-width id)))
              (print x (ind+ ind (+ ilen 2)) v)))))

      (define (print-read-macro x ind v pfx hsv elt print)
        (define sep
          (and hsv (interferes-with-splicing-macro? elt) " "))
        (emit pfx)
        (when sep (emit sep))
        (let ((ind (ind+ ind (+ (string-width pfx) (if sep 1 0)))))
          (print elt ind v))) ; Caveat: no nesting!

      ; prints dot and the improper tail x of a list; c is a counter for
      ; the rest of the line
      (define (print-rest x ind c v print)
        (define d (decorations x #f))
        (cond ((break? d)
               (space ind v (heads d))
               (emit ". ")
               (print-element x (ind+ ind 2) v d print))
              ((or (not ind)
                   (and (csub c 3)
                        (if (cuti? v) (csub c cuti-wid) (fits? x c v))))
               (emit " . ")
               (print-element x #f v d print))
              (else
               (space ind v)
               (emit ".")
               (let ((ind1 (fit-ind x (ind+ ind 2) v)))
                 (space (and ind1 ind) v)
                 (print-element x (and ind1 ind) v d print)))))

      ; fill-style printing of (possibly improper) list contents
      ; if lst is atom, prints dot before it; v is env for lst head
      ; NB: adjacent closers may cause last line overflow!
      (define (print*/fill lst ind v restoff print . prints)
        (define (fitsi? e c v)
          (if (cuti? v) (csub c cuti-wid) (fits? e c v)))
        (define (cari l v) (if (cuti? v) 42 (car l)))
        (define prt* (cons print prints))
        (define (deci l v) (if (cuti? v) #f (decorations (car l) l)))
        (define (cdrp prt*) (if (null? (cdr prt*)) prt* (cdr prt*)))
        ; loop invariant: d is e's decorations; its head comments are printed
        (define (ploop l e d v ind ind1 indi c prt*)
          (if (cuti? v) (emit-cuti) (print-element e indi v d (car prt*)))
          (cond ((cuti? v))
                ((null? (cdr l)))
                ((not (pair? (cdr l)))
                 (print-rest (cdr l) ind c (back v) (car prt*)))
                (else
                 (let*
                   ((l (cdr l)) (v (step v)) (e (cari l v)) (d (deci l v))
                    (n (car c)))
                   (cond ((and (not (break? d)) (csub c 1) (fitsi? e c v))
                          (space #f v)
                          (ploop l e d v ind ind1 #f c (cdrp prt*)))
                         ((and (not (break? d)) (stay-column e c n v)) =>
                          (lambda (col)
                            (space #f v)
                            (ploop l e d v ind ind1 col c (cdrp prt*))))
                         (else
                          (let ((c (cmake ind1)))
                            (space ind1 v (heads d))
                            (fitsi? e c v)
                            (ploop l e d v ind ind1 ind1 c (cdrp prt*)))))))))
        (cond ((null? lst))
              ((not (pair? lst))
               (print-rest lst ind (cmake ind) (back v) print))
              (else
               (let* ((e (cari lst v)) (c (cmake ind)) (d (deci lst v)))
                 (space-first ind v d)
                 (fitsi? e c v) ; need to bump c!
                 (ploop lst e d v ind (ind+ ind restoff) ind c prt*)))))

      ; regular one-per-line-on-overflow printing of list contents
      ; if lst is atom, prints dot before it; v is env for lst head;
      ; prin1 is used to print first subexpression, print for the rest;
      ; optional spread? flag forces insertion of extra newline between forms;
      ; if decorations for element forms exist, they are used if stack
      ; printing is in effect, together with empty lines
      (define (print*/body lst ind v prin1 print . osp)
        (define hs0 (if (and (pair? osp) (car osp)) '("") '()))
        (let loop ((first? #t) (lst lst) (v v) (prt prin1))
          (cond ((null? lst))
                ((not (pair? lst)) ; TODO: better miser wrap?
                 (let ((d (decorations lst #f)))
                   (cond ((break? d) (print-rest lst ind #f (back v) print-datum))
                         (else
                          (emit " . ")
                          (print-element lst (ind+ ind 3) (back v) d
                            print-datum)))))
                ((cuti? v) (unless first? (space ind v)) (emit-cuti))
                (else
                 (let* ((x (car lst)) (d (decorations x lst)))
                   (if first?
                       (space-first ind v d)
                       (space ind v (if d (cdr d) hs0)))
                   (print-element x ind v d prt)
                   (loop #f (cdr lst) (step v) print))))))

      (define (print-list-like x ind v pfx lst sfx print)
        (let ((ind (fit-ind x ind v)))
          (emit pfx)
          (let ((ind (ind+ ind (string-width pfx))) (v (nest v)))
            (cond ((and (prefix-list? lst sfx) (not (cuti? v)))
                   (print (car lst) ind v)) ; comments are already printed
                  ((vector? x) ; hack: fill-print vectors
                   (print*/fill lst ind v 0 print))
                  (else (print*/body lst ind v print print))))
          (emit sfx)))

      ; fill-style binary vector printing: saves verical space
      ; NB: adjacent closers may cause last-line overflow!
      (define (print-vector-like x ind v pfx lenf reff sfx print)
        (define (fitsi? e c v)
          (if (cuti? v) (csub c cuti-wid) (fits? e c v)))
        (define (refi x i v) (if (cuti? v) 42 (reff x i)))
        (emit pfx)
        (let
          ((n (lenf x))
           (ind (ind+ ind (string-width pfx)))
           (v (nest v)))
          (unless (= 0 n)
            (let ((e (refi x 0 v)) (c (cmake ind)))
              (fitsi? e c v) ; we'll print anyway, just bump c!
              ; loop invariant: i is e's index, v is e's env
              (let loop ((i 0) (e e) (v v) (indi ind) (c c))
                (if (cuti? v) (emit-cuti) (print e indi v))
                (unless (or (= i (- n 1)) (cuti? v))
                  (let* ((i (+ i 1)) (v (step v)) (e (refi x i v)))
                    (cond ((and (csub c 1) (fitsi? e c v))
                           (space #f v)
                           (loop i e v #f c))
                          (else
                           (let ((c (cmake ind)))
                             (space ind v)
                             (fitsi? e c v)
                             (loop i e v ind c))))))))))
        (emit sfx))

      (define (print-datum x ind v)
        (cond ((shared-mark? x) (print-mark x ind v print-datum))
              ((cutd? v) (print-cutd x #f)) ; no brackets w/o fmt!
              (else
               (dispatch-on-type x
                 (lambda (pfx reff tomf dde hsv)
                   (print-read-macro x ind v pfx hsv (reff x) print-datum))
                 (lambda (pfx tolf toxf sfx)
                   (print-list-like x ind v pfx (tolf x) sfx print-datum))
                 (lambda (pfx lenf reff sfx)
                   (print-vector-like x ind v pfx lenf reff sfx print-datum))
                 (lambda (sh? widf wrtf) (emit/wrtf wrtf x))))))

      (define (atom-semantic-color x qsym?)
        (cond ((not *color*) #f)
              ((symbol? x) (and qsym? 'literal))
              ((number? x) 'number)
              ((string? x) 'string)
              ((char? x) 'char)
              (else 'literal)))

      (define (print-literal x ind v)
        (cond ((shared-mark? x) (print-mark x ind v print-literal))
              ((cutd? v) (print-cutd x #f)) ; no brackets w/o fmt!
              (else
               (dispatch-on-type x
                 (lambda (pfx reff tomf dde hsv)
                   (print-read-macro x ind v pfx hsv (reff x) print-literal))
                 (lambda (pfx tolf toxf sfx)
                   (print-list-like x ind v pfx (tolf x) sfx print-literal))
                 (lambda (pfx lenf reff sfx)
                   (print-vector-like x ind v pfx lenf reff sfx print-datum))
                 (lambda (sh? widf wrtf)
                   (emit/wrtf/sc wrtf x (atom-semantic-color x #t)))))))

      (define (print-template x ind v de)
        (define (subprt de)
          (if (<= de 0)
              (lambda (x ind v)
                (define csc current-sc)
                (when csc (emit/sc-end csc))
                (print-exp x ind v)
                (when csc (emit/sc-start csc)))
              (lambda (x ind v) (print-template x ind v de))))
        (cond ((shared-mark? x) (print-mark x ind v (subprt de)))
              ((cutd? v) (print-cutd x #f)) ; no brackets w/o fmt!
              (else
               (dispatch-on-type x
                 (lambda (pfx reff tomf dde hsv)
                   (print-read-macro x ind v pfx hsv (reff x)
                     (subprt (+ de (or dde 0)))))
                 (lambda (pfx tolf toxf sfx)
                   (print-list-like x ind v pfx (tolf x) sfx (subprt de)))
                 (lambda (pfx lenf reff sfx)
                   (print-vector-like x ind v pfx lenf reff sfx (subprt de)))
                 (lambda (sh? widf wrtf) (emit/wrtf wrtf x))))))

      (define (print-keyword x ind v)
        (cond ((symbol? x) (emit-atom/sc x 'keyword))
              (else (print-datum x ind v))))

      (define (print-formals x ind v)
        (cond ((symbol? x) (emit-atom/sc x 'formal))
              ((and (pair? x) (symbol? (car x)))
               (let ((ind (fit-ind x ind v)))
                 (emit-lpar)
                 (print*/fill x (ind+ ind 1) (nest v) 0 print-formals)
                 (emit-rpar)))
              (else (print-datum x ind v))))

      (define (print-def-head x ind v)
        (cond ((symbol? x) (emit-atom/sc x 'defined))
              ((and (pair? x) (symbol? (car x)))
               (let ((ind (fit-ind x ind v)))
                 (emit-lpar)
                 (let ((ind (ind+ ind 1))) ; standard indent, as in applications
                   (print*/fill x ind (nest v) (std-indent ind) print-def-head
                     print-formals))
                 (emit-rpar)))
              (else (print-datum x ind v))))

      (define (print-def-heads x ind v)
        (cond ((symbol? x) (emit-atom/sc x 'defined))
              ((and (pair? x) (symbol? (car x)))
               (let ((ind (fit-ind x ind v)))
                 (emit-lpar)
                 (print*/fill x (ind+ ind 1) (nest v) 0 print-def-head)
                 (emit-rpar)))
              (else (print-datum x ind v))))

      ; default list exp printer; precondition: x is a pair
      (define (print-app x ind v kw?)
        (let ((ind (fit-ind x ind v)))
          (emit-lpar)
          (let ((ind (ind+ ind 1)) (v (nest v)))
            (if (and (symbol? (car x)) (pair? (cdr x)) (not (cuti? v)))
                (let ((oplen (atom-width (car x))))
                  (if (and (< oplen (alt-indent ind)) ; ind = len + 1 space
                           (null? (heads (decorations (car x) x)))
                           (or (cuti? (step v))
                               (null? (heads (decorations (cadr x) (cdr x))))))
                      (let ((ind1 (ind+ ind (+ 1 oplen))))
                        (print-element (car x) ind v (decorations (car x) x)
                          (lambda (x ind v)
                            (if kw? (emit-atom/sc x 'keyword) (emit-atom x))))
                        ; tail comment of the operator does not move arguments
                        (space (if (pair? pending) ind1 #f) v)
                        (print*/fill (cdr x) ind1 (step v) 0 print-exp))
                      (print*/fill x ind v (std-indent ind)
                        (if kw? print-keyword print-exp) print-exp)))
                (print*/fill x ind v (std-indent ind) print-exp)))
          (emit-rpar)))

      ; clause printer, prin1 is used for the head
      (define (print-clause x ind v prin1)
        (let ((ind (fit-ind x ind v)))
          (cond ((shared-mark? x) (print-mark x ind v print-exp))
                ((cutd? v) (print-cutd x #t)) ; brackets!
                ((and (list? x) (= (length x) 3) (eq? (car x) 'else)
                      (eq? (cadr x) '=>)) ; (else => *)
                 (emit-lbra)
                 (print*/fill x (ind+ ind 1) (nestb v) 0 print-keyword
                   print-keyword print-exp)
                 (emit-rbra))
                ((and (list? x) (= (length x) 3) (eq? (cadr x) '=>)) ; (* => *)
                 (emit-lbra)
                 (print*/fill x (ind+ ind 1) (nestb v) 0 prin1 print-keyword
                   print-exp)
                 (emit-rbra))
                ((and (pair? x) (eq? (car x) 'else))
                 (emit-lbra)
                 (print*/body x (ind+ ind 1) (nestb v) print-keyword print-exp)
                 (emit-rbra))
                ((pair? x)
                 (emit-lbra)
                 (print*/body x (ind+ ind 1) (nestb v) prin1 print-exp)
                 (emit-rbra))
                (else (print-datum x ind v)))))

      (define (print-exp-clause x ind v)
        (print-clause x ind v print-exp))

      ; clause block printer, prin1 is used for each clause's head
      (define (print-clauses x ind v prin1)
        (define (print x ind v) (print-clause x ind v prin1))
        (let ((ind (fit-ind x ind v)))
          (cond ((shared-mark? x) (print-mark x ind v print-exp))
                ((cutd? v) (print-cutd x #f)) ; no brackets!
                ((pair? x)
                 (emit-lpar)
                 (print*/body x (ind+ ind 1) (nest v) print print)
                 (emit-rpar))
                (else (print-datum x ind v)))))

      (define (print-exp x ind v)
        (cond ((shared-mark? x) (print-mark x ind v print-exp))
              ((cutd? v) (print-cutd x #f)) ; no brackets w/o fmt!
              (else
               (dispatch-on-type x
                 (lambda (pfx reff tomf dde hsv)
                   (cond ((not dde)
                          (print-read-macro x ind v pfx hsv (reff x) print-exp))
                         ((<= dde 0)
                          (let ((sc (if (= dde 0) 'literal 'warning)))
                            (emit/sc-start sc)
                            (print-read-macro x ind v pfx hsv (reff x) print-datum)
                            (emit/sc-end sc)))
                         (else
                          (emit/sc-start 'literal)
                          (print-read-macro x ind v pfx hsv (reff x)
                            (lambda (x ind v) (print-template x ind v dde)))
                          (emit/sc-end 'literal))))
                 (lambda (pfx tolf toxf sfx)
                   (let ((l (tolf x)))
                     (if (and (eq? l x) (pair? l)) ; regular pair
                         (print-list-exp l ind v)
                         (print-list-like x ind v pfx l sfx print-datum))))
                 (lambda (pfx lenf reff sfx)
                   (print-vector-like x ind v pfx lenf reff sfx print-datum))
                 (lambda (sh? widf wrtf)
                   (emit/wrtf/sc wrtf x (atom-semantic-color x #f)))))))

      (define (print-list-exp x ind v)
        (cond ((not (symbol? (car x))) (print-app x ind v #f))
              ((lookup-pp-style *styles* (car x)) =>
               (lambda (fmt)
                 (if (eq? (cdr fmt) 'fill)
                     (print-app x ind v #t) ; special case
                     (print/fmt (cons 'k (cdr fmt)) x ind v))))
              (else (print-app x ind v #f))))

      (define (print/fmt fmt x ind v)
        (let ((ind (fit-ind x ind v)))
          (case fmt
            ((k) (print-keyword x ind v))
            ((h) (print-def-head x ind v))
            ((h*) (print-def-heads x ind v))
            ((d) (print-datum x ind v))
            ((dc) (print-clause x ind v print-datum))
            ((dc*) (print-clauses x ind v print-datum))
            ((e) (print-exp x ind v))
            ((ec) (print-clause x ind v print-exp))
            ((ec*) (print-clauses x ind v print-exp))
            ((f i) (print-formals x ind v))
            ((fc) (print-clause x ind v print-formals))
            ((fc*) (print-clauses x ind v print-formals))
            ((l) (print-literal x ind v))
            ((lc) (print-clause x ind v print-literal))
            ((lc*) (print-clauses x ind v print-literal))
            (else ; list of formats
             (cond ((pair? x)
                    (emit-lpar)
                    (print/fmt* x (ind+ ind 1) (nest v) fmt)
                    (emit-rpar))
                   (else (print-datum x ind v)))))))

      ; print via atomic tail format
      ; if lst is atom, prints dot before it; v is env for lst head
      (define (print/fmt-tail lst ind v fmt)
        (define print
          (case fmt
            ((dc*)
             (lambda (x ind v) (print-clause x ind v print-datum)))
            ((ec*) (lambda (x ind v) (print-clause x ind v print-exp)))
            ((fc*)
             (lambda (x ind v) (print-clause x ind v print-formals)))
            ((lc*)
             (lambda (x ind v) (print-clause x ind v print-literal)))
            (else print-exp)))
        (print*/body lst ind v print print (eq? fmt 'spread)))

      ; format-controlled printing of (possibly improper) list contents
      ; if lst is atom, prints dot before it; v is env for lst head
      ; NB: adjacent closers may cause last line overflow!
      (define (print/fmt* lst ind v fmt*)
        (define roff (std-indent ind))
        (define (fitsi? e c v)
          (if (cuti? v) (csub c cuti-wid) (fits? e c v)))
        (define (fitsfsi? e c v sr)
          (if (cuti? v)
              (csub c cuti-wid)
              (fits-flat-or-stacked? e c v sr)))
        (define (cari l v) (if (cuti? v) 42 (car l)))
        (define (deci l v) (if (cuti? v) #f (decorations (car l) l)))
        (define (fmcdr fmt*) (if (pair? fmt*) (cdr fmt*) fmt*))
        (define (prcar fmt* x ind v)
          (cond ((not (pair? fmt*)) (print-exp x ind v))
                ((shared-mark? x) (print-mark x ind v print-exp))
                ((cutd? v) (print-cutd x (memq (car fmt*) '(dc ec))))
                (else (print/fmt (car fmt*) x ind v))))
        (define (pind l e v ind ind1)
          (define nv (step v))
          (define aoff
            (and (eq? l lst) (symbol? e)
                 (null? (heads (deci (cdr l) nv)))
                 (let ((oplen (atom-width e)))
                   (and (< oplen (alt-indent ind)) (+ 1 oplen)))))
          (define ind2 (if aoff (ind+ ind aoff) ind1))
          ; just 1 space if alt, unless there is a tail comment
          (space (if (and aoff (null? pending)) #f ind2) v)
          ind2)
        ; loop invariant: d is e's decorations; its head comments are printed
        (define (ploop l e d v ind ind1 indi c fmt*)
          (if (and (pair? fmt*) (eq? (car fmt*) 'i?))
              (if (symbol? e) ; optional id is present, use it
                  (pnext l e d v ind ind1 indi c (cons 'i (cdr fmt*)))
                  (ploop l e d v ind ind1 indi c (cdr fmt*)))
              (pnext l e d v ind ind1 indi c fmt*)))
        (define (pnext l e d v ind ind1 indi c fmt*)
          (if (cuti? v)
              (emit-cuti)
              (print-element e indi v d
                (lambda (x ind v) (prcar fmt* x ind v))))
          (cond ((cuti? v))
                ((null? (cdr l)))
                ((not (pair? (cdr l)))
                 (print-rest (cdr l) ind c (back v) print-datum))
                ((memq (fmcdr fmt*) '(dc* ec* fc* lc* body spread)) ; stacked tail
                 (let ((ind2 (pind l e v ind ind1)))
                   (print/fmt-tail (cdr l) ind2 (step v) (fmcdr fmt*))))
                (else
                 (let*
                   ((ll l) (le e) (l (cdr l)) (v (step v)) (e (cari l v))
                    (d (deci l v)) (br? (break? d)) (n (car c)))
                   (cond ((and ind (null? (heads d)) (eq? ll lst) (symbol? le) (equal? '(k fc* . body) fmt*)
                               (let ((oplen (atom-width le)))
                                 (and (< oplen (alt-indent ind)) (csub c 1)
                                      (fitsfsi? e c v (+ oplen 1)))))
                          =>
                          (lambda (r)
                            (define indr (if (integer? r) (ind+ ind r) #f))
                            (space
                              (if (pair? pending) (ind+ ind (+ (atom-width le) 1)) #f)
                              v)
                            (ploop l e d v ind ind1 indr c (fmcdr fmt*))))
                         ((and (not br?) (csub c 1) (fitsi? e c v))
                          (space #f v)
                          (ploop l e d v ind ind1 #f c (fmcdr fmt*)))
                         ((and (not br?) (stay-column e c n v)) =>
                          (lambda (col)
                            (space #f v)
                            (ploop l e d v ind ind1 col c (fmcdr fmt*))))
                         (else
                          (let ((c (cmake ind1)))
                            (space ind1 v (heads d))
                            (fitsi? e c v)
                            (ploop l e d v ind ind1 ind1 c (fmcdr fmt*)))))))))
        (cond ((null? lst))
              ((not (pair? lst))
               (print-rest lst ind (cmake ind) v print-datum))
              (else
               (let* ((e (cari lst v)) (c (cmake ind)) (d (deci lst v)))
                 (space-first ind v d)
                 (fitsi? e c v) ; need to bump c!
                 (ploop lst e d v ind (ind+ ind roff) ind c fmt*)))))

      (let* ((pg (if *graph* 2 (if *circle* 1 0)))
             (x (if (> pg 0) (mark-shared sexp env (= pg 1)) sexp))
             (ind (if *pretty* *indent* #f))
             (print (if *code* print-exp print-datum)))
        (define (print-top)
          (let ((d (decorations x #f)))
            (space-first ind env d)
            (print-element x ind env d print)
            ; without a newline, comment would hide what is printed next
            (when *newline* (emit-pending ind env))))
        (if *lines*
            (call/cc (lambda (k) (set! exit-handler k) (print-top)))
            (print-top))
        (when *newline* (emit-newline env))))

    ; accepts a keyword-value list as last argument
    (define (pp* obj arg . args)
      (define (cons* arg . args)
        (let loop ((xs (cons arg args)))
          (if (null? (cdr xs))
              (car xs)
              (cons (car xs) (loop (cdr xs))))))
      (apply pp obj (apply cons* arg args)))

    ; overrides pp-graph/pp-circle params; will hang on cycles
    ; this one is the fastest of them all
    (define (pprint-simple obj . rest)
      (define-values (port kv*)
        (if (and (pair? rest) (output-port? (car rest)))
            (values (car rest) (cdr rest))
            (values (current-output-port) rest)))
      (pp* obj port pp-graph #f pp-circle #f kv*))

    ; overrides pp-graph/pp-circle params; only marks cycles
    ; spends time on detecting shared structures, and more on cycles
    (define (pprint obj . rest)
      (define-values (port kv*)
        (if (and (pair? rest) (output-port? (car rest)))
            (values (car rest) (cdr rest))
            (values (current-output-port) rest)))
      (pp* obj port pp-graph #f pp-circle #t kv*))

    ; overrides pp-graph/pp-circle param; marks all shared
    ; this one is actually faster than pprint
    (define (pprint-shared obj . rest)
      (define-values (port kv*)
        (if (and (pair? rest) (output-port? (car rest)))
            (values (car rest) (cdr rest))
            (values (current-output-port) rest)))
      (pp* obj port pp-graph #t pp-circle #t kv*))

    ; map for Emacs-like file variables, mapped to parameters
    ; see https://www.gnu.org/software/emacs/manual/html_node/emacs/Specifying-File-Variables.html
    (define file-key-map
      `((pp-width: unquote pp-width)
        (fill-column: unquote pp-width) ; Emacs standard
        (pp-inline-width: unquote pp-inline-width)
        (pp-miser-width: unquote pp-miser-width)
        (pp-tab: unquote pp-tab)
        (pp-max-tab: unquote pp-max-tab)
        (pp-brackets: unquote pp-brackets)))

    ; reads input file, pretty-prints it to output file or current output
    ; top-level line comments are preserved, -*- line is recognized in the header;
    ; pp-indent is applied to the file as a whole: all lines of the output but the very
    ; first one are shifted by it; empty lines are left empty
    (define (pprint-file ifn . rest)
      (define-values (ofn kv*)
        (if (and (pair? rest) (string? (car rest)))
            (values (car rest) (cdr rest))
            (values #f rest)))
      (define (getpar pp-xxx)
        (cond ((memq pp-xxx kv*) =>
               (lambda (p) (and (pair? (cdr p)) (cadr p))))
              (else (pp-xxx))))
      (define color (getpar pp-color))
      (define cm
        (if (semantic-color-mapper? color)
            color
            default-semantic-color-mapper))
      (define decorate? (getpar pp-decorate))
      (define emit write-string) ; ignore overrides
      (define tint write-string) ; ignore overrides
      (define indent (getpar pp-indent))
      (define need-indent? #f) ; true at the start of any output line but the first
      (define (emit-indent op)
        (when need-indent?
          (set! need-indent? #f)
          (emit (make-string indent #\space) op)))
      (define (emit-newline op)
        (emit "\n" op)
        (set! need-indent? #t))
      (define (copy-comment line op)
        (emit-indent op)
        (when color
          (tint (semantic-color->start-string 'comment cm) op))
        (emit line op)
        (when color
          (tint (semantic-color->end-string 'comment cm) op))
        (emit-newline op))
      (define (parse-magic-line line)
        (define (skip-while p pred)
          (let ((c (peek-char p)))
            (when (and (not (eof-object? c)) (pred c))
              (read-char p)
              (skip-while p pred))))
        (define (read-or-eof p)
          (define x (guard (ex (else (eof-object))) (read p)))
          (case x ((t) #t) ((nil) #f) (else x)))
        (define (parse-kv p)
          (let* ((key (read-or-eof p)) (m (assq key file-key-map)))
            (and m
                 (let ((val (read-or-eof p)))
                   (and (not (eof-object? val)) (list (cdr m) val))))))
        (define (parse-kvs p)
          (let loop ((kvs '()))
            (skip-while p char-whitespace?)
            (if (eqv? (peek-char p) #\-)
                (reverse kvs)
                (let ((kv (parse-kv p)))
                  (skip-while p char-whitespace?)
                  (when (eqv? (peek-char p) #\;) (read-char p))
                  (loop (if kv (cons kv kvs) kvs))))))
        (call-with-port (open-input-string line)
          (lambda (p)
            (skip-while p (lambda (ch) (char=? ch #\;)))
            (and (eq? (read-or-eof p) '-*-)
                 (let ((kvs (parse-kvs p)))
                   (and (eq? (read-or-eof p) '-*-) (apply append kvs)))))))
      (define (copy-whitespace ip op)
        (let loop ((c (peek-char ip)))
          (when (and (char? c) (char-whitespace? c))
            (read-char ip)
            (cond ((char=? c #\newline) (emit-newline op))
                  (else
                   (unless (char=? c #\return) (emit-indent op))
                   (write-char c op)))
            (loop (peek-char ip)))))
      (define (copy-top-line-comments ip op in-header?)
        (copy-whitespace ip op)
        (when (eqv? (peek-char ip) #\;)
          (let ((line (read-line ip)))
            (cond ((and in-header? (parse-magic-line line)) =>
                   (lambda (kvs)
                     (set! kv* (append kv* kvs))
                     (set! in-header? #f))))
            (copy-comment line op)
            (copy-top-line-comments ip op in-header?))))
      (define (pf ip op)
        (let loop ((in-header? #t))
          (when decorate? (copy-top-line-comments ip op in-header?))
          (let ((obj (read ip)))
            (unless (eof-object? obj)
              (emit-indent op)
              (pp* obj op pp-code #t pp-newline #f kv*)
              (unless decorate? (emit-newline op) (emit-newline op))
              (loop #f)))))
      (call-with-input-file ifn
        (lambda (ip)
          (if (not ofn)
              (pf ip (current-output-port))
              (call-with-output-file ofn (lambda (op) (pf ip op)))))))

    (define (make-ppg sexp . kv*)
      (let ((return #f) (resume #f) (done #f))
        (define (emit s port)
          (call/cc (lambda (k) (set! resume k) (return s))))
        (define (tint s port)
          (call/cc (lambda (k) (set! resume k) (return (list s)))))
        (lambda ()
          (cond (done (eof-object))
                (resume (resume (if #f #f)))
                (else
                 (call/cc
                   (lambda (k)
                     (set! return k)
                     (pp* sexp (current-output-port) pp-emit emit pp-tint tint kv*)
                     (set! done #t)
                     (return (eof-object)))))))))

    (define (make-pprint-generator sexp . kv*)
      (define tint? #t) ; do not filter tint channel
      (let ((gen (apply make-ppg sexp kv*)) (l '()))
        (define (line)
          (let ((s (apply string-append (reverse l)))) (set! l '()) s))
        (lambda ()
          (let loop ((s (gen)))
            (cond ((eof-object? s) (if (null? l) (eof-object) (line)))
                  ((pair? s) ; ("str") passed through the tint channel
                   (when tint? (set! l (cons (car s) l)))
                   (loop (gen)))
                  ((string=? s "\n") (set! l (cons s l)) (line))
                  (else (set! l (cons s l)) (loop (gen))))))))


    ; initialize format pattern registry

    (for-each
      (lambda (x) (pretty-style (car x) (cons '_ (cdr x))))
      '((lambda f . body)
        (define h . body)
        (define-values h* . body)
        (define-syntax h . body)
        (define-library h* . spread)
        (define-record-type h . body)
        (let i? fc* . body)
        (letrec fc* . body)
        (letrec* fc* . body)
        (let* fc* . body)
        (let-values fc* . body)
        (let*-values fc* . body)
        (let-syntax fc* . body)
        (letrec-syntax fc* . body)
        (parameterize fc* . body)
        (with-syntax fc* . body)
        (syntax-rules i? d . ec*)
        (do fc* ec . body)
        (begin . body)
        (if . body)
        (cond . ec*)
        (case e . lc*)
        (when e . body)
        (unless e . body)
        (set! e . fill)
        (and . fill)
        (or . fill)
        (import . fill)
        (delay . fill)
        (guard (f . ec*) . body)
        (case-lambda . fc*)
        (cond-expand . dc*)))


    ; conditionally add s-c read macros and formatters

    (cond-expand
      (syntax-case
       (set! builtin-read-macros
         (append
           '((syntax "#'" 0 #f)
             (quasisyntax "#`" 1 #f)
             (unsyntax "#," -1 #t)
             (unsyntax-splicing "#,@" -1 #f))
           builtin-read-macros))
       (for-each
         (lambda (x) (pretty-style (car x) (cons '_ (cdr x))))
         '((syntax-case e d . ec*)
           (with-syntax ec* . body)
           (identifier-syntax . ec*))))
      (else))

    ; conditionally initialize pp hook registry

    (cond-expand
      (skint
       (pp-hooks
         (add-pp-hook (pp-hooks) box?
           (glst-pp-hook "#&" (lambda (x) (list (unbox x)))
             (lambda (x) (box (car x))) ""))))
      (else))
    (cond-expand
      ((and skint (or little-endian big-endian))
       ; [cco] An element of an f32 or c64 vector is printed as write prints it there,
       ; with the digits a float needs; as a number of its own it would get those of a
       ; double. So ref answers with its text, cut out of a written vector of one element.
       (define-record-type single (make-single text) single? (text single-text))
       (define (single-ref x i)
         (let ((v (make-numvector (numvector? x) 1)) (p (open-output-string)))
           (numvector-set! v 0 (numvector-ref x i))
           (write v p) ; #f32(...) or #c64(...)
           (let ((s (get-output-string p)))
             (make-single (substring s 5 (- (string-length s) 1))))))
       (define single-pp-hook
         (atom-pp-hook #f (lambda (x) (string-length (single-text x)))
           (lambda (x radix) (list (single-text x)))))
       (pp-hooks
         (add-pp-hook (pp-hooks)
           (lambda (x)
             (case (numvector? x)
               ((#f) (and (single? x) single-pp-hook))
               ((0) #f)
               ((1)
                (bvec-pp-hook "#s8(" numvector-length numvector-ref ")"))
               ((2)
                (bvec-pp-hook "#u16(" numvector-length numvector-ref ")"))
               ((3)
                (bvec-pp-hook "#s16(" numvector-length numvector-ref ")"))
               ((4)
                (bvec-pp-hook "#u32(" numvector-length numvector-ref ")"))
               ((5)
                (bvec-pp-hook "#s32(" numvector-length numvector-ref ")"))
               ((6)
                (bvec-pp-hook "#u64(" numvector-length numvector-ref ")"))
               ((7)
                (bvec-pp-hook "#s64(" numvector-length numvector-ref ")"))
               ((10)
                (bvec-pp-hook "#f32(" numvector-length single-ref ")"))
               ((11)
                (bvec-pp-hook "#f64(" numvector-length numvector-ref ")"))
               ((14)
                (bvec-pp-hook "#c64(" numvector-length single-ref ")"))
               ((15)
                (bvec-pp-hook "#c128(" numvector-length numvector-ref ")"))
               ; todo: add 2 to numvector-length for #*0101... bitvec notation
               (else (atom-pp-hook #t written-width (lambda (x radix) x))))))))
      (else))))


