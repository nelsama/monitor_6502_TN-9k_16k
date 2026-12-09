# ============================================================================
# examples/video_v2 - Prueba de la segunda tabla de video de la ROM ("V2")
# ============================================================================
# Genera output/video_v2.bin (carga en $0800). Usa solo la ROM API
# (include/romapi.h): no enlaza ninguna libreria de video.
#
#   make         compila
#   make clean   borra build/ y output/
#
# Necesita make + sh (MSYS2 o Git Bash) y cc65 en CC65_HOME.
# ============================================================================

CC65_HOME ?= D:/cc65
CC   = $(CC65_HOME)/bin/cl65
CA65 = $(CC65_HOME)/bin/ca65
LD   = $(CC65_HOME)/bin/ld65

PROGRAM = output/video_v2.bin
OBJS = build/startup.o build/hook.o build/main.o

all: $(PROGRAM)

build output:
	mkdir -p $@

build/main.o: src/main.c ../../include/romapi.h | build
	$(CC) -c -t none -O --cpu 6502 -o $@ $<

build/%.o: src/%.s | build
	$(CA65) -t none --cpu 6502 -o $@ $<

$(PROGRAM): $(OBJS) | output
	$(LD) -C config/programa.cfg -m output/video_v2.map -o $@ $(OBJS) $(CC65_HOME)/lib/none.lib
	@ls -l $@

clean:
	rm -rf build output

.PHONY: all clean
