/* srtc.c -- the characters and strings of the compiled runtime, over 8-bit
 * characters.
 *
 * This is what a program compiled without full-unicode among its features
 * gets, and it is what a Skint built without OPT_UNICODE does, in the other
 * arm of n.h and n.c.  A character is a byte, a string is an array of them,
 * and text outside the program is the same bytes: nothing is decoded or
 * encoded, so UTF-8 passes through as so many characters.  The C library
 * classifies characters and maps their case, in the locale a C program
 * starts in, where only ASCII letters are letters.  srt/srtc.h is the
 * interface; srt/unicode/srtc.c is the other implementation.
 *
 * Written in the WCPL dialect, in the single-source adapter style of the
 * other runtime files: wcpl -c makes it the $srtc module, and a plain C
 * compiler gives its exports the srtc_ prefix the MARV C target expects.
 * [cco]
 */

#if defined(__WCPL__)
#pragma module "srtc"
#include "scmrt.h"
#endif

/* this is for MS headers; shouldn't affect others, as skint's s.h does it */
#define _CRT_SECURE_NO_WARNINGS 1

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <ctype.h>
#include <sys/stat.h>              /* os_file_exists; wcpl has it too */

#if !defined(__WCPL__)
#define char_is_alpha      srtc_char_is_alpha
#define char_is_numeric    srtc_char_is_numeric
#define char_is_space      srtc_char_is_space
#define char_is_upper      srtc_char_is_upper
#define char_is_lower      srtc_char_is_lower
#define char_digit_value   srtc_char_digit_value
#define char_to_upper      srtc_char_to_upper
#define char_to_lower      srtc_char_to_lower
#define char_to_fold       srtc_char_to_fold
#define char_span          srtc_char_span
#define char_next          srtc_char_next
#define char_fputc         srtc_char_fputc
#define chars_to_bytes     srtc_chars_to_bytes
#define strpay_size        srtc_strpay_size
#define strpay_alloc       srtc_strpay_alloc
#define make_string_payload srtc_make_string_payload
#define make_string_payload_raw srtc_make_string_payload_raw
#define strpay_get_chars   srtc_strpay_get_chars
#define strpay_put_chars   srtc_strpay_put_chars
#define strpay_copy        srtc_strpay_copy
#define strpay_eq          srtc_strpay_eq
#define strpay_downcase    srtc_strpay_downcase
#define strpay_from_bytes  srtc_strpay_from_bytes
#define strpay_bytes       srtc_strpay_bytes
#define strpay_to_bytes    srtc_strpay_to_bytes
#define strpay_ref         srtc_strpay_ref
#define strpay_fputs       srtc_strpay_fputs
#define os_fopen           srtc_os_fopen
#define os_remove          srtc_os_remove
#define os_file_exists     srtc_os_file_exists
#define os_getenv          srtc_os_getenv
#define os_envv            srtc_os_envv
#define os_system          srtc_os_system
/* $scmrt's payload accounting */
#define pay_charge         scmrt_pay_charge
void pay_charge(size_t n);
#endif

/* ------------------------------------------------------------------ */
/* characters as bytes of text: a character is one                     */

int32_t char_span(uint32_t c) { (void)c; return 1; }

int32_t char_next(const unsigned char *s, int32_t n, int32_t *pk)
{
  (void)n;
  *pk = 1;
  return (int32_t)s[0];
}

void char_fputc(FILE *fp, uint32_t c) { fputc((int)(c & 0xFF), fp); }

size_t chars_to_bytes(const int32_t *cp, int32_t n, char *buf)
{
  int32_t i;
  for (i = 0; i < n; i++) buf[i] = (char)cp[i];
  return (size_t)(n > 0 ? n : 0);
}

/* ------------------------------------------------------------------ */
/* string payloads: {int32 len; unsigned char chars[]}                 */

#define STRPAY_BYTES(n) (sizeof(int32_t) + (size_t)((n) > 4 ? (n) : 4))

/* where the characters are */
#define STRPAY_CHARS(pay) ((unsigned char *)(void *)((pay) + 1))

/* the longest string: its length is a fixnum, as $scmrt says too */
#define MAX_PAYLOAD_LEN 536870911

size_t strpay_size(const int32_t *pay)
{
  return STRPAY_BYTES(pay[0]);
}

void *strpay_alloc(int64_t n)
{
  int32_t *pay = (int32_t *)malloc(STRPAY_BYTES(n));
  if (!pay) { fprintf(stderr, "scmrt: out of memory\n"); exit(1); }
  pay[0] = (int32_t)n;
  return (void *)pay;
}

void *make_string_payload_raw(int64_t n)
{
  void *pay;
  if (n > MAX_PAYLOAD_LEN) {
    fprintf(stderr, "scmrt: string or bytevector too long\n");
    exit(1);
  }
  pay = strpay_alloc(n);
  pay_charge(STRPAY_BYTES(n));
  return pay;
}

void *make_string_payload(int32_t len, int32_t fill)
{
  int32_t *pay = (int32_t *)make_string_payload_raw((int64_t)len);
  if (len > 0) memset(STRPAY_CHARS(pay), fill, (size_t)len);
  return (void *)pay;
}

void strpay_get_chars(const int32_t *pay, int32_t b, int32_t *cp, int32_t n)
{
  const unsigned char *s = STRPAY_CHARS(pay) + b;
  int32_t i;
  for (i = 0; i < n; i++) cp[i] = (int32_t)s[i];
}

void strpay_put_chars(int32_t *pay, int32_t b, const int32_t *cp, int32_t n)
{
  unsigned char *s = STRPAY_CHARS(pay) + b;
  int32_t i;
  for (i = 0; i < n; i++) s[i] = (unsigned char)cp[i];
}

void strpay_copy(int32_t *to, int32_t at, const int32_t *from, int32_t b,
                 int32_t n)
{
  if (n > 0) memcpy(STRPAY_CHARS(to) + at, STRPAY_CHARS(from) + b, (size_t)n);
}

int32_t strpay_eq(const int32_t *a, const int32_t *b)
{
  return a[0] == b[0]
    && memcmp(STRPAY_CHARS(a), STRPAY_CHARS(b), (size_t)a[0]) == 0;
}

void *strpay_from_bytes(const char *s, size_t n)
{
  int32_t *pay = (int32_t *)make_string_payload_raw((int64_t)n);
  if (n > 0) memcpy(STRPAY_CHARS(pay), s, n);
  return (void *)pay;
}

int64_t strpay_bytes(const int32_t *pay, int32_t b, int32_t e)
{
  (void)pay;
  return e > b ? (int64_t)(e - b) : 0;
}

size_t strpay_to_bytes(const int32_t *pay, int32_t b, int32_t e, char *buf)
{
  size_t n = e > b ? (size_t)(e - b) : 0;
  if (n > 0) memcpy(buf, STRPAY_CHARS(pay) + b, n);
  return n;
}

int32_t strpay_ref(const int32_t *pay, int32_t i)
{
  return (int32_t)STRPAY_CHARS(pay)[i];
}

void strpay_fputs(const int32_t *pay, FILE *fp)
{
  if (pay[0] > 0) fwrite(STRPAY_CHARS(pay), 1, (size_t)pay[0], fp);
}

/* ------------------------------------------------------------------ */
/* character classes and case, by the C library                        */

int32_t char_is_alpha(int32_t c) { return isalpha((int)(c & 0xFF)) != 0; }
int32_t char_is_numeric(int32_t c) { return isdigit((int)(c & 0xFF)) != 0; }
int32_t char_is_upper(int32_t c) { return isupper((int)(c & 0xFF)) != 0; }
int32_t char_is_lower(int32_t c) { return islower((int)(c & 0xFF)) != 0; }
#ifndef __WCPL__
int32_t char_is_space(int32_t c) { return isspace((int)(c & 0xFF)) != 0; }
#else
/* wcpl's isspace leaves out the \v and the \f */
int32_t char_is_space(int32_t c) { return c == ' ' || (c >= 9 && c <= 13); }
#endif

int32_t char_digit_value(int32_t c)
{
  return c >= '0' && c <= '9' ? c - '0' : -1;
}

int32_t char_to_upper(int32_t c) { return (int32_t)toupper((int)(c & 0xFF)); }
int32_t char_to_lower(int32_t c) { return (int32_t)tolower((int)(c & 0xFF)); }
int32_t char_to_fold(int32_t c) { return (int32_t)tolower((int)(c & 0xFF)); }

void *strpay_downcase(const int32_t *pay)
{
  int32_t n = pay[0], i;
  int32_t *res = (int32_t *)make_string_payload_raw((int64_t)n);
  const unsigned char *s = STRPAY_CHARS(pay);
  unsigned char *d = STRPAY_CHARS(res);
  for (i = 0; i < n; i++) d[i] = (unsigned char)tolower((int)s[i]);
  return (void *)res;
}

/* ------------------------------------------------------------------ */
/* the OS boundary                                                     */

/* The bytes of a string go to the system as they are.  On Windows these are
   the ANSI entry points, so a file name is in the code page of the process:
   Skint without OPT_UNICODE does the same.

   The platform test NESTS inside a __WCPL__ one, because WCPL requires every
   #if to name __WCPL__ and skips an inactive branch whole. */

#ifndef __WCPL__
#ifdef _WIN32
#define rt_environ _environ

/* is anything but a directory there, readable or not; MSVC has no S_ISDIR */
int os_file_exists(const char *name)
{
  struct _stat st;
  return _stat(name, &st) == 0 && (st.st_mode & _S_IFMT) != _S_IFDIR;
}
#else
extern char **environ;
#define rt_environ environ

/* is anything but a directory there, readable or not */
int os_file_exists(const char *name)
{
  struct stat st;
  return stat(name, &st) == 0 && !S_ISDIR(st.st_mode);
}
#endif

FILE *os_fopen(const char *name, const char *mode)
{
  return fopen(name, mode);
}

const char *os_envv(int32_t i)
{
  int32_t k;
  if (i < 0 || rt_environ == NULL) return NULL;
  for (k = 0; k < i; k++) if (rt_environ[k] == NULL) return NULL;
  return rt_environ[i];
}

int os_system(const char *cmd) { return system(cmd); }
#else

/* WASI: no enumeration of the environment and no system, as in
   srt/unicode/srtc.c */
FILE *os_fopen(const char *name, const char *mode)
{
  if (!*name) return NULL;          /* else it is the directory itself */
  return fopen(name, mode);
}

int os_file_exists(const char *name)
{
  struct stat st;
  st.st_mode = 0;                   /* wcpl's stat only ors bits into it */
  return stat(name, &st) == 0 && !S_ISDIR(st.st_mode);
}

const char *os_envv(int32_t i) { (void)i; return NULL; }

int os_system(const char *cmd) { (void)cmd; return -1; }
#endif

int os_remove(const char *name) { return remove(name); }

const char *os_getenv(const char *name) { return getenv(name); }
