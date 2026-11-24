/**
 * MONITOR.C - Monitor/Debugger para 6502 via UART
 * 
 * Implementación de interfaz de comandos estilo Wozmon/Supermon
 */

#include "monitor.h"
#include "../uart-6502-cc65/uart.h"
#include "../sdcard-spi-6502-cc65/sdcard.h"
#include "../microfs-6502-cc65/microfs.h"
#include "../../src/xmodem.h"

/* Reset por software */
extern void soft_reset(void);

/* Hardware */
#define LEDS (*(volatile unsigned char *)0xC001)

/* Buffer de entrada */
static char input_buffer[MON_BUFFER_SIZE];
static uint8_t input_pos;

/* Última dirección usada (para comandos continuos) */
static uint16_t last_addr = 0x0200;

/* Estado SD Card */
static uint8_t sd_initialized = 0;
static uint8_t fs_mounted = 0;

/* Tabla de caracteres hex */
static const char hex_chars[] = "0123456789ABCDEF";

/* ============================================
 * FUNCIONES DE UTILIDAD - IMPRESIÓN
 * ============================================ */

void mon_newline(void) {
    uart_putc('\r');
    uart_putc('\n');
}

void mon_print_hex8(uint8_t val) {
    uart_putc(hex_chars[(val >> 4) & 0x0F]);
    uart_putc(hex_chars[val & 0x0F]);
}

void mon_print_hex16(uint16_t val) {
    mon_print_hex8((uint8_t)(val >> 8));
    mon_print_hex8((uint8_t)(val & 0xFF));
}

static void mon_print_space(void) {
    uart_putc(' ');
}

static void mon_print_dec(uint16_t val);

static void mon_prompt(void) {
    mon_newline();
    uart_putc('>');
}

static void mon_error(const char *msg) {
    uart_puts("ERR");
    uart_putc(':');
    uart_putc(' ');
    uart_puts(msg);
    mon_newline();
}

/* ============================================
 * FUNCIONES DE CONVERSIÓN
 * ============================================ */

/**
 * Convertir carácter hex a valor
 */
static uint8_t hex_char_to_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    return 0xFF; /* Error */
}

/**
 * Verificar si es carácter hex válido
 */
static uint8_t is_hex_char(char c) {
    return (c >= '0' && c <= '9') ||
           (c >= 'A' && c <= 'F') ||
           (c >= 'a' && c <= 'f');
}

/**
 * Parsear siguiente token hex de la cadena
 * Retorna puntero al siguiente espacio o fin de cadena
 */
static const char* parse_hex_token(const char *str, uint16_t *value) {
    *value = 0;
    
    /* Saltar espacios */
    while (*str == ' ') str++;
    
    /* Parsear hex */
    while (is_hex_char(*str)) {
        *value = (*value << 4) | hex_char_to_val(*str);
        str++;
    }
    
    return str;
}

/* ============================================
 * FUNCIONES DE MEMORIA
 * ============================================ */

uint8_t mon_read_byte(uint16_t addr) {
    return *((volatile uint8_t *)addr);
}

void mon_write_byte(uint16_t addr, uint8_t value) {
    *((volatile uint8_t *)addr) = value;
}

void mon_dump(uint16_t addr, uint16_t len) {
    uint16_t i;
    uint8_t j;
    uint8_t data[16];
    uint16_t row_addr;
    
    for (i = 0; i < len; i += 16) {
        row_addr = addr + i;
        
        /* Imprimir dirección */
        mon_print_hex16(row_addr);
        uart_puts(": ");
        
        /* Leer y mostrar bytes hex */
        for (j = 0; j < 16 && (i + j) < len; j++) {
            data[j] = mon_read_byte(row_addr + j);
            mon_print_hex8(data[j]);
            mon_print_space();
        }
        
        /* Padding si línea incompleta */
        while (j < 16) {
            uart_puts("   ");
            j++;
        }
        
        /* Mostrar ASCII */
        uart_putc('|');
        for (j = 0; j < 16 && (i + j) < len; j++) {
            if (data[j] >= 0x20 && data[j] < 0x7F) {
                uart_putc(data[j]);
            } else {
                uart_putc('.');
            }
        }
        uart_puts("|\r\n");
    }
    
    last_addr = addr + len;
}

void mon_fill(uint16_t addr, uint16_t len, uint8_t value) {
    uint16_t i;
    for (i = 0; i < len; i++) {
        mon_write_byte(addr + i, value);
    }
}

/* ============================================
 * EJECUCIÓN DE CÓDIGO
 * ============================================ */

void mon_execute(uint16_t addr) {
    code_ptr code = (code_ptr)addr;
    
    uart_puts("Ejecutando en $");
    mon_print_hex16(addr);
    uart_puts("...\r\n");
    
    /* Saltar a la dirección */
    code();
    
    /* Si retorna, mostrar mensaje */
    uart_puts("\r\n"
              "Retorno de $");
    mon_print_hex16(addr);
    mon_newline();
}

/* ============================================
 * MODO CARGA DE BYTES
 * ============================================ */

/**
 * Modo carga: recibe bytes hex separados por espacio
 * Termina con '.' o línea vacía
 */
static void mon_load_mode(uint16_t addr) {
    char c;
    uint8_t byte_val;
    uint8_t nibble_count = 0;
    uint16_t bytes_loaded = 0;
    
    uart_puts("Modo carga en $");
    mon_print_hex16(addr);
    uart_puts(" (terminar con '.')\r\n"
              ":");
    
    byte_val = 0;
    
    while (1) {
        c = uart_getc();
        
        /* Terminar con punto */
        if (c == '.') {
            break;
        }
        
        /* Enter - nueva línea de entrada */
        if (c == '\r' || c == '\n') {
            uart_puts("\r\n"
                      ":");
            continue;
        }
        
        /* Espacio - separador */
        if (c == ' ') {
            mon_print_space();
            continue;
        }
        
        /* Procesar hex */
        if (is_hex_char(c)) {
            uart_putc(c); /* Echo */
            byte_val = (byte_val << 4) | hex_char_to_val(c);
            nibble_count++;
            
            if (nibble_count == 2) {
                /* Byte completo - escribir */
                mon_write_byte(addr, byte_val);
                addr++;
                bytes_loaded++;
                byte_val = 0;
                nibble_count = 0;
            }
        }
    }
    
    uart_puts("\r\n"
              "Cargados ");
    mon_print_dec(bytes_loaded);
    uart_puts(" bytes ($");
    mon_print_hex16(bytes_loaded);
    uart_puts(")\r\n");
    
    last_addr = addr;
}

/* ============================================
 * DESENSAMBLADOR BÁSICO
 * ============================================ */

/* Mnemonics: op_name lleva los nombres en el mismo orden que op_code,
 * separados por un cero, y "???" al final para los opcodes desconocidos. */
static const uint8_t op_code[] = {
    0x00, 0x20, 0x40, 0x60, 0x4C, 0x6C, 0xA9, 0xA5,
    0xAD, 0xA2, 0xA0, 0x85, 0x8D, 0x86, 0x84, 0xE8,
    0xC8, 0xCA, 0x88, 0x18, 0x38, 0xD8, 0xF8, 0x58,
    0x78, 0xEA, 0xAA, 0xA8, 0x8A, 0x98, 0x9A, 0xBA,
    0x48, 0x68, 0x08, 0x28, 0x69, 0xE9, 0xC9, 0xE0,
    0xC0, 0x29, 0x09, 0x49, 0xD0, 0xF0, 0x10, 0x30,
    0x90, 0xB0, 0x50, 0x70
};
static const char op_name[] =
    "BRK\0"
    "JSR\0"
    "RTI\0"
    "RTS\0"
    "JMP\0"
    "JMP()\0"
    "LDA#\0"
    "LDAzp\0"
    "LDAab\0"
    "LDX#\0"
    "LDY#\0"
    "STAzp\0"
    "STAab\0"
    "STXzp\0"
    "STYzp\0"
    "INX\0"
    "INY\0"
    "DEX\0"
    "DEY\0"
    "CLC\0"
    "SEC\0"
    "CLD\0"
    "SED\0"
    "CLI\0"
    "SEI\0"
    "NOP\0"
    "TAX\0"
    "TAY\0"
    "TXA\0"
    "TYA\0"
    "TXS\0"
    "TSX\0"
    "PHA\0"
    "PLA\0"
    "PHP\0"
    "PLP\0"
    "ADC#\0"
    "SBC#\0"
    "CMP#\0"
    "CPX#\0"
    "CPY#\0"
    "AND#\0"
    "ORA#\0"
    "EOR#\0"
    "BNE\0"
    "BEQ\0"
    "BPL\0"
    "BMI\0"
    "BCC\0"
    "BCS\0"
    "BVC\0"
    "BVS\0"
    "???";
static const char* get_mnemonic(uint8_t opcode) {
    const char *p = op_name;
    uint8_t i;
    for (i = 0; i < sizeof(op_code); ++i) {
        if (op_code[i] == opcode) break;
        while (*p++) ;
    }
    return p;
}

/* Opcodes de 1 byte (simplificado) */
static const uint8_t op_len1[] = {
    0x00, 0x40, 0x60, 0xE8, 0xC8, 0xCA, 0x88, 0x18,
    0x38, 0xD8, 0xF8, 0x58, 0x78, 0xEA, 0xAA, 0xA8,
    0x8A, 0x98, 0x9A, 0xBA, 0x48, 0x68, 0x08, 0x28
};
static uint8_t get_instruction_len(uint8_t opcode) {
    uint8_t i;
    for (i = 0; i < sizeof(op_len1); ++i)
        if (op_len1[i] == opcode) return 1;
    i = opcode & 0x0F;
    if (opcode == 0x20 || opcode == 0x4C || opcode == 0x6C || i == 0x0D || i == 0x0E) return 3;
    return 2;
}

static void mon_disassemble(uint16_t addr, uint8_t lines) {
    uint8_t i, j, len;
    uint8_t opcode;
    uint8_t bytes[3];
    
    for (i = 0; i < lines; i++) {
        opcode = mon_read_byte(addr);
        len = get_instruction_len(opcode);
        
        /* Leer bytes de la instrucción */
        for (j = 0; j < len; j++) {
            bytes[j] = mon_read_byte(addr + j);
        }
        
        /* Imprimir dirección */
        mon_print_hex16(addr);
        uart_puts("  ");
        
        /* Imprimir bytes hex */
        for (j = 0; j < 3; j++) {
            if (j < len) {
                mon_print_hex8(bytes[j]);
            } else {
                uart_puts("  ");
            }
            mon_print_space();
        }
        
        /* Imprimir mnemonic */
        uart_puts(get_mnemonic(opcode));
        
        /* Imprimir operando si hay */
        if (len == 2) {
            uart_puts(" $");
            mon_print_hex8(bytes[1]);
        } else if (len == 3) {
            uart_puts(" $");
            mon_print_hex8(bytes[2]);
            mon_print_hex8(bytes[1]);
        }
        
        mon_newline();
        addr += len;
    }
    
    last_addr = addr;
}

/* ============================================
 * ANÁLISIS DE MEMORIA RAM
 * ============================================ */

/* Constantes del mapa de memoria */
#define RAM_START       0x0100
#define RAM_END         0x3DFF
#define ZP_START        0x0002
#define ZP_END          0x00FF
#define STACK_START     0x3E00
#define STACK_END       0x3FFF
#define ROM_START       0x8000
#define ROM_END         0x9FFF
#define IO_START        0xC000
#define IO_END          0xC0FF

/**
 * Imprimir número decimal (hasta 65535)
 */
static void mon_print_dec(uint16_t val) {
    char buf[6];
    uint8_t i = 0;
    
    if (val == 0) {
        uart_putc('0');
        return;
    }
    
    while (val > 0) {
        buf[i++] = '0' + (val % 10);
        val /= 10;
    }
    
    while (i > 0) {
        uart_putc(buf[--i]);
    }
}

/**
 * Mostrar información del sistema (mapa de memoria)
 */
static void mon_info(void) {
    uart_puts("\r\n"
              "=== MAPA MEMORIA ===\r\n\r\n"
              "ZP:  $0002-$00FF\r\n"
              "RAM: $0100-$3DFF,$4000-$7FFF\r\n"
              "Stk: $3E00-$3FFF\r\n"
              "ROM: $8000-$BFFF\r\n"
              "I/O: $C000-$C0FF\r\n\r\n"
              "Progs: $0800-$3DFF,$4000-$7FFF\r\n");
}

/**
 * Escanear rango de memoria y contar bytes "libres" (00 o FF)
 * Muestra estadísticas y bloques libres
 */
/* mon_scan removed to save space */

/**
 * Prueba de RAM: escribir y leer para verificar que funciona
 * Usa un test simple: escribe valor, lee, verifica
 */
/* mon_test_ram removed to save space */

/**
 * Vista rápida de uso de memoria (mapa visual)
 */
/* mon_memmap removed to save space */

/* ============================================
 * FUNCIONES SD CARD
 * ============================================ */

/**
 * Inicializar SD Card y montar filesystem
 */
static void mon_sd_init(void) {
    uint8_t r;
    
    uart_puts("Inicializando SD Card...\r\n");
    
    r = sd_init();
    if (r != SD_OK) {
        uart_puts("  Error SD: ");
        mon_print_hex8(r);
        mon_newline();
        sd_initialized = 0;
        fs_mounted = 0;
        return;
    }
    
    sd_initialized = 1;
    uart_puts("  SD OK, tipo: ");
    uart_putc(sd_get_type() == 2 ? 'H' : 'S');
    uart_puts("D\r\n");
    
    /* Montar filesystem */
    uart_puts("Montando MicroFS...\r\n");
    
    r = mfs_mount();
    if (r == MFS_ERR_NOFS) {
        uart_puts("  Sin FS. Formatear? (S/N): ");
        if (uart_getc() == 'S' || uart_getc() == 's') {
            uart_puts("\r\n"
                      "  Formateando...");
            r = mfs_format();
            if (r == MFS_OK) {
                uart_puts("OK\r\n");
                r = mfs_mount();
            }
        } else {
            mon_newline();
            return;
        }
    }
    
    if (r == MFS_OK) {
        fs_mounted = 1;
        uart_puts("  FS montado OK");
    } else {
        uart_puts("  Error FS: ");
        mon_print_hex8(r);
    }
    mon_newline();
}

/**
 * Listar archivos en SD
 */
static void mon_sd_list(void) {
    mfs_fileinfo_t info;
    uint8_t i;
    uint8_t count = 0;
    
    if (!fs_mounted) {
        uart_puts("SD no montada. Use SD primero\r\n");
        return;
    }
    
    uart_puts("Archivos:\r\n");
    
    for (i = 0; i < MFS_MAX_FILES; i++) {
        if (mfs_list(i, &info) == MFS_OK) {
            uart_puts("  ");
            uart_puts(info.name);
            uart_puts("  ");
            mon_print_dec(info.size);
            uart_puts(" bytes\r\n");
            count++;
        }
    }
    
    if (count == 0) {
        uart_puts("  (vacio)\r\n");
    }
    
    uart_puts("Total: ");
    mon_print_dec(count);
    uart_puts("/16 archivos\r\n");
}

/**
 * Guardar memoria a archivo SD
 * SAVE nombre addr len
 */
static void mon_sd_save(const char *name, uint16_t addr, uint16_t len) {
    uint8_t r;
    uint16_t written = 0;
    uint16_t chunk;
    uint8_t buf[64];
    uint16_t i;
    
    if (!fs_mounted) {
        uart_puts("SD no montada\r\n");
        return;
    }
    
    if (len == 0 || len > 0x8000) {
        uart_puts("Len invalido (1-8000h)\r\n");
        return;
    }
    
    /* Eliminar si existe */
    mfs_delete(name);
    
    /* Crear archivo */
    r = mfs_create(name, len);
    if (r != MFS_OK) {
        uart_puts("Error crear: ");
        mon_print_hex8(r);
        mon_newline();
        return;
    }
    
    uart_puts("Guardando $");
    mon_print_hex16(addr);
    uart_puts("-$");
    mon_print_hex16(addr + len - 1);
    uart_puts(" -> ");
    uart_puts(name);
    mon_newline();
    
    /* Escribir en chunks */
    while (written < len) {
        chunk = len - written;
        if (chunk > 64) chunk = 64;
        
        /* Leer memoria */
        for (i = 0; i < chunk; i++) {
            buf[i] = mon_read_byte(addr + written + i);
        }
        
        /* Escribir a archivo */
        mfs_write(buf, chunk);
        written += chunk;
        
        /* Mostrar progreso cada 1KB */
        if ((written & 0x3FF) == 0) {
            uart_putc('.');
        }
    }
    
    mfs_close();
    
    uart_puts("\r\n"
              "Guardado: ");
    mon_print_dec(written);
    uart_puts(" bytes ($");
    mon_print_hex16(written);
    uart_puts(")\r\n");
}

/**
 * Cargar archivo SD a memoria
 * LOAD nombre addr
 */
void mon_sd_load(const char *name, uint16_t addr) {
    uint8_t r;
    uint16_t loaded = 0;
    uint16_t chunk;
    uint8_t buf[64];
    uint16_t i;
    uint16_t size;
    
    if (!fs_mounted) {
        uart_puts("SD no montada\r\n");
        return;
    }
    
    /* Abrir archivo */
    r = mfs_open(name);
    if (r != MFS_OK) {
        uart_puts("No encontrado: ");
        uart_puts(name);
        mon_newline();
        return;
    }
    
    /* Obtener tamaño del archivo abierto */
    size = mfs_get_size();
    
    uart_puts("Cargando ");
    uart_puts(name);
    uart_puts(" (");
    mon_print_dec(size);
    uart_puts(" bytes, $");
    mon_print_hex16(size);
    uart_puts(") -> $");
    mon_print_hex16(addr);
    mon_newline();
    
    /* Leer en chunks */
    while (loaded < size) {
        chunk = mfs_read(buf, 64);
        if (chunk == 0) break;
        
        /* Escribir a memoria */
        for (i = 0; i < chunk; i++) {
            mon_write_byte(addr + loaded + i, buf[i]);
        }
        
        loaded += chunk;
        
        /* Mostrar progreso */
        if ((loaded & 0x3FF) == 0) {
            uart_putc('.');
        }
    }
    
    mfs_close();
    
    uart_puts("\r\n"
              "OK: ");
    mon_print_dec(loaded);
    uart_puts(" bytes ($");
    mon_print_hex16(loaded);
    uart_puts(") en $");
    mon_print_hex16(addr);
    uart_puts(" -$");
    mon_print_hex16(addr + loaded - 1);
    mon_newline();
    
    last_addr = addr;
}

/**
 * Eliminar archivo
 */
static void mon_sd_delete(const char *name) {
    uint8_t r;
    
    if (!fs_mounted) {
        uart_puts("SD no montada\r\n");
        return;
    }
    
    r = mfs_delete(name);
    if (r == MFS_OK) {
        uart_puts("Eliminado: ");
        uart_puts(name);
    } else {
        uart_puts("Error: ");
        mon_print_hex8(r);
    }
    mon_newline();
}

/**
 * Mostrar contenido de archivo (hexdump)
 */
static void mon_sd_cat(const char *name) {
    uint8_t r;
    uint8_t buf[16];
    uint16_t total = 0;
    uint16_t n;
    uint8_t i;
    
    if (!fs_mounted) {
        uart_puts("SD no montada\r\n");
        return;
    }
    
    r = mfs_open(name);
    if (r != MFS_OK) {
        uart_puts("No encontrado\r\n");
        return;
    }
    
    uart_puts("=== ");
    uart_puts(name);
    uart_puts(" ===\r\n");
    
    while (1) {
        n = mfs_read(buf, 16);
        if (n == 0) break;
        
        /* Dirección */
        mon_print_hex16(total);
        uart_puts(": ");
        
        /* Hex */
        for (i = 0; i < n; i++) {
            mon_print_hex8(buf[i]);
            mon_print_space();
        }
        
        /* Padding */
        for (; i < 16; i++) {
            uart_puts("   ");
        }
        
        /* ASCII */
        uart_putc('|');
        for (i = 0; i < n; i++) {
            if (buf[i] >= 0x20 && buf[i] < 0x7F) {
                uart_putc(buf[i]);
            } else {
                uart_putc('.');
            }
        }
        uart_puts("|\r\n");
        
        total += n;
        
        /* Limitar a 256 bytes en pantalla */
        if (total >= 256) {
            uart_puts("...(");
            mon_print_dec(total);
            uart_puts(" bytes mostrados)\r\n");
            break;
        }
    }
    
    mfs_close();
}

/* ============================================
 * AUTO-BOOT desde SD (archivo BOOT.INI)
 * ============================================ */
/* Registro de flags del sistema ($C004, bit 0)
 * - Es un FF en el FPGA que NO esta en el dominio de reset: sobrevive a
 *   S1 y al reset por software; solo se pierde al recargar el bitstream.
 * - Antes se usaba RAM en $3FFE-$3FFF, pero el software stack de CC65
 *   arranca en $3FFF y pisaba el flag: el autoboot se repetia sin control.
 * - 1 = saltar autoboot | 0 = permitir autoboot
 *
 * Un programa puede decidir que pasa al volver al monitor:
 *   LDA #$01 / STA $C004 / JMP ($FFFC)  -> reset SIN autoboot
 *   LDA #$00 / STA $C004 / JMP ($FFFC)  -> reset CON autoboot
 */
#define SYSFLAGS        (*(volatile uint8_t*)0xC004)
#define SYSFLAG_NOBOOT  0x01

/* ============================================
 * AYUDA
 * ============================================ */

/* Prototipo adelantado */
static uint8_t cmd_match(const char *cmd, const char *pattern);

static void mon_help(void) {
    uart_puts("\r\n"
              "=== 6502 MONITOR " VERSION " ===\r\n"
              "H cmd=ayuda\r\n"
              "RD Leer\r\n"
              "W addr val Escribir\r\n"
              "D d len Dump hex\r\n"
              "L addr Carga hex\r\n"
              "R [addr] Run\r\n"
              "F d l v Fill\r\n"
              "M [n] Desensamblar\r\n"
              "XRECV [dir] XMODEM\r\n"
              "I Info mem\r\n"
              "SD: LS SAVE LOAD DEL CAT SDFMT\r\n"
              "Q Reset, QB Reset+boot\r\n");
}

/* Ayuda detallada por comando (compacta para ahorrar ROM) */
static void mon_help_cmd(char cmd) {
    if (cmd >= 'a' && cmd <= 'z') cmd -= 32;
    mon_newline();
    switch (cmd) {
        case 'R':
            uart_puts("R [dir] Run\r\n"
                      "Dir default=$0800\r\n"
                      "Terminar con RTS\r\n"
                      "RD dir Leer byte\r\n");
            break;
        case 'W':
            uart_puts("W dir val Escribir\r\n");
            break;
        case 'D':
            uart_puts("D dir [n] Dump hex\r\n"
                      "n default=64\r\n");
            break;
        case 'L':
            uart_puts("L dir Carga hex int\r\n"
                      "Escribe bytes, '.' fin\r\n");
            break;
        case 'F':
            uart_puts("F dir n val Fill\r\n");
            break;
        case 'M':
            uart_puts("M dir [n] Desensamblar\r\n"
                      "n=instrucciones (def 16)\r\n");
            break;
        case 'I':
            uart_puts("I - Info mapa memoria\r\n");
            break;
        case 'Q':
            uart_puts("Q Reset sin boot\r\n"
                      "QB Reset con boot (BOOT.INI)\r\n");
            break;
        default:
            uart_puts("Cmd desconocido\r\n");
            break;
    }
}

/* Ayuda para comandos SD */
static void mon_help_sd(const char *cmd) {
    mon_newline();
    
    if (cmd_match(cmd, "SD"))
        uart_puts("SD - Inicializar SD");
    else if (cmd_match(cmd, "LS"))
        uart_puts("LS - Listar archivos");
    else if (cmd_match(cmd, "SAVE"))
        uart_puts("SAVE file dir n Guardar");
    else if (cmd_match(cmd, "LOAD"))
        uart_puts("LOAD file [dir] Cargar");
    else if (cmd_match(cmd, "DEL"))
        uart_puts("DEL file Eliminar");
    else if (cmd_match(cmd, "CAT"))
        uart_puts("CAT file Ver hex");
    else if (cmd_match(cmd, "SDFMT"))
        uart_puts("SDFMT Formatear SD");
    else if (cmd_match(cmd, "XRECV"))
        uart_puts("XRECV [dir] XMODEM");
    else
        uart_puts("SD: LS SAVE LOAD DEL CAT SDFMT");
    mon_newline();
}

/* ============================================
 * PROCESAMIENTO DE COMANDOS
 * ============================================ */

/* Función auxiliar para comparar comandos */
static uint8_t cmd_match(const char *cmd, const char *pattern) {
    while (*pattern) {
        char c = *cmd;
        if (c >= 'a' && c <= 'z') c -= 32;
        if (c != *pattern) return 0;
        cmd++;
        pattern++;
    }
    /* Verificar que termina en espacio o fin */
    return (*cmd == ' ' || *cmd == '\0');
}

/* Función auxiliar para obtener nombre de archivo (convierte a mayúsculas) */
static const char* parse_filename(const char *str, char *name, uint8_t maxlen) {
    uint8_t i = 0;
    char c;
    
    /* Saltar espacios */
    while (*str == ' ') str++;
    
    /* Copiar hasta espacio o fin, convertir a mayúsculas */
    while (*str && *str != ' ' && i < maxlen - 1) {
        c = *str++;
        if (c >= 'a' && c <= 'z') c -= 32;  /* A mayúsculas */
        name[i++] = c;
    }
    name[i] = '\0';
    
    return str;
}

uint8_t monitor_process_cmd(char *cmd) {
    char command;
    const char *ptr;
    uint16_t addr, len, val;
    char filename[13];  /* 8.3 + null */
    
    /* Saltar espacios iniciales */
    while (*cmd == ' ') cmd++;
    
    /* Comando vacío */
    if (*cmd == '\0') return MON_OK;
    
    /* Comandos multi-caracter primero */
    if (cmd_match(cmd, "SAVE")) {
        ptr = cmd + 4;
        ptr = parse_filename(ptr, filename, 13);
        ptr = parse_hex_token(ptr, &addr);
        ptr = parse_hex_token(ptr, &len);
        if (filename[0] && addr && len) {
            mon_sd_save(filename, addr, len);
        } else {
            mon_error("Uso: SAVE nombre addr len");
        }
        return MON_OK;
    }
    
    if (cmd_match(cmd, "LOAD")) {
        ptr = cmd + 4;
        ptr = parse_filename(ptr, filename, 13);
        ptr = parse_hex_token(ptr, &addr);
        if (addr == 0) addr = 0x0800; /* Default address */
        if (filename[0]) {
            mon_sd_load(filename, addr);
        } else {
            mon_error("Uso: LOAD nombre [addr]");
        }
        return MON_OK;
    }
    
    if (cmd_match(cmd, "DEL")) {
        ptr = cmd + 3;
        ptr = parse_filename(ptr, filename, 13);
        if (filename[0]) {
            mon_sd_delete(filename);
        } else {
            mon_error("Uso: DEL nombre");
        }
        return MON_OK;
    }
    
    if (cmd_match(cmd, "CAT")) {
        ptr = cmd + 3;
        ptr = parse_filename(ptr, filename, 13);
        if (filename[0]) {
            mon_sd_cat(filename);
        } else {
            mon_error("Uso: CAT nombre");
        }
        return MON_OK;
    }
    
    if (cmd_match(cmd, "LS")) {
        mon_sd_list();
        return MON_OK;
    }
    
    if (cmd_match(cmd, "SD")) {
        mon_sd_init();
        return MON_OK;
    }
    
    if (cmd_match(cmd, "SDFMT")) {
        uint8_t r;
        uart_puts("Formateando SD...\r\n");
        r = mfs_format();
        if (r == MFS_OK) {
            uart_puts("OK: SD formateada");
        } else {
            uart_puts("Error: ");
            mon_print_hex8(r);
        }
        mon_newline();
        return MON_OK;
    }
    
    if (cmd_match(cmd, "XRECV")) {
        int bytes;
        
        ptr = cmd + 5;
        ptr = parse_hex_token(ptr, &addr);
        if (addr == 0) addr = 0x0800; /* Default address (después de BSS) */
        
        uart_puts("Listo para XMODEM en $");
        mon_print_hex16(addr);
        uart_puts("\r\n"
                  "Inicie transferencia...\r\n");
        
        bytes = xmodem_receive(addr);
        
        /* Pequeña pausa y limpiar buffer UART */
        { unsigned int d; for(d=0; d<30000; d++); }
        while(uart_rx_ready()) uart_getc();
        
        if (bytes > 0) {
            uart_puts("\r\n"
                      "OK: ");
            mon_print_dec((unsigned int)bytes);
            uart_puts(" bytes ($");
            mon_print_hex16((unsigned int)bytes);
            uart_puts(") en $");
            mon_print_hex16(addr);
            uart_puts(" -$");
            mon_print_hex16(addr + (unsigned int)bytes - 1);
            mon_newline();
            last_addr = addr;
        } else {
            uart_puts("\r\n"
                      "Error XMODEM: ");
            mon_print_hex8((unsigned char)(-bytes));
            mon_newline();
        }
        return MON_OK;
    }
    
    /* QB: reset forzando la re-lectura de BOOT.INI */
    if (cmd_match(cmd, "QB")) {
        SYSFLAGS = 0;            /* permitir autoboot en el proximo reset */
        uart_puts("Reset con boot...\r\n");
        soft_reset();
    }
    
    /* Obtener comando (primer carácter) */
    command = *cmd;
    if (command >= 'a' && command <= 'z') {
        command -= 32; /* Convertir a mayúscula */
    }
    
    ptr = cmd + 1;
    
    switch (command) {
        case 'R': /* Run */
            /* R sin addr = Run en última dirección usada */
            if (*ptr == ' ' || *ptr == '\0') {
                /* Solo R = ejecutar en last_addr */
                parse_hex_token(ptr, &addr);
                if (addr == 0) addr = last_addr;
                mon_execute(addr);
            } else if ((*ptr == 'D' || *ptr == 'd') && (*(ptr+1) == ' ' || *(ptr+1) == '\0')) {
                /* RD = read byte */
                ptr++;
                ptr = parse_hex_token(ptr, &addr);
                if (addr == 0 && ptr == cmd + 2) {
                    addr = last_addr;
                }
                uart_putc('$');
                mon_print_hex16(addr);
                uart_puts(" = $");
                mon_print_hex8(mon_read_byte(addr));
                mon_newline();
                last_addr = addr + 1;
            } else {
                /* R addr = ejecutar en addr */
                ptr = parse_hex_token(ptr, &addr);
                if (addr == 0) addr = last_addr;
                mon_execute(addr);
            }
            break;
            
        case 'W': /* Write byte */
            ptr = parse_hex_token(ptr, &addr);
            ptr = parse_hex_token(ptr, &val);
            mon_write_byte(addr, (uint8_t)val);
            uart_putc('$');
            mon_print_hex16(addr);
            uart_puts(" <- $");
            mon_print_hex8((uint8_t)val);
            mon_newline();
            last_addr = addr + 1;
            break;
            
        case 'D': /* Dump */
            ptr = parse_hex_token(ptr, &addr);
            ptr = parse_hex_token(ptr, &len);
            if (len == 0) len = 64; /* Default 64 bytes */
            mon_dump(addr, len);
            break;
            
        case 'L': /* Load mode */
            ptr = parse_hex_token(ptr, &addr);
            if (addr == 0) addr = last_addr;
            mon_load_mode(addr);
            break;
            
        case 'F': /* Fill */
            ptr = parse_hex_token(ptr, &addr);
            ptr = parse_hex_token(ptr, &len);
            ptr = parse_hex_token(ptr, &val);
            mon_fill(addr, len, (uint8_t)val);
            uart_puts("Filled $");
            mon_print_hex16(addr);
            uart_puts("-$");
            mon_print_hex16(addr + len - 1);
            uart_puts(" con $");
            mon_print_hex8((uint8_t)val);
            mon_newline();
            break;
            
        case 'M': /* Memory/Disassemble */
            ptr = parse_hex_token(ptr, &addr);
            if (addr == 0) addr = last_addr;
            ptr = parse_hex_token(ptr, &len);
            if (len == 0) len = 16;
            if (len > 255) {
                uart_puts("Max 255 (FF) lineas\r\n");
                len = 255;
            }
            mon_disassemble(addr, (uint8_t)len);
            break;
            
        case 'I': /* Info - Mapa de memoria */
            mon_info();
            break;
            
        case 'S':
        case 'T':
        case 'V':
            uart_puts("Cmd deshabilitado p/ XMODEM\r\n");
            break;
            
        case 'Q': /* Reset sin autoboot */
            SYSFLAGS = SYSFLAG_NOBOOT;   /* no ejecutar BOOT.INI */
            uart_puts("Reset...\r\n");
            soft_reset();
            break;
            
        case 'H':
        case '?':
            /* Saltar espacios después de H */
            while (*ptr == ' ') ptr++;
            
            if (*ptr == '\0') {
                /* H sin argumentos: ayuda general */
                mon_help();
            } else {
                /* H con argumento: ayuda específica */
                /* Verificar si es comando SD (multi-caracter) */
                if (cmd_match(ptr, "SD") || cmd_match(ptr, "LS") ||
                    cmd_match(ptr, "SAVE") || cmd_match(ptr, "LOAD") ||
                    cmd_match(ptr, "DEL") || cmd_match(ptr, "CAT")) {
                    mon_help_sd(ptr);
                } else {
                    /* Comando de un caracter */
                    mon_help_cmd(*ptr);
                }
            }
            break;
            
        default:
            mon_error("Comando desconocido. H=ayuda");
            break;
    }
    
    return MON_OK;
}

/* ============================================
 * ENTRADA DE LÍNEA
 * ============================================ */

static void mon_read_line(void) {
    char c;
    input_pos = 0;
    
    while (1) {
        c = uart_getc();
        
        /* Enter - fin de línea */
        if (c == '\r' || c == '\n') {
            input_buffer[input_pos] = '\0';
            mon_newline();
            return;
        }
        
        /* Backspace */
        if (c == 0x08 || c == 0x7F) {
            if (input_pos > 0) {
                input_pos--;
                uart_putc(0x08); /* Cursor atrás */
                mon_print_space();  /* Borrar carácter */
                uart_putc(0x08); /* Cursor atrás */
            }
            continue;
        }
        
        /* Escape - cancelar línea */
        if (c == 0x1B) {
            input_pos = 0;
            input_buffer[0] = '\0';
            uart_puts(" [ESC]\r\n");
            return;
        }
        
        /* Carácter normal */
        if (input_pos < MON_BUFFER_SIZE - 1 && c >= 0x20 && c < 0x7F) {
            input_buffer[input_pos++] = c;
            uart_putc(c); /* Echo */
        }
    }
}

/* ============================================
 * AUTO-BOOT desde SD
 * ============================================ */

static void mon_try_autoboot(void) {
    uint8_t i;
    char bootname[13];
    uint16_t n;
    
    /* Bit 0 = 1 -> el usuario pidio reiniciar sin autoboot (comando Q o
     * un programa que escribio $01 en $C004 antes de reiniciar).
     * El flag NO se limpia aqui: asi un Q mantiene el autoboot desactivado
     * indefinidamente hasta que se use QB, un reset de bitstream o un
     * programa que escriba 0. */
    if (SYSFLAGS & SYSFLAG_NOBOOT)
        return;
    
    /* Buscar BOOT.INI (probar mayÃºsculas y minÃºsculas) */
    bootname[0]='B'; bootname[1]='O'; bootname[2]='O'; bootname[3]='T';
    bootname[4]='.'; bootname[5]='I'; bootname[6]='N'; bootname[7]='I';
    bootname[8]='\0';
    if (mfs_open(bootname) != MFS_OK) {
        bootname[0]='b'; bootname[1]='o'; bootname[2]='o'; bootname[3]='t';
        bootname[4]='.'; bootname[5]='i'; bootname[6]='n'; bootname[7]='i';
        if (mfs_open(bootname) != MFS_OK) return;
    }
    
    /* Leer nombre del archivo a bootear */
    n = mfs_read(bootname, 12);
    mfs_close();
    
    /* Limpiar y mayusculas */
    bootname[n] = '\0';
    while (n && bootname[n-1] <= ' ') bootname[--n] = '\0';
    if (n == 0) return;
    for (i = 0; i < n; i++)
        if (bootname[i] >= 'a' && bootname[i] <= 'z') bootname[i] -= 32;
    
    /* Cargar en $0800 */
    mon_sd_load(bootname, 0x0800);
    if (last_addr == 0x0800)
        mon_execute(0x0800);
}

/* ============================================
 * FUNCIONES PRINCIPALES
 * ============================================ */

void monitor_init(void) {
    input_pos = 0;
    last_addr = 0x0200;
}

void monitor_run(void) {
    uint8_t result;
    
    /* Apagar LEDs al iniciar */
    LEDS = 0xFF;
    
    uart_puts("\r\n"
              "--- Monitor 6502 " VERSION " ---\r\n"
              "H=ayuda, SD=SD Card, Q=reset");
    
    /* Montar SD automáticamente */
    mon_newline();
    mon_sd_init();
    
    /* Pequeña pausa para que SD se estabilice */
    { volatile uint16_t d; for(d=0; d<30000; d++); }
    
    /* Intentar auto-boot si hay BOOT.INI */
    mon_try_autoboot();
    
    while (1) {
        mon_prompt();
        mon_read_line();
        
        result = monitor_process_cmd(input_buffer);
        
        if (result == MON_EXIT) {
            break;
        }
    }
}
