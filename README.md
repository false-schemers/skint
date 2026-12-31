![](https://raw.githubusercontent.com/false-schemers/skint/master/misc/skint-252x100.png)

# Cheap and fast R7RS Scheme Interpreter
                         
SKINT is a portable interpreter for the R7RS Scheme programming language. 
Its basic configuration can be built from five C source files (~13K lines of code) with a single command. You don't have to rely on any distributives or packages; 
just compile the source files with your favorite C compiler, link them with the standard C runtime libraries, 
and you're done. Standard libraries are built in; ports of more than 100 SRFIs are available as an optional external 
directory of .sld library files. Additional functionality not required by R7RS Small is available in a form of compile-time options (see below). 

## Installation

Here's how you can compile SKINT on a Un*x-like system using GCC (\* see Windows command line below):

```
gcc -o skint [skint].c -lm
```

Some compilers link `<math.h>` library automatically, some require explicit option like `-lm` above. It can be built on 32-bit 
and 64-bit systems.

For *much* better performance (especially in floating-point calculations) you may pick another compiler, add optimization flags
and some SKINT-specific options, e.g.:  

```
clang -o skint -O3 -D NDEBUG -D NAN_BOXING [skint].c -lm
```

The NAN_BOXING option assumes that the upper 16 bits of heap pointers are zero (48-bit address space). It is recommended to use this
option on 64-bit systems that guarantee this (most of them do).

The resulting interpreter has no dependencies (except for C runtime and standard `-lm` math library) and can be run from any location.
If linked statically, it can be easily moved between systems with the same ABI. Note that this interpreter is a complete R7RS Small
system in the sense that it does not require any external files to operate (all standard libraries are built in).

In addition to the standard libraries built into the interpreter, SKINT provides external libraries in the distribution’s 
`lib` subdirectory. If you perform a manual install, you can copy this directory to any location you choose and tell SKINT 
where to find it either with command-line options or an environment variable, as described below. Alternatively, you can 
hard-code the library path into the interpreter by adding `-D LIBDIR=`*lib_path* when you compile it.

For a more traditional install, please follow the instructions below. Skint will be
installed as `/usr/local/bin/skint` command, while the optional external library will go into
`/usr/local/share/skint/` directory (unless you set a different destination via `configure` as shown below).

```
git clone https://github.com/false-schemers/skint.git
cd skint
make
make test
sudo make install
# steps below test and install the optional external library
make libtest
sudo make libinstall
```
If you would like to use the traditional install, but prefer to install SKINT to a place other than `/usr/local`,
you may insert the `configure` command between `cd skint` and the first call to `make`, e.g.

```
git clone https://github.com/false-schemers/skint.git
cd skint
./configure --prefix=/home/gwendolyn/tools/skint
make
make test
make install
# steps below test and install the optional external library
make libtest
make libinstall
```

SKINT supports optional features that can be configured prior to compilation. When using the 
`configure` script, you can enable these features with the following flags:

*   `--use-tower`: Enables full numerical tower support by defining `OPT_TOWER`.
*   `--use-unicode`: Enables full Unicode support by defining `OPT_UNICODE`.
*   `--use-enhanced-tty`: Enables built-in REPL console line editing by defining `OPT_ENHTTY`.
*   `--use-threads`: Enables threads and the `(srfi 18)` library by defining `OPT_THREADS`. Calls 
    become somewhat slower, so `--use-all` does not include it.

For example, to configure and install SKINT with the first two features enabled to a custom directory:

```
./configure --prefix=/home/gwendolyn/tools/skint --use-tower --use-unicode
make
make install
```

If you are compiling manually without the configure script, you can pass these definitions 
directly to your C compiler. Note that when enabling enhanced TTY on Linux, you must also 
link against the dynamic linking library (`-ldl`):

```
clang -o skint -O3 -D NDEBUG -D NAN_BOXING -D OPT_TOWER -D OPT_UNICODE -D OPT_ENHTTY [skint].c -lm -ldl
```

---
\* Similar build command line works on Windows/MSVC:

```
cl -O2 -DNDEBUG -DNAN_BOXING -Fe"skint.exe" s.c k.c i.c n.c t.c
```
The `misc` subdirectory contains the makefile for the NMAKE utility; to use it, please follow
the instructions in `misc/README.md`.

## Scheme Compatibility

SKINT is true to basic Scheme principles -- it features a precise garbage collector, supports proper tail recursion, `call/cc`, 
`dynamic-wind`, multiple return values, has a hygienic macro system, and a library system. It is almost fully compatible 
with R7RS Small, but has the following known limitations and deviations from the standard:

  *  fixnums are 30 bit long, flonums are doubles
  *  no support for bignums/rational/complex numbers (unless compiled with the `OPT_TOWER` / `--use-tower` option)
  *  an exact constant the build cannot represent is refused rather than coerced, which is the
     first of the two answers R7RS permits (6.2.3): without the tower, `read` raises an
     implementation restriction for `536870912` and `string->number` answers `#f` for it (6.2.7).
     An exactness prefix is applied first, so `#i536870912` is `536870912.0`, and an inexact
     constant out of range goes to an infinity, so `1e400` is `+inf.0` in every build
  *  no support for Unicode; strings are 8-bit clean, use system locale (unless compiled with the `OPT_UNICODE` / `--use-unicode` option)
  *  source code literals cannot be circular (R7RS allows this)
  
Some features of the R7RS Small standard are not yet implemented or implemented in a simplified or non-conforming way:

  *  `current-jiffy` and `jiffies-per-second` return inexact integers
  *  `string->number` and `read` accept a radix point and an exponent in radix 2, 8 and 16, where
     R7RS has no `<decimal R>` for any R but 10 (7.1.1) and so asks for `#f`: `#x1.8` is 1.5,
     `#o1e2` is 64.0 and `#x1.8p-1` is 0.75. After `e` the exponent is read in the radix in force and
     scales by it, so `#b1e10` is 4.0 and `#b1e2` is `#f`; after `p` it is decimal and scales by a
     power of two. `p` belongs to these radices only -- after a decimal, as in `1p3`, it is an error.
     `number->string` writes the same notation for an inexact number in these radices, so
     `(number->string 1.5 16)` is `"1.8"` and `(number->string 64.0 8)` is `"100.0"`, and after `e` the
     exponent is again in the radix in force: `(number->string 1152921504606846976.0 2)` is `"1e111100"`.
     Digits above nine are lower case in every radix, for an exact and an inexact number alike.
     `write-hexadecimal-float` of `(srfi 270)` writes them upper, a case that SRFI leaves open
  *  an inexact number is written in radix 10 with the fewest digits that `%g` of the C library
     needs to read back as the same number. For some powers of two this is one digit more than
     necessary: `(expt 2.0 -24)` is written as `5.9604644775390625e-8`, although
     `5.960464477539063e-8` reads back as the same number
  *  the walks over a datum descend 4096 levels and then stop rather than running out of C stack:
     `write`, `display`, `write-simple`, `write-shared`, `equal?`, `member`, `assoc` and `circular?`
     raise an error on anything nested deeper. Only the car direction counts -- the cdr direction is
     a loop, so a list of any length prints and compares, as does a vector of any width. The writers
     put `###` in place of the subtree they did not reach, so what was already written stays readable.
     `%equal`, `%member` and `%assoc` in `(skint hidden)` run the same walks and answer `-1` for the
     same condition instead of raising, which is what a heap-based replacement in Scheme is built on
  *  code and data are loaded to a depth of 12000 levels, and an error is raised on anything nested
     deeper. In code, a subexpression that is not in tail position adds levels, so a `cond` with more
     clauses than that is refused there and accepted in tail position
  *  `write` labels the nodes of a cycle that its scan runs into and the chain that reached them,
     which covers a cycle through the cdr direction and one through a car. A cycle that closes
     through a branch off the chain leaves the rest of the chain unlabelled, so with `v` = `(t)`,
     `u` = `(v)` and `t` = `(A . u)`, `(write (list t u))` prints `(#0=(A (#0#)) ((#0#)))` and `u`,
     which is on the cycle, appears twice. R7RS 6.13.3 asks for a label on every object of the
     cycle. The output is finite and reads back to the same graph up to sharing; `write-shared`
     labels all of it
  *  a procedure can be given about 255000 arguments, and a continuation as many values, or fewer if the
     recursion is deep: they are passed on the stack. `apply` and `values` raise a stack overflow error
     when the arguments do not fit. The arguments written out in one call expression, together with those
     of the calls nested in it, are limited to about 65000
  *  `string-upcase`, `string-downcase` and `string-foldcase` apply the simple character mappings, so the
     result always has the length of the argument; R7RS specifies the full algorithms, under which it may not
     (`ß` uppercases to `SS`). `string-ci=?` and its relatives follow, being defined over `string-foldcase`
  *  `char-ready?` and `u8-ready?` answer `#t` for every input port. R7RS 6.13.2 promises that the next
     read does not wait after such an answer. The promise holds for strings, bytevectors and files. It
     does not hold for a pipe or a terminal, where the read waits if no input has arrived. A text port
     reads a line at a time, so the read also waits if only a part of a line has arrived
  *  `random-integer` of `(srfi 27)` and the generators made by `random-source-make-integers` accept a
     range of at most 536870912 (2^29) in every build, where SRFI 27 allows any positive integer.
     `random-source-make-reals` accepts only an inexact unit, and signals an error for a unit finer than
     the step of its generator, about 2.3e-10
  *  `(scheme base)` exports `library`, which is not in its list in R7RS (appendix A). `cond-expand`
     recognizes `library`, like `and`, `or`, `not` and `else`, by its binding and not by its spelling,
     so the name has to be bound where a `(library ...)` requirement is used. A program that is run with
     `-p`, or a library, therefore cannot define `library` while it imports the name, and a requirement in
     the scope of another binding of `library` is an error. A parameter or a local variable may have this
     name. To define it, import `(except (scheme base) library)`. If the program also uses a
     `(library ...)` requirement, import `(rename (scheme base) (library has-library))` and write
     `(has-library (scheme write))` in the requirement. R7RS does not say how `cond-expand` recognizes
     these names, and other implementations differ
  *  a literal of a `syntax-rules` macro that has no binding matches only in the library or program that
     contains the macro. The same name without a binding in another library or program is a different
     identifier. R7RS 4.3.2 can be read to say that the two match, and other implementations match them.
     A library that exports such a macro should bind the literal and export it, as `(scheme base)` does
     with `else` and `=>`

Where R7RS leaves the behaviour unspecified, SKINT answers as follows:

  *  the operands of a procedure call are evaluated right to left
  *  `file-exists?` answers `#f` for a directory, and `#t` for any other name that exists, including a
     device or a named pipe. R7RS 6.14 does not say what counts as a file. Many implementations answer
     `#t` for a directory as well
  *  an escape from a `dynamic-wind` before thunk runs the after thunk. R7RS calls the effect of
     using a captured continuation to leave the extent of a before or after thunk unspecified
     (6.10), and SKINT treats the extent as entered once before is called
  *  `(expt -inf.0 +inf.0)` and `(expt -inf.0 -inf.0)` are `+nan.0+nan.0i` with the tower: the
     parity of an infinite exponent decides the sign and there is none, so neither a real
     answer nor an infinity is available

Here are some details on SKINT's interactive Read-Eval-Print-Loop (REPL) and evaluation/libraries support:

  *  `read` supports R7RS notation for circular structures, but both `eval` and `load` reject them
  *  all R7RS-small forms are available in the built-in `(skint)` library and REPL environment
  *  `-I` and `-A` command-line options extend library search path (`-I` prepends, `-A` appends)
  *  the initial path is specified via the `SKINT_LIBDIRS` environment var
  *  if it is set, use the directories in the var, replacing the pseudo-directory named `...` with the hardwired
     _libdir_ directory if one is built in via the `-D LIBDIR=dir` option during compilation
  *  if `SKINT_LIBDIRS` environment var is not set, use the (`./` `lib/` _libdir_ ) list as the default
  *  directories in the path are separated by colon `:` (semicolon `;` on Windows)
  *  `cond-expand` checks against `(features)` and available libraries
  *  `environment` may dynamically fetch external library definitions from `.sld` files
  *  both `eval` and `load` accept optional environment argument
  *  command-line options can be shown by running `skint --help` 
  *  both `import` and `define-library` forms can be entered interactively into REPL
  *  REPL supports single-line “comma-commands” — type `,help` for a full list,
     or see [doc/repl-commands.md](doc/repl-commands.md)
  *  documentation is under [doc/](doc/README.md): the [`(skint ...)` libraries](doc/skint/README.md)
     for users, and [internals](doc/internals/README.md) for people working on the interpreter
  *  on Un*x-like systems, interactive use of SKINT with line editing requires external readline wrapper
     such as [rlwrap](https://github.com/hanslub42/rlwrap) (unless compiled with the `OPT_ENHTTY` / `--use-enhanced-tty option`) 
  
Please note that SKINT's interaction environment exposes bindings for all R7RS Small procedures 
and syntax forms directly, so there is no need to use `import`. All R7RS Small libraries are built-in and
do not rely on any external .sld files.

### SRFI support

The optional external library in the `lib` subtree contains SKINT ports of more than 100 SRFIs. Please check 
the `lib/README.md` file for details.

## Project structure

`s.h`: Standard and system-dependent headers  
`s.c`: Bytecode definitions of many standard and internal procedures  
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;Generated from `pre/s.scm`  

`k.h`: VM registers and the VM entry points the kernel calls  
`k.c`: Skint kernel globals, startup code, and the garbage collector

`i.h`: A list of all VM instructions and their bytecode serialization  
`i.c`: Definitions of all VM instructions  

`n.c`: Internal machinery for memory management, data types, and instructions

`t.c`: Bytecode definitions for the internal expander, compiler, library, and REPL procedures    
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;Generated from `pre/t.scm`

`opt`: Sources for optional features (Numerical Tower, Unicode, Enhanced TTY, Threads)

`pre`: Sources for generated files, with scripts to generate them

`doc`: Documentation (man page, REPL commands, `syntax-rules` extensions, library and internals notes)

`lib`: Optional Scheme libraries installable with `make libinstall`  
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;`lib/srfi`: Implementations of supported SRFIs  
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;`lib/skint`: Skint-specific libraries

`test`: Tests for Skint itself and supported libraries

`misc`: Miscellanea (Windows make file, benchmarking wrappers etc.)

## Origins

Parts of SKINT's run-time system and startup code are written in [#F](https://github.com/false-schemers/sharpF), 
a language for building Scheme-like systems. Its #F source code can be found there in `precursors` directory:

[skint/pre](https://github.com/false-schemers/skint/tree/main/pre)

SKINT's hygienic macroexpander is derived from Al Petrofsky's EIOD 1.17 (please see the t.scm file for the original copyright info).
SKINT's VM and compiler follow the stack machine approach described in “Three Implementation Models for Scheme” thesis by R. Kent Dybvig
([TR87-011](https://www.cs.unc.edu/techreports/87-011.pdf), 1987).
Supporting library code comes from #F's [LibL library](https://raw.githubusercontent.com/false-schemers/sharpF/master/lib/libl.sf).

## Family

Please see [SIOF](https://github.com/false-schemers/siof) repository for a single-file R7RS Small interpreter. It is
more portable and easier to build, but is less complete and runs significantly slower.
