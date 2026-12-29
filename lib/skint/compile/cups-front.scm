;;; cups-front.scm -- CUPS part 4: whole-program expansion front end.
;;; Reuses Skint's macro/library engine ((skint hidden): xpand,
;;; preprocess-mixed-forms, make-controlled-environment, ...) exactly
;;; as compile-x.txt's compile-file does, but collects ALL top-level
;;; <core> forms of a program (including imported library code, which
;;; arrives as (once ...) wrapped init code) into one (begin ...) core
;;; for whole-program parse-core.  Library (once ...) deduplication
;;; then happens statically in parse-core.

;;; --- shadow standard libraries ----------------------------------------
;;; (scheme xxx) libraries come predefined in Skint's root registry as
;;; references to Skint-initialized globals.  That is fine for the
;;; interpreter, but a compiled program must be a fully independent
;;; executable, so imports of those libraries must not resolve there.
;;; For the libraries listed in *shadow-library-names*, imports are
;;; instead served from real .sld sources under lib/ (e.g.
;;; lib/scheme/cxr.sld): such a library imports each builtin renamed,
;;; defines a residual global for each name, and exports a cover macro
;;; under the original name, so call-position uses still expand to the
;;; builtin while value-position uses denote the library's own
;;; definitions.  make-sld-environment consults the root registry before
;;; fetch-library, so merely putting the .sld on the library path would
;;; not shadow the predefined library -- hence this derived environment,
;;; which intercepts exactly the shadowed listnames and delegates
;;; everything else.  (No (scheme eval): it is the whole interpreter and
;;; library manager, hence out of scope for a compiler.)
;;;
;;; The same interception serves compiled-code-specific SRFI libraries.
;;; They live at the paths their names denote under the compiler's own
;;; clib/ -- clib/srfi/N.sld, clib/skint/ivset.sld -- exactly like the
;;; (scheme xxx) libraries at clib/scheme/*.sld, and are fetched from
;;; there by path rather than by searching the library path.
;;;
;;; EVERY name below has a file under clib/, and clib/ is the only place
;;; a shadowed name is read from.  A name with no file there is reported,
;;; not borrowed.  It used to be borrowed: the host's own source for the
;;; name was re-expanded against this environment, which is enough for a
;;; library that is portable Scheme over the shadow (scheme base), and
;;; most of the names below relied on it.  It was also a trap, because a
;;; shadow library rewritten but not packaged was borrowed just as
;;; quietly and the program compiled against the interpreter's world
;;; with nothing said; (skint fl), (skint fx) and (skint ivset) were
;;; caught only by byte-comparing the output.  The borrowed libraries
;;; were copied into clib/ verbatim, which cannot change what they
;;; expand to -- borrowing re-expanded the same text against the same
;;; environment -- and the fallback was then removed. [cco]
;;;
;;; Packaging is the other reason to hold them all: a standalone
;;; compiler ships clib/ and nothing else of the host's library tree.
;;;
;;; This matters because Skint's own (srfi N) targets the interpreter:
;;; it may use builtins the MARV srt runtime does not support and host
;;; feature assumptions a standalone executable cannot rely on.  A
;;; shadow copy should contain only portable Scheme written against the
;;; shadow libraries, plus (where a builtin has no portable definition)
;;; Skint builtins dressed as cover macros/residuals exactly like the
;;; (scheme xxx) libraries -- restricted to builtins srt supports.  The
;;; copies made for packaging are the host's own text and have not been
;;; through that treatment; nine of them still import (skint) or (skint
;;; hidden) directly.  They are visible under clib/ now, which is where
;;; such a rewrite would happen.

(define *shadow-library-names*
  '((scheme base) (scheme case-lambda) (scheme char)
    (scheme cxr) (scheme file) (scheme inexact) (scheme lazy)
    (scheme process-context) (scheme r5rs)
    (scheme complex) (scheme r5rs-null) (scheme read) (scheme time)
    (scheme write) (scheme box)
    ;; compiled-code-specific SRFIs: lib/srfi/N.sld
    (srfi 1) (srfi 8) (srfi 26) (srfi 31) (srfi 41) (srfi 61)
    (srfi 9) (srfi 63) (srfi 95) (srfi 98) (srfi 111) (srfi 117)
    (srfi 127) (srfi 132) (srfi 133) (srfi 134)
    (srfi 141) (srfi 158) (srfi 14) (srfi 219) (srfi 69)
    (srfi 60)
    ;; internal helper libraries served to shadow SRFIs:
    (skint ivset) (skint fx) (skint fl)
    (srfi 143)
    (srfi 128) (srfi 116) (srfi 125) (srfi 113)
    (srfi 2) (srfi 121) (srfi 145) (srfi 146)
    ;; admitted once their dependencies were satisfied (Checkpoint 34)
    (srfi 5) (srfi 6) (srfi 11) (srfi 16) (srfi 22) (srfi 23)
    (srfi 25) (srfi 30) (srfi 34) (srfi 35) (srfi 37) (srfi 38)
    (srfi 39) (srfi 42) (srfi 45) (srfi 62) (srfi 64) (srfi 71)
    (srfi 86) (srfi 156) (srfi 173) (srfi 175)
    (srfi 189) (srfi 196) (srfi 197) (srfi 214) (srfi 217)
    (srfi 221) (srfi 222) (srfi 223) (srfi 227) (srfi 232)
    (srfi 235) (srfi 236) (srfi 239) (srfi 244) (srfi 251)
    (srfi 253) (srfi 257)
    (srfi 227 definition)
    (srfi 257 box) (srfi 257 misc)))

(define *dropped-library-names*
  ;; not provided at all: (scheme load) and (scheme repl) are
  ;; meaningless without (scheme eval), which is out of scope for
  ;; a compiler.  Imports of these must fail as unprovided -- they used
  ;; to fall through to Skint's predefined libraries and be silently
  ;; served by the host, which no compiled program may rely on.
  ;;
  ;; (scheme complex) was dropped here too, which cost more than it
  ;; saved: (srfi 128) imports it for real-part and imag-part, so every
  ;; program reaching a comparator failed to compile.  It is now a
  ;; shadow library over reals, which is all a runtime without complex
  ;; numbers can answer, and the two constructors that could only answer
  ;; with a complex number report instead of guessing.  [cco]
  ;;
  ;; (srfi 257 rx) imports (srfi 264), which is in neither list, so
  ;; it is served by the base environment: its own (scheme base) is the
  ;; HOST's predefined one, and a compiled program would be linked
  ;; against the interpreter's world through it.  Dropped until (srfi
  ;; 264) is given a place of its own; (srfi 257), (srfi 257 box) and
  ;; (srfi 257 misc) do not reach it and stay. [cco]
  ;;
  ;; Eight more that a compiled program cannot use, each verified by
  ;; compiling (import (scheme base) <lib>) for every shadowed name.
  ;; Their sources are parked under save/compiler/clib-deferred/, whose
  ;; README says what each one needs; dropping them means an import
  ;; fails as unprovided instead of compiling against something that is
  ;; not there.
  ;;
  ;;   (srfi 151)       its towerless cond-expand branch imports (skint)
  ;;                    WHOLESALE, which collides with clib's own
  ;;                    (scheme base) on `*`
  ;;   (srfi 115)       imports (srfi 151), so it inherits that
  ;;   (srfi 146 hash)  the same collision through its own chain
  ;;   (srfi 144)       wants even? as a DS prim
  ;;   (srfi 4), (srfi 160) and every (srfi 160 ...)
  ;;                    NUMVECTORS ARE NOT SUPPORTED AT ALL.  The runtime
  ;;                    defines none of the six MARV macros the generator
  ;;                    named for them, so these libraries compiled and
  ;;                    then failed at the assembler on "unknown
  ;;                    instruction $scmi:nvp".  That held for u8vector
  ;;                    too, even though bytevectors work: clib's
  ;;                    (srfi 4) defines u8vector-ref as
  ;;                    (numvector-ref (numvector-check u8 x) i).  So
  ;;                    nothing that worked is lost by dropping them, and
  ;;                    an import now fails as unprovided instead of
  ;;                    reaching marv.  The clib files and the generator's
  ;;                    commented-out prim entries are kept, so supporting
  ;;                    numvectors later means writing the runtime half.
  ;;                    (scheme read) is unaffected: its own
  ;;                    list->numvector is local to it, serves #u8 through
  ;;                    `bytevector', and reports every other type.
  ;; [cco]
  '((scheme load) (scheme repl) (srfi 257 rx)
    (srfi 115) (srfi 144) (srfi 151) (srfi 146 hash)
    (srfi 4) (srfi 160)
    (srfi 160 base) (srfi 160 f32) (srfi 160 f64) (srfi 160 s8)
    (srfi 160 s16) (srfi 160 u8) (srfi 160 u16)
    (srfi 160 s32) (srfi 160 s64) (srfi 160 u32) (srfi 160 u64)))

;;; ---------------------------------------------------------------
;;; where the compiler's own files are
;;; ---------------------------------------------------------------
;;;
;;; Found from the library's OWN NAME.  (skint compile) must be
;;; mappable to a path -- import could not work otherwise -- and
;;; find-library-path is that mapping, so it answers the .sld this code
;;; was loaded from.  Stripping the extension names the directory
;;; beside it, which is where srt/ and clib/ live.
;;;
;;; This is better than reading (current-file) at load time: that is a
;;; dynamic stack, valid only while the file is being read, so it would
;;; have to be captured during expansion and carried.  A name can be
;;; resolved whenever it is wanted.  [cco]

(define (cp-library-name) '(skint compile))

(define (cp-base-path)
  (let ([sld (find-library-path (cp-library-name))])
    (unless sld
      (error "the compiler is not on the library path"
             (cp-library-name)))
    (dir-add-separator (path-strip-extension sld))))

(define (cp-resource name)
  (file-resolve-relative-to-base-path name (cp-base-path)))

;; Fetch a library from a KNOWN path, rather than by searching the
;; library path.  This is what fetch-library does once it has resolved a
;; name, in the same order with the same pieces; what it does not offer
;; is a way to say where to look, and the shadow environment knows that
;; exactly -- the names it serves live under clib/, by Skint's own
;; name-to-path mapping.  So nothing is appended or prepended to
;; *library-directory-list*: a lookup that reaches this environment is
;; answered from the compiler's own tree, and every other lookup is
;; delegated untouched.  [cco]
;; The compiler's own clib sources carry one expansion-time hole.
;; %cp-features% stands for the list cp-features was set to, and is
;; replaced by a quotation of it as the library's text is read; that is
;; how a compiled program's own (features) comes to answer the list its
;; cond-expand was answered from.  Nothing else is needed from the rest
;; of the compiler: a quoted list is a literal like any other, so the
;; literal collector finds it, the serializer writes it into the blob,
;; and the deserializer builds it at startup.
;;
;; The hole exists in clib/ and nowhere else.  A program's own forms do
;; not come through here, so a program that writes %cp-features% is
;; writing an ordinary unbound name.  There is one hole and one name
;; deliberately: a substitution mechanism grows into a preprocessor if
;; it is given a syntax. [cco]
(define (cp-splice-features sexps)
  (let walk ([x sexps])
    (cond [(pair? x) (let ([a (walk (car x))]) (cons a (walk (cdr x))))]
          [(eq? x '%cp-features%) (list 'quote (cp-features-expanded))]
          [else x])))

;; splice? is #t for the compiler's own clib/ sources, which carry the
;; %cp-features% hole, and #f for a library of the user's, where that
;; name is an ordinary identifier like any other.
(define (cp-fetch-library-at listname filepath sld-env splice?)
  (with-current-file filepath
    (lambda ()
      (let ([sexps (let ([s (read-file-sexps filepath #f)])
                     (if splice? (cp-splice-features s) s))])
        (unless (sexp-match? '((define-library * * ...)) sexps)
          (error "library: unexpected forms in .sld file"
                 listname filepath))
        (let ([core (xpand-define-library (caar sexps) (cdar sexps)
                                          sld-env #t)])
          (unless (and (sexp-match? '(define-library * *) core)
                       (equal? (cadr core) listname)
                       (val-library? (caddr core)))
            (error "library: internal transformer error"
                   listname filepath))
          (caddr core))))))

;; Where a shadowed name lives in the compiler's own tree.  Every name
;; in *shadow-library-names* has a file there, so a #f answer is a
;; packaging fault and fetch below reports it.
(define (cp-shadow-library-path listname)
  (let* ([clib (cp-resource "clib")]
         [p (listname->path listname (dir-add-separator clib) ".sld")])
    (and p (file-exists? p) p)))

(define (make-shadow-sld-environment)
  (define base (make-sld-environment *root-name-registry*))
  (define cache '()) ; alist: shadowed listname -> location of its library
  ;; the features the libraries in the cache were expanded against: a
  ;; library is another one under other features [cco]
  (define cache-features #f)
  ;; A shadowed name is served from clib/ and from nowhere else.  This
  ;; used to fall through to fetch-library, which re-expanded the HOST's
  ;; own source for the name against this environment -- correct often
  ;; enough to be invisible, and a trap the rest of the time: a shadow
  ;; library rewritten but not packaged was borrowed just as quietly,
  ;; and the program compiled against the interpreter's world with
  ;; nothing said.  (skint fl), (skint fx) and (skint ivset) were caught
  ;; that way only by byte-comparing the output.  Every name in
  ;; *shadow-library-names* now has a clib/ file, so the fallback has
  ;; nothing left to do and a missing file is reported instead. [cco]
  (define (fetch id)
    (let ([p (cp-shadow-library-path id)])
      (unless p
        (error "shadow library: no file under clib/ for this name" id))
      (cp-fetch-library-at id p env #t)))
  ;; A library of the user's -- one Skint has not predefined, found on
  ;; the library path -- is fetched HERE too, against this environment,
  ;; and not by delegating to base.  base is Skint's own sld environment,
  ;; and it expands a library it fetches against ITSELF: the library's
  ;; (import (scheme base)) then reached Skint's predefined (scheme base)
  ;; instead of clib's, so a name the program would have taken from clib
  ;; came out of the interpreter -- string->utf8 as the host's global,
  ;; write-u8 as the host's integrable -- and the back end, which knows
  ;; neither, refused the program.  Predefined names, (skint) and (skint
  ;; hidden) among them, have no file and still go to base.  [skomp debug]
  (define loading '())
  (define (user-library-path id)
    (and (listname? id)
         (not (name-lookup *root-name-registry* id #f))
         (find-library-path id)))
  (define (fetch-user id p)
    (when (member id loading)
      (error "library: circular import" id))
    (set! loading (cons id loading))
    (let ([lib (cp-fetch-library-at id p env #f)])
      (set! loading (cdr loading))
      lib))
  (define (cached id make)
    (cond [(assoc id cache) => cdr]
          [else (let ([lib (make)])
                  (and lib
                       (let ([loc (make-location lib)])
                         (set! cache (cons (cons id loc) cache))
                         loc)))]))
  (define (env id at)
    (let ([fs (cp-features-expanded)])
      (unless (equal? fs cache-features)
        (set! cache-features fs)
        (set! cache '())))
    (cond [(and (memq at '(ref peek)) (member id *dropped-library-names*))
           #f]
          [(and (memq at '(ref peek)) (member id *shadow-library-names*))
           (cached id (lambda () (fetch id)))]
          [(and (eq? at 'ref) (user-library-path id))
           => (lambda (p) (cached id (lambda () (fetch-user id p))))]
          [(and (eq? at 'peek) (assoc id cache)) => cdr]
          [else (base id at)]))
  env)
(define *shadow-sld-environment* (make-shadow-sld-environment))

;;; Shadow libraries are found by Skint's ordinary name->path mapping
;;; (listname->path appends the components under a directory), applied
;;; to clib/ instead of to the library path: (scheme base) is
;;; clib/scheme/base.sld, (srfi 14) is clib/srfi/14.sld, (skint ivset)
;;; is clib/skint/ivset.sld.  Nothing is appended or prepended to
;;; *library-directory-list*, so the host's own libraries are untouched
;;; and the result does not depend on the caller's -I or working
;;; directory; the interception above is what makes the shadowed names
;;; come from there rather than from Skint's predefined registry.

;;; --- cond-expand world for compiled code ------------------------------
;;; cond-expand, both in library declarations and in program code, must
;;; describe the world the compiled program will run in, not the host
;;; interpreter's.  Feature tests therefore see only (cp-features):
;;; (r7rs) plus what a standalone MARV executable provides.  Library
;;; tests, (library (srfi 1)) and friends, are answered by Skint's
;;; library-available? through the shadow environment's 'peek, so they
;;; reflect exactly the libraries compiled code can import.  Skint's
;;; features is a parameter; expand-program-files binds it for the
;;; whole expansion of a program (libraries included).
;; `skint` is claimed: a compiled program implements Skint's
;; dialect surface (DS prims plus the shadow libraries), so the
;; `skint` cond-expand branches of the copied Skint sources -- the
;; ones written against Skint builtins -- are the applicable
;; ones.
;;
;; `full-unicode` is claimed too, and that is a statement about three
;; layers agreeing.  A character IS a code point: strings are arrays of
;; them, the reader and writer carry them, and string->utf8 and
;; utf8->string are the srt's own conversions.  The classification and
;; case operations read the Unicode tables in $srtc rather than
;; testing ASCII ranges, so char-upcase, char-whitespace? and
;; string-ci=? answer for the whole repertoire.  And the OS boundary
;; carries them: file names, environment names and values go through
;; the wide Windows entry points, as Skint's own OPT_UNICODE build does.
;; (scheme char) and the Unicode branches of (srfi 14) are the visible
;; beneficiaries; those branches used to be dead.
;;
;; argv is the one place that does not carry Unicode on Windows, which
;; is also true of Skint; see the note at the OS boundary in $srtc.
;;
;; Without `full-unicode` a program has 8-bit characters, and all of that
;; is as in a Skint built without OPT_UNICODE: ds-srtc-includes picks the
;; other $srtc, and the sources are read as bytes, below. [cco]
;;
;; The tower features stay unclaimed: no full numeric tower, no
;; C99/XSI math.
;;
;; `debug` is claimed, and that is what makes (srfi 145)'s assume
;; check its expression instead of expanding to it: the library elides
;; the check when neither `assumptions` nor `debug` is a feature.  The
;; default therefore puts a compiled program where a C program is,
;; with the checks in and a switch to take them out, rather than
;; quietly compiling away every assumption the program states.  The
;; caller takes it out through cp-features; skomp's -D NDEBUG does
;; that, and hands -D NDEBUG to marv in the same breath so the C the
;; backend compiles agrees with the Scheme above it.
(define cp-features
  (make-parameter '(r7rs skint full-unicode debug)
    (lambda (v)
      (unless (and (list? v) (andmap symbol? v))
        (error "cp-features: not a list of feature identifiers" v))
      v)))

;; The features a program is actually expanded against.  cp-features is
;; what the caller set; this is that list with what the tower implies.
;;
;; A program compiled against the tower has ratios and complex numbers,
;; a complex can be exact, and its exact arithmetic is closed over the
;; operations R7RS lets it be closed over.  Skint's own tower build
;; claims exactly those four beside full-numeric-tower, and they are the
;; names the cond-expand branches in clib/ test: claiming the tower
;; alone would leave those branches on their towerless side while the
;; arithmetic beneath them had changed.  The caller can still add any of
;; them by hand, and asking twice adds nothing. [cco]
(define *cp-tower-implies* '(ratios complex exact-complex exact-closed))

(define (cp-features-expanded)
  (let ([fs (cp-features)])
    (if (memq 'full-numeric-tower fs)
        (let loop ([add *cp-tower-implies*] [acc fs])
          (cond [(null? add) acc]
                [(memq (car add) acc) (loop (cdr add) acc)]
                [else (loop (cdr add) (append acc (list (car add))))]))
        fs)))

;; library-available? decides (library ...) cond-expand tests.  Skint's
;; version answers from the host's world (root registry, then
;; find-library-path on disk), which mostly coincides with the
;; compiled-code world because the shadow environment's 'peek is
;; consulted first and dropped libraries fail at import time anyway.
;; Known wart: (library (scheme eval)) and friends test true (the
;; host provides them) although importing them into compiled code is
;; rejected as dropped.  The binding cannot be corrected from here:
;; a define in this file only shadows it in the script environment
;; (preprocess-cond-expand resolves the name in Skint's own
;; environment), and set! on the core binding is denied by Skint's
;; identifier-access rules.

;; A program of 8-bit characters is read from its files as bytes, one
;; character each, for that is how it will see any other text: the two
;; bytes of an e-acute in a UTF-8 source are a string of two characters,
;; "\xe9;" is a string of one, and #\ before the two bytes is an error.
;; Skint without OPT_UNICODE reads its programs so by itself.
;;
;; A host with Unicode would read the characters from 128 up by their
;; Unicode classes, and some are letters or spaces.  So it is given
;; stand-ins, code points D880 to D8FF: they belong to no class, and are
;; not Scheme characters, so no source has them.  The bytes are put back
;; in the forms it has read. [cco]
(define *cp-stand-in* #xD800)

(define (cp-full-unicode?)
  (and (memq 'full-unicode (cp-features)) #t))

;; the text of a source file with its stand-ins, or #f if it needs none.
;; The CR of a CR LF is left out where the host's own text files do that.
;; Nothing is assumed about the encoding, so a UTF-8 byte order mark is
;; three characters like any others, and the reader refuses them.
(define (cp-source-text filepath)
  (define ip (open-binary-input-file filepath))
  (define op (open-output-string))
  (define crlf? (char=? (directory-separator) #\\))
  (define high? #f)
  (define (put b)
    (cond [(< b 128) (write-char (integer->char b) op)]
          [else (set! high? #t)
                (write-char (integer->char (+ *cp-stand-in* b)) op)]))
  (let loop ([b (read-u8 ip)])
    (unless (eof-object? b)
      (unless (and crlf? (eqv? b 13) (eqv? (peek-u8 ip) 10)) (put b))
      (loop (read-u8 ip))))
  (close-input-port ip)
  (and high? (get-output-string op)))

;; a form fresh from the reader, with the bytes in place of the stand-ins
(define (cp-source-bytes! x)
  (define (stand-in? c)
    (<= *cp-stand-in* (char->integer c) (+ *cp-stand-in* 255)))
  (define (fix c)
    (if (stand-in? c)
        (integer->char (- (char->integer c) *cp-stand-in*))
        c))
  (define (fix-string s)
    (list->string (map fix (string->list s))))
  (let walk ([x x])
    (cond [(pair? x)
           (let loop ([p x])
             (set-car! p (walk (car p)))
             (if (pair? (cdr p))
                 (loop (cdr p))
                 (set-cdr! p (walk (cdr p)))))
           x]
          [(string? x) (fix-string x)]
          [(symbol? x)
           (let ([s (symbol->string x)])
             (if (ormap stand-in? (string->list s))
                 (string->symbol (fix-string s))
                 x))]
          [(char? x) (fix x)]
          [(vector? x)
           (let loop ([i 0])
             (when (< i (vector-length x))
               (vector-set! x i (walk (vector-ref x i)))
               (loop (+ i 1))))
           x]
          [(box? x) (set-box! x (walk (unbox x))) x]
          [else x])))

;; Skint says where in a file a read error is; ip reads from text and not
;; from the file, so this says it, in the same form.  The column is counted
;; in bytes.  The line is quoted through utf8->string because the message
;; is a string of the host, which writes it back as the bytes it was; a
;; byte that is no part of a UTF-8 character has no such string, and shows
;; as the host's replacement character.
(define (cp-source-error x ip text filepath)
  (define at
    (let loop ([left 0])
      (if (eof-object? (read-char ip))
          (- (string-length text) left)
          (loop (+ left 1)))))
  (define line-start
    (let loop ([i at])
      (if (or (= i 0) (char=? (string-ref text (- i 1)) #\newline))
          i
          (loop (- i 1)))))
  (define line-end
    (let loop ([i at])
      (if (or (= i (string-length text))
              (char=? (string-ref text i) #\newline))
          i
          (loop (+ i 1)))))
  (define line
    (utf8->string
      (apply bytevector
        (map (lambda (c)
               (let ([n (char->integer c)])
                 (if (< n 128) n (- n *cp-stand-in*))))
             (string->list (substring text line-start line-end))))))
  (define line-number
    (let loop ([i 0] [n 1])
      (cond [(= i line-start) n]
            [(char=? (string-ref text i) #\newline) (loop (+ i 1) (+ n 1))]
            [else (loop (+ i 1) n)])))
  (define before
    (string-map (lambda (c) (if (char=? c #\tab) c #\space))
      (substring text line-start at)))
  (apply read-error ip
    (string-append filepath ":" (number->string line-number) ":"
      (number->string (string-length before)) ": "
      (error-object-message x) "\n" line "\n"
      before "^")
    (error-object-irritants x)))

;; the source-file-reader for such a program, over the host's own one
(define (cp-byte-source-reader read-file)
  (lambda (filepath ci?)
    (let ([text (cp-source-text filepath)])
      (if (not text)
          (read-file filepath ci?)
          (let ([ip (open-input-string text)])
            (when ci? (set-port-fold-case! ip #t))
            (define (next)
              (guard (x [(read-error? x)
                         (cp-source-error x ip text filepath)])
                (read-code-sexp ip)))
            (let loop ([x (next)] [xs '()])
              (if (eof-object? x)
                  (reverse xs)
                  (loop (next) (cons (cp-source-bytes! x) xs)))))))))

(define (program-module-name ifile)
  (string->symbol (path-strip-extension (path-strip-directory ifile))))

;; A program source is a filename, an input port, or a list of forms.
;; Reading is the only part that differs between them, so it is the only
;; part this dispatches on: the environment, the global-name prefix and
;; the feature set are shared.  A filename is opened as given -- the
;; caller.s working directory decides what it means.  Only a file can be
;; read as bytes: a port and a list have the host's characters. [cco]
(define (cp-byte-sources?)
  (and *host-unicode?* (not (cp-full-unicode?))))

(define (for-each-program-form src proc)
  (cond [(and (string? src) (cp-byte-sources?))
         (with-current-file src
           (lambda () (for-each proc (read-file-sexps src #f))))]
        [(string? src)
         ;; Opened exactly as given: the caller.s working directory
         ;; decides what the name means, as it would for any other
         ;; tool.  NOT call-with-current-input-file, which resolves
         ;; relative to the file being read -- that is right for an
         ;; (include) nested inside a program and wrong for the
         ;; program named by the caller.  with-current-file still
         ;; records it, so those nested includes resolve against the
         ;; program itself. [cco]
         (let ([iport (open-input-file src)])
           (with-current-file src
             (lambda () (for-each-program-form iport proc)))
           (close-input-port iport))]
        [(input-port? src)
         (let loop ([x (read-code-sexp src)])
           (unless (eof-object? x) (proc x) (loop (read-code-sexp src))))]
        [(list? src) (for-each proc src)]
        [else (error "not a program source" src)]))

(define (expand-program-files ifiles modname) ; => (begin <core> ...)
  (define global (lambda (n) (symbol-append 'prog:// modname '? n)))
  (define ial (list (cons 'import (make-location 'import))))
  (define env (make-controlled-environment ial global
                  *shadow-sld-environment*))
  (define cores '())
  (define (emit-core! c) (set! cores (cons c cores)))
  (define (expand-top x)
    (if (pair? x)
        (let ([hval (xpand #t (car x) env)])
          (cond
            [(eq? hval 'begin) (for-each expand-top (cdr x))]
            [(eq? hval 'define)
             (let ([tail (preprocess-define (car x) (cdr x))])
               (if (list1? tail)
                   (expand-top (car tail))
                   (let ([loc (top-defined-id-lookup env (car tail) 'define)])
                     (emit-core! (list 'gset! (cadr (location-val loc))
                                       (xpand #f (cadr tail) env))))))]
            [(eq? hval 'define-syntax)
             (let* ([tail (preprocess-define-syntax (car x) (cdr x))]
                    [loc (top-defined-id-lookup env (car tail) 'define-syntax)])
               (location-set-val! loc (xpand #t (cadr tail) env)))]
            [(eq? hval 'define-library)
             (let* ([core (xpand-define-library (car x) (cdr x) env #t)]
                    [loc (xenv-lookup env (cadr core) 'define-syntax)])
               (location-set-val! loc (caddr core)))]
            [(eq? hval 'import)
             (let* ([core (xpand-import (car x) (cdr x) env #t)]
                    [l (cadr core)])
               (env (library-exports l) 'import)
               (emit-core! (library-code l)))]
            [(val-transformer? hval)
             (let* ([nx (hval x env)] [hv (and (pair? nx) (xpand #t (car nx) env))])
               (cond [(and (eq? hv 'begin) (list2+? nx))
                      (emit-core! (preprocess-mixed-forms (cdr nx) env env))]
                     [(memq hv '(define define-syntax))
                      (emit-core! (preprocess-mixed-forms (list nx) env env))]
                     [else (expand-top nx)]))]
            [(val-integrable? hval) (emit-core! (xpand-integrable hval (cdr x) env))]
            [(val-builtin? hval) (emit-core! (xpand #f x env))]
            [else (emit-core! (xpand-call hval (cdr x) env))]))
        (emit-core! (xpand #f x env))))
  (parameterize ([features (cp-features-expanded)]
                 [source-file-reader
                  (if (cp-byte-sources?)
                      (cp-byte-source-reader (source-file-reader))
                      (source-file-reader))])
    (for-each (lambda (src) (for-each-program-form src expand-top)) ifiles))
  (cons 'begin (reverse cores)))
