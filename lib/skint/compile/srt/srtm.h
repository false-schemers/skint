/* srtm.h -- the $srtm module's services as seen from the other C
 * modules of the runtime.
 *
 * One of $srtm's entry points is called from C rather than from MARV
 * code: $scmrt's reader's token scanner needs a number parsed out of
 * bytes it already holds.  Formatting a double is $dn's, a layer down,
 * and srt/dn.h declares it.
 * The other two, number->string and string->number, are declared to
 * MARV in srt/srtm.mvh and appear here for the modules that call them
 * from C.
 *
 * There is one copy of this header for both implementations, because
 * it is the interface they share; which one is linked is the
 * compiler's choice, not the caller's.  Under WCPL the #pragma module
 * line is what makes a caller emit (import "srtm" ...) for each
 * extern it uses; native builds declare the same names themselves,
 * renamed to their srtm_ C symbols.
 */

#pragma once
#pragma module "srtm"

#include <stdint.h>

extern void *number_to_string(uint64_t o, uint64_t radix);
extern uint64_t string_to_number(uint64_t o, uint64_t radix);
/* The written form of a number this module owns a kind for: the length
 * written, or -1 when the object is not one of its kinds.  An answer of
 * cap or more says nothing was written and a buffer of that size will
 * do, since an exact integer has no longest spelling.  The fixed
 * runtime's writer and reader cannot know what a tower number looks
 * like, so they ask; the fixnum-and-flonum copy answers -1 to
 * everything, which leaves the writer printing what it printed before. */
extern int32_t tower_text(uint64_t o, char *buf, int32_t cap, int32_t radix);

/* A literal the runtime cannot hold as an immediate, from the text the
 * compiler put in the blob: built in the static area, so immortal.  The
 * fixnum-and-flonum copy reports what was asked of it and leaves. */
extern uint64_t literal_number(const char *text, int32_t radix);

/* The same, for a caller that has something else to do when the text is
 * not a number: the reader's token scanner, which falls back to a
 * symbol.  Answers 0 rather than leaving. */
extern uint64_t literal_number_try(const char *text, int32_t radix);

/* TAKES OWNERSHIP of s: it is freed before the call returns */
extern uint64_t cstring_to_number(char *s, int32_t radix, int32_t *restricted);

/* Two numbers this module owns a kind for, compared BY VALUE, which is
 * what eqv? means for two exact numbers that are =.  Answers 0 for
 * anything else, so a caller falls through to its own rules. */
extern int32_t tower_eqv(uint64_t a, uint64_t b);
