## (skint compile) — the whole-program Scheme to MARV compiler

`(skint compile)` translates a Scheme program into a MARV module. MARV is a
portable assembly intermediate language; its own tool chain turns the module
into a native executable. The compiler runs as an ordinary Skint library, so
the host is a Skint interpreter, while the program it produces is standalone
and carries none of Skint's own state.

The compiler is a whole-program compiler. It expands the program and every
library the program imports, shakes out what is unreachable, and emits one
module. There is no separate compilation and no linking of Scheme units.

A compiled program runs against a different library set from the one the host
provides. That set is written for a standalone executable and is narrower than
either R7RS or Skint. The sections on capabilities below describe where it
stops.

### Interface

`(compile-program input)` → *unspecified*
<br>`(compile-program input output)` → *unspecified, or a MARV module*
<br>`(compile-program input output param val ...)` → *unspecified, or a MARV module*
<br>`(compile-program input param val ...)` → *unspecified*

*input* is the program to compile. It may be a filename, an input port, or a
list of forms already read. A filename is used exactly as given, so it means
what it would to any other tool and the working directory decides.

*output* says where the module goes. A filename writes it to that file, again
used exactly as given. An output port writes it there. `#t`, which is the
default, writes it to the current output port. `#f` writes nothing and returns
the module as an S-expression instead; a MARV module is a list structure, so
this is the whole module and not a rendering of it.

Each *param* *val* pair sets a parameter for the duration of the call. An
explicit pair overrides the parameter's current value, so

```scheme
(compile-program "foo.scm" cp-optimize 2)
(parameterize ((cp-optimize 2)) (compile-program "foo.scm"))
```

mean the same thing. *output* is omitted exactly when the argument in its place
is a parameter, so both argument shapes above are unambiguous.

It is an error if a *param* is not a parameter, or if a *param* is given
without a *val*.

A second call compiles independently of the first; nothing of one program's
module carries into the next.

A library the program imports is read once and kept for the life of the compiler
library, so a second `compile-program` call in the same session does not see a
library file edited between the two. A host that compiles once per process, which
is what the command-line compiler does, never meets this.

`(cp-optimize)` → *exact integer*

The optimization level, an exact integer from 0 to 3. The default is 1 and is
what the compiler does. Level 0 skips the unit dedup: identical MARV funcs are
not collapsed, so the module is around 1.6 times the size, and a program with
thousands of machine-generated top-level forms or `cond` clauses compiles in a
fraction of the time -- a 5000-clause `cond` in 33 s rather than over 300. Hand
written programs do not reach the sizes where this shows. What level 0 skips is the
dedup and nothing else, so it helps the shapes whose cost is there and no others: a
large `case` compiles into one procedure rather than many, so its time is in the
compile itself and level 0 does not move it -- measured, a 5000-clause `case` takes
about 370 s at either level. Levels 2 and 3 are
accepted and validated, and are not yet interpreted. It is an error to set the
parameter to anything else.

`(cp-stack-pages)` → *exact integer*

The size of the compiled program's root stack, in pages. A page is 65536 words
of eight bytes, so the default of 128 pages is 64 MiB. The floor is 1 and there
is no ceiling; it is an error to set the parameter to anything that is not an
exact integer of 1 or more.

The stack is emitted as one BSS data segment, so its pages are touched only as
the stack grows and the cost of a large value is address space rather than
memory or object size. 1 MiB was not enough for the deepest non-tail recursion
in the benchmark set, which is where the default comes from. Lower it for a
target whose address space is the binding constraint, not to save memory.

A program that outgrows the stack reports it and exits with status 1:

```
scmrt: stack overflow: 64513 words of a 65536-word stack;
 recompile with a larger --stack-pages
```

Every transfer that pushes a frame compares the stack pointer it is about to
pass against a limit, and the runtime raises the limit in steps until it is one
red zone short of the end. So the report comes before anything is written past
the segment. The red zone is 1024 words, and a procedure whose frame is larger
checks it on entry. `apply` checks its own frame before spreading the argument
list, because its size depends on the list.

`(cp-features)` → *list of symbols*

The feature identifiers the program is compiled against. The default is

```scheme
(r7rs skint full-unicode debug)
```

`cond-expand`, in the program and in every library it imports, is answered from
this list, and so is the `features` procedure a compiled program calls at run
time: the list is written into the module as a literal, so the two cannot
disagree. The list describes the world a compiled program runs in, which is
not the world of the interpreter compiling it: there is no numeric tower above
the fixnums and flonums, and no C99 or XSI mathematics, so those identifiers
are absent and the branches that test them are not taken. Nothing of the host or of the target is added to the
list: one module is assembled for any of the backends, so the compiler is in no
position to claim an operating system or a byte order, and a caller who knows
which one it will be adds the identifier. Tests of the form
`(library (srfi 1))` are answered elsewhere, from the libraries a compiled
program can import. It is an error to set the parameter to anything that is not
a list of symbols.

`debug` is the one identifier in the default that changes a program mentioning
no feature at all. `assume`, from SRFI 145, elides its check when neither
`assumptions` nor `debug` is there, so with the default an assumption is
checked and a program that breaks one reports it and exits. Leaving `debug` out
compiles the assumptions away, which is the state a C program reaches by
defining `NDEBUG`.

`full-unicode` decides what a character is. With it a character is a Unicode
code point, and text outside the program is UTF-8. Without it a character is one
of 256 and a string is a sequence of bytes, as in a Skint built without Unicode:
text passes through the program as the bytes it consists of, only ASCII letters
have a case, and file names go to Windows in its ANSI code page. The program is
smaller by the character tables and faster where it works with strings. Its
source files are read as bytes too, so a character above ASCII in a UTF-8 source
is as many characters of a string literal as it has bytes, and a byte order mark
is not skipped. It is an error for a program without `full-unicode` to contain a
character above 255, such as `"\x3bb;"`, or to follow `#\` with a character above
ASCII; `#\xe9` is the way to write one. A program given as a port or as a list of
forms has the characters it was read with.

### What it emits

The module is named `$ds$program`. The name is fixed rather than taken from the
program, because MARV's own libraries are unprefixed and a program named after
one of them would otherwise collide.

Ahead of the module the compiler emits the three includes its output is written
against, in this order:

```scheme
(include system $scmrt)
(include $scmn)
(include system $scmi)
```

The order matters, and `system` matters: it is what makes MARV link each
library's companion C file.

### Dependencies

Compiling needs a Skint interpreter and nothing else. The host needs no numeric
tower; the compiler computes the 32-bit constants it emits as whole values
whether the host holds them exactly or as flonums.

Turning the module into an executable needs MARV, which is not part of this
tree. The runtime the module is written against is, under `srt/`: `scmrt` is
the runtime kernel, `scmn` the object primitives, `srtc` the characters and
strings, `scmi` the instruction macros, `dn` the text of numbers, and `srtm` the
arithmetic. Each is a MARV header, and all but `scmn` have companion C files
that MARV compiles at link time. `srtc` and `srtm` come in two versions: the ones
in `srt/unicode/` and `srt/tower/` are for programs that have `full-unicode` and
`full-numeric-tower` among their features. MARV has to be told where they
are, as both a library and an include path, and `srt/` is found beside this
file. Nothing in the compiler reads `srt/`; it is there for the link step.

### The language a compiled program is written in

A compiled program is ordinary R7RS Scheme and imports libraries normally. What
differs is which libraries exist, and what the ones that exist can do.

These `(scheme ...)` libraries are provided: base, box, case-lambda, char,
complex, cxr, file, inexact, lazy, process-context, r5rs, r5rs-null, read,
time, write.

The libraries a compiled program imports may export identifiers whose names begin
with two per cent signs, beyond the ones the report lists. They exist for the
libraries' own use, they are undocumented by design, and a program must not refer
to them: what they are and whether they are there at all can change between
releases. The two per cent signs are the whole of the convention, in the spirit of
the leading underscores C reserves for its implementation, and they are chosen so
that a name a program might plausibly pick does not collide with one of them. One
per cent sign carries no such meaning and is an ordinary name.

A set of `(srfi ...)` libraries is provided as well, and of Skint's own
libraries `(skint fx)` and `(skint fl)`. `clib/` beside this file is the
authority on which libraries a compiled program gets; the ones with a file of
their own are rewritten for the compiled world, and the rest are taken from the
host's sources and re-expanded against that world.

These are not provided, and it is an error to import one: `(scheme load)`,
`(scheme repl)`, and the libraries parked under `clib-deferred/` in the
compiler's scratch tree, whose README says what each one still needs.

Skint's other libraries are not available to a compiled program. They are
written against the interpreter, so a program that imports one may compile
until it reaches a name the runtime has nothing to lower, and then it is an
error.

### Limitations compared to R7RS

#### Numbers

A compiled program has fixnums and flonums. It has no exact rationals, no
complex numbers and no bignums, and its fixnums are 30 bits wide. An exact
result outside that range becomes a flonum, which is what a towerless Skint
does, so a towerless host agrees with the compiled program on where that
boundary lies.

It is an error for a program to contain an exact rational literal, a complex
literal, or an exact integer literal outside the fixnum range.

That boundary is drawn differently on the way in than it is in arithmetic. An
exact constant the program cannot represent is refused rather than coerced,
which is the first of the two answers R7RS 6.2.3 permits: `read` reports an
implementation restriction for `536870912`, and `string->number` answers `#f`
for it, as 6.2.7 provides for a number that cannot be represented. An exactness
prefix is applied first, so `#i536870912` and `#i12345678901` are flonums, and
an inexact constant out of range goes to an infinity, so `1e400` is `+inf.0`.
A towerless Skint answers each of these the same way.

`(scheme complex)` is provided over the reals, following a towerless Skint
rather than inventing a policy: `real-part` answers its argument, `imag-part`
an exact zero, `magnitude` the absolute value, `angle` an exact zero or pi. The
two constructors accept an exact zero as their second argument and report that
the result cannot be represented for anything else.

#### eval

A compiled program cannot use `eval`: it is the interpreter and the library
manager, which is outside a compiler's scope. Importing `(scheme eval)` is not
refused, and a program that imports it without naming `eval` or `environment`
compiles and runs. Naming either of them is refused at compile time, with
`global defined by no library and not a DS prim`, because the library set has
no counterpart to define them. A mention that survives only in code the
compiler drops as unreachable goes with it.

`(scheme r5rs)` is the exception: it defines `eval`, `interaction-environment`,
`scheme-report-environment` and `null-environment` as stubs that report when
called, so there they compile and fail at run time instead. It has no
`environment`, that being `(scheme eval)`'s name rather than an R5RS one. So
`eval` behaves differently depending on which library it was imported from.

#### Reading

`(scheme read)` is a real reader, with these differences. Only `#u8(...)`
constructs a typed vector; the other typed-vector syntaxes are an error, there
being no object to construct. Rational and complex literals read back as
symbols. An exactness prefix is read, in either order with a radix prefix: both
`#e#x10` and `#x#e10` are 16, which is R7RS's answer, and a repeat of either
kind is not a number. `#e` on a value that is not an integer is refused, there
being no exact rational to return, so `#e1.5` is `#f` from `string->number` and
an invalid token to `read`; the two share one syntax, the prefix being read by
`string->number` in both cases. Case folding applies to the datum being read in
that call and is not a property of the port, and it folds the ASCII letters
only: under `#!fold-case` any other letter is read as written.

Skint accepts a radix point and an exponent in radix 2, 8 and 16, and a `p` binary
exponent, as an extension, and a compiled program reads them too: `#x1.8` is 1.5,
`#o1e2` is 64.0 and `#x1.8p-1` is 0.75, in `read` and in `string->number` alike.
R7RS has no `<decimal R>` for any R but 10 (7.1.1), so `#f` would also be a
standard answer; the extension is here because 6.2.7 asks that a flonum written
in radix 2, 8 or 16 read back as itself, and `number->string` writes it that way.

#### Characters and strings

`string-upcase`, `string-downcase` and `string-foldcase` apply the simple
character mappings, one character in and one character out, so the result
always has the length of the argument. R7RS specifies the full Unicode
algorithms, under which it may not: the full uppercasing of a sharp s is `SS`
and of the fi ligature is `FI`. `string-ci=?` and its relatives follow, being
defined over `string-foldcase`. Skint behaves the same way, whether or not it
was built with Unicode support, so the interpreter remains the oracle here.

The one part of that section R7RS does not require is the final sigma: a
`string-downcase` may map an upper-case sigma to the ordinary lower-case form
in every position, which is what happens here.

#### How deep a datum prints

`write`, `display`, `write-simple` and `write-shared` walk a datum on the C
stack and stop at 4,096 levels, where a compiled program prints what it had
reached, puts `###` in place of the subtree it did not, says `datum nested
deeper than 4095 while printing` and exits 1. Skint stops at the same depth and
raises an error there instead, which a program can catch. Only the car direction
counts: the cdr direction is a loop, a labelled tail included, so a list of any
length prints however many of its pairs carry labels, as does a vector of any
width. The two scans that find the shared structure stop at the same depth, so
the labels and the walk agree about what was reached.

#### How large a call or a literal can be

A call written in the program can have 1000 arguments, and one with more is
refused when the module is built. The limit applies to a call of a primitive
such as `list` too. `apply` can pass more, as many as the stack has room for.

A literal can be nested 1000 levels deep, and a deeper one is refused when the
module is built. A list or a vector of any length is one level, but each pair of
an improper list is a level of its own.

#### Argument counts

A call whose argument count does not match the procedure is refused when the module
is built, wherever the call appears. R7RS makes a wrong count an error only when the
call is made, so a program with such a call in a branch that never runs is legal and
is refused here anyway. Checking what it can before the program runs is what a
whole-program compiler is for, and the check has no run-time cost, so the trade is
deliberate; a program that wants the call to exist unreached can put it behind a
procedure the compiler cannot see through, such as one reached through `apply`.

#### Ports and files

`char-ready?` and `u8-ready?` answer `#t` for every input port, as in Skint. R7RS
6.13.2 promises that the next read does not wait after such an answer. The promise
holds for strings, bytevectors and files. It does not hold for a pipe or a
terminal, where the read waits if no input has arrived.

`file-exists?` answers `#f` for a directory, and `#t` for any other name that exists,
including a device or a named pipe, as in Skint.

#### The name `library`

`(scheme base)` exports `library`, which is not in its list in R7RS (appendix
A). `cond-expand` recognizes the names in a requirement by their bindings, as
Skint does, so `(library ...)` works only where `library` has the binding that
`(scheme base)` provides. A program or a library that imports the name cannot
define it: `(define library 1)` is refused when the module is built. A parameter
or a local variable may have this name.

A program that defines `library` can leave the import out:

```scheme
(import (except (scheme base) library))
```

If it also uses a `(library ...)` requirement, it can rename the import and use
the new name in the requirement:

```scheme
(import (rename (scheme base) (library has-library)) (scheme write))
(define library 1)
(cond-expand
  ((has-library (scheme write)) (write library))
  (else #f))
```

Both forms of import depend on the export, so they are not portable. R7RS does
not say how `cond-expand` recognizes these names, and other implementations
differ.

#### Literals of macros

A literal of a `syntax-rules` macro that has no binding matches only in the
library or program that contains the macro, as in Skint. The same name without a
binding in another library or program is a different identifier. R7RS 4.3.2 can
be read to say that the two match, and other implementations match them. A
library that exports such a macro should bind the literal and export it.

#### Errors

There are two kinds of errors.

Where R7RS says that an error is signaled, a compiled program raises an object,
and `guard` and `with-exception-handler` can catch it. These are a file that
cannot be opened or deleted (`file-error?`), text that `read` cannot parse
(`read-error?`), `error`, `raise`, and a handler of `raise` that returns. If
nothing catches the object, the program reports it and exits with a non-zero
status.

Where R7RS says that it is an error, a compiled program reports it and exits
with a non-zero status, and the program cannot catch this. The operations on
pairs, lists, vectors, strings, characters, bytevectors, symbols, ports and
boxes check the types of their arguments, and that an index or a length is in
range. So do the numeric operations, the `fx` and `fl` ones included. An
operation whose result is not used may be left out together with its check. A
program that runs out of memory exits in the same way.

Error reporting is not a contract: do not depend on the wording.

Some checks are stricter than Skint's. `length`, `append` and `apply` report an
improper list, where Skint takes the pairs up to the last one. A search in a
circular list for something that is not in it does not end, in either.

### Limitations compared to Skint

The compiler accepts the language Skint accepts, including Skint's
`define-syntax` extension, because it uses Skint's own expander. The limits are
in the runtime, not in the syntax.

Beyond the numeric tower and the library set above, a compiled program is not
an interpreter: it has no global store to define into at run time, no name
registries, and no library manager. The tooling libraries that depend on those
have no counterpart here.

One value differs, and it is an unspecified one. An `(include "f")` over a file
with no expressions in it stands in expression position for an empty `begin`,
which R7RS does not admit as an expression. Skint answers whatever its
accumulator happens to hold; a compiled program answers the void.

### Layout

| Path | What it is |
|---|---|
| `cups-base.scm` | utilities, the expression representation, the shared passes |
| `cups-signatures.scm` | primitive signatures and effects |
| `cups-passes.scm` | the middle-end passes |
| `cups-front.scm` | whole-program expansion, and the environment that serves `clib/` |
| `cups-dsmarv.scm` | the direct-style back end, the MARV printer, and the entry point |
| `clib/` | the libraries a compiled program is linked against |
| `srt/` | the MARV runtime the emitted module is written against |

The sources are `(include)`d by `../compile.sld` in the order above. They are
one program split for reading, not separate units: a definition in a later file
may shadow an earlier one.

[cco]
