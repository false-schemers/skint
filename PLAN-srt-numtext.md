# Reading and writing numbers in srt: what is done more than once

An analysis of the number-to-text and text-to-number code in
`lib/skint/compile/srt`, against the interpreter's arrangement of the same
work. Nothing here is a change; it is the inventory, the measured drift, and
what normalising each item would take.

## The interpreter's arrangement, which is the blueprint

`n.c` is compiled into every build, tower or not, and it holds the whole
flonum text layer:

| entry | what it does |
|---|---|
| `char_to_val`, `gn_digit`, `render_exp` | digits in a radix, both directions |
| `po2b_atod` (1735) | read a binary, quaternary, octal or hex flonum |
| `po2b_dtoa` (1878) | write one |
| `strtodn` (2070) | the read dispatch: radix 2/4/8/16 to `po2b_atod`, 10 to `strtod` |
| `dnfmtsize`, `dntostr` (2200, 2210) | the write dispatch, same arms |
| `wrdn` (2258) | `dntostr` through a character callback |
| `strncmp_ci` (442) | the case-insensitive compare the number syntax needs |

`opt/n_tower.c` adds the tower on top and **has no flonum text of its own**.
Its `strtoflo` calls `strtodn` (7827), its `compfmtsize` calls `dnfmtsize`
(7903), its `comptostr` calls `dntostr` (7913-7920). The generic layer is the
tower's; the flonum layer is borrowed from the file that is always there.

The towerless generic entries sit in `n.c` too, under `#ifndef OPT_TOWER`:
`strtoint` (2090, `strtol`), `strtoflo` (2107), `strtoreal` (2127),
`strtonum4` (2178). So one file carries both the shared layer and the
towerless half of the layer above it, and the tower build replaces only the
second.

Above both, `i.c` has three instructions: `itos` spells an exact in a radix
with its own loop, `intos` hands a flonum to `dntostr`, and `ntos` picks
between them; `opt/i_tower.c` overrides `ntos` alone.

## What srt has instead

| role | interpreter | srt, towerless | srt, tower |
|---|---|---|---|
| digits, both directions | `n.c` | `srtm.c` | `tower/utower.c` |
| po2b pair | `n.c` | `srtm.c` | `tower/utower.c` |
| read dispatch by radix | `strtodn` | inline in `cstring_to_number` | `strtofn` |
| write dispatch by radix | `dntostr`/`dnfmtsize` | inline in `number_to_string` | `fntostr`/`fnfmtsize` |
| decimal flonum text | `dntostr` case 10 | `format_double` | `format_double` **and** `fntostr` |
| exact in a radix | `itos`, `inttostr` | `fmt_radix_int` | `fmt_radix_int`, `inttostr` |
| case-insensitive compare | `strncmp_ci` | `num_ci_eq` | `strncmp_ci` |
| the generic parser | `strtoreal` + `strtoint` | `cstring_to_number` | `check_number` + `strtognum` |

Read down the last two columns: the same job is done by differently named
code on each side of one option, and the tower column does several of these
twice over, because `tower/srtm.c` and `tower/utower.c` each brought their
own.

## The drift, measured

Function bodies compared with whitespace ignored, differing lines counted:

```
n.c against srt/srtm.c          char_to_val 4,  gn_digit 4,  render_exp 4,
                                po2b_atod 13,   po2b_dtoa 13
srt/srtm.c against utower.c     render_exp 0,   po2b_atod 0, po2b_dtoa 0
srtm.c against tower/srtm.c     format_double 0, fmt_radix_int 0
opt/n_tower.c against utower.c  skip_uinteger 0, skip_ureal 0, skip_infnan 0,
                                check_number 6, skip_decimal 8, strtoflo 12,
                                rattostr 7, inttostr 5, comptostr 19,
                                strtoint 25, strtognum 35, gnumfmtsize 31
```

Three things follow. The two copies inside srt are currently identical, so
they are cheap to keep in step by hand and will diverge the first time
someone edits one. `n.c`'s copy differs in thirteen lines, which is the WCPL
adaptation (`unsigned` to `int`, the trailing `return`) and not a difference
in behaviour. And the tower copies in `utower.c` have drifted furthest from
their interpreter originals exactly where the entries are, not where the
scanners are.

## The items, each with the blueprint's answer

1. **The po2b pair and its three helpers, in three files.** Blueprint: one
   copy, in the file every configuration compiles. srt has no such file.

2. **The read dispatch by radix.** `strtodn` in the interpreter; in srt it is
   `strtofn` in `utower.c` (which was `assert(0)` for every radix but ten
   until this week) and an inline chain of `if (radix == 2 || ...)` arms
   inside `cstring_to_number`. Note that `strtofn` is `strtodn` with the arms
   removed: the `default: x = HUGE_VAL-HUGE_VAL; assert(0);` line is the same
   line.

3. **The write dispatch by radix.** `dntostr`/`dnfmtsize` in the interpreter;
   in srt it is `fntostr`/`fnfmtsize` in `utower.c` plus an inline arm in each
   of the two `number_to_string` copies.

4. **Decimal flonum text, four copies of one algorithm.** `dntostr` case 10,
   `format_double` twice, and `fntostr`'s radix-10 branch. They agree today
   only because all four were made to agree this week; three of them are
   spelled differently from the interpreter's.

5. **An exact in a radix.** `itos` writes it with an in-place loop,
   `fmt_radix_int` with a reversal buffer, `inttostr` with the bignum
   formatter. Three spellings, same output.

6. **The case-insensitive compare.** `strncmp_ci` in `n.c` and in
   `utower.c`; `num_ci_eq` in `srtm.c`, written because "neither strcasecmp
   nor _stricmp is available in all three compilers" -- which is what
   `strncmp_ci` was written for too.

7. **Infinities and NaNs.** Matched by `skip_infnan` plus `strncmp_ci` in the
   tower, by `strncmp_ci` in `n.c`'s `strtoflo`, and by four `num_ci_eq`
   calls against literals in `srtm.c`.

8. **The towerless parser.** `n.c` does prefixes in `strtoreal`, integers in
   `strtoint`, flonums in `strtoflo` over `strtodn`. `srtm.c` does all of it
   in one 109-line `cstring_to_number` with its own prefix loop, its own
   `apply_exness`, its own integer accumulation and its own radix arms. This
   is the largest single divergence, and it is where the behaviour
   differences have been found.

9. **The `number->string` entry.** Three instructions in the interpreter,
   one function in each `$srtm`, with the radix rules written out twice.

10. **The `string->number` entry.** `ston` plus `strtonum4` in the
    interpreter; `string_to_number` in each `$srtm`, plus `s2n_hreserved` in
    the tower copy, each with its own radix check.

## What normalising would take

**Stage 1 is done** (18 December), and the four items below are what is left.
`srt/dn.c` holds the po2b pair, the helpers, `strtodn`, `dnfmtsize`, `dntostr`
and the two covers; `srt/dn.mvh` declares nothing and `srt/dn.h` is the C-level
interface; `cups-dsmarv.scm` includes `$dn` in both branches. `srtm.c` and
`tower/srtm.c` lost their copies of `format_double` and `fmt_radix_int`, and the
plain parser's two radix arms became one call to `strtodn`. Verified: a towerless
program now links `dn.c scmi.c scmrt.c srtm.c` and a tower one those plus
`tower/srtm.c tower/utower.c` (read off MARV's own command line, so the gates are
measuring the thing under test); 12/12 programs byte-identical on the cc target;
the parity matrix identical in both configurations on **both** targets, cc and
wasm; the rejected radices unchanged; the numeric conformance set unchanged; ten
of eleven tower probes identical, the eleventh being the pre-existing `bf` abort.
Two WCPL subset rules bit on the way, both already written down and both forgotten
anyway: every `#if` condition must mention `__WCPL__`, so a bare
`#ifndef DBL_DECIMAL_DIG` is a compile error (the value is spelled as
`DN_DECIMAL_DIG` instead), and the last statement of a non-void function must BE a
return, which a block ending in one is not.

**Stage 1, a shared module.** `$utower` is the precedent: its interface
declares nothing, and it exists so MARV puts its C file on the target
compiler's command line. A `$dn` module of the same shape -- `srt/dn.mvh`
with an empty interface, `srt/dn.c` with the po2b pair, the helpers,
`strtodn`, `dnfmtsize` and `dntostr` -- would be one source for every
configuration. `ds-srtm-includes` in `cups-dsmarv.scm` (1204) gains one line
so both branches include it. Then `format_double` becomes a call to
`dntostr`, as `n.c:1476` already does for the interpreter, and the inline
radix arms in both `number_to_string` copies become one call each.
Cost: a new module and its plumbing, plus skomp's packaging inventory.
Risk: a cross-module call out of `utower.c` is new ground; the include
resolution rules that bit the tower header before apply here too.

**Stage 2, utower calls it.** `fntostr`, `fnfmtsize` and `strtofn` go, as
`opt/n_tower.c` has no such entries. This is what makes the tower's complex
formatter and the bare flonum formatter the same code, which is the condition
I had to arrange by hand this week.

**Stages 2 and 3 are done as well** (18 December).  Stage 2: `utower.c` gave up
its copy of the layer, 458 lines, and `strtoflo`, `comptostr` and `gnumfmtsize`
call $dn -- which is what `opt/n_tower.c` does with n.c.  The tower wasm module
went from 243,082 to 240,427 bytes, so the duplicate left the binary and not only
the source.  Stage 3: the towerless parser is now `num_inex_markers`,
`num_prefixes`, `strtoint`, `strtoflo` and `apply_exness` under
`cstring_to_number`, which is `strtoreal`'s decomposition with `strtoreal`'s
names, and `num_ci_eq` is gone in favour of `strncmp_ci`, now in $dn and called
by both scanners.  The route is chosen the way n.c chooses it, from a set of
inexactness markers that depends on the radix, which is what makes the two
special cases unnecessary: the leading-dot decimal routes on its dot, `1e2` in
radix 16 is the integer 482 because `e` is a digit there rather than a marker,
and the `0x` guard is not needed because `x` marks nothing and the token goes to
the integer walk, which refuses it.

The net for stage 3 was a 102-row probe over every prefix pair, marker shape and
token edge: before the restructure the tower half was identical to its
interpreter on all 102 and the plain half differed on four, and after it the
same is true, row for row.  Those four are the towerless interpreter's C-isms,
kept out on purpose: `nan`, `inf` and `+inf` are numbers there because its
inexact reader is `strtod`, and `(string->number "0x10" 16)` is 16 because its
exact reader is `strtol`.  A tower interpreter answers `#f` to all four, and so
does this runtime.

**Stage 3, the towerless parser.** Restructure `cstring_to_number` onto
`strtoreal`'s shape: the prefix loop, then an integer attempt, then the
flonum. `num_ci_eq` goes in favour of `strncmp_ci`. This is the stage with
real behavioural risk, and it is also the one that would have prevented the
exactness-prefix and out-of-range findings from being different work in two
places.

**Stage 4 is done too.**  With their comments stripped the two `number_to_string`
bodies are 16 and 21 code lines and differ in three places, each of which is a
difference between the interpreters' own `ntos` and each of which now says so in
a comment that names the line it follows: the extra kinds in the type test, the
position of the radix check (the tower checks up front and so covers an inexact,
where the towerless copy checks inside the exact arm and leaves an inexact to the
formatter), and the `tower_text` route with its refusal.  Everything else -- the
buffer, the radix argument, the exact arm, the inexact arm, the return -- is line
for line the same.  `string_to_number` is 4 lines against 8, differing only by the
`RA_PENDING` handling that is the tower copy's reason for existing, and the radix
argument of all three `string->number` entries now goes through one `radix_arg`
per module rather than three copies of the test.

**Stage 4, the entries.** Make the two `number_to_string` bodies differ only
where their interpreters differ, and give the three `string->number` entries
one radix check between them.

## A packaging trap, found while doing stage 1

skomp's `pre/import.ssc` brings the runtime across with a **hand-written list**:
`'("srt/scmi.c" "srt/scmi.mvh" "srt/scmn.mvh" "srt/scmrt.c" "srt/scmrt.h"
"srt/scmrt.mvh")`, and the comment under it says "compiled modules name only
$scmrt and $scmi as system modules".  That stopped being true when $srtm arrived
on this branch, and $dn and $utower are not in it either.  Anyone refreshing skomp
from compile-tower has to extend that list -- `dn.*`, `srtm.*`, `utower.h` and
`tower/*` -- and fix the comment, or deriving it from the directory the way the
same file already derives compiler units from `compile.sld` and shadow libraries
from `cups-front.scm`.  Nothing in skint's own gates would catch this: it is
skomp's copy of the tree that would come up short.

## What should stay different

The radix check sits in a different place in each build because `ntos` and
the tower's `ntos` put it in different places, and each half of the runtime
follows its own interpreter. The towerless build reports an out-of-range
integer as a restriction where the tower keeps it, which is the whole point
of the split. And `utower.c`'s shrink decisions outside the text layer are
not in question here.
