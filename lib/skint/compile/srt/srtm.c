/* srtm.c -- $srtm over fixnums and flonums.
 *
 * $srtm is the one part of the runtime whose implementation the
 * compiler chooses: (include system $srtm) takes this file, and
 * (include system $tower $srtm) takes tower/srtm.c, which carries the
 * same interface over the full numeric tower.  The module is named
 * $srtm either way, so nothing that calls it changes.
 *
 * It holds what Skint puts behind OPT_TOWER: the generic numeric
 * operations and the conversions between numbers and their written
 * form.  The fx and fl families are not part of it, and neither are
 * the index operations -- an index is a fixnum in either world.
 *
 * Written in the WCPL dialect, in the single-source adapter style of
 * the other runtime files: wcpl -c makes it the $srtm module, and a
 * plain C compiler gives its exports the srtm_ prefix the MARV C
 * target expects ($srtm:number_to_string -> srtm_number_to_string).
 * [cco]
 */

#if defined(__WCPL__)
#pragma module "srtm"
#include "scmrt.h"
#include "srtc.h"
#include "dn.h"
#endif

/* The standard headers are included for both dialects, as the other
   adapters do: under WCPL <math.h> is what brings in the reinterpret
   intrinsics the flonum conversion uses. */
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <math.h>
#include <float.h>                /* DBL_MAX, in number->string */
#include <errno.h>                /* what $dn's reader reports through */

#if !defined(__WCPL__)
#define number_to_string   srtm_number_to_string
#define string_to_number   srtm_string_to_number
/* $dn's, not this module's: a number and its text is one layer down */
#define strtodn            dn_strtodn
#define strncmp_ci         dn_strncmp_ci
#define dnfmtsize          dn_dnfmtsize
#define dntostr            dn_dntostr
#define format_double      dn_format_double
#define fmt_radix_int      dn_fmt_radix_int
#define cstring_to_number  srtm_cstring_to_number
#define tower_eqv              srtm_tower_eqv
#define tower_text         srtm_tower_text
#define literal_number     srtm_literal_number
#define literal_number_try srtm_literal_number_try
#define domain_error       scmrt_domain_error
#define pay_charge         scmrt_pay_charge
#define pay_discharge      scmrt_pay_discharge
#define add_slow               srtm_add_slow
#define sub_slow               srtm_sub_slow
#define mul_slow               srtm_mul_slow
#define div_slow               srtm_div_slow
#define quo_slow               srtm_quo_slow
#define rem_slow               srtm_rem_slow
#define mod_slow               srtm_mod_slow
#define fquo_slow              srtm_fquo_slow
#define lt_slow                srtm_lt_slow
#define gt_slow                srtm_gt_slow
#define le_slow                srtm_le_slow
#define ge_slow                srtm_ge_slow
#define eq_slow                srtm_eq_slow
#define ne_slow                srtm_ne_slow
#define gmin_slow              srtm_gmin_slow
#define gmax_slow              srtm_gmax_slow
#define gabs_slow              srtm_gabs_slow
#define expt_slow              srtm_expt_slow
#define exact_slow             srtm_exact_slow
#define sin_slow               srtm_sin_slow
#define cos_slow               srtm_cos_slow
#define tan_slow               srtm_tan_slow
#define asin_slow              srtm_asin_slow
#define acos_slow              srtm_acos_slow
#define atan_slow              srtm_atan_slow
#define atan2_slow             srtm_atan2_slow
#define exp_slow               srtm_exp_slow
#define log_slow               srtm_log_slow
#define sqrt_slow              srtm_sqrt_slow
#define sinh_slow              srtm_sinh_slow
#define cosh_slow              srtm_cosh_slow
#define tanh_slow              srtm_tanh_slow
#define log10_slow             srtm_log10_slow
#define n2s_slow_hreserved     srtm_n2s_slow_hreserved
/* $scmrt payload services */
#define str_num_bytes      scmrt_str_num_bytes
#define strpay_from_bytes  srtc_strpay_from_bytes
#define arg_error          scmrt_arg_error
#define string_type        scmrt_string_type
#endif

typedef uint64_t obj_t;

/* The object representation, copied from scmrt.c rather than written
   again: a fixnum is the 30-bit payload in the low word tagged 3, a
   flonum the bitwise complement of a double, and the conversion has a
   WCPL intrinsic path as well as a union one. */
static obj_t mk_fixnum(int64_t v)
{
  return (obj_t)(((uint64_t)v & 0x3fffffffULL) << 2) | (obj_t)3;
}

/* flonum <-> obj bit conversion; under WCPL the intrinsics from
   <sys/intrs.h> (pulled in by <math.h>) compile to single
   i64.reinterpret_f64 / f64.reinterpret_i64 instructions.
   (WCPL only accepts conditional directives at file scope, hence
   the split here rather than inside the function bodies.) */
#if defined(__WCPL__)
static obj_t mk_flonum(double d)
{
  return ~__builtin_asuint64(d);
}

static double flo_val(obj_t o)
{
  return __builtin_asdouble(~o);
}
#else
static obj_t mk_flonum(double d)
{
  union { double d; uint64_t u; } cvt;
  cvt.d = d;
  return ~cvt.u;
}

static double flo_val(obj_t o)
{
  union { double d; uint64_t u; } cvt;
  cvt.u = ~o;
  return cvt.d;
}
#endif

/* Skint's is_flonum (n.h, NAN_BOXING): a flonum is the bitwise
   complement of a double, and for every finite double the high
   16 bits of that complement are nonzero.  Immediates live in
   the low 32 bits and heap pointers have zero high bits, so
   this is disjoint from fixnums and every other class -- there
   is no bit-pattern overlap to alias. */
static int is_flonum(obj_t o)
{
  return (o & (obj_t)0xffff000000000000ULL) != 0;
}

static int is_fixnum(obj_t o)
{
  return (o & (obj_t)0xffffffff00000003ULL) == 3;   /* isim0 */
}

static int64_t fx_val(obj_t o)
{
  return (int64_t)(((((int32_t)o >> 2) & 0x3fffffff) ^ 0x20000000)
                   - 0x20000000);
}

#if !defined(__WCPL__)
/* $scmrt services (renamed by the block above) */
char *str_num_bytes(obj_t o);
void *strpay_from_bytes(const char *s, size_t n);
void *arg_error(obj_t bad, const char *what);
void *domain_error(const char *msg);
obj_t string_type(void);
void pay_charge(size_t n);
void pay_discharge(size_t n);
/* $dn services (renamed by the block above) */
double strtodn(const char *str, int radix, char **ep);
int strncmp_ci(const char *s1, const char *s2, size_t n);
size_t dnfmtsize(int radix);
char *dntostr(char *buf, size_t len, double x, int radix);
void format_double(char *buf, double d);
void fmt_radix_int(char *buf, int64_t v, int radix);
#endif

/* [cco] WHAT THE TOWERLESS INTERPRETER ANSWERS, case for case (i.c:3394).  Its
   ntos sends a fixnum to itos, which checks the radix, and a flonum straight to
   intos, which does not -- so an infinity answers its name whatever the radix,
   and a finite flonum is whatever dntostr makes of it: the decimal text in
   radix 10, po2b_dtoa's digits in 2, 4, 8 and 16, and a refusal anywhere else.
   The bound on an exact radix is 35 rather than 36 BY DESIGN: 'z' is kept back
   for an exponent marker in a future inexact notation, which is why the
   interpreter spells it 10 + 'z' - 'a'.
   A refusal here is domain_error, which prints and leaves.  The interpreter
   raises instead, and a handler can catch it; compiled code has no exception
   machinery, as README.md says of every other error. */
/* THE RADIX ARGUMENT of string->number, checked as the interpreter checks it
   (i.c:3413, ston): absent means ten, and a radix outside 2 to 35 is an error
   rather than a fall back to ten.  35 is its bound, and by design -- 'z' is
   kept for an exponent marker in a future inexact notation, which is why the
   interpreter spells the bound 10 + 'z' - 'a'.
   number->string does not use this: its two copies check at different points,
   because their interpreters do. */
static int radix_arg(obj_t ro)
{
  int radix = is_fixnum(ro) ? (int)fx_val(ro) : 0;
  if (radix < 2 || radix > 10 + 'z' - 'a')
    domain_error("argument is not a valid radix");
  return radix;
}

void *number_to_string(obj_t o, obj_t ro)
{
  char buf[1200];
  int radix = is_fixnum(ro) ? (int)fx_val(ro) : 0;
  /* the type before the radix, which is the order ntos checks in */
  if (!is_fixnum(o) && !is_flonum(o))
    arg_error(o, "a number");
  /* [cco] A FLONUM'S RADIX IS NOT RANGE-CHECKED HERE, and this is one of the
     two places the two copies of this entry differ on purpose: the towerless
     ntos sends a flonum straight to intos (i.c:3397), which has no check of
     its own, so an infinity answers its name whatever the radix and a finite
     one is refused by the formatter rather than by a test.  The tower's ntos
     checks every route but one, and tower/srtm.c follows it. */
  buf[0] = '\0';
  if (is_fixnum(o)) {
    if (radix < 2 || radix > 10 + 'z' - 'a')
      domain_error("argument is not a valid radix");
    fmt_radix_int(buf, fx_val(o), radix);
  } else if (dntostr(buf, sizeof(buf), flo_val(o), radix) == NULL) {
    domain_error("argument is not a valid radix for inexact number");
  }
  return strpay_from_bytes(buf, strlen(buf));
}

/* ------------------------------------------------------------------ */
/* the number parser and string->number                               */

/* string->number (library conversion): integers in the 30-bit
   fixnum range become fixnums, other numeric values become
   flonums (this runtime has no bignums), non-numbers become #f.
   Non-allocating: the result is always an immediate. */
/* The number parser proper, over a NUL-terminated UTF-8 byte string it
   TAKES OWNERSHIP of (it frees s before returning).  Split out of
   string_to_number so the reader's token scanner can reach it without
   first building a string object on the heap. [cco] */
/* Numbers this module holds as native objects, compared by value:
   there are none here, so nothing is eqv? by this route.  $scmrt asks
   on every eqv? of two heap objects (and inside equal?), and the
   tower copy answers for its bignums and fatnums. */
int32_t tower_eqv(obj_t a, obj_t b)
{
  (void)a;
  (void)b;
  return 0;
}

/* ------------------------------------------------------------------ */
/* THE NUMBER PARSER, in the shape n.c gives it.
 *
 * The interpreter's towerless parser is three entries, and so is this one:
 * strtoreal reads the prefixes and decides which of the other two the token
 * belongs to, strtoint reads an exact and strtoflo an inexact (n.c:2090,
 * 2107, 2127).  What decides the route is a set of characters that mark
 * inexact notation IN THIS RADIX -- a dot, an exponent marker, and the
 * letters the infinities and NaNs start with.  Deciding before parsing is
 * what makes the awkward cases fall out rather than need testing for: a
 * leading-dot decimal routes on its dot, "1e2" in radix 16 is the integer
 * 482 because e is a digit there and not a marker, and "0x10" has no marker
 * at all, so it is read as an integer and fails on the x.
 *
 * Two things here are NOT the interpreter's, and both are deliberate.
 * n.c's strtoint is strtol, which swallows C's 0x tag at base 16 and makes
 * (string->number "0x10" 16) the number 16 there; the walk below is this
 * module's own and answers #f, which is what a tower build answers and what
 * Scheme has syntax for.  And strtoflo below refuses a token that C would
 * read and Scheme would not -- inf, nan, infinity -- where n.c's reaches
 * strtod and accepts them.  Neither laxity is reproduced. [cco]
 */

/* The characters that mark inexact notation, by radix; NULL for a radix in
   which no inexact number can be written at all (n.c:2143). */
static const char *num_inex_markers(int radix)
{
  if (radix == 2 || radix == 4 || radix == 8) return ".eEpPiInN";
  if (radix == 10) return ".eEiInN";
  if (radix == 16) return ".pPiInN";
  return NULL;
}

/* The radix and exactness prefixes: one of each kind, in either order, and a
   repeat of either is not a number (R7RS 7.1.1).  Answers where the number
   itself starts -- sign and all, which is what both readers below want --
   or NULL if the prefixes do not parse. */
static const char *num_prefixes(const char *p, int *pradix, int *pexness)
{
  int gotradix = 0, exness = 0;
  while (p[0] == '#') {
    int c = (unsigned char)p[1];
    if (c >= 'A' && c <= 'Z') c = c - 'A' + 'a';
    if (c == 'b' || c == 'o' || c == 'd' || c == 'x') {
      if (gotradix) return NULL;
      gotradix = 1;
      *pradix = (c == 'b') ? 2 : (c == 'o') ? 8 : (c == 'd') ? 10 : 16;
      p += 2;
    } else if (c == 'e' || c == 'i') {
      if (exness) return NULL;
      exness = c;
      p += 2;
    } else {
      return NULL;
    }
  }
  *pexness = exness;
  return p;
}

/* AN EXACT INTEGER, or 0 for a token that is not one.  This is n.c's
   strtoint in this module's terms, and the one difference is the one the
   banner gives: the digits are walked here rather than handed to strtol.
   A value past the fixnum range is a restriction rather than an answer --
   this runtime has no bignums -- and *restricted says so, which is how the
   reader tells a number it cannot hold from text that is not a number. */
static obj_t strtoint(const char *ps, int radix, int32_t *restricted)
{
  const char *p = ps;
  int neg = 0, any = 0, big = 0;
  int64_t v = 0;
  if (*p == '+') p++;
  else if (*p == '-') { neg = 1; p++; }
  for (; *p; p++) {
    int c = (unsigned char)*p, dig;
    if (c >= '0' && c <= '9') dig = c - '0';
    else if (c >= 'a' && c <= 'z') dig = c - 'a' + 10;
    else if (c >= 'A' && c <= 'Z') dig = c - 'A' + 10;
    else return (obj_t)0;
    if (dig >= radix) return (obj_t)0;
    any = 1;
    if (!big) {
      v = v * radix + dig;
      /* v is the magnitude, the sign is in neg, and the fixnum range is not
         symmetric: the least fixnum is one past the greatest */
      if (v > (neg ? 536870912LL : 536870911LL)) big = 1;
    }
  }
  if (!any) return (obj_t)0;
  if (big) {
    if (restricted) *restricted = 1;
    return (obj_t)0;
  }
  return mk_fixnum(neg ? -v : v);
}

/* AN INEXACT, or 0 for a token that is not one: n.c's strtoflo, which is the
   four named spellings and then $dn's read dispatch.
   The shape test before that dispatch is this module's own.  C's strtod
   reads more than Scheme writes -- inf, nan, infinity, and a 0x hexadecimal
   -- so the token has to look like a Scheme decimal before it is handed
   over: an optional sign, then a digit, or a dot and a digit. */
static obj_t strtoflo(const char *ps, int radix)
{
  const char *p = ps;
  const char *end = NULL;
  double d;
  int eno;
  if (strncmp_ci(ps, "+inf.0", 6) == 0 && ps[6] == 0) return mk_flonum(HUGE_VAL);
  if (strncmp_ci(ps, "-inf.0", 6) == 0 && ps[6] == 0) return mk_flonum(-HUGE_VAL);
  if (strncmp_ci(ps, "+nan.0", 6) == 0 && ps[6] == 0) return mk_flonum(HUGE_VAL - HUGE_VAL);
  if (strncmp_ci(ps, "-nan.0", 6) == 0 && ps[6] == 0) return mk_flonum(HUGE_VAL - HUGE_VAL);
  if (*p == '+' || *p == '-') p++;
  if (*p == '.') p++;
  /* [cco] a digit IN THIS RADIX, not a decimal one: a hexadecimal float
     begins with a letter as often as not, and (string->number "ff.0" 16)
     has to read back what (number->string 255.0 16) writes -- R7RS 6.2.7.
     A letter that is not a digit here is still refused, which is what
     keeps inf, nan and C's 0x out. */
  {
    int c0 = (unsigned char)*p, dig0 = -1;
    if (c0 >= '0' && c0 <= '9') dig0 = c0 - '0';
    else if (c0 >= 'a' && c0 <= 'z') dig0 = c0 - 'a' + 10;
    else if (c0 >= 'A' && c0 <= 'Z') dig0 = c0 - 'A' + 10;
    if (dig0 < 0 || dig0 >= radix) return (obj_t)0;
  }
  if (num_inex_markers(radix) == NULL) return (obj_t)0;
  /* errno is saved around the dispatch: text that is not a number is #f
     here and not an error, so nothing of the parse may leak out */
  eno = errno;
  d = strtodn(ps, radix, (char **)&end);
  if (errno != 0 || end == ps || end == NULL || *end != 0) d = 0.0, end = NULL;
  errno = eno;
  if (end == NULL) return (obj_t)0;
  return mk_flonum(d);
}

/* [cco] apply an exactness prefix: #i always, #e only for a whole number in range */
static obj_t apply_exness(obj_t res, int exness)
{
  if (res == (obj_t)0 || exness == 0) return res;
  if (exness == 'i') {
    if (is_fixnum(res)) return mk_flonum((double)fx_val(res));
    return res;
  }
  if (is_flonum(res)) {
    double dd = flo_val(res), tt = trunc(dd);
    if (tt == dd && tt >= -536870912.0 && tt <= 536870911.0)
      return mk_fixnum((int64_t)tt);
    return (obj_t)0;
  }
  return res;
}

/* [cco] *restricted: a number by the syntax whose value cannot be held; result is #f */
obj_t cstring_to_number(char *s, int radix, int32_t *restricted)
{
  const char *ps;                       /* after the prefixes, sign kept */
  const char *inex;
  const char *t;
  int exness = 0;
  obj_t res = (obj_t)0;                 /* #f */
  ps = num_prefixes(s, &radix, &exness);
  if (ps == NULL || *ps == 0) { free(s); return (obj_t)0; }
  /* THE ROUTE, which is strtoreal's (n.c:2143): a token with a marker of
     inexact notation in it is an inexact, one without is an exact, and #i
     or #e says so outright -- except that #e over an inexact spelling is
     still read as one and converted afterwards, which is what apply_exness
     does with it. */
  inex = NULL;
  if (num_inex_markers(radix) != NULL) {
    for (t = ps; *t; t++) if (strchr(num_inex_markers(radix), *t)) { inex = t; break; }
  }
  if (exness == 'i') res = strtoflo(ps, radix);
  else if (inex != NULL) res = strtoflo(ps, radix);
  else res = strtoint(ps, radix, restricted);
  free(s);
  return apply_exness(res, exness);
}
obj_t string_to_number(obj_t o, obj_t ro)
{
  return cstring_to_number(str_num_bytes(o), radix_arg(ro), NULL);
}

/* ------------------------------------------------------------------ */
/* the generic numeric operations                                     */
/*                                                                    */
/* Moved here from scmi.c with the macros that call them: these are    */
/* the operations whose answer depends on what kinds of number exist,  */
/* which is exactly what the two implementations of this module        */
/* disagree about.  The fx and fl families stayed behind, because they */
/* name their own representation, and so did the index operations.     */

#define FIXNUM_MIN (-536870912LL)
#define FIXNUM_MAX (536870911LL)

/* the two boolean immediates, as scmn.mvh tags them */
#define SCM_FALSE ((obj_t)0)
#define SCM_TRUE  ((obj_t)1)

/* the message fragment for a non-number; scmi.c has its own copy as
   MARV data, this one is private to this file */
static const char msg_not_number_here[] = "a number";

/* Every generic slow path converts through here, so this is the one
   place a value that is not a number has to be caught: falling into
   flo_val would reinterpret the bits as a double. */
static double num_f64(obj_t o)
{
  if (is_fixnum(o)) return (double)fx_val(o);
  if (!is_flonum(o)) arg_error(o, msg_not_number_here);
  return flo_val(o);
}

/* the hreserved convention, as scmi.c spells it: the caller has
   reserved the words, the result obj goes to $r[0], and the new $hp
   comes back */
static obj_t *hreserved_block(void *hp, int32_t words)
{
  return (obj_t *)(void *)((unsigned char *)hp
                           - (size_t)words * sizeof(obj_t));
}

static void hreserved_result(void *r, obj_t *w)
{
  ((obj_t *)r)[0] = (obj_t)(uint64_t)(void *)(w + 1);
}

static void *hreserved_wrap(void *r, void *hp, void *pay, obj_t type)
{
  obj_t *w = hreserved_block(hp, 2);
  w[0] = type;
  w[1] = (obj_t)(uintptr_t)pay;
  hreserved_result(r, w);
  return (void *)w;
}

static int fixnum_range(int64_t v)
{
  return v >= FIXNUM_MIN && v <= FIXNUM_MAX;
}

/* the macros trap on a fixnum zero divisor before calling, so a
   zero here would mean the caller bypassed the fast path */
static void zero_divisor(void)
{
  fprintf(stderr, "scmi: zero divisor\n");
  exit(1);
}

obj_t add_slow(obj_t a, obj_t b)
{
  if (is_fixnum(a) && is_fixnum(b)) {
    int64_t z = fx_val(a) + fx_val(b);
    if (fixnum_range(z)) return mk_fixnum(z);
  }
  return mk_flonum(num_f64(a) + num_f64(b));
}

obj_t sub_slow(obj_t a, obj_t b)
{
  if (is_fixnum(a) && is_fixnum(b)) {
    int64_t z = fx_val(a) - fx_val(b);
    if (fixnum_range(z)) return mk_fixnum(z);
  }
  return mk_flonum(num_f64(a) - num_f64(b));
}

obj_t mul_slow(obj_t a, obj_t b)
{
  if (is_fixnum(a) && is_fixnum(b)) {
    int64_t z = fx_val(a) * fx_val(b);
    if (fixnum_range(z)) return mk_fixnum(z);
  }
  return mk_flonum(num_f64(a) * num_f64(b));
}

/* generic / : a fixnum iff the fixnum quotient is exact and in
   range, else a flonum (as Skint's div, minus its fail() call) */
obj_t div_slow(obj_t a, obj_t b)
{
  if (is_fixnum(a) && is_fixnum(b)) {
    int64_t x = fx_val(a), y = fx_val(b), z;
    if (y == 0) zero_divisor();
    z = x / y;
    if (x % y == 0 && fixnum_range(z)) return mk_fixnum(z);
  }
  return mk_flonum(num_f64(a) / num_f64(b));
}

/* truncating quotient (R7RS quotient) */
obj_t quo_slow(obj_t a, obj_t b)
{
  if (is_fixnum(a) && is_fixnum(b)) {
    int64_t x = fx_val(a), y = fx_val(b), z;
    if (y == 0) zero_divisor();
    z = x / y;
    if (fixnum_range(z)) return mk_fixnum(z);
  }
  return mk_flonum(trunc(num_f64(a) / num_f64(b)));
}

/* truncating remainder (R7RS remainder, sign of the dividend) */
obj_t rem_slow(obj_t a, obj_t b)
{
  double x, y;
  if (is_fixnum(a) && is_fixnum(b)) {
    int64_t fx = fx_val(a), fy = fx_val(b);
    if (fy == 0) zero_divisor();
    return mk_fixnum(fx % fy);
  }
  x = num_f64(a); y = num_f64(b);
  /* fmod is exact, which x - trunc(x/y)*y is not once the quotient passes
     2^53.  A zero answer stays positive, as Skint has it. [cco] */
  x = fmod(x, y);
  return mk_flonum(x == 0.0 ? 0.0 : x);
}

/* floored remainder (R7RS modulo, sign of the divisor) */
obj_t mod_slow(obj_t a, obj_t b)
{
  double x, y, z;
  if (is_fixnum(a) && is_fixnum(b)) {
    int64_t fx = fx_val(a), fy = fx_val(b), fz;
    if (fy == 0) zero_divisor();
    fz = fx % fy;
    if (fz != 0 && ((fz < 0) != (fy < 0))) fz += fy;
    return mk_fixnum(fz);
  }
  x = num_f64(a); y = num_f64(b);
  z = fmod(x, y);
  if (z != 0.0 && ((z < 0.0) != (y < 0.0))) z += y;
  return mk_flonum(z == 0.0 ? 0.0 : z);
}

/* floored quotient: the truncating quotient adjusted down when a
   nonzero remainder's sign differs from the divisor's */
obj_t fquo_slow(obj_t a, obj_t b)
{
  if (is_fixnum(a) && is_fixnum(b)) {
    int64_t x = fx_val(a), y = fx_val(b), z;
    if (y == 0) zero_divisor();
    z = x / y;
    if (x % y != 0 && ((x % y < 0) != (y < 0))) z -= 1;
    if (fixnum_range(z)) return mk_fixnum(z);
  }
  return mk_flonum(floor(num_f64(a) / num_f64(b)));
}

obj_t lt_slow(obj_t a, obj_t b)
{
  return num_f64(a) < num_f64(b) ? SCM_TRUE : SCM_FALSE;
}

obj_t gt_slow(obj_t a, obj_t b)
{
  return num_f64(a) > num_f64(b) ? SCM_TRUE : SCM_FALSE;
}

obj_t le_slow(obj_t a, obj_t b)
{
  return num_f64(a) <= num_f64(b) ? SCM_TRUE : SCM_FALSE;
}

obj_t ge_slow(obj_t a, obj_t b)
{
  return num_f64(a) >= num_f64(b) ? SCM_TRUE : SCM_FALSE;
}

/* generic = and /= on numbers */
obj_t eq_slow(obj_t a, obj_t b)
{
  return num_f64(a) == num_f64(b) ? SCM_TRUE : SCM_FALSE;
}

obj_t ne_slow(obj_t a, obj_t b)
{
  return num_f64(a) != num_f64(b) ? SCM_TRUE : SCM_FALSE;
}

obj_t gmin_slow(obj_t a, obj_t b)
{
  /* [cco] a NaN has to win on either side */
  double x = num_f64(a);
  obj_t r = (x <= num_f64(b) || x != x) ? a : b;
  if ((is_flonum(a) || is_flonum(b)) && is_fixnum(r))
    r = mk_flonum((double)fx_val(r));
  return r;
}

obj_t gmax_slow(obj_t a, obj_t b)
{
  double x = num_f64(a);
  obj_t r = (x >= num_f64(b) || x != x) ? a : b;
  if ((is_flonum(a) || is_flonum(b)) && is_fixnum(r))
    r = mk_flonum((double)fx_val(r));
  return r;
}

/* generic abs: fixnum abs (FIXNUM_MIN promotes), flonum abs */
obj_t gabs_slow(obj_t a)
{
  if (is_fixnum(a)) {
    int64_t v = fx_val(a);
    if (v == FIXNUM_MIN) return mk_flonum(536870912.0);
    return mk_fixnum(v < 0 ? -v : v);
  }
  return mk_flonum(fabs(flo_val(a)));
}

/* expt: an exact fixnum power that fits a fixnum stays exact
   (binary exponentiation; |factors| <= 2^29 keeps every partial
   product inside i64, and magnitudes grow monotonically, so the
   range check is exact); anything else goes through C pow and
   is a flonum (no bignums in this runtime) */
obj_t expt_slow(obj_t a, obj_t b)
{
  /* [cco] A negative exponent is exact for a base of 1 or -1 and for no other:
   * anything else is a fraction this runtime cannot hold.  Declining the whole
   * case made (expt -1 -2) answer 1.0 where the value is plainly 1. */
  if (is_fixnum(a) && is_fixnum(b) && fx_val(b) < 0) {
    int64_t base = fx_val(a);
    if (base == 1) return mk_fixnum(1);
    if (base == -1) return mk_fixnum((fx_val(b) & 1) ? -1 : 1);
  }
  if (is_fixnum(a) && is_fixnum(b) && fx_val(b) >= 0) {
    int64_t base = fx_val(a), e = fx_val(b), z = 1;
    /* every factor in play is range-checked before it can be
       multiplied in, so partial products stay within 2^58 and
       never overflow i64; a factor out of fixnum range with
       exponent bits still set means the result is out of range
       too (integer magnitudes never cancel) */
    while (e > 0) {
      if (e & 1) {
        z *= base;
        if (!fixnum_range(z)) return mk_flonum(pow(num_f64(a), num_f64(b)));
      }
      e >>= 1;
      if (e > 0) {
        base *= base;
        if (!fixnum_range(base)) return mk_flonum(pow(num_f64(a), num_f64(b)));
      }
    }
    return mk_fixnum(z);
  }
  return mk_flonum(pow(num_f64(a), num_f64(b)));
}

/* exact: fixnum identity; an integral flonum in fixnum range
   becomes a fixnum, a larger integral flonum stays a flonum
   (its value is still exact below 2^53; this runtime has no
   bignums, and whole-mantissa conversion would be wrong) */
obj_t exact_slow(obj_t a)
{
  if (is_flonum(a)) {
    double d = flo_val(a), t = trunc(d);
    if (t == d && t >= -536870912.0 && t <= 536870911.0)
      return mk_fixnum((int64_t)t);
  }
  return a;
}

/* generic transcendentals (Skint's i.c sin/cos/... instructions):
   the argument is read as a double whatever its tag, the result is
   a flonum */
obj_t sin_slow(obj_t a)  { return mk_flonum(sin(num_f64(a))); }

obj_t cos_slow(obj_t a)  { return mk_flonum(cos(num_f64(a))); }

obj_t tan_slow(obj_t a)  { return mk_flonum(tan(num_f64(a))); }

obj_t asin_slow(obj_t a) { return mk_flonum(asin(num_f64(a))); }

obj_t acos_slow(obj_t a) { return mk_flonum(acos(num_f64(a))); }

obj_t atan_slow(obj_t a) { return mk_flonum(atan(num_f64(a))); }

obj_t exp_slow(obj_t a)  { return mk_flonum(exp(num_f64(a))); }

obj_t log_slow(obj_t a)  { return mk_flonum(log(num_f64(a))); }

obj_t sqrt_slow(obj_t a) { return mk_flonum(sqrt(num_f64(a))); }

obj_t atan2_slow(obj_t a, obj_t b)
{
  return mk_flonum(atan2(num_f64(a), num_f64(b)));
}

obj_t log10_slow(obj_t a) { return mk_flonum(log10(num_f64(a))); }

obj_t sinh_slow(obj_t a) { return mk_flonum(sinh(num_f64(a))); }

obj_t cosh_slow(obj_t a) { return mk_flonum(cosh(num_f64(a))); }

obj_t tanh_slow(obj_t a) { return mk_flonum(tanh(num_f64(a))); }

/* number->string: number and radix (fixnum) objs.  Pre-reserved: 2. */
void *n2s_slow_hreserved(void *r, void *hp, obj_t num, obj_t radix)
{
  return hreserved_wrap(r, hp, number_to_string(num, radix),
                        string_type());
}


/* ------------------------------------------------------------------ */
/* no kinds of its own                                                */
/*                                                                    */
/* This implementation adds no object kind to the runtime: a fixnum    */
/* and a flonum are immediates, and every number a program can hold    */
/* is one or the other.  So nothing is ever this module's to write,    */
/* and the writer that asks is told to carry on as before.             */

int32_t tower_text(obj_t o, char *buf, int32_t cap, int32_t radix)
{
  (void)o; (void)buf; (void)cap; (void)radix;
  return -1;
}

/* A literal of a kind this implementation has none of.  The compiler
   does not emit one for a towerless program, so arriving here means the
   blob and the runtime disagree; say which number it was and leave. */
obj_t literal_number(const char *text, int32_t radix)
{
  (void)radix;
  fprintf(stderr, "scmrt: this build has no number like %s\n", text);
  exit(1);
  return 0;
}

/* Every number this implementation has is an immediate, and the
   immediate parser has already been tried by the time anyone asks: so
   the answer is always no. */
obj_t literal_number_try(const char *text, int32_t radix)
{
  (void)text; (void)radix;
  return 0;
}
