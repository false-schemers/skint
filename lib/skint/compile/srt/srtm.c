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
#include <float.h>                /* DBL_MANT_DIG, for po2b_dtoa */
#include <errno.h>                /* ERANGE, for po2b_atod */
#include <ctype.h>                /* tolower, for po2b_atod */

#if !defined(__WCPL__)
#define number_to_string   srtm_number_to_string
#define string_to_number   srtm_string_to_number
#define format_double      srtm_format_double
#define cstring_to_number  srtm_cstring_to_number
#define tower_eqv              srtm_tower_eqv
#define tower_text         srtm_tower_text
#define literal_number     srtm_literal_number
#define literal_number_try srtm_literal_number_try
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
#define str_obj_bytes      scmrt_str_obj_bytes
#define strpay_from_ascii  scmrt_strpay_from_ascii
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
char *str_obj_bytes(obj_t o);
void *strpay_from_ascii(const char *s, size_t n);
void *arg_error(obj_t bad, const char *what);
obj_t string_type(void);
void pay_charge(size_t n);
void pay_discharge(size_t n);
#endif

/* convert char to integer for any radix up to 16 */
static int char_to_val(int c, int radix)
{
  int d = -1;
  if (c >= '0' && c <= '9') d = c - '0';
  else if (c >= 'a' && c <= 'f') d = c - 'a' + 10;
  else if (c >= 'A' && c <= 'F') d = c - 'A' + 10;
  return (d >= 0 && d < radix) ? d : -1;
}

/* [cco] the reader half, ported from n.c beside po2b_dtoa: the round trip needs both */
/* convert bin/qua/oct/hex floating-point notation to double
 * bbits: bits per mantissa digit (1=bin, 2=qua, 3=oct, 4=hex)
 * 'e' (ebase = eradix = 1<<bbits) or 'p' (ebase = 2, eradix = 10) */
static double po2b_atod(const char *s, char **endp, int bbits) 
{
  const char *p = s; uint64_t sig = 0; double d;
  int neg, dotpos = -1, ndigits = 0, hxcount = 0, echar; 
  int first_digit_idx = -1, first_digit_val = 0, sticky = 0;
  long pexp = 0; int base = 1 << bbits;

  while (isspace((unsigned char)*p)) ++p;
  neg = (*p == '-');
  if (*p == '-' || *p == '+') ++p;

  /* parse mantissa */
  for (;; ++p) {
    int c = (unsigned char)*p;
    int d = (c == '.' && dotpos < 0) ? -2 : char_to_val(c, base);
    if (d == -1) break; /* not a valid digit */
    if (d == -2) { dotpos = ndigits; continue; }
    if (d != 0 || first_digit_idx >= 0) {
      if (first_digit_idx < 0) {
        first_digit_idx = ndigits;
        first_digit_val = d;
      }
      /* keep as many digits as fits in 60 bits to prevent uint64_t overflow */
      if ((hxcount + 1) * bbits <= 60) {
        sig = (sig << bbits) | (unsigned)d;
        hxcount++;
      } else if (d > 0) {
        sticky = 1;
      }
    }
    ++ndigits;
  }

  if (ndigits == 0) {
    if (endp) *endp = (char *)s;
    errno = EDOM; return 0.0;
  }
  if (dotpos < 0) dotpos = ndigits;

  /* parse exponent */
  echar = tolower((unsigned char)*p);
  if (echar == 'e' || echar == 'p') {
    const char *r = p + 1;
    int pneg = (*r == '-');
    int eradix = (echar == 'p') ? 10 : base;
    if (*r == '-' || *r == '+') r++;
    if (char_to_val(*r, eradix) >= 0) {
      pexp = 0;
      while (1) {
        int d = char_to_val(*r, eradix);
        if (d < 0) break;
        if (pexp < 1000000) pexp = pexp * eradix + d;
        ++r;
      }
      if (pneg) pexp = -pexp;
      p = r;
    }
  }
  if (endp) *endp = (char *)p;

  if (first_digit_idx < 0) { 
    return neg ? -0.0 : 0.0;
  } else {
    int msb_offset = 0;
    int temp_v = first_digit_val;
    int target_bits, shift, round_bit;
    long ldx, exp_msb, binary_pexp;

    /* MSB offset within the first digit (e.g., octal '7' is 2, binary '1' is 0) */
    while (temp_v >>= 1) ++msb_offset;
    /* calculate binary weight */
    binary_pexp = (echar == 'p') ? pexp : pexp * (long)bbits;
    ldx = binary_pexp + (long)(dotpos - 1 - first_digit_idx) * (long)bbits;
    ldx -= (long)(hxcount - 1) * (long)bbits;
    /* binary weight of the MSB */
    exp_msb = ldx + (long)(hxcount - 1) * (long)bbits + msb_offset;

    /* determine precision (IEEE 754 double) */
    if (exp_msb >= (long)DBL_MIN_EXP - 1) {
      target_bits = DBL_MANT_DIG;
    } else {
      target_bits = (int)(exp_msb - (long)(DBL_MIN_EXP - DBL_MANT_DIG - 1));
      if (target_bits < 0) target_bits = 0;
    }

    /* rounding logic (RNE) */
    /* total bits currently in sig: (digits - 1)*bbits + (msb_offset + 1) */
    /* [cco] (int)bbits: WCPL will not assign an unsigned expression to an int */
    shift = ((hxcount - 1) * (int)bbits + msb_offset + 1) - target_bits;
    if (shift > 0) {
      if (shift >= 64) {
        sticky |= (sig != 0);
        sig = 0; round_bit = 0;
      } else {
        sticky |= ((sig & ((UINT64_C(1) << (shift - 1)) - 1)) != 0);
        round_bit = (int)((sig >> (shift - 1)) & 1);
        sig >>= shift;
      }
      if (round_bit && (sticky || (sig & 1))) {
        sig++;
        if (target_bits > 0 && (sig >= (UINT64_C(1) << target_bits))) {
          sig >>= 1; ldx++;
        }
      }
      ldx += shift;
    } else if (shift < 0) {
      sig <<= -shift;
      ldx += shift;
    }

    /* result */
    d = ldexp((double)sig, (int)ldx);
    if (d <= -HUGE_VAL || d >= HUGE_VAL) errno = ERANGE;
    else if (d == 0.0) errno = ERANGE; /* subnormal underflow */
    return neg ? -d : d;
  }
  /* unreachable: both arms of the if above return.  As in port_flags and eq_seen,
   * WCPL wants the last statement of a non-void function to BE a return and does
   * not look inside the if. [cco] */
  return 0.0;
}

/* [cco] ported verbatim from n.c so a power-of-two radix answers what Skint answers */
/* binary (bbits=1) is the worst case for digit count: DBL_MANT_DIG = 53 */
#define GN_DIG_MAX (1 + (DBL_MANT_DIG - 1) + 4)
#define GN_BUFSIZE (DBL_MANT_DIG + GN_DIG_MAX + 32)

static int gn_digit(int x) { return (char)(x < 10 ? ('0' + x) : ('A' + (x - 10))); }

/* render the exponent in a specific radix (2 to 16) */
static char *render_exp(long val, int radix, char *out)
{
  char tmp[64];
  int i = 0, j = 0, neg = 0;
  if (val < 0) { neg = 1; val = -val; }
  do { tmp[i++] = gn_digit((int)(val % (long)radix)); val /= (long)radix; } while (val > 0);
  if (neg) out[j++] = '-';
  while (i > 0) out[j++] = tmp[--i];
  out[j] = '\0';
  return out;
}

static char *po2b_dtoa(double x, char *buf, size_t buflen, int bbits, int echar, int mode, int prc) 
{
  double f, adj;
  int neg, e, rem, i, pos, ndig;
  int base = 1 << bbits;
  int dig[GN_DIG_MAX], last_nz;
  int len_std, len_shift, shift, fixed;
  long bin_exp_at_dot;
  char exp_part[64], val_part[64];


  if (x != x || x >= HUGE_VAL || x <= -HUGE_VAL) return NULL;
  if (x < 0.0 || (x == 0.0 && 1.0/x < 0.0)) { neg = 1; x = -x; } 
  else neg = 0;
  if (x == 0.0) { strcpy(buf, neg ? "-0.0" : "0.0"); return buf; }

  f = frexp(x, &e);

  /* normalize leading digit */
  if (mode == 'a' && bbits == 4) {
    /* special %a-like hex printing */
    if (e < DBL_MIN_EXP) { /* denormal case: l.d. is 0 */
      rem = e - (DBL_MIN_EXP-1); 
    } else { /* normal case: leading digit is 1 */
      rem = 1; 
    }
  } else {
    /* normalize leading digit to be in [1, 2^bbits) */
    rem = e % (int)bbits;
    if (rem <= 0) rem += bbits;
  }

  adj = ldexp(f, rem);
  bin_exp_at_dot = (long)e - rem;
  
  if (mode == 'f') { /* switch to g if out of safe f range */
    long emin = -DBL_MANT_DIG, emax = DBL_MANT_DIG;
    if (bin_exp_at_dot < emin || bin_exp_at_dot > emax) mode = 'g';
  }
  
  /* exp at dot in terms of bbit digits */
  shift = (int)(bin_exp_at_dot / (long)bbits);

  /* NB: leading dig holds 'rem' bits, calc total count */
  ndig = 1 + (DBL_MANT_DIG - rem + bbits - 1) / bbits;

  /* extract digits */
  for (i = 0; i < GN_DIG_MAX; ++i) dig[i] = 0;
  for (i = 0; i < ndig; ++i) {
    int d = (int)adj;
    dig[i] = d;
    adj = ldexp(adj - (double)d, bbits);
  }

  /* optional nearest, ties-to-even rounding */
  if (prc >= 0) {
    int rnd_idx;
    if (mode == 'f') rnd_idx = shift + prc + 1;
    else if (mode == 'e' || mode == 'a') rnd_idx = prc + 1;
    else /* 'g' */ rnd_idx = prc > 0 ? prc : 1;
    /* normal rounding region: rnd_idx inside digit array */
    if (rnd_idx > 0 && rnd_idx < ndig) {
      int round_digit = dig[rnd_idx];
      int half = base >> 1;
      int is_half = (round_digit == half);
      int round_up = 0;
      /* check if the tail is exactly half */
      if (is_half) {
        for (i = rnd_idx+1; i < ndig; ++i) {
          if (dig[i] != 0) { is_half = 0; break; }
        }
      }
      /* decide rounding direction */
      if (round_digit > half) {
        round_up = 1; /* strictly greater than half */
      } else if (is_half) {
        /* ties-to-even: check previous digit */
        if ((dig[rnd_idx-1] & 1) != 0)
          round_up = 1; /* previous digit is odd */
      }
      if (round_up) { /* propagate carry */
        for (i = rnd_idx-1; i >= 0; --i) {
          dig[i]++;
          if (dig[i] < (int)base) break;
          dig[i] = 0;
        }
        if (i < 0) { /* overflow past leading digit */
          dig[0] = 1;
          bin_exp_at_dot += bbits;
          ++shift;
        }
      }
      ndig = rnd_idx;
    } else if (rnd_idx <= 0) { /* tiny magnitude case */
      int half = base >> 1;
      int round_up = 0;
      if (rnd_idx == 0) {
        if (dig[0] > half) {
          round_up = 1;
        } else if (dig[0] == half) {
          for (i = 1; i < ndig; ++i) {
            if (dig[i] != 0) { round_up = 1; break; }
          }
        }
      }
      if (round_up) { 
        /* round up to smallest printable unit */
        dig[0] = 1;
        bin_exp_at_dot = (long)(-prc) * bbits;
        shift = -prc;
        ndig = 1;
      } else {
        /* round down to zero */
        strcpy(buf, neg ? "-0.0" : "0.0");
        return buf;
      }
    }
  }

  /* trim trailing zeroes */
  last_nz = ndig - 1;
  while (last_nz > 0 && dig[last_nz] == 0) --last_nz;

  /* prepare exponent string */
  exp_part[0] = echar;
  if (echar == 'p') {
    /* 'p' format always uses decimal binary exponent */
    sprintf(&exp_part[1], "%ld", bin_exp_at_dot); /* drop + for consistency */
  } else {
    /* 'e' format uses base-radix exponent */
    long base_exp = bin_exp_at_dot / (long)bbits;
    render_exp(base_exp, base, val_part); /* does not print '+' */
    strcpy(&exp_part[1], val_part);
  }

  /* standard form length: "D.FFFF" + exp_part */
  if (last_nz == 0) len_std = 1 + (int)strlen(exp_part);
  else len_std = 1 + 1 + last_nz + (int)strlen(exp_part);
  /* we 'pessimize' len_std to widen the 'fixed' range */
  len_std += (bin_exp_at_dot >= 0) ? 3 : 2; /* as if '+' is there */

  /* shifted form length */
  if (shift >= 0) {
    int digits_before_dot = shift + 1;
    int digits_after_dot = (last_nz > shift) ? (last_nz - shift) : 1;
    len_shift = digits_before_dot + 1 + digits_after_dot;
  } else {
    int abs_shift = -shift;
    len_shift = 2 + (abs_shift - 1) + (last_nz + 1);
  }

  pos = 0;
  if (neg) buf[pos++] = '-';

  if (mode == 'f') fixed = 1;
  else if (mode == 'e' || mode == 'a') fixed = 0;
  else fixed = (len_shift <= len_std);

  if (fixed) {
    if (shift >= 0) {
      for (i = 0; i <= shift || i <= last_nz; i++) {
        buf[pos++] = gn_digit(i < GN_DIG_MAX ? dig[i] : 0);
        if (i == shift) buf[pos++] = '.';
      }
      if (buf[pos-1] == '.') buf[pos++] = '0';
    } else {
      int abs_shift = -shift;
      buf[pos++] = '0'; buf[pos++] = '.';
      for (i = 0; i < abs_shift - 1; i++) buf[pos++] = '0';
      for (i = 0; i <= last_nz; i++) buf[pos++] = gn_digit(dig[i]);
    }
    buf[pos] = '\0';
  } else {
    buf[pos++] = gn_digit(dig[0]);
    if (last_nz > 0) {
      buf[pos++] = '.';
      for (i = 1; i <= last_nz; i++) buf[pos++] = gn_digit(dig[i]);
    }
    buf[pos] = '\0';
    strcat(buf, exp_part);
  }
  return buf;
}

/* Skint-style flonum formatting: the shortest decimal that
   round-trips (found via %.*e at increasing precision), in
   fixed notation when the decimal exponent is in [-4, 15],
   scientific (d[.ddd]e<exp>, no '+', no leading zeros)
   otherwise; integral fixed values get a trailing .0 */
void format_double(char *buf, double d)
{
  char tmp[64], digs[24];
  int prec, e = 0, nd = 0, neg = 0;
  char *p;
  if (d != d) { strcpy(buf, "+nan.0"); return; }
  if (d == HUGE_VAL) { strcpy(buf, "+inf.0"); return; }
  if (d == -HUGE_VAL) { strcpy(buf, "-inf.0"); return; }
  if (d == 0.0) { strcpy(buf, signbit(d) ? "-0.0" : "0.0"); return; }
  if (d < 0) { neg = 1; d = -d; }
  for (prec = 1; prec <= 17; prec++) {
    sprintf(tmp, "%.*e", prec - 1, d);
    if (strtod(tmp, NULL) == d) break;
  }
  /* tmp is like "2.500e+10": collect digits and the exponent */
  p = tmp;
  while (*p && *p != 'e') {
    if (*p >= '0' && *p <= '9') digs[nd++] = *p;
    p++;
  }
  e = atoi(p + 1);
  digs[nd] = '\0';
  p = buf;
  if (neg) *p++ = '-';
  if (e >= -4 && e <= 15) {
    if (e >= 0) {
      int i;
      for (i = 0; i <= e; i++) *p++ = (i < nd) ? digs[i] : '0';
      if (nd > e + 1) {
        *p++ = '.';
        for (i = e + 1; i < nd; i++) *p++ = digs[i];
      } else {
        *p++ = '.'; *p++ = '0';
      }
    } else {
      int i;
      *p++ = '0'; *p++ = '.';
      for (i = 0; i < -e - 1; i++) *p++ = '0';
      for (i = 0; i < nd; i++) *p++ = digs[i];
    }
  } else {
    int i;
    *p++ = digs[0];
    if (nd > 1) {
      *p++ = '.';
      for (i = 1; i < nd; i++) *p++ = digs[i];
    }
    *p++ = 'e';
    if (e < 0) { *p++ = '-'; e = -e; }
    sprintf(p, "%d", e);
    return;
  }
  *p = '\0';
}

static void fmt_radix_int(char *buf, int64_t v, int radix)
{
  char tmp[40];
  uint64_t uv = (v < 0) ? (uint64_t)(-(v + 1)) + 1 : (uint64_t)v;
  int n = 0, i = 0;
  if (uv == 0) tmp[n++] = '0';
  while (uv != 0) {
    uint32_t d = (uint32_t)(uv % (uint64_t)radix);
    tmp[n++] = (char)(d < 10 ? '0' + d : 'a' + (d - 10));
    uv /= (uint64_t)radix;
  }
  if (v < 0) buf[i++] = '-';
  while (n > 0) buf[i++] = tmp[--n];
  buf[i] = '\0';
}

void *number_to_string(obj_t o, obj_t ro)
{
  char buf[1200];
  int radix = 10;
  if (is_fixnum(ro)) {
    int64_t r = fx_val(ro);
    if (r >= 2 && r <= 36) radix = (int)r;
  }
  buf[0] = '\0';
  if (is_fixnum(o)) {
    fmt_radix_int(buf, fx_val(o), radix);
  } else if (is_flonum(o)) {
    double d = flo_val(o);
    /* [cco] every power-of-two radix goes through po2b_dtoa, integral or not */
    int bbits = (radix == 2) ? 1 : (radix == 4) ? 2 : (radix == 8) ? 3 : 4;
    if ((radix == 2 || radix == 4 || radix == 8 || radix == 16)
        && d == d && d < HUGE_VAL && d > -HUGE_VAL) {
      po2b_dtoa(d, buf, sizeof(buf), bbits, (radix == 16) ? 'p' : 'e', 'g', -1);
    } else if (radix != 10 && d == d && d != HUGE_VAL && d != -HUGE_VAL
               && d == trunc(d) && fabs(d) <= 9007199254740992.0) {
      /* [cco] a radix that is neither ten nor a power of two: an inexact is an
         error there, and an integral value still has digits worth printing */
      fmt_radix_int(buf, (int64_t)d, radix);
      strcat(buf, ".0");
    } else {
      format_double(buf, d);
    }
  } else {
    strcpy(buf, "0");
  }
  return (void *)strpay_from_ascii(buf, strlen(buf));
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

/* Case is not significant in Scheme number syntax (R7RS 7.1.1), so the
   radix prefixes and the infinities have to be matched either way.  Neither
   strcasecmp nor _stricmp is available in all three compilers this file is
   built with, and tolower would pull in <ctype.h> for one comparison, so the
   fold is done here.  `lower' must be a lower-case literal. [cco] */
static int num_ci_eq(const char *s, const char *lower)
{
  int i = 0;
  for (; lower[i]; i++) {
    int c = (unsigned char)s[i];
    if (c >= 'A' && c <= 'Z') c = c - 'A' + 'a';
    if (c != (unsigned char)lower[i]) return 0;
  }
  return s[i] == '\0';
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
  const char *p = s;
  const char *ps;                       /* after the prefix, sign kept */
  int neg = 0, any = 0, big = 0;
  int gotradix = 0, exness = 0;          /* the two prefixes, in either order */
  int64_t v = 0;
  uint64_t uv = 0;                      /* the digits, exactly, while one fits */
  int ovf = 0;                          /* ... and whether one still does */
  double d;
  obj_t res = (obj_t)0;                 /* #f */
  /* [cco] 7.1.1: one prefix of each kind, either order; a repeat of either is not a number */
  while (p[0] == '#') {
    int c = (unsigned char)p[1];
    if (c >= 'A' && c <= 'Z') c = c - 'A' + 'a';
    if (c == 'b' || c == 'o' || c == 'd' || c == 'x') {
      if (gotradix) break;                    /* two radix prefixes: not a number */
      gotradix = 1;
      radix = (c == 'b') ? 2 : (c == 'o') ? 8 : (c == 'd') ? 10 : 16;
      p += 2;
    } else if (c == 'e' || c == 'i') {
      if (exness) break;                      /* two exactness prefixes */
      exness = c;
      p += 2;
    } else break;
  }
  /* What strtod and the infinity names below must be shown: the sign is
     part of the number, the prefix is not, and handing strtod the whole
     token made every #d-prefixed decimal -- #d1.5, #d.5, #d1e2 -- come
     back as #f. [cco] */
  ps = p;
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
        if (v > (neg ? 536870912LL : 536870911LL)) big = 1; /* beyond fixnum: double */
      }
      /* 2^59 leaves room for one more digit at any radix up to 16 */
      if (!ovf) {
        if (uv > ((uint64_t)1 << 59)) ovf = 1;
        else uv = uv * (uint64_t)radix + (uint64_t)dig;
      }
    }
    if (any && *q == '\0') {
      if (big) { /* out of fixnum range: a restriction, not a flonum; see README */
        if (restricted) *restricted = 1;
        free(s);
        return (obj_t)0;
      }
      res = mk_fixnum(neg ? -v : v);
      free(s);
      return apply_exness(res, exness);
    }
  }
  /* A leading-dot decimal -- .5, -.5, +.5, .5e2 -- has no digit before
     the integer scan breaks, so `any` stayed 0 and the strtod fallback
     below was skipped and the whole token rejected.  Admit the token
     when it looks like a Scheme decimal: an optional sign (already
     consumed), an optional dot, then a digit.  Testing the shape here
     rather than dropping the guard keeps strtod away from the spellings
     C accepts and Scheme does not, such as inf, nan and infinity. */
  {
    const char *t = p;
    if (*t == '.') t += 1;
    if (*t >= '0' && *t <= '9') any = 1;
  }
  /* C's strtod also reads the hexadecimal form 0x10, which Scheme does
     not: (string->number "0x10") is #f.  The integer scan stops at the
     'x' with a digit already seen, so without this the token would reach
     strtod and come back as 16.0. */
  {
    const char *t = p;
    for (; *t; t += 1) if (*t == 'x' || *t == 'X') { any = 0; break; }
  }
  if (radix == 10 && any) {
    char *end = NULL;
    d = strtod(ps, &end);
    if (end && end != ps && *end == '\0') res = mk_flonum(d);
  }
  /* [cco] the power-of-two radices read back through po2b_atod */
  if ((radix == 2 || radix == 4 || radix == 8 || radix == 16) && any) {
    char *end = NULL;
    int bbits = (radix == 2) ? 1 : (radix == 4) ? 2 : (radix == 8) ? 3 : 4;
    d = po2b_atod(ps, &end, bbits);
    if (end && end != ps && *end == '\0') res = mk_flonum(d);
  }
  if (num_ci_eq(ps, "+inf.0")) res = mk_flonum(HUGE_VAL);
  else if (num_ci_eq(ps, "-inf.0")) res = mk_flonum(-HUGE_VAL);
  else if (num_ci_eq(ps, "+nan.0") || num_ci_eq(ps, "-nan.0")) res = mk_flonum(HUGE_VAL - HUGE_VAL);
  free(s);
  return apply_exness(res, exness);
}

obj_t string_to_number(obj_t o, obj_t ro)
{
  int radix = 10;
  if (is_fixnum(ro)) {
    int64_t r = fx_val(ro);
    if (r >= 2 && r <= 36) radix = (int)r;
  }
  return cstring_to_number(str_obj_bytes(o), radix, NULL);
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
  return mk_flonum(x - trunc(x / y) * y);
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
  z = x - trunc(x / y) * y;
  if (z != 0.0 && ((z < 0.0) != (y < 0.0))) z += y;
  return mk_flonum(z);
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
