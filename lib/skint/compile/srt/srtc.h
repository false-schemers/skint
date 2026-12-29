/* srtc.h -- the $srtc module's services as seen from the other C
 * modules of the runtime.
 *
 * $srtc is what a character is: the layout of a string's payload, the
 * encoding text has outside the program, the character classes and case
 * mappings, and the operating system's calls that take text.  Nothing
 * outside it knows any of these.  The division is Skint's own, which
 * keeps the same things in opt/n_unicode.c for one build and in the
 * other arm of n.h and n.c for the other.
 *
 * What the callers may rely on in any implementation: a payload is
 * malloc'd and begins with the int32 length in characters, which is why
 * the parameters here are int32_t pointers; an ASCII character is one
 * byte of text, itself; and no character is over four bytes of text.
 * Whole runs of characters cross this interface wherever a loop needs
 * them, since a call for each one costs more than the work it does.
 *
 * Under WCPL the #pragma module line is what makes a caller emit
 * (import "srtc" ...) for each extern it uses; native builds declare the
 * same names themselves, renamed to their srtc_ C symbols. [cco]
 */

#pragma once
#pragma module "srtc"

#include <stddef.h>
#include <stdint.h>
#include <stdio.h>

/* ---- characters ---- */

/* digit_value answers -1 when the character is not a digit; the case
   operations answer the character itself when it has no mapping */
extern int32_t char_is_alpha(int32_t c);
extern int32_t char_is_numeric(int32_t c);
extern int32_t char_is_space(int32_t c);
extern int32_t char_is_upper(int32_t c);
extern int32_t char_is_lower(int32_t c);
extern int32_t char_digit_value(int32_t c);
extern int32_t char_to_upper(int32_t c);
extern int32_t char_to_lower(int32_t c);
extern int32_t char_to_fold(int32_t c);

/* ---- characters as bytes of text ---- */

/* the bytes in the character that begins with byte c; 1 if none does */
extern int32_t char_span(uint32_t c);
/* one character of the n bytes at s, n > 0, and in *pk the bytes it takes */
extern int32_t char_next(const unsigned char *s, int32_t n, int32_t *pk);
extern void char_fputc(FILE *fp, uint32_t c);
/* the text of n characters into buf, which has room for 4 * n bytes;
   answers the bytes written, and adds no null */
extern size_t chars_to_bytes(const int32_t *cp, int32_t n, char *buf);

/* ---- string payloads ---- */

/* a payload's size, which its release discharges */
extern size_t strpay_size(const int32_t *pay);
/* a payload with its characters still to be written.  The first is a
   literal's: immortal, so nothing charges it.  The others charge. */
extern void *strpay_alloc(int64_t n);
extern void *make_string_payload_raw(int64_t n);
extern void *make_string_payload(int32_t len, int32_t fill);
/* n characters of a payload, from character b of it on */
extern void strpay_get_chars(const int32_t *pay, int32_t b, int32_t *cp,
                             int32_t n);
extern void strpay_put_chars(int32_t *pay, int32_t b, const int32_t *cp,
                             int32_t n);
/* n characters from b of one payload to at of another one */
extern void strpay_copy(int32_t *to, int32_t at, const int32_t *from,
                        int32_t b, int32_t n);
extern int32_t strpay_eq(const int32_t *a, const int32_t *b);
extern void *strpay_downcase(const int32_t *pay);
/* a new payload, from n bytes of text */
extern void *strpay_from_bytes(const char *s, size_t n);
/* the bytes of text characters b to e of a payload take, and the bytes
   themselves, as chars_to_bytes writes them */
extern int64_t strpay_bytes(const int32_t *pay, int32_t b, int32_t e);
extern size_t strpay_to_bytes(const int32_t *pay, int32_t b, int32_t e,
                               char *buf);

/* one character, for a caller that has other work to do for each */
extern int32_t strpay_ref(const int32_t *pay, int32_t i);
/* the text of a whole payload to a stream */
extern void strpay_fputs(const int32_t *pay, FILE *fp);

/* ---- the operating system's calls that take text ---- */

extern FILE *os_fopen(const char *name, const char *mode);
extern int os_remove(const char *name);
extern int os_file_exists(const char *name);
/* these two answer a string that the next call of either may free */
extern const char *os_getenv(const char *name);
extern const char *os_envv(int32_t i);
extern int os_system(const char *cmd);
