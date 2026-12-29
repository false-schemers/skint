;;; read.sld -- (scheme read) as a real library, for compiled programs.
;;;
;;; Shadow counterpart of Skint's predefined (scheme read): the predefined
;;; library exports bare bindings to Skint-initialized globals, which a
;;; standalone executable does not have.  Here every procedure name is
;;; either
;;;   * a cover macro: a call in matching position expands to the Skint
;;;     builtin (imported renamed as %builtin-<name>), a bare identifier
;;;     expands to %residual-<name>, an ordinary definition in this
;;;     library (so the compiled program owns a real closure); or
;;;   * a definition copied from Skint's pre/s.scm (the macro/procedure
;;;     library the interpreter itself is built from), adapted only to
;;;     refer to this library's own bindings; or
;;;   * core syntax / an auxiliary identifier re-exported unchanged --
;;;     expansion-time machinery, not a runtime global.
;;; Only builtin denotations are taken from Skint, via (skint) and, for
;;; %-prefixed builtin operations (skint) does not export, (skint hidden).
;;; A real Scheme reader: Skint's %read from pre/s.scm (the
;;; pure-Scheme, get-token based reader), adapted to the compiled
;;; runtime:
;;;   * fold-case is tracked in a local variable -- compiled
;;;     ports have no fold-case slot (Skint uses port slots).
;;;   * the \\x escape caps come from current s.scm: at most
;;;     max-char-hex-digits digits, value <= max-char-code, which
;;;     are 6 and #x10FFFF, or 2 and #xFF without full-unicode;
;;;     labels are looked up by their digits.
;;;   * only #u8(...) constructs a vector (a bytevector); the
;;;     other numerical vector types and #e/#i exactness have no
;;;     compiled-runtime objects and raise a read error.
;;;   * unknown #!name directives are skipped like shebangs;
;;;     read errors carry kind 'read, built with the error-object
;;;     constructor (scheme base) exports for clib's own use, so
;;;     read-error? answers them as the interpreter's does.
;;;   * string->number is the compiled 2-argument conversion,
;;;     so ratios/complex literals read back as symbols.
;;;   * the read-ahead step -- whitespace, line comments and
;;;     the atom scan -- is the runtime's %read-ahead, which
;;;     answers a symbol or number directly and a character
;;;     for the syntax read here.  Its constituent set is this
;;;     reader's char-constituent?, so a non-ASCII identifier
;;;     still reads; under #!fold-case the folding it applies
;;;     is ASCII-only, where Skint folds the whole of Unicode.
(define-library (scheme read)
  (import (only (skint) define lambda define-syntax syntax-rules if _ ...)
          (rename (only (skint hidden) %read-ahead)
            (%read-ahead %builtin-read-ahead))
          (only (skint) fixnum? flonum? fx+ fx<=?)
          (only (scheme base)
            let let* letrec begin cond => case else when unless and or quote set!
            define-record-type apply raise %%error-object
            car cdr cons list pair? null? not eq? eqv? memv assv
            set-car! set-cdr! vector-length vector-ref vector-set!
            list->vector list->string string-length string-ref
            string-append string=? string? string->symbol symbol->string symbol?
            string->number exact inexact
            char? char=? char<=?
            integer->char char->integer bytevector
            input-port? eof-object? eof-object
            read-char peek-char read-line current-input-port
            vector? + - < = >)
          (only (scheme box) box box? unbox set-box!)
          (only (scheme char) string-foldcase
            char-whitespace? char-numeric? char-alphabetic?))
  (export read)
  ;; how far \x escapes go, as in current s.scm
  (cond-expand
    [full-unicode
     (begin (define max-char-code #x10FFFF) (define max-char-hex-digits 6))]
    [else
     (begin (define max-char-code #xFF) (define max-char-hex-digits 2))])
  (begin

    ;; -- read errors: raise a base error object (see header note).
    (define (read-error p msg . args) (raise (%%error-object 'read msg args)))
    (define-syntax r-error
      (syntax-rules () [(_ p msg a ...) (read-error p msg a ...)]))

    ;; reader tokens: (marker . description) pairs, as in current s.scm
    (define reader-token-marker (list 'reader-token))
    (define close-paren (cons reader-token-marker "right parenthesis"))
    (define close-bracket (cons reader-token-marker "right bracket"))
    (define dot (cons reader-token-marker "\" . \""))
    (define (reader-token? form)
      (and (pair? form) (eq? (car form) reader-token-marker)))

    ;; a shared (#n=) reference: resolved by the nmr pass once the
    ;; whole datum is read; loc is a box holding the target datum.
    (define-record-type <shared-ref>
      (make-shared-ref loc)
      shared-ref?
      (loc shared-ref-loc))

    (define opt-fold-case #f)         ; no number tower in this runtime

    (define (%reverse! l)
      (let loop ([l l] [r '()])
        (if (null? l) r
            (let ([t (cdr l)]) (set-cdr! l r) (loop t l)))))

    (define (%read p simple? ci?)
      (unless (input-port? p) (r-error #f "input port expected" p))
      (let ([shared #f]
            [fold-case? (or ci? opt-fold-case)])

        ;; labels are kept in a tree by their digits, made at the first label, as in s.scm;
        ;; a node is (ref . ((digit . node) ...)), where ref is #f if there is no such label [cco]
        (define (label-node l) ; l: the digits, last one first
          (unless shared (set! shared (list #f)))
          (let loop ([n shared] [l l])
            (cond [(null? l) n]
                  [(assv (car l) (cdr n)) => (lambda (p) (loop (cdr p) (cdr l)))]
                  [else (let ([c (list #f)])
                          (set-cdr! n (cons (cons (car l) c) (cdr n)))
                          (loop c (cdr l)))])))

        (define (char-delimiter? c)
          (or (eof-object? c) (char-whitespace? c)
              (memv c '(#\( #\) #\[ #\] #\" #\; #\# #\|))))

        (define (char-hexdigit? c)
          (or (char-numeric? c)
              (and (char<=? #\a c) (char<=? c #\f))
              (and (char<=? #\A c) (char<=? c #\F))))

        (define (char-constituent? c)
          (and (char? c) (not (char-whitespace? c))
               (not (memv c '(#\( #\) #\[ #\] #\" #\' #\` #\, #\; #\# #\| #\\)))))

        (define (token-start-number? c)
          (or (char-numeric? c) (memv c '(#\+ #\- #\.))))

        (define (%string->fixnum s radix)
          (let ([n (string->number s radix)])
            (if (fixnum? n) n (r-error p "number is not a fixnum" s))))

        ;; first char already consumed; returns a string, or the dot token
        (define (get-token first)
          (let loop ([l (list first)] [c (peek-char p)])
            (cond [(char-constituent? c)
                   (read-char p) (loop (cons c l) (peek-char p))]
                  [else (let ([t (list->string (%reverse! l))])
                          (if (string=? t ".") dot t))])))

        (define (get-symbol-from-token t)
          (string->symbol (if fold-case? (string-foldcase t) t)))

        (define (get-symbol)
          (let ([t (get-token (read-char p))])
            (if (eq? t dot) dot (get-symbol-from-token t))))

        (define (sub-read-carefully)
          (let ([form (sub-read #f)])
            (cond [(eof-object? form) (r-error p "unexpected end of file")]
                  [(reader-token? form) (r-error p "unexpected token:" (cdr form))]
                  [else form])))

        (define (sub-read-line-comment)
          (let loop ()
            (let ([ch (read-char p)])
              (unless (or (eof-object? ch) (char=? ch #\newline)) (loop)))))

        (define (sub-read-block-comment)
          (let loop ([depth 1])
            (let ([c (read-char p)])
              (cond [(eof-object? c) (r-error p "end of file in #| comment")]
                    [(and (char=? c #\#) (eqv? (peek-char p) #\|))
                     (read-char p) (loop (+ depth 1))]
                    [(and (char=? c #\|) (eqv? (peek-char p) #\#))
                     (read-char p) (when (> depth 1) (loop (- depth 1)))]
                    [else (loop depth)]))))

        (define (sub-read-x-char-escape in-string?)
          (define (rev-digits->char l)
            (if (null? l) (r-error p "\\x escape sequence is too short")
                (let ([n (%string->fixnum (list->string (%reverse! l)) 16)])
                  (if (> n max-char-code)
                      (r-error p "\\x escape sequence is too large" n)
                      (integer->char n)))))
          (let loop ([l '()] [cc 0])
            (let ([c (peek-char p)])
              (cond [(and in-string? (eqv? c #\;))
                     (read-char p) (rev-digits->char l)]
                    ;; a leading zero is not a digit of the value: it stays in l, so
                    ;; \x0; still reads as nul, but it is not counted against the limit
                    [(and (char? c) (char-hexdigit? c) (< cc max-char-hex-digits))
                     (read-char p)
                     (loop (cons c l) (if (and (eqv? cc 0) (eqv? c #\0)) cc (+ cc 1)))]
                    [(and (not in-string?) (or (eof-object? c) (char-delimiter? c)))
                     (rev-digits->char l)]
                    [else (r-error p "invalid char in \\x escape sequence" c)]))))

        (define (sub-read-strsym-char-escape what)
          (let ([c (read-char p)])
            (when (eof-object? c) (r-error p "end of file within a" what))
            (cond [(or (char=? c #\\) (char=? c #\") (char=? c #\|)) c]
                  [(char=? c #\a) #\alarm]
                  [(char=? c #\b) #\backspace]
                  [(char=? c #\t) #\tab]
                  [(char=? c #\n) #\newline]
                  [(char=? c #\v) #\vtab]
                  [(char=? c #\f) #\page]
                  [(char=? c #\r) #\return]
                  [(char=? c #\x) (sub-read-x-char-escape #t)]
                  [(and (eq? what 'string) (char-whitespace? c))
                   (let loop ([gotnl (char=? c #\newline)] [nc (peek-char p)])
                     (cond [(or (eof-object? nc) (not (char-whitespace? nc)))
                            (if gotnl #f (r-error p "no newline in line ending escape"))]
                           [(and gotnl (char=? nc #\newline)) #f]
                           [else (read-char p)
                                 (loop (or gotnl (char=? nc #\newline)) (peek-char p))]))]
                  [else (r-error p "invalid char escape in" what ': c)])))

        (define (sub-read-string)
          (let loop ([l '()])
            (let ([c (read-char p)])
              (cond [(eof-object? c) (r-error p "end of file within a string")]
                    [(char=? c #\\)
                     (let ([e (sub-read-strsym-char-escape 'string)])
                       (loop (if e (cons e l) l)))]
                    [(char=? c #\") (list->string (%reverse! l))]
                    [else (loop (cons c l))]))))

        (define (sub-read-barsym)
          (let loop ([l '()])
            (let ([c (read-char p)])
              (cond [(eof-object? c) (r-error p "end of file within a |symbol|")]
                    [(char=? c #\\)
                     (let ([e (sub-read-strsym-char-escape 'symbol)])
                       (loop (if e (cons e l) l)))]
                    [(char=? c #\|) (string->symbol (list->string (%reverse! l)))]
                    [else (loop (cons c l))]))))

        (define (sub-read-char-literal)
          (let ([c (peek-char p)])
            (cond [(eof-object? c) (r-error p "end of file after #\\")]
                  [(char=? #\x c)
                   (read-char p)
                   (if (char-delimiter? (peek-char p)) c (sub-read-x-char-escape #f))]
                  [(char-alphabetic? c)
                   (let ([name (sub-read-carefully)])
                     (if (= (string-length (symbol->string name)) 1)
                         c
                         (case name
                           [(null) (integer->char 0)]
                           [(space) #\space]
                           [(alarm) #\alarm]
                           [(backspace) #\backspace]
                           [(delete) (integer->char #x7F)]
                           [(escape) (integer->char #x1B)]
                           [(tab) #\tab]
                           [(newline linefeed) #\newline]
                           [(vtab) #\vtab]
                           [(page) #\page]
                           [(return) #\return]
                           [else (r-error p "unknown #\\ name" name)])))]
                  [else
                   (read-char p)
                   ;; the first of the bytes of a character over 8 bits is not
                   ;; the character: Skint without Unicode stops here too [cco]
                   (when (and (< max-char-code 256) (char<=? #\x80 c)
                              (not (char-delimiter? (peek-char p))))
                     (r-error p "invalid delimiter"))
                   c])))

        ;; [cco] Forward accumulation, not (cons form (recur (sub-read #f))).
        ;; The recursion was a frame per element, and a compiled program's
        ;; root stack is one static segment: a flat list of 5e5 elements that
        ;; write had just produced could not be read back, at about twenty
        ;; words of stack each.  Vectors come through here too.  The cells
        ;; this loop closes with set-cdr! are its own, allocated one ahead of
        ;; the reader, so nothing outside can see a half-built list; nmr
        ;; below walks the spine iteratively for the same reason.  The empty
        ;; list and the dotted tail both fall out of the header cell.
        ;; See doc/internals/notes.md, note 28.
        (define (sub-read-list c close-token dot?)
          (let ([form (sub-read #f)])
            (if (eq? form dot)
                (r-error p "missing car -- ( immediately followed by .")
                (let ([head (cons '() '())])
                  (let loop ([form form] [last head])
                    (cond [(eof-object? form)
                           (r-error p "eof inside list -- unbalanced parentheses")]
                          [(eq? form close-token) (cdr head)]
                          [(eq? form dot)
                           (if dot?
                               (let* ([last-form (sub-read-carefully)]
                                      [another-form (sub-read #f)])
                                 (if (eq? another-form close-token)
                                     (begin (set-cdr! last last-form) (cdr head))
                                     (r-error p "randomness after form after dot" another-form)))
                               (r-error p "dot in #(...)"))]
                          [(reader-token? form)
                           (r-error p "error inside list --" (cdr form))]
                          [else
                           (let ([cell (cons form '())])
                             (set-cdr! last cell)
                             (loop (sub-read #f) cell))]))))))

        (define (sub-read-numerical-list ts)
          (unless (eq? ts 'u8)
            (r-error p "unsupported numerical vector type in compiled programs" ts))
          (unless (eq? (read-char p) #\()
            (r-error p (string-append "invalid " (symbol->string ts) "vector syntax")))
          ;; [cco] iterative for the reason sub-read-list above is
          (let ([head (cons '() '())])
            (let loop ([form (sub-read #f)] [last head])
              (cond [(eof-object? form) (r-error p "eof inside #u8 vector")]
                    [(eq? form close-paren) (cdr head)]
                    [(reader-token? form) (r-error p "error inside #u8 vector --" (cdr form))]
                    [(and (fixnum? form) (fx<=? 0 form) (fx<=? form 255))
                     (let ([cell (cons form '())])
                       (set-cdr! last cell)
                       (loop (sub-read #f) cell))]
                    [else (r-error p "invalid element inside #u8 vector --" form)]))))

        (define (list->numvector lst ts)
          (if (eq? ts 'u8) (apply bytevector lst)
              (r-error p "unsupported numerical vector type in compiled programs" ts)))

        (define (sub-read-exactness-marker ec)
          (when (eof-object? (peek-char p)) (r-error p "end of file after a number prefix")) ; [cco]
          (let ([t (get-token (read-char p))])
            (unless (string? t) (r-error p "random token after number prefix --" t))
            ;; One prefix of each kind is allowed and in either order, so the token may
            ;; still carry the OTHER kind -- #e#x10 and #x#e10 are both numbers -- but a
            ;; second of the same kind is not.  string->number cannot tell, since it does
            ;; not know one was consumed here, so #x#x10 used to read as 16.
            (when (and (char=? (string-ref t 0) #\#) (not (= (string-length t) 1)))
              (let ([c2 (string-ref t 1)])
                (if (memv ec '(#\b #\B #\o #\O #\d #\D #\x #\X))
                    (when (memv c2 '(#\b #\B #\o #\O #\d #\D #\x #\X))
                      (r-error p "two radix prefixes" t))
                    (when (memv c2 '(#\e #\E #\i #\I))
                      (r-error p "two exactness prefixes" t)))))
            ;; The prefix goes back on the token and string->number reads both kinds,
            ;; so read and string->number answer one syntax.  Applying the exactness
            ;; here instead made them disagree: #e1.5 was #f from string->number and
            ;; 1.5 from read, since (exact 1.5) is not an error in a compiled program.
            (let* ([s (string-append (list->string (list #\# ec)) t)]
                   [n (string->number s)])
              (if n n (r-error p "invalid number syntax" s)))))

        (define (sub-read-datum-label)
          (when simple? (r-error p "#N=/#N# notation is not allowed in this mode"))
          (let loop ([l '()])
            (let ([c (read-char p)])
              (cond [(eof-object? c) (r-error p "end of file within a #N notation")]
                    [(char-numeric? c)
                     (loop (if (and (null? l) (char=? c #\0)) l (cons c l)))]
                    [(char=? c #\=)
                     (let* ([n (label-node l)] [s (if (null? l) "0" (list->string (%reverse! l)))])
                       (when (car n) (r-error p "duplicate #n= tag:" s))
                       (let* ([loc (box #f)] [ref (make-shared-ref loc)])
                         (set-car! n ref)
                         (let ([form (sub-read-carefully)])
                           (cond [(eq? form ref) (r-error p "#n= has itself as target" s)]
                                 [else (set-box! loc form) form]))))]
                    [(char=? c #\#)
                     (let* ([n (label-node l)] [s (if (null? l) "0" (list->string (%reverse! l)))])
                       (or (car n) (r-error p "undefined #n# tag:" s)))]
                    [else (r-error p "invalid terminator for #N notation")]))))

        (define (sub-read-settings top)
          (cond [(eof-object? (peek-char p)) (r-error p "end of file after #!")] ; [cco]
                [(memv (peek-char p) '(#\space #\/))
                 (read-line p) (sub-read top)]
                [else
                 (let ([name (get-symbol)])
                   (case name
                     [(fold-case) (set! fold-case? #t) (sub-read top)]
                     [(no-fold-case) (set! fold-case? #f) (sub-read top)]
                     [else (sub-read top)]))]))

        (define (sub-read-sharp top)
          (let ([c (peek-char p)])
            (cond [(eof-object? c) (r-error p "end of file after #")]
                  [(char=? c #\!) (read-char p) (sub-read-settings top)]
                  [(char=? c #\() (read-char p) (list->vector (sub-read-list c close-paren #f))]
                  [(char=? c #\\) (read-char p) (sub-read-char-literal)]
                  [(char=? c #\;) (read-char p) (sub-read-carefully) (sub-read top)]
                  [(char=? c #\|) (read-char p) (sub-read-block-comment) (sub-read top)]
                  [(char=? c #\') (read-char p) (list 'syntax (sub-read-carefully))]
                  [(char=? c #\`) (read-char p) (list 'quasisyntax (sub-read-carefully))]
                  [(char=? c #\,) (read-char p)
                   (if (eqv? (peek-char p) #\@)
                       (begin (read-char p) (list 'unsyntax-splicing (sub-read-carefully)))
                       (list 'unsyntax (sub-read-carefully)))]
                  [(char=? c #\&) (read-char p) (box (sub-read-carefully))]
                  ;; Case is not significant in a number prefix (R7RS 7.1.1,
                  ;; "#x1A and #X1a are equivalent"), and an upper-case one
                  ;; used to fall through to the symbol branch and be
                  ;; rejected as unknown # syntax.  The marker below accepts
                  ;; either case too, so nothing needs folding here -- and
                  ;; char-downcase is not among this library's imports. [cco]
                  [(memv c '(#\e #\i #\b #\o #\d #\x
                             #\E #\I #\B #\O #\D #\X))
                   (read-char p) (sub-read-exactness-marker c)]
                  [(char-numeric? c) (sub-read-datum-label)]
                  [else
                   (let* ([name0 (get-symbol)]
                          [name (if (symbol? name0)
                                    (string->symbol
                                      (string-foldcase (symbol->string name0)))
                                    name0)])
                     (case name
                       [(t true) #t]
                       [(f false) #f]
                       [(u8) (list->numvector (sub-read-numerical-list 'u8) 'u8)]
                       [(s8 u16 s16 u32 s32 u64 s64 f32 f64 c64 c128)
                        (r-error p "unsupported numerical vector type in compiled programs" name)]
                       [else (r-error p "unknown # syntax" name)]))])))

        ;; One call per token instead of a peek, a read and a cons per
        ;; character: %read-ahead skips whitespace and line comments in
        ;; the runtime, scans an atom there and answers the symbol or
        ;; number itself, and hands back a CHARACTER as the signal for
        ;; every piece of syntax read here -- the brackets, the quotes,
        ;; a string, a |symbol|, a # form, and the lone dot.  This is
        ;; the shape of Skint's own sub-read (pre/s.scm). [cco]
        (define (sub-read top)
          (let ([c (%builtin-read-ahead fold-case? p)])
            (cond [(not (char? c)) c]   ; eof, a symbol, or a number
                  [(char=? c #\() (sub-read-list c close-paren #t)]
                  [(char=? c #\)) close-paren]
                  [(char=? c #\[) (sub-read-list c close-bracket #t)]
                  [(char=? c #\]) close-bracket]
                  [(char=? c #\.) dot]
                  ;; the scanner met a number it cannot represent; it says so as the host does
                  [(char=? c #\n) (r-error p "unsupported number syntax (implementation restriction)")]
                  [(char=? c #\z) (r-error p "invalid token")]
                  [(char=? c #\') (list 'quote (sub-read-carefully))]
                  [(char=? c #\`) (list 'quasiquote (sub-read-carefully))]
                  [(char=? c #\,)
                   (let ([next (peek-char p)])
                     (cond [(eof-object? next) (r-error p "end of file after ,")]
                           [(char=? next #\@)
                            (read-char p) (list 'unquote-splicing (sub-read-carefully))]
                           [else (list 'unquote (sub-read-carefully))]))]
                  [(char=? c #\") (sub-read-string)]
                  [(char=? c #\|) (sub-read-barsym)]
                  [(char=? c #\#) (sub-read-sharp top)]
                  [else (r-error p "illegal character read" c)])))

        ;; resolve shared refs in place (structure may be cyclic)
        (define (nmr form)
          (cond [(shared-ref? form) ; follow #1=#0# to the end [cco]
                 (let loop ([f form]) (if (shared-ref? f) (loop (unbox (shared-ref-loc f))) f))]
                [(pair? form)
                 (let loop ([f form])
                   (set-car! f (nmr (car f)))
                   (let ([d (cdr f)])
                     (cond [(pair? d) (loop d)]
                           [else (set-cdr! f (nmr d))])))
                 form]
                [(vector? form)
                 (let loop ([i 0])
                   (when (< i (vector-length form))
                     (vector-set! form i (nmr (vector-ref form i)))
                     (loop (+ i 1))))
                 form]
                [(box? form) (set-box! form (nmr (unbox form))) form]
                [else form]))

        (let ([form (sub-read #t)])
          (cond [(reader-token? form) (r-error p "unexpected token:" (cdr form))]
                [else (nmr form)]))))

    (define read
      (lambda args
        (if (null? args) (%read (current-input-port) #f #f)
            (%read (car args) #f #f))))

    (define read-simple
      (lambda args
        (if (null? args) (%read (current-input-port) #t #f)
            (%read (car args) #t #f))))

    (define read-simple-ci
      (lambda args
        (if (null? args) (%read (current-input-port) #t #t)
            (%read (car args) #t #t))))
))
