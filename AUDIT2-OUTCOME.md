# Second audit: what was done

The second audit was a boundary battery against the first round's fixes. The auditor
re-ran the first round's repros against upstream `dc04491`, then wrote new programs by
reading the functions that had changed and testing both sides of every limit in them.
Findings arrived in three groups, `bound-cc`, `bound-num` and `bound-rt`.

This document records the disposition of each finding. Items keep the report's own
identifiers so that a later audit can line its own repros up against them. Work landed in
two places: Skint itself, and the `(skint compile)` library together with its `srt`
runtime. Where both were affected the interpreter was fixed first and the change carried
across, which is the direction `clib` already takes from `pre/s.scm`.

Two findings were argued from premises that do not hold, and one proposed a remedy the
standard forbids. Those are set out in the last section rather than passed over, because a
later audit is likely to reach for the same arguments.

## Fixed

### Crashes

| id | what it was | where |
|---|---|---|
| `bound-num-7` | `(number->string 9007199254740992.0 2)` wrote 54 binary digits into a 40-byte buffer. Silent corruption from 2^40, abort from 2^48 | `c4e311e` |
| `bound-rt-3` | `display`, `write` and `write-shared` of a 200,000-deep list exhausted the C stack. The cycle and sharing pre-pass recursed before the printer's depth check was reached, so the earlier `pr_sink` fix did not cover it | `c4e311e` |
| deep `car` nesting | the interpreter's own recursive datum walks ran off the stack on the same shapes. The walks are now bounded, and the four repros that exited on a signal now report an error | `0fc90c7` |

### Conformance

| id | what it was | where |
|---|---|---|
| `bound-rt-9` | closing a binary port made it report itself textual. Open gave `textual #f binary #t`, closed gave `textual #t binary #f`, which is false under every reading of the standard | `2077986`, `0fc90c7` |
| `bound-rt-5` | `equal?` disagreed with `eqv?` on procedures. It walked a closure's captured slots instead of answering by identity. All three predicates now compare procedures by identity, as below | `82aa869` |
| `bound-rt-4` | the private copy that makes string ports safe was never freed after `close-port` and was not charged to the collector: 405 MB against 9 MB. `port_free` tested the live kind, which `close_port` had already replaced | `c9711ed` |
| `bound-rt-6` | a symbol containing U+0000 was cut at the NUL by `symbol->string`, `write` and `display`, though it was interned under the full name | `8f9e7c5` |
| `bound-rt-1`, `bound-rt-2` | the printer's depth limit refused data the previous build printed, and refused a flat list whose cars point at themselves, which is not deep at all | `c4e311e`, `0665fc4` |
| `bound-cc-1`, `bound-cc-2` | `(scheme base)` exported internal helpers, so a program defining `library` or `%error-object` stopped compiling | `c9711ed` |
| `bound-num-1`, `bound-rt-7` | the least fixnum came back from `string->number` and `read` as a flonum in every radix, because the magnitude was tested before the sign | `8f9e7c5` |
| `bound-num-3` | `string->number` refused every exactness prefix while `read` accepted them | `89b2315` |
| `bound-num-4` | `(gcd -536870912 6)` was `2.0`. The same boundary had been fixed in Skint and missed in the `clib` copy | `8f9e7c5` |
| `bound-num-5` | `(expt -1 -2)` was `1.0`. The exact path required a non-negative exponent | `8f9e7c5` |
| `bound-num-6` | `number->string` of a flonum in radix 2, 8 or 16 did not read back, though the round trip is required in every radix and only the format is unspecified away from ten | `8f9e7c5` |
| `bound-num-8` | `read` accepted a duplicate radix prefix, `#x#x10` as 16 | `89b2315` |
| `bound-num-9` | a `\x` escape with more than six hex digits was refused even when the extra digits were leading zeros | `ebdb92a`, `82aa869` |

### Found while checking the fixes, not reported

Comparing the compiled runtime against a towerless Skint, rather than against a tower
build, showed that four of these were wrong in Skint as well. Bignums had hidden them.
`gcd` reached a flonum at the least fixnum, `lcm` did the same through `abs`, `expt`
returned an inexact result for a base of 1 or -1 with a negative exponent, and `read`
accepted `#x#x10`. All four are fixed in `89b2315`, and the tower build is unchanged
throughout: its `gcd` is a separate instruction and the other two reach the values they
reached before.

## Changed

These are behaviour changes that no finding asked for. They were made because the fix
above them exposed a choice.

A numeric literal outside the fixnum range now answers `#f` from `string->number`, and
`read` reports an implementation restriction, in the interpreter and in compiled code
alike. Previously the compiled runtime returned a correctly rounded flonum. Both are
conforming. Failing early tells a user that a limit is in force, which a silently
widened result does not. The code that produced the flonum was deleted in `c5e399e` and
is recoverable from history.

`file-exists?` now asks whether a regular file is there, through `stat`, rather than
whether the file opens for reading. The two questions differ on an unreadable file and on
a directory. A directory answers `#f`, which is what `S_ISREG` says and what the procedure
is named for.

The printer now substitutes `###` for a subtree past the depth limit and raises the depth
error once the top-level print has finished, instead of aborting part way through the
output. Surrounding output survives, and the error is not raised again while formatting an
error that is already being reported.

The printer's depth limit moved from 10,000 to 4,096. The figure is measured rather than
chosen: the printer dies at about 22,000 frames under MSVC, 30,000 under gcc at `-O2` and
12,000 at `-O0`, on an 8 MB stack. 4,096 clears the lowest of those with room to spare.

## Documented

`lib/skint/compile/README.md` gained the `%%` reserved namespace, the printing depth
limit, the behaviour of `-O 0` on a large `case`, an "Argument counts" section for
compile-time arity checking, and a note that fetched user libraries are cached for the life
of the compiler library.

`doc/internals/notes.md` gained four entries: [31] on a closed port being both directions
and both types, [32] on bounding the walks over a datum and where the policy lives, [33] on
`file-exists?` asking whether a file is there rather than whether it opens, and [34] on the
three numeric answers a towerless build got wrong.

The `char-ready?` decision is recorded beside the definition in `clib/scheme/base.sld`,
with the reasoning in full, because the reasoning is the answer to the finding.

## No fix needed

### Premises in the report that do not hold

`bound-rt-5` was argued from "equal? must apply eqv? to procedures", and the conclusion
drawn was that two distinct procedures must compare `#f`. R7RS 6.1 says the opposite.
`eqv?` returns `#f` only if the procedures "would behave differently for some arguments",
and `(eqv? (lambda (x) x) (lambda (x) x))` is given as unspecified. Two `eq?`-distinct
procedures may therefore be `eqv?`, and by extension `equal?`. What survives is narrower:
`equal?` returns the same as `eqv?` when applied to procedures. The auditor's pair is
`(gen-counter)` twice, which R7RS does prescribe as `eqv?`-`#f`, and the implementation
answered `#f` there and `#t` from `equal?`. The defect was the disagreement, not the value.
This premise was accepted in the first pass through the report and had to be withdrawn.

The resolution is that a procedure is compared by identity, and by nothing else, in all
three predicates. `eq?` is pointer identity by construction. `iseqv` returns true on
`x == y`, compares flonums by their bits and bignums by value, and answers false for
everything else, which is where a closure falls (`n.c:1226`). `equal?` reaches the same
answer from two directions: `boundequal` returns not-equal on a closure header
(`n.c:1191`), and the compiled runtime settles `a == b` first and then marks two distinct
closures unequal (`rt_equal_rec`). So the three coincide on procedures.

This is worth stating because R7RS permits the opposite as well. `eqv?` "may or may not"
detect that two separately constructed procedures behave alike, so an implementation is
free to answer `#t` for `(eqv? (lambda (x) x) (lambda (x) x))`. Skint never detects it.
A finding that two behaviourally identical closures ought to compare equal is therefore
asking for permitted behaviour that this implementation deliberately does not have, and
not for conformance.

`bound-num-6` proposed that `number->string` write an `#i` prefix so the result reads
back. 6.2.7 says the result "never contains an explicit radix prefix". The fix had to be a
radix-N spelling that `string->number` accepts, which is what the documented hex-float
extension already was, so the two sides were brought together instead.

`bound-rt-8` asked for `char-ready?` to be decided by peeking. R7RS 6.13.2 ends with "If
the port is at end of file, then `char-ready?` returns `#t`", and peeking answers `#f`
there, so the suggested remedy is wrong in the one case the report spells out. `peek-char`
is also the call that can hang, so a `char-ready?` built on it tells a caller nothing it
did not already risk finding out. Both the interpreter and the compiled runtime answer `#t`
for every input port, which the letter of 6.13.2 permits. Answering better needs a runtime
primitive and remains open on those grounds, not as a violation.

`bound-cc-1` and `bound-cc-2` were classed as conformance violations. 5.2 makes it an
error "to redefine or mutate an imported binding", so refusing the program conforms, and
Appendix A "lists the exports provided by the standard libraries", which is descriptive.
They were fixed as a regression in hygiene, which is what they are.

`bound-rt-9` was argued from the claim that a closed binary port must still answer
`binary-port?` with `#t`. The report does not establish that, and it does not have to be
settled: the measured behaviour was false under the strict reading and the type reading
both.

`bound-rt-1` and `bound-rt-2` were presented alongside the conformance findings. R7RS
imposes no printing depth. They were fixed because behaviour was lost against the previous
build.

### Expectations the standard does not support

`bound-rt-10` observed that `equal?` of two distinct records is `#t`. 6.1 lists the
recursive cases and the `eqv?` cases and then says that in all other cases `equal?` may
return either `#t` or `#f`. A record is an other case.

`bound-cc-4` observed that `vector-map` with two capture points in one call lets an
element from one run appear in a continuation of another. The report concedes that R7RS
forbids only mutating earlier returns and leaves the order unspecified. The interpreter
behaves identically, so there is nothing here that distinguishes the compiler.

`I-3` observed that `(expt 2 3.0)` is `7.999999999999998`. `expt` is defined as
e^(z2 log z1) with no accuracy imposed on an inexact result. Settled in the first round
and unchanged.

`bound-num-2` observed that a non-decimal integer past 2^59 lands one ulp off. The
restriction described under Changed supersedes it: such a token now answers `#f` rather
than an imprecise number.

### Deliberate restrictions

`bound-cc-3` observed that a call with the wrong argument count is refused at compile time
even in a branch that never runs. R7RS makes a wrong count an error only when the call is
made, so the program is legal. Checking arity across a whole program is the reason the
compiler exists. The restriction is documented under "Argument counts".

`bound-cc-5` observed that `-O 0` does not rescue a 5,000-clause `case`. Reproduced here.
A `case` compiles into one large procedure, so its cost is in `ds-compile-program` and not
in the deduplication that `-O 0` skips. The README previously implied a wider claim and
now states which shapes `-O 0` helps.

## Still open

`bound-rt-8` needs a runtime primitive before `char-ready?` can answer anything better
than `#t`.

`#e1.5` answers `#f` rather than `3/2`, because the compiled runtime has no rationals.
This is a limitation of the same kind as the fixnum range and is not recorded as a finding.

Two items from the first audit were measured and not fixed: compiler time on a deeply
nested expression, and compiler memory on a procedure with 2,000 parameters.

## Verification

Skint passes `make test`, `make libtest` and `make opttest` on the default build and on
`USE_TOWER=1 USE_UNICODE=1`. `make opttest` reports nothing on a default build, because it
runs the test for an option only if the running build has that option.

skomp builds from the imported sources and its suite passes, including the three
WebAssembly targets.

Two of the auditor's own test programs stop part way by design. They read numeric literals
outside the fixnum range, which the reader now refuses, and they stop at the same line in
the compiled program and in a towerless interpreter. Three further rows fail by design:
`file-exists?` on `.` expects `#t` and now answers `#f`, and `#x1.8` expects `#f` and is
accepted by the documented hex-float extension.
