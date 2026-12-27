SDCC = sdcc
SDCCFLAGS = --max-allocs-per-node 200
CC = cc
CFLAGS = -O2 -g
CPPFLAGS =
LDFLAGS =
BUILD = build/release
PREFIX = /usr/local
DESTDIR =

STRICT = -std=c11 -pedantic-errors -Wall -Wextra -Werror
ADAPTERS = bare/start.s mpm/start.s mpm-loader/start.s mpm-resident/rsp.s mpm-resident/brs.s gensys/ldrlwr.c
BINDIR = $(DESTDIR)$(PREFIX)/bin
DATADIR = $(DESTDIR)$(PREFIX)/share/sdcc-cpm
PLMLINK = PLMIMAGE="$(abspath $(BUILD)/plmimage)" SDCC="$(SDCC)" SDCC_FLAGS="$(SDCCFLAGS)" sh tools/plmlink.sh
COMPILE = $(CC) $(STRICT) $(CPPFLAGS) $(CFLAGS)

.PHONY: all test check install clean
all: $(BUILD)/plmimage

$(BUILD)/plmimage: tools/plmimage.c Makefile
	@mkdir -p $(@D)
	$(COMPILE) $(LDFLAGS) -o $@ $<

test: all tests/main.c tools/plmlink.sh adapters/mpm/start.s
	mkdir -p $(BUILD)/smoke
	$(PLMLINK) -o $(BUILD)/smoke/native.com tests/main.c
	$(PLMLINK) -o $(BUILD)/smoke/native.prl tests/main.c

check: test

install: all tools/plmlink.sh $(addprefix adapters/,$(ADAPTERS))
	install -d "$(BINDIR)" "$(DATADIR)"
	install -m 755 $(BUILD)/plmimage "$(BINDIR)/"
	install -m 755 tools/plmlink.sh "$(BINDIR)/plmlink"
	set -e; for file in $(ADAPTERS); do \
		install -Dm 644 "adapters/$$file" "$(DATADIR)/$$file"; \
	done

clean:
	rm -rf build
