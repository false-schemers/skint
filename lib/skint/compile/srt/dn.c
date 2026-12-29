/* dn.c -- a number and its text, for every configuration.
 *
 * This is the compiled runtime's copy of what n.c is to the interpreter:
 * the layer that turns a double into digits and digits back into a double,
 * in radix ten and in the power-of-two radices, with no opinion about what
 * kinds of number exist above it.  The interpreter keeps it in n.c, which
 * every build compiles, and opt/n_tower.c -- the whole numerical tower --
 * has no flonum text of its own: its strtoflo calls strtodn, its
 * compfmtsize calls dnfmtsize, its comptostr calls dntostr.  This module
 * is that file, and $srtm is the layer above it in either configuration.
 *
 * The entries are n.c's, minus the `mode' and `prc' arguments that only
 * the interpreter's (show) and number formatting pass: nothing in a
 * compiled program asks for a precision, so dntostr here is n.c's dntostr
 * with mode 'g' and no precision, which is what every caller wanted.
 *
 * Written in the WCPL dialect, in the single-source adapter style of the
 * other runtime files: wcpl -c makes it the $dn module, and a plain C
 * compiler gives its exports the dn_ prefix the MARV C target expects.
 * Nothing in MARV calls it, so srt/dn.mvh declares nothing and exists so
 * that including the module puts this file on the target compiler's
 * command line -- which is how $utower is arranged too. [cco]
 */

#if defined(__WCPL__)
#pragma module "dn"
#endif

/* The standard headers are included for both dialects, as the other
   adapters do. */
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
#define strtodn            dn_strtodn
#define dnfmtsize          dn_dnfmtsize
#define dntostr            dn_dntostr
#define format_double      dn_format_double
#define fmt_radix_int      dn_fmt_radix_int
#define strncmp_ci         dn_strncmp_ci
#endif

/* [cco] The C11 name for this is DBL_DECIMAL_DIG, and n.h guards that name for
   the interpreter -- but WCPL REQUIRES EVERY #if CONDITION TO MENTION __WCPL__,
   so a bare #ifndef is a compile error on the wasm target.  The value is spelled
   out under a name of this file's own instead: 17 is the answer for binary64,
   which is the only format the po2b pair below is written for. */
#define DN_DECIMAL_DIG 17

/* the decimal buffer n.h sizes as DN_DEC_BUFSIZE */
#define DN_DEC_BUFSIZE (16 + DN_DECIMAL_DIG + 32)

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

/* [cco] upper case only in mode 'a', as n.c has it -- notes.md [39] */
static int gn_digit(int x, int uc) { return (char)(x < 10 ? ('0' + x) : ((uc ? 'A' : 'a') + (x - 10))); }

/* render the exponent in a specific radix (2 to 16) */
static char *render_exp(long val, int radix, char *out, int uc)
{
  char tmp[64];
  int i = 0, j = 0, neg = 0;
  if (val < 0) { neg = 1; val = -val; }
  do { tmp[i++] = gn_digit((int)(val % (long)radix), uc); val /= (long)radix; } while (val > 0);
  if (neg) out[j++] = '-';
  while (i > 0) out[j++] = tmp[--i];
  out[j] = '\0';
  return out;
}

static char *po2b_dtoa(double x, char *buf, size_t buflen, int bbits, int echar, int mode, int prc) 
{
  double f, adj;
  int neg, e, rem, i, pos, ndig;
  int uc = (mode == 'a'); /* [cco] no caller sends it; n.c has one */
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
    render_exp(base_exp, base, val_part, uc); /* does not print '+' */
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
        buf[pos++] = gn_digit(i < GN_DIG_MAX ? dig[i] : 0, uc);
        if (i == shift) buf[pos++] = '.';
      }
      if (buf[pos-1] == '.') buf[pos++] = '0';
    } else {
      int abs_shift = -shift;
      buf[pos++] = '0'; buf[pos++] = '.';
      for (i = 0; i < abs_shift - 1; i++) buf[pos++] = '0';
      for (i = 0; i <= last_nz; i++) buf[pos++] = gn_digit(dig[i], uc);
    }
    buf[pos] = '\0';
  } else {
    buf[pos++] = gn_digit(dig[0], uc);
    if (last_nz > 0) {
      buf[pos++] = '.';
      for (i = 1; i <= last_nz; i++) buf[pos++] = gn_digit(dig[i], uc);
    }
    buf[pos] = '\0';
    strcat(buf, exp_part);
  }
  return buf;
}

/* Case folded, n chars at most: the compare the number syntax needs, which
   is case-insensitive throughout (R7RS 7.1.1).  n.c keeps it beside the
   number code for the same reason, and neither strcasecmp nor _stricmp is
   available in all three compilers this file is built with.  Copied from
   n.c:442 rather than written again. */
int strncmp_ci(const char *s1, const char *s2, size_t n)
{
  int c1, c2, d = 0; const char *e1 = s1+n;
  do { c1 = *s1++; c2 = *s2++; d = (int)((unsigned)tolower(c1) - (unsigned)tolower(c2)); }
  while (!d && c1 && c2 && s1 < e1);
  return d;
}

/* n.c's strtodec: strtod for decimal digits only.  strtod also takes
   blanks, hex and the names of infinities and NaNs, a NaN's payload
   included, and none of them is the syntax of a Scheme number. [cco] */
static double strtodec(const char *str, char **ep)
{
  const char *s = str;
  if (*s == '+' || *s == '-') ++s;
  if (*s != '.' && (*s < '0' || *s > '9')) { *ep = (char *)str; return 0.0; }
  if (*s == '0' && (s[1] == 'x' || s[1] == 'X')) { *ep = (char *)str; return 0.0; }
  return strtod(str, ep);
}

/* THE READ DISPATCH, which is n.c's strtodn: a power-of-two radix goes to
   po2b_atod and radix ten to the C library.  errno says EDOM when nothing
   was read, and an overflow or underflow is not an error -- the value is
   an infinity or a zero and the text was still a number.  A radix with no
   inexact syntax never reaches here: its caller has already refused. */
double strtodn(const char *str, int radix, char **ep)
{
  double x; char *e = (char *)str; errno = 0;
  if (radix == 2) x = po2b_atod(str, &e, 1);
  else if (radix == 4) x = po2b_atod(str, &e, 2);
  else if (radix == 8) x = po2b_atod(str, &e, 3);
  else if (radix == 10) x = strtodec(str, &e);
  else if (radix == 16) x = po2b_atod(str, &e, 4);
  else { x = HUGE_VAL-HUGE_VAL; e = (char *)str; }
  if (str == e) errno = EDOM;
  else if (errno == ERANGE) errno = 0; /* allow over/underflow */
  else if (errno) errno = EDOM;
  if (ep) *ep = e;
  return x;
}

/* THE SIZE THE WRITE BELOW NEEDS, which is n.c's dnfmtsize.  Zero means an
   inexact number has no text in this radix at all, and a caller that gets
   zero must refuse rather than write: that is the one answer every layer
   above this one propagates. */
size_t dnfmtsize(int radix)
{
  if (radix == 10) return DN_DEC_BUFSIZE;
  if (radix == 2 || radix == 4 || radix == 8 || radix == 16) return GN_BUFSIZE;
  return 0;
}

/* THE WRITE DISPATCH, which is n.c's dntostr with mode 'g' and no
   precision.  An infinity or a NaN answers its name whatever the radix,
   before the radix is looked at, exactly as n.c does it -- which is why
   (number->string +inf.0 3) is a name and not an error in a build whose
   caller does not check the radix first.  Radix ten asks %g for DBL_DIG
   digits (a subnormal may need fewer, so for one), keeps them when they
   read back as the same double and asks for one more when they do not
   (notes.md [45]), then strips the + and the
   leading zeros out of the exponent and appends .0 when there is neither a
   point nor an exponent.  Returns buf, or NULL for a radix in which an
   inexact number has no text. */
char *dntostr(char *buf, size_t len, double x, int radix)
{
  char *res = buf;
  char *s;
  int bbits, prc;
  if (x != x) return strcpy(buf, "+nan.0");
  if (x > DBL_MAX) return strcpy(buf, "+inf.0");
  if (x < -DBL_MAX) return strcpy(buf, "-inf.0");
  if (radix == 2 || radix == 4 || radix == 8 || radix == 16) {
    bbits = (radix == 2) ? 1 : (radix == 4) ? 2 : (radix == 8) ? 3 : 4;
    return po2b_dtoa(x, buf, len, bbits, (radix == 16) ? 'p' : 'e', 'g', -1);
  }
  if (radix != 10) return NULL;
  prc = (x < DBL_MIN && x > -DBL_MIN) ? 1 : DBL_DIG;
  do sprintf(buf, "%.*g", prc, x); while (prc++ < DN_DECIMAL_DIG && strtod(buf, NULL) != x);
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

/* The decimal cover the writer of a datum uses: every flonum $scmrt
   displays or writes comes through here, and radix ten always has text, so
   there is nothing to refuse.  n.c's own writer calls dntostr the same way
   (n.c:1476).  The length is nominal: only po2b_dtoa reads it, and radix
   ten never goes there -- what this writes fits in 32 bytes. */
void format_double(char *buf, double d)
{
  dntostr(buf, DN_DEC_BUFSIZE, d, 10);
}

/* An exact in a radix, which the interpreter spells in itos (i.c:2015)
   with a loop of its own and in inttostr for a bignum.  Digits above nine
   are lower case in both. */
void fmt_radix_int(char *buf, int64_t v, int radix)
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

