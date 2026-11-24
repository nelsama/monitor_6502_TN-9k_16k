
# Monitor 6502 v2.8.0 + SD Card + XMODEM + SPI + I2C - Tang Nano 9K

🚀 **Monitor/Debugger interactivo** para CPU 6502 sobre FPGA Tang Nano 9K via UART con soporte de **SD Card**, **XMODEM**, **SPI** e **I2C**.

Permite programar, depurar y ejecutar código en tiempo real a través de una interfaz de comandos estilo Wozmon.

## Características

- ✅ CPU 6502 @ 3.375 MHz en FPGA Tang Nano 9K
- ✅ Monitor interactivo via UART (115200 baud)
- ✅ Lectura/escritura de memoria
- ✅ Carga de programas en hexadecimal
- ✅ Ejecución de código en cualquier dirección
- ✅ Desensamblador completo 6502
- ✅ Análisis de memoria RAM (scan, test, mapa visual)
- ✅ **SD Card**: guardar, cargar, listar, eliminar archivos
- ✅ **XMODEM**: transferencia de archivos desde PC
- ✅ **ROM API completa**: funciones para SD Card, UART, Timer, SPI, I2C, XMODEM
- ✅ **SPI** en ROM API: init, select, deselect, transfer, send, receive, busy
- ✅ **I2C** en ROM API: init, start, stop, write_byte, read_byte, write, read
- ✅ **Ayuda contextual por comando (`H cmd`)
- ✅ Control de 6 LEDs
- ✅ Compatible con hardware de 16 KB y de 32 KB de RAM
- ✅ ROM de 16KB
- ✅ Compilación con cc65
- ✅ **Plantillas de programa** incluidas:
  - [examples/leds/](examples/leds) - Ensamblador (Knight Rider)
  - [examples/leds_c/](examples/leds_c) - C con ROM API (3 efectos)

---

## Monitor en Acción

![Monitor 6502 v2.7.0](docs/images/monitor.png)

*Monitor v2.7.0 arrancando: banner de versión, SD montada y prompt listo*
*Puede verse en PuTTY (modo Raw) o en el emulador FPGA 6502.*

---

## Comandos del Monitor

Todo en **HEXADECIMAL** (sin prefijo `$` ni `0x`)

### Comandos Básicos

| Comando | Sintaxis | Descripción |
|---------|----------|-------------|
| **R** | `R [addr]` | Ejecutar programa (default: $0800) |
| **Q** | `Q` | Reset del monitor (como reset físico) |
| **RD** | `RD addr` | Leer byte de memoria |
| **W** | `W addr val` | Escribir byte en memoria |
| **D** | `D addr [len]` | Dump memoria hex+ASCII (default: 64 bytes) |
| **L** | `L addr` | Cargar bytes hex interactivo (terminar con `.`) |
| **F** | `F addr len val` | Llenar memoria con valor |
| **M** | `M addr [n]` | Desensamblar n instrucciones (default: 16) |

### Comandos de Análisis de Memoria

| Comando | Sintaxis | Descripción |
|---------|----------|-------------|
| **I** | `I` | Info del sistema (mapa de memoria) |

### Comandos SD Card

| Comando | Sintaxis | Descripción |
|---------|----------|-------------|
| **SD** | `SD` | Inicializar SD Card |
| **LS** | `LS` | Listar archivos |
| **SAVE** | `SAVE file addr end` | Guardar memoria a archivo |
| **LOAD** | `LOAD file [addr]` | Cargar archivo a memoria (default: $0800) |
| **DEL** | `DEL file` | Eliminar archivo |
| **CAT** | `CAT file` | Ver contenido del archivo en hex |
| **SDFORMAT** | `SDFORMAT` | Formatear SD (borra todo) |

### Comandos XMODEM

| Comando | Sintaxis | Descripción |
|---------|----------|-------------|
| **XRECV** | `XRECV [addr]` | Recibir archivo via XMODEM (default: $0800) |

### Comandos de Ayuda

| Comando | Sintaxis | Descripción |
|---------|----------|-------------|
| **H** | `H` | Ayuda general (lista de comandos) |
| **H** | `H cmd` | Ayuda detallada del comando específico |
| **?** | `?` | Igual que H |
| **Q** | `Q` | Reiniciar monitor **sin** autoboot |
| **QB** | `QB` | Reiniciar monitor **con** autoboot (re-lee `BOOT.INI`) |

**Ejemplos de ayuda:**
- `H L` → Ayuda del comando Load
- `H SAVE` → Ayuda del comando Save
- `H D` → Ayuda del comando Dump

---

## Ejemplos de Uso

### Operaciones básicas de memoria
```
>RD 0800         ; Leer byte en $0800
$0800 = $A9

>W 0800 FF       ; Escribir $FF en $0800
$0800 <- $FF

>D 8000 40       ; Dump 64 bytes desde $8000
8000: A9 00 8D 01 C0 A9 C0 8D  03 C0 20 00 90 A2 FF CA  |..........  ....|
```

### Cargar y ejecutar programa
```
>L 0800
Modo carga en $0800 (terminar con '.')
:A9 3F 8D 01 C0 60 .
Cargados 6 bytes ($0006)

>M 0800 3
0800  A9 3F     LDA #$3F
0802  8D 01 C0  STA $C001
0805  60        RTS

>R 0800
Ejecutando en $0800...
Retorno de $0800
```


### Usar SD Card

La SD se monta **automáticamente** al iniciar el monitor, ya no es necesario escribir el comando `SD`.

```
--- Monitor 6502 v2.8.0 ---
H=ayuda, SD=SD Card, Q=reset

Inicializando SD Card...
  SD OK, tipo: SD
Montando MicroFS...
  FS montado OK

>
```

Listar, guardar y cargar archivos:
```
>LS
Archivos:
  PACMAN.BIN  13955 bytes
  TETRIS.BIN  13626 bytes
Total: 2/16 archivos

>SAVE MIPROG.BIN 0800 0100
Guardando $0800-$08FF -> MIPROG.BIN
..
Guardado: 256 bytes ($0100)

>LOAD MIPROG.BIN 0800
Cargando MIPROG.BIN (256 bytes, $0100) -> $0800
..
OK: 256 bytes ($0100) en $0800-$08FF

>R
Ejecutando en $0800...
```

> **Nota**: `R` sin argumentos ejecuta en la última dirección usada (por `LOAD`), no en `$0800` fijo.

#### Tamaños en hexadecimal

`XRECV`, `LOAD`, `SAVE` y el modo carga (`L`) muestran el tamaño en decimal y en
hexadecimal entre paréntesis. El valor hex es el que necesita `SAVE`:

```
>XRECV 0800
OK: 14054 bytes ($36E6) en $0800-$3EE5

>SAVE JUEGO.BIN 0800 36E6     <- se copia tal cual del mensaje anterior
```

### Auto-boot desde BOOT.INI

Si existe un archivo `BOOT.INI` (mayúsculas o minúsculas) en la SD, el monitor lee su contenido, que debe ser el nombre de otro archivo binario, lo carga en `$0800` y lo ejecuta automáticamente al encender.

**¿Cómo usarlo?**

1. Crea un archivo `BOOT.INI` en la SD con el nombre del programa a ejecutar, por ejemplo:
   ```
   BASIC.BIN
   ```
2. Copia el programa (`BASIC.BIN`) también en la SD
3. Al encender la FPGA, el monitor hará todo automáticamente:
   ```
   --- Monitor 6502 v2.8.0 ---
   H=ayuda, SD=SD Card, Q=reset
   Inicializando SD Card...
     SD OK, tipo: SD
   Montando MicroFS...
     FS montado OK
   Cargando BASIC.BIN...
   Ejecutando en $0800...
   ```

**Comportamiento:**
- Al encender la FPGA, si `BOOT.INI` existe se ejecuta automáticamente
- Si el programa termina (RTS), vuelve al monitor normalmente
- `Q` reinicia el monitor **desactivando** el autoboot
- `QB` reinicia el monitor **releyendo** `BOOT.INI`
- El estado se guarda en el registro de hardware `$C004` bit 0, que **sobrevive** al reset de CPU (botón S1 y reset por software)
- Solo se pierde al **recargar el bitstream**; tras eso el autoboot vuelve a estar activo
- Si `BOOT.INI` no existe, está vacío, o el archivo mencionado no se encuentra, el monitor arranca normalmente

> **Importante:** `Q` deja el autoboot desactivado **hasta que uses `QB`** (o recargues el bitstream). No se reactiva solo.

### Control del autoboot desde un programa (`$C004` bit 0)

El monitor usa el **flag de usuario del FPGA** (`$C004`, bit 0) para decidir si
ejecuta `BOOT.INI`. Es un registro de hardware fuera del dominio de reset, así
que sobrevive a cualquier reinicio de la CPU (el problema de usar RAM es que el
stack de CC65 la pisa).

| Valor de `$C004` bit 0 | Al reiniciar |
|---|---|
| `1` | **Sin** autoboot → aparece el prompt del monitor |
| `0` | **Con** autoboot → lee `BOOT.INI` y ejecuta el programa |

**Para volver al monitor sin autoboot** (p. ej. al terminar tu programa):

```asm
; 6502 asm
    lda #$01
    sta $C004       ; desactivar autoboot
    jmp ($FFFC)     ; reset -> prompt del monitor
```

**Para volver ejecutando el autoboot:**

```asm
    lda #$00
    sta $C004       ; permitir autoboot
    jmp ($FFFC)     ; reset -> monitor + BOOT.INI
```

**Desde C (cc65):**

```c
#include <stdint.h>

#define SYSFLAGS (*((volatile uint8_t*)0xC004))

/* Reset real por el vector: vuelve a _init -> main -> monitor_run.
 * Es lo que hay que usar desde una aplicacion. */
#define reset_no_boot()   do { SYSFLAGS = 0x01; __asm__("jmp ($FFFC)"); } while (0)
#define reset_with_boot() do { SYSFLAGS = 0x00; __asm__("jmp ($FFFC)"); } while (0)
```

> **`jmp ($FFFC)` vs `jmp $8000`:** los dos reentran al monitor, pero solo el
> primero pasa por el vector RESET. Para volver al prompt con el flag recien
> escrito, usar `jmp ($FFFC)`; es lo que hace el launcher al salir con `Q`.

#### Lanzar el autoboot desde una aplicacion ya cargada

Una aplicacion puede pedir que, al volver, se cargue y ejecute `BOOT.INI`:

```c
/* volver al launcher (o a lo que diga BOOT.INI) */
reset_with_boot();
```

O en ensamblador:

```asm
    lda #$00
    sta $C004       ; permitir autoboot
    jmp ($FFFC)     ; reset -> monitor -> BOOT.INI
```

**Ejemplo practico:** un juego que quiere volver al menu al terminar
(`BOOT.INI` suele apuntar al launcher):

```c
void volver_al_menu(void) {
    sei();                        /* PARAR IRQ antes de reiniciar */
    SYSFLAGS = 0x00;              /* el monitor ejecutara BOOT.INI */
    __asm__("jmp ($FFFC)");
}
```

Y si quiere volver a un prompt limpio en vez de al menu:

```c
void volver_al_prompt(void) {
    sei();
    SYSFLAGS = 0x01;              /* el monitor NO ejecutara BOOT.INI */
    __asm__("jmp ($FFFC)");
}
```

> **Antes de resetear**, si el programa usa interrupciones o el SID, conviene
> deshabilitarlas (`sei`) para no dejar el hardware a medias durante el reinicio.
>
> **Nota sobre el hardware:** los bits 7-1 de `$C004` siempre leen 0. Ver
> `docs/03-FORMATOS-Y-MEMORIA.md` del proyecto `fpga-6502-16k`.

---

## Mapa de Memoria

| Rango | Tamaño | Descripción |
|-------|--------|-------------|
| `$0000-$00FF` | 256 bytes | Zero Page |
| `$0100-$01FF` | 256 bytes | Stack del 6502 |
| `$0200-$07FF` | ~1.5 KB | Variables del monitor (BSS) |
| `$0800-$3DFF` | ~13.5 KB | **RAM usuario** (para programas) |
| `$3E00-$3FFF` | 512 bytes | Stack de CC65 |
| `$4000-$7FFF` | 16 KB | **RAM usuario** (solo hardware de 32 KB) |
| `$C000-$C0FF` | 256 bytes | Puertos I/O |
| `$8000-$BFFF` | 16 KB | ROM (este monitor) |

**RAM libre para programas:** `$0800-$3DFF` (~13.5 KB) y, con 32 KB de RAM, también `$4000-$7FFF` (16 KB)

> ⚠️ **Importante**: Los programas deben cargarse desde $0800 para no interferir con los buffers del sistema de archivos.

---

## Hardware Soportado

| Puerto | Dirección | Descripción |
|--------|-----------|-------------|
| LEDs | `$C001` | 6 LEDs (bits 0-5) |
| LED Config | `$C003` | Configuración E/S (0=salida) |
| **Flag de usuario** | `$C004` | **bit 0 R/W, persiste al reset** (usado por `Q`/`QB` para el autoboot) |
| I2C | `$C010-$C014` | Bus I2C (prescaler, control, datos, cmd/status) |
| UART Data | `$C020` | Datos TX/RX |
| UART Status/Control | `$C021` | Estado UART (lectura) / Control (escritura) |
| UART Baud Low | `$C022` | Divisor baudrate (byte bajo) |
| UART Baud High | `$C023` | Divisor baudrate (byte alto) |
| Timer | `$C030-$C03C` | Timer/RTC de 32-bit (ticks, microsegundos) |
| SPI RX Data | `$C040` | Dato SPI recibido (read only) |
| SPI TX Data | `$C041` | Dato a transmitir (write inicia TX) |
| SPI Status | `$C042` | Estado SPI (RRDY, TRDY, TMT) |
| SPI Control | `$C043` | Control SPI (interrupts) |
| SPI SS Mask | `$C044` | Máscara Slave Select |
| SPI CS Enable | `$C045` | CS Enable (bit0=1 activa CS) |
| **SD Card** | via SPI `$C040-$C045` | Tarjeta SD accesada por SPI (CS = bit0) |

---

## ROM API

La ROM incluye una **API completa** para que programas externos puedan acceder a funciones del sistema sin incluir las librerías. La tabla de saltos está en `$BF00` y permite llamadas desde C o ensamblador.

### Funciones Disponibles

> **Nota sobre parámetros:** Las funciones marcadas con `[ZP]` leen parámetros de Zero Page fijo en lugar del stack de CC65. Son para programas externos que tienen su propio stack. Las funciones sin marca usan fastcall (parámetros solo en registros A/X).

**SD Card**

| Dirección | Función | Conv. | Descripción |
|-----------|---------|:-----:|-------------|
| `$BF00` | `sd_init()` | — | Inicializar SD Card |
| `$BF72` | `sd_read_sector` | [ZP] | Leer sector raw: sector en $F0-$F3, buf en $F4-$F5 |
| `$BF75` | `sd_write_sector` | [ZP] | Escribir sector raw: sector en $F0-$F3, buf en $F4-$F5 |
| `$BF78` | `sd_is_ready()` | — | Verificar si SD está lista |
| `$BF7B` | `sd_get_type()` | — | Obtener tipo (SD/SDHC) |

**MicroFS (Sistema de archivos)**

| Dirección | Función | Conv. | Descripción |
|-----------|---------|:-----:|-------------|
| `$BF03` | `mfs_mount()` | — | Montar sistema de archivos |
| `$BF06` | `mfs_open` | [ZP] | Abrir archivo: name ptr en $F4-$F5 |
| `$BF09` | `mfs_read` | [ZP] | Leer datos: buf en $F0-$F1, len en $F2-$F3 |
| `$BF0C` | `mfs_close()` | — | Cerrar archivo |
| `$BF0F` | `mfs_get_size()` | — | Obtener tamaño |
| `$BF12` | `mfs_list` | [ZP] | Listar: index en $F4, info ptr en $F5-$F6 |
| `$BF27` | `mfs_read_ext()` | [ZP] | Leer con params en ZP ($F0-$F3) |
| `$BF3C` | `mfs_create(name, size)` | — | Crear archivo |
| `$BF3F` | `mfs_write` | [ZP] | Escribir datos: buf en $F4-$F5, len en $F6-$F7 |
| `$BF42` | `mfs_delete` | [ZP] | Eliminar archivo: name ptr en $F4-$F5 |
| `$BF45` | `mfs_format()` | — | Formatear SD |
| `$BF7E` | `mfs_load_file` | [ZP] | Cargar archivo SD a memoria: name en $F4-$F5, addr en $F6-$F7 |
| `$BF81` | `mfs_load_run` | [ZP] | Cargar y ejecutar archivo SD: name en $F4-$F5, addr en $F6-$F7 |
| `$BF84` | `mfs_seek(offset)` | — | Posicionar puntero de lectura: offset en A/X |

**UART**

| Dirección | Función | Descripción |
|-----------|---------|-------------|
| `$BF15` | `uart_init()` | Inicializar UART |
| `$BF18` | `uart_putc(c)` | Enviar carácter |
| `$BF1B` | `uart_getc()` | Recibir carácter |
| `$BF1E` | `uart_puts(str)` | Enviar string |
| `$BF21` | `uart_rx_ready()` | UART RX listo |
| `$BF24` | `uart_tx_ready()` | UART TX listo |
| `$BF36` | `uart_clear_errors()` | Limpiar flags error UART |
| `$BF39` | `uart_set_baudrate(div)` | Configurar baudrate UART |

**XMODEM**

| Dirección | Función | Descripción |
|-----------|---------|-------------|
| `$BF2A` | `xmodem_receive(addr)` | Recibir via XMODEM desde PC |

**Timer**

| Dirección | Función | Descripción |
|-----------|---------|-------------|
| `$BF2D` | `get_micros()` | Leer microsegundos desde reset |
| `$BF30` | `delay_us(us)` | Retardo en microsegundos |
| `$BF33` | `delay_ms(ms)` | Retardo en milisegundos |

**SPI**

| Dirección | Función | Descripción |
|-----------|---------|-------------|
| `$BF48` | `spi_init()` | Inicializar SPI |
| `$BF4B` | `spi_select(cs)` | Seleccionar chip SPI |
| `$BF4E` | `spi_deselect()` | Deseleccionar chip |
| `$BF51` | `spi_transfer(data)` | Transferir byte (envía y recibe) |
| `$BF54` | `spi_send(data)` | Enviar byte (ignora respuesta) |
| `$BF57` | `spi_receive()` | Recibir byte (envía $FF) |
| `$BF5A` | `spi_busy()` | Verificar si SPI está ocupado |

**I2C**

| Dirección | Función | Descripción |
|-----------|---------|-------------|
| `$BF5D` | `i2c_init()` | Inicializar bus I2C |
| `$BF60` | `i2c_start(dev, rw)` | Iniciar comunicación (START) |
| `$BF63` | `i2c_stop()` | Detener comunicación (STOP) |
| `$BF66` | `i2c_write_byte(data)` | Escribir un byte (retorna ACK) |
| `$BF69` | `i2c_read_byte(ack)` | Leer un byte (ACK/NACK) |
| `$BF6C` | `i2c_write(dev,mem,ab,buf,cnt)` | Escribir bloque completo |
| `$BF6F` | `i2c_read(dev,mem,ab,buf,cnt)` | Leer bloque completo |

**Identificador de ROM API**

| Dirección | Contenido |
|-----------|-----------|
| `$BF87` | Magic "ROMAPI" + versión (v2.6) |

### Uso desde C

```c
#include "romapi.h"

// Inicializar SD y montar FS
rom_sd_init();
rom_mfs_mount();

// Crear y escribir archivo
rom_mfs_create("test.txt", 100);
rom_mfs_write("Hola Mundo!", 11);
rom_mfs_close();

// Leer archivo
rom_mfs_open("test.txt");
char buffer[100];
int len = rom_mfs_read(buffer, 100);
rom_mfs_close();
```

### Uso desde Ensamblador

```asm
    JSR $BF00   ; sd_init
    JSR $BF03   ; mfs_mount
    JSR $BF3C   ; mfs_create (parámetros en stack)
```

> 📝 **Nota**: Las funciones de escritura (`mfs_create`, `mfs_write`, `mfs_delete`, `mfs_format`) fueron agregadas en v2.4.1 para completar la API.

### Vídeo en ROM (`$BE40`)

Desde la v2.8.0 la ROM incluye las funciones de `videocore-6502-cc65`. La tabla
empieza con la firma `VC` y la versión (`$BE40-$BE42`); cada función es un
`JMP` de 3 bytes a partir de `$BE43`. Las direcciones están en
[src/vctable.s](src/vctable.s) y no cambian entre versiones; quedan 13
entradas reservadas.

**En C, solo con `romapi.h`:** las 50 funciones están como macros `rom_vc_*`,
sin enlazar ninguna librería:

```c
#include "romapi.h"

if (!rom_vc_present()) return 1;   /* monitor anterior a v2.8.0 */
rom_vc_wait_ready();
rom_vc_put_str(5, 3, "HOLA");
```

**En C, con `vcrom.lib`:** se usa el mismo `video.h` y solo cambia la librería
que se enlaza. El binario queda más pequeño si hay muchas llamadas.

1. Compilar el puente: `cd romvideo && make` genera `output/vcrom.lib`.
2. Enlazar `vcrom.lib` en lugar de `vc.lib`.
3. Comprobar la ROM antes de usar el vídeo (en un monitor anterior las
   llamadas fallarían):

```c
#include "romvideo.h"
#include "video.h"

if (!vc_rom_present()) return 1;   /* monitor anterior a v2.8.0 */
vc_wait_ready();
```

**En ensamblador:** el último parámetro va en A (o A/X) y los demás en `$F0...`,
empezando por el más cercano al último; los de 16 bits, byte bajo primero:

```asm
    ; vc_put_cell(col, row, tile)
    lda #5
    sta $F0         ; row
    lda #10
    sta $F1         ; col
    lda #'A'        ; tile
    jsr $BEA6
```

- Destruyen A, X, Y y los temporales del monitor (`$16-$1F`). No usan página
  cero por encima de `$1F` salvo leer `$F0-$F7`.
- No son reentrantes: no llamarlas a la vez desde el programa y una IRQ.

---

```
├── src/
│   ├── main.c              # Programa principal
│   ├── startup.s           # Código de inicio
│   └── simple_vectors.s    # Vectores NMI, RESET, IRQ
├── libs/                   # Librerías (no incluidas, repos separados)
│   ├── monitor/            # Monitor interactivo
│   ├── uart/               # Comunicación UART
│   ├── spi-6502-cc65/      # Bus SPI
│   ├── sdcard-spi-6502-cc65/  # Driver SD Card
│   └── microfs-6502-cc65/  # Sistema de archivos
├── ├── leds/               # Plantilla: efecto Knight Rider (ASM)
│   │   ├── src/main.s      # Código fuente
│   │   ├── config/programa.cfg # Configuración del linker
│   │   ├── makefile        # Compilación
│   │   └── README.md       # Documentación
│   ├── leds_c/             # Plantilla: efectos LEDs (C + ROM API)
├── config/
│   └── fpga.cfg            # Configuración del linker cc65
├── scripts/
│   └── bin2rom3.py         # Conversor BIN → VHDL
├── build/                  # Archivos compilados (generado)
├── output/
│   └── rom.vhd             # ROM generada para FPGA
└── makefile                # Sistema de compilación
```

---

## Historial de Versiones

### v2.8.0 (2026-11-24)
- **Feature**: Rutinas de vídeo en ROM: las 50 funciones de
  `videocore-6502-cc65`, con una tabla de saltos fija en `$BE40`. Los juegos
  las usan con las macros `rom_vc_*` de `romapi.h` o enlazando
  `romvideo/output/vcrom.lib` en lugar de `vc.lib`.
- **Feature**: El comando `I` muestra la RAM `$4000-$7FFF` del hardware de
  32 KB. Los programas pueden usar esos 16 KB además de `$0800-$3DFF`.
- **Fix**: `mfs_list` de la ROM API (`$BF12`) devolvía `$EA` en lugar de los
  datos del archivo, porque su buffer temporal quedaba en ROM.
- **Optimization**: Monitor más pequeño, con los mismos comandos y la misma
  salida: desensamblador con tablas, textos unidos y sin funciones sin uso.
- **Compatibilidad**: No cambian la ROM API de `$BF00` (direcciones,
  parámetros y registros), las variables ni el stack (`$3E00-$3FFF`). Los
  programas anteriores funcionan sin recompilar, y la ROM sirve para hardware
  de 16 KB (donde `$4000-$7FFF` no existe) y de 32 KB.

### v2.7.0 (2026-11-03)
- **Feature**: `XRECV`, `LOAD`, `SAVE` y el modo de carga muestran el tamaño
  también en hexadecimal, para usarlo directamente en `SAVE nombre addr len`
  sin convertirlo a mano.
- **Feature**: Comando `QB` reinicia releyendo `BOOT.INI`. `Q` reinicia sin
  autoboot. El estado vive en el registro de hardware `$C004` bit 0, que
  sobrevive al reset de CPU (S1 y reset por software).
- **Change**: El autoboot deja de usar la RAM en `$3FFE-$3FFF` (el stack de
  CC65 la pisaba). **Requiere un bitstream con el flag `$C004`.**
- **Fix**: `mfs_streq` de MicroFS ignora mayúsculas/minúsculas, así que
  `DEL`/`LOAD`/`CAT` funcionan con archivos creados en minúsculas.
- **Build**: El Makefile detecta `cmd.exe` o `sh`, crea `build/` antes de
  compilar y sigue las dependencias de cabeceras.
- **Build**: `bin2rom3.py` genera el VHDL con LF también en Windows y sin
  marca de tiempo, así que el mismo código produce el mismo archivo.
- **Optimization**: `startup.s` usa direccionamiento de página cero para
  `ptr1`/`ptr2`/`count` (elimina 3 warnings, ~26 bytes menos de código).

### v2.6.3 (2026-06-29)
- **Feature**: Nueva función `mfs_seek(offset)` en ROM API ($BF84): posiciona el puntero
  de lectura del archivo abierto. Parámetro offset en A/X (fastcall).
- **Update**: Librería MicroFS actualizada desde el repo (agrega `mfs_seek`)
- **Change**: Magic ROM API movido de $BF84 a $BF87

### v2.6.2 (2026-06-27)
- **Fix**: `SAVE` fallaba con error 03 al crear archivos con nombres de 12 caracteres (ej: `launcher.bin`)
  - `mfs_create()` truncaba el nombre a 11 chars y luego fallaba al reabrir el archivo
  - Ahora inicializa el estado del archivo directamente sin comparación de strings

### v2.6.1 (2026-06-27)
- **Feature**: Nuevas funciones en ROM API para programas externos:
  - `mfs_load_file` ($BF7E): carga un archivo de SD a memoria
  - `mfs_load_run` ($BF81): carga y ejecuta un archivo de SD
  - Parámetros vía ZP fijo: `$F4-$F5` = nombre archivo, `$F6-$F7` = dirección
  - Ideal para reproductores, loaders y programas que necesitan cargar otros archivos

### v2.6.0 (2026-06-27)
- **Feature**: SD montada automáticamente al iniciar el monitor (ya no requiere escribir `SD`)
- **Feature**: Auto-boot desde SD: si existe `BOOT.INI` (case-insensitive), lee su contenido
  (nombre de otro archivo, ej: `BASIC.BIN`), lo carga en `$0800` y lo ejecuta automáticamente.
  Solo ocurre UNA VEZ. Al salir del programa booteado, vuelve al monitor sin rebootear.
- **Fix**: `R` sin argumentos ahora usa `last_addr` (última dirección usada por `LOAD`) en vez de `$0800` fijo
- **Optimization**: Textos de ayuda acortados para que todo quepa en 16KB ROM

### v2.5.10 (2026-05-17)
- **Change**: `SDFMT` como único comando de formateo (reemplaza `SDFORMAT`).

### v2.5.9 (2026-05-17)
- **Fix**: `mfs_open` ($BF06) y `mfs_delete` ($BF42) wrappers ZP.
- **Fix**: `R` sin argumento vuelve a `$0800`.

### v2.5.8 (2026-05-17)
- **Fix**: `R` sin argumento vuelve a `$0800`

### v2.5.7 (2026-05-17)
- **Fix**: `mfs_list_wrap` usa buffer temporal en BSS. Corrige nombres truncados.

### v2.5.6 (2026-05-17)
- **Fix**: `mfs_list_wrap` usa `pusha` en vez de `pushax` para `uint8_t`

### v2.5.5 (2026-05-17)
- **Fix**: Wrappers ZP corregidos: ahora siguen la convención CC65 (1er parámetro en stack, 2do en AX)
- **Fix**: `mfs_create`, `mfs_write`, `mfs_read`, `mfs_list` ahora funcionan correctamente desde programas externos

### v2.5.4 (2026-05-17)
- **Feature**: Wrappers ZP fijo en ROM API para funciones con stack
  - `mfs_read` ($BF09) via $F0-$F3
  - `mfs_list` ($BF12) via $F4-$F6
  - `mfs_create` ($BF3C) via $F4-$F7
  - `mfs_write` ($BF3F) via $F4-$F7
  - `sd_read_sector` ($BF72) via $F0-$F5
  - `sd_write_sector` ($BF75) via $F0-$F5

### v2.5.3 (2026-05-17)
- **Feature**: SD sector functions en ROM API: `sd_read_sector`, `sd_write_sector`, `sd_is_ready`, `sd_get_type`
- **Fix**: `Q` ahora hace reset real via `JMP ($FFFC)` (reinicia CPU y monitor)

### v2.5.1 (2026-05-15)
- **Fix**: Texto de ayuda más claro

### v2.5.0 (2026-05-15)
- **Feature**: **SPI** en ROM API ($BF48-$BF5A): init, select, deselect, transfer, send, receive, busy
- **Feature**: **I2C** en ROM API ($BF5D-$BF6F): init, start, stop, write_byte, read_byte, write, read
- **Feature**: Banner simplificado (ahorra espacio en ROM)
- **Feature**: Implementada `mfs_read_ext` en MicroFS para ROM API ($BF27)
- **Fix**: Comando `R` ahora usa `last_addr` como default en lugar de `$0800` fijo
- **Fix**: `XRECV` ahora actualiza `last_addr`
- **Version**: Bump a v2.5.0

### v2.4.2 (2026-05-11)
- **Feature:** Implementada `mfs_read_ext` en MicroFS para ROM API ($BF27)

### v2.4.1 (2026-05-02)
- ✅ **ROM API completa**: Agregadas funciones de escritura para MicroFS (`mfs_create`, `mfs_write`, `mfs_delete`, `mfs_format`)
- ✅ Actualización de versión en títulos de inicio y ROM generada
- ✅ Mejoras en documentación de ROM API

### v2.3.0 (2024-XX-XX)
- ✅ Soporte completo SD Card con MicroFS
- ✅ XMODEM para transferencia de archivos
- ✅ ROM API inicial con funciones de lectura
- ✅ Plantillas de programas incluidas

---

## Instalación

### Requisitos
- [cc65](https://cc65.github.io/) instalado (configurar ruta en makefile)
- Python 3 para el script de conversión
- Librerías en `libs/` (clonar de repos separados):
    - uart
    - spi-6502-cc65
    - i2c-6502-cc65
    - sdcard-spi-6502-cc65
    - microfs-6502-cc65
    - monitor

### Compilar
```bash
make
```

### Cargar en FPGA
Copiar `output/rom.vhd` al proyecto FPGA y sintetizar con Gowin EDA.

---s Plantillas (Recomendado)

Existen **tres plantillas** completas según tus necesidades:

#### Plantilla en Ensamblador (`examples/leds/`)
Ideal para programas pequeños y rápidos

### 🚀 Usar la Plantilla (Recomendado)

La carpeta `examples/leds/` contiene una **plantilla completa** para crear programas en ensamblador:

```bash
cd examples/leds
make        # Compilar
make info   # Ver tamaño
make map    # Ver mapa de memoria
```

El programa compilado (`output/leds.bin`) se carga en el monitor:

```
SD                      ; Inicializar SD
LOAD LEDS.BIN           ; Cargar programa (default $0800)
R                       ; Ejecutar
```
 en ASM:**
1. Copia la carpeta `examples/leds/` con otro nombre
2. Edita `src/main.s` con tu código
3. Compila con `make`

Ver [examples/leds/README.md](examples/leds/README.md)

#### Plantilla en C (`examples/leds_c/`)
Ideal para programas complejos usando ROM API:

```bash
cd examples/leds_c
make        # Compilar
make info   # Ver tamaño
```

Características:
- ✅ Usa **ROM API** (UART, Timer hardware)
- ✅ Código en C más fácil de mantener
- ✅ Tres efectos de LEDs con timing preciso
- ✅ Tamaño compacto (~1.2KB)

**Para crear tu propio programa en C:**
1. Copia la carpeta `examples/leds_c/` con otro nombre
2. Edita `src/main.c` con tu código
3. Compila con `make`

Ver [examples/leds_c/README.md](examples/leds_c/README.md)

### Requisitos
**Para crear tu propio programa:**
1. Copia la carpeta `examples/leds/` con otro nombre
2. Edita `src/main.s` con tu código
3. Compila con `make`

Ver documentación completa en `examples/leds/README.md`

### Mapa de Memoria para Programas

| Rango | Uso |
|-------|-----|
| `$0002-$001F` | Zero Page del Monitor (**NO USAR**) |
| `$0020-$007F` | Zero Page disponible para programas |
| `$0100-$01FF` | Stack del 6502 (compartido) |
| `$0200-$07FF` | BSS del Monitor (**NO USAR**) |
| `$0800-$3DFF` | **RAM para programas** |
| `$3E00-$3FFF` | Stack de CC65 |
| `$4000-$7FFF` | **RAM para programas** (solo hardware de 32 KB) |
| `$C001` | Puerto LEDs (lógica negativa) |

### Programa en Ensamblador (Manual)

```asm
; ejemplo.s
.segment "STARTUP"

LEDS = $C001

start:
    lda #$00        ; Encender todos (lógica negativa)
    sta LEDS
loop:
    jmp loop        ; Loop infinito
```

Compilar:
```bash
ca65 -t none -o ejemplo.o ejemplo.s
ld65 -C examples/leds/config/programa.cfg -o EJEMPLO.BIN ejemplo.o
> **Nota:** El Timer ($C030-$C03C) se accede directamente por hardware, no está en la ROM API.

```

### Cargar y ejecutar
```
>SD
>LOAD EJEMPLO.BIN
>R
```

---

## Changelog

### v2.4.0 (2026-01-22)
- **Feature:** ROM API - Funciones para configurar baudrate UART
- **Feature:** `uart_set_baudrate()` en $BF39 para cambiar velocidad UART
- **Feature:** `uart_clear_errors()` en $BF36 para limpiar flags de error
- **Feature:** Constantes de baudrate predefinidas (9600, 19200, 38400, 57600, 115200 bps)
- **Hardware:** Registros UART expandidos ($C022-$C023 para control de baudrate)
- **Docs:** Actualizada documentación de ROM API y hardware

### v2.3.0 (2026-01-13)
- **Change:** Menú de ayuda actualizado (S/T/V eliminados, deshabilitados por XMODEM)
- **Fix:** Ayuda detallada ya no muestra comandos no disponibles

### v2.2.0 (2026-01-08)
- **Feature:** ROM API - Jump Table en $BF00 para programas standalone
- **Feature:** mfs_read_ext ($BF27) con parámetros en ZP fijo para programas externos
- **Feature:** Header `include/romapi.h` para programas en C
- **Docs:** Documentación ROM API actualizada

### v2.1.0 (2026-01-08)
- **Feature:** Comando XRECV para transferencia XMODEM desde PC
- **Feature:** Comando SDFORMAT para formatear SD Card
- **Change:** Comando R ahora ejecuta (Run), RD para leer bytes
- **Change:** R sin parámetro ejecuta en $0800 por defecto
- **Fix:** Bug en microfs que corrompía archivos >512 bytes
- **Change:** Dirección default de carga cambiada a $0800 (LOAD y XRECV)
- **Change:** RAM usuario ahora desde $0800 (BSS del monitor ocupa $0200-$07FF)
- **Docs:** Todos los ejemplos actualizados para iniciar en $0800

### v2.0.4 (2026-01-05)
- **Feature:** Plantilla de programa en ensamblador (`examples/leds/`)
- **Optim:** Librería UART reescrita en ensamblador
- **Docs:** Documentación completa para crear programas
- **Docs:** Mapa de memoria para programas cargados
- **Fix:** Zero Page de programas movida a $0020 (evita conflicto con monitor)

### v2.0.3 (2024-12-31)
- **Fix:** Corregido bug de corrupción de memoria en microfs al leer archivos >512 bytes
- **Fix:** Mejorado cálculo de sector en `mfs_read()` y `mfs_write()`
- **Feature:** Nueva función `mfs_get_size()` en microfs
- **Feature:** LOAD muestra tamaño del archivo al cargar

### v2.0.0
- Versión inicial con soporte SD Card
- Comandos: RD, W, D, L, R, F, M, I, S, T, V
- Comandos SD: SD, LS, SAVE, LOAD, DEL, CAT
- Ayuda contextual por comando (H cmd)

---

## 💖 Apóyame

Si disfrutas de este proyecto, considera apoyarme:

[![Support me on Ko-fi](https://img.shields.io/badge/Ko--fi-Apóyame-FF5E5B?logo=kofi&logoColor=white&style=for-the-badge)](https://ko-fi.com/nelsonfigueroa2k)

---

## Licencia

Este proyecto está licenciado bajo la **GNU General Public License v3.0**.
Consulta el archivo LICENSE para más detalles.
