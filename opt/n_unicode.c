/* n_unicode.c -- unicode strings and io/sys interfaces */

/* decode one code-point starting at *sp, advance *sp, return code-point or 0xFFFD on error
 * NB: always advances *sp by at least 1 byte; does basic checks for broken utf-8 encoding, 
 * but pays no special attention to overlong utf-8 sequences and/or reserved code points */
/* TODO: exclude surrogates and other invalid code points (need a map for that?) */ 
int udecode_check(const char **sp)
{
  const unsigned char *s = (const unsigned char *)*sp; int c;
  if (s[0] < 0x80) { /* 1 byte */
    *sp = (const char *)s + 1;
    return s[0];
  } else if ((s[0] & 0xE0) == 0xC0) { /* 2 byte */
    if ((s[1] & 0xC0) != 0x80) goto err;
    c = ((s[0] & 0x1F) << 6) | (s[1] & 0x3F);
    *sp = (const char *)s + 2;
    return c;
  } else if ((s[0] & 0xF0) == 0xE0) { /* 3 byte */
    if ((s[1] & 0xC0) != 0x80 || (s[2] & 0xC0) != 0x80) goto err;
    c = ((s[0] & 0x0F) << 12) | ((s[1] & 0x3F) << 6) | (s[2] & 0x3F);
    *sp = (const char *)s + 3;
    return c;
  } else if ((s[0] & 0xF8) == 0xF0) { /* 4 byte */
    if ((s[1] & 0xC0) != 0x80 || (s[2] & 0xC0) != 0x80 
     || (s[3] & 0xC0) != 0x80) goto err;
    c = ((s[0] & 0x07) << 18) | ((s[1] & 0x3F) << 12)
      | ((s[2] & 0x3F) << 6)  | (s[3] & 0x3F);
    if (c > 0x10FFFF) goto err;
    *sp = (const char *)s + 4;
    return c;
  }
err:
  *sp += 1; 
  return 0xFFFD;
}

/* decodes legal utf-8 as well as any other encoded sequences for code points up to 21 bits 
 * (0 to U+001FFFFF); do not use on broken encoding: it can step over \0 byte if it is a (bad) 
 * payload byte and thus read past end of line. Returns next cp, including encoded U+FFFD */
int udecode(const char **sp) 
{ /* very fast, but does not detect any errors whatsoever */
  const unsigned char *s = (const unsigned char*)*sp; 
  unsigned long c; unsigned t = *s >> 4; 
  c =  (unsigned long)(*s & t["\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\0\0\0\0\x1f\x1f\x0f\x07"]) 
    << t["\0\0\0\0\0\0\0\0\0\0\0\0\x06\x06\x0c\x12"];
  s += t["\1\1\1\1\1\1\1\1\0\0\0\0\1\1\1\1"];
  c |= (unsigned long)(*s & t["\0\0\0\0\0\0\0\0\0\0\0\0\x3f\x3f\x3f\x3f"]) 
    << t["\0\0\0\0\0\0\0\0\0\0\0\0\0\0\x06\x0c"];
  s += t["\0\0\0\0\0\0\0\0\0\0\0\0\1\1\1\1"];
  c |= (unsigned long)(*s & t["\0\0\0\0\0\0\0\0\0\0\0\0\0\0\x3f\x3f"]) 
    << t["\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\x06"];
  s += t["\0\0\0\0\0\0\0\0\0\0\0\0\0\0\1\1"];
  c |= (unsigned long)(*s & t["\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\x3f"]);
  s += t["\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\1"];
  *sp = (const char *)s; return (int)c;
}

/* encodes legal unicode as well as other code points up to 21 bits long (0 to U+001FFFFF) 
 * if char is out of range, *buf is set to 0 and 0 is returned */
int uencode(char *buf, int ch)
{ /* very fast, but does not detect any errors whatsoever */
  unsigned long c = (unsigned long)ch; unsigned char *s = (unsigned char *)buf;
  int t = (int)!!(c & ~0x7fL) + (int)!!(c & ~0x7ffL) + (int)!!(c & ~0xffffL) + (int)!!(c & ~0x1fffffL);
  *s = (unsigned char)(((c >> t["\0\0\0\x12\0"]) & t["\0\0\0\x07\0"]) | t["\0\0\0\xf0\0"]);
  s += (unsigned char)(t["\0\0\0\1\0"]);
  *s = (unsigned char)(((c >> t["\0\0\x0c\x0c\0"]) & t["\0\0\x0f\x3f\0"]) | t["\0\0\xe0\x80\0"]);
  s += (unsigned char)(t["\0\0\1\1\0"]);
  *s = (unsigned char)(((c >> t["\0\x06\x06\x06\0"]) & t["\0\x1f\x3f\x3f\0"]) | t["\0\xc0\x80\x80\0"]);
  s += (unsigned char)(t["\0\1\1\1\0"]);
  *s = (unsigned char)(((c & t["\x7f\x3f\x3f\x3f\0"])) | t["\0\x80\x80\x80\0"]);
  s += (unsigned char)(t["\1\1\1\1\0"]);
  return (int)(s - (unsigned char *)buf); 
}

/* put unicode char c as utf-8 to pcb */
static int cbputu8c(int c, cbuf_t* pcb) {
  if (pcb->fill + 5 > pcb->end) cbgrow(pcb, 5);
  pcb->fill += uencode(pcb->fill, c);
  return c;
}

/* calc length of utf-8 sequence by the code point */
static int charlen(int c) { return 1 + (c > 0x7f) + (c > 0x7ff) + (c > 0xffff); }

/* calc length of utf-8 sequence by its first byte */
#define utfb0tobc(c) ((c >> 3)["\1\1\1\1\1\1\1\1\1\1\1\1\1\1\1\1\0\0\0\0\0\0\0\0\2\2\2\2\3\3\4\0"])

/* decode one code point within [*sp, e): anything broken or truncated yields
 * 0xFFFD and one byte of progress -- see notes.md [35] [cco] */
static int udecode_bounded(const char **sp, const char *e)
{
  int bc = utfb0tobc(*(const unsigned char *)*sp);
  if (bc == 0 || bc > (int)(e - *sp)) { *sp += 1; return 0xFFFD; }
  return udecode_check(sp);
}

/* advance s by n valid UTF-8 sequences */
char *uadvance(const char *s, int n)
{
  while (n-- > 0) {
    int bc = utfb0tobc(*(const unsigned char *)s); assert(bc); s += bc;
  }
  return (char *)s;
}

/* allocate a new string block, containing utf-8 encoding of char c, repeated n times */
int *makesdata(int n, int c)
{
  char buf[4], *s, *end;
  int len = (c < 0x80) ? (buf[0] = c, 1) : uencode(buf, c);
  int bc = n*len, *pb = cxm_cknull(malloc(sizeof(int)*2+bc+1), "malloc(string)");
  pb[0] = n, pb[1] = bc;
  s = sdatachars(pb), end = s + bc;
  if (len == 1) memset(s, buf[0], bc);
  else for (; s < end; s += len) memcpy(s, buf, len);
  *end = 0;
  return pb;
}

/* retrieve code point at index i, decoding utf-8 */
int sdataget(const int *pb, int i)
{
  const char *s, *si;
  assert(pb && i >= 0 && i < pb[0]);
  s = sdatachars(pb);
  if (pb[0] == pb[1]) return ((const unsigned char *)s)[i];
  si = uadvance(s, i);
  return udecode(&si);
}

/* replace code point at index i to c, possibly realloc *ppb */
int *sdataput(int *pb, int i, int c)
{
  int oldlen, len, oldbc, bc, ioff, ipoff, eoff;
  char buf[4], *s, *si, *e, *sip1;
  assert(pb && i >= 0 && i < pb[0]);
  s = sdatachars(pb);
  if (pb[0] == pb[1] && c < 0x80) { s[i] = c; return pb; }
  si = uadvance(s, i);
  sip1 = uadvance(si, 1);
  oldlen = (int)(sip1 - si), len = uencode(buf, c);
  if (len == oldlen) { memcpy(si, buf, len); return pb; }
  oldbc  = pb[1]; bc = oldbc + len - oldlen; e = s + oldbc;
  if (bc < oldbc) memmove(si+len, sip1, e-sip1+1);
  ioff = (int)(si - s); ipoff = (int)(sip1 - s); eoff = (int)(e - s);
  pb = cxm_cknull(realloc(pb, sizeof(int)*2 + bc + 1), "realloc(sdataput)");
  s = sdatachars(pb); 
  si = s + ioff; sip1 = s + ipoff; e = s + eoff;
  if (bc > oldbc) memmove(si+len, sip1, e-sip1+1); 
  memcpy(si, buf, len);
  pb[1] = bc;
  return pb;
}

/* make a string block from a zero-terminated utf-8 string */
int *newsdata(const char *cstr)
{
  return newsdatan(cstr, (int)strlen(cstr));
}

/* make a string block from a utf-8 string of n bytes */
int *newsdatan(const char *cstr, int nb)
{
  int n = 0, bc = 0, *pb, diff = 0; 
  const char *s, *e;
  assert(cstr); assert(nb >= 0); 
  s = cstr, e = s + nb;
  while (s < e) {
    const char *s0 = s;
    int c = udecode_bounded(&s, e), len = charlen(c); ++n;
    /* [cco] a bad byte grows to an encoded U+FFFD, an overlong sequence shrinks */
    if (len != (int)(s - s0)) ++diff;
    bc += len; 
  }
  pb = cxm_cknull(malloc(sizeof(int)*2 + bc + 1), "malloc(string)");
  pb[0] = n; pb[1] = bc;
  if (diff) { /* copy with replacements */
    char *d = sdatachars(pb);
    s = cstr;
    while (s < e) d += uencode(d, udecode_bounded(&s, e));
    assert(d-sdatachars(pb) == pb[1]);
    *d = 0;
  } else { /* copy verbatim */
    char *str = sdatachars(pb);
    memcpy(str, cstr, bc);
    str[bc] = 0;
  }
  return pb;
}

int *subsdata(const int *d, int fromc, int toc)
{
  char *s, *sf, *st; int bc, *pb;
  assert(d && fromc >= 0 && toc >= fromc && toc <= d[0]);
  s = sdatachars(d);
  if (d[0] == d[1]) {
    sf = s + fromc; bc = toc-fromc; 
  } else {
    sf = (char *)uadvance(s, fromc); st = (char *)uadvance(sf, toc-fromc); bc = (int)(st-sf);
  }
  pb = cxm_cknull(malloc(sizeof(int)*2 + bc + 1), "malloc(string)");
  pb[0] = toc-fromc; pb[1] = bc; s = sdatachars(pb);
  memcpy(s, sf, bc); s[bc] = 0;
  return pb;
}

/* most bytes in a string: a sum of byte counts is an int, with room for the header [cco] */
#define SDATA_BC_MAX (INT_MAX-64)

int *catsdata(const int *d0, const int *d1)
{
  int l0 = d0[0], l1 = d1[0], n0 = d0[1], n1 = d1[1], n, *d; 
  char *s0, *s1, *s; 
  if (l1 > FIXNUM_MAX - l0 || n1 > SDATA_BC_MAX - n0) return NULL; /* too long */
  n = n0+n1; d = cxm_cknull(malloc(sizeof(int)*2 + n + 1), "malloc(string)");
  d[0] = l0+l1; d[1] = n; s = sdatachars(d); s0 = sdatachars(d0); s1 = sdatachars(d1);
  memcpy(s, s0, n0); memcpy(s+n0, s1, n1); s[n] = 0;
  return d;
}

int *dupsdata(const int *d)
{
  int *d1 = cxm_cknull(malloc(sizeof(int)*2 + d[1] + 1), "malloc(string)");
  d1[0] = d[0]; d1[1] = d[1];
  memcpy(sdatachars(d1), sdatachars(d), d[1]+1);
  return d1;
}

int *mapsdata(const int *d, int (*f)(int))
{
  cbuf_t *pcb = newcb(); int n = sdatalen(d), *d1;
  const char *s = sdatachars(d);
  while (n-- > 0) {
    int c = (*f)(udecode(&s));
    if (c < 0x80) cbputc(c, pcb);
    else cbputu8c(c, pcb); 
  }
  n = (int)cblen(pcb);
  d1 = cxm_cknull(malloc(sizeof(int)*2 + n + 1), "malloc(string)");
  d1[0] = d[0]; d1[1] = n;
  memcpy(sdatachars(d1), cbdata(pcb), n + 1);
  freecb(pcb);
  return d1;
}

int sdatacmp(const int *d1, const int *d2)
{
  int bc1 = d1[1], bc2 = d2[1]; 
  char *s1 = sdatachars(d1), *s2 = sdatachars(d2);
  int cmp = memcmp(s1, s2, bc1 < bc2 ? bc1 : bc2);
  if (cmp != 0) return cmp;
  if (bc1 < bc2) return -1;
  if (bc1 > bc2) return 1;
  return 0;
}

int sdatacmp_ci(const int *d1, const int *d2)
{
  int bc1 = d1[1], bc2 = d2[1]; 
  char *s1 = sdatachars(d1), *e1 = s1 + bc1;
  char *s2 = sdatachars(d2), *e2 = s2 + bc2; 
  while (s1 < e1 && s2 < e2) {
    int c1 = utofold(udecode((const char **)&s1));
    int c2 = utofold(udecode((const char **)&s2));
    if (c1 < c2) return -1; if (c1 > c2) return 1;
  }
  /*[cco] equal characters may differ in length, as U+212A and k do */
  if (s2 < e2) return -1;
  if (s1 < e1) return 1;
  return 0;
}

unsigned long sdatahash(const int *d) {
  const char *s = sdatachars(d); /* just hash bytes */
  unsigned long i = 0, l = (unsigned long)d[1], h = l;
  /* FNV-1a, see the 8-bit version in n.c [cco] */
  while (i < l) h = (h ^ (unsigned char)s[i++]) * 16777619UL;
  return h ^ (h >> 15);
}

/* decode the char that ends at *sp, moving *sp back to its start [cco] */
int udecode_back(const char **sp)
{
  const char *s = *sp;
  do --s; while ((*s & 0xC0) == 0x80);
  *sp = s;
  return udecode(&s);
}

/* put the chars of d1 over as many chars of d from index i; the result may be a new block for d [cco] */
int *sdatasplice(int *d, int i, const int *d1)
{
  const char *s = sdatachars(d), *si, *se, *e = s + d[1]; char *t; int bc, *pb;
  assert(i >= 0 && d1[0] <= d[0]-i);
  if (d == d1) return d; /* all of itself */
  if (d[0] == d[1]) si = s + i, se = si + d1[0];
  else si = uadvance(s, i), se = uadvance(si, d1[0]);
  if (se-si == d1[1]) { memcpy((char *)si, sdatachars(d1), d1[1]); return d; }
  bc = d[1] - (int)(se-si);
  if (d1[1] > SDATA_BC_MAX - bc) return NULL; /* too long */
  bc += d1[1];
  pb = cxm_cknull(malloc(sizeof(int)*2 + bc + 1), "malloc(string)");
  pb[0] = d[0]; pb[1] = bc; t = sdatachars(pb);
  memcpy(t, s, si-s); t += si-s;
  memcpy(t, sdatachars(d1), d1[1]); t += d1[1];
  memcpy(t, se, e-se+1);
  free(d);
  return pb;
}

/* make a string block from a list of chars [cco] */
int *listsdata(obj l)
{
  int n = 0, bc = 0, *pb; obj o; char *s;
  for (o = l; is_pair(o); o = pair_cdr(o), ++n) {
    if (bc > SDATA_BC_MAX - 4) return NULL; /* too long */
    bc += charlen(get_char(pair_car(o)));
  }
  pb = cxm_cknull(malloc(sizeof(int)*2 + bc + 1), "malloc(string)");
  pb[0] = n; pb[1] = bc; s = sdatachars(pb);
  for (o = l; is_pair(o); o = pair_cdr(o)) s += uencode(s, get_char(pair_car(o)));
  *s = 0; assert(s-sdatachars(pb) == bc);
  return pb;
}

/* make new sdata from a (reverse) stack of chars */
int *stringr(int sc, obj pso[])
{
  int i, bc = 0, *pb; char *s;
  assert(sc >= 0);
  for (i = 0; i < sc; ++i) { 
    obj oi = pso[i]; if (!is_char(oi)) return NULL;
    bc += charlen(get_char(oi)); 
  }
  pb = cxm_cknull(malloc(sizeof(int)*2 + bc + 1), "malloc(string)");
  pb[0] = sc; pb[1] = bc; s = sdatachars(pb);
  for (i = sc-1; i >= 0; --i) {
    obj oi = pso[i]; s += uencode(s, get_char(oi)); 
  }
  *s = 0; assert(s-sdatachars(pb) == bc);
  return pb;
}

/* append strings producing new sdata; NULL if one is not a string or the result is too long */
int *stringrcat(int sc, obj pso[])
{
  int i, n = 0, bc = 0, *pb; char *s;
  assert(sc >= 0);
  for (i = 0; i < sc; ++i) { 
    const int *di; obj oi = pso[i]; if (!is_string(oi)) return NULL;
    di = string_data(oi); 
    if (di[0] > FIXNUM_MAX - n || di[1] > SDATA_BC_MAX - bc) return NULL;
    n += di[0]; bc += di[1]; 
  }
  pb = cxm_cknull(malloc(sizeof(int)*2 + bc + 1), "malloc(string)");
  pb[0] = n; pb[1] = bc; s = sdatachars(pb);
  for (i = sc-1; i >= 0; --i) {
    obj oi = pso[i]; const int *di = string_data(oi), bci = di[1];
    memcpy(s, sdatachars(di), bci); s += bci;
  }
  *s = 0;
  return pb;
}

/* count code points between two utf-8 pointers */
int udistance(const char *u8s, const char *u8e) {
  int n = 0;
  while (u8s < u8e) { int bc = utfb0tobc(*(const unsigned char *)u8s); assert(bc); u8s += bc;  ++n; }
  return n;
}

void *umemchr(const void *s, int c, size_t spn) {
  if (c < 0x80) {
    return (void *)memchr(s, c, spn); /* glibc _Generic adds const back on */
  } else { 
    char buf[4]; int cl = uencode(buf, c);
    return msearch(s, (int)spn, buf, cl);
  }
}

/* make sure c is read via unextc on the return value next time
 * NOTE: this is an internal call, so assert its proper use in
 * relation to the preceding getc/unextc */
char *uungetch(int c, cbuf_t *pcb, char *next) {
  assert(pcb->buf <= next && next <= pcb->fill);
  /* roll pcb back and validate in case c */
  if (c != 0xFFFD) {
    /* [cco] over the sequence itself, not charlen(c) bytes: ufputc writes a null in two */
    char *prev = next - 1;
#ifndef NDEBUG
    char *p;
#endif    
    while (prev > pcb->buf && (*prev & 0xC0) == 0x80) --prev;
    assert(pcb->buf <= prev);
    assert((p = prev, udecode_check((const char **)&p)) == c && p == next); 
    return prev;
  } else {
    char *prev = next - 1;
    assert(pcb->buf <= prev);
    *prev = 0xFF; /* will trigger 0xFFFD error on next getc/unextc */
    return prev;
  }
}

int ufputc(int c, FILE *fp) {
  assert(c >= 0);
  if (!c) { /* use MUTF-8 to encode NUL */
    fputc(0xC0, fp); fputc(0x80, fp);
  } else if (c < 0x80) {
    fputc(c, fp);
  } else {
    char buf[4]; int len = uencode(buf, c);
    fwrite(buf, 1, len, fp);
  }
  return c;
}

extern int ucbputc(int c, cbuf_t* pcb)
{
  assert(c >= 0);
  return c < 0x80 ? cbputc(c, pcb) : cbputu8c(c, pcb);
}

/* start of tabgen-generated property table */
static const uint32_t uprops[] = {
  0x0000003F, 0x00000977, 0x00000E3F, 0x00002077, 0x00002169, 0x0000283F, 0x00002A69, 0x00003064,
  0x00003A69, 0x00004175, 0x00005B3F, 0x00005C69, 0x00005D3F, 0x00005E69, 0x0000616C, 0x00007B3F,
  0x00007C69, 0x00007D3F, 0x00007E69, 0x00007F3F, 0x00008577, 0x0000863F, 0x0000A077, 0x0000A169,
  0x0000AA6C, 0x0000AB3F, 0x0000AC69, 0x0000AD3F, 0x0000AE69, 0x0000B56C, 0x0000B669, 0x0000BA6C,
  0x0000BB3F, 0x0000BC69, 0x0000C075, 0x0000D769, 0x0000D875, 0x0000DF6C, 0x0000F769, 0x0000F86C,
  0x00010055, 0x0001384C, 0x0001494C, 0x00017955, 0x00017F6C, 0x00018175, 0x0001834C, 0x00018755,
  0x00018A75, 0x00018C6C, 0x00018E75, 0x0001924C, 0x00019455, 0x00019775, 0x0001996C, 0x00019C75,
  0x00019E4C, 0x0001A055, 0x0001A755, 0x0001AB4C, 0x0001AF55, 0x0001B275, 0x0001B44C, 0x0001B855,
  0x0001BA6C, 0x0001BB61, 0x0001BC55, 0x0001BE6C, 0x0001C061, 0x0001C475, 0x0001C561, 0x0001C64C,
  0x0001C861, 0x0001C94C, 0x0001CB61, 0x0001CC4C, 0x0001DD4C, 0x0001F04C, 0x0001F261, 0x0001F34C,
  0x0001F775, 0x0001F94C, 0x0002346C, 0x00023A75, 0x00023C4C, 0x00023E55, 0x0002404C, 0x00024475,
  0x0002474C, 0x0002506C, 0x00029461, 0x0002956C, 0x0002B961, 0x0002C06C, 0x0002C269, 0x0002C661,
  0x0002D269, 0x0002E06C, 0x0002E569, 0x0002EC61, 0x0002ED69, 0x0002EE61, 0x0002EF69, 0x0003456C,
  0x00034669, 0x00037055, 0x00037461, 0x00037569, 0x00037655, 0x0003783F, 0x00037A6C, 0x00037E69,
  0x00037F75, 0x0003803F, 0x00038469, 0x00038675, 0x00038769, 0x00038875, 0x00038B3F, 0x00038C75,
  0x00038D3F, 0x00038E75, 0x0003904C, 0x00039275, 0x0003A23F, 0x0003A375, 0x0003AC6C, 0x0003CF55,
  0x0003D14C, 0x0003D375, 0x0003D56C, 0x0003D855, 0x0003F06C, 0x0003F455, 0x0003F669, 0x0003F755,
  0x0003FA55, 0x0003FC4C, 0x0003FE75, 0x0004306C, 0x00046055, 0x00048269, 0x00048873, 0x00048A55,
  0x0004C155, 0x0004CF4C, 0x0005303F, 0x00053175, 0x0005573F, 0x00055961, 0x00055A69, 0x0005606C,
  0x00058969, 0x00058B3F, 0x00058D69, 0x0005903F, 0x00059169, 0x0005B061, 0x0005BE69, 0x0005BF61,
  0x0005C069, 0x0005C161, 0x0005C369, 0x0005C461, 0x0005C669, 0x0005C761, 0x0005C83F, 0x0005D061,
  0x0005EB3F, 0x0005EF61, 0x0005F369, 0x0005F53F, 0x00060669, 0x00061061, 0x00061B69, 0x00061C3F,
  0x00061D69, 0x00062061, 0x00065869, 0x00065961, 0x00066064, 0x00066A69, 0x00066E61, 0x0006D469,
  0x0006D561, 0x0006DD3F, 0x0006DE69, 0x0006E161, 0x0006E969, 0x0006ED61, 0x0006F064, 0x0006FA61,
  0x0006FD69, 0x0006FF61, 0x00070069, 0x00070E3F, 0x00071061, 0x00074069, 0x00074B3F, 0x00074D61,
  0x0007B23F, 0x0007C064, 0x0007CA61, 0x0007EB69, 0x0007F461, 0x0007F669, 0x0007FA61, 0x0007FB3F,
  0x0007FD69, 0x00080061, 0x00081869, 0x00081A61, 0x00082D69, 0x00082E3F, 0x00083069, 0x00083F3F,
  0x00084061, 0x00085969, 0x00085C3F, 0x00085E69, 0x00085F3F, 0x00086061, 0x00086B3F, 0x00087061,
  0x00088869, 0x00088961, 0x00088F3F, 0x00089869, 0x0008A061, 0x0008CA69, 0x0008D461, 0x0008E069,
  0x0008E23F, 0x0008E361, 0x0008EA69, 0x0008F061, 0x00093C69, 0x00093D61, 0x00094D69, 0x00094E61,
  0x00095169, 0x00095561, 0x00096469, 0x00096664, 0x00097069, 0x00097161, 0x0009843F, 0x00098561,
  0x00098D3F, 0x00098F61, 0x0009913F, 0x00099361, 0x0009A93F, 0x0009AA61, 0x0009B13F, 0x0009B261,
  0x0009B33F, 0x0009B661, 0x0009BA3F, 0x0009BC69, 0x0009BD61, 0x0009C53F, 0x0009C761, 0x0009C93F,
  0x0009CB61, 0x0009CD69, 0x0009CE61, 0x0009CF3F, 0x0009D761, 0x0009D83F, 0x0009DC61, 0x0009DE3F,
  0x0009DF61, 0x0009E43F, 0x0009E664, 0x0009F061, 0x0009F269, 0x0009FC61, 0x0009FD69, 0x0009FF3F,
  0x000A0161, 0x000A043F, 0x000A0561, 0x000A0B3F, 0x000A0F61, 0x000A113F, 0x000A1361, 0x000A293F,
  0x000A2A61, 0x000A313F, 0x000A3261, 0x000A343F, 0x000A3561, 0x000A373F, 0x000A3861, 0x000A3A3F,
  0x000A3C69, 0x000A3D3F, 0x000A3E61, 0x000A433F, 0x000A4761, 0x000A493F, 0x000A4B61, 0x000A4D69,
  0x000A4E3F, 0x000A5161, 0x000A523F, 0x000A5961, 0x000A5D3F, 0x000A5E61, 0x000A5F3F, 0x000A6664,
  0x000A7061, 0x000A7669, 0x000A773F, 0x000A8161, 0x000A843F, 0x000A8561, 0x000A8E3F, 0x000A8F61,
  0x000A923F, 0x000A9361, 0x000AA93F, 0x000AAA61, 0x000AB13F, 0x000AB261, 0x000AB43F, 0x000AB561,
  0x000ABA3F, 0x000ABC69, 0x000ABD61, 0x000AC63F, 0x000AC761, 0x000ACA3F, 0x000ACB61, 0x000ACD69,
  0x000ACE3F, 0x000AD061, 0x000AD13F, 0x000AE061, 0x000AE43F, 0x000AE664, 0x000AF069, 0x000AF23F,
  0x000AF961, 0x000AFD69, 0x000B003F, 0x000B0161, 0x000B043F, 0x000B0561, 0x000B0D3F, 0x000B0F61,
  0x000B113F, 0x000B1361, 0x000B293F, 0x000B2A61, 0x000B313F, 0x000B3261, 0x000B343F, 0x000B3561,
  0x000B3A3F, 0x000B3C69, 0x000B3D61, 0x000B453F, 0x000B4761, 0x000B493F, 0x000B4B61, 0x000B4D69,
  0x000B4E3F, 0x000B5569, 0x000B5661, 0x000B583F, 0x000B5C61, 0x000B5E3F, 0x000B5F61, 0x000B643F,
  0x000B6664, 0x000B7069, 0x000B7161, 0x000B7269, 0x000B783F, 0x000B8261, 0x000B843F, 0x000B8561,
  0x000B8B3F, 0x000B8E61, 0x000B913F, 0x000B9261, 0x000B963F, 0x000B9961, 0x000B9B3F, 0x000B9C61,
  0x000B9D3F, 0x000B9E61, 0x000BA03F, 0x000BA361, 0x000BA53F, 0x000BA861, 0x000BAB3F, 0x000BAE61,
  0x000BBA3F, 0x000BBE61, 0x000BC33F, 0x000BC661, 0x000BC93F, 0x000BCA61, 0x000BCD69, 0x000BCE3F,
  0x000BD061, 0x000BD13F, 0x000BD761, 0x000BD83F, 0x000BE664, 0x000BF069, 0x000BFB3F, 0x000C0061,
  0x000C0D3F, 0x000C0E61, 0x000C113F, 0x000C1261, 0x000C293F, 0x000C2A61, 0x000C3A3F, 0x000C3C69,
  0x000C3D61, 0x000C453F, 0x000C4661, 0x000C493F, 0x000C4A61, 0x000C4D69, 0x000C4E3F, 0x000C5561,
  0x000C573F, 0x000C5861, 0x000C5B3F, 0x000C5D61, 0x000C5E3F, 0x000C6061, 0x000C643F, 0x000C6664,
  0x000C703F, 0x000C7769, 0x000C8061, 0x000C8469, 0x000C8561, 0x000C8D3F, 0x000C8E61, 0x000C913F,
  0x000C9261, 0x000CA93F, 0x000CAA61, 0x000CB43F, 0x000CB561, 0x000CBA3F, 0x000CBC69, 0x000CBD61,
  0x000CC53F, 0x000CC661, 0x000CC93F, 0x000CCA61, 0x000CCD69, 0x000CCE3F, 0x000CD561, 0x000CD73F,
  0x000CDD61, 0x000CDF3F, 0x000CE061, 0x000CE43F, 0x000CE664, 0x000CF03F, 0x000CF161, 0x000CF43F,
  0x000D0061, 0x000D0D3F, 0x000D0E61, 0x000D113F, 0x000D1261, 0x000D3B69, 0x000D3D61, 0x000D453F,
  0x000D4661, 0x000D493F, 0x000D4A61, 0x000D4D69, 0x000D4E61, 0x000D4F69, 0x000D503F, 0x000D5461,
  0x000D5869, 0x000D5F61, 0x000D643F, 0x000D6664, 0x000D7069, 0x000D7A61, 0x000D803F, 0x000D8161,
  0x000D843F, 0x000D8561, 0x000D973F, 0x000D9A61, 0x000DB23F, 0x000DB361, 0x000DBC3F, 0x000DBD61,
  0x000DBE3F, 0x000DC061, 0x000DC73F, 0x000DCA69, 0x000DCB3F, 0x000DCF61, 0x000DD53F, 0x000DD661,
  0x000DD73F, 0x000DD861, 0x000DE03F, 0x000DE664, 0x000DF03F, 0x000DF261, 0x000DF469, 0x000DF53F,
  0x000E0161, 0x000E3B3F, 0x000E3F69, 0x000E4061, 0x000E4769, 0x000E4D61, 0x000E4E69, 0x000E5064,
  0x000E5A69, 0x000E5C3F, 0x000E8161, 0x000E833F, 0x000E8461, 0x000E853F, 0x000E8661, 0x000E8B3F,
  0x000E8C61, 0x000EA43F, 0x000EA561, 0x000EA63F, 0x000EA761, 0x000EBA69, 0x000EBB61, 0x000EBE3F,
  0x000EC061, 0x000EC53F, 0x000EC661, 0x000EC73F, 0x000EC869, 0x000ECD61, 0x000ECE69, 0x000ECF3F,
  0x000ED064, 0x000EDA3F, 0x000EDC61, 0x000EE03F, 0x000F0061, 0x000F0169, 0x000F2064, 0x000F2A69,
  0x000F3A3F, 0x000F3E73, 0x000F4061, 0x000F483F, 0x000F4961, 0x000F6D3F, 0x000F7161, 0x000F8469,
  0x000F8861, 0x000F983F, 0x000F9961, 0x000FBD3F, 0x000FBE69, 0x000FCD3F, 0x000FCE69, 0x000FDB3F,
  0x00100061, 0x00103769, 0x00103861, 0x00103969, 0x00103B61, 0x00104064, 0x00104A69, 0x00105061,
  0x00109064, 0x00109A61, 0x00109E69, 0x0010A075, 0x0010C63F, 0x0010C775, 0x0010C83F, 0x0010CD75,
  0x0010CE3F, 0x0010D06C, 0x0010FB69, 0x0010FC6C, 0x00110061, 0x0012493F, 0x00124A61, 0x00124E3F,
  0x00125061, 0x0012573F, 0x00125861, 0x0012593F, 0x00125A61, 0x00125E3F, 0x00126061, 0x0012893F,
  0x00128A61, 0x00128E3F, 0x00129061, 0x0012B13F, 0x0012B261, 0x0012B63F, 0x0012B861, 0x0012BF3F,
  0x0012C061, 0x0012C13F, 0x0012C261, 0x0012C63F, 0x0012C861, 0x0012D73F, 0x0012D861, 0x0013113F,
  0x00131261, 0x0013163F, 0x00131861, 0x00135B3F, 0x00135D69, 0x00137D3F, 0x00138061, 0x00139069,
  0x00139A3F, 0x0013A075, 0x0013F63F, 0x0013F86C, 0x0013FE3F, 0x00140069, 0x00140161, 0x00166D69,
  0x00166F61, 0x00168077, 0x00168161, 0x00169B3F, 0x0016A061, 0x0016EB69, 0x0016EE61, 0x0016F93F,
  0x00170061, 0x00171469, 0x00171573, 0x0017163F, 0x00171F61, 0x00173473, 0x00173569, 0x0017373F,
  0x00174061, 0x0017543F, 0x00176061, 0x00176D3F, 0x00176E61, 0x0017713F, 0x00177261, 0x0017743F,
  0x00178061, 0x0017B469, 0x0017B661, 0x0017C969, 0x0017D761, 0x0017D869, 0x0017DC61, 0x0017DD69,
  0x0017DE3F, 0x0017E064, 0x0017EA3F, 0x0017F069, 0x0017FA3F, 0x00180069, 0x00180E3F, 0x00180F69,
  0x00181064, 0x00181A3F, 0x00182061, 0x0018793F, 0x00188061, 0x0018AB3F, 0x0018B061, 0x0018F63F,
  0x00190061, 0x00191F3F, 0x00192061, 0x00192C3F, 0x00193061, 0x00193969, 0x00193C3F, 0x00194069,
  0x0019413F, 0x00194469, 0x00194664, 0x00195061, 0x00196E3F, 0x00197061, 0x0019753F, 0x00198061,
  0x0019AC3F, 0x0019B061, 0x0019CA3F, 0x0019D064, 0x0019DA69, 0x0019DB3F, 0x0019DE69, 0x001A0061,
  0x001A1C3F, 0x001A1E69, 0x001A2061, 0x001A5F3F, 0x001A6069, 0x001A6161, 0x001A7569, 0x001A7D3F,
  0x001A7F69, 0x001A8064, 0x001A8A3F, 0x001A9064, 0x001A9A3F, 0x001AA069, 0x001AA761, 0x001AA869,
  0x001AAE3F, 0x001AB069, 0x001ABE73, 0x001ABF61, 0x001AC169, 0x001ACC61, 0x001ACF3F, 0x001B0061,
  0x001B3469, 0x001B3561, 0x001B4473, 0x001B4561, 0x001B4D3F, 0x001B5064, 0x001B5A69, 0x001B7F3F,
  0x001B8061, 0x001BAA73, 0x001BAB69, 0x001BAC61, 0x001BB064, 0x001BBA61, 0x001BE669, 0x001BE761,
  0x001BF273, 0x001BF43F, 0x001BFC69, 0x001C0061, 0x001C3769, 0x001C383F, 0x001C3B69, 0x001C4064,
  0x001C4A3F, 0x001C4D61, 0x001C5064, 0x001C5A61, 0x001C7E69, 0x001C806C, 0x001C893F, 0x001C9075,
  0x001CBB3F, 0x001CBD75, 0x001CC069, 0x001CC83F, 0x001CD069, 0x001CE173, 0x001CE269, 0x001CE961,
  0x001CED69, 0x001CEE61, 0x001CF469, 0x001CF561, 0x001CF773, 0x001CF869, 0x001CFA61, 0x001CFB3F,
  0x001D006C, 0x001DC069, 0x001DE761, 0x001DF569, 0x001E0055, 0x001E966C, 0x001E9E55, 0x001F006C,
  0x001F0875, 0x001F106C, 0x001F163F, 0x001F1875, 0x001F1E3F, 0x001F206C, 0x001F2875, 0x001F306C,
  0x001F3875, 0x001F406C, 0x001F463F, 0x001F4875, 0x001F4E3F, 0x001F506C, 0x001F583F, 0x001F5975,
  0x001F5A3F, 0x001F5B75, 0x001F5C3F, 0x001F5D75, 0x001F5E3F, 0x001F5F55, 0x001F616C, 0x001F6875,
  0x001F706C, 0x001F7E3F, 0x001F806C, 0x001F8861, 0x001F906C, 0x001F9861, 0x001FA06C, 0x001FA861,
  0x001FB06C, 0x001FB53F, 0x001FB66C, 0x001FB875, 0x001FBC61, 0x001FBD69, 0x001FBE6C, 0x001FBF69,
  0x001FC26C, 0x001FC53F, 0x001FC66C, 0x001FC875, 0x001FCC61, 0x001FCD69, 0x001FD06C, 0x001FD43F,
  0x001FD66C, 0x001FD875, 0x001FDC3F, 0x001FDD69, 0x001FE06C, 0x001FE875, 0x001FED69, 0x001FF03F,
  0x001FF26C, 0x001FF53F, 0x001FF66C, 0x001FF875, 0x001FFC61, 0x001FFD69, 0x001FFF3F, 0x00200077,
  0x00200B3F, 0x00200C69, 0x00200E3F, 0x00201069, 0x0020183F, 0x00202069, 0x00202877, 0x00202A3F,
  0x00202F77, 0x00203069, 0x0020393F, 0x00203B69, 0x0020453F, 0x00204769, 0x00205F77, 0x0020603F,
  0x00207069, 0x0020716C, 0x0020723F, 0x00207469, 0x00207D3F, 0x00207F6C, 0x00208069, 0x00208D3F,
  0x0020906C, 0x00209D3F, 0x0020A069, 0x0020C13F, 0x0020D069, 0x0020DD73, 0x0020E169, 0x0020E273,
  0x0020E569, 0x0020F13F, 0x00210069, 0x00210275, 0x00210369, 0x00210775, 0x00210869, 0x00210A4C,
  0x00210C75, 0x00210E6C, 0x00211075, 0x0021136C, 0x00211469, 0x00211575, 0x00211669, 0x00211975,
  0x00211E69, 0x00212475, 0x00212569, 0x00212675, 0x00212769, 0x00212875, 0x00212969, 0x00212A75,
  0x00212E69, 0x00212F4C, 0x00213175, 0x0021346C, 0x00213561, 0x0021396C, 0x00213A69, 0x00213C6C,
  0x00213E75, 0x00214069, 0x00214555, 0x0021476C, 0x00214A69, 0x00214E6C, 0x00214F69, 0x00216075,
  0x0021706C, 0x00218061, 0x00218355, 0x00218561, 0x00218969, 0x00218C3F, 0x00219069, 0x0023083F,
  0x00230C69, 0x0023293F, 0x00232B69, 0x0024273F, 0x00244069, 0x00244B3F, 0x00246069, 0x0024B675,
  0x0024D06C, 0x0024EA69, 0x0027683F, 0x00277669, 0x0027C53F, 0x0027C769, 0x0027E63F, 0x0027F069,
  0x0029833F, 0x00299969, 0x0029D83F, 0x0029DC69, 0x0029FC3F, 0x0029FE69, 0x002B743F, 0x002B7669,
  0x002B963F, 0x002B9769, 0x002C0075, 0x002C306C, 0x002C6055, 0x002C6375, 0x002C656C, 0x002C6755,
  0x002C6E75, 0x002C714C, 0x002C744C, 0x002C776C, 0x002C7E75, 0x002C814C, 0x002CE46C, 0x002CE569,
  0x002CEB55, 0x002CEF69, 0x002CF255, 0x002CF43F, 0x002CF969, 0x002D006C, 0x002D263F, 0x002D276C,
  0x002D283F, 0x002D2D6C, 0x002D2E3F, 0x002D3061, 0x002D683F, 0x002D6F61, 0x002D7069, 0x002D713F,
  0x002D7F69, 0x002D8061, 0x002D973F, 0x002DA061, 0x002DA73F, 0x002DA861, 0x002DAF3F, 0x002DB061,
  0x002DB73F, 0x002DB861, 0x002DBF3F, 0x002DC061, 0x002DC73F, 0x002DC861, 0x002DCF3F, 0x002DD061,
  0x002DD73F, 0x002DD861, 0x002DDF3F, 0x002DE061, 0x002E0069, 0x002E023F, 0x002E0669, 0x002E093F,
  0x002E0B69, 0x002E0C3F, 0x002E0E69, 0x002E1C3F, 0x002E1E69, 0x002E203F, 0x002E2A69, 0x002E2F61,
  0x002E3069, 0x002E423F, 0x002E4369, 0x002E553F, 0x002E5D69, 0x002E5E3F, 0x002E8069, 0x002E9A3F,
  0x002E9B69, 0x002EF43F, 0x002F0069, 0x002FD63F, 0x002FF069, 0x00300077, 0x00300169, 0x00300561,
  0x0030083F, 0x00301269, 0x0030143F, 0x00301C69, 0x00301D3F, 0x00302069, 0x00302161, 0x00302A69,
  0x00302E73, 0x00303069, 0x00303161, 0x00303669, 0x00303861, 0x00303D69, 0x0030403F, 0x00304161,
  0x0030973F, 0x00309969, 0x00309D61, 0x0030A069, 0x0030A161, 0x0030FB69, 0x0030FC61, 0x0031003F,
  0x00310561, 0x0031303F, 0x00313161, 0x00318F3F, 0x00319069, 0x0031A061, 0x0031C069, 0x0031E43F,
  0x0031EF69, 0x0031F061, 0x00320069, 0x00321F3F, 0x00322069, 0x00340061, 0x004DC069, 0x004E0061,
  0x00A48D3F, 0x00A49069, 0x00A4C73F, 0x00A4D061, 0x00A4FE69, 0x00A50061, 0x00A60D69, 0x00A61061,
  0x00A62064, 0x00A62A61, 0x00A62C3F, 0x00A64055, 0x00A66E61, 0x00A66F69, 0x00A67073, 0x00A67369,
  0x00A67461, 0x00A67C69, 0x00A67F61, 0x00A68055, 0x00A69C6C, 0x00A69E61, 0x00A6F069, 0x00A6F83F,
  0x00A70069, 0x00A71761, 0x00A72069, 0x00A72255, 0x00A7306C, 0x00A73255, 0x00A7706C, 0x00A77955,
  0x00A77E55, 0x00A78861, 0x00A78969, 0x00A78B55, 0x00A78F61, 0x00A79055, 0x00A7946C, 0x00A79655,
  0x00A7AB75, 0x00A7AF4C, 0x00A7B175, 0x00A7B54C, 0x00A7C575, 0x00A7C84C, 0x00A7CB3F, 0x00A7D055,
  0x00A7D23F, 0x00A7D36C, 0x00A7D43F, 0x00A7D54C, 0x00A7DA3F, 0x00A7F26C, 0x00A7F555, 0x00A7F761,
  0x00A7F86C, 0x00A7FB61, 0x00A80669, 0x00A80761, 0x00A82869, 0x00A82D3F, 0x00A83069, 0x00A83A3F,
  0x00A84061, 0x00A87469, 0x00A8783F, 0x00A88061, 0x00A8C469, 0x00A8C561, 0x00A8C63F, 0x00A8CE69,
  0x00A8D064, 0x00A8DA3F, 0x00A8E069, 0x00A8F261, 0x00A8F869, 0x00A8FB61, 0x00A8FC69, 0x00A8FD61,
  0x00A90064, 0x00A90A61, 0x00A92B69, 0x00A93061, 0x00A95373, 0x00A9543F, 0x00A95F69, 0x00A96061,
  0x00A97D3F, 0x00A98061, 0x00A9B369, 0x00A9B461, 0x00A9C073, 0x00A9C169, 0x00A9CE3F, 0x00A9CF61,
  0x00A9D064, 0x00A9DA3F, 0x00A9DE69, 0x00A9E061, 0x00A9F064, 0x00A9FA61, 0x00A9FF3F, 0x00AA0061,
  0x00AA373F, 0x00AA4061, 0x00AA4E3F, 0x00AA5064, 0x00AA5A3F, 0x00AA5C69, 0x00AA6061, 0x00AA7769,
  0x00AA7A61, 0x00AABF69, 0x00AAC061, 0x00AAC169, 0x00AAC261, 0x00AAC33F, 0x00AADB61, 0x00AADE69,
  0x00AAE061, 0x00AAF069, 0x00AAF261, 0x00AAF669, 0x00AAF73F, 0x00AB0161, 0x00AB073F, 0x00AB0961,
  0x00AB0F3F, 0x00AB1161, 0x00AB173F, 0x00AB2061, 0x00AB273F, 0x00AB2861, 0x00AB2F3F, 0x00AB306C,
  0x00AB5B69, 0x00AB5C6C, 0x00AB6A69, 0x00AB6C3F, 0x00AB706C, 0x00ABC061, 0x00ABEB69, 0x00ABEC73,
  0x00ABED69, 0x00ABEE3F, 0x00ABF064, 0x00ABFA3F, 0x00AC0061, 0x00D7A43F, 0x00D7B061, 0x00D7C73F,
  0x00D7CB61, 0x00D7FC3F, 0x00F90061, 0x00FA6E3F, 0x00FA7061, 0x00FADA3F, 0x00FB006C, 0x00FB073F,
  0x00FB136C, 0x00FB183F, 0x00FB1D61, 0x00FB2969, 0x00FB2A61, 0x00FB373F, 0x00FB3861, 0x00FB3D3F,
  0x00FB3E61, 0x00FB3F3F, 0x00FB4061, 0x00FB423F, 0x00FB4361, 0x00FB453F, 0x00FB4661, 0x00FBB269,
  0x00FBC33F, 0x00FBD361, 0x00FD3E3F, 0x00FD4069, 0x00FD5061, 0x00FD903F, 0x00FD9261, 0x00FDC83F,
  0x00FDCF69, 0x00FDD03F, 0x00FDF061, 0x00FDFC69, 0x00FE173F, 0x00FE1969, 0x00FE1A3F, 0x00FE2069,
  0x00FE353F, 0x00FE4569, 0x00FE473F, 0x00FE4969, 0x00FE533F, 0x00FE5469, 0x00FE593F, 0x00FE5F69,
  0x00FE673F, 0x00FE6869, 0x00FE6C3F, 0x00FE7061, 0x00FE753F, 0x00FE7661, 0x00FEFD3F, 0x00FF0169,
  0x00FF083F, 0x00FF0A69, 0x00FF1064, 0x00FF1A69, 0x00FF2175, 0x00FF3B3F, 0x00FF3C69, 0x00FF3D3F,
  0x00FF3E69, 0x00FF416C, 0x00FF5B3F, 0x00FF5C69, 0x00FF5D3F, 0x00FF5E69, 0x00FF5F3F, 0x00FF6169,
  0x00FF623F, 0x00FF6469, 0x00FF6661, 0x00FFBF3F, 0x00FFC261, 0x00FFC83F, 0x00FFCA61, 0x00FFD03F,
  0x00FFD261, 0x00FFD83F, 0x00FFDA61, 0x00FFDD3F, 0x00FFE069, 0x00FFE73F, 0x00FFE869, 0x00FFEF3F,
  0x00FFFC69, 0x00FFFE3F, 0x01000061, 0x01000C3F, 0x01000D61, 0x0100273F, 0x01002861, 0x01003B3F,
  0x01003C61, 0x01003E3F, 0x01003F61, 0x01004E3F, 0x01005061, 0x01005E3F, 0x01008061, 0x0100FB3F,
  0x01010069, 0x0101033F, 0x01010769, 0x0101343F, 0x01013769, 0x01014061, 0x01017569, 0x01018F3F,
  0x01019069, 0x01019D3F, 0x0101A069, 0x0101A13F, 0x0101D069, 0x0101FE3F, 0x01028061, 0x01029D3F,
  0x0102A061, 0x0102D13F, 0x0102E069, 0x0102FC3F, 0x01030061, 0x01032069, 0x0103243F, 0x01032D61,
  0x01034B3F, 0x01035061, 0x01037B3F, 0x01038061, 0x01039E3F, 0x01039F69, 0x0103A061, 0x0103C43F,
  0x0103C861, 0x0103D069, 0x0103D161, 0x0103D63F, 0x01040075, 0x0104286C, 0x01045061, 0x01049E3F,
  0x0104A064, 0x0104AA3F, 0x0104B075, 0x0104D43F, 0x0104D86C, 0x0104FC3F, 0x01050061, 0x0105283F,
  0x01053061, 0x0105643F, 0x01056F69, 0x01057075, 0x01057B3F, 0x01057C75, 0x01058B3F, 0x01058C75,
  0x0105933F, 0x01059475, 0x0105963F, 0x0105976C, 0x0105A23F, 0x0105A36C, 0x0105B23F, 0x0105B36C,
  0x0105BA3F, 0x0105BB6C, 0x0105BD3F, 0x01060061, 0x0107373F, 0x01074061, 0x0107563F, 0x01076061,
  0x0107683F, 0x0107806C, 0x01078161, 0x0107836C, 0x0107863F, 0x0107876C, 0x0107B13F, 0x0107B26C,
  0x0107BB3F, 0x01080061, 0x0108063F, 0x01080861, 0x0108093F, 0x01080A61, 0x0108363F, 0x01083761,
  0x0108393F, 0x01083C61, 0x01083D3F, 0x01083F61, 0x0108563F, 0x01085769, 0x01086061, 0x01087769,
  0x01088061, 0x01089F3F, 0x0108A769, 0x0108B03F, 0x0108E061, 0x0108F33F, 0x0108F461, 0x0108F63F,
  0x0108FB69, 0x01090061, 0x01091669, 0x01091C3F, 0x01091F69, 0x01092061, 0x01093A3F, 0x01093F69,
  0x0109403F, 0x01098061, 0x0109B83F, 0x0109BC69, 0x0109BE61, 0x0109C069, 0x0109D03F, 0x0109D269,
  0x010A0061, 0x010A043F, 0x010A0561, 0x010A073F, 0x010A0C61, 0x010A143F, 0x010A1561, 0x010A183F,
  0x010A1961, 0x010A363F, 0x010A3869, 0x010A3B3F, 0x010A3F69, 0x010A493F, 0x010A5069, 0x010A593F,
  0x010A6061, 0x010A7D69, 0x010A8061, 0x010A9D69, 0x010AA03F, 0x010AC061, 0x010AC869, 0x010AC961,
  0x010AE569, 0x010AE73F, 0x010AEB69, 0x010AF73F, 0x010B0061, 0x010B363F, 0x010B3969, 0x010B4061,
  0x010B563F, 0x010B5869, 0x010B6061, 0x010B733F, 0x010B7869, 0x010B8061, 0x010B923F, 0x010B9969,
  0x010B9D3F, 0x010BA969, 0x010BB03F, 0x010C0061, 0x010C493F, 0x010C8075, 0x010CB33F, 0x010CC06C,
  0x010CF33F, 0x010CFA69, 0x010D0061, 0x010D283F, 0x010D3064, 0x010D3A3F, 0x010E6069, 0x010E7F3F,
  0x010E8061, 0x010EAA3F, 0x010EAB61, 0x010EAD69, 0x010EAE3F, 0x010EB061, 0x010EB23F, 0x010EFD69,
  0x010F0061, 0x010F1D69, 0x010F2761, 0x010F283F, 0x010F3061, 0x010F4669, 0x010F5A3F, 0x010F7061,
  0x010F8269, 0x010F8A3F, 0x010FB061, 0x010FC569, 0x010FCC3F, 0x010FE061, 0x010FF73F, 0x01100061,
  0x01104669, 0x01104E3F, 0x01105269, 0x01106664, 0x01107069, 0x01107161, 0x0110763F, 0x01107F69,
  0x01108061, 0x0110B969, 0x0110BD3F, 0x0110BE69, 0x0110C261, 0x0110C33F, 0x0110D061, 0x0110E93F,
  0x0110F064, 0x0110FA3F, 0x01110061, 0x01113369, 0x0111353F, 0x01113664, 0x01114069, 0x01114461,
  0x0111483F, 0x01115061, 0x01117369, 0x01117661, 0x0111773F, 0x01118061, 0x0111C073, 0x0111C161,
  0x0111C569, 0x0111CE61, 0x0111D064, 0x0111DA61, 0x0111DB69, 0x0111DC61, 0x0111DD69, 0x0111E03F,
  0x0111E169, 0x0111F53F, 0x01120061, 0x0112123F, 0x01121361, 0x01123573, 0x01123669, 0x01123761,
  0x01123869, 0x01123E61, 0x0112423F, 0x01128061, 0x0112873F, 0x01128861, 0x0112893F, 0x01128A61,
  0x01128E3F, 0x01128F61, 0x01129E3F, 0x01129F61, 0x0112A969, 0x0112AA3F, 0x0112B061, 0x0112E969,
  0x0112EB3F, 0x0112F064, 0x0112FA3F, 0x01130061, 0x0113043F, 0x01130561, 0x01130D3F, 0x01130F61,
  0x0113113F, 0x01131361, 0x0113293F, 0x01132A61, 0x0113313F, 0x01133261, 0x0113343F, 0x01133561,
  0x01133A3F, 0x01133B69, 0x01133D61, 0x0113453F, 0x01134761, 0x0113493F, 0x01134B61, 0x01134D73,
  0x01134E3F, 0x01135061, 0x0113513F, 0x01135761, 0x0113583F, 0x01135D61, 0x0113643F, 0x01136669,
  0x01136D3F, 0x01137069, 0x0113753F, 0x01140061, 0x01144269, 0x01144361, 0x01144669, 0x01144761,
  0x01144B69, 0x01145064, 0x01145A69, 0x01145C3F, 0x01145D69, 0x01145F61, 0x0114623F, 0x01148061,
  0x0114C269, 0x0114C461, 0x0114C669, 0x0114C761, 0x0114C83F, 0x0114D064, 0x0114DA3F, 0x01158061,
  0x0115B63F, 0x0115B861, 0x0115BF69, 0x0115D861, 0x0115DE3F, 0x01160061, 0x01163F69, 0x01164061,
  0x01164169, 0x01164461, 0x0116453F, 0x01165064, 0x01165A3F, 0x01166069, 0x01166D3F, 0x01168061,
  0x0116B673, 0x0116B769, 0x0116B861, 0x0116B969, 0x0116BA3F, 0x0116C064, 0x0116CA3F, 0x01170061,
  0x01171B3F, 0x01171D61, 0x01172B69, 0x01172C3F, 0x01173064, 0x01173A69, 0x01174061, 0x0117473F,
  0x01180061, 0x01183969, 0x01183C3F, 0x0118A075, 0x0118C06C, 0x0118E064, 0x0118EA69, 0x0118F33F,
  0x0118FF61, 0x0119073F, 0x01190961, 0x01190A3F, 0x01190C61, 0x0119143F, 0x01191561, 0x0119173F,
  0x01191861, 0x0119363F, 0x01193761, 0x0119393F, 0x01193B61, 0x01193D73, 0x01193E69, 0x01193F61,
  0x01194369, 0x0119473F, 0x01195064, 0x01195A3F, 0x0119A061, 0x0119A83F, 0x0119AA61, 0x0119D83F,
  0x0119DA61, 0x0119E069, 0x0119E161, 0x0119E269, 0x0119E361, 0x0119E53F, 0x011A0061, 0x011A3369,
  0x011A3561, 0x011A3F69, 0x011A483F, 0x011A5061, 0x011A9869, 0x011A9D61, 0x011A9E69, 0x011AA33F,
  0x011AB061, 0x011AF93F, 0x011B0069, 0x011B0A3F, 0x011C0061, 0x011C093F, 0x011C0A61, 0x011C373F,
  0x011C3861, 0x011C3F69, 0x011C4061, 0x011C4169, 0x011C463F, 0x011C5064, 0x011C5A69, 0x011C6D3F,
  0x011C7069, 0x011C7261, 0x011C903F, 0x011C9261, 0x011CA83F, 0x011CA961, 0x011CB73F, 0x011D0061,
  0x011D073F, 0x011D0861, 0x011D0A3F, 0x011D0B61, 0x011D373F, 0x011D3A61, 0x011D3B3F, 0x011D3C61,
  0x011D3E3F, 0x011D3F61, 0x011D4269, 0x011D4361, 0x011D4469, 0x011D4661, 0x011D483F, 0x011D5064,
  0x011D5A3F, 0x011D6061, 0x011D663F, 0x011D6761, 0x011D693F, 0x011D6A61, 0x011D8F3F, 0x011D9061,
  0x011D923F, 0x011D9361, 0x011D9769, 0x011D9861, 0x011D993F, 0x011DA064, 0x011DAA3F, 0x011EE061,
  0x011EF769, 0x011EF93F, 0x011F0061, 0x011F113F, 0x011F1261, 0x011F3B3F, 0x011F3E61, 0x011F4173,
  0x011F4269, 0x011F5064, 0x011F5A3F, 0x011FB061, 0x011FB13F, 0x011FC069, 0x011FF23F, 0x011FFF69,
  0x01200061, 0x01239A3F, 0x01240061, 0x01246F3F, 0x01247069, 0x0124753F, 0x01248061, 0x0125443F,
  0x012F9061, 0x012FF169, 0x012FF33F, 0x01300061, 0x0134303F, 0x01344069, 0x01344161, 0x01344769,
  0x0134563F, 0x01440061, 0x0146473F, 0x01680061, 0x016A393F, 0x016A4061, 0x016A5F3F, 0x016A6064,
  0x016A6A3F, 0x016A6E69, 0x016A7061, 0x016ABF3F, 0x016AC064, 0x016ACA3F, 0x016AD061, 0x016AEE3F,
  0x016AF069, 0x016AF63F, 0x016B0061, 0x016B3069, 0x016B4061, 0x016B4469, 0x016B463F, 0x016B5064,
  0x016B5A3F, 0x016B5B69, 0x016B623F, 0x016B6361, 0x016B783F, 0x016B7D61, 0x016B903F, 0x016E4075,
  0x016E606C, 0x016E8069, 0x016E9B3F, 0x016F0061, 0x016F4B3F, 0x016F4F61, 0x016F883F, 0x016F8F61,
  0x016FA03F, 0x016FE061, 0x016FE269, 0x016FE361, 0x016FE469, 0x016FE53F, 0x016FF061, 0x016FF23F,
  0x01700061, 0x0187F83F, 0x01880061, 0x018CD63F, 0x018D0061, 0x018D093F, 0x01AFF061, 0x01AFF43F,
  0x01AFF561, 0x01AFFC3F, 0x01AFFD61, 0x01AFFF3F, 0x01B00061, 0x01B1233F, 0x01B13261, 0x01B1333F,
  0x01B15061, 0x01B1533F, 0x01B15561, 0x01B1563F, 0x01B16461, 0x01B1683F, 0x01B17061, 0x01B2FC3F,
  0x01BC0061, 0x01BC6B3F, 0x01BC7061, 0x01BC7D3F, 0x01BC8061, 0x01BC893F, 0x01BC9061, 0x01BC9A3F,
  0x01BC9C69, 0x01BC9E61, 0x01BC9F69, 0x01BCA03F, 0x01CF0069, 0x01CF2E3F, 0x01CF3069, 0x01CF473F,
  0x01CF5069, 0x01CFC43F, 0x01D00069, 0x01D0F63F, 0x01D10069, 0x01D1273F, 0x01D12969, 0x01D16573,
  0x01D16769, 0x01D16D73, 0x01D1733F, 0x01D17B69, 0x01D1EB3F, 0x01D20069, 0x01D2463F, 0x01D2C069,
  0x01D2D43F, 0x01D2E069, 0x01D2F43F, 0x01D30069, 0x01D3573F, 0x01D36069, 0x01D3793F, 0x01D40075,
  0x01D41A6C, 0x01D43475, 0x01D44E6C, 0x01D4553F, 0x01D4566C, 0x01D46875, 0x01D4826C, 0x01D49C75,
  0x01D49D3F, 0x01D49E75, 0x01D4A03F, 0x01D4A275, 0x01D4A33F, 0x01D4A575, 0x01D4A73F, 0x01D4A975,
  0x01D4AD3F, 0x01D4AE75, 0x01D4B66C, 0x01D4BA3F, 0x01D4BB6C, 0x01D4BC3F, 0x01D4BD6C, 0x01D4C43F,
  0x01D4C56C, 0x01D4D075, 0x01D4EA6C, 0x01D50475, 0x01D5063F, 0x01D50775, 0x01D50B3F, 0x01D50D75,
  0x01D5153F, 0x01D51675, 0x01D51D3F, 0x01D51E6C, 0x01D53875, 0x01D53A3F, 0x01D53B75, 0x01D53F3F,
  0x01D54075, 0x01D5453F, 0x01D54675, 0x01D5473F, 0x01D54A75, 0x01D5513F, 0x01D5526C, 0x01D56C75,
  0x01D5866C, 0x01D5A075, 0x01D5BA6C, 0x01D5D475, 0x01D5EE6C, 0x01D60875, 0x01D6226C, 0x01D63C75,
  0x01D6566C, 0x01D67075, 0x01D68A6C, 0x01D6A63F, 0x01D6A875, 0x01D6C169, 0x01D6C26C, 0x01D6DB69,
  0x01D6DC6C, 0x01D6E275, 0x01D6FB69, 0x01D6FC6C, 0x01D71569, 0x01D7166C, 0x01D71C75, 0x01D73569,
  0x01D7366C, 0x01D74F69, 0x01D7506C, 0x01D75675, 0x01D76F69, 0x01D7706C, 0x01D78969, 0x01D78A6C,
  0x01D79075, 0x01D7A969, 0x01D7AA6C, 0x01D7C369, 0x01D7C46C, 0x01D7CA55, 0x01D7CC3F, 0x01D7CE64,
  0x01D7D864, 0x01D7E264, 0x01D7EC64, 0x01D7F664, 0x01D80069, 0x01DA8C3F, 0x01DA9B69, 0x01DAA03F,
  0x01DAA169, 0x01DAB03F, 0x01DF006C, 0x01DF0A61, 0x01DF0B6C, 0x01DF1F3F, 0x01DF256C, 0x01DF2B3F,
  0x01E00061, 0x01E0073F, 0x01E00861, 0x01E0193F, 0x01E01B61, 0x01E0223F, 0x01E02361, 0x01E0253F,
  0x01E02661, 0x01E02B3F, 0x01E0306C, 0x01E06E3F, 0x01E08F61, 0x01E0903F, 0x01E10061, 0x01E12D3F,
  0x01E13069, 0x01E13761, 0x01E13E3F, 0x01E14064, 0x01E14A3F, 0x01E14E61, 0x01E14F69, 0x01E1503F,
  0x01E29061, 0x01E2AE69, 0x01E2AF3F, 0x01E2C061, 0x01E2EC69, 0x01E2F064, 0x01E2FA3F, 0x01E2FF69,
  0x01E3003F, 0x01E4D061, 0x01E4EC69, 0x01E4F064, 0x01E4FA3F, 0x01E7E061, 0x01E7E73F, 0x01E7E861,
  0x01E7EC3F, 0x01E7ED61, 0x01E7EF3F, 0x01E7F061, 0x01E7FF3F, 0x01E80061, 0x01E8C53F, 0x01E8C769,
  0x01E8D73F, 0x01E90075, 0x01E9226C, 0x01E94469, 0x01E94761, 0x01E94869, 0x01E94B61, 0x01E94C3F,
  0x01E95064, 0x01E95A3F, 0x01E95E69, 0x01E9603F, 0x01EC7169, 0x01ECB53F, 0x01ED0169, 0x01ED3E3F,
  0x01EE0061, 0x01EE043F, 0x01EE0561, 0x01EE203F, 0x01EE2161, 0x01EE233F, 0x01EE2461, 0x01EE253F,
  0x01EE2761, 0x01EE283F, 0x01EE2961, 0x01EE333F, 0x01EE3461, 0x01EE383F, 0x01EE3961, 0x01EE3A3F,
  0x01EE3B61, 0x01EE3C3F, 0x01EE4261, 0x01EE433F, 0x01EE4761, 0x01EE483F, 0x01EE4961, 0x01EE4A3F,
  0x01EE4B61, 0x01EE4C3F, 0x01EE4D61, 0x01EE503F, 0x01EE5161, 0x01EE533F, 0x01EE5461, 0x01EE553F,
  0x01EE5761, 0x01EE583F, 0x01EE5961, 0x01EE5A3F, 0x01EE5B61, 0x01EE5C3F, 0x01EE5D61, 0x01EE5E3F,
  0x01EE5F61, 0x01EE603F, 0x01EE6161, 0x01EE633F, 0x01EE6461, 0x01EE653F, 0x01EE6761, 0x01EE6B3F,
  0x01EE6C61, 0x01EE733F, 0x01EE7461, 0x01EE783F, 0x01EE7961, 0x01EE7D3F, 0x01EE7E61, 0x01EE7F3F,
  0x01EE8061, 0x01EE8A3F, 0x01EE8B61, 0x01EE9C3F, 0x01EEA161, 0x01EEA43F, 0x01EEA561, 0x01EEAA3F,
  0x01EEAB61, 0x01EEBC3F, 0x01EEF069, 0x01EEF23F, 0x01F00069, 0x01F02C3F, 0x01F03069, 0x01F0943F,
  0x01F0A069, 0x01F0AF3F, 0x01F0B169, 0x01F0C03F, 0x01F0C169, 0x01F0D03F, 0x01F0D169, 0x01F0F63F,
  0x01F10069, 0x01F13075, 0x01F14A69, 0x01F15075, 0x01F16A69, 0x01F17075, 0x01F18A69, 0x01F1AE3F,
  0x01F1E669, 0x01F2033F, 0x01F21069, 0x01F23C3F, 0x01F24069, 0x01F2493F, 0x01F25069, 0x01F2523F,
  0x01F26069, 0x01F2663F, 0x01F30069, 0x01F6D83F, 0x01F6DC69, 0x01F6ED3F, 0x01F6F069, 0x01F6FD3F,
  0x01F70069, 0x01F7773F, 0x01F77B69, 0x01F7DA3F, 0x01F7E069, 0x01F7EC3F, 0x01F7F069, 0x01F7F13F,
  0x01F80069, 0x01F80C3F, 0x01F81069, 0x01F8483F, 0x01F85069, 0x01F85A3F, 0x01F86069, 0x01F8883F,
  0x01F89069, 0x01F8AE3F, 0x01F8B069, 0x01F8B23F, 0x01F90069, 0x01FA543F, 0x01FA6069, 0x01FA6E3F,
  0x01FA7069, 0x01FA7D3F, 0x01FA8069, 0x01FA893F, 0x01FA9069, 0x01FABE3F, 0x01FABF69, 0x01FAC63F,
  0x01FACE69, 0x01FADC3F, 0x01FAE069, 0x01FAE93F, 0x01FAF069, 0x01FAF93F, 0x01FB0069, 0x01FB933F,
  0x01FB9469, 0x01FBCB3F, 0x01FBF064, 0x01FBFA3F, 0x02000061, 0x02A6E03F, 0x02A70061, 0x02B73A3F,
  0x02B74061, 0x02B81E3F, 0x02B82061, 0x02CEA23F, 0x02CEB061, 0x02EBE13F, 0x02EBF061, 0x02EE5E3F,
  0x02F80061, 0x02FA1E3F, 0x03000061, 0x03134B3F, 0x03135061, 0x0323B03F, 0x0E010069, 0x0E01F03F,
  0x10FFFF3F
};

/* end of tabgen-generated property table */


/* returns 'l'=lowercase, 'u'=uppercase, 'w'=whitespace, 'a'=alpha, 0-9=digit, 
 * 'i'=extra initial, 's'=extra subsequent, -1 on error */
int uprop(int c) {
  uint32_t uc = (uint32_t)c, k; int lo, hi;
  if (uc > 0x10FFFF) return -1; k = uc << 8;
  lo = 0, hi = sizeof(uprops)/sizeof(uint32_t)-1;
  while (lo <= hi) {
    int mid = (lo + hi) >> 1;
    uint32_t mv = uprops[mid]; int mvc; 
    if (k < (mv & 0xFFFFFF00)) hi = mid-1; 
    /* mid+1 is ONE PAST THE END at the last index, which is reachable:
       the terminator entry key is 0x10FFFF and uc may equal it.  The
       garbage read made the search fail and uprop answer -1.  Stopping
       at the last entry answers from the terminator instead. [cco] */
    else if (mid+1 < (int)(sizeof(uprops)/sizeof(uint32_t))
             && k >= (uprops[mid+1] & 0xFFFFFF00)) lo = mid+1;
    else switch (mvc = (int)(mv & 0x000000FF)) {
    case '0': case '1': case '2': case '3': case '4':
    case '5': case '6': case '7': case '8': case '9':
      return mvc-'0';
    case 'd': return (int)(uc - (mv >> 8));
    case 'l': case 'u': case 'a': case 'w': case 'i': 
    case 's': case '?': 
      return mvc;
    case 'L': return (uc - (mv >> 8)) % 2 ? 'u' : 'l';
    case 'U': return (uc - (mv >> 8)) % 2 ? 'l' : 'u';
    default: assert(0);
    }
  }
  assert(0); return -1;
}

int uisspace(int c) { int p = uprop(c); return p == 'w'; }
int uislower(int c) { int p = uprop(c); return p == 'l'; }
int uisupper(int c) { int p = uprop(c); return p == 'u'; }
int uisalpha(int c) { int p = uprop(c); return p == 'l' || p == 'u' || p == 'a'; }
int uisdigit(int c) { int p = uprop(c); return 0 <= p && p <= 9; }
int udigitval(int c) { int p = uprop(c); assert(0 <= p && p <= 9); return p; }

static char inisub_map[128] = { /* ini: [a-zA-Z!$%&*:/<=>?@^_~] sub: ini + [0123456789.@+-] */
  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
  0, 1, 0, 0, 1, 1, 1, 0, 0, 0, 1, 2, 0, 2, 2, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 0, 1, 1, 1, 1,
  1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 1, 1,
  0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 1, 0,
};

/* local function that checks if c can be a part of a number and/or a clean symbol *
 * returns 1 for initial, 2 for subsequent, 0 for none of the above */
int isnumsym(int c) {
  if (0 <= c && c < 0x80) return inisub_map[c];
  switch (uprop(c)) {
    case 'l': case 'u': case 'a': case 'i': return 1;
    case 0: case 1: case 2: case 3: case 4: case 5: case 6: case 7: case 8: case 9:
    case 's': return 2;
  }
  return 0;
}

/* local procedure that checks if s[0..blen-1] is a proper syntax of a 'clean' symbol */
int cleansymname(const char *s, int blen) {
  const char *p = s, *e = s + blen; int t0 = -1;
  if (blen < 1) return 0;
  while (p < e) {
    int t = isnumsym(udecode_bounded(&p, e));
    if (!t) return false; else if (t0 < 0) t0 = t;
  }
  if (t0 == 1) return 1;
  if (s[0] == '+' || s[0] == '-') {
    if (blen == 1) return 1;
    if (blen == 2 && (s[1] == 'i' || s[1] == 'I')) return 0;
    if (blen >= 6 && (strncmp_ci(s+1, "inf.0", 5) == 0 || strncmp_ci(s+1, "nan.0", 5) == 0)) return 0;
    if (blen >= 2 && s[1] == '.' && !isdigit(s[2])) return 1; 
    if (s[1] != '.' && !isdigit(s[1])) return 1;
    return 0;
  }
  return (blen >= 2 && s[0] == '.' && !isdigit(s[1])); 
}


/* start of tabgen-generated case tables */
#define CASEIDENTITY  0x77777700 /* 0, but no fall-thru */
#define CASEPLUS_01   0x77777701 /* oscillating  0 / 1  */
#define CASEPLUS_10   0x77777710 /* oscillating  1 / 0  */
#define CASEMINUS_01  0x7777770F /* oscillating  0 / -1 */
#define CASEMINUS_10  0x777777F0 /* oscillating -1 / 0  */

static const uint64_t utolc[] = {
  0x0000000000000000, 0x0000004100000020, 0x0000005B00000000, 0x000000C000000020,
  0x000000D700000000, 0x000000D800000020, 0x000000DF00000000, 0x0000010077777710,
  0x00000130FFFFFF39, 0x0000013177777701, 0x0000013700000000, 0x0000013977777710,
  0x0000014800000000, 0x0000014A77777710, 0x00000178FFFFFF87, 0x0000017977777710,
  0x0000017E00000000, 0x00000181000000D2, 0x0000018277777710, 0x00000186000000CE,
  0x0000018777777710, 0x00000189000000CD, 0x0000018B00000001, 0x0000018C00000000,
  0x0000018E0000004F, 0x0000018F000000CA, 0x00000190000000CB, 0x0000019177777710,
  0x00000193000000CD, 0x00000194000000CF, 0x0000019500000000, 0x00000196000000D3,
  0x00000197000000D1, 0x0000019800000001, 0x0000019900000000, 0x0000019C000000D3,
  0x0000019D000000D5, 0x0000019E00000000, 0x0000019F000000D6, 0x000001A077777710,
  0x000001A6000000DA, 0x000001A777777710, 0x000001A9000000DA, 0x000001AA00000000,
  0x000001AC77777710, 0x000001AE000000DA, 0x000001AF77777710, 0x000001B1000000D9,
  0x000001B377777710, 0x000001B7000000DB, 0x000001B800000001, 0x000001B900000000,
  0x000001BC00000001, 0x000001BD00000000, 0x000001C400000002, 0x000001C577777710,
  0x000001C700000002, 0x000001C877777710, 0x000001CA00000002, 0x000001CB77777710,
  0x000001DC00000000, 0x000001DE77777710, 0x000001EF00000000, 0x000001F100000002,
  0x000001F277777710, 0x000001F6FFFFFF9F, 0x000001F7FFFFFFC8, 0x000001F877777710,
  0x00000220FFFFFF7E, 0x0000022177777701, 0x0000023300000000, 0x0000023A00002A2B,
  0x0000023B77777710, 0x0000023DFFFFFF5D, 0x0000023E00002A28, 0x0000023F00000000,
  0x0000024177777710, 0x00000243FFFFFF3D, 0x0000024400000045, 0x0000024500000047,
  0x0000024677777710, 0x0000024F00000000, 0x0000037077777710, 0x0000037300000000,
  0x0000037600000001, 0x0000037700000000, 0x0000037F00000074, 0x0000038000000000,
  0x0000038600000026, 0x0000038700000000, 0x0000038800000025, 0x0000038B00000000,
  0x0000038C00000040, 0x0000038D00000000, 0x0000038E0000003F, 0x0000039000000000,
  0x0000039100000020, 0x000003A200000000, 0x000003A300000020, 0x000003AC00000000,
  0x000003CF00000008, 0x000003D000000000, 0x000003D877777710, 0x000003EF00000000,
  0x000003F4FFFFFFC4, 0x000003F500000000, 0x000003F777777710, 0x000003F9FFFFFFF9,
  0x000003FA00000001, 0x000003FB00000000, 0x000003FDFFFFFF7E, 0x0000040000000050,
  0x0000041000000020, 0x0000043000000000, 0x0000046077777710, 0x0000048100000000,
  0x0000048A77777710, 0x000004C00000000F, 0x000004C177777710, 0x000004CE00000000,
  0x000004D077777710, 0x0000052F00000000, 0x0000053100000030, 0x0000055700000000,
  0x000010A000001C60, 0x000010C600000000, 0x000010C700001C60, 0x000010C800000000,
  0x000010CD00001C60, 0x000010CE00000000, 0x000013A0000097D0, 0x000013F000000008,
  0x000013F600000000, 0x00001C90FFFFF440, 0x00001CBB00000000, 0x00001CBDFFFFF440,
  0x00001CC000000000, 0x00001E0077777710, 0x00001E9500000000, 0x00001E9EFFFFE241,
  0x00001E9F77777701, 0x00001EFF00000000, 0x00001F08FFFFFFF8, 0x00001F1000000000,
  0x00001F18FFFFFFF8, 0x00001F1E00000000, 0x00001F28FFFFFFF8, 0x00001F3000000000,
  0x00001F38FFFFFFF8, 0x00001F4000000000, 0x00001F48FFFFFFF8, 0x00001F4E00000000,
  0x00001F59FFFFFFF8, 0x00001F5A00000000, 0x00001F5BFFFFFFF8, 0x00001F5C00000000,
  0x00001F5DFFFFFFF8, 0x00001F5E00000000, 0x00001F5FFFFFFFF8, 0x00001F6000000000,
  0x00001F68FFFFFFF8, 0x00001F7000000000, 0x00001F88FFFFFFF8, 0x00001F9000000000,
  0x00001F98FFFFFFF8, 0x00001FA000000000, 0x00001FA8FFFFFFF8, 0x00001FB000000000,
  0x00001FB8FFFFFFF8, 0x00001FBAFFFFFFB6, 0x00001FBCFFFFFFF7, 0x00001FBD00000000,
  0x00001FC8FFFFFFAA, 0x00001FCCFFFFFFF7, 0x00001FCD00000000, 0x00001FD8FFFFFFF8,
  0x00001FDAFFFFFF9C, 0x00001FDC00000000, 0x00001FE8FFFFFFF8, 0x00001FEAFFFFFF90,
  0x00001FECFFFFFFF9, 0x00001FED00000000, 0x00001FF8FFFFFF80, 0x00001FFAFFFFFF82,
  0x00001FFCFFFFFFF7, 0x00001FFD00000000, 0x00002126FFFFE2A3, 0x0000212700000000,
  0x0000212AFFFFDF41, 0x0000212BFFFFDFBA, 0x0000212C00000000, 0x000021320000001C,
  0x0000213300000000, 0x0000216000000010, 0x0000217000000000, 0x0000218300000001,
  0x0000218400000000, 0x000024B60000001A, 0x000024D000000000, 0x00002C0000000030,
  0x00002C3000000000, 0x00002C6077777710, 0x00002C62FFFFD609, 0x00002C63FFFFF11A,
  0x00002C64FFFFD619, 0x00002C6500000000, 0x00002C6777777710, 0x00002C6DFFFFD5E4,
  0x00002C6EFFFFD603, 0x00002C6FFFFFD5E1, 0x00002C70FFFFD5E2, 0x00002C7177777701,
  0x00002C7300000000, 0x00002C7500000001, 0x00002C7600000000, 0x00002C7EFFFFD5C1,
  0x00002C8077777710, 0x00002CE300000000, 0x00002CEB77777710, 0x00002CEE00000000,
  0x00002CF200000001, 0x00002CF300000000, 0x0000A64077777710, 0x0000A66D00000000,
  0x0000A68077777710, 0x0000A69B00000000, 0x0000A72277777710, 0x0000A72F00000000,
  0x0000A73277777710, 0x0000A76F00000000, 0x0000A77977777710, 0x0000A77DFFFF75FC,
  0x0000A77E77777710, 0x0000A78700000000, 0x0000A78B77777710, 0x0000A78DFFFF5AD8,
  0x0000A78E00000000, 0x0000A79077777710, 0x0000A79300000000, 0x0000A79677777710,
  0x0000A7AAFFFF5ABC, 0x0000A7ABFFFF5AB1, 0x0000A7ACFFFF5AB5, 0x0000A7ADFFFF5ABF,
  0x0000A7AEFFFF5ABC, 0x0000A7AF00000000, 0x0000A7B0FFFF5AEE, 0x0000A7B1FFFF5AD6,
  0x0000A7B2FFFF5AEB, 0x0000A7B3000003A0, 0x0000A7B477777710, 0x0000A7C4FFFFFFD0,
  0x0000A7C5FFFF5ABD, 0x0000A7C6FFFF75C8, 0x0000A7C777777710, 0x0000A7CA00000000,
  0x0000A7D000000001, 0x0000A7D100000000, 0x0000A7D677777710, 0x0000A7D900000000,
  0x0000A7F500000001, 0x0000A7F600000000, 0x0000FF2100000020, 0x0000FF3B00000000,
  0x0001040000000028, 0x0001042800000000, 0x000104B000000028, 0x000104D400000000,
  0x0001057000000027, 0x0001057B00000000, 0x0001057C00000027, 0x0001058B00000000,
  0x0001058C00000027, 0x0001059300000000, 0x0001059400000027, 0x0001059600000000,
  0x00010C8000000040, 0x00010CB300000000, 0x000118A000000020, 0x000118C000000000,
  0x00016E4000000020, 0x00016E6000000000, 0x0001E90000000022,
  /* 0x1E922 closes the Adlam range above.  tabgen dropped the last
     record's tocp and the 0x10FFFF terminator stretched +0x22 over
     every code point above the block, so char-downcase was wrong for
     all of the supplementary planes.  See emit_case in pre/tabgen.c,
     which now closes the last record itself. [cco] */
  0x0001E92200000000, 0x0010FFFF00000000
};

static const uint64_t utouc[] = {
  0x0000000000000000, 0x00000061FFFFFFE0, 0x0000007B00000000, 0x000000B5000002E7,
  0x000000B600000000, 0x000000E0FFFFFFE0, 0x000000F700000000, 0x000000F8FFFFFFE0,
  0x000000FF00000079, 0x000001007777770F, 0x00000131FFFFFF18, 0x000001327777770F,
  0x0000013800000000, 0x0000013A777777F0, 0x0000014900000000, 0x0000014B777777F0,
  0x0000017800000000, 0x0000017A777777F0, 0x0000017FFFFFFED4, 0x00000180000000C3,
  0x0000018100000000, 0x00000183777777F0, 0x0000018600000000, 0x00000188FFFFFFFF,
  0x0000018900000000, 0x0000018CFFFFFFFF, 0x0000018D00000000, 0x00000192FFFFFFFF,
  0x0000019300000000, 0x0000019500000061, 0x0000019600000000, 0x00000199FFFFFFFF,
  0x0000019A000000A3, 0x0000019B00000000, 0x0000019E00000082, 0x0000019F00000000,
  0x000001A1777777F0, 0x000001A600000000, 0x000001A8FFFFFFFF, 0x000001A900000000,
  0x000001ADFFFFFFFF, 0x000001AE00000000, 0x000001B0FFFFFFFF, 0x000001B100000000,
  0x000001B4777777F0, 0x000001B700000000, 0x000001B9FFFFFFFF, 0x000001BA00000000,
  0x000001BD777777F0, 0x000001BF00000038, 0x000001C000000000, 0x000001C5FFFFFFFF,
  0x000001C6FFFFFFFE, 0x000001C77777770F, 0x000001C9FFFFFFFE, 0x000001CA7777770F,
  0x000001CCFFFFFFFE, 0x000001CD7777770F, 0x000001DDFFFFFFB1, 0x000001DE7777770F,
  0x000001F000000000, 0x000001F2FFFFFFFF, 0x000001F3FFFFFFFE, 0x000001F47777770F,
  0x000001F600000000, 0x000001F9777777F0, 0x0000022000000000, 0x00000223777777F0,
  0x0000023400000000, 0x0000023CFFFFFFFF, 0x0000023D00000000, 0x0000023F00002A3F,
  0x000002417777770F, 0x0000024300000000, 0x00000247777777F0, 0x0000025000002A1F,
  0x0000025100002A1C, 0x0000025200002A1E, 0x00000253FFFFFF2E, 0x00000254FFFFFF32,
  0x0000025500000000, 0x00000256FFFFFF33, 0x0000025800000000, 0x00000259FFFFFF36,
  0x0000025A00000000, 0x0000025BFFFFFF35, 0x0000025C0000A54F, 0x0000025D00000000,
  0x00000260FFFFFF33, 0x000002610000A54B, 0x0000026200000000, 0x00000263FFFFFF31,
  0x0000026400000000, 0x000002650000A528, 0x000002660000A544, 0x0000026700000000,
  0x00000268FFFFFF2F, 0x00000269FFFFFF2D, 0x0000026A0000A544, 0x0000026B000029F7,
  0x0000026C0000A541, 0x0000026D00000000, 0x0000026FFFFFFF2D, 0x0000027000000000,
  0x00000271000029FD, 0x00000272FFFFFF2B, 0x0000027300000000, 0x00000275FFFFFF2A,
  0x0000027600000000, 0x0000027D000029E7, 0x0000027E00000000, 0x00000280FFFFFF26,
  0x0000028100000000, 0x000002820000A543, 0x00000283FFFFFF26, 0x0000028400000000,
  0x000002870000A52A, 0x00000288FFFFFF26, 0x00000289FFFFFFBB, 0x0000028AFFFFFF27,
  0x0000028CFFFFFFB9, 0x0000028D00000000, 0x00000292FFFFFF25, 0x0000029300000000,
  0x0000029D0000A515, 0x0000029E0000A512, 0x0000029F00000000, 0x0000034500000054,
  0x0000034600000000, 0x00000371777777F0, 0x0000037400000000, 0x00000377FFFFFFFF,
  0x0000037800000000, 0x0000037B00000082, 0x0000037E00000000, 0x000003ACFFFFFFDA,
  0x000003ADFFFFFFDB, 0x000003B000000000, 0x000003B1FFFFFFE0, 0x000003C2FFFFFFE1,
  0x000003C3FFFFFFE0, 0x000003CCFFFFFFC0, 0x000003CDFFFFFFC1, 0x000003CF00000000,
  0x000003D0FFFFFFC2, 0x000003D1FFFFFFC7, 0x000003D200000000, 0x000003D5FFFFFFD1,
  0x000003D6FFFFFFCA, 0x000003D7FFFFFFF8, 0x000003D87777770F, 0x000003F0FFFFFFAA,
  0x000003F1FFFFFFB0, 0x000003F200000007, 0x000003F3FFFFFF8C, 0x000003F400000000,
  0x000003F5FFFFFFA0, 0x000003F600000000, 0x000003F8FFFFFFFF, 0x000003F900000000,
  0x000003FBFFFFFFFF, 0x000003FC00000000, 0x00000430FFFFFFE0, 0x00000450FFFFFFB0,
  0x000004607777770F, 0x0000048200000000, 0x0000048B777777F0, 0x000004C000000000,
  0x000004C2777777F0, 0x000004CFFFFFFFF1, 0x000004D07777770F, 0x0000053000000000,
  0x00000561FFFFFFD0, 0x0000058700000000, 0x000010D000000BC0, 0x000010FB00000000,
  0x000010FD00000BC0, 0x0000110000000000, 0x000013F8FFFFFFF8, 0x000013FE00000000,
  0x00001C80FFFFE792, 0x00001C81FFFFE793, 0x00001C82FFFFE79C, 0x00001C83FFFFE79E,
  0x00001C85FFFFE79D, 0x00001C86FFFFE7A4, 0x00001C87FFFFE7DB, 0x00001C88000089C2,
  0x00001C8900000000, 0x00001D7900008A04, 0x00001D7A00000000, 0x00001D7D00000EE6,
  0x00001D7E00000000, 0x00001D8E00008A38, 0x00001D8F00000000, 0x00001E01777777F0,
  0x00001E9600000000, 0x00001E9BFFFFFFC5, 0x00001E9C00000000, 0x00001EA1777777F0,
  0x00001F0000000008, 0x00001F0800000000, 0x00001F1000000008, 0x00001F1600000000,
  0x00001F2000000008, 0x00001F2800000000, 0x00001F3000000008, 0x00001F3800000000,
  0x00001F4000000008, 0x00001F4600000000, 0x00001F5100000008, 0x00001F5200000000,
  0x00001F5300000008, 0x00001F5400000000, 0x00001F5500000008, 0x00001F5600000000,
  0x00001F5700000008, 0x00001F5800000000, 0x00001F6000000008, 0x00001F6800000000,
  0x00001F700000004A, 0x00001F7200000056, 0x00001F7600000064, 0x00001F7800000080,
  0x00001F7A00000070, 0x00001F7C0000007E, 0x00001F7E00000000, 0x00001F8000000008,
  0x00001F8800000000, 0x00001F9000000008, 0x00001F9800000000, 0x00001FA000000008,
  0x00001FA800000000, 0x00001FB000000008, 0x00001FB200000000, 0x00001FB300000009,
  0x00001FB400000000, 0x00001FBEFFFFE3DB, 0x00001FBF00000000, 0x00001FC300000009,
  0x00001FC400000000, 0x00001FD000000008, 0x00001FD200000000, 0x00001FE000000008,
  0x00001FE200000000, 0x00001FE500000007, 0x00001FE600000000, 0x00001FF300000009,
  0x00001FF400000000, 0x0000214EFFFFFFE4, 0x0000214F00000000, 0x00002170FFFFFFF0,
  0x0000218000000000, 0x00002184FFFFFFFF, 0x0000218500000000, 0x000024D0FFFFFFE6,
  0x000024EA00000000, 0x00002C30FFFFFFD0, 0x00002C607777770F, 0x00002C6200000000,
  0x00002C65FFFFD5D5, 0x00002C66FFFFD5D8, 0x00002C677777770F, 0x00002C6D00000000,
  0x00002C73FFFFFFFF, 0x00002C7400000000, 0x00002C76FFFFFFFF, 0x00002C7700000000,
  0x00002C81777777F0, 0x00002CE400000000, 0x00002CEC777777F0, 0x00002CEF00000000,
  0x00002CF3FFFFFFFF, 0x00002CF400000000, 0x00002D00FFFFE3A0, 0x00002D2600000000,
  0x00002D27FFFFE3A0, 0x00002D2800000000, 0x00002D2DFFFFE3A0, 0x00002D2E00000000,
  0x0000A641777777F0, 0x0000A66E00000000, 0x0000A681777777F0, 0x0000A69C00000000,
  0x0000A723777777F0, 0x0000A73000000000, 0x0000A733777777F0, 0x0000A77000000000,
  0x0000A77A777777F0, 0x0000A77D00000000, 0x0000A77F777777F0, 0x0000A78800000000,
  0x0000A78CFFFFFFFF, 0x0000A78D00000000, 0x0000A791777777F0, 0x0000A79400000030,
  0x0000A79500000000, 0x0000A797777777F0, 0x0000A7AA00000000, 0x0000A7B5777777F0,
  0x0000A7C400000000, 0x0000A7C8777777F0, 0x0000A7CB00000000, 0x0000A7D1FFFFFFFF,
  0x0000A7D200000000, 0x0000A7D7777777F0, 0x0000A7DA00000000, 0x0000A7F6FFFFFFFF,
  0x0000A7F700000000, 0x0000AB53FFFFFC60, 0x0000AB5400000000, 0x0000AB70FFFF6830,
  0x0000ABC000000000, 0x0000FF41FFFFFFE0, 0x0000FF5B00000000, 0x00010428FFFFFFD8,
  0x0001045000000000, 0x000104D8FFFFFFD8, 0x000104FC00000000, 0x00010597FFFFFFD9,
  0x000105A200000000, 0x000105A3FFFFFFD9, 0x000105B200000000, 0x000105B3FFFFFFD9,
  0x000105BA00000000, 0x000105BBFFFFFFD9, 0x000105BD00000000, 0x00010CC0FFFFFFC0,
  0x00010CF300000000, 0x000118C0FFFFFFE0, 0x000118E000000000, 0x00016E60FFFFFFE0,
  0x00016E8000000000, 0x0001E922FFFFFFDE,
  /* 0x1E944 closes the Adlam range above; the same defect as utolc,
     and it made char-upcase wrong over the same range. [cco] */
  0x0001E94400000000, 0x0010FFFF00000000
};

/* utotc has the same unclosed last record: 0x10FD carries CASEIDENTITY,
   which the terminator stretches to 0x10FFFF and which suppresses the
   uppercase fall-back in utotitle over that whole range.  It is left as
   generated because nothing in Scheme reaches utotitle -- Skint exposes
   no char-titlecase -- and the correct closing point cannot be read off
   the table the way the Adlam ones can.  Regenerating with the fixed
   tabgen closes it. [cco] */
static const uint64_t utotc[] = {
  0x0000000000000000, 0x000001C400000001, 0x000001C577777700, 0x000001C6FFFFFFFF,
  0x000001C700000001, 0x000001C877777700, 0x000001C9FFFFFFFF, 0x000001CA00000001,
  0x000001CB77777700, 0x000001CCFFFFFFFF, 0x000001CD00000000, 0x000001F100000001,
  0x000001F277777700, 0x000001F3FFFFFFFF, 0x000001F400000000, 0x000010D077777700,
  0x000010FB00000000, 0x000010FD77777700, 0x0010FFFF00000000
};

static const uint64_t ufold[] = {
  0x0000000000000000, 0x000000B500000307, 0x000000B600000000, 0x0000013077777700,
  0x0000013100000000, 0x0000017FFFFFFEF4, 0x0000018000000000, 0x0000034500000074,
  0x0000034600000000, 0x000003C200000001, 0x000003C300000000, 0x000003D0FFFFFFE2,
  0x000003D1FFFFFFE7, 0x000003D200000000, 0x000003D5FFFFFFF1, 0x000003D6FFFFFFEA,
  0x000003D700000000, 0x000003F0FFFFFFCA, 0x000003F1FFFFFFD0, 0x000003F200000000,
  0x000003F5FFFFFFC0, 0x000003F600000000, 0x000013A077777700, 0x000013F600000000,
  0x000013F8FFFFFFF8, 0x000013FE00000000, 0x00001C80FFFFE7B2, 0x00001C81FFFFE7B3,
  0x00001C82FFFFE7BC, 0x00001C83FFFFE7BE, 0x00001C85FFFFE7BD, 0x00001C86FFFFE7C4,
  0x00001C87FFFFE7DC, 0x00001C88000089C3, 0x00001C8900000000, 0x00001E9BFFFFFFC6,
  0x00001E9C00000000, 0x00001FBEFFFFE3FB, 0x00001FBF00000000, 0x00001FD3FFFFE3BD,
  0x00001FD400000000, 0x00001FE3FFFFE3CD, 0x00001FE400000000, 0x0000AB70FFFF6830,
  0x0000ABC000000000, 0x0000FB0500000001, 0x0000FB0600000000, 0x0010FFFF00000000
};

/* end of tabgen-generated case tables */


/* returns new char (code point), or -1 on error */
static int ucase_to(int c, const uint64_t *table, int tsize) {
  uint64_t uc = (uint64_t)c, k; int lo, hi;
  if (uc > 0x10FFFF) return -1; k = uc << 32;
  lo = 0, hi = tsize-1;
  while (lo <= hi) {
    int mid = (lo + hi) >> 1;
    uint64_t mv = table[mid]; int32_t mvc; 
    if (k < (mv & 0xFFFFFFFF00000000ULL)) hi = mid-1; 
    /* mid+1 is one past the end at the last index; see uprop. [cco] */
    else if (mid+1 < tsize
             && k >= (table[mid+1] & 0xFFFFFFFF00000000ULL)) lo = mid+1;
    else switch (mvc = (int32_t)(uint32_t)(mv & 0x00000000FFFFFFFFULL)) {
      case CASEIDENTITY: return -42; /* no fall-thru! */
      case CASEPLUS_01:  return (uc - (mv >> 32)) % 2 ? c+1 : c;
      case CASEPLUS_10:  return (uc - (mv >> 32)) % 2 ? c : c+1;
      case CASEMINUS_01: return (uc - (mv >> 32)) % 2 ? c-1 : c;
      case CASEMINUS_10: return (uc - (mv >> 32)) % 2 ? c : c-1;
      default: return c+(int)mvc;
    }
  }
  assert(0); return -1;
}

int utolower(int c) {
  return ucase_to(c, utolc, sizeof(utolc)/sizeof(uint64_t));
}

int utoupper(int c) {
  return ucase_to(c, utouc, sizeof(utouc)/sizeof(uint64_t));
}

int utotitle(int c) {
  int tc = ucase_to(c, utotc, sizeof(utotc)/sizeof(uint64_t));
  if (tc == -42) return c; /* special no-fall-back-to-uc identity case */
  return (tc != c) ? tc : ucase_to(c, utouc, sizeof(utouc)/sizeof(uint64_t)); 
}

int utofold(int c) {
  int fc = ucase_to(c, ufold, sizeof(ufold)/sizeof(uint64_t));
  if (fc == -42) return c; /* special no-fall-back-to-lc identity case */
  return (fc != c) ? fc : ucase_to(c, utolc, sizeof(utolc)/sizeof(uint64_t));
}

static int fgetu8bom(FILE *fp)
{
  int c = fgetc(fp);
  if (c == EOF) return 0;
  /* not comitted yet - just looking ahead... */
  if ((c & 0xFF) != 0xEF) { ungetc(c, fp); return 0; }
  /* now we are comitted to read all 3 bytes - partial reads can happen */
  if ((c = fgetc(fp)) == EOF || (c & 0xFF) != 0xBB) return 0;
  if ((c = fgetc(fp)) == EOF || (c & 0xFF) != 0xBF) return 0;
  /* all three bytes are there */
  return 1;
}

/* opening file with utf-8 name */
FILE *ufopen(const char* fname, const char* mode)
{
  FILE *fp;
#ifdef _WIN32
  wchar_t *wfname, wbuf[FILENAME_MAX], wmbuf[20]; int wlen, wmlen;
  wlen = MultiByteToWideChar(CP_UTF8, 0, fname, -1, NULL, 0);
  if (wlen == 0) return NULL; /* empty fname or broken utf-8 */
  if (wlen <= FILENAME_MAX) wfname = wbuf; 
  else wfname = (wchar_t*)cxm_cknull(malloc(wlen*sizeof(wchar_t)), "malloc(ufopen)");
  MultiByteToWideChar(CP_UTF8, 0, fname, -1, wfname, wlen);
  wmlen = MultiByteToWideChar(CP_UTF8, 0, mode, -1, NULL, 0);
  if (wmlen == 0 || wmlen > sizeof(wmbuf)/sizeof(wchar_t)) {
    if (wfname != wbuf) free(wfname);
    return NULL;
  }
  MultiByteToWideChar(CP_UTF8, 0, mode, -1, wmbuf, wmlen);
  fp = _wfopen(wfname, wmbuf);
  if (wfname != wbuf) free(wfname);
#else
  fp = fopen(fname, mode);
#endif
  if (fp && mode[0] == 'r' && mode[1] == 0) {
    /* text file opened for read: check for UTF8 BOM */
    fgetu8bom(fp);
  }
  return fp;
}

/* removing file with utf-8 name */
int uremove(const char *fname)
{
  int ret;
#ifdef _WIN32
  int wlen;
  wchar_t wbuf[FILENAME_MAX], *wpath;
  wlen = MultiByteToWideChar(CP_UTF8, 0, fname, -1, NULL, 0);
  if (wlen == 0) return -1; /* empty or invalid UTF-8 */
  if (wlen <= FILENAME_MAX) wpath = wbuf;
  else wpath = (wchar_t*)malloc(wlen * sizeof(wchar_t));
  if (!wpath) return -1;
  MultiByteToWideChar(CP_UTF8, 0, fname, -1, wpath, wlen);
  ret = _wremove(wpath);
  if (wpath != wbuf) free(wpath);
#else
  ret = remove(fname);
#endif
  return ret;
}

/* stat of a file with utf-8 name */
int ustat(const char *fname, stat_t *st)
{
  int ret;
#ifdef _WIN32
  int wlen;
  wchar_t wbuf[FILENAME_MAX], *wpath;
  wlen = MultiByteToWideChar(CP_UTF8, 0, fname, -1, NULL, 0);
  if (wlen == 0) return -1; /* empty or invalid UTF-8 */
  if (wlen <= FILENAME_MAX) wpath = wbuf;
  else wpath = (wchar_t*)malloc(wlen * sizeof(wchar_t));
  if (!wpath) return -1;
  MultiByteToWideChar(CP_UTF8, 0, fname, -1, wpath, wlen);
  ret = _wstat(wpath, st);
  if (wpath != wbuf) free(wpath);
#else
  ret = stat(fname, st);
#endif
  return ret;
}

/* renaming file with utf-8 name */
int urename(const char *fnold, const char *fnnew)
{
  int ret;
#ifdef _WIN32
  int wlen1, wlen2;
  wchar_t *wold, wbuf1[FILENAME_MAX], *wnew, wbuf2[FILENAME_MAX];
  wlen1 = MultiByteToWideChar(CP_UTF8, 0, fnold, -1, NULL, 0);
  wlen2 = MultiByteToWideChar(CP_UTF8, 0, fnnew, -1, NULL, 0);
  if (wlen1 == 0 || wlen2 == 0) return -1;
  if (wlen1 <= FILENAME_MAX) wold = wbuf1;
  else wold = (wchar_t*)malloc(wlen1 * sizeof(wchar_t));
  if (wlen2 <= FILENAME_MAX) wnew = wbuf2;
  else wnew = (wchar_t*)malloc(wlen2 * sizeof(wchar_t));
  if (!wold || !wnew) { ret = -1; goto out; }
  MultiByteToWideChar(CP_UTF8, 0, fnold, -1, wold, wlen1);
  MultiByteToWideChar(CP_UTF8, 0, fnnew, -1, wnew, wlen2);
  ret = _wrename(wold, wnew);
out:
  if (wold != wbuf1) free(wold);
  if (wnew != wbuf2) free(wnew);
#else
  ret = rename(fnold, fnnew);
#endif
  return ret;
}

/* utf-8 getenv */
char *ugetenv(const char *name)
{
#ifdef _WIN32
  int wlen; wchar_t wbuf[256], *wname, *wval;
  static char buf[1024]; int len;
  wlen = MultiByteToWideChar(CP_UTF8, 0, name, -1, NULL, 0);
  if (wlen == 0) return NULL;
  if (wlen <= sizeof(wbuf)/sizeof(wchar_t)) wname = wbuf;
  else wname = (wchar_t*)malloc(wlen * sizeof(wchar_t));
  if (!wname) return NULL;
  MultiByteToWideChar(CP_UTF8, 0, name, -1, wname, wlen);
  wval = _wgetenv(wname);
  if (wname != wbuf) free(wname);
  if (!wval) return NULL;
  len = WideCharToMultiByte(CP_UTF8, 0, wval, -1, buf, sizeof(buf), NULL, NULL);
  if (len == 0) return NULL;
  return buf;
#else
  return getenv(name);
#endif  
}

/* utf-8 getcwd */
const char *ugetcwd(void)
{
  static char buf[FILENAME_MAX];
#ifdef _WIN32
  static wchar_t wbuf[FILENAME_MAX], *wval; int len;
  wval = _wgetcwd(wbuf, FILENAME_MAX);  
  if (!wval) return NULL;
  len = WideCharToMultiByte(CP_UTF8, 0, wval, -1, buf, sizeof(buf), NULL, NULL);
  /* if this is a regular path that has internal separators but not at the end, add it */ 
  if (len > 0 && len < FILENAME_MAX-1 && strchr(buf, '\\') && buf[len-1] != '\\') {
    buf[len++] = '\\'; buf[len] = 0;
  }  
#else
  size_t len;
  if (getcwd(buf, FILENAME_MAX) == NULL) return NULL;
  len = strlen(buf);
  /* if this is a regular path that has internal separators but not at the end, add it */ 
  if (len > 0 && len < FILENAME_MAX-1 && strchr(buf, '/') && buf[len-1] != '/') {
    buf[len++] = '/'; buf[len] = 0;
  }  
#endif  
  return buf;
}

/* utf-8 chdir */
int uchdir(const char *path)
{
  int ret;
#ifdef _WIN32
  int wlen;
  wchar_t wbuf[FILENAME_MAX], *wpath;
  wlen = MultiByteToWideChar(CP_UTF8, 0, path, -1, NULL, 0);
  if (wlen == 0) return -1; /* empty or invalid UTF-8 */
  if (wlen <= FILENAME_MAX) wpath = wbuf;
  else wpath = (wchar_t*)malloc(wlen * sizeof(wchar_t));
  if (!wpath) return -1;
  MultiByteToWideChar(CP_UTF8, 0, path, -1, wpath, wlen);
  ret = _wchdir(wpath);
  if (wpath != wbuf) free(wpath);
#else
  ret = chdir(path);
#endif
  return ret;  
}

/* utf-8 shell command */
int usystem(const char *cmd)
{
  int ret;
#ifdef _WIN32
  int wlen;
  wchar_t wbuf[FILENAME_MAX], *wcmd;
  wlen = MultiByteToWideChar(CP_UTF8, 0, cmd, -1, NULL, 0);
  if (wlen == 0) return -1; /* empty or invalid UTF-8 */
  if (wlen <= FILENAME_MAX) wcmd = wbuf;
  else wcmd = (wchar_t*)malloc(wlen * sizeof(wchar_t));
  if (!wcmd) return -1;
  MultiByteToWideChar(CP_UTF8, 0, cmd, -1, wcmd, wlen);
  ret = _wsystem(wcmd);
  if (wcmd != wbuf) free(wcmd);
#else
  ret = system(cmd);
#endif
  return ret;
}
