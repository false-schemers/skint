/* utower.c -- the numerical tower $srtm is built on.
 *
 * The shipping half of the utower project's tower.c, taken whole: the
 * bignum layer (bn*), the generic number layer over it (gnum*), and
 * the conversions between numbers and their written form.  The other
 * half of that file is its own test harness, which does not come here;
 * the two concatenated reproduce tower.c byte for byte, which is how
 * this copy is checked against the original.
 *
 * It is an adapter of the tower build and of that build only: a
 * program compiled without the full numeric tower never includes
 * $tower $utower and never links this file.  Nothing in MARV code
 * calls it -- srt/tower/srtm.c does, in C -- so its interface
 * (utower.mvh) declares nothing and exists to make MARV discover this
 * adapter beside it.
 *
 * Do not edit this copy: it is derived.  The original is the utower
 * project, and the identity check is what keeps the two in step.
 *
 * ONE EXCEPTION, and the identity check has to allow for it: the
 * three fixnum-range defines below carry the HOST's values and not
 * the original's, which is what Skint's own amalgamation arranges by
 * dropping them and letting n.h supply them.  See the note there.
 * [cco]
 */

#if defined(__WCPL__)
#pragma module "utower"
#endif

/* R7RS numerical tower implementation -- avp, esl */

#include <stdlib.h>
#include <stdint.h>
#include <stdio.h>
#include <assert.h>
#include <string.h>
#include <errno.h>
#include <limits.h>
#include <ctype.h>
#include <float.h>
#include <math.h>

#ifndef __WCPL__
#if (FLT_RADIX != 2)
#error "too bad: nonbinary floating point"
#endif
#endif

/* Private names, so that no conditional is needed: WCPL's math.h defines
 * none of these, and defining M_PI outright would clash where libm does. */
#define TW_PI       3.141592653589793238462643383279502884
#define TW_PI_2     1.570796326794896619231321691639751442
#define TW_PI_4     0.785398163397448309615660845819875721
#define TW_LN2      0.693147180559945309417232121458176568
#define TW_PI_LN10  1.36437635384184134748578362543135577
/* ---------------------------------------------------------------- */
/* C math support                                                   */
/*                                                                  */
/* This was tower.h until WCPL asked for it here: to WCPL a .h file  */
/* is a module interface, looked up on the library path, and it      */
/* refuses function definitions in one.  The tower is one            */
/* translation unit anyway. [cco]                                    */
/* ---------------------------------------------------------------- */

/* The compiler-probing this file used to do is gone: WCPL reads only
 * #ifdef __WCPL__, so every shim here is defined outright under a name of
 * its own.  tw_hypot and tw_log1p are not in WCPL's math.h at all; tw_copysign and
 * signbit are, but having our own costs five lines and no conditionals. */

static double tw_copysign(double x, double y)
{
  if (y < 0.0) return -fabs(x);
  if (y > 0.0) return fabs(x);
  return (1.0/y < 0.0) ? -fabs(x) : fabs(x);
}

/* z is zero, but is it negative zero? */
static int tw_zeroneg(double z) { return 1.0 / z < 0.0; }

static double tw_log1p(double x)
{
  volatile double u;
  if (x == 0.0) return x;
  u = 1.0 + x;
  if (u == 1.0) return x;
  return log(u) * (x / (u - 1.0));
}

static double tw_hypot(double a, double b)
{
  double aa = fabs(a), bb = fabs(b), t;
  if (aa == HUGE_VAL || bb == HUGE_VAL) return HUGE_VAL;
  if (aa != aa || bb == 0.0) return aa;
  if (aa == 0.0) return bb;
  if (aa < bb) { t = aa; aa = bb; bb = t; }
  t = bb / aa;
  return aa * sqrt(1.0 + t*t);
}

/* IEEE 754 minimum/maximum: a NaN argument wins, and -0.0 beats +0.0 */
static double tw_fmin(double x, double y)
{
  return (x != x) ? x * 1.0 : (y != y) ? y * 1.0 :
         (x < y)  ? x : (y < x)  ? y :
         (x != 0.0) ? x :
         (tw_zeroneg(x) || tw_zeroneg(y)) ? -0.0 : 0.0;
  /*NOTREACHED*/ return 0.0;
}

static double tw_fmax(double x, double y)
{
  return (x != x) ? x * 1.0 : (y != y) ? y * 1.0 :
         (x > y)  ? x : (y > x)  ? y :
         (x != 0.0) ? x :
         (tw_zeroneg(x) && tw_zeroneg(y)) ? -0.0 : 0.0;
  /*NOTREACHED*/ return 0.0;
}

/* cmath_cdiv: z/w by Smith's algorithm.  Not an optimisation: the naive
 * formula squares the divisor, so a pair like 1e200+1e200i would divide
 * to a NaN where the answer is an ordinary number. */
void cmath_cdiv(double rx, double ix, double ry, double iy, double *prz, double *piz)
{
  double ar, ai, den, t;
  if (fabs(ry) >= fabs(iy)) {
    t = iy / ry;
    /* pure-real divisor: z / ry */
    if (t == 0.0) { *prz = rx / ry; *piz = ix / ry; return; }
    den = ry + iy * t; ar = rx + ix * t; ai = ix - rx * t;
  } else {
    t = ry / iy;
    /* pure-imag divisor: z/(i*iy) = (ix - i*rx)/iy */
    if (t == 0.0) { *prz = ix / iy; *piz = -rx / iy; return; }
    den = iy + ry * t; ar = rx * t + ix; ai = ix * t - rx;
  }
  *prz = ar / den;
  *piz = ai / den;
}

/* tw_asinh, stable for all magnitudes */
static double tw_asinh(double x) 
{
  double ax = fabs(x), r;
  if (ax == 0.0) return x;
  if (ax > 1.0e154) {
    r = log(ax) + TW_LN2;
  } else if (ax > 1.0) {
    /* Correct identity: log(x) + log(1 + sqrt(1 + 1/x^2)) */
    r = log(ax) + tw_log1p(sqrt(1.0 + 1.0/(ax*ax)));
  } else {
    r = tw_log1p(ax + (ax*ax)/(1.0 + sqrt(1.0 + ax*ax)));
  }
  return tw_copysign(r, x);
}

/* tw_sinhcosh: handles large arguments to avoid inf*0 = NaN */
static void tw_sinhcosh(double x, double *sh, double *ch) 
{
  double ax = fabs(x);
  if (ax != ax) { *sh = *ch = x + x; return; } /* NaN */
  if (ax < 0.25) {
    /* truncation after x^10/11! is < 1e-17 relative for |x| < 0.25. */
    double x2 = x*x;
    *sh = x * (1.0 + x2*(1.0/6.0
             + x2*(1.0/120.0
             + x2*(1.0/5040.0
             + x2*(1.0/362880.0
             + x2*(1.0/39916800.0))))));
    *ch = sqrt(1.0 + (*sh)*(*sh)); /* accurate: result is ~1 */
    return;
  }
  if (ax < 22.0) { /* cancellation now costs <2 bits */
    double e = exp(ax), r = 1.0/e;
    *sh = (x < 0.0 ? -0.5 : 0.5) * (e - r);
    *ch = 0.5 * (e + r);
    return;
  }
  /* e^-ax < e^-44 < eps/2: sinh == cosh == e^ax/2 to full precision.
     Compute as exp(ax - ln2) so we only overflow when the result really does. */
  { double t = exp(ax - TW_LN2);
    *ch = t;
    *sh = (x < 0.0) ? -t : t; }
}

/* cmath_exp: exp(rx + i*ix) = e^rx (cos ix + i sin ix) */
void cmath_exp(double rx, double ix, double *prz, double *piz)
{
  double er;
  if (ix == 0.0) { *prz = exp(rx); *piz = ix; return; }
  er = exp(rx);
  *prz = er * cos(ix);
  *piz = er * sin(ix);
}

/* cmath_log: ln|z| + i*arg(z), principal branch */
void cmath_log(double rx, double ix, double *prz, double *piz)
{
  *prz = log(tw_hypot(rx, ix));
  *piz = atan2(ix, rx);
}

/* cmath_sqrt: principal sqrt, Re >= 0 (Numerical Recipes 5.4) */
void cmath_sqrt(double rx, double ix, double *prz, double *piz) 
{
  double m, re, im;
  int ix_neg = (ix < 0.0) || (ix == 0.0 && 1.0/ix < 0.0);
  int rx_neg = (rx < 0.0) || (rx == 0.0 && 1.0/rx < 0.0);
  m = tw_hypot(rx, ix);
  if (!rx_neg) {
    re = sqrt((m + rx) * 0.5);
    im = (re == 0.0) ? (ix_neg ? -0.0 : 0.0) : ix / (2.0 * re);
  } else {
    im = sqrt((m - rx) * 0.5);
    if (ix_neg) im = -im;
    re = (im == 0.0) ? 0.0 : ix / (2.0 * im);
  }
  *prz = re;
  *piz = im;
}

/* cmath_sin: sin(rx+ix) = sin(rx)cosh(ix) + i*cos(rx)sinh(ix) */
void cmath_sin(double rx, double ix, double *prz, double *piz) 
{
  double sh, ch, srx = sin(rx), crx = cos(rx);
  tw_sinhcosh(ix, &sh, &ch);
  *prz = srx * ch;
  *piz = crx * sh;
}

/* cmath_cos: cos(rx+ix) = cos(rx)cosh(ix) - i*sin(rx)sinh(ix) */
void cmath_cos(double rx, double ix, double *prz, double *piz) 
{
  double sh, ch, srx = sin(rx), crx = cos(rx);
  tw_sinhcosh(ix, &sh, &ch);
  *prz = crx * ch;
  *piz = -(srx * sh);
}

/* cmath_tan: sin(z)/cos(z) written out.  The large-imaginary case is not
 * an optimisation: tan tends to +-i there, and the formula below would
 * answer a NaN because cosh overflows while the answer stays finite. */
void cmath_tan(double rx, double ix, double *prz, double *piz)
{
  double cos_rx, sinh_ix, cosh_ix, d;
  if (fabs(ix) > 20.0) { *prz = 0.0; *piz = (ix > 0.0) ? 1.0 : -1.0; return; }
  cos_rx = cos(rx);
  tw_sinhcosh(ix, &sinh_ix, &cosh_ix);
  d = cos_rx*cos_rx + sinh_ix*sinh_ix;
  *prz = (sin(rx)*cos_rx)/d;
  *piz = (sinh_ix*cosh_ix)/d;
}

/* cmath_asin: -i*log(iz + sqrt(1-z^2)), principal branch */
void cmath_asin(double rx, double ix, double *prz, double *piz) 
{
  double ar, ai, br, bi, den, arg;
  cmath_sqrt(1.0 - rx, -ix, &ar, &ai);
  cmath_sqrt(1.0 + rx, ix, &br, &bi);
  den = ar*br - ai*bi;
  arg = ar*bi - ai*br;
  *prz = atan2(rx, den);
  *piz = tw_asinh(arg);
}

/* cmath_acos: pi/2 - asin(z), principal branch */
void cmath_acos(double rx, double ix, double *prz, double *piz) 
{
  double tr, ti;
  cmath_asin(rx, ix, &tr, &ti);
  *prz = TW_PI_2 - tr;
  *piz = -ti;
}

/* cmath_atan: atan(z) = log((1 + iz)/(1 - iz)) / 2i.  Checked against the
 * Kahan-stable form this replaces over fourteen points, including the
 * branch cut at 2i and the extremes 1e-8 and 1e8: the two agree to 6e-17,
 * well inside the 1e-10 the tests ask for. */
void cmath_atan(double rx, double ix, double *pre, double *pim)
{
  double qr, qi, lr, li;
  cmath_cdiv(1.0 - ix, rx, 1.0 + ix, -rx, &qr, &qi);
  cmath_log(qr, qi, &lr, &li);
  /* On the cut the quotient is a negative real whose imaginary part is a
   * signed zero, and the sign that comes out of the division is not the
   * one arg wants, so the real part takes its sign from rx instead. */
  *pre = (qi == 0.0 && qr < 0.0) ? tw_copysign(TW_PI_2, rx) : 0.5 * li;
  *pim = -0.5 * lr;
}


/* cmath_pow: z^w = exp(w ln z), with short cuts for the real exponents
 * where that would be needlessly inaccurate. */
void cmath_pow(double rx, double ix, double ry, double iy, double *prz, double *piz)
{
  double lr, li, pr, pi;
  if (iy == 0.0) {
    if (ry == 0.0) { *prz = 1.0; *piz = 0.0; return; }
    if (ry == 0.5) { cmath_sqrt(rx, ix, prz, piz); return; }
    if (ry == 1.0) { *prz = rx; *piz = ix; return; }
    if (ry == -1.0) { cmath_cdiv(1.0, 0.0, rx, ix, prz, piz); return; }
  }
  cmath_log(rx, ix, &lr, &li);
  pr = ry*lr - iy*li;
  pi = ry*li + iy*lr;
  cmath_exp(pr, pi, prz, piz);
}


/* convert char to integer for any radix up to 16 */
static int char_to_val(int c, unsigned radix) 
{
  int d = -1;
  if (c >= '0' && c <= '9') d = c - '0';
  else if (c >= 'a' && c <= 'f') d = c - 'a' + 10;
  else if (c >= 'A' && c <= 'F') d = c - 'A' + 10;
  return (d >= 0 && (unsigned)d < radix) ? d : -1;
}

/* R7RS reads an inexact number in radix 10 only, so this is strtod. */
double dec_strtod(const char *str, char **ep)
{
  return strtod(str, ep);
}

int gn_digit(int x) { return (char)(x < 10 ? ('0' + x) : ('A' + (x - 10))); }

/* [cco] The C11 name for this is DBL_DECIMAL_DIG, and n.h guards that name for
   the interpreter -- but WCPL REQUIRES EVERY #if CONDITION TO MENTION __WCPL__,
   so a bare #ifndef is a compile error on the wasm target.  The value is spelled
   out under a name of this file's own instead: 17 is the answer for binary64,
   which is the only format the po2b pair below is written for. */
#define DN_DECIMAL_DIG 17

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


/* in normal form, only integers out of fixnum range are represented as bignums */

/* THE HOST DECIDES THIS RANGE, and these three lines are the one
 * place where this derived copy differs from the utower original.
 * tower.c carries the project's own development values, a 24-bit
 * fixnum; Skint's amalgamation (opt/n_tower.c) drops the three lines
 * altogether so that n.h's values stand -- FIXNUM_WIDTH 30 and the
 * 30-bit range -- and uses FIXNUM_WIDTH forty times without defining
 * it.  The compiled runtime's fixnum is that same 30-bit one (see
 * FIXNUM_MIN in srtm.c and *ds-fx-least* in the compiler), so the
 * host's values are written in here rather than left to differ.
 *
 * With the original's 24 bits the tower normalised to the wrong
 * boundary: every integer between 2^23 and 2^29 stayed a heap bignum
 * where Skint has a fixnum, so (fixnum? (- 536870912 1)) answered #f
 * against Skint's #t, and a vector index in that band arrived at an
 * index operation as a bignum.  It also sets BIGNUM_MAX_BITS below,
 * which is FIXNUM_MAX. [cco]
 */
#define FIXNUM_WIDTH 30
#define FIXNUM_MIN (-536870912)
#define FIXNUM_MAX 536870911

/* bignum version 0.6.0rc4 $Id: bnversion.c 382 2009-08-15 16:57:45Z avp $ */

/* esl** to simplify calculations, we limit the size of bignums to FIXNUM_MAX;
 * for 30-bit fixnums, it is ~64MB, which is well in the degrading usability
 * territory, outside of very special tasks. Having FIXNUM_MAX as the
 * limit allows us not to deal with bignum exponents in expt */
#define BIGNUM_MAX_BITS FIXNUM_MAX

/* esl** invariants and naming conventions
 * internal procedures not returning bignums directly are named bnx_foo
 * internal procedures always returning fresh new bignums are named bny_foo
 * internal procedures returning new bignums or bn0 are named bnz_foo
 * public interface procedures named bnfoo return bn0, bn1, or shared bignums
 * all returned bignums are owned by the caller and should be bnfree()d */

/* pick 32-bit unsigned type for bignum 'limbs' */
#define LIMB_BITS 32
#define LIMB_MAX UINT32_MAX

typedef uint32_t limb_t;
typedef int32_t slimb_t;

/* pick 64-bit unsigned type for 2-limb math */
#define LIMBLIMB_BITS 64
#define LIMBLIMB_MAX UINT64_MAX
typedef uint64_t limblimb_t;

/* types for platform-independent long its */
#define LONGT_MAX INT64_MAX
typedef int64_t long_t;
#define ULONGT_MAX UINT64_MAX
typedef uint64_t ulong_t;

/* allocator:
 *  if ptr == NULL then get fresh memory (size > 0 in this case)
 *  if size == 0 then free ptr
 *  otherwise reajust memory (possibly copying it) */
static void *bnrealloc(void *ptr, size_t size);

/* special values for dupcount */
enum { 
  DUP_FRESH = 0,
  DUP_STATIC = -1,
  DUP_AUTO = -2
};

/* Enough limbs for any int64_t, plus one for the sign slot, which is
 * 1+(sizeof(int64_t)+sizeof(slimb_t)-1)/sizeof(limb_t).  Spelled as a
 * literal because WCPL does not fold a sizeof expression in an array
 * dimension, and a struct holding one then stops matching itself: the
 * declaration and the definition of a function returning one were
 * reported as different types.  The check below catches a wrong literal on
 * gcc and MSVC; WCPL accepts a negative dimension and so cannot. */
#define INT64_LIMBS 3
typedef char int64_limbs_is_right[
  (INT64_LIMBS == 1+(sizeof(int64_t)+sizeof(slimb_t)-1)/sizeof(limb_t)) ? 1 : -1];

/* The bignum type.  The trailing array is declared with room for any
 * int64_t so that a short bignum can be built on the C stack as an
 * ordinary bignum_t -- bnx_makell does exactly that, and the result is
 * passed to anything taking a bignum_t * without a cast.  There is no
 * second struct, so nothing here for type-based aliasing to act on.
 *
 * A heap bignum is allocated with more limbs than this when it needs them,
 * and never with fewer; see BNBYTES.
 *
 * bignumll_t is the same type under another name, and nothing but a note
 * to the reader: a bignum declared with it is an object built where it
 * stands, so it is never passed to bnfree and never resized, where one
 * held as a bignum_t * came from NEWBN and is owned. */
typedef struct bignum {
  size_t  size;
  int     dupcount;
  int     isneg;
  limb_t  limb[INT64_LIMBS];
} bignum_t;
typedef struct bignum bignumll_t; /* wcpl takes no second declarator */

/* operations on limbs */
#define HILO(h,l) ((((limblimb_t)(h)) << LIMB_BITS)|(l))
#define HI_LIMB(w) ((limb_t)((w) >> LIMB_BITS))
#define LO_LIMB(w) ((limb_t)(w))
/* &(x)[0] rather than x: WCPL does not decay an array to a pointer on its
 * own, and these are handed struct member arrays as often as pointers. */
#define ZERO_LIMBS(d,c) (memset(&(d)[0], 0, (c) * sizeof(limb_t)))
#define COPY_LIMBS(d,s,c) (memcpy(&(d)[0], &(s)[0], (c) * sizeof(limb_t)))

/* The bytes a bignum of S limbs needs: the whole struct, and the limbs
 * beyond the ones it declares.  Never less than the struct, even for a
 * single limb.  Sizing it to the limbs actually wanted would save eight
 * bytes on the shortest bignums, and is what gcc -Warray-bounds objects to
 * at -O2: it sees the block is smaller than the type reaching into it.
 * That is the same kind of informality as the two structs this replaced,
 * and the point here was to be rid of it.  Over-allocating a trailing
 * array is the other matter, and the one every compiler expects. */
#define BNBYTES(s) (((s) > INT64_LIMBS)                                   \
                    ? sizeof(bignum_t) + ((s)-INT64_LIMBS)*sizeof(limb_t) \
                    : sizeof(bignum_t))
#define NEWBN(loc, s, where)                                            \
  do { if ((s) == 0) (loc) = bn0; else {				\
      if ((s) > (SIZE_MAX-sizeof(bignum_t)) / sizeof(limb_t))		\
          bnx_failure(where);                                           \
      (loc)=bnrealloc(NULL, BNBYTES(s));                                \
      (loc)->dupcount = 0; (loc)->size = s; } } while(0)
#define RESIZE(b, s) do {                                               \
  if (b->size < s)                                                      \
      r = bnrealloc(r, BNBYTES(r->size)); } while (0)

#define BNZERO(n) ((n)->size == 0)
#define BNONE(n, neg) (((n)->size==1) && ((n)->limb[0]==1) && ((n)->isneg==(neg)))
#define BNPLUSONE(n) (((n) == bn1) || BNONE(n,0))
#define BNMINUSONE(n) (BNONE(n,1))
#define BNTWO(n, neg) (((n)->size==1) && ((n)->limb[0]==2) && ((n)->isneg==(neg)))
#define BNPLUSTWO(n) (BNTWO(n,0))
#define BNMINUSTWO(n) (BNONE(n,1))


static void bnfree(bignum_t *pn);

static bignum_t *bny_dupll(const bignum_t *lla);
static bignum_t *bndup(const bignum_t *a);
bignumll_t bnll(int64_t v);
bignum_t *ltobn(long_t n);
bignum_t *bnmul(const bignum_t *a, const bignum_t *b);
long bntol(const bignum_t *n);

/* not const, which would catch a write into one: wcpl takes no cast in a
 * static initializer, and bndup is the only path that ever wrote here */
static bignum_t zero = {0, DUP_STATIC, 0, {0,0,0}};
bignum_t *bn0 = &zero;

static bignum_t one =  {1, DUP_STATIC, 0, {1,0,0}};
bignum_t *bn1 = &one;

/* The shared bignums stand in for 0 and 1, so a result that is one of
 * those is freed and the shared one answered instead.  This was a macro
 * ending in a return, which WCPL cannot have as a function's last
 * statement -- it wants a literal return there. */
static bignum_t *bnnormalize(bignum_t *n)
{
  if (n->size == 0) { bnfree(n); return bn0; }
  if (BNPLUSONE(n)) { bnfree(n); return bn1; }
  return n;
}


static void
bnx_failure(char *msg)
{
  fprintf(stderr, "; bnx_failure(%s)\n", msg);
  /* exit(1); abort(); cxm_check(0, msg); */
}

static bignum_t *
bnx_zdiv(void)
{
  fprintf(stderr, "; division by zero\n");
  /* exit(1); abort(); cxm_check(0, "division by zero (bignum)"); */
  return bn0;
}

static bignum_t *
bnx_makell(bignumll_t *b, int64_t v)
{
  size_t i;

  b->dupcount = DUP_AUTO;
  if (v >= 0) {
    uint64_t w;
    for (i = 0, w = v; w; i++, w >>= LIMB_BITS) {
      b->limb[i] = (limb_t)(w & LIMB_MAX);
    }
    b->size = i;
    b->isneg = 0;
  } else {
    uint64_t w;
    if (v == INT64_MIN) {
      b->limb[0] = 0;
      i = 1;
      w = (((uint64_t)INT64_MIN) >> LIMB_BITS) + 1;
    } else {
      w = -v;
      i = 0;
    }
    for (;w; i++, w >>= LIMB_BITS) {
      b->limb[i] = (limb_t)(w & LIMB_MAX);
    }
    b->size = i;
    b->isneg = 1;
  }

  return b;
}

/* if (a > b) return +1
 * if (a < b) return -1
 * if (a == b) return 0
 */
static int
bnx_cmp(const limb_t *a, size_t as, const limb_t *b, size_t bs)
{
  size_t i;

  if (as > bs) return +1;
  if (as < bs) return -1;

  for (i = as; i--;) {
    if (a[i] > b[i]) return +1;
    if (a[i] < b[i]) return -1;
  }
  return 0;
}


static size_t
bnx_add(limb_t *r, size_t rs,
        const limb_t *a, size_t as, 
        const limb_t *b, size_t bs)
{
  size_t i;
  limb_t c;

  if (as < bs) {
    const limb_t *t = a;
    size_t ts = as;
    a = b;
    as = bs;
    b = t;
    bs = ts;
  }
  assert(rs >= (as + 1));

  for (i = 0, c = 0; i < bs; i++) {
    limb_t x = a[i];
    limb_t y = b[i];
    limb_t s = x + y + c;
    r[i] = s;
    c = ((x & y) | ((x | y) & ~s)) >> (LIMB_BITS - 1); /* magic */
  }
  for (; i < as; i++) {
    limb_t x = a[i];
    limb_t s = x + c;
    r[i] = s;
    c = (x & ~s) >> (LIMB_BITS - 1); /* lesser magic */
  }
  r[i] = c;

  return i + c;
}

static size_t
bnx_sub(limb_t *r, size_t rs,
        const limb_t *a, size_t as, 
        const limb_t *b, size_t bs) /* ignore isnegs, a > b */
{
  size_t i;
  limb_t c;

  assert(rs >= as);

  for (i = 0, c = 0; i < bs; i++) {
    limb_t x = a[i];
    limb_t y = b[i];
    limb_t s = x - y - c;
    r[i] = s;
    c = ((~x & y) | ((~x | y) & s)) >> (LIMB_BITS - 1); /* magic */
  }
  for (; i < as; i++) {
    limb_t x = a[i];
    limb_t s = x - c;
    r[i] = s;
    c = (~x & s) >> (LIMB_BITS - 1); /* magic */
  }
  for (i = as; i--;) {
    if (r[i]) break;
  }

  return i + 1;
}

static bignum_t *
bnz_addsub(int a_isneg, const bignum_t *a, int b_isneg, const bignum_t *b)
{
  bignum_t *r;

  if (a_isneg == b_isneg) {
    size_t as = a->size;
    size_t bs = b->size;
    size_t rs = ((as > bs)? as: bs) + 1;

    if (rs == 0)
      bnx_failure("bnx_addsub");
    NEWBN(r, rs, "bnx_addsub");
    r->size = bnx_add(r->limb, rs, a->limb, as, b->limb, bs);
    r->isneg = a_isneg;
  } else {
    size_t as = a->size;
    size_t bs = b->size;
    size_t rs = ((as > bs)? as: bs);

    NEWBN(r, rs, "bnx_addsub");

    switch (bnx_cmp(a->limb, a->size, b->limb, b->size)) {
      case +1:
        r->size = bnx_sub(r->limb, rs, a->limb, as, b->limb, bs);
        r->isneg = a_isneg;
        break;
      case 0:
        bnfree(r);
        return bn0;
      case -1:
        r->size = bnx_sub(r->limb, rs, b->limb, bs, a->limb, as);
        r->isneg = b_isneg;
        break;
      default:
        r = NULL;
        assert(r != NULL);
        break;
    }
    RESIZE(r, rs);
  }

  return r;
}

static int
bnx_bitsl(limb_t x)
{
  limb_t y;
  int n, c;

  n = 0;
  c = 16;
  do {
    y = x >> c;
    if (y != 0) { n += c; x = y; }
    c >>= 1;
  } while (c != 0);
  return n + (int)x;
}

static size_t
bnx_shleft(limb_t *r, size_t rs,
           const limb_t *a, size_t aw, int ap,
           size_t sw, int sp)
{
  if (sw > 0)
    ZERO_LIMBS(r, sw);

  if (sp == 0) {
    COPY_LIMBS(r + sw, a, aw + 1);
    return sw + aw + 1;
  } else {
    limb_t lo, hi;
    size_t i;

    for (i = 0, lo = 0; i < (aw + 1); i++, lo = hi) {
      hi = a[i];
      r[i + sw] = HI_LIMB(HILO(hi,lo) << sp);
    }
    lo = HI_LIMB(HILO(0, lo) << sp);
    if (lo) {
      r[aw + sw + 1] = lo;
      return aw + sw + 2;
    } else {
      return aw + sw + 1;
    }
  }
  /*NOTREACHED*/ return 0;
}

static size_t
bnx_shright(limb_t *r, size_t rs,
            const limb_t *a, size_t aw, int ap,
                    size_t sw, int sp)
{
  if (sp == 0) {
    assert(rs >= (aw + 1 - sw));

    COPY_LIMBS(r, a + sw, aw + 1 - sw);
    return aw + 1 - sw;
  } else if (sp < ap) {
    size_t i;
    limb_t lo, hi;

    assert(rs >= aw + 1 - sw);

    for (i = 0, lo = a[sw]; i < (aw - sw); i++, lo = hi) {
      hi = a[sw + i + 1];
      r[i] = LO_LIMB(HILO(hi, lo) >> sp);
    }
    r[aw - sw] = lo >> sp;
    return aw + (r[aw - sw]? 1: 0) - sw;
  } else {
    size_t i;
    limb_t lo, hi;

    assert(rs >= aw - sw);
    for (i = 0, lo = a[sw]; i < (aw - sw); i++, lo = hi) {
      hi = a[sw + i + 1];
      r[i] = LO_LIMB(HILO(hi, lo) >> sp);
    }
    return aw - sw;
  }
  /*NOTREACHED*/ return 0;
}

static bignum_t *
bny_maddl(const bignum_t *n, limb_t w, limb_t c)
{
  bignum_t *r;
  size_t i;
  size_t rs = n->size + 1;

  if (rs == 0)
    bnx_failure("bny_maddl");

  NEWBN(r, rs, "bny_maddl");

  for (i = 0; i < n->size; i++) {
    limb_t x = n->limb[i];
    limblimb_t z = x * (limblimb_t)w + c;
    limb_t lo = LO_LIMB(z);
    limb_t hi = HI_LIMB(z);
    r->limb[i] = lo;
    c = hi;
  }
  r->limb[i] = c;
  r->size = i + ((c==0)? 0: 1);
  return r;
}

size_t
bnx_mul(limb_t *r, size_t rs,
        const limb_t *a, size_t as, 
        const limb_t *b, size_t bs) /* ignores isneg */
{
  size_t i, j, k;

  assert(a != NULL);
  assert(b != NULL);
  assert(r != NULL);
  assert(as > 0);
  assert(bs > 0);
  assert(rs >= as + bs);

  ZERO_LIMBS(r, as + bs);

  for (k = i = 0; i < as; i++) {
    limb_t c;
    limb_t ai = a[i];

    for (k = i, c = 0, j = 0; j < bs; j++, k++) {
      limblimb_t w =  ai * (limblimb_t)b[j] + c;
      w += r[k];
      r[k] = LO_LIMB(w);
      c = HI_LIMB(w);
    }
    r[k] = c;
  }

  return k + (r[k]? 1: 0);
}

bignum_t *
bnz_dmodl(limb_t *r, const bignum_t *n, limb_t d)
{
  bignum_t *x;
  size_t i;
  limblimb_t h;

  if (BNZERO(n)) {
    *r = 0;
    return bn0;
  }
  NEWBN(x, n->size, "bnz_dmodl");

  for (i = n->size, h = 0; i--;) {
    limblimb_t hn = HILO(h, n->limb[i]);
    x->limb[i] = LO_LIMB(hn / d);
    h = (hn % d);
  }
  *r = (limb_t)(long_t)h; 

  if (x->limb[n->size - 1] != 0) {
    x->size = n->size;
  } else {
    x->size = n->size - 1;
  }

  return x;
}

#define LIMBS_DEC(lb, size) do { size_t i; limb_t c;    \
  for (i = 0; i < size; i++) if (lb[i]) break; \
  for (c = 0;i < size; i++, c = LIMB_MAX) lb[i] = c - lb[i]; } while (0)

/* A width: whole limbs, plus the bits in use in the limb above them, which
 * is never zero and never more than LIMB_BITS.  The division code tracks
 * the widths of its intermediates this way so that it can size its scratch
 * block before it starts.  These were token-pasting macros over pairs of
 * variables; WCPL pastes no tokens and takes no struct by value, hence the
 * struct and the pointers. */
typedef struct bnsz { size_t size; int bits; } bnsz_t;

static void bnsz_set(bnsz_t *r, size_t w, int p) { r->size = w; r->bits = p; }

static void bnsz_add(bnsz_t *r, const bnsz_t *a, const bnsz_t *b)
{
  size_t w = a->size + b->size + (((a->bits + b->bits) <= LIMB_BITS) ? 0 : 1);
  int p = a->bits + b->bits;
  if (p > LIMB_BITS) p -= LIMB_BITS;
  r->size = w; r->bits = p;
}

static void bnsz_sub(bnsz_t *r, const bnsz_t *a, const bnsz_t *b)
{
  size_t w = a->size - b->size - ((a->bits >= b->bits) ? 0 : 1);
  int p = a->bits - b->bits + ((a->bits >= b->bits) ? 0 : LIMB_BITS);
  r->size = w; r->bits = p;
}

static int bnsz_less(const bnsz_t *a, const bnsz_t *b)
{
  return (a->size < b->size) || (a->size == b->size && a->bits < b->bits);
}

static int bnsz_equal(const bnsz_t *a, const bnsz_t *b)
{
  return a->size == b->size && a->bits == b->bits;
}
#define FLIP_BLOCKS do { \
  t_block = a_block; a_block = b_block; b_block = t_block;     \
  t_size = a_size; a_size = b_size; b_size = t_size; } while (0)
#define FLIP_SIZES do { t = a; a = b; b = t; flipped = !flipped; } while (0)
#define CHECK_SIZE(condition) do { ok = (condition)? 0: ok; } while (0)

static limb_t *
div_sizes(size_t *a_size, size_t *b_size,
          const bnsz_t *num, const bnsz_t *den, const bnsz_t *div)
{
  bnsz_t dv = *div;   /* the only one of the three this walks forward */
  int ok = 1;
  limb_t *block;
  size_t a, b, t, c, di, db, fb;
  bnsz_t sh, bit, limb, n, d, e, f0;
  int shift = LIMB_BITS - den->bits;
  int flipped = 0;

  bnsz_set(&bit, 0, 1);
  bnsz_set(&limb, 0, LIMB_BITS);
  bnsz_set(&sh, 0, shift);
  /* shift */
  bnsz_add(&d, den, &sh);
  bnsz_add(&n, num, &sh); CHECK_SIZE(n.size < num->size);

  a = d.size;
  a += 1;        CHECK_SIZE(a < 1);
  a += n.size;    CHECK_SIZE(a < n.size);
  a += 1;        CHECK_SIZE(a < 1);

  /* multiply by f0 */
  n.size += 2; CHECK_SIZE(n.size < 2); n.size -= 2;
  bnsz_set(&f0, 1, 1);
  bnsz_add(&n, &n, &f0);

  d.size += 2; CHECK_SIZE(d.size < 2); d.size -= 2;
  bnsz_add(&d, &d, &f0); /* f0 * d */

  b = n.size + 1; CHECK_SIZE(b < 1);
  b += d.size;    CHECK_SIZE(b < d.size);
  b += 1;        CHECK_SIZE(b < 1);

  bnsz_set(&e, 0, LIMB_BITS - 2);
  bnsz_sub(&d, &d, &e);

  di = db = den->size + 2; CHECK_SIZE(db < 2);
  fb = 2;

  if (bnsz_less(&e, &dv)) {
    int i;
    size_t fd;
    size_t djl;   /* a limb count; dj below is the width of the same thing */
    size_t nj, nl;
    bnsz_t e2, dj, djx, f1;

    for (i = 0;; i++) {
      bnsz_add(&e2, &e, &e);
      if (bnsz_less(&dv, &e2)) break;

      fd = db + fb; CHECK_SIZE(fd < db);
      bnsz_set(&dj, fd - 1, LIMB_BITS);
      bnsz_sub(&djx, &dj, &e2);      djl = djx.size + 1; CHECK_SIZE(djl < djx.size);

      bnsz_set(&f1, fb, 1);
      bnsz_add(&n, &n, &f1);  CHECK_SIZE(n.size <= f1.size);
      nj = n.size + 2; CHECK_SIZE(nj < 2);
      c = djl + nj; CHECK_SIZE(c < djl);
      if (a < c) a = c;
      db += fb; CHECK_SIZE(db < fb);
      fb += fb;
      di = djl;

      FLIP_SIZES;
      e = e2;
    }

    /* last iteration is short */
    bnsz_add(&dv, &dv, &bit);
    bnsz_sub(&dv, &dv, &e);    nl = 1 + dv.size;
    fb = fb / 2;

    fb += nl; CHECK_SIZE(fb < nl);
    bnsz_set(&f1, fb, 1);
    bnsz_add(&n, &n, &f1); CHECK_SIZE(n.size <= f1.size);
    c = n.size + 2; CHECK_SIZE(c < n.size);
    if (a < c) a = c;
    FLIP_SIZES;
  } else {
    /* short division does not grow blocks */
  }

  /* polishing does not grow blocks */
  t = a + b;
  CHECK_SIZE(t < a);
  if (!ok || (t > SIZE_MAX / sizeof(limb_t)))
    bnx_failure("bnx_dmod");
  block = bnrealloc(NULL, t * sizeof(limb_t));
  if (flipped) {
    *a_size = b;
    *b_size = a;
  } else {
    *a_size = a;
    *b_size = b;
  }
  return block;
}

/* num < den: the quotient is zero and the remainder is num itself.  Both
 * callers used to reach this through a goto into the middle of a switch,
 * which WCPL does not allow. */
static bignum_t *
bnz_zeroquot(bignum_t **rem, const bignum_t *num)
{
  NEWBN(*rem, num->size, "bnx_dmod");
  COPY_LIMBS((*rem)->limb, num->limb, num->size);
  (*rem)->size = num->size;
  return bn0;
}

static bignum_t *
bnz_dmod(bignum_t **rem, const bignum_t *num, const bignum_t *den)
{
  bnsz_t n, d;

  assert(num != NULL);
  assert(den != NULL);
  assert(rem != NULL);
  assert(!BNZERO(den));
  assert(den->size > 1);

  bnsz_set(&n, num->size - 1, bnx_bitsl(num->limb[num->size - 1]));
  bnsz_set(&d, den->size - 1, bnx_bitsl(den->limb[den->size - 1]));

  if (BNZERO(den)) {
    bnx_zdiv();
    return bn0;
  } else if (BNZERO(num)) {
    *rem = bn0;
    return bn0;  } else if (bnsz_less(&n, &d)) {
    return bnz_zeroquot(rem, num);
  } else if (bnsz_equal(&n, &d)) {
    bignumll_t b;
    switch (bnx_cmp(num->limb, num->size, den->limb, den->size)) {
        case 0: /* num == den */
          *rem = bn0;
          return bny_dupll(bnx_makell(&b, 1));
        case +1: /* num > den */
          NEWBN(*rem, num->size, "bnx_dmod");
          (*rem)->size = bnx_sub((*rem)->limb, num->size,
            num->limb, num->size,
            den->limb, den->size);
          return bny_dupll(bnx_makell(&b, 1));        default: /* num < den */
          return bnz_zeroquot(rem, num);
    }
  } else {
    bignum_t *div;
    limb_t *block, *a_block, *b_block, sd_hi, p;
    size_t a_size, b_size, db, fb, snstart, snsize, sdstart, sdsize;
    bnsz_t e, r, bit;

    bnsz_set(&bit, 0, 1);
    bnsz_sub(&r, &n, &d);
    bnsz_add(&r, &r, &bit);

    block = div_sizes(&a_size, &b_size, &n, &d, &r);
    a_block = block;
    b_block = a_block + a_size;

    /* Shift num and den so that den[hi] >= 1/2 */
    sdstart = 0;
    sdsize = bnx_shleft(a_block + sdstart, a_size - sdstart,
      den->limb, d.size, d.bits,
      0, LIMB_BITS - d.bits);
    snstart = sdsize;
    snsize = bnx_shleft(a_block + snstart, a_size - snstart,
      num->limb, n.size, n.bits,
      0, LIMB_BITS - d.bits);
    sd_hi = a_block[sdstart + sdsize - 1];

    /* Multiply sd and sn by f0 */
    if (sd_hi == LIMB_MAX) {

      ZERO_LIMBS(b_block + 0, 1);
      COPY_LIMBS(b_block + 1, a_block + sdstart, sdsize);
      sdstart = 0;
      LIMBS_DEC(b_block, sdsize + 1);

      ZERO_LIMBS(b_block + sdsize, 1);
      COPY_LIMBS(b_block + sdsize + 1, a_block + snstart, snsize);
      snstart = sdsize;
      snsize += 1;
    } else {
      limb_t f0 = LO_LIMB(HILO(-(sd_hi+1), 0) / (sd_hi+1));
      size_t ps;

      ps = bnx_mul(b_block, b_size, a_block, sdsize, &f0, 1);
      sdsize = 1 + bnx_add(b_block + 1, b_size - 1,
        b_block + 1, ps - 1, a_block, sdsize);
      LIMBS_DEC(b_block, sdsize);
      sdsize -= (b_block[sdsize -1]? 0: 1);

      ps = bnx_mul(b_block + sdsize, b_size - sdsize,
        a_block + snstart, snsize, &f0, 1);
      snsize = 1 + bnx_add(b_block + sdsize + 1, b_size - sdsize - 1,
        b_block + sdsize + 1, ps - 1,
        a_block + snstart, snsize);
      snstart = sdsize;
    }

    /* set all variables for interations*/
    bnsz_set(&e, 0, LIMB_BITS-2);
    db = den->size + 1;
    fb = 2;
    /* if not enough results produces do ... */
    if (bnsz_less(&e, &r)) {
      int i;
      size_t n, t_size, njsize, djsize;
      limb_t *t_block;
      bnsz_t e2;

      /* nx = (b_block, snstart, snsize)
       * dx = (b_block, 0, sdsize) */
      for (i = 0;; i++, db += fb, fb += fb) {
        bnsz_add(&e2, &e, &e);
        if (bnsz_less(&r, &e2)) break;

        /* advance dx and nx into a_block */
        djsize = bnx_mul(a_block, a_size, b_block, sdsize,
          b_block + db-fb, sdsize - (db-fb));
        djsize = fb + bnx_add(a_block + fb, a_size - fb,
          a_block + fb, djsize - fb,
          b_block, db-fb);

        njsize = bnx_mul(a_block + djsize, a_size - djsize,
          b_block + db-fb, sdsize - (db-fb),
          b_block + snstart, snsize);
        njsize = fb + bnx_add(a_block + djsize+fb, a_size - djsize-fb,
          a_block + djsize+fb, njsize - fb,
          b_block + snstart, snsize);

        sdsize = djsize;
        snstart = djsize;
        snsize = njsize;
        FLIP_BLOCKS;

        bnsz_set(&e, e2.size, e2.bits);
      }
      /* last iteration is short */
      bnsz_add(&r, &r, &bit);
      bnsz_sub(&r, &r, &e);
      n = 1 + r.size;
      fb = fb / 2;

      njsize = bnx_mul(a_block, a_size,
        b_block + (db - fb - n), sdsize - (db - fb - n),
        b_block + snstart, snsize);

      njsize = fb + n + bnx_add(a_block + fb + n, a_size - (fb + n),
        a_block + fb + n, njsize - (fb + n),
        b_block + snstart, snsize);
      snstart = db + fb + n;
      snsize = njsize - snstart;
      FLIP_BLOCKS;
    } else {
      /* short answer (within -2 of the correct one) */
      snsize -= db;
      snstart += db;
    }
    sdsize = bnx_mul(a_block, a_size, b_block + snstart, snsize,
      den->limb, den->size);
    sdsize = bnx_sub(a_block, a_size, num->limb, num->size, a_block, sdsize);
    for (p = 0; bnx_cmp(a_block, sdsize, den->limb, den->size) >= 0; p++) {
      sdsize = bnx_sub(a_block, sdsize, a_block, sdsize,
        den->limb, den->size);
      assert(p <= 2);
    }
    snsize = bnx_add(b_block + snstart, b_size - snstart,
      b_block + snstart, snsize,
      &p, 1);

    if (sdsize) {
      NEWBN(*rem, sdsize, "bnx_dmod");
      COPY_LIMBS((*rem)->limb, a_block, sdsize);
    } else {
      *rem = bn0;
    }
    NEWBN(div, snsize, "bnx_dmod");
    COPY_LIMBS(div->limb, b_block + snstart, snsize);

    free(block);
    return div;
  }
  /*NOTREACHED*/ return NULL;
}

/* use for ll autos only; do not normalize! */
static bignum_t *
bny_dupll(const bignum_t *n)
{
  bignum_t *nn;
  assert(n); 
  assert(n->dupcount == DUP_AUTO);
  NEWBN(nn, n->size, "bndup");
  COPY_LIMBS(nn->limb, n->limb, n->size);
  nn->isneg = n->isneg;
  return nn;
}


static bignum_t *
bndup(const bignum_t *n)
{
  assert(n != NULL);

  switch (n->dupcount) {
    case DUP_AUTO: {
      bignum_t *nn;
      if (BNZERO(n)) return bn0; /* NEWBN answers bn0, which takes no sign */
      NEWBN(nn, n->size, "bndup");
      COPY_LIMBS(nn->limb, n->limb, n->size);
      nn->isneg = n->isneg;
      return bnnormalize(nn);
    }
    case DUP_STATIC:
      return (bignum_t *)n;
    default: {
      bignum_t *nn = (bignum_t *)n;
      nn->dupcount++;
      return nn;
    }
  }
  /*NOTREACHED*/ return NULL;
}

static void *bnrealloc(void *ptr, size_t size)
{
  /* NB: realloc is no longer defined for zero size! */
  if (!size) return free(ptr), NULL;
  ptr = realloc(ptr, size);
  assert(ptr != NULL);
  return ptr;
}

static void
bnfree(bignum_t *n)
{
  if (n != NULL) {
    /* CHECKSIGN(n); */
    if (n->dupcount >= 0) {
      if (n->dupcount-- == 0)
        bnrealloc(n, 0);
    }
  }
}

bignum_t *
bnneg(const bignum_t *a)
{
  bignum_t *n;

  assert(a != NULL);

  if (BNZERO(a)) return bn0;

  NEWBN(n, a->size, "bnneg");
  COPY_LIMBS(n->limb, a->limb, a->size);
  n->isneg = !a->isneg;
  return bnnormalize(n);
}


bignum_t *
bnabs(const bignum_t *n)
{
  if (n->isneg) return bnneg(n);
  else
    return bndup(n);
  /*NOTREACHED*/ return NULL;
}

int
bnsign(const bignum_t *a)
{
  assert(a != NULL);

  if (a->isneg) return -1;
  if (BNZERO(a)) return 0;
  else
    return +1;
  /*NOTREACHED*/ return 0;
}

int
bnzero(const bignum_t *a)
{
  assert(a != NULL);
  return BNZERO(a) ? 1 : 0;
}

int
bncmp(const bignum_t *a, const bignum_t *b)
{
  assert(a != NULL);
  assert(b != NULL);

  if (BNZERO(b)) return bnsign(a);
  if (BNZERO(a)) return -bnsign(b);

  if (a->isneg) {
    if (b->isneg) {
      return bnx_cmp(b->limb, b->size, a->limb, a->size);
    } else {
      return -1;
    }
  } else {
    if (b->isneg) {
      return +1;
    } else {
      return bnx_cmp(a->limb, a->size, b->limb, b->size);
    }
  }
  /*NOTREACHED*/ return 0;
}

/* compare absolute values */
int 
bncmpabs(const bignum_t *a, const bignum_t *b)
{
    assert(a != NULL);
    assert(b != NULL);
    
    if (BNZERO(b)) return BNZERO(a) ? 0 : +1;
    if (BNZERO(a)) return -1;

    return bnx_cmp(a->limb, a->size, b->limb, b->size);
  /*NOTREACHED*/ return 0;
}

int
bncmpl(const bignum_t *n, long_t fix)
{
  bignumll_t b;

  if (fix == 0) return bnsign(n);

  return bncmp(n, bnx_makell(&b, fix));
}

int
bneq(const bignum_t *a, const bignum_t *b)
{
  return (bncmp(a, b) == 0);
}

int
bneven(const bignum_t *a)
{
  assert(a != NULL);

  if (BNZERO(a)) return 1;

  return (a->limb[0] & 1) == 0;
}

int
bnodd(const bignum_t *a)
{
  assert(a != NULL);

  if (BNZERO(a)) return 0;

  return (a->limb[0] & 1) != 0;
}

bignum_t *
bnadd(const bignum_t *a, const bignum_t *b)
{
  bignum_t *r;

  assert(a != NULL);
  assert(b != NULL);

  if (BNZERO(a)) return bndup(b);
  if (BNZERO(b)) return bndup(a);
  r = bnz_addsub(a->isneg, a, b->isneg, b);
  return bnnormalize(r);
}

bignum_t *
bnaddl(const bignum_t *n, long_t incr)
{
  bignumll_t b;
  assert(n != NULL);
  return bnadd(n, bnx_makell(&b, incr));
}


bignum_t *
bnsub(const bignum_t *a, const bignum_t *b)
{
  bignum_t *r;
  assert(a != NULL);
  assert(b != NULL);

  if (BNZERO(a)) return bnneg(b);
  if (BNZERO(b)) return bndup(a);
  r = bnz_addsub(a->isneg, a, !b->isneg, b);
  return bnnormalize(r);
}

static bignum_t *
bnashll(const bignum_t *a, long_t sh)
{
  bignum_t *r = bn0;
  assert(a != NULL);

  if (BNZERO(a)) return bn0;

  if (sh < 0) {
    size_t aw = a->size - 1;
    int    ap = bnx_bitsl(a->limb[aw]);
    size_t sw = (size_t)((-sh) / LIMB_BITS);
    int    sp = (int)((-sh) % LIMB_BITS);
    size_t rs = aw - sw + ((sp < ap)? 1: 0);

    if ((aw > sw) || ((aw == sw) && (ap > sp))) {
      NEWBN(r, rs, "bnashl");
      r->size = bnx_shright(r->limb, rs, a->limb, aw, ap, sw, sp);
      r->isneg = a->isneg;
    } else {
      return bn0;
    }
  } else if (sh > 0) {
    size_t aw = a->size - 1;
    int    ap = bnx_bitsl(a->limb[aw]);
    size_t sw = (size_t)(sh / LIMB_BITS);
    int    sp = (int)(sh % LIMB_BITS);
    size_t rs = aw + sw + (((sp + ap) >= LIMB_BITS)? 2: 1);

    assert(rs >= a->size);

    NEWBN(r, rs, "bnashl");
    r->size = bnx_shleft(r->limb, rs, a->limb, aw, ap, sw, sp);
    r->isneg = a->isneg;
  } else {
    return bndup(a);
  }
  return bnnormalize(r);
}

bignum_t *
bnmull(const bignum_t *n, long_t v)
{
  bignumll_t b;
  assert(n != NULL);
  return bnmul(n, bnx_makell(&b, v));
}


bignum_t *
bnmul(const bignum_t *a, const bignum_t *b)
{
  size_t rs;
  bignum_t *r;

  assert(a != NULL);
  assert(b != NULL);

  if (BNZERO(a)) return bn0;
  if (BNPLUSONE(a)) return bndup(b);
  if (BNMINUSONE(a)) return bnneg(b);

  if (BNZERO(b)) return bn0;
  if (BNPLUSONE(b)) return bndup(a);
  if (BNMINUSONE(b)) return bnneg(a);

  rs = a->size + b->size;
  if (rs < a->size)
    bnx_failure("bnmul");
  NEWBN(r, rs, "bnmul");

  r->size = bnx_mul(r->limb, rs, a->limb, a->size, b->limb, b->size);
  r->isneg = a->isneg != b->isneg;
  return bnnormalize(r);
}

bignum_t *bnexptull(const bignum_t *a, uint64_t n)
{
  bignum_t *b = bn1;
  bignum_t *an;

  assert(a != NULL);

  if (BNZERO(a)) return bn0;

  if (BNPLUSONE(a)) return bn1;

  if (BNMINUSONE(a)) {
    if (n & 1) return bndup(a);
    else
      return bn1;
  }

  if (BNPLUSTWO(a)) { /* esl++ */
    if (n >= INT64_MAX) bnx_failure("bnexptull");  
    return bnashll(bn1, (long_t)n);
  }

  if (BNMINUSTWO(a)) { /* esl++ */    if (n >= INT64_MAX) bnx_failure("bnexptull");
    b = bnashll(bn1, (long_t)n);
    if ((n & 1) == 0) return b;
    an = bnneg(b);
    bnfree(b);
    return an;
  }

  for (an = bndup(a); n != 0; n >>= 1) {
    if (n & 1) {
      bignum_t *t = bnmul(b, an);
      bnfree(b);
      b = t;
    }
    if (n > 1) {
      bignum_t *z = bnmul(an, an);
      bnfree(an);
      an = z;
    }
  }
  bnfree(an);
  return b;
}

bignum_t *
bndmod(bignum_t **rem, const bignum_t *num, const bignum_t *den)
{
  bignum_t *d;
  assert(num != NULL);
  assert(den != NULL);
  assert(rem != NULL);

  if (BNZERO(den))
    bnx_zdiv();
  if (BNPLUSONE(den)) {
    *rem = bn0;
    return bndup(num);
  }
  if (BNMINUSONE(den)) {
    *rem = bn0;
    return bnneg(num);
  }

  if (den->size == 1) {
    limb_t r;
    long_t v;
    bignumll_t b;
    d = bnz_dmodl(&r, num, den->limb[0]);
    v = r;
    if (num->isneg)
      v = -v;
    *rem = bndup(bnx_makell(&b, v));
    if (!BNZERO(d))
      d->isneg = num->isneg != den->isneg;
  } else {
    d = bnz_dmod(rem, num, den);
    if (!BNZERO(*rem))
      (*rem)->isneg = num->isneg;
    if (!BNZERO(d))
      d->isneg = num->isneg != den->isneg;
  }
  return bnnormalize(d);
}

bignum_t *
bndmodl(long *rem, const bignum_t *num, long den)
{
  bignumll_t b;
  bignum_t *r = NULL, *q;
  assert(num != NULL);
  assert(rem != NULL);
  q = bndmod(&r, num, bnx_makell(&b, den));
  *rem = bntol(r);
  bnfree(r);
  return q;
}


bignum_t *
bndiv(const bignum_t *num, const bignum_t *den)
{
  bignum_t *rem;
  bignum_t *div = bndmod(&rem, num, den);

  bnfree(rem);
  return div;
}

bignum_t *
bndivl(const bignum_t *num, long den)
{
  bignum_t *r;
  bignum_t *rem = bn0;
  bignumll_t b;
  limb_t reml;
  int isneg;

  assert(num != NULL);

  /* Both sides widened to int64_t on purpose.  A long is only as wide as a
   * limb on a 32-bit host, and then which way the comparison converts is up
   * to the compiler: WCPL makes the unsigned LIMB_MAX a signed -1 and
   * answers that 2 >= LIMB_MAX, which sent a one-limb divisor into the
   * multi-limb divide. */
  if ((int64_t)den > (int64_t)LIMB_MAX) {
    r = bnz_dmod(&rem, num, bnx_makell(&b, den));
    isneg = num->isneg;
  } else if (den > 1) {
    r = bnz_dmodl(&reml, num, (limb_t)den);
    isneg = num->isneg;
  } else if (den == 1) {
    return bndup(num);
  } else if (den == 0) {
    bnx_zdiv();
    return NULL; /* never happen */
  } else if (den == -1) {
    return bnneg(num);
  } else if ((int64_t)den >= -(int64_t)LIMB_MAX) {
    r = bnz_dmodl(&reml, num, (limb_t)(-den));
    isneg = !num->isneg;
  } else {
    r = bnz_dmod(&rem, num, bnx_makell(&b, den));
    isneg = !num->isneg;
  }
  if (!BNZERO(r))
    r->isneg = isneg;
  bnfree(rem);
  return bnnormalize(r);
}

bignum_t *
bnmod(const bignum_t *num, const bignum_t *den)
{
  bignum_t *rem;
  bignum_t *div = bndmod(&rem, num, den);

  bnfree(div);
  return rem;
}

long
bnmodl(const bignum_t *num, long den)
{
  bignumll_t b;
  bignum_t *r;
  long l;
  assert(num != NULL);
  r = bnmod(num, bnx_makell(&b, den));
  l = bntol(r);
  bnfree(r);
  return l;
}


bignum_t *
bngcd(const bignum_t *x, const bignum_t *y)
{
  bignum_t *a, *b, *r;
  assert(x != NULL);
  assert(y != NULL);

  a = bnabs(x);
  b = bnabs(y);

  while (b != bn0) {
    r = bnmod(a, b);
    bnfree(a);
    a = b;
    b = r;
  }
  return a;
}

/*  abs    plus    minus
 *    0          0
 *    1      01        1
 *    2     010       10   
 *    3     011      101
 *    4    0100      100
 *    5    0101     1011
 *    6    0110     1010
 *    7    0111     1001
 *    8   01000     1000
 */

/* # of bits needed for unsigned representation of |n| */
static size_t
bnwidthu(const bignum_t *n)
{
  int64_t wd;
  limb_t h;

  assert(n != NULL);

  if (BNZERO(n)) return 0;

  assert(n->size > 0);
  assert(n->limb[n->size - 1] != 0);

  h = n->limb[n->size - 1];
  wd = ((int64_t)(n->size-1)*LIMB_BITS + bnx_bitsl(h));

  if (wd > SIZE_MAX) return (errno=ERANGE, 0);

  return (size_t)wd;
}

/* # of bits needed for 2-complement signed representation of n */
size_t
bnwidths(const bignum_t *n)
{
  int64_t wd;
  limb_t h;

  assert(n != NULL);

  if (BNZERO(n)) return 1;

  assert(n->size > 0);
  assert(n->limb[n->size - 1] != 0);

  h = n->limb[n->size - 1];
  if (n->isneg == 0) {
    wd = ((int64_t)(n->size-1)*LIMB_BITS + (bnx_bitsl(h) + 1));
  } else {
    int i;
    limb_t w = 0;
    for (i = (int)(n->size - 1); i--;) {
      w |= n->limb[i];
    }
    if ((w == 0) && ((h & (h - 1)) == 0)) {
      wd = (int64_t)(n->size-1)*LIMB_BITS + bnx_bitsl(h);
    } else {
      wd = (int64_t)(n->size-1)*LIMB_BITS + (bnx_bitsl(h) + 1);
    }
  }
  if (wd > SIZE_MAX) return (errno=ERANGE, 0);

  return (size_t)wd;
}

long
bntol(const bignum_t *n)
{
  long v;

  assert(n != NULL);

  if (bnwidths(n) > sizeof(long) * CHAR_BIT) return (errno = ERANGE, 0);

  /* The width check above says the value fits a long, so the loop can
   * only run over the limbs that matter.  It shifts by half a limb twice
   * because one shift by a whole limb would be the full width of a long
   * where a long is 32 bits, and that is undefined. */
  {
    size_t i;
    unsigned long u = 0;
    for (i = n->size; i > 0; --i) {
      u <<= LIMB_BITS / 2;
      u <<= LIMB_BITS - LIMB_BITS / 2;
      u |= n->limb[i-1];
    }
    v = (long)u;
  }

  if (n->isneg) return -v;
  else
    return v;
  /*NOTREACHED*/ return 0;
}

/* bntod below gathers the mantissa and a guard bit in a uint64_t.  Spelled
 * as a negative array dimension rather than an #if, which wcpl does not
 * evaluate; as with INT64_LIMBS, that leaves the check to gcc and MSVC. */
typedef char dbl_mant_and_guard_fit[(DBL_MANT_DIG + 1 <= 64) ? 1 : -1];

/* The double nearest to n, ties to even; HUGE_VAL and ERANGE if too big.
 * Collects the top DBL_MANT_DIG + 1 bits, the last of them a guard bit,
 * notes whether anything below them is set, and rounds that once.  The
 * loop this replaced summed s*limb[i] low limb first, rounding at every
 * step, and tested for overflow by watching the running total reach
 * HUGE_VAL -- which answers an infinity for 2^1024 - 2^970 - 1, a value
 * below the largest double. */
double 
bntod(const bignum_t *n)
{
  size_t w;
  double v;

  assert(n != NULL);

  w = bnwidthu(n);
  if (w <= DBL_MANT_DIG) {  /* it fits, so no rounding */
    uint64_t m = 0;
    size_t i;
    for (i = n->size; i--;)
      m = (m << LIMB_BITS) | n->limb[i];
    v = (double)m;
  } else {
    size_t sh = w - (DBL_MANT_DIG + 1), e, i;
    size_t li = sh / LIMB_BITS;
    int off = (int)(sh % LIMB_BITS);
    uint64_t m = n->limb[li] >> off;
    int sticky = (n->limb[li] & (((limb_t)1 << off) - 1)) != 0;
    if (li + 1 < n->size)
      m |= (uint64_t)n->limb[li + 1] << (LIMB_BITS - off);
    /* the third limb can only reach into m when off left room for it, and
     * a shift of the whole width would be undefined */
    if (off != 0 && li + 2 < n->size)
      m |= (uint64_t)n->limb[li + 2] << (2 * LIMB_BITS - off);
    for (i = 0; !sticky && i < li; i++)
      sticky = n->limb[i] != 0;
    if ((m & 1) && (sticky || (m & 2)))  /* up, or a tie to even */
      m += 2;
    m >>= 1;
    e = sh + 1;
    if (m >> DBL_MANT_DIG) {  /* the rounding carried into a new bit */
      m >>= 1;
      ++e;
    }
    if (e > (size_t)(DBL_MAX_EXP - DBL_MANT_DIG)) {
      errno = ERANGE;
      v = HUGE_VAL;
    } else {
      v = ldexp((double)m, (int)e);
    }
  }
  if (n->isneg) return -v;
  return v;
}


/* power-of-two fast printer (radices 2, 4, 8, 16, 32) */
static char *bntostr_po2(char *buffer, size_t len, const bignum_t *n, int bbits)
{
  size_t total_bits = bnwidthu(n);
  const size_t limb_bits = LIMB_BITS;
  const limb_t mask = ((limb_t)1 << bbits) - 1;
  char *ptr = buffer + len - 1;

  *ptr = '\0';

  if (total_bits == 0) {
    if (ptr == buffer) return NULL;
    *--ptr = '0';
    return ptr;
  } else {
    size_t bit_pos = 0;
    while (bit_pos < total_bits) {
      size_t limb_idx = bit_pos / limb_bits;
      size_t offset   = bit_pos % limb_bits;
      limb_t digit;
      if (ptr == buffer) return NULL;
      digit = (limb_t)(n->limb[limb_idx] >> (int)offset);
      if (offset + bbits > limb_bits && limb_idx + 1 < n->size) {
        digit |= (limb_t)(n->limb[limb_idx + 1] << (int)(limb_bits - offset));
      }
      digit &= mask;
      *--ptr = gn_digit((int)digit);
      bit_pos += bbits;
    }
  }

  if (n->isneg) {
    if (ptr == buffer) return NULL;
    *--ptr = '-';
  }

  return ptr;
}

/* Schoolbook conversion for a radix that is not a power of two: divide by
 * the largest power of the radix that fits in a limb and write that many
 * digits per step.  Digits arrive least significant first, so the number is
 * built towards the front from the end of the buffer and the result points
 * into it, which is what every caller of this already expects. */
char *bntostr(char *buffer, size_t len, const bignum_t *n, int radix)
{
  limb_t chunk, val;
  int chunk_digits, d;
  bignumll_t bnll_chunk;
  bignum_t *bn_chunk, *curr;
  char *p;

  if (radix == 2 || radix == 4 || radix == 8 || radix == 16 || radix == 32) {
    int bbits = radix == 2 ? 1 : radix == 4 ? 2 : radix == 8 ? 3 : radix == 16 ? 4 : 5;
    char *res = bntostr_po2(buffer, len, n, bbits);
    assert(res);
    return res;
  }

  assert(radix >= 2 && radix <= 36);
  assert(len > 1);
  p = buffer + len - 1;
  *p = 0;
  if (bnwidthu(n) == 0) { *--p = (char)gn_digit(0); return p; }

  chunk = (limb_t)radix, chunk_digits = 1;
  while (chunk <= LIMB_MAX / (limb_t)radix) {
    chunk *= (limb_t)radix;
    ++chunk_digits;
  }
  bnll_chunk = bnll((int64_t)chunk);
  bn_chunk = &bnll_chunk;

  curr = (bignum_t *)n;
  while (bnwidthu(curr) > 0) {
    bignum_t *rem = NULL;
    bignum_t *q = bndmod(&rem, curr, bn_chunk);
    val = (rem != NULL && rem->size > 0) ? rem->limb[0] : 0;
    if (rem != NULL) bnfree(rem);
    if (curr != n) bnfree(curr);
    curr = q;
    if (bnwidthu(curr) > 0) {
      /* a chunk with more above it, so its leading zeros are significant */
      for (d = 0; d < chunk_digits; ++d) {
        assert(p > buffer);
        *--p = (char)gn_digit((int)(val % (limb_t)radix));
        val /= (limb_t)radix;
      }
    } else {
      do {
        assert(p > buffer);
        *--p = (char)gn_digit((int)(val % (limb_t)radix));
        val /= (limb_t)radix;
      } while (val > 0);
    }
  }
  if (curr != n) bnfree(curr);

  if (n->isneg) { assert(p > buffer); *--p = (char)45; }
  return p;
}


bignum_t *
ltobn(long_t n)
{
  bignumll_t bl;
  /* an if rather than a switch: WCPL switches on an int, and long_t is
   * sixty-four bits wide */
  if (n == 0) return bn0;
  if (n == 1) return bn1;
  return bndup(bnx_makell(&bl, n));
}

bignum_t *lltobn(int64_t n)
{
  bignumll_t bl;
  if (n == 0) return bn0;
  if (n == 1) return bn1;
  return bndup(bnx_makell(&bl, n));
}

static bignum_t *
dtobn(double x)
{
  bignum_t *v = bn0;
  double f;
  int i, e;

  if (x != x || fabs(x) > DBL_MAX) /* exclude nans, infinities */
    return NULL;

  f = frexp(x, &e);

  for (i = 0; e > 0 && i < sizeof(double) * CHAR_BIT; i++, e--) {
    bignum_t *v2 = bnashll(v, 1);

    bnfree(v);
    f = f * 2.0;
    if (f >= 1.0) {
      bignum_t *s = bnaddl(v2, 1);
      bnfree(v2);
      v2 = s;
      f = f - 1.0;
    }
    v = v2;
  }
  if (e > 0) {
    bignum_t *s = bnashll(v, e);
    bnfree(v);
    v = s;
  }
  if (x < 0) {
    bignum_t *x = bnneg(v);
    bnfree(v);
    return x;
  } else {
    return v;
  }
  /*NOTREACHED*/ return NULL;
}

bignum_t *
strtobn(const char *str, char **endptr, int radix)
{
  /* IMPROV */
  int isneg, has_bn, ndigs;
  bignum_t *v = NULL;

  assert(str != NULL);
  assert(radix >= 2);
  assert(radix <= 36);

  while (isspace(*str))
    str++;

  switch (*str) {
    case '+': isneg = 0; str++; break;
    case '-': isneg = 1; str++; break;
    case 0: if (endptr) *endptr = (char *)str; return (errno = EDOM, NULL);
    default: isneg = 0; break;
  }

  for (v = bn0, has_bn = ndigs = 0;; str++) {
    char ch = *str;
    int git = (((ch >= '0') && (ch <= '9'))? ch - '0':
      ((ch >= 'a') && (ch <= 'z')) ? ch - 'a' + 10:
      ((ch >= 'A') && (ch <= 'Z')) ? ch - 'A' + 10 : 36);
    bignum_t *r;
    if (git >= radix) break;
    if (git > 0) has_bn = 1;
    ++ndigs;
    r = bny_maddl(v, radix, git);
    bnfree(v);
    v = r;
  }
  if (endptr)
    *endptr = (char *)str;

  if (ndigs) {
    if (has_bn)
      v->isneg = isneg;
    return bnnormalize(v);
  } else {
    bnfree(v);
    return (errno = EDOM, NULL);
  }
  /*NOTREACHED*/ return NULL;
}

/* log(radix) * 65536 */
static double log_radix[] = {
  45426,  /*  2 */  71998, /*  3 */  90852, /*  4 */ 105476, /*  5 */
  117424, /*  6 */ 127527, /*  7 */ 136278, /*  8 */ 143997, /*  9 */
  150902, /* 10 */ 157148, /* 11 */ 162850, /* 12 */ 168096, /* 13 */
  172953, /* 14 */ 177474, /* 15 */ 181704, /* 16 */ 185677, /* 17 */
  189423, /* 18 */ 192966, /* 19 */ 196328, /* 20 */ 199525, /* 21 */
  202574, /* 22 */ 205487, /* 23 */ 208276, /* 24 */ 210952, /* 25 */
  213522, /* 26 */ 215995, /* 27 */ 218379, /* 28 */ 220679, /* 29 */
  222900, /* 30 */ 225049, /* 31 */ 227130, /* 32 */ 229147, /* 33 */
  231103, /* 34 */ 233003, /* 35 */ 234849  /* 36 */
};

#define LOG_BASE (2 * 726817. + 1) /* log(*W*) * 65536 */

size_t
bnfmtsize(const bignum_t *n, int radix)
{
  double x;
  size_t xr;

  assert(n != NULL);
  assert(radix >= 2);
  assert(radix <= 36);

  /* include space for the sign and the traling zero */
  x = 4 + (n->size * (LOG_BASE + 2) / (log_radix[radix - 2] - 2));
  xr = (size_t)x;

  if (xr < x)
    xr++;
  if (xr < x) return (errno = ERANGE, 0);

  return xr;
}

/* [esl++] */
#define BIGNUM_MAX_LIMBS   ((size_t)(BIGNUM_MAX_BITS / LIMB_BITS))
#define BIGNUM_RZ_LIMBS    ((BIGNUM_MAX_LIMBS / 128) < 4 ? 4 : (BIGNUM_MAX_LIMBS / 128))

/* Input guards: bail if combined limb count leaves insufficient headroom */
#define IN_RZ2(a, b)       (((a)->size + (b)->size) >= BIGNUM_RZ_LIMBS)
#define IN_RZ4(a, b, c, d) (((a)->size + (b)->size + (c)->size + (d)->size) >= BIGNUM_RZ_LIMBS)

/* Loop/operation guards: tighter limits for repeated growth */
#define IN_RZ_LOOP2(a, b)  (((a)->size + (b)->size) >= BIGNUM_MAX_LIMBS / 4)
#define IN_RZ_SHIFT(base, shift) ((base)->size + (shift) / LIMB_BITS >= BIGNUM_MAX_LIMBS / 2)
#define IN_RZ_EXPT(base, exp)    ((base)->size > 0 && (exp) > BIGNUM_MAX_LIMBS / (base)->size)

/* forwards */

/* bnrfrexp: extract normalized mantissa m in [0.5, 1.0) and binary exponent *pe.
 * Mathematically: (n / d) == m * 2^(*pe).
 * Normalizes q based on actual width after rounding to ensure correct mantissa range. */
static double bnrfrexp(const bignum_t *n, const bignum_t *d, long *pe)
{
  bignum_t *a, *b, *q, *r, *t;
  size_t wa, wb, wq;
  long e, low, shift;
  double m; int s = ((bnsign(n) < 0) ^ (bnsign(d) < 0)) ? -1 : 1;
  int round_up = 0;

  if (bnzero(n)) { if (pe) *pe = 0; return s * 0.0; }
  a = bnabs(n); b = bnabs(d);
  if (bnzero(d)) { bnfree(a); bnfree(b); if (pe) *pe = 0; return s * HUGE_VAL; }
  wa = bnwidthu(a); wb = bnwidthu(b);
  e = (long)wa - (long)wb;

  shift = (long)(DBL_MANT_DIG + 2) + (long)wb - (long)wa;
  if (shift >= 0) { t = bnashll(a, shift); q = bndmod(&r, t, b); bnfree(t); } 
  else { t = bnashll(b, -shift); q = bndmod(&r, a, t); bnfree(t); }
  bnfree(a); bnfree(b);

  low = bnmodl(q, 4);
  if (low > 2) {
    round_up = 1;
  } else if (low == 2) {
    if (!bnzero(r)) { round_up = 1; } 
    else { t = bnashll(q, -2); if (bnodd(t)) round_up = 1; bnfree(t); }
  }
  bnfree(r);

  t = bnashll(q, -2); bnfree(q); q = t;
  if (round_up) { t = bnaddl(q, 1); bnfree(q); q = t; }

  /* normalize q to exactly DBL_MANT_DIG bits */
  wq = bnwidthu(q);
  if (wq > DBL_MANT_DIG) {
    ++e;
    t = bnashll(q, -1); bnfree(q); q = t;
  } else if (wq < DBL_MANT_DIG) {
    long diff = (long)DBL_MANT_DIG - (long)wq;
    e -= diff;
    t = bnashll(q, diff); bnfree(q); q = t;
  }

  m = s * ldexp(bntod(q), -(int)DBL_MANT_DIG);
  bnfree(q);

  if (pe) *pe = e;
  return m;
}

static double bnrldexp(double m, long e)
{
  const long max_e = DBL_MAX_EXP - DBL_MIN_EXP + DBL_MANT_DIG + 1;
  if (m == 0.0 || m != m) return m;
  if (e >  max_e) e =  max_e;
  if (e < -max_e) e = -max_e;
  return ldexp(m, (int)e);
}

double bnrtod(const bignum_t *n, const bignum_t *d)
{
  long e;
  double m = bnrfrexp(n, d, &e);
  return bnrldexp(m, e);
}

/* [esl+] exact sqrt bundle */

/* modular quadratic residue lookup tables for fast non-square rejection */
static const unsigned char sq64[64] = {
  1,1,0,0,1,0,0,0, 0,1,0,0,0,0,0,0,
  1,1,0,0,0,0,0,0, 0,1,0,0,0,0,0,0,
  0,1,0,0,1,0,0,0, 0,1,0,0,0,0,0,0,
  0,1,0,0,0,0,0,0, 0,1,0,0,0,0,0,0
};

static const unsigned char sq63[63] = {
  1,1,0,0,1,0,0,1, 0,1,0,0,0,0,0,0,
  1,0,1,0,0,0,1,0, 0,1,0,0,1,0,0,0,
  0,0,0,0,1,1,0,0, 0,0,0,1,0,0,1,0,
  0,1,0,0,0,0,0,0, 0,0,1,0,0,0,0
};

static const unsigned char sq65[65] = {
  1,1,0,0,1,0,0,0, 0,1,1,0,0,0,1,0,
  1,0,0,0,0,0,0,0, 0,1,1,0,0,1,1,0,
  0,0,0,1,1,0,0,1, 1,0,0,0,0,0,0,0,
  0,1,0,1,0,0,0,1, 1,0,0,0,0,1,0,0,
  1
};

static const unsigned char sq11[11] = {
  1,1,0,1,1,1,0,0,0,1,0
};

/* bnx_mag_modl: compute |n| mod m, with fast path for m=64 */
static unsigned long bnx_mag_modl(const bignum_t *n, long m)
{
  long r;
  assert(n->size > 0);
  if (m == 64) return (unsigned long)(n->limb[0] & 63UL);
  r = bnmodl(n, m);
  if (r < 0) r = -r;
  return (unsigned long)(r % m);
}

/* bnx_maybe_square: quick filter using quadratic residue tables */
static int bnx_maybe_square(const bignum_t *x)
{
  if (BNZERO(x)) return 1;
  if (!sq64[bnx_mag_modl(x, 64)]) return 0;
  if (!sq63[bnx_mag_modl(x, 63)]) return 0;
  if (!sq65[bnx_mag_modl(x, 65)]) return 0;
  if (!sq11[bnx_mag_modl(x, 11)]) return 0;
  return 1;
}

/* fast approximate conversion of a bignum to a hardware double */
double bntod_approx(const bignum_t *n)
{
  double d; long long shift;
  const double limb_base = (double)LIMB_MAX + 1.0; /* 2^32 = 4294967296.0 */

  if (BNZERO(n)) return 0.0;

  /* the most significant limb */
  d = (double)n->limb[n->size - 1];

  /* blend in second limb if present to populate all mantissa bits */
  if (n->size > 1) {
    d = d * limb_base + (double)n->limb[n->size - 2];
    shift = (long long)(n->size - 2) * LIMB_BITS;
  } else {
    shift = (long long)(n->size - 1) * LIMB_BITS;
  }

  /* clamp shift to prevent ldexp exponent overflow */
  if (shift > 2 * DBL_MAX_EXP)  return n->isneg ? -HUGE_VAL : HUGE_VAL;
  if (shift < -2 * DBL_MAX_EXP) return 0.0;

  /* hardware floating-point scaling */
  d = ldexp(d, (int)shift);

  return n->isneg ? -d : d;
}

/* bnisqrt_initial_seed: hardware-accelerated overestimate for Newton-Raphson */
static bignum_t *bnisqrt_initial_seed(const bignum_t *n_abs)
{
  size_t w = bnwidthu(n_abs);
  bignum_t *x = NULL;
  const size_t MAX_EXACT_BITS = (size_t)(DBL_MANT_DIG - 1);

  if (w <= MAX_EXACT_BITS) {
    double d = fabs(bntod_approx(n_abs));
    double s = sqrt(d);
    x = dtobn(s + 1.0);
  } else {
    long long k = (long long)((w - MAX_EXACT_BITS) & ~(unsigned long long)1);
    bignum_t *n_top = bnashll(n_abs, -k);
    double d = fabs(bntod_approx(n_top));
    double s = sqrt(d);
    bignum_t *x_top = dtobn(s + 1.0);
    if (x_top) {
      x = bnashll(x_top, (k / 2));
      bnfree(x_top);
    }
    bnfree(n_top);
  }
  return x;
}

/* bnisqrt: exact integer square root of |n|.
 * |n| = root^2 + rem, root >= 0, rem >= 0. Returns 1 if rem == 0. */
int bnisqrt(const bignum_t *n, bignum_t **out_root, bignum_t **out_rem)
{
  bignum_t *n_abs, *x, *next_x, *q, *sum, *sq, *rem;
  int res;

  assert(n != NULL);
  assert(out_root != NULL);

  if (BNZERO(n)) {
    *out_root = bn0;
    if (out_rem) *out_rem = bn0;
    return 1;
  }

  n_abs = bnabs(n);
  x = bnisqrt_initial_seed(n_abs);

  for (;;) {
    q = bndiv(n_abs, x);
    sum = bnadd(x, q);
    bnfree(q);

    next_x = bnashll(sum, -1);
    bnfree(sum);

    if (bncmp(next_x, x) >= 0) {
      bnfree(next_x);
      break;
    }
    bnfree(x);
    x = next_x;
  }

  *out_root = x;

  sq = bnmul(x, x);
  rem = bnsub(n_abs, sq);
  bnfree(sq);
  bnfree(n_abs);

  res = BNZERO(rem);
  if (out_rem) *out_rem = rem;
  else bnfree(rem);
  return res;
}

/* bntrysqrt: check if |n| has an exact integer square root */
int bntrysqrt(const bignum_t *n, bignum_t **out_root)
{
  bignum_t *root = NULL, *rem = NULL;

  assert(n != NULL);

  if (BNZERO(n)) {
    if (out_root) *out_root = bn0;
    return 1;
  }

  if (!bnx_maybe_square(n)) return 0;

  bnisqrt(n, &root, &rem);

  if (BNZERO(rem)) {
    bnfree(rem);
    if (out_root) *out_root = root;
    else bnfree(root);
    return 1;
  }

  bnfree(rem);
  bnfree(root);
  return 0;
}

/* bnrtrysqrt_reduced: exact rational sqrt of nx/dx (assumed reduced).
 * Outputs are guaranteed to be in lowest terms. */
int bnrtrysqrt_reduced(const bignum_t *nx, const bignum_t *dx,
                       bignum_t **pnr, bignum_t **pdr)
{
  bignum_t *rn = NULL, *rd = NULL;

  assert(!BNZERO(dx) && !dx->isneg);

  if (!bntrysqrt(nx, &rn)) return 0;
  if (!bntrysqrt(dx, &rd)) { bnfree(rn); return 0; }

  /* if nx/dx are reduced, their sqrts are in lowest terms automatically */
  if (pnr) *pnr = rn; else bnfree(rn);
  if (pdr) *pdr = rd; else bnfree(rd);
  return 1;
}

/* bnrtrysqrt: exact rational sqrt of nx/dx (not necessarily reduced) */
int bnrtrysqrt(const bignum_t *nx, const bignum_t *dx,
               bignum_t **pnr, bignum_t **pdr)
{
  bignum_t *g, *nx_red, *dx_red;
  int res;

  assert(!BNZERO(dx) && !dx->isneg);

  g = bngcd(nx, dx);
  if (bncmp(g, bn1) == 0) {
    bnfree(g);
    return bnrtrysqrt_reduced(nx, dx, pnr, pdr);
  }

  nx_red = bndiv(nx, g);
  dx_red = bndiv(dx, g);
  bnfree(g);

  res = bnrtrysqrt_reduced(nx_red, dx_red, pnr, pdr);
  bnfree(nx_red);
  bnfree(dx_red);
  return res;
}

/* [esl+] inexact sqrt bundle */

/* returns square root of a normalized |n|/d ratio as a double */
double bnrsqrttod(const bignum_t *n, const bignum_t *d)
{
  long e; double m = bnrfrexp(n, d, &e);
  if (e % 2 != 0) { m *= 2.0; --e; }
  return bnrldexp(sqrt(fabs(m)), e / 2);
}

/* [esl] end of sqrt bundles */



/* [esl+] inexact trigonometry bundle */

#define BITMASK64(n) ((n) >= 64 ? ~(uint64_t)0 : (((uint64_t)1 << (n)) - 1))

double bnrlogtod(const bignum_t *n, const bignum_t *d);

/* log(|b|); returns -inf on b==0 */
double bnlogtod(const bignum_t *b)
{
  return bnrlogtod(b, (const bignum_t *)bn1);
}

/* log(|n|/d); returns -inf if n==0 */
double bnrlogtod(const bignum_t *n, const bignum_t *d)
{
  long e; double m = bnrfrexp(n, d, &e);
  return log(fabs(m)) + (double)e * TW_LN2;
}

/* [esl+] fast(er) comparison of two normalized rationals n1/d1 n2/d2; returns -1/0/1 */
int bnrcmp(const bignum_t *n1, const bignum_t *d1, const bignum_t *n2, const bignum_t *d2)
{
  int z1, z2, isneg1, isneg2, res;
  size_t c1, c2, s1, s2;
  bignum_t *p1, *p2;

  /* 0s amd signs */
  z1 = BNZERO(n1), z2 = BNZERO(n2);
  if (z1 && z2) return 0;
  isneg1 = n1->isneg, isneg2 = n2->isneg;
  if (z1) return isneg2 ? 1 : -1;
  if (z2) return isneg1 ? -1 : 1;
  if (isneg1 != isneg2) return isneg1 ? -1 : 1;

  /* limb count comparison; gap of 2 is large enough */
  c1 = n1->size + d2->size; c2 = d1->size + n2->size;
  if (c1 >= c2 + 2) return isneg1 ? -1 : 1;
  if (c2 >= c1 + 2) return isneg1 ? 1 : -1;

  /* bit width comparison; gap of 2 is large enough */
  s1 = bnwidthu(n1) + bnwidthu(d2);
  s2 = bnwidthu(d1) + bnwidthu(n2);
  if (s1 >= s2 + 2) return isneg1 ? -1 : 1;
  if (s2 >= s1 + 2) return isneg1 ? 1 : -1;

  /* cross-product fallback; signs are the same */
  p1 = bnmul(n1, d2); p2 = bnmul(d1, n2);
  res = bncmpabs(p1, p2);
  bnfree(p1); bnfree(p2);
  
  return isneg1 ? -res : res;
}


bignumll_t bnll(int64_t v)
{
  bignumll_t b; bnx_makell(&b, v);
  return b;
}

/* bitwise-not: n -> -(n+1) = -1-n */
bignum_t *
bnbitnot(const bignum_t *num)
{
  bignumll_t bl = bnll(-1);
  return bnsub(&bl, num);
}


/* 2-complement representation for the next limb [i] */
static limb_t bnx_2cget(const bignum_t *n, size_t i, limb_t *borrow)
{
  limb_t m = (i < n->size) ? n->limb[i] : (limb_t)0;
  if (!n->isneg) return m; /* positive: identity */
  /* negative: two's complement = ~m + borrow-in */
  m = ~m; m += *borrow;
  *borrow = (m < *borrow) ? 1 : 0; /* carry out */
  return m;
}

/* convert a two's-complement result limb back to sign+magnitude */
static limb_t bnx_2cput(limb_t v, int rneg, limb_t *carry)
{
  if (!rneg) return v;
  /* magnitude = ~v + *carry  (because -x = ~x+1, so |x| = ~tc+1) */
  v = ~v; v += *carry;
  *carry = (v < *carry) ? 1 : 0;
  return v;
}

static int bnx_andsign(int an, int bn) { return  an & bn; }
static int bnx_iorsign(int an, int bn) { return  an | bn; }
static int bnx_xorsign(int an, int bn) { return  an ^ bn; }

typedef limb_t (*limb_op_t)(limb_t a, limb_t b);
static limb_t bnx_andop(limb_t a, limb_t b) { return a & b; }
static limb_t bnx_iorop(limb_t a, limb_t b) { return a | b; }
static limb_t bnx_xorop(limb_t a, limb_t b) { return a ^ b; }

/* note: outn is a 'normal' size of the output; real output can be 1 longer */
static size_t
bnx_bitwise(bignum_t *r, const bignum_t *a, const bignum_t *b, limb_op_t op, int rneg, size_t n)
{
  limb_t ba = a->isneg ? 1 : 0; /* borrow for a's 2c conversion */
  limb_t bb = b->isneg ? 1 : 0; /* borrow for b's 2c conversion */
  limb_t bc = rneg ? 1 : 0;     /* carry for result's 2c inversion */
  size_t i, last_nz = 0;

  for (i = 0; i < n; i++) {
    limb_t la = bnx_2cget(a, i, &ba);
    limb_t lb = bnx_2cget(b, i, &bb);
    limb_t lv = (*op)(la, lb);
    r->limb[i] = bnx_2cput(lv, rneg, &bc);
    if (r->limb[i] != 0) last_nz = i;
  }

  /* if result is negative and bc still has a borrow, we need an extra limb */
  if (rneg && bc) {
    r->limb[n] = bc; /* bc == 1 here means we produced 2^(32n) */
    last_nz = n;
  }

  /* trim leading zeros */
  while (last_nz > 0 && r->limb[last_nz] == 0) last_nz--;
  if (r->limb[last_nz] == 0) return 0; /* result is zero */
  return last_nz + 1;
}

/* pre-compute the result size (allocate 1 more for overflow limb) */
static size_t bnx_out2csz(limb_op_t op, const bignum_t *a, const bignum_t *b)
{
  size_t na = a->size, nb = b->size;
  if (op == &bnx_andop) {
    if (!a->isneg && na <= nb) return na;
    if (!b->isneg && nb <= na) return nb;
  } else if (op == &bnx_iorop) {
    if (a->isneg && na <= nb) return na;
    if (b->isneg && nb <= na) return nb;
  }
  return na > nb ? na : nb;
}

bignum_t *
bnbitand(const bignum_t *a, const bignum_t *b)
{
  bignum_t *r;
  size_t outsz = bnx_out2csz(&bnx_andop, a, b);
  int rn = bnx_andsign(a->isneg, b->isneg);
  size_t actual;

  if (BNZERO(a) || BNZERO(b)) return bn0;

  NEWBN(r, outsz+1, "bnbitand");
  r->isneg = rn;
  ZERO_LIMBS(r->limb, outsz+1);

  actual = bnx_bitwise(r, a, b, &bnx_andop, rn, outsz);
  assert(actual <= outsz+1);
  RESIZE(r, actual); r->size = actual;
  return bnnormalize(r);
}

bignum_t *
bnbitior(const bignum_t *a, const bignum_t *b)
{
  bignum_t *r;
  size_t outsz = bnx_out2csz(&bnx_iorop, a, b);
  int rn = bnx_iorsign(a->isneg, b->isneg);
  size_t actual;

  if (BNZERO(a)) return bndup(b);
  if (BNZERO(b)) return bndup(a);

  NEWBN(r, outsz+1, "bnbitior");
  r->isneg = rn;
  ZERO_LIMBS(r->limb, outsz+1);

  actual = bnx_bitwise(r, a, b, &bnx_iorop, rn, outsz);
  assert(actual <= outsz+1);
  RESIZE(r, actual); r->size = actual;
  return bnnormalize(r);
}

bignum_t *
bnbitxor(const bignum_t *a, const bignum_t *b)
{
  bignum_t *r;
  size_t outsz = bnx_out2csz(&bnx_xorop, a, b);
  int rn = bnx_xorsign(a->isneg, b->isneg);
  size_t actual;

  if (BNZERO(a)) return bndup(b);
  if (BNZERO(b)) return bndup(a);

  NEWBN(r, outsz+1, "bnbitxor");
  r->isneg = rn;
  ZERO_LIMBS(r->limb, outsz+1);

  actual = bnx_bitwise(r, a, b, &bnx_xorop, rn, outsz);
  RESIZE(r, actual); r->size = actual;
  assert(actual <= outsz+1);
  return bnnormalize(r);
}

bignum_t *
bnbitash(const bignum_t *a, long cnt)
{
  /* left shift or any shift of a positive */
  if (cnt >= 0 || !a->isneg) {
    /* same as bnashl */
    return bnashll(a, (long_t)cnt);
  } else { /* right shift of a negative */
    bignum_t *r; long acnt = -cnt;
    size_t wds = (size_t)(acnt / LIMB_BITS);
    int bts = (int)(acnt % LIMB_BITS);
    
    /* calc 'sticky bit' */ 
    int sticky = 0; size_t i;
    for (i = 0; i < wds && i < a->size; ++i)
     if (a->limb[i]) { sticky = 1; break; }
    if (!sticky && bts > 0 && wds < a->size)
     if (a->limb[wds] & (((limb_t)1 << bts) - 1)) sticky = 1;

    r = bnashll(a, (long_t)cnt);
    if (sticky) { bignum_t *t = bnaddl(r, -1); bnfree(r); r = t; }

    return r;
  }
  /*NOTREACHED*/ return NULL;
}

long 
bnintlen(const bignum_t *n)
{
  /* SRFI-142 integer-length = bnwidths(n) - 1 (excludes sign bit) */
  size_t w = bnwidths(n);
  return (w == 0) ? 0 : (long)(w - 1);
}

long
bnbitc(const bignum_t *n)
{
  /* count 0-bits in negative, 1-bits otherwise */
  long cnt = 0; size_t i;

  if (BNZERO(n)) return 0;

  if (!n->isneg) {
    for (i = 0; i < n->size; i++) {
      limb_t v = n->limb[i];
      while (v) { ++cnt; v &= v-1; } /* Kernighan popcount */
    }
  } else {
    limb_t borrow = 1;
    for (i = 0; i < n->size; i++) {
      limb_t v = n->limb[i] - borrow;
      borrow = (v > n->limb[i]) ? 1 : 0;
      while (v) { ++cnt; v &= v-1; } /* Kernighan popcount */
    }
    /* borrow should be 0 since n != 0 */
  }

  return cnt;
}


/************* validating generic number syntax *************/

/* skips return a pointer after the part they were able to 
 * match; int *pflags is set to a combination of CNF_XXX */

#define CNF_DOTEXP 1  /* dot or exponent */
#define CNF_IMPART 2  /* imaginary part  */
#define CNF_INFNAN 4  /* infinity or nan */
#define CNF_POLAR  8  /* polar notation  */
#define CNF_NONR7  16 /* extended syntax */

/* expects radix to be 2, 8, 10, or 16 */
static char *skip_uinteger(const char *s, int radix)
{
  assert(radix >= 2 && radix <= 36);
  if (radix > 10) {
    char limit_lc = 'a' + radix - 10;
    char limit_uc = 'A' + radix - 10;
    while ((*s >= '0' && *s <= '9') ||
           (*s >= 'a' && *s <= limit_lc) ||
           (*s >= 'A' && *s <= limit_uc)) ++s;
  } else {
    char limit = '0' + radix;
    while (*s >= '0' && *s < limit) ++s;
  }
  return (char *)s;
}

/* errors: stops at start or exponent if it is invalid.
 * [cco] A DOT IS NOT DECIMAL-ONLY, although §7.1.1's grammar spells <decimal R>
 * for R=10 alone: §6.2.7 requires (string->number (number->string x r) r) to
 * give back x for r of 2, 8 and 16, so a reader that refuses 1.8 at radix 16
 * cannot round-trip what its own writer produced.  This file used to refuse
 * both halves and say so here; it writes them now, and the arms below are the
 * interpreter's (opt/n_tower.c), marker for marker: 'e' is a digit from radix
 * 15 up, so it ends an exponent only below that, and 'p' scales by a power of
 * two with its own exponent in radix ten. */
static char *skip_decimal(const char *s, int radix, int *pflags)
{
  int flags = 0;
  const char *t, *e;
  if (*s == '.') {
    flags = CNF_DOTEXP;
    t = skip_uinteger(s + 1, radix);
    if (t == s + 1) return (char *)s;
    s = t;
  } else {
    t = skip_uinteger(s, radix);
    if (t == s) return (char *)s;
    s = t;
    if (*s == '.') {
      flags = CNF_DOTEXP;
      s = skip_uinteger(s + 1, radix);
    }
  }
  if (radix < 15 && tolower(*s) == 'e') {
    flags = (radix == 10) ? CNF_DOTEXP : CNF_DOTEXP|CNF_NONR7;
    e = s + 1;
    if (*e == '+' || *e == '-') ++e;
    t = skip_uinteger(e, radix);
    if (t > e) s = t;
  } else if ((radix == 2 || radix == 4 || radix == 8 || radix == 16)
             && tolower(*s) == 'p') {
    flags = CNF_DOTEXP|CNF_NONR7;
    e = s + 1;
    if (*e == '+' || *e == '-') ++e;
    t = skip_uinteger(e, 10);
    if (t > e) s = t;
  }
  if (flags) *pflags |= flags;
  return (char *)s;
}

/* errors: stops at unparsed part or broken decimal exponent */
static char *skip_ureal(const char *s, int radix, int *pflags)
{
  const char *t; int flags = 0;
  if (radix == 2 || radix == 4 || radix == 8 || radix == 10) {
    t = skip_decimal(s, radix, &flags);
    if (t == s) return (char *)s;
    if (flags & CNF_DOTEXP) /* [.eEpP] */
      return *pflags |= flags, (char *)t;
  } else if (radix == 16) {
    t = skip_decimal(s, radix, &flags);
    if (t == s) return (char *)s;
    if (flags & CNF_DOTEXP) /* [.pP] */
      return *pflags |= flags, (char *)t;
  } else {
    t = skip_uinteger(s, radix);
    if (t == s) return (char *)s;
  }
  if (*t == '/') {
    const char *u = skip_uinteger(t + 1, radix);
    if (u > t + 1) return (char *)u;
  }
  return (char *)t;
}

/* errors: stops at start if no match */
static char *skip_infnan(const char *s, int *pflags)
{
  /* '+inf.0' | '-inf.0' | '+nan.0' | '-nan.0' */
  if (*s != '+' && *s != '-') return (char *)s;
  if (!((tolower((unsigned char)s[1]) == 'i' &&
         tolower((unsigned char)s[2]) == 'n' &&
         tolower((unsigned char)s[3]) == 'f') ||
        (tolower((unsigned char)s[1]) == 'n' &&
         tolower((unsigned char)s[2]) == 'a' &&
         tolower((unsigned char)s[3]) == 'n')))
    return (char *)s;
  if (s[4] != '.' || s[5] != '0') return (char *)s;
  *pflags |= CNF_INFNAN|CNF_DOTEXP;
  return (char *)(s + 6);
}

/* errors: stops at unparsed part or broken decimal exponent */
static char *skip_real(const char *s, int radix, int *pflags)
{
  const char *s0 = s, *t = skip_infnan(s, pflags);
  if (t > s) return (char *)t;
  if (*s == '+' || *s == '-') ++s;
  t = skip_ureal(s, radix, pflags);
  return (t > s) ? (char *)t : (char *)s0;
}

/* The tail of skip_complex: t is already past a real part, so what may
 * follow is an i, an @ for the polar form, or a second real part.  Three
 * paths reached this by a forward goto, which WCPL does not allow. */
static char *skip_complex_tail(const char *t, int radix, int *pflags)
{
  const char *u;
  if (tolower((unsigned char)*t) == 'i') 
    return *pflags |= CNF_IMPART, (char*)(t + 1);
  if (*t == '@') {
    u = skip_real(t + 1, radix, pflags);
    if (u > t + 1) return *pflags |= CNF_POLAR, (char *)u;
  }
  /* no polar or failed polar match: can still be cartesian */
  u = skip_infnan(t, pflags);
  if (u > t && tolower((unsigned char)*u) == 'i')
    return *pflags |= CNF_IMPART, (char *)(u + 1);
  /* ok, could be a cartesian still */
  if (*t == '+' || *t == '-') {
    if (tolower((unsigned char)t[1]) == 'i') 
      return *pflags |= CNF_IMPART, (char *)(t + 2);
    u = skip_ureal(t + 1, radix, pflags);
    if (u > t + 1 && tolower((unsigned char)*u) == 'i') 
      return *pflags |= CNF_IMPART, (char *)(u + 1);
  }
  /* no (valid) imaginary part: stop after real */
  return (char *)t;
}

/* errors: stops at unparsed part or broken decimal exponent */
static char *skip_complex(const char *s, int radix, int *pflags)
{
  const char *t;
  /* check for ifnans first */
  t = skip_infnan(s, pflags);
  if (t > s && tolower((unsigned char)*t) == 'i') 
    return *pflags |= CNF_IMPART, (char *)(t + 1);
  else if (t > s) return skip_complex_tail(t, radix, pflags);
  /* something else: purely imaginary: '+'/'-' ... 'i' */
  if (*s == '+' || *s == '-') {
    if (tolower((unsigned char)s[1]) == 'i') 
      return *pflags |= CNF_IMPART, (char *)(s + 2);
    t = skip_ureal(s + 1, radix, pflags);
    if (t > s + 1 && tolower((unsigned char)*t) == 'i') 
      return *pflags |= CNF_IMPART, (char*)(t + 1);
    else if (t > s + 1) return skip_complex_tail(t, radix, pflags);
  }
  /* none of the above: must start with real */
  t = skip_real(s, radix, pflags);
  if (t == s) return (char *)s; /* no match */
  return skip_complex_tail(t, radix, pflags);
}

/* returns start of complex part and sets radix/ie; returns NULL on errors */
static char *check_number(const char *s, int *pradix, int *pie, int *pflags)
{
  const char *s0 = s, *t;  
  int radix = 0, forceie = 0; /* -1=#i 1=#e */
  /* no empty inputs! */
  if (*s == 0) return NULL;
  /* parse prefix */
  while (s[0] == '#') {
    switch (s[1]) {
      case 'e': case 'E': forceie = 1;  s += 2; continue;
      case 'i': case 'I': forceie = -1; s += 2; continue;
      case 'b': case 'B': radix = 2;    s += 2; continue;
      case 'o': case 'O': radix = 8;    s += 2; continue;
      case 'd': case 'D': radix = 10;   s += 2; continue;
      case 'x': case 'X': radix = 16;   s += 2; continue;
    }
    break;
  }
  /* there should be at most 2 prefixes of different kind */
  if (s > s0 + 4) return NULL;
  if (s == s0 + 4 && !(radix * forceie)) return NULL;
  /* ok, now the number itself ... */
  if (!radix && pradix != NULL) radix = *pradix;
  t = skip_complex(s, radix ? radix : 10, pflags);
  /* no unparsed parts! */
  if (t == s || *t != 0) return NULL;
  /* valid syntax, can proceed */
  if (pradix != NULL && radix) *pradix = radix;
  if (pie != NULL && forceie) *pie = forceie;
  return (char *)s; 
}


/*************** string - double conversions **************/

int strncmp_ci(const char *s1, const char *s2, size_t n) 
{ 
  int c1, c2, d = 0; const char *e1 = s1+n;
  do { c1 = *s1++; c2 = *s2++; d = (int)((unsigned)tolower(c1) - (unsigned)tolower(c2)); } 
  while (!d && c1 && c2 && s1 < e1);
  return d;
}

/* clears errno and sets it to EDOM or ERANGE on error */
double strtofn(const char *str, int radix, char **ep)
{
  double x; char *e = (char *)str; errno = 0;
  /* [cco] n.c's strtodn, which is what the interpreter's tower reads with:
     radix 10 is strtod and a power-of-two radix is po2b_atod.  Anything else
     has no inexact syntax at all and reports EDOM below, where this used to
     assert(0) -- and a release build then returned a NaN. */
  if (radix == 10) x = dec_strtod(str, &e);
  else if (radix == 2) x = po2b_atod(str, &e, 1);
  else if (radix == 4) x = po2b_atod(str, &e, 2);
  else if (radix == 8) x = po2b_atod(str, &e, 3);
  else if (radix == 16) x = po2b_atod(str, &e, 4);
  else { x = HUGE_VAL-HUGE_VAL; e = (char *)str; }
  if (str == e) errno = EDOM;
  else if (errno == ERANGE) errno = 0; /* allow over/underflow */
  else if (errno) errno = EDOM; 
  if (ep) *ep = e;
  return x;
}

/* check if x is not normally printed with a sign */
int fnsignless(double x)
{
  if (x != x || x <= -HUGE_VAL || HUGE_VAL <= x) return 0;
  if (x == 0.0 && tw_zeroneg(x)) return 0;
  return x >= 0.0;
}

/* add safety margin for "0.", "e-", etc. */
#define FN_DEC_BUFSIZE (DBL_DIG+20)

/* measure max. size of the buffer needed for printing */
size_t fnfmtsize(int radix)
{
  assert(radix >= 2 && radix <= 36);
  /* [cco] 0 means "an inexact cannot be written in this radix", which is what
     fntostr answers NULL for; the power-of-two radices now have an answer, and
     their worst case is the one po2b_dtoa asserts on. */
  if (radix == 10) return FN_DEC_BUFSIZE;                /* estimated up */
  if (radix == 2 || radix == 4 || radix == 8 || radix == 16) return GN_BUFSIZE;
  return 0;
}

/* format finite x into buffer; len should be at least as calculated by 
 * fnfmtsize; returns buffer (prints left-to-right) or NULL on wrong radix */
/* [cco] THE SAME TEXT THE INTERPRETER WRITES.  This used to be one %.*g at
   DBL_DIG+2, which spells 0.1 as 0.10000000000000001 and 1e30 as 1e+30, where
   Skint writes 0.1 and 1e30: n.c's dntostr asks for DN_DECIMAL_DIG-1 digits,
   keeps them if they read back as the same double, and strips the + and the
   leading zeros from the exponent.  That is reproduced here, with dntostr's
   mode 'g' and no precision, which is all this entry's callers want.  The
   power-of-two radices go to po2b_dtoa, as dntostr's own arms do. */
char *fntostr(char *buf, size_t len, double x, int radix)
{
  char *res = buf;
  char *s;
  int bbits;
  assert(len >= fnfmtsize(radix));
  if (radix == 2 || radix == 4 || radix == 8 || radix == 16) {
    bbits = (radix == 2) ? 1 : (radix == 4) ? 2 : (radix == 8) ? 3 : 4;
    return po2b_dtoa(x, buf, len, bbits, (radix == 16) ? 'p' : 'e', 'g', -1);
  }
  if (radix != 10) return NULL;
  sprintf(buf, "%.*g", DN_DECIMAL_DIG-1, x);
  if (dec_strtod(buf, NULL) != x) sprintf(buf, "%.*g", DN_DECIMAL_DIG, x);
  for (s = buf; *s != 0; ++s) { if (*s == '.' || *s == 'e') break; }
  if (*s == '.' || *s == 'e') {
    if (*s == '.') s = strchr(s+1, 'e');
    if (s != NULL) { /* remove + and leading 0s from the exponent */
      char *t = ++s;
      if (*s == '-') ++s, ++t;
      while (*s == '+' || (*s == '0' && s[1])) ++s;
      while (*s) *t++ = *s++;
      *t = 0;
    }
  } else { /* make sure either . or e is always there */
    *s++ = '.'; *s++ = '0'; *s = 0;
  }
  return res;
}


/*************** generic number representation **************/

/* part of a number */
typedef union { 
  long fix; 
  bignum_t *big;
  double flo;
} nump_t;

typedef unsigned short numt_t;

/* numerical type */
#define NUMT_NONE (0)
#define NUMT_FIX  (1)
#define NUMT_BIG  (2)
#define NUMT_FLO  (3)
#define NUMT_MKRAT(nt, dt) ((dt)<<2|(nt))   /* if denominator is NONE, bit-compatible with integer */
#define NUMT_RAT_N(rt)((rt) & 3)            /* numerator type part of the rational type */
#define NUMT_RAT_D(rt)(((rt)>>2) & 3)       /* denominator type part of the rational type */
#define NUMT_MKCOM(rt, it) ((it)<<4|(rt))   /* if imag. part type is NONE, bit-compatible with real */
#define NUMT_COM_R(ct)((ct) & 15)           /* real type part of the complex type */
#define NUMT_COM_I(ct)(((ct)>>4) & 15)      /* imaginary type part of the rational type */
#define NUMT_SS_MASK  (3)                   /* types of single-slot numbers (or parts) */
#define NUMT_DS_MASK  (15)                  /* types of double-slot numbers (or parts) */

/* numbers contain up to 4 parts, depending on type:
 * fixnum, flonum, bignum: nump_t[1]
 * ratnum: nump_t[2]
 * rectnum: nump_t[4]  (pair of ratnums or simple integers)
 * compnum: nump_t[4]  (pair of flonums in slots [0] and [2])
 * numerator and real parts precede denomonator/imaginary parts
 * parts of complex numbers always take two slots each */ 

/* reporting errors */
#define setfail(e) (errno = (e), NUMT_NONE)

/* working with elementary numbers */
/* [0]. rather than ->, so that these take an array of slots as readily as a
 * pointer to one: WCPL does not decay an array to a pointer by itself, and
 * the callers pass both. */
#define isfix(xt)     ((xt) == NUMT_FIX)
#define getfix(xp)    ((xp)[0].fix)
#define setfix(pz, z) ((pz)[0].fix = (z), NUMT_FIX)
#define isbig(xt)     ((xt) == NUMT_BIG)
#define getbig(xp)    ((xp)[0].big)
#define setbig(pz, z) ((pz)[0].big = (z), NUMT_BIG) 
#define isflo(nt)     ((nt) == NUMT_FLO)
#define getflo(xp)    ((xp)[0].flo)
#define setflo(pz, z) ((pz)[0].flo = (z), NUMT_FLO)



/* free memory taken by a number */
/* Not file-local: the fatnum cover layer is outside this file -- Skint
 * keeps it inside n_tower.c, the Scheme runtime keeps it in $srtm --
 * and a fatnum owns its parts, so whoever holds one has to be able to
 * release them.  Same for gnumlog and gnumlogn below, which the covers
 * fnlog and fnlogn stand on. [cco] */
void numfini(numt_t xt, nump_t *xp)
{
  /* only bignums need freeing */
  if ((xt & NUMT_SS_MASK) == NUMT_BIG) bnfree(xp->big); 
  xt >>= 2; if (!xt) return; else ++xp;
  if ((xt & NUMT_SS_MASK) == NUMT_BIG) bnfree(xp->big);
  xt >>= 2; if (!xt) return; else ++xp;
  if ((xt & NUMT_SS_MASK) == NUMT_BIG) bnfree(xp->big);
  xt >>= 2; if (!xt) return; else ++xp;
  if ((xt & NUMT_SS_MASK) == NUMT_BIG) bnfree(xp->big);
}

/* calling conventions:
 * number type identifies what slots of a number are in use
 * input numbers are normalized and owned by the caller; there can be type restrictions
 * output number is not intitialized initially, will be fresh and normalized on return,
 * so the caller later should either take ownership of it or numfini() it */

/* duplicate a number and return a fresh copy owhed by the caller */
numt_t numdup(nump_t *yp, numt_t xt, const nump_t *xp)
{
  numt_t yt = xt;
  assert(xt);  /* NONE number */
  /* only bignums need to ne duplicated */
  if ((xt & NUMT_SS_MASK) == NUMT_BIG) yp->big = bndup(xp->big); else yp[0] = xp[0];
  xt >>= 2; if (!xt) return yt; else ++xp, ++yp;
  if ((xt & NUMT_SS_MASK) == NUMT_BIG) yp->big = bndup(xp->big); else yp[0] = xp[0];
  xt >>= 2; if (!xt) return yt; else ++xp, ++yp;
  if ((xt & NUMT_SS_MASK) == NUMT_BIG) yp->big = bndup(xp->big); else yp[0] = xp[0];
  xt >>= 2; if (!xt) return yt; else ++xp, ++yp;
  if ((xt & NUMT_SS_MASK) == NUMT_BIG) yp->big = bndup(xp->big); else yp[0] = xp[0];
  return yt;
}

/* move number in memory (ownership goes with it) */
numt_t nummove(nump_t *yp, numt_t xt, const nump_t *xp)
{
  numt_t yt = xt;
  assert(xt);  /* NONE number */
  yp[0] = xp[0]; xt >>= 2; if (!xt) return yt; else ++xp, ++yp;
  yp[0] = xp[0]; xt >>= 2; if (!xt) return yt; else ++xp, ++yp;
  yp[0] = xp[0]; xt >>= 2; if (!xt) return yt; else ++xp, ++yp;
  yp[0] = xp[0];
  return yt;
}

/* numerical comparisons (needed for inexacts) */
typedef enum { NCMP_LT, NCMP_LE, NCMP_EQ, NCMP_GE, NCMP_GT } ncmp_t;


/* Every operation below answers NUMT_NONE for a NUMT_NONE argument rather
 * than asserting on it: such an argument is a failure that happened earlier,
 * and this is what carries it to the caller through any number of steps.
 * numdup, nummove and numfini are the exceptions, and keep their asserts. */

/**************** generic integer arithmetics ***************/

/* Put a fresh bignum in a slot, as a fixnum when it fits.  Takes ownership:
 * the bignum is freed when it is not the thing stored. */
static numt_t setbnorm(nump_t *zp, bignum_t *b)
{
  numt_t zt;
  if (bnwidths(b) > FIXNUM_WIDTH) return setbig(zp, b);
  zt = setfix(zp, bntol(b));
  bnfree(b);
  return zt;
}

/* NB: in normal form, only integers out of fixnum range are represented as bignums */

#define NUMT_IS_INTNUM(nt) ((nt) == NUMT_FIX || (nt) == NUMT_BIG)

/* x <=> y, returns -1/0/1 */
int intcmp(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return (errno = EDOM), 0;
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */
  if (isfix(xt) && isfix(yt)) {
    long x = getfix(xp), y = getfix(yp);
    return (x < y) ? -1 : (x > y);
  } else if (isfix(xt)) { /* yt is big */
    return -bnsign(getbig(yp)); /* y is out of fixnum range */
  } else if (isfix(yt)) { /* xt is big */
    return bnsign(getbig(xp)); /* x is out of fixnum range */
  } else { /* both big */
    return bncmp(getbig(xp), getbig(yp));
  }
  /*NOTREACHED*/ return 0;
}

/* x == y */
int inteq(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return (errno = EDOM), 0;
  return intcmp(xt, xp, yt, yp) == 0;
}
/* #define inteq(xt, xp, yt, yp) (intcmp(xt, xp, yt, yp) == 0) */

/* x < y */
int intless(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return (errno = EDOM), 0;
  return intcmp(xt, xp, yt, yp) < 0;
}
/* #define intless(xt, xp, yt, yp) (intcmp(xt, xp, yt, yp) < 0) */

#define bneql(b, l) (0 == bncmpl(b, l))

/* odd(x) */
int intodd(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  if (isfix(xt)) return (getfix(xp) & 1) != 0;
  else return bnodd(getbig(xp));
  /*NOTREACHED*/ return 0;
}

/* z = -x */
numt_t intneg(nump_t *zp, numt_t xt, const nump_t *xp)
{
  numt_t zt = NUMT_NONE;
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  if (isfix(xt)) {
    long z = -getfix(xp); /* NB: -FIXNUM_MIN > FIXNUM_MAX */
    if (z <= FIXNUM_MAX) zt = setfix(zp, z);
    else zt = setbig(zp, ltobn(z));
  } else if (bneql(getbig(xp), FIXNUM_MAX+1)) {
    zt = setfix(zp, FIXNUM_MIN);
  } else {
    zt = setbig(zp, bnneg(getbig(xp)));
  }
  return zt;
}

/* z = |x| */
numt_t intabs(nump_t *zp, numt_t xt, const nump_t *xp)
{
  numt_t zt = NUMT_NONE;
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  if (isfix(xt)) {
    long z = labs(getfix(xp)); /* NB: labs(FIXNUM_MIN) > FIXNUM_MAX */
    if (z <= FIXNUM_MAX) zt = setfix(zp, z);
    else zt = setbig(zp, ltobn(z));
  } else {
    zt = setbig(zp, bnabs(getbig(xp)));
  }
  return zt;
}

/* sign(x) (-1 0 +1) */
int intsign(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  if (isfix(xt)) return getfix(xp) ? (getfix(xp) < 0 ? -1 : 1) : 0;
  else return bnsign(getbig(xp));
  /*NOTREACHED*/ return 0;
}

/* z = x + y */
numt_t intadd(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  numt_t zt = NUMT_NONE;
  bignum_t *bz;
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */
  if (isfix(xt)) {
    if (isfix(yt)) {
      long z = getfix(xp) + getfix(yp);
      if (z >= FIXNUM_MIN && z <= FIXNUM_MAX) zt = setfix(zp, z);
      else zt = setbig(zp, ltobn(z));
      return zt;
    } else {
      bz = bnaddl(getbig(yp), getfix(xp));
    }
  } else {
    if (isfix(yt)) bz = bnaddl(getbig(xp), getfix(yp));
    else bz = bnadd(getbig(xp), getbig(yp));
  }
  zt = setbnorm(zp, bz);
  return zt;
}

/* z = x - y */
numt_t intsub(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  numt_t zt = NUMT_NONE;
  bignum_t *bz;
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */
  if (isfix(xt)) {
    if (isfix(yt)) {
      long z = getfix(xp) - getfix(yp);
      if (z >= FIXNUM_MIN && z <= FIXNUM_MAX) zt = setfix(zp, z);
      else zt = setbig(zp, ltobn(z));
      return zt;
    } else {
      bignum_t *bt = bnaddl(getbig(yp), -getfix(xp));  /* no bnsubl */
      bz = bnneg(bt); /* no in-place sign change */
      bnfree(bt);
    }
  } else {
    if (isfix(yt)) bz = bnaddl(getbig(xp), -getfix(yp));
    else bz = bnsub(getbig(xp), getbig(yp));
  }
  zt = setbnorm(zp, bz);
  return zt;
}

/* z = x * y */
numt_t intmul(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  numt_t zt = NUMT_NONE;
  bignum_t *bz;
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */
  if (isfix(xt)) {
    if (isfix(yt)) {
      int64_t z = (int64_t)getfix(xp) * (int64_t)getfix(yp);
      if (z >= FIXNUM_MIN && z <= FIXNUM_MAX) zt = setfix(zp, (long)z);
      else zt = setbig(zp, lltobn(z));
      return zt;
    } else {
      bz = bnmull(getbig(yp), getfix(xp));
    }
  } else {
    if (isfix(yt)) bz = bnmull(getbig(xp), getfix(yp));
    else bz = bnmul(getbig(xp), getbig(yp));
  }
  zt = setbnorm(zp, bz);
  return zt;
}

/* z = truncate(x/y) (truncate-quotient, a.k.a. quotient) */
numt_t intquo(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  numt_t zt = NUMT_NONE;
  bignum_t *bz;
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */
  if (isfix(yt) && !getfix(yp)) return setfail(EDOM); /* zero division */
  if (isfix(xt)) {
    if (isfix(yt)) {
      long x = getfix(xp), y = getfix(yp), q = x / y;
      if (q <= FIXNUM_MAX) zt = setfix(zp, q);
      else zt = setbig(zp, ltobn(q)); /* FIXNUM_MIN/-1 > FIXNUM_MAX */
    } else if (getfix(xp) == FIXNUM_MIN && bneql(getbig(yp), FIXNUM_MAX+1)) {
      zt = setfix(zp, -1);
    } else {
      zt = setfix(zp, 0);
    }
    return zt; 
  } else {
    if (isfix(yt)) bz = bndivl(getbig(xp), getfix(yp));
    else bz = bndiv(getbig(xp), getbig(yp));
  }
  zt = setbnorm(zp, bz);
  return zt;
}

/* z = x-truncate(x/y) (truncate-remainder, a.k.a. remainder) */
numt_t intrem(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  numt_t zt = NUMT_NONE;
  bignum_t *bz;
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */
  if (isfix(yt) && !getfix(yp)) return setfail(EDOM); /* zero division */
  if (isfix(xt)) {
    if (isfix(yt)) {
      long x = getfix(xp), y = getfix(yp), r = x % y;
      zt = setfix(zp, r);
    } else if (getfix(xp) == FIXNUM_MIN && bneql(getbig(yp), FIXNUM_MAX+1)) {
      zt = setfix(zp, 0);
    } else {
      zt = setfix(zp, getfix(xp));
    }
    return zt;
  } else {
    if (isfix(yt)) {
      zt = setfix(zp, bnmodl(getbig(xp), getfix(yp)));
      return zt;
    } else {
      bz = bnmod(getbig(xp), getbig(yp));
    }
  }
  zt = setbnorm(zp, bz);
  return zt;
}

/* z = floor(x/y)  (floor-quotient, pair for modulo) */
numt_t intfquo(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  numt_t zt = NUMT_NONE;
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */
  if (isfix(yt) && !getfix(yp)) return setfail(EDOM); /* zero division */
  if (isfix(xt)) {
    if (isfix(yt)) {
      long x = getfix(xp), y = getfix(yp), q = x / y, r = x % y;
      if ((r < 0 && y > 0) || (r > 0 && y < 0)) q -= 1;
      if (q >= FIXNUM_MIN && q <= FIXNUM_MAX) zt = setfix(zp, q);
      else zt = setbig(zp, ltobn(q)); /* FIXNUM_MIN/-1 > FIXNUM_MAX */
    } else {
      /* |y| exceeds every fixnum, so the quotient is 0 towards zero and
       * -1 away from it; this covers FIXNUM_MIN over FIXNUM_MAX+1 too */
      long x = getfix(xp);
      int xsign = (x < 0) ? -1 : (x > 0 ? 1 : 0);
      zt = setfix(zp, (xsign != 0 && xsign != intsign(yt, yp)) ? -1 : 0);
    }
    return zt; 
  } else {
    bignum_t *bq;
    if (isfix(yt)) {
      long y = getfix(yp), r; 
      bq = bndmodl(&r, getbig(xp), getfix(yp));
      if ((r < 0 && y > 0) || (r > 0 && y < 0)) {
        bignum_t *bt = bq; bq = bnsub(bt, bn1), bnfree(bt);
      }
    } else {
      bignum_t *bx = getbig(xp), *by = getbig(yp), *br;
      int sy = bnsign(by), sr;
      bq = bndmod(&br, bx, by); sr = bnsign(br);
      if ((sr < 0 && sy > 0) || (sr > 0 && sy < 0)) {
        bignum_t *bt = bq; bq = bnsub(bt, bn1), bnfree(bt);
      }
      bnfree(br);
    }
    zt = setbnorm(zp, bq);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = x-floor(x/y)  (floor-remainder, a.k.a. modulo) */
numt_t intfrem(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  numt_t zt = NUMT_NONE;
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */
  if (isfix(yt) && !getfix(yp)) return setfail(EDOM); /* zero division */
  if (isfix(xt)) {
    if (isfix(yt)) {
      long x = getfix(xp), y = getfix(yp), r = x % y;
      if ((r < 0 && y > 0) || (r > 0 && y < 0)) r += y;
      assert(r >= FIXNUM_MIN && r <= FIXNUM_MAX);
      zt = setfix(zp, r);
    } else {
      /* |y| exceeds every fixnum, so the remainder is x where the signs
       * agree and x+y where they do not */
      long x = getfix(xp);
      int xsign = (x < 0) ? -1 : (x > 0 ? 1 : 0);
      int ysign = intsign(yt, yp);
      if ((xsign < 0 && ysign > 0) || (xsign > 0 && ysign < 0))
        zt = intadd(zp, xt, xp, yt, yp);
      else zt = setfix(zp, x);
    }
    return zt; 
  } else {
    int ysign, zsign;
    if (isfix(yt)) zt = setfix(zp, bnmodl(getbig(xp), getfix(yp)));
    else zt = setbig(zp, bnmod(getbig(xp), getbig(yp)));
    ysign = intsign(yt, yp), zsign = intsign(zt, zp);
    if (zsign != 0 && ysign != zsign) { /* an exact multiple needs no adjustment */
      numt_t tt; nump_t tp[1];
      tt = zt; tp[0] = zp[0];
      zt = intadd(zp, tt, tp, yt, yp);
      numfini(tt, tp);
    }
  }
  if (!isfix(zt) && bnwidths(getbig(zp)) <= FIXNUM_WIDTH) {
    bignum_t *bz = getbig(zp);
    zt = (setfix(zp, bntol(bz))), bnfree(bz);
  }
  return zt;
}

/* q = floor(sqrt(x)), r = x-floor(sqrt(x)) x >= 0 */
void intsqrt(numt_t *pqt, nump_t *qp, numt_t *prt, nump_t *rp, numt_t xt, const nump_t *xp)
{
  /* getfix on a bignum slot reads the pointer as a long, which is negative
   * as often as not where a long is 32 bits wide */
  if (!xt) { errno = EDOM; *pqt = *prt = NUMT_NONE; return; }
  assert(NUMT_IS_INTNUM(xt) && intsign(xt, xp) >= 0);  /* non-natural number */
  if (isfix(xt)) {
    long x = getfix(xp), q;
    for (q = 1; q*q > x || x > q*(q+2); q = (q + x/q)/2);
    *pqt = setfix(qp, q), *prt = setfix(rp, x-q*q);
  } else {
    bignum_t *bx = getbig(xp), *bq = NULL, *br = NULL;
    bnisqrt(bx, &bq, &br); assert(bq != NULL && br != NULL);
    *pqt = setbnorm(qp, bq);
    *prt = setbnorm(rp, br);
  }  
}

/* z = gcd(x, y) */
numt_t intgcd(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  numt_t zt = NUMT_NONE;
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */
  if (isfix(yt) && isbig(xt)) {
    numt_t tt = xt; const nump_t *tp = xp;
    xt = yt, yt = tt; xp = yp, yp = tp;
  }
  if (isfix(xt)) {
    long lx = labs(getfix(xp)), ly, lt;
    if (lx == 0) return intabs(zp, yt, yp);
    ly = isfix(yt) ? labs(getfix(yp)) : labs(bnmodl(getbig(yp), lx));
    if (lx < ly) lt = lx, lx = ly, ly = lt;
    while (ly) lt = ly, ly = lx % ly, lx = lt;
    if (lx <= FIXNUM_MAX) zt = setfix(zp, lx);
    else zt = setbig(zp, ltobn(lx));
  } else /* both are big */ {
    bignum_t *bz = bngcd(getbig(xp), getbig(yp));
    zt = setbnorm(zp, bz);
  }
  return zt;
}

/* z = x^y, y >= 0 */
numt_t intexptu(nump_t *zp, numt_t xt, const nump_t *xp, ulong_t y)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  /* x^0 = 1 (for all x, including 0) */
  if (y == 0) return setfix(zp, 1);
  /* x^1 = x for all x */
  if (y == 1) return numdup(zp, xt, xp);
  /* more special cases */
  if (isfix(xt)) {
    long x = getfix(xp);
    /* 0^y = 0 for y >= 0 */
    if (x == 0) return setfix(zp, 0); 
    /* 1^y = 1 */
    if (x == 1) return setfix(zp, 1); 
    /* -1^y = -1 if x is odd, 1 otherwise */
    if (x == -1) return (y & 1) ? setfix(zp, -1) : setfix(zp, 1);
    /* 2^y = ash(1, y) if y > 0, shortcut */
    if (x == 2 && y < FIXNUM_WIDTH-1) return setfix(zp, 1L << (long)y);
    { /* do it via intmul in hope we won't overflow into bignums */ 
      nump_t ap[1]; numt_t at = numdup(ap, xt, xp);
      numt_t zt = setfix(zp, 1);
      while (y > 0) {
        if (y & 1) {
          nump_t tp[1]; numt_t tt = intmul(tp, zt, zp, at, ap);
          numfini(zt, zp); zt = nummove(zp, tt, tp);
        }
        y >>= 1;
        if (y > 0) {
          nump_t tp[1]; numt_t tt = intmul(tp, at, ap, at, ap);
          numfini(at, ap); at = nummove(ap, tt, tp);
        }
      }
      numfini(at, ap);
      return zt;
    }
  } else { /* bignum case */    
    return setbig(zp, bnexptull(getbig(xp), y));
  }
  /*NOTREACHED*/ return 0;
}

/* z = ~x */
numt_t intnot(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  if (isfix(xt)) {
    long x = getfix(xp), z = ~x;
    if (z >= FIXNUM_MIN && z <= FIXNUM_MAX) return setfix(zp, z);
    return setbig(zp, ltobn(z));
  } else {
    numt_t zt; bignum_t *bz = bnbitnot(getbig(xp)); 
    zt = setbnorm(zp, bz);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = x & y */
numt_t intand(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */

  if (isfix(xt) && isfix(yt)) return setfix(zp, getfix(xp) & getfix(yp));
  else if (isfix(xt) && getfix(xp) == 0) return setfix(zp, 0);
  else if (isfix(yt) && getfix(yp) == 0) return setfix(zp, 0);
  else if (isfix(xt) && getfix(xp) == -1) return numdup(zp, yt, yp);
  else if (isfix(xt) && getfix(xp) == -1) return numdup(zp, xt, xp);
  else {
    numt_t zt; bignumll_t blx, bly; 
    bignum_t *bx = isfix(xt) ? bnx_makell(&blx, getfix(xp)) : getbig(xp);
    bignum_t *by = isfix(yt) ? bnx_makell(&bly, getfix(yp)) : getbig(yp);
    bignum_t *bz = bnbitand(bx, by);
    zt = setbnorm(zp, bz);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = x | y */
numt_t intior(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */

  if (isfix(xt) && isfix(yt)) return setfix(zp, getfix(xp) | getfix(yp));
  else if (isfix(xt) && getfix(xp) == 0) return numdup(zp, yt, yp);
  else if (isfix(yt) && getfix(yp) == 0) return numdup(zp, xt, xp);
  else if (isfix(xt) && getfix(xp) == -1) return setfix(zp, -1);
  else if (isfix(yt) && getfix(yp) == -1) return setfix(zp, -1);
  else {
    numt_t zt; bignumll_t blx, bly; 
    bignum_t *bx = isfix(xt) ? bnx_makell(&blx, getfix(xp)) : getbig(xp);
    bignum_t *by = isfix(yt) ? bnx_makell(&bly, getfix(yp)) : getbig(yp);
    bignum_t *bz = bnbitior(bx, by);
    zt = setbnorm(zp, bz);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = x ^ y */
numt_t intxor(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */

  if (isfix(xt) && isfix(yt)) return setfix(zp, getfix(xp) ^ getfix(yp));
  else if (isfix(xt) && getfix(xp) == 0) return numdup(zp, yt, yp);
  else if (isfix(yt) && getfix(yp) == 0) return numdup(zp, xt, xp);
  else if (isfix(xt) && getfix(xp) == -1) return intnot(zp, yt, yp);
  else if (isfix(yt) && getfix(yp) == -1) return intnot(zp, xt, xp);
  else {
    numt_t zt; bignumll_t blx, bly; 
    bignum_t *bx = isfix(xt) ? bnx_makell(&blx, getfix(xp)) : getbig(xp);
    bignum_t *by = isfix(yt) ? bnx_makell(&bly, getfix(yp)) : getbig(yp);
    bignum_t *bz = bnbitxor(bx, by);
    zt = setbnorm(zp, bz);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = x << y, right on negative y */
numt_t intash(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  assert(NUMT_IS_INTNUM(yt));  /* non-integer number */
  
  if (isfix(xt) && getfix(xp) == 0) return setfix(zp, 0);
  else if (isfix(yt) && getfix(yp) == 0) return numdup(zp, xt, xp);
  else if (isbig(yt)) {
    if (bnsign(getbig(yp)) < 0) return setfix(zp, intsign(xt, xp) < 0 ? -1 : 0);
    else return setfail(EDOM); /* out of memory */
  } else {
    numt_t zt; bignum_t blx; bignum_t *bx, *bz;
    long y = getfix(yp);
    if (isfix(xt)) {
      long x = getfix(xp);
      if (y < 0) {
        long ay = -y;
        /* ay, not y: y is negative here, so the guard never held, and the
         * shift below ran with a count the hardware does not have */
        if (ay >= FIXNUM_WIDTH) return setfix(zp, x < 0 ? -1 : 0);
        if (x >= 0) return setfix(zp, x >> ay);
        return setfix(zp, -(((-x-1) >> ay) + 1));
      } else { /* y > 0 */
        if (y >= BIGNUM_MAX_BITS) return setfail(EDOM); /* out of memory */
        if (y < FIXNUM_WIDTH - 1) { 
          long z = x << y; if ((z >> y) == x) return setfix(zp, z); 
        } /* else fall thru */
      }
    }
    bx = isfix(xt) ? bnx_makell(&blx, getfix(xp)) : getbig(xp);
    bz = bnbitash(bx, y);
    zt = setbnorm(zp, bz);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = integer-length(x); always returns fixnum */
numt_t intlen(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */

  if (isfix(xt)) {
    unsigned long v = (unsigned long)(getfix(xp) >= 0 ? getfix(xp) : ~getfix(xp));
    long len = 0;
    while (v) { ++len; v >>= 1; }
    return setfix(zp, len);
  } else {
    long len = bnintlen(getbig(xp));
    return setfix(zp, len);
  }
  /*NOTREACHED*/ return 0;
}

/* z = bit-count(x); always returns fixnum */
numt_t intbitc(nump_t *zp, numt_t xt, const nump_t *xp)
{
  long cnt = 0;
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */

  if (isfix(xt)) {
    unsigned long v = (unsigned long)(getfix(xp) >= 0 ? getfix(xp) : ~getfix(xp));
    while (v) { ++cnt; v &= v - 1; } /* Kernighan popcount */
  } else {
    cnt = bnbitc(getbig(xp));
  }
  return (cnt <= FIXNUM_MAX) ? setfix(zp, cnt) : setfail(EDOM);
}


/* returns NUMT_NONE and sets errno on failure */
numt_t strtoint(nump_t *zp, const char *str, char **endptr, int radix)
{
  char *ep = NULL;
  numt_t zt = NUMT_NONE;
  bignum_t *bn;
  assert(str); assert(radix >= 2 && radix <= 36);
  /* Everything is parsed by strtobn and then normalised down, rather than
     trying strtol first: strtol cannot be relied on to report overflow.
     WCPL's wraps silently and leaves errno alone, so "4294967295" came
     back as the fixnum -1 and "70368744177649" as -15. */
  errno = 0;
  bn = strtobn(str, &ep, radix);
  if (bn != NULL && errno == 0 && ep != NULL && ep > str && !isdigit(*ep)) {
    zt = setbnorm(zp, bn);
  } else {
    if (bn != NULL) bnfree(bn);
    zt = setfail(EDOM);
  }
  if (endptr != NULL) *endptr = ep;
  return zt;
}


/* # of chars needed for x in radix, including '-' for negs and '\0' */
size_t intfmtsize(numt_t xt, const nump_t *xp, int radix)
{
  assert(radix >= 2 && radix <= 36);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  if (isfix(xt)) {
    /* quick estimate */
    if (radix < 4)       return FIXNUM_WIDTH/1+3;
    else if (radix < 8)  return FIXNUM_WIDTH/2+3;
    else if (radix < 16) return FIXNUM_WIDTH/3+3;
    else if (radix < 32) return FIXNUM_WIDTH/4+3;
    else                 return FIXNUM_WIDTH/5+3;
  } else {
    return bnfmtsize(getbig(xp), radix);
  }
  /*NOTREACHED*/ return 0;
}

/* format x into buffer; len should be as calculated by intfmtsize or 1 
 * shorter for negative x if the sign needs to be omitted; returns first 
 * char of the zero-terminated result in buffer (prints right-to-left) */
char *inttostr(char *buffer, size_t len, numt_t xt, const nump_t *xp, int radix)
{
  assert(radix >= 2 && radix <= 36);
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  if (isfix(xt)) {
    long lx = labs(getfix(xp));
    char *pc = buffer + len;
    for (*--pc = 0; lx > 0; lx /= radix) {
      int d = (int)(lx % radix);
      *--pc = d < 10 ? '0' + d : 'A' + d-10;
    }
    if (getfix(xp) == 0) *--pc = '0';
    else if (getfix(xp) < 0 && pc > buffer) *--pc = '-';
    assert(pc >= buffer);
    return pc;
  } else { /* print bignum right-to-left */
    return bntostr(buffer, len, getbig(xp), radix);
  }
  /*NOTREACHED*/ return NULL;
}

/* (double)x */
double inttod(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), HUGE_VAL-HUGE_VAL;
  assert(NUMT_IS_INTNUM(xt));  /* non-integer number */
  if (isfix(xt)) return (double)getfix(xp);
  return bntod(getbig(xp));
}

/************** generic rational arithmetics ***************/

/* in normal form, only non-0 ratios with non-1 denominator are represented as 2-slot numbers;
 * in those, denominator is always positive and has no common non-1 factors with the numerator */

#define NUMT_IS_INTORNONE(nt) ((nt) == NUMT_FIX || (nt) == NUMT_BIG || (nt) == NUMT_NONE)
#define NUMT_IS_RATNUM(nt) (((nt) & NUMT_DS_MASK) == (nt) && NUMT_IS_INTNUM(NUMT_RAT_N(nt)) && NUMT_IS_INTORNONE(NUMT_RAT_D(nt)))

/* these macros assume RATNUM arguments */
#define isint(xt)     (NUMT_IS_INTNUM(xt))

/* x <=> y, returns -1/0/1 */
int ratcmp(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return (errno = EDOM), 0;
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  assert(NUMT_IS_RATNUM(yt));  /* non-rational number */
  if (isint(xt) && isint(yt)) {
    return intcmp(xt, xp, yt, yp);
  } else {
    bignumll_t nxll, dxll, nyll, dyll;
    numt_t nxt = NUMT_RAT_N(xt), dxt = NUMT_RAT_D(xt), nyt = NUMT_RAT_N(yt), dyt = NUMT_RAT_D(yt);
    bignum_t *nx = isbig(nxt) ? getbig(xp)   : bnx_makell(&nxll, getfix(xp));
    bignum_t *dx = isbig(dxt) ? getbig(&xp[1]) : bnx_makell(&dxll, dxt ? getfix(&xp[1]) : 1);
    bignum_t *ny = isbig(nyt) ? getbig(yp)   : bnx_makell(&nyll, getfix(yp));
    bignum_t *dy = isbig(dyt) ? getbig(&yp[1]) : bnx_makell(&dyll, dyt ? getfix(&yp[1]) : 1);
    return bnrcmp(nx, dx, ny, dy);
  }
  /*NOTREACHED*/ return 0;
}

/* x == y */
int rateq(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return (errno = EDOM), 0;
  return ratcmp(xt, xp, yt, yp) == 0;
}
/* #define rateq(xt, xp, yt, yp) (ratcmp(xt, xp, yt, yp) == 0) */

/* x < y */
int ratless(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return (errno = EDOM), 0;
  return ratcmp(xt, xp, yt, yp) < 0;
}
/* #define ratless(xt, xp, yt, yp) (ratcmp(xt, xp, yt, yp) < 0) */

/* z = -x */
numt_t ratneg(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  if (isint(xt)) {
    return intneg(zp, xt, xp);
  } else {
    return NUMT_MKRAT(intneg(zp, NUMT_RAT_N(xt), xp), numdup(&zp[1], NUMT_RAT_D(xt), &xp[1]));
  }
  /*NOTREACHED*/ return 0;
}

/* z = 1/x */
numt_t ratrcp(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  /* shortcuts */
  if (isfix(xt)) {
    long x = getfix(xp);
    if (x == 0) return setfail(EDOM);
    if (x == 1 || x == -1) return setfix(zp, x);
    if (x > 0) return NUMT_MKRAT(setfix(zp, 1), setfix(&zp[1], x));
    if (x > FIXNUM_MIN) return NUMT_MKRAT(setfix(zp, -1), setfix(&zp[1], -x));
    else return NUMT_MKRAT(setfix(zp, -1), intneg(&zp[1], xt, xp));  
  } else if (isint(xt)) {
    if (intsign(xt, xp) > 0) return NUMT_MKRAT(setfix(zp, 1), numdup(&zp[1], xt, xp));
    else return NUMT_MKRAT(setfix(zp, -1), intabs(&zp[1], xt, xp));
  } else if (isfix(NUMT_RAT_N(xt)) && getfix(xp) == 1) {
    return numdup(zp, NUMT_RAT_D(xt), &xp[1]);
  } else if (isfix(NUMT_RAT_N(xt)) && getfix(xp) == -1) {
    return intneg(zp, NUMT_RAT_D(xt), &xp[1]);
  } else if (intsign(NUMT_RAT_N(xt), xp) > 0) {
    return NUMT_MKRAT(numdup(zp, NUMT_RAT_D(xt), &xp[1]), numdup(&zp[1], NUMT_RAT_N(xt), xp)); 
  } else {
    return NUMT_MKRAT(intneg(zp, NUMT_RAT_D(xt), &xp[1]), intneg(&zp[1], NUMT_RAT_N(xt), xp));
  }
  /*NOTREACHED*/ return 0;
}

/* z = |x| */
numt_t ratabs(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  if (isint(xt)) {
    return intabs(zp, xt, xp);
  } else if (intsign(NUMT_RAT_N(xt), xp) < 0) {
    return NUMT_MKRAT(intabs(zp, NUMT_RAT_N(xt), xp), numdup(&zp[1], NUMT_RAT_D(xt), &xp[1]));
  } else {
    return numdup(zp, xt, xp); /* must be fresh! */
  }
  /*NOTREACHED*/ return 0;
}

/* sign(x) (-1 0 +1) */
int ratsign(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  return intsign(NUMT_RAT_N(xt), xp);
}

/* z = x + y */
numt_t ratadd(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  assert(NUMT_IS_RATNUM(yt));  /* non-rational number */
  if (isint(xt) && isint(yt)) {
    return intadd(zp, xt, xp, yt, yp);
  } else if (isfix(xt) && getfix(xp) == 0) {
    return numdup(zp, yt, yp);
  } else if (isfix(yt) && getfix(yp) == 0) {
    return numdup(zp, xt, xp);
  } else {
    numt_t zt = NUMT_NONE;
    numt_t nxt; nump_t nxp[1]; numt_t dxt; nump_t dxp[1]; /* owned by caller */
    numt_t nyt; nump_t nyp[1]; numt_t dyt; nump_t dyp[1]; /* owned by caller */
    numt_t g1t; nump_t g1p[1]; /* new */
    nxt = NUMT_RAT_N(xt), nxp[0] = xp[0];
    if (!(dxt = NUMT_RAT_D(xt))) dxt = setfix(dxp, 1); else dxp[0] = xp[1];
    nyt = NUMT_RAT_N(yt), nyp[0] = yp[0];
    if (!(dyt = NUMT_RAT_D(yt))) dyt = setfix(dyp, 1); else dyp[0] = yp[1];
    g1t = intgcd(g1p, dxt, dxp, dyt, dyp);
    if (isfix(g1t) && getfix(g1p) == 1) {
      numt_t m1t; nump_t m1p[1]; numt_t m2t; nump_t m2p[1]; /* new */
      m1t = intmul(m1p, nxt, nxp, dyt, dyp), m2t = intmul(m2p, nyt, nyp, dxt, dxp);
      zt = NUMT_MKRAT(intadd(zp, m1t, m1p, m2t, m2p), intmul(&zp[1], dxt, dxp, dyt, dyp));
      numfini(m1t, m1p), numfini(m2t, m2p);  
    } else {
      numt_t qxt; nump_t qxp[1]; numt_t qyt; nump_t qyp[1]; /* new */
      numt_t m1t; nump_t m1p[1]; numt_t m2t; nump_t m2p[1]; /* new */
      numt_t s1t; nump_t s1p[1]; numt_t g2t; nump_t g2p[1]; /* new */
      numt_t d1t; nump_t d1p[1]; numt_t d2t; nump_t d2p[1]; /* new */
      qxt = intquo(qxp, dxt, dxp, g1t, g1p), qyt = intquo(qyp, dyt, dyp, g1t, g1p);
      m1t = intmul(m1p, nxt, nxp, qyt, qyp), m2t = intmul(m2p, nyt, nyp, qxt, qxp);
      s1t = intadd(s1p, m1t, m1p, m2t, m2p), g2t = intgcd(g2p, s1t, s1p, g1t, g1p);
      d1t = intquo(d1p, dxt, dxp, g1t, g1p), d2t = intquo(d2p, dyt, dyp, g2t, g2p);
      zt = NUMT_MKRAT(intquo(zp, s1t, s1p, g2t, g2p), intmul(&zp[1], d1t, d1p, d2t, d2p));
      if (isfix(NUMT_RAT_D(zt)) && getfix(&zp[1]) == 1) zt = NUMT_RAT_N(zt);
      numfini(qxt, qxp), numfini(qyt, qyp);
      numfini(m1t, m1p), numfini(m2t, m2p);  
      numfini(s1t, s1p), numfini(g2t, g2p);  
      numfini(d1t, d1p), numfini(d2t, d2p);  
    }
    numfini(g1t, g1p);
    return zt; 
  }
  /*NOTREACHED*/ return 0;
}

/* z = x - y */
numt_t ratsub(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  assert(NUMT_IS_RATNUM(yt));  /* non-rational number */
  if (isint(xt) && isint(yt)) {
    return intsub(zp, xt, xp, yt, yp);
  } else if (isfix(xt) && getfix(xp) == 0) {
    return ratneg(zp, yt, yp);
  } else if (isfix(yt) && getfix(yp) == 0) {
    return numdup(zp, xt, xp);
  } else {
    numt_t zt = NUMT_NONE;
    numt_t nxt; nump_t nxp[1]; numt_t dxt; nump_t dxp[1]; /* owned by caller */
    numt_t nyt; nump_t nyp[1]; numt_t dyt; nump_t dyp[1]; /* owned by caller */
    numt_t g1t; nump_t g1p[1]; /* new */
    nxt = NUMT_RAT_N(xt), nxp[0] = xp[0];
    if (!(dxt = NUMT_RAT_D(xt))) dxt = setfix(dxp, 1); else dxp[0] = xp[1];
    nyt = NUMT_RAT_N(yt), nyp[0] = yp[0];
    if (!(dyt = NUMT_RAT_D(yt))) dyt = setfix(dyp, 1); else dyp[0] = yp[1];
    g1t = intgcd(g1p, dxt, dxp, dyt, dyp);
    if (isfix(g1t) && getfix(g1p) == 1) {
      numt_t m1t; nump_t m1p[1]; numt_t m2t; nump_t m2p[1]; /* new */
      m1t = intmul(m1p, nxt, nxp, dyt, dyp), m2t = intmul(m2p, nyt, nyp, dxt, dxp);
      zt = NUMT_MKRAT(intsub(zp, m1t, m1p, m2t, m2p), intmul(&zp[1], dxt, dxp, dyt, dyp));
      numfini(m1t, m1p), numfini(m2t, m2p);  
    } else {
      numt_t qxt; nump_t qxp[1]; numt_t qyt; nump_t qyp[1]; /* new */
      numt_t m1t; nump_t m1p[1]; numt_t m2t; nump_t m2p[1]; /* new */
      numt_t s1t; nump_t s1p[1]; numt_t g2t; nump_t g2p[1]; /* new */
      numt_t d1t; nump_t d1p[1]; numt_t d2t; nump_t d2p[1]; /* new */
      qxt = intquo(qxp, dxt, dxp, g1t, g1p), qyt = intquo(qyp, dyt, dyp, g1t, g1p);
      m1t = intmul(m1p, nxt, nxp, qyt, qyp), m2t = intmul(m2p, nyt, nyp, qxt, qxp);
      s1t = intsub(s1p, m1t, m1p, m2t, m2p), g2t = intgcd(g2p, s1t, s1p, g1t, g1p);
      d1t = intquo(d1p, dxt, dxp, g1t, g1p), d2t = intquo(d2p, dyt, dyp, g2t, g2p);
      zt = NUMT_MKRAT(intquo(zp, s1t, s1p, g2t, g2p), intmul(&zp[1], d1t, d1p, d2t, d2p));
      if (isfix(NUMT_RAT_D(zt)) && getfix(&zp[1]) == 1) zt = NUMT_RAT_N(zt);
      numfini(qxt, qxp), numfini(qyt, qyp);
      numfini(m1t, m1p), numfini(m2t, m2p);  
      numfini(s1t, s1p), numfini(g2t, g2p);  
      numfini(d1t, d1p), numfini(d2t, d2p);  
    }
    numfini(g1t, g1p);
    return zt; 
  }
  /*NOTREACHED*/ return 0;
}

/* z = x * y */
numt_t ratmul(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  assert(NUMT_IS_RATNUM(yt));  /* non-rational number */
  if (isfix(xt) && getfix(xp) == 0) {
    return setfix(zp, 0);
  } else if (isfix(yt) && getfix(yp) == 0) {
    return setfix(zp, 0);
  } if (isfix(xt) && getfix(xp) == 1) {
    return numdup(zp, yt, yp);
  } else if (isfix(yt) && getfix(yp) == 1) {
    return numdup(zp, xt, xp);
  } else if (isint(xt) && isint(yt)) {
    return intmul(zp, xt, xp, yt, yp);
  } else {
    numt_t zt = NUMT_NONE;
    numt_t nxt; nump_t nxp[1]; numt_t dxt; nump_t dxp[1]; /* owned by caller */
    numt_t nyt; nump_t nyp[1]; numt_t dyt; nump_t dyp[1]; /* owned by caller */
    numt_t g1t; nump_t g1p[1]; numt_t g2t; nump_t g2p[1]; /* new */
    numt_t rnxt; nump_t rnxp[1]; numt_t rdxt; nump_t rdxp[1]; /* new */
    numt_t rnyt; nump_t rnyp[1]; numt_t rdyt; nump_t rdyp[1]; /* new */
    nxt = NUMT_RAT_N(xt), nxp[0] = xp[0];
    if (!(dxt = NUMT_RAT_D(xt))) dxt = setfix(dxp, 1); else dxp[0] = xp[1];
    nyt = NUMT_RAT_N(yt), nyp[0] = yp[0];
    if (!(dyt = NUMT_RAT_D(yt))) dyt = setfix(dyp, 1); else dyp[0] = yp[1];
    g1t = intgcd(g1p, nxt, nxp, dyt, dyp), g2t = intgcd(g2p, dxt, dxp, nyt, nyp);
    rnxt = intquo(rnxp, nxt, nxp, g1t, g1p), rdxt = intquo(rdxp, dxt, dxp, g2t, g2p);    
    rnyt = intquo(rnyp, nyt, nyp, g2t, g2p), rdyt = intquo(rdyp, dyt, dyp, g1t, g1p);
    zt = NUMT_MKRAT(intmul(zp, rnxt, rnxp, rnyt, rnyp), intmul(&zp[1], rdxt, rdxp, rdyt, rdyp));
    if (isfix(NUMT_RAT_D(zt)) && getfix(&zp[1]) == 1) zt = NUMT_RAT_N(zt);
    numfini(rnxt, rnxp), numfini(rdxt, rdxp);
    numfini(rnyt, rnyp), numfini(rdyt, rdyp);
    numfini(g1t, g1p), numfini(g2t, g2p);
    return zt; 
  }
  /*NOTREACHED*/ return 0;
}

/* z = x / y */
numt_t ratdiv(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  assert(NUMT_IS_RATNUM(yt));  /* non-rational number */
  if (isfix(yt) && getfix(yp) == 0) {
    return setfail(EDOM);
  } else if (isfix(xt) && getfix(xp) == 1) {
    return ratrcp(zp, yt, yp);
  } else if (isfix(yt) && getfix(yp) == 1) {
    return numdup(zp, xt, xp);
  } else if (isfix(yt) && getfix(yp) == -1) {
    return ratneg(zp, xt, xp);
  } else {
    numt_t zt = NUMT_NONE; int nysign;
    numt_t nxt; nump_t nxp[1]; numt_t dxt; nump_t dxp[1]; /* owned by caller */
    numt_t nyt; nump_t nyp[1]; numt_t dyt; nump_t dyp[1]; /* owned by caller */
    numt_t gnt; nump_t gnp[1]; numt_t gdt; nump_t gdp[1]; /* new */
    numt_t rnxt; nump_t rnxp[1]; numt_t rdxt; nump_t rdxp[1]; /* new */
    numt_t rnyt; nump_t rnyp[1]; numt_t rdyt; nump_t rdyp[1]; /* new */
    nxt = NUMT_RAT_N(xt), nxp[0] = xp[0];
    if (!(dxt = NUMT_RAT_D(xt))) dxt = setfix(dxp, 1); else dxp[0] = xp[1];
    nyt = NUMT_RAT_N(yt), nyp[0] = yp[0];
    if (!(dyt = NUMT_RAT_D(yt))) dyt = setfix(dyp, 1); else dyp[0] = yp[1];
    gnt = intgcd(gnp, nxt, nxp, nyt, nyp), gdt = intgcd(gdp, dxt, dxp, dyt, dyp);
    rnxt = intquo(rnxp, nxt, nxp, gnt, gnp), rdxt = intquo(rdxp, dxt, dxp, gdt, gdp);    
    rnyt = intquo(rnyp, nyt, nyp, gnt, gnp), rdyt = intquo(rdyp, dyt, dyp, gdt, gdp);    
    nysign = intsign(nyt, nyp); assert(nysign);
    if (nysign < 0) {
      numt_t m1t; nump_t m1p[1]; numt_t m2t; nump_t m2p[1]; /* new */
      m1t = intmul(m1p, rnxt, rnxp, rdyt, rdyp), m2t = intmul(m2p, rdxt, rdxp, rnyt, rnyp);
      zt = NUMT_MKRAT(intneg(zp, m1t, m1p), intneg(&zp[1], m2t, m2p));
      numfini(m1t, m1p), numfini(m2t, m2p);
    } else {
      zt = NUMT_MKRAT(intmul(zp, rnxt, rnxp, rdyt, rdyp), intmul(&zp[1], rdxt, rdxp, rnyt, rnyp));
    }
    if (isfix(NUMT_RAT_D(zt)) && getfix(&zp[1]) == 1) zt = NUMT_RAT_N(zt);
    numfini(gnt, gnp), numfini(gdt, gdp);
    numfini(rnxt, rnxp), numfini(rdxt, rdxp);
    numfini(rnyt, rnyp), numfini(rdyt, rdyp);
    return zt; 
  }
  /*NOTREACHED*/ return 0;
}

/* z = floor(x) */
numt_t ratfloor(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  if (isint(xt)) {
    return numdup(zp, xt, xp); /* must be fresh! */
  } else if (intsign(NUMT_RAT_N(xt), xp) > 0) {
    return intquo(zp, NUMT_RAT_N(xt), xp, NUMT_RAT_D(xt), &xp[1]);
  } else {
    numt_t zt; 
    numt_t qt; nump_t qp[1]; numt_t ot; nump_t op[1];
    qt = intquo(qp, NUMT_RAT_N(xt), xp, NUMT_RAT_D(xt), &xp[1]);
    ot = setfix(op, 1);
    zt = intsub(zp, qt, qp, ot, op);
    numfini(qt, qp), numfini(ot, op);
    return zt; 
  }
  /*NOTREACHED*/ return 0;
}

/* z = ceiling(x) */
numt_t ratceil(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  if (isint(xt)) {
    return numdup(zp, xt, xp); /* must be fresh! */
  } else if (intsign(NUMT_RAT_N(xt), xp) < 0) {
    return intquo(zp, NUMT_RAT_N(xt), xp, NUMT_RAT_D(xt), &xp[1]);
  } else {
    numt_t zt; 
    numt_t qt; nump_t qp[1]; numt_t ot; nump_t op[1];
    qt = intquo(qp, NUMT_RAT_N(xt), xp, NUMT_RAT_D(xt), &xp[1]);
    ot = setfix(op, 1);
    zt = intadd(zp, qt, qp, ot, op);
    numfini(qt, qp), numfini(ot, op);
    return zt; 
  }
  /*NOTREACHED*/ return 0;
}

/* z = truncate(x) */
numt_t rattrunc(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  if (isint(xt)) {
    return numdup(zp, xt, xp); /* must be fresh! */
  } else {
    return intquo(zp, NUMT_RAT_N(xt), xp, NUMT_RAT_D(xt), &xp[1]);
  }
  /*NOTREACHED*/ return 0;
}

/* z = round(x) */
numt_t ratround(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  if (isint(xt)) {
    return numdup(zp, xt, xp); /* must be fresh! */
  } else {
    numt_t zt; 
    int s = intsign(NUMT_RAT_N(xt), xp);
    numt_t st; nump_t sp[2]; numt_t ht; nump_t hp[2];
    ht = NUMT_MKRAT(setfix(hp, s<0 ? -1 : 1), setfix(&hp[1], 2));
    st = ratadd(sp, xt, xp, ht, hp);
    if (isint(st)) {
      /* either s or its closer-to-zero neighbor */
      if (intodd(st, sp)) {
        numfini(ht, hp); ht = setfix(hp, s<0 ? 1 : -1);
        zt = ratadd(zp, st, sp, ht, hp);
      } else {
        zt = numdup(zp, st, sp);
      }
    } else {
      zt = intquo(zp, NUMT_RAT_N(st), sp, NUMT_RAT_D(st), &sp[1]);
    }
    numfini(st, sp); numfini(ht, hp);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = x * (b ^ e) */
numt_t ratscale(nump_t *zp, numt_t xt, const nump_t *xp, long b, long e)
{
  if (!xt) return setfail(EDOM);
  assert(b > 0 && b <= FIXNUM_MAX && e < FIXNUM_MAX);
  if (!e) {
    return numdup(zp, xt, xp);
  } else {
    nump_t bp[1]; numt_t bt = setfix(bp, b);
    nump_t sp[1]; numt_t st = intexptu(sp, bt, bp, (ulong_t)labs(e));
    numt_t zt;
    if (e < 0) zt = ratdiv(zp, xt, xp, st, sp);
    else zt = ratmul(zp, xt, xp, st, sp);
    numfini(st, sp);
    numfini(bt, bp);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

double rattod(numt_t xt, const nump_t *xp);

void ratsincos(numt_t xt, const nump_t *xp, double *psin, double *pcos)
{
  double x;
  if (!xt) { errno = EDOM; *psin = *pcos = HUGE_VAL-HUGE_VAL; return; }
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  x = rattod(xt, xp);
  *psin = sin(x), *pcos = cos(x);
}

double rattan(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), HUGE_VAL-HUGE_VAL;
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  return tan(rattod(xt, xp));
}

/* returns NUMT_NONE and sets errno on failure */
numt_t strtorat(nump_t *zp, const char *str, char **endptr, int radix)
{
  numt_t zt = NUMT_NONE; char *ep = NULL;
  int decimal = (radix == 2 || radix == 8 || radix == 10 || radix == 16);
  assert(str); assert(radix >= 2 && radix <= 36);
  errno = 0;
  if (decimal && str[0] == '.' && char_to_val(str[1], radix) >= 0) 
    ep = (char*)str, zt = setfix(zp, 0);
  else if (decimal && str[0] == '-' && str[1] == '.' && char_to_val(str[2], radix) >= 0) 
    ep = (char*)str+1, zt = setfix(zp, 0);
  else if (decimal && str[0] == '+' && str[1] == '.' && char_to_val(str[2], radix) >= 0) 
    ep = (char*)str+1, zt = setfix(zp, 0);
  else zt = strtoint(zp, str, &ep, radix);
  if (errno) {
    numfini(zt, zp);
    zt = setfail(EDOM);
  } else if (ep != NULL && *ep == '/') {
    nump_t np[1]; numt_t nt = nummove(np, zt, zp);
    nump_t dp[1]; numt_t dt = strtoint(dp, &ep[1], &ep, radix);
    if (errno) {
      zt = setfail(EDOM);
    } else if (isfix(dt) && getfix(dp) == 0) {
      switch (intsign(nt, np)) {
        case -1: zt = setflo(zp, -HUGE_VAL); break;
        case  0: zt = setflo(zp, HUGE_VAL-HUGE_VAL); break;
        case +1: zt = setflo(zp, HUGE_VAL); break;
        default: assert(0); zt = 0;
      }
      errno = ERANGE; /* z is useful but out of range */
    } else {
      zt = ratdiv(zp, nt, np, dt, dp);
    }
    numfini(nt, np); numfini(dt, dp);
  } else if (decimal && ep != NULL && (*ep == '.' || tolower(*ep) == 'e' || tolower(*ep) == 'p')) {
    long fdc = 0; 
    nump_t fp[1]; numt_t ft = setfix(fp, 0);
    if (ep[0] == '.') {
      char *fep = ++ep;
      if (char_to_val(*ep, radix) >= 0) ft = strtoint(fp, ep, &ep, radix);
      if (ep) fdc = ep-fep;
    }
    if (errno || ep == NULL) {
      numfini(zt, zp);
      zt = setfail(EDOM);
    } else {
      nump_t np[2]; numt_t nt; /* used for rats too */
      nump_t tp[1]; numt_t tt = setfix(tp, radix);
      long i; int ebase = radix;
      for (i = 0; i < fdc; ++i) {
        nt = nummove(np, zt, zp);
        zt = intmul(zp, nt, np, tt, tp);
        numfini(nt, np);
      }
      nt = nummove(np, zt, zp);
      if (str[0] == '-') intsub(zp, nt, np, ft, fp);
      else intadd(zp, nt, np, ft, fp);
      numfini(nt, np);
      numfini(ft, fp);
      if (tolower(*ep) == 'p') ebase = 2;
      if (*ep != 0 && tolower(*ep) == 'e') ft = strtoint(fp, &ep[1], &ep, radix);
      else if (*ep != 0 && tolower(*ep) == 'p') ft = strtoint(fp, &ep[1], &ep, 10);
      else ft = setfix(fp, 0);
      if (errno || ep == NULL || !isfix(ft)) {
        numfini(zt, zp);
        numfini(ft, fp);
        numfini(tt, tp);
        zt = setfail(EDOM);
      } else { /* valid exponent */
        long e = getfix(fp); 
        nt = nummove(np, zt, zp);
        if (ebase == radix) { /* e can be combined with fdc */
          zt = ratscale(zp, nt, np, ebase, e - fdc);
        } else { /* e and fdc need to be used separately */
          zt = ratscale(zp, nt, np, radix, -fdc);
          numfini(nt, np); nt = nummove(np, zt, zp);
          zt = ratscale(zp, nt, np, ebase, e);
        }
        numfini(nt, np);
        numfini(tt, tp);
        numfini(ft, fp);
      }
    }
  }
  if (endptr) *endptr = ep;
  return zt;
}

/* # of chars needed for x in radix, including '/', '-' for negs and '\0' */
size_t ratfmtsize(numt_t xt, const nump_t *xp, int radix)
{
  assert(radix >= 2 && radix <= 36);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  if (isint(xt)) {
    return intfmtsize(xt, xp, radix);
  } else {
    /* note that first intfmtsize include trailing \0 that will be replaced by / */
    return intfmtsize(NUMT_RAT_N(xt), xp, radix) + intfmtsize(NUMT_RAT_D(xt), &xp[1], radix);
  }
  /*NOTREACHED*/ return 0;
}

/* format x into buffer; len should be as calculated by ratfmtsize;
 * returns char of the zero-terminated result in buffer. */
char *rattostr(char *buffer, size_t len, numt_t xt, const nump_t *xp, int radix)
{
  assert(radix >= 2 && radix <= 36);
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  if (isint(xt)) {
    return inttostr(buffer, len, xt, xp, radix);
  } else { /* NB: inttostr prints right-to-left, so this: */
    char *sep = inttostr(buffer, len, NUMT_RAT_D(xt), &xp[1], radix);
    char *res = inttostr(buffer, sep-buffer, NUMT_RAT_N(xt), xp, radix);
    assert(sep[-1] == 0); sep[-1] = '/';
    return res;
  }
  /*NOTREACHED*/ return NULL;
}

/* (double)x */
double rattod(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), HUGE_VAL-HUGE_VAL;
  assert(NUMT_IS_RATNUM(xt));  /* non-rational number */
  if (isint(xt)) return inttod(xt, xp);
  /* if neither n nor d can overflow a double, do it the easy way */
  if ((isfix(NUMT_RAT_N(xt)) || bnwidthu(getbig(xp)) <= DBL_MANT_DIG) &&
      (isfix(NUMT_RAT_D(xt)) || bnwidthu(getbig(&xp[1])) <= DBL_MANT_DIG)) {
    return inttod(NUMT_RAT_N(xt), xp) / inttod(NUMT_RAT_D(xt), &xp[1]);
  } else { /* use bignum algorithm */
    bignum_t *n = isfix(NUMT_RAT_N(xt)) ? ltobn(getfix(xp)) : getbig(xp);
    bignum_t *d = isfix(NUMT_RAT_D(xt)) ? ltobn(getfix(&xp[1])) : getbig(&xp[1]);
    double r = bnrtod(n, d);
    if (isfix(NUMT_RAT_N(xt))) bnfree(n);
    if (isfix(NUMT_RAT_D(xt))) bnfree(d);
    return r;
  }
  /*NOTREACHED*/ return 0.0;
}

/* (rat)d -- returns NUMT_NONE and sets errno on failure */
numt_t dtorat(nump_t *zp, double x)
{
  if (x != x || fabs(x) >= HUGE_VAL) { /* exclude nans, infinities */
    return setfail(EDOM);
  } else if (x == 0.0) {
    return setfix(zp, 0);
  } else {
    numt_t zt; 
    numt_t mt; nump_t mp[1]; numt_t nt; nump_t np[1];
    double f; int64_t ml;
    int e, m = FLT_RADIX*DBL_MANT_DIG/2, ame; 
    assert(m < sizeof(int64_t)*CHAR_BIT);
    f = frexp(x, &e); ml = (int64_t)ldexp(f, m);
    if (ml >= FIXNUM_MIN && ml <= FIXNUM_MAX) mt = setfix(mp, (long)ml);
    else mt = setbig(mp, lltobn(ml));
    if (m > e) ame = m-e; else ame = e-m;
    if (ame < FIXNUM_WIDTH-1) nt = setfix(np, 1L << ame);
    else nt = setbig(np, bnashll(bn1, ame));
    if (m > e) zt = ratdiv(zp, mt, mp, nt, np);
    else zt = intmul(zp, mt, mp, nt, np);
    numfini(nt, np), numfini(mt, mp);
    return zt; 
  }
  /*NOTREACHED*/ return 0;
}


numt_t strtoflo(nump_t *zp, const char *str, char **endptr, int radix);

/* Reads a real, exact or not; returns NUMT_NONE and sets errno on failure.
 * The int and rat op drivers in the harness read their arguments with it. */
numt_t strtoreal(nump_t *zp, const char *str, char **endptr, int radix)
{
  numt_t zt = NUMT_NONE; char *cp;
  int forceie = 0; /* -1=#i 1=#e */
  int flags = 0; /* CNF_XXX|... */
  assert(str); assert(radix >= 2 && radix <= 36);
  if ((cp = check_number(str, &radix, &forceie, &flags)) == NULL
   || (flags & (CNF_IMPART|CNF_POLAR)) != 0) {
    /* invalid real syntax */
    if (endptr) *endptr = (char*)str;
    return setfail(EDOM);
  }
  str = (const char *)cp;
  if (forceie < 0) { /* as inexact */
    zt = strtoflo(zp, str, endptr, radix);
  } else if (forceie > 0 || !(flags & CNF_DOTEXP)) { /* as exact */
    zt = strtorat(zp, str, endptr, radix);
    /* catch inexact, e.g. 1/0 -> +inf.0 */
    if (isflo(zt)) zt = setfail(ERANGE);
  } else { /* has elements of inexact notation */
    zt = strtoflo(zp, str, endptr, radix);
  }
  return zt;
}

/************ generic exact complex arithmetics *************/

/* in normal form, only numbers with non-0 imaginary paer are represented as 4-slot numbers */

#define NUMT_IS_RATORNONE(nt) (NUMT_IS_RATNUM(nt) || (nt) == NUMT_NONE)
#define NUMT_IS_RECTNUM(nt) (NUMT_IS_RATNUM(NUMT_COM_R(nt)) && NUMT_IS_RATORNONE(NUMT_COM_I(nt)))
#define isrect(nt) (NUMT_COM_R(nt) != NUMT_FLO && NUMT_COM_I(nt) != NUMT_FLO)

/* these macros assume RATNUM arguments */
#define israt(xt)     (NUMT_IS_RATNUM(xt))

/* x == y */
int recteq(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return (errno = EDOM), 0;
  assert(NUMT_IS_RECTNUM(xt));  /* non-exact-complex number */
  assert(NUMT_IS_RECTNUM(yt));  /* non-exact-complex number */
  if (israt(xt) && israt(yt)) {
    return rateq(xt, xp, yt, yp);
  } else if (!israt(xt) && !israt(yt)) {
    return rateq(NUMT_COM_R(xt), xp, NUMT_COM_R(yt), yp) && rateq(NUMT_COM_I(xt), &xp[2], NUMT_COM_I(yt), &yp[2]);
  } else { /* ratnums and rectnums are disjoint */
    return 0;
  }
  /*NOTREACHED*/ return 0;
}

/* z = x + y */
numt_t rectadd(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_RECTNUM(xt));  /* non-exact-complex number */
  assert(NUMT_IS_RECTNUM(yt));  /* non-exact-complex number */
  if (israt(xt) && israt(yt)) {
    return ratadd(zp, xt, xp, yt, yp);
  } else if (isfix(xt) && getfix(xp) == 0) {
    return numdup(zp, yt, yp);
  } else if (isfix(yt) && getfix(yp) == 0) {
    return numdup(zp, xt, xp);
  } else {
    nump_t zero; numt_t zt;
    numt_t rxt = NUMT_COM_R(xt); const nump_t *rxp;
    numt_t ixt = NUMT_COM_I(xt); const nump_t *ixp;
    numt_t ryt = NUMT_COM_R(yt); const nump_t *ryp;
    numt_t iyt = NUMT_COM_I(yt); const nump_t *iyp;
    setfix(&zero, 0);
    rxp = xp; if (ixt) ixp = &xp[2]; else ixt = NUMT_FIX, ixp = &zero; 
    ryp = yp; if (iyt) iyp = &yp[2]; else iyt = NUMT_FIX, iyp = &zero; 
    zt = NUMT_MKCOM(ratadd(zp, rxt, rxp, ryt, ryp), ratadd(&zp[2], ixt, ixp, iyt, iyp));
    if (isfix(NUMT_COM_I(zt)) && getfix(&zp[2]) == 0) zt = NUMT_COM_R(zt);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = x - y */
numt_t rectsub(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_RECTNUM(xt));  /* non-exact-complex number */
  assert(NUMT_IS_RECTNUM(yt));  /* non-exact-complex number */
  if (israt(xt) && israt(yt)) {
    return ratsub(zp, xt, xp, yt, yp);
  } else if (isfix(xt) && getfix(xp) == 0) {  /* 0 - y */
    if (israt(yt)) return ratneg(zp, yt, yp);
    return NUMT_MKCOM(ratneg(zp, NUMT_COM_R(yt), yp),
                      ratneg(&zp[2], NUMT_COM_I(yt), &yp[2]));
  } else if (isfix(yt) && getfix(yp) == 0) {
    return numdup(zp, xt, xp);
  } else {
    nump_t zero; numt_t zt;
    numt_t rxt = NUMT_COM_R(xt); const nump_t *rxp;
    numt_t ixt = NUMT_COM_I(xt); const nump_t *ixp;
    numt_t ryt = NUMT_COM_R(yt); const nump_t *ryp;
    numt_t iyt = NUMT_COM_I(yt); const nump_t *iyp;
    setfix(&zero, 0);
    rxp = xp; if (ixt) ixp = &xp[2]; else ixt = NUMT_FIX, ixp = &zero; 
    ryp = yp; if (iyt) iyp = &yp[2]; else iyt = NUMT_FIX, iyp = &zero; 
    zt = NUMT_MKCOM(ratsub(zp, rxt, rxp, ryt, ryp), ratsub(&zp[2], ixt, ixp, iyt, iyp));
    if (isfix(NUMT_COM_I(zt)) && getfix(&zp[2]) == 0) zt = NUMT_COM_R(zt);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = x * y */
numt_t rectmul(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_RECTNUM(xt));  /* non-exact-complex number */
  assert(NUMT_IS_RECTNUM(yt));  /* non-exact-complex number */
  if (isfix(xt) && getfix(xp) == 0) {
    return setfix(zp, 0);
  } else if (isfix(yt) && getfix(yp) == 0) {
    return setfix(zp, 0);
  } if (isfix(xt) && getfix(xp) == 1) {
    return numdup(zp, yt, yp);
  } else if (isfix(yt) && getfix(yp) == 1) {
    return numdup(zp, xt, xp);
  } else if (israt(xt) && israt(yt)) {
    return ratmul(zp, xt, xp, yt, yp);
  } else {
    numt_t zt = NUMT_NONE;
    numt_t rxt; nump_t rxp[2]; numt_t ixt; nump_t ixp[2]; /* owned by caller */
    numt_t ryt; nump_t ryp[2]; numt_t iyt; nump_t iyp[2]; /* owned by caller */
    numt_t m1t; nump_t m1p[2]; numt_t m2t; nump_t m2p[2]; /* new */
    numt_t m3t; nump_t m3p[2]; numt_t m4t; nump_t m4p[2]; /* new */
    rxt = NUMT_COM_R(xt), rxp[0] = xp[0], rxp[1] = xp[1];
    if (!(ixt = NUMT_COM_I(xt))) ixt = setfix(ixp, 0); else ixp[0] = xp[2], ixp[1] = xp[3];
    ryt = NUMT_COM_R(yt), ryp[0] = yp[0], ryp[1] = yp[1];
    if (!(iyt = NUMT_COM_I(yt))) iyt = setfix(iyp, 0); else iyp[0] = yp[2], iyp[1] = yp[3];
    m1t = ratmul(m1p, rxt, rxp, ryt, ryp), m2t = ratmul(m2p, ixt, ixp, iyt, iyp);
    m3t = ratmul(m3p, rxt, rxp, iyt, iyp), m4t = ratmul(m4p, ixt, ixp, ryt, ryp);
    zt = NUMT_MKCOM(ratsub(zp, m1t, m1p, m2t, m2p), ratadd(&zp[2], m3t, m3p, m4t, m4p));
    if (isfix(NUMT_COM_I(zt)) && getfix(&zp[2]) == 0) zt = NUMT_COM_R(zt);
    numfini(m1t, m1p), numfini(m2t, m2p);
    numfini(m3t, m3p), numfini(m4t, m4p);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = x / y */
numt_t rectdiv(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_RECTNUM(xt));  /* non-exact-complex number */
  assert(NUMT_IS_RECTNUM(yt));  /* non-exact-complex number */
  if (isfix(yt) && getfix(yp) == 0) {
    return setfail(EDOM);
  } else if (isfix(yt) && getfix(yp) == 1) {
    return numdup(zp, xt, xp);
  } else if (israt(xt) && israt(yt)) {
    return ratdiv(zp, xt, xp, yt, yp);
  } else {
    numt_t zt = NUMT_NONE;
    numt_t rxt; nump_t rxp[2]; numt_t ixt; nump_t ixp[2]; /* owned by caller */
    numt_t ryt; nump_t ryp[2]; numt_t iyt; nump_t iyp[2]; /* owned by caller */
    numt_t art; nump_t arp[2]; numt_t ait; nump_t aip[2]; /* new */
    numt_t mrt; nump_t mrp[2]; numt_t mit; nump_t mip[2]; /* new */
    numt_t mdt; nump_t mdp[2]; /* new */
    numt_t mt; nump_t mp[2]; numt_t dt; nump_t dp[2]; /* new */
    numt_t rt; nump_t rp[2]; numt_t it; nump_t ip[2]; /* new */
    rxt = NUMT_COM_R(xt), rxp[0] = xp[0], rxp[1] = xp[1];
    if (!(ixt = NUMT_COM_I(xt))) ixt = setfix(ixp, 0); else ixp[0] = xp[2], ixp[1] = xp[3];
    ryt = NUMT_COM_R(yt), ryp[0] = yp[0], ryp[1] = yp[1];
    if (!(iyt = NUMT_COM_I(yt))) iyt = setfix(iyp, 0); else iyp[0] = yp[2], iyp[1] = yp[3];
    art = ratabs(arp, ryt, ryp), ait = ratabs(aip, iyt, iyp);
    if (ratless(ait, aip, art, arp)) {
      mt = ratdiv(mp, iyt, iyp, ryt, ryp);
      mdt = ratmul(mdp, mt, mp, iyt, iyp), dt = ratadd(dp, ryt, ryp, mdt, mdp);
      mrt = ratmul(mrp, mt, mp, ixt, ixp), rt = ratadd(rp, rxt, rxp, mrt, mrp);
      mit = ratmul(mip, mt, mp, rxt, rxp), it = ratsub(ip, ixt, ixp, mit, mip); 
    } else {
      mt = ratdiv(mp, ryt, ryp, iyt, iyp);
      mdt = ratmul(mdp, mt, mp, ryt, ryp), dt = ratadd(dp, iyt, iyp, mdt, mdp);
      mrt = ratmul(mrp, mt, mp, rxt, rxp), rt = ratadd(rp, ixt, ixp, mrt, mrp);
      mit = ratmul(mip, mt, mp, ixt, ixp), it = ratsub(ip, mit, mip, rxt, rxp); 
    }
    zt = NUMT_MKCOM(ratdiv(zp, rt, rp, dt, dp), ratdiv(&zp[2], it, ip, dt, dp));
    if (isfix(NUMT_COM_I(zt)) && getfix(&zp[2]) == 0) zt = NUMT_COM_R(zt);
    numfini(art, arp), numfini(ait, aip);
    numfini(mrt, mrp), numfini(mit, mip);
    numfini(mdt, mdp);
    numfini(mt, mp), numfini(dt, dp);
    numfini(rt, rp), numfini(it, ip);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* The real part of a complex number, exactly when EXACT is set.  An exact
 * read can still answer a flonum, since 1/0 is +inf.0, and ERANGE from it
 * is not an error there; an inexact read keeps it. */
static numt_t strtorx(nump_t *zp, const char *str, char **endptr, int radix, int exact)
{
  numt_t zt;
  if (!exact) return strtoflo(zp, str, endptr, radix);
  zt = strtorat(zp, str, endptr, radix);
  if (isflo(zt) && errno == ERANGE) errno = 0;
  return zt;
}

/* Reads a complex number in any of the five notations -- +i, -i, Ri, R+Ii,
 * R@A and a bare real -- exactly when EXACT is set.  Returns NUMT_NONE and
 * sets errno on failure (ERANGE is special!).
 *
 * The exact reading is the general one: since an exact read answers a
 * flonum for 1/0, the mixed-exactness cases below are reached either way,
 * and on the inexact path every part is a flonum, so their first arms
 * always hold. */
static numt_t strtocplx(nump_t *zp, const char *str, char **endptr, int radix, int exact)
{
  numt_t zt = NUMT_NONE; char *ep = NULL;
  assert(str); assert(radix >= 2 && radix <= 36);
  errno = 0;
  if (str[0] == '+' && tolower(str[1]) == 'i' && tolower(str[2]) != 'n') {
    zt = exact ? NUMT_MKCOM(setfix(zp, 0), setfix(&zp[2], 1))
               : NUMT_MKCOM(setflo(zp, 0.0), setflo(&zp[2], 1.0));
    ep = (char*)str + 2; /* skip '+i' */
  } else if (str[0] == '-' && tolower(str[1]) == 'i' && tolower(str[2]) != 'n') {
    zt = exact ? NUMT_MKCOM(setfix(zp, 0), setfix(&zp[2], -1))
               : NUMT_MKCOM(setflo(zp, 0.0), setflo(&zp[2], -1.0));
    ep = (char*)str + 2; /* skip '-i' */
  } else {
    zt = strtorx(zp, str, &ep, radix, exact);
    if (!zt || errno) {
      numfini(zt, zp);
      zt = setfail(EDOM);
    } else if (ep != NULL && tolower(*ep) == 'i') { /* a pure imaginary */
      numt_t it = nummove(&zp[2], zt, zp);
      if (isflo(it)) zt = NUMT_MKCOM(setflo(zp, 0.0), it);
      else zt = NUMT_MKCOM(setfix(zp, 0), it);
      ep += 1; /* skip 'i' */
    } else if (ep != NULL && (*ep == '+' || *ep == '-')) {
      nump_t rp[2]; numt_t rt = nummove(rp, zt, zp);
      nump_t ip[2]; numt_t it;
      if (tolower(ep[1]) == 'i' && tolower(ep[2]) != 'n') { /* a unit imaginary */
        nummove(zp, rt, rp);
        if (isflo(rt)) zt = NUMT_MKCOM(rt, setflo(&zp[2], (*ep == '+') ? 1.0 : -1.0));
        else zt = NUMT_MKCOM(rt, setfix(&zp[2], (*ep == '+') ? 1 : -1));
        ep += 2; /* skip '+i' or '-i' */
      } else { /* full imaginary part */
        it = strtorx(ip, ep, &ep, radix, exact);
        if (errno || ep == NULL || tolower(ep[0]) != 'i') {
          numfini(rt, rp); numfini(it, ip);
          zt = setfail(EDOM);
        } else {
          /* one inexact part makes the other one inexact too */
          if (isflo(rt) && !isflo(it)) {
            zt = NUMT_MKCOM(setflo(zp, getflo(rp)), setflo(&zp[2], rattod(it, ip)));
            numfini(it, ip);
          } else if (!isflo(rt) && isflo(it)) {
            zt = NUMT_MKCOM(setflo(zp, rattod(rt, rp)), setflo(&zp[2], getflo(ip)));
            numfini(rt, rp);
          } else {
            zt = NUMT_MKCOM(nummove(zp, rt, rp), nummove(&zp[2], it, ip));
          }
          if (isfix(NUMT_COM_I(zt)) && getfix(&zp[2]) == 0) zt = NUMT_COM_R(zt);
          ep += 1; /* skip 'i' */
        }
      }
    } else if (ep != NULL && *ep == '@') { /* polar; an exact zero angle only
                                               stays exact because it is real */
      nump_t ap[2]; numt_t at = strtorx(ap, &ep[1], &ep, radix, exact);
      if (!at || errno || ep == NULL) {
        numfini(zt, zp); numfini(at, ap);
        zt = setfail(EDOM);
      } else if (isfix(at) && getfix(ap) == 0) {
        /* real */
      } else {
        double m = isflo(zt) ? getflo(zp) : rattod(zt, zp), sa, ca;
        numfini(zt, zp);
        if (isflo(at)) sa = sin(getflo(ap)), ca = cos(getflo(ap));
        else ratsincos(at, ap, &sa, &ca);
        numfini(at, ap);
        zt = NUMT_MKCOM(setflo(zp, m*ca), setflo(&zp[2], m*sa));
      }
    } else {
      /* real */
    }
  }
  if (endptr) *endptr = ep;
  /* an exact read that answers anything but an exact number -- a compnum
   * from the polar form, a flonum from 1/0 -- leaves it to the caller */
  if (exact && !isrect(zt)) errno = ERANGE;
  return zt;
}

/* format x into buffer; len should be as calculated by rectfmtsize;
 * returns ptr to first char of zero-terminated result in buffer. */
char *recttostr(char *buffer, size_t len, numt_t xt, const nump_t *xp, int radix)
{
  assert(radix >= 2 && radix <= 36);
  assert(NUMT_IS_RECTNUM(xt));  /* non-exact-complex number */
  if (israt(xt)) {
    return rattostr(buffer, len, xt, xp, radix);
  } else { /* NB: rattostr prints right-to-left, so this */
    char *sep = rattostr(buffer, len-1, NUMT_COM_I(xt), &xp[2], radix);
    assert(buffer[len-2] == 0); buffer[len-2] = 'i'; buffer[len-1] = 0;
    if (*sep != '-') *--sep = '+';
    if (sep[1] == '1' && sep[2] == 'i') sep[1] = 'i', sep[2] = 0;
    if (isfix(NUMT_COM_R(xt)) && getfix(xp) == 0) {
      return sep;
    } else {
      int sc = *sep;
      char *res = rattostr(buffer, &sep[1]-buffer, NUMT_COM_R(xt), xp, radix);
      assert(*sep == 0); *sep = sc;
      return res;
    }
  }
  /*NOTREACHED*/ return NULL;
}

/* (double,double)x */
void recttodd(numt_t xt, const nump_t *xp, double *prd, double *pid)
{
  if (!xt) { errno = EDOM; *prd = *pid = HUGE_VAL-HUGE_VAL; return; }
  assert(NUMT_IS_RECTNUM(xt));  /* non-exact-complex number */
  assert(prd != NULL && pid != NULL);
  if (israt(xt)) {
    *prd = rattod(xt, xp), *pid = 0.0;
  } else {
    *prd = rattod(NUMT_COM_R(xt), xp), *pid = rattod(NUMT_COM_I(xt), &xp[2]);
  }
}


/************ inexact complex arithmetics *************/

/* results of real-closed operations are real, otherwise complex (even if im part is 0.0) */

#define NUMT_IS_FLOORNONE(nt) ((nt) == NUMT_FLO || (nt) == NUMT_NONE)
#define NUMT_IS_COMPNUM(nt) (NUMT_COM_R(nt) == NUMT_FLO && NUMT_IS_FLOORNONE(NUMT_COM_I(nt)))
#define iscomp(nt) (NUMT_COM_R(nt) == NUMT_FLO && NUMT_COM_I(nt) == NUMT_FLO)

/* x == y */
int compeq(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return (errno = EDOM), 0;
  assert(NUMT_IS_COMPNUM(xt));  /* non-inexact-complex number */
  assert(NUMT_IS_COMPNUM(yt));  /* non-inexact-complex number */
  if (isflo(xt) && isflo(yt)) {
    return getflo(xp) == getflo(yp);
  } else {
    double rx = getflo(xp), ix = NUMT_COM_I(xt) ? getflo(&xp[2]) : 0.0;
    double ry = getflo(yp), iy = NUMT_COM_I(yt) ? getflo(&yp[2]) : 0.0;
    return rx == ry && ix == iy;
  }
  /*NOTREACHED*/ return 0;
}


/* returns NUMT_NONE and sets errno on failure */
numt_t strtoflo(nump_t *zp, const char *str, char **endptr, int radix)
{
  double d; char *e, *t; numt_t zt = NUMT_NONE;
  errno = 0; 
  /* check for infnans first */
  if (endptr) *endptr = (char*)str + 6;
  if (0 == strncmp_ci(str, "+inf.0", 6)) return setflo(zp, HUGE_VAL);
  if (0 == strncmp_ci(str, "-inf.0", 6)) return setflo(zp, -HUGE_VAL);
  if (0 == strncmp_ci(str, "+nan.0", 6)) return setflo(zp, HUGE_VAL-HUGE_VAL);
  if (0 == strncmp_ci(str, "-nan.0", 6)) return setflo(zp, HUGE_VAL-HUGE_VAL);
  /* check for a ratio (in radix) */
  e = (char*)str; if (*e == '-' || *e == '+') ++e;
  if ((t = skip_uinteger(e, radix))[0] == '/') {
    zt = strtorat(zp, str, endptr, radix);
    if (isflo(zt) && errno == ERANGE) return errno = 0, zt;
    else if (!zt || errno) return setfail(EDOM);
    d = rattod(zt, zp);
    numfini(zt, zp);
    return setflo(zp, d);
  }
  /* not a ratio: either intnum or inexact (b,o,x)decimal */
  if (radix == 2 || radix == 8 || radix == 10 || radix == 16) {
    d = strtofn(str, radix, endptr); /* will handle ints too */
    if (errno == ERANGE) errno = 0; /* overflows and underflows are ok */
    if (errno) return setfail(EDOM); 
  } else { /* intnum only, arbitrary radix */
    double zero = (*str == '-') ? -0.0 : 0.0; /* NB: -0! */ 
    zt = strtoint(zp, str, endptr, radix);
    if (!zt) return setfail(EDOM);
    if (isfix(zt) && getfix(zp) == 0) d = zero;
    else d = inttod(zt, zp); /* may overflow, but it's ok */
  }
  numfini(zt, zp);
  return setflo(zp, d);
}

/* returns buf on success, NULL on wrong radix */
char *flotostr(char *buf, size_t len, double x, int radix)
{
  assert(len >= 7);
  if (x != x) return strcpy(buf, "+nan.0");
  if (x > DBL_MAX) return strcpy(buf, "+inf.0");
  if (x < -DBL_MAX) return strcpy(buf, "-inf.0");
  return fntostr(buf, len, x, radix);  
}

/* format x into buffer; len should be as calculated by compfmtsize;
 * returns ptr to first char of zero-terminated result in buffer
 * or NULL if an inexact number is printed in non-10 radix. */
char *comptostr(char *buffer, size_t len, numt_t xt, const nump_t *xp, int radix)
{
  assert(NUMT_IS_COMPNUM(xt));  /* non-exact-complex number */
  if (isflo(xt)) { /* may return NULL on wrong radix */
    return flotostr(buffer, len, getflo(xp), radix);
  } else { /* flotostr prints left-to-right */
    char *buf = flotostr(buffer, len/2, getflo(xp), radix);
    char *sep = buf ? buf + strlen(buf) : NULL;    assert(buf == NULL || buf == buffer);
    if (!buf) return NULL;
    if (fnsignless(getflo(&xp[2]))) *sep++ = '+';
    buf = flotostr(sep, len/2, getflo(&xp[2]), radix);    assert(buf == NULL || buf == sep);
    if (!buf) return NULL;
    sep = buf + strlen(buf);
    *sep++ = 'i'; *sep = 0;
    assert(sep-buffer < (int)len);
    return buffer;
  }
  /*NOTREACHED*/ return NULL;
}

/* (double,double)x */
void comptodd(numt_t xt, const nump_t *xp, double *prd, double *pid)
{
  if (!xt) { errno = EDOM; *prd = *pid = HUGE_VAL-HUGE_VAL; return; }
  assert(NUMT_IS_COMPNUM(xt));  /* non-exact-complex number */
  assert(prd != NULL && pid != NULL);
  if (isflo(xt)) {
    *prd = getflo(xp), *pid = 0.0;
  } else {
    *prd = getflo(xp), *pid = getflo(&xp[2]);
  }
}


/************ mixed-exactness real numbers *************/

/* always in normal form, take 1 or 2 slots */

#define NUMT_IS_REALNUM(nt) ((nt) == NUMT_FLO || NUMT_IS_RATNUM(nt))
#define isreal(nt) (NUMT_IS_REALNUM(nt))

/* (double)x */
double realtod(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), HUGE_VAL-HUGE_VAL;
  assert(NUMT_IS_REALNUM(xt));  /* non-real number */
  return isflo(xt) ? getflo(xp) : rattod(xt, xp);
}

/* x == y.  Mixed exactness converts the exact side to a double, so a
 * ratio that rounds onto the flonum compares equal to it. */
int realeq(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return (errno = EDOM), 0;
  assert(NUMT_IS_REALNUM(xt));  /* non-real number */
  assert(NUMT_IS_REALNUM(yt));  /* non-real number */
  if (isfix(xt) && isfix(yt)) return getfix(xp) == getfix(yp);
  if (isflo(xt) && isflo(yt)) return getflo(xp) == getflo(yp);
  if (isflo(xt) || isflo(yt)) {
    /* [cco] = reaches this, so the rule gnumcmp explains applies here too:
     * mixed exactness converts the INEXACT side to exact, never the other
     * way, or the predicate is not transitive.  Two exact integers that
     * round to the same double would both be = to it and not to each other.
     * A NaN is equal to nothing and an infinity is equal to no exact
     * number, and neither has an exact value to convert. */
    double d = isflo(xt) ? getflo(xp) : getflo(yp);
    nump_t tp[2]; numt_t tt; int r;
    if (d != d) return 0;
    if (d <= -HUGE_VAL || d >= HUGE_VAL) return 0;
    tt = dtorat(tp, d);
    if (tt == NUMT_NONE) return (errno = EDOM), 0;
    r = isflo(xt) ? rateq(tt, tp, yt, yp) : rateq(xt, xp, tt, tp);
    numfini(tt, tp);
    return r;
  }
  return rateq(xt, xp, yt, yp);
}




/* cmp(x, 0) == c */
int realcmp0(numt_t xt, const nump_t *xp, ncmp_t c)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_REALNUM(xt));  /* non-real number */
  if (isflo(xt)) {
    double dx = getflo(xp);
    switch (c) { 
      case NCMP_LT: return dx < 0.0;
      case NCMP_LE: return dx <= 0.0;
      case NCMP_EQ: return dx == 0.0;
      case NCMP_GE: return dx >= 0.0;
      case NCMP_GT: return dx > 0.0;
      default: assert(0); return 0;
    }
  }
  {
    long lx = isfix(xt) ? getfix(xp) : (long)ratsign(xt, xp);
    switch (c) {
      case NCMP_LT: return lx < 0;
      case NCMP_LE: return lx <= 0;
      case NCMP_EQ: return lx == 0;
      case NCMP_GE: return lx >= 0;
      case NCMP_GT: return lx > 0;
      default: assert(0); return 0;
    }
  }
  /*NOTREACHED*/ return 0;
}

/* z = |x| */
numt_t realabs(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_REALNUM(xt));  /* non-real number */
  if (isflo(xt)) return setflo(zp, fabs(getflo(xp)));
  return ratabs(zp, xt, xp);
}

/* sign(x) (-1 0 +1) */
int realsign(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_REALNUM(xt));  /* non-real number */
  if (isflo(xt)) {
    double d = getflo(xp); 
    if (d > 0.0) return 1;
    if (d < 0.0 || tw_zeroneg(d)) return -1; /* -0 */
    return 0;
  }
  return ratsign(xt, xp);
}



/********** generic mixed-exactness numbers ***********/

/* The width in bits of the widest part of a number, used to tell whether
 * an exact power would be too large to build.  Walks the slots the way
 * numfini does. */
static size_t gnumwidthu(numt_t xt, const nump_t *xp)
{
  size_t w = 0;
  while (xt != 0) {
    size_t k = 0;
    numt_t pt = xt & NUMT_SS_MASK;
    if (pt == NUMT_BIG) k = bnwidthu(getbig(xp));
    else if (pt == NUMT_FIX) { long v = labs(getfix(xp)); while (v != 0) { ++k; v >>= 1; } }
    if (k > w) w = k;
    xt >>= 2;
    ++xp;
  }
  return w;
}

/* (double,double)x for any number, exact or not.  gnum asked the question
 * this answers at eighteen separate sites. */
static void gnumtodd(numt_t xt, const nump_t *xp, double *prd, double *pid)
{
  if (isrect(xt)) recttodd(xt, xp, prd, pid);
  else comptodd(xt, xp, prd, pid);
}

/* take from 1 to 4 slots */

#define NUMT_IS_VALID(xt) (NUMT_IS_COMPNUM(xt) || NUMT_IS_RECTNUM(xt))

/* check if f is an integer value (no infinities/NaNs) */
static int flisint(double f) { return f > -HUGE_VAL && f < HUGE_VAL && f == floor(f); }

/* x == y */
int gnumeqn(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (isreal(xt) && isreal(yt)) {
    return realeq(xt, xp, yt, yp);
  } else if (isrect(xt) && isrect(yt)) {
    return recteq(xt, xp, yt, yp);
  } else if (iscomp(xt) && iscomp(yt)) {
    return compeq(xt, xp, yt, yp);
  } else { /* mixed case; fixme: fail back on recteq! */
    nump_t xp1[1], yp1[1];
    /* compare real parts (always present) */
    if (!realeq(NUMT_COM_R(xt), xp, NUMT_COM_R(yt), yp)) return 0;
    /* compare imag parts (one but not both may be missing) */
    xt = NUMT_COM_I(xt); if (xt) xp += 2; else xt = setfix((nump_t*)(xp = xp1), 0);   
    yt = NUMT_COM_I(yt); if (yt) yp += 2; else yt = setfix((nump_t*)(yp = yp1), 0);
    return realeq(xt, xp, yt, yp);
  }
  /*NOTREACHED*/ return 0;
}

/* eqv(x,y) */
int gnumeqv(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (xt != yt) return 0;
  while (xt) {
    switch (xt & NUMT_SS_MASK) {
      case NUMT_FIX:
        if (getfix(xp) != getfix(yp)) return 0; 
        break;
      case NUMT_BIG:
        if (!bneq(getbig(xp), getbig(yp))) return 0; 
        break;
      case NUMT_FLO: {
        double x = getflo(xp), y = getflo(yp);
        if (x != x && y != y) break; /* all NaNs are eqv? to e.o. */
        if (x != y) return 0; /* definitely different */
        if (!x && !y && tw_zeroneg(x) != tw_zeroneg(y)) return 0;
      } break;
    }
    xt >>= 2; ++xp; ++yp;
  }
  return 1; 
}

/* cmp(x, y) == c  [real numbers only] */
int gnumcmp(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp, ncmp_t c)
{
  double dx, dy; int cmp;
  if (!xt || !yt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (!isreal(xt) || !isreal(yt)) return -1;
  if (isflo(xt) && isflo(yt)) {
    /* both inexact: the doubles are the numbers, so comparing them is the
     * only comparison there is.  Every comparison with a NaN is false,
     * which falls out of this. */
    dx = realtod(xt, xp), dy = realtod(yt, yp);
    switch (c) {
      case NCMP_LT: return dx < dy;
      case NCMP_LE: return dx <= dy;
      case NCMP_EQ: return dx == dy;
      case NCMP_GE: return dx >= dy;
      case NCMP_GT: return dx > dy;
      default: assert(0); return 0;
    }
  }
  if (isflo(xt) || isflo(yt)) {
    /* [cco] Mixed exactness, and the one place that must not round the
     * exact side.  R7RS 6.2.6 requires =, <, >, <= and >= to be transitive,
     * and names the obvious implementation -- convert everything to inexact
     * when any argument is inexact -- as the one that is not, with this
     * example: for big = (expt 2 1000), both (= (- big 1) (inexact big))
     * and (= (inexact big) (+ big 1)) come out true while
     * (= (- big 1) (+ big 1)) is false, because those two bignums round to
     * the same double.  Converting the INEXACT side to exact is what the
     * report prescribes instead, and a finite flonum is a dyadic rational,
     * so dtorat loses nothing and the comparison below is exact.
     *
     * A NaN has no exact value and answers false for every predicate.  An
     * infinity has none either, and lies beyond every exact number, so its
     * own sign settles the comparison. */
    double d = isflo(xt) ? realtod(xt, xp) : realtod(yt, yp);
    if (d != d) return 0;                        /* a NaN compares with nothing */
    if (d <= -HUGE_VAL || d >= HUGE_VAL) {
      cmp = (d > 0) ? 1 : -1;                    /* the infinity decides */
      if (!isflo(xt)) cmp = -cmp;                /* ... and it was y */
    } else {
      nump_t tp[2]; numt_t tt = dtorat(tp, d);   /* the flonum, exactly */
      if (tt == NUMT_NONE) return (errno = EDOM), 0;
      cmp = isflo(xt) ? ratcmp(tt, tp, yt, yp) : ratcmp(xt, xp, tt, tp);
      numfini(tt, tp);
    }
    switch (c) {
      case NCMP_LT: return cmp < 0;
      case NCMP_LE: return cmp <= 0;
      case NCMP_EQ: return cmp == 0;
      case NCMP_GE: return cmp >= 0;
      case NCMP_GT: return cmp > 0;
      default: assert(0); return 0;
    }
  }
  cmp = ratcmp(xt, xp, yt, yp);
  switch (c) {
    case NCMP_LT: return cmp < 0;
    case NCMP_LE: return cmp <= 0;
    case NCMP_EQ: return cmp == 0;
    case NCMP_GE: return cmp >= 0;
    case NCMP_GT: return cmp > 0;
    default: assert(0); return 0;
  }
  /*NOTREACHED*/ return 0;
}

/* cmp(x, 0) == c  [internal, real numbers only] */
int gnumcmp0(numt_t xt, const nump_t *xp, ncmp_t c)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return -1;
  return realcmp0(xt, xp, c);
}

/* z = min(x, y)  [real numbers only; result is inexact if either arg is] */
numt_t gnummin(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (!isreal(xt) || !isreal(yt)) return setfail(EDOM);
  /* R7RS: if either argument is inexact, so is the result.  tw_fmin
   * quiets a NaN argument, so no case here has to look for one. */
  if (isfix(xt) && isfix(yt)) {
    long x = getfix(xp), y = getfix(yp);
    return setfix(zp, x <= y ? x : y);
  } else if (isflo(xt) || isflo(yt)) {
    return setflo(zp, tw_fmin(realtod(xt, xp), realtod(yt, yp)));
  } else {
    return ratcmp(xt, xp, yt, yp) <= 0 ? numdup(zp, xt, xp) : numdup(zp, yt, yp);
  }
  /*NOTREACHED*/ return 0;
}


/* z = max(x, y)  [real numbers only; result is inexact if either arg is] */
numt_t gnummax(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (!isreal(xt) || !isreal(yt)) return setfail(EDOM);
  /* R7RS: if either argument is inexact, so is the result */
  if (isfix(xt) && isfix(yt)) {
    long x = getfix(xp), y = getfix(yp);
    return setfix(zp, x >= y ? x : y);
  } else if (isflo(xt) || isflo(yt)) {
    return setflo(zp, tw_fmax(realtod(xt, xp), realtod(yt, yp)));
  } else {
    return ratcmp(xt, xp, yt, yp) >= 0 ? numdup(zp, xt, xp) : numdup(zp, yt, yp);
  }
  /*NOTREACHED*/ return 0;
}


/* z = |x| */
numt_t gnumabs(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return setfail(EDOM);
  return realabs(zp, xt, xp);
}

/* z = -x */
numt_t gnumneg(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (israt(xt)) return ratneg(zp, xt, xp);
  if (isflo(xt)) return setflo(zp, -getflo(xp));
  if (isrect(xt))  /* exact, with an imaginary part */
    return NUMT_MKCOM(ratneg(zp, NUMT_COM_R(xt), xp),
                      ratneg(&zp[2], NUMT_COM_I(xt), &xp[2]));
  return NUMT_MKCOM(setflo(zp, -getflo(xp)), setflo(&zp[2], -getflo(&xp[2])));
}

/* z = conjugate(x) */
numt_t gnumconj(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isreal(xt)) return numdup(zp, xt, xp);  /* must be fresh */
  if (isrect(xt))  /* exact, with an imaginary part */
    return NUMT_MKCOM(numdup(zp, NUMT_COM_R(xt), xp),
                      ratneg(&zp[2], NUMT_COM_I(xt), &xp[2]));
  if (isflo(xt))  /* a flonum carries an implicit +0.0 imaginary part */
    return NUMT_MKCOM(setflo(zp, getflo(xp)), setflo(&zp[2], -0.0));
  return NUMT_MKCOM(setflo(zp, getflo(xp)), setflo(&zp[2], -getflo(&xp[2])));
}

/* z = x + y */
numt_t gnumadd(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  double rx, ix, ry, iy;
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (israt(xt) && israt(yt))
    return ratadd(zp, xt, xp, yt, yp);
  if (isreal(xt) && isreal(yt))  /* so at least one is a flonum */
    return setflo(zp, realtod(xt, xp) + realtod(yt, yp));
  if (isrect(xt) && isrect(yt))  /* exact, with an imaginary part */
    return rectadd(zp, xt, xp, yt, yp);
  gnumtodd(xt, xp, &rx, &ix);
  gnumtodd(yt, yp, &ry, &iy);
  return NUMT_MKCOM(setflo(zp, rx+ry), setflo(&zp[2], ix+iy));
}

/* z = x - y */
numt_t gnumsub(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  double rx, ix, ry, iy;
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (israt(xt) && israt(yt))
    return ratsub(zp, xt, xp, yt, yp);
  if (isreal(xt) && isreal(yt))  /* so at least one is a flonum */
    return setflo(zp, realtod(xt, xp) - realtod(yt, yp));
  if (isrect(xt) && isrect(yt))  /* exact, with an imaginary part */
    return rectsub(zp, xt, xp, yt, yp);
  gnumtodd(xt, xp, &rx, &ix);
  gnumtodd(yt, yp, &ry, &iy);
  return NUMT_MKCOM(setflo(zp, rx-ry), setflo(&zp[2], ix-iy));
}

/* z = x * y */
numt_t gnummul(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  double rx, ix, ry, iy;
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if ((isfix(xt) && getfix(xp) == 0) || (isfix(yt) && getfix(yp) == 0))
    return setfix(zp, 0);
  if (israt(xt) && israt(yt))
    return ratmul(zp, xt, xp, yt, yp);
  if (isreal(xt) && isreal(yt))  /* so at least one is a flonum */
    return setflo(zp, realtod(xt, xp) * realtod(yt, yp));
  if (isrect(xt) && isrect(yt))  /* exact, with an imaginary part */
    return rectmul(zp, xt, xp, yt, yp);
  gnumtodd(xt, xp, &rx, &ix);
  gnumtodd(yt, yp, &ry, &iy);
  return NUMT_MKCOM(setflo(zp, rx*ry - ix*iy), setflo(&zp[2], rx*iy + ix*ry));
}

/* z = x / y */
numt_t gnumdiv(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (isfix(yt) && getfix(yp) == 0) {
    if (isrect(xt)) return setfail(EDOM); /* exact */
    if (isreal(xt)) return setflo(zp, realsign(xt, xp) < 0 ? -HUGE_VAL : HUGE_VAL);
  }
  if (israt(xt) && israt(yt))
    return ratdiv(zp, xt, xp, yt, yp);
  if (isreal(xt) && isreal(yt))  /* so at least one is a flonum */
    return setflo(zp, realtod(xt, xp) / realtod(yt, yp));
  if (isrect(xt) && isrect(yt))  /* exact, with an imaginary part */
    return rectdiv(zp, xt, xp, yt, yp);
  {
    double rx, ix, ry, iy, d;
    gnumtodd(xt, xp, &rx, &ix);
    gnumtodd(yt, yp, &ry, &iy);
    d = ry*ry + iy*iy;
    return NUMT_MKCOM(setflo(zp, (rx*ry + ix*iy)/d), setflo(&zp[2], (ix*ry - rx*iy)/d));
  }
  /*NOTREACHED*/ return 0;
}

/* z = 1 / x.  The constant one was a file-scope nump_t with a brace
 * initializer, which WCPL does not accept on a union. */
static numt_t gnumrecip(nump_t *zp, numt_t xt, const nump_t *xp)
{
  nump_t one;
  numt_t ot = setfix(&one, 1);
  return gnumdiv(zp, ot, &one, xt, xp);
}

/* z = (exact)x; may return NUMT_NONE if conversion fails */
numt_t gnumtoe(nump_t *zp, numt_t xt, const nump_t *xp)
{
  numt_t zt;
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isrect(xt)) {
    zt = numdup(zp, xt, xp);
  } else if (isflo(xt)) {
    zt = dtorat(zp, getflo(xp));
  } else {
    numt_t rt = dtorat(zp, getflo(xp)), it = dtorat(&zp[2], getflo(&xp[2]));
    zt = (isfix(it) && getfix(&zp[2]) == 0) ? rt : NUMT_MKCOM(rt, it);
  }
  if (!NUMT_IS_RECTNUM(zt)) return setfail(EDOM);
  else return zt;  
  /*NOTREACHED*/ return 0;
}

/* z = (inexact)x */
numt_t gnumtoi(nump_t *zp, numt_t xt, const nump_t *xp)
{
  numt_t zt;
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (israt(xt)) {
    zt = setflo(zp, rattod(xt, xp));
  } else if (isrect(xt)) {
    zt = NUMT_MKCOM(setflo(zp, rattod(NUMT_COM_R(xt), xp)), setflo(&zp[2], rattod(NUMT_COM_I(xt), &xp[2])));
  } else {
    zt = numdup(zp, xt, xp);
  }
  if (!NUMT_IS_COMPNUM(zt)) return setfail(EDOM);
  else return zt;  
  /*NOTREACHED*/ return 0;
}

/* z = floor(x)  [real numbers only] */
numt_t gnumfloor(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return setfail(EDOM);
  if (isflo(xt)) {
    return setflo(zp, floor(getflo(xp)));
  }
  return ratfloor(zp, xt, xp);
}

/* z = ceiling(x)  [real numbers only] */
numt_t gnumceil(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return setfail(EDOM);
  if (isflo(xt)) {
    return setflo(zp, ceil(getflo(xp)));
  }
  return ratceil(zp, xt, xp);
}

/* z = truncate(x)  [real numbers only] */
numt_t gnumtrunc(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return setfail(EDOM);
  if (isflo(xt)) {
    double i; modf(getflo(xp), &i);
    return setflo(zp, i);
  }
  return rattrunc(zp, xt, xp);
}

/* z = round(x)  [real numbers only] */
numt_t gnumround(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return setfail(EDOM);
  if (isflo(xt)) {
    double x = getflo(xp), f = floor(x), c = ceil(x), d = x-f, u = c-x, r;
    if (d == u) r = fmod(f, 2.0) == 0.0 ? f : c;
    else r = (d < u) ? f : c;
    return setflo(zp, r);
  }
  return ratround(zp, xt, xp);
}

/* z = numerator(x)  [rational/real numbers only] */
numt_t gnumnumer(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return setfail(EDOM);
  /* R7RS: numerator of inexact rational is inexact */
  if (isflo(xt)) {
    /* n/d form: integer flonums have numerator == self */
    nump_t tp[2]; numt_t tt; double n, x = getflo(xp); /* nan/inf? */
    if (x != x || x <= -HUGE_VAL || x >= HUGE_VAL) return setflo(zp, x); 
    /* rationalize then take numerator as double */
    tt = dtorat(tp, x);
    if (tt == NUMT_NONE) return setflo(zp, x);
    n = inttod(NUMT_RAT_N(tt), tp);
    numfini(tt, tp);
    return setflo(zp, n);
  } else {
    /* exact rational */
    return numdup(zp, NUMT_RAT_N(xt), xp);
  }
  /*NOTREACHED*/ return 0;
}

/* z = denominator(x)  [rational/real numbers only] */
numt_t gnumdenom(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return setfail(EDOM);
  /* R7RS: denominator of inexact rational is inexact */
  if (isflo(xt)) {
    nump_t tp[2]; numt_t tt; double d, x = getflo(xp); /* nan/inf? */
    if (x != x || x <= -HUGE_VAL || x >= HUGE_VAL) return setflo(zp, x); 
    tt = dtorat(tp, x);
    if (tt == NUMT_NONE) return setflo(zp, 1.0);
    d = NUMT_RAT_D(tt) ? inttod(NUMT_RAT_D(tt), &tp[1]) : 1.0;
    numfini(tt, tp);
    return setflo(zp, d);
  } else {
    /* exact rational */
    numt_t dt = NUMT_RAT_D(xt);
    if (!dt) return setfix(zp, 1);  /* integer: denominator is 1 */
    return numdup(zp, dt, &xp[1]);
  }
  /*NOTREACHED*/ return 0;
}

/* z = gcd(x, y)  [integer numbers only; result is always non-negative] */
/* NB: gnumgcd(0,0)=0; result is inexact if either arg is inexact */
numt_t gnumgcd(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (!isreal(xt) || !isreal(yt)) return setfail(EDOM);
  if (isflo(xt) || isflo(yt)) {
    /* inexact: convert to exact, compute gcd, return as inexact */
    double xd = isflo(xt) ? getflo(xp) : rattod(xt, xp);
    double yd = isflo(yt) ? getflo(yp) : rattod(yt, yp);
    /* use floating-point gcd via fmod (only valid for integral floats) */
    xd = fabs(xd); yd = fabs(yd);
    if (xd != floor(xd) || yd != floor(yd)) return setfail(EDOM);
    if (xd == 0.0) return setflo(zp, yd);
    while (yd != 0.0) { double t = fmod(xd, yd); xd = yd; yd = t; }
    return setflo(zp, xd);
  } else {
    /* both exact integers */
    nump_t axp[1]; numt_t axt = intabs(axp, xt, xp);
    nump_t ayp[1]; numt_t ayt = intabs(ayp, yt, yp);
    numt_t zt = intgcd(zp, axt, axp, ayt, ayp);
    numfini(axt, axp); numfini(ayt, ayp);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = lcm(x, y)  [integer numbers only; result is always non-negative] */
/* NB: lcm(0,y)=lcm(x,0)=0; result is inexact if either arg is inexact */
numt_t gnumlcm(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (!isreal(xt) || !isreal(yt)) return setfail(EDOM);
  if (isflo(xt) || isflo(yt)) {
    double xd = isflo(xt) ? getflo(xp) : rattod(xt, xp);
    double yd = isflo(yt) ? getflo(yp) : rattod(yt, yp);
    double ax = fabs(xd), ay = fabs(yd), g, tmp;
    if (ax != floor(ax) || ay != floor(ay)) return setfail(EDOM);
    if (ax == 0.0 || ay == 0.0) return setflo(zp, 0.0);
    g = ax; tmp = ay; 
    while (tmp != 0.0) { double t = fmod(g, tmp); g = tmp; tmp = t; }
    return setflo(zp, (ax / g) * ay);
  } else {
    /* lcm(x,y) = |x*y| / gcd(x,y) */
    nump_t axp[1]; numt_t axt = intabs(axp, xt, xp);
    nump_t ayp[1]; numt_t ayt = intabs(ayp, yt, yp);
    nump_t gp[1], qp[1]; numt_t gt, qt, zt;
    if ((isfix(axt) && getfix(axp) == 0) || (isfix(ayt) && getfix(ayp) == 0)) {
      numfini(axt, axp); numfini(ayt, ayp);
      return setfix(zp, 0);
    }
    gt = intgcd(gp, axt, axp, ayt, ayp);
    qt = intquo(qp, axt, axp, gt, gp);
    zt = intmul(zp, qt, qp, ayt, ayp);
    numfini(axt, axp); numfini(ayt, ayp);
    numfini(gt, gp); numfini(qt, qp);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = truncate-quotient(x, y)  [integer real numbers only] */
numt_t gnumtquo(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (!isreal(xt) || !isreal(yt)) return setfail(EDOM);
  if (isflo(xt) || isflo(yt)) {
    double x = isflo(xt) ? getflo(xp) : rattod(xt, xp);
    double y = isflo(yt) ? getflo(yp) : rattod(yt, yp);
    double i; modf(x/y, &i);
    return setflo(zp, i);
  } else {
    return intquo(zp, xt, xp, yt, yp);
  }
  /*NOTREACHED*/ return 0;
}

/* z = truncate-remainder(x, y)  [integer real numbers only] */
numt_t gnumtrem(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (!isreal(xt) || !isreal(yt)) return setfail(EDOM);
  if (isflo(xt) || isflo(yt)) {
    double x = isflo(xt) ? getflo(xp) : rattod(xt, xp);
    double y = isflo(yt) ? getflo(yp) : rattod(yt, yp);
    double qi; modf(x/y, &qi);
    return setflo(zp, x - qi*y);
  } else {
    return intrem(zp, xt, xp, yt, yp);
  }
  /*NOTREACHED*/ return 0;
}

/* z = floor-quotient(x, y)  [integer real numbers only] */
numt_t gnumfquo(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (!isreal(xt) || !isreal(yt)) return setfail(EDOM);
  if (isflo(xt) || isflo(yt)) {
    double x = isflo(xt) ? getflo(xp) : rattod(xt, xp);
    double y = isflo(yt) ? getflo(yp) : rattod(yt, yp);
    return setflo(zp, floor(x/y));
  } else {
    return intfquo(zp, xt, xp, yt, yp);
  }
  /*NOTREACHED*/ return 0;
}

/* z = floor-remainder(x, y)  [integer real numbers only] */
numt_t gnumfrem(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (!isreal(xt) || !isreal(yt)) return setfail(EDOM);
  if (isflo(xt) || isflo(yt)) {
    double x = isflo(xt) ? getflo(xp) : rattod(xt, xp);
    double y = isflo(yt) ? getflo(yp) : rattod(yt, yp);
    return setflo(zp, x - floor(x/y)*y);
  } else {
    return intfrem(zp, xt, xp, yt, yp);
  }
  /*NOTREACHED*/ return 0;
}

/* q = integer-sqrt(x), r = x - q*q  [non-negative integer real numbers only] */
void gnumsqrti(numt_t *pqt, nump_t *qp, numt_t *prt, nump_t *rp,
               numt_t xt, const nump_t *xp)
{
  if (!xt) { errno = EDOM; *pqt = *prt = NUMT_NONE; return; }
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(isreal(xt));  /* gnumsqrti: complex number */
  assert(gnumcmp0(xt, xp, NCMP_GE));  /* gnumsqrti: negative number */
  if (isflo(xt)) {
    double x = getflo(xp), q = floor(sqrt(x));
    /* adjust for floating-point rounding near perfect squares */
    while ((q+1)*(q+1) <= x) q += 1.0;
    while (q*q > x) q -= 1.0;
    *pqt = setflo(qp, q);
    *prt = setflo(rp, x - q*q);
  } else {
    intsqrt(pqt, qp, prt, rp, xt, xp);
  }
}

/* q = integer-sqrt(x) [non-negative integer real numbers only] */
numt_t gnumsqrtiq(nump_t *qp, numt_t xt, const nump_t *xp)
{
  nump_t rp[4]; numt_t rt, qt;
  gnumsqrti(&qt, qp, &rt, rp, xt, xp);
  numfini(rt, rp);
  return qt;
}

/* r = x - integer-sqrt(x)^2 [non-negative integer real numbers only] */
numt_t gnumsqrtir(nump_t *rp, numt_t xt, const nump_t *xp)
{
  nump_t qp[4]; numt_t qt, rt;
  gnumsqrti(&qt, qp, &rt, rp, xt, xp);
  numfini(qt, qp);
  return rt;
}

/* z = sqrt(x)  [generic; result may be inexact complex] */
numt_t gnumsqrt(nump_t *zp, numt_t xt, const nump_t *xp)
{
  double rx, ix, re, im;
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (israt(xt)) {
    /* An exact real.  One attempt at an exact root covers the fixnum, the
     * bignum and the ratio: bnrtrysqrt takes a denominator of one, and it
     * reduces the pair itself.  A negative argument answers 0+qi. */
    bignumll_t nll, dll;
    bignum_t *nq = NULL, *dq = NULL;
    numt_t nt = NUMT_RAT_N(xt), dt = NUMT_RAT_D(xt);
    bignum_t *n = isbig(nt) ? getbig(xp) : bnx_makell(&nll, getfix(xp));
    bignum_t *d = isbig(dt) ? getbig(&xp[1])
                            : bnx_makell(&dll, dt ? getfix(&xp[1]) : 1);
    int neg = bnsign(n) < 0;
    nump_t *rp = neg ? &zp[2] : zp;   /* the root is the imaginary part */
    numt_t rt;
    if (bnrtrysqrt(n, d, &nq, &dq)) {
      numt_t nqt = setbnorm(&rp[0], nq);
      if (bnwidths(dq) > FIXNUM_WIDTH) {
        rt = NUMT_MKRAT(nqt, setbig(&rp[1], dq));
      } else {  /* a denominator of one must leave no denominator slot */
        long dl = bntol(dq);
        bnfree(dq);
        rt = (dl == 1) ? nqt : NUMT_MKRAT(nqt, setfix(&rp[1], dl));
      }
      if (!neg) return rt;
      return NUMT_MKCOM(setfix(zp, 0), rt);
    }
    rt = setflo(rp, bnrsqrttod(n, d));  /* sqrt(|n|/d) */
    if (!neg) return rt;
    return NUMT_MKCOM(setflo(zp, 0.0), rt);
  }
  if (isrect(xt)) {  /* exact, with a nonzero imaginary part: go inexact */
    recttodd(xt, xp, &rx, &ix);
    cmath_sqrt(rx, ix, &re, &im);
    return NUMT_MKCOM(setflo(zp, re), setflo(&zp[2], im));
  }
  if (isreal(xt)) {  /* a flonum */
    rx = getflo(xp);
    /* traditionally no imaginary NaN is added, although it would make sense */
    if (rx != rx) return setflo(zp, rx);
    /* IEEE 754 asks for sqrt(-0.0) to be -0.0, so -0.0 goes here */
    if (rx >= 0.0) return setflo(zp, sqrt(rx));
    return NUMT_MKCOM(setflo(zp, 0.0), setflo(&zp[2], sqrt(-rx)));
  }
  {  /* an inexact complex */
    rx = getflo(xp);
    ix = NUMT_COM_I(xt) ? getflo(&xp[2]) : 0.0;
    if (ix == 0.0 && rx > 0.0)
      return NUMT_MKCOM(setflo(zp, sqrt(rx)), setflo(&zp[2], ix));
    cmath_sqrt(rx, ix, &re, &im);
    return NUMT_MKCOM(setflo(zp, re), setflo(&zp[2], im));
  }
  /*NOTREACHED*/ return 0;
}


/* see below */
int gnumodd(numt_t xt, const nump_t *xp);
numt_t gnumangl(nump_t *zp, numt_t xt, const nump_t *xp);

/* z = expt(x, y)  [generic] */
/* exact base with exact integer exponent stays exact; may go inexact otherwise */
numt_t gnumexpt(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  double rx, ix, ry, iy, rz, iz;
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */

  /* The cases that hold whatever the base is, for an exact exponent only:
   * an inexact exponent makes the answer inexact, and the flonum rules
   * below answer those.  x^0 comes first, since 0^0 is 1 rather than 0. */
  if (isrect(yt)) {
    if (isfix(yt) && getfix(yp) == 0) return setfix(zp, 1);
    if (isfix(xt) && getfix(xp) == 1) return setfix(zp, 1);
    /* 0^y, for an exact real y; an exact complex one falls through */
    if (isfix(xt) && getfix(xp) == 0 && israt(yt))
      return ratsign(yt, yp) < 0 ? setfail(EDOM) : setfix(zp, 0);
  }

  if (isint(yt)) {  /* an exact integer exponent */
    if (isfix(yt) && getfix(yp) == 1) return numdup(zp, xt, xp);
    if (isfix(yt) && getfix(yp) == -1) return gnumrecip(zp, xt, xp);
    if (isfix(xt) && getfix(xp) == -1)
      return intodd(yt, yp) ? setfix(zp, -1) : setfix(zp, 1);
    /* 2^y by shifting rather than multiplying */
    if (isfix(xt) && getfix(xp) == 2) {
      long x = getfix(yp), ax = labs(x); /* legal even if bignum */
      if (isbig(yt) || ax >= BIGNUM_MAX_BITS) return setfail(ERANGE);
      if (x > 0 && ax < FIXNUM_WIDTH-1) return setfix(zp, 1L << ax);
      if (x > 0) return setbig(zp, bnashll(bn1, ax));
      if (ax < FIXNUM_WIDTH-1) return NUMT_MKRAT(setfix(zp, 1), setfix(&zp[1], 1L << ax));
      return NUMT_MKRAT(setfix(zp, 1), setbig(&zp[1], bnashll(bn1, ax)));
    }
    if (isflo(xt)) {
      /* pow answers every case the special handling here used to -- the
       * zero, one and minus-one bases, and the overflow or underflow a
       * huge exponent forces.  Where a bignum y rounds on its way to a
       * double only a base very close to one would notice, and that was
       * never handled either. */
      double y = inttod(yt, yp);
      return setflo(zp, pow(getflo(xp), y));
    }
    if (iscomp(xt)) {
      comptodd(xt, xp, &rx, &ix);
      cmath_pow(rx, ix, inttod(yt, yp), 0.0, &rz, &iz);
      return NUMT_MKCOM(setflo(zp, rz), setflo(&zp[2], iz));
    }
    /* an exact base: the result is exact.  A negative exponent is the
     * reciprocal of the positive one. */
    if (intsign(yt, yp) < 0) {
      nump_t tp[4]; numt_t tt; nump_t np[2]; numt_t nt; numt_t zt;
      nt = intneg(np, yt, yp);
      tt = gnumexpt(tp, xt, xp, nt, np);
      numfini(nt, np);
      if (tt == NUMT_NONE) return NUMT_NONE;
      zt = gnumrecip(zp, tt, tp);
      numfini(tt, tp);
      return zt;
    }
    {
      /* An exact power can be arbitrarily large, so one whose width would
       * pass what a bignum may hold is refused rather than attempted. */
      size_t w = gnumwidthu(xt, xp);
      nump_t ap[4]; numt_t at;
      nump_t ep[1]; numt_t et;
      nump_t rp[4]; numt_t rt;
      if (!isfix(yt) || (w > 1 && (size_t)labs(getfix(yp)) > BIGNUM_MAX_BITS / w))
        return setfail(ERANGE);
      at = numdup(ap, xt, xp);
      et = numdup(ep, yt, yp);
      rt = setfix(rp, 1);
      while (!(isfix(et) && getfix(ep) == 0)) {
        if (intodd(et, ep)) {  /* odd(e): r := r*a */
          nump_t tp[4]; numt_t tt = gnummul(tp, rt, rp, at, ap);
          numfini(rt, rp); rt = nummove(rp, tt, tp);
        }
        {  /* e := e/2 */
          nump_t twop[1]; numt_t two = setfix(twop, 2);
          nump_t tp[1]; numt_t tt = intquo(tp, et, ep, two, twop);
          numfini(et, ep); et = tt; ep[0] = tp[0];
        }
        if (!(isfix(et) && getfix(ep) == 0)) {  /* a := a*a */
          nump_t tp[4]; numt_t tt = gnummul(tp, at, ap, at, ap);
          numfini(at, ap); at = nummove(ap, tt, tp);
        }
      }
      numfini(at, ap); numfini(et, ep);
      return nummove(zp, rt, rp);
    }
  }

  if (isflo(yt)) {
    double y = getflo(yp);
    if (y != y) return setflo(zp, y);                      /* y is NaN */
    if (isflo(xt) && getflo(xp) != getflo(xp)) return setflo(zp, getflo(xp));
    if (y == 0.0) return setflo(zp, 1.0);
    if (y == 1.0) return gnumtoi(zp, xt, xp);
    if (y == -1.0) {
      nump_t tp[1]; numt_t tt = setflo(tp, 1.0);
      return gnumdiv(zp, tt, tp, xt, xp);
    }
    /* 0^y, 1^y and (-1)^y, all answering inexactly because y is */
    if ((isfix(xt) && getfix(xp) == 0) || (isflo(xt) && getflo(xp) == 0.0)) {
      int neg = isflo(xt) && 1.0/getflo(xp) < 0.0 && gnumodd(yt, yp) > 0;
      if (y >= 0.0) return setflo(zp, neg ? -0.0 : 0.0);
      return setflo(zp, neg ? -HUGE_VAL : HUGE_VAL);
    }
    if ((isfix(xt) && getfix(xp) == 1) || (isflo(xt) && getflo(xp) == 1.0))
      return setflo(zp, 1.0);
    if ((isfix(xt) && getfix(xp) == -1) || (isflo(xt) && getflo(xp) == -1.0))
      switch (gnumodd(yt, yp)) {
        case 0: return setflo(zp, 1.0);   /* even */
        case 1: return setflo(zp, -1.0);  /* odd */
        default: ;                        /* neither; fall through */
      }
    /* a non-negative flonum base: pow, which gets the zero, one and
     * minus-one bases right by itself.  A negative base needs the complex
     * answer, and an exact one may yet be exact, so both fall through. */
    if (isflo(xt) && getflo(xp) >= 0.0)
      return setflo(zp, pow(getflo(xp), y));
  }

  /* anything left goes inexact through the polar form */
  gnumtodd(xt, xp, &rx, &ix);
  gnumtodd(yt, yp, &ry, &iy);
  cmath_pow(rx, ix, ry, iy, &rz, &iz);
  /* a positive real base and a real exponent answer a real */
  if (isrect(xt) && isreal(yt) && rx > 0.0 && iz == 0.0) return setflo(zp, rz);
  return NUMT_MKCOM(setflo(zp, rz), setflo(&zp[2], iz));
}


/* z = real-part(x) */
numt_t gnumreal(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isreal(xt)) {
    return numdup(zp, xt, xp);
  } else if (isrect(xt)) {
    return numdup(zp, NUMT_COM_R(xt), xp);
  } else {
    /* compnum */
    return setflo(zp, getflo(xp));
  }
  /*NOTREACHED*/ return 0;
}

/* z = imag-part(x) */
numt_t gnumimag(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isreal(xt)) {
    /* real number: imaginary part is exact 0 */
    return setfix(zp, 0);
  } else if (isrect(xt)) {
    return numdup(zp, NUMT_COM_I(xt), &xp[2]);
  } else {
    /* compnum */
    return NUMT_COM_I(xt) ? setflo(zp, getflo(&xp[2])) : setflo(zp, 0.0);
  }
  /*NOTREACHED*/ return 0;
}

/* z = magnitude(x) [a.k.a. abs for reals] */
numt_t gnummagn(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isreal(xt)) {
    return realabs(zp, xt, xp);
  } else if (isrect(xt)) {
    /* exact complex: do the math directly */
    nump_t rp[2]; numt_t rt = intmul(rp, NUMT_COM_R(xt), xp, NUMT_COM_R(xt), xp); 
    nump_t ip[2]; numt_t it = intmul(ip, NUMT_COM_I(xt), &xp[2], NUMT_COM_I(xt), &xp[2]); 
    nump_t sp[2]; numt_t st = intadd(sp, rt, rp, it, ip);
    numt_t zt; numfini(rt, rp); numfini(it, ip);
    zt = gnumsqrt(zp, st, sp);
    numfini(st, sp);
    return zt;
  } else {
    /* inexact complex: use tw_hypot */
    double rx, ix; comptodd(xt, xp, &rx, &ix);
    return setflo(zp, tw_hypot(rx, ix));
  }
  /*NOTREACHED*/ return 0;
}

/* z = angle(x)  [always inexact] */
numt_t gnumangl(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isfix(xt) && getfix(xp) == 0) return setfail(EDOM);
  if (isflo(xt)) {
    double x = getflo(xp);
    int neg = (x == 0.0) ? 1.0/x < 0.0 : x < 0.0; 
    return setflo(zp, neg ? TW_PI : 0.0);
  } else if (israt(xt)) {
    return ratsign(xt, xp) < 0 ? setflo(zp, TW_PI) : setfix(zp, 0);
  } else if (isrect(xt)) {
    double rx, ix;
    recttodd(xt, xp, &rx, &ix);
    return setflo(zp, atan2(ix, rx));
  } else {
    double rx = getflo(xp), ix = NUMT_COM_I(xt) ? getflo(&xp[2]) : 0.0;
    return setflo(zp, atan2(ix, rx));
  }
  /*NOTREACHED*/ return 0;
}

/* z = make-rectangular(x, y)  [x, y must be real] */
numt_t gnummkrec(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (!isreal(xt) || !isreal(yt)) return setfail(EDOM);
  if (isfix(yt) && getfix(yp) == 0) {
    /* stay real */
    return numdup(zp, xt, xp);
  } else if (isflo(xt) || isflo(yt)) {
    /* inexact: always produces compnum */
    double x = isflo(xt) ? getflo(xp) : rattod(xt, xp);
    double y = isflo(yt) ? getflo(yp) : rattod(yt, yp);
    return NUMT_MKCOM(setflo(zp, x), setflo(&zp[2], y));
  } else {
    /* both exact */
    numt_t rt = numdup(zp, xt, xp);
    numt_t it = numdup(&zp[2], yt, yp);
    return NUMT_MKCOM(rt, it);
  }
  /*NOTREACHED*/ return 0;
}

/* z = make-polar(r, theta)  [always inexact] */
numt_t gnummkpol(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (!isreal(xt) || !isreal(yt)) return setfail(EDOM);
  if ((isfix(yt) && getfix(yp) == 0) || (isfix(xt) && getfix(xp) == 0)) {
    return numdup(zp, xt, xp);
  } else {
    double m = isflo(xt) ? getflo(xp) : rattod(xt, xp);
    if (isflo(yt)) {
      double a = getflo(yp);
      return NUMT_MKCOM(setflo(zp, m*cos(a)), setflo(&zp[2], m*sin(a)));
    } else {
      double sa, ca; ratsincos(yt, yp, &sa, &ca);
      return NUMT_MKCOM(setflo(zp, m*ca), setflo(&zp[2], m*sa));
    }
  }
  /*NOTREACHED*/ return 0;
}

/* inexact transcendental functions: all return inexact (compnum if needed) */

/* z = exp(x) */
numt_t gnumexp(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isfix(xt) && getfix(xp) == 0) {
    return setfix(zp, 1); /* consistent with log, expt */
  } else if (isreal(xt)) {
    double x = isflo(xt) ? getflo(xp) : rattod(xt, xp);
    return setflo(zp, exp(x));
  } else { /* complex, exact or not */
    double rx, ix, re, im;
    gnumtodd(xt, xp, &rx, &ix);
    cmath_exp(rx, ix, &re, &im);
    return NUMT_MKCOM(setflo(zp, re), setflo(&zp[2], im));
  }
  /*NOTREACHED*/ return 0;
}

/* z = log(x)  [natural log; may produce complex for negative reals] */
numt_t gnumlog(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isfix(xt)) {
    long x = getfix(xp);
    if (x == 0) return setfail(EDOM); /* most Schemes fail */
    if (x == 1) return setfix(zp, 0); /* consistent with exp */
    if (x >= 0) return setflo(zp, log(x));
    return NUMT_MKCOM(setflo(zp, log(labs(x))), setflo(&zp[2], TW_PI));
  } else if (isbig(xt)) {
    bignum_t *x = getbig(xp);
    if (bnsign(x) >= 0) return setflo(zp, bnlogtod(x));
    return NUMT_MKCOM(setflo(zp, bnlogtod(x)), setflo(&zp[2], TW_PI));
  } else if (israt(xt)) {
    int sign = intsign(NUMT_RAT_N(xt), xp);
    bignumll_t nxll, dxll;
    numt_t nxt = NUMT_RAT_N(xt), dxt = NUMT_RAT_D(xt); 
    bignum_t *nx = isbig(nxt) ? getbig(xp)   : bnx_makell(&nxll, getfix(xp));
    bignum_t *dx = isbig(dxt) ? getbig(&xp[1]) : bnx_makell(&dxll, dxt ? getfix(&xp[1]) : 1);
    double z = bnrlogtod(nx, dx); /* z = log(|nx|/dx), accurate around 1 */
    if (sign >= 0) return setflo(zp, z);
    return NUMT_MKCOM(setflo(zp, z), setflo(&zp[2], TW_PI));
  } else if (isflo(xt)) {
    double x = getflo(xp);
    /* if (x > 0.0 || x == 0.0 && 1.0/x > 0.0) return setflo(zp, log(x)); */
    if (x >= 0.0) return setflo(zp, log(x));
    return NUMT_MKCOM(setflo(zp, log(-x)), setflo(&zp[2], TW_PI));
  } else { /* complex, exact or not */
    double rx, ix, re, im;
    gnumtodd(xt, xp, &rx, &ix);
    cmath_log(rx, ix, &re, &im);
    return NUMT_MKCOM(setflo(zp, re), setflo(&zp[2], im));
  }
  /*NOTREACHED*/ return 0;
}

numt_t gnumlogn(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  /* special case of y = 10 and real x using log10 */
  /* TODO: special case of y = 2 and real x using C99 log2 */
  if (isfix(yt) && getfix(yp) == 10 && isreal(xt)) {
    if (isfix(xt) && getfix(xp) == 0) {
      return setfail(EDOM); /* most Schemes fail */
    } else if (isfix(xt) && getfix(xp) == 1) {
      return setfix(zp, 0); /* consistent with exp */
    } else { /* isreal(xt) */
      double x = isflo(xt) ? getflo(xp) : rattod(xt, xp);
      if (isflo(xt) || (x != 0.0 && fabs(x) < HUGE_VAL)) { /* rat is ok */
        if (x >= 0.0) return setflo(zp, log10(x));
        /* negative real: log10(x) = log10|x| + i*pi/log(10) */
        return NUMT_MKCOM(setflo(zp, log10(-x)), setflo(&zp[2], TW_PI_LN10));
      }
    } /* else fall thru */
  } 
  { /* log x over log y; this answers for int and rat x too */
    nump_t lxp[4]; numt_t lxt = gnumlog(lxp, xt, xp);
    nump_t lyp[4]; numt_t lyt = gnumlog(lyp, yt, yp);
    numt_t zt = gnumdiv(zp, lxt, lxp, lyt, lyp);
    numfini(lxt, lxp); numfini(lyt, lyp);
    return zt;
  }
  /*NOTREACHED*/ return 0;
}

/* z = sin(x) */
numt_t gnumsin(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isfix(xt) && getfix(xp) == 0) {
    return setfix(zp, 0); /* consistent with exp */
  } else if (isreal(xt)) {
    if (isflo(xt)) return setflo(zp, sin(getflo(xp)));
    else { double s, c; ratsincos(xt, xp, &s, &c); return setflo(zp, s); }
  } else { /* complex, exact or not */
    double rx, ix, re, im;
    gnumtodd(xt, xp, &rx, &ix);
    cmath_sin(rx, ix, &re, &im);
    return NUMT_MKCOM(setflo(zp, re), setflo(&zp[2], im));
  }
  /*NOTREACHED*/ return 0;
}

/* z = cos(x) */
numt_t gnumcos(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isfix(xt) && getfix(xp) == 0) {
    return setfix(zp, 1); /* consistent with exp */
  } else if (isreal(xt)) {
    if (isflo(xt)) return setflo(zp, cos(getflo(xp)));
    else { double s, c; ratsincos(xt, xp, &s, &c); return setflo(zp, c); }
  } else { /* complex, exact or not */
    double rx, ix, re, im;
    gnumtodd(xt, xp, &rx, &ix);
    cmath_cos(rx, ix, &re, &im);
    return NUMT_MKCOM(setflo(zp, re), setflo(&zp[2], im));
  }
  /*NOTREACHED*/ return 0;
}

/* z = tan(x) */
numt_t gnumtan(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isfix(xt) && getfix(xp) == 0) {
    return setfix(zp, 0); /* consistent with exp */
  } else if (isreal(xt)) {
    if (isflo(xt)) return setflo(zp, tan(getflo(xp)));
    else return setflo(zp, rattan(xt, xp));
  } else { /* complex, exact or not */
    double rx, ix, re, im;
    gnumtodd(xt, xp, &rx, &ix);
    cmath_tan(rx, ix, &re, &im);
    return NUMT_MKCOM(setflo(zp, re), setflo(&zp[2], im));
  }
  /*NOTREACHED*/ return 0;
}

/* z = asin(x) */
numt_t gnumasin(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isfix(xt) && getfix(xp) == 0) {
    return setfix(zp, 0); /* consistent with sin */
  } else if (isflo(xt) && getflo(xp) != getflo(xp)) { /* NaN */
    /* traditionally imag NaN is not added (although it makes sense) */
    return setflo(zp, HUGE_VAL-HUGE_VAL); /* just real NaN */
  } else { /* flonum, or complex, exact or not */
    double rx, ix, re, im;
    if (isflo(xt)) rx = getflo(xp), ix = 0.0;
    else gnumtodd(xt, xp, &rx, &ix);
    if (ix == 0.0 && rx >= -1.0 && rx <= 1.0) {
      if (isreal(xt)) return setflo(zp, asin(rx));
      return NUMT_MKCOM(setflo(zp, asin(rx)), setflo(&zp[2], 0.0));
    }
    cmath_asin(rx, ix, &re, &im);
    /* C99 conventions => R7RS */
    if (isreal(xt)) { 
      if       (rx > 1.0) im = -fabs(im);
      else if (rx < -1.0) im =  fabs(im);
    } else if (ix == 0.0) {
      if   (1.0/ix < 0.0) im = -fabs(im);
      else                im = fabs(im);
    }
    return NUMT_MKCOM(setflo(zp, re), setflo(&zp[2], im));
  }
  /*NOTREACHED*/ return 0;
}

/* z = acos(x) */
numt_t gnumacos(nump_t *zp, numt_t xt, const nump_t *xp)
{
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isfix(xt) && getfix(xp) == 1) {
    return setfix(zp, 0); /* consistent with cos */
  } else if (isflo(xt) && getflo(xp) != getflo(xp)) { /* NaN */
    /* traditionally imag NaN is not added (although it makes sense) */
    return setflo(zp, HUGE_VAL-HUGE_VAL); /* just real NaN */
  } else { /* flonum, or complex, exact or not */
    double rx, ix, re, im;
    if (isflo(xt)) rx = getflo(xp), ix = 0.0;
    else gnumtodd(xt, xp, &rx, &ix);
    if (ix == 0.0 && rx >= -1.0 && rx <= 1.0) {
      if (isreal(xt)) return setflo(zp, acos(rx));
      return NUMT_MKCOM(setflo(zp, acos(rx)), setflo(&zp[2], 0.0));
    }
    cmath_acos(rx, ix, &re, &im);
    /* C99 conventions => R7RS */
    if (isreal(xt)) {
      if       (rx > 1.0) im = fabs(im);
      else if (rx < -1.0) im = -fabs(im);
    } else if (ix == 0.0) {
      if   (1.0/ix < 0.0) im = fabs(im);
      else                im = -fabs(im);
    }
    return NUMT_MKCOM(setflo(zp, re), setflo(&zp[2], im));
  }
  /*NOTREACHED*/ return 0;
}

/* z = atan(x) [1-argument] */
numt_t gnumatan(nump_t *zp, numt_t xt, const nump_t *xp)
{
  double rx, ix, re, im;
  if (!xt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isfix(xt) && getfix(xp) == 0) {
    return setfix(zp, 0); /* consistent with tan */
  } else if (isreal(xt)) {
    rx = isflo(xt) ? getflo(xp) : rattod(xt, xp);
    ix = 0.0;
  } else {
    gnumtodd(xt, xp, &rx, &ix);
  }
  if (ix == 0.0) {
    if (isreal(xt)) return setflo(zp, atan(rx));
    return NUMT_MKCOM(setflo(zp, atan(rx)), setflo(&zp[2], 0.0));
  }
  cmath_atan(rx, ix, &re, &im);
  return NUMT_MKCOM(setflo(zp, re), setflo(&zp[2], im));
}

/* z = atan(y, x) [2-argument, real only] */
numt_t gnumatan2(nump_t *zp, numt_t yt, const nump_t *yp, numt_t xt, const nump_t *xp)
{
  if (!xt || !yt) return setfail(EDOM);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  assert(NUMT_IS_VALID(yt));  /* unsupported number type */
  if (!isreal(xt) || !isreal(yt)) return setfail(EDOM);
  /* special corner case fixes */
  if (isfix(yt) && getfix(yp) == 0 && isfix(xt)) {
    if (getfix(xp) > 0) return setfix(zp, 0); 
    else if (getfix(xp) < 0) return setflo(zp, TW_PI); 
    else return setfail(EDOM);
  } else if (israt(yt) && israt(xt) && ratsign(xt, xp) != 0) {
    /* Both exact: divide first, so that a value past DBL_MAX does not
     * reach atan2 as an infinity and lose the quadrant.  atan carries
     * the ratio, the sign of x carries the quadrant. */
    nump_t tp[2]; numt_t tt; double a;
    tt = ratdiv(tp, yt, yp, xt, xp);
    a = atan(rattod(tt, tp));
    numfini(tt, tp);
    if (ratsign(xt, xp) > 0) return setflo(zp, a);
    if (ratsign(yt, yp) >= 0) return setflo(zp, a + TW_PI);
    return setflo(zp, a - TW_PI);
  } else {
    double y = isflo(yt) ? getflo(yp) : rattod(yt, yp);  /* first arg is y */
    double x = isflo(xt) ? getflo(xp) : rattod(xt, xp);  /* second arg is x */
    /* apparently, these atan2 fixes are needed */
    if (y >= HUGE_VAL) {
      /* atan2(+inf.0,+inf.0) => pi/4 */
      if (x >= HUGE_VAL) return setflo(zp, TW_PI_4);
      /* atan2(+inf.0,-inf.0) => 3pi/4 */
      if (x <= -HUGE_VAL) return setflo(zp, TW_PI-TW_PI_4);
    } else if (y <= -HUGE_VAL) {
      /* atan2(-inf.0,+inf.0) => -pi/4 */
      if (x >= HUGE_VAL) return setflo(zp, -TW_PI_4);
      /* atan2(-inf.0,-inf.0) => -pi/2 instead of -3pi/4 */
      if (x <= -HUGE_VAL) return setflo(zp, -TW_PI+TW_PI_4);
    } else if (y == 0.0) {
      /* atan2(-0.0,-1.0) => -pi */
      if (tw_zeroneg(y) && x == -1.0) return setflo(zp, -TW_PI);
      /* atan2(-0.0,-0.0) => -pi */
      if (tw_zeroneg(y) && x == 0.0 && tw_zeroneg(x)) return setflo(zp, -TW_PI);
      /* atan2(+0.0,-0.0) => +pi */
      if (!tw_zeroneg(y) && x == 0.0 && tw_zeroneg(x)) return setflo(zp, TW_PI);
    }
    return setflo(zp, atan2(y, x));
  }
  /*NOTREACHED*/ return 0;
}

/* odd?(x) and even?(x)  [integer real numbers only] */
int gnumodd(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return -1;
  if (isflo(xt)) {
    double d = getflo(xp);
    return flisint(d) ? flisint((d + 1.0) / 2.0) : -1;
  } else if (isint(xt)) {
    return intodd(xt, xp);
  }
  return -1;
}

int gnumeven(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return -1;
  if (isflo(xt)) {
    double d = getflo(xp);
    return flisint(d) ? flisint(d / 2.0) : -1;
  } else if (isint(xt)) {
    return !intodd(xt, xp);
  }
  return -1;
}

int gnumzero(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isfix(xt)) return getfix(xp) == 0;
  if (isflo(xt)) return getflo(xp) == 0.0;
  if (iscomp(xt)) return getflo(xp) == 0.0 && getflo(&xp[2]) == 0.0;
  return 0;
}

int gnumpositive(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return -1;
  return realcmp0(xt, xp, NCMP_GT);
}

int gnumnegative(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return -1;
  return realcmp0(xt, xp, NCMP_LT);
}

/* exact?(x) and inexact?(x) */
int gnumexactp(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  (void)xp;
  return isrect(xt);
}

int gnuminexactp(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  (void)xp;
  return !isrect(xt);
}

int gnumintegerp(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return 0;
  return isflo(xt) ? flisint(getflo(xp)) : isint(xt);
}

int gnumrationalp(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (!isreal(xt)) return 0;
  if (isflo(xt)) {
    double x = getflo(xp);
    return (x == x) && (x > -HUGE_VAL) && (x < HUGE_VAL);
  }
  return 1;  /* all exact reals are rational */
}

int gnumrealp(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  return isreal(xt);
}

int gnumcomplexp(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  (void)xp;
  return 1;  /* all generic numbers are complex */
}

int gnumnumberp(numt_t xt, const nump_t *xp)
{
  (void)xp;
  return NUMT_IS_VALID(xt); /* whatever */
}

int gnumfinitep(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  if (isrect(xt)) return 1;  /* all exact numbers are finite */
  if (NUMT_COM_R(xt) == NUMT_FLO) {
    double x = getflo(xp);
    if (x != x || x <= -HUGE_VAL || x >= HUGE_VAL) return 0;
  }
  if (NUMT_COM_I(xt) == NUMT_FLO) {
    double y = getflo(&xp[2]);
    if (y != y || y <= -HUGE_VAL || y >= HUGE_VAL) return 0;
  }
  return 1;
}

int gnuminfinitep(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  if (isrect(xt)) return 0;  /* all exact numbers are finite */
  if (NUMT_COM_R(xt) == NUMT_FLO) {
    double x = getflo(xp);
    if (x <= -HUGE_VAL || x >= HUGE_VAL) return 1;
  }
  if (NUMT_COM_I(xt) == NUMT_FLO) {
    double y = getflo(&xp[2]);
    if (y <= -HUGE_VAL || y >= HUGE_VAL) return 1;
  }
  return 0;
}

int gnumnanp(numt_t xt, const nump_t *xp)
{
  if (!xt) return (errno = EDOM), 0;
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isrect(xt)) return 0;
  else {
    double x = getflo(xp);
    if (x != x) return 1;
    if (NUMT_COM_I(xt)) {
      double y = getflo(&xp[2]);
      if (y != y) return 1;
    }
    return 0;
  }
  /*NOTREACHED*/ return 0;
}


/* returns NUMT_NONE and sets errno on failure */
numt_t strtognum(nump_t *zp, const char *str, char **endptr, int radix)
{
  numt_t zt = NUMT_NONE; char *cp;
  int forceie = 0; /* -1=#i 1=#e */
  int flags = 0; /* CNF_XXX|... */
  int exact;
  assert(str); assert(radix >= 2 && radix <= 36);
  /* returns start of complex part and sets radix/ie; returns NULL on errors */
  if ((cp = check_number(str, &radix, &forceie, &flags)) == NULL) { 
    /* invalid number syntax */
    if (endptr) *endptr = (char*)str;
    return setfail(EDOM);
  }
  /* [cco] an inexact spelling has to be in a radix that can hold one, which is
     the same set the writer above admits (opt/n_tower.c guards strtognum this
     way; radix 4 is not in it, and skip_ureal's own arm for 4 is reached only
     through strtoreal, which the harness uses) */
  if (flags & (CNF_DOTEXP|CNF_INFNAN|CNF_NONR7)) {
    if (radix != 2 && radix != 8 && radix != 10 && radix != 16) {
      if (endptr) *endptr = (char*)str;
      return setfail(EDOM);
    }
  }
  /* positon at the start of complex */
  str = (const char *)cp;
  /* #e reads exactly, #i inexactly, and a number with neither reads the way
   * it is written: exactly unless it carries a decimal point or an exponent */
  exact = (forceie > 0) || (forceie == 0 && !(flags & CNF_DOTEXP));
  zt = strtocplx(zp, str, endptr, radix, exact);
  if (exact && iscomp(zt)) { /* the polar form went inexact */
    if (forceie > 0) zt = setfail(ERANGE);  /* which #e may not do */
    else if (errno == ERANGE) errno = 0;    /* but a plain read may */
  }
  return zt;
}

/* # of chars needed for x in radix; return 0 if x is inexact and radix != 10  */
size_t gnumfmtsize(numt_t xt, const nump_t *xp, int radix)
{
  size_t n;   /* hoisted: WCPL wants the declarations first */
  assert(radix >= 2 && radix <= 36);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  /* [cco] opt/n_tower.c guards gnumfmtsize and gnumtostr this way, and the
     interpreter's answers follow from it: an inexact number has text in 2, 8,
     10 and 16 and nowhere else -- NOT in 4, although a bare flonum prints
     there, because that one goes through dntostr instead.  Matching the
     interpreter means matching this too. */
  if (!isrect(xt) && radix != 2 && radix != 8 && radix != 10 && radix != 16)
    return 0;
  if (israt(xt)) return ratfmtsize(xt, xp, radix);
  if (isrect(xt))  /* exact, with an imaginary part; the first size
                      includes a trailing nul that the sign may take */
    return ratfmtsize(NUMT_COM_R(xt), xp, radix)
         + ratfmtsize(NUMT_COM_I(xt), &xp[2], radix) + 1;
  /* [cco] 0 means the radix has no inexact syntax at all, and a complex has to
     say so too: *2 + 2 turned that 0 into a 2, and comptostr then wrote into a
     buffer sized for nothing, which is where flotostr's assert(len >= 7) went
     off.  The interpreter's copy guards the same way (opt/n_tower.c). */
  n = fnfmtsize(radix);
  if (n == 0) return 0;
  /* not a block ending in a return: WCPL asks that the last statement of a
     non-void function BE a return, and does not read a block as one */
  return isflo(xt) ? n : n*2 + 2;
}

/* format x into buffer; len should be as calculated by gnumfmtsize;
 * returns ptr to first char of zero-terminated result in buffer
 * or NULL if an inexact number is printed in wrong radix. */
char *gnumtostr(char *buffer, size_t len, numt_t xt, const nump_t *xp, int radix)
{
  assert(radix >= 2 && radix <= 36);
  assert(NUMT_IS_VALID(xt));  /* unsupported number type */
  if (isrect(xt)) {
    return recttostr(buffer, len, xt, xp, radix);
  } else {
    /* [cco] the same guard gnumfmtsize carries, for the same reason */
    if (radix != 2 && radix != 8 && radix != 10 && radix != 16) return NULL;
    return comptostr(buffer, len, xt, xp, radix);
  }
  /*NOTREACHED*/ return NULL;
}




