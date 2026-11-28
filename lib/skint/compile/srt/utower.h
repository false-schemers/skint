/* utower.h -- the numerical tower's interface, as $srtm sees it.
 *
 * DERIVED from utower.c, which is itself the shipping half of the
 * utower project's tower.c: the types and constants a caller needs,
 * and every entry point the file offers.  It is generated rather than
 * written so that it cannot fall behind the source; utower.c does not
 * include it, since the definitions are there.
 *
 * Under WCPL the #pragma module line is what makes a caller emit
 * (import "utower" ...) for each entry point it uses.  A native
 * compiler ignores the pragma and resolves the same names at link.
 *
 * NOTE on the type codes: utower numbers a bignum NUMT_BIG = 2 and a
 * flonum NUMT_FLO = 3, where Skint's opt/n_tower.h has NUMT_BIG = 3.
 * The two encodings are not interchangeable, and the fatnum layer
 * follows the one here. [cco]
 */

#pragma once
#pragma module "utower"

#include <stddef.h>
#include <stdint.h>

/* ---- types and constants ---- */

typedef enum { NCMP_LT, NCMP_LE, NCMP_EQ, NCMP_GE, NCMP_GT } ncmp_t;
typedef uint32_t limb_t;
typedef int32_t slimb_t;
typedef uint64_t limblimb_t;
typedef int64_t long_t;
typedef uint64_t ulong_t;
#define INT64_LIMBS 3
typedef struct bignum {
  size_t  size;
  int     dupcount;
  int     isneg;
  limb_t  limb[INT64_LIMBS];
} bignum_t;
typedef struct bignum bignumll_t; /* wcpl takes no second declarator */
typedef union { 
  long fix; 
  bignum_t *big;
  double flo;
} nump_t;
typedef unsigned short numt_t;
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
#define NUMT_IS_INTNUM(nt) ((nt) == NUMT_FIX || (nt) == NUMT_BIG)
#define NUMT_IS_INTORNONE(nt) ((nt) == NUMT_FIX || (nt) == NUMT_BIG || (nt) == NUMT_NONE)
#define NUMT_IS_RATNUM(nt) (((nt) & NUMT_DS_MASK) == (nt) && NUMT_IS_INTNUM(NUMT_RAT_N(nt)) && NUMT_IS_INTORNONE(NUMT_RAT_D(nt)))
#define NUMT_IS_RATORNONE(nt) (NUMT_IS_RATNUM(nt) || (nt) == NUMT_NONE)
#define NUMT_IS_RECTNUM(nt) (NUMT_IS_RATNUM(NUMT_COM_R(nt)) && NUMT_IS_RATORNONE(NUMT_COM_I(nt)))
#define NUMT_IS_FLOORNONE(nt) ((nt) == NUMT_FLO || (nt) == NUMT_NONE)
#define NUMT_IS_COMPNUM(nt) (NUMT_COM_R(nt) == NUMT_FLO && NUMT_IS_FLOORNONE(NUMT_COM_I(nt)))
#define NUMT_IS_REALNUM(nt) ((nt) == NUMT_FLO || NUMT_IS_RATNUM(nt))
#define NUMT_IS_VALID(xt) (NUMT_IS_COMPNUM(xt) || NUMT_IS_RECTNUM(xt))

/* ---- entry points ---- */

extern void cmath_cdiv(double rx, double ix, double ry, double iy, double *prz, double *piz);
extern void cmath_exp(double rx, double ix, double *prz, double *piz);
extern void cmath_log(double rx, double ix, double *prz, double *piz);
extern void cmath_sqrt(double rx, double ix, double *prz, double *piz);
extern void cmath_sin(double rx, double ix, double *prz, double *piz);
extern void cmath_cos(double rx, double ix, double *prz, double *piz);
extern void cmath_tan(double rx, double ix, double *prz, double *piz);
extern void cmath_asin(double rx, double ix, double *prz, double *piz);
extern void cmath_acos(double rx, double ix, double *prz, double *piz);
extern void cmath_atan(double rx, double ix, double *pre, double *pim);
extern void cmath_pow(double rx, double ix, double ry, double iy, double *prz, double *piz);
extern double dec_strtod(const char *str, char **ep);
extern int gn_digit(int x);
extern size_t bnx_mul(limb_t *r, size_t rs, const limb_t *a, size_t as, const limb_t *b, size_t bs);
extern bignum_t * bnz_dmodl(limb_t *r, const bignum_t *n, limb_t d);
extern bignum_t * bnneg(const bignum_t *a);
extern bignum_t * bnabs(const bignum_t *n);
extern int bnsign(const bignum_t *a);
extern int bnzero(const bignum_t *a);
extern int bncmp(const bignum_t *a, const bignum_t *b);
extern int  bncmpabs(const bignum_t *a, const bignum_t *b);
extern int bncmpl(const bignum_t *n, long_t fix);
extern int bneq(const bignum_t *a, const bignum_t *b);
extern int bneven(const bignum_t *a);
extern int bnodd(const bignum_t *a);
extern bignum_t * bnadd(const bignum_t *a, const bignum_t *b);
extern bignum_t * bnaddl(const bignum_t *n, long_t incr);
extern bignum_t * bnsub(const bignum_t *a, const bignum_t *b);
extern bignum_t * bnmull(const bignum_t *n, long_t v);
extern bignum_t * bnmul(const bignum_t *a, const bignum_t *b);
extern bignum_t *bnexptull(const bignum_t *a, uint64_t n);
extern bignum_t * bndmod(bignum_t **rem, const bignum_t *num, const bignum_t *den);
extern bignum_t * bndmodl(long *rem, const bignum_t *num, long den);
extern bignum_t * bndiv(const bignum_t *num, const bignum_t *den);
extern bignum_t * bndivl(const bignum_t *num, long den);
extern bignum_t * bnmod(const bignum_t *num, const bignum_t *den);
extern long bnmodl(const bignum_t *num, long den);
extern bignum_t * bngcd(const bignum_t *x, const bignum_t *y);
extern size_t bnwidths(const bignum_t *n);
extern long bntol(const bignum_t *n);
extern double  bntod(const bignum_t *n);
extern char *bntostr(char *buffer, size_t len, const bignum_t *n, int radix);
extern bignum_t * ltobn(long_t n);
extern bignum_t *lltobn(int64_t n);
extern bignum_t * strtobn(const char *str, char **endptr, int radix);
extern size_t bnfmtsize(const bignum_t *n, int radix);
extern double bnrtod(const bignum_t *n, const bignum_t *d);
extern double bntod_approx(const bignum_t *n);
extern int bnisqrt(const bignum_t *n, bignum_t **out_root, bignum_t **out_rem);
extern int bntrysqrt(const bignum_t *n, bignum_t **out_root);
extern int bnrtrysqrt_reduced(const bignum_t *nx, const bignum_t *dx, bignum_t **pnr, bignum_t **pdr);
extern int bnrtrysqrt(const bignum_t *nx, const bignum_t *dx, bignum_t **pnr, bignum_t **pdr);
extern double bnrsqrttod(const bignum_t *n, const bignum_t *d);
extern double bnlogtod(const bignum_t *b);
extern double bnrlogtod(const bignum_t *n, const bignum_t *d);
extern int bnrcmp(const bignum_t *n1, const bignum_t *d1, const bignum_t *n2, const bignum_t *d2);
extern bignumll_t bnll(int64_t v);
extern bignum_t * bnbitnot(const bignum_t *num);
extern bignum_t * bnbitand(const bignum_t *a, const bignum_t *b);
extern bignum_t * bnbitior(const bignum_t *a, const bignum_t *b);
extern bignum_t * bnbitxor(const bignum_t *a, const bignum_t *b);
extern bignum_t * bnbitash(const bignum_t *a, long cnt);
extern long  bnintlen(const bignum_t *n);
extern long bnbitc(const bignum_t *n);
extern int strncmp_ci(const char *s1, const char *s2, size_t n);
extern double strtofn(const char *str, int radix, char **ep);
extern int fnsignless(double x);
extern size_t fnfmtsize(int radix);
extern char *fntostr(char *buf, size_t len, double x, int radix);
extern void numfini(numt_t xt, nump_t *xp);
extern numt_t numdup(nump_t *yp, numt_t xt, const nump_t *xp);
extern numt_t nummove(nump_t *yp, numt_t xt, const nump_t *xp);
extern int intcmp(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern int inteq(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern int intless(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern int intodd(numt_t xt, const nump_t *xp);
extern numt_t intneg(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t intabs(nump_t *zp, numt_t xt, const nump_t *xp);
extern int intsign(numt_t xt, const nump_t *xp);
extern numt_t intadd(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t intsub(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t intmul(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t intquo(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t intrem(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t intfquo(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t intfrem(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern void intsqrt(numt_t *pqt, nump_t *qp, numt_t *prt, nump_t *rp, numt_t xt, const nump_t *xp);
extern numt_t intgcd(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t intexptu(nump_t *zp, numt_t xt, const nump_t *xp, ulong_t y);
extern numt_t intnot(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t intand(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t intior(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t intxor(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t intash(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t intlen(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t intbitc(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t strtoint(nump_t *zp, const char *str, char **endptr, int radix);
extern size_t intfmtsize(numt_t xt, const nump_t *xp, int radix);
extern char *inttostr(char *buffer, size_t len, numt_t xt, const nump_t *xp, int radix);
extern double inttod(numt_t xt, const nump_t *xp);
extern int ratcmp(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern int rateq(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern int ratless(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t ratneg(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t ratrcp(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t ratabs(nump_t *zp, numt_t xt, const nump_t *xp);
extern int ratsign(numt_t xt, const nump_t *xp);
extern numt_t ratadd(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t ratsub(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t ratmul(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t ratdiv(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t ratfloor(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t ratceil(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t rattrunc(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t ratround(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t ratscale(nump_t *zp, numt_t xt, const nump_t *xp, long b, long e);
extern void ratsincos(numt_t xt, const nump_t *xp, double *psin, double *pcos);
extern double rattan(numt_t xt, const nump_t *xp);
extern numt_t strtorat(nump_t *zp, const char *str, char **endptr, int radix);
extern size_t ratfmtsize(numt_t xt, const nump_t *xp, int radix);
extern char *rattostr(char *buffer, size_t len, numt_t xt, const nump_t *xp, int radix);
extern double rattod(numt_t xt, const nump_t *xp);
extern numt_t dtorat(nump_t *zp, double x);
extern numt_t strtoreal(nump_t *zp, const char *str, char **endptr, int radix);
extern int recteq(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t rectadd(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t rectsub(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t rectmul(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t rectdiv(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern char *recttostr(char *buffer, size_t len, numt_t xt, const nump_t *xp, int radix);
extern void recttodd(numt_t xt, const nump_t *xp, double *prd, double *pid);
extern int compeq(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t strtoflo(nump_t *zp, const char *str, char **endptr, int radix);
extern char *flotostr(char *buf, size_t len, double x, int radix);
extern char *comptostr(char *buffer, size_t len, numt_t xt, const nump_t *xp, int radix);
extern void comptodd(numt_t xt, const nump_t *xp, double *prd, double *pid);
extern double realtod(numt_t xt, const nump_t *xp);
extern int realeq(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern int realcmp0(numt_t xt, const nump_t *xp, ncmp_t c);
extern numt_t realabs(nump_t *zp, numt_t xt, const nump_t *xp);
extern int realsign(numt_t xt, const nump_t *xp);
extern int gnumeqn(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern int gnumeqv(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern int gnumcmp(numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp, ncmp_t c);
extern int gnumcmp0(numt_t xt, const nump_t *xp, ncmp_t c);
extern numt_t gnummin(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnummax(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnumabs(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumneg(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumconj(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumadd(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnumsub(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnummul(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnumdiv(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnumtoe(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumtoi(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumfloor(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumceil(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumtrunc(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumround(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumnumer(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumdenom(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumgcd(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnumlcm(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnumtquo(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnumtrem(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnumfquo(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnumfrem(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern void gnumsqrti(numt_t *pqt, nump_t *qp, numt_t *prt, nump_t *rp, numt_t xt, const nump_t *xp);
extern numt_t gnumsqrtiq(nump_t *qp, numt_t xt, const nump_t *xp);
extern numt_t gnumsqrtir(nump_t *rp, numt_t xt, const nump_t *xp);
extern numt_t gnumsqrt(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumexpt(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnumreal(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumimag(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnummagn(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumangl(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnummkrec(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnummkpol(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnumexp(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumlog(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumlogn(nump_t *zp, numt_t xt, const nump_t *xp, numt_t yt, const nump_t *yp);
extern numt_t gnumsin(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumcos(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumtan(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumasin(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumacos(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumatan(nump_t *zp, numt_t xt, const nump_t *xp);
extern numt_t gnumatan2(nump_t *zp, numt_t yt, const nump_t *yp, numt_t xt, const nump_t *xp);
extern int gnumodd(numt_t xt, const nump_t *xp);
extern int gnumeven(numt_t xt, const nump_t *xp);
extern int gnumzero(numt_t xt, const nump_t *xp);
extern int gnumpositive(numt_t xt, const nump_t *xp);
extern int gnumnegative(numt_t xt, const nump_t *xp);
extern int gnumexactp(numt_t xt, const nump_t *xp);
extern int gnuminexactp(numt_t xt, const nump_t *xp);
extern int gnumintegerp(numt_t xt, const nump_t *xp);
extern int gnumrationalp(numt_t xt, const nump_t *xp);
extern int gnumrealp(numt_t xt, const nump_t *xp);
extern int gnumcomplexp(numt_t xt, const nump_t *xp);
extern int gnumnumberp(numt_t xt, const nump_t *xp);
extern int gnumfinitep(numt_t xt, const nump_t *xp);
extern int gnuminfinitep(numt_t xt, const nump_t *xp);
extern int gnumnanp(numt_t xt, const nump_t *xp);
extern numt_t strtognum(nump_t *zp, const char *str, char **endptr, int radix);
extern size_t gnumfmtsize(numt_t xt, const nump_t *xp, int radix);
extern char *gnumtostr(char *buffer, size_t len, numt_t xt, const nump_t *xp, int radix);
