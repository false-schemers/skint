-include    config.mk
PREFIX      ?= /usr/local
USE_TOWER   ?= 0
USE_UNICODE ?= 0
USE_ENHTTY  ?= 0
USE_THREADS ?= 0
LIBROOT   = $(PREFIX)/share/skint
CFLAGS    = -O3 -DNDEBUG
LDFLAGS   =
LDLIBS    = -lm
MKPATH    = install -d
INSTALL   = install -m 755 -s
INSTALLD  = install -m 644
CPR       = cp -a
UNINSTALL = rm -f 
RM        = rm -f
RMR       = rm -rf
ARCH      = unknown
VERSION   = $(shell sed -n 's/(define \*skint-version\* "\([0-9.]*\)")/\1/p' pre/t.scm)
DISTNAME  = skint-$(VERSION)
DISTDIR   = dist/$(DISTNAME)


$(info version is $(VERSION))
$(info prefix is set to $(PREFIX))
$(info use-tower is set to $(USE_TOWER))
$(info use-unicode is set to $(USE_UNICODE))
$(info use-enhanced-tty is set to $(USE_ENHTTY))
$(info use-threads is set to $(USE_THREADS))

ifneq ($(wildcard lib/.),)
  CFLAGS += -DLIBDIR=$(LIBROOT)/lib
endif

ifeq ($(USE_TOWER),1)
  CFLAGS += -DOPT_TOWER
endif

ifeq ($(USE_UNICODE),1)
  CFLAGS += -DOPT_UNICODE
endif

ifeq ($(USE_THREADS),1)
  CFLAGS += -DOPT_THREADS
endif

ifeq ($(USE_ENHTTY),1)
  CFLAGS += -DOPT_ENHTTY
ifeq ($(shell uname -s),Linux)
  LDLIBS += -ldl
endif
endif

ifneq ($(shell which clang),)
  $(info clang is detected) 
  CC = clang
else
  CC = gcc
endif

ifeq ($(OS),Windows_NT)
    ifeq ($(PROCESSOR_ARCHITEW6432),AMD64)
        ARCH = AMD64
    else
        ifeq ($(PROCESSOR_ARCHITECTURE),AMD64)
            ARCH = AMD64
        endif
    endif
else 
    ifeq ($(shell uname),Darwin)
        UNAME := $(shell uname -m)
        ifeq ($(UNAME),x86_64)
            ARCH = AMD64
        endif
        ifeq ($(UNAME),arm64)
            ARCH = ARM64
        endif
    else
        UNAME := $(shell uname -p)
        ifeq ($(UNAME),unknown)
            UNAME := $(shell uname -m)
        endif
        ifeq ($(UNAME),x86_64)
            ARCH = AMD64
        endif
        ifeq ($(UNAME),ppc64le)
            ARCH = POWER64
        endif
        ifeq ($(UNAME),riscv64)
            ARCH = RV64
        endif
    endif
endif

ifeq ($(ARCH),AMD64)
  $(info X86_64 architecture is detected)
  CFLAGS += -D NAN_BOXING
endif
ifeq ($(ARCH),ARM64)
  $(info ARM_64 architecture is detected)
  CFLAGS += -D NAN_BOXING
endif
ifeq ($(ARCH),POWER64)
  $(info POWER_64 architecture is detected)
  CFLAGS += -D NAN_BOXING
endif
ifeq ($(ARCH),RV64)
  $(info RISCV_64 architecture is detected)
  CFLAGS += -D NAN_BOXING
endif

.PHONY: all clean realclean dist distclean test libtest install libinstall uninstall libuninstall

exe      = ./skint
man_in   = doc/skint.1.in
man      = ./skint.1

sources  = s.c \
           k.c \
           i.c \
           n.c \
           t.c

# the opt/ sources are #included by i.c and n.c, not compiled on their own,
# so an edit to one of them has to invalidate the objects too
includes = i.h \
           k.h \
           n.h \
           s.h \
           opt/i_threads.c \
           opt/i_tower.c \
           opt/n_tower.c \
           opt/n_tower.h \
           opt/n_unicode.c \
           opt/n_unicode.h \
           opt/n_enhtty.c \
           opt/n_enhtty.h

objects = $(sources:%.c=%.o)


all: $(exe) $(man)

$(man): $(man_in)
	sed -e 's|@VERSION@|$(VERSION)|g' \
	    -e 's|@DATE@|'$(date +%d\ %b\ %Y)'|g' \
	    -e 's|@LIBDIR@|$(LIBROOT)/lib|g' \
	    -e 's|@PREFIX@|$(PREFIX)|g' \
	    $< >$@

test:
	$(exe) test/test.scm

opttest:
	$(exe) test/test-options.scm

libtest:
	$(exe) test/test-libraries.scm

clean:
	$(RM) $(objects)
	$(RM) tmp1

realclean:
	$(RM) $(objects) $(exe) $(man)
	$(RM) tmp1 config.mk
	$(RMR) dist

distclean: realclean

install:
	$(MKPATH) $(PREFIX)/bin
	$(INSTALL) $(exe) $(PREFIX)/bin
	$(MKPATH) $(PREFIX)/share/man/man1/
	$(INSTALLD) $(man) $(PREFIX)/share/man/man1/

libinstall:
	$(MKPATH) $(LIBROOT)/lib
	$(CPR) lib/. $(LIBROOT)/lib/
	find $(LIBROOT) -type f -exec chmod 644 {} +
	find $(LIBROOT) -type d -exec chmod 755 {} +

uninstall:
	$(UNINSTALL) $(PREFIX)/bin/$(exe)
	$(UNINSTALL) $(PREFIX)/share/man/man1/$(man)

libuninstall:
	$(RMR) $(LIBROOT)

$(exe): $(objects)
	$(CC) $(LDFLAGS) $(CFLAGS) -o $@ $(objects) $(LDLIBS)

$(objects): %.o: %.c
	$(CC) $(CFLAGS) -c -o $@ $<

$(objects): $(includes)

dist:   dist/$(DISTNAME).tar.gz
dist/$(DISTNAME).tar.gz: $(DISTDIR)
	tar czf $@ -C dist $(DISTNAME)

$(DISTDIR): Makefile
	mkdir -p $@
	cp -r pre misc lib test *.c *.h LICENSE configure Makefile $@

