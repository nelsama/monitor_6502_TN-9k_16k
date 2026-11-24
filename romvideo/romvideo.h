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

#endif
