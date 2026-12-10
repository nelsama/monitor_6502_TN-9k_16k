/* examples/video_v2 - Prueba de la segunda tabla de video de la ROM ("V2")
 *
 * Usa SOLO la ROM API (romapi.h, rom_vc_*): no enlaza ninguna libreria de
 * video. Comprueba por la UART, en orden:
 *   1. firmas: tabla "VC" version >= 5 y tabla "V2"
 *   2. IRQ de VBLANK: rom_vc_irq_install, rom_vc_wait_frame y rom_vc_frames
 *   3. IRQ de linea: rom_vc_irq_line con una rutina en ensamblador (hook.s)
 *   4. colision sprite<->sprite de 48 sprites (rom_vc_oam_dma48 y
 *      rom_vc_spr_hit con los sprites 0 y 40 encimados)
 *   5. fundido: rom_vc_fade_out / rom_vc_fade_in y rom_vc_fade_level
 *   6. rom_vc_irq_remove deja el vector de IRQ como estaba
 * Al final vuelve al monitor DEJANDO la IRQ de linea activa a proposito: el
 * monitor (irq_reset) tiene que apagarla y limpiar su estado. Ejecutarlo dos
 * veces seguidas comprueba que la segunda vez todo sigue bien.
 *
 * Necesita el monitor v3.9.0 y el core de 48 sprites (fpga-6502-16k Fase 26).
 */
#include <stdint.h>
#include "../../../include/romapi.h"

#define IRQ_VEC (*(volatile uint16_t *)0x077E)

extern volatile uint8_t hook_cuenta;    /* hook.s */
extern void hook(void);

static uint8_t fallos;
static rom_vc_sprite_t oam[48];

static const uint8_t bola0[8] = {0x3C,0x7E,0xFF,0xFF,0xFF,0xFF,0x7E,0x3C};
static const uint8_t bola1[8] = {0x3C,0x42,0x81,0x81,0x81,0x81,0x42,0x3C};

static void puts_(const char *s) { rom_uart_puts(s); }

static void hex(uint8_t v) {
    static const char d[] = "0123456789ABCDEF";
    rom_uart_putc(d[v >> 4]);
    rom_uart_putc(d[v & 15]);
}

static void ok(uint8_t cond, const char *txt) {
    puts_(cond ? "  OK    " : "  FALLO ");
    puts_(txt);
    puts_("\r\n");
    if (!cond) ++fallos;
}

static void frames(uint8_t n) { while (n--) rom_vc_wait_frame(); }

/* sin la IRQ instalada (despues de irq_remove): esperar por STATUS */
static void vblanks(uint8_t n) {
    while (n--) { rom_vc_wait_vblank_end(); rom_vc_wait_vblank(); }
}

int main(void) {
    uint8_t i, f0, h0;
    uint16_t vec;

    fallos = 0;                     /* startup.s no limpia el BSS */
    puts_("\r\nPrueba de la tabla de video V2 de la ROM\r\n");
    ok(rom_vc_present() && rom_vc_version() >= 5, "tabla VC version >= 5");
    if (!rom_vc_v2_present()) {
        puts_("  FALLO sin tabla V2: hace falta el monitor v3.9.0\r\n");
        return 0;
    }
    ok(1, "tabla V2 presente");

    rom_vc_wait_ready();
    rom_vc_clear_vram();
    rom_vc_wait_setup();
    rom_vc_load_spr_pattern(1, bola0, bola1);
    rom_vc_put_str(1, 1, "TABLA DE VIDEO V2 DE LA ROM");

    /* 2. IRQ de VBLANK */
    vec = IRQ_VEC;
    rom_vc_irq_install();
    ok(IRQ_VEC != vec, "irq_install cambia el vector");
    rom_vc_wait_frame();
    f0 = rom_vc_frames;
    frames(10);
    ok((uint8_t)(rom_vc_frames - f0) == 10, "wait_frame x10 = frames + 10");

    /* 3. IRQ de linea */
    hook_cuenta = 0;
    rom_vc_irq_line(120, hook);
    frames(10);
    h0 = hook_cuenta;
    ok(h0 >= 9 && h0 <= 11, "irq_line: la rutina corre 1 vez por frame");
    rom_vc_irq_line(0, 0);
    frames(5);
    ok(hook_cuenta == h0, "irq_line(0, 0) la apaga");

    /* 4. colision de 48 sprites: el 0 y el 40 encimados */
    for (i = 0; i < 48; ++i) {
        oam[i].x_lo = 0; oam[i].y = 248; oam[i].tile = 1;
        oam[i].flags = i & 3; oam[i].coll = 0x24;
    }
    oam[0].x_lo = 100;  oam[0].y = 100;
    oam[40].x_lo = 104; oam[40].y = 102;
    rom_vc_oam_dma48(oam);
    frames(3);
    ok(rom_vc_spr_hit(0) && rom_vc_spr_hit(40) && !rom_vc_spr_hit(1) &&
       !rom_vc_spr_hit(32), "oam_dma48 + spr_hit: 0 y 40 se tocan");

    /* 5. fundido */
    rom_vc_fade_out(1);
    ok(rom_vc_fade_level == 15, "fade_out llega a 15");
    rom_vc_fade_in(1);
    ok(rom_vc_fade_level == 0, "fade_in vuelve a 0");
    rom_vc_fade(0x10 | 8);
    ok(rom_vc_fade_level == 0x18, "fade(blanco | 8)");
    frames(20);
    rom_vc_fade(0);

    /* 6. quitar la IRQ */
    rom_vc_irq_remove();
    ok(IRQ_VEC == vec, "irq_remove restaura el vector");

    /* 7. puerto de VRAM con lectura (tabla V2 version 2, core Fase 27) */
    if (rom_vc_v2_version() >= 2) {
        static uint8_t src[16], dst[16];
        uint8_t e = 0;
        for (i = 0; i < 16; ++i) src[i] = (uint8_t)(0xA0 + i);
        rom_vc_vram_step(1);
        rom_vc_write_n(0x00, 0x440, src, 16);          /* fila del tilemap */
        rom_vc_read_n(0x00, 0x440, dst, 16);
        for (i = 0; i < 16; ++i) if (dst[i] != src[i]) ++e;
        ok(e == 0, "write_n + read_n: 16 celdas del tilemap");
        ok(rom_vc_read(0x00, 0x44F) == 0xAF, "read: una celda");
        rom_vc_vram_step(64);
        rom_vc_write_n(0x40, 0x003, src, 8);           /* columna de atributos */
        rom_vc_vram_step(1);
        ok(rom_vc_read(0x40, 0x003 + 7 * 64) == 0xA7, "vram_step(64): columna");
        rom_vc_write_n(0xC8, 250 * 8, src, 16);        /* patron de sprite 250 */
        rom_vc_read_n(0xC8, 250 * 8, dst, 16);
        e = 0;
        for (i = 0; i < 16; ++i) if (dst[i] != src[i]) ++e;
        ok(e == 0, "patron de sprite: planos alternados");
    } else {
        puts_("  (sin puerto de VRAM: hace falta el monitor v3.10.0)\r\n");
    }

    /* 8. franjas en la tabla de scroll por linea (V2 version 3, core Fase 28).
     *    La colision usa el scroll de la linea 239: el sprite 2 en (40,40)
     *    solo toca la celda solida (10,5) si la tabla X vale 36 ahi. */
    if (rom_vc_v2_version() >= 3) {
        static const uint8_t lleno[8] = {0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF};
        uint8_t h1, h2;
        for (i = 0; i < 48; ++i) { oam[i].x_lo = 0; oam[i].y = 248; oam[i].coll = 0; }
        oam[2].x_lo = 40; oam[2].y = 40; oam[2].coll = 0x24;
        rom_vc_oam_dma48(oam);
        rom_vc_load_bg_pattern(1, lleno, lleno);
        rom_vc_put_cell(10, 5, 1);
        rom_vc_set_cell_attr(10, 5, 0, 0x10);
        rom_vc_line_scroll_enable(1);
        rom_vc_line_scroll_run(1, 0, 240, 36);
        vblanks(3);
        h1 = rom_vc_solid_hit();
        rom_vc_line_scroll_run(1, 0, 240, 0);
        vblanks(3);
        h2 = rom_vc_solid_hit();
        rom_vc_line_scroll_enable(0);
        ok(h1 && !h2, "line_scroll_run: franja de 240 lineas");
    } else {
        puts_("  (sin line_scroll_run: hace falta el monitor v3.11.0)\r\n");
    }

    if (fallos) { hex(fallos); puts_(" pruebas fallan\r\n"); }
    else puts_("Todas las pruebas pasan.\r\n");

    /* sale con la IRQ de linea activa: el monitor la tiene que apagar */
    rom_vc_irq_install();
    rom_vc_irq_line(100, hook);
    puts_("Vuelve al monitor con la IRQ de linea activa (irq_reset la apaga)\r\n");
    return 0;
}
