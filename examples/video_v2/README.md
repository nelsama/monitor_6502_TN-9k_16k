# video_v2 - Prueba de la segunda tabla de vídeo de la ROM

Comprueba por la UART las funciones de la tabla `V2` (`$BDC0`, monitor v3.9.0)
usando **solo** `include/romapi.h`: no enlaza ninguna librería de vídeo.

```sh
make            # output/video_v2.bin (make + sh: MSYS2 o Git Bash)
```

Cargar en `$0800` y ejecutar con `R 0800`. Necesita el monitor v3.9.0 y el core de
48 sprites (fpga-6502-16k Fase 26).

| Prueba | Funciones |
|---|---|
| Firmas | `rom_vc_version() >= 5`, `rom_vc_v2_present()` |
| IRQ de VBLANK | `rom_vc_irq_install`, `rom_vc_wait_frame` x10 = `rom_vc_frames` + 10 |
| IRQ de línea | `rom_vc_irq_line(120, hook)`: la rutina (`src/hook.s`) corre 1 vez por frame; `rom_vc_irq_line(0, 0)` la apaga |
| Colisión de 48 sprites | `rom_vc_oam_dma48` con los sprites 0 y 40 encimados, `rom_vc_spr_hit` |
| Fundido | `rom_vc_fade_out`, `rom_vc_fade_in`, `rom_vc_fade` y `rom_vc_fade_level` |
| Quitar la IRQ | `rom_vc_irq_remove` restaura el vector |
| Franjas (v3.11.0, core Fase 28) | `rom_vc_line_scroll_run`: 240 líneas = 36 hacen que el sprite toque la celda sólida (la colisión usa la línea 239); = 0, no |
| Puerto de VRAM (v3.10.0, core Fase 27) | `rom_vc_write_n` / `rom_vc_read_n` (fila del tilemap y patrón de sprite con planos alternados), `rom_vc_read`, `rom_vc_vram_step(64)` (columna) |

Al final vuelve al monitor **con la IRQ de línea activa a propósito**: el monitor
la apaga y limpia su estado. Ejecutarlo dos veces seguidas comprueba que la
segunda vez todo sigue bien. Salida esperada:

```
Prueba de la tabla de video V2 de la ROM
  OK    tabla VC version >= 5
  OK    tabla V2 presente
  OK    irq_install cambia el vector
  OK    wait_frame x10 = frames + 10
  OK    irq_line: la rutina corre 1 vez por frame
  OK    irq_line(0, 0) la apaga
  OK    oam_dma48 + spr_hit: 0 y 40 se tocan
  OK    fade_out llega a 15
  OK    fade_in vuelve a 0
  OK    fade(blanco | 8)
  OK    irq_remove restaura el vector
  OK    write_n + read_n: 16 celdas del tilemap
  OK    read: una celda
  OK    vram_step(64): columna
  OK    patron de sprite: planos alternados
  OK    line_scroll_run: franja de 240 lineas
Todas las pruebas pasan.
```
