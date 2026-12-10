
# Monitor 6502 v3.11.0 - Tang Nano 9K

🚀 **Monitor/Debugger interactivo** para CPU 6502 sobre FPGA Tang Nano 9K via UART con soporte de **SD Card**, **XMODEM**, **SPI**, **I2C** y **vídeo**.

Permite programar, depurar y ejecutar código en tiempo real a través de una interfaz de comandos estilo Wozmon.

## Características

- ✅ CPU 6502 @ 3.375 MHz en FPGA Tang Nano 9K
- ✅ Monitor interactivo via UART (115200 baud)
- ✅ Lectura/escritura de memoria
- ✅ Carga de programas en hexadecimal
- ✅ Ejecución de código en cualquier dirección
- ✅ Desensamblador básico 6502 (52 opcodes; el resto se muestra como `???`)
- ✅ Mapa de memoria (`I`)
- ✅ **SD Card FAT16/FAT32**: guardar, cargar, listar, eliminar archivos (la SD se lee y escribe también en el PC)
- ✅ **XMODEM**: transferencia de archivos desde PC
- ✅ **ROM API**: 46 funciones en `$BF00` (SD Card, archivos FAT, UART, Timer, SPI, I2C, XMODEM)
- ✅ **Vídeo en ROM**: todo el core de vídeo, 72 funciones en dos tablas (`$BE40` y `$BDC0`): tiles, sprites, texto, paletas, scroll, colisiones, IRQ de vídeo, fundido, lectura de la VRAM y franjas en la tabla de scroll
- ✅ **SPI** en ROM API: init, select, deselect, transfer, send, receive, busy
- ✅ **I2C** en ROM API: init, start, stop, write_byte, read_byte, write, read
- ✅ **Ayuda contextual** por comando (`H cmd`)
- ✅ Control de 6 LEDs
- ✅ **30 KB de RAM seguidos** para programas (`$0800-$7FFF`)
- ✅ ROM de 16KB
- ✅ Compilación con cc65
- ✅ **Plantillas y ejemplos** en [examples/](examples/README.md)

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
| **R** | `R [addr]` | Ejecutar programa (default: última dirección usada) |
| **RD** | `RD addr` | Leer byte de memoria |
| **W** | `W addr val` | Escribir byte en memoria |
| **D** | `D addr [len]` | Dump memoria hex+ASCII (default: 64 bytes) |
| **L** | `L [addr]` | Cargar bytes hex interactivo (terminar con `.`) |
| **F** | `F addr len val` | Llenar memoria con valor |
| **M** | `M [addr] [n]` | Desensamblar n instrucciones (hex, default: 10 = 16) |

### Comandos de Análisis de Memoria

| Comando | Sintaxis | Descripción |
|---------|----------|-------------|
| **I** | `I` | Info del sistema (mapa de memoria) |

### Comandos SD Card

| Comando | Sintaxis | Descripción |
|---------|----------|-------------|
| **SD** | `SD` | Inicializar SD Card (se hace sola al arrancar) |
| **LS** | `LS` | Listar archivos |
| **SAVE** | `SAVE file addr len` | Guardar `len` bytes de memoria (1-8000 hex) |
| **LOAD** | `LOAD file [addr]` | Cargar archivo a memoria (default: $0800) |
| **DEL** | `DEL file` | Eliminar archivo |
| **CAT** | `CAT file` | Ver en hex los primeros 256 bytes |
| **SDFMT** | `SDFMT` | Formatear SD (borra todo) |
| **CD** | `CD carpeta` | Entrar en una carpeta. Acepta rutas: `CD /JUEGOS/NIVEL1`, `CD ..`, `CD /` |
| **MKDIR** | `MKDIR carpeta` | Crear una carpeta |
| **RMDIR** | `RMDIR carpeta` | Borrar una carpeta vacía |

### Comandos PSRAM (v3.7.0)

Necesitan el core con bancos de PSRAM (fpga-6502-16k, Fase 25). Las direcciones son
físicas, de 22 bits (`000000`-`3FFFFF`); los datos van de `008000` en adelante (abajo
está la RAM normal).

| Comando | Sintaxis | Descripción |
|---------|----------|-------------|
| **PLOAD** | `PLOAD file dir` | Copia el archivo entero de la SD a la PSRAM, **sin el límite de 64 KB** de `LOAD`. Dice bytes, milisegundos y KB/s |
| **PD** | `PD dir [n]` | Volcado hex de la PSRAM (como `D`, `n` por defecto 64) |

```
/nes>PLOAD 3-DBAT~1.NES 100000
Cargando 3-DBAT~1.NES -> PSRAM $100000
OK: 131088 de 131088 bytes en 5685 ms (23 KB/s)

/nes>PD 100000 10
100000: 4E 45 53 1A 08 00 21 00 00 00 00 00 00 00 00 00 |NES...!.........|
```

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
8000: A2 FF 9A A9 FF 85 0E A9 3F 85 0F 20 17 80 20 55 |........?.. .. U|
...
```

### Cargar y ejecutar programa
```
>L 0800
Modo carga en $0800 (terminar con '.')
:A9 3F 8D 01 C0 60 .
Cargados 6 bytes ($0006)

>M 0800 3
0800  A9 3F    LDA# $3F
0802  8D 01 C0 STAab $C001
0805  60       RTS

>R 0800
Ejecutando en $0800...
Retorno de $0800
```


### Usar SD Card

La SD se monta **automáticamente** al iniciar el monitor, ya no es necesario escribir el comando `SD`.

#### Sistema de archivos FAT (v3.0.0)

Desde la v3.0.0 la SD usa **FAT16 o FAT32**, el formato normal de las tarjetas:
se puede preparar y leer en el PC. Antes usaba MicroFS, un formato propio que el
PC no entendía. La ROM API es la misma, así que los programas siguen funcionando
sin recompilar.

- **Preparar la tarjeta**: formatearla en el PC como FAT32 (o FAT16) y copiar los
  archivos en la raíz. exFAT **no** sirve: las SD de 64 GB o más vienen en exFAT
  y hay que formatearlas como FAT32.
- **Particiones**: se usa la primera partición del MBR, o la tarjeta entera si no
  tiene MBR.
- Nombres **8.3** (`JUEGO.BIN`, `RECORDS.DAT`), sin distinguir mayúsculas. La
  etiqueta de volumen y los archivos o carpetas ocultos o de sistema no se ven.
  Un nombre largo del PC aparece con su nombre corto (`NOMBRE~1.TXT`).
- **Carpetas** (desde la v3.1.0): ver [Carpetas](#carpetas-v310).
- **Tamaño máximo por archivo: 65.535 bytes**, como antes. Si un archivo del PC es
  más grande, se ve con ese tamaño y solo se leen esos bytes.
- **`LS` muestra todas las carpetas y todos los archivos** de la carpeta actual
  (desde la v3.2.0; antes, solo los 16 primeros archivos). `LOAD`, `CAT`, `DEL`
  y `SAVE` encuentran cualquier archivo de la carpeta actual. En la ROM API,
  `mfs_list` sigue dando los 16 primeros (por compatibilidad) y `fat_readdir`
  los da todos.
- **Nombres de 11 letras sin punto**: ocupan nombre y extensión, así que
  `ABCDEFGHBIN` es el archivo `ABCDEFGH.BIN` del PC. Los nombres 8.3 completos
  (12 caracteres con el punto) se listan así, sin punto, para que quepan en los
  12 bytes de `mfs_fileinfo_t`.
- **`SDFMT`** deja la tarjeta vacía. Si ya tiene FAT, conserva el formato y el
  tamaño (borra las FAT y la raíz; en una tarjeta grande tarda unos segundos). Si
  no tiene, crea un MBR con una partición FAT16 de 8 MB en el sector 2048, que
  sirve en cualquier SD. Para usar toda la tarjeta, formatear en el PC.
- Las tarjetas con **MicroFS** (v2.9.x o anterior) no se pueden leer: hay que
  copiar sus archivos antes de actualizar y pasarlos a una tarjeta FAT.
- **Errores al arrancar**: `Error SD: 0x` es de la **tarjeta**, antes de leer el
  disco (01 no contesta a tiempo, 02 rechaza un comando, 03 no entra en modo SPI);
  no lo causan los archivos ni las carpetas. `Error FS: 02` es que la tarjeta no
  tiene FAT16/FAT32. Si aparece `Error SD` de vez en cuando, el comando `SD` lo
  reintenta; si se repite, revisar el contacto de la tarjeta y la alimentación
  (un reinicio de la placa justo al iniciar la SD indica una caída de tensión).
  Desde la v3.2.3 el monitor repite el primer comando hasta 10 veces.

```
--- Monitor 6502 v3.11.0 ---
H=ayuda, SD=SD Card, Q=reset

Inicializando SD Card...
  SD OK, tipo: SD
Montando FAT...
  FAT32 montado OK

>
```

Listar, guardar y cargar archivos:
```
>LS
Archivos:
  PACMAN.BIN  13955 bytes
  TETRIS.BIN  13626 bytes
Total: 2 archivos

>SAVE MIPROG.BIN 0800 0100
Guardando $0800-$08FF -> MIPROG.BIN
..
Guardado: 256 bytes ($0100)

>LOAD MIPROG.BIN 0800
Cargando MIPROG.BIN (256 bytes, $0100) -> $0800
..
OK: 256 bytes ($0100) en $0800 -$08FF

>R
Ejecutando en $0800...
```

> **Nota**: `R` sin argumentos ejecuta en la última dirección usada (por `LOAD`), no en `$0800` fijo.

#### Carpetas (v3.1.0)

Desde la v3.1.0 se puede entrar en las carpetas de la tarjeta, crearlas y
borrarlas. `LOAD`, `SAVE`, `DEL`, `CAT` y `LS` trabajan en la **carpeta
actual**, que el prompt muestra delante del `>` (en la raíz sale solo `>`).

```
>MKDIR JUEGOS

>CD JUEGOS

/JUEGOS>SAVE NIVEL.DAT 2000 100
Guardando $2000-$20FF -> NIVEL.DAT
...
/JUEGOS>CD ..

>LS
Archivos:
  JUEGOS  <DIR>
  PACMAN.BIN  13955 bytes
Total: 1 archivos
```

- **`CD`** acepta un nombre o una ruta: `CD JUEGOS`, `CD JUEGOS/NIVEL1`,
  `CD /JUEGOS` (desde la raíz), `CD ..` (subir), `CD ../OTRA`, `CD /` (la
  raíz). Sirven `/` y `\`. Si alguna carpeta de la ruta no existe, no cambia
  nada.
- **La ruta completa tiene como mucho 39 caracteres** (`/JUEGOS/NIVEL1`); más
  hondo, `CD` responde `Sin espacio`.
- **`RMDIR`** solo borra carpetas vacías (si no, `Carpeta no vacia`). Para
  vaciarla, entrar con `CD` y usar `DEL`.
- **`LS`** lista primero las carpetas (`<DIR>`) y luego los archivos. `Total`
  cuenta solo los archivos.
- **Al arrancar**, con el comando `SD` y tras `SDFMT`, se vuelve a la raíz.
  `BOOT.INI` se busca siempre en la raíz.
- **Carpetas llenas**: una carpeta crece sola cuando se llena (también la raíz
  de FAT32). La raíz de FAT16 tiene tamaño fijo (512 entradas, normalmente):
  al llenarse da `Sin espacio`.
- **Programas**: un programa lanzado desde una carpeta abre sus archivos (por
  ejemplo, los récords `.DAT`) en esa carpeta, aunque llame a `mfs_mount` al
  empezar. La ROM API tiene funciones nuevas para carpetas: ver
  [ROM API](#rom-api).

#### Tamaños en hexadecimal

`XRECV`, `LOAD`, `SAVE` y el modo carga (`L`) muestran el tamaño en decimal y en
hexadecimal entre paréntesis. El valor hex es el que necesita `SAVE`:

```
>XRECV 0800
OK: 13696 bytes ($3580) en $0800 -$3D7F

>SAVE JUEGO.BIN 0800 3580     <- se copia tal cual del mensaje anterior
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
   --- Monitor 6502 v3.11.0 ---
   H=ayuda, SD=SD Card, Q=reset
   Inicializando SD Card...
     SD OK, tipo: SD
   Montando FAT...
     FAT32 montado OK
   Cargando BASIC.BIN (7936 bytes, $1F00) -> $0800
   .......
   OK: 7936 bytes ($1F00) en $0800 -$26FF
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
    __asm__("sei");               /* PARAR IRQ antes de reiniciar */
    SYSFLAGS = 0x00;              /* el monitor ejecutara BOOT.INI */
    __asm__("jmp ($FFFC)");
}
```

Y si quiere volver a un prompt limpio en vez de al menu:

```c
void volver_al_prompt(void) {
    __asm__("sei");
    SYSFLAGS = 0x01;              /* el monitor NO ejecutara BOOT.INI */
    __asm__("jmp ($FFFC)");
}
```

> **Antes de resetear**, si el programa usa interrupciones o el SID, conviene
> deshabilitarlas (`sei`) para no dejar el hardware a medias durante el reinicio.
>
> **Nota sobre el hardware:** los bits 7-1 de `$C004` siempre leen 0. Ver
> `docs/03-FORMATOS-Y-MEMORIA.md` del proyecto `fpga-6502-16k`.

### Interrupciones (IRQ) en los programas (v3.6.0)

El vector de IRQ del 6502 (`$FFFE`) está en ROM. Desde la v3.6.0 el monitor lo reenvía
por un **vector en RAM**: su rutina hace `JMP ($077E)`. Un programa instala la suya
escribiendo la dirección en `$077E`/`$077F` con las interrupciones desactivadas; por
defecto apunta a un `RTI`.

```asm
    sei
    lda #<mi_irq
    sta $077E
    lda #>mi_irq
    sta $077F
    cli
```

Al arrancar, tras un reset y **al volver de un programa** (`R`, `RUN`, autoboot), el
monitor llama a `irq_reset`: hace `SEI`, deja el vector en su `RTI`, apaga las IRQ de
vídeo (`$D81E` = 0), borra las pendientes (`$D820` = 3) y, desde la v3.6.1, deja el
fundido de vídeo en 0 (`$D825`), por si el programa terminó con la pantalla en negro. Desde la v3.7.0 también deja los bancos de PSRAM como tras el reset: ventana en el banco 8 y puntero del puerto a 0, desde la v3.8.0 oculta los sprites 32-47 del core de 48 sprites (`Y = $FF` en la OAM y en la sombra), que un programa de 32 sprites no sabría apagar, y desde la v3.9.0 limpia el estado de la IRQ de vídeo y del fundido de la ROM (tabla `V2`). Un programa que termina con
`RTS` no tiene que deshacer nada.

La rutina debe guardar los registros que use y terminar con `RTI`. Si la IRQ es por
nivel (vídeo, timer), debe borrar su causa o volverá a entrar en seguida. Con la librería
videocore-6502-cc65, `vc_irq_install()` lo hace todo (ver su `VIDEO-LIB.md`).

---

## Mapa de Memoria

| Rango | Tamaño | Descripción |
|-------|--------|-------------|
| `$0000-$00FF` | 256 bytes | Zero Page (`$02-$27` la usa el monitor; ver abajo) |
| `$0100-$01FF` | 256 bytes | Stack del 6502 |
| `$0200-$076F` | 1.4 KB | Variables del monitor y del FAT (hasta `$076D`) |
| `$0770-$077D` | 14 bytes | Variables de vídeo de la ROM en direcciones fijas (v3.9.0): `$0770` frames, `$0771` fade_level |
| `$077E-$077F` | 2 bytes | Vector de IRQ en RAM (v3.6.0) |
| `$0780-$07FF` | 128 bytes | Stack de CC65 del monitor |
| `$0800-$7FFF` | 30 KB | **RAM usuario** (para programas) |
| `$8000-$BFFF` | 16 KB | ROM (este monitor) |
| `$BDC0-$BE3F` | 128 bytes | — Segunda tabla de vídeo, `V2` (v3.9.0) |
| `$BE40-$BEFF` | 192 bytes | — Tabla de vídeo (v2.8.0+) |
| `$BF00-$BFA2` | 163 bytes | — Tabla de la ROM API y firma `ROMAPI` |
| `$C000-$C0FF` | 256 bytes | Puertos I/O |
| `$D400-$D41F` | 32 bytes | SID |
| `$C050-$C05F` | 16 bytes | Multiplicador/divisor (core con Fase 23) |
| `$C060-$C06F` | 16 bytes | Bancos de PSRAM (core con Fase 25) |
| `$D800-$D825` | 38 bytes | Vídeo |
| `$E000-$EFFF` | 4 KB | Ventana a la PSRAM de 4 MB (core con Fase 25) |
| `$D900-$D9EF` | 240 bytes | OAM sombra del vídeo (48 sprites) |

**RAM libre para programas:** `$0800-$7FFF` (30 KB seguidos). Requiere el hardware
de 32 KB.

> **Desde la v2.9.0** el stack del monitor está debajo de los programas (antes
> en `$3E00-$3FFF`); en la v3.0.0 pasa a `$0780-$07FF`. La ROM API usa
> `$0200-$07FF` mientras corre el programa, así que los programas no deben
> escribir ahí. La tabla de archivos sigue en `$0254` con el formato de MicroFS
> (16 filas de 32 bytes desde `$0264`: nombre en los bytes 0-11, tamaño en los
> 14-15).

**Zero Page:** los programas usan `$20-$7F`. La ROM API usa `$F0-$F7` para parámetros.
`i2c_write` e `i2c_read` escriben además en `$20-$21`.

> ⚠️ **Importante**: Los programas deben cargarse desde $0800 para no interferir con los buffers del sistema de archivos.

---

## Hardware Soportado

| Puerto | Dirección | Descripción |
|--------|-----------|-------------|
| Puerto 1 | `$C000` | E/S de 8 bits (configuración en `$C002`) |
| LEDs (puerto 2) | `$C001` | 6 LEDs (bits 0-5, lógica negativa) |
| Config puertos | `$C002-$C003` | Configuración E/S (0=salida, 1=entrada) |
| **Flag de usuario** | `$C004` | **bit 0 R/W, persiste al reset** (usado por `Q`/`QB` para el autoboot) |
| Pulsadores | `$C005` | bit 0 = A, bit 1 = B (0 = pulsado) |
| I2C | `$C010-$C014` | Bus I2C (prescaler, control, datos, cmd/status) |
| UART Data | `$C020` | Datos TX/RX |
| UART Status/Control | `$C021` | Estado UART (lectura) / Control (escritura) |
| UART Baud Low | `$C022` | Divisor baudrate (byte bajo) |
| UART Baud High | `$C023` | Divisor baudrate (byte alto) |
| Timer | `$C030-$C03C` | Timer/RTC de 32-bit (ticks, microsegundos) |
| SPI RX Data | `$C040` | Dato SPI recibido (read only) |
| SPI TX Data | `$C041` | Dato a transmitir (write inicia TX) |
| SPI Status | `$C042` | Estado SPI (RRDY, TRDY, TMT) |
| SPI Control | `$C043` | 4 bits de uso libre, sin efecto |
| SPI SS Mask | `$C044` | Máscara Slave Select |
| SPI CS Enable | `$C045` | CS Enable (bit0=1 activa CS) |
| SID | `$D400-$D41F` | Sonido, compatible con el 6581 |
| Vídeo | `$D800-$D818` | Core de vídeo (VRAM indirecta y registros) |
| **SD Card** | via SPI `$C040-$C045` | Tarjeta SD accesada por SPI (CS = bit0) |

Los detalles de cada registro están en el proyecto `fpga-6502-16k`.

---

## ROM API

La ROM incluye una **API** para que programas externos usen las funciones del sistema sin incluir las librerías, desde C ([include/romapi.h](include/romapi.h)) o ensamblador. Son dos tablas de saltos con direcciones que no cambian entre versiones:

| Tabla | Dirección | Funciones | Firma |
|-------|-----------|:---------:|-------|
| Sistema | `$BF00-$BF86` | 45 | `ROMAPI` en `$BF87` |
| Vídeo (v2.8.0+) | `$BE40-$BEFF` | 58 (5 entradas libres) | `VC` en `$BE40` |
| Vídeo 2 (v3.9.0+) | `$BDC0-$BE3F` | 14 (27 entradas libres) | `V2` en `$BDC0` |

### Funciones del sistema

> **Nota sobre parámetros:** Las funciones `[ZP]` leen los parámetros de Zero Page fija (`$F0-$F7`), porque el programa y el monitor tienen stacks de CC65 distintos. Las `—` usan solo registros A/X. Las `[stack]` leen del stack de CC65 **del monitor** y no sirven tal cual desde un programa.

**SD Card**

| Dirección | Función | Conv. | Descripción |
|-----------|---------|:-----:|-------------|
| `$BF00` | `sd_init()` | — | Inicializar SD Card |
| `$BF72` | `sd_read_sector` | [ZP] | Leer sector raw: sector en $F0-$F3, buf en $F4-$F5. Corregida en v2.9.1 |
| `$BF75` | `sd_write_sector` | [ZP] | Escribir sector raw: sector en $F0-$F3, buf en $F4-$F5. Corregida en v2.9.1 |
| `$BF78` | `sd_is_ready()` | — | Verificar si SD está lista |
| `$BF7B` | `sd_get_type()` | — | Obtener tipo (SD/SDHC) |

**Archivos (FAT16/FAT32; nombres `mfs_*` de MicroFS por compatibilidad)**

| Dirección | Función | Conv. | Descripción |
|-----------|---------|:-----:|-------------|
| `$BF03` | `mfs_mount()` | — | Montar sistema de archivos: 0 OK, 1 error de SD, 2 sin FAT |
| `$BF06` | `mfs_open` | [ZP] | Abrir archivo: name ptr en $F4-$F5 |
| `$BF09` | `mfs_read` | [ZP] | Leer datos: buf en $F0-$F1, len en $F2-$F3 |
| `$BF0C` | `mfs_close()` | — | Cerrar archivo |
| `$BF0F` | `mfs_get_size()` | — | Obtener tamaño |
| `$BF12` | `mfs_list` | [ZP] | Listar: index en $F4, info ptr (15 bytes) en $F5-$F6. Corregida en v2.8.0 |
| `$BF27` | `mfs_read_ext()` | [ZP] | Leer con params en ZP ($F0-$F3) |
| `$BF3C` | `mfs_create` | [ZP] | Crear archivo: name ptr en $F4-$F5, size en $F6-$F7 |
| `$BF3F` | `mfs_write` | [ZP] | Escribir datos: buf en $F4-$F5, len en $F6-$F7 |
| `$BF42` | `mfs_delete` | [ZP] | Eliminar archivo: name ptr en $F4-$F5 |
| `$BF45` | `mfs_format()` | — | Dejar la SD vacía (ver [Sistema de archivos FAT](#sistema-de-archivos-fat-v300)) |
| `$BF7E` | `mfs_load_file` | [ZP] | Cargar archivo SD a memoria: name en $F4-$F5, addr en $F6-$F7 |
| `$BF81` | `mfs_load_run` | [ZP] | Cargar y ejecutar archivo SD: name en $F4-$F5, addr en $F6-$F7 |
| `$BF84` | `mfs_seek(offset)` | — | Posicionar puntero de lectura: offset en A/X |

Las funciones de archivos trabajan en la carpeta actual (desde la v3.1.0).

**Carpetas (v3.1.0)**: existen si el byte de versión `$BF8D` vale `$31` o más
(macro `rom_has_dirs()` en `romapi.h`).

| Dirección | Función | Conv. | Descripción |
|-----------|---------|:-----:|-------------|
| `$BF8E` | `fat_cd(path)` | — | Cambiar de carpeta: ruta en A/X (`"JUEGOS"`, `"/A/B"`, `".."`, `"/"`). Si falla no cambia |
| `$BF91` | `fat_mkdir(name)` | — | Crear carpeta: nombre en A/X |
| `$BF94` | `fat_rmdir(name)` | — | Borrar carpeta vacía: nombre en A/X. 6 = no está vacía |
| `$BF97` | `fat_cwd()` | — | Devuelve en A/X un puntero a la ruta actual (`"/"`, `"/JUEGOS"`) |
| `$BF9A` | `fat_dirlist` | [ZP] | Como `mfs_list`, pero da las subcarpetas: index (0-127) en $F4, info ptr en $F5-$F6 |
| `$BF9D` | `fat_readdir` | [ZP] | **v3.2.0**. Lee la carpeta actual de una pasada: buffer en $F0-$F1, primera entrada en $F2-$F3, máximo (1-255) en $F4. Copia registros de 16 bytes (nombre 12, tamaño 2, tipo 1: 0 archivo / 1 carpeta, 0) y devuelve en A cuántos |
| `$BFA0` | `ps_load(p)` | — | **v3.7.0**. Copia un archivo de la carpeta actual (o un trozo) a la PSRAM, con tamaños de 32 bits. Puntero a `ps_load_t` en A/X: nombre, desplazamiento, bytes (0 = hasta el final; al volver, copiados), dirección de la PSRAM y, al volver, tamaño del archivo. Devuelve 0, 1 (SD) o 3 (no existe) |

`fat_readdir` existe si el byte de versión vale `$32` o más (`rom_has_readdir()`).
Da archivos y carpetas en el orden del disco, sin el límite de 16 de `mfs_list`,
y es mucho más rápido que pedirlos de uno en uno: cada llamada recorre la carpeta
una sola vez. Para más de 255 entradas, se llama otra vez con la primera entrada
en 255, 510...

Códigos de error: 0 OK, 1 disco, 2 sin FAT, 3 no encontrado, 4 sin espacio (o
ruta de más de 39 caracteres), 5 ya existe, 6 carpeta no vacía (nuevo).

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
| `$BF60` | `i2c_start(dev, rw)` | [stack] START: rw en A, dev en el stack del monitor |
| `$BF63` | `i2c_stop()` | Detener comunicación (STOP) |
| `$BF66` | `i2c_write_byte(data)` | Escribir un byte (retorna ACK) |
| `$BF69` | `i2c_read_byte(ack)` | Leer un byte (ACK/NACK) |
| `$BF6C` | `i2c_write(dev,mem,ab,buf,cnt)` | [stack] Escribir bloque completo |
| `$BF6F` | `i2c_read(dev,mem,ab,buf,cnt)` | [stack] Leer bloque completo |

> ⚠️ `i2c_start`, `i2c_write` e `i2c_read` leen parámetros del stack de CC65 del
> monitor (puntero en `$0E`), así que **no funcionan desde un programa con su propio
> stack**; tampoco la macro `rom_i2c_start`. Para I2C desde un programa, usar los
> registros `$C010-$C014` o enlazar `i2c-6502-cc65`.

**Identificador de ROM API**

| Dirección | Contenido |
|-----------|-----------|
| `$BF87-$BF8C` | Firma `ROMAPI` |
| `$BF8D` | Versión de la tabla: `$33` desde la v3.7.0 (`ps_load`); `$32` con `fat_readdir`, `$31` con carpetas |

### Uso desde C

```c
#include "romapi.h"

char buffer[100];
unsigned int len;

/* Inicializar SD y montar FS */
rom_sd_init();
rom_mfs_mount();

/* Crear y escribir archivo */
rom_mfs_create_via_zp("TEST.TXT", 11);
rom_mfs_write_via_zp("Hola Mundo!", 11);
rom_mfs_close();

/* Leer archivo */
rom_mfs_open("TEST.TXT");
len = rom_mfs_read_via_zp(buffer, 100);
rom_mfs_close();
```

Listar los archivos:

```c
rom_mfs_fileinfo_t info;
unsigned char i;

for (i = 0; i < 16; ++i)
    if (rom_mfs_list_via_zp(i, &info) == 0)     /* 0 = entrada ocupada */
        rom_uart_puts(info.name);
```

> Con un monitor anterior a la v2.8.0, `mfs_list` devuelve 15 bytes `$EA` en lugar
> de los datos.

### Uso desde Ensamblador

```asm
    jsr $BF00       ; sd_init
    jsr $BF03       ; mfs_mount

    lda #<nombre    ; mfs_create("TEST.TXT", 256)
    sta $F4
    lda #>nombre
    sta $F5
    lda #<256
    sta $F6
    lda #>256
    sta $F7
    jsr $BF3C       ; A = 0 si todo va bien

nombre: .byte "TEST.TXT",0
```

Ninguna función conserva A, X ni Y. Los detalles están en
[include/romapi.h](include/romapi.h).

### Vídeo en ROM (`$BE40`)

Desde la v2.8.0 la ROM incluye las funciones de `videocore-6502-cc65`. La tabla
empieza con la firma `VC` y la versión (`$BE40-$BE42`); cada función es un
`JMP` de 3 bytes a partir de `$BE43`. Las direcciones están en
[src/vctable.s](src/vctable.s) y no cambian entre versiones; quedan 11
entradas reservadas.

| Versión de la tabla (`$BE42`, `rom_vc_version()`) | Monitor | Qué añade |
|---|---|---|
| 1 | v2.8.0 | las 50 funciones |
| 2 | v3.3.0 | rutinas para el core de **8+8 paletas** y atributo de celda completo |
| 3 | v3.4.0 | **512 tiles** en dos bancos y **256 patrones de sprite**: `vc_load_bg_pattern_bank` y `vc_load_tiles_bank` (`$BED9`, `$BEDC`) |
| 4 | v3.5.0 | **tabla de scroll por línea** y **OAM sombra**: `vc_line_scroll_enable`, `vc_oam_dma`, `vc_line_scroll_fill`, `vc_line_scroll_set`, `vc_line_scroll_load` y `vc_oam_commit` (`$BEDF`-`$BEEE`) |
| 5 | v3.9.0 | existe la **segunda tabla** `V2` en `$BDC0` (ver más abajo) |

**Core con 8+8 paletas (tabla versión 2):**

- **8 paletas de fondo y 8 de sprite** (antes 4 y 4). `PAL_PTR` (`$D813`) es de
  6 bits: entradas 0-15 fondo 0-3, 16-31 sprite 0-3, 32-47 fondo 4-7 y 48-63
  sprite 4-7. `vc_pal_set_bg/spr` y `vc_pal_load_bg/spr` aceptan paleta 0-7 y
  calculan la entrada; para sprites también `$08`-`$0B` (`VC_SPPAL_4..7`).
- **Paleta de sprite en FLAGS:** bits 1-0 = paleta (1-0) y **bit 3** = paleta (2),
  porque el bit 2 es el bit 8 de X. `vc_sprite16_set` respeta el bit 3 (hasta la
  v3.2.3 lo borraba).
- **Atributo de celda:** bits 2-0 = paleta (0-7), bit 4 = SÓLIDO, bit 5 = FLIP_X,
  bit 6 = FLIP_Y y bit 7 = PRIO (la celda tapa a los sprites). `vc_set_cell_attr`
  y `vc_put_str_pal` (paleta 0-7) los escriben.
- Las constantes (`VC_BGPAL_4..7`, `VC_SPPAL_4..7`, `VC_SPR_PAL(n)`,
  `VC_ATTR_FLIP_X/Y`, `VC_ATTR_PRIO`...) están en el `video.h` de
  `videocore-6502-cc65`.
- **Con un bitstream anterior** (4+4 paletas) los bits nuevos se ignoran: las
  paletas 4-7 se ven como 0-3, y como su `PAL_PTR` era de 5 bits, escribir las
  paletas 4-7 pisa las 0-3. Las paletas 0-3 funcionan igual que antes.

**Core con 512 tiles y 256 patrones de sprite (tabla versión 3):**

- **512 tiles de fondo** en dos bancos de 256. La celda guarda los 8 bits bajos
  del tile y el **bit 3 del atributo** (`VC_ATTR_BANK1`, `$08`) elige el banco.
  Los patrones del banco 1 están en las áreas `$90`/`$B0` (planos 0/1).
- `vc_load_bg_pattern_bank(banco, tile, *plan0, *plan1)` y
  `vc_load_tiles_bank(banco, base, count, *pat0, *pat1)` cargan en el banco
  elegido (0 = tiles 0-255, 1 = 256-511; `base + count` <= 256). Las de siempre
  siguen cargando el banco 0. Comprobar `rom_vc_version() >= 3` antes de usarlas:
  en una ROM anterior su entrada no hace nada.
- `vc_set_cell_attr` calcula `(flags & $F8) | (paleta & $07)`: hasta la v3.3.0
  era `(flags & $F0) | (paleta & $0F)`, que perdía `VC_ATTR_BANK1`.
- `vc_clear_bg_patterns` borra los dos bancos y `vc_clear_spr_patterns` los 256
  patrones de sprite. `vc_load_spr_pattern` acepta 0-255.
- La fuente está en el banco 0 (`$20-$7F`): el banco 1 queda libre entero y el
  setup (`vc_clear_vram`) no lo toca.

**Core con tabla por línea, OAM sombra y 16 sprites por línea (tabla versión 4):**

- **Tabla de scroll por línea** (`$D819`-`$D81C`): un scroll X y/o Y distinto en
  cada una de las 240 líneas. `vc_line_scroll_enable(ejes)` la activa (`VC_LS_X` = 1,
  `VC_LS_Y` = 2, se combinan; 0 = apagada); `vc_line_scroll_set`, `_load` y `_fill`
  escriben las entradas (`eje` = `VC_LS_X` o `VC_LS_Y`).
- **OAM sombra** (`$D900`-`$D9EF`, lectura y escritura, y `$D81D`): una copia de los 48
  sprites (240 bytes, formato `vc_sprite_t`; 32 y 160 con el core anterior) que el hardware pasa a la OAM
  al empezar el próximo VBLANK cuando se escribe `$D81D`. El cambio es atómico (sin
  sprites a medias) y el CPU no se para. `vc_oam_dma(*oam)` copia un array de RAM a
  la sombra y pide la copia (~0,7 ms, en cualquier momento del frame);
  `vc_oam_commit()` solo pide la copia, para quien usa la sombra directamente como su
  tabla de sprites (se lee y se escribe como RAM).
- **16 sprites por línea** en el hardware (antes 12): no cambia ninguna rutina.
- Comprobar `rom_vc_version() >= 4` antes de usarlas, y tener el bitstream con estas
  funciones: en uno anterior escriben registros que no existen.
- **Con un bitstream de un solo banco** `VC_ATTR_BANK1` se ignora, cargar el
  banco 1 pisa los mismos tiles del banco 0 y los patrones de sprite 128-255
  caen sobre 0-127.

**En C, solo con `romapi.h`:** las 58 funciones están como macros `rom_vc_*`,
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

**Cuál usar:** las macros de `romapi.h` no necesitan librería, pero repiten el paso
de parámetros en cada llamada. Con muchas llamadas ocupa menos `vcrom.lib`.

#### Tabla de vídeo

Los parámetros y su significado son los de `video.h` (`videocore-6502-cc65`).

| Dirección | Función |
|-----------|---------|
| `$BE43` | `vc_wait_ready()` |
| `$BE46` | `vc_wait_vblank()` |
| `$BE49` | `vc_wait_vblank_end()` |
| `$BE4C` | `vc_status()` |
| `$BE4F` | `vc_wait_setup()` |
| `$BE52` | `vc_clear_vram()` |
| `$BE55` | `vc_text_init()` |
| `$BE58` | `vc_clear_attr()` |
| `$BE5B` | `vc_clear_bg_patterns()`: borra los dos bancos (512 tiles; 256 hasta la v3.3.0) |
| `$BE5E` | `vc_clear_spr_patterns()`: borra los 256 patrones de sprite (128 hasta la v3.3.0) |
| `$BE61` | `vc_clear_oam()` (los 48 sprites desde la v3.8.0) |
| `$BE64` | `vc_solid_hit()` |
| `$BE67` | `vc_set_font_color(color)` |
| `$BE6A` | `vc_fill_tilemap(tile)` |
| `$BE6D` | `vc_copy_tilemap(*src)` |
| `$BE70` | `vc_copy_attr(*src)` |
| `$BE73` | `vc_blit_screen(*src)` |
| `$BE76` | `vc_set_scroll_x(x)` |
| `$BE79` | `vc_set_scroll_y(y)` |
| `$BE7C` | `vc_pal_ptr(entrada)` |
| `$BE7F` | `vc_set_bgcolor(rgb444)` |
| `$BE82` | `vc_sprite_disable(spr)` |
| `$BE85` | `vc_cell(col, row)` |
| `$BE88` | `vc_set_raster(line0, line1)` |
| `$BE8B` | `vc_pal_set(entrada, rgb444)` |
| `$BE8E` | `vc_pal_load_bg(pal, *colores4)` |
| `$BE91` | `vc_pal_load_spr(pal, *colores4)` |
| `$BE94` | `vc_free_cell(col, row)` |
| `$BE97` | `vc_sprite_set(spr, *s)` |
| `$BE9A` | `vc_set_band2_scroll(x, y)` |
| `$BE9D` | `vc_set_band3_scroll(x, y)` |
| `$BEA0` | `vc_pal_set_bg(pal, color, rgb444)` |
| `$BEA3` | `vc_pal_set_spr(pal, color, rgb444)` |
| `$BEA6` | `vc_put_cell(col, row, tile)` |
| `$BEA9` | `vc_put_char(col, row, c)` |
| `$BEAC` | `vc_put_attr(col, row, attr)` |
| `$BEAF` | `vc_put_str(col, row, *str)` |
| `$BEB2` | `vc_oam_put(spr, field, data)` |
| `$BEB5` | `vc_box_overlap(*a, *b)` |
| `$BEB8` | `vc_write(area, addr, data)` |
| `$BEBB` | `vc_load_bg_pattern(tile, *plan0, *plan1)`: banco 0 |
| `$BEBE` | `vc_load_spr_pattern(spr, *plan0, *plan1)`: spr = 0-255 (core de 256 patrones) |
| `$BEC1` | `vc_pal_load(entrada, *colores, count)` |
| `$BEC4` | `vc_set_cell_attr(col, row, pal, flags)`: `(flags & $F8) \| (pal & $07)` |
| `$BEC7` | `vc_put_str_pal(col, row, *str, pal)` |
| `$BECA` | `vc_load_tiles(base, count, *pat0, *pat1)`: banco 0 |
| `$BECD` | `vc_sprite_move(spr, x, y, flags)` |
| `$BED0` | `vc_box_contains(*box, px, py)` |
| `$BED3` | `vc_sprite16_set(first, x, y, tile0, flags)` |
| `$BED6` | `vc_box_from_sprite(*box, x, y, size)` |
| `$BED9` | `vc_load_bg_pattern_bank(banco, tile, *plan0, *plan1)` (v3.4.0) |
| `$BEDC` | `vc_load_tiles_bank(banco, base, count, *pat0, *pat1)` (v3.4.0) |
| `$BEDF` | `vc_line_scroll_enable(ejes)` (v3.5.0) |
| `$BEE2` | `vc_oam_dma(*oam)` (v3.5.0) |
| `$BEE5` | `vc_line_scroll_fill(eje, valor)` (v3.5.0) |
| `$BEE8` | `vc_line_scroll_set(eje, linea, valor)` (v3.5.0) |
| `$BEEB` | `vc_line_scroll_load(eje, primera, cuantas, *valores)` (v3.5.0) |
| `$BEEE` | `vc_oam_commit()` (v3.5.0) |
| `$BEF1-$BEFF` | *reservadas (no hacen nada)* |

### Segunda tabla de vídeo (`$BDC0`, v3.9.0)

Las funciones de las últimas fases del core no entraban en la primera tabla
(le quedan 5 entradas), así que van en una segunda, con firma `V2` y versión
en `$BDC0-$BDC2`. La primera no cambia; su versión pasa a 5 para indicar que
existe la segunda. **Comprobar `rom_vc_v2_present()` antes de usarlas**: en una
ROM anterior esas direcciones son otro código y la llamada se cuelga.

| Dirección | Función | Necesita en el core |
|-----------|---------|---------------------|
| `$BDC3` | `vc_irq_install()`: instala el manejador y activa la IRQ de VBLANK | IRQ de vídeo (Fase 23) |
| `$BDC6` | `vc_irq_remove()`: apaga las IRQ de vídeo y deja el vector anterior | IRQ de vídeo |
| `$BDC9` | `vc_wait_frame()` → frames pasados desde la llamada anterior | IRQ de vídeo |
| `$BDCC` | `vc_irq_line(linea, rutina)`: rutina en ensamblador en la línea lógica (0 = apagar) | IRQ de vídeo |
| `$BDCF` | `vc_spr_hit(n)` → != 0 si el sprite `n` (0-47) tocó a otro | colisión sprite↔sprite (32-47: 48 sprites) |
| `$BDD2` | `vc_fade(valor)`: bits 3:0 nivel, bit 4 a blanco | fundido (Fase 24) |
| `$BDD5` | `vc_fade_out(frames)`: hasta 15, un paso cada `frames` VBLANK | fundido |
| `$BDD8` | `vc_fade_in(frames)`: hasta 0 | fundido |
| `$BDDB` | `vc_oam_dma48(*oam)`: copia 240 bytes (48 sprites) a la sombra y pide la copia | 48 sprites (Fase 26) |
| `$BDDE` | `vc_vram_step(paso)`: paso del auto-incremento (`$D82E`; 1 o 64 = columna) | puerto de VRAM (Fase 27) |
| `$BDE1` | `vc_read(area, addr)` → byte de la VRAM (`$D802`) | puerto de VRAM |
| `$BDE4` | `vc_write_n(area, addr, *src, n)`: `n` bytes seguidos por `$D82F` (0 = 256) | puerto de VRAM |
| `$BDE7` | `vc_read_n(area, addr, *dst, n)`: `n` bytes seguidos por `$D82F` | puerto de VRAM |
| `$BDEA` | `vc_line_scroll_run(eje, primera, cuantas, valor)`: una franja de la tabla de scroll por línea con una escritura (`LS_COUNT`); deja `LS_COUNT` en 1 | franjas (Fase 28) |
| `$BDED-$BE3D` | *reservadas (27, no hacen nada)* | |

Versión de la tabla `V2` (`$BDC2`, `rom_vc_v2_version()`): 1 = v3.9.0; 2 = v3.10.0,
con las cuatro funciones del puerto de VRAM; **3 = v3.11.0**, con `vc_line_scroll_run`. `area` es el valor de `$D801` sin la
dirección: `$00` tilemap, `$40` atributos, `$80`/`$90` patrones de fondo (banco 0/1),
`$C8` patrones de sprite. En los patrones, los bloques van con los planos alternados
(plano 0, plano 1, fila siguiente).

Variables de la ROM en **direcciones fijas**:

| Dirección | Variable | Uso |
|-----------|----------|-----|
| `$0770` | `rom_vc_frames` | +1 en cada VBLANK con la IRQ instalada |
| `$0771` | `rom_vc_fade_level` | último valor escrito con `vc_fade*` |
| `$0772-$0777` | — | estado interno de la IRQ (no tocar) |

- La IRQ usa el vector en RAM (`$077E`): si llega una IRQ que no es del vídeo
  (timer, UART) sigue por el vector que había antes. La rutina de `vc_irq_line`
  corre dentro de la IRQ (A, X e Y ya guardados): ensamblador, sin el runtime
  de cc65, y termina con `RTS`.
- `vc_oam_dma` (`$BEE2`) sigue copiando 160 bytes: los programas que ya la
  usan le pasan arrays de 32 sprites.
- Al volver de un programa, `irq_reset` también limpia el estado de la IRQ y
  del fundido de esta tabla: un programa que sale con la IRQ instalada no deja
  nada colgado.
- Con `vcrom.lib`, las funciones de la librería `vc_irq_*`, `vc_wait_frame`,
  `vc_spr_hit`, `vc_fade*`, `vc_frames` y `vc_fade_level` saltan a esta tabla
  (comprobar `vc_rom_v2()`). `vc_oam_dma` copia 48 sprites con código propio del
  puente y funciona con cualquier ROM.
- Ejemplo: [examples/video_v2](examples/video_v2/) las comprueba todas por la
  UART usando solo `romapi.h`.

---

## Estructura del Proyecto

```
├── src/
│   ├── startup.s           # Código de inicio
│   ├── monitor.s           # Monitor: comandos, desensamblador, SD, ayuda
│   ├── romapi.s            # Tabla de la ROM API ($BF00)
│   ├── video.s             # Rutinas de vídeo
│   ├── vctable.s           # Tabla de vídeo ($BE40, generada)
│   ├── video2.s            # Rutinas de la segunda tabla (IRQ, fundido, v3.9.0)
│   ├── vctable2.s          # Segunda tabla de vídeo ($BDC0, generada)
│   ├── sdcard.s            # Driver de la SD por SPI
│   ├── fat.s               # Sistema de archivos FAT16/FAT32
│   ├── xmodem.s            # Recepción XMODEM
│   └── simple_vectors.s    # Vectores NMI, RESET, IRQ
├── include/
│   └── romapi.h            # Header de la ROM API para programas
├── romvideo/               # Librería puente vcrom.lib (vídeo de la ROM)
├── libs/
│   ├── monitor/            # Documentación del monitor (el código está en src/)
│   ├── uart-6502-cc65/     # Las demás son repos separados, no incluidos
│   ├── spi-6502-cc65/
│   ├── i2c-6502-cc65/
│   ├── timer-6502-cc65/
│   └── sdcard-spi-6502-cc65/
├── examples/               # Plantillas y programas de ejemplo
├── config/
│   └── fpga.cfg            # Configuración del linker cc65
├── scripts/
│   ├── bin2rom3.py         # Conversor BIN → VHDL
│   └── gen_romvideo.py     # Genera vctable.s, romapi.h (vídeo) y romvideo/src
├── docs/                   # Informes
├── build/                  # Archivos compilados (generado)
├── output/
│   └── rom.vhd             # ROM generada para FPGA
└── makefile                # Sistema de compilación
```

---

## Historial de Versiones

### v3.11.0 (2026-12-09)
- **Feature**: `vc_line_scroll_run(eje, primera, cuantas, valor)` en la tabla `V2`
  (`$BDEA`, versión 3): una franja de la tabla de scroll por línea con una escritura,
  usando `LS_COUNT` (`$D828`) del core fpga-6502-16k Fase 28. Deja `LS_COUNT` en 1.
- **Probado** en el emulador y en la placa con `examples/video_v2` y con
  `examples/lsrun` de videocore-6502-cc65.

### v3.10.0 (2026-12-09)
- **Feature**: Puerto de VRAM con lectura (core fpga-6502-16k Fase 27) en la tabla `V2`
  (versión 2): `vc_vram_step` (`$BDDE`), `vc_read` (`$BDE1`), `vc_write_n` (`$BDE4`) y
  `vc_read_n` (`$BDE7`). Mismas funciones en videocore-6502-cc65 y en `vcrom.lib`.
- **Fix**: El número de versión menor de dos cifras se imprime bien (`v3.10.0`).
- **Probado** en el emulador y en la placa con `examples/video_v2` (ahora también el
  puerto) y con `examples/vramport` de videocore-6502-cc65.

### v3.9.0 (2026-12-09)
- **Feature**: Segunda tabla de vídeo `V2` en `$BDC0` (versión de la primera
  tabla: 5) con todo lo que faltaba del core: IRQ de vídeo (`vc_irq_install`,
  `vc_irq_remove`, `vc_wait_frame`, `vc_irq_line`), colisión sprite↔sprite de 48
  sprites (`vc_spr_hit`), fundido (`vc_fade`, `vc_fade_out`, `vc_fade_in`) y
  `vc_oam_dma48`. Variables fijas `rom_vc_frames` (`$0770`) y `rom_vc_fade_level`
  (`$0771`). Ahora la ROM cubre todo el core de vídeo.
- **Change**: `irq_reset` también limpia el estado de esa IRQ y del fundido.
- **Change**: El puente `vcrom.lib` tiene las mismas funciones que la librería
  (`vc_rom_v2()` comprueba la tabla); su `vc_oam_dma` copia 48 sprites.
- **Change**: Variables del monitor hasta `$076F`; `$0770-$077D` para el vídeo.
- **Probado** en el emulador y en la placa con `examples/video_v2` (solo
  `romapi.h`, dos veces seguidas: sale con la IRQ de línea activa) y con
  `irqmath` de videocore-6502-cc65 enlazado contra `vcrom.lib`.

### v3.8.0 (2026-12-08)
- **Change**: `irq_reset` (arranque y vuelta de un programa) oculta los sprites 32-47
  del core de 48 sprites (fpga-6502-16k, Fase 26): `Y = $FF` por el puerto de la OAM
  y en la sombra (`$D9A1`, `$D9A6` ... `$D9EC`). Así un programa de 32 sprites que se
  ejecute después de uno de 48 no los hereda. Con el core de 32 sprites no hace nada.
- **Change**: `vc_clear_oam` (`$BE61`) apaga los 48 sprites. `vc_oam_dma` (`$BEE2`)
  sigue copiando 160 bytes: los programas que la llaman pasan un array de 32.
- **Probado** en el emulador: un programa deja visible el sprite 40 y vuelve con `RTS`;
  con la v3.7.0 sigue en pantalla y con la v3.8.0 queda oculto en la OAM y en la sombra.

### v3.7.0 (2026-12-06)
- **Feature**: ROM API `ps_load` (`$BFA0`, versión de la tabla `$33`): copia un archivo
  de la SD, o un trozo desde cualquier posición, a la PSRAM de 4 MB del core
  (fpga-6502-16k, Fase 25). Tamaños y posiciones de 32 bits: sirve para archivos de
  más de 64 KB, que `mfs_read` no puede leer. Unos 23 KB/s.
- **Feature**: Comandos `PLOAD file dir` (archivo entero a la PSRAM, con el tiempo y la
  velocidad) y `PD dir [n]` (volcado de la PSRAM).
- **Change**: `irq_reset` deja los bancos de PSRAM como tras el reset (ventana en el
  banco 8, puntero a 0).
- **Change**: El FAT guarda el tamaño de 32 bits del archivo encontrado; `mfs_*` siguen
  viendo como mucho 65535 bytes. Variables hasta `$076D`.
- **Probado** en el emulador (archivo de 300000 bytes entero y en trozos: cruces de
  sector y de cluster, hasta el final, desplazamiento fuera, archivo que no existe) y en
  la placa: una ROM de NES de 131088 bytes con `PLOAD` (23 KB/s) y `rom_ps_load` desde C
  (`examples/psram` de videocore-6502-cc65).

### v3.6.1 (2026-12-05)
- **Change**: `irq_reset` (arranque y vuelta de un programa) también pone el fundido de
  vídeo en 0 (`$D825`, fpga-6502-16k Fase 24): un programa que termina con la pantalla
  fundida a negro ya no la deja apagada.
- **Probado** en la placa con el bitstream que lleva esta ROM: arranque, XRECV y R, y los
  ejemplos `irqmath` y `fade` de videocore-6502-cc65.

### v3.6.0 (2026-12-05)
- **Feature**: La IRQ pasa por un **vector en RAM** (`JMP ($077E)`), para que los
  programas instalen su rutina (por ejemplo, la IRQ de vídeo del core). Por defecto
  apunta a un `RTI`.
- **Feature**: `irq_reset`, al arrancar y al volver de un programa: `SEI`, restaura el
  vector, apaga las IRQ de vídeo (`$D81E` = 0) y borra las pendientes (`$D820` = 3).
- **Change**: La RAM del monitor termina en `$077D` (antes `$077F`).
- **Probado** en la placa (2026-12-05) con el bitstream de fpga-6502-16k que lleva esta
  ROM: arranque y SD, XRECV y R, y un programa en C con la IRQ de VBLANK y de línea
  (`vc_irq_install` de videocore-6502-cc65); al salir, el monitor sigue respondiendo.

### v3.5.0 (2026-12-01)
- **Feature**: Rutinas de vídeo para la **tabla de scroll por línea** y la **OAM
  sombra** del core (videocore-6502-cc65): `vc_line_scroll_enable` (`$BEDF`),
  `vc_oam_dma` (`$BEE2`), `vc_line_scroll_fill` (`$BEE5`), `vc_line_scroll_set`
  (`$BEE8`), `vc_line_scroll_load` (`$BEEB`) y `vc_oam_commit` (`$BEEE`), en entradas
  que estaban reservadas.
- **Change**: La tabla de vídeo pasa a la versión 4 (`$BE42`). Las direcciones de
  siempre no cambian.
- **Probado** en la placa (2026-12-05) con el bitstream de fpga-6502-16k que lleva esta
  ROM: arranque, APP LAUNCHER, XRECV y R, y `examples/raster` de videocore-6502-cc65
  enlazado contra `vcrom.lib` (las rutinas nuevas desde la ROM).

### v3.4.0 (2026-12-01)
- **Feature**: Rutinas de vídeo para el core de **512 tiles** (dos bancos) y
  **256 patrones de sprite** (videocore-6502-cc65): `vc_load_bg_pattern_bank`
  (`$BED9`) y `vc_load_tiles_bank` (`$BEDC`), en dos entradas que estaban
  reservadas. Ver [Vídeo en ROM](#vídeo-en-rom-be40).
- **Change**: `vc_clear_bg_patterns` borra los dos bancos y
  `vc_clear_spr_patterns` los 256 patrones de sprite.
- **Fix**: `vc_set_cell_attr` perdía el bit 3 de los flags (`VC_ATTR_BANK1`) y
  una paleta mayor que 7 podía activarlo; ahora es `(flags & $F8) | (paleta & $07)`.
- **Change**: La tabla de vídeo pasa a la versión 3 (`$BE42`). Las direcciones
  de siempre no cambian.
- **Probado** en el emulador de Python (escrituras a la VRAM de las rutinas
  nuevas y cambiadas, paletas y FAT); falta probarlo en la placa.

### v3.3.0 (2026-11-30)
- **Feature**: Rutinas de vídeo para el core de **8+8 paletas** y atributo de celda
  completo (videocore-6502-cc65): `vc_pal_set_bg/spr` y `vc_pal_load_bg/spr`
  aceptan paleta 0-7 (entradas 32-63 para las 4-7) y `vc_put_str_pal` paleta
  0-7. Ver [Vídeo en ROM](#vídeo-en-rom-be40).
- **Fix**: `vc_sprite16_set` borraba el bit 3 de los flags (ahora es el tercer
  bit de paleta) en vez del bit 8 de X.
- **Change**: La tabla de vídeo pasa a la versión 2 (`$BE42`, macro nueva
  `rom_vc_version()`). Las direcciones no cambian.
- **Probado** en la placa con el core de 8+8 paletas (ejemplo `novedades` de
  videocore-6502-cc65).

### v3.2.3 (2026-11-30)
- **Fix**: Al arrancar podía salir `Error SD: 03` con una tarjeta buena: si no
  contestaba al primer CMD0 (recién alimentada, o tras quedar a medias), el driver
  se rendía al primer intento. Ahora repite el CMD0 hasta 10 veces, con unos 5 ms
  entre intentos. Con una tarjeta que no contesta nunca sigue dando el error 03.
- **Probado** en la placa.

### v3.2.2 (2026-11-30)
- **Change**: Core de vídeo con **128 patrones de sprite** (fpga-6502-16k
  `e4c959b`; antes 64). `vc_clear_spr_patterns` (`$BE5E`) borra los 128 (1024
  palabras por plano). `vc_load_spr_pattern` ya aceptaba 0-127: los patrones
  64-127 van en el bit 1 de `$D801`. Con un bitstream antiguo de 64 patrones
  sigue funcionando igual.

### v3.2.1 (2026-11-29)
- **Fix**: `fat_dirlist` ($BF9A) devolvía el nombre del último archivo de la
  carpeta en vez del de la subcarpeta cuando había archivos detrás de ella (en
  la v3.1.0, `LS` mostraba todas las carpetas como `BOOT.INI <DIR>`). La v3.2.0
  ya no lo usaba en `LS`, pero seguía mal en la ROM API.
- **Probado** en la placa: el launcher muestra las carpetas de una SD hecha en
  el PC.

### v3.2.0 (2026-11-29)
- **Feature**: ROM API `fat_readdir` (`$BF9D`): lee la carpeta actual entera de
  una pasada (hasta 255 entradas por llamada), con archivos y carpetas. La usa
  el launcher para listar más de 16 programas y entrar en carpetas.
- **Change**: `LS` lista todos los archivos de la carpeta, no solo los 16
  primeros (`Total: N archivos`).
- **Change**: El byte de versión de `$BF8D` pasa de `$31` a `$32`. La ROM queda
  con 2.048 bytes libres; las variables llegan hasta `$0769`.
- **Probado** en la placa (Tang Nano 9K) y en el emulador, con el launcher.

### v3.1.0 (2026-11-29)
- **Feature**: **Carpetas**. Comandos `CD` (con rutas: `CD /JUEGOS/NIVEL1`,
  `CD ..`), `MKDIR` y `RMDIR`; `LS` muestra las carpetas con `<DIR>` y el
  prompt la ruta actual (`/JUEGOS>`). Ver [Carpetas](#carpetas-v310).
- **Feature**: ROM API de carpetas en `$BF8E-$BF9A`: `fat_cd`, `fat_mkdir`,
  `fat_rmdir`, `fat_cwd` y `fat_dirlist`. Nuevo código de error 6
  (`MFS_ERR_NOTEMPTY`). El byte de versión de `$BF8D` pasa de `$26` a `$31`.
- **Change**: Las funciones de archivos trabajan en la carpeta actual. Al
  arrancar es la raíz, así que los programas existentes funcionan igual.
  `mfs_mount` conserva la carpeta si la tarjeta es la misma.
- **Change**: Una carpeta llena (y la raíz de FAT32) crece un cluster en vez de
  dar error.
- **Change**: Los wrappers de la ROM API pasan de `$BF8E-$BFEF` a la zona de
  código (solo se llega a ellos desde la tabla). Ninguna dirección pública
  cambia.
- **Change**: La ROM queda con 2.310 bytes libres; las variables llegan hasta
  `$0763`.
- **Probado** en la placa (Tang Nano 9K) y en el emulador, con tarjetas FAT16 y
  FAT32.

### v3.0.0 (2026-11-29)
- **Feature**: La SD pasa de MicroFS a **FAT16/FAT32** (`src/fat.s`, en
  ensamblador): tarjetas formateadas en el PC, con o sin MBR, archivos
  fragmentados, las dos copias de la FAT y nombres en minúsculas de Windows. Ver
  [Sistema de archivos FAT](#sistema-de-archivos-fat-v300).
- **Change**: La ROM API de archivos no cambia (mismas direcciones, parámetros
  y códigos de error), y `create`, `write`, `seek` y `list` se comportan como en
  MicroFS. La tabla de `$0254` sigue con el mismo formato (assembler_4mon la lee).
- **Change**: `SDFMT` y `mfs_format` conservan el FAT de la tarjeta; sin FAT,
  crean una partición FAT16 de 8 MB.
- **Change**: El monitor indica el tipo al montar (`FAT16 montado OK` /
  `FAT32 montado OK`).
- **Change**: Ya no queda código en C. El stack de CC65 pasa a `$0780-$07FF`
  (128 bytes) y la ROM queda con 3.985 bytes libres.
- **Incompatible**: las tarjetas MicroFS no se leen; copiar los archivos antes.

### v2.9.2 (2026-11-28)
- **Change**: El monitor (comandos, desensamblador, SD, ayuda, autoboot y
  arranque) pasa a ensamblador: `src/monitor.s` sustituye a `monitor.c` y
  `main.c`. Mismos comandos, textos y casos límite; ocupa 5.365 bytes en lugar
  de 8.786, y la ROM pasa de 872 a 4.659 bytes libres.
- **Change**: El monitor ya no usa el stack de cc65 (solo MicroFS, que sigue en
  C). Las variables y la tabla de MicroFS siguen en las mismas direcciones
  (`$0254`), y la ROM API no cambia.

### v2.9.1 (2026-11-28)
- **Fix**: `sd_read_sector` y `sd_write_sector` de la ROM API (`$BF72`,
  `$BF75`) intercambiaban las dos mitades del número de sector: pedir el
  sector 5 leía o escribía el 327680.
- **Change**: El driver de la SD y la recepción XMODEM pasan a ensamblador
  (`src/sdcard.s`, `src/xmodem.s`), con el mismo protocolo, los mismos códigos
  de error y los mismos tiempos de espera. Ocupan 772 bytes en lugar de 1.336,
  y la ROM pasa de 251 a 872 bytes libres. Es el primer paso para pasar todo el
  monitor a ensamblador.

### v2.9.0 (2026-11-28)
- **Change**: El stack de CC65 del monitor pasa de `$3E00-$3FFF` a
  `$0660-$07FF` (BSRAM). Los programas tienen `$0800-$7FFF` seguido (30 KB).
  **Requiere el hardware de 32 KB.**
- **Change**: Las plantillas de `examples/` usan hasta `$7FFF`; la de C pone su
  stack en `$7E00-$7FFF`.
- **Compatibilidad**: La ROM API no cambia (direcciones, parámetros y
  registros). Los programas que guardaban datos en `$0660-$07FF` deben moverlos
  (`vi_4mon`, `assembler_4mon`, `Chess_4mon`). Los que usaban `$3E00-$3FFF`
  siguen funcionando, y ahora sin pisar el stack del monitor.
- **Docs**: ROM API y mapas de memoria revisados en todos los README.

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
- [cc65](https://cc65.github.io/) instalado (configurar la ruta en el makefile)
- Python 3 para el script de conversión
- Librerías en `libs/` (clonar de repos separados; `monitor` ya viene incluida):
    - uart-6502-cc65
    - spi-6502-cc65
    - i2c-6502-cc65
    - timer-6502-cc65

### Compilar
```bash
make
```

Si el lanzador `py` no está en el PATH: `make PYTHON=ruta/a/python.exe`.

La librería puente de vídeo es opcional y se compila aparte (necesita `sh`, por
ejemplo MSYS2 o Git Bash):

```bash
cd romvideo && make      # genera output/vcrom.lib
```

Si se añaden funciones de vídeo, hay que ponerlas **al final** de `FUNCS` en
`scripts/gen_romvideo.py` y ejecutar `python scripts/gen_romvideo.py`.

### Cargar en FPGA
Copiar `output/rom.vhd` al proyecto FPGA (`fpga-6502-16k/src/rom.vhd`) y sintetizar con Gowin EDA.

---

## Crear Programas

### Plantillas

| Plantilla | Lenguaje | Para qué |
|-----------|----------|----------|
| [examples/leds/](examples/leds/README.md) | Ensamblador | Programas pequeños y rápidos |
| [examples/leds_c/](examples/leds_c/README.md) | C + ROM API | Programas más complejos |

Hay más ejemplos en [examples/](examples/README.md). Para crear un programa:

1. Copiar la carpeta de la plantilla con otro nombre
2. Editar `src/main.s` o `src/main.c`
3. Compilar con `make` (`make info` muestra el tamaño y `make map` el mapa)

Copiar el binario a la SD o enviarlo por XMODEM, y ejecutarlo:

```
LOAD LEDS.BIN           ; Cargar programa (default $0800)
R                       ; Ejecutar
```

### Mapa de Memoria para Programas

| Rango | Uso |
|-------|-----|
| `$0002-$001F` | Zero Page del monitor (**NO USAR**) |
| `$0020-$007F` | Zero Page disponible para programas |
| `$00F0-$00F7` | Parámetros de la ROM API |
| `$0100-$01FF` | Stack del 6502 (compartido) |
| `$0200-$07FF` | Variables, tabla de archivos y stack del monitor (**NO USAR**) |
| `$0800-$7FFF` | **RAM para programas** (30 KB) |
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
