/* tower/srtm.c -- $srtm over the full numeric tower.
 *
 * The compiler takes this file for (include system $tower $srtm), and
 * srt/srtm.c for (include system $srtm).  Both carry the same
 * interface, so the code that calls it is the same either way.
 *
 * It holds the generic numeric operations, the fatnum layer over
 * tower/utower.c, the two native kinds a tower number is wrapped in
 * (bignum and fatnum), and the conversions between numbers and their
 * written form.  The fx and fl families and the index operations stay
 * in $scmi: an index is a fixnum in either world.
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
#include "dn.h"
#endif

/* The tower.  The header is srt/utower.h, a directory up from this
   file, and the two dialects reach it differently: WCPL resolves an
   include against its single library path, where that name sits,
   while a native compiler resolves it beside this file and needs the
   step up spelled out.  Either way it is the same derived header, so
   the cover layer below has all 207 entries rather than a hand-kept
   subset. */
#ifdef __WCPL__
#include "utower.h"
#else
#include "../utower.h"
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


#if !defined(__WCPL__)
#define number_to_string   srtm_number_to_string
#define string_to_number   srtm_string_to_number
/* $dn's, not this module's: a number and its text is one layer down */
#define dnfmtsize          dn_dnfmtsize
#define dntostr            dn_dntostr
#define format_double      dn_format_double
#define fmt_radix_int      dn_fmt_radix_int
#define cstring_to_number  srtm_cstring_to_number
#define tower_eqv          srtm_tower_eqv
#define isqrt_slow_hreserved srtm_isqrt_slow_hreserved
#define isqrtb_slow_hreserved srtm_isqrtb_slow_hreserved
#define ra_number_hreserved srtm_ra_number_hreserved
#define pay_charge         scmrt_pay_charge
#define pay_discharge      scmrt_pay_discharge
#define domain_error       scmrt_domain_error
#define bignum_type        srtm_bignum_type
#define fatnum_type        srtm_fatnum_type
#define add_slow_hreserved srtm_add_slow_hreserved
#define nump_pred          srtm_nump_pred
#define xintp_pred         srtm_xintp_pred
#define exactp_pred        srtm_exactp_pred
#define inxp_pred          srtm_inxp_pred
#define intp_pred          srtm_intp_pred
#define zerop_pred         srtm_zerop_pred
#define posp_pred          srtm_posp_pred
#define negp_pred          srtm_negp_pred
#define cknum_slow         srtm_cknum_slow
#define sub_slow_hreserved srtm_sub_slow_hreserved
#define mul_slow_hreserved srtm_mul_slow_hreserved
#define div_slow_hreserved srtm_div_slow_hreserved
#define quo_slow_hreserved srtm_quo_slow_hreserved
#define rem_slow_hreserved srtm_rem_slow_hreserved
#define mod_slow_hreserved srtm_mod_slow_hreserved
#define fquo_slow_hreserved srtm_fquo_slow_hreserved
#define gmin_slow_hreserved srtm_gmin_slow_hreserved
#define gmax_slow_hreserved srtm_gmax_slow_hreserved
#define expt_slow_hreserved srtm_expt_slow_hreserved
#define exact_slow_hreserved srtm_exact_slow_hreserved
#define inexact_slow_hreserved srtm_inexact_slow_hreserved
#define gabs_slow_hreserved srtm_gabs_slow_hreserved
#define sqrt_slow_hreserved srtm_sqrt_slow_hreserved
#define exp_slow_hreserved srtm_exp_slow_hreserved
#define log_slow_hreserved srtm_log_slow_hreserved
#define sin_slow_hreserved srtm_sin_slow_hreserved
#define cos_slow_hreserved srtm_cos_slow_hreserved
#define tan_slow_hreserved srtm_tan_slow_hreserved
#define asin_slow_hreserved srtm_asin_slow_hreserved
#define acos_slow_hreserved srtm_acos_slow_hreserved
#define atan_slow_hreserved srtm_atan_slow_hreserved
#define atan2_slow_hreserved srtm_atan2_slow_hreserved
#define neg_slow_hreserved  srtm_neg_slow_hreserved
#define trunc_slow_hreserved srtm_trunc_slow_hreserved
#define floor_slow_hreserved srtm_floor_slow_hreserved
#define ceil_slow_hreserved srtm_ceil_slow_hreserved
#define round_slow_hreserved srtm_round_slow_hreserved
#define realp_pred         srtm_realp_pred
#define ratp_pred          srtm_ratp_pred
#define rpart_slow_hreserved srtm_rpart_slow_hreserved
#define ipart_slow_hreserved srtm_ipart_slow_hreserved
#define magn_slow_hreserved srtm_magn_slow_hreserved
#define angl_slow_hreserved srtm_angl_slow_hreserved
#define numer_slow_hreserved srtm_numer_slow_hreserved
#define denom_slow_hreserved srtm_denom_slow_hreserved
#define mkrec_slow_hreserved srtm_mkrec_slow_hreserved
#define mkpol_slow_hreserved srtm_mkpol_slow_hreserved
#define tower_unreserved   srtm_tower_unreserved
#define tower_text         srtm_tower_text
#define literal_number     srtm_literal_number
#define literal_number_try srtm_literal_number_try
#define s2n_hreserved      srtm_s2n_hreserved
#define bnot_slow_hreserved srtm_bnot_slow_hreserved
#define band_slow_hreserved srtm_band_slow_hreserved
#define bior_slow_hreserved srtm_bior_slow_hreserved
#define bxor_slow_hreserved srtm_bxor_slow_hreserved
#define ash_slow_hreserved srtm_ash_slow_hreserved
#define ilen_slow          srtm_ilen_slow
#define bcnt_slow          srtm_bcnt_slow
#define native_obj         scmrt_native_obj
#define rt_is_objptr       scmrt_rt_is_objptr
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
#define str_obj_bytes      scmrt_str_obj_bytes
#define strpay_from_ascii  scmrt_strpay_from_ascii
#define arg_error          scmrt_arg_error
#define string_type        scmrt_string_type
#endif

typedef uint64_t obj_t;

/* both defined below and used by the generic operations above them */
static obj_t tower_compare(ncmp_t c, obj_t x, obj_t y);

/* defined at the end of this file and used by number->string above it.
   Answers the length written, or -1 for what has no text here.  An
   answer of cap or more means that nothing was written and that a
   buffer of that size will do: a number has no longest spelling, so a
   caller with a fixed buffer has to be able to ask again. [cco] */
int32_t tower_text(obj_t o, char *buf, int32_t cap, int32_t radix);

/* the two kinds this module owns, declared here for the same reason */
static int is_bignum(obj_t o);
static int is_fatnum(obj_t o);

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
/* The type descriptor.  Under WCPL it arrives with scmrt.h, which
   is the only declaration there is on that side; natively that
   header is not on the include path, so this copy stands in.  A
   native object's header is the address of one of these, and the
   module that defines a kind defines its own. */
typedef struct cxtype_s {
  const char *tname;
  void (*free)(void *);
} cxtype_t;

/* $scmrt services (renamed by the block above) */
char *str_obj_bytes(obj_t o);
void *strpay_from_ascii(const char *s, size_t n);
void *arg_error(obj_t bad, const char *what);
/* $dn services (renamed by the block above) */
size_t dnfmtsize(int radix);
char *dntostr(char *buf, size_t len, double x, int radix);
void format_double(char *buf, double d);
void fmt_radix_int(char *buf, int64_t v, int radix);
obj_t string_type(void);
void pay_charge(size_t n);
void pay_discharge(size_t n);
void *domain_error(const char *msg);
int32_t rt_is_objptr(obj_t o);
obj_t native_obj(cxtype_t *t, void *payload);
#endif

/* [cco] WHAT THE TOWER INTERPRETER ANSWERS, case for case (opt/i_tower.c:1035).
   Its ntos takes a flonum in radix 10 down the decimal fast path and checks the
   radix on every other route, which is why an infinity in radix 36 is an error
   here where the towerless build answers "+inf.0" -- the two interpreters
   really do differ, and each half of this runtime follows its own.  The bound
   is 35 rather than 36 BY DESIGN: 'z' is kept back for an exponent marker in a
   future inexact notation, hence the interpreter's 10 + 'z' - 'a'.
   The digits themselves come from the tower, which is what wrdn, wrbn and wrfn
   are to the interpreter: $dn answers an infinity's name in any radix and
   po2b_dtoa's digits in 2, 4, 8 and 16, and NULL where an inexact has no
   syntax.  A refusal is domain_error, which prints and leaves. */
/* THE RADIX ARGUMENT of string->number, checked as the interpreter checks it
   (i.c:3413, ston): absent means ten, and a radix outside 2 to 35 is an error
   rather than a fall back to ten.  35 is its bound, and by design -- 'z' is
   kept for an exponent marker in a future inexact notation, which is why the
   interpreter spells the bound 10 + 'z' - 'a'.
   number->string does not use this: its two copies check at different points,
   because their interpreters do. */
static int radix_arg(obj_t ro)
{
  int radix = is_fixnum(ro) ? (int)fx_val(ro) : 10;
  if (radix < 2 || radix > 10 + 'z' - 'a')
    domain_error("argument is not a valid radix");
  return radix;
}

void *number_to_string(obj_t o, obj_t ro)
{
  char buf[1200];
  char *big;
  void *res;
  int32_t n;
  int radix = is_fixnum(ro) ? (int)fx_val(ro) : 10;
  /* the type before the radix, which is the order ntos checks in */
  if (!is_fixnum(o) && !is_flonum(o) && !is_bignum(o) && !is_fatnum(o))
    arg_error(o, "a number");
  /* [cco] THE RADIX IS CHECKED FOR AN INEXACT TOO, which is one of the two
     places the two copies of this entry differ on purpose: the tower's ntos
     takes a flonum in radix ten down the decimal fast path and checks the
     radix on every other route (opt/i_tower.c:1038), so an infinity in radix
     36 is an error here where the towerless copy answers "+inf.0". */
  if (!(is_flonum(o) && radix == 10)
      && (radix < 2 || radix > 10 + 'z' - 'a'))
    domain_error("argument is not a valid radix");
  /* [cco] and the other place: a kind of this module's own is spelled by the
     tower's formatter, as wrbn and wrfn spell one for the interpreter, and a
     kind that formatter refuses has no text in this radix -- an inexact
     complex outside 2, 8, 10 and 16, which is its answer as well */
  n = tower_text(o, buf, (int32_t)sizeof(buf), (int32_t)radix);
  if (n >= (int32_t)sizeof(buf)) {
    big = (char *)malloc((size_t)n);
    if (big == NULL) { fprintf(stderr, "srtm: out of memory\n"); abort(); }
    tower_text(o, big, n, (int32_t)radix);
    res = (void *)strpay_from_ascii(big, strlen(big));
    free(big);
    return res;
  }
  if (n >= 0) return (void *)strpay_from_ascii(buf, strlen(buf));
  if (is_bignum(o) || is_fatnum(o))
    domain_error("argument is not a valid radix for inexact number");
  buf[0] = '\0';
  if (is_fixnum(o)) {
    fmt_radix_int(buf, fx_val(o), radix);
  } else if (dntostr(buf, sizeof(buf), flo_val(o), radix) == NULL) {
    domain_error("argument is not a valid radix for inexact number");
  }
  return (void *)strpay_from_ascii(buf, strlen(buf));
}

/* ------------------------------------------------------------------ */
/* the number parser and string->number                               */

/* string->number (library conversion): integers in the 30-bit
   fixnum range become fixnums, other numeric values become
   flonums (this runtime has no bignums), non-numbers become #f.
   Non-allocating: the result is always an immediate. */
/* THE READER'S PENDING NUMBER.  The token scanner (scmrt's read_ahead)
   answers an immediate, and its Scheme caller reserves nothing around
   the call, so a number that needs the heap cannot be built there.  It
   is parsed here, where the text is, and the parse waits in this slot
   while the scanner answers RA_PENDING -- the character object for
   code point 0, which no token can otherwise produce.  The compiler
   emits the ask at the read_ahead site, after a reserve, and the
   Scheme reader sees the number itself.
   One number waits at a time, which is all the protocol needs: the
   scanner answers once and the ask follows immediately. [cco] */
#define RA_PENDING ((obj_t)9)           /* ($scmn: (0 << 8) | 9) */

/* the stash itself is a fatnum4_t, which arrives with the fatnum
   layer below, and so is where these two are defined */
static void ra_stash_drop(void);
static obj_t tower_parse_token(const char *text, int radix);

/* The number parser proper, over a NUL-terminated UTF-8 byte string it
   TAKES OWNERSHIP of (it frees s before returning).  Split out of
   string_to_number so the reader's token scanner can reach it without
   first building a string object on the heap. [cco] */
obj_t cstring_to_number(char *s, int radix, int32_t *restricted)
{
  const char *start = s;                /* past a radix prefix, sign and all */
  const char *p;
  int neg = 0, any = 0, big = 0;
  int64_t v = 0;
  obj_t res = (obj_t)0;                 /* #f */
  /* [cco] the tower holds every number this syntax can spell, so the
     restriction the towerless copy of this entry reports is never
     reported here. */
  if (restricted) *restricted = 0;
  if (s[0] == '#' && (s[1] == 'b' || s[1] == 'o' || s[1] == 'd' || s[1] == 'x')) {
    radix = (s[1] == 'b') ? 2 : (s[1] == 'o') ? 8 : (s[1] == 'd') ? 10 : 16;
    start = s + 2;
  }
  p = start;
  if (*p == '+') p++;
  else if (*p == '-') { neg = 1; p++; }
  {
    const char *q = p;
    for (; *q; q++) {
      int c = (unsigned char)*q, dig;
      if (c >= '0' && c <= '9') dig = c - '0';
      else if (c >= 'a' && c <= 'z') dig = c - 'a' + 10;
      else if (c >= 'A' && c <= 'Z') dig = c - 'A' + 10;
      else break;
      if (dig >= radix) break;
      any = 1;
      if (!big) {
        v = v * radix + dig;
        /* [cco] v is the magnitude, the sign is in neg, and the fixnum range is not symmetric */
        if (v > (neg ? 536870912LL : 536870911LL)) big = 1;  /* beyond fixnum: the tower's */
      }
    }
    if (any && *q == '\0' && !big) {
      res = mk_fixnum(neg ? -v : v);
      free(s);
      return res;
    }
  }
  /* EVERYTHING ELSE IS THE TOWER'S, which is the whole of R7RS number
     syntax: the exact integers past the fixnum range, the ratios, the
     complexes, the leading-dot decimals, the named infinities -- and
     it refuses the spellings C accepts and Scheme does not, 0x10 and
     inf and nan among them, now that the parse has to reach the end
     of the token.
     The towerless copy of this entry does that work itself, with
     strtod underneath, which here would only get in the way: it
     cannot hold an exact integer past the fixnum range, and the scan
     above has consumed the sign.  The text from `start` carries its
     own sign. */
  res = tower_parse_token(start, radix);
  free(s);
  return res;
}

obj_t string_to_number(obj_t o, obj_t ro)
{
  int radix = radix_arg(ro);
  obj_t res;
  /* this entry answers immediates, so a number the tower kept for the
     reader is no answer here; $s2n is the allocating route and the one
     the compiler emits for string->number.  The body is not wrapped in a
     block of its own: WCPL wants the last statement of a non-void
     function to be an explicit return, and a block ending in one does
     not count. [cco] */
  res = cstring_to_number(str_obj_bytes(o), radix, NULL);
  if (res == RA_PENDING) { ra_stash_drop(); res = (obj_t)0; }   /* #f */
  return res;
}

/* ------------------------------------------------------------------ */
/* the generic numeric operations: the ones whose answer depends on    */
/* what kinds of number exist.  The fx and fl families and the index   */
/* operations name their own representation and stay in $scmi.         */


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
  abort();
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
  return tower_compare(NCMP_LT, a, b);
}

obj_t gt_slow(obj_t a, obj_t b)
{
  return tower_compare(NCMP_GT, a, b);
}

obj_t le_slow(obj_t a, obj_t b)
{
  return tower_compare(NCMP_LE, a, b);
}

obj_t ge_slow(obj_t a, obj_t b)
{
  return tower_compare(NCMP_GE, a, b);
}

/* generic = and /= on numbers */
obj_t eq_slow(obj_t a, obj_t b)
{
  return tower_compare(NCMP_EQ, a, b);
}

obj_t ne_slow(obj_t a, obj_t b)
{
  /* not-equal is the negation of equal, as every tower does it */
  return tower_compare(NCMP_EQ, a, b) == SCM_TRUE ? SCM_FALSE : SCM_TRUE;
}

obj_t gmin_slow(obj_t a, obj_t b)
{
  obj_t r = num_f64(a) <= num_f64(b) ? a : b;
  if ((is_flonum(a) || is_flonum(b)) && is_fixnum(r))
    r = mk_flonum((double)fx_val(r));
  return r;
}

obj_t gmax_slow(obj_t a, obj_t b)
{
  obj_t r = num_f64(a) >= num_f64(b) ? a : b;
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
/* the fatnum layer: a type code and one to four parts, a part being   */
/* a bignum of its own.  The covers are Skint's, from opt/n_tower.c:   */
/* each reaches the generic layer, clears errno so that a libm ERANGE  */
/* is not read downstream as a failure, and reports a domain error     */
/* through the message its result struct carries.                      */
/*                                                                    */
/* fatnum4r_t is that struct: a type, and four parts or the message.   */
/* The caller gives one on its own stack and on success owns whatever  */
/* bignums the parts hold -- hence fnfini, fnfree, and dupfatnum being */
/* a shallow copy.                                                     */


#include <errno.h>
#include <assert.h>

typedef struct fatnum { numt_t t; nump_t p[1]; } fatnum_t;   /* 1..4 parts */
typedef struct fatnum4 { numt_t t; nump_t p[4]; } fatnum4_t;
typedef struct fatnum4r {
  numt_t t;
  union { nump_t p[4]; const char *msg; } u;
} fatnum4r_t;

/* setmsg and fndone come with the covers below, in Skint's own
   words: WCPL refuses an identical macro redefinition where a native
   compiler accepts it, so there is one of each. */
/* two of utower's own spellings, over constants the header exports:
   the cover layer reads a type code the same way the tower does */
#define isint(xt) NUMT_IS_INTNUM(xt)
#define iscomp(nt) (NUMT_COM_R(nt) == NUMT_FLO && NUMT_COM_I(nt) == NUMT_FLO)

/* fatnums as skint objects */

void fnfini(fatnum_t *n)
{
  if (n != NULL) numfini(n->t, n->p);
}
void fnfree(fatnum_t *n)
{
  if (n == NULL) return;
  numfini(n->t, n->p);
  free(n);
}

int fneqn(const fatnum_t *fx, const fatnum_t *fy)
  { int res = gnumeqn(fx->t, fx->p, fy->t, fy->p);
    return (errno = 0), res; }

int fneqv(const fatnum_t *fx, const fatnum_t *fy)
  { int res = gnumeqv(fx->t, fx->p, fy->t, fy->p);
    return (errno = 0), res; }

int fncmpc(const fatnum_t *fx, const fatnum_t *fy, ncmp_t c)
  { int res = gnumcmp(fx->t, fx->p, fy->t, fy->p, c);
    return (errno = 0), res; }

int fnodd(const fatnum_t *fx)
  { int res = gnumodd(fx->t, fx->p);
    return (errno = 0), res; }

int fneven(const fatnum_t *fx)
  { int res = gnumeven(fx->t, fx->p);
    return (errno = 0), res; }

int fnisex(const fatnum_t *fx)
  { int res = gnumexactp(fx->t, fx->p);
    return (errno = 0), res; }

int fnisin(const fatnum_t *fx)
  { int res = gnuminexactp(fx->t, fx->p);
    return (errno = 0), res; }

int fnzero(const fatnum_t *fx)
  { int res = gnumzero(fx->t, fx->p);
    return (errno = 0), res; }

int fnispos(const fatnum_t *fx)
  { int res = gnumpositive(fx->t, fx->p);
    return (errno = 0), res; }

int fnisneg(const fatnum_t *fx)
  { int res = gnumnegative(fx->t, fx->p);
    return (errno = 0), res; }

int fnisint(const fatnum_t *fx)
  { int res = gnumintegerp(fx->t, fx->p);
    return (errno = 0), res; }

int fnisrat(const fatnum_t *fx)
  { int res = gnumrationalp(fx->t, fx->p);
    return (errno = 0), res; }

int fnisreal(const fatnum_t *fx)
  { int res = gnumrealp(fx->t, fx->p);
    return (errno = 0), res; }

int fnisran(const fatnum_t *fx)
  { int res = !NUMT_COM_I(fx->t) && NUMT_RAT_D(fx->t);
    return (errno = 0), res; }

int fniscon(const fatnum_t *fx)
  { int res = iscomp(fx->t);
    return (errno = 0), res; }

int fnisren(const fatnum_t *fx)
  { int res = NUMT_COM_I(fx->t) && !iscomp(fx->t);
    return (errno = 0), res; }

int fnisfin(const fatnum_t *fx)
  { int res = gnumfinitep(fx->t, fx->p);
    return (errno = 0), res; }

int fnisinf(const fatnum_t *fx)
  { int res = gnuminfinitep(fx->t, fx->p);
    return (errno = 0), res; }

int fnisnan(const fatnum_t *fx)
  { int res = gnumnanp(fx->t, fx->p);
    return (errno = 0), res; }

/* the messages are all string literals, so the result struct keeps the pointer,
 * not a copy: it is read after fail() has musttailed into cxi_fail, by which
 * time the frame holding the struct is gone */
#define setmsg(fz, m) (errno = 0, fz->u.msg = (m))
/* Every fn* entry below returns with errno clear. A failure is reported through
 * the message setmsg() leaves in fz, so errno carries nothing the caller needs --
 * and on success it must not leak the ERANGE that libm sets whenever a result is
 * subnormal or infinite. Downstream code that tests errno without zeroing it
 * first would otherwise read an unrelated arithmetic result as its own failure. */
#define fndone(zt) (errno = 0, (zt) != NUMT_NONE)

int fnabs(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumabs(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "abs: domain error");
    fz->t = zt; return fndone(zt); }

int fnneg(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumneg(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "neg: domain error");
    fz->t = zt; return fndone(zt); }

int fntoex(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumtoe(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "exact: domain error");
    fz->t = zt; return fndone(zt); }

int fntoin(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumtoi(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "inexact: domain error");
    fz->t = zt; return fndone(zt); }

int fnfloor(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumfloor(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "floor: domain error");
    fz->t = zt; return fndone(zt); }

int fnceil(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumceil(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "ceiling: domain error");
    fz->t = zt; return fndone(zt); }

int fntrunc(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumtrunc(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "truncate: domain error");
    fz->t = zt; return fndone(zt); }

int fnround(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumround(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "round: domain error");
    fz->t = zt; return fndone(zt); }

int fnnumer(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumnumer(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "numerator: domain error");
    fz->t = zt; return fndone(zt); }

int fndenom(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumdenom(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "denominator: domain error");
    fz->t = zt; return fndone(zt); }

int fnrpart(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumreal(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "real-part: domain error");
    fz->t = zt; return fndone(zt); }

int fnipart(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumimag(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "imag-part: domain error");
    fz->t = zt; return fndone(zt); }

int fnmagn(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnummagn(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "magnitude: domain error");
    fz->t = zt; return fndone(zt); }

int fnangl(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumangl(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "angle: domain error");
    fz->t = zt; return fndone(zt); }

int fnexp(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumexp(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "exp: domain error");
    fz->t = zt; return fndone(zt); }

int fnlog(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumlog(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "log: domain error");
    fz->t = zt; return fndone(zt); }

int fnsin(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumsin(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "sin: domain error");
    fz->t = zt; return fndone(zt); }

int fncos(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumcos(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "cos: domain error");
    fz->t = zt; return fndone(zt); }

int fntan(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumtan(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "tan: domain error");
    fz->t = zt; return fndone(zt); }

int fnasin(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumasin(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "asin: domain error");
    fz->t = zt; return fndone(zt); }

int fnacos(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumacos(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "acos: domain error");
    fz->t = zt; return fndone(zt); }

int fnatan(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumatan(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "atan: domain error");
    fz->t = zt; return fndone(zt); }

int fnsqrt(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = gnumsqrt(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "sqrt: domain error");
    fz->t = zt; return fndone(zt); }

/* utower hands the integer square root back as a quotient and a
   remainder rather than as a returned type (gnumsqrti), so this cover
   is adapted where Skint's is a one-liner over gnumisqrt. */
int fnisqrt(fatnum4r_t *fz, fatnum4r_t *fr, const fatnum_t *fx)
  { numt_t qt = NUMT_NONE, rt = NUMT_NONE;
    gnumsqrti(&qt, fz->u.p, &rt, fr->u.p, fx->t, fx->p);
    if (qt == NUMT_NONE) setmsg(fz, "exact-integer-sqrt: domain error");
    fz->t = qt; fr->t = rt; return fndone(qt); }

int fnmax(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnummax(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "max: domain error");
    fz->t = zt; return fndone(zt); }

int fnmin(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnummin(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "min: domain error");
    fz->t = zt; return fndone(zt); }

int fnadd(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnumadd(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "+: domain error");
    fz->t = zt; return fndone(zt); }

int fnsub(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnumsub(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "-: domain error");
    fz->t = zt; return fndone(zt); }

int fnmul(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnummul(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "*: domain error");
    fz->t = zt; return fndone(zt); }

int fndiv(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnumdiv(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "/: domain error");
    fz->t = zt; return fndone(zt); }

int fngcd(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnumgcd(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "gcd: domain error");
    fz->t = zt; return fndone(zt); }

int fnquo(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnumtquo(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "truncate-quotient: domain error");
    fz->t = zt; return fndone(zt); }

int fnrem(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnumtrem(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "truncate-remainder: domain error");
    fz->t = zt; return fndone(zt); }

int fnmqu(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnumfquo(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "floor-quotient: domain error");
    fz->t = zt; return fndone(zt); }

int fnmlo(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnumfrem(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "floor-remainder: domain error");
    fz->t = zt; return fndone(zt); }

int fnlogn(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnumlogn(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "log: domain error");
    fz->t = zt; return fndone(zt); }

int fnpow(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnumexpt(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "expt: domain error");
    fz->t = zt; return fndone(zt); }

int fnatan2(fatnum4r_t *fz, const fatnum_t *fy, const fatnum_t *fx)
  { numt_t zt = gnumatan2(fz->u.p, fy->t, fy->p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "atan: domain error");
    fz->t = zt; return fndone(zt); }

int fnmkrec(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnummkrec(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "make-rectangular: domain error");
    fz->t = zt; return fndone(zt); }

int fnmkpol(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = gnummkpol(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "make-polar: domain error");
    fz->t = zt; return fndone(zt); }
    
int fnnot(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = NUMT_NONE;
    if (isint(fx->t)) zt = intnot(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "bitwise-not: domain error");
    fz->t = zt; return fndone(zt); }

int fnand(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = NUMT_NONE;
    if (isint(fx->t) && isint(fy->t)) zt = intand(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "bitwise-and: domain error");
    fz->t = zt; return fndone(zt); }

int fnior(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = NUMT_NONE;
    if (isint(fx->t) && isint(fy->t)) zt = intior(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "bitwise-ior: domain error");
    fz->t = zt; return fndone(zt); }

int fnxor(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = NUMT_NONE;
    if (isint(fx->t) && isint(fy->t)) zt = intxor(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "bitwise-xor: domain error");
    fz->t = zt; return fndone(zt); }

int fnash(fatnum4r_t *fz, const fatnum_t *fx, const fatnum_t *fy)
  { numt_t zt = NUMT_NONE;
    if (isint(fx->t) && isint(fy->t)) zt = intash(fz->u.p, fx->t, fx->p, fy->t, fy->p);
    if (zt == NUMT_NONE) setmsg(fz, "arithmetic-shift: domain error");
    fz->t = zt; return fndone(zt); }

int fnlen(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = NUMT_NONE;
    if (isint(fx->t)) zt = intlen(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "integer-length: domain error");
    fz->t = zt; return fndone(zt); }
    
/* utower spells Skint's intbtc intbitc; the cover is the same */
int fnbtc(fatnum4r_t *fz, const fatnum_t *fx)
  { numt_t zt = NUMT_NONE;
    if (isint(fx->t)) zt = intbitc(fz->u.p, fx->t, fx->p);
    if (zt == NUMT_NONE) setmsg(fz, "bit-count: domain error");
    fz->t = zt; return fndone(zt); }


fatnum_t *dupfatnum(fatnum_t *fn) /* shallow copy! */
{
  fatnum_t *r; size_t pc, sz; /* parts count */
  assert(fn); assert(fn->t);
  if ((fn->t & NUMT_SS_MASK) == fn->t) pc = 1; 
  else if ((fn->t & NUMT_DS_MASK) == fn->t) pc = 2; 
  else pc = 4; 
  sz = sizeof(fatnum_t) + sizeof(nump_t)*(pc-1);   
  r = (fatnum_t *)calloc(sz, 1);
  if (r == NULL) { fprintf(stderr, "srtm: out of memory\n"); abort(); }
  memcpy(r, fn, sz);
  return r;
}

/* The 'generic' writer.  Skint calls gnumwrite, which utower no longer
   has -- its print chain was replaced by the size-then-string pair --
   so this one asks for the length, fills a buffer and emits it, which
   is what gnumwrite did inside. */
int wrfn(const fatnum_t *n, int radix, int mode, int prc,
         int (*pf)(int, void*), void *pd)
{
  size_t len;
  char *buf, *s;
  (void)mode; (void)prc;
  if (n == NULL || n->t == NUMT_NONE) return -1;
  len = gnumfmtsize(n->t, n->p, radix);
  if (len == 0) return (errno = 0), -1;
  buf = (char *)malloc(len + 1);
  if (buf == NULL) { fprintf(stderr, "srtm: out of memory\n"); abort(); }
  s = gnumtostr(buf, len, n->t, n->p, radix);
  if (s == NULL) { free(buf); return (errno = 0), -1; }
  for (; *s != 0; ++s) (*pf)((int)(unsigned char)*s, pd);
  free(buf);
  /* formatting a subnormal or infinite component leaves ERANGE behind;
     like every other entry here, this one returns with errno clear */
  return (errno = 0), 0;
}



/* tower version of strtonum4 */
numt_t strtonum4(fatnum4_t *f4, const char *s, char **endp, int radix)
{ 
  int eno = errno; errno = 0;
  f4->t = strtognum(&f4->p[0], s, endp, radix);
  if (errno == ERANGE) errno = 0; /* allow polar-to-inexact casting for now */ 
  if (errno) { numfini(f4->t, &f4->p[0]); f4->t = NUMT_NONE; } else errno = eno;
  return f4->t;
}

/* ------------------------------------------------------------------ */
/* the two kinds of tower object: a two-word wrapper on the heap over  */
/* a payload this module owns.  The handler is installed on the first  */
/* ask, WCPL taking no function pointer in a static initializer.       */
/*                                                                    */
/* Neither payload holds a Scheme reference, so the collector          */
/* finalizes and never traces them.  A fatnum owns its parts and its   */
/* handler releases them through the tower's own numfini, which is how */
/* a lone bignum goes too, as a one-part number.                       */


static cxtype_t cxt_bignum = { "bignum", NULL };
static cxtype_t cxt_fatnum = { "fatnum", NULL };
static int kinds_armed = 0;

/* BNBYTES, which is a macro inside utower.c: the struct, plus the limbs
   above the three it carries inline */
static size_t bignum_bytes(const bignum_t *b)
{
  if (b == NULL) return 0;
  return (b->size > INT64_LIMBS)
         ? sizeof(bignum_t) + (b->size - INT64_LIMBS) * sizeof(limb_t)
         : sizeof(bignum_t);
}

/* how many parts a type code carries: one, two (a ratio) or four */
static size_t fatnum_parts(numt_t t)
{
  if ((t & NUMT_SS_MASK) == t) return 1;
  if ((t & NUMT_DS_MASK) == t) return 2;
  return 4;
}

/* The parts are counted with the block that holds them: a ratio of two
   long integers is a few words here and all of its limbs in the two
   bignums, and a charge that leaves those out never reaches the trigger
   that collects them. [cco] */
static size_t fatnum_bytes(const fatnum_t *f)
{
  size_t n, i;
  numt_t t;
  if (f == NULL) return 0;
  n = sizeof(fatnum_t) + sizeof(nump_t) * (fatnum_parts(f->t) - 1);
  for (i = 0, t = f->t; t != NUMT_NONE; i++, t >>= 2)
    if ((t & NUMT_SS_MASK) == NUMT_BIG) n += bignum_bytes(f->p[i].big);
  return n;
}

static void bignum_payload_free(void *p)
{
  nump_t np;
  if (p == NULL) return;
  pay_discharge(bignum_bytes((bignum_t *)p));
  np.big = (bignum_t *)p;
  numfini(NUMT_BIG, &np);
}

static void fatnum_payload_free(void *p)
{
  fatnum_t *f = (fatnum_t *)p;
  if (f == NULL) return;
  pay_discharge(fatnum_bytes(f));
  numfini(f->t, f->p);
  free(f);
}

static void arm_kinds(void)
{
  if (kinds_armed) return;
  cxt_bignum.free = &bignum_payload_free;
  cxt_fatnum.free = &fatnum_payload_free;
  kinds_armed = 1;
}

/* the tags, as $scmrt:string_type and $scmrt:port_type answer theirs */
obj_t bignum_type(void)
{
  arm_kinds();
  return (obj_t)(uintptr_t)&cxt_bignum;
}

obj_t fatnum_type(void)
{
  arm_kinds();
  return (obj_t)(uintptr_t)&cxt_fatnum;
}

/* a native object's header is its descriptor's address, and cell 0 is
   the payload: Skint's is_native and get_native */
static int is_kind(obj_t o, cxtype_t *t)
{
  if (!rt_is_objptr(o)) return 0;
  return ((obj_t *)(uintptr_t)o)[-1] == (obj_t)(uintptr_t)t;
}

static void *kind_payload(obj_t o)
{
  return (void *)(uintptr_t)((obj_t *)(uintptr_t)o)[0];
}

/* functions rather than macros: WCPL refuses a function-like macro
   whose body takes the address of a static, and a static function is
   what the C compiler inlines anyway */
static int is_bignum(obj_t o) { return is_kind(o, &cxt_bignum); }
static int is_fatnum(obj_t o) { return is_kind(o, &cxt_fatnum); }
static bignum_t *get_bignum(obj_t o) { return (bignum_t *)kind_payload(o); }
static fatnum_t *get_fatnum(obj_t o) { return (fatnum_t *)kind_payload(o); }

/* ------------------------------------------------------------------ */
/* the shared slow path: one helper per arity, taking the cover's      */
/* address, as Skint's tower_binary and tower_unary do.  The caller    */
/* has reserved the two words a wrapper needs and points at the cell   */
/* the result goes to; the new $hp comes back, which is the hreserved  */
/* convention the allocating instructions already use.                 */


/* an operand as a fatnum: the stack buffer is used for the three kinds
   that are not already one */
static fatnum_t *tower_operand(obj_t x, fatnum4_t *buf)
{
  if (is_fixnum(x)) { buf->t = NUMT_FIX; buf->p[0].fix = (long)fx_val(x); return (fatnum_t *)buf; }
  if (is_flonum(x)) { buf->t = NUMT_FLO; buf->p[0].flo = flo_val(x); return (fatnum_t *)buf; }
  if (is_bignum(x)) { buf->t = NUMT_BIG; buf->p[0].big = get_bignum(x); return (fatnum_t *)buf; }
  if (is_fatnum(x)) return get_fatnum(x);
  return NULL;
}

/* the result, wrapped as the kind its type code calls for.  A fixnum or
   a flonum is an immediate and allocates nothing; a bignum's pointer is
   taken over as it stands; anything compound is copied to the heap with
   dupfatnum, whose shallow copy moves the parts' ownership -- which is
   why the stack struct is NOT released afterwards. */
static void *tower_result(void *r, void *hp, fatnum4r_t *z)
{
  /* ifs with a bare return last, rather than a switch or a trailing
     block: WCPL asks that the last statement of a non-void function be
     an explicit return, and reads neither a switch arm nor a block as
     one.  The declarations are hoisted for the same dialect. */
  bignum_t *b;
  fatnum_t *f;
  if (z->t == NUMT_FIX) {
    ((obj_t *)r)[0] = mk_fixnum((int64_t)z->u.p[0].fix);
    return hp;
  }
  if (z->t == NUMT_FLO) {
    ((obj_t *)r)[0] = mk_flonum(z->u.p[0].flo);
    return hp;
  }
  if (z->t == NUMT_BIG) {
    b = z->u.p[0].big;
    pay_charge(bignum_bytes(b));
    return hreserved_wrap(r, hp, (void *)b, bignum_type());
  }
  /* anything compound: dupfatnum's shallow copy moves the parts'
     ownership to the heap one, so the stack struct is abandoned rather
     than released -- as Skint's tower_binary does */
  f = dupfatnum((fatnum_t *)z);
  pay_charge(fatnum_bytes(f));
  return hreserved_wrap(r, hp, (void *)f, fatnum_type());
}

static void *tower_unary(int (*fnop)(fatnum4r_t *, const fatnum_t *),
                         void *r, void *hp, obj_t x)
{
  fatnum4_t xb;
  fatnum4r_t z;
  fatnum_t *fx = tower_operand(x, &xb);
  if (fx == NULL) arg_error(x, msg_not_number_here);
  if (!(*fnop)(&z, fx)) domain_error(z.u.msg);
  return tower_result(r, hp, &z);
}

/* a comparison answers a boolean and allocates nothing, so it keeps the
   plain signature its macro already calls */
/* THE DOUBLE PATH.  An operation on reals where one is inexact has an
   inexact result, so doubles are both right and cheap: one C add,
   against two fatnum4_t buffers, a call through a function pointer
   into the gnum layer and a result struct.  Skint's instructions take
   it first too (opt/i_tower.c, pushadd and its neighbours).
   BOTH operands must be immediates and at least ONE inexact: two
   fixnums belong to the cover, where (+ 536870911 1) is the exact
   536870912 rather than a flonum, and so does anything holding a
   bignum or a fatnum. [cco] */
static int flonum_pair(obj_t a, obj_t b)
{
  if (!(is_fixnum(a) || is_flonum(a))) return 0;
  if (!(is_fixnum(b) || is_flonum(b))) return 0;
  return (is_flonum(a) || is_flonum(b)) ? 1 : 0;
}

static obj_t tower_compare(ncmp_t c, obj_t x, obj_t y)
{
  /* the double path, for the same reason the arithmetic has one */
  if (flonum_pair(x, y)) {
    double dx = num_f64(x), dy = num_f64(y);
    if (c == NCMP_LT) return dx <  dy ? SCM_TRUE : SCM_FALSE;
    if (c == NCMP_GT) return dx >  dy ? SCM_TRUE : SCM_FALSE;
    if (c == NCMP_LE) return dx <= dy ? SCM_TRUE : SCM_FALSE;
    if (c == NCMP_GE) return dx >= dy ? SCM_TRUE : SCM_FALSE;
    if (c == NCMP_EQ) return dx == dy ? SCM_TRUE : SCM_FALSE;
    return dx != dy ? SCM_TRUE : SCM_FALSE;
  }
  fatnum4_t xb, yb;
  fatnum_t *fx = tower_operand(x, &xb);
  fatnum_t *fy = tower_operand(y, &yb);
  int res;
  if (fx == NULL) arg_error(x, msg_not_number_here);
  if (fy == NULL) arg_error(y, msg_not_number_here);
  /* Equality is defined for every number and order only for the real
     ones, so the two take different covers, as in Skint's tower_eq and
     tower_cmp.  gnumcmp answers -1 for a pair it cannot order, and that
     is not a truth value: read as one it made = answer #t for any two
     complex numbers. [cco] */
  if (c == NCMP_EQ) return fneqn(fx, fy) ? SCM_TRUE : SCM_FALSE;
  if (!fnisreal(fx)) arg_error(x, "a real number");
  if (!fnisreal(fy)) arg_error(y, "a real number");
  res = fncmpc(fx, fy, c);
  return res ? SCM_TRUE : SCM_FALSE;
}

static void *tower_binary(int (*fnop)(fatnum4r_t *, const fatnum_t *, const fatnum_t *),
                          void *r, void *hp, obj_t x, obj_t y)
{
  fatnum4_t xb, yb;
  fatnum4r_t z;
  fatnum_t *fx = tower_operand(x, &xb);
  fatnum_t *fy = tower_operand(y, &yb);
  if (fx == NULL) arg_error(x, msg_not_number_here);
  if (fy == NULL) arg_error(y, msg_not_number_here);
  /* dereferenced, which WCPL asks for in a call through a pointer */
  if (!(*fnop)(&z, fx, fy)) domain_error(z.u.msg);
  return tower_result(r, hp, &z);
}

/* ------------------------------------------------------------------ */
/* the generic operations over the tower.  Each keeps its fast paths   */
/* in its macro -- two fixnums, or two reals one of which is inexact   */
/* -- and arrives here for everything else, a fixnum sum that left the */
/* fixnum range included: opt/i_tower.c's add sends an overflow to     */
/* fnadd rather than adding two bignums itself.                        */


void *add_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  if (flonum_pair(a, b)) { ((obj_t *)r)[0] = add_slow(a, b); return hp; }
  return tower_binary(&fnadd, r, hp, a, b);
}

/* ------------------------------------------------------------------ */
/* the written form of a tower number, asked by the fixed runtime's    */
/* writer and by this module's own number->string: a bignum and a      */
/* fatnum are this module's kinds, so it is the one that can spell     */
/* them, through the tower's own formatter.                            */


int32_t tower_text(obj_t o, char *buf, int32_t cap, int32_t radix)
{
  fatnum4_t xb;
  fatnum_t *fx;
  size_t len;
  char *s;
  if (!is_bignum(o) && !is_fatnum(o)) return -1;
  fx = tower_operand(o, &xb);
  if (fx == NULL) return -1;
  len = gnumfmtsize(fx->t, fx->p, (int)radix);
  if (len == 0) { errno = 0; return -1; }
  /* len counts the NUL, so a text that fits answers less than cap and
     one that does not answers cap or more */
  if ((int32_t)len > cap) { errno = 0; return (int32_t)len; }
  s = gnumtostr(buf, len, fx->t, fx->p, (int)radix);
  errno = 0;
  if (s == NULL) return -1;
  /* the tower formats backwards and hands back where the text starts,
     which is not where the buffer does: a caller given a buffer reads
     it from the front, so move it there */
  if (s != buf) memmove(buf, s, strlen(s) + 1);
  return (int32_t)strlen(buf);
}

/* Every one of these is the same one-liner over the shared helper,
   which is what Skint's tower instructions are too: the cover's
   address is the only thing that differs. */

void *sub_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  if (flonum_pair(a, b)) { ((obj_t *)r)[0] = sub_slow(a, b); return hp; }
  return tower_binary(&fnsub, r, hp, a, b);
}

void *mul_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  if (flonum_pair(a, b)) { ((obj_t *)r)[0] = mul_slow(a, b); return hp; }
  return tower_binary(&fnmul, r, hp, a, b);
}

void *div_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  if (flonum_pair(a, b)) { ((obj_t *)r)[0] = div_slow(a, b); return hp; }
  return tower_binary(&fndiv, r, hp, a, b);
}

void *quo_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  if (flonum_pair(a, b)) { ((obj_t *)r)[0] = quo_slow(a, b); return hp; }
  return tower_binary(&fnquo, r, hp, a, b);
}

void *rem_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  if (flonum_pair(a, b)) { ((obj_t *)r)[0] = rem_slow(a, b); return hp; }
  return tower_binary(&fnrem, r, hp, a, b);
}

void *mod_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  if (flonum_pair(a, b)) { ((obj_t *)r)[0] = mod_slow(a, b); return hp; }
  return tower_binary(&fnmlo, r, hp, a, b);
}

void *fquo_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  if (flonum_pair(a, b)) { ((obj_t *)r)[0] = fquo_slow(a, b); return hp; }
  return tower_binary(&fnmqu, r, hp, a, b);
}

void *gmin_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  if (flonum_pair(a, b)) { ((obj_t *)r)[0] = gmin_slow(a, b); return hp; }
  return tower_binary(&fnmin, r, hp, a, b);
}

void *gmax_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  if (flonum_pair(a, b)) { ((obj_t *)r)[0] = gmax_slow(a, b); return hp; }
  return tower_binary(&fnmax, r, hp, a, b);
}

void *expt_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  /* No double path here: the cover decides, and expt is on no hot
     path.  MEASURED, and not what it first looked like: the cover
     and C pow agree, both answering 1.4142135623730951 for (expt 2
     0.5), while SKINT answers 1.414213562373095 -- another
     difference between the tower snapshot amalgamated there and
     tower.c as it stands, like the zero denominator above.  The
     value here is the better-rounded one. [cco] */
  return tower_binary(&fnpow, r, hp, a, b);
}

/* the bitwise operations, for anything the macros' fixnum paths do not
   answer: a bignum operand, a shift that leaves the fixnum range, or an
   argument that is no exact integer, which the cover refuses. [cco] */

void *bnot_slow_hreserved(void *r, void *hp, obj_t a)
{
  return tower_unary(&fnnot, r, hp, a);
}

void *band_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  return tower_binary(&fnand, r, hp, a, b);
}

void *bior_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  return tower_binary(&fnior, r, hp, a, b);
}

void *bxor_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  return tower_binary(&fnxor, r, hp, a, b);
}

void *ash_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  return tower_binary(&fnash, r, hp, a, b);
}

/* a count is always a fixnum, so these two put nothing on the heap and
   their sites reserve nothing */
static obj_t tower_count(int (*fnop)(fatnum4r_t *, const fatnum_t *), obj_t x)
{
  fatnum4_t xb;
  fatnum4r_t z;
  fatnum_t *fx = tower_operand(x, &xb);
  if (fx == NULL) arg_error(x, msg_not_number_here);
  if (!(*fnop)(&z, fx)) domain_error(z.u.msg);
  return mk_fixnum((int64_t)z.u.p[0].fix);
}

obj_t ilen_slow(obj_t a) { return tower_count(&fnlen, a); }

obj_t bcnt_slow(obj_t a) { return tower_count(&fnbtc, a); }

/* two-argument atan.  The operands are (atan y x) in that order,
   which is the order gnumatan2 reads them in, and the order the
   flonum path passed them to C atan2. */

void *atan2_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  return tower_binary(&fnatan2, r, hp, a, b);
}

/* unary negate and truncate: their macros keep the fixnum and flonum
   arms and send everything else here, a non-fixnum not being a flonum
   in this world. */

void *neg_slow_hreserved(void *r, void *hp, obj_t a)
{
  return tower_unary(&fnneg, r, hp, a);
}

void *trunc_slow_hreserved(void *r, void *hp, obj_t a)
{
  return tower_unary(&fntrunc, r, hp, a);
}

/* floor, ceiling and round, for the same reason: the towerless
   compiler emits the FLONUM operation for any non-fixnum, so a ratio
   or a bignum reached f64.floor as a pointer.  A ratio floors to an
   exact integer, which only the cover can answer. */

void *floor_slow_hreserved(void *r, void *hp, obj_t a)
{
  return tower_unary(&fnfloor, r, hp, a);
}

void *ceil_slow_hreserved(void *r, void *hp, obj_t a)
{
  return tower_unary(&fnceil, r, hp, a);
}

void *round_slow_hreserved(void *r, void *hp, obj_t a)
{
  return tower_unary(&fnround, r, hp, a);
}

/* ------------------------------------------------------------------ */
/* the tower's own operations: real?, rational?, the four component    */
/* readers and the two complex constructors.  Without the tower clib   */
/* answers all ten in Scheme, over premises that hold only there --    */
/* every number real, every imaginary part an exact zero, a rational   */
/* iff finite -- and reaches these through a cond-expand instead.      */
/*                                                                    */
/* The fast paths are not optimisations: they settle the EXACTNESS of  */
/* the answer, and they are opt/i_tower.c's, so that (imag-part 2.0)   */
/* is an exact 0, (angle 2) an exact 0 and (angle 2.0) a flonum zero.  */


#define TOWER_PI 3.14159265358979323846

obj_t realp_pred(obj_t x)
{
  if (is_flonum(x) || is_bignum(x)) return SCM_TRUE;
  if (is_fatnum(x)) return fnisreal(get_fatnum(x)) ? SCM_TRUE : SCM_FALSE;
  return SCM_FALSE;    /* real? accepts any object, as Skint's does */
}

obj_t ratp_pred(obj_t x)
{
  double d;
  if (is_bignum(x)) return SCM_TRUE;
  if (is_flonum(x)) {
    d = flo_val(x);
    return (d > -HUGE_VAL && d < HUGE_VAL) ? SCM_TRUE : SCM_FALSE;
  }
  if (is_fatnum(x)) return fnisrat(get_fatnum(x)) ? SCM_TRUE : SCM_FALSE;
  return SCM_FALSE;
}

/* real-part: a real answers itself */
void *rpart_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_fixnum(a) || is_flonum(a) || is_bignum(a)) {
    ((obj_t *)r)[0] = a;
    return hp;
  }
  return tower_unary(&fnrpart, r, hp, a);
}

/* imag-part: a real's is an exact zero, whatever the real's exactness */
void *ipart_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_fixnum(a) || is_flonum(a) || is_bignum(a)) {
    ((obj_t *)r)[0] = mk_fixnum(0);
    return hp;
  }
  return tower_unary(&fnipart, r, hp, a);
}

void *magn_slow_hreserved(void *r, void *hp, obj_t a)
{
  int64_t v;
  /* the least fixnum's magnitude is not a fixnum, so the cover takes it,
     as Skint's instruction and $gneg above have it */
  if (is_fixnum(a) && fx_val(a) != -536870912) {
    v = fx_val(a);
    ((obj_t *)r)[0] = mk_fixnum(v < 0 ? -v : v);
    return hp;
  }
  if (is_flonum(a)) {
    ((obj_t *)r)[0] = mk_flonum(fabs(flo_val(a)));
    return hp;
  }
  return tower_unary(&fnmagn, r, hp, a);
}

/* angle: an exact zero for a non-negative exact argument and a flonum
   pi for a negative one.  A negative flonum zero answers pi too,
   tested with a division rather than signbit, which wcpl's headers do
   not declare. */
void *angl_slow_hreserved(void *r, void *hp, obj_t a)
{
  double x;
  int neg;
  if (is_fixnum(a)) {
    ((obj_t *)r)[0] = fx_val(a) < 0 ? mk_flonum(TOWER_PI) : mk_fixnum(0);
    return hp;
  }
  if (is_flonum(a)) {
    x = flo_val(a);
    neg = (x == 0.0) ? (1.0 / x < 0.0) : (x < 0.0);
    ((obj_t *)r)[0] = mk_flonum(neg ? TOWER_PI : 0.0);
    return hp;
  }
  if (is_bignum(a)) {
    ((obj_t *)r)[0] = bnsign(get_bignum(a)) < 0
                        ? mk_flonum(TOWER_PI) : mk_fixnum(0);
    return hp;
  }
  return tower_unary(&fnangl, r, hp, a);
}

/* an exact integer is its own numerator and has denominator 1; the
   cover refuses a number that is not rational */
void *numer_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_fixnum(a) || is_bignum(a)) { ((obj_t *)r)[0] = a; return hp; }
  return tower_unary(&fnnumer, r, hp, a);
}

void *denom_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_fixnum(a) || is_bignum(a)) {
    ((obj_t *)r)[0] = mk_fixnum(1);
    return hp;
  }
  return tower_unary(&fndenom, r, hp, a);
}

/* make-rectangular and make-polar: an exact zero second argument
   leaves the result on the real axis, where it is the first argument
   itself -- once that is known to be a number at all */
static int is_number_here(obj_t x)
{
  return is_fixnum(x) || is_flonum(x) || is_bignum(x) || is_fatnum(x);
}

void *mkrec_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  if (b == mk_fixnum(0)) {
    if (!is_number_here(a)) arg_error(a, msg_not_number_here);
    ((obj_t *)r)[0] = a;
    return hp;
  }
  return tower_binary(&fnmkrec, r, hp, a, b);
}

void *mkpol_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  if (b == mk_fixnum(0)) {
    if (!is_number_here(a)) arg_error(a, msg_not_number_here);
    ((obj_t *)r)[0] = a;
    return hp;
  }
  return tower_binary(&fnmkpol, r, hp, a, b);
}

/* Reached only if a generic operation was emitted without the heap
   reserve its site owes it (scmi.mvh: the caller has reserved, and no
   collection occurs inside an hreserved callee).  Collecting here is
   not an option: the operands arrive in MARV locals, which the
   collector does not scan, and $env would be stale afterwards.  So
   this says what happened instead of reading a moved object. */

void *tower_unreserved(void *hp)
{
  (void)hp;
  return domain_error("a generic operation was reached without a heap reserve");
}

/* the unary ones, over the unary helper.  sinh, cosh and tanh are not
   here: Skint has no fnsinh, fncosh or fntanh either, so a hyperbolic
   of an exact number converts to a double and goes to libm, which is
   what the flonum path already does. */

void *exact_slow_hreserved(void *r, void *hp, obj_t a)
{
  return tower_unary(&fntoex, r, hp, a);
}

void *gabs_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_flonum(a)) { ((obj_t *)r)[0] = gabs_slow(a); return hp; }
  return tower_unary(&fnabs, r, hp, a);
}

/* Four of the wrappers below may not hand a flonum to libm without looking
   at it first.  A real argument outside the function's real domain has a
   COMPLEX value -- a negative's square root and logarithm, an arc sine or
   arc cosine past one -- and the tower can build it, where libm answers
   NaN.  The exact-argument path never had this problem, because it goes
   through tower_unary; it was only the flonum fast path that took itself
   for a complete answer.  The guards are written so that a NaN argument
   still takes the fast path, which is what gives NaN back: a diverting
   condition has to be definitely true, not merely not-false.  [cco] */
void *sqrt_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_flonum(a) && !(num_f64(a) < 0.0))
    { ((obj_t *)r)[0] = sqrt_slow(a); return hp; }
  return tower_unary(&fnsqrt, r, hp, a);
}

void *exp_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_flonum(a)) { ((obj_t *)r)[0] = exp_slow(a); return hp; }
  return tower_unary(&fnexp, r, hp, a);
}

void *log_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_flonum(a) && !(num_f64(a) < 0.0))
    { ((obj_t *)r)[0] = log_slow(a); return hp; }
  return tower_unary(&fnlog, r, hp, a);
}

void *sin_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_flonum(a)) { ((obj_t *)r)[0] = sin_slow(a); return hp; }
  return tower_unary(&fnsin, r, hp, a);
}

void *cos_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_flonum(a)) { ((obj_t *)r)[0] = cos_slow(a); return hp; }
  return tower_unary(&fncos, r, hp, a);
}

void *tan_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_flonum(a)) { ((obj_t *)r)[0] = tan_slow(a); return hp; }
  return tower_unary(&fntan, r, hp, a);
}

void *asin_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_flonum(a) && !(fabs(num_f64(a)) > 1.0))
    { ((obj_t *)r)[0] = asin_slow(a); return hp; }
  return tower_unary(&fnasin, r, hp, a);
}

void *acos_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_flonum(a) && !(fabs(num_f64(a)) > 1.0))
    { ((obj_t *)r)[0] = acos_slow(a); return hp; }
  return tower_unary(&fnacos, r, hp, a);
}

void *atan_slow_hreserved(void *r, void *hp, obj_t a)
{
  if (is_flonum(a)) { ((obj_t *)r)[0] = atan_slow(a); return hp; }
  return tower_unary(&fnatan, r, hp, a);
}

/* ------------------------------------------------------------------ */
/* the predicates, reached for anything that is not a fixnum.  A       */
/* bignum is answered here rather than through the cover layer, as in  */
/* opt/i_tower.c: zero? is #f for every bignum, a bignum being         */
/* normalised and zero a fixnum.                                       */


obj_t nump_pred(obj_t x)
{
  if (is_flonum(x) || is_bignum(x) || is_fatnum(x)) return SCM_TRUE;
  return SCM_FALSE;
}

obj_t xintp_pred(obj_t x)
{
  if (is_bignum(x)) return SCM_TRUE;
  if (is_fatnum(x)) {
    fatnum_t *f = get_fatnum(x);
    return (fnisint(f) && fnisex(f)) ? SCM_TRUE : SCM_FALSE;
  }
  return SCM_FALSE;
}

obj_t exactp_pred(obj_t x)
{
  if (is_bignum(x)) return SCM_TRUE;
  if (is_fatnum(x)) return fnisex(get_fatnum(x)) ? SCM_TRUE : SCM_FALSE;
  if (is_flonum(x)) return SCM_FALSE;
  arg_error(x, msg_not_number_here);
  return SCM_FALSE;
}

obj_t inxp_pred(obj_t x)
{
  if (is_flonum(x)) return SCM_TRUE;
  if (is_bignum(x)) return SCM_FALSE;
  if (is_fatnum(x)) return fnisin(get_fatnum(x)) ? SCM_TRUE : SCM_FALSE;
  arg_error(x, msg_not_number_here);
  return SCM_FALSE;
}

obj_t intp_pred(obj_t x)
{
  if (is_bignum(x)) return SCM_TRUE;
  if (is_fatnum(x)) return fnisint(get_fatnum(x)) ? SCM_TRUE : SCM_FALSE;
  if (is_flonum(x)) {
    double d = flo_val(x);
    return (d == trunc(d) && d > -HUGE_VAL && d < HUGE_VAL) ? SCM_TRUE : SCM_FALSE;
  }
  return SCM_FALSE;   /* integer? accepts any object, as Skint's does */
}

obj_t zerop_pred(obj_t x)
{
  if (is_flonum(x)) return flo_val(x) == 0.0 ? SCM_TRUE : SCM_FALSE;
  if (is_bignum(x)) return SCM_FALSE;          /* normalised */
  if (is_fatnum(x)) return fnzero(get_fatnum(x)) ? SCM_TRUE : SCM_FALSE;
  arg_error(x, msg_not_number_here);
  return SCM_FALSE;
}

obj_t posp_pred(obj_t x)
{
  if (is_flonum(x)) return flo_val(x) > 0.0 ? SCM_TRUE : SCM_FALSE;
  if (is_bignum(x)) return bnsign(get_bignum(x)) > 0 ? SCM_TRUE : SCM_FALSE;
  if (is_fatnum(x)) return fnispos(get_fatnum(x)) ? SCM_TRUE : SCM_FALSE;
  arg_error(x, msg_not_number_here);
  return SCM_FALSE;
}

obj_t negp_pred(obj_t x)
{
  if (is_flonum(x)) return flo_val(x) < 0.0 ? SCM_TRUE : SCM_FALSE;
  if (is_bignum(x)) return bnsign(get_bignum(x)) < 0 ? SCM_TRUE : SCM_FALSE;
  if (is_fatnum(x)) return fnisneg(get_fatnum(x)) ? SCM_TRUE : SCM_FALSE;
  arg_error(x, msg_not_number_here);
  return SCM_FALSE;
}

/* the number check, for a value that is neither fixnum nor flonum */
void *cknum_slow(obj_t x)
{
  if (is_bignum(x) || is_fatnum(x)) return NULL;
  return arg_error(x, msg_not_number_here);
}

/* ------------------------------------------------------------------ */
/* text into a number: two callers, two homes for the answer.  A       */
/* LITERAL is built in the static area, immortal, so nothing reserves  */
/* and nothing frees it, which is what lets the deserializer ask for   */
/* one with no heap discipline at all.  string->number builds on the   */
/* collectable heap and takes the hreserved route.                     */


/* the parts of a parse, shared by both: the text, the radix, and a
   fatnum4_t the caller owns */
/* A number is the WHOLE token or it is not a number: strtognum stops
   at the first character it cannot use, and with no end pointer to
   check that silently accepted a prefix -- "12abc" parsed as 12 and
   "0x10" as 0, where Scheme answers #f for both.  So the end pointer
   is asked for and the parse rejected unless it reached the NUL. */
/* A ZERO DENOMINATOR IS NO NUMBER: (string->number "1/0") is #f, and
   so are "10/0" and "1e400/3", while a decimal that overflows IS a
   number -- "1e400" is +inf.0.  The parser does not distinguish them:
   it answers an infinity for both and sets ERANGE, which strtonum4
   clears on purpose for the polar conversions.  So the token's own
   text decides here: an overflow in a ratio is the case Scheme
   refuses. [cco] */
static int ra_has_slash(const char *text)
{
  const char *q = text;
  for (; *q != '\0'; q++) if (*q == '/') return 1;
  return 0;
}

static numt_t parse_text(fatnum4_t *f4, const char *text, int32_t radix)
{
  char *ep = NULL;
  numt_t t;
  int eno = errno;
  errno = 0;
  t = strtognum(&f4->p[0], text, &ep, (int)radix);
  f4->t = t;
  if (t != NUMT_NONE
      && ((ep != NULL && *ep != '\0')
          || (errno == ERANGE && ra_has_slash(text)))) {
    numfini(t, &f4->p[0]);
    f4->t = NUMT_NONE;
    t = NUMT_NONE;
  }
  errno = eno;
  return t;
}

obj_t literal_number(const char *text, int32_t radix)
{
  fatnum4_t f4;
  numt_t t = parse_text(&f4, text, radix);
  if (t == NUMT_NONE) {
    fprintf(stderr, "scmrt: this is not a number: %s\n", text);
    exit(1);
  }
  if (t == NUMT_FIX) return mk_fixnum((int64_t)f4.p[0].fix);
  if (t == NUMT_FLO) return mk_flonum(f4.p[0].flo);
  /* NOT charged.  native_obj builds in the static area, so this
     wrapper is immortal and its payload is never finalized: a
     charge here would never be discharged, and the balance would
     drift upward until the payload trigger stopped firing.  The
     literal string payloads in scmrt's deserializer are left
     uncharged for the same reason. */
  if (t == NUMT_BIG) return native_obj(&cxt_bignum, (void *)f4.p[0].big);
  return native_obj(&cxt_fatnum, (void *)dupfatnum((fatnum_t *)&f4));
}

/* string->number: the string object's bytes, parsed, and the answer on
   the heap.  A #f for text that is not a number, as the procedure says. */
/* The reader's pending number: parsed where the text is, kept here
   until the compiled code asks for it with a reserve in hand.  See
   RA_PENDING above for why the scanner cannot build it itself. */

static fatnum4_t ra_stash;
static int ra_stash_full = 0;

static void ra_stash_drop(void)
{
  if (ra_stash_full) {
    numfini(ra_stash.t, &ra_stash.p[0]);
    ra_stash_full = 0;
  }
}

/* The whole of a token, the tower's own parser.  A fixnum or a flonum
   is an immediate and goes back as itself; anything else waits in the
   stash and the caller is told to ask, which is the only way an
   object can come out of an entry that answers immediates. */
static obj_t tower_parse_token(const char *text, int radix)
{
  numt_t t;
  ra_stash_drop();
  t = parse_text(&ra_stash, text, (int32_t)radix);
  if (t == NUMT_NONE) return (obj_t)0;                  /* #f */
  if (t == NUMT_FIX) return mk_fixnum((int64_t)ra_stash.p[0].fix);
  if (t == NUMT_FLO) return mk_flonum(ra_stash.p[0].flo);
  ra_stash_full = 1;
  return RA_PENDING;
}

/* THE INTEGER SQUARE ROOT, in one call where Scheme would need a
   Newton iteration over bignums (opt/i_tower.c reaches the same cover
   through tower_isqrt).  The remainder comes back whether it is
   wanted or not, so the one-result entry releases it.

   The two-result entry writes the remainder into the BOX its caller
   passes, which is Skint's own protocol for this operation (i.c:2231,
   %fxsqrt with a box) and what frexp_into_box does here already.  Two
   objects can land on the heap, so its site reserves four words. */

void *isqrt_slow_hreserved(void *r, void *hp, obj_t a)
{
  fatnum4_t xb;
  fatnum4r_t z, rem;
  fatnum_t *fx = tower_operand(a, &xb);
  if (fx == NULL) arg_error(a, msg_not_number_here);
  if (!fnisqrt(&z, &rem, fx)) domain_error(z.u.msg);
  fnfini((fatnum_t *)&rem);
  return tower_result(r, hp, &z);
}

void *isqrtb_slow_hreserved(void *r, void *hp, obj_t a, obj_t b)
{
  fatnum4_t xb;
  fatnum4r_t z, rem;
  fatnum_t *fx = tower_operand(a, &xb);
  if (fx == NULL) arg_error(a, msg_not_number_here);
  if (!fnisqrt(&z, &rem, fx)) domain_error(z.u.msg);
  /* the box first, so the result cell is written last */
  hp = tower_result((void *)(uintptr_t)b, hp, &rem);
  return tower_result(r, hp, &z);
}

/* Numbers held as native objects, compared BY VALUE, which is what
   eqv? means for two exact numbers that are = (and for two inexact
   ones that are).  $scmrt asks on every eqv? of two heap objects and
   inside equal?, so memv, assv, member and assoc follow.  Skint's own
   iseqv does the same two tests behind OPT_TOWER (n.c:1183). */
int32_t tower_eqv(obj_t a, obj_t b)
{
  if (is_bignum(a) && is_bignum(b))
    return bneq(get_bignum(a), get_bignum(b)) ? 1 : 0;
  if (is_fatnum(a) && is_fatnum(b))
    return fneqv(get_fatnum(a), get_fatnum(b)) ? 1 : 0;
  return 0;
}

/* The reader's pending number, onto the heap.  Answers #f if nothing
   is waiting, which the protocol does not produce but a mistaken call
   would. */
void *ra_number_hreserved(void *r, void *hp)
{
  fatnum4r_t z;
  if (!ra_stash_full) {
    ((obj_t *)r)[0] = SCM_FALSE;
    return hp;
  }
  ra_stash_full = 0;
  z.t = ra_stash.t;
  z.u.p[0] = ra_stash.p[0];
  z.u.p[1] = ra_stash.p[1];
  z.u.p[2] = ra_stash.p[2];
  z.u.p[3] = ra_stash.p[3];
  return tower_result(r, hp, &z);
}

void *s2n_hreserved(void *r, void *hp, obj_t str, obj_t ro)
{
  fatnum4_t f4;
  fatnum4r_t z;
  int radix = radix_arg(ro);
  char *bytes;
  numt_t t;
  bytes = str_obj_bytes(str);
  t = parse_text(&f4, bytes, (int32_t)radix);
  free(bytes);
  if (t == NUMT_NONE) {
    ((obj_t *)r)[0] = SCM_FALSE;
    return hp;
  }
  /* tower_result takes a result struct, and a parse fills a plain one:
     the two have the same shape by construction (n_tower.h says so of
     fatnum_t and fatnum4_t), so the parts move across as they are */
  z.t = f4.t;
  z.u.p[0] = f4.p[0];
  z.u.p[1] = f4.p[1];
  z.u.p[2] = f4.p[2];
  z.u.p[3] = f4.p[3];
  return tower_result(r, hp, &z);
}

/* inexact of anything that is not already a flonum: fntoin, which is
   the cover Skint's ntoin instruction reaches for the same case */
void *inexact_slow_hreserved(void *r, void *hp, obj_t a)
{
  return tower_unary(&fntoin, r, hp, a);
}

/* As literal_number, but a caller that has a fallback gets 0 rather
   than an exit: the reader's token scanner reads `+' and `...' through
   the same path, and those are symbols. */
obj_t literal_number_try(const char *text, int32_t radix)
{
  fatnum4_t f4;
  numt_t t = parse_text(&f4, text, radix);
  if (t == NUMT_NONE) return 0;
  if (t == NUMT_FIX) return mk_fixnum((int64_t)f4.p[0].fix);
  if (t == NUMT_FLO) return mk_flonum(f4.p[0].flo);
  /* NOT charged.  native_obj builds in the static area, so this
     wrapper is immortal and its payload is never finalized: a
     charge here would never be discharged, and the balance would
     drift upward until the payload trigger stopped firing.  The
     literal string payloads in scmrt's deserializer are left
     uncharged for the same reason. */
  if (t == NUMT_BIG) return native_obj(&cxt_bignum, (void *)f4.p[0].big);
  return native_obj(&cxt_fatnum, (void *)dupfatnum((fatnum_t *)&f4));
}
