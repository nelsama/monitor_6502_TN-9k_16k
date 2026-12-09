# Ejemplos para Monitor 6502

Colección de programas de ejemplo para ejecutar en el Monitor 6502.

## Ejemplos Disponibles

| Carpeta | Descripción | Lenguaje | Dirección |
|---------|-------------|----------|-----------|
| [adventure/](adventure/) | Juego de aventura de texto con SID y LEDs | ASM | $0800 |
| [leds/](leds/) | Efecto Knight Rider con LEDs (plantilla base) | ASM | $0800 |
| [leds_c/](leds_c/) | Efectos LED con ROM API (temporizador, UART) | C | $0800 |
| [video_v2/](video_v2/) | Prueba de la segunda tabla de vídeo (IRQ, fundido, colisión de 48 sprites) solo con `romapi.h` | C | $0800 |
| [sid/](sid/) | Demo polifónico del chip SID con 3 voces | ASM | $0800 |
| [trivia/](trivia/) | Juego de preguntas y respuestas | ASM | $0800 |

## Cómo Usar

### Todos los ejemplos (dirección $0800)
```
LOAD NOMBRE
R
```

## Crear Tu Propio Ejemplo

1. Copia una carpeta existente (ej: `leds/`)
2. Renómbrala con el nombre de tu proyecto
3. Edita `src/main.s`
4. Compila con `make`

## Estructura de un Ejemplo

```
ejemplo/
├── src/
│   └── main.s          # Código fuente en ensamblador
├── config/
│   └── programa.cfg    # Configuración del linker
├── build/              # Archivos intermedios (generado)
├── output/             # Binario final (generado)
├── makefile            # Script de compilación
└── README.md           # Documentación del ejemplo
```

## Mapa de Memoria

| Rango | Uso |
|-------|-----|
| `$0020-$007F` | Zero Page para programas |
| `$00F0-$00F7` | Parámetros de la ROM API |
| `$0200-$07FF` | Variables y stack del monitor (NO USAR) |
| `$0800-$7FFF` | RAM para programas de usuario (30 KB) |

## ROM API y Vídeo

Los programas pueden usar las funciones del monitor con
[include/romapi.h](../include/romapi.h). Desde la v2.8.0 incluye las de vídeo
(`rom_vc_*`); ver el [README principal](../README.md#rom-api).

## Requisitos

- CC65 toolchain instalado
- Variable de entorno o ruta a CC65 configurada en el makefile
