## (skint eqtab) — hash tables for eq? and eqv?

The hash tables that are built into SKINT, in their simplest form: a table is a vector,
and there are only a few procedures. They are meant as a base for other libraries, and for
programs that need a fast table with any objects as keys and nothing else.

```scheme
(import (skint eqtab))
```

For a complete set of operations see SRFI 126, whose `eq?` and `eqv?` tables work in the
same way.

### Tables

`(make-eqtab [by-value? [size]])` → *table*

Returns a new empty table. If *by-value?* is true, numbers are compared by value, that is,
all keys are compared with `eqv?`; otherwise they are compared with `eq?`. The default is
`#f`. Any object can be a key, and it is found also after its contents change. *Size* is a
positive exact integer, the approximate number of entries that the table is meant for. It
may have more of them, but becomes slower; see [`eqtab-optimize`](#growing-a-table).

A table is a vector, and `vector?` returns `#t` for it. What is in the vector, and where,
changes as the table is used, also when it is only searched. It is an error to change
the vector or the objects that it consists of by any other means than the procedures
below. None of them returns a part of a table.

### Keys and values

`(eqtab-get! table key [default])` → *object*

Returns the value for *key*, or *default* if there is none. If *default* is omitted, it is
`#f`. The name ends with an exclamation mark because a search may rearrange the table, though
not what is in it.

`(eqtab-put! table key value)`

Makes *value* the value for *key*, in place of the old one if there was any. Returns an
unspecified value.

`(eqtab-unlink! table key)` → *pair or #f*

Removes *key* and its value from the table, and returns a pair of them. Returns `#f` if the
key is not there.

For example:

```scheme
(define table (make-eqtab))
(define key (list 1 2))

(eqtab-put! table key 'one)
(eqtab-put! table key 'two)
(set-car! key 10)

(eqtab-get! table key)                ; => two
(eqtab-get! table (list 10 2) 'none)  ; => none
(eqtab-unlink! table key)             ; => ((10 2) . two)
(eqtab-get! table key)                ; => #f
```

### Whole tables

`(eqtab->list table)` → *list*

Returns a newly allocated list of newly allocated pairs, with the keys in the car and the
values in the cdr, in an unspecified order. To do something with all keys, use `map`,
`for-each`, or `length` on this list. The table may be searched and changed in the process;
the list stays as it was.

`(eqtab-copy table)` → *table*

Returns a new table with the same keys and values. Neither of the two tables changes when
the other one is used. The keys and the values themselves are not copied.

`(eqtab-move! from to)`

Moves all keys and values of the table *from* to the table *to*, and leaves *from* empty. It
is an error if both tables have the same key, or are the same table. Returns an unspecified
value.

### Growing a table

`(eqtab-optimize table)` → *table*
<br>`(eqtab-optimize! table)` → *table*

If there are too many entries for the size of the table, which makes it slow, returns a new
table that is large enough and has the same keys and values. Otherwise, returns *table*.

`eqtab-optimize` never changes *table*. If it returns a new one, neither of the two changes
when the other one is used. `eqtab-optimize!` is allowed to reuse parts of *table* for the
new one, and is faster. It is an error to use *table* after that, so the value has to take
its place:

```scheme
(define table (make-eqtab))
(define (add! n) (if (> n 0) (begin (eqtab-put! table n (* n n)) (add! (- n 1)))))

(add! 1000)
(set! table (eqtab-optimize! table))

(eqtab-get! table 12)        ; => 144
(length (eqtab->list table)) ; => 1000
```

Both take a time proportional to the size of the table even if nothing has to be done. A
program that adds keys one by one should not call them for each key, but for example
each time when their number has doubled.

### Numbers as keys

As elsewhere, `eq?` may tell apart two numbers that are `eqv?`, such as large integers that
were computed separately. A table made by `(make-eqtab #t)` finds them all, and it is no
slower with other keys.
