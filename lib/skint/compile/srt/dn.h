/* dn.h -- the $dn module's services as seen from the other C modules of
 * the runtime.
 *
 * $dn is a number and its text, and nothing above that: the two radix
 * dispatches and the decimal cover, which both implementations of $srtm
 * and $scmrt's writer call.  It is the compiled runtime's n.c, and the
 * split is the interpreter's: the tower adds kinds of number, not ways of
 * writing a double, so opt/n_tower.c calls n.c's strtodn, dnfmtsize and
 * dntostr rather than carrying its own.
 *
 * Under WCPL the #pragma module line is what makes a caller emit
 * (import "dn" ...) for each extern it uses; native builds declare the
 * same names themselves, renamed to their dn_ C symbols. [cco]
 */

#pragma once
#pragma module "dn"

#include <stddef.h>
#include <stdint.h>

/* the buffer a radix-ten double needs, n.h's DN_DEC_BUFSIZE */
#define DN_DEC_BUFSIZE (16 + 17 + 32)

/* case-folded compare over at most n characters, which number syntax needs
 * throughout; the same entry n.c:442 keeps beside its own number code */
extern int strncmp_ci(const char *s1, const char *s2, size_t n);

/* an inexact number from its text in radix 2, 4, 8, 10 or 16; errno is
 * EDOM when nothing was read, and zero when something was */
extern double strtodn(const char *str, int radix, char **ep);

/* the buffer dntostr needs for this radix, or 0 when an inexact number
 * has no text in it at all -- which is a refusal its callers pass on */
extern size_t dnfmtsize(int radix);

/* the text of an inexact number, or NULL for a radix it has none in; an
 * infinity and a NaN answer their names in any radix */
extern char *dntostr(char *buf, size_t len, double x, int radix);

/* the radix-ten cover, which always writes something: a sign, at most 17
 * digits, a point or an exponent and a nul, so 32 bytes is enough for any
 * double -- $scmrt's writer passes 64 */
extern void format_double(char *buf, double d);

/* an exact in a radix, with lower-case digits above nine */
extern void fmt_radix_int(char *buf, int64_t v, int radix);
