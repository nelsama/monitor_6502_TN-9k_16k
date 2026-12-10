"""Genera la tabla de saltos de video de la ROM y la libreria puente.

Uso: python scripts/gen_romvideo.py   (desde la raiz del proyecto)

  src/vctable.s        tabla fija en $BE40 (63 entradas)
  src/vctable2.s       segunda tabla "V2" fija en $BDC0 (41 entradas, v3.9.0)
  include/romapi.h     direcciones y macros rom_vc_* (entre las marcas VIDEO)
  romvideo/src/*.s     puente: mismas funciones que videocore-6502-cc65

El ORDEN de FUNCS fija las direcciones publicas: no reordenar ni borrar.
Las funciones nuevas van siempre al final.
"""
import os
import sys

BASE = 0xBE40
SLOTS = 63
# Version de la tabla ($BE42): 1 = monitor v2.8.0+; 2 = v3.3.0+ (8+8 paletas);
# 3 = v3.4.0+ (512 tiles en 2 bancos y 256 patrones de sprite); 4 = v3.5.0+
# (tabla de scroll por linea, OAM sombra y 16 sprites por linea); 5 = v3.9.0+
# (existe la segunda tabla "V2" en $BDC0)
VC_VERSION = 5

# Segunda tabla (v3.9.0): IRQ de video, fundido, colision sprite<->sprite de 48
# sprites y OAM DMA de 240 bytes. Mismas reglas: no reordenar ni borrar.
BASE2 = 0xBDC0
SLOTS2 = 41
# Version de la tabla V2 ($BDC2): 1 = v3.9.0; 2 = v3.10.0 (puerto de VRAM:
# vram_step, read, write_n, read_n); 3 = v3.11.0 (line_scroll_run)
V2_VERSION = 3
FUNCS2 = [
    ("irq_install", 0), ("irq_remove", 0), ("wait_frame", 0), ("irq_line", 1),
    ("spr_hit", 0), ("fade", 0), ("fade_out", 0), ("fade_in", 0),
    ("oam_dma48", 0),
    # monitor v3.10.0: puerto de VRAM con lectura (core Fase 27)
    ("vram_step", 0), ("read", 1), ("write_n", 5), ("read_n", 5),
    # monitor v3.11.0: repeticion en la tabla de scroll por linea (Fase 28)
    ("line_scroll_run", 3),
]
# Variables de la ROM en direcciones fijas (segmento VCBSS de video2.s)
VARS = [("frames", 0x0770, "volatile uint8_t"), ("fade_level", 0x0771, "uint8_t")]
# Funciones que el puente implementa por su cuenta en vez de saltar a la ROM
# (vc_oam_dma de la libreria copia 48 sprites; el de la tabla 1 copia 32)
PUENTE_PROPIO = {"oam_dma"}

# (funcion, bytes que el llamante deja en la pila cc65; el ultimo parametro va en A/X)
FUNCS = [
    ("wait_ready", 0), ("wait_vblank", 0), ("wait_vblank_end", 0), ("status", 0),
    ("wait_setup", 0), ("clear_vram", 0), ("text_init", 0), ("clear_attr", 0),
    ("clear_bg_patterns", 0), ("clear_spr_patterns", 0), ("clear_oam", 0),
    ("solid_hit", 0), ("set_font_color", 0), ("fill_tilemap", 0),
    ("copy_tilemap", 0), ("copy_attr", 0), ("blit_screen", 0),
    ("set_scroll_x", 0), ("set_scroll_y", 0), ("pal_ptr", 0),
    ("set_bgcolor", 0), ("sprite_disable", 0),
    ("cell", 1), ("set_raster", 1), ("pal_set", 1), ("pal_load_bg", 1),
    ("pal_load_spr", 1), ("free_cell", 1), ("sprite_set", 1),
    ("set_band2_scroll", 2), ("set_band3_scroll", 2), ("pal_set_bg", 2),
    ("pal_set_spr", 2), ("put_cell", 2), ("put_char", 2), ("put_attr", 2),
    ("put_str", 2), ("oam_put", 2), ("box_overlap", 2),
    ("write", 3), ("load_bg_pattern", 3), ("load_spr_pattern", 3),
    ("pal_load", 3), ("set_cell_attr", 3),
    ("put_str_pal", 4), ("load_tiles", 4), ("sprite_move", 4),
    ("box_contains", 4), ("sprite16_set", 5), ("box_from_sprite", 6),
    # tabla version 3 (monitor v3.4.0)
    ("load_bg_pattern_bank", 4), ("load_tiles_bank", 5),
    # tabla version 4 (monitor v3.5.0)
    ("line_scroll_enable", 0), ("oam_dma", 0), ("line_scroll_fill", 1),
    ("line_scroll_set", 2), ("line_scroll_load", 3), ("oam_commit", 0),
]

# Firmas para romapi.h: (retorno, parametros). b = 8 bits, w = 16 bits, p = puntero
SIGS = {
    "status": ("b", ""), "solid_hit": ("b", ""),
    "set_font_color": ("", "b:color"), "fill_tilemap": ("", "b:tile"),
    "copy_tilemap": ("", "p:src"), "copy_attr": ("", "p:src"),
    "blit_screen": ("", "p:src"), "set_scroll_x": ("", "w:x"),
    "set_scroll_y": ("", "w:y"), "pal_ptr": ("", "b:entrada"),
    "set_bgcolor": ("", "w:rgb444"), "sprite_disable": ("", "b:spr"),
    "cell": ("w", "b:col b:row"), "set_raster": ("", "b:line0 b:line1"),
    "pal_set": ("", "b:entrada w:rgb444"), "pal_load_bg": ("", "b:pal p:colores4"),
    "pal_load_spr": ("", "b:pal p:colores4"), "free_cell": ("", "b:col b:row"),
    "sprite_set": ("", "b:spr p:s"), "set_band2_scroll": ("", "w:x w:y"),
    "set_band3_scroll": ("", "w:x w:y"), "pal_set_bg": ("", "b:pal b:color w:rgb444"),
    "pal_set_spr": ("", "b:pal b:color w:rgb444"), "put_cell": ("", "b:col b:row b:tile"),
    "put_char": ("", "b:col b:row b:c"), "put_attr": ("", "b:col b:row b:attr"),
    "put_str": ("", "b:col b:row p:str"), "oam_put": ("", "b:spr b:field b:data"),
    "box_overlap": ("b", "p:a p:b"), "write": ("", "b:area w:addr b:data"),
    "load_bg_pattern": ("", "b:tile p:plan0 p:plan1"),
    "load_spr_pattern": ("", "b:spr p:plan0 p:plan1"),
    "pal_load": ("", "b:entrada p:colores b:count"),
    "set_cell_attr": ("", "b:col b:row b:pal b:flags"),
    "put_str_pal": ("", "b:col b:row p:str b:pal"),
    "load_tiles": ("", "b:base b:count p:pat0 p:pat1"),
    "sprite_move": ("", "b:spr w:x b:y b:flags"),
    "box_contains": ("b", "p:box w:px w:py"),
    "sprite16_set": ("", "b:first w:x b:y b:tile0 b:flags"),
    "box_from_sprite": ("", "p:box w:x w:y b:size"),
    "load_bg_pattern_bank": ("", "b:banco b:tile p:plan0 p:plan1"),
    "load_tiles_bank": ("", "b:banco b:base b:count p:pat0 p:pat1"),
    "line_scroll_enable": ("", "b:ejes"), "oam_dma": ("", "p:oam"), "oam_commit": ("", ""),
    "line_scroll_fill": ("", "b:eje w:valor"),
    "line_scroll_set": ("", "b:eje b:linea w:valor"),
    "line_scroll_load": ("", "b:eje b:primera b:cuantas p:valores"),
    # tabla V2
    "wait_frame": ("b", ""), "irq_line": ("", "b:linea p:rutina"),
    "spr_hit": ("b", "b:n"), "fade": ("", "b:valor"),
    "fade_out": ("", "b:frames"), "fade_in": ("", "b:frames"),
    "oam_dma48": ("", "p:oam"),
    "vram_step": ("", "b:paso"), "read": ("b", "b:area w:addr"),
    "write_n": ("", "b:area w:addr p:src b:n"),
    "read_n": ("", "b:area w:addr p:dst b:n"),
    "line_scroll_run": ("", "b:eje b:primera b:cuantas w:valor"),
}
CTYPE = {"b": "uint8_t", "w": "uint16_t", "p": "uint16_t", "": "void"}
INI = "/* VIDEO-INICIO: generado por scripts/gen_romvideo.py, no editar a mano */"
FIN = "/* VIDEO-FIN */"


def header():
    h = INI + """
/* ===========================================================================
 * 4. VIDEO EN ROM (monitor v2.8.0 o posterior)
 * ===========================================================================
 * Las funciones de videocore-6502-cc65, con una tabla propia en $BE40.
 * Comprobar rom_vc_present() antes de usarlas: en un monitor anterior las
 * llamadas fallan.
 *
 * El ultimo parametro va en A (o A/X) y los demas en $F0.., empezando por el
 * mas cercano al ultimo. Destruyen A, X, Y y los temporales del monitor
 * ($16-$1F). No llamar a la ROM API dentro de los argumentos, ni a la vez
 * desde el programa y una IRQ: comparten $F0-$F7.
 *
 * Alternativa: enlazar romvideo/output/vcrom.lib y usar video.h (vc_*).
 * =========================================================================== */

#define ROMAPI_VC_BASE          0x%04X    /* firma "VC" + version */

/* 1 = la ROM incluye el video */
#define rom_vc_present() \\
    (*(const uint8_t*)0x%04X == 0x56 && *(const uint8_t*)0x%04X == 0x43 && \\
     *(const uint8_t*)0x%04X != 0)

/* Version de la tabla: 1 = monitor v2.8.0+; 2 = v3.3.0+, con las rutinas de
 * 8+8 paletas (paleta 0-7 en pal_set/pal_load/put_str_pal y bit 3 de FLAGS
 * respetado en sprite16_set); 3 = v3.4.0+, con 512 tiles en 2 bancos
 * (rom_vc_load_bg_pattern_bank, rom_vc_load_tiles_bank) y 256 patrones de
 * sprite; 4 = v3.5.0+, con la tabla de scroll por linea
 * (rom_vc_line_scroll_enable/set/load/fill) y la OAM sombra
 * (rom_vc_oam_dma, rom_vc_oam_commit); 5 = v3.9.0+, con la segunda tabla
 * "V2" (ver al final: IRQ de video, fundido, spr_hit, oam_dma48).
 * Comprobar rom_vc_version() >= 3 (o >= 4) antes de usar
 * las funciones de esa version: en una ROM anterior su entrada no hace nada.
 * Las de la version 4 necesitan ademas el core de video con tabla por linea y
 * OAM sombra: en uno anterior escriben registros que no existen. */
#define rom_vc_version()  (*(const uint8_t*)0x%04X)

/* Para rom_vc_sprite_set */
typedef struct {
    uint8_t  x_lo, y, tile, flags, coll;
} rom_vc_sprite_t;

/* Para rom_vc_box_* */
typedef struct {
    uint16_t x, y, w, h;
} rom_vc_box_t;

/* --- Direcciones --- */
""" % (BASE, BASE, BASE + 1, BASE + 2, BASE + 2)
    for i, (n, k) in enumerate(FUNCS):
        h += "#define ROMAPI_VC_%s0x%04X\n" % (n.upper().ljust(21), addr(i))
    h += "\n/* --- Llamadas --- */\n"
    h += macros(FUNCS)
    h += v2_header()
    return h + FIN


def v2_header():
    h = """
/* ---------------------------------------------------------------------------
 * Segunda tabla de video ("V2", monitor v3.9.0, version de la tabla $BE42 = 5)
 * IRQ de video, fundido, colision sprite<->sprite de 48 sprites y OAM DMA de
 * 240 bytes. Comprobar rom_vc_v2_present() antes de usarlas: en una ROM
 * anterior esas direcciones son codigo del monitor y la llamada se cuelga.
 * La IRQ necesita el core con IRQ de video, el fundido el core con fundido y
 * spr_hit de los sprites 32-47 / oam_dma48 el core de 48 sprites.
 * ------------------------------------------------------------------------- */
#define ROMAPI_VC2_BASE         0x%04X    /* firma "V2" + version */
#define rom_vc_v2_present() \\
    (*(const uint8_t*)0x%04X == 0x56 && *(const uint8_t*)0x%04X == 0x32 && \\
     *(const uint8_t*)0x%04X != 0)
/* Version de la tabla V2: 1 = v3.9.0; 2 = v3.10.0, con el puerto de VRAM
 * (rom_vc_vram_step/read/write_n/read_n; necesitan el core de la Fase 27);
 * 3 = v3.11.0, con rom_vc_line_scroll_run (core de la Fase 28) */
#define rom_vc_v2_version() (*(const uint8_t*)0x%04X)

/* Variables de la ROM (direcciones fijas) */
""" % (BASE2, BASE2, BASE2 + 1, BASE2 + 2, BASE2 + 2)
    for n, a, t in VARS:
        h += "#define rom_vc_%s (*(%s*)0x%04X)\n" % (n.ljust(18), t, a)
    h += "\n"
    for i, (n, k) in enumerate(FUNCS2):
        h += "#define ROMAPI_VC_%s0x%04X\n" % (n.upper().ljust(21), addr2(i))
    h += "\n"
    return h + macros(FUNCS2)


def macros(funcs):
    h = ""
    for n, k in funcs:
        ret, par = SIGS.get(n, ("", ""))
        par = [x.split(":") for x in par.split()]
        assert sum(1 if t == "b" else 2 for t, _ in par[:-1]) == k, n
        h += "#define rom_vc_%s(%s) \\\n" % (n, ", ".join(x for _, x in par))
        sets, z = [], 0xF0
        for t, x in reversed(par[:-1]):
            sets.append("*(volatile %s*)0x%02X = (%s)(%s), \\\n     "
                        % (CTYPE[t], z, CTYPE[t], x))
            z += 1 if t == "b" else 2
        last = par[-1] if par else None
        call = "((%s (*)(%s))ROMAPI_VC_%s)(%s)" % (
            CTYPE[ret], CTYPE[last[0]] if last else "void", n.upper(),
            "(%s)(%s)" % (CTYPE[last[0]], last[1]) if last else "")
        h += "    (" + "".join(sets) + call + ")\n"
    return h


def update_romapi():
    path = "include/romapi.h"
    with open(path, encoding="utf-8", newline="") as f:
        s = f.read().replace("\r\n", "\n")
    if INI in s:
        s = s[:s.index(INI)] + header() + s[s.index(FIN) + len(FIN):]
    else:
        end = s.rindex("#endif")
        s = s[:end] + header() + "\n\n" + s[end:]
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(s.replace("\n", "\r\n"))


def addr(i):
    return BASE + 3 + 3 * i


def addr2(i):
    return BASE2 + 3 + 3 * i


def tabla(seg, base, slots, firma, version, funcs, dir_):
    aviso = "; GENERADO por scripts/gen_romvideo.py: no editar a mano\n"
    t = aviso + "; Tabla de saltos de video, fija en $%04X (firma \"%s\" + version)\n" % (base, firma)
    t += '.segment "%s"\n        .byte "%s", %d\n' % (seg, firma, version)
    for i, (n, k) in enumerate(funcs):
        t += "        .import _vc_%s\n        jmp _vc_%s%s; $%04X\n" % (
            n, n, " " * (24 - len(n)), dir_(i))
    t += "; entradas reservadas: no hacen nada\n"
    t += "        .repeat %d\n        jmp %s\n        .endrepeat\n" % (
        slots - len(funcs), "reserved" if seg == "VCTAB" else "reserved2")
    t += '.segment "CODE"\n%s:\n        rts\n' % ("reserved" if seg == "VCTAB" else "reserved2")
    return t


def write(path, text):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def main():
    if len(FUNCS) > SLOTS or len(FUNCS2) > SLOTS2:
        sys.exit("demasiadas funciones para la tabla")
    aviso = "; GENERADO por scripts/gen_romvideo.py: no editar a mano\n"
    write("src/vctable.s", tabla("VCTAB", BASE, SLOTS, "VC", VC_VERSION, FUNCS, addr))
    write("src/vctable2.s", tabla("VCTAB2", BASE2, SLOTS2, "V2", V2_VERSION, FUNCS2, addr2))

    update_romapi()

    out = "romvideo/src"
    os.makedirs(out, exist_ok=True)
    todas = [(n, k, addr(i)) for i, (n, k) in enumerate(FUNCS)] + \
            [(n, k, addr2(i)) for i, (n, k) in enumerate(FUNCS2)]
    # el puente expone los nombres de la libreria: oam_dma48 es interno de la ROM
    todas = [(n, k, a) for n, k, a in todas if n not in PUENTE_PROPIO and n != "oam_dma48"]
    t = aviso + "; Sin parametros en la pila: la llamada va directa a la ROM (0 bytes)\n"
    for n, k, a in todas:
        if k == 0:
            t += "        .export _vc_%s%s:= $%04X\n" % (n, " " * (20 - len(n)), a)
    t += "; Variables de la ROM en direcciones fijas (v3.9.0)\n"
    for n, a, _ in VARS:
        t += "        .export _vc_%s%s:= $%04X\n" % (n, " " * (20 - len(n)), a)
    write(out + "/direct.s", t)
    for n, k, a in todas:
        if k:
            write(out + "/%s.s" % n, aviso +
                  "        .import vc_args\n        .export _vc_%s\n"
                  '        .segment "CODE"\n_vc_%s:\n'
                  "        ldy #%d\n        jsr vc_args\n        jmp $%04X\n"
                  % (n, n, k - 1, a))
    print("tabla 1: %d funciones, $%04X-$%04X, %d libres"
          % (len(FUNCS), BASE, BASE + 2 + 3 * SLOTS, SLOTS - len(FUNCS)))
    print("tabla 2: %d funciones, $%04X-$%04X, %d libres"
          % (len(FUNCS2), BASE2, BASE2 + 2 + 3 * SLOTS2, SLOTS2 - len(FUNCS2)))


if __name__ == "__main__":
    main()
