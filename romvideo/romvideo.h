/* romvideo.h - video del monitor (ROM v2.8.0 o posterior)
 *
 * Las funciones vc_* se declaran en video.h de videocore-6502-cc65 y se usan
 * igual. Solo cambia la libreria que se enlaza: vcrom.lib en vez de vc.lib.
 * Llamar a vc_rom_present() ANTES que a cualquier otra funcion vc_*.
 */
#ifndef ROMVIDEO_H
#define ROMVIDEO_H

#include <stdint.h>

/* 1 = la ROM incluye las rutinas de video; 0 = monitor anterior a v2.8.0 */
uint8_t vc_rom_present(void);

/* 1 = la ROM tiene la segunda tabla "V2" (monitor v3.9.0 o posterior). Sin
 * ella NO llamar a vc_irq_install/remove/line, vc_wait_frame, vc_spr_hit ni
 * vc_fade/fade_out/fade_in, ni usar vc_frames/vc_fade_level: en una ROM
 * anterior esas direcciones son otro codigo y la llamada se cuelga.
 * vc_oam_dma (48 sprites) esta en el puente y funciona con cualquier ROM. */
uint8_t vc_rom_v2(void);

#endif
