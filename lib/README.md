This directory contains additional external libraries in a form of .sld files. The `srfi` subtree contains SKINT ports of the following SRFIs:

0
1
2
4*
5
6
8
9
11
13
14
16
17
19+
22
23
25
26
27*
28
29
30
31
34
35
37
38
39
41
42
43
45
46
48
51
54*
55
60
61
62
63
64
66
67
69
71
74*
78
86
87
94
95
98
99
100
101
111
112
113
115+
116
117
121
123
125
126
127
128
129+
130
131
132
133
134
135
136
137
141
143
144
145
146
151
152
153
156
158
160+
161
162
165
166
171
172
173
174
175
176
178
180+
185
189
192
193
194+
196
197
201
202
207
209
210
214
215
217
219
221
222
223
224
225
227
228
229
232
233
234
235
236
239
241
244
247
250
251
252+
253
257
259
260
263
264
266
269
270
272
273
274+
275
278+
279
282

Note: SRFIs marked with an asterisk are implemented in abridged form: parts that require support for either full Unicode or a full numerical
tower (both features are not required by R7RS Small) are omitted. SRFIs marked with a plus are implemented in abridged form in basic 
configuration, but automatically provide full functionality if the corresponding option (`OPT_TOWER` / `OPT_UNICODE`) was configured
or selected at SKINT build time. SRFI-19 is exact-integer-closed under OPT_TOWER configurations, falling back to inexact integers in tower-less ones.
In the same way, SRFI-180 reads JSON integers that are not fixnums as exact integers under OPT_TOWER configurations, and as inexact ones otherwise.
The components of SRFI-174 timespecs are exact integers under OPT_TOWER configurations; otherwise, they can also be inexact integers, as in SRFI-19.
SRFI-207 is provided without the `#u8"..."` notation in the Scheme reader; `read-textual-bytestring` reads it from a port.

The `skint` subtree contains SKINT-specific libraries:

| Library | Contents | Documentation |
|---|---|---|
| `(skint format)` | `format`, `fprintf`, `printf` and their control parameters | [doc/skint/format.md](../doc/skint/format.md) |
| `(skint getopt)` | AT&T/POSIX-style command line option parser and `--help` formatter | [doc/skint/getopt.md](../doc/skint/getopt.md) |
| `(skint ivset)` | Sets of exact integers as sorted vectors of disjoint intervals | [doc/skint/ivset.md](../doc/skint/ivset.md) |
| `(skint time)` | Points in time and durations in the style of SRFI 19 | [doc/skint/time.md](../doc/skint/time.md) |
| `(skint date)` | Calendar dates in the style of SRFI 19, ISO 8601 timestamps | [doc/skint/date.md](../doc/skint/date.md) |
| `(skint fx)` | Built-in fixnum operations: a subset of SRFI 143 plus a few extras | [doc/skint/fx.md](../doc/skint/fx.md) |
| `(skint fl)` | Built-in flonum operations: a subset of SRFI 144 plus a few extras | [doc/skint/fl.md](../doc/skint/fl.md) |
| `(skint trace)` | Tracing procedure calls, modelled on Chez Scheme's trace package | [doc/skint/trace.md](../doc/skint/trace.md) |
| `(skint print)` | Configurable `write`, and a Chez-style pretty-printer for code and data | [doc/skint/print.md](../doc/skint/print.md) |
| `(skint apropos)` | Finding bound identifiers and library exports by name, as in Chez Scheme | [doc/skint/apropos.md](../doc/skint/apropos.md) |
| `(skint disasm)` | Disassembling compiled code back to Core Scheme and to readable Scheme | [doc/skint/disasm.md](../doc/skint/disasm.md) |
| `(skint eqtab)` | Minimal hash tables for `eq?` and `eqv?`, as plain vectors | [doc/skint/eqtab.md](../doc/skint/eqtab.md) |
