## Implementation notes

Numbered notes referenced from the sources. A comment block long enough to push code
off the screen lives here instead, and the source keeps a one-line pointer:

```c
/* see notes.md [3] */
```

Numbers are permanent: add at the end, and leave a retired entry in place saying what
became of it rather than renumbering. Nothing outside this file depends on the order.

### [1] Why a procedure is recognised by its header alone

`n.h`, the procedure section.

A procedure — a VM closure — is a block whose header carries `CLOSURE_MTAG`, so
`is_procedure` is that one test: a heap pointer whose header word has the closure
tag. Nothing about cell 0 enters into it. The debug versions in `n.c` return the
same answers and assert the rest of the shape — that cell 0 really is a code vector
of at least one instruction word.

This replaced an older test that read cell 0 and asked whether it pointed into the
heap. That worked because every other block kind was obliged to keep a non-pointer
there — a size immediate for vectors, boxes, pairs and tuples, a symbol for a
record's type — and it is the obligation that made a record type descriptor have to
be an immediate. With the kind in the header, cell 0 is free: a pair's car is cell 0,
and an rtd can be any object but `#f`.

`is_procedure` is a macro rather than a static function because it sits in every call
instruction, where the extra inlining step costs the register allocator six
instructions per call. It evaluates its argument twice, so pass it a variable, as
every caller does.

### [2] What a failure object is, and how it is built

`i.c`, `build_fail_object`.

It is shaped as an ordinary continuation — the same adapter code at `[0]`, the
dynamic state at `[1]`, a stack image from `[2]` — so `closure->vector` and anything
that walks a continuation work on it unchanged, and `wck`/`wckr`/`rck` accept it as
the real thing.

What makes it safe is the top of its stack image. `wckr` restores the image and pops
the topmost two slots as the return frame, so those two slots hold
`cx_failure_halt_closure` and a zero offset. Invoking a failure object therefore
returns straight into a bare `halt` and resets cleanly, instead of resuming a
computation whose stack is meaningless. The failing stack is not re-enterable, and
this is how that is enforced without a special case anywhere else.

Layout of the finished block, length `n + 4` where `n` is the captured region:

```
[0]      cx_continuation_adapter_code
[1]      cx_dynamic_state
[2..]    the vm stack as it stood, oldest first, ending with the irritants,
         their count, and the message
[len-2]  cx_failure_halt_closure   ) the return frame that makes an
[len-1]  0                         ) accidental call halt
```

So from the end: message at `len-3`, count at `len-4`, irritants below that. The
caller has already pushed the irritants and their count; `build_fail_object` pushes
the message, snapshots, and leaves a halt return frame on the now-empty stack for the
handler call that follows.

`doc/internals/stack.md` covers the surrounding machinery.

### [3] Why the failing frame is pushed, and why it is guarded

`i.c`, `push_failing_frame`.

The failing procedure is in `rd` and the point it failed at in `ip` — registers, not
stack — so a plain snapshot of the stack misses the innermost frame, the one that
actually failed. Pushing it the way `save` does makes a walk of the captured stack
start at the failure point rather than at its caller.

It is guarded because not every failure arrives with `rd` and `ip` agreeing: the
stack overflow raised from `callsubi()` runs with `rd` already holding the callee
while `ip` still addresses the caller's code, where the offset would be meaningless.
Better no innermost frame than a false one. The red zone, `VM_STACK_RSZ`, leaves room
for these two words even when the failure is the overflow itself.

For anything that walks this: the values sitting above this frame are whatever
happened to be on the stack mid-instruction, so unlike a frame that a completed
`save` pushed, its extent is arbitrary. A walker must not assume the innermost frame
is shaped like the rest.

### [4] The bytecode of dynamic-wind's internal lambda

`i.c`, the module table entry for `dynamic-wind`.

```
,    save argc by pushing it on top of args in stack
${   push new frame for return from %dynamic-state-reroot!
:0   get 'here' dynamic state from internal lambda's display
,    put it on the stack for dynamic-state-reroot!
@(y22:%25dynamic-state-reroot!)   get the d-s-r! procedure
[01  call it with 1 argument ('here' dynamic state)
}    we will return here when d-s-r! is finished
_!   pop saved argc from stack into ac register
K6   use sdmv opcode to return args from the lambda
```

`%x` procedure checks are inserted for early error detection. Ending in `sdmv` is
what makes `dynamic-wind` transparent to multiple values.

### [5] The bytecode of the continuation adapter

`i.c`, the `"K"` module table entry.

```
k!   first attempt; does not return if nothing to un/re-wind
,    save argc by pushing it on top of args in stack
${   push new frame for return from %dynamic-state-reroot!
:0   get old dynamic state from continuation's display
,    put it on the stack for dynamic-state-reroot!
@(y22:%25dynamic-state-reroot!)   get the d-s-r! procedure
[01  call it with 1 argument (old dynamic state)
}    we will return here when d-s-r! is finished
_!   pop saved argc from stack; we are ready to retry
k!   retry; should not return this time
%%   signal an (argument?) error if we return
```

### [6] Why closure? is kept apart from procedure?

`i.c`, the `clop` instruction.

`closure?` answers whether its argument is a heap-allocated VM closure, i.e. a block
whose cell 0 is a code vector. That is the thorough form of the test `procedure?`
makes: `procedure?` settles for any heap pointer in cell 0, which nothing but a code
vector can be, so the two agree on every object the VM builds.

They are kept apart because `closure?` is the one that cannot be fooled by a
hand-made block, and because `(skint disasm)` reads closures and wants to be sure of
one. Their bodies are also deliberately not identical, so that `/OPT:ICF` has no pair
to fold — see the `.text$vm` arrangement.

### [7] What the debug predicates in n.c assert

`n.c`, the typed section and the procedure section.

They give the same answers as the quick tests in `n.h`, with the convention asserted.

For typed objects: that the object is a block — not a native — and has a cell 0 of
its own for the rtd. The quick version reads the header alone, which is sound
because a native's header holds a type-descriptor pointer, and a pointer can never
carry a microtag pattern: a header is odd, a type pointer is not.

For procedures the assertion runs in both directions: on a yes, that the object
really is a well-formed closure; on a no, that nothing closure-shaped was passed
over.


### [8] Why a bytevector output port carries a length of its own

`n.h`, the bytevector output port section; `n.c`, `bvoctl`.

A bytevector output port is a `cbuf_t`, and until positions arrived its `fill` was
both the write position and the end of the data: `get-output-bytevector` handed back
`fill - buf` bytes. `CTLOP_SETPOS` breaks that identity. Seeking back to byte 3 of a
ten-byte port and writing one byte there has to leave the other nine in place, which
is what the same seek does to a file; moving `fill` back to 3 would instead have made
the port three bytes long and the write would have ended it at four.

So the port is a `bvofile_t`: the buffer, plus `hwl`, the length the data had when a
backward seek moved `fill` off the end of it. The effective length is the larger of
the two, which is what `bvolen` returns and what `gos` and `gob` ask for. Nothing
else changes. `hwl` starts at zero and stays there unless a seek moves back, so a
port that is only ever appended to behaves exactly as it did; and the `cbuf_t` is the
first member, so `cbputc` goes on serving as the port's `putch` untouched.

The field is on this port rather than on `cbuf_t` because `cbuf_t` is also the
scratch buffer used throughout `n.c`, where `fill` is the length and nothing seeks.
The string output port is still a plain `cbuf_t` and answers -1 to both position
operations; whenever text ports get positions, it will need the same treatment.

Seeking past the end of the data is refused rather than zero-filling, on both kinds
of bytevector port: growing the buffer with bytes nobody wrote is a bigger promise
than the operation needs to make.

Two things follow for `gos` and `gob` in `i.c`, which hand back what such a port has
collected. The length has to come from `bvolen` rather than from `fill - buf`, or a
port that was seeked back loses its tail; and `cbdata` must not be used to get at the
bytes, because it writes its terminating zero *at* `fill`, which on such a port is a
byte of the data. The two instructions therefore take the bytevector port apart
themselves and leave `cbdata` to the string port, where `fill` really is the end.

### [9] How a port's position is passed around

`s.h`, the file offset section; `n.h`, the `ctlop_t` declaration; `n.c`, `bvictl`,
`bvoctl` and `bfctl`; `i.c`, the port position instructions.

A ctl method answers `-1` for an operation it does not implement, `0` on success,
and a positive code on failure, so a caller can tell "this port cannot do that" from
"that did not work". `noctl` is the method that refuses everything. The two position
operations are

```c
int xxxctl(CTLOP_POS, void *pdata, int64_t *ppos);
int xxxctl(CTLOP_SETPOS, void *pdata, int64_t *ppos, int origin);
```

where `origin` is `SEEK_SET`, `SEEK_CUR` or `SEEK_END` as for `fseek`. A null `ppos`
asks whether the operation is there at all — `-1` no, `0` yes — and passes no origin,
which lets a caller find out what a port can do without disturbing it. The failure
codes are `1`, the operation itself failed, and `2`, the position is out of range.

#### Why the ctl layer counts in int64_t

A byte offset is an integer, and a port has no business knowing that Scheme counts in
something else. Everything above the ports is free to change — `%port-tell` could
start handing back a record, or a rational — without a port method being touched.

It also gave the conversion one home instead of two. While positions travelled as
whole doubles, `n.c` had to test for wholeness and for the `int64_t` range on the way
in, and for double representability on the way out, and it needed `floor` and `ldexp`
to do it. None of that is in `n.c` now, and there is no floating point anywhere in
the port code.

#### What the instructions do with it

`%port-tell` returns the position as a fixnum when it fits one; failing that, as a
bignum where there is a tower, since a bignum holds any offset exactly; and failing
that, as a whole flonum. That last case is what puts a ceiling on a build with no
tower: past 2^53 a double can no longer name every integer, so rather than hand back
a rounded position the instruction answers `#f`, which the `(srfi 192)` cover turns
into a file error. The cap is deliberately the simple `> 2^53` rule and not a test of
whether each particular value survives the round trip: some larger integers do and
some do not, and a `port-position` that worked at 1e16 but failed at 1e16+1 would be
worse than one that declines predictably.

`%port-seek` accepts any integer form — a fixnum, a whole flonum, or a bignum with
the tower — and converts it to `int64_t`. A value that is not an integer is a type
error, as passing a string would be. A value that is an integer but names no
reachable position is not: it answers `#f`, and the cover raises a file error. The
origin is `0`, `1` or `2` in Scheme rather than the `SEEK_*` constants, whose values
C does not fix.

#### Offsets and the platform

`fileoff_t` in `s.h` is the widest offset the platform offers — `_ftelli64` and
`_fseeki64` on MSVC and MinGW, `ftello` and `fseeko` where `_POSIX_VERSION` is at
least 200112L, and plain `ftell` and `fseek` otherwise. A stream can outgrow a 32-bit
offset, so on a system whose `off_t` is still 32 bits the fallback is all there is and
positions past 2gb are out of reach. `FILEOFF_IMAX` is what an `int64_t` position is
checked against before it is narrowed.

The binary file ports are opened in binary mode, so an offset is a plain byte count.
A byte pushed back with `ungetc` has already moved the stream's own position back, and
`fseek` discards the pushback, so neither operation needs to adjust for it.

`bfctl` serves both binary file ports and passes everything else through to `fctl`,
which is where `CTLOP_OFL` is handled; the text file output port keeps `fctl` alone,
since text ports have no positions yet.

#### Two checks that are easy to misread

In `bvictl` and `bvoctl` the incoming offset is tested against the span of the data
*before* the origin is added, not only after. The result has to land in `[0, span]`,
so an offset wider than the span could not get there whatever the origin — and doing
it in that order is also what keeps the addition from overflowing.

In `bfctl` a negative `SEEK_SET` position is refused with code `2` rather than being
handed to `fseek`, which would fail it with code `1`. It is the one out-of-range
position that can be named without asking the stream: a relative one only turns out
to be out of range when `fseek` says so. The bytevector ports answer `2` for the same
mistake, so the two kinds of port agree.

### [10] What a from-space header word can be

`k.c`, `toheap2` and `finalize`.

A block header word is read as one of three things during a collection. An immediate
carries the block's size and microtag. A pointer into the other semispace is a
forwarding word, written when the block was copied. Any other pointer is a type
descriptor, which marks a block holding a malloc'd payload, and `finalize` calls its
`free` for a block that was not copied. The three are told apart by their values
alone: nothing in the block says which it is.

Two of the three are pointers, so the only thing separating them is the heap window
test, `(o - (h + 1 word)) & hmask`. It is masked against the word after the base
rather than the base itself because an object pointer addresses the word after its
header, so a block with no payload -- an empty vector is the only one -- has a
pointer one word past the space holding it. The accepted set is then exactly the
space's own object pointers, from the base plus one word up to and including the word
after the last one.

That top end is the one address the test cannot place. It is where a zero-payload
block at the very top of the space points, and it is also the address of the first
word after the space, so a pointer to whatever is allocated there is accepted as
well. The spaces and the malloc'd payloads come from the same allocator, and every
word of a space is scanned, payload pointers included, so the value can arrive from
outside. Whether it can arrive depends on the allocator. glibc puts a chunk header in
front of every payload, so the word after one allocation is never the start of
another; an allocator that keeps its metadata out of line can place two payloads end
to end.

It does arrive. On macOS a compile of a program that imports a user library aborted
in `free()` during a collection, often enough to see in a few dozen runs. An
instrumented collector caught it: a live string's payload pointer had been rewritten
to a heap address, the value it held before being rewritten was exactly the end of
from-space, and the next collection passed the heap address to `free()`, which the
allocator refused. An AddressSanitizer build never reproduced it, because its
redzones stop anything from being adjacent to the space in the first place.

So each space is now allocated one word longer than it is used, and the top accepted
address is inside the space's own allocation. Only the two `realloc` calls in
`cxm_hgc` change, since `he1`, `he2` and `needs` are all computed from `hs`.

`srt/scmrt.c` needed the same word for the same reason, and for a while did not have
it. Its region is one allocation holding the static area and both semispaces, and
the semispaces fill it exactly, so the top semispace's end is the region's end; its
Cheney scan reads a native's payload word as a candidate pointer, and says so in its
own comment. While its in-space test excluded the end address the question did not
arise, but excluding it also meant an empty block at the top of a space was never
forwarded. Making that test inclusive, which is what Skint's does, moved the defect
rather than removing it; the region now carries the spare word too.

Checks for all of this are kept out of this file, in `work/gc-check.patch`, which adds
them back under `-D GC_CHECK` when a heap fault next wants them. They walk a space's
headers at every collection entry, where nothing is forwarded yet and every header must
therefore be a block header or one of the descriptors, and they refuse to call `free`
through a word that is not a descriptor. A report names the word, its neighbours, both
spaces' bounds and the collection number, and then aborts. They also look for the
ambiguous address in the registers, the globals and the space itself, in the case where
the top block is not zero-payload, since a live reference cannot carry that value then.
A word that does is either foreign or left over from an earlier cycle in a block that is
now dead, and the dump distinguishes the two by showing where it sits. The cost is a
second pass over the space at every collection, which is why they are a separate build
and not part of the collector.

### [11] The one fixnum that cannot be negated

Fixnums are 30 bits wide, so their range is asymmetric: FIXNUM_MIN is -536870912
and FIXNUM_MAX is 536870911, and -FIXNUM_MIN is therefore not a fixnum.  Every
operation that can produce it has to say what it does instead, and there are three
different answers in the tree.

The fixnum-specific instructions -- ineg, iabs, igcd and the rest, which is what
(skint fx) and the fx integrables compile to -- wrap.  That is their contract: the
operands and the result must be fixnums, and what happens when they are not is
unspecified.  The ASSERT calls in their n.c bodies record the contract rather than
check it, because ASSERT expands to nothing (n.h:227).

The generic instructions have to answer with a number.  In a tower build they leave
the fast path and go through tower_unary or tower_binary to the fatnum covers, which
return a bignum; that is what add already did by computing in int64_t and testing
the result against the fixnum range.  In a towerless build there is no bignum, and
the convention add established is a flonum: (+ 536870911 1) is 536870912.0, not a
wrapped fixnum.

Four generic instructions had neither test and wrapped: neg, abs, gcd and the
tower's magn.  The towerless magn needs no fix of its own because it is goi(abs).
The cases that reach the boundary are narrow -- gcd only overflows when the answer
is exactly -FIXNUM_MIN, which needs one operand to be FIXNUM_MIN and the other to
be zero or itself -- so the guard routes any FIXNUM_MIN operand off the fast path
rather than testing the result.  lcm has no instruction of its own and was wrong
only through abs and gcd.

### [12] One argument is not the identity function

The integrables of class 'p' -- +, *, gcd, bitwise-and/ior/xor and the fx and fl
versions of them -- take any number of arguments, and both the compiler and the
runtime used to turn a one-argument call into the argument itself.  The compiler
did it by applying the operation (length args) - 1 times, which is zero times for
one argument; the runtime's fold did it by seeding its accumulator with the first
argument and walking the rest.

For + and * that gives the right value, which is why it stood for so long, but it
is wrong twice.  (gcd -4) must be 4, because a gcd is never negative, and (+ "a")
must be an error, because nothing had looked at the argument at all.  The same held
for (bitwise-and "x") and for (bitwise-ior 1.5), which needs an exact integer.

Every operation in the class has an identity element, and the table already carries
it as the second field of enc -- '0 for + and gcd, '1 for *, '(i-1) for the ands,
'(j+inf.0) for flmin -- because the zero-argument call needs it.  So one argument is
now folded against that element.  (gcd x) becomes gcd(x, 0), which is the absolute
value; (+ x) becomes x + 0, which type-checks x and leaves its value alone.  The
identity is what makes this safe for every member at once rather than needing a rule
per operation.

Two places had to change, which is why a one-argument call was wrong whether it was
inlined, applied, or reached through a variable: the #\p clause of the codegen in
pre/t.scm, and the 'p' lcode that rds_intgtab builds in i.c.  The lcode is hand-
written VM code, and the edit keeps the same two pushes before the box, so the frame
is unchanged; what moved is only which values they are.  Changing pre/t.scm means
regenerating t.c, and the generation reaches a fixpoint in one step.

min and max are class 'x' and were right already: one argument is the answer for
them.  - and / are class 'm', which has its own one-argument form, negation and
reciprocal.  lcm is not an integrable at all.

### [13] Where the default output port comes from

R7RS lets display, write, write-simple, write-shared, write-char and newline be
called without a port, in which case they write to the current output port.  In a
compiled program they wrote to stdout instead, so a parameterized
current-output-port was ignored and with-output-to-file put its text on the
terminal.  write-string was right, which is what made the shape of the defect
visible: it is an ordinary definition in clib/scheme/base.sld whose no-port case
passes (current-output-port) by hand, while the six wrong ones are cover macros
that forward whatever arguments they were given straight to the builtin.  A
builtin called with one argument reaches the runtime's stdout-only writer.

The runtime does hold a current output port -- %current-output-port and
%set-current-output-port! in (skint hidden) -- and clib's current-output-port is a
cover over that pair, which is how parameterize moves it.  So the cell was there
all along and the no-port call simply never consulted it.

Skint answers this one layer down.  Its i.h gives each of these instructions a
second enc field of "Po", which is the cout instruction, and the codegen emits that
as the default operand: a one-argument display compiles to a two-argument one whose
port is the current output port.  The interpreter therefore has no such bug.  For a
compiled program the cover macro is that same call-site layer, so the fix is the
same fix in the same place: the one-argument clause of each cover, and the no-port
branch of each residual lambda, now pass (%current-output-port).

The cost is one cout instruction per no-port call, which is what Skint already
pays.  Nothing else defaults a port wrongly: write-u8, write-bytevector and the
whole input side -- read-char, peek-char, read-line, read-string, read-u8, peek-u8,
char-ready?, u8-ready? and read -- were all verified to honour the parameter.

### [14] What make-promise returns for a promise

R7RS 4.2.5 says of make-promise that if its argument is already a promise, that
promise is returned.  Skint's definition always wrapped, so (make-promise p) was
a fresh promise whose value was p: eq? said the two were different, and forcing
the outer one handed back the inner promise rather than the value it stood for.
The fix is the test the standard describes, and the whole of it is one branch.

The part that needed thought is delay.  Skint derives it from the other two,
(delay x) expanding to (delay-force (make-promise x)), so putting the test in
make-promise would change delay too.  Forcing a promise whose thunk returns
another promise does not stop there: force copies the inner promise's state
into the outer box and goes round again, so an absorbed promise is forced
rather than returned.  (delay (delay 2)) would then force to 2, and any
expression under delay that happens to evaluate to a promise would lose a level.
Chibi, Gauche and Foment all return the inner promise there, so delay now calls
make-eager-promise, which is private, and only the exported procedure tests its
argument.  Chibi draws the same line, its delay using an internal constructor
rather than make-promise.

make-lazy-promise was already private in exactly this way, so the two internal
constructors now sit together and the exported name is the only one that
interprets what it is given.  The change is in pre/s.scm, which s.c is generated
from, and in the clib copy at lib/skint/compile/clib/scheme/lazy.sld; the two
implementations of (scheme lazy) carried the same definition and so the same
defect.

### [15] A payload byte is unsigned

The ascii block of n.h and n.c read a string or port byte with plain char,
which is signed on every target skint is built for.  The places that did it:
unextc and unextc_check, which the port read and peek paths go through;
udecode and sdataget, which have no caller there; mapsdata, which string-upcase
and its relatives map a ctype function over; sdatacmp_ci; and sdatahash.
string_get had the cast already, which is why string-ref was right and
read-char was not.

The visible failure was a crash, and the amplification is worth knowing.
read-char of a byte over 0x7F produced -61 for 0xC3, and char_obj masks its
argument to 24 bits, so the character was 0xFFFFC3 -- 16777155.  Nothing
checks that, and the next char predicate indexed the ctype table with it:
#\x followed by any non-ASCII byte segfaulted in char-alphabetic?, from source
or from a string port.  A negative value on its own would have stayed inside
glibc's table, which defines indices -128 to -1 as mirrors of 128 to 255; it
was the mask that turned a small negative number into a wild one.

That mirroring also hid the second half.  tolower of -61 is -61 on MSVC and
195 on glibc, so sdatacmp_ci ordered the high bytes before the ASCII ones on
one toolchain and not the other: (string-ci<? "e-acute" "z") answered #t under
MSVC while (string<? "e-acute" "z") answered #f, string<? going through memcmp
and therefore being unsigned all along.  The C standard says a ctype function
takes a value representable as unsigned char, or EOF, and nothing else; glibc
accepting more than that is an extension, and building on it meant the defect
was only reproducible on the toolchain the project actually ships with.

sdatahash was wrong in the same way and harmless, equal strings still hashing
equally.  It is cast too, so that no reader has to work out which of them
mattered.  The unicode build is unaffected throughout: opt/n_unicode.c has its
own definitions for all of these and decodes UTF-8 with explicit masks.

### [16] Why map may not reverse its accumulator in place

R7RS says of map, string-map and vector-map, in the same words each time, that
if multiple returns occur from the procedure then the values returned by
earlier returns are not mutated.  A continuation captured inside the mapped
procedure and invoked after map has returned is such a multiple return.

%map1, %map2 and %map built the result by consing onto an accumulator and
finishing with reverse!.  The accumulator is fresh, so a single return is fine.
A second return re-enters the loop at the element the continuation was captured
at, where the accumulator still holds the pairs of the first pass -- and
reverse! has already rewired them.  The earlier result is mutated, and the
second pass then walks the rewired structure, so the answers come out tangled
rather than merely stale: three returns of a three-element map produced
((10 200 30) (30 20 10 200 30) (30 100 10 200 30)).

The fix is reverse, and the cost is one more list's worth of pairs per call.
The shape that would avoid it, building the result on the way back out of a
non-tail recursion, allocates exactly the pairs of the result and allocates
them afresh on each return, so it conforms -- but skint's non-tail recursion
runs out between 50,000 and 100,000 frames, while map today handles a list of
a million.  Trading a factor of twenty in the length map accepts for one list
of pairs is not a trade worth making.  Chibi reaches the same conclusion from
the other direction: its map has exactly this accumulator shape and spells the
last step reverse.

The same change was made in the clib copy in clib/scheme/base.sld, which left
the reverse! defined there with no caller.  The reader's own reverse! calls,
in both implementations, are not affected: they pass the list straight to
list->string or string->symbol, and no user code runs inside the reader that
could capture a continuation across them.

What this does not fix is the single-sequence path of string-map and
vector-map.  Those allocate the result first and fill it with string-set! or
vector-set!, so a second return writes over the object the first return already
handed back; the test sees the same string three times.  Their multi-sequence
paths go through map and are now correct, which is why vector-map over two
vectors passes while vector-map over one does not.

### [17] delete-file has to signal

R7RS 6.14 says delete-file deletes the named file if it exists and can be
deleted, and that if it does not exist or cannot be deleted, an error that
satisfies file-error? is signaled.  The builtin answered a boolean and nothing
looked at it.

The shape to copy was already in the file: %open-input-file and its three
relatives are hidden builtins that answer #f, and open-input-file and its
relatives are ordinary definitions in pre/s.scm that raise through file-error.
So the F1 instruction is renamed %delete-file in i.h and delete-file becomes
such a definition.  A hidden builtin needs no entry in pre/t.scm -- it belongs
to no library and is reached only through (skint hidden) -- so t.c does not
move.  rename-file is left alone: it is not in R7RS, and a boolean is the right
answer for it.

Renaming an integrable costs TWO bootstrap generations rather than one.  The
first regeneration is done by a binary that does not yet know %delete-file, so
the call comes out as a global reference; the rebuilt binary knows it and emits
the F1 opcode inline.  Generation two is the fixpoint.  A check that stops at
the first generation reports a spurious failure here.

The compiled side needs the same name in four more places: the clib's
(scheme file) imports %delete-file from (skint hidden) and carries the same
wrapper, and the primitive tables in cups-base.scm and cups-dsmarv.scm key on
the integrable's name, so each of them spells %delete-file now.

What the change made visible, on Windows only, is that a dropped port holds its
OS handle.  Windows refuses to delete a file another handle has open, so a
delete that used to return #f now raises.  Escaping out of with-input-from-file
or call-with-port by invoking a continuation leaves the port open in both
implementations -- R7RS has call-with-port close the port when the procedure
returns, and says nothing about an escape -- but skint then closes it when the
collector reaches it, and a probe shows exactly that: the delete raises before
(%gc) and succeeds after.  The compiled runtime does not close a collected
port, so the handle is held for the life of the program, and the conformance
parcel's own teardown aborts there.  That is a runtime defect of its own, not
part of this one, and nothing outside Windows will show it.

### [18] A binary file port in a compiled program

%open-binary-input-file and %open-binary-output-file both compiled to openin2
and openout2, the ordinary text-file openers, so a compiled program had no
binary file ports at all.  Three things followed from that, and only the first
was documented.

binary-port? answered #f and textual-port? answered #t, because port_flags
reads the port's kind and the kind did not record the mode.  The comment there
said as much: there was nothing truthful to report.

The stream was a TEXT stream.  On Windows that means CRLF translation in both
directions and byte 26 read as end of file, which is why read-bytevector of
10 13 26 128 came back as 10 13.  Skint opens these with "rb" and "wb" (i.c).

And read-u8 is read-char plus char->integer in the shadow (scheme base), so a
byte went through the UTF-8 coder: write-u8 of 206 put two bytes in the file,
and reading a file holding 0xCE 0xBB gave one character 0x3BB rather than two
bytes.  The round trip looked right -- the test for byte 255 passed -- because
both directions were wrong in the same way.  What was on disk was not what the
program wrote.

The fix is a bin flag on portpay_t rather than two new port kinds.  Skint marks
binary the same way, with SPT_BINARY in the port-type table rather than with a
separate dispatch, and a flag keeps every path that tests PORT_FIN or PORT_FOUT
working untouched -- port_free among them, which closes exactly those two kinds,
so a new kind would have leaked the handle of every binary port.  port_getc and
port_write_char answer raw bytes when the flag is set, which costs one test on
a path that already branches on the kind.  read-char and write-char on a binary
port are an error in R7RS, so there is no contract to break by making them
byte-faithful.

Adding a runtime entry point touches five files, and leaving any one out fails
late: the function and its name in scmrt.c's rename block, its declaration in
scmrt.h -- which is the module interface wcpl reads, and the one a C-only build
does not need, so the cl target linked and the wasm target did not -- the
slow-path wrapper and ITS rename in scmi.c, the two declarations in the .mvh
files, the MARV macro pair in scmi.mvh, and the name the back end emits in
cups-dsmarv.scm.

### [19] Where 'p' belongs, and where the case tables live

Two syntaxes for a flonum outside radix 10 are accepted here and neither is in
R7RS, which has no <decimal R> for any R but 10 (7.1.1) and therefore asks for
#f: a radix point with an exponent after 'e', whose digits are read in the
radix in force, and an exponent after 'p', whose digits are decimal and which
scales by a power of two.  po2b_atod in n.c implements both, for radix 2, 4, 8
and 16; strtognum then passes only 2, 8, 10 and 16, so radix 4 is reachable at
the conversion layer and refused above it.

skip_decimal in opt/n_tower.c accepted 'p' for any radix under 25, radix 10
included, while radix 10 converts through C strtod, which knows 'p' only inside
a hex literal.  So strtod stopped at the marker, nothing checked that the token
was consumed, and the exponent was DROPPED: "1p3" read as 1.0 rather than 8.0
or #f.  A towerless build has always answered #f, because its strtonum4 (n.c)
requires the whole string when endp is NULL and the tower's does not.  The
towerless answer is the intended one: doing 'p' properly in radix 10 needs the
full tower, and a floating-point syntax that depends on whether the tower is
built in is the wrong trade.  So the scanner now takes 'p' for the power-of-two
radices only, and the two builds agree.  Nothing prints a decimal 'p': dntostr
emits it only from the case 2/4/8/16 branch, where mode 'a' is the hex variant
of 'e'.

The compiled library carries Skint's case tables, not its own: uprops, utolc,
utouc and ufold in srt/unicode/srtc.c are word-for-word the arrays in
opt/n_unicode.c, and ucase_to and uprop are the same binary search over them.
The only differences are out of reach -- above U+10FFFF Skint answers -1 and
the runtime answers the character -- and utotc is left out because nothing in
the compiled library set reaches titlecase.  A digest of char-upcase,
char-downcase, char-foldcase, char-alphabetic?, char-numeric?,
char-whitespace?, char-upper-case?, char-lower-case? and digit-value over
every code point, surrogates aside, is identical in the interpreter and in a
compiled program.  That digest is the cheap way to check it again: nine
fixnum-sized numbers from one pass, in place of a million lines to diff.

Both makefiles now list the opt/ sources among the object dependencies.  They
are #included by i.c and n.c rather than compiled on their own, so an edit to
one of them left every object stale, and an incremental build silently kept
the old behaviour -- which cost two false readings of the change above, once
under make and once under nmake.

### [20] The filled buffer may not be the result

string-map and vector-map each carry the sentence map carries, in the same
words: if multiple returns occur from them, the values returned by earlier
returns are not mutated.  The obvious implementation breaks it.  Allocate the
result, fill it with vector-set!, return it -- and a continuation captured
inside proc, invoked after the call has returned, re-enters the loop and writes
over the very object the first return handed back.  Three returns of a
three-element vector-map gave the same vector three times.

The three implementations to hand all avoid it, and none of them by accident:
chibi's vector-map walks the vector backwards consing a list and ends in
list->vector; gauche's goes through vector-tabulate, which conses a list and
ends in reverse-list->vector; foment's is a non-tail recursion building a list,
also ending in list->vector.  Each pays a list to get a result that cannot be
written again.  gauche keeps the in-place loop under the name vector-map!,
which is what that shape is for.

Here the buffer is kept and COPIED at the return instead, which is cheaper than
any of those because the copy is one instruction: substring for the string and
vector-append of one vector for the vector, both of which allocate and copy in
C.  Measured on a 1000-element vector, 3000 calls, paired in one run and twice
over: the old wrong loop 58 and 52 ms, vector-append 61 and 57, vector-copy 114
and 105, going through map 130 and 127.  So the rule costs about a tenth here
where the usual answer costs a factor of two.  vector-copy is slow for this
because it reaches subvector-copy!, an interpreted do loop; vector-append is a
single vapp instruction (i.c), which allocates the whole result and objcpys
into it, for one argument as for any other.

What the copy must not be is a flag that copies only after the first escape:
the re-entered pass writes into the buffer BEFORE it reaches the return, so by
then the damage is done.  The copy has to happen on the way out, every time.

The multi-sequence paths needed nothing: they already go through map, which
note 16 fixed.  string-map over one string has since joined them: a string that
is not ASCII has no constant-time string-ref or string-set!, so its loop took
quadratic time, and on an ASCII string the list costs nothing measurable.  That
is why vector-map over two vectors was right while
vector-map over one was not.  The clib copy in clib/scheme/base.sld takes the
same two expressions, where substring is a builtin and vector-append an
ordinary definition, so the vector copy costs a pass there.

### [21] A non-ASCII symbol is written between bars

R7RS 6.13.3 of write: "Symbols that contain non-ASCII characters are escaped
with vertical lines."  Of display, in the next entry: "Symbols are not
escaped."  Both are flat statements about what the procedures do, so there is
nothing here for an implementation to choose.

Skint printed such a name bare, and the reason is worth knowing because it says
where the fix may NOT go.  cleansymname decides whether a name needs bars, and
in a unicode build it reaches isnumsym, which consults uprop and calls a letter
of any script an identifier character -- the reader's extension, deliberately
so, and an ascii build has nothing of the sort because inisub_map is 0 from
0x80 up.  But cleansymname has a second caller: the reader itself, at the
in_numsym site, where a name it calls unclean is handed to strtonum4 instead.
Putting the rule there would have made a bare non-ASCII identifier an error on
input.  So asciisymname sits beside cleansymname at the one place the bars are
decided, and the reader goes on accepting what it accepted.

The compiled library needed the same split, and sym_class there carries the
same `c >= 128` for the same reason.  It also had a second defect underneath,
which only the string-port case showed: pr_str pushed the name's BYTES into a
string port, which stores code points, so a displayed non-ASCII symbol came out
as one code point per byte -- 206 and 187 in place of 955.  To a file port the
bytes were already right, fputs doing no interpretation, which is why writing
to stdout looked correct throughout.  pr_str and pr_bars now decode, through
one utf8_at that answers a character at a time so the printer needs no buffer
of its own, and pr_bars hands whole code points to pr_cp, which already serves
both sinks.

What goes between the bars is the character itself: R7RS 7.1.1 makes a
<symbol element> any character other than a vertical line or a backslash, so
only those two are escaped, plus the control characters skint already spelled.

### [22] eqv? of a flonum is object identity, and the n-ary comparisons

Two defects of the compiled runtime, both only there.

eqv_p tested `a == b` and then, for two flonums, compared the DOUBLES.  The
second test undoes the first: a flonum here is the bitwise complement of its
double (mk_flonum), so two flonums are bit-identical exactly when their obj_t
values are equal, which the first test already decides.  Comparing the doubles
brought C's `0.0 == -0.0` back in, and R7RS 6.1 says eqv? answers #f when
negative zero is distinguished -- which it is here: (/ 1.0 -0.0) is -inf.0 and
-0.0 prints as itself.  equal? and memv go through eqv_p and were wrong with
it.  So the whole of eqv_p is `a == b`, and the flonum branch is gone.  Skint
compares bits for the same reason and has to say so out loud, because a build
may box its flonums: "compare as bits to make sure two nans are eqv" (iseqv,
n.c).  Here the boxing IS the bit pattern.  Two NaNs stay eqv? when they are
the same object, which the report leaves unspecified either way.

string=? answered #f for three equal strings because the back end's two lists
of names that get the pairwise chain -- cups-dsmarv.scm, the `when` and the
`unless` -- carry char=? and its relatives but not string=?.  It is the only
string comparison that is a primitive at all; string<? and the rest are
ordinary definitions in the clib and do their own n-ary walk, which is why
nothing else showed it.

The second half of that report entry was diagnosed as the residual applying a
two-argument builtin, and the residual was in fact fine.  What fails is the
WRAPPER: a primitive used in value position gets an eta-wrapper whose arity is
ds-wrapper-arity, 2 for everything in *ds-prim-bin*, so applying one to three
arguments is a fatal arity error.  That is not specific to string=? -- (apply
char=? (list #\a #\a #\a)) died the same way.  The n-ary FOLDS escape it by
being registered as binfolds, which are variadic; the comparisons have no such
entry.  Rather than teach the back end to emit a variadic comparison wrapper,
the twelve residuals chain pairwise in Scheme, which keeps every call to the
builtin binary: it inlines as the primitive and no wrapper is synthesized at
all.

The `fx` and `fl` comparisons came later and do have such a wrapper,
`ds-cmpfold-unit`.  A chain in Scheme takes its arguments as a list, and these
take none or one as well, so every call through a variable would build it.  The
wrapper walks the arguments where they are.

### [23] display has to label cycles too

R7RS 6.13.3 leaves the display representation of most objects unspecified and
then constrains it once: "display must not loop forever on self-referencing
pairs, vectors, or records.  Thus if the normal write representation is used,
datum labels are needed to represent cycles as in write."  A compiled program
looped.

The runtime already had everything.  Four entry points reach the same printer:
write goes through write_circular_obj, which brackets it with sh_begin(o, 0)
and sh_end, write-shared through write_shared_obj with all_sharing 1, and
write-simple through write_obj with no pass at all -- correct, that being what
write-simple is for.  display went through display_obj, which also had no pass.
So the fix is the bracket, and nothing else: the label emission in pr_sink_1 is
gated on sh_on alone and never looks at writep, so a display with the pass on
prints labels while keeping unquoted strings and bare characters.

Skint pays the same pre-pass on every display rather than deciding whether it
is needed: its display instruction is oportputcircular(x, y, 1), which
allocates a sharing table and runs stabcircular before a character goes out
(n.c).  Measured here, paired in one run and twice over, 20,000 prints of a
200-element list to a string port: display 1340 and 1327 ms, write 1325 and
1377, write-simple 1133 and 1148.  So display now costs what write costs, and
about a sixth more than write-simple.  For an atom it costs nothing, because
sh_scan_cyc stops at the first header that is not a pair, box or vector --
200,000 prints of a string or a fixnum are the same either way, inside the
noise.

### [24] exit runs the after thunks, and Skint already did

R7RS 6.14 of exit: "Runs all outstanding dynamic-wind after procedures,
terminates the running program", with a Note saying that requirement is exactly
why it is not just the operating system's exit.  emergency-exit is the one
defined to skip them.

Skint conforms, and the mechanism is easy to walk past.  pre/s.scm reads

```
(define exit emergency-exit)
...
(let ([status (call/cc (lambda (k) (set! exit (%make-exit k)) 'continue))])
  (unless (eq? status 'continue) (emergency-exit status)))
```

so the first definition is only the value exit holds until the prelude reaches
that let.  There it captures its own continuation and REPLACES exit with a
procedure that invokes it.  A later exit therefore escapes to the prelude's top
level, and the escape itself reroots the dynamic state, which is what runs the
afters; the let then sees a status other than 'continue and goes out through
emergency-exit.  Reading only the define suggests the opposite.

The compiled library had no such capture, and said so: "A compiled program has
no REPL continuation for exit to escape to, so exit is emergency-exit here."
True about the continuation and beside the point about the winds -- dynamic-wind
there is Scheme over a *winders* list in clib/scheme/base.sld, so what the
escape was for is reachable directly.  %unwind-all! winds that list back to the
empty one, which runs every outstanding after and no before (the common tail of
'() and anything is '()), and (scheme process-context)'s exit calls it before
%exit.  emergency-exit does not, which is the whole distinction between them.

Worth knowing for the interpreter: a continuation carries its dynamic state in
slot 1 and closure->vector will show it, so

```
(vector-ref (closure->vector (call/cc (lambda (k) k))) 1)
```

is the dynamic state at that point, and %dynamic-state-reroot! of a state
captured before anything was wound runs every outstanding after.  That is the
route a conforming exit would have taken had the prelude's capture not already
been there, and it needs no new instruction -- the dys opcode that reads the
state has no Scheme-level name and does not need one.

### [25] Reassigning a global the program also defines

R7RS 5.3.1: at the outermost level a definition "has essentially the same
effect as the assignment expression (set! <variable> <expression>) if
<variable> is bound to a non-syntax value", and chapter 6 opens by saying a
program may alter any binding it introduced by definition.  So a program may
redefine or set! its own global, and its calls must see the new value.  Three
shapes of that were broken in a compiled program.  All three are fixed, and
they turned out to be the same mistake three times over.

The first was not about the call at all.  keep-gid! in ds-shake! was a cond
whose arms were "this gid has a proc" and "this gid has a non-lambda defining
form", and a gid can have BOTH: (define (f x) x) gives it a proc, and a later
(set! f car) is a non-lambda defining form.  Only the proc arm ran, so the
assignment's free globals were never marked referenced, nothing downstream made
car's wrapper or its alias to the shadow library's definition, car's slot
stayed #f, and the assignment stored that.  Calling f then reported "argument
is not a procedure: #f".  Mentioning car anywhere else in the program hid the
whole thing, because that reference kept the gid by itself -- which is why
(define f 1) (set! f car) worked and (define (f x) x) (set! f car) did not.
The nonlambda-defs step is now taken as well as the proc one.

The second was the top-level scan loop treating EVERY store of a bare lambda to
a global as a definition, so a second one registered a second proc for the same
gid.  Only the first is a definition; a repeat now falls through to the
assignment arm, which marks the global assigned and builds the lambda as an
ordinary node.  The wrapping idiom, (set! f (let ((old f)) (lambda ...))),
always took that arm, its right-hand side being a let and not a lambda, so this
fault never reached it.  It failed all the same, on the first fault: the let is
a non-lambda defining form, so the lambda inside it was one of the nodes the
cond skipped.  Checked by running the committed compiler against the idiom on
its own -- "not a label" #f -- which is worth doing before believing any story
about which fault a shape hit.  The report blamed the idiom on the
second-registration fault, and that is why it looked like one bug.

The third was the one the call exposed, and it was a second place where one
entry stood for what can be several.  ds-shake! pairs a top-level lambda
define with a twin: the global proc direct calls go to, and the node proc whose
closure main allocates and stores in the global.  The pairing is an alist keyed
by the global proc, so a gid with two lambda defining forms got two entries
under one key and assq answered the first.  Keeping that one left the other
node proc out of *ds-procs*, so the naming pass never gave it an entry, and the
closure allocation main still emits for it handed ds-label a #f: "not a label"
#f.  Every lambda defining form of a kept gid survives the shakedown -- the
three-way decision at the end keeps a form whose global is wanted exactly as it
stands -- so every one of their node procs is live, and keep-gid! now keeps
them all by sweeping node->gid rather than following the twin link.  That is
the same correction the non-lambda defining forms already had beside it.

What the three have in common is worth stating on its own: in each case the
compiler held one fact where the language permits a list.  A gid has one proc
but any number of defining forms; the fix in all three is to iterate over the
forms instead of indexing by the gid.  The twin link that remains is now only a
membership test -- is this global proc one that has a node twin, so that its own
children are dead duplicates -- and duplicate keys do not hurt a membership
test.

What none of this changes is the direct-call path.  A global that is assigned
anywhere is not a statically known target (ds-known-target asks
*ds-assigned-globals* first), so every call to such a global goes through its
slot and sees whatever the last store put there -- which is also why the arity
check is skipped for it, and why (set! f (lambda (a b) ...)) over a one-argument
define then calling (f 4 5) is accepted, as the interpreter accepts it.

### [26] An empty (begin) is filler, not a value

R7RS 4.1.7 says include and include-ci "effectively replace the include or
include-ci expression with a begin expression containing what was read from the
files".  So in expression context the value of (include "f") is the value of the
last expression in f, and (write (include "f")) over a file ending in 42 must
write 42.  A compiled program wrote the void instead.

The begin that was in the way is not the program's.  Skint's include
transformer wraps each file's forms as (push-cf <path>) form ... (pop-cf), and
both of those transformers do their work while the form is being expanded --
they push and pop the current file so a nested include resolves its path
relative to the including file -- and then have nothing to leave behind, so each
expands to (begin).  Dumping the core through xpand shows both ends of it:

  (write (include "inc/f.scm"))
  => (integrable 560 (begin (begin) (integrable 559 (quote "side effect"))
                            (integrable 561) (quote 42) (begin)))

Skint reads that correctly by not reading it at all.  Its code generator emits
nothing for (begin), so the accumulator still holds what the form before it put
there, and the sequence answers 42.  That is an accident of a register machine
rather than a rule, and it shows as one when there is no form before it:

  (list 'empty (include "<an empty file>"))   =>  (empty #<file-output-port>)

on the interpreter -- whatever happened to be in the accumulator.  The
expression form of begin is (begin <expression1> <expression2> ...), one
expression at least, so (begin) is not a legal expression and neither answer is
prescribed.  The report's direct reducer, (write (begin 42 (begin))), is
therefore not a conforming program; the include that produces the same core is.

The compiler's parse-core turned the filler into a void-exp, and a void-exp at
the end of a sequence IS the sequence's value.  It now drops the void
expressions from a parsed begin sequence and keeps a void only when nothing else
is left.  This is the drop Skint's own expander already performs one level in:
(let () 42 (begin)) has the core (quote 42), the filler gone, because the body
builder removed it.  The begin case was the level that had not caught up.

Fixing Skint's expander instead -- dropping an empty begin when it builds a
begin core form, not only a body -- would clean the core for the interpreter and
the compiler at once, and it was not done.  The interpreter already answers
correctly, so the change would alter the oracle's output for every program
carrying an empty begin in order to fix nothing of its own.  What stays
different afterwards is the empty file in expression position: the interpreter
answers the accumulator and a compiled program answers the void.

### [27] list-copy without a frame per element

R7RS 6.4 asks of list-copy that the result be newly allocated, that only the
pairs be copied so the cars stay the same in the sense of eqv?, that an improper
list give an improper result whose final cdr is the same in the sense of eqv?,
and that an obj which is not a list be returned unchanged.  It sets no bound on
space, so the recursive copy the clib had -- (cons (car l) (list-copy (cdr l))),
which is also what Skint's pre/s.scm has -- was conforming.

It is still a frame per element, and a compiled program's root stack is one
static segment:

  scmrt: stack overflow: 8387580 words of a 8388608-word stack

at 1.2e6 elements, which is 6.5 words of stack each.  map, append, reverse,
list->vector, string->list and apply all take 3e6 and more, so list-copy was the
one member of the family with a limit, and a low one.

The loop copies forward and closes each cell with set-cdr! over a pair it has
just allocated itself.  That keeps every part of the contract, and the improper
case is worth checking with a tail that eqv? can distinguish -- a string, not
the 3 in '(1 2 . 3), which is eqv? to any other 3.  Nothing inside the loop
calls user code, so there is no re-entry to guard against: this is the opposite
of string-map in note 20, where the buffer had to be copied at the return
precisely because the procedure being mapped can capture a continuation.

What the change does is deterministic, and the clock could not see it.  Forty
copies of a 1e6-element list, under SCMRT_GC_STATS:

                        recursive        iterative
  root-stack words      6 532 692       30
  semispace words      33 550 336       16 773 120
  collections                   8       16
  forwarded words      48 712 938       115 788 868
  gc time                  1.73 s       2.55 s
  wall                4.87-5.16 s       4.97-5.36 s

The first row is the fix.  The rest follows from it: the sizing policy reads a
live set that no longer includes six and a half million words of stack, so it
picks a semispace half the size, collects twice as often and forwards more in
total.  Half the memory for more collector work is the trade, and it was not
chosen, it is what the existing policy does with a smaller live set.  The wall
times are two rounds of three on mains and the spread within one binary is as
wide as the gap between them, which is this laptop's noise floor doing what it
always does; the counters are the evidence, not the clock.

No write barrier is involved.  block_set in scmn.mvh is a plain i64.store --
this collector is not generational -- so a set-cdr! is one store past the pair
check the instruction does anyway.

A correction belongs here, because the first version of this note said the
interpreter has the same recursion and reaches 8e6 on it.  It does not.
list-copy is an instruction -- lcpy, i.h -- so a call in call position never
goes near the Scheme definition, and the 8e6 figure was the C loop.  The
Scheme definition is the RESIDUAL, reached only when the name is referenced
rather than called, and it overflowed between 50,000 and 100,000 elements:
worse than the clib managed, and invisible because the common path skips it.
It is iterative now too, along with list-head and list-diff, which have no
instruction behind them at all.  See note 28.  An integrable and its residual
are two implementations of one name, and measuring the fast one says nothing
about the other.

One behaviour changes, on an input R7RS calls an error: a circular list.  The
recursion used to exhaust the stack and report in about a second; the loop runs
forever.  That is what length and reverse already do on a circular list, in the
interpreter and in a compiled program alike, so list-copy now fails the way the
rest of the family fails rather than in a way of its own.  list? was checked at
the same time, because a hang there would have been a real defect -- R7RS gives
(let ((x (list 'a))) (set-cdr! x x) (list? x)) => #f as an example, not as an
error case -- and both the interpreter and a compiled program answer #f, for a
list that is circular from its first pair and for one with a tail that loops.

### [28] Reading and expanding a long flat list

A list of 5e5 elements that write had just produced could not be read back, and
a program carrying a quoted literal of 90,000 elements could not be compiled.
R7RS requires neither: read is "a parser for the non-terminal <datum>" with no
bound on its space, and nothing in 6.13.3 says write's output must be readable
at any size -- 3.3 only says the two "together provide an elegant and powerful
input/output facility", which is a rationale.  Both limits were low enough to
be worth removing anyway, and they turned out to be four separate places, each
one hidden behind the one before it.

The reader.  sub-read-list, in Skint's pre/s.scm and in the clib's own copy at
clib/scheme/read.sld, built the list as (cons form (recur (sub-read p))): a
frame per element, about twenty words of a compiled program's root stack each.
Both now accumulate forward through a header cell and close each cell with
set-cdr! over a pair the loop allocated itself, so the empty list and the
dotted tail both fall out of the header.  sub-read-numerical-list had the same
shape and the same fix.  nmr, the datum-label fixup in the clib reader, was
already written this way -- it walks the spine iteratively and recurses only
into the cars -- which is a fair sign the shape was known and sub-read-list had
simply not been done.

The expander.  Fixing the reader did not move the literal limit at all, because
xpand-sexp->datum had the same shape one layer up: (cons (conv (car sexp))
(conv (cdr sexp))).  A quoted literal reaches it as a datum like any other.  It
now walks the spine iteratively and recurses only into the cars, so what is
still bounded by the C stack is nesting depth, which is what the recursion is
for.

The decoder.  With those two fixed, a literal of 262,144 elements SEGFAULTED.
rds_sexp's 'l' and 'v' cases in i.c pushed every element onto the root stack as
a GC root before building the pairs, and nothing on that path checks the stack:
VM_STACK_LEN is 256000 words, so a literal that long ran off the end of the
register file.  Nothing could reach that while the reader could not read such a
list, which is why it had sat there.  Both cases now allocate the spine (or the
vector) first with null cells -- null rather than whatever is in the heap,
because a collection inside rds_elt will scan them -- root it in a stack slot,
and store each element as it arrives.  The cursor lives in a stack slot and not
in a C local, because every rds_elt can collect and a collection moves the
pairs it is walking: that is the rule in note on GC liveness, and this is the
third place it has mattered.

And one that was not on the list.  The residual list-copy in pre/s.scm --
reached when the name is referenced rather than called, since a call in call
position becomes the lcpy instruction, which is iterative C -- overflowed
between 50,000 and 100,000 elements.  That is worse than the compiled clib
managed before note 27 fixed it, and it was invisible because the common path
never goes through it.  The same shape was in list-head and list-diff, two
Skint extensions with no instruction behind them at all, and all three are now
iterative.  The lesson is the one the earlier claim got wrong: "Skint has the
same recursion and gets away with it" was half true and the half that was false
hid a worse defect than the one being fixed.  An integrable and its residual
are two implementations, and only one of them is on the fast path.

What is left recursive, deliberately: nesting depth, everywhere.  A list nested
a million deep still overflows, which is note 20's and the report's stress-5
and stress-6 territory, and is a different problem from length.

### [29] Where a machine-generated program spends its compile

The report has four items on compile time: thousands of top-level definitions,
a cond or case of thousands of clauses, an expression nested thousands deep, and
a procedure of two thousand parameters.  None is a conformance question -- no
limit is imposed on any of them -- and no program a person writes comes near
these shapes.  What follows is where the time actually goes, measured on this
laptop with the front end only (skomp -S), because the report's attribution is
wrong in two places and the right answer turns out to be one procedure.

Per pass, in milliseconds, on N top-level definitions of the brief's mixed
shape.  The N=1 column is the libraries and is a fixed cost; subtract it to see
the growth.

  pass                     N=1    500   1000   2000
  expand-program-files     216    266    243    262
  remove-assignments       550    608    811   2238
  analyze-globals          787    928   1780   5400
  beta-substitute          691    812   1401   4478
  name-init-chain-lets     481    491    666   2048
  flatten-begin            497    615    880   2276
  ds-compile-program        32    131    276   1182
  ds-build-module          238   1227   3829  19336

ds-build-module is more than half the marginal cost, and essentially all of it
is ds-canon-map: 1150 of 1227 ms at N=500, and the same proportion above.  The
report attributed this program's cost to five front-end passes and attributed
ds-canon-map only to the cond case.  The passes are superlinear, four of them at
roughly 4x per doubling, but the dedup is the bigger half.

Inside ds-canon-map, two things are quadratic and one is a surprise.  It lowers
every unit and compares the lowered tree against every group it has so far with
equal?, which is O(units^2) with a whole tree per comparison; the name lookup
inside the renaming is an assq over all the units, which is another.  The
surprise is the iteration count.  The loop stops at a fixpoint or after seven
passes, and on these programs it never reaches a fixpoint -- the group count at
N=500 goes 1427, 1159, 1113, 1069, 1027, 992, 983 and is still falling when the
cap cuts it off.  So the dedup is paying seven times over AND leaving work
undone.  Both facts were invisible without counting.

For the cond shape the dedup is the whole story: 1200 clauses take 27.6 s with
it and 5.8 s without, and without it the remaining cost is linear.  For the case
shape it is not: with the dedup off, 300/600/1200 clauses spend 373/1540/6062 ms
in ds-compile-program, which is quadratic, while the four passes above stay flat
-- a case compiles into one large procedure rather than into many top-level
forms, so it never touches the passes that walk the top-level spine.

What was done about it is one line: cp-optimize level 0 now skips the dedup.
That was the level the comment above cp-optimize was holding open for something
worth attaching, and this is it.  The 5000-clause cond goes from over 300 s to
33 s and the 5000-definition program from over 300 s to 196 s, for a module
about 1.6 times the size; the 5000-clause case is still 367 s, because its cost
is ds-compile-program and not the dedup.  The default is untouched, so every
module compiled before this is byte-identical after it.

Indexing the two lookups in ds-canon-map was first left undone, on the ground
that the shapes that would benefit are generated, not written.  That was wrong:
a program of fifty small tests spent more than half of its compile there.  Both
lookups go through a vector of buckets now, by ds-tree-hash, a structural hash
of the lowered tree.  The groups are still kept in a list as well, because their
order decides the names, so the module is byte-identical to the one the plain
lookups gave.  A cond of 1200 clauses takes 13.6 s where it took 24.4 s,
measured together with skomp -S.  The passes are still seven, and stop at the
same cap.

### [30] Mixed exactness in a comparison, and the transitivity requirement

R7RS 6.2.6 is unusually specific about this one.  After specifying =, <, >, <=
and >= it says "These predicates are required to be transitive", and then names
the obvious implementation as the one that is not:

  Note: The implementation approach of converting all arguments to inexact
  numbers if any argument is inexact is not transitive.  For example, let big
  be (expt 2 1000), and assume that big is exact and that inexact numbers are
  represented by 64-bit IEEE binary floating point numbers.  Then
  (= (- big 1) (inexact big)) and (= (inexact big) (+ big 1)) would both be
  true with this approach ... whereas (= (- big 1) (+ big 1)) is false.
  Converting inexact values to exact numbers that are the same (in the sense
  of =) to them will avoid this problem, though special care must be taken
  with infinities.

The tower did the first thing.  gnumcmp converted both sides with realtod and
compared doubles whenever either side was a flonum, and realeq -- which is what
= reaches, through gnumeqn -- did the same in one line of its own.  The
report's own example reproduced exactly as written:

                                 before      after    interpreter
  (= (- big 1) (inexact big))      #t         #f          #f
  (= (inexact big) (+ big 1))      #t         #f          #f
  (= (- big 1) (+ big 1))          #f         #f          #f

Two things are worth recording about how this was found and fixed.

The first is that fixing gnumcmp alone fixes <, <=, > and >= and leaves =
broken, because = does not go through it.  The harness made that visible --
do_geqn calls gnumeqn while do_glt and its three siblings call gnumcmp -- and
without looking it would have been easy to patch the comparison everyone talks
about and miss the one the example uses.

The second is which sites must NOT be changed.  Eleven places in the tower ask
isflo(xt) || isflo(yt).  Two are the predicates above.  The other nine are
gcd, lcm, the four quotient/remainder pairs, make-rectangular, and min and max,
and all of those are arithmetic, where R7RS makes inexactness contagious on
purpose: min and max are specified to return an inexact result if any argument
is inexact, so coercing is the correct behaviour there and converting to exact
would be the bug.  The rule is about predicates, not about operations.

The fix converts the inexact side with dtorat, which is exact -- a finite
flonum is a dyadic rational -- and compares with ratcmp or rateq.  A NaN has no
exact value and answers false for every predicate; an infinity has none either
and lies beyond every exact number, so its sign settles an ordering and makes
an equality false.  Negative zero needs nothing: dtorat sends -0.0 to exact 0,
and R7RS says these predicates do not distinguish inexact zero from inexact
negative zero.

Nothing in the eight existing utower suites covered a mixed-exactness
comparison -- all eight passed before and after -- so the cases are now
mx-in.txt, 38 lines over the bignum gap at 2^60, ratnums against flonums, both
zeros, NaN against each predicate, and infinities on both sides.  It fails six
times on the unfixed tower and passes clean on the fixed one.

The same code is in two places, lib/skint/compile/srt/tower/utower.c for
compiled programs and work/utower/tower.c standalone, and both carry the fix.

### [31] A closed port is both directions and both types

Two findings against the port predicates, and the second is a decision rather than a fix.

equal? of two distinct procedures answered #t whenever their captured values matched.
R7RS 6.1 does not say distinct procedures must differ -- eqv? returns #f only for
procedures that "would behave differently ... for some arguments", and it lists
(eqv? (lambda (x) x) (lambda (x) x)) and the gen-loser pair as unspecified.  What it does
prescribe is that equal? "returns the same as eqv? when applied to ... procedures", and
the case in hand, (gen-counter) twice, is prescribed eqv?-#f because those two closures
hold separate counters.  iseqv already answered #f; equal? walked the captured slots like
a vector and said #t.  Both walks now settle a closure as unequal once identity has been
ruled out, which is one line in boundequal and one in stabequal.  The conventions differ
between those two and it is worth not confusing them: a negative result means NOT EQUAL in
boundequal, where isequal's -1 will later mean "do not know".

The second: closing a binary port made it report itself textual.  Open, a bytevector port
was textual #f binary #t; closed, textual #t binary #f.  It did not lose its type, it
gained the wrong one, because textual-port? was the ABSENCE of SPT_BINARY and the closed
sentinel carries no binary bit.  No reading of the report defends that answer -- a reading
on which a closed port keeps its type wants #f #t, and one on which it has no type wants
#f #f.

Two fixes were tried.  The first made textual a flag of its own, SPT_TEXT, and marked both
closed sentinels input, output, textual and binary at once, which 6.13.1 permits in as many
words: "Whether the input and output port types are disjoint is implementation-dependent",
and the same sentence for textual and binary.  It answered every predicate #t for a closed
port of any kind.  That conforms, but it loses information a caller may want and it
disagreed with the compiled runtime, whose port_flags switches on the port's original kind.

What is in the tree instead keeps the port's identity.  A closed port's payload has been
freed and the cell that held it is dead -- cip and cop were already writing NULL there --
so they now write the flags the port had while open, and the %port? instruction reads them
back when it finds either closed sentinel.  A closed port then answers exactly as it did
while open, except that input-port-open? and output-port-open? say #f.  The guard on the
store matters: 6.13.1 says closing twice has no effect, and without it a second close would
save the sentinel's own flags over the real ones.

SPT_TEXT stays, because textual as the absence of binary is what produced the wrong answer
in the first place, and the six textual port types now say so.  The sentinels keep one
direction each, so input-port? and output-port? need no two-step: they read the vtable's
own flags, which is what control-10 settled.  Only textual-port? and binary-port? go
through %port?, so the two-step lives in one instruction.

The cost is two pointer comparisons on the %port? path and one honest regression in
diagnosis: the dead cell held NULL before, so a stray dereference of a closed port's data
faulted at address zero, and now it would fault at a small integer instead.  Nothing
dereferences it -- every closed-port stub ignores its argument -- and the alternative is a
sentinel per direction and type, which means renumbering the table.

The auditor's twelve closed-port checks pass with this, where the first attempt left them
diverging by design, and the interpreter and a compiled program now agree.

### [32] Bounding the walks over a datum, and where the policy lives

Four walks descend a datum's car direction one C frame per level: the printer, the two
sharing pre-passes, and the unbounded half of equal?.  A datum nested deeply enough in that
direction exhausted the C stack and the process died on a signal.  boundequal needed
nothing -- its fuel is spent once per object compared, so it can never descend further than
the fuel it started with.

The recursion stays, because it is fast and small, and the cdr direction is already a loop
in all four: a list of any length and a vector of any width cost no stack at all.  What is
added is a limit, and the rule that reaching it is not an answer.

Two things were measured before the constant was chosen, and both changed the result.

The stack was the first.  Neither makefile set one, so MSVC reserved 1 MB where Linux and
macOS give 8, and the same source died about eight times earlier on Windows.  The reserve
is now matched to the Un*x default and the three builds agree:

              MSVC /O2   gcc -O2   gcc -O0
    printer      22000     30000     12000
    equal?      100000   >100000    100000

The second was the no-optimiser build, which is the binding case and the one a limit must
be safe in.  10000 was the first candidate, to agree with the compiled runtime's
PR_MAX_DEPTH, and 12000 is where that build dies, so it was rejected for 4096 -- about a
third of the worst case.  Nothing a program is likely to hold nests that deep in the car
direction.

The printer writes a stub, `###`, in place of a subtree it will not descend into, and
records that it did.  A stub replaces exactly one wrdatum call, so every bracket its caller
opened is still closed and the rest of the datum prints: `#(1 (((((((###))))))) 2)` with the
limit turned down to 8.  The three entry points hand that back and the instruction fails.
Nothing unwinds mid-stream, which is the point of a stub over an early return.

equal? needed no flag: the three states fit in the result, -1 for do not know.  ismember and
isassoc answer the same way, with the found object through a pointer, so that all three C
entry points share one convention and none of them decides what -1 should cost.  The
instructions read the status and fail.  Beside each sits a %-prefixed instruction over the
same walk -- %equal, %member, %assoc -- that hands -1 back as a value instead; a Scheme
equal? that keeps its worklist on the heap calls those first and only does the slow thing
when the answer is -1.  They are reached through (skint hidden) and are not named in
pre/s.scm, so they cost no regeneration.

Two details of the shape, for whoever changes it next.  The flag travels in the return value
of the three oportput* entry points rather than in a file-scope variable, and the deciding
reason is that cxi_failactype prints the offending object through this very walk: a global
set by the stub would have the failure printer failing again on its way out.  And the
status-and-pointer pair that ismember and isassoc now use is the house shape already --
fxifdv at n.h:286 returns 1 or 0 to say which out-parameter it filled.

The limit is #ifndef-guarded so a build can lower it; a target with a smaller stack than the
8 MB assumed here wants that.  Turning it down is also the only practical way to see the
stub, since at 4096 the output of a failing write runs past the 8192-byte file-port buffer,
and a failure never reaches the flush.

Two things the plan for this did not foresee.

circular? has no printer after it.  The pre-pass alone was going to report a structure as
acyclic whenever the cycle lay below the cut, which is a wrong answer where there used to
be a crash.  stabcircular now says whether it stopped short, is_circular answers -1, and the
instruction fails; a cycle found above the cut is still a definite yes.  The printer still
needs nothing from it, and the reason is worth keeping: this walk treats a block's last slot
as a loop where the printer recurses into it, so it always reaches at least as deep, and
anything cut here was already stubbed there.

The other is that equal? now refuses depths between 4096 and the 60000 it used to manage.
That is a real narrowing, accepted because the limit must hold in every build and because
the data in that range is generated or adversarial.  The named remedy is a heap-based
comparer in Scheme over %equal, which is what these primitives are for.

There were two gaps.  equal? keeps a table of the shared objects it has met, and an object below
the cut is not in it.  Looking one up answered that the pair had been seen before and was equal, so
two different structures compared as #t.  An object missing from the table now gives -1.

The loader of code and data relied on the check of the VM stack, on which it keeps its work.  With
the 8 MB reserve that check comes first for most shapes, at 20000 to 50000 levels, but not for all: an
improper list of 50000 overflowed the C stack of an optimised Windows build, and lists nested 20000 deep
that of an unoptimised one, which can read 16000.  `RDS_MAX_DEPTH` is 12000, and the instructions fail
beyond it.

### [33] file-exists? asks whether a file is there, not whether it opens

`file-exists?` was `fopen(path, "r")`, with the handle closed again and the result taken as
the answer.  That tests readability, and the report asks for existence: "The file-exists?
procedure returns #t if the named file exists at the time the procedure is called, and #f
otherwise."  A regular file that is present but cannot be opened is the case that comes
apart, and it is not hypothetical -- measured on a mode-000 file, `fopen` with "r" fails
where `stat` succeeds.  That file exists, and the old answer was #f.

The new path is a `ustat` cover beside `ufopen`, `uremove` and `urename`: a macro onto
`stat` in an ASCII build, and in a Unicode build a wrapper that converts the UTF-8 name
with MultiByteToWideChar and calls `_wstat` on Windows, plain `stat` elsewhere, shaped
exactly like `uremove`.

Two things to record, because both were got wrong first.

A directory is not a file here, and everything else that has a name is.  The report does not
define the word.  The test applied is whether the file operations of the report are meant for
the object.  They are not meant for a directory.  They work on a device and on a named pipe,
so those answer #t.  The first version asked for `S_ISREG`, which answered #f for `/dev/null`
although `open-input-file` and `open-output-file` both accept it; the test is `!S_ISDIR` now.
A socket also answers #t, although it does not open.

Chibi, Gauche, Guile, Foment, Kawa and TR7 answer #t for a directory too.  That is the POSIX
sense of the word, and the report allows it.  It is not followed for a second reason:
`file-exists?` is how `t.scm` looks for libraries and included files, and a directory named
`foo.sld` must not be taken for a library.  WG1 voted the procedure in (ballot item 60) and
the ballots do not say what it answers for a directory.

Under WebAssembly the compiled runtime clears `st_mode` before the call.  WCPL's
`to_public_stat` sets the type with `|=` and does not clear the field first, so the bits that
were in the variable stay: a directory was measured as c000, which is neither kind.

Nor is a locked file a counterexample in the other direction: on
Windows the CRT reports ENOENT for one, and when the C library says the name is not there,
that is the answer -- there is nothing to look behind.

The abstraction was already in the tree.  `s.h` defines `stat_t` per platform and maps
`stat` to `_stat` on MSVC and to `stat64` wherever `_LFS64_LARGEFILE` is set, and it
supplies `S_ISREG` and `S_ISDIR` for MSVC, which lacks them.  A fresh `ustat_t` typedef
over `struct stat` in `n.h` duplicated that and contradicted it: with `stat` redirected to
`stat64`, the struct the call wants is `struct stat64`, so the Linux build would not
compile.  `stat_t` and the `S_IS` macros were there to be used.  Only the Windows build was tried
before that was found, which is the whole argument for compiling both arms of a platform
split before believing either.

### [34] Three numeric answers a towerless build got wrong

A tower build hides a class of defect: an intermediate that leaves the fixnum range becomes a
bignum and the result comes back exact anyway.  Without the tower the same intermediate
becomes a flonum and the exactness is gone for good.  Three operations were losing values
that way, and the suites did not notice because they pass either way.

`gcd` refused both of its arguments at the least fixnum and went inexact, so
`(gcd -536870912 6)` answered 2.0 where 2 is perfectly representable.  The guard was aimed at
the wrong thing: `fxgcd` works in `long`, where the magnitude of the least fixnum is 2^29 and
nothing overflows.  Only the result can fail to be a fixnum, and a gcd is never negative, so
one test against the upper bound replaces it.  Two cases are still genuinely out of range and
still go inexact, `(gcd lo 0)` and `(gcd lo lo)`, both 2^29.

`expt` declined every negative exponent in `fxpow`, whose zero return the caller reads as "go
inexact".  A negative exponent is exact for a base of 1 or -1 and for no other -- everything
else is a fraction -- so those two are answered there.  The zero base keeps returning the
sentinel, which is also its value, and `(expt 0 5)` depends on that.  Three callers were
checked first: the towerless `expt` gains the exact answer, the tower's `expt` reaches the
same value by a shorter route because it would have gone to the tower for it, and `fxexpt`
rejects a negative exponent itself and so never sees the change.

`lcm` is the one of the three that lives in Scheme, and it took `abs` of each argument on the
way in, which leaves the range before `gcd` is ever reached.  The sign is now taken once at
the end, and a zero argument short-circuits, since the result is zero whatever the other
argument is and the gcd is not needed.  The edit is the same shape the compiled library's
copy already had.

None of this is a conformance fix.  6.2.2 permits an implementation to coerce a result it
cannot produce exactly, and these three were within that permission.  What makes them worth
changing is that the result was representable in each case and only a step on the way was
not, so the implementation was unable only as written.

The tower build is unchanged throughout: its `gcd` is a separate instruction, and the other
two reach the same values they did before.

### [35] Decoding a byte string that may not be UTF-8

`opt/n_unicode.c`, `udecode_bounded` and `newsdatan`.

Two decoders live in this file. `udecode` is branch-free and checks nothing: it reads the
length of a sequence out of a table indexed by the first byte, then reads that many bytes
whatever they hold. `udecode_check` tests each continuation byte and answers U+FFFD for a
sequence that is not well formed, advancing one byte so that a scan still makes progress.
Both were written for payloads that are known to be valid UTF-8, which is what every string
block holds, and `udecode` is the one used on them.

`newsdatan` is the exception, because the bytes it is handed need not be a string yet. It is
how `utf8->string` builds its result, through the `s8tos` instruction, and a bytevector may
hold any bytes at all. It scanned with `udecode`, and that was wrong in two ways. A first
byte in the range 0x80 to 0xBF, or 0xF8 to 0xFF, has no length in the table, so `udecode`
advanced by nothing and the scan did not terminate. A first byte that announces a longer
sequence than the payload has left made `udecode` read past the end of the block, and the
byte count it returned was larger than the payload, so the copy that followed read past the
end again and the string kept bytes that were never given to it.

A one-byte sentinel was added to bytevector payloads earlier for a related reason, and it
covers a read of one byte past the data but not of two or three. `(utf8->string #u8(240))`
asks for four bytes from a payload of one.

The decode in `newsdatan` is now bounded. `udecode_bounded` takes the end of the range as
well as the cursor, reads the sequence length from the same table, and answers U+FFFD after
one byte whenever the length is zero or larger than what remains. Only then does it call
`udecode_check`, which by that point cannot reach past the end, since it reads no more bytes
than the length the table gave. The scan and the copy use the same function, so the count
the first pass computes is the one the second pass writes.

A result that holds U+FFFD is re-encoded rather than copied, which the function already did
for input that contained an encoded U+FFFD of its own, so broken input now produces a string
block that is valid UTF-8 like every other. `string-length` counts one character for each
replacement, and `string->utf8` of the result gives the three bytes of U+FFFD.

`cleansymname` reads the same way over a range and was changed with it. Its input reaches it
through the reader, which has already re-encoded what it read, so no input it can be given
today is broken. The change is there so that the property is not relied on from a distance.

R7RS does not say what `utf8->string` does with bytes that are not valid UTF-8, and neither
does it require the replacement character. The towerless build copies the bytes verbatim,
one character to a byte, and that is unchanged.

### [36] A real base raised to an inexact power

`opt/n_tower.c`, `gnumexpt`, the inexact-exponent branch.

A towerless build sends `(expt x y)` to the `pow` instruction, which converts both arguments
to doubles and calls the C library. The tower took that route only when the base was a
flonum and not negative. Every other real base with an inexact exponent fell through to
`bncpowddtodd`, which raises an exact complex number to a double power by way of logarithms,
and that is the wrong instrument for the job. The two builds answered differently, the
towerless one more accurately:

    (expt 2 3.0)      7.999999999999998    against  8.0
    (expt 10 2.0)     100.00000000000004   against  100.0
    (expt 2 53.0)     9007199254740986.0   against  9007199254740992.0
    (expt 100 0.5)    10.000000000000002   against  10.0
    (expt 1/2 3.0)    0.12500000000000003  against  0.125

Two answers were worse than inaccurate. `(expt 2 1024.0)` gave a finite number smaller than
the largest double, where the result is out of range and `pow` reports an overflow.
`(expt -2 3.0)` and `(expt -2.0 3.0)` gave a complex number with a tiny or zero imaginary
part, because the real-result test at the end of the function asks for a positive base and a
negative one cannot pass it, even with an integral exponent.

The branch now converts a real base to a double and calls `pow`, which is what the towerless
build does with the same arguments. An exact base goes through `rattod`, so a ratnum is
converted once rather than raised through its parts. A negative base is allowed only for an
integral exponent, since a fractional power of a negative number is complex and the exact
path answers that correctly. Two cases are left to the exact path: an exact base that is too
large for a double, where `pow` would see an infinity and the exact path still answers, as
`(expt (expt 10 400) 0.5)` does, and an exact base that is too small, where it would see a
zero. An inexact base keeps its own infinities, since `pow` handles those.

6.2.6 defines `expt` for a nonzero base as e raised to the power of the exponent times the
logarithm of the base, which is what the exact path computes, so what was there was not a
violation. 6.2.3 requires an exact result only when both arguments are exact integers, and
that path is elsewhere in the function and unchanged. What makes the difference worth
removing is that the more accurate answer was already in the tree, in the build without the
tower.

### [37] A labelled tail does not nest the walk

`n.c`, `wrdatum1`, the pair branch; and `pr_sink_1` in the compiled runtime.

The printer bounds its descent at 4096 levels, and note [32] records why: the walk runs on
the C stack, so a datum nested deeper than that is refused rather than allowed to exhaust it.
The cdr direction was meant to cost nothing, because the spine is a loop. It was not free for
one shape. A tail that carries a label leaves the loop, since the notation for it is
`#n=(...)` and not another element of the enclosing list, and the loop printed it by calling
the walk again. A flat list whose pairs are all on cycles has a label on every tail, so a
list of 4,096 such pairs counted 4,096 levels and was refused, where the list is one level
deep in the only sense the limit is about.

`(set-car! p p)` on every pair of a list is the shape: each pair is reachable from its own
car, so the cycle scan marks all of them.

The loop now stays in the loop. When the tail is a pair that carries a label, it prints
` . ` and the label, opens a parenthesis, counts it, and continues along the spine; the
counted parentheses are closed together at the end. A tail whose label has already been
printed is a back-reference and ends the list, as it did before. The output is the same text
in both cases, and `read` was already able to take it back at any depth, so the round trip
now holds for a list of any length.

The label must be claimed at the point where the recursive call would have claimed it, since
numbering happens on first print rather than in the scan. In `n.c` that is one `stabref` with
the update flag set; in the compiled runtime it is the `sh_find` cell, set to the next number
plus one. Both also answer "not shared after all", in which case the tail is an ordinary
element and the loop continues as before.

The two scans ahead of the printer already iterated the spine, so nothing there needed to
change, and the limit still bounds the car direction, which is what it is for.

### [38] A symbol whose name holds U+0000

`scmrt.c` in the compiled runtime: `intern_bytes`, `symbol_to_string`, the static datum reader's
symbol case, and the printer's symbol case.

A symbol's name is the bytes of its text, and the table of names has the length of each beside it.
Everything that takes a name takes its length from there, so a zero byte in a name is a byte like any
other: `|a\x0;b|` written as a literal and `string->symbol` of the same string intern the same three
bytes. `pr_bars` writes a zero as `\x0;`, and tab, newline and return by their escapes, as
`wrdatum1` does, so the two printers spell one name alike.

Names were measured with `strlen` at first, which cut a name at the zero. The zero was then stored as
the overlong UTF-8 form `C0 80`, which kept `strlen` and worked, but only for as long as names were
decoded as UTF-8. In a program of 8-bit characters (note [50]) it would have been two characters.

The interpreter needs none of this: its string blocks carry an explicit character count
beside the payload, so a zero in the middle is an ordinary character there.

### [39] One case for the digits above nine

`gn_digit` in `n.c` and the copies of it in `lib/skint/compile/srt/dn.c` and
`lib/skint/compile/srt/tower/utower.c`; `gn_digit`'s callers and `inttostr` in
`opt/n_tower.c`, and `inttostr` again in `tower/utower.c`.

`number->string` had four paths to a digit and did not spell them alike. A fixnum went through a
loop in `i.c` and came out lower case. A flonum in radix 2, 4, 8 or 16 went through `po2b_dtoa`,
whose own digit function produced capitals. On a tower build a bignum went through a third loop,
lower case, and the numerator and denominator of a ratnum through a fourth, `inttostr`, which
produced capitals again. So `(number->string 255 16)` answered `"ff"`,
`(number->string 255.0 16)` answered `"FF.0"` and `(number->string 255/16 16)` answered
`"FF/10"`, one procedure with three spellings.

The reader takes either case, so each spelling read back to the number it came from and no test
caught it. Lower is now the answer from all four, which is what the fixnum loop had and what
`number->string` of a radix below eleven cannot help producing.

Mode `a` is the exception and keeps capitals. `(srfi 270)`'s `write-hexadecimal-float` is
`(inexact->string z 16 #\a 13)`, and that SRFI fixes no case, so the choice is SKINT's; the port
spells it upper and the tests that came with it pin that. `gn_digit` therefore takes the case
as an argument and `po2b_dtoa` passes `mode == 'a'`, which is the one mode no caller of
`number->string` can reach. `inttostr` prints an exact number and always spells it lower.

The line between the two runs through SRFI 48 as well. Its `~x` directive is `number->string`
with a radix and nothing else, so it follows `number->string` and spells a flonum's digits lower,
where `test/skint/format.scm` used to pin the upper case it inherited from `po2b_dtoa`. Lower a
digit anywhere else and the SRFI 270 suite is what says so.

### [40] Which nodes of a cycle `write` labels

`stabnew` and `stabcircular` in `n.c`, and `sh_scan_cyc` and `sh_path_drop` in
`lib/skint/compile/srt/scmrt.c`.

R7RS 6.13.3 asks `write` for datum labels on "at least the objects that form part of the
cycle", and forbids them where there is no cycle. A scan ahead of the printer decides which
nodes carry one. It walks the datum and inserts each node it reaches; a node it reaches a
second time is marked, and the printer labels the marked ones.

What keeps that from marking merely shared structure is that the scan forgets a node again
once the chain through it has ended. A node therefore stays in the table only while the walk
is somewhere below it, so meeting one a second time means it is still on the path from the
root, which is to say the chain just closed a cycle. Sharing without a cycle is met only
after the first visit has ended, by which time the node looks new.

The chain was forgotten along with the rest. On closing a cycle the scan dropped every node
of the chain it had followed, and those nodes are exactly the other members of the cycle, so
a later visit to one of them looked like a first visit and the node went unlabelled. For
`y` = `(x x)` with `x` = `(a b . y)` the cycle is `y` to `x` to `y`, and `write` answered
`#0=((a b . #0#) (a b . #0#))`: finite, but `x` twice, so reading it back gives two pairs
where there was one.

The chain now stays when the node it ran into is still on the path, and goes when it is not.
Nothing else moved: the first case is a cycle and its chain is part of it, the second is the
one that must not be labelled. `n.c` keeps the nodes in the table unmarked and `scmrt.c`
leaves them in the "on the path" state, which in each is the state a second visit turns into
a label. The example now answers `#0=(#1=(a b . #0#) #1#)` from both printers.

What this does not reach is a cycle that leaves the spine. The chain the scan keeps is the
one it followed into the node it ran into, which is a cdr chain; when the cycle closes
through a branch off that chain, the part of the chain above the branch is on the cycle too
and is still forgotten. With `v` = `(t)`, `u` = `(v)` and `t` = `(A . u)` the cycle is `t` to
`u` to `v` to `t`, and `write` of `(list t u)` answers `(#0=(A (#0#)) ((#0#)))`, where `u` is
on the cycle and is written twice with no label. Reaching every such node means knowing how
deep each back edge's target sits on the path, which is a lowlink over the whole path, and
neither scan carries one: `n.c` has a bit per node and `scmrt.c` a state. The output stays
finite and reads back to a graph bisimilar to the argument, and `write-shared` labels all of
it.

### [41] Why `(scheme base)` exports `library`, and when an unbound literal matches

`free-id=?`, `preprocess-cond-expand` and `make-cond-expand-transformer` in `pre/t.scm`, and
the export lists of `(scheme base)` there and in `lib/skint/compile/clib/scheme/base.sld`.

R7RS makes `cond-expand` an expression without saying how it recognizes `and`, `or`, `not`,
`else` and `library`. A `syntax-rules` macro can recognize them only by binding, and the sample
definition in 7.3 is such a macro. Its literal list contains `library`, but appendix A does not
put `library` in `(scheme base)`. The report therefore defines a keyword and provides no
binding for it. The question was raised on the R7RS lists in 2016 and no erratum followed.

Skint recognizes all five names by binding, and `(scheme base)` exports `library` so that there
is a binding to compare with. The cost is that a program which imports `(scheme base)` cannot
define `library`, although R7RS does not warn it that the name is taken. 5.2 is not an excuse
for this: it forbids redefining an imported name, but the program has no way to know that the
name is imported. The behaviour is documented instead of changed, because every alternative
that was considered replaces one special case with another:

- Recognizing the names by spelling makes `cond-expand` ignore a local binding of `else` that
  `cond` in the same place respects.
- Recognizing only `library` by spelling puts two rules into one form.
- Accepting an unbound `library` equates names from two namespaces, for this one name.
- Letting a program redefine this one import adds an exception to
  `make-controlled-environment`, and a user library that exports `library` still conflicts with
  `(scheme base)` on import.

The keywords of a `cond-expand` declaration in `define-library` are matched by spelling. No
bindings are in scope there, so the problem does not arise.

`free-id=?` raises the same question for ordinary macros. When neither identifier is bound,
the environments answer `'peek` with the registry in which each name would be allocated, and
the identifiers are equal only if both the registry and the name are the same. An unbound `foo`
in a library and an unbound `foo` in a program are names from two namespaces that have not been
allocated yet. They would become `lib://...?foo` and a global of the program, and an equal
spelling does not make them one identifier. The second case of 4.3.2 (the identifiers are the
same and neither has a lexical binding) can be read to say that they match, and other
implementations match them.

The comparison of names alone was tried and rejected. With it, the meaning of a macro use
depends on the definitions processed so far: for a library macro `kw` with the literal `foo`,
`(kw foo)` matches the literal before the program defines `foo` and does not match it
afterwards. With the registries compared, the answer is the same in both places. A library that
wants its literal to be recognized elsewhere binds it and exports it.

### [42] Datum labels are kept in a tree by their digits

`read` kept the labels of a datum in an association list, searched with `assoc`.  Every `#n=`
and `#n#` walked the list, so a datum with N labels took time in N squared: 8,000 labels took
half a second interpreted, and 32,000 took nine seconds compiled.

The first replacement was a vector of 1000 buckets.  It was measured only on data with many
labels.  On a small datum with one label `read` took almost twice as long as with the list,
since the vector is allocated for each datum that has a label.  A larger vector is worse:
with 100,000 buckets the same datum took 225 microseconds instead of 4.  Labels are rare and
a datum with thousands of them is rarer, so a fixed size charges the common case for the
uncommon one.

A label arrives as a list of digits, so the list is the key of a tree.  A node is
`(ref . ((digit . node) ...))`, and `ref` is `#f` where no label ends.  Nothing is allocated
before the first label.  A step looks at ten entries at most, so the time depends on the
length of the label and not on the number of labels.  One label costs what it cost in the
list, and 8,000 labels cost what they cost in the buckets.  The digits are taken last one
first, because that is the order in which the reader has collected them.  Leading zeroes are
dropped by the reader, so label 0 has no digits, and its `ref` is in the root.

`label-node` makes the nodes it does not find.  A reference to an unknown label therefore adds
nodes, but it is an error and ends the `read`.

The compiled reader has the same procedure.  It imports its names one by one, and `=>` has to
be among them: without it `cond` does not recognize the clause and answers the procedure.

### [43] The top limb of a negated divisor

`opt/n_tower.c`, `bnz_dmod`, and its copy in `srt/tower/utower.c`.

The division shifts the divisor until its top bit is set, multiplies divisor and dividend by
one factor so that the divisor comes close to a power of 2^32, and stores the divisor negated.
The factor depends on the top limb.  If that limb is `ffffffff`, the factor is a plain power
of 2^32, and the divisor only gets a zero limb below it before it is negated.

Negation turns a top limb of `ffffffff` into 0 when some limb below it is not zero, and then
the limb is dropped.  If all the limbs below are zero, it turns into 1 and has to be kept.  The
branch dropped it in both cases, and the dividend was stored over it.  The estimate of the
quotient was then far too small.  The loop that corrects the estimate by one at a time expects
no more than three steps, so it stopped at its assertion, or without assertions ran for as long
as the difference was large.

The divisors concerned are the products of 2^32 - 1 and a power of two that take more than one
limb, such as `#xFFFFFFFF00000000`.

### [44] What rounding an operand leaves out

`opt/n_tower.c`, `bnrresid`, `powdr`, `powrd`, `exprd`, `realmix`.

A power magnifies the error of its operands.  If the base is rounded to a double first, its
relative error is multiplied by the exponent.  If the exponent is rounded, the error is
multiplied by the logarithm of the result, which can be as large as 700.  A result can then be
several hundred units off in the last place although `pow` itself is accurate.

`bnrresid` computes what the rounding left out.  For an exact x and the double m next to it,
it returns r such that x = m * (1 + r).  The difference is taken in exact arithmetic, so r is
accurate to a double's precision.  `pow(m, y)` is then multiplied by e^(y * r), which for a
small argument is 1 + y * r.  `powdr` does this for an exact exponent, and `powrd` for an exact
base and optionally the exponent as well.  `exprd` does it for `exp` of a ratio.

`powrd` also takes a base outside the range of a double.  Such a base is split into a mantissa
and a power of two, 2^e.  The product e * y has to be exact, because its fraction goes into the
result.  It is computed in two parts, with y split at 24 bits.

`realmix` handles an operation on a flonum and an exact number outside the range of a flonum.
Converting the exact number first gives an infinity or a zero, and then `(* 1e-300 (expt 10
400))` is an infinity instead of 1e100.  If the flonum is finite, the operation is done in
exact arithmetic and the result is rounded.  If the flonum is an infinity, a NaN, or a zero
that multiplies or divides, only the sign of the exact number matters.

The copy in `srt/tower/utower.c` does none of this.  It is meant to be small, and an error of
this kind is acceptable there.

### [45] How many digits a flonum is written with

`n.c`, `dntostr`, and its copy in `srt/dn.c`.

`number->string` has to use the fewest digits that read back as the same number.  The digits
come from the C library: a flonum is printed with `%.15g`, then with 16 and with 17 digits, until
`strtod` returns the same number.  An algorithm that produces the shortest digits directly is
large and needs bignums, which a towerless build does not have.

The search used to start at 16 digits.  Between 8 and 10 the doubles are further apart than the
decimals with 16 digits, so the decimal nearest to the double 9.2 is 9.199999999999999.  It reads
back as 9.2, and the search ended there.  A decimal of up to 15 digits always survives the way
to a normal double and back (`DBL_DIG`), so if there is one, `%.15g` finds it.  A subnormal has
fewer bits, and for it the search starts at one digit.

Some powers of two, such as 2^-24, are still written with 17 digits where 16 are enough.  Below a
power of two the doubles are twice as close as above it.  The nearest decimal with 16 digits
can fall below and not read back, while the next one above does.

### [46] The root before the power

`opt/n_tower.c`, `bnctrypow`, `bnrtrypow`.

An exact power with a rational exponent b/a is computed as the a-th root and then the b-th power
of it.  The other order gives a wrong answer for complex numbers.  The principal value of
x^(b/a) has the angle b/a * arg(x).  If the power is taken first, its angle is reduced to
(-pi, pi], and the root divides the reduced angle.  When b * arg(x) lies outside this range, the
result is another one of the a roots.  For example, `(expt -7+24i 3/2)` is -117+44i, and the
other order gave 117-44i.

The root is also the smaller number, so this order is faster.  If there is no rational root,
the power is not computed at all.

### [47] A real has no imaginary part

`opt/n_tower.c`, `gnumadd`, `gnumsub`, `gnummul`, `gnumdiv`; `srt/tower/utower.c`, the same names.

A real operand must not be turned into a complex number with the imaginary part 0.0.  The added
zero has a sign, and it can change the sign of a zero in the result: -5 + (1.0-0.0i) became
-4.0+0.0i, and 2.0 * (-2.0+0.0i) became -4.0-0.0i.  A negative real part with a zero imaginary part
is on the branch cut of `sqrt` and `log`, where the sign of the zero selects the side.  So
the square root of the product was -2.0i for one order of the operands and +2.0i for the other.

The tower therefore applies the real to each part by itself.  This also lets `realmul` and the others
handle an exact number beyond the range of a double.  `utower.c` does the same with doubles only; for
a sum it takes -0.0 as the missing part, because adding -0.0 changes no number.

In the product of two complex numbers the full formula comes first.  The shortcuts for a zero part
are used only if it gives a NaN, that is, if a zero met an infinity.

### [48] The checks in compiled code

`lib/skint/compile/srt/scmi.mvh`, `$fail` and the `ck` macros; `srt/scmi.c`, `ck_string` and the
others; `cups-dsmarv.scm`, `$ds_argerr`.

A compiled operation checks an argument if a wrong one could make it read or write memory it does
not own, or make an object that is not one.  The program then prints the argument and exits with 1.
The `fx` and `fl` operations check their arguments too, although a wrong one could only give them a
wrong number.

This is for the errors a program cannot catch.  Where R7RS says that an error is signaled, the
library raises an object in Scheme, and must not reach a check on the way.  The reader did: at the
end of the input it passed the eof object to `list->string`.

A check has to cost little where it succeeds, which is always.  Four things keep it cheap.

The failing branch is a tail call.  An ordinary call there would need a frame, and the C compiler
saves and restores registers for the frame on every pass through the function, whether the call
is made or not.  A tail call is a jump only if both functions have the same signature.  So the
reporter, `$ds_argerr`, is a function of the generated module with the signature of its units, and
receives the wrong object in the place of `$ac` and the code of the message in the place of
`$nargs`.  `ds-stack-guard` in the generator has the measurements behind this.

An index needs one comparison for its type and its range.  A fixnum v is stored as 4v + 3, with
zeros in the high half.  Subtracting 3 and rotating right by 2 gives v for a fixnum that is not
negative, and a number greater than any length for every other object.

An operation that calls C is checked in C, after the call has been made.

An operand of an `fx` or `fl` operation is not checked if its type is known.  These operations are a
few instructions long, and it is not the instructions of the checks that cost.  With them the C
compiler finds a function too large to inline into itself, and a loop that ran in registers goes
through the frame: a loop over flonums took a third longer.  So the generator finds the types
(`ds-infer-types!`).  A variable has a type if all that is ever bound to it has the type, and for the
parameters of a procedure that is only called, never used as a value, all the calls are known.
Variables that are assigned have no type.  In numeric loops this leaves almost no checks, and the
times are the same as without any.

The programs of the R7RS benchmarks became about one percent smaller with these checks, as the ordinary
calls they replaced had taken more room.  Their times did not grow, except for a loop
that copies a file by characters, where the tests of the port and the character add about a
nanosecond for each.

### [49] What the collector finds above the live part of the stack

`lib/skint/compile/srt/scmrt.c`, `stack_mark`, `stack_more` and `collect`; `cups-dsmarv.scm`,
`ds-stack-guard`, `ds-note-extent!` and `$ds_overflow`.

Compiled code raises `$sp` over the slots of a call before it has written all of them, and a
collection can happen in between.  The collector then takes a slot that has not been written for a
live one.  A frame is cleared when it is made, but these slots are above it, and hold what an earlier
and deeper call left there.  That can be a pointer to an object that has moved since, and following it
damages whatever is there now.  It takes a deep call, two collections and then a call with
several arguments, so ordinary programs seldom showed it.

So `collect` clears the stack above the live part.  Clearing all of it would touch 64 MB each time.
Stopping at the first long run of zeros is not safe: calls of decreasing depth can leave such a run
with old pointers above it.  The collector has to know how high the stack has been.

The guard at each transfer supplies that at no cost.  It compared `$sp` with a constant near the end of
the stack, and now compares it with `stack_limit`, which starts low.  When `$sp` passes the limit, the
guard transfers to `$ds_overflow`, which calls `stack_more`.  That either reports the overflow or raises
the limit by a step, and `$ds_overflow` then makes the transfer that was wanted.  Nothing above the
limit has been written, except by the frame that starts just below it.  `collect` clears from the live
part to the limit plus one frame, and lowers the limit again.  The benchmarks run in the same
time as before.

One frame past the limit has to fit in the red zone of 1024 words.  Two things keep it so.  A call has
at most 1000 arguments, `ds-max-args`.  And the generator records how far above its base each procedure
writes; one that goes further than the red zone allows checks the stack on entry.  `apply` makes a
check of its own.

### [50] What a character is, in one module of the compiled runtime

`lib/skint/compile/srt/srtc.h`, `srt/unicode/srtc.c` and `srt/unicode/srtc.mvh`;
`cups-dsmarv.scm`, `ds-srtc-includes`.

The layout of a string was known all over `scmrt.c` and `scmi.c`, together with the encoding of the
text outside the program.  Now `$srtc` has all of it: the payload of a string, the character classes
and case mappings, UTF-8, and the calls of the operating system that take text.  It is the compiled
runtime's `opt/n_unicode.c`, and like `$srtm` it is a module of its own so that a second
implementation can stand in its place.  The interface says nothing about Unicode.  It promises that a
payload begins with its length in characters, that an ASCII character is one byte of text, and that no
character takes more than four.

Loops over a string do not call `$srtc` for each character.  They take a run of characters into an
array and work on that, or name the whole operation.  The generated code reads and writes a character
through two macros of the module, so nothing is called there at all.

Two procedures that handle strings call themselves, the reader of literals and the printer.  They keep
no array in their frames: half a kilobyte more in each frame is six megabytes more of stack for the
deepest literal allowed.

A port holds bytes, as Skint's do, and `portpay_t` in `scmrt.c` has one buffer of them for every kind of
port.  A string port has its text there encoded as in a file, so it is read by the code that reads
files, and a string written to it is encoded as a whole.  `get-output-string` decodes what was collected and
`get-output-bytevector` copies it, whichever of the two kinds the port is.

There are two implementations, and the program's features choose between them: `srt/unicode/srtc.c` for
`full-unicode` and `srt/srtc.c` without it.  The second one is a Skint built without `OPT_UNICODE`.  A
character is a byte, nothing is decoded or encoded, the C library says what is a letter, and Windows
gets its ANSI calls.  What the generated code has to know is in the two `srtc.mvh`: how to reach a
character of a string, and the greatest character code, which `integer->char` checks against.

The compiler has to read the source of such a program as bytes too, or `"é"` would have one character
in a literal and two when the same text is read from a file.  A host with Unicode cannot be given the
bytes as they are.  Its reader would take some of them for letters and others for spaces, and would
let through what a Skint without Unicode refuses.  So `cp-source-text` in `cups-front.scm` puts a
stand-in for each byte above 127, a code point from D880 to D8FF: these are in no character class, and
no valid program has them.  `cp-source-bytes!` puts the bytes back into each form that was read.  The
files that `include` names are read by the expander, which is the interpreter's own; `source-file-reader`
in `t.scm` is the parameter through which the compiler gets at them.  A file of nothing but ASCII is read
by the host as it always was.
