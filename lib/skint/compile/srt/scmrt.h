/* scmrt.h -- the $scmrt module's payload/wrapper services as seen
 * from other WCPL C modules (currently lib/scmi.c, whose allocating
 * instructions build string/bytevector/port payloads through them).
 *
 * Under WCPL this header is how a module declares calls into
 * $scmrt: the #pragma module line makes the compiler emit
 * (import "scmrt" ...) for each extern used.  Native builds never
 * include this file -- lib/scmi.c declares the same entry points
 * itself, renamed to their scmrt_ C symbols by its #define block.
 */

#pragma once
#pragma module "scmrt"

#include <stdint.h>

extern void *make_string_payload(int32_t len, int32_t fill);
extern void *make_string_payload_raw(int64_t len);
extern int32_t utf8_next(const unsigned char *s, int32_t n, int32_t *pk);
extern uint64_t string_type(void);
extern void *make_bytevector_payload(int32_t len);
extern void *make_bytevector_payload_raw(int64_t len);
/* the Unicode character database; the classification and case
   operations scmi.mvh needs.  digit_value answers -1 when the
   character is not a digit; the case operations answer the character
   itself when it has no mapping. */
extern int32_t char_is_alpha(int32_t c);
extern int32_t char_is_numeric(int32_t c);
extern int32_t char_is_space(int32_t c);
extern int32_t char_is_upper(int32_t c);
extern int32_t char_is_lower(int32_t c);
extern int32_t char_digit_value(int32_t c);
extern int32_t char_to_upper(int32_t c);
extern int32_t char_to_lower(int32_t c);
extern int32_t char_to_fold(int32_t c);
extern uint64_t bytevector_type(void);
extern void *symbol_to_string(uint64_t o);
extern void *number_to_string(uint64_t o, uint64_t radix);
extern int32_t rt_is_objptr(uint64_t o);
extern void *open_input_file(uint64_t o);
extern void *open_output_file(uint64_t o);
extern void *try_open_input_file(uint64_t o);
extern void *try_open_output_file(uint64_t o);
extern void *try_open_binary_input_file(uint64_t o);
extern void *try_open_binary_output_file(uint64_t o);
/* scmi.c declares this one for itself in its native block but the
   header had never carried it, so under WCPL -- where the header is
   the only source of these declarations -- it was an undefined
   identifier.  The wasm path had never been built, which is why the
   two lists had drifted apart by exactly this entry. [cco] */
extern void *arg_error(uint64_t bad, const char *what);
extern void *make_input_string_port(uint64_t o);
extern void *make_output_string_port(void);
extern void *get_output_string_payload(uint64_t o);
extern void *port_read_line(uint64_t o);
extern uint64_t read_ahead(uint64_t port, uint64_t fold);
extern void *make_input_bytevector_port(uint64_t o);
extern void *get_output_bytevector_payload(uint64_t o);
extern void *make_output_bytevector_port(void);
extern int32_t port_flags(uint64_t o);
extern void *get_env_payload(uint64_t o);
extern void *env_entry_payload(int32_t i);
extern void *argv_entry_payload(int32_t i);
extern uint64_t port_type(void);
