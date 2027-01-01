/* i.c -- instructions */

#include "s.h"
#include "n.h"
#include "i.h"
#include "k.h"

/* imports */
extern obj cx_global_store;
extern obj cx_tansformers;
extern obj cx_dynamic_state;
extern obj cx_continuation_adapter_code;
extern obj cx_callmv_adapter_closure;
extern obj cx_current_input;
extern obj cx_current_output;
extern obj cx_current_error;
extern obj cx_failure_handler;
extern obj cx_failure_halt_closure;

/* forwards */
static struct intgtab_entry *lookup_integrable(int sym);
static int intgtab_count(void);
static int isintegrable(obj x);
static struct intgtab_entry *integrabledata(obj x);
static obj mkintegrable(struct intgtab_entry *);
static int integrable_type(struct intgtab_entry *pi);
static const char *integrable_global(struct intgtab_entry *pi);
static const char *integrable_code(struct intgtab_entry *pi, int n);
static int enctab_count(void);
static void enctab_ref(int i, obj *pword, const char **penc, int *petyp);
static obj *rds_intgtab(obj *r, obj *sp, obj *hp);
static obj *rds_stox(obj *r, obj *sp, obj *hp);
static obj *rds_stoc(obj *r, obj *sp, obj *hp);
/* [cco] how deep code and data may be nested when they are loaded: doc/internals/notes.md [32] */
#ifndef RDS_MAX_DEPTH           /* lower it for a target with less stack than 8 MB */
#define RDS_MAX_DEPTH 12000
#endif
/* how many elements and blocks are open, and whether the reading stopped at the limit */
static int rds_depth = 0, rds_deep = 0;
static obj *init_modules(obj *r, obj *sp, obj *hp);
obj *close0(obj *r, obj *sp, obj *hp);

/* platform-dependent optimizations */
#if defined(__clang__)
#define unlikely(x) __builtin_expect(x, 0)
#define likely(x)   __builtin_expect(x, 1)
#if __clang_major__ >= 13
#define VM_AC_IN_REG
#define outofline   __attribute__((noinline))
#define VM_MUSTTAIL_GUARANTEE
#define musttail    __attribute__((musttail))
#if defined(_MSC_VER) && defined(_WIN64) && defined(__x86_64__) && \
    __clang_major__ >= 19 && __has_attribute(preserve_none)
/* clang-cl on x64: preserve_none passes all 5 arguments in registers and
 * leaves no registers callee-saved, so ac can stay in a register (see below) */
#define VM_PRESERVE_NONE
#define regcall     __attribute__((preserve_none))
#else
#define regcall     __regcall
#endif
#define noalias     restrict
#else
#define outofline
#define musttail    
#define regcall
#define noalias
#endif
#if defined(_MSC_VER)
/* clang-cl: a named section keeps the linker's identical code folding (/OPT:ICF)
 * away from the instruction functions; folded, two instructions share one word */
#define nochecks    __attribute__((no_stack_protector, aligned(8), section(".text$vm")))
#else
#define nochecks    __attribute__((no_stack_protector, aligned(8)))
#endif
#define VM_INS_CODE_ALIGNED
#if defined(_WIN64) && !defined(VM_PRESERVE_NONE) /* clang-cl under Windows? */
/* not possible under Win64 calling conventions */
#undef VM_AC_IN_REG
#endif
#elif defined(__GNUC__) && __GNUC__ >= 4
#define unlikely(x) __builtin_expect(x, 0)
#define likely(x)   __builtin_expect(x, 1)
#define outofline   __attribute__((noinline))
#if __GNUC__ >= 15 && (defined(__x86_64__) || defined(__aarch64__)) && !defined(_WIN32)
/* gcc 15 has musttail; the SysV and AArch64 conventions pass all five
 * instruction arguments in registers, so ac can live in one too */
#define VM_AC_IN_REG
#define VM_MUSTTAIL_GUARANTEE
#define musttail    __attribute__((musttail))
#else
#define musttail
#endif
#define regcall
#define noalias
#define nochecks
#else
#define unlikely(x) (x)
#define likely(x)   (x)
#define outofline
#define musttail
#define regcall
#define noalias
#define nochecks
#endif

/* copying objects */
#ifndef OBJCOPY_LOOP
#define objcpy(dst, src, cnt) \
  memcpy((dst), (src), (cnt)*sizeof(obj))  
#define objmove_left(dst, src, cnt) \
  memmove((dst), (src), (cnt)*sizeof(obj))  
#define objmove(dst, src, cnt) \
  memmove((dst), (src), (cnt)*sizeof(obj))  
#else
#define objcpy(dst, src, cnt) \
  do { obj *noalias dp__ = (dst), *noalias sp__ = (src); int n__ = (cnt); \
       while (n__-- > 0) *dp__++ = *sp__++; } while(0)
#define objmove_left(dst, src, cnt) \
  do { int n__ = (cnt); obj *dp__ = (dst), *sp__ = (src); \
       while (n__-- > 0) *dp__++ = *sp__++; } while(0)
#define objmove_right(dst, src, cnt) \
  do { int n__ = (cnt); obj *dp__ = (dst)+n__, *sp__ = (src)+n__; \
       while (n__-- > 0) *--dp__ = *--sp__; } while(0)
#define objmove(dst, src, cnt) \
  do { int n__ = (cnt); obj *dp__ = (dst), *sp__ = (src); \
       if (dp__ > sp__) { dp__ += n__, sp__ += n__; while (n__-- > 0) *--dp__ = *--sp__; } \
       else if (dp__ < sp__) while (n__-- > 0) *dp__++ = *sp__++; } while(0)
#endif


#ifdef VM_INS_CODE_ALIGNED /* direct representation */
#define ins_from_obj(x) ((ins_t)(x))
#else /* indirect representation (alignment needed) */
#define ins_from_obj(x) (*(ins_t*)(x))
#endif

/* instruction calling convention (platform-dependent) */
#ifdef VM_AC_IN_REG
#define ILOCALS       obj ac, *r, *ip, *sp, *hp
#define IPARAMS       obj ac, obj *noalias r, obj *noalias ip, obj *noalias sp, obj *noalias hp
#define IARGS         ac, r, ip, sp, hp
#define IARGS1        ac, r, ip+1, sp, hp
#define unload_ac()   (ra = ac)
#define reload_ac()   (ac = ra)
#else
#define ILOCALS       obj *r, *ip, *sp, *hp
#define IPARAMS       obj *r, obj *noalias ip, obj *noalias sp, obj *noalias hp
#define IARGS         r, ip, sp, hp
#define IARGS1        r, ip+1, sp, hp
#define ac ra
#define unload_ac()   (0)
#define reload_ac()   (0)
#endif

/* in/re-loading gc-save shadow registers */
#define unload_ip()   (rx = fixnum_obj(ip - &vector_ref(procedure_ref(rd, 0), 0)))
#define reload_ip()   (ip = &vector_ref(procedure_ref(rd, 0), get_fixnum(rx)))
#define unload_sp()   (rs = fixnum_obj(sp - r))
#define reload_sp()   (sp = r + get_fixnum(rs))

/* access to stack, display, global cells */
#define sref(i)       (sp[-(i)-1])
#define dref(i)       (procedure_ref(rd, (i)+1))
#define gref(p)       (box_ref(p))
#ifdef _DEBUG
static void _sck(obj *s) { 
  assert(s != NULL);
  assert(s >= cxg_regs + VM_REGC);
  assert(s < cxg_rend); 
}
#define spush(o)      (_sck(sp), *sp++ = o)
#define spop()        (_sck(sp), *--sp)
#define sdrop(n)      (_sck(sp), sp -= (n))
#define sgrow(n)      (_sck(sp), sp += (n))
#else
#define spush(o)      (*sp++ = o)
#define spop()        (*--sp)
#define sdrop(n)      (sp -= (n))
#define sgrow(n)      (sp += (n))
#endif

/* forcing gc explicitly */
#define hp_collect() do { \
   unload_ac(); unload_ip();   \
   hp = cxm_hgc(r, sp, hp, 0); \
   reload_ac(); reload_ip();   \
 } while (0)
/* reserving heap memory inside instructions */
#define hp_reserve(n) do { \
 if (unlikely(hneedsgc(hp, n))) { \
   unload_ac(); unload_ip();   \
   hp = cxm_hgc(r, sp, hp, n); \
   reload_ac(); reload_ip();   \
 } } while (0)
#define hp_reserve_inline(n) \
 (hneedsgc(hp, n) \
 ? (unload_ac(), unload_ip(), hp = cxm_hgc(r, sp, hp, (n)), reload_ac(), reload_ip(), hp) \
 : hp)
#define hp_pushptr(p, pt) \
  (hp_reserve_inline(2), *--hp = (obj)(p), *--hp = (obj)(pt), (obj)(hp+1))   

#ifdef FLONUMS_BOXED
/* gc note: x should not refer to gc-unsafe objects! */
#define hp_flonum_obj(x) hp_pushptr(dupflonum(x), FLONUM_NTAG)
#else
#define hp_flonum_obj(x) hflonum_obj(0, x)
#endif
/* NB: x referenced multiple times! */
#ifdef OPT_TOWER
#define hp_bignum_obj(b) hp_pushptr(b, BIGNUM_NTAG)
#define hp_fatnum_obj(f) hp_pushptr(f, FATNUM_NTAG)
#else
#endif
#define hp_string_obj(s) hp_pushptr((s), STRING_NTAG)
#define hp_bytevector_obj(s) hp_pushptr((s), BYTEVECTOR_NTAG)
#define hp_iport_file_obj(fp, fns) hp_pushptr(tialloc(fp, fns), IPORT_FILE_NTAG)
#define hp_iport_bytefile_obj(fp) hp_pushptr((fp), IPORT_BYTEFILE_NTAG)
#define hp_oport_file_obj(fp) hp_pushptr((fp), OPORT_FILE_NTAG)
#define hp_oport_bytefile_obj(fp) hp_pushptr((fp), OPORT_BYTEFILE_NTAG)
#define hp_iport_string_obj(fp) hp_pushptr((fp), IPORT_STRING_NTAG)
#define hp_oport_string_obj(fp) hp_pushptr((fp), OPORT_STRING_NTAG)
#define hp_iport_bytevector_obj(fp) hp_pushptr((fp), IPORT_BYTEVECTOR_NTAG)
#define hp_oport_bytevector_obj(fp) hp_pushptr((fp), OPORT_BYTEVECTOR_NTAG)
#ifdef OPT_ENHTTY
#define hp_iport_tty_obj() hp_pushptr(ttalloc(1), IPORT_TTY_NTAG)
#define hp_oport_tty_obj() hp_pushptr(ttalloc(0), OPORT_TTY_NTAG)
#endif


/* cxi instructions protocol; retval is new hp: */
typedef obj* regcall (*ins_t)(IPARAMS);

/* calling next instruction and returning from instruction */
#define goih(ih)      musttail return ((ih)(IARGS))
#define goi(name)     musttail return (glue(cxi_, name)(IARGS))
#define gonexti()     musttail return ((ins_from_obj(*ip))(IARGS1))
#define unwindi(c)    return (unload_ac(), unload_ip(), rd = (c), hp)
#define check_sp()    if (unlikely(sp > (obj*)rz)) fail("stack overflow")
/* [cco] to use before n words, any number of them, are put at address p of the stack */
#define check_room(p, n) if (unlikely((n) > (obj*)rz - (p))) fail("stack overflow")
#ifdef VM_MUSTTAIL_GUARANTEE
  #define callsubi()  check_sp(); reload_ip(); gonexti()
  #define retfromi()  reload_ip(); gonexti()
  #define trampcnd()  (0)
#else
  #define callsubi()  check_sp(); unload_sp(); return hp
  #define retfromi()  unload_sp(); return hp
  #define trampcnd()  (rd)
#endif


/* defining instruction helpers */
#define declare_instrhelper(name) \
  static outofline obj* regcall nochecks name(IPARAMS)
#define define_instrhelper(name) \
  static outofline obj* regcall nochecks name(IPARAMS)

/* defining and binding instructions */
#define define_instruction(name) \
  obj* regcall nochecks glue(cxi_, name)(IPARAMS)
#ifdef VM_INS_CODE_ALIGNED
#define declare_instruction_global(name) \
  obj glue(cx_ins_2D, name) = (obj)(&glue(cxi_, name));
#else
#define declare_instruction_global(name) \
  static ins_t glue(cxib_, name)[1] = { &glue(cxi_, name) }; \
  obj glue(cx_ins_2D, name) = (obj)(&glue(cxib_, name)[0]);
#endif

/* vm entry points for the hand-coded kernel in k.c; these used to be the
 * cases of a host procedure reached through the vmcases[] table */

/* protects registers from r to sp, in: ra=closure, out: ra=result;
 * note: the vm runs on its own stack, so anything the caller has
 * pushed above r + VM_REGC is lost here */
/* Set while a failure is on its way to the scheme handler, so a failure
 * raised by the handler itself falls back to reporting instead of recursing.
 * Re-armed when a handler is installed and at the top of every vm run. */
static int in_failure_handler = 0;
declare_instrhelper(cxi_fail);
declare_instrhelper(cxi_failactype);

obj *vm_execute_thunk_closure(obj *r, obj *sp, obj *hp)
{
  obj *ip;
#ifdef VM_AC_IN_REG
  obj ac;
#endif
  assert(r == cxg_regs); /* the vm's stack is the register file's tail */
  assert(cxg_rend - cxg_regs >= VM_REGC + VM_STACK_LEN);
  in_failure_handler = 0; /* a fresh top-level run re-arms the handler */
  rd = ra; /* thunk closure to execute */
  ra = fixnum_obj(0); /* argc, shadow ac */
  rx = fixnum_obj(0); /* shadow ip */
  rs = fixnum_obj(VM_REGC); /* sp */
  rz = (obj)(r + VM_STACK_GSZ); /* sp red zone */
  do { /* unwindi trampoline */
    reload_ac(); /* ra => ac */
    reload_ip(); /* rd/rx => ip */
    reload_sp(); /* rs => sp */
    hp = (ins_from_obj(*ip))(IARGS1);
  } while (likely(trampcnd()));
  /* ra = result */
  return hp;
}

/* protects registers from r to sp, in: ra=code, out: ra=closure */
obj *vm_make_closure(obj *r, obj *sp, obj *hp)
{
  return close0(r, sp, hp);
}

/* protects registers from r to sp, in: ra=string, out: ra=code */
obj *vm_decode(obj *r, obj *sp, obj *hp)
{
  hp = rds_stoc(r, sp, hp);
  assert(!is_eof(ra));
  return hp;
}

/* protects registers from r to sp, in: ra=string, out: ra=sexp */
obj *vm_decode_sexp(obj *r, obj *sp, obj *hp)
{
  hp = rds_stox(r, sp, hp);
  assert(!is_eof(ra));
  return hp;
}

/* protects registers from r to sp; no args/values; returns new hp */
obj *vm_install_global_lambdas(obj *r, obj *sp, obj *hp)
{
  return rds_intgtab(r, sp, hp);
}

/* protects registers from r to sp; no args/values; returns new hp */
obj *vm_initialize_modules(obj *r, obj *sp, obj *hp)
{
  return init_modules(r, sp, hp);
}

/* instructions for basic vm machinery */

#define fail(msg) do { ac = (obj)msg; musttail return cxi_fail(IARGS); } while (0)
#define failtype(x, msg) do { ac = (x); spush((obj)msg); musttail return cxi_failactype(IARGS); } while (0) 
#define failactype(msg) do { spush((obj)msg); musttail return cxi_failactype(IARGS); } while (0) 
/* [cco] a walk stopped at CX_MAX_DEPTH (n.c); %equal and friends answer -1 instead -- notes.md [32] */
#define faildeep() fail("datum is nested too deeply to write")
#define faildeepeq() fail("datum is nested too deeply to compare")

/* why this frame is pushed, and guarded: see doc/internals/notes.md [3] */
#define push_failing_frame() do {\
    if (is_procedure(rd)) {\
      obj _cv = procedure_ref(rd, 0);\
      obj *_c0 = &vector_ref(_cv, 0);\
      if (ip >= _c0 && ip <= _c0 + vector_len(_cv)) {\
        spush(rd);\
        spush(fixnum_obj(ip - _c0));\
      }\
    }\
  } while (0)

/* the failure object's shape and layout: see doc/internals/notes.md [2] */
#define build_fail_object(msg) do {\
    int _n;\
    ac = hp_string_obj(newsdata(msg)); /* may collect */\
    spush(ac);\
    _n = (int)(sp - (r + VM_REGC));\
    hp_reserve(procedure_bsz(_n + 4));\
    *--hp = fixnum_obj(0);\
    *--hp = cx_failure_halt_closure;\
    hp -= _n; objcpy(hp, r + VM_REGC, _n);\
    *--hp = cx_dynamic_state;\
    *--hp = cx_continuation_adapter_code;\
    ac = hend_procedure(_n + 4);\
    sp = r + VM_REGC;\
    spush(cx_failure_halt_closure);\
    spush(fixnum_obj(0));\
  } while (0)

define_instrhelper(cxi_fail) { 
  char *msg = (char*)ac;
  if (cx_failure_handler != bool_obj(0) && !in_failure_handler) {
    in_failure_handler = 1;
    push_failing_frame();
    spush(fixnum_obj(0)); /* no irritants */
    build_fail_object(msg);
    spush(ac);
    /* re-read the global: build_fail_object may have collected, and only the
     * global is a gc root -- a C local caching it would now be stale */
    rd = cx_failure_handler; rx = fixnum_obj(0); ac = fixnum_obj(1); /* argc */
    callsubi();
  }
  fprintf(stderr, "run-time failure: %s\n", msg);
  ac = void_obj(); /* so it is not printed by repl */
  unwindi(0); 
}

define_instrhelper(cxi_failactype) { 
  char *msg = (char*)spop(); obj p;
  if (cx_failure_handler != bool_obj(0) && !in_failure_handler) {
    in_failure_handler = 1;
    push_failing_frame();
    spush(ac); spush(fixnum_obj(1)); /* the offending object is the irritant */
    build_fail_object(msg);
    spush(ac);
    /* re-read the global: build_fail_object may have collected, and only the
     * global is a gc root -- a C local caching it would now be stale */
    rd = cx_failure_handler; rx = fixnum_obj(0); ac = fixnum_obj(1); /* argc */
    callsubi();
  }
  fprintf(stderr, "run-time failure: argument is not a %s:\n", msg); 
  p = hp_oport_file_obj(stderr); spush(p);
  oportputcircular(ac, p, 0);
  fputc('\n', stderr);
  spop();
  ac = void_obj(); /* so it is not printed by repl */
  unwindi(0); 
}


#define ckp(x) do { obj _x = (x); if (unlikely(!is_pair(_x))) \
  { ac = _x; spush((obj)"pair"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckl(x) do { obj _x = (x); if (unlikely(!is_list(_x))) \
  { ac = _x; spush((obj)"list"); musttail return cxi_failactype(IARGS); } } while (0)
#define cku(x) do { obj _x = (x); if (unlikely(!is_null(_x))) \
  { ac = _x; spush((obj)"proper list"); musttail return cxi_failactype(IARGS); } } while (0)
#define cko(x) do { obj _x = (x); if (unlikely(!is_record(_x))) \
  { ac = _x; spush((obj)"record"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckv(x) do { obj _x = (x); if (unlikely(!is_vector(_x))) \
  { ac = _x; spush((obj)"vector"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckc(x) do { obj _x = (x); if (unlikely(!is_char(_x))) \
  { ac = _x; spush((obj)"char"); musttail return cxi_failactype(IARGS); } } while (0)
#define cks(x) do { obj _x = (x); if (unlikely(!is_string(_x))) \
  { ac = _x; spush((obj)"string"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckb(x) do { obj _x = (x); if (unlikely(!is_bytevector(_x))) \
  { ac = _x; spush((obj)"bytevector"); musttail return cxi_failactype(IARGS); } } while (0)
#define cki(x) do { obj _x = (x); if (unlikely(!is_fixnum(_x))) \
  { ac = _x; \
  spush((obj)"fixnum"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckj(x) do { obj _x = (x); if (unlikely(!is_flonum(_x))) \
  { ac = _x; spush((obj)"flonum"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckn(x) do { obj _x = (x); if (unlikely(!is_number(_x))) \
  { ac = _x; spush((obj)"number"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckk(x) do { obj _x = (x); if (unlikely(!is_fixnum(_x) || get_fixnum(_x) < 0)) \
  { ac = _x; spush((obj)"nonnegative fixnum"); musttail return cxi_failactype(IARGS); } } while (0)
#define ck8(x) do { obj _x = (x); if (unlikely(!is_byte(_x))) \
  { ac = _x; spush((obj)"byte"); musttail return cxi_failactype(IARGS); } } while (0)
#define cky(x) do { obj _x = (x); if (unlikely(!is_symbol(_x))) \
  { ac = _x; spush((obj)"symbol"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckd(x) do { obj _x = (x); if (unlikely(_x == TUPLE_RTD)) \
  { ac = _x; spush((obj)"record type"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckr(x) do { obj _x = (x); if (unlikely(!is_iport(_x))) \
  { ac = _x; spush((obj)"input port"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckw(x) do { obj _x = (x); if (unlikely(!is_oport(_x))) \
  { ac = _x; spush((obj)"output port"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckrw(x) do { obj _x = (x); if (unlikely(!is_port(_x))) \
  { ac = _x; spush((obj)"port"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckx(x) do { obj _x = (x); if (unlikely(!is_procedure(_x))) \
  { ac = _x; spush((obj)"procedure"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckz(x) do { obj _x = (x); if (unlikely(!is_box(_x))) \
  { ac = _x; spush((obj)"box, cell, or promise"); musttail return cxi_failactype(IARGS); } } while (0)
#define ckg(x) do { obj _x = (x); if (unlikely(!isintegrable(_x))) \
  { ac = _x; spush((obj)"integrable entry"); musttail return cxi_failactype(IARGS); } } while (0)
#define cksb(x) do { obj _x = (x); if (unlikely(!is_shebang(_x))) \
  { ac = _x; spush((obj)"directive"); musttail return cxi_failactype(IARGS); } } while (0)

#define ac_flonum() (ckj(ac), get_flonum(ac))
#define spop_flonum() (ckj(sref(0)), get_flonum(spop()))


define_instruction(halt) { 
  unwindi(0); 
}

define_instruction(panic) {
  obj l, p; cks(ac); ckl(sref(0));
  p = hp_oport_file_obj(stderr);  
  fprintf(stderr, "error: %s", string_chars(ac));
  if (is_pair(sref(0))) fputs(":\n", stderr); 
  else fputs("\n", stderr);
  for (l = sref(0); is_pair(l); l = pair_cdr(l)) {
    oportputcircular(pair_car(l), p, 0);
    fputc('\n', stderr);
  }
  sdrop(1);
  ac = void_obj();
  unwindi(0); 
}

define_instruction(abort) {
  /* exit code ignored */
  abort();
  unwindi(0);
}

define_instruction(exit) {
  int excode;
  if (ac == bool_obj(0)) excode = 1;
  else if (ac == bool_obj(1)) excode = 0;
  else if (is_fixnum(ac)) excode = (int)get_fixnum(ac);
  else excode = 1;
#ifndef _WIN32
  /* cap to bring into [0..255] range; use 255 for overflow */
  if (excode < 0 || excode > 255) excode = 255;
#endif  
  exit(excode);
  unwindi(0);
}


define_instruction(lit) { 
  ac = *ip++; 
  gonexti();
}

define_instruction(sref) {
  int i = get_fixnum(*ip++);
  ac = sref(i);
  gonexti();
}  

define_instruction(dref) {
  int i = get_fixnum(*ip++);
  ac = dref(i); 
  gonexti();
}

define_instruction(gref) {
  obj p = *ip++; 
  ac = gref(p);
  gonexti();
}

define_instruction(iref) {
  ac = box_ref(ac);
  gonexti();
}

define_instruction(iset) {
  box_ref(ac) = spop();
  gonexti();
}

define_instruction(dclose) {
  int i, n = get_fixnum(*ip++), c = n+1; 
  hp_reserve(procedure_bsz(c));
  for (i = n-1; i >= 0; --i) *--hp = sref(i); /* display */
  *--hp = *ip++; /* code */
  ac = hend_procedure(c); /* closure */
  sdrop(n);   
  gonexti();
}

define_instruction(sbox) {
  int i = get_fixnum(*ip++); 
  hp_reserve(box_bsz());
  *--hp = sref(i);  
  sref(i) = hend_box();
  gonexti();
}

define_instruction(br) { 
  int dx = get_fixnum(*ip++); 
  ip += dx; 
  gonexti(); 
}

define_instruction(brt) { 
  int dx = get_fixnum(*ip++);
  if (ac) ip += dx; 
  gonexti(); 
}

define_instruction(brnot) { 
  int dx = get_fixnum(*ip++);
  if (!ac) ip += dx; 
  gonexti(); 
}

define_instruction(andbo) {
  if (ac) { /* go to next binary instruction w/2 args */
    ac = spop();
  } else { /* skip the next instruction, drop its args */
    sdrop(2);
    ip += 1;
  }
  gonexti(); 
}

define_instruction(sseti) {
  int i = get_fixnum(*ip++);
  box_ref(sref(i)) = ac;
  gonexti();
}

define_instruction(dseti) {
  int i = get_fixnum(*ip++);
  box_ref(dref(i)) = ac;
  gonexti();
}

define_instruction(gloc) {
  ac = *ip++;
  gonexti();
}

define_instruction(gset) {
  obj p = *ip++;
  gref(p) = ac;
  gonexti();
}

define_instruction(appl) {
  int n, i; obj l = spop(), t = l; ptrdiff_t room = (obj*)rz - sp;
  /* [cco] the count stops past the room there is, so a circular list ends here too */
  for (n = 0; is_pair(t) && n <= room; t = pair_cdr(t)) ++n;
  check_room(sp, n); sgrow(n);
  for (i = 0; i < n; ++i, l = pair_cdr(l)) sref(i) = pair_car(l);
  ckx(ac); rd = ac; rx = fixnum_obj(0);
  ac = fixnum_obj(n); /* argc */
  callsubi();
}

define_instruction(cwmv) {
  obj t = ac, x = spop();
  ckx(t); ckx(x);
  /* we can run in constant space in some situations */
  if (procedure_ref(x, 0) == cx_continuation_adapter_code 
   && procedure_ref(x, 1) ==  cx_dynamic_state) {
    /* arrange call of t with x as continuation */
    /* [0] adapter_code, [1] dynamic_state */
    int n = procedure_len(x) - 2; 
    assert((cxg_rend - cxg_regs - VM_REGC) > n);
    sp = r + VM_REGC; /* stack is empty */
    objcpy(sp, &procedure_ref(x, 2), n);
    sp += n; /* contains n elements now */
    rd = t; rx = fixnum_obj(0); 
    ac = fixnum_obj(0);
    callsubi();
  } else { 
    /* arrange return to cwmv code w/x */
    spush(x);
    spush(cx_callmv_adapter_closure); 
    spush(fixnum_obj(0));
    /* call the producer */
    rd = t; rx = fixnum_obj(0); ac = fixnum_obj(0); 
    callsubi(); 
  }
}

define_instruction(rcmv) {
  /* single-value producer call returns here with result in ac, cns on stack */
  obj val = ac, x = spop();
  /* tail-call the consumer with the returned value(s) */
  if (is_unit(val)) { /* (values) in improper context */
    ac = fixnum_obj(0);
  } else if (is_tuple(val)) { /* (values a1 a2 ...) in improper context */
    int n = tuple_len(val), i; check_room(sp, n);
    for (i = n-1; i >= 0; --i) spush(tuple_ref(val, i));
    ac = fixnum_obj(n);
  } else { /* regular single value */ 
    spush(val); ac = fixnum_obj(1);
  }
  rd = x; rx = fixnum_obj(0); 
  callsubi();
}

define_instruction(sdmv) {
  /* sending values on stack, ac contains argc */
  if (ac == fixnum_obj(1)) {
    /* can return anywhere, including rcmv */
    ac = spop();
    rx = spop();
    rd = spop();
    retfromi();
  } else {
    /* can only pseudo-return to rcmv */
    int n = get_fixnum(ac), m = 3, i;
    if (sref(n) == fixnum_obj(0) && sref(n+1) == cx_callmv_adapter_closure) {
      /* tail-call the consumer with the produced values */
      rd = sref(n+2); rx = fixnum_obj(0); /* cns */
      /* NB: can be sped up for popular cases: n == 0, n == 2 */
      objmove_left(sp-n-m, sp-n, n);
      sdrop(m); callsubi();
    } else if (n == 0) { /* return unit (n = 0) */
      ac = unit_obj();
      rx = spop();
      rd = spop();
      retfromi();
    } else { /* return args as tuple (n > 1) */
      hp_reserve(tuple_bsz(n));
      for (i = n-1; i >= 0; --i) *--hp = sref(i);
      ac = hend_tuple(n);
      sdrop(n);
      rx = spop();
      rd = spop();
      retfromi();
    }
  }
}

define_instruction(lck) {
  int m = get_fixnum(*ip++);
  int n; cki(sref(m)); ckx(sref(m+1));
  n = (int)(sp-m-(r+VM_REGC));
  hp_reserve(procedure_bsz(n+2));
  hp -= n; objcpy(hp, sp-n-m, n);
  /* [0] adapter_code, [1] dynamic_state */
  *--hp = cx_dynamic_state;
  *--hp = cx_continuation_adapter_code;
  ac = hend_procedure(n+2);
  gonexti();
}

define_instruction(lck0) {
  int n; cki(sref(0)); ckx(sref(1));
  n = (int)(sp-(r+VM_REGC));
  hp_reserve(procedure_bsz(n+2));
  hp -= n; objcpy(hp, sp-n, n);
  /* [0] adapter_code, [1] dynamic_state */
  *--hp = cx_dynamic_state;
  *--hp = cx_continuation_adapter_code;
  ac = hend_procedure(n+2);
  gonexti();
}

define_instruction(wck) {
  obj x = ac, t = spop(); ckx(t); ckx(x);
  if (procedure_ref(x, 0) != cx_continuation_adapter_code) 
    failactype("continuation");
  /* [0] adapter_code, [1] dynamic_state */
  if (procedure_ref(x, 1) == cx_dynamic_state) {
    /* restore cont stack and invoke t there */
    int n = procedure_len(x) - 2; 
    assert((cxg_rend - cxg_regs - VM_REGC) > n);
    sp = r + VM_REGC; /* stack is empty */
    objcpy(sp, &procedure_ref(x, 2), n);
    sp += n; /* contains n elements now */
    rd = t; rx = fixnum_obj(0); 
    ac = fixnum_obj(0);
    callsubi();
  } else {
    /* have to arrange call of cont adapter */
    spush(x);
    spush(cx_callmv_adapter_closure); 
    spush(fixnum_obj(0));
    /* call the thunk as producer */
    rd = t; rx = fixnum_obj(0); 
    ac = fixnum_obj(0); 
    callsubi(); 
  }
}

define_instruction(wckr) {
  obj x = ac, o = spop(); ckx(x);
  if (procedure_ref(x, 0) != cx_continuation_adapter_code) 
    failactype("continuation");
  /* [0] adapter_code, [1] dynamic_state */
  if (procedure_ref(x, 1) == cx_dynamic_state) {
    /* restore cont stack and return o there */
    int n = procedure_len(x) - 2;
    assert((cxg_rend - cxg_regs - VM_REGC) > n);
    sp = r + VM_REGC; /* stack is empty */
    objcpy(sp, &procedure_ref(x, 2), n);
    sp += n;
    ac = o;
    rx = spop();
    rd = spop();
    retfromi();
  } else {
    /* have to arrange call of cont adapter */
    spush(o);
    rd = x; rx = fixnum_obj(0); 
    ac = fixnum_obj(1); 
    callsubi(); 
  }
}


define_instruction(rck) {
  /* called with continuation as rd: 
   * in: ac:argc, args on stack, rd display is dys, saved stack */
  if (procedure_ref(rd, 1) != cx_dynamic_state) {
    /* need to run the rest of the code to unwind/rewind on the
     * old stack; rck will be called again when done */
    gonexti(); 
  } else if (ac == fixnum_obj(1)) { /* easy, popular case */
    ac = rd; 
    goi(wckr);
  } else { /* multiple results case */
    /* rd[0] adapter_code, rd[1] dynamic_state */
    int c = get_fixnum(ac), n = procedure_len(rd) - 2, i;
    obj *ks = &procedure_ref(rd, 2), *ke = ks + n;
    if (ke-ks > 3 && *--ke == fixnum_obj(0) && *--ke == cx_callmv_adapter_closure) {
      obj *sb = r + VM_REGC;
      check_room(sb, (ke - ks) - 1 + c); 
      rd = *--ke; rx = fixnum_obj(0); n = (int)(ke - ks); /* cns */
      /* arrange stack as follows: [ks..ke] [arg ...] */
      if (c) objmove(sb+n, sp-c, c);
      objcpy(sb, ks, n);
      sp = sb+n+c; callsubi();
    } else if (c == 0) { /* return unit (n = 0) */
      spush(unit_obj());
      ac = rd;
      goi(wckr);
    } else { /* return args as tuple (n > 1) */
      hp_reserve(tuple_bsz(c));
      for (i = c-1; i >= 0; --i) *--hp = sref(i);
      ac = hend_tuple(c);
      sdrop(c);
      spush(ac);
      ac = rd;
      goi(wckr);
    }
  } 
}

define_instruction(dys) {
  ac = cx_dynamic_state;
  gonexti();
}

define_instruction(setdys) {
  cx_dynamic_state = ac;
  gonexti();
}

define_instruction(save) {
  int dx = get_fixnum(*ip++); 
  spush(rd);
  spush(fixnum_obj(ip + dx - &vector_ref(procedure_ref(rd, 0), 0)));  
  gonexti();
}

define_instruction(push) { spush(ac); gonexti(); }

define_instruction(jdceq) {
  obj v = *ip++, i = *ip++;
  if (ac == v) {
    rd = dref(get_fixnum(i));
    rx = fixnum_obj(0);
    callsubi();
  }
  gonexti();
}

define_instruction(jdcge) {
  obj v = *ip++, i = *ip++;
  if (ac >= v) { /* unsigned tagged fixnums can be compared as-is */
    rd = dref(get_fixnum(i));
    rx = fixnum_obj(0);
    callsubi();
  }
  gonexti();
}

define_instruction(jdref) {
  int i = get_fixnum(*ip++); 
  rd = dref(i); 
  rx = fixnum_obj(0);
  callsubi();
}

define_instruction(call) {
  int n = get_fixnum(*ip++); 
  ckx(ac); rd = ac; rx = fixnum_obj(0); 
  ac = fixnum_obj(n); /* argc */
  callsubi();
}

define_instruction(scall) {
  int m = get_fixnum(*ip++), n = get_fixnum(*ip++);
  ckx(ac); rd = ac; rx = fixnum_obj(0); 
  ac = fixnum_obj(n); /* argc */
  objmove_left(sp-n-m, sp-n, n);
  sdrop(m);
  callsubi();
}

define_instruction(return) {
  rx = spop();
  rd = spop();
  retfromi();
}

define_instruction(sreturn) {
  int n = get_fixnum(*ip++); 
  sdrop(n);
  rx = spop();
  rd = spop();
  retfromi();
}

define_instruction(adrop) {
  int n = get_fixnum(*ip++); 
  sdrop(n);
  gonexti();
}

define_instruction(pop) { 
  ac = spop(); 
  gonexti();
}

define_instruction(atest) {
  obj no = *ip++;
  if (unlikely(ac != no)) fail("argument count error on entry");
  gonexti();
}

define_instruction(shrarg) {
  int n = get_fixnum(*ip++), c = get_fixnum(ac), m = c-n; 
  /* rest arg ends up on top */
  if (unlikely(m < 0)) {
    fail("argument count error on entry (not enough arguments)");
  } else if (unlikely(m == 0)) {
    spush(null_obj());
  } else {
    obj l = null_obj();
    hp_reserve(pair_bsz()*m);
    while (m > 0) { 
      *--hp = l; *--hp = sref(n + m - 1);
      l = hend_pair(); 
      --m;
    }
    objmove_left(sp-c, sp-n, n);
    sdrop(c-n);
    spush(l); 
  }
  ac = fixnum_obj(n+1);
  gonexti();
}

define_instruction(aerr) {
  fail("argument count error on entry");
  gonexti();
}

define_instruction(shlit) { 
  spush(ac); 
  ac = *ip++; 
  gonexti();
}

define_instruction(shi0) { 
  spush(ac);
  ac = fixnum_obj(0);
  gonexti();
}


/* type checks */

define_instruction(ckp) { ckp(ac); gonexti(); }
define_instruction(ckl) { ckl(ac); gonexti(); }
define_instruction(ckv) { ckv(ac); gonexti(); }
define_instruction(ckc) { ckc(ac); gonexti(); }
define_instruction(cks) { cks(ac); gonexti(); }
define_instruction(cki) { cki(ac); gonexti(); }
define_instruction(ckj) { ckj(ac); gonexti(); }
define_instruction(ckn) { ckn(ac); gonexti(); }
define_instruction(ckk) { ckk(ac); gonexti(); }
define_instruction(cky) { cky(ac); gonexti(); }
define_instruction(ckr) { ckr(ac); gonexti(); }
define_instruction(ckw) { ckw(ac); gonexti(); }
define_instruction(ckx) { ckx(ac); gonexti(); }
define_instruction(ckz) { ckz(ac); gonexti(); }


/* integrable instructions */

define_instruction(isq) {
  obj x = ac, y = spop();
  ac = bool_obj(x == y);
  gonexti(); 
}

define_instruction(isv) {
  obj x = ac, y = spop();
  ac = bool_obj(iseqv(x,y));
  gonexti(); 
}

define_instruction(ise) {
  obj x = ac, y = spop(); int e = isequal(x,y);
  if (unlikely(e < 0)) faildeepeq();
  ac = bool_obj(e);
  gonexti(); 
}

/* [cco] the same walk as equal?, answering -1 unknown / 0 no / 1 yes -- notes.md [32] */
define_instruction(eq3) {
  obj x = ac, y = spop();
  ac = fixnum_obj(isequal(x,y));
  gonexti(); 
}

define_instruction(unbox) { 
  ckz(ac); 
  ac = box_ref(ac); 
  gonexti(); 
}

define_instruction(setbox) { 
  ckz(ac); 
  box_ref(ac) = spop(); 
  gonexti(); 
}

define_instruction(box) {
  hp_reserve(box_bsz());
  *--hp = ac;
  ac = hend_box();
  gonexti();
}

define_instruction(car) { ckp(ac); ac = pair_car(ac); gonexti(); }
define_instruction(cdr) { ckp(ac); ac = pair_cdr(ac); gonexti(); }
define_instruction(setcar) { ckp(ac); pair_car(ac) = spop(); gonexti(); }
define_instruction(setcdr) { ckp(ac); pair_cdr(ac) = spop(); gonexti(); }

define_instruction(caar) { ckp(ac); ac = pair_car(ac); ckp(ac); ac = pair_car(ac); gonexti(); }
define_instruction(cadr) { ckp(ac); ac = pair_cdr(ac); ckp(ac); ac = pair_car(ac); gonexti(); }
define_instruction(cdar) { ckp(ac); ac = pair_car(ac); ckp(ac); ac = pair_cdr(ac); gonexti(); }
define_instruction(cddr) { ckp(ac); ac = pair_cdr(ac); ckp(ac); ac = pair_cdr(ac); gonexti(); }


define_instruction(nullp) {
  ac = bool_obj(is_null(ac));
  gonexti();
}

define_instruction(pairp) {
  ac = bool_obj(is_pair(ac));
  gonexti();
}

define_instruction(cons) {
  hp_reserve(pair_bsz());
  *--hp = spop(); /* cdr */
  *--hp = ac;     /* car */
  ac = hend_pair();
  gonexti();
}

define_instruction(listp) {
  ac = bool_obj(is_list(ac));
  gonexti();
}

define_instruction(list) {
  int i, n = get_fixnum(*ip++);
  hp_reserve(pair_bsz()*n);
  for (ac = null_obj(), i = n-1; i >= 0; --i) {
    *--hp = ac;      /* cdr */
    *--hp = sref(i); /* car */
    ac = hend_pair();
  }
  sdrop(n);
  gonexti();
}

define_instruction(lmk) {
  int i, n; obj v; ckk(ac);
  n = get_fixnum(ac); 
  hp_reserve(pair_bsz()*n); v = sref(0);
  ac = null_obj();
  for (i = 0; i < n; ++i) {
    *--hp = ac; /* cdr */
    *--hp = v;  /* car */
    ac = hend_pair();
  }
  sdrop(1);
  gonexti();
}

define_instruction(llen) {
  int n = 0;
  while (is_pair(ac)) { ac = pair_cdr(ac); ++n; }
  ac = fixnum_obj(n);
  gonexti();
}

define_instruction(lget) {
  obj x = spop(); int c;
  ckk(x); c = get_fixnum(x);
  while (c-- > 0) { ckp(ac); ac = pair_cdr(ac); }
  ckp(ac); ac = pair_car(ac);
  gonexti();
}

define_instruction(lput) {
  obj x = spop(); int c;
  ckk(x); c = get_fixnum(x);
  while (c-- > 0) { ckp(ac); ac = pair_cdr(ac); }
  ckp(ac); pair_car(ac) = spop();
  gonexti();
}


define_instruction(memq) {
  obj l = spop(); 
  for (; is_pair(l); l = pair_cdr(l)) {
    if (pair_car(l) == ac) { ac = l; gonexti(); }
  }
  ac = bool_obj(0);
  gonexti();
}

define_instruction(memv) {
  obj l = spop(); ckl(l);
  ac = ismemv(ac, l); /* FIXME: inline? */
  gonexti();
}

define_instruction(meme) {
  obj l = spop(), res = 0; int e; ckl(l);
  e = ismember(ac, l, &res); /* FIXME: inline? */
  if (unlikely(e < 0)) faildeepeq();
  ac = e ? res : 0;
  gonexti();
}

/* [cco] -1 too deep, else the tail or #f; a found value is always a pair, never a fixnum */
define_instruction(mem3) {
  obj l = spop(), res = 0; int e; ckl(l);
  e = ismember(ac, l, &res);
  ac = e < 0 ? fixnum_obj(-1) : (e ? res : 0);
  gonexti();
}

define_instruction(assq) {
  obj l = spop();
  /* on critical path, try to hand-optimize */
#if defined(NDEBUG)
  for (;;) {
    if (notobjptr(l)) break; 
    else { /* l is a heap object */
      obj* lh = objptr_from_obj(l), p;
      /* the header is the whole pair test, and the cells hold car and cdr */
      if (lh[-1] != obj_from_packed(2)) break;
      p = lh[0]; /* pair_car(l) */
      if (notobjptr(p)) goto next;
      else { /* p is a heap object */
        obj* ph = objptr_from_obj(p);
        if (ph[-1] != obj_from_packed(2)) goto next;
        if (ph[0] == ac) { ac = p; gonexti(); }
      }
      next: l = lh[1]; /* pair_cdr(l) */
    }
  }
#else   
  for (; is_pair(l); l = pair_cdr(l)) {
    obj p = pair_car(l); if (is_pair(p) && pair_car(p) == ac) { ac = p; gonexti(); }
  }
#endif
  ac = bool_obj(0);
  gonexti();
}

define_instruction(assv) {
  obj l = spop(); ckl(l);
  ac = isassv(ac, l); /* FIXME: inline? */
  gonexti();
}

define_instruction(asse) {
  obj l = spop(), res = 0; int e; ckl(l);
  e = isassoc(ac, l, &res); /* FIXME: inline? */
  if (unlikely(e < 0)) faildeepeq();
  ac = e ? res : 0;
  gonexti();
}

/* [cco] as mem3 above */
define_instruction(ass3) {
  obj l = spop(), res = 0; int e; ckl(l);
  e = isassoc(ac, l, &res);
  ac = e < 0 ? fixnum_obj(-1) : (e ? res : 0);
  gonexti();
}

define_instruction(ltail) {
  obj x = spop(); int c;
  ckk(x); c = get_fixnum(x);
  while (c-- > 0) { ckp(ac); ac = pair_cdr(ac); }
  gonexti();
}

define_instruction(lpair) {
  obj l = bool_obj(0);
  while (is_pair(ac)) { l = ac; ac = pair_cdr(ac); }
  ac = l;
  gonexti();
}

define_instruction(lrev) {
  obj l = ac, o = null_obj(); int n = 0;
  while (is_pair(ac)) { ac = pair_cdr(ac); ++n; }
  cku(ac); ac = l;
  hp_reserve(pair_bsz()*n);
  for (; ac != null_obj(); ac = pair_cdr(ac)) { 
    *--hp = o; *--hp = pair_car(ac);
    o = hend_pair(); 
  }
  ac = o;
  gonexti();
}

define_instruction(lrevi) {
  obj t, v = null_obj();
  while (is_pair(ac)) t = pair_cdr(ac), pair_cdr(ac) = v, v = ac, ac = t;
  ac = v;
  gonexti();
}

define_instruction(circp) {
  int circ = is_circular(ac);
  /* [cco] too deep to tell is not an answer, so it fails as the writers do */
  if (unlikely(circ < 0)) fail("datum is nested too deeply to test for cycles");
  ac = bool_obj(circ);
  gonexti();
}

define_instruction(charp) {
  ac = bool_obj(is_char(ac));
  gonexti();
}

define_instruction(strp) {
  ac = bool_obj(is_string(ac));
  gonexti();
}

define_instruction(str) {
  int i, n, *d; obj o = *ip++;
  /* special arrangement for handcoded proc */
  if (!o) o = ac; n = get_fixnum(o);
  d = stringr(n, sp-n);
  if (!d) { for (i = 0; i < n; ++i) ckc(sref(i)); fail("non-char argument"); }
  sdrop(n); ac = hp_string_obj(d);
  gonexti();
}

define_instruction(smk) {
  int n, c; obj x = spop(); 
  ckk(ac); ckc(x);
  n = get_fixnum(ac), c = get_char(x);
  ac = hp_string_obj(makesdata(n, c)); 
  gonexti();
}

define_instruction(slen) {
  cks(ac);
  ac = fixnum_obj(string_len(ac));
  gonexti();
}

define_instruction(sget) {
  obj x = spop(); int i; 
  cks(ac); ckk(x); 
  i = get_fixnum(x); 
  if (i >= string_len(ac)) failtype(x, "valid string index");
  ac = char_obj(string_get(ac, i));
  gonexti();
}

define_instruction(sput) {
  obj x = spop(), y = spop(); int i; 
  cks(ac); ckk(x); ckc(y); 
  i = get_fixnum(x); 
  if (i >= string_len(ac)) failtype(x, "valid string index");
  string_put(ac, i, get_char(y));
  gonexti();
}

/* (string-splice! to at from): the characters of from replace as many of to [cco] */
define_instruction(sspl) {
  obj x = spop(), y = spop(); int *d;
  cks(ac); ckk(x); cks(y);
  if (get_fixnum(x) > string_len(ac)) failtype(x, "valid start string index");
  if (string_len(y) > string_len(ac) - get_fixnum(x)) failtype(y, "string that fits");
  d = sdatasplice((int *)string_data(ac), (int)get_fixnum(x), string_data(y));
  if (unlikely(!d)) fail("combined string is too long");
  set_native(ac, STRING_NTAG, d);
  gonexti();
}

define_instruction(ssub) {
  obj x = spop(), y = spop(); int is, ie, *d; 
  cks(ac); ckk(x); ckk(y); 
  is = get_fixnum(x), ie = get_fixnum(y);
  if (is > ie) failtype(x, "valid start string index");
  if (ie > string_len(ac)) failtype(y, "valid end string index");
  d = subsdata(string_data(ac), is, ie);
  ac = hp_string_obj(d);
  gonexti();
}

define_instruction(spos) {
  const int *d; const char *s, *p; int spn;
  obj x = ac, y = spop(); cks(y); 
  d = string_data(y); s = sdatachars(d); spn = sdatacspan(d); 
  if (is_string(x)) {
    const int *xd = string_data(x);
    p = msearch(s, spn, sdatachars(xd), sdatacspan(xd));
  } else {
    int c; ckc(x); c = get_char(x);
    p = umemchr(s, c, spn);
  }
  ac = p ? fixnum_obj(udistance(s, p)) : bool_obj(0);
  gonexti();
}

define_instruction(ssto8) {
  obj x = spop(), y = spop(); int is, ie, *d, *d1;
  const char *ss, *se; 
  cks(ac); ckk(x); ckk(y); 
  is = get_fixnum(x), ie = get_fixnum(y);
  if (is > ie) failtype(x, "valid start string index");
  if (ie > string_len(ac)) failtype(y, "valid end string index");
  d = (int *)string_data(ac); ss = uadvance(sdatachars(d), is), se = uadvance(ss, ie-is);
  d1 = newbytevector((unsigned char *)ss, (int)(se-ss)); /* no validation needed */
  ac = hp_bytevector_obj(d1);
  gonexti();
}


define_instruction(supc) {
  int *d; cks(ac);
  d = mapsdata(string_data(ac), utoupper);
  ac = hp_string_obj(d);
  gonexti();
}

define_instruction(sdnc) {
  int *d; cks(ac);
  d = mapsdata(string_data(ac), utolower);  
  ac = hp_string_obj(d);
  gonexti();
}

define_instruction(sflc) {
  int *d; cks(ac);
  d = mapsdata(string_data(ac), utofold);  
  ac = hp_string_obj(d);
  gonexti();
}

define_instruction(sapp) {
  int n, i, *d; obj o = *ip++;
  /* special arrangement for handcoded proc */
  if (!o) o = ac; n = get_fixnum(o);
  d = stringrcat(n, sp-n);
  if (!d) { for (i = 0; i < n; ++i) cks(sref(i)); fail("combined string is too long"); }
  sdrop(n); ac = hp_string_obj(d);
  gonexti();
}

define_instruction(sapp2) {
  /* specialized version of sapp; both args on stack */
  obj x = spop(), y = spop(); int *d; 
  cks(x); cks(y);
  d = catsdata(string_data(x), string_data(y));
  if (!d) fail("combined string is too long");
  ac = hp_string_obj(d);
  gonexti();
}


define_instruction(bvecp) {
  /* NB: bytvector? recognizes only type 0 numvecs, but other bv ops don't care */
  ac = bool_obj(is_bytevector(ac) && bytevector_type(ac) == 0);
  gonexti();
}

define_instruction(bvec) {
  int i, n; obj o = *ip++; unsigned char *s;
  /* special arrangement for handcoded proc */
  if (!o) o = ac; n = get_fixnum(o);
  o = hp_bytevector_obj(allocbytevector(n));
  s = (unsigned char *)bytevector_bytes(o);
  for (i = 0; i < n; ++i) {
    obj x = sref(i); ck8(x); s[i] = get_byte(x);
  }
  sdrop(n); ac = o;
  gonexti();
}

define_instruction(bmk) {
  int n, b; obj x = spop(); 
  ckk(ac); ck8(x);
  n = get_fixnum(ac), b = get_byte(x);
  ac = hp_bytevector_obj(makebytevector(n, b)); 
  gonexti();
}

define_instruction(blen) {
  ckb(ac); /* any nv treated as bv */
  ac = fixnum_obj(bytevector_len(ac));
  gonexti();
}

define_instruction(bget) {
  obj x = spop(); int i; ckb(ac); /* any nv treated as bv */
  ckk(x); i = get_fixnum(x);
  if (i >= bytevector_len(ac)) failtype(x, "valid bytevector index");
  ac = fixnum_obj(bytevector_ref(ac, i));
  gonexti();
}

define_instruction(bput) {
  obj x = spop(), y = spop(); int i; ckb(ac); /* any nv treated as bv */
  ckk(x); ck8(y); i = get_fixnum(x); 
  if (i >= bytevector_len(ac)) failtype(x, "valid bytevector index");
  bytevector_ref(ac, i) = get_byte(y);
  gonexti();
}

define_instruction(bsub) {
  obj x = spop(), y = spop(); int is, ie, *d; 
  ckb(ac); ckk(x); ckk(y); 
  is = get_fixnum(x), ie = get_fixnum(y);
  if (is > ie) failtype(x, "valid start bytevector index");
  if (ie > bytevector_len(ac)) failtype(y, "valid end bytevector index");
  d = subbytevector(bytevector_data(ac), is, ie);
  ac = hp_bytevector_obj(d);
  gonexti();
}

define_instruction(s8tos) {
  obj x = spop(), y = spop(); int is, ie, *d, *d1;
  const unsigned char *ss, *se; 
  ckb(ac); ckk(x); ckk(y); 
  is = get_fixnum(x), ie = get_fixnum(y);
  if (is > ie) failtype(x, "valid start bytevector index");
  if (ie > bytevector_len(ac)) failtype(y, "valid end bytevector index");
  d = bytevector_data(ac); ss = bvdatabytes(d) + is, se = ss + (ie-is);
  d1 = newsdatan((char *)ss, (int)(se-ss)); /* internal validation */
  ac = hp_string_obj(d1);
  gonexti();
}

define_instruction(bapp) {
  int a, c, i, n, *d; obj o = *ip++;
  /* special arrangement for handcoded proc */
  if (!o) o = ac; c = get_fixnum(o);
  for (n = 0, a = 0; a < c; ++a) {
    obj b = sref(a); ckb(b);
    if (bytevector_len(b) > FIXNUM_MAX - n) fail("combined bytevector is too long");
    n += bytevector_len(b);
  }
  d = allocbytevector(n);
  for (i = 0, a = 0; a < c; ++a) {
    obj b = sref(a); n = bytevector_len(b);
    memcpy(bvdatabytes(d)+i, bytevector_bytes(b), n);
    i += n;
  }
  sdrop(c); ac = hp_bytevector_obj(d);
  gonexti();
}

define_instruction(beq) {
  obj x = ac, y = spop(); ckb(x); ckb(y);
  ac = bool_obj(bytevectoreq(bytevector_data(x), bytevector_data(y)));
  gonexti(); 
}

define_instruction(nvecp) {
  int bvt = is_bytevector(ac) ? bytevector_type(ac) : -1;
  obj y = spop();
  if (!y) {
    ac = bvt >= 0 ? fixnum_obj(bvt) : bool_obj(0); /* raw type! */
  } else {
    int t; ckk(y); t = get_fixnum(y);
    ac = bool_obj((bvt &~ 7) == 32 ? t == 32 : t == bvt);
  }
  gonexti();
}

define_instruction(nmk) {
  int t, n, z = 1, *v; obj x = spop(); cki(ac); ckk(x);
  t = get_fixnum(ac), n = get_fixnum(x);
  switch (t) {
    case 0: case 1: break; /* u8/s8 */
    case 2: case 3: z = 2; break; /* u16/s16 */
#ifdef OPT_TOWER    
    case 4: case 5: z = 4; break; /* u32/s32 */
    case 6: case 7: z = 8; break; /* u64/s64 */
#endif    
    case 10: z = sizeof(float); break; /* f32 */
    case 11: z = sizeof(double); break; /* f64 */
#ifdef OPT_TOWER    
    case 14: z = sizeof(float)*2; break; /* c64 */
    case 15: z = sizeof(double)*2; break; /* c128 */
#endif    
    case 32: t += n % 8; n = (n+7)/8; break; /* bit */
    default: failtype(ac, "numerical vector type");
  }
  /*[cco] the size in bytes has to fit an int, with room for the header */
  if (n > (INT_MAX-64)/z) failtype(x, "valid numerical vector length");
  v = makebytevector(n*z, 0); bvdatatype(v) = t;
  ac = hp_bytevector_obj(v); 
  gonexti();
}

define_instruction(nlen) {
  int l, t; ckb(ac); 
  l = bytevector_len(ac); t = bytevector_type(ac);
  switch (t) {
    case 0: case 1: break; /* u8/s8 */
    case 2: case 3: l /= 2; break; /* u16/s16 */
#ifdef OPT_TOWER
    case 4: case 5: l /= 4; break; /* u32/s32 */
    case 6: case 7: l /= 8; break; /* u64/s64 */
#endif
    case 10: l /= sizeof(float); break; /* f32 */
    case 11: l /= sizeof(double); break; /* f64 */
#ifdef OPT_TOWER
    case 14: l /= sizeof(float)*2; break; /* c64 */
    case 15: l /= sizeof(double)*2; break; /* c128 */
#endif
    case 32: case 33: case 34: case 35: case 36: case 37: case 38: 
    case 39: l = ((t&7) ? (l-1)*8 + (t&7) : l*8); break; /* bit */
    default: failtype(ac, "numerical vector type");
  }
  ac = fixnum_obj(l);
  gonexti();
}

define_instruction(nget) {
  obj x = spop(); int i, l, t; ckb(ac); ckk(x); 
  i = get_fixnum(x); l = bytevector_len(ac); t = bytevector_type(ac);
  switch (t) {
    case 0: { /* u8 */
      if (i >= l) failtype(x, "valid u8vector index");
      ac = fixnum_obj(bytevector_ref(ac, i));
    } break;
    case 1: { /* s8 */
      if (i >= l) failtype(x, "valid s8vector index");
      ac = fixnum_obj(*(int8_t*)&bytevector_ref(ac, i));
    } break;
    case 2: { /* u16 */
      if (i >= l/2) failtype(x, "valid u16vector index");
      ac = fixnum_obj(*(uint16_t*)&bytevector_ref(ac, i*2));
    } break;
    case 3: { /* s16 */
      if (i >= l/2) failtype(x, "valid s16vector index");
      ac = fixnum_obj(*(int16_t*)&bytevector_ref(ac, i*2));
    } break;
#ifdef OPT_TOWER
    case 4: { uint32_t v; /* u32 */
      if (i >= l/4) failtype(x, "valid u32vector index");
      v = *(uint32_t*)&bytevector_ref(ac, i*4);
      if (v <= FIXNUM_MAX) ac = fixnum_obj((long)v);
      else ac = hp_bignum_obj(ulltobn(v));
    } break;
    case 5: { int32_t v; /* s32 */
      if (i >= l/4) failtype(x, "valid s32vector index");
      v = *(int32_t*)&bytevector_ref(ac, i*4);
      if (FIXNUM_MIN <= v && v <= FIXNUM_MAX) ac = fixnum_obj((long)v);
      else ac = hp_bignum_obj(lltobn(v));
    } break;
    case 6: { uint64_t v; /* u64 */
      if (i >= l/8) failtype(x, "valid u64vector index");
      v = *(uint64_t*)&bytevector_ref(ac, i*8);
      if (v <= FIXNUM_MAX) ac = fixnum_obj((long)v);
      else ac = hp_bignum_obj(ulltobn(v));
    } break;
    case 7: { int64_t v; /* s64 */
      if (i >= l/8) failtype(x, "valid s64vector index");
      v = *(int64_t*)&bytevector_ref(ac, i*8);
      if (FIXNUM_MIN <= v && v <= FIXNUM_MAX) ac = fixnum_obj((long)v);
      else ac = hp_bignum_obj(lltobn(v));
    } break;
#endif
    case 10: { /* f32 */
      double f;
      if (i >= l/(int)sizeof(float)) failtype(x, "valid f32vector index");
      f = *(float*)&bytevector_ref(ac, i*sizeof(float));
      if (f != f) f = HUGE_VAL + -HUGE_VAL; /* canonical NaN */
      ac = hp_flonum_obj(f); /* may trigger gc */
    } break;
    case 11: { /* f64 */
      double f;
      if (i >= l/(int)sizeof(double)) failtype(x, "valid f64vector index");
      f = *(double*)&bytevector_ref(ac, i*sizeof(double));
      if (f != f) f = HUGE_VAL + -HUGE_VAL; /* canonical NaN */
      ac = hp_flonum_obj(f); /* may trigger gc */
    } break;
#ifdef OPT_TOWER
    case 14: { /* c64 */
      float *p; double re, im; fatnum4_t f4;
      if (i >= l/((int)sizeof(float)*2)) failtype(x, "valid c64vector index");
      p = (float*)&bytevector_ref(ac, i*sizeof(float)*2); re = p[0], im = p[1]; 
      if (re != re) re = HUGE_VAL + -HUGE_VAL; /* canonical NaN */
      if (im != im) im = HUGE_VAL + -HUGE_VAL; /* canonical NaN */
      f4.t = NUMT_MKCOM(NUMT_FLO, NUMT_FLO); f4.p[0].flo = re; f4.p[2].flo = im;
      ac = hp_fatnum_obj(dupfatnum((fatnum_t*)&f4)); /* may trigger gc */
    } break;
    case 15: { /* c128 */
      double *p, re, im; fatnum4_t f4;
      if (i >= l/((int)sizeof(double)*2)) failtype(x, "valid c128vector index");
      p = (double*)&bytevector_ref(ac, i*sizeof(double)*2); re = p[0], im = p[1]; 
      if (re != re) re = HUGE_VAL + -HUGE_VAL; /* canonical NaN */
      if (im != im) im = HUGE_VAL + -HUGE_VAL; /* canonical NaN */
      f4.t = NUMT_MKCOM(NUMT_FLO, NUMT_FLO); f4.p[0].flo = re; f4.p[2].flo = im;
      ac = hp_fatnum_obj(dupfatnum((fatnum_t*)&f4)); /* may trigger gc */
    } break;
#endif
    case 32: case 33: case 34: case 35: case 36: case 37: case 38: 
    case 39: { /* bit */
      int bitl = ((t&7) ? (l-1)*8 + (t&7) : l*8), b;
      if (i >= bitl) failtype(x, "valid bitvector index"); 
      b = bytevector_ref(ac, i/8) & 0xFF;
      ac = fixnum_obj((b >> (i%8)) & 1);
    } break;
   default: failtype(ac, "numerical vector type");
  }
  gonexti();
}

define_instruction(nput) {
  obj x = spop(), y = spop(); int i, l, t; ckb(ac); ckk(x); 
  i = get_fixnum(x); l = bytevector_len(ac); t = bytevector_type(ac);
  switch (t) {
    case 0: { long v; cki(y); v = get_fixnum(y);
      if (v < 0 || v > 255) failtype(y, "valid u8 value");
      if (i >= l) failtype(x, "valid u8vector index");
      *(uint8_t*)&bytevector_ref(ac, i) = (uint8_t)v;
    } break;
    case 1: { long v; cki(y); v = get_fixnum(y);
      if (v < -128 || v > 127) failtype(y, "valid s8 value");
      if (i >= l) failtype(x, "valid s8vector index");
      *(int8_t*)&bytevector_ref(ac, i) = (int8_t)v;
    } break;
    case 2: { long v; cki(y); v = get_fixnum(y);
      if (v < 0 || v > 65535) failtype(y, "valid u16 value");
      if (i >= l/2) failtype(x, "valid u16vector index");
      *(uint16_t*)&bytevector_ref(ac, i*2) = (uint16_t)v;
    } break;
    case 3: { long v; cki(y); v = get_fixnum(y);
      if (v < -32768 || v > 32767) failtype(y, "valid s16 value");
      if (i >= l/2) failtype(x, "valid s16vector index");
      *(int16_t*)&bytevector_ref(ac, i*2) = (int16_t)v;
    } break;
#ifdef OPT_TOWER
    case 4: { long v; uint64_t ullv; int err = 1;
      if (is_fixnum(y)) { v = get_fixnum(y); err = v < 0; ullv = (uint64_t)v; }
      else if (is_bignum(y)) { ullv = bntoull(get_bignum(y)); err = !ullv || ullv > UINT32_MAX; }
      if (err) { errno = 0; failtype(y, "valid u32 value"); }
      if (i >= l/4) failtype(x, "valid u32vector index");
      *(uint32_t*)&bytevector_ref(ac, i*4) = (uint32_t)ullv;
    } break;
    case 5: { long v; int64_t llv; int err = 1;
      if (is_fixnum(y)) { v = get_fixnum(y); err = 0; llv = (int64_t)v; }
      else if (is_bignum(y)) { llv = bntoll(get_bignum(y)); err = !llv || llv < INT32_MIN || llv > INT32_MAX; }
      if (err) { errno = 0; failtype(y, "valid s32 value"); }
      if (i >= l/4) failtype(x, "valid s32vector index");
      *(int32_t*)&bytevector_ref(ac, i*4) = (int32_t)llv;
    } break;
    case 6: { long v; uint64_t ullv; int err = 1;
      if (is_fixnum(y)) { v = get_fixnum(y); err = v < 0; ullv = (uint64_t)v; }
      else if (is_bignum(y)) { ullv = bntoull(get_bignum(y)); err = !ullv; }
      if (err) { errno = 0; failtype(y, "valid u64 value"); }
      if (i >= l/8) failtype(x, "valid u64vector index");
      *(uint64_t*)&bytevector_ref(ac, i*8) = ullv;
    } break;
    case 7: { long v; int64_t llv; int err = 1;
      if (is_fixnum(y)) { v = get_fixnum(y); err = 0; llv = (int64_t)v; }
      else if (is_bignum(y)) { llv = bntoll(get_bignum(y)); err = !llv; }
      if (err) { errno = 0; failtype(y, "valid s64 value"); }
      if (i >= l/8) failtype(x, "valid s64vector index");
      *(int64_t*)&bytevector_ref(ac, i*8) = llv;
    } break;
#endif
    case 10: { double f; ckj(y); f = get_flonum(y); 
      if (i >= l/(int)sizeof(float)) failtype(x, "valid f32vector index");
      *(float*)&bytevector_ref(ac, i*sizeof(float)) = (float)f;
    } break;
    case 11: { double d; ckj(y); d = get_flonum(y);
      if (i >= l/(int)sizeof(double)) failtype(x, "valid f64vector index");
      *(double*)&bytevector_ref(ac, i*sizeof(double)) = d;
    } break;
#ifdef OPT_TOWER
    case 14: case 15: { 
      double re = 0.0, im = 0.0; int err = 1;
      if (is_flonum(y)) { re = get_flonum(y); err = 0; }
      else if (is_fatnum(y)) { 
        fatnum_t *pf = get_fatnum(y); nump_t *p = &pf->p[0];
        err = pf->t != NUMT_MKCOM(NUMT_FLO, NUMT_FLO);
        if (!err) re = p[0].flo, im = p[2].flo;
      }
      if (t == 14) {
        float *pf; if (err) failtype(y, "valid c64 value");
        if (i >= l/((int)sizeof(float)*2)) failtype(x, "valid c64vector index");
        pf = (float*)&bytevector_ref(ac, i*sizeof(float)*2);
        pf[0] = (float)re; pf[1] = (float)im;
      } else {
        double *pf; if (err) failtype(y, "valid c128 value");
        if (i >= l/((int)sizeof(double)*2)) failtype(x, "valid c128vector index");
        pf = (double*)&bytevector_ref(ac, i*sizeof(double)*2);
        pf[0] = re; pf[1] = im;
      }
    } break;
#endif
    case 32: case 33: case 34: case 35: case 36: case 37: case 38: 
    case 39: { unsigned char *pb; long v;
      int bitl = ((t&7) ? (l-1)*8 + (t&7) : l*8), m; 
      if (is_bool(y)) v = (long)get_bool(y); else { cki(y); v = get_fixnum(y); }
      if (v < 0 || v > 1) failtype(y, "valid bit value");
      if (i >= bitl) failtype(x, "valid bitvector index");
      pb = &bytevector_ref(ac, i/8); m = 1 << (i%8);
      if (v) *pb |= m; else *pb &= ~m;   
    } break;
    default: failtype(ac, "numerical vector type");
  }
  ac = y;
  gonexti();
}

define_instruction(lton) {
  obj l = ac, x = spop(); int t, sz;
  int n = 0, i; cki(x); t = get_fixnum(x);
  while (is_pair(l)) { l = pair_cdr(l); ++n; } cku(l);
  /*[cco] the size in bytes has to fit an int, with room for the header */
  if (n > (INT_MAX-64)/16) fail("list is too long for a numerical vector");
  switch (t) {
    case 0: case 1: sz = n*1; break; /* u8/s8 */
    case 2: case 3: sz = n*2; break; /* u16/s16 */
#ifdef OPT_TOWER
    case 4: case 5: sz = n*4; break; /* u32/s32 */
    case 6: case 7: sz = n*8; break; /* u64/s64 */
#endif    
    case 10: sz = n*sizeof(float); break; /* f32 */
    case 11: sz = n*sizeof(double); break; /* f64 */
#ifdef OPT_TOWER
    case 14: sz = n*sizeof(float)*2; break; /* c64 */
    case 15: sz = n*sizeof(double)*2; break; /* c128 */
#endif    
    case 32: sz = (n+7)/8; t += n%8; break; /* bit */
    default: failtype(x, "numerical vector type");
  }
  /*[cco] the allocation may collect garbage: the list has to be on the stack */
  spush(ac); ac = hp_bytevector_obj(allocbytevector(sz)); l = spop();
  bytevector_type(ac) = t;
  for (i = 0; i < n; ++i, l = pair_cdr(l)) {
    obj y = pair_car(l);
    switch (t) { 
      case 0: { long v; cki(y); v = get_fixnum(y);
        if (v < 0 || v > 255) failtype(y, "valid u8 value");
        *(uint8_t*)&bytevector_ref(ac, i) = (uint8_t)v;
      } break;
      case 1: { long v; cki(y); v = get_fixnum(y);
        if (v < -128 || v > 127) failtype(y, "valid s8 value");
        *(int8_t*)&bytevector_ref(ac, i) = (int8_t)v;
      } break;
      case 2: { long v; cki(y); v = get_fixnum(y);
        if (v < 0 || v > 65535) failtype(y, "valid u16 value");
        *(uint16_t*)&bytevector_ref(ac, i*2) = (uint16_t)v;
      } break;
      case 3: { long v; cki(y); v = get_fixnum(y);
        if (v < -32768 || v > 32767) failtype(y, "valid s16 value");
        *(int16_t*)&bytevector_ref(ac, i*2) = (int16_t)v;
      } break;
#ifdef OPT_TOWER
      case 4: { long v; uint64_t ullv; int err = 1;
        if (is_fixnum(y)) { v = get_fixnum(y); err = v < 0; ullv = (uint64_t)v; }
        else if (is_bignum(y)) { ullv = bntoull(get_bignum(y)); err = !ullv || ullv > UINT32_MAX; }
        if (err) { errno = 0; failtype(y, "valid u32 value"); }
        *(uint32_t*)&bytevector_ref(ac, i*4) = (uint32_t)ullv;
      } break;
      case 5: { long v; int64_t llv; int err = 1;
        if (is_fixnum(y)) { v = get_fixnum(y); err = 0; llv = (int64_t)v; }
        else if (is_bignum(y)) { llv = bntoll(get_bignum(y)); err = !llv || llv < INT32_MIN || llv > INT32_MAX; }
        if (err) { errno = 0; failtype(y, "valid s32 value"); }
        *(int32_t*)&bytevector_ref(ac, i*4) = (int32_t)llv;
      } break;
      case 6: { long v; uint64_t ullv; int err = 1;
        if (is_fixnum(y)) { v = get_fixnum(y); err = v < 0; ullv = (uint64_t)v; }
        else if (is_bignum(y)) { ullv = bntoull(get_bignum(y)); err = !ullv; }
        if (err) { errno = 0; failtype(y, "valid u64 value"); }
        *(uint64_t*)&bytevector_ref(ac, i*8) = ullv;
      } break;
      case 7: { long v; int64_t llv; int err = 1;
        if (is_fixnum(y)) { v = get_fixnum(y); err = 0; llv = (int64_t)v; }
        else if (is_bignum(y)) { llv = bntoll(get_bignum(y)); err = !llv; }
        if (err) { errno = 0; failtype(y, "valid s64 value"); }
        *(int64_t*)&bytevector_ref(ac, i*8) = llv;
      } break;
#endif
      case 10: { double f; ckj(y); f = get_flonum(y); 
        *(float*)&bytevector_ref(ac, i*sizeof(float)) = (float)f;
      } break;
      case 11: { double d; ckj(y); d = get_flonum(y);
        *(double*)&bytevector_ref(ac, i*sizeof(double)) = d;
      } break;
#ifdef OPT_TOWER
      case 14: case 15: { 
        double re = 0.0, im = 0.0; int err = 1;
        if (is_flonum(y)) { re = get_flonum(y); err = 0; }
        else if (is_fatnum(y)) { 
          fatnum_t *pf = get_fatnum(y); nump_t *p = &pf->p[0];
          err = pf->t != NUMT_MKCOM(NUMT_FLO, NUMT_FLO);
          if (!err) re = p[0].flo, im = p[2].flo;
        }
        if (t == 14) {
          float *pf; if (err) failtype(y, "valid c64 value");
          pf = (float*)&bytevector_ref(ac, i*sizeof(float)*2);
          pf[0] = (float)re; pf[1] = (float)im;
        } else {
          double *pf; if (err) failtype(y, "valid c128 value");
          pf = (double*)&bytevector_ref(ac, i*sizeof(double)*2);
          pf[0] = re; pf[1] = im;
        }
      } break;
#endif
      case 32: case 33: case 34: case 35: case 36: case 37: case 38: 
      case 39: { long v; int m; unsigned char *pb;
        if (is_bool(y)) v = (long)get_bool(y); else { cki(y); v = get_fixnum(y); }
        if (v < 0 || v > 1) failtype(y, "valid bit value");
        pb = &bytevector_ref(ac, i/8); m = 1 << (i%8);
        if (v) *pb |= m; else *pb &= ~m;
      } break;
    }
  } 
  gonexti();
}


define_instruction(recp) {
  obj x = ac, y = spop();
  if (is_void(y)) {
    ac = bool_obj(is_record(ac));
  } else {
    ac = bool_obj(is_record(ac) && record_rtd(ac) == y);
  }
  gonexti();
}

define_instruction(rmk) {
  int i, n; obj v;
  /* the rtd is any object that is not #f, which marks a values tuple; records
   * are told apart by eq? on it, so nothing more is asked of it */
  ckd(ac); ckk(sref(0));
  n = get_fixnum(sref(0)); 
  hp_reserve(record_bsz(n)); v = sref(1);
  for (i = 0; i < n; ++i) *--hp = v;
  ac = hend_record(ac, n);
  sdrop(2);
  gonexti();
}

define_instruction(rlen) {
  cko(ac);
  ac = fixnum_obj(record_len(ac));
  gonexti();
}

define_instruction(rget) {
  obj x = spop(); int i; 
  cko(ac); ckk(x); 
  i = get_fixnum(x);
  if (i >= record_len(ac)) failtype(x, "valid record index");
  ac = record_ref(ac, i);
  gonexti();
}

define_instruction(rput) {
  obj x = spop(), y = spop(); int i; 
  cko(ac); ckk(x);
  i = get_fixnum(x);
  if (i >= record_len(ac)) failtype(x, "valid record index");
  record_ref(ac, i) = y;
  gonexti();
}

define_instruction(rrtd) {
  cko(ac);
  ac = record_rtd(ac);
  gonexti();
}


define_instruction(vecp) {
  ac = bool_obj(is_vector(ac));
  gonexti();
}

define_instruction(vec) {
  int i, n; obj o = *ip++;
  /* special arrangement for handcoded proc */
  if (!o) o = ac; n = get_fixnum(o);
  hp_reserve(vector_bsz(n));
  for (i = n-1; i >= 0; --i) *--hp = sref(i);
  ac = hend_vector(n);
  sdrop(n);
  gonexti();
}

define_instruction(vmk) {
  int i, n; obj v; ckk(ac);
  n = get_fixnum(ac); 
  hp_reserve(vector_bsz(n)); v = sref(0);
  for (i = 0; i < n; ++i) *--hp = v;
  ac = hend_vector(n);
  sdrop(1);
  gonexti();
}

define_instruction(vlen) {
  ckv(ac);
  ac = fixnum_obj(vector_len(ac));
  gonexti();
}

define_instruction(vget) {
  obj x = spop(); int i; 
  ckv(ac); ckk(x); 
  i = get_fixnum(x);
  if (i >= vector_len(ac)) failtype(x, "valid vector index");
  ac = vector_ref(ac, i);
  gonexti();
}

define_instruction(vput) {
  obj x = spop(), y = spop(); int i; 
  ckv(ac); ckk(x);
  i = get_fixnum(x);
  if (i >= vector_len(ac)) failtype(x, "valid vector index");
  vector_ref(ac, i) = y;
  gonexti();
}

define_instruction(vapp) {
  int a, c, n, i; obj o = *ip++;
  /* special arrangement for handcoded proc */
  if (!o) o = ac; c = get_fixnum(o);
  for (n = 0, a = 0; a < c; ++a) {
    obj v = sref(a); ckv(v);
    if (vector_len(v) > FIXNUM_MAX - n) fail("combined vector is too long");
    n += vector_len(v);
  }
  hp_reserve(vector_bsz(n));
  for (a = c; a > 0; --a) {
    obj v = sref(a-1); i = vector_len(v);
    /* NB: vector_ref fails to return pointer to empty vector's start */
    hp -= i; if (i) objcpy(hp, &vector_ref(v, 0), i);
  }
  sdrop(c); ac = hend_vector(n);
  gonexti();
}

define_instruction(vapp2) {
  /* specialized version of vapp; both args on stack */
  obj x = sref(0), y = sref(1); int n1, n2, n;
  ckv(x); ckv(y);
  n1 = vector_len(x), n2 = vector_len(y);
  if (n2 > FIXNUM_MAX - n1) fail("combined vector is too long");
  n = n1 + n2;
  hp_reserve(vector_bsz(n)); x = sref(0); y = sref(1); /* [cco] it may have moved them */
  /* NB: vector_ref fails to return pointer to empty vector's start */
  hp -= n2; if (n2) objcpy(hp, &vector_ref(y, 0), n2);
  hp -= n1; if (n1) objcpy(hp, &vector_ref(x, 0), n1);
  ac = hend_vector(n);
  sdrop(2);
  gonexti();
}


define_instruction(vtol) {
  obj l = null_obj(); int n;
  ckv(ac); n = vector_len(ac);
  hp_reserve(pair_bsz()*n);
  while (n > 0) {
    *--hp = l; *--hp = vector_ref(ac, n-1);
    l = hend_pair();
    --n;
  }
  ac = l;
  gonexti();
}

define_instruction(ltov) {
  obj l = ac; int n = 0, i;
  while (is_pair(l)) { l = pair_cdr(l); ++n; } cku(l);
  hp_reserve(vector_bsz(n));
  for (l = ac, i = 0, hp -= n; i < n; ++i, l = pair_cdr(l)) hp[i] = pair_car(l);
  ac = hend_vector(n);
  gonexti();
}

define_instruction(ltob) {
  obj l = ac, o; int n = 0, i; unsigned char *s;
  while (is_pair(l)) { l = pair_cdr(l); ++n; } cku(l);
  o = hp_bytevector_obj(allocbytevector(n));
  s = bytevector_bytes(o);
  for (i = 0, l = ac; i < n; ++i, l = pair_cdr(l)) {
    obj x = pair_car(l); ck8(x);
    s[i] = get_byte(x);
  } 
  ac = o;
  gonexti();
}

define_instruction(stol) {
  obj l = null_obj(); int n; const char *s;
  cks(ac); n = string_len(ac);
  hp_reserve(pair_bsz()*n);
  s = string_chars(ac) + sdatacspan(string_data(ac));
  while (n > 0) {
    *--hp = l; *--hp = char_obj(unextc_back(s));
    l = hend_pair();
    --n;
  }
  ac = l;
  gonexti();
}

define_instruction(ltos) {
  obj l; int *d;
  for (l = ac; is_pair(l); l = pair_cdr(l)) {
    obj x = pair_car(l); ckc(x);
  }
  cku(l);
  d = listsdata(ac);
  if (unlikely(!d)) fail("list is too long for a string");
  ac = hp_string_obj(d);
  gonexti();
}


define_instruction(ytos) {
  cky(ac);
  ac = hp_string_obj(dupsdata(symsdata(get_symbol(ac))));
  gonexti();
}

define_instruction(stoy) {
  cks(ac);
  ac = symbol_obj(internsdata((int *)string_data(ac), 1/*dup*/));
  gonexti();
}

define_instruction(itos) {
  char buf[35], *s = buf + sizeof(buf) - 1; 
  int neg = 0; long num, radix;
  obj x = ac, y = spop(); cki(x); ckk(y);
  num = get_fixnum(x), radix = get_fixnum(y);
  if (num < 0) { neg = 1; num = -num; }
  if (radix < 2 || radix > 10 + 'z' - 'a') failtype(y, "valid radix");
  *s = 0;
  do { int d = num % radix; *--s = d < 10 ? d + '0' : d - 10 + 'a'; }
  while (num /= radix);
  if (neg) *--s = '-';
  ac = hp_string_obj(newsdata(s));  
  gonexti();
}

define_instruction(stoi) {
  char *e; const char *s; long l, radix;
  obj x = ac, y = spop(); cks(x); ckk(y);
  s = string_chars(x); radix = get_fixnum(y);
  if (radix < 2 || radix > 10 + 'z' - 'a') failtype(y, "valid radix");
  if (s[0] == '#' && (s[1] == 'b' || s[1] == 'B')) s += 2, radix = 2;
  else if (s[0] == '#' && (s[1] == 'o' || s[1] == 'O')) s += 2, radix = 8;
  else if (s[0] == '#' && (s[1] == 'd' || s[1] == 'D')) s += 2, radix = 10;
  else if (s[0] == '#' && (s[1] == 'x' || s[1] == 'X')) s += 2, radix = 16;
  l = (errno = 0, strtol(s, &e, radix));
  if (errno || l < FIXNUM_MIN || l > FIXNUM_MAX || e == s || *e || string_has_nul(x)) ac = bool_obj(0);
  else ac = fixnum_obj(l);
  gonexti();
}

define_instruction(ctoi) {
  ckc(ac);
  ac = fixnum_obj(get_char(ac));
  gonexti();
}

#ifdef OPT_UNICODE
#define CHAR_CODE_MAX 0x10FFFF
#else
#define CHAR_CODE_MAX 0xFF
#endif

define_instruction(itoc) {
  long c; cki(ac); c = get_fixnum(ac);
  /*[cco] the character tables are not made for other codes */
  if (unlikely(c < 0 || c > CHAR_CODE_MAX)) failactype("valid character code");
  ac = char_obj(c);
  gonexti();
}

define_instruction(jtos) {
  char buffer[DN_MAX_BUFSIZE], *s; double x; 
  int mode = 'f', prc = -1;
  obj arg = spop(); ckj(ac); x = get_flonum(ac);
  if (is_fixnum(arg)) { prc = (int)get_fixnum(arg); if (prc < 0) prc = -1; }
  else if (arg == bool_obj(1)) mode = 'g';
  else mode = 'g'; /* default: old %.16g loses bits */
  s = dntostr(buffer, DN_MAX_BUFSIZE, x, 10, mode, prc);
  assert(s == buffer); /* rx 10 is always supported */
  ac = hp_string_obj(newsdata(s));
  gonexti();
}

define_instruction(stoj) {
  char *e = ""; const char *s; double d; cks(ac);
  s = string_chars(ac); errno = 0;
  if (*s != '+' && *s != '-') d = strtodec(s, &e);
  else if (strcmp_ci(s+1, "inf.0") == 0) d = (*s == '-' ? -HUGE_VAL : HUGE_VAL); 
  else if (strcmp_ci(s+1, "nan.0") == 0) d = HUGE_VAL - HUGE_VAL; 
  else d = strtodec(s, &e);
  if (errno || e == s || *e || string_has_nul(ac)) ac = bool_obj(0);
  else ac = hp_flonum_obj(d);
  gonexti();
}

define_instruction(not) {
  ac = bool_obj(ac == 0);
  gonexti();
}


/* fixnum math instructions */

define_instruction(fixp) {
  ac = bool_obj(is_fixnum(ac));
  gonexti(); 
}

define_instruction(izerop) {
  cki(ac);
  ac = bool_obj(ac == fixnum_obj(0));
  gonexti();
}

define_instruction(iposp) {
  cki(ac);
  ac = bool_obj(get_fixnum(ac) > 0);
  gonexti(); 
}

define_instruction(inegp) {
  cki(ac);
  ac = bool_obj(get_fixnum(ac) < 0);
  gonexti(); 
}

define_instruction(ievnp) {
  cki(ac);
  ac = bool_obj((get_fixnum(ac) & 1) == 0);
  gonexti(); 
}

define_instruction(ioddp) {
  cki(ac);
  ac = bool_obj((get_fixnum(ac) & 1) != 0);
  gonexti(); 
}

define_instruction(iadd) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = fixnum_obj(fxadd(get_fixnum(x), get_fixnum(y)));
  gonexti(); 
}

define_instruction(isub) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = fixnum_obj(fxsub(get_fixnum(x), get_fixnum(y)));
  gonexti(); 
}

define_instruction(imul) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = fixnum_obj(fxmul(get_fixnum(x), get_fixnum(y)));
  gonexti();
}

define_instruction(idiv) {
  obj x = ac, y = spop(); cki(x); cki(y);
  if (y == fixnum_obj(0)) fail("division by zero");
  ac = fixnum_obj(fxdiv(get_fixnum(x), get_fixnum(y)));
  gonexti();
}

define_instruction(iquo) {
  obj x = ac, y = spop(); cki(x); cki(y);
  if (y == fixnum_obj(0)) fail("division by zero");
  ac = fixnum_obj(fxquo(get_fixnum(x), get_fixnum(y)));
  gonexti();
}

define_instruction(irem) {
  obj x = ac, y = spop(); cki(x); cki(y);
  if (y == fixnum_obj(0)) fail("division by zero");
  ac = fixnum_obj(fxrem(get_fixnum(x), get_fixnum(y)));
  gonexti();
}

define_instruction(imqu) {
  obj x = ac, y = spop(); cki(x); cki(y);
  if (y == fixnum_obj(0)) fail("division by zero");
  ac = fixnum_obj(fxmqu(get_fixnum(x), get_fixnum(y)));
  gonexti();
}

define_instruction(imlo) {
  obj x = ac, y = spop(); cki(x); cki(y);
  if (y == fixnum_obj(0)) fail("division by zero");
  ac = fixnum_obj(fxmlo(get_fixnum(x), get_fixnum(y)));
  gonexti();
}

define_instruction(ieuq) {
  obj x = ac, y = spop(); cki(x); cki(y);
  if (y == fixnum_obj(0)) fail("division by zero");
  ac = fixnum_obj(fxeuq(get_fixnum(x), get_fixnum(y)));
  gonexti();
}

define_instruction(ieur) {
  obj x = ac, y = spop(); cki(x); cki(y);
  if (y == fixnum_obj(0)) fail("division by zero");
  ac = fixnum_obj(fxeur(get_fixnum(x), get_fixnum(y)));
  gonexti();
}

define_instruction(ilt) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = bool_obj(get_fixnum(x) < get_fixnum(y));
  gonexti(); 
}

define_instruction(igt) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = bool_obj(get_fixnum(x) > get_fixnum(y));
  gonexti(); 
}

define_instruction(ile) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = bool_obj(get_fixnum(x) <= get_fixnum(y));
  gonexti(); 
}

define_instruction(ige) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = bool_obj(get_fixnum(x) >= get_fixnum(y));
  gonexti(); 
}

define_instruction(ieq) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = bool_obj(x == y);
  gonexti(); 
}

define_instruction(ine) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = bool_obj(x != y);
  gonexti(); 
}

define_instruction(imin) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = get_fixnum(x) < get_fixnum(y) ? x : y;
  gonexti(); 
}

define_instruction(imax) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = get_fixnum(x) > get_fixnum(y) ? x : y;
  gonexti(); 
}

define_instruction(ineg) {
  cki(ac);
  ac = fixnum_obj(fxneg(get_fixnum(ac)));
  gonexti();
}

define_instruction(iabs) {
  cki(ac);
  ac = fixnum_obj(fxabs(get_fixnum(ac)));
  gonexti();
}

define_instruction(igcd) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = fixnum_obj(fxgcd(get_fixnum(x), get_fixnum(y)));
  gonexti();
}

define_instruction(ipow) {
  obj x = ac, y = spop(); long ly; cki(x); cki(y);
  ly = get_fixnum(y); if (ly < 0) fail("negative power");
  ac = fixnum_obj(fxpow(get_fixnum(x), ly)); /* can overflow */
  gonexti();
}

define_instruction(isqrt) {
  obj x = ac, b = spop(); long lx, lr; cki(x);
  lx = get_fixnum(ac); if (lx < 0) fail("square root of a negative fixnum");
  lr = fxsqrt(lx); ac = fixnum_obj(lr);
  if (b) { ckz(b); box_ref(b) = fixnum_obj(lx-lr*lr); }
  gonexti();
}

define_instruction(itoj) {
  cki(ac);
  ac = hp_flonum_obj((double)get_fixnum(ac));
  gonexti();
}

define_instruction(inot) {
  cki(ac);
  ac = fixnum_obj(~get_fixnum(ac));
  gonexti();
}

define_instruction(iand) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = fixnum_obj(get_fixnum(x) & get_fixnum(y));
  gonexti();
}

define_instruction(iior) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = fixnum_obj(get_fixnum(x) | get_fixnum(y));
  gonexti();
}

define_instruction(ixor) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = fixnum_obj(get_fixnum(x) ^ get_fixnum(y));
  gonexti();
}

define_instruction(iasl) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = fixnum_obj(fxasl(get_fixnum(x), get_fixnum(y)));
  gonexti();
}

define_instruction(iasr) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = fixnum_obj(fxasr(get_fixnum(x), get_fixnum(y)));
  gonexti();
}

define_instruction(ilsr) {
  obj x = ac, y = spop(); unsigned long mask = FIXNUM_MASK; cki(x); cki(y);
  ac = fixnum_obj((((unsigned long)get_fixnum(x)) & mask) >> (unsigned long)get_fixnum(y));
  gonexti();
}

define_instruction(ieqv) {
  obj x = ac, y = spop(); cki(x); cki(y);
  ac = fixnum_obj(~(get_fixnum(x) ^ get_fixnum(y)));
  gonexti();
}

define_instruction(ilen) {
  cki(ac);
  ac = fixnum_obj(fxlen(get_fixnum(ac)));
  gonexti();
}

define_instruction(ibtc) {
  cki(ac);
  ac = fixnum_obj(fxbtc(get_fixnum(ac)));
  gonexti();
}

define_instruction(iaddc) {
  obj x = ac, y = spop(), b = spop(), c; long quo, rem; 
  cki(x); cki(y); ckz(b); c = box_ref(b); cki(c); 
  rem = get_fixnum(c), quo = fxaddc(get_fixnum(x), get_fixnum(y), &rem);
  ac = fixnum_obj(quo), box_ref(b) = fixnum_obj(rem);
  gonexti();
}

define_instruction(isubc) {
  obj x = ac, y = spop(), b = spop(), c; long quo, rem; 
  cki(x); cki(y); ckz(b); c = box_ref(b); cki(c); 
  rem = get_fixnum(c), quo = fxsubc(get_fixnum(x), get_fixnum(y), &rem);
  ac = fixnum_obj(quo), box_ref(b) = fixnum_obj(rem);
  gonexti();
}

define_instruction(imulc) {
  obj x = ac, y = spop(), b = spop(), c; long quo, rem; 
  cki(x); cki(y); ckz(b); c = box_ref(b); cki(c); 
  rem = get_fixnum(c), quo = fxmulc(get_fixnum(x), get_fixnum(y), &rem);
  ac = fixnum_obj(quo), box_ref(b) = fixnum_obj(rem);
  gonexti();
}

define_instruction(ifmar) {
  obj x = ac, y = spop(), z = spop(), m = spop(); 
  int64_t mr; cki(x); cki(y); cki(z); cki(m);
  if (m == fixnum_obj(0)) fail("division by zero");
  mr = (((int64_t)get_fixnum(x) * (int64_t)get_fixnum(y)) + (int64_t)get_fixnum(z))
       % (int64_t)get_fixnum(m);
  ac = fixnum_obj((int)mr);
  gonexti();
}


/* flonum math instructions */

define_instruction(flop) { 
  ac = bool_obj(is_flonum(ac)); 
  gonexti(); 
}

define_instruction(jintp) {
  double f; ckj(ac);
  f = get_flonum(ac);
  ac = bool_obj(f > -HUGE_VAL && f < HUGE_VAL && f == floor(f));
  gonexti(); 
}

define_instruction(jnanp) {
  double f; ckj(ac);
  f = get_flonum(ac);
  ac = bool_obj(f != f);
  gonexti(); 
}

define_instruction(jfinp) {
  double f; ckj(ac);
  f = get_flonum(ac);
  ac = bool_obj(f > -HUGE_VAL && f < HUGE_VAL);
  gonexti(); 
}

define_instruction(jinfp) {
  double f; ckj(ac);
  f = get_flonum(ac);
  ac = bool_obj(f <= -HUGE_VAL || f >= HUGE_VAL);
  gonexti(); 
}

define_instruction(jzerop) {
  ckj(ac);
  ac = bool_obj(get_flonum(ac) == 0.0);
  gonexti();
}

define_instruction(jposp) {
  ckj(ac);
  ac = bool_obj(get_flonum(ac) > 0.0);
  gonexti(); 
}

define_instruction(jnegp) {
  ckj(ac);
  ac = bool_obj(get_flonum(ac) < 0.0);
  gonexti(); 
}

define_instruction(jevnp) {
  double f; ckj(ac);
  f = get_flonum(ac);
  ac = bool_obj(flisint(f) && fmod(f, 2.0) == 0.0);
  gonexti(); 
}

define_instruction(joddp) {
  double f; ckj(ac);
  f = get_flonum(ac);
  ac = bool_obj(flisint(f) && fmod(f, 2.0) != 0.0);
  gonexti(); 
}

define_instruction(jadd) { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(get_flonum(ac) + get_flonum(spop())); gonexti(); }

define_instruction(jsub) { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(get_flonum(ac) - get_flonum(spop())); gonexti(); }

define_instruction(jmul) { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(get_flonum(ac) * get_flonum(spop())); gonexti(); }

define_instruction(jdiv) { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(get_flonum(ac) / get_flonum(spop())); gonexti(); }

define_instruction(jquo) {
  obj x = ac, y = spop(); double n, d, i; ckj(x); ckj(y);
  n = get_flonum(x), d = get_flonum(y); modf(n/d,  &i);
  ac = hp_flonum_obj(i);
  gonexti(); 
}

define_instruction(jrem) { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(fmod(get_flonum(ac), get_flonum(spop()))); gonexti(); }

define_instruction(jmqu) { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(flmqu(get_flonum(ac), get_flonum(spop()))); gonexti(); }

define_instruction(jmlo) { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(flmlo(get_flonum(ac), get_flonum(spop()))); gonexti(); }

define_instruction(jlt) {
  obj x = ac, y = sref(0); ckj(x); ckj(y);
  ac = bool_obj(get_flonum(x) < get_flonum(y));
  spop(); gonexti(); 
}

define_instruction(jgt) {
  obj x = ac, y = spop(); ckj(x); ckj(y);
  ac = bool_obj(get_flonum(x) > get_flonum(y));
  gonexti(); 
}

define_instruction(jle) {
  obj x = ac, y = spop(); ckj(x); ckj(y);
  ac = bool_obj(get_flonum(x) <= get_flonum(y));
  gonexti(); 
}

define_instruction(jge) {
  obj x = ac, y = spop(); ckj(x); ckj(y);
  ac = bool_obj(get_flonum(x) >= get_flonum(y));
  gonexti(); 
}

define_instruction(jeq) {
  obj x = ac, y = spop(); ckj(x); ckj(y);
  ac = bool_obj(get_flonum(x) == get_flonum(y));
  gonexti(); 
}

define_instruction(jne) {
  obj x = ac, y = spop(); ckj(x); ckj(y);
  ac = bool_obj(get_flonum(x) != get_flonum(y));
  gonexti(); 
}

define_instruction(jmin) {
  double dx, dy;
  obj x = ac, y = spop(); ckj(x); ckj(y);
  dx = get_flonum(x), dy = get_flonum(y);
  ac = hp_flonum_obj(ieee_fminimum(dx, dy));
  gonexti(); 
}

define_instruction(jmax) {
  double dx, dy;
  obj x = ac, y = spop(); ckj(x); ckj(y);
  dx = get_flonum(x), dy = get_flonum(y);
  ac = hp_flonum_obj(ieee_fmaximum(dx, dy));
  gonexti(); 
}

define_instruction(jneg)  { ckj(ac); ac = hp_flonum_obj(-get_flonum(ac)); gonexti(); }
                         
define_instruction(jabs)  { ckj(ac); ac = hp_flonum_obj(fabs(get_flonum(ac))); gonexti(); }

define_instruction(jgcd)  { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(flgcd(get_flonum(ac), get_flonum(spop()))); gonexti(); }

define_instruction(jpow)  { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(pow(get_flonum(ac), get_flonum(spop()))); gonexti(); }

define_instruction(jsqrt) { ckj(ac); ac = hp_flonum_obj(sqrt(get_flonum(ac))); gonexti(); }

define_instruction(jexp) { ckj(ac); ac = hp_flonum_obj(exp(get_flonum(ac))); gonexti(); }

define_instruction(jlog) {
  obj y = spop(); ckj(ac);
  if (likely(!y)) {
    ac = hp_flonum_obj(log(get_flonum(ac)));
  } else {
    double b; ckj(y); b = get_flonum(y);
    if (likely(b == 10.0)) ac = hp_flonum_obj(log10(get_flonum(ac)));
    else ac = hp_flonum_obj(log(get_flonum(ac))/log(b));
  }
  gonexti(); 
}

define_instruction(jsin) { ckj(ac); ac = hp_flonum_obj(sin(get_flonum(ac))); gonexti(); }

define_instruction(jcos) { ckj(ac); ac = hp_flonum_obj(cos(get_flonum(ac))); gonexti(); }

define_instruction(jtan) { ckj(ac); ac = hp_flonum_obj(tan(get_flonum(ac))); gonexti(); }

define_instruction(jasin) { ckj(ac); ac = hp_flonum_obj(asin(get_flonum(ac))); gonexti(); }

define_instruction(jacos) { ckj(ac); ac = hp_flonum_obj(acos(get_flonum(ac))); gonexti(); }

define_instruction(jatan) {
  ckj(ac);
  if (likely(!sref(0))) {
    ac = hp_flonum_obj(atan(get_flonum(ac)));
    spop();
  } else {
    ckj(sref(0)); 
    ac = hp_flonum_obj(atan2(get_flonum(ac), get_flonum(spop())));
  }
  gonexti(); 
}

define_instruction(jfloor) { ckj(ac); ac = hp_flonum_obj(floor(get_flonum(ac))); gonexti(); }

define_instruction(jceil)  { ckj(ac); ac = hp_flonum_obj(ceil(get_flonum(ac))); gonexti(); }

define_instruction(jtrunc) { double i; ckj(ac); modf(get_flonum(ac), &i); ac = hp_flonum_obj(i); gonexti(); }

define_instruction(jround) { ckj(ac); ac = hp_flonum_obj(flround(get_flonum(ac))); gonexti(); }

define_instruction(jtoi)  { ckj(ac); ac = fixnum_obj(fxflo(get_flonum(ac))); gonexti(); }

define_instruction(jldexp)  { ckj(ac); cki(sref(0)); ac = hp_flonum_obj(ldexp(get_flonum(ac), get_fixnum(spop()))); gonexti(); }

define_instruction(jmodf) {
  double di = 0.0; obj z; ckj(ac); ckz(sref(0));  
  ac = hp_flonum_obj(modf(get_flonum(ac), &di));
  z = hp_flonum_obj(di); box_ref(spop()) = z;
  gonexti(); 
}

define_instruction(jfrexp) {
  int fi = 0; ckj(ac); ckz(sref(0));
  ac = hp_flonum_obj(frexp(get_flonum(ac), &fi));
  box_ref(spop()) = fixnum_obj(fi);
  gonexti(); 
}

define_instruction(jsinh) { ckj(ac); ac = hp_flonum_obj(sinh(get_flonum(ac))); gonexti(); }

define_instruction(jcosh) { ckj(ac); ac = hp_flonum_obj(cosh(get_flonum(ac))); gonexti(); }

define_instruction(jtanh) { ckj(ac); ac = hp_flonum_obj(tanh(get_flonum(ac))); gonexti(); }

define_instruction(jlog10) { ckj(ac); ac = hp_flonum_obj(log10(get_flonum(ac))); gonexti(); }

#ifdef C99_MATH_LIB

define_instruction(jcopysign) { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(copysign(get_flonum(ac), get_flonum(spop()))); gonexti(); }

define_instruction(jsignbit) { ckj(ac); ac = fixnum_obj(!!signbit(get_flonum(ac))); gonexti(); }

define_instruction(jnextafter) { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(nextafter(get_flonum(ac), get_flonum(spop()))); gonexti(); }

define_instruction(jnormalp) { ckj(ac); ac = bool_obj(fpclassify(get_flonum(ac)) == FP_NORMAL); gonexti(); }

define_instruction(jsubnormp) { ckj(ac); ac = bool_obj(fpclassify(get_flonum(ac)) == FP_SUBNORMAL); gonexti(); }

define_instruction(jlogb) { ckj(ac); ac = hp_flonum_obj(logb(get_flonum(ac))); gonexti(); }

define_instruction(jilogb) { 
  int e; ckj(ac); e = ilogb(get_flonum(ac));
  /*[cco] for 0, an infinity, and a NaN C gives an int that need not be a fixnum */
  ac = fixnum_obj(e > FIXNUM_MAX ? FIXNUM_MAX : e < FIXNUM_MIN ? FIXNUM_MIN : e); gonexti(); 
}

define_instruction(jfma) { 
  ckj(ac); ckj(sref(0)); ckj(sref(1));  
  ac = hp_flonum_obj(fma(get_flonum(ac), get_flonum(sref(0)), get_flonum(sref(1)))); 
  sdrop(2); gonexti(); 
}

define_instruction(jfdim) { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(fdim(get_flonum(ac), get_flonum(spop()))); gonexti(); }

define_instruction(jexp2) { ckj(ac); ac = hp_flonum_obj(exp2(get_flonum(ac))); gonexti(); }

define_instruction(jexpm1) { ckj(ac); ac = hp_flonum_obj(expm1(get_flonum(ac))); gonexti(); }

define_instruction(jcbrt) { ckj(ac); ac = hp_flonum_obj(cbrt(get_flonum(ac))); gonexti(); }

define_instruction(jhypot) { ckj(ac); ckj(sref(0)); ac = hp_flonum_obj(hypot(get_flonum(ac), get_flonum(spop()))); gonexti(); }

define_instruction(jlog1p) { ckj(ac); ac = hp_flonum_obj(log1p(get_flonum(ac))); gonexti(); }

define_instruction(jlog2) { ckj(ac); ac = hp_flonum_obj(log2(get_flonum(ac))); gonexti(); }

define_instruction(jasinh) { ckj(ac); ac = hp_flonum_obj(asinh(get_flonum(ac))); gonexti(); }

define_instruction(jacosh) { ckj(ac); ac = hp_flonum_obj(acosh(get_flonum(ac))); gonexti(); }

define_instruction(jatanh) { ckj(ac); ac = hp_flonum_obj(atanh(get_flonum(ac))); gonexti(); }

define_instruction(jremquo) {
  int fi = 0; ckj(ac); ckj(sref(0)); ckz(sref(1));
  ac = hp_flonum_obj(remquo(get_flonum(ac), get_flonum(sref(0)), &fi));
  box_ref(sref(1)) = fixnum_obj(fi);
  sdrop(2); gonexti(); 
}

define_instruction(jtgamma) { ckj(ac); ac = hp_flonum_obj(tgamma(get_flonum(ac))); gonexti(); }

define_instruction(jlgamma) { ckj(ac); ac = hp_flonum_obj(lgamma(get_flonum(ac))); gonexti(); }

define_instruction(jerf) { ckj(ac); ac = hp_flonum_obj(erf(get_flonum(ac))); gonexti(); }

define_instruction(jerfc) { ckj(ac); ac = hp_flonum_obj(erfc(get_flonum(ac))); gonexti(); }

#endif

#ifdef XSI_MATH_LIB

define_instruction(jjn) { cki(ac); ckj(sref(0)); ac = hp_flonum_obj(jn(get_fixnum(ac), get_flonum(spop()))); gonexti(); }

define_instruction(jyn) { cki(ac); ckj(sref(0)); ac = hp_flonum_obj(yn(get_fixnum(ac), get_flonum(spop()))); gonexti(); }

#endif

/* generic math instructions */
#ifndef OPT_TOWER 
/* fixnum/flonum versions */

define_instruction(nump) {
  ac = bool_obj(is_fixnum(ac) || is_flonum(ac));
  gonexti(); 
}

define_instruction(realp) {
  ac = bool_obj(is_fixnum(ac) || is_flonum(ac));
  gonexti(); 
}

define_instruction(ratp) {
  if (likely(is_fixnum(ac))) {
    ac = bool_obj(1);
  } else if (likely(is_flonum(ac))) {
    double f = get_flonum(ac);
    ac = bool_obj(f > -HUGE_VAL && f < HUGE_VAL);
  } else {
    ac = bool_obj(0);
  }
  gonexti(); 
}

define_instruction(intp) {
  if (likely(is_fixnum(ac))) {
    ac = bool_obj(1);
  } else { /* accepts any object! */
    ac = bool_obj(is_flonum(ac) && flisint(get_flonum(ac)));
  }
  gonexti(); 
}

define_instruction(exip) {
  if (likely(is_fixnum(ac))) {
    ac = bool_obj(1);
  } else if (likely(is_flonum(ac))) {
    ac = bool_obj(0);
  } else failactype("number");
  gonexti(); 
}

define_instruction(nanp) {
  if (unlikely(is_fixnum(ac))) {
    ac = bool_obj(0);
  } else if (likely(is_flonum(ac))) {
    double f = get_flonum(ac);
    ac = bool_obj(f != f);
  } else failactype("number");
  gonexti(); 
}

define_instruction(finp) {
  if (unlikely(is_fixnum(ac))) {
    ac = bool_obj(1);
  } else if (likely(is_flonum(ac))) {
    double f = get_flonum(ac);
    ac = bool_obj(f > -HUGE_VAL && f < HUGE_VAL);
  } else failactype("number");
  gonexti(); 
}

define_instruction(infp) {
  if (unlikely(is_fixnum(ac))) {
    ac = bool_obj(0);
  } else if (likely(is_flonum(ac))) {
    double f = get_flonum(ac);
    ac = bool_obj(f <= -HUGE_VAL || f >= HUGE_VAL);
  } else failactype("number");
  gonexti(); 
}

define_instruction(zerop) {
  obj x = ac;
  if (likely(is_fixnum(x))) {
    ac = bool_obj(x == fixnum_obj(0));
  } else if (likely(is_flonum(x))) {
    ac = bool_obj(get_flonum(x) == 0.0);
  } else failactype("number");
  gonexti();
}

define_instruction(posp) {
  if (likely(is_fixnum(ac))) ac = bool_obj(get_fixnum(ac) > 0);
  else if (likely(is_flonum(ac))) ac = bool_obj(get_flonum(ac) > 0.0);
  else failactype("number");
  gonexti(); 
}

define_instruction(negp) {
  if (likely(is_fixnum(ac))) ac = bool_obj(get_fixnum(ac) < 0);
  else if (likely(is_flonum(ac))) ac = bool_obj(get_flonum(ac) < 0.0);
  else failactype("number");
  gonexti(); 
}

define_instruction(evnp) {
  if (likely(is_fixnum(ac))) {
    ac = bool_obj((get_fixnum(ac) & 1) == 0);
  } else if (likely(is_flonum(ac))) {
    double f = get_flonum(ac);
    ac = bool_obj(flisint(f) && fmod(f, 2.0) == 0.0);
  } else failactype("number");
  gonexti(); 
}

define_instruction(oddp) {
  if (likely(is_fixnum(ac))) {
    ac = bool_obj((get_fixnum(ac) & 1) != 0);
  } else if (likely(is_flonum(ac))) {
    double f = get_flonum(ac);
    ac = bool_obj(flisint(f) && fmod(f, 2.0) != 0.0);
  } else failactype("number");
  gonexti(); 
}

define_instruction(add) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    long lx = get_fixnum(x), ly = get_fixnum(y);   
    int64_t llz = (int64_t)lx + (int64_t)ly;
    if (likely(llz >= FIXNUM_MIN && llz <= FIXNUM_MAX)) ac = fixnum_obj((long)llz);
    else ac = hp_flonum_obj((double)lx + (double)ly);
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = hp_flonum_obj(dx + dy);
  }
  gonexti(); 
}

define_instruction(sub) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    long lx = get_fixnum(x), ly = get_fixnum(y);   
    int64_t llz = (int64_t)lx - (int64_t)ly;
    if (likely(llz >= FIXNUM_MIN && llz <= FIXNUM_MAX)) ac = fixnum_obj((long)llz);
    else ac = hp_flonum_obj((double)lx - (double)ly);
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = hp_flonum_obj(dx - dy);
  }
  gonexti(); 
}

define_instruction(mul) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    long lx = get_fixnum(x), ly = get_fixnum(y);   
    int64_t llz = (int64_t)lx * (int64_t)ly;
    if (likely(llz >= FIXNUM_MIN && llz <= FIXNUM_MAX)) ac = fixnum_obj((long)llz);
    else ac = hp_flonum_obj((double)lx * (double)ly);
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = hp_flonum_obj(dx * dy);
  }
  gonexti(); 
}

define_instruction(div) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    long lx, ly; int64_t llz, llr;
    if (unlikely(y == fixnum_obj(0))) fail("division by zero");
    lx = get_fixnum(x), ly = get_fixnum(y);   
    llz = (int64_t)lx / (int64_t)ly, llr = (int64_t)lx % (int64_t)ly;
    if (likely(!llr && llz >= FIXNUM_MIN && llz <= FIXNUM_MAX)) ac = fixnum_obj((long)llz);
    else ac = hp_flonum_obj((double)lx / (double)ly);
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = hp_flonum_obj(dx / dy);
  }
  gonexti(); 
}

define_instruction(quo) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    if (unlikely(y == fixnum_obj(0))) fail("division by zero");
    /* FIXNUM_MIN/-1 is the one quotient that is not a fixnum: notes.md [11] */
    if (unlikely(x == fixnum_obj(FIXNUM_MIN) && y == fixnum_obj(-1)))
      ac = hp_flonum_obj(-(double)FIXNUM_MIN);
    else ac = fixnum_obj(fxquo(get_fixnum(x), get_fixnum(y)));
  } else {
    double dx, dy, dz;
    if (likely(is_flonum(x) && flisint(dx = get_flonum(x)))) /* ok */;
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "integer");
    if (likely(is_flonum(y) && flisint(dy = get_flonum(y)))) /* ok */;
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "integer");
    modf(dx / dy,  &dz);
    ac = hp_flonum_obj(dz);
  }
  gonexti(); 
}

define_instruction(rem) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    if (unlikely(y == fixnum_obj(0))) fail("division by zero");
    ac = fixnum_obj(fxrem(get_fixnum(x), get_fixnum(y)));
  } else {
    double dx, dy, dz;
    if (likely(is_flonum(x) && flisint(dx = get_flonum(x)))) /* ok */;
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "integer");
    if (likely(is_flonum(y) && flisint(dy = get_flonum(y)))) /* ok */;
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "integer");
    dz = fmod(dx, dy);
    /* keep zero positive: (remainder -10.0 2.0) => 0.0, not -0.0 */
    ac = hp_flonum_obj((dz == 0.0) ? 0.0 : dz);
  }
  gonexti(); 
}

define_instruction(mqu) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    if (unlikely(y == fixnum_obj(0))) fail("division by zero");
    if (unlikely(x == fixnum_obj(FIXNUM_MIN) && y == fixnum_obj(-1)))
      ac = hp_flonum_obj(-(double)FIXNUM_MIN);
    else ac = fixnum_obj(fxmqu(get_fixnum(x), get_fixnum(y)));
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = hp_flonum_obj(flmqu(dx, dy));
  }
  gonexti(); 
}

define_instruction(mlo) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    if (unlikely(y == fixnum_obj(0))) fail("division by zero");
    ac = fixnum_obj(fxmlo(get_fixnum(x), get_fixnum(y)));
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = hp_flonum_obj(flmlo(dx, dy));
  }
  gonexti(); 
}

define_instruction(lt) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    ac = bool_obj(get_fixnum(x) < get_fixnum(y));
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = bool_obj(dx < dy);
  }
  gonexti(); 
}

define_instruction(gt) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    ac = bool_obj(get_fixnum(x) > get_fixnum(y));
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = bool_obj(dx > dy);
  }
  gonexti(); 
}

define_instruction(le) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    ac = bool_obj(get_fixnum(x) <= get_fixnum(y));
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = bool_obj(dx <= dy);
  }
  gonexti(); 
}

define_instruction(ge) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    ac = bool_obj(get_fixnum(x) >= get_fixnum(y));
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = bool_obj(dx >= dy);
  }
  gonexti(); 
}

define_instruction(eq) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    ac = bool_obj(x == y);
  } else if (is_flonum(x) || is_flonum(y)) {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = bool_obj(dx == dy);
  } else failtype(is_fixnum(x) ? y : x, "number");
  gonexti(); 
}

define_instruction(ne) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    ac = bool_obj(x != y);
  } else if (is_flonum(x) || is_flonum(y)) {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = bool_obj(dx != dy);
  } else failtype(is_fixnum(x) ? y : x, "number");
  gonexti(); 
}

define_instruction(min) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    ac = (get_fixnum(x) <= get_fixnum(y)) ? x : y;
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = hp_flonum_obj(ieee_fminimum(dx, dy));
  }
  gonexti(); 
}

define_instruction(max) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    ac = (get_fixnum(x) > get_fixnum(y)) ? x : y;
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = hp_flonum_obj(ieee_fmaximum(dx, dy));
  }
  gonexti(); 
}

define_instruction(neg) {
  if (likely(is_fixnum(ac))) {
    long lx = get_fixnum(ac);
    /* -FIXNUM_MIN is not a fixnum: notes.md [11] */
    if (likely(lx != FIXNUM_MIN)) ac = fixnum_obj(-lx);
    else ac = hp_flonum_obj(-(double)lx);
  } else if (likely(is_flonum(ac))) {
    ac = hp_flonum_obj(-get_flonum(ac));
  } else failactype("number");
  gonexti(); 
}

define_instruction(abs) {
  if (likely(is_fixnum(ac))) {
    long lx = get_fixnum(ac);
    if (likely(lx != FIXNUM_MIN)) ac = fixnum_obj(fxabs(lx));
    else ac = hp_flonum_obj(-(double)lx);
  } else if (likely(is_flonum(ac))) {
    ac = hp_flonum_obj(fabs(get_flonum(ac)));
  } else failactype("number");
  gonexti(); 
}

define_instruction(gcd) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    long lx = get_fixnum(x), ly = get_fixnum(y);
    long g = fxgcd(lx, ly); /* in long: labs(FIXNUM_MIN) fits; notes.md [34] */
    if (likely(g <= FIXNUM_MAX)) ac = fixnum_obj(g);
    else ac = hp_flonum_obj((double)g);
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = hp_flonum_obj(flgcd(dx, dy));
  }
  gonexti(); 
}

define_instruction(pow) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    /* if fxpow fails or overflows, it returns 0 */
    long fx = get_fixnum(x), fy = get_fixnum(y), fz;
    if (unlikely(fx == 0 && fy < 0)) fail("division by zero");
    fz = ((fx | fy)) ? fxpow(fx, fy) : 1; /* 0^0 == 1! */
    ac = (!fz && fx) ? hp_flonum_obj(pow((double)fx, (double)fy)) : fixnum_obj(fz);
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = hp_flonum_obj(pow(dx, dy));
  }
  gonexti(); 
}

define_instruction(sqrt) {
  if (likely(is_flonum(ac))) {
    ac = hp_flonum_obj(sqrt(get_flonum(ac)));
  } else if (likely(is_fixnum(ac))) {
    long x = get_fixnum(ac), y;
    if (x < 0) ac = hp_flonum_obj((HUGE_VAL - HUGE_VAL));   
    else if (y = fxsqrt(x), y*y == x) ac = fixnum_obj(y);
    else ac = hp_flonum_obj(sqrt((double)x));
  } else failactype("number");
  gonexti(); 
}

define_instruction(exp) {
  double x;
  if (unlikely(is_fixnum(ac))) x = (double)get_fixnum(ac);
  else if (likely(is_flonum(ac))) x = get_flonum(ac);
  else failactype("number");
  ac = hp_flonum_obj(exp(x));
  gonexti(); 
}

define_instruction(log) {
  double x; obj y = spop();
  if (unlikely(is_fixnum(ac))) x = (double)get_fixnum(ac);
  else if (likely(is_flonum(ac))) x = get_flonum(ac);
  else failactype("number");
  if (likely(!y)) {
    ac = hp_flonum_obj(log(x));
  } else if (likely(y == fixnum_obj(10))) {
    ac = hp_flonum_obj(log10(x));
  } else {
    double b; 
    if (unlikely(is_fixnum(y))) b = (double)get_fixnum(y);
    else if (likely(is_flonum(y))) b = get_flonum(y);
    else failtype(y, "number");
    if (likely(b == 10.0)) ac = hp_flonum_obj(log10(x));
    else ac = hp_flonum_obj(log(x)/log(b));
  }
  gonexti(); 
}

define_instruction(sin) {
  double x;
  if (unlikely(is_fixnum(ac))) {
    x = (double)get_fixnum(ac);
  } else if (likely(is_flonum(ac))) {
    x = get_flonum(ac);
  } else failactype("number");
  ac = hp_flonum_obj(sin(x));
  gonexti(); 
}

define_instruction(cos) {
  double x;
  if (unlikely(is_fixnum(ac))) {
    x = (double)get_fixnum(ac);
  } else if (likely(is_flonum(ac))) {
    x = get_flonum(ac);
  } else failactype("number");
  ac = hp_flonum_obj(cos(x));
  gonexti(); 
}

define_instruction(tan) {
  double x;
  if (unlikely(is_fixnum(ac))) {
    x = (double)get_fixnum(ac);
  } else if (likely(is_flonum(ac))) {
    x = get_flonum(ac);
  } else failactype("number");
  ac = hp_flonum_obj(tan(x));
  gonexti(); 
}

define_instruction(asin) {
  double x;
  if (unlikely(is_fixnum(ac))) {
    x = (double)get_fixnum(ac);
  } else if (likely(is_flonum(ac))) {
    x = get_flonum(ac);
  } else failactype("number");
  ac = hp_flonum_obj(asin(x));
  gonexti(); 
}

define_instruction(acos) {
  double x;
  if (unlikely(is_fixnum(ac))) {
    x = (double)get_fixnum(ac);
  } else if (likely(is_flonum(ac))) {
    x = get_flonum(ac);
  } else failactype("number");
  ac = hp_flonum_obj(acos(x));
  gonexti(); 
}

define_instruction(atan) {
  double x; obj y = spop();
  if (unlikely(is_fixnum(ac))) x = (double)get_fixnum(ac);
  else if (likely(is_flonum(ac))) x = get_flonum(ac);
  else failactype("number");
  if (likely(!y)) {
    ac = hp_flonum_obj(atan(x));
  } else {
    double b; 
    if (unlikely(is_fixnum(y))) b = (double)get_fixnum(y);
    else if (likely(is_flonum(y))) b = get_flonum(y);
    else failtype(y, "number");
    ac = hp_flonum_obj(atan2(x, b));
  }
  gonexti(); 
}

define_instruction(floor) {
  if (likely(is_flonum(ac))) {
    ac = hp_flonum_obj(floor(get_flonum(ac)));
  } else if (unlikely(!is_fixnum(ac))) {
    failactype("number");
  }
  gonexti(); 
}

define_instruction(ceil) {
  if (likely(is_flonum(ac))) {
    ac = hp_flonum_obj(ceil(get_flonum(ac)));
  } else if (unlikely(!is_fixnum(ac))) {
    failactype("number");
  }
  gonexti(); 
}

define_instruction(trunc) {
  if (likely(is_flonum(ac))) {
    double x = get_flonum(ac);
    double i; modf(x,  &i);
    ac = hp_flonum_obj(i);
  } else if (unlikely(!is_fixnum(ac))) {
    failactype("number");
  }
  gonexti(); 
}

define_instruction(round) {
  if (likely(is_flonum(ac))) {
    ac = hp_flonum_obj(flround(get_flonum(ac)));
  } else if (unlikely(!is_fixnum(ac))) {
    failactype("number");
  }
  gonexti(); 
}

define_instruction(ntoex) {
  if (likely(is_flonum(ac))) {
    double d = get_flonum(ac); long l;
    if (flisint(d) && (l = fxflo(d)) >= FIXNUM_MIN && l <= FIXNUM_MAX) ac = fixnum_obj(l);
    else failactype("flonum integer in fixnum range");  
  } else if (likely(is_fixnum(ac))) /* keep ac as-is */ ;
  else failactype("number");
  gonexti(); 
}

define_instruction(ntoin) {
  if (likely(is_fixnum(ac))) ac = hp_flonum_obj((flonum_t)get_fixnum(ac));
  else if (likely(is_flonum(ac))) /* keep ac as-is */ ;
  else failactype("number");
  gonexti(); 
}

/* trivial definitions in standard build */
define_instruction(exnp) { ckn(ac); ac = bool_obj(is_fixnum(ac)); gonexti(); }
define_instruction(innp) { ckn(ac); ac = bool_obj(is_flonum(ac)); gonexti(); }

/* stubs in standard build */
define_instruction(bigp) { ac = bool_obj(0); gonexti(); }
define_instruction(ranp) { ac = bool_obj(0); gonexti(); }
define_instruction(conp) { ac = bool_obj(0); gonexti(); }
define_instruction(renp) { ac = bool_obj(0); gonexti(); }

/* trivial definitions in standard build */
/*[cco] a finite flonum is n/2^k: double it until it is an integer; */
/* an infinity and a NaN are returned as they are, as the tower does */
define_instruction(numer) { 
  if (likely(is_flonum(ac))) {
    double x = get_flonum(ac);
    if (x == x && fabs(x) < HUGE_VAL) while (x != floor(x)) x *= 2.0;
    ac = hp_flonum_obj(x);
  } else if (unlikely(!is_fixnum(ac))) failactype("number");
  gonexti(); 
}
define_instruction(denom) { 
  if (likely(is_flonum(ac))) {
    double x = get_flonum(ac), d = 1.0;
    if (!(x == x && fabs(x) < HUGE_VAL)) d = x;
    else while (x != floor(x)) x *= 2.0, d *= 2.0;
    ac = hp_flonum_obj(d);
  } else if (unlikely(!is_fixnum(ac))) failactype("number");
  else ac = fixnum_obj(1);
  gonexti(); 
}
define_instruction(rpart) { ckn(ac); gonexti(); }
define_instruction(ipart) { ckn(ac); ac = fixnum_obj(0); gonexti(); }

define_instruction(magn) { 
  goi(abs); 
}
define_instruction(angl) {
  int isneg = 0; 
  if (likely(is_fixnum(ac))) isneg = (get_fixnum(ac) < 0);
  else if (likely(is_flonum(ac))) isneg = (get_flonum(ac) < 0.0);
  else failactype("number");
  ac = isneg ? hp_flonum_obj(M_PI) : fixnum_obj(0);
  gonexti(); 
}

define_instruction(mkrec) {
  obj i = spop();
  ckn(ac);
  if (!is_fixnum(i) || get_fixnum(i) != 0) 
    fail("result cannot be represented as a Skint number");
  gonexti();
}
define_instruction(mkpol) {
  obj a = spop();
  ckn(ac);
  if (!is_fixnum(a) || get_fixnum(a) != 0)
    fail("result cannot be represented as a Skint number");
  gonexti();
}

/* fixnum redirects in standard build */
define_instruction(gsqrt) { goi(isqrt); }
define_instruction(gnot) { goi(inot); }
define_instruction(gand) { goi(iand); }
define_instruction(gior) { goi(iior); }
define_instruction(gxor) { goi(ixor); }

define_instruction(gash) {
  long ix, iy, iz; 
  obj x = ac, y = spop(); cki(x); cki(y);
  ix = get_fixnum(x); iy = get_fixnum(y);
  if (iy < 0) { 
    if (-iy >= FIXNUM_WIDTH) iz = (ix >= 0 ? 0 : -1);
    else iz = fxasr(ix, -iy);
  } else {
    iz = (ix == 0 || iy < FIXNUM_WIDTH) ? fxasl(ix, iy) : FIXNUM_MAX+1;
    if (iz < FIXNUM_MIN || iz > FIXNUM_MAX || fxasr(iz, iy) != ix) {
      ac = hp_flonum_obj((double)ix * pow(2.0, (double)iy));
      gonexti();
    }
  }
  ac = fixnum_obj(iz);
  gonexti();
}

define_instruction(glen) { goi(ilen); }
define_instruction(gbtc) { goi(ibtc); }

/* generic number <-> string conversions */

define_instruction(intos) {
  char buffer[DN_MAX_BUFSIZE], *s; 
  double x; int radix, mode = 0, prc = -1;
  obj n = ac, y = spop(), m = spop(), p = spop(); 
  ckj(n); ckk(y); x = get_flonum(n); 
  radix = get_fixnum(y);
  if (m != bool_obj(0)) { ckc(m); mode = get_char(m); }
  if (p != bool_obj(0)) { ckk(p); prc = get_fixnum(p); if (prc < 0) prc = -1; }
  s = dntostr(buffer, DN_MAX_BUFSIZE, x, radix, mode, prc);
  if (s == NULL) failtype(y, "valid radix for inexact number");
  ac = hp_string_obj(newsdata(s));
  gonexti();
}

define_instruction(ntos) {
  if (is_fixnum(ac)) {
    goi(itos);
  } else if (is_flonum(ac)) {
    obj y = spop();
    spush(bool_obj(0));
    spush(char_obj('g'));
    spush(y);
    goi(intos);
  } else {
    failtype(ac, "number");
  }
}

define_instruction(ston) {
  const char *s; int radix; fatnum4_t f4;
  obj x = ac, y = spop(); cks(x); ckk(y);
  s = string_chars(x); radix = get_fixnum(y);
  if (radix < 2 || radix > 10 + 'z' - 'a') failtype(y, "valid radix");
  if (string_has_nul(x)) s = ""; /* no number has a null in it, and strtonum4 would stop there */
  switch (strtonum4(&f4, s, NULL, radix)) {
    case NUMT_FIX: ac = fixnum_obj(f4.p[0].fix); break;
    case NUMT_FLO: ac = hp_flonum_obj(f4.p[0].flo); break;
    /* no big/fat numbers here */
    /* a string that is not a number is a #f result, not an error: clear the
     * EDOM the parser leaves behind, as the tower build does */
    default : ac = bool_obj(0); errno = 0; break;
  }
  gonexti();
}

define_instruction(pushsub) {
  obj x = ac, y = spop();
  if (likely(are_fixnums(x, y))) {
    long lx = get_fixnum(x), ly = get_fixnum(y);   
    int64_t llz = (int64_t)lx - (int64_t)ly;
    if (likely(llz >= FIXNUM_MIN && llz <= FIXNUM_MAX)) ac = fixnum_obj((long)llz);
    else ac = hp_flonum_obj((double)lx - (double)ly);
  } else {
    double dx, dy;
    if (likely(is_flonum(x))) dx = get_flonum(x);
    else if (likely(is_fixnum(x))) dx = (double)get_fixnum(x);
    else failtype(x, "number");
    if (likely(is_flonum(y))) dy = get_flonum(y);
    else if (likely(is_fixnum(y))) dy = (double)get_fixnum(y);
    else failtype(y, "number");
    ac = hp_flonum_obj(dx - dy);
  }
  spush(ac);
  gonexti(); 
}

#else
#include "opt/i_tower.c"
#endif

/* pair/list instructions */

define_instruction(lcat) {
  obj t, l, *p, *d; int c;
  for (l = ac, c = 0; is_pair(l); l = pair_cdr(l)) ++c;
  hp_reserve(pair_bsz()*c);
  p = --sp; t = *p; /* pop & take addr */
  for (l = ac; is_pair(l); l = pair_cdr(l)) {
    *--hp = t; d = hp; *--hp = pair_car(l);
    *p = hend_pair(); p = d;
  }
  ac = *sp;
  gonexti(); 
}

define_instruction(lcpy) {
  obj t, l, *p, *d; int c;
  for (l = ac, c = 0; is_pair(l); l = pair_cdr(l)) ++c;
  spush(l); /* [cco] the reserve may move it */
  hp_reserve(pair_bsz()*c);
  p = --sp; t = *p; /* tail of last pair */
  for (l = ac; is_pair(l); l = pair_cdr(l)) {
    *--hp = t; d = hp; *--hp = pair_car(l);
    *p = hend_pair(); p = d;
  }
  ac = *sp;
  gonexti(); 
}

define_instruction(ccmp) {
  obj x = ac, y = spop(); int cmp; ckc(x); ckc(y);
  cmp = get_char(x) - get_char(y);
  ac = fixnum_obj(cmp);
  gonexti(); 
}

define_instruction(ceq) {
  obj x = ac, y = spop(); ckc(x); ckc(y);
  ac = bool_obj(get_char(x) == get_char(y));
  gonexti(); 
}

define_instruction(clt) {
  obj x = ac, y = spop(); ckc(x); ckc(y);
  ac = bool_obj(get_char(x) < get_char(y));
  gonexti(); 
}

define_instruction(cgt) {
  obj x = ac, y = spop(); ckc(x); ckc(y);
  ac = bool_obj(get_char(x) > get_char(y));
  gonexti(); 
}

define_instruction(cle) {
  obj x = ac, y = spop(); ckc(x); ckc(y);
  ac = bool_obj(get_char(x) <= get_char(y));
  gonexti(); 
}

define_instruction(cge) {
  obj x = ac, y = spop(); ckc(x); ckc(y);
  ac = bool_obj(get_char(x) >= get_char(y));
  gonexti(); 
}

define_instruction(cicmp) {
  obj x = ac, y = spop(); int cmp; ckc(x); ckc(y);
  cmp = utofold(get_char(x)) - utofold(get_char(y));
  ac = fixnum_obj(cmp);
  gonexti(); 
}

define_instruction(cieq) {
  obj x = ac, y = spop(); ckc(x); ckc(y);
  ac = bool_obj(utofold(get_char(x)) == utofold(get_char(y)));
  gonexti(); 
}

define_instruction(cilt) {
  obj x = ac, y = spop(); ckc(x); ckc(y);
  ac = bool_obj(utofold(get_char(x)) < utofold(get_char(y)));
  gonexti(); 
}

define_instruction(cigt) {
  obj x = ac, y = spop(); ckc(x); ckc(y);
  ac = bool_obj(utofold(get_char(x)) > utofold(get_char(y)));
  gonexti(); 
}

define_instruction(cile) {
  obj x = ac, y = spop(); ckc(x); ckc(y);
  ac = bool_obj(utofold(get_char(x)) <= utofold(get_char(y)));
  gonexti(); 
}

define_instruction(cige) {
  obj x = ac, y = spop(); ckc(x); ckc(y);
  ac = bool_obj(utofold(get_char(x)) >= utofold(get_char(y)));
  gonexti(); 
}

define_instruction(cwsp) {
  ckc(ac);
  ac = bool_obj(uisspace(get_char(ac)));
  gonexti(); 
}

define_instruction(clcp) {
  ckc(ac);
  ac = bool_obj(uislower(get_char(ac)));
  gonexti(); 
}

define_instruction(cucp) {
  ckc(ac);
  ac = bool_obj(uisupper(get_char(ac)));
  gonexti(); 
}

define_instruction(calp) {
  ckc(ac);
  ac = bool_obj(uisalpha(get_char(ac)));
  gonexti(); 
}

define_instruction(cnup) {
  ckc(ac);
  ac = bool_obj(uisdigit(get_char(ac)));
  gonexti(); 
}

define_instruction(cupc) {
  ckc(ac);
  ac = char_obj(utoupper(get_char(ac)));
  gonexti(); 
}

define_instruction(cdnc) {
  ckc(ac);
  ac = char_obj(utolower(get_char(ac)));
  gonexti(); 
}

define_instruction(cflc) {
  ckc(ac);
  ac = char_obj(utofold(get_char(ac)));
  gonexti(); 
}

define_instruction(cdgv) {
  int ch; ckc(ac);
  ch = get_char(ac);
  if (likely(uisdigit(ch))) ac = fixnum_obj(udigitval(ch));  
  else ac = bool_obj(0);
  gonexti(); 
}


define_instruction(scmp) {
  obj x = ac, y = spop(); int cmp; cks(x); cks(y);
  cmp = sdatacmp(string_data(x), string_data(y));
  ac = fixnum_obj(cmp);
  gonexti(); 
}

define_instruction(seq) {
  obj x = ac, y = spop(); cks(x); cks(y);
  ac = bool_obj(sdatacmp(string_data(x), string_data(y)) == 0);
  gonexti(); 
}

define_instruction(slt) {
  obj x = ac, y = spop(); cks(x); cks(y);
  ac = bool_obj(sdatacmp(string_data(x), string_data(y)) < 0);
  gonexti(); 
}

define_instruction(sgt) {
  obj x = ac, y = spop(); cks(x); cks(y);
  ac = bool_obj(sdatacmp(string_data(x), string_data(y)) > 0);
  gonexti(); 
}

define_instruction(sle) {
  obj x = ac, y = spop(); cks(x); cks(y);
  ac = bool_obj(sdatacmp(string_data(x), string_data(y)) <= 0);
  gonexti(); 
}

define_instruction(sge) {
  obj x = ac, y = spop(); cks(x); cks(y);
  ac = bool_obj(sdatacmp(string_data(x), string_data(y)) >= 0);
  gonexti(); 
}

define_instruction(sicmp) {
  obj x = ac, y = spop(); int cmp; cks(x); cks(y);
  cmp = sdatacmp_ci(string_data(x), string_data(y));
  ac = fixnum_obj(cmp);
  gonexti(); 
}

define_instruction(sieq) {
  obj x = ac, y = spop(); cks(x); cks(y);
  ac = bool_obj(sdatacmp_ci(string_data(x), string_data(y)) == 0);
  gonexti(); 
}

define_instruction(silt) {
  obj x = ac, y = spop(); cks(x); cks(y);
  ac = bool_obj(sdatacmp_ci(string_data(x), string_data(y)) < 0);
  gonexti(); 
}

define_instruction(sigt) {
  obj x = ac, y = spop(); cks(x); cks(y);
  ac = bool_obj(sdatacmp_ci(string_data(x), string_data(y)) > 0);
  gonexti(); 
}

define_instruction(sile) {
  obj x = ac, y = spop(); cks(x); cks(y);
  ac = bool_obj(sdatacmp_ci(string_data(x), string_data(y)) <= 0);
  gonexti(); 
}

define_instruction(sige) {
  obj x = ac, y = spop(); cks(x); cks(y);
  ac = bool_obj(sdatacmp_ci(string_data(x), string_data(y)) >= 0);
  gonexti(); 
}


define_instruction(symp) {
  ac = bool_obj(is_symbol(ac));
  gonexti();
}

define_instruction(boolp) {
  ac = bool_obj(is_bool(ac));
  gonexti();
}

define_instruction(boxp) {
  ac = bool_obj(is_box(ac));
  gonexti();
}

define_instruction(shebangp) {
  ac = bool_obj(is_shebang(ac));
  gonexti();
}

define_instruction(ytosb) {
  cky(ac);  
  ac = shebang_obj(get_symbol(ac));
  gonexti();
}

define_instruction(sbtoy) {
  cksb(ac);  
  ac = symbol_obj(get_shebang(ac));
  gonexti();
}


define_instruction(funp) {
  ac = bool_obj(is_procedure(ac));
  gonexti();
}

define_instruction(voidp) {
  ac = bool_obj(is_void(ac));
  gonexti();
}

define_instruction(void) {
  ac = void_obj();
  gonexti();
}

define_instruction(pp) {
  int mask, spt; cxtype_port_t *vt; obj m = spop(); 
  ckk(m); mask = get_fixnum(m); vt = portvt(ac);
  if (!vt) ac = bool_obj(0);
  else {
    /* [cco] a closed port answers for what it was: cip/cop left its flags in the data cell */
    if (vt == (cxtype_port_t *)IPORT_CLOSED_NTAG ||
        vt == (cxtype_port_t *)OPORT_CLOSED_NTAG)
      spt = (int)(uintptr_t)objptr_from_obj(ac)[0];
    else spt = (int)vt->spt;
    ac = fixnum_obj(spt & mask);
  }
  gonexti();
}

define_instruction(ipp) {
  ac = bool_obj(is_iport(ac));
  gonexti();
}

define_instruction(opp) {
  ac = bool_obj(is_oport(ac));
  gonexti();
}

define_instruction(ttyp) {
  extern int is_tty_port(obj o); /* n.c */
#ifdef OPT_ENHTTY /* + tty */
  int res = is_tty_port(ac);
  if (res == 'a') ac = symbol_obj(internsym("ansi"));
  else ac = bool_obj(!!res);
#else
  ac = bool_obj(is_tty_port(ac));
#endif
  gonexti();
}

define_instruction(cin) {
  ac = cx_current_input;
  assert(is_iport(ac));
  gonexti();
}

define_instruction(cout) {
  ac = cx_current_output;
  assert(is_oport(ac));
  gonexti();
}

define_instruction(cerr) {
  ac = cx_current_error;
  assert(is_oport(ac));
  gonexti();
}

define_instruction(setcin) {
  ckr(ac);
  cx_current_input = ac;
  gonexti();
}

define_instruction(setcout) {
  ckw(ac);
  cx_current_output = ac;
  gonexti();
}

define_instruction(setcerr) {
  ckw(ac);
  cx_current_error = ac;
  gonexti();
}

/* The procedure the vm hands a failure to, kept in a rooted global so the
 * failure path can reach it without a store lookup. #f until the scheme
 * prelude installs one, and #f again is how a handler is taken away. */
define_instruction(cfh) {
  ac = cx_failure_handler;
  gonexti();
}

define_instruction(setcfh) {
  if (ac != bool_obj(0)) ckx(ac);
  in_failure_handler = 0;
  cx_failure_handler = ac;
  ac = void_obj();
  gonexti();
}

define_instruction(sip) {
#ifdef OPT_ENHTTY /* + tty */
  extern int is_tty(FILE *fp); /* n.c */
  if (is_tty(stdin) && is_tty(stdout)) ac = hp_iport_tty_obj(); else
#endif
  ac = hp_iport_file_obj(stdin, internsym("-"));
  gonexti();
}

define_instruction(sop) {
#ifdef OPT_ENHTTY /* + tty */
  extern int is_tty(FILE *fp); /* n.c */
  if (is_tty(stdout)) ac = hp_oport_tty_obj(); else
#endif
  ac = hp_oport_file_obj(stdout);
  gonexti();
}

define_instruction(sep) {
#ifdef OPT_ENHTTY /* + tty */
  extern int is_tty(FILE *fp); /* n.c */
  if (is_tty(stderr)) ac = hp_oport_tty_obj(); else
#endif
  ac = hp_oport_file_obj(stderr);
  gonexti();
}

define_instruction(ipop) {
  cxtype_iport_t *vt; ckr(ac); 
  vt = iportvt(ac); assert(vt);
  ac = bool_obj(vt != (cxtype_iport_t *)IPORT_CLOSED_NTAG);
  gonexti();
}

define_instruction(opop) {
  cxtype_oport_t *vt; ckw(ac); 
  vt = oportvt(ac); assert(vt);
  ac = bool_obj(vt != (cxtype_oport_t *)OPORT_CLOSED_NTAG);
  gonexti();
}

define_instruction(oif) {
  FILE *fp; const char *fn; cks(ac);
  fn = string_chars(ac); fp = ufopen(fn, "r");
  ac = (fp == NULL) ? bool_obj(0) : hp_iport_file_obj(fp, internsym(fn));
  gonexti();
}

define_instruction(oof) {
  FILE *fp; cks(ac);
  fp = ufopen(string_chars(ac), "w");
  ac = (fp == NULL) ? bool_obj(0) : hp_oport_file_obj(fp);
  gonexti();
}

define_instruction(obif) {
  FILE *fp; cks(ac);
  fp = ufopen(string_chars(ac), "rb");
  ac = (fp == NULL) ? bool_obj(0) : hp_iport_bytefile_obj(fp);
  gonexti();
}

define_instruction(obof) {
  FILE *fp; cks(ac);
  fp = ufopen(string_chars(ac), "wb");
  ac = (fp == NULL) ? bool_obj(0) : hp_oport_bytefile_obj(fp);
  gonexti();
}

define_instruction(ois) {
  int *d; cks(ac);
  d = dupsdata(string_data(ac));
  ac = hp_iport_string_obj(sialloc(sdatachars(d), sdatacspan(d), d));
  gonexti();
}

define_instruction(oos) {
  ac = hp_oport_string_obj(newcb());
  gonexti();
}

define_instruction(oib) {
  int *d; unsigned char *p, *e; ckb(ac);
  d = dupbytevector(bytevector_data(ac));
  p = bvdatabytes(d), e = p + *d;
  ac = hp_iport_bytevector_obj(bvialloc(p, e, d));
  gonexti();
}

define_instruction(oob) {
  ac = hp_oport_bytevector_obj(bvoalloc());
  gonexti();
}

define_instruction(cip) {
  cxtype_iport_t *vt; ckr(ac);
  vt = iportvt(ac); assert(vt);
  vt->free(iportdata(ac));
  /* [cco] keep the flags in the freed payload's cell; guarded, since closing twice must
   * not save the sentinel's own over them (R7RS 6.13.1) -- notes.md [31] */
  if (vt != (cxtype_iport_t *)IPORT_CLOSED_NTAG)
    objptr_from_obj(ac)[0] = (obj)(uintptr_t)vt->spt;
  objptr_from_obj(ac)[-1] = (obj)IPORT_CLOSED_NTAG;
  gonexti();
}

define_instruction(cop) {
  cxtype_oport_t *vt; ckw(ac);
  vt = oportvt(ac); assert(vt);
  vt->free(oportdata(ac));
  /* [cco] the flags are kept in the vacated data cell; see cip above */
  if (vt != (cxtype_oport_t *)OPORT_CLOSED_NTAG)
    objptr_from_obj(ac)[0] = (obj)(uintptr_t)vt->spt;
  objptr_from_obj(ac)[-1] = (obj)OPORT_CLOSED_NTAG;
  gonexti();
}

define_instruction(fip) {
  ckr(ac);
  iportclear(ac);
  ac = void_obj();
  gonexti();
}

define_instruction(fop) {
  ckw(ac);
  oportflush(ac);
  ac = void_obj();
  gonexti();
}

/* port positions: int64_t at the ctl layer, numbers here; see notes.md [9] */

/* the largest offset that survives the trip through a whole double */
#define POS_DMAX (((int64_t)1) << DBL_MANT_DIG)

define_instruction(pposcaps) {
  cxtype_port_t *vt; int caps = 0; ckrw(ac);
  vt = portvt(ac); assert(vt);
  if (vt->ctl(CTLOP_POS, portdata(ac), (int64_t *)NULL) == 0) caps |= 1;
  if (vt->ctl(CTLOP_SETPOS, portdata(ac), (int64_t *)NULL) == 0) caps |= 2;
  ac = fixnum_obj(caps);
  gonexti();
}

define_instruction(ptell) {
  cxtype_port_t *vt; int64_t pos = 0; ckrw(ac);
  vt = portvt(ac); assert(vt);
  if (vt->ctl(CTLOP_POS, portdata(ac), &pos) != 0) ac = bool_obj(0);
  else if (pos >= FIXNUM_MIN && pos <= FIXNUM_MAX) ac = fixnum_obj((long)pos);
#ifdef OPT_TOWER
  else ac = hp_bignum_obj(lltobn(pos)); /* a bignum holds any offset exactly */
#else
  else if (pos >= -POS_DMAX && pos <= POS_DMAX) ac = hp_flonum_obj((double)pos);
  else ac = bool_obj(0); /* no exact form here, and too wide for a whole double */
#endif
  gonexti();
}

define_instruction(pseek) {
  cxtype_port_t *vt; obj p = sref(0), o = sref(1); int64_t pos = 0; int org, ok = 1;
  ckrw(ac); cki(o);
  vt = portvt(ac); assert(vt);
  switch (get_fixnum(o)) { /* scheme says 0, 1, 2; the stdio names need not agree */
    case 0: org = SEEK_SET; break;
    case 1: org = SEEK_CUR; break;
    case 2: org = SEEK_END; break;
    default: failtype(o, "port seek origin (0, 1, or 2)");
  }
  if (is_fixnum(p)) pos = (int64_t)get_fixnum(p);
  else if (is_flonum(p) && flisint(get_flonum(p))) {
    double d = get_flonum(p), bound = ldexp(1.0, 63); /* one past the int64_t range */
    if (d > -bound && d < bound) pos = (int64_t)d; else ok = 0;
#ifdef OPT_TOWER
  } else if (is_bignum(p)) {
    pos = bntoll(get_bignum(p)); /* 0 back from a bignum means it did not fit */
    ok = (pos != 0);
#endif
  } else failtype(p, "integer");
  ac = bool_obj(ok && vt->ctl(CTLOP_SETPOS, portdata(ac), &pos, org) == 0);
  sdrop(2);
  gonexti();
}

define_instruction(pfc) {
  cxtype_iport_t *vt; int d = 0; ckr(ac);
  vt = iportvt(ac); assert(vt);
  if (!vt || (d = vt->ctl(CTLOP_CI, iportdata(ac))) < 0) d = 0;
  ac = bool_obj(d);
  gonexti();
}

define_instruction(spfc) {
  cxtype_iport_t *vt; int d = 0; ckr(ac);
  vt = iportvt(ac); assert(vt);
  d = (spop() != bool_obj(0));
  if (vt) vt->ctl(CTLOP_SETCI, iportdata(ac), d);
  gonexti();
}

/* [cco] what stands above the caret for c: white space is kept, so that tabs line up */
static int caretblank(int c) {
  return (c == ' ' || (c >= '\t' && c <= '\r')) ? c : ' ';
}

define_instruction(ploc) {
  cxtype_iport_t *vt; obj tmp;
  obj fb = sref(0), nb = sref(1);
  obj lb = sref(2), pb = sref(3); /* may be #f */
  ckr(ac); ckz(fb); ckz(nb);
  vt = iportvt(ac); assert(vt);
  if (vt == (cxtype_iport_t *)IPORT_FILE_NTAG) {
    tifile_t *pf = iportdata(ac);
    box_ref(fb) = symbol_obj(pf->fns);
    box_ref(nb) = fixnum_obj(pf->lno);
    if (lb) { 
      int *d, n = (int)(pf->cb.fill - pf->cb.buf); ckz(lb);
      if (n > 0 && pf->cb.buf[n-1] == '\n') --n;
      d = newsdatan(pf->cb.buf, n);
      tmp = hp_string_obj(d); /* possible gc */
      pf = iportdata(ac); lb = sref(2); pb = sref(3); /* reload after possible gc */
      box_ref(lb) = tmp;
    } 
    if (pb) { 
      int *d0, *d, n = (int)(pf->next - pf->cb.buf); ckz(pb);
      /* [cco] by characters: n counts bytes, and a bad byte takes three in d0 */
      d0 = newsdatan(pf->cb.buf, n); d = mapsdata(d0, caretblank); free(d0);
      tmp = hp_string_obj(d); /* possible gc */
      pb = sref(3); /* reload after possible gc */
      box_ref(pb) = tmp;
    } 
    ac = bool_obj(1);
  } else {
    ac = bool_obj(0);
  }
  sdrop(4);
  gonexti();
}

define_instruction(sppr) {
#ifdef OPT_ENHTTY /* + tty */
  cxtype_iport_t *vt; obj p = spop(); const int *d; int res; const char *s;
  ckr(ac); cks(p); vt = iportvt(ac); assert(vt);
  d = string_data(p); s = sdatacspan(d) ? sdatachars(d) : NULL;
  res = vt->ctl(CTLOP_SETPROMPT, iportdata(ac), s);
  ac = bool_obj(res == 0);
#else /* no prompt ports */
  obj p = spop();
  ac = bool_obj(0);
#endif
  gonexti();
}

/* a bytevector port's length is bvolen, and cbdata is unsafe on one: notes.md [8] */
define_instruction(gos) {
  cxtype_oport_t *vt; ckw(ac);
  vt = ckoportvt(ac);
  if (vt == (cxtype_oport_t *)OPORT_BYTEVECTOR_NTAG) {
    bvofile_t *bp = oportdata(ac);
    if (bvolen(bp) > FIXNUM_MAX) fail("output is too long for a string");
    ac = hp_string_obj(newsdatan(bp->cb.buf, (int)bvolen(bp)));
  } else if (vt != (cxtype_oport_t *)OPORT_STRING_NTAG) {
    ac = eof_obj();
  } else {
    cbuf_t *pcb = oportdata(ac);
    if (cblen(pcb) > FIXNUM_MAX) fail("output is too long for a string");
    ac = hp_string_obj(newsdatan(cbdata(pcb), (int)cblen(pcb)));
  }
  gonexti();
}

define_instruction(gob) {
  cxtype_oport_t *vt; ckw(ac);
  vt = ckoportvt(ac);
  if (vt == (cxtype_oport_t *)OPORT_BYTEVECTOR_NTAG) {
    bvofile_t *bp = oportdata(ac);
    if (bvolen(bp) > FIXNUM_MAX) fail("output is too long for a bytevector");
    ac = hp_bytevector_obj(newbytevector((unsigned char *)bp->cb.buf, (int)bvolen(bp)));
  } else if (vt != (cxtype_oport_t *)OPORT_STRING_NTAG) {
    ac = eof_obj();
  } else {
    cbuf_t *pcb = oportdata(ac); int len;
    if (cblen(pcb) > FIXNUM_MAX) fail("output is too long for a bytevector");
    len = (int)cblen(pcb);
    ac = hp_bytevector_obj(newbytevector((unsigned char *)pcb->buf, len));
  }
  gonexti();
}

define_instruction(rdc) {
  int c; ckr(ac);
  c = iportgetc(ac);
  if (unlikely(c == EOF)) ac = eof_obj();
  else ac = char_obj(c);
  gonexti();
}

define_instruction(rdac) {
  int c; ckr(ac);
  c = iportpeekc(ac);
  if (unlikely(c == EOF)) ac = eof_obj();
  else ac = char_obj(c);
  gonexti();
}

define_instruction(rdcr) {
  ckr(ac);
  ac = bool_obj(1); /* no portable way to detect hanging? */
  gonexti();
}

define_instruction(rd8) {
  int c; ckr(ac);
  c = iportgetc(ac);
  if (unlikely(c == EOF)) ac = eof_obj();
  else ac = byte_obj(c);
  gonexti();
}

define_instruction(rda8) {
  int c; ckr(ac);
  c = iportpeekc(ac);
  if (unlikely(c == EOF)) ac = eof_obj();
  else ac = byte_obj(c);
  gonexti();
}

define_instruction(rd8r) {
  ckr(ac);
  ac = bool_obj(1); /* no portable way to detect hanging? */
  gonexti();
}

define_instruction(rdln) {
  int *d = NULL; cxtype_iport_t *vt = iportvt(ac); 
  if (!vt || vt->ctl(CTLOP_RDLN, iportdata(ac), &d) < 0) failactype("text input port");
  else if (d == NULL) ac = eof_obj();  
  else ac = hp_string_obj(d);
  gonexti(); 
}

define_instruction(rdah) {
  cxtype_iport_t *vt; int fold = (ac != bool_obj(0));
  obj o = bool_obj(0); fatnum4_t f4; int *p; void *d;
  ac = spop(); ckr(ac);
  d = iportdata(ac); vt = iportvt(ac); assert(vt);
  switch (rdah(fold, vt->getch, vt->ungetch, d, &o, &f4, &p)) {
    case 'o': ac = o; break;
    case 'e': ac = fixnum_obj(f4.p[0].fix); break;
    case 'i': ac = hp_flonum_obj(f4.p[0].flo); break;
#ifdef OPT_TOWER
    case 'g': ac = hp_bignum_obj(f4.p[0].big); break;
    case 'f': ac = hp_fatnum_obj(dupfatnum((fatnum_t*)&f4)); break;
#endif
    case 'b': ac = hp_bytevector_obj(p); break;
    case  0 : ac = char_obj('n'); break; /* unsupported number */
    case  1 : ac = char_obj('d'); break; /* invalid delimiter */
    default : ac = char_obj('z'); break; /* invalid token */
  }
  gonexti(); 
}

define_instruction(eofp) {
  ac = bool_obj(is_eof(ac));
  gonexti();
}

define_instruction(eof) {
  ac = eof_obj();
  gonexti();
}


define_instruction(wrc) {
  obj x = ac, y = spop(); ckc(x); ckw(y);
  oportputc(get_char(x), y);
  ac = void_obj();
  gonexti();
}

define_instruction(wrs) {
  obj x = ac, y = spop(); const int *d; cks(x); ckw(y);
  d = string_data(x);
  oportputs(sdatachars(d), sdatacspan(d), y);
  ac = void_obj();
  gonexti();
}

define_instruction(wr8) {
  obj x = ac, y = spop(); ck8(x); ckw(y);
  oportputc(get_byte(x), y);
  ac = void_obj();
  gonexti();
}

define_instruction(wrb) {
  obj x = ac, y = spop(); int *d; ckb(x); ckw(y);
  d = bytevector_data(x);
  oportwrite(bvdatabytes(d), *d, y);
  ac = void_obj();
  gonexti();
}

/* [cco] the stub is already at the port when this fails, as with any mid-print error */
define_instruction(wrcd) {
  obj x = ac, y = spop(); ckw(y);
  if (unlikely(oportputcircular(x, y, 1))) faildeep();
  ac = void_obj();
  gonexti();
}

define_instruction(wrcw) {
  obj x = ac, y = spop(); ckw(y);
  if (unlikely(oportputcircular(x, y, 0))) faildeep();
  ac = void_obj();
  gonexti();
}

define_instruction(wrnl) {
  ckw(ac);
  oportputc('\n', ac);
  ac = void_obj();
  gonexti();
}

define_instruction(wrhw) {
  obj x = ac, y = spop(); ckw(y);
  if (unlikely(oportputshared(x, y, 0))) faildeep();
  ac = void_obj();
  gonexti();
}

define_instruction(wriw) {
  obj x = ac, y = spop(); ckw(y);
  if (unlikely(oportputsimple(x, y, 0))) faildeep();
  ac = void_obj();
  gonexti();
}

define_instruction(itrs) {
  ac = cx_tansformers;
  gonexti(); 
}

define_instruction(glos){
  ac = cx_global_store;
  gonexti(); 
}

define_instruction(igp) {
  ac = bool_obj(isintegrable(ac));
  gonexti(); 
}

define_instruction(iglk) {
  struct intgtab_entry *pe; 
  /* lookup by index: returns #f for out-of-scope, void for missing */
  if (is_fixnum(ac)) {
    int i = get_fixnum(ac), cnt = intgtab_count();
    if (i < 0 || i >= cnt) ac = bool_obj(0);
    else if (!isintegrable(ac)) ac = void_obj();
    gonexti();
  }
  /* lookup by by symbol */
  cky(ac);
  pe = lookup_integrable(get_symbol(ac));
  ac = pe ? mkintegrable(pe) : bool_obj(0);
  gonexti(); 
}

define_instruction(igty) {
  int it; ckg(ac);
  it = integrable_type(integrabledata(ac));
  ac = it ? char_obj(it) : bool_obj(0);
  gonexti(); 
}

define_instruction(iggl) {
  const char *igs; ckg(ac);
  igs = integrable_global(integrabledata(ac));
  ac = igs ? symbol_obj(internsym((char*)igs)) : bool_obj(0);
  gonexti(); 
}

define_instruction(igco) {
  int n; const char *cs; ckg(ac); ckk(sref(0));
  n = get_fixnum(spop());
  cs = integrable_code(integrabledata(ac), n);
  ac = cs ? hp_string_obj(newsdata((char*)cs)) : bool_obj(0);
  gonexti(); 
}

define_instruction(vmclo) {
  int i, n = get_fixnum(*ip++);
  if (n < 1) fail("invalid closure size");
  hp_reserve(procedure_bsz(n));
  for (i = n-1; i >= 0; --i) *--hp = sref(i);
  ac = hend_procedure(n);
  sdrop(n);
  gonexti();
}

define_instruction(ctov) {
  int n, i; ckx(ac);
  n = procedure_len(ac);
  hp_reserve(vector_bsz(n));
  for (i = n; i > 0; --i) *--hp = procedure_ref(ac, i-1);
  ac = hend_vector(n);
  gonexti();
}

/* the thorough form of procedure?: see doc/internals/notes.md [6] */
define_instruction(vmclop) {
  obj x = ac;
  ac = bool_obj(isobjptr(x) && is_vector(block_ref(x, 0)));
  gonexti();
}

/* A failure object is a continuation in every respect except one: the return
 * frame at the top of its stack image is the distinguished halt closure. That
 * is what identifies it, exactly and in constant time -- no scanning, and no
 * heuristic that user data at the top of a real continuation could satisfy. */
define_instruction(failp) {
  obj x = ac; int ok = 0;
  if (is_procedure(x)) {
    int n = procedure_len(x);
    /* smallest possible: adapter, dynstate, count, message, halt, offset */
    ok = (n >= 6)
      && (procedure_ref(x, 0) == cx_continuation_adapter_code)
      && (procedure_ref(x, n-2) == cx_failure_halt_closure);
  }
  ac = bool_obj(ok);
  gonexti();
}

/* closure-length / closure-ref: closure->vector without copying the block.
 * A failure object's stack image can be the whole vm stack, so the accessors
 * must not copy it just to read the message off the end. */
define_instruction(clolen) {
  ckx(ac);
  ac = fixnum_obj(procedure_len(ac));
  gonexti();
}

define_instruction(cloref) {
  obj x = spop(); int i;
  ckx(ac); ckk(x);
  i = get_fixnum(x);
  if (i >= procedure_len(ac)) failtype(x, "valid closure index");
  ac = procedure_ref(ac, i);
  gonexti();
}

/* instruction-table => #(word enc etyp  word enc etyp  ...), 3 slots per entry.
 * word is the instruction as a foreign pointer, eq? to what deserialize-code
 * puts in a code vector; enc is its encoding, or #f for the instructions the
 * compiler never emits (halt, br); etyp is a fixnum 0/1/2 for that many
 * operands, or a character for the structured forms. */
define_instruction(inst) {
  int n = enctab_count(), i;
  /* build the spine first and fill it afterwards: the encodings allocate as we
   * go, and a vector parked in ac is traced and relocated across that */
  hp_reserve(vector_bsz(3*n));
  for (i = 3*n; i > 0; --i) *--hp = bool_obj(0);
  ac = hend_vector(3*n);
  for (i = 0; i < n; ++i) {
    obj word; const char *enc; int etyp;
    enctab_ref(i, &word, &enc, &etyp);
    vector_ref(ac, 3*i) = word;
    vector_ref(ac, 3*i+2) = (etyp >= ' ') ? char_obj(etyp) : fixnum_obj(etyp);
    if (enc != NULL) {
      /* NB: into a local first -- the lvalue would otherwise be computed
       * before the allocation that may move ac */
      obj s = hp_string_obj(newsdata((char*)enc));
      vector_ref(ac, 3*i+1) = s;
    }
  }
  gonexti();
}

define_instruction(hshim) {
  uint32_t v = (uint32_t)ac, base = 0; obj b = spop(); 
  if (b) { ckk(b); base = (uint32_t)get_fixnum(b); } 
  if (is_flonum(ac)) { /* [cco] all 64 bits count: the lower ones are often the same */
    uint64_t u = (uint64_t)get_flobits(ac); v = (uint32_t)(u ^ (u >> 32));
  } else if (ac && isaptr(ac)) { 
    ac = fixnum_obj(0); gonexti(); 
  }
  if (!base) base = 1 + (uint32_t)FIXNUM_MAX;
  ac = fixnum_obj((fixnum_t)(v % base));
  gonexti();
}

/* [cco] (%eqtab-find tab key) => entry or #f */
define_instruction(eqtget) {
  obj k = spop(), *p; if (!iseqtab(ac)) failtype(ac, "hash table vector");
  p = eqtabfind(ac, k);
  ac = p ? pair_car(*p) : bool_obj(0);
  gonexti();
}

/* [cco] (%eqtab-link! tab (list entry)) */
define_instruction(eqtput) {
  obj c = spop(); if (!iseqtab(ac)) failtype(ac, "hash table vector");
  ckp(c); ckp(pair_car(c));
  eqtablink(ac, c);
  gonexti();
}

/* [cco] (%eqtab-unlink! tab key) => entry or #f */
define_instruction(eqtdel) {
  obj k = spop(), *p; if (!iseqtab(ac)) failtype(ac, "hash table vector");
  p = eqtabfind(ac, k); ac = bool_obj(0);
  if (p) { ac = pair_car(*p); *p = pair_cdr(*p); }
  gonexti();
}

/* [cco] (%eqtab-move! from to) */
define_instruction(eqtmov) {
  obj t = spop(); if (!iseqtab(ac)) failtype(ac, "hash table vector");
  if (!iseqtab(t)) failtype(t, "hash table vector");
  eqtabmove(ac, t);
  gonexti();
}


define_instruction(rdsx) {
  cks(ac); 
  unload_ac(); /* ac->ra (string) */
  unload_ip(); /* ip->rx */
  hp = rds_stox(r, sp, hp);
  reload_ac(); /* ra->ac (sexp or eof) */
  reload_ip(); /* rx->ip */
  if (ac == eof_obj() && rds_deep) fail("datum is nested too deeply to load");
  if (ac == eof_obj()) fail("failed to read serialized s-expression");
  gonexti(); 
}

define_instruction(rdsc) {
  cks(ac);
  unload_ac(); /* ac->ra (string) */
  unload_ip(); /* ip->rx */
  hp = rds_stoc(r, sp, hp);
  reload_ac(); /* ra->ac (codevec or eof) */
  reload_ip(); /* rx->ip */
  if (ac == eof_obj() && rds_deep) fail("code is nested too deeply to load");
  if (ac == eof_obj()) fail("failed to read serialized code");
  gonexti(); 
}


define_instruction(litf) { ac = bool_obj(0); gonexti(); }  
define_instruction(litt) { ac = bool_obj(1); gonexti(); }  
define_instruction(litn) { ac = null_obj(); gonexti(); }  
define_instruction(pushlitf) { ac = bool_obj(0); spush(ac); gonexti(); }  
define_instruction(pushlitt) { ac = bool_obj(1); spush(ac); gonexti(); }  
define_instruction(pushlitn) { ac = null_obj(); spush(ac); gonexti(); }  

define_instruction(lit0) { ac = fixnum_obj(0); gonexti(); }  
define_instruction(lit1) { ac = fixnum_obj(1); gonexti(); }  
define_instruction(lit2) { ac = fixnum_obj(2); gonexti(); }  
define_instruction(lit3) { ac = fixnum_obj(3); gonexti(); }  
define_instruction(lit4) { ac = fixnum_obj(4); gonexti(); }  
define_instruction(lit5) { ac = fixnum_obj(5); gonexti(); }  
define_instruction(lit6) { ac = fixnum_obj(6); gonexti(); }  
define_instruction(lit7) { ac = fixnum_obj(7); gonexti(); }  
define_instruction(lit8) { ac = fixnum_obj(8); gonexti(); }  
define_instruction(lit9) { ac = fixnum_obj(9); gonexti(); }  
define_instruction(pushlit0) { ac = fixnum_obj(0); spush(ac); gonexti(); }  
define_instruction(pushlit1) { ac = fixnum_obj(1); spush(ac); gonexti(); }  
define_instruction(pushlit2) { ac = fixnum_obj(2); spush(ac); gonexti(); }  
define_instruction(pushlit3) { ac = fixnum_obj(3); spush(ac); gonexti(); }  
define_instruction(pushlit4) { ac = fixnum_obj(4); spush(ac); gonexti(); }  
define_instruction(pushlit5) { ac = fixnum_obj(5); spush(ac); gonexti(); }  
define_instruction(pushlit6) { ac = fixnum_obj(6); spush(ac); gonexti(); }  
define_instruction(pushlit7) { ac = fixnum_obj(7); spush(ac); gonexti(); }  
define_instruction(pushlit8) { ac = fixnum_obj(8); spush(ac); gonexti(); }  
define_instruction(pushlit9) { ac = fixnum_obj(9); spush(ac); gonexti(); }  

define_instruction(sref0) { ac = sref(0); gonexti(); }  
define_instruction(sref1) { ac = sref(1); gonexti(); }  
define_instruction(sref2) { ac = sref(2); gonexti(); }  
define_instruction(sref3) { ac = sref(3); gonexti(); }  
define_instruction(sref4) { ac = sref(4); gonexti(); }  
define_instruction(sref5) { ac = sref(5); gonexti(); }  
define_instruction(sref6) { ac = sref(6); gonexti(); }  
define_instruction(sref7) { ac = sref(7); gonexti(); }  
define_instruction(sref8) { ac = sref(8); gonexti(); }  
define_instruction(sref9) { ac = sref(9); gonexti(); }  
define_instruction(pushsref0) { ac = sref(0); spush(ac); gonexti(); }  
define_instruction(pushsref1) { ac = sref(1); spush(ac); gonexti(); }  
define_instruction(pushsref2) { ac = sref(2); spush(ac); gonexti(); }  
define_instruction(pushsref3) { ac = sref(3); spush(ac); gonexti(); }  
define_instruction(pushsref4) { ac = sref(4); spush(ac); gonexti(); }  
define_instruction(pushsref5) { ac = sref(5); spush(ac); gonexti(); }  
define_instruction(pushsref6) { ac = sref(6); spush(ac); gonexti(); }  
define_instruction(pushsref7) { ac = sref(7); spush(ac); gonexti(); }  
define_instruction(pushsref8) { ac = sref(8); spush(ac); gonexti(); }  
define_instruction(pushsref9) { ac = sref(9); spush(ac); gonexti(); }  

define_instruction(srefi0) { ac = box_ref(sref(0)); gonexti(); }
define_instruction(srefi1) { ac = box_ref(sref(1)); gonexti(); }
define_instruction(srefi2) { ac = box_ref(sref(2)); gonexti(); }
define_instruction(srefi3) { ac = box_ref(sref(3)); gonexti(); }
define_instruction(srefi4) { ac = box_ref(sref(4)); gonexti(); }
define_instruction(pushsrefi0) { ac = box_ref(sref(0)); spush(ac); gonexti(); }
define_instruction(pushsrefi1) { ac = box_ref(sref(1)); spush(ac); gonexti(); }
define_instruction(pushsrefi2) { ac = box_ref(sref(2)); spush(ac); gonexti(); }
define_instruction(pushsrefi3) { ac = box_ref(sref(3)); spush(ac); gonexti(); }
define_instruction(pushsrefi4) { ac = box_ref(sref(4)); spush(ac); gonexti(); }

define_instruction(dref0) { ac = dref(0); gonexti(); }
define_instruction(dref1) { ac = dref(1); gonexti(); }
define_instruction(dref2) { ac = dref(2); gonexti(); }
define_instruction(dref3) { ac = dref(3); gonexti(); }
define_instruction(dref4) { ac = dref(4); gonexti(); }
define_instruction(pushdref0) { ac = dref(0); spush(ac); gonexti(); }  
define_instruction(pushdref1) { ac = dref(1); spush(ac); gonexti(); }  
define_instruction(pushdref2) { ac = dref(2); spush(ac); gonexti(); }  
define_instruction(pushdref3) { ac = dref(3); spush(ac); gonexti(); }  
define_instruction(pushdref4) { ac = dref(4); spush(ac); gonexti(); }  

define_instruction(drefi0) { ac = box_ref(dref(0)); gonexti(); }
define_instruction(drefi1) { ac = box_ref(dref(1)); gonexti(); }
define_instruction(drefi2) { ac = box_ref(dref(2)); gonexti(); }
define_instruction(drefi3) { ac = box_ref(dref(3)); gonexti(); }
define_instruction(drefi4) { ac = box_ref(dref(4)); gonexti(); }
define_instruction(pushdrefi0) { ac = box_ref(dref(0)); spush(ac); gonexti(); }
define_instruction(pushdrefi1) { ac = box_ref(dref(1)); spush(ac); gonexti(); }
define_instruction(pushdrefi2) { ac = box_ref(dref(2)); spush(ac); gonexti(); }
define_instruction(pushdrefi3) { ac = box_ref(dref(3)); spush(ac); gonexti(); }
define_instruction(pushdrefi4) { ac = box_ref(dref(4)); spush(ac); gonexti(); }

define_instruction(call0) { 
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(0); 
  callsubi(); 
}
define_instruction(call1) { 
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(1); 
  callsubi(); 
}
define_instruction(call2) { 
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(2); 
  callsubi(); 
}
define_instruction(call3) { 
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(3); 
  callsubi(); 
}
define_instruction(call4) { 
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(4); 
  callsubi(); 
}

define_instruction(sreturn1) { 
  sdrop(1); rx = spop(); rd = spop(); 
  retfromi(); 
}
define_instruction(sreturn2) { 
  sdrop(2); rx = spop(); rd = spop(); 
  retfromi(); 
}
define_instruction(sreturn3) { 
  sdrop(3); rx = spop(); rd = spop(); 
  retfromi(); 
}
define_instruction(sreturn4) { 
  sdrop(4); rx = spop(); rd = spop(); 
  retfromi(); 
}

define_instruction(atest0) {
  if (unlikely(ac != fixnum_obj(0))) fail("argument count error on entry (0 args expected)");
  gonexti();
}

define_instruction(atest1) {
  if (ac != fixnum_obj(1)) {
    int x = 10;
  }
  if (unlikely(ac != fixnum_obj(1))) fail("argument count error on entry (1 arg expected)");
  gonexti();
}

define_instruction(atest2) {
  if (unlikely(ac != fixnum_obj(2))) fail("argument count error on entry (2 args expected)");
  gonexti();
}

define_instruction(atest3) {
  if (unlikely(ac != fixnum_obj(3))) fail("argument count error on entry (3 args expected)");
  gonexti();
}

define_instruction(atest4) {
  if (unlikely(ac != fixnum_obj(4))) fail("argument count error on entry (4 args expected)");
  gonexti();
}

define_instruction(scall1) {
  int m = 1, n = get_fixnum(*ip++);
  ckx(ac); rd = ac; rx = fixnum_obj(0); 
  ac = fixnum_obj(n); /* argc */
  objmove_left(sp-n-m, sp-n, n);
  sdrop(m); callsubi();
}

define_instruction(scall10) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(0);
  sdrop(1); callsubi();
}

define_instruction(scall11) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(1);
  sref(1) = sref(0);
  sdrop(1); callsubi();
}

define_instruction(scall12) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(2);
  sref(2) = sref(1); sref(1) = sref(0);
  sdrop(1); callsubi();
}

define_instruction(scall13) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(3);
  sref(3) = sref(2); sref(2) = sref(1); sref(1) = sref(0);
  sdrop(1); callsubi();
}

define_instruction(scall14) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(4);
  sref(4) = sref(3); sref(3) = sref(2); sref(2) = sref(1); sref(1) = sref(0);
  sdrop(1); callsubi();
}

define_instruction(scall2) {
  int m = 2, n = get_fixnum(*ip++);
  ckx(ac); rd = ac; rx = fixnum_obj(0); 
  ac = fixnum_obj(n);
  objmove_left(sp-n-m, sp-n, n);
  sdrop(m); callsubi();
}

define_instruction(scall20) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(0);
  sdrop(2); callsubi();
}

define_instruction(scall21) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(1);
  sref(2) = sref(0);
  sdrop(2); callsubi();
}

define_instruction(scall22) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(2);
  sref(3) = sref(1); sref(2) = sref(0);
  sdrop(2); callsubi();
}

define_instruction(scall23) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(3);
  sref(4) = sref(2); sref(3) = sref(1); sref(2) = sref(0);
  sdrop(2); callsubi();
}

define_instruction(scall24) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(4);
  sref(5) = sref(3); sref(4) = sref(2); sref(3) = sref(1); sref(2) = sref(0);
  sdrop(2); callsubi();
}

define_instruction(scall3) {
  int m = 3, n = get_fixnum(*ip++);
  ckx(ac); rd = ac; rx = fixnum_obj(0); 
  ac = fixnum_obj(n);
  objmove_left(sp-n-m, sp-n, n);
  sdrop(m); callsubi();
}

define_instruction(scall30) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(0);
  sdrop(3); callsubi();
}

define_instruction(scall31) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(1);
  sref(3) = sref(0);
  sdrop(3); callsubi();
}

define_instruction(scall32) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(2);
  sref(4) = sref(1); sref(3) = sref(0);
  sdrop(3); callsubi();
}

define_instruction(scall33) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(3);
  sref(5) = sref(2); sref(4) = sref(1); sref(3) = sref(0);
  sdrop(3); callsubi();
}

define_instruction(scall34) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(4);
  sref(6) = sref(3); sref(5) = sref(2); sref(4) = sref(1); sref(3) = sref(0);
  sdrop(3); callsubi();
}

define_instruction(scall4) {
  int m = 4, n = get_fixnum(*ip++);
  ckx(ac); rd = ac; rx = fixnum_obj(0); 
  ac = fixnum_obj(n);
  objmove_left(sp-n-m, sp-n, n);
  sdrop(m); callsubi();
}

define_instruction(scall40) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(0);
  sdrop(4); callsubi();
}

define_instruction(scall41) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(1);
  sref(4) = sref(0);
  sdrop(4); callsubi();
}

define_instruction(scall42) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(2);
  sref(5) = sref(1); sref(4) = sref(0);
  sdrop(4); callsubi();
}

define_instruction(scall43) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(3);
  sref(6) = sref(2); sref(5) = sref(1); sref(4) = sref(0);
  sdrop(4); callsubi();
}

define_instruction(scall44) {
  ckx(ac); rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(4);
  sref(7) = sref(3); sref(6) = sref(2); sref(5) = sref(1); sref(4) = sref(0);
  sdrop(4); callsubi();
}

define_instruction(fexis) {
  /* [cco] anything that is there and is not a directory; see notes.md [33] */
  stat_t st; cks(ac);
  ac = bool_obj(ustat(string_chars(ac), &st) == 0 && !S_ISDIR(st.st_mode));
  gonexti(); 
}

define_instruction(frem) {
  int res; cks(ac);
  res = uremove(string_chars(ac));
  ac = bool_obj(res == 0);
  gonexti(); 
}

define_instruction(fren) {
  int res; cks(ac); cks(sref(0));
  res = urename(string_chars(ac), string_chars(sref(0)));
  spop();
  ac = bool_obj(res == 0);
  gonexti(); 
}

define_instruction(getcwd) {
  extern const char *ugetcwd(void);
  const char *s = ugetcwd();
  if (s) ac = hp_string_obj(newsdata(s));
  else ac = bool_obj(0); 
  gonexti(); 
}

define_instruction(setcwd) {
  extern int uchdir(const char *cwd);
  int res; cks(ac);
  res = uchdir(string_chars(ac));
  ac = bool_obj(res == 0);
  gonexti(); 
}

define_instruction(argvref) {
  extern char *argv_ref(int idx);
  int i; char *s; ckk(ac);
  i = get_fixnum(ac); /* todo: range-check */
  s = argv_ref(i);
  if (s) ac = hp_string_obj(newsdata(s));
  else ac = bool_obj(0); 
  gonexti(); 
}

define_instruction(getenv) {
  char *v; cks(ac);
  v = getenv(string_chars(ac));
  if (v) ac = hp_string_obj(newsdata(v));
  else ac = bool_obj(0);
  gonexti(); 
}

define_instruction(envvref) {
  extern char *envv_ref(int idx);
  int i; char *s; ckk(ac);
  i = get_fixnum(ac); /* todo: range-check */
  s = envv_ref(i);
  if (s) ac = hp_string_obj(newsdata(s));
  else ac = bool_obj(0); 
  gonexti(); 
}

define_instruction(clock) {
  double d = (double)clock();
  ac = hp_flonum_obj(d);
  gonexti(); 
}

define_instruction(clops) {
  double d = (double)CLOCKS_PER_SEC;
  ac = hp_flonum_obj(d);
  gonexti(); 
}

define_instruction(cursec) {
  double d = difftime(time(NULL), 0) + 37.0;
  ac = hp_flonum_obj(d);
  gonexti(); 
}

define_instruction(utime) {
  double d = microtime();
  ac = hp_flonum_obj(d);
  gonexti(); 
}

define_instruction(uclock) {
  double d = microclock();
  ac = hp_flonum_obj(d);
  gonexti(); 
}

define_instruction(tzoff) {
  long l = tzoffset();
  assert(FIXNUM_MIN <= l && l <= FIXNUM_MAX);
  ac = fixnum_obj(l);
  gonexti(); 
}


define_instruction(system) {
  int res; cks(ac);
  res = usystem(string_chars(ac));
#ifdef _WIN32 /* Windows system() returns exit code as-is */
  /* do not decode */
#else /* POSIX (Linux, macOS, BSD): decode wexit status */
  if (WIFEXITED(res)) res = WEXITSTATUS(res);
  else res = 255;  /* out of range/killed/terminated */
#endif
  ac = fixnum_obj(res);
  gonexti(); 
}

define_instruction(gc) {
  extern int cxg_gccount;
  hp_collect();
  ac = fixnum_obj(cxg_gccount); 
  gonexti();
}

define_instruction(gccnt) {
  extern int cxg_gccount;
  ac = fixnum_obj(cxg_gccount); 
  gonexti();
}

define_instruction(bumpcnt) {
  extern int cxg_bumpcount;
  ac = fixnum_obj(cxg_bumpcount); 
  gonexti();
}

define_instruction(heapsz) {
  extern size_t cxg_hsize;
  ac = fixnum_obj((int)cxg_hsize); 
  gonexti();
}

define_instruction(hostsig) {
  extern char* host_sig(void);
  ac = hp_string_obj(newsdata(host_sig())); 
  gonexti();
}

define_instruction(hostfct) {
  extern char* host_facet(int fno);
  int i; char *s; ckk(ac);
  i = get_fixnum(ac); s = (char *)host_facet(i);
  if (s) ac = hp_string_obj(newsdata(s));
  else ac = bool_obj(0);
  gonexti();
}

define_instruction(libdir) {
  extern char *lib_dir;
  ac = hp_string_obj(newsdata(lib_dir));
  gonexti();
}

#define VM_GEN_DEFGLOBAL
#include "i.h"
#undef  VM_GEN_DEFGLOBAL

/* integrables table */
struct intgtab_entry { int sym; char *igname; int igtype; char *enc; char *lcode; };
#define declare_intgtable_entry(enc, igname, igtype, lcode) \
   { 0, igname, igtype, enc, lcode },

static struct intgtab_entry intgtab[] = {
#define VM_GEN_INTGTABLE
#include "i.h"
#undef  VM_GEN_INTGTABLE
};

static int intgtab_sorted = 0;
static int intgtab_cmp(const void *p1, const void *p2)
{
  int igtype1, igtype2;
  struct intgtab_entry *pe1 = (struct intgtab_entry *)p1;
  struct intgtab_entry *pe2 = (struct intgtab_entry *)p2;
  if (pe1->sym < pe2->sym) return -1;
  if (pe1->sym > pe2->sym) return 1;
  igtype1 = pe1->igtype; if (igtype1 >= ' ') igtype1 = ' ';
  igtype2 = pe2->igtype; if (igtype2 >= ' ') igtype2 = ' ';
  if (igtype1 < igtype2) return -1;
  if (igtype1 > igtype2) return 1;
  return 0;
}

static void sort_intgtab(int n)
{
  if (!intgtab_sorted) {
    int i;
    for (i = 0; i < n; ++i) {
      struct intgtab_entry *pe = &intgtab[i];
      pe->sym = pe->igname ? internsym(pe->igname) : 0;
    }
    qsort(&intgtab[0], n, sizeof(intgtab[0]), intgtab_cmp); 
    intgtab_sorted = 1;
  }
} 

static int isintegrable(obj o)
{
  int n = sizeof(intgtab)/sizeof(intgtab[0]);
  if (is_fixnum(o)) {
    int i = get_fixnum(o);
    if (i >= 0 && i < n) {  
      struct intgtab_entry *pe = &intgtab[i];
      return (pe && pe->igtype >= ' ' && pe->igname && pe->enc);
    }
  }
  return 0;
}

static struct intgtab_entry *integrabledata(obj o)
{
  int n = sizeof(intgtab)/sizeof(intgtab[0]);
  int i = get_fixnum(o);
  struct intgtab_entry *pe = &intgtab[i];
  assert(i >= 0 && i < n);
  return pe;
}

static obj mkintegrable(struct intgtab_entry *pe)
{
  int n = sizeof(intgtab)/sizeof(intgtab[0]);
  assert(pe >= &intgtab[0] && pe < &intgtab[n]); 
  return fixnum_obj(pe-intgtab);
}

static int intgtab_count(void)
{
  return sizeof(intgtab)/sizeof(intgtab[0]);
}

static struct intgtab_entry *lookup_integrable(int sym)
{
  struct intgtab_entry e, *pe;
  int n = sizeof(intgtab)/sizeof(intgtab[0]);
  if (!intgtab_sorted) sort_intgtab(n);
  e.sym = sym; e.igtype = ' ';
  pe = bsearch(&e, &intgtab[0], n, sizeof(intgtab[0]), intgtab_cmp);
  return (pe && pe->igtype >= ' ' && pe->igname && pe->enc) ? pe : NULL;
}

static int integrable_type(struct intgtab_entry *pi)
{
  int it = pi->igtype;
  return (it >= ' ') ? it : 0;
}

static const char *integrable_global(struct intgtab_entry *pi)
{
  return (pi->igtype >= ' ') ? pi->igname : NULL;
}

static const char *integrable_code(struct intgtab_entry *pi, int n)
{
  char *ps, *code = NULL; int it = pi->igtype;
  if (n == 0) code = pi->enc;
  else if (n == 1 && it && strchr("pmbut", it) != NULL) {
    ps = pi->enc; assert(ps);
    ps += strlen(ps) + 1; /* \0 terminates each field */
    assert(*ps);
    code = ps;
  }
  return code;
}

/* deserialization machinery */

static int rds_char(obj port)
{
  int c = iportgetc(port);
  if (c == '%') {
    char buf[10];
    buf[0] = iportgetc(port); buf[1] = iportgetc(port); buf[2] = 0;
    if (buf[0] == 'u') {
      buf[0] = buf[1]; buf[1] = iportgetc(port);
      buf[2] = iportgetc(port); buf[3] = iportgetc(port); buf[4] = 0;
    } else if (buf[0] == 'U') {
      buf[0] = buf[1]; buf[1] = iportgetc(port);
      buf[2] = iportgetc(port); buf[3] = iportgetc(port); 
      buf[4] = iportgetc(port); buf[5] = iportgetc(port); 
      buf[6] = iportgetc(port); buf[7] = iportgetc(port); 
      buf[8] = 0;
    }
    c = (int)strtol(buf, NULL, 16);
  }
  return c;
}

static int rds_byte(obj port)
{
  char buf[3]; int b;
  buf[0] = iportgetc(port); buf[1] = iportgetc(port); buf[2] = 0;
  b = (int)strtoul(buf, NULL, 16);
  return b;
}

static int rds_int(obj port)
{
  char buf[60], *p = buf, *e = p+59;
  while (p < e) {
    int c = iportpeekc(port);
    if (c == '-' || c == '+' || (c >= '0' && c <= '9')) {
      iportgetc(port);
      *p++ = c;
    } else break;
  } 
  *p = 0;
  return (int)strtol(buf, NULL, 10);
}

#ifdef OPT_TOWER
static int64_t rds_llong(obj port)
{
  char buf[60], *p = buf, *e = p+59;
  while (p < e) {
    int c = iportpeekc(port);
    if (c == '-' || c == '+' || (c >= '0' && c <= '9')) {
      iportgetc(port);
      *p++ = c;
    } else break;
  } 
  *p = 0;
  return (int64_t)strtoll(buf, NULL, 10);
}

static uint64_t rds_ullong(obj port)
{
  char buf[60], *p = buf, *e = p+59;
  while (p < e) {
    int c = iportpeekc(port);
    if (c == '-' || c == '+' || (c >= '0' && c <= '9')) {
      iportgetc(port);
      *p++ = c;
    } else break;
  } 
  *p = 0;
  return (uint64_t)strtoull(buf, NULL, 10);
}
#endif

static double rds_real(obj port)
{
  char buf[60], *p = buf, *e = p+59, *s; double d;
  while (p < e) {
    int c = iportpeekc(port);
    if (c == '-' || c == '+' || c == '.' || isalnum(c)) {
      iportgetc(port);
      *p++ = c;
    } else break;
  } 
  *p = 0;
  errno = 0; s = buf; e = "";
  if (*s != '+' && *s != '-') d = strtodec(s, &e);
  else if (strcmp_ci(s+1, "inf.0") == 0) d = (*s == '-' ? -HUGE_VAL : HUGE_VAL); 
  else if (strcmp_ci(s+1, "nan.0") == 0) d = HUGE_VAL - HUGE_VAL; 
  else d = strtodec(s, &e);
  /* NB: strtod sets ERANGE whenever the result is subnormal, and returns the
   * correct value anyway, so ERANGE alone is not an error -- every subnormal
   * literal would trip it. Overflow sets it too, and that one IS corruption:
   * an infinity is serialised as +inf.0/-inf.0 and never reaches strtod. */
  if (e == s || *e || (errno == ERANGE && (d == HUGE_VAL || d == -HUGE_VAL))) assert(0);
  return d;
}

static size_t rds_size(obj port)
{
  int n = rds_int(port);
  if ((n < 0) || iportgetc(port) != ':') return 0; /* postpone failure */
  return (size_t)n;
}

/* see below */
static obj *rds_sexp(obj *r, obj *sp, obj *hp);

/* protects registers from r to sp, in: ra=port, out: ra=sexp/eof */
static obj *rds_elt(obj *r, obj *sp, obj *hp)
{
  obj port = ra;
  if (rds_depth >= RDS_MAX_DEPTH) { rds_deep = 1; ra = eof_obj(); return hp; }
  spush(port); ++rds_depth;
  hp = rds_sexp(r, sp, hp);
  port = spop(); --rds_depth;
  if (!is_eof(ra) && iportgetc(port) != ';') ra = eof_obj();
  return hp;
}

/* protects registers from r to sp, in: ra=port, out: ra=sexp/eof */
static obj *rds_sexp(obj *r, obj *sp, obj *hp)
{
  obj port = ra;
  int c = iportgetc(port);
  switch (c) {
    default:  ra = eof_obj(); break;
    case 'f': ra = bool_obj(0); break;
    case 't': ra = bool_obj(1); break;
    case 'n': ra = null_obj(); break;
    case 'c': ra = char_obj(rds_char(port)); break;
    case 'i': ra = fixnum_obj(rds_int(port)); break; 
    case 'j': { double d = rds_real(port); ra = hflonum_obj((int)(sp-r), d); break; }
#ifdef OPT_TOWER
    case 'x': {
      cbuf_t *pcb = newcb(); fatnum4_t f4; char *s;
      cxtype_iport_t *vt = iportvt(port); assert(vt);     
      s = rdns(vt->getch, vt->ungetch, iportdata(port), pcb);
      switch (strtonum4(&f4, s, NULL, 16)) {
        case NUMT_FIX:  ra = fixnum_obj(f4.p[0].fix); break;
        case NUMT_FLO:  ra = hflonum_obj((int)(sp-r), f4.p[0].flo); break;
        case NUMT_BIG:  ra = hbignum_obj((int)(sp-r), f4.p[0].big); break;
        case NUMT_NONE: ra = eof_obj(); errno = 0; break;
        /* fat numbers are the default */
        default: ra = hfatnum_obj((int)(sp-r), dupfatnum((fatnum_t*)&f4));
      }
      freecb(pcb);
    } break;
#endif    
    case 'p': {
      spush(port);
      ra = sref(0); hp = rds_elt(r, sp, hp); 
      if (is_eof(ra)) { sdrop(1); return hp; } else spush(ra);
      ra = sref(1); hp = rds_elt(r, sp, hp); 
      if (is_eof(ra)) { sdrop(2); return hp; } else spush(ra);
      hreserve(pair_bsz(), sp-r);
      *--hp = sref(0);  
      *--hp = sref(1);  
      ra = hend_pair();
      sdrop(3);      
    } break; 
    case 'l': {
      size_t n = rds_size(port), i;
      /* [cco] The elements used to be pushed onto the root stack, a slot
       * each, and nothing on this path checks the stack: past VM_STACK_LEN
       * a literal that long ran off the end of the register file and
       * segfaulted.  Nothing could reach it while the reader itself could
       * not read a list that long; both the reader and xpand-sexp->datum
       * handle one now, so this is the place that had to stop counting on
       * the stack.  The spine is allocated first with null cars -- null
       * rather than whatever is there, because a collection inside rds_elt
       * will scan these cells -- and each element is stored as it arrives.
       * The cursor lives in a stack slot, not a C local: every rds_elt can
       * collect, and a collection moves the pairs it is walking.
       * See doc/internals/notes.md, note 28. */
      spush(port);                    /* sref(0)=port */
      hreserve(pair_bsz()*n, sp-r);
      ra = null_obj();
      for (i = 0; i < n; ++i) { *--hp = ra; *--hp = null_obj(); ra = hend_pair(); }
      spush(ra);                      /* sref(0)=list,   sref(1)=port */
      spush(ra);                      /* sref(0)=cursor, sref(1)=list, sref(2)=port */
      for (i = 0; i < n; ++i) {
        ra = sref(2); hp = rds_elt(r, sp, hp);
        if (is_eof(ra)) { sdrop(3); return hp; }
        pair_car(sref(0)) = ra;
        sref(0) = pair_cdr(sref(0));
      }
      ra = sref(1);
      sdrop(3);
    } break; 
    case 'v': {
      size_t n = rds_size(port), i;
      /* [cco] as the list case above, and for the same reason: the vector
       * is allocated with null slots, rooted in a stack slot, and filled as
       * the elements arrive */
      spush(port);                    /* sref(0)=port */
      hreserve(vector_bsz(n), sp-r);
      hp -= n;
      for (i = 0; i < n; ++i) hp[i] = null_obj();
      ra = hend_vector(n);
      spush(ra);                      /* sref(0)=vector, sref(1)=port */
      for (i = 0; i < n; ++i) {
        ra = sref(1); hp = rds_elt(r, sp, hp);
        if (is_eof(ra)) { sdrop(2); return hp; }
        vector_ref(sref(0), i) = ra;
      }
      ra = sref(0);
      sdrop(2);
    } break;
    case 's': case 'y': {
      cbuf_t *pcb = newcb();
      size_t n = rds_size(port), i;
      for (i = 0; i < n; ++i) {
        int x = rds_char(port);
        ucbputc(x, pcb);
      }
      if (c == 's') ra = hstring_obj(sp-r, newsdatan(cbdata(pcb), (int)cblen(pcb)));
      else ra = symbol_obj(internsdata(newsdatan(cbdata(pcb), (int)cblen(pcb)), 0));
      freecb(pcb);
    } break;
    case 'b': {
      cbuf_t *pcb = newcb();
      size_t n = rds_size(port), i;
      for (i = 0; i < n; ++i) {
        int x = rds_byte(port);
        cbputc(x, pcb);
      }
      ra = hbytevector_obj(sp-r, newbytevector((unsigned char *)cbdata(pcb), (int)cblen(pcb)));
      freecb(pcb);
    } break;
    case 'h': {
      size_t n = rds_size(port), t = rds_size(port), esz = 0, i; 
      int *d; unsigned char *p;
      switch (t) {
        case 0: case 1: esz = 1; break; /* u8/s8 */
        case 2: case 3: esz = 2; break; /* u16/s16 */
#ifdef OPT_TOWER
        case 4: case 5: esz = 4; break; /* u32/s32 */
        case 6: case 7: esz = 8; break; /* u64/s64 */
#endif        
        case 10: esz = sizeof(float); break; /* f32 */
        case 11: esz = sizeof(double); break; /* f64 */
#ifdef OPT_TOWER
        case 14: esz = sizeof(float)*2; break; /* c64 */
        case 15: esz = sizeof(double)*2; break; /* c128 */
#endif
        case 32: case 33: case 34: case 35: case 36: case 37: case 38:
        case 39: esz = 1; break; /* bit, read as bytes */
        default: ra = eof_obj(); return hp; 
      }
      if (n > (INT_MAX-64)/esz) { ra = eof_obj(); return hp; }
      d = allocbytevector((int)(n*esz)); bvdatatype(d) = (int)t;
      for (i = 0, p = bvdatabytes(d); i < n; i += 1, p += esz) {
        switch (t) {
          case 0:  *(uint8_t*)p  = (uint8_t) rds_byte(port); break;
          case 1:  *(int8_t*)p   = (int8_t)  rds_int(port);  break;
          case 2:  *(uint16_t*)p = (uint16_t)rds_int(port);  break;
          case 3:  *(int16_t*)p  = (int16_t) rds_int(port);  break;
#ifdef OPT_TOWER
          case 4:  *(uint32_t*)p = (uint32_t)rds_ullong(port);  break;
          case 5:  *(int32_t*)p  = (int32_t) rds_llong(port);  break;
          case 6:  *(uint64_t*)p = (uint64_t)rds_ullong(port);  break;
          case 7:  *(int64_t*)p  = (int64_t) rds_llong(port);  break;
#endif
          case 10: *(float*)p    = (float)rds_real(port); break;
          case 11: *(double*)p   = (double)rds_real(port); break;
#ifdef OPT_TOWER
          case 14: ((float*)p)[0] = (float)rds_real(port);
                   if (iportgetc(port) != ',') { ra = eof_obj(); return hp; }
                   ((float*)p)[1] = (float)rds_real(port); break;
          case 15: ((double*)p)[0] = (double)rds_real(port);
                   if (iportgetc(port) != ',') { ra = eof_obj(); return hp; }
                   ((double*)p)[1] = (double)rds_real(port); break;
#endif
          case 32: case 33: case 34: case 35: case 36: case 37: case 38: 
          case 39: *(uint8_t*)p  = (uint8_t) rds_byte(port); break;
        }
        if (t > 0 && t < 32 && iportgetc(port) != ';') { ra = eof_obj(); return hp; }
      }
      ra = hbytevector_obj(sp-r, d);
    } break;
    case 'z': {
      spush(port);
      ra = sref(0); hp = rds_elt(r, sp, hp); 
      if (is_eof(ra)) { sdrop(1); return hp; } else spush(ra);
      hreserve(box_bsz(), sp-r);
      *--hp = sref(0);  
      ra = hend_box();
      sdrop(2);      
    } break;
  }  
  return hp;
}

/* protects registers from r to sp, in: ra=str, out: ra=sexp/eof */
static obj *rds_stox(obj *r, obj *sp, obj *hp)
{
  int *d = dupsdata(string_data(ra));
  ra = hiport_string_obj(sp-r, sialloc(sdatachars(d), sdatacspan(d), d));
  rds_deep = 0;
  hp = rds_sexp(r, sp, hp);  /* ra=port => ra=sexp/eof */
  return hp;
}

static struct { obj *pg; const char *enc; int etyp; } enctab[] = {
#define VM_GEN_ENCTABLE
#define declare_enctable_entry(name, enc, etyp) \
 { &glue(cx_ins_2D, name), enc, etyp },
#include "i.h"
#undef declare_enctable_entry
#undef VM_GEN_ENCTABLE
 { NULL, NULL, 0 }
};

/* enctab is below the point where the instruction globals are defined, so the
 * inst instruction reaches it through these instead of directly */
static int enctab_count(void)
{
  int n = 0;
  while (enctab[n].pg != NULL) ++n;
  return n;
}

static void enctab_ref(int i, obj *pword, const char **penc, int *petyp)
{
  assert(i >= 0 && i < enctab_count());
  *pword = *(enctab[i].pg);
  *penc = enctab[i].enc;
  *petyp = enctab[i].etyp;
}

struct emtrans { int c; struct embranch *pbr; struct emtrans *ptr; };
struct embranch { obj g; int etyp; struct emtrans *ptr; };
static struct embranch encmap = { 0, 0, NULL };

static void encmap_add(const char *enc, obj g, int etyp)
{
  const char *pc = enc; struct embranch *pbr = &encmap;
  down: while (*pc) {
    int c = *pc++; struct emtrans *ptr = pbr->ptr;
    while (ptr != NULL) {
      if (ptr->c != c) {
        if (ptr->ptr == NULL) break;
        ptr = ptr->ptr; continue;
      }
      pbr = ptr->pbr; goto down; 
    }
    if (!(ptr = calloc(1, sizeof(struct emtrans)))) 
      { perror("encmap[memt]"); exit(2); }
    ptr->c = c; ptr->ptr = pbr->ptr; pbr->ptr = ptr;
    if (!(ptr->pbr = calloc(1, sizeof(struct embranch)))) 
      { perror("encmap[memb]"); exit(2); }
    pbr = ptr->pbr;
  }
  if (pbr->g != 0) { 
    perror("encmap[dup]"); exit(2); 
  }
  pbr->g = g; pbr->etyp = etyp;
}

static struct embranch *get_encmap(void)
{
  if (encmap.ptr == NULL) {
    size_t i;
    for (i = 0; enctab[i].pg != NULL; ++i) {
      if (enctab[i].enc != NULL) {
        encmap_add(enctab[i].enc, *(enctab[i].pg), enctab[i].etyp);
      }
    }
    assert(encmap.g == 0);
    assert(encmap.ptr != NULL);
  }
  return &encmap;
} 

static struct embranch *rds_prefix(obj port)
{
  struct embranch *pbr = get_encmap(); int c;
  down: while ((c = iportpeekc(port)) != EOF) {
    struct emtrans *ptr = pbr->ptr;
    while (ptr != NULL) {
      if (ptr->c != c) {
        if (ptr->ptr == NULL) break;
        ptr = ptr->ptr; continue;
      }
      pbr = ptr->pbr; iportgetc(port); 
      goto down; 
    }
    break;
  }
  return pbr;
}

static obj lastpair(obj l)
{
  obj p = bool_obj(0);
  while (is_pair(l)) { p = l; l = pair_cdr(l); }
  return p;
}

static fixnum_t length(obj l)
{
  fixnum_t n = 0;
  while (is_pair(l)) { ++n; l = pair_cdr(l); }
  return n;
}

/* protects registers from r to sp, in: ra=list, out: ra=vec */
obj *revlist2vec(obj *r, obj *sp, obj *hp)
{
  obj l; fixnum_t n = length(ra), i;
  hreserve(vector_bsz(n), sp-r);
  for (l = ra, i = 0; i < n; ++i, l = pair_cdr(l)) *--hp = pair_car(l);
  ra = hend_vector(n);
  return hp;
}

/* protects registers from r to sp, in: ra=code, out: ra=closure */
obj *close0(obj *r, obj *sp, obj *hp)
{
  hreserve(procedure_bsz(1), sp-r);
  *--hp = ra;
  ra = hend_procedure(1);
  return hp;
}

/* protects registers from r to sp, in: ra=port, out: ra=sexp/eof */
static obj *rds_arg(obj *r, obj *sp, obj *hp)
{
  obj port = ra; int c = iportgetc(port);
  if ('0' <= c && c <= '9') {
    ra = fixnum_obj(c-'0');
  } else {
    if (c != '(') ra = eof_obj(); else {
      spush(port);
      ra = sref(0); hp = rds_sexp(r, sp, hp); 
      port = sref(0);
      if (!is_eof(ra) && iportgetc(port) != ')') ra = eof_obj();
      sdrop(1); 
    }
  }
  return hp;
}

/* protects registers from r to sp, in: ra=sym, out: ra=loc/eof */
static obj *rds_global_loc(obj *r, obj *sp, obj *hp)
{
  uint64_t base;
  if (is_symbol(ra) && is_vector(cx_global_store) && (base = vector_len(cx_global_store)) > 0) {
    uint64_t v = (uint64_t)ra; int i = (int)(v % base);
    obj p = isassv(ra, vector_ref(cx_global_store, i));
    if (is_pair(p)) ra = pair_cdr(p);
    else { /* prepend (sym . #&sym) to *globals* */
      obj box, *pl;
      hreserve(box_bsz()*1+pair_bsz()*2, sp-r);
      *--hp = ra;
      box = hend_box();
      *--hp = box; *--hp = ra;
      ra = hend_pair();
      pl = &vector_ref(cx_global_store, i);
      *--hp = *pl; *--hp = ra;
      *pl = hend_pair();
      ra = box;
    }
  } else {
    ra = eof_obj();
  }
  return hp;
}

/* see below */
static obj *rds_seq(obj *r, obj *sp, obj *hp);

/* protects registers from r to sp, in: ra=port, out: ra=sexp/eof */
static obj *rds_block(obj *r, obj *sp, obj *hp)
{
  obj port = ra; int c = iportgetc(port);
  if (c != '{') ra = eof_obj();
  else if (rds_depth >= RDS_MAX_DEPTH) { rds_deep = 1; ra = eof_obj(); }
  else {
    spush(port); ++rds_depth;
    ra = sref(0); hp = rds_seq(r, sp, hp); --rds_depth;
    port = sref(0);
    if (!is_eof(ra) && iportgetc(port) != '}') ra = eof_obj();
    sdrop(1); 
  }
  return hp; 
}

/* protects registers from r to sp, in: ra=port, out: ra=sexp/eof */
static obj *rds_seq(obj *r, obj *sp, obj *hp)
{
  obj port = ra; int c;
  spush(port);      /* sref[1] = port */
  spush(null_obj());  /* sref[0] = l */
more:  
  c = iportpeekc(sref(1));
  if (c == EOF) {
    hreserve(pair_bsz(), sp-r);
    *--hp = sref(0); *--hp = glue(cx_ins_2D, halt);  
    ra = hend_pair();
  } else if (c == '}') { 
    ra = sref(0);
  } else {
    struct embranch *pbr = rds_prefix(sref(1));
    if (pbr->g == 0) {
      /* fprintf(stderr, "### rds_seq's remaining chars:\n");
      while (iportpeekc(sref(1)) != EOF) fputc(iportgetc(sref(1)), stderr);
      fputc('\n', stderr); */
      ra = eof_obj();
    } else switch (pbr->etyp) {
      case 0: {
        hreserve(pair_bsz(), sp-r);
        *--hp = sref(0); *--hp = pbr->g;  
        sref(0) = hend_pair();
        goto more;
      } break;
      case 1: {
        ra = sref(1); hp = rds_arg(r, sp, hp);
        if (is_eof(ra)) goto out;
        hreserve(pair_bsz()*2, sp-r);
        *--hp = sref(0); *--hp = pbr->g;  
        sref(0) = hend_pair();
        *--hp = sref(0); *--hp = ra;  
        sref(0) = hend_pair();
        goto more;
      } break;
      case 2: {
        ra = sref(1); hp = rds_arg(r, sp, hp);
        if (is_eof(ra)) goto out;
        hreserve(pair_bsz()*2, sp-r);
        *--hp = sref(0); *--hp = pbr->g;  
        sref(0) = hend_pair();
        *--hp = sref(0); *--hp = ra;  
        sref(0) = hend_pair();
        ra = sref(1); hp = rds_arg(r, sp, hp);
        if (is_eof(ra)) goto out;
        hreserve(pair_bsz(), sp-r);
        *--hp = sref(0); *--hp = ra;  
        sref(0) = hend_pair();
        goto more;
      } break;
      case 'f': case 't': case 'n': {
        hreserve(pair_bsz()*2, sp-r);
        *--hp = sref(0); *--hp = pbr->g;  
        sref(0) = hend_pair();
        *--hp = sref(0); *--hp = (pbr->etyp == 'n' ? null_obj() : bool_obj(pbr->etyp == 't'));
        sref(0) = hend_pair();
        goto more;
      } break;
      case 'g': { /* gref/gset */
        ra = sref(1); hp = rds_arg(r, sp, hp);
        if (is_eof(ra)) goto out;
        hp = rds_global_loc(r, sp, hp); /* ra => ra */
        if (is_eof(ra)) goto out;
        hreserve(pair_bsz()*2, sp-r); 
        *--hp = sref(0); *--hp = pbr->g;  
        sref(0) = hend_pair();
        *--hp = sref(0); *--hp = ra;
        sref(0) = hend_pair();
        goto more;
      } break;
      case 'a': { /* andbo */
        hreserve(pair_bsz(), sp-r);
        *--hp = sref(0); *--hp = pbr->g;  
        sref(0) = hend_pair();
        c = iportpeekc(sref(1));
        if (c == EOF || c == '}') { ra = eof_obj(); goto out; }
        pbr = rds_prefix(sref(1));
        if (pbr->g == 0 || pbr->etyp != 0) { ra = eof_obj(); goto out; }
        hreserve(pair_bsz(), sp-r);
        *--hp = sref(0); *--hp = pbr->g;  
        sref(0) = hend_pair();
        goto more;
      } break;
      case 's': { /* save */
        fixnum_t n;
        ra = sref(1); hp = rds_block(r, sp, hp);
        if (is_eof(ra)) goto out;
        n = length(ra);
        hreserve(pair_bsz()*2, sp-r); 
        *--hp = sref(0); *--hp = pbr->g;  
        sref(0) = hend_pair();
        *--hp = sref(0); *--hp = fixnum_obj(n);
        sref(0) = hend_pair();
        if (n > 0) {
          obj lp = lastpair(ra); assert(is_pair(lp));
          pair_cdr(lp) = sref(0); sref(0) = ra;
        }
        goto more;
      } break;
      case 'd': { /* dclose */
        fixnum_t n;
        ra = sref(1); hp = rds_arg(r, sp, hp);
        if (!is_fixnum(ra)) { ra = eof_obj(); goto out; }
        n = get_fixnum(ra);
        ra = sref(1); hp = rds_block(r, sp, hp);
        if (is_eof(ra)) goto out;
        hp = revlist2vec(r, sp, hp); /* ra => ra */
        if (is_eof(ra)) goto out;
        hreserve(pair_bsz()*3, sp-r); 
        *--hp = sref(0); *--hp = pbr->g;  
        sref(0) = hend_pair();
        *--hp = sref(0); *--hp = fixnum_obj(n);
        sref(0) = hend_pair();
        *--hp = sref(0); *--hp = ra;  
        sref(0) = hend_pair();
        goto more;
      } break;
      case 'b': { /* branches */
        fixnum_t n; int c;
        ra = sref(1); hp = rds_block(r, sp, hp);
        if (is_eof(ra)) goto out;
        c = iportpeekc(sref(1));
        if (c == '{') { /* 2-arm branch combo */
          obj bseq1 = ra, bseq2;
          spush(bseq1); /* ... port, l, bseq1 <= sp */
          ra = sref(2); hp = rds_block(r, sp, hp);
          if (is_eof(ra)) { sdrop(1); goto out; }
          hreserve(pair_bsz()*4, sp-r); 
          bseq1 = spop(); bseq2 = ra;
          n = length(bseq1);
          *--hp = sref(0); *--hp = pbr->g;  
          sref(0) = hend_pair();
          *--hp = sref(0); *--hp = fixnum_obj(n+2);
          sref(0) = hend_pair();
          if (n > 0) {
            obj lp = lastpair(bseq1); assert(is_pair(lp));
            pair_cdr(lp) = sref(0); sref(0) = bseq1;
          }
          *--hp = sref(0); *--hp = glue(cx_ins_2D, br);
          sref(0) = hend_pair();
          n = length(bseq2);
          *--hp = sref(0); *--hp = fixnum_obj(n);
          sref(0) = hend_pair();
          if (n > 0) {
            obj lp = lastpair(bseq2); assert(is_pair(lp));
            pair_cdr(lp) = sref(0); sref(0) = bseq2;
          }
        } else { /* regular 1-arm branch */
          n = length(ra);
          hreserve(pair_bsz()*2, sp-r); 
          *--hp = sref(0); *--hp = pbr->g;  
          sref(0) = hend_pair();
          *--hp = sref(0); *--hp = fixnum_obj(n);
          sref(0) = hend_pair();
          if (n > 0) {
            obj lp = lastpair(ra); assert(is_pair(lp));
            pair_cdr(lp) = sref(0); sref(0) = ra;
          }
        }
        goto more;
      } break;
      default: assert(0);
    } 
  }
out:
  sdrop(2);
  return hp;
}

/* protects registers from r to sp, in: ra=str, out: ra=codevec/eof */
static obj *rds_stoc(obj *r, obj *sp, obj *hp)
{
  int *d = dupsdata(string_data(ra));
  /* fprintf(stderr, "** rds_stoc(%s)\n", sdatachars(d)); */
  ra = hiport_string_obj(sp-r, sialloc(sdatachars(d), sdatacspan(d), d));
  rds_deep = 0;
  hp = rds_seq(r, sp, hp);  /* ra=port => ra=revcodelist/eof */
  if (!is_eof(ra)) hp = revlist2vec(r, sp, hp); /* ra => ra */
  return hp;
}


/* protects registers from r to sp */
static obj *rds_intgtab(obj *r, obj *sp, obj *hp)
{
  int i, n = sizeof(intgtab)/sizeof(intgtab[0]);
  char lbuf[200], *lcode, *pe0, *pe1;
  if (!intgtab_sorted) sort_intgtab(n);
  for (i = 0; i < n; ++i) {
    struct intgtab_entry *pe = &intgtab[i];
    if (!pe->igname) continue; 
    lcode = pe->lcode;
    if (!lcode) switch (pe->igtype) {
      case '0': {
        lcode = lbuf; assert(pe->enc);
        sprintf(lbuf, "%%0%s]0", pe->enc); 
      } break; 
      case '1': {
        lcode = lbuf; assert(pe->enc);
        sprintf(lbuf, "%%1_!%s]0", pe->enc);
      } break;
      case '2': {
        lcode = lbuf; assert(pe->enc);
        sprintf(lbuf, "%%2_!%s]0", pe->enc);
      } break;
      case '3': {
        lcode = lbuf; assert(pe->enc); 
        sprintf(lbuf, "%%3_!%s]0", pe->enc);
      } break;
      case '4': {
        lcode = lbuf; assert(pe->enc); 
        sprintf(lbuf, "%%4_!%s]0", pe->enc);
      } break;
      case '5': {
        lcode = lbuf; assert(pe->enc);
        sprintf(lbuf, "%%5_!%s]0", pe->enc);
      } break;
      /* fx+-like procedures, exactly two arguments */
      case 'p': {
        lcode = lbuf; assert(pe->enc);
        pe0 = pe->enc; pe1 = pe0 + strlen(pe0) + 1; assert(*pe1);
        /* The accumulator starts at the identity element and the walk
           covers every argument, so one argument is folded rather than
           returned untouched: notes.md [12].  Two pushes before the box, as
           before, so the frame is unchanged. */
        sprintf(lbuf, "%%!0.0u?{%s]1}.0,%s,,#0.0,&1{%%2.1u?{.0]2}.1d,.2a,.2%s,:0^[22}.!0.0^_1[12", pe1, pe1, pe0);
      } break;
      /* fx/-like procedures, one to two arguments */
      case 'm': {
        lcode = lbuf; assert(pe->enc);
        pe0 = pe->enc; pe1 = pe0 + strlen(pe0) + 1; assert(*pe1);
        sprintf(lbuf, "%%!1.0u?{.1%s]2}.0,.2,,#0.0,&1{%%2.1u?{.0]2}.1d,.2a,.2%s,:0^[22}.!0.0^_1[22", pe1, pe0);
      } break;
      /* comparison procedures */
      case 'c': {
        lcode = lbuf; assert(pe->enc);
        sprintf(lbuf, "%%!0.0u,.0?{.0]2}.1d,.2a,,#0.0,&1{%%2.1u,.0?{.0]3}.2a,.0,.3%s?{.3d,.1,:0^[42}f]4}.!0.0^_1[22", pe->enc);
      } break;
      /* min/max-like procedures */
      case 'x': {
        lcode = lbuf; assert(pe->enc);
        sprintf(lbuf, "%%!1.0,.2,,#0.0,&1{%%2.1u?{.0]2}.1d,.2a,.2%s,:0^[22}.!0.0^_1[22}", pe->enc);
      } break;
      /* one optional argument, often happens in I/O procedures */
      case 'u': {
        lcode = lbuf; assert(pe->enc);
        pe0 = pe->enc; pe1 = pe0 + strlen(pe0) + 1; assert(*pe1);
        sprintf(lbuf, "%%!0.0u?{%s%s]1}.0du?{.0a%s]1}%%%%", pe1, pe0, pe0);
      } break;
      /* one required argument, one optional */
      case 'b': {
        lcode = lbuf; assert(pe->enc);
        pe0 = pe->enc; pe1 = pe0 + strlen(pe0) + 1; assert(*pe1);
        sprintf(lbuf, "%%!1.0u?{%s,.2%s]2}.0du?{.0a,.2%s]2}%%%%", pe1, pe0, pe0);
      } break;
      /* two required arguments, one optional */
      case 't': {
        lcode = lbuf; assert(pe->enc);
        pe0 = pe->enc; pe1 = pe0 + strlen(pe0) + 1; assert(*pe1);
        sprintf(lbuf, "%%!2.0u?{%s,.3,.3%s]3}.0du?{.0a,.3,.3%s]3}%%%%", pe1, pe0, pe0);
      } break;
      /* list-like (constructor) procedures, unrestricted args */
      case '#': /* must have explicit lcode */
        assert(0);
      case '@': /* must have explicit lcode */
        assert(0);
      default:
        assert(0);
    }
    if (!lcode || *lcode == 0) continue;
    ra = symbol_obj(internsym(pe->igname));
    hp = rds_global_loc(r, sp, hp); /* ra->ra */
    spush(ra); assert(is_box(ra));
    ra = hiport_string_obj(sp-r, sialloc(lcode, (int)strlen(lcode), NULL));
    hp = rds_seq(r, sp, hp);  /* ra=port => ra=revcodelist/eof */
    if (!is_eof(ra)) hp = revlist2vec(r, sp, hp); /* ra => ra */
    if (!is_eof(ra)) hp = close0(r, sp, hp); /* ra => ra */
    if (!is_eof(ra)) box_ref(spop()) = ra;
  }
  return hp;
}

/* protects registers from r to sp=r+2; returns new hp */
static obj *init_module(obj *r, obj *sp, obj *hp, const char **mod)
{
  const char **ent;
  /* make sure we are called in a clean vm state */
  assert(r == cxg_regs); assert(sp-r == VM_REGC); /* k, ra (for temp use) */
  /* go over module entries and install/execute */
  for (ent = mod; ent[0] != NULL || ent[1] != NULL; ent += 2) {
    const char *name = ent[0], *data = ent[1];
    /* fprintf(stderr, "## initializing: %s\n%s\n", name?name:"NULL", data); */
    if (name != 0 && name[0] == 'S' && name[1] == 0) {
      /* 'syntax' entry: skip prefix */
      ent += 1; name = ent[0], data = ent[1];
      assert(name != 0); assert(data != 0);
    } else if (name != 0 && name[0] == 'C' && name[1] == 0) {
      /* 'command' entry: skip prefix */
      ent += 1; name = ent[0], data = ent[1];
      assert(name == 0); assert(data != 0);
    } else if (name != 0 && name[0] == 'P' && name[1] == 0) {
      /* 'procedure' entry: make closure and install */
      ent += 1; name = ent[0], data = ent[1];
      assert(name != 0); assert(data != 0);
      /* install code */
      ra = symbol_obj(internsym((char*)name));
      hp = rds_global_loc(r, sp, hp); /* ra->ra */
      spush(ra); assert(is_box(ra));
      ra = hiport_string_obj(sp-r, sialloc((char*)data, (int)strlen(data), NULL));
      hp = rds_seq(r, sp, hp);  /* ra=port => ra=revcodelist/eof */
      if (!is_eof(ra)) hp = revlist2vec(r, sp, hp); /* ra => ra */
      if (!is_eof(ra)) hp = close0(r, sp, hp); /* ra => ra */
      if (!is_eof(ra)) box_ref(spop()) = ra;
      continue;
    } else if (name != 0 && name[0] == 'B' && name[1] == 0) {
      /* 'builtin' entry: install itself into location */
      obj sym, val, bnd, al;
      ent += 1; name = ent[0], data = ent[1];
      assert(name != 0);
      sym = symbol_obj(internsym((char*)name));
      val = data ? symbol_obj(internsym((char*)data)) : sym;
      /* look for dst binding (we allow redefinition) */
      for (bnd = 0, al = cx_tansformers; al != null_obj(); al = pair_cdr(al)) {
        obj ael = pair_car(al);
        if (pair_car(ael) != sym) continue;
        bnd = ael; break;
      }
      /* add new binding */
      if (!bnd) { /* acons (sym . #f) */
        hreserve(pair_bsz()*2, sp-r);
        *--hp = bool_obj(0); *--hp = sym;
        bnd = hend_pair();
        *--hp = cx_tansformers; *--hp = bnd;
        cx_tansformers = hend_pair();
      }
      pair_cdr(bnd) = val;
      continue;    
    } else if (name != 0 && name[0] == 'A' && name[1] == 0) {
      /* 'alias' entry: copy transformer */
      obj oldsym, sym, oldbnd, oldden, bnd, al;
      struct intgtab_entry *pe;
      ent += 1; name = ent[0], data = ent[1];
      assert(name != 0); assert(data != 0);
      /* look for dst binding (we allow redefinition) */
      oldsym = symbol_obj(internsym((char*)data));
      sym = symbol_obj(internsym((char*)name));
      for (oldbnd = 0, al = cx_tansformers; al != null_obj(); al = pair_cdr(al)) {
        obj ael = pair_car(al);
        if (pair_car(ael) != oldsym) continue;
        oldbnd = ael; break;
      }
      oldden = oldbnd ? pair_cdr(oldbnd) : 0;
      /* missing binding could be an auto-installed integrable */
      if (!oldden && (pe = lookup_integrable(get_symbol(oldsym)))) {
        oldden = mkintegrable(pe);
      }
      /* we should have it now */
      assert(oldden); if (!oldden) continue;
      /* look for existing binding (we allow redefinition) */
      for (bnd = 0, al = cx_tansformers; al != null_obj(); al = pair_cdr(al)) {
        obj ael = pair_car(al);
        if (pair_car(ael) != sym) continue; 
        bnd = ael; break;
      }
      /* or add new binding */
      spush(oldden); /* protect from gc */
      if (!bnd) { /* acons (sym . #f) */
        hreserve(pair_bsz()*2, sp-r);
        *--hp = bool_obj(0); *--hp = sym;
        bnd = hend_pair();
        *--hp = cx_tansformers; *--hp = bnd;
        cx_tansformers = hend_pair();
      }
      pair_cdr(bnd) = spop(); /* oldden */
      continue;    
    } else if (name != 0 && name[0] == 'K' && name[1] == 0) {
      /* special entry for cx_continuation_adapter_code */
      ent += 1; name = ent[0], data = ent[1];
      assert(name == 0); assert(data != 0);
      ra = hiport_string_obj(sp-r, sialloc((char*)data, (int)strlen(data), NULL));
      hp = rds_seq(r, sp, hp);  /* ra=port => ra=revcodelist/eof */
      if (!is_eof(ra)) hp = revlist2vec(r, sp, hp); /* ra => ra */
      assert(!is_eof(ra));
      cx_continuation_adapter_code = ra;
      /* while we are here: the procedure a failure object carries as the return
       * frame at the top of its stack image, so that invoking one halts cleanly
       * instead of resuming a dead computation. Its code is a bare halt. */
      hreserve(vector_bsz(1) + procedure_bsz(1), sp - r);
      *--hp = glue(cx_ins_2D, halt);
      ra = hend_vector(1);
      *--hp = ra;
      cx_failure_halt_closure = hend_procedure(1);
      continue;
    }
    /* skipped prefix or no prefix */
    if (name != NULL) {
      /* install sexp-encoded syntax-rules as a transformer */
      obj sym = symbol_obj(internsym((char*)name));
      obj al = cx_tansformers, bnd = null_obj();
      assert(is_pair(al)); /* basic transformers already installed */
      /* look for existing binding (we allow redefinition) */
      while (al != null_obj()) {
        obj ael = pair_car(al);
        if (pair_car(ael) != sym) { al = pair_cdr(al); continue; }
        bnd = ael; break;
      }
      /* or add new binding */
      if (bnd == null_obj()) { /* acons (sym . #f) */
        hreserve(pair_bsz()*2, sp-r);
        *--hp = bool_obj(0); *--hp = sym;
        bnd = hend_pair();
        *--hp = cx_tansformers; *--hp = bnd;
        cx_tansformers = hend_pair();
      }
      /* sexp-decode data into the cdr of the binding */
      spush(bnd); /* protect from gc */
      ra = hiport_string_obj(sp-r, sialloc((char*)data, (int)strlen(data), NULL));
      hp = rds_sexp(r, sp, hp);  /* ra=port => ra=sexp/eof */      
      bnd = spop();
      assert(is_pair(bnd) && (is_pair(ra) || is_symbol(ra)));
      pair_cdr(bnd) = ra;
    } else {
      /* execute code-encoded thunk */
      ra = hiport_string_obj(sp-r, sialloc((char*)data, (int)strlen(data), NULL));
      hp = rds_seq(r, sp, hp);  /* ra=port => ra=revcodelist/eof */
      if (!is_eof(ra)) hp = revlist2vec(r, sp, hp); /* ra => ra */
      if (!is_eof(ra)) hp = close0(r, sp, hp); /* ra => ra */
      assert(!is_eof(ra));
      /* ra is a thunk closure to execute */
      hp = vm_execute_thunk_closure(r, sp, hp); /* ra => ra (result) */
      sp = r + VM_REGC; /* the vm has emptied its stack */
    }
  }
  return hp;
}

/* hand-coded! */
char *i_code[] = {

  /* initialize *transformers* with xpand builtins */
  "B", "syntax-quote", 0,
  "B", "quote", 0,
  "B", "set!", 0,
  "B", "set&", 0,
  "B", "if", 0,
  "B", "lambda", 0,
  "B", "lambda*", 0,
  "B", "letcc", 0,
  "B", "withcc", 0,
  "B", "body", 0,
  "B", "begin", 0,
  "B", "define", 0,
  "B", "define-syntax", 0,
  "B", "syntax-lambda", 0,
  "B", "syntax-rules", 0,
  "B", "syntax-length", 0,
  "B", "syntax-error", 0,
  "B", "define-library", 0,
  "B", "import", 0,
  "B", "...", 0,
  "B", "_", 0,

  /* initialize current port variables */
  "C", 0,
  "P10Psi" "P11Pso" "P12Pse",

  /* internal continuation switch code */
  "P", "%dynamic-state-reroot!",
  "%1.0,,#0.0,&1{%1.0,yq~?{${.2d,:0^[01}.0ad,.1aa,y,.1,.3c,.1sa.3,.1sdf,."
  "4san,.4sd.3sy_1.0[30}]1}.!0.0^_1[11",

  /* bytecode explained: see doc/internals/notes.md [4] */
  "P", "dynamic-wind",
  "%3y,${.2,.6%x,.5%xcc,@(y22:%25dynamic-state-reroot!)[01}.0,&1{,${:0,@("
  "y22:%25dynamic-state-reroot!)[01}_!K6},.3,@(y16:call-with-values)[42",

  /* bytecode explained: see doc/internals/notes.md [5] */
  "K", 0, 
  "k!,${:0,@(y22:%25dynamic-state-reroot!)[01}_!k!%%",

  0, 0, 0
};

/* protects registers from r to sp=r+2; returns new hp */
static obj *init_modules(obj *r, obj *sp, obj *hp)
{
  extern char* i_code[]; /* i.c */
  extern char* s_code[]; /* s.c */
  extern char* t_code[]; /* t.c */
  hp = init_module(r, sp, hp, (const char **)i_code);
  hp = init_module(r, sp, hp, (const char **)s_code);
  hp = init_module(r, sp, hp, (const char **)t_code);
  return hp;
}
