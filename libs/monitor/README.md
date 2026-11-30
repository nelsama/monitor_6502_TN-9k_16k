# Monitor 6502 v3.2.2

> Desde la v2.9.2 el código está en [src/monitor.s](../../src/monitor.s), en
> ensamblador. Esta carpeta solo conserva la documentación.

Monitor/debugger interactivo para el procesador 6502 a través de UART para Tang Nano 9K con soporte de SD Card.

## Características

- ✅ Lectura/escritura de memoria
- ✅ Dump de memoria en formato hex+ASCII
- ✅ Carga de programas en hexadecimal interactivo
- ✅ Ejecución de código en cualquier dirección
- ✅ Desensamblador básico 6502 (52 opcodes)
- ✅ Fill de memoria
- ✅ Info de memoria (comando I)
- ✅ **SD Card FAT16/FAT32**: guardar, cargar, listar, eliminar archivos y carpetas (v3.1.0)
- ✅ **SD montada automáticamente** al iniciar
- ✅ **Auto-boot**: ejecuta programa automático desde SD
- ✅ **XMODEM**: transferencia de archivos desde PC
- ✅ **ROM API**: funciones del sistema y de vídeo disponibles para programas externos
- ✅ Ayuda contextual por comando (`H cmd`)

## Mapa de Memoria

| Rango | Tamaño | Descripción |
|-------|--------|-------------|
| `$0000-$00FF` | 256 bytes | Zero Page |
| `$0100-$01FF` | 256 bytes | Stack del 6502 |
| `$0200-$065F` | 1.1 KB | Variables del monitor |
| `$0660-$07FF` | 416 bytes | Stack de CC65 del monitor |
| `$0800-$7FFF` | 30 KB | **RAM usuario** (para tus programas) |
| `$8000-$BFFF` | 16 KB | ROM (este monitor) |
| `$BE40-$BEFF` | 192 bytes | — Tabla de vídeo (v2.8.0+) |
| `$BF00-$BF8D` | 142 bytes | — Tabla de la ROM API y firma |
| `$C000-$C0FF` | 256 bytes | Puertos I/O |

## Formato de Parámetros

**Todo en HEXADECIMAL** (sin prefijo `$` ni `0x`):
- `addr` = dirección de 4 dígitos (ej: `0800`, `C001`, `8000`)
- `len` = longitud en bytes (ej: `10`=16, `100`=256, `1000`=4096)
- `val` = valor de 1 byte (ej: `FF`, `A9`, `00`)

---

## Comandos Básicos

| Comando | Sintaxis | Descripción |
|---------|----------|-------------|
| **R** | `R [addr]` | Ejecutar programa (default: última dirección usada) |
| **RD** | `RD addr` | Leer byte de memoria |
| **W** | `W addr val` | Escribir byte en memoria |
| **D** | `D addr [len]` | Dump de memoria hex + ASCII (default: 64 bytes) |
| **L** | `L [addr]` | Modo carga de bytes hex interactivo |
| **F** | `F addr len val` | Llenar memoria con valor |
| **M** | `M [addr] [n]` | Desensamblar n instrucciones (default: 16) |

## Comandos de Análisis de Memoria

| Comando | Sintaxis | Descripción |
|---------|----------|-------------|
| **I** | `I` | Info del sistema (mapa de memoria) |

## Comandos SD Card

| Comando | Sintaxis | Descripción |
|---------|----------|-------------|
| **SD** | `SD` | (Opcional) Inicializar SD Card (se monta sola al inicio) |
| **LS** | `LS` | Listar archivos |
| **SAVE** | `SAVE file addr len` | Guardar memoria a archivo |
| **LOAD** | `LOAD file [addr]` | Cargar archivo a memoria (default: $0800) |
| **DEL** | `DEL file` | Eliminar archivo |
| **CAT** | `CAT file` | Ver en hex los primeros 256 bytes |
| **SDFMT** | `SDFMT` | Formatear SD Card |
| **CD** | `CD carpeta` | Entrar en una carpeta (`CD ..` sube, `CD /` raíz, acepta rutas) |
| **MKDIR** | `MKDIR carpeta` | Crear una carpeta |
| **RMDIR** | `RMDIR carpeta` | Borrar una carpeta vacía |
| **XRECV** | `XRECV [addr]` | Recibir por XMODEM (default: $0800) |

## Otros Comandos

| Comando | Sintaxis | Descripción |
|---------|----------|-------------|
| **H** | `H` | Ayuda general |
| **H** | `H cmd` | Ayuda detallada del comando |
| **Q** | `Q` | Reiniciar monitor sin autoboot |
| **QB** | `QB` | Reiniciar monitor releyendo `BOOT.INI` |

---

## SD Card - Ejemplos

### Listar
```
>LS
Archivos:
  PROG.BIN  256 bytes
  DATA.DAT  1024 bytes
Total: 2 archivos
```

### Guardar programa a SD
```
>SAVE MIPROG.BIN 0800 100
Guardando $0800-$08FF -> MIPROG.BIN

Guardado: 256 bytes ($0100)
```

### Cargar programa desde SD
```
>LOAD MIPROG.BIN 0800
Cargando MIPROG.BIN (256 bytes, $0100) -> $0800

OK: 256 bytes ($0100) en $0800 -$08FF

>R
Ejecutando en $0800...
```

---

## ROM API

La ROM expone 45 funciones en `$BF00-$BF86` (SD, archivos FAT, UART, SPI, I2C, timer y XMODEM), 6 de carpetas en `$BF8E-$BF9F` (v3.1.0 y v3.2.0) y, desde la v2.8.0, 50 de vídeo en `$BE40-$BEFF`, para que los programas externos no tengan que incluir las librerías.

Ver [include/romapi.h](../../include/romapi.h) y el [README principal](../../README.md#rom-api).

---

## Notas Técnicas

- **Buffer de entrada**: 63 caracteres máximo por línea
- **RAM usable**: `$0800-$7FFF` (30 KB seguidos para tus programas)
- **Retorno al monitor**: Tu código debe terminar con `RTS` ($60)
- **SD Card**: Nombres hasta 12 caracteres (ej: `PROG.BIN`, `LAUNCHER.BIN`)
- **Velocidad**: CPU 6502 @ 3.375 MHz

## Hardware Soportado

| Puerto | Dirección | Descripción |
|--------|-----------|-------------|
| LEDs | `$C001` | 6 LEDs (bits 0-5) |
| LED Config | `$C003` | Configuración E/S |
| UART Data | `$C020` | Datos TX/RX |
| UART Status | `$C021` | Estado UART |
| Flag de usuario | `$C004` | bit 0: autoboot (`Q`/`QB`) |
| I2C | `$C010-$C014` | Bus I2C |
| Timer | `$C030-$C03C` | Timer/RTC |
| SPI | `$C040-$C045` | Bus SPI y chip select (SD) |

## Licencia

MIT
