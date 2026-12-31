/* i_threads.c -- green threads: preemption at calls and switching between threads [cco] */

/* Included by i.c. A suspended thread is a continuation, so all that is needed
 * from the vm is a way to interrupt a running thread, and to resume or start
 * another one without running dynamic-wind thunks. The scheduler is written in
 * scheme: lib/srfi/18.sld. See doc/internals/notes.md [51] */

static obj cx_preempt_handler; /* thunk called when fuel runs out, or #f */
static obj cx_preempt_return;  /* closure with preret as its code */
static obj *thread_globv[] = { &cx_preempt_handler, &cx_preempt_return };
static cxroot_t thread_root = { sizeof(thread_globv)/sizeof(obj *), thread_globv, NULL };

/* fuel ran out in callsubi(), so rd is the procedure to call, ac is the argument
 * count, and the arguments are on the stack; call the handler first. The call is
 * kept as a frame that preret returns to; it fits in the red zone */
define_instrhelper(cxi_preempt) {
  vm_fuel = vm_quantum;
  if (vm_quantum != VM_NO_PREEMPT && cx_preempt_handler != bool_obj(0) && !in_failure_handler) {
    spush(ac); spush(rd);
    spush(cx_preempt_return); spush(fixnum_obj(0));
    rd = cx_preempt_handler; ac = fixnum_obj(0); /* argc */
  }
  rx = fixnum_obj(0);
  retfromi(); /* enters rd at rx, as callsubi() does, but with no checks */
}

/* the handler has returned: go on with the interrupted call */
define_instruction(preret) {
  rd = spop(); ac = spop(); rx = fixnum_obj(0);
  retfromi();
}

/* (%set-preempt-handler! thunk-or-#f) */
define_instruction(setpre) {
  if (ac != bool_obj(0)) ckx(ac);
  cx_preempt_handler = ac;
  ac = void_obj();
  gonexti();
}

/* (%set-quantum! n): call the handler at every n-th call; 0: never */
define_instruction(setqtm) {
  ckk(ac);
  vm_quantum = vm_fuel = (ac == fixnum_obj(0)) ? VM_NO_PREEMPT : (int)get_fixnum(ac);
  ac = void_obj();
  gonexti();
}

/* (%thread-resume k): go to a continuation in its own dynamic state */
define_instruction(thrres) {
  ckx(ac);
  if (procedure_ref(ac, 0) != cx_continuation_adapter_code) failactype("continuation");
  cx_dynamic_state = procedure_ref(ac, 1);
  in_failure_handler = 0; vm_fuel = vm_quantum;
  spush(bool_obj(1)); /* the value it gets */
  goi(wckr);
}

/* (%thread-launch thunk): call a thunk that never returns, on an empty stack
 * and in a new dynamic state that has no winders */
define_instruction(thrlch) {
  ckx(ac);
  hp_reserve(pair_bsz());
  *--hp = null_obj();
  *--hp = bool_obj(0);
  cx_dynamic_state = hend_pair();
  in_failure_handler = 0; vm_fuel = vm_quantum;
  rd = ac; rx = fixnum_obj(0); ac = fixnum_obj(0); /* argc */
  sp = r + VM_REGC;
  spush(cx_failure_halt_closure); spush(fixnum_obj(0));
  retfromi();
}

/* (%sleep-ms n) */
define_instruction(slpms) {
  ckk(ac);
#ifdef _WIN32
  Sleep((DWORD)get_fixnum(ac));
#else
  { struct timespec ts; long n = (long)get_fixnum(ac);
    ts.tv_sec = n / 1000; ts.tv_nsec = (n % 1000) * 1000000L;
    nanosleep(&ts, NULL); } /* may be cut short by a signal */
#endif
  ac = void_obj();
  gonexti();
}

static const char *thread_code[] = {
  /* the one in i_code, with a check added: a continuation of another thread is
   * in a tree of dynamic states that does not lead to the current one */
  "P", "%dynamic-state-reroot!",
  "%1.0,,#0.0,&1{%1.0,yq~?{.0du?{'(s38:continuation belongs to another thread"
  "),@(y5:error)[11}${.2d,:0^[01}.0ad,.1aa,y,.1,.3c,.1sa.3,"
  ".1sdf,.4san,.4sd.3sy_1.0[30}]1}.!0.0^_1[11",

  0, 0, 0
};

static obj *init_module(obj *r, obj *sp, obj *hp, const char **mod);

/* protects registers from r to sp; returns new hp */
static obj *init_threads(obj *r, obj *sp, obj *hp)
{
  cx_preempt_handler = cx_preempt_return = bool_obj(0);
  thread_root.next = cxg_rootp; cxg_rootp = &thread_root;
  hreserve(vector_bsz(2) + procedure_bsz(1), sp - r);
  *--hp = glue(cx_ins_2D, halt); /* not reached; is_procedure() wants two words */
  *--hp = glue(cx_ins_2D, preret);
  ra = hend_vector(2);
  *--hp = ra;
  cx_preempt_return = hend_procedure(1);
  return init_module(r, sp, hp, thread_code);
}
