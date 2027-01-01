; SPDX-FileCopyrightText: 2026 Sergei Egorov
;
; SPDX-License-Identifier: MIT

; Fancy Pretty Printing library

(define-library (srfi 272 fancy)
  (import (scheme base) (scheme char) (scheme cxr)
    (scheme case-lambda) (scheme inexact) (scheme file)
    (scheme read) (scheme write))

  ; main machinery
  (import
    (rename (srfi 272 advanced)
      (pprint-file advanced-pprint-file)))
  ; color support
  (import (srfi 272 colorize))

  ; extra imports depending on library availability
  ; TODO: add num vector srfis here
  (cond-expand
    (skint (import (only (skint) box? box unbox)))
    (else))
  ; hash tables for eq?, if there are any; see make-finder below
  (cond-expand
    ((library (skint eqtab))
     (import (only (skint eqtab) make-eqtab eqtab-get! eqtab-put!)))
    (else))

  ; procedures
  (export pp pp* pprint pprint-shared pprint-simple pprint-file
    make-pprint-generator pprint-file/html)

  ; configuration
  (export pretty-style lookup-pp-style add-pp-style pretty-hook
    lookup-pp-hook add-pp-hook rmac-pp-hook glst-pp-hook
    bvec-pp-hook atom-pp-hook)

  ; parameters
  (export pp-width pp-circle pp-graph pp-radix pp-length
    pp-level pp-lines pp-indent pp-tab pp-max-tab pp-miser-width
    pp-inline-width pp-brackets pp-code pp-pretty pp-newline
    pp-color pp-emit pp-tint pp-decorate pp-styles pp-hooks)

  ; takes an alist, returns a procedure that finds a value for the key, or #f
  (cond-expand
    ((library (skint eqtab))
     (begin
       (define (make-finder alist)
         (define tab (make-eqtab #f (+ (* 2 (length alist)) 1)))
         ; if there are several entries for the key, the first one counts
         (for-each (lambda (p) (eqtab-put! tab (car p) (cdr p))) (reverse alist))
         (lambda (x) (eqtab-get! tab x)))))
    (else
     (begin
       (define (make-finder alist)
         (lambda (x) (cond ((assq x alist) => cdr) (else #f)))))))

  (begin
    (define *fold-case* #f)
    (define lpar #\()
    (define lbrk #\[)
    (define rpar #\))
    (define rbrk #\])


    ; numbers in their original notation: if the reader is asked to keep it, it
    ; does not convert numbers at all, so the host does not have to support them;
    ; bytevectors and other numerical vectors are always returned this way, as there
    ; is no need to build them: their elements are either numbers or lexemes
    (define-record-type <lexeme>
      (make-lexeme text elements)
      lexeme?
      (text lexeme-text) ; as found in the source; "#u8(" and such for vectors
      (elements lexeme-elements)) ; #f or vector

    ; this is how they are printed
    (define number-hook
      (atom-pp-hook #f (lambda (x) (string-length (lexeme-text x)))
        (lambda (x radix) (list 'number (lexeme-text x)))))
    (define (lexeme-hook x)
      (cond ((not (lexeme? x)) #f)
            ((not (lexeme-elements x)) number-hook)
            (else
             (bvec-pp-hook (lexeme-text x)
               (lambda (x) (vector-length (lexeme-elements x)))
               (lambda (x i) (vector-ref (lexeme-elements x) i)) ")"))))

    ; #;datum comments are also printed as if they were regular elements
    (define-record-type <datum-comment>
      (make-datum-comment datum)
      datum-comment?
      (datum datum-comment-datum))
    (define datum-comment-hook
      (rmac-pp-hook "#;" datum-comment-datum make-datum-comment))

    ; vectors that have comments inside are listed as (vector prefix . list): when they
    ; are converted to lists, pairs should be the ones known to be keys for comments;
    ; commented numerical vectors are also here, as regular vectors with other prefix
    (define (commented-vector-hook vecs)
      (define find (make-finder vecs))
      (lambda (x)
        (and (vector? x)
             (let ((p (find x)))
               (and p
                    (glst-pp-hook (car p) (lambda (x) (cdr p)) list->vector ")"))))))

    ; does this token look like a decimal number? It should not reject numbers;
    ; accepting a malformed one is ok, as it is going to be printed as is
    (define (numeric-token? s)
      (define n (string-length s))
      (define (at i) (if (< i n) (string-ref s i) #\space))
      (define (digit? c) (char<=? #\0 c #\9))
      (define (rest? i)
        (cond ((>= i n) (not (memv (at (- n 1)) '(#\+ #\-)))) ; 1+ is not a number
              ((or (digit? (at i))
                   (memv (char-downcase (at i))
                     '(#\. #\e #\- #\+ #\/ #\@ #\i #\n #\f #\a)))
               (rest? (+ i 1)))
              (else #f)))
      (define i (if (memv (at 0) '(#\+ #\-)) 1 0))
      (cond ((digit? (at i)) (rest? i))
            ((char=? (at i) #\.) (and (digit? (at (+ i 1))) (rest? i)))
            ((= i 0) #f)
            ((= n 2) (char-ci=? (at 1) #\i))
            (else
             (and (>= n 6)
                  (member (string-downcase (substring s 1 6)) '("inf.0" "nan.0"))
                  (rest? 6)))))

    ; helpers for reading text between expressions

    (define (read-until p stop?)
      (let loop ((l '()))
        (let ((c (peek-char p)))
          (if (or (eof-object? c) (stop? c))
              (list->string (reverse l))
              (loop (cons (read-char p) l))))))

    (define (skip-line-end p) ; if there is nothing else on the line
      (let ((c (peek-char p)))
        (when (and (char? c) (char-whitespace? c))
          (read-char p)
          (unless (char=? c #\newline) (skip-line-end p)))))

    ; called after #|, returns complete text of the comment
    (define (read-block-comment p)
      (define op (open-output-string))
      (define (next)
        (let ((c (read-char p)))
          (when (eof-object? c)
            (error "decorated reader:" "end of file in #| comment"))
          (write-char c op)
          c))
      (write-string "#|" op)
      (let loop ((c (next)) (depth 1))
        (cond ((and (char=? c #\|) (eqv? (peek-char p) #\#))
               (next)
               (when (> depth 1) (loop (next) (- depth 1))))
              ((and (char=? c #\#) (eqv? (peek-char p) #\|))
               (next)
               (loop (next) (+ depth 1)))
              (else (loop (next) depth))))
      (get-output-string op))

    ; the reader returns this after a top-level directive such as #!fold-case
    (define directive (list 'directive))

    ; returns an object, comments of its parts, comments of atoms, and a list of
    ; commented vectors; line comments around the object are left to the caller.
    ; If hash? is true, # that starts the object is already read; if lexical? is true,
    ; numbers are returned as lexemes; if comments? is true, #; comments are returned
    ; as elements of lists
    (define (read-decorated port hash? lexical? comments?)
      (define (r-error p msg . args)
        (apply error "decorated reader:" msg args))

      ; can different occurrences of form be the same object?
      ; NB: this should agree with the printer
      (define (atomic? form)
        (cond ((pair? form) #f)
              ((string? form) (= (string-length form) 0))
              ((vector? form) (= (vector-length form) 0))
              (else
               (or (null? form) (symbol? form) (number? form) (boolean? form)
                   (char? form)
                   (and (lexeme? form) (not (lexeme-elements form)))))))

      (define (comment? hc) (not (string=? hc "")))
      (define (any-comment? hc*)
        (and (pair? hc*) (or (comment? (car hc*)) (any-comment? (cdr hc*)))))

      ; atoms can't be used as keys, so their comments are keyed by the pairs that
      ; hold them; empty lines are ignored to keep the second list short
      (define decorations '())
      (define atom-decorations '())
      (define last-atom-decoration #f) ; waits for its pair
      (define commented-vectors '())
      (define (decorate! form hc* tc)
        (cond ((not (atomic? form))
               (when (or tc (pair? hc*))
                 (set! decorations
                   (cons (cons form (cons tc hc*)) decorations))))
              ((or tc (any-comment? hc*))
               (set! last-atom-decoration (cons tc hc*)))))

      (define-values (reader-token? close-paren close-bracket dot)
        (let ((rtm (list 'reader-token)))
          (values
            (lambda (form) (and (pair? form) (eq? (car form) rtm)))
            (cons rtm "right parenthesis") (cons rtm "right bracket")
            (cons rtm "dot"))))

      (define (ws-tail p)
        (let ((c (peek-char p)))
          (cond ((eqv? c #\newline) (read-char p) #f) ; end of tail
                ((and (char? c) (char-whitespace? c))
                 (read-char p)
                 (ws-tail p))
                ((eqv? c #\;) (read-line p))
                (else #f))))

      ; reads the element after a prefix such as quote: the rest of the line is
      ; left alone, so tail comment goes to the whole form
      (define (sub-read-prefixed p) (sub-read-carefully p #f))

      ; for places where only one object is expected: #; comments are ignored there
      (define (sub-read-datum p . opt)
        (let ((form (apply sub-read p opt)))
          (if (datum-comment? form) (apply sub-read-datum p opt) form)))

      (define (sub-read-carefully p . opt)
        (let ((form (apply sub-read-datum p opt)))
          (cond ((eof-object? form) (r-error p "unexpected end of file"))
                ((reader-token? form)
                 (r-error p "unexpected token" (cdr form)))
                (else form))))

      (define (char-delimiter? c)
        (or (char-whitespace? c) (char=? c lpar) (char=? c rpar)
            (char=? c lbrk) (char=? c rbrk) (char=? c #\")
            (char=? c #\|) (char=? c #\;)
            (memv c '(#\' #\` #\,)))) ; (a,b) is the same as (a ,b)

      (define (char-symbolic? c)
        (or (char-alphabetic? c) (char-numeric? c)
            (memv c
                  '(#\!
                    #\$
                    #\%
                    #\&
                    #\*
                    #\/
                    #\:
                    #\<
                    #\=
                    #\>
                    #\?
                    #\^
                    #\_
                    #\~
                    #\+
                    #\-
                    #\.
                    #\@))))

      (define (sub-scan-to-delimiter c p)
        (let loop ((l (list c)))
          (let ((c (peek-char p)))
            (cond ((or (eof-object? c) (char-delimiter? c))
                   (list->string (reverse l)))
                  (else (loop (cons (read-char p) l)))))))

      ; s should be a single token: if the host stops early, the rest would be lost
      (define (read-token s pfx)
        (let* ((sp (open-input-string (string-append pfx s))) (x (read sp)))
          (if (or (eof-object? x) (char? (peek-char sp)))
              (r-error port "invalid token" s)
              x)))
      (define (host-read s)
        (read-token s (if *fold-case* "#!fold-case " "")))

      (define (sub-read-to-delimiter c p)
        (let ((s (sub-scan-to-delimiter c p)))
          (cond ((string=? s ".") dot)
                ((or (not lexical?) (char-alphabetic? c)) (host-read s))
                ((numeric-token? s) (make-lexeme s #f))
                (else ; the host may support more formats
                 (let ((x (host-read s)))
                   (if (number? x) (make-lexeme s #f) x))))))

      ; c is the char after #, not yet read
      (define (sub-read-hash-token c p)
        (let* ((s (sub-scan-to-delimiter #\# p)) (n (string-length s)))
          (cond ((char=? c #\*) (make-lexeme s #f)) ; bitvector
                ((and lexical? (> n 2)
                      (memv (char-downcase c) '(#\b #\o #\d #\x #\i #\e)))
                 (make-lexeme s #f))
                ; numerical vector
                ((and (> n 2) (char<=? #\0 (string-ref s (- n 1)) #\9)
                      (eqv? (peek-char p) lpar))
                 (read-char p)
                 (sub-read-vector p (string-append s "(")
                   (lambda (l) (make-lexeme (string-append s "(") (list->vector l)))))
                (else (host-read s)))))

      (define (sub-read-char p)
        (let ((c (read-char p)))
          (if (eof-object? c)
              (r-error p "end of file after #\\")
              (let ((nc (peek-char p)))
                (if (or (eof-object? nc) (char-delimiter? nc))
                    c
                    (let ((s (sub-scan-to-delimiter c p)))
                      (read-token s "#\\")))))))

      (define (sub-read p . opt)
        (define tail? (or (null? opt) (car opt)))
        (define hc* '())
        (define top? (and (pair? opt) (pair? (cdr opt))))
        (define form
          (let loop ((c (if (and top? hash?) #\# (peek-char p))))
            (cond ((eof-object? c) c)
                  ((char=? c #\newline)
                   (read-char p)
                   (set! hc* (cons "" hc*))
                   (loop (peek-char p)))
                  ((char-whitespace? c) (read-char p) (loop (peek-char p)))
                  ((char=? c #\;)
                   (set! hc* (cons (read-line p) hc*))
                   (loop (peek-char p)))
                  ((char=? c lpar)
                   (read-char p)
                   (sub-read-list p close-paren #t))
                  ((char=? c rpar) (read-char p) close-paren)
                  ((char=? c lbrk)
                   (read-char p)
                   (sub-read-list p close-bracket #t))
                  ((char=? c rbrk) (read-char p) close-bracket)
                  ((char=? c #\')
                   (read-char p)
                   (list 'quote (sub-read-prefixed p)))
                  ((char=? c #\`)
                   (read-char p)
                   (list 'quasiquote (sub-read-prefixed p)))
                  ((char-symbolic? c) (sub-read-to-delimiter (read-char p) p))
                  ((char=? c #\,)
                   (read-char p)
                   (let ((next (peek-char p)))
                     (cond ((eof-object? next) (r-error p "end of file after ,"))
                           ((char=? next #\@)
                            (read-char p)
                            (list 'unquote-splicing (sub-read-prefixed p)))
                           (else (list 'unquote (sub-read-prefixed p))))))
                  ((char=? c #\") (read p))
                  ((char=? c #\|) (read p))
                  ((char=? c #\#)
                   (if (and top? hash?) (set! hash? #f) (read-char p))
                   (let ((c (peek-char p)))
                     (cond ((eof-object? c) (r-error p "end of file after #"))
                           ((char=? c #\!)
                            (let ((str (sub-scan-to-delimiter #\# p)))
                              (cond ((string=? str "#!fold-case") (set! *fold-case* #t))
                                    ((string=? str "#!no-fold-case")
                                     (set! *fold-case* #f))
                                    (else (r-error p "unexpected directive" str))))
                            (if top? directive (loop (peek-char p))))
                           ((or (char-ci=? c #\t) (char-ci=? c #\f) (char-ci=? c #\b)
                                (char-ci=? c #\o) (char-ci=? c #\d) (char-ci=? c #\x)
                                (char-ci=? c #\i) (char-ci=? c #\e)
                                (char-ci=? c #\u) (char-ci=? c #\s) (char-ci=? c #\c)
                                (char=? c #\*))
                            (sub-read-hash-token c p))
                           ((char=? c #\;)
                            (read-char p)
                            (let ((form (sub-read-prefixed p)))
                              (if comments?
                                  (make-datum-comment form)
                                  (loop (peek-char p)))))
                           ((char=? c #\|) ; not used as a decoration
                            (read-char p)
                            (read-block-comment p)
                            (loop (peek-char p)))
                           ((char=? c lpar)
                            (read-char p)
                            (sub-read-vector p "#(" list->vector))
                           ((char=? c #\&)
                            (read-char p)
                            (cond-expand
                              (skint (box (sub-read-prefixed p)))
                              (else (r-error p "unexpected box syntax"))))
                           ((char=? c #\\) (read-char p) (sub-read-char p))
                           ((char-numeric? c)
                            (r-error p "#N=/#N# notation not supported"))
                           (else (r-error p "unknown # syntax" c)))))
                  ; NB: we can fall back on read, but it won't observe *fold-case*
                  (else (read p)))))
        (define tc
          (if (or (reader-token? form) (not tail?)) #f (ws-tail p)))
        (unless (or (reader-token? form) top?)
          (decorate! form (reverse hc*) tc))
        form)

      ; vectors are built by make unless there are comments inside
      (define (sub-read-vector p pfx make)
        (let*
          ((decs decorations)
           (adecs atom-decorations)
           (l (sub-read-list p close-paren #f)))
          (cond ((and (eq? decs decorations) (eq? adecs atom-decorations)) (make l))
                (else
                 (let ((v (list->vector l)))
                   (set! commented-vectors (cons (cons v (cons pfx l)) commented-vectors))
                   v)))))

      (define (sub-read-list p close-token dot?)
        (let ((form (sub-read p)))
          (if (eq? form dot)
              (r-error p "missing car: ( immediately followed by .") ;)
              (let recur ((form form))
                (cond ((eof-object? form)
                       (r-error p "eof inside list: unbalanced parentheses"))
                      ((eq? form close-token) '())
                      ((eq? form dot)
                       (if dot?
                           (let* ((last-form (sub-read-carefully p))
                                  (another-form (sub-read-datum p)))
                             (if (eq? another-form close-token)
                                 last-form
                                 (r-error p "randomness after form after dot" another-form)))
                           (r-error p "dot in #(...)")))
                      ((reader-token? form)
                       (r-error p "error inside list:" (cdr form)))
                      ; this is the pair that will be in the final object
                      (else
                       (let*
                         ((d last-atom-decoration)
                          (l
                           (begin
                             (set! last-atom-decoration #f)
                             (cons form (recur (sub-read p))))))
                         (when (and d (atomic? form))
                           (set! atom-decorations
                             (cons (cons l d) atom-decorations)))
                         l)))))))

      ; body of read-decorated
      (let ((form (sub-read port #f #t)))
        (if (not (reader-token? form))
            (values form decorations atom-decorations commented-vectors)
            (r-error port "unexpected token:" (cdr form)))))


    ; value for pp-decorate parameter
    (define (decorator decs adecs)
      (cons (make-finder decs) (make-finder adecs)))

    ; reads an object, ignoring comments but keeping notation of numbers
    (define (read-plain ip hash?)
      (let-values (((obj decs adecs vecs) (read-decorated ip hash? #t #f))) obj))

    ; pprint-file keeps numbers in their original notation if pp-radix is #t; if it is
    ; #f (the default), this is done if comments are kept, i.e. the reader above is used
    (define (keep-notation? radix decorate?)
      (or (eq? radix #t) (and (not radix) decorate? #t)))
    ; hooks for the objects made by the reader above
    (define (reader-kvs used? hooks)
      (if used?
          (list pp-hooks
            (add-pp-hook (add-pp-hook hooks lexeme-hook #t)
              datum-comment? datum-comment-hook))
          '()))
    (define (add-reader-kvs vecs kvs)
      (if (null? vecs)
          kvs
          (cons pp-hooks
            (cons (add-pp-hook (cadr kvs) (commented-vector-hook vecs) #t) kvs))))

    ; helpers for comment string parsing

    (define (skip-while p pred)
      (let ((c (peek-char p)))
        (when (and (not (eof-object? c)) (pred c))
          (read-char p)
          (skip-while p pred))))

    (define (read-or-eof p)
      (define x (guard (ex (else (eof-object))) (read p)))
      (case x ((t) #t) ((nil) #f) (else x)))

    (define (parse-magic-line line)
      (define (parse-magic-kv p)
        (let* ((key (read-or-eof p)) (m (assq key file-key-map)))
          (and m
               (let ((val (read-or-eof p)))
                 (and (not (eof-object? val)) (list (cdr m) val))))))
      (define (parse-magic-kvs p)
        (let loop ((kvs '()))
          (skip-while p char-whitespace?)
          (if (eqv? (peek-char p) #\-)
              (reverse kvs)
              (let ((kv (parse-magic-kv p)))
                (skip-while p char-whitespace?)
                (when (eqv? (peek-char p) #\;) (read-char p))
                (loop (if kv (cons kv kvs) kvs))))))
      (call-with-port (open-input-string line)
        (lambda (p)
          (skip-while p (lambda (ch) (char=? ch #\;)))
          (and (eq? (read-or-eof p) '-*-)
               (let ((kvs (parse-magic-kvs p)))
                 (and (eq? (read-or-eof p) '-*-) (apply append kvs)))))))

    (define (parse-pretty-line line)
      (define (parse-pretty-kv p)
        (let* ((key (read-or-eof p))
               (sep (read-or-eof p))
               (val (read-or-eof p)))
          (and (symbol? key) (eqv? sep ':=)
               (or (symbol? val) (and (pair? val) (eq? (car val) '_)))
               (cons key val))))
      (define (parse-pretty-kvs p)
        (let loop ((kvs '()))
          (skip-while p char-whitespace?)
          (if (eof-object? (peek-char p))
              (reverse kvs)
              (let ((kv (parse-pretty-kv p)))
                (skip-while p char-whitespace?)
                (when (eqv? (peek-char p) #\;) (read-char p))
                (loop (if kv (cons kv kvs) kvs))))))
      (call-with-port (open-input-string line)
        (lambda (p)
          (skip-while p (lambda (ch) (char=? ch #\;)))
          (and (eq? (read-or-eof p) '*)
               (eq? (read-or-eof p) 'pp-styles:)
               (let ((kvs (parse-pretty-kvs p)))
                 (and (eof-object? (peek-char p)) kvs))))))


    ; pretty-printer that optionally uses decorated reader
    ; NB: as an extension, input can be a textual port, which is left open

    (define (pprint-file ifn . rest) (print-file ifn rest #f))

    ; if comments are kept, everything between top-level expressions is copied as is;
    ; if they are not, expressions are separated by empty lines. In both cases there is
    ; a newline at the end only if the input has it, or if there is an explicit
    ; pp-newline #t argument (the parameter is #t by default, so it does not count).
    ; pp-indent is applied to the file as a whole: all lines of the output but the very
    ; first one are shifted by it; empty lines are left empty
    (define (print-file ifn rest html?)
      (define-values (ofn kv*)
        (if (and (pair? rest) (string? (car rest)))
            (values (car rest) (cdr rest))
            (values #f rest)))
      (define (getpar pp-xxx)
        (cond ((memq pp-xxx kv*) =>
               (lambda (p) (and (pair? (cdr p)) (cadr p))))
              (else (pp-xxx))))
      (define styles (getpar pp-styles))
      (define changed-styles? #f)
      (define (copy-style! t&f)
        (define (srcs s)
          (if (symbol? s) (lookup-pp-style styles s) s))
        (set! styles (add-pp-style styles (car t&f) (srcs (cdr t&f))))
        (set! changed-styles? #t))
      (define color (getpar pp-color))
      (define ccm
        (if (semantic-color-mapper? color)
            color
            default-semantic-color-mapper))
      (define cm (if html? html-color-mapper ccm))
      (define decorate? (getpar pp-decorate))
      (define keep? (keep-notation? (getpar pp-radix) decorate?))
      (define nkv* (reader-kvs (or keep? decorate?) (getpar pp-hooks)))
      (define newline? (if (memq pp-newline kv*) (getpar pp-newline) 'as-is))
      (define emit (if html? html-emit write-string)) ; ignore overrides
      (define tint write-string) ; ignore overrides
      (define form-emit (if html? html-emit (getpar pp-emit)))

      (define in-header? #t)
      (define after-newline? #t) ; in the input
      (define indent (getpar pp-indent))
      (define need-indent? #f) ; true at the start of any output line but the first
      (define col 0) ; in the output, not counting indent
      (define (track! c newline-col)
        (set! col
          (case c
            ((#\newline) newline-col)
            ((#\tab) (* 8 (+ (quotient col 8) 1)))
            (else (+ col 1)))))
      (define (tracking-emit s op) ; pp adds indent to its lines
        (string-for-each (lambda (c) (track! c (- indent))) s)
        (form-emit s op))
      (define (emit-indent op)
        (when need-indent?
          (set! need-indent? #f)
          (emit (make-string indent #\space) op)))
      (define (emit-text s op) ; may have newlines
        (define (emit-char c)
          (track! c 0)
          (case c
            ((#\newline) (set! need-indent? #t))
            ((#\return))
            (else (emit-indent op)))
          (emit (string c) op))
        (string-for-each emit-char s))

      (define (copy-whitespace s op)
        (when (> (string-length s) 0)
          (set! after-newline?
            (char=? (string-ref s (- (string-length s) 1)) #\newline))
          (when decorate? (emit-text s op))))
      (define (copy-comment s op)
        (set! after-newline? #f)
        (when decorate?
          (emit-indent op)
          (when (or color html?) ; as in expressions
            (tint (semantic-color->start-string 'comment cm) op))
          (emit-text s op)
          (when (or color html?)
            (tint (semantic-color->end-string 'comment cm) op))))
      (define (process-line-comment! line)
        (cond ((and in-header? (parse-magic-line line)) =>
               (lambda (kvs)
                 (set! kv* (append kv* kvs))
                 (set! in-header? #f)))
              ((parse-pretty-line line) =>
               (lambda (kvs) (for-each copy-style! kvs)))))

      ; copies everything up to the next expression; returns true if # that starts
      ; it is already read, which is never the case when the host's reader is used
      (define (copy-top-level-text ip op)
        (copy-whitespace (read-until ip (lambda (c) (not (char-whitespace? c)))) op)
        (case (peek-char ip)
          ((#\;)
           (let ((line (read-until ip (lambda (c) (char=? c #\newline)))))
             (when decorate? (process-line-comment! line))
             (copy-comment line op)
             (copy-top-level-text ip op)))
          ((#\#)
           (and (or keep? decorate?)
                (begin
                  (read-char ip)
                  (cond ((eqv? (peek-char ip) #\|)
                         (read-char ip)
                         (copy-comment (read-block-comment ip) op)
                         (copy-top-level-text ip op))
                        (else #t)))))
          (else #f)))

      (define (print-form obj decs adecs vecs ip op)
        ; if the line goes on, the next expression has to know its column
        (let* ((ws (read-until ip (lambda (c) (or (char=? c #\newline) (not (char-whitespace? c))))))
               (track? (not (memv (peek-char ip) (list #\newline #\; (eof-object))))))
          (emit-indent op)
          (pp* obj op pp-code #t pp-newline #f pp-decorate (decorator decs adecs)
               pp-indent (+ col indent)
               pp-emit (if track? tracking-emit form-emit)
               (append (if html? (list pp-color html-color-mapper) '())
                 (add-reader-kvs vecs nkv*)
                 (if changed-styles? (list pp-styles styles) '())
                 kv*))
          (set! after-newline? #f)
          (copy-whitespace ws op)))

      (define (decorated-pf ip op)
        (let*-values (((hash?) (copy-top-level-text ip op))
                      ((obj decs adecs vecs) (read-decorated ip hash? keep? #t)))
          (cond ((eof-object? obj)
                 (when (and (eq? newline? #t) (not after-newline?)) (emit "\n" op)))
                ((eq? obj directive) ; does its job, but is not printed
                 (when (= col 0) (skip-line-end ip))
                 (decorated-pf ip op))
                (else
                 (set! in-header? #f)
                 (print-form obj decs adecs vecs ip op)
                 (decorated-pf ip op)))))

      (define (plain-pf ip op)
        (let loop ((first? #t))
          (let* ((hash? (copy-top-level-text ip op))
                 (obj (if keep? (read-plain ip hash?) (read ip))))
            (cond ((eof-object? obj)
                   (unless (or first? (not newline?)
                               (and (eq? newline? 'as-is) (not after-newline?)))
                     (emit "\n" op)))
                  ((eq? obj directive) (loop first?))
                  (else
                   (unless first? (emit-text "\n\n" op) (emit-indent op))
                   (pp* obj op pp-code #t pp-newline #f
                        (append
                          (if html? (list pp-emit html-emit pp-color html-color-mapper) '())
                          nkv* kv*))
                   (set! after-newline? #f)
                   (loop #f))))))

      (define (pf ip op)
        (when html? (display-html-header ccm op))
        (if decorate? (decorated-pf ip op) (plain-pf ip op))
        (when html? (display-html-footer op)))
      (define (pf-to-output ip)
        (if (not ofn)
            (pf ip (current-output-port))
            (call-with-output-file ofn (lambda (op) (pf ip op)))))
      (if (port? ifn) (pf-to-output ifn) (call-with-input-file ifn pf-to-output)))


    (define (html-emit s op)
      (let loop ((i 0) (n (string-length s)))
        (unless (>= i n)
          (let ((c (string-ref s i)))
            (case c
              ((#\<) (write-string "&lt;" op))
              ((#\>) (write-string "&gt;" op))
              ((#\&) (write-string "&amp;" op))
              (else (write-char c op))))
          (loop (+ i 1) n))))

    (define (html-color-mapper sc start?)
      (if start?
          (string-append "<span class=\"" (symbol->string sc) "\">")
          "</span>"))

    ; assumes color-mapper is based on sgr palette
    (define (sc->fg-rgb sc cm)
      (define tier 3) ; get full rgb color
      (define cv (cm sc tier)) ; expect sgr bundle
      (define (parse-cs cs)
        (define p (open-input-string cs))
        (define r #f)
        (define g #f)
        (define b #f)
        (and (eqv? (read p) 38) (eqv? (read-char p) #\;)
             (eqv? (read p) 2) (eqv? (read-char p) #\;)
             (begin (set! r (read p)) (number? r))
             (eqv? (read-char p) #\;)
             (begin (set! g (read p)) (number? g))
             (eqv? (read-char p) #\;)
             (begin (set! b (read p)) (number? b))
             (eof-object? (read-char p)) (+ (* r 65536) (* g 256) b)))
      (and (vector? cv) (= (vector-length cv) 4)
           (string? (vector-ref cv 3))
           (let ((s (vector-ref cv 3)))
             (cond ((string=? s "1") 'bold)
                   ((string=? s "2") 'dim)
                   (else (parse-cs s))))))

    (define (hex rgb)
      (let ((s (number->string rgb 16)))
        (string-append (make-string (- 6 (string-length s)) #\0) s)))

    (define (sc->class-def sc cm)
      (define rgb (sc->fg-rgb sc cm))
      (cond ((number? rgb)
             (string-append "." (symbol->string sc) " { color: #"
               (hex rgb) "; }"))
            ((eq? rgb 'bold)
             (string-append "." (symbol->string sc) " { color: #"
               (hex 15527924) "; font-weight: bold; }"))
            (else #f)))

    (define (display-class-defs cm op)
      (define sc*
        '(comment
          char
          string
          escape
          formal
          variable
          defined
          keyword
          number
          literal
          meta
          directive
          paren
          bracket
          warning))
      (define (pr s) (display s op))
      (let loop ((sc* sc*))
        (unless (null? sc*)
          (let ((cds (sc->class-def (car sc*) cm)))
            (when (string? cds) (pr "  ") (pr cds) (pr "\n")))
          (loop (cdr sc*)))))

    (define (display-html-header cm op)
      (define bg-rgb 1842982)
      (define fg-rgb 13948116)
      (define (pr s) (display s op))
      (define (prl s) (pr s) (pr "\n"))
      (prl "<!DOCTYPE html>")
      (prl "<html>")
      (prl "<head>")
      (prl "<style>") ; todo: takefg / bg colors from the palette
      (pr "  body { background-color: #")
      (pr (hex bg-rgb))
      (pr "; color: #")
      (pr (hex fg-rgb))
      (prl "; margin: 0; padding: 2em; }")
      (prl "  pre {")
      (prl "    font-family: 'Consolas', 'Monaco', 'Andale Mono', 'Ubuntu Mono', monospace;")
      (prl "    font-size: 10pt; line-height: 2.75ex; white-space: pre-wrap;")
      (prl "  }")
      (display-class-defs cm op)
      (prl "</style>")
      (prl "</head>")
      (prl "<body>")
      (pr "<pre>"))

    (define (display-html-footer op)
      (define (pr s) (display s op))
      (define (prl s) (pr s) (pr "\n"))
      (prl "</pre>")
      (prl "</body>")
      (prl "</html>"))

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
    ; top-level line comments are preserved, -*- line is recognized in the header
    (define (pprint-file/html ifn . rest) (print-file ifn rest #t))))
