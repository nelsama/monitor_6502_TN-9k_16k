# Libreria puente vcrom.lib: rutinas de video de la ROM del monitor (v2.8.0+)
CC65_HOME ?= D:/cc65
CA65 = $(CC65_HOME)/bin/ca65
AR   = $(CC65_HOME)/bin/ar65

OBJS = $(patsubst src/%.s,build/%.o,$(wildcard src/*.s))

output/vcrom.lib: $(OBJS) | output
	$(AR) r $@ $(OBJS)

build/%.o: src/%.s | build
	$(CA65) -t none --cpu 6502 -o $@ $<

build output:
	mkdir $@
