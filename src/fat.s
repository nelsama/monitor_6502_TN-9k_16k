; ============================================================================
; fat.s - Sistema de archivos FAT16/FAT32 (sustituye a MicroFS)
; ============================================================================
; Misma interfaz C y mismos codigos de error que MicroFS (microfs.h), asi que
; la ROM API y los programas no cambian:
;   uint8_t  mfs_mount(void);               uint8_t  mfs_format(void);
;   uint8_t  mfs_open(const char *name);    void     mfs_close(void);
;   uint8_t  mfs_create(const char *name, uint16_t size);
;   uint16_t mfs_read(void *buf, uint16_t len);
;   uint16_t mfs_read_ext(void);            ($F0 = buf, $F2 = len)
;   uint16_t mfs_write(const void *buf, uint16_t len);
;   uint8_t  mfs_delete(const char *name);  uint16_t mfs_get_size(void);
;   uint8_t  mfs_list(uint8_t index, mfs_fileinfo_t *info);
;   uint8_t  mfs_seek(uint16_t offset);
; Carpetas (v3.1.0):
;   uint8_t  fat_cd(const char *path);      uint8_t  fat_mkdir(const char *name);
;   uint8_t  fat_rmdir(const char *name);   const char *fat_cwd(void);
;   uint8_t  fat_dirlist(uint8_t index, mfs_fileinfo_t *info);
;   uint8_t  fat_readdir(void);             ($F0 = buf, $F2 = primera, $F4 = max; v3.2.0)
; Codigos: 0 OK, 1 DISK, 2 NOFS, 3 NOTFOUND, 4 FULL, 5 EXISTS, 6 NOTEMPTY.
;
; Formato en la SD:
;   - FAT16 o FAT32, en la primera particion del MBR o sin MBR (superfloppy).
;   - Nombres 8.3. "JUEGO.DAT" se busca como "JUEGO   DAT" sin distinguir
;     mayusculas. Un nombre de 11 letras sin punto ocupa nombre y extension:
;     "ABCDEFGHDAT" es "ABCDEFGH.DAT".
;   - Archivos de hasta 65535 bytes (como MicroFS). Si un archivo del PC es
;     mas grande, se ve con tamaño 65535 y solo se leen esos bytes.
;   - Se ignoran volumen, nombres largos y archivos o carpetas ocultos o de
;     sistema. Los nombres largos del PC se ven con su nombre corto (~1).
;
; Carpetas: todas las funciones mfs_* trabajan en la carpeta actual (al
; montar una tarjeta nueva, el raiz). fat_cd acepta rutas ("/JUEGOS/NIVEL",
; "..") y si falla no cambia de carpeta. Las carpetas no van en la tabla ni
; en list: se recorren con fat_dirlist. Una subcarpeta (o el raiz de FAT32)
; que se llena crece un cluster; el raiz de FAT16 tiene tamaño fijo.
;
; Igual que MicroFS:
;   - create reserva el tamaño completo, llena de ceros, falla con EXISTS si
;     el archivo ya existe y lo deja abierto en la posicion 0.
;   - read y write trabajan solo dentro del tamaño (write no lo agranda).
;   - list(0-15) lee una tabla en RAM ($0254, la misma direccion y formato
;     que MicroFS: assembler_4mon la lee directamente). Contiene los primeros
;     16 archivos de la carpeta actual; open, create y delete buscan en toda
;     la carpeta.
;   - format deja la SD vacia. Si ya tiene FAT, conserva el formato (borra
;     las FAT y el directorio raiz). Si no, crea un MBR con una particion
;     FAT16 de 8 MB en el sector 2048
;     (sirve para cualquier SD; para usar toda la tarjeta, formatear en el PC).
;
; Un unico buffer de sector (secbuf) hace de cache: guarda el ultimo sector
; leido (datos, directorio o FAT) y lo escribe al cambiar de sector, al
; cerrar o al hacer seek. Los sectores de la FAT se escriben en las dos
; copias.
;
; Temporales: ptr1, ptr2, tmp1, tmp2 (y lo que destruye el driver de la SD).
; ============================================================================

        .export _mfs_mount, _mfs_format, _mfs_open, _mfs_close, _mfs_create
        .export _mfs_read, _mfs_read_ext, _mfs_write, _mfs_delete
        .export _mfs_list, _mfs_get_size, _mfs_seek, _fat_ps_load
        .export _fat_cd, _fat_mkdir, _fat_rmdir, _fat_cwd, _fat_dirlist, _fat_readdir
        .export _filetab, _secbuf, sd_lba, fat_type
        .import _sd_init, sd_rd, sd_wr, popa, popax
        .importzp ptr1, ptr2, tmp1, tmp2

FILES   = _filetab + 16             ; tabla de archivos: 16 x 32 bytes
DATE    = (46 << 9) | (1 << 5) | 1  ; 2026-01-01, fecha de los archivos nuevos
PATHMAX = 39                        ; largo maximo de la ruta (sin el 0)

; Variables de 32 bits: desplazamientos dentro de V
LBA     = 0                         ; sector para la SD (sd_lba)
SV      = 4                         ; copia de LBA durante flush
PART    = 8                         ; inicio de la particion; luego, FSInfo
FATL    = 12                        ; primer sector de la FAT
FATSZ   = 16                        ; sectores por FAT
ROOT    = 20                        ; FAT16: sector del raiz. FAT32: cluster
DATA    = 24                        ; primer sector del cluster 2
NCLUS   = 28                        ; ultimo cluster valido + 1
CLBA    = 32                        ; sector que hay en secbuf ($FFxxxxxx = ninguno)
FST     = 36                        ; primer cluster del archivo
FCL     = 40                        ; cluster actual del archivo
CL      = 44                        ; cluster para fat_get / fat_set
NV      = 48                        ; valor leido o a escribir en la FAT
HINT    = 52                        ; donde empezar a buscar un cluster libre
DLBA    = 56                        ; FAT16: sector del raiz que se recorre
FDL     = 60                        ; sector de la entrada encontrada
FRL     = 64                        ; sector de la primera entrada libre
T       = 68                        ; temporal de fatpos
PCL     = 72                        ; cluster anterior al reservar
DCL     = 76                        ; cluster de la carpeta que se recorre
NX      = 80                        ; siguiente cluster al liberar
CWD     = 84                        ; carpeta actual (0 = raiz)
SCL     = 88                        ; carpeta que recorre scand (0 = raiz)
DLAST   = 92                        ; ultimo cluster de la carpeta recorrida
SFDL    = 96                        ; copias para rmdir y mount
SFST    = 100

        .segment "BSS"
; 13 bytes antes de la tabla: _filetab tiene que quedar en $0254.
ubuf:   .res 2                      ; buffer del programa
f_pos:  .res 2
tot:    .res 2                      ; bytes leidos o escritos
len:    .res 2                      ; bytes que faltan
f_size: .res 2
rem:    .res 2                      ; f_size - f_pos
ch:     .res 1                      ; bytes de este trozo (1-255)
_filetab: .res 512
_secbuf:  .res 512
V:      .res 104
sd_lba = V + LBA
c_dirty: .res 1
c_fat:  .res 1                      ; secbuf tiene un sector de la FAT
f_open: .res 1
fs_ok:  .res 1                      ; montado
ftype:  .res 1                      ; 0 = FAT16, 1 = FAT32
fat_type = ftype
fsdone: .res 1                      ; FSInfo ya invalidado
spc:    .res 1                      ; sectores por cluster
shift:  .res 1                      ; log2(spc)
nfats:  .res 1
rsec:   .res 2                      ; FAT16: sectores del raiz
dleft:  .res 2
dsc:    .res 1                      ; FAT32: sector dentro del cluster del raiz
ei:     .res 1                      ; entrada dentro del sector (0-15)
nsh:    .res 1                      ; archivos en la tabla
shp:    .res 2                      ; siguiente fila de la tabla
found:  .res 1
frf:    .res 1                      ; hay entrada libre
fdi:    .res 1
fri:    .res 1
fsz:    .res 2                      ; tamaño del archivo encontrado
fsz4:   .res 4                      ; el mismo, sin recortar a 65535 (ps_load)
csz:    .res 2                      ; tamaño pedido a create
nsec:   .res 1                      ; sectores del archivo nuevo
ncl:    .res 1
zcnt:   .res 1
fcidx:  .res 1                      ; indice de FCL dentro de la cadena
ci:     .res 1
sif:    .res 1                      ; sector dentro del archivo
dir:    .res 1                      ; bit 7: escribir
cs:     .res 1                      ; mayusculas/minusculas del nombre
ncase:  .res 1                      ; byte 12 de la entrada (minusculas NT)
nm:     .res 11                     ; nombre 8.3 que se busca
dn:     .res 12                     ; nombre para mostrar
cmode:  .res 1                      ; scand: 1 = carpeta en cadena de clusters
ed:     .res 1                      ; scand: la entrada es una carpeta
dfnd:   .res 1                      ; scand encontro una carpeta con el nombre
dcnt:   .res 1                      ; scand: la carpeta tiene entradas
dwant:  .res 1                      ; scand: carpeta que pide dirlist ($FF = ninguna)
isdir:  .res 1                      ; create: crear una carpeta
sfdi:   .res 1
dinfo:  .res 2                      ; dirlist: buffer del llamador
path:   .res PATHMAX + 1            ; ruta de la carpeta actual ("/", "/JUEGOS")
pbak:   .res PATHMAX + 1            ; fat_cd: ruta para volver si falla
cbuf:   .res 13                     ; fat_cd: un nombre de la ruta
cpos:   .res 1
dvec:   .res 2                      ; scand llama a (dvec) con cada entrada visible si dvec+1 != 0
rskip:  .res 2                      ; fat_readdir: entradas que faltan saltar
rcnt:   .res 1                      ; fat_readdir: entradas copiadas
rmax:   .res 1

        .segment "CODE"

; ===========================================================================
; Aritmetica de 32 bits sobre V. X e Y son desplazamientos; conservan X e Y.
; ===========================================================================
; V[X] = V[Y]
mov4:   lda V,y
        sta V,x
        lda V+1,y
        sta V+1,x
        lda V+2,y
        sta V+2,x
        lda V+3,y
        sta V+3,x
        rts

; V[X] += V[Y]
add4:   clc
        lda V,x
        adc V,y
        sta V,x
        lda V+1,x
        adc V+1,y
        sta V+1,x
        lda V+2,x
        adc V+2,y
        sta V+2,x
        lda V+3,x
        adc V+3,y
        sta V+3,x
        rts

; V[X] -= V[Y]
sub4:   sec
        lda V,x
        sbc V,y
        sta V,x
        lda V+1,x
        sbc V+1,y
        sta V+1,x
        lda V+2,x
        sbc V+2,y
        sta V+2,x
        lda V+3,x
        sbc V+3,y
        sta V+3,x
        rts

; V[X] += A (8 bits) / addw: V[X] += A + 256*tmp1
addA:   ldy #0
        sty tmp1
addw:   clc
        adc V,x
        sta V,x
        lda tmp1
        adc V+1,x
        sta V+1,x
        bcc @r
        inc V+2,x
        bne @r
        inc V+3,x
@r:     rts

; V[X]++
inc4:   inc V,x
        bne @r
        inc V+1,x
        bne @r
        inc V+2,x
        bne @r
        inc V+3,x
@r:     rts

; V[X] <<= 1 / V[X] >>= 1
shl4:   asl V,x
        rol V+1,x
        rol V+2,x
        rol V+3,x
        rts
shr4:   lsr V+3,x
        ror V+2,x
        ror V+1,x
        ror V,x
        rts

; V[X] = 0
clr4:   lda #0
        sta V,x
        sta V+1,x
        sta V+2,x
        sta V+3,x
        rts

; compara V[X] con V[Y] sin signo: C = 1 si V[X] >= V[Y], Z = 1 si iguales
cmp4:   lda V+3,x
        cmp V+3,y
        bne @r
        lda V+2,x
        cmp V+2,y
        bne @r
        lda V+1,x
        cmp V+1,y
        bne @r
        lda V,x
        cmp V,y
@r:     rts

; C = 0 si V[X] es un cluster de datos valido (2 <= V[X] < NCLUS)
valid:  ldy #NCLUS
        jsr cmp4
        bcs @r
        lda V+3,x
        ora V+2,x
        ora V+1,x
        bne @ok
        lda V,x
        cmp #2
        bcc @no
@ok:    clc
@r:     rts
@no:    sec
        rts

; LBA = primer sector del cluster V[Y]
c2l:    ldx #LBA
        jsr mov4
        lda V+LBA                   ; LBA -= 2
        sec
        sbc #2
        sta V+LBA
        bcs @s
        lda V+LBA+1
        bne @d1
        lda V+LBA+2
        bne @d2
        dec V+LBA+3
@d2:    dec V+LBA+2
@d1:    dec V+LBA+1
@s:     ldy shift
        beq @a
@l:     jsr shl4
        dey
        bne @l
@a:     ldy #DATA
        jmp add4

; ===========================================================================
; Sectores. C = 1 si hay error.
; ===========================================================================
; rd/wr: lee o escribe secbuf en el sector LBA. wrb: escribe el buffer A/X.
rd:     lda #<_secbuf
        ldx #>_secbuf
        jsr sd_rd
        cmp #1
        rts
wr:     lda #<_secbuf
        ldx #>_secbuf
wrb:    jsr sd_wr
        cmp #1
        rts

; zw: escribe ceros (la tabla, que tiene que estar a cero) en LBA y LBA++
zw:     lda #<_filetab
        ldx #>_filetab
        jsr wrb
        php
        ldx #LBA
        jsr inc4
        plp
        rts

; flush: escribe secbuf si se modifico (en las dos FAT si es de la FAT)
flush:  lda c_dirty
        bne @w
        clc
        rts
@w:     ldx #SV
        ldy #LBA
        jsr mov4
        ldx #LBA
        ldy #CLBA
        jsr mov4
        jsr wr
        bcs @e
        lda c_fat
        beq @k
        lda nfats
        cmp #2
        bcc @k
        ldx #LBA
        ldy #FATSZ
        jsr add4
        jsr wr
        bcs @e
@k:     lda #0
        sta c_dirty
@e:     php
        ldx #LBA
        ldy #SV
        jsr mov4
        plp
        rts

; load: deja el sector LBA en secbuf
load:   ldx #LBA
        ldy #CLBA
        jsr cmp4
        beq @hit
        jsr flush
        bcs @r
        jsr rd
        bcs @inv
        ldx #CLBA
        ldy #LBA
        jsr mov4
        lda #0
        sta c_fat
@hit:   clc
@r:     rts
@inv:   lda #$FF                    ; secbuf ya no tiene un sector valido
        sta V+CLBA+3
        rts

inval:  lda #$FF
        sta V+CLBA+3
        rts

; zft: pone la tabla a cero (tambien sirve de sector de ceros)
zft:    lda #0
        tay
@l:     sta _filetab,y
        sta _filetab+256,y
        iny
        bne @l
        rts

; ===========================================================================
; FAT
; ===========================================================================
; fatpos: carga el sector de la FAT con la entrada del cluster CL y deja
; (ptr1),Y apuntando a ella.
fatpos: ldx #T
        ldy #CL
        jsr mov4
        lda ftype
        beq @a
        jsr shl4                    ; FAT32: 4 bytes por entrada
@a:     clc                         ; LBA = FATL + T / 256
        lda V+FATL
        adc V+T+1
        sta V+LBA
        lda V+FATL+1
        adc V+T+2
        sta V+LBA+1
        lda V+FATL+2
        adc V+T+3
        sta V+LBA+2
        lda V+FATL+3
        adc #0
        sta V+LBA+3
        jsr load
        bcs @r
        lda #1
        sta c_fat
        lda V+T                     ; desplazamiento = (T & 255) * 2
        asl a
        tay
        lda #<_secbuf
        sta ptr1
        lda #>_secbuf
        adc #0
        sta ptr1+1
        clc
@r:     rts

; NV = FAT[CL]
fat_get:
        jsr fatpos
        bcs @r
        lda (ptr1),y
        sta V+NV
        iny
        lda (ptr1),y
        sta V+NV+1
        lda #0
        sta V+NV+2
        sta V+NV+3
        lda ftype
        beq @ok
        iny
        lda (ptr1),y
        sta V+NV+2
        iny
        lda (ptr1),y
        and #$0F
        sta V+NV+3
@ok:    clc
@r:     rts

; FAT[CL] = NV (en FAT32 conserva los 4 bits altos)
fat_set:
        jsr fatpos
        bcs @r
        lda V+NV
        sta (ptr1),y
        iny
        lda V+NV+1
        sta (ptr1),y
        lda ftype
        beq @d
        iny
        lda V+NV+2
        sta (ptr1),y
        iny
        lda (ptr1),y
        and #$F0
        ora V+NV+3
        sta (ptr1),y
@d:     lda #1
        sta c_dirty
        clc
@r:     rts

; NV = fin de cadena ($0FFFFFFF; en FAT16 queda $FFFF)
seteoc: lda #$FF
        sta V+NV
        sta V+NV+1
        sta V+NV+2
        lda #$0F
        sta V+NV+3
        rts

; freech: libera la cadena que empieza en FST
freech: ldx #CL
        ldy #FST
        jsr mov4
@l:     ldx #CL
        jsr valid
        bcs @fin
        jsr fat_get
        bcs @r
        ldx #NX
        ldy #NV
        jsr mov4
        ldx #NV
        jsr clr4
        jsr fat_set
        bcs @r
        ldx #CL
        ldy #NX
        jsr mov4
        jmp @l
@fin:   clc
@r:     rts

; fsinv: en FAT32 marca como desconocidos los libres de FSInfo antes de
; cambiar la FAT por primera vez (el PC los recalcula).
fsinv:  lda ftype
        beq @r
        lda fsdone
        bne @r
        inc fsdone
        ldx #LBA
        ldy #PART
        jsr mov4
        jsr load
        bcs @r
        lda _secbuf+$1E4            ; firma "rrAa"
        cmp #$72
        bne @r
        lda #$FF
        ldx #7
@l:     sta _secbuf+$1E8,x
        dex
        bpl @l
        sta c_dirty
@r:     rts

; ===========================================================================
; Nombres
; ===========================================================================
; mkname: convierte el nombre A/X a 8.3 en nm. C = 1 si es valido.
mkname: sta ptr2
        stx ptr2+1
        lda #' '
        ldx #10
@f:     sta nm,x
        dex
        bpl @f
        lda #0
        sta cs
        tay
        tax
@l:     lda (ptr2),y
        beq @end
        iny
        cmp #'.'
        bne @ch
        cpx #9                      ; un punto en la extension se ignora
        bcs @l
        ldx #8
        bne @l
@ch:    cpx #11
        bcs @l
        jsr up
        sta nm,x
        inx
        bne @l
@end:   lda cs                      ; minusculas NT: solo si no hay mayusculas
        and #3
        asl a
        asl a
        asl a
        eor #$FF
        and cs
        and #$18
        sta ncase
        lda nm
        cmp #'!'
        rts

; up: pasa A a mayuscula y anota en cs que habia (bit 3/4 minusculas en
; nombre/extension, bit 0/1 mayusculas)
up:     cmp #'a'
        bcc @u
        cmp #'z'+1
        bcs @o
        and #$DF
        pha
        lda #$08
        bne @m
@u:     cmp #'A'
        bcc @o
        cmp #'Z'+1
        bcs @o
        pha
        lda #$01
@m:     cpx #8
        bcc @b
        asl a
@b:     ora cs
        sta cs
        pla
@o:     rts

; entp: ptr1 = secbuf + A*32 (entrada A del sector)
entp:   ldx #<_secbuf
        ldy #>_secbuf
rowp:   stx tmp2
        ldx #0
        stx tmp1
        asl a
        asl a
        asl a
        asl a
        asl a
        rol tmp1
        adc tmp2                    ; C = 0
        sta ptr1
        tya
        adc tmp1
        sta ptr1+1
        rts

; gsz: tamaño de la entrada (ptr1) en A/X, como mucho $FFFF
gsz:    ldy #30
        lda (ptr1),y
        iny
        ora (ptr1),y
        beq @s
        lda #$FF
        tax
        rts
@s:     ldy #29
        lda (ptr1),y
        tax
        dey
        lda (ptr1),y
        rts

; lc: si la entrada pide minusculas (tmp2 & tmp1) pasa la letra A a minuscula
lc:     pha
        lda tmp2
        and tmp1
        beq @n
        pla
        cmp #'A'
        bcc @o
        cmp #'Z'+1
        bcs @o
        ora #$20
@o:     rts
@n:     pla
        rts

; addsh: añade la entrada (ptr1) a la tabla, si cabe
addsh:  lda nsh
        cmp #16
        bcs @r
        inc nsh
        jsr fmtn
        lda shp
        sta ptr2
        lda shp+1
        sta ptr2+1
        ldy #11
@c:     lda dn,y
        sta (ptr2),y
        dey
        bpl @c
        jsr gsz
        ldy #14
        sta (ptr2),y
        iny
        txa
        sta (ptr2),y
        lda shp
        clc
        adc #32
        sta shp
        bcc @r
        inc shp+1
@r:     rts

; fmtn: nombre de la entrada (ptr1) para mostrar, en dn terminado en 0
; ("JUEGO.BIN"; un 8+3 completo va sin punto: "ABCDEFGHBIN")
fmtn:   ldy #12
        lda (ptr1),y
        sta tmp2
        lda #$08
        sta tmp1
        ldx #0
        ldy #0
@b:     lda (ptr1),y
        cmp #' '
        beq @be
        jsr lc
        sta dn,x
        inx
        iny
        cpy #8
        bne @b
@be:    ldy #8
        lda (ptr1),y
        cmp #' '
        beq @z
        lda #'.'
        sta dn,x
        inx
        lda #$10
        sta tmp1
@e:     lda (ptr1),y
        cmp #' '
        beq @z
        jsr lc
        sta dn,x
        inx
        iny
        cpy #11
        bne @e
@z:     cpx #12                     ; 8+3: sin punto, para que quepa en 11
        bne @n
        lda dn+9
        sta dn+8
        lda dn+10
        sta dn+9
        lda dn+11
        sta dn+10
        dex
@n:     lda #0
        sta dn,x
        rts

; ===========================================================================
; scan: recorre la carpeta actual. Rehace la tabla, busca nm (archivo:
; found; carpeta: dfnd; en los dos casos FDL, fdi, FST, fsz) y la primera
; entrada libre (frf, FRL, fri). C = 1 si error.
; scand: igual, pero recorre la carpeta SCL y con dwant ya puesto (dirlist
; pide la carpeta numero dwant: queda en dn y dwant pasa a $FF).
; Al terminar, dcnt != 0 si la carpeta tiene entradas (sin contar . y ..) y
; DLAST es su ultimo cluster.
; ===========================================================================
scan:   lda #$FF
        sta dwant
        ldx #SCL
        ldy #CWD
        jsr mov4
scand:  jsr zft
        lda #<FILES
        sta shp
        lda #>FILES
        sta shp+1
        lda #0
        sta nsh
        sta found
        sta dfnd
        sta dcnt
        sta frf
        sta dsc
        ldx #DLAST
        jsr clr4
        lda #1
        sta cmode
        ldx #DCL                    ; una subcarpeta: su cadena de clusters
        ldy #SCL
        jsr mov4
        lda V+SCL
        ora V+SCL+1
        ora V+SCL+2
        ora V+SCL+3
        bne @sec
        lda ftype
        beq @i16
        ldy #ROOT                   ; raiz de FAT32: tambien una cadena
        jsr mov4
        jmp @sec
@i16:   sta cmode                   ; raiz de FAT16: sectores seguidos
        ldx #DLBA
        ldy #ROOT
        jsr mov4
        lda rsec
        sta dleft
        lda rsec+1
        sta dleft+1
@sec:   lda cmode
        bne @s32
        ldx #LBA
        ldy #DLBA
        jsr mov4
        jmp @ld
@s32:   ldx #DCL
        jsr valid
        bcc :+
        jmp @end
:
        ldy #DCL
        jsr c2l
        lda dsc
        jsr addA
@ld:    jsr load
        bcc @go
        rts
@go:    lda #0
        sta ei
@ent:   lda ei
        jsr entp
        ldy #0
        lda (ptr1),y
        bne :+                      ; fin del directorio
        jmp @last
:
        cmp #$E5
        bne :+
        jmp @free
:
        cmp #'.'                    ; . y ..
        bne :+
        jmp @nx
:
        sta dcnt
        ldy #11
        lda (ptr1),y
        and #$0E                    ; oculto, sistema, volumen/LFN
        beq :+
        jmp @nx
:
        lda (ptr1),y
        and #$10                    ; carpeta
        sta ed
        lda dvec+1                  ; fat_readdir: visitar la entrada
        beq @nv
        jsr visit
@nv:    lda ed
        beq @cmp
        lda dwant                   ; dirlist: ¿es la carpeta pedida?
        bmi @cmp
        beq @take
        dec dwant
        jmp @cmp
@take:  jsr fmtn                    ; guardar el nombre: addsh cambia dn
        ldy #11
@sv:    lda dn,y
        sta cbuf,y
        dey
        bpl @sv
        lda #$FF
        sta dwant
@cmp:   ldy #10
@m:     lda (ptr1),y
        cmp nm,y
        bne @add
        dey
        bpl @m
        lda ed                      ; encontrado
        bne @isd
        inc found
        bne @fnd
@isd:   inc dfnd
@fnd:   ldx #FDL
        ldy #LBA
        jsr mov4
        lda ei
        sta fdi
        ldx #FST
        jsr clr4
        ldy #26
        lda (ptr1),y
        sta V+FST
        iny
        lda (ptr1),y
        sta V+FST+1
        lda ftype
        beq @sz
        ldy #20
        lda (ptr1),y
        sta V+FST+2
        iny
        lda (ptr1),y
        sta V+FST+3
@sz:    ldy #31                     ; tamaño real de 32 bits (ps_load, v3.7.0)
@s4:    lda (ptr1),y
        sta fsz4-28,y
        dey
        cpy #28
        bcs @s4
        jsr gsz
        sta fsz
        stx fsz+1
@add:   lda ed                      ; las carpetas no van a la tabla
        bne @nx
        jsr addsh
        jmp @nx
@free:  jsr setfr
@nx:    inc ei
        lda ei
        cmp #16
        beq :+
        jmp @ent
:
        lda cmode                   ; siguiente sector
        bne @n32
        ldx #DLBA
        jsr inc4
        lda dleft
        bne @dl
        dec dleft+1
@dl:    dec dleft
        lda dleft
        ora dleft+1
        beq @end
        jmp @sec
@n32:   inc dsc
        lda dsc
        cmp spc
        beq @nc
        jmp @sec
@nc:    lda #0
        sta dsc
        ldx #DLAST
        ldy #DCL
        jsr mov4
        ldx #CL
        jsr mov4
        jsr fat_get
        bcs @r
        ldx #DCL
        ldy #NV
        jsr mov4
        jmp @sec
@last:  jsr setfr
@end:   clc
@r:     rts

setfr:  lda frf
        bne @r
        inc frf
        ldx #FRL
        ldy #LBA
        jsr mov4
        lda ei
        sta fri
@r:     rts

; ===========================================================================
; probe: inicializa la SD y lee la geometria. A = codigo (0, 1 o 2).
; ===========================================================================
probe:  lda #0
        sta fs_ok
        sta f_open
        sta c_dirty
        sta ftype
        sta fsdone
        jsr inval
        jsr _sd_init
        cmp #0
        beq :+
        jmp @dsk
:
        ldx #PART
        jsr clr4
        ldx #LBA
        jsr clr4
        jsr load
        bcc :+
        jmp @dsk
:
        jsr isvbr
        beq @vbr
        lda _secbuf+$1C2            ; MBR: primera particion
        bne :+
        jmp @nofs
:
        ldx #3
@p:     lda _secbuf+$1C6,x
        sta V+PART,x
        sta V+LBA,x
        dex
        bpl @p
        jsr load
        bcc :+
        jmp @dsk
:
        jsr isvbr
        beq :+
        jmp @nofs
:
@vbr:   lda _secbuf+$0D             ; sectores por cluster: potencia de 2
        bne :+
        jmp @nofs
:
        sta spc
        ldx #$FF
@sh:    inx
        lsr a
        bcc @sh
        beq :+
        jmp @nofs
:
        stx shift
        lda _secbuf+$10
        bne :+
        jmp @nofs
:
        sta nfats
        ldx #FATL                   ; FATL = PART + reservados
        ldy #PART
        jsr mov4
        lda _secbuf+$0F
        sta tmp1
        lda _secbuf+$0E
        jsr addw
        ldx #FATSZ
        jsr clr4
        lda _secbuf+$16
        sta V+FATSZ
        lda _secbuf+$17
        sta V+FATSZ+1
        ora V+FATSZ
        bne @f16
        inc ftype                   ; FAT32
        ldx #3
@f32:   lda _secbuf+$24,x
        sta V+FATSZ,x
        lda _secbuf+$2C,x
        sta V+ROOT,x
        dex
        bpl @f32
@f16:   ldx #DATA                   ; DATA = FATL + FATSZ * nfats
        ldy #FATL
        jsr mov4
        ldy #FATSZ
        lda nfats
        sta tmp2
@nf:    jsr add4
        dec tmp2
        bne @nf
        lda ftype
        bne @r32
        ldx #ROOT                   ; FAT16: el raiz va antes de los datos
        ldy #DATA
        jsr mov4
        lda _secbuf+$12             ; sectores del raiz = entradas / 16
        sta tmp1
        lda _secbuf+$11
        ldx #4
@rs:    lsr tmp1
        ror a
        dex
        bne @rs
        sta rsec
        ldy tmp1
        sty rsec+1
        ldx #DATA
        jsr addw
        lda rsec
        ora rsec+1
        bne :+
        jmp @nofs
:
@r32:   ldx #T                      ; T = sectores totales
        jsr clr4
        lda _secbuf+$13
        sta V+T
        lda _secbuf+$14
        sta V+T+1
        ora V+T
        bne @t16
        ldx #3
@t32:   lda _secbuf+$20,x
        sta V+T,x
        dex
        bpl @t32
@t16:   ldx #T                      ; NCLUS = (PART + T - DATA) / spc + 2
        ldy #PART
        jsr add4
        ldy #DATA
        jsr sub4
        bcc @nofs
        ldy shift
        beq @c2
@cs:    jsr shr4
        dey
        bne @cs
@c2:    lda #2
        jsr addA
        ldx #NCLUS
        ldy #T
        jsr mov4
        lda ftype
        bne @fsi
        lda V+NCLUS+3               ; FAT12 (menos de 4085 clusters): no
        ora V+NCLUS+2
        bne @ok
        lda V+NCLUS+1
        cmp #>4087
        bcc @nofs
        bne @ok
        lda V+NCLUS
        cmp #<4087
        bcc @nofs
        bcs @ok
@fsi:   lda _secbuf+$31             ; PART = sector de FSInfo
        sta tmp1
        lda _secbuf+$30
        ldx #PART
        jsr addw
@ok:    ldx #HINT
        jsr clr4
        lda #2
        sta V+HINT
        lda #1
        sta fs_ok
        lda #0
        rts
@nofs:  lda #2
        rts
@dsk:   lda #1
        rts

; Z = 1 si secbuf es un sector de arranque FAT (salto y 512 bytes/sector)
isvbr:  lda _secbuf+$0B
        bne @r
        lda _secbuf+$0C
        eor #2
        bne @r
        lda _secbuf
        cmp #$EB
        beq @r
        cmp #$E9
@r:     rts

; ===========================================================================
; API
; ===========================================================================
r_ok:   lda #0
        .byte $2C
r_dsk:  lda #1
        .byte $2C
r_nofs: lda #2
        .byte $2C
r_nf:   lda #3
        .byte $2C
r_full: lda #4
        .byte $2C
r_ex:   lda #5
        .byte $2C
r_ne:   lda #6
        ldx #0
        rts

; uint8_t mfs_mount(void)
; Si la tarjeta es la misma (misma geometria) sigue en la carpeta actual: un
; programa que llama a mfs_mount al empezar sigue viendo la carpeta desde la
; que se cargo. Si no, vuelve al raiz.
_mfs_mount:
        jsr _mfs_close
        lda fs_ok
        sta ci
        ldx #SFDL
        ldy #DATA
        jsr mov4
        ldx #SFST
        ldy #NCLUS
        jsr mov4
        jsr probe
        cmp #0
        bne r_bad
        lda ci
        beq @root
        ldx #SFDL
        ldy #DATA
        jsr cmp4
        bne @root
        ldx #SFST
        ldy #NCLUS
        jsr cmp4
        beq @keep
@root:  jsr cdroot
@keep:  lda #0
        sta nm                      ; sin nombre que buscar
        jsr scan
        bcs r_dsk
        bcc r_ok
r_bad:  pha                         ; sin FS: tabla vacia
        jsr cdroot
        jsr zft
        pla
        ldx #0
        rts

; cdroot: carpeta actual = raiz
cdroot: ldx #CWD
        jsr clr4
        lda #'/'
        sta path
        lda #0
        sta path+1
        rts

; ===========================================================================
; Carpetas
; ===========================================================================
; const char *fat_cwd(void): ruta de la carpeta actual ("/", "/JUEGOS/NIVEL")
_fat_cwd:
        lda #<path
        ldx #>path
        rts

; uint8_t fat_cd(const char *path): cambia de carpeta. Acepta rutas:
; "JUEGOS", "JUEGOS/NIVEL", "/JUEGOS" (desde el raiz), "..", "../OTRA", "/".
; Sirven '/' y '\'. Si algo falla, la carpeta actual no cambia.
; Codigos: 0 OK, 1 DISK, 2 NOFS, 3 NOTFOUND, 4 FULL (ruta de mas de 39).
_fat_cd:
        sta dinfo
        stx dinfo+1
        jsr _mfs_close
        lda fs_ok
        bne :+
        jmp r_nofs
:
        ldx #SFDL                   ; guardar carpeta y ruta por si falla
        ldy #CWD
        jsr mov4
        ldx #PATHMAX
@bk:    lda path,x
        sta pbak,x
        dex
        bpl @bk
        ldy #0
        jsr cdch
        cmp #'/'
        beq @r0
        cmp #'\'
        bne @comp
@r0:    jsr cdroot
        iny
@comp:  ldx #0                      ; cbuf = siguiente nombre de la ruta
@cc:    jsr cdch
        beq @ce
        cmp #'/'
        beq @ce
        cmp #'\'
        beq @ce
        cpx #12
        bcs @sk
        sta cbuf,x
        inx
@sk:    iny
        bne @cc
@ce:    lda #0
        sta cbuf,x
        sty cpos
        txa
        beq @nxt                    ; "//" o "/" al final
        lda #<cbuf
        ldx #>cbuf
        jsr cd1
        cmp #0
        bne @fail
@nxt:   ldy cpos
        jsr cdch
        beq @ok
        iny
        bne @comp
@ok:    jsr scan
        bcc :+
        jmp r_dsk
:
        jmp r_ok
@fail:  pha                         ; volver a donde estaba
        ldx #CWD
        ldy #SFDL
        jsr mov4
        ldx #PATHMAX
@rs:    lda pbak,x
        sta path,x
        dex
        bpl @rs
        jsr scan
        pla
        ldx #0
        rts

; cdch: A = caracter Y de la ruta de fat_cd (Z = 1 si es el final)
cdch:   lda dinfo
        sta ptr2
        lda dinfo+1
        sta ptr2+1
        lda (ptr2),y
        rts

; cd1: entra en la carpeta A/X (un nombre, "." o "..") de la actual.
; A = codigo. No rehace la tabla.
cd1:    sta ptr2
        stx ptr2+1
        ldy #0
        lda (ptr2),y
        cmp #'.'
        bne @name
        iny
        lda (ptr2),y
        bne :+
        jmp r_ok                    ; "."
:
        cmp #'.'
        bne @name
        iny
        lda (ptr2),y
        bne @name
        jmp @up
@name:  lda ptr2
        ldx ptr2+1
        jsr mkname
        bcs :+
        jmp r_nf
:
        jsr scan
        bcc :+
        jmp r_dsk
:
        lda dfnd
        bne :+
        jmp r_nf
:
        ldx #LBA                    ; nombre para la ruta
        ldy #FDL
        jsr mov4
        jsr load
        bcc :+
        jmp r_dsk
:
        lda fdi
        jsr entp
        jsr fmtn                    ; X = largo
        ldy #0                      ; Y = largo de la ruta
@ln:    lda path,y
        beq @lz
        iny
        bne @ln
@lz:    cpy #2                      ; "/" + nombre o ruta + "/" + nombre
        bcc :+
        inx
:
        stx tmp1
        tya
        clc
        adc tmp1
        cmp #PATHMAX+1
        bcc :+
        jmp r_full
:
        cpy #2
        bcc @cp
        lda #'/'
        sta path,y
        iny
@cp:    ldx #0
@c:     lda dn,x
        sta path,y
        beq @set
        inx
        iny
        bne @c
@set:   ldx #CWD
        ldy #FST
        jsr mov4
        jmp @fix
@up:    lda V+CWD                   ; "..": en el raiz no hace nada
        ora V+CWD+1
        ora V+CWD+2
        ora V+CWD+3
        bne :+
        jmp r_ok
:
        ldy #CWD                    ; la entrada ".." de la carpeta
        jsr c2l
        jsr load
        bcc :+
        jmp r_dsk
:
        ldx #1
@pp:    lda _secbuf+58,x
        sta V+CWD,x
        lda _secbuf+52,x
        sta V+CWD+2,x
        dex
        bpl @pp
        lda ftype
        bne :+
        sta V+CWD+2                 ; FAT16: solo 16 bits
        sta V+CWD+3
:
        ldy #0                      ; quitar el ultimo nombre de la ruta
        ldx #1
@sl:    lda path,y
        beq @cut
        cmp #'/'
        bne :+
        tya
        tax
        bne :+
        inx                         ; el '/' del principio se queda
:
        iny
        bne @sl
@cut:   lda #0
        sta path,x
@fix:   lda ftype                   ; FAT32: el cluster del raiz es el raiz
        beq @ok
        ldx #CWD
        ldy #ROOT
        jsr cmp4
        bne @ok
        jsr clr4
@ok:    jmp r_ok

; uint8_t fat_mkdir(const char *name): crea una carpeta vacia en la actual.
; Codigos: 0 OK, 1 DISK, 2 NOFS, 3 nombre no valido, 4 FULL, 5 EXISTS.
_fat_mkdir:
        ldy #0
        sty csz
        sty csz+1
        iny
        sty isdir
        jmp crt

; uint8_t fat_rmdir(const char *name): borra una carpeta vacia de la actual.
; Codigos: 0 OK, 1 DISK, 2 NOFS, 3 NOTFOUND, 6 NOTEMPTY.
_fat_rmdir:
        jsr mkname
        php
        jsr _mfs_close
        plp
        bcs :+
        jmp r_nf
:
        lda fs_ok
        bne :+
        jmp r_nofs
:
        jsr scan
        bcs @dsk
        lda dfnd
        bne :+
        jmp r_nf
:
        ldx #SFDL                   ; guardar donde esta y su cluster
        ldy #FDL
        jsr mov4
        ldx #SFST
        ldy #FST
        jsr mov4
        lda fdi
        sta sfdi
        ldx #SCL                    ; ¿esta vacia?
        jsr mov4
        lda #$FF
        sta dwant
        jsr scand
        bcs @dsk
        lda dcnt
        beq :+
        jsr scan
        jmp r_ne
:
        jsr fsinv
        ldx #LBA
        ldy #SFDL
        jsr mov4
        jsr load
        bcs @dsk
        lda sfdi
        jsr entp
        lda #$E5
        ldy #0
        sta (ptr1),y
        lda #1
        sta c_dirty
        ldx #FST
        ldy #SFST
        jsr mov4
        jsr freech
        bcs @dsk
        jsr flush
        bcs @dsk
        jsr scan
        bcs @dsk
        jmp r_ok
@dsk:   jmp r_dsk

; uint8_t fat_dirlist(uint8_t index, mfs_fileinfo_t *info): como mfs_list,
; pero da la carpeta numero index (0-127) de la actual. info: nombre (12),
; tamaño 0 (2), index (1). Codigos: 0 OK, 3 no hay mas carpetas.
_fat_dirlist:
        sta dinfo
        stx dinfo+1
        jsr popa
        sta ci
        sta dwant
        cmp #128
        bcs @nf
        lda fs_ok
        beq @nf
        lda #0
        sta nm                      ; sin nombre que buscar
        ldx #SCL
        ldy #CWD
        jsr mov4
        jsr scand
        bcs @nf
        lda dwant
        bpl @nf
        lda dinfo
        sta ptr2
        lda dinfo+1
        sta ptr2+1
        ldy #11
@c:     lda cbuf,y
        sta (ptr2),y
        dey
        bpl @c
        ldy #11
        lda #0
        sta (ptr2),y
        iny
        sta (ptr2),y
        iny
        sta (ptr2),y
        iny
        lda ci
        sta (ptr2),y
        jmp r_ok
@nf:    jmp r_nf

; uint8_t fat_readdir(void) (v3.2.0): lee la carpeta actual de una vez.
; Entrada en pagina cero: $F0-$F1 = buffer, $F2-$F3 = primera entrada que se
; copia (0 = la primera), $F4 = cuantas como mucho (1-255).
; Copia registros de 16 bytes, en el orden del disco, de archivos y carpetas
; visibles (sin . y ..): nombre (12, terminado en 0), tamaño (2; 0 en las
; carpetas), tipo (1: 0 = archivo, 1 = carpeta) y un 0.
; A = registros copiados (0 si no hay mas o la SD no esta montada).
_fat_readdir:
        lda #0
        sta rcnt
        lda fs_ok
        beq @r
        lda $F0
        sta dinfo
        lda $F1
        sta dinfo+1
        lda $F2
        sta rskip
        lda $F3
        sta rskip+1
        lda $F4
        sta rmax
        lda #<rdvis
        sta dvec
        lda #>rdvis
        sta dvec+1
        lda #0
        sta nm                      ; sin nombre que buscar
        jsr scan
        lda #0
        sta dvec+1
@r:     lda rcnt
        ldx #0
        rts

; rdvis: visitante de fat_readdir. Entrada visible en dn (nombre), csz
; (tamaño) y ed (carpeta).
rdvis:  lda rskip
        ora rskip+1
        beq @c
        lda rskip
        bne :+
        dec rskip+1
:       dec rskip
        rts
@c:     lda rcnt
        cmp rmax
        bcs @r
        lda dinfo
        sta ptr2
        lda dinfo+1
        sta ptr2+1
        ldy #11
@n:     lda dn,y
        sta (ptr2),y
        dey
        bpl @n
        ldy #12
        lda csz
        sta (ptr2),y
        iny
        lda csz+1
        sta (ptr2),y
        iny
        lda ed
        beq :+
        lda #1
:       sta (ptr2),y
        iny
        lda #0
        sta (ptr2),y
        lda dinfo
        clc
        adc #16
        sta dinfo
        bcc :+
        inc dinfo+1
:       inc rcnt
@r:     rts

; visit: llama a (dvec) con la entrada ptr1 ya preparada en dn, csz y ed.
; Conserva ptr1.
visit:  lda ptr1
        pha
        lda ptr1+1
        pha
        jsr fmtn
        jsr gsz
        sta csz
        stx csz+1
        jsr @call
        pla
        sta ptr1+1
        pla
        sta ptr1
        rts
@call:  jmp (dvec)

; void mfs_close(void)
_mfs_close:
        lda #0
        sta f_open
        jmp flush

; uint16_t mfs_get_size(void)
_mfs_get_size:
        lda f_size
        ldx f_size+1
        rts

; uint8_t mfs_open(const char *name)
_mfs_open:
        jsr mkname
        php
        jsr _mfs_close
        plp
        bcs :+
        jmp r_nf
:
        lda fs_ok
        bne :+
        jmp r_nf
:
        jsr scan
        bcc :+
        jmp r_dsk
:
        lda found
        bne :+
        jmp r_nf
:
opened: lda fsz                     ; abre el archivo de la ultima busqueda
        sta f_size
        lda fsz+1
        sta f_size+1
        ldx #FCL
        ldy #FST
        jsr mov4
        lda #0
        sta f_pos
        sta f_pos+1
        sta fcidx
        lda #1
        sta f_open
        jmp r_ok

; uint8_t mfs_delete(const char *name)
_mfs_delete:
        jsr mkname
        php
        jsr _mfs_close
        plp
        bcs :+
        jmp r_nf
:
        lda fs_ok
        bne :+
        jmp r_nf
:
        jsr scan
        bcs @dsk
        lda found
        bne :+
        jmp r_nf
:
        jsr fsinv
        ldx #LBA
        ldy #FDL
        jsr mov4
        jsr load
        bcs @dsk
        lda fdi
        jsr entp
        lda #$E5
        ldy #0
        sta (ptr1),y
        lda #1
        sta c_dirty
        jsr freech
        bcs @dsk
        jsr flush
        bcs @dsk
        jsr scan
        bcs @dsk
        jmp r_ok
@dsk:   jmp r_dsk

; uint8_t mfs_create(const char *name, uint16_t size)
_mfs_create:
        sta csz
        stx csz+1
        lda #0
        sta isdir
        jsr popax
crt:    jsr mkname
        php
        jsr _mfs_close
        plp
        bcs @v
        jmp r_nf
@v:     lda fs_ok
        bne @m
        jmp r_nofs
@m:     jsr scan
        bcc :+
        jmp @dsk
:
        lda found                   ; ya hay un archivo o una carpeta asi
        ora dfnd
        beq @nx
        jmp r_ex
@nx:    ldx #FST                    ; nada que deshacer si falla
        jsr clr4
        jsr fsinv
        lda frf
        bne @sp
        lda cmode                   ; carpeta llena: añadirle un cluster
        bne :+
        jmp r_full                  ; (el raiz de FAT16 no crece)
:
        ldx #DLAST
        jsr valid
        bcc :+
        jmp r_full
:
        ldx #PCL
        ldy #DLAST
        jsr mov4
        jsr alloc
        bcc :+
        jmp @aerr
:
        ldy #PCL
        jsr zclus
        bcc :+
        jmp @dsk
:
        ldy #PCL                    ; la entrada libre: al principio
        jsr c2l
        ldx #FRL
        ldy #LBA
        jsr mov4
        lda #0
        sta fri
@sp:    ldx #FST
        jsr clr4
        ldx #PCL
        jsr clr4
        lda spc                     ; carpeta: un cluster
        ldx isdir
        bne @ns
        clc                         ; sectores = (size + 511) / 512
        lda csz
        adc #$FF
        lda csz+1
        adc #1
        ror a
@ns:    sta nsec
        bne :+                      ; tamaño 0: sin clusters
        jmp @dir
:
        lda spc                     ; clusters = (sectores + spc - 1) / spc
        clc
        sbc #0
        clc
        adc nsec
        ldy shift
        beq @n
@d:     lsr a
        dey
        bne @d
@n:     sta ncl
@al:    jsr alloc
        bcs @aerr
        dec ncl
        bne @al
        jsr flush                   ; llenar de ceros los sectores del archivo
        bcs @dsk
        jsr inval
        jsr zft
        ldx #FCL
        ldy #FST
        jsr mov4
@zc:    ldy #FCL
        jsr c2l
        lda spc
        sta zcnt
@zs:    jsr zw
        bcs @dsk
        dec nsec
        beq @dir
        dec zcnt
        bne @zs
        ldx #CL
        ldy #FCL
        jsr mov4
        jsr fat_get
        bcs @dsk
        ldx #FCL
        ldy #NV
        jsr mov4
        jmp @zc
@aerr:  cmp #4                      ; disco lleno: deshacer
        bne @dsk
        jsr freech
        jsr flush
        jmp r_full
@dsk:   jmp r_dsk
@dir:   ldx #LBA                    ; entrada del directorio
        ldy #FRL
        jsr mov4
        jsr load
        bcc :+
        jmp @dsk
:
        lda fri
        jsr entp
        lda #0
        ldy #31
@z:     sta (ptr1),y
        dey
        bpl @z
        ldy #10
@nm:    lda nm,y
        sta (ptr1),y
        dey
        bpl @nm
        ldy #11
        lda #$20                    ; archivo
        ldx isdir
        beq :+
        lda #$10                    ; carpeta
:
        sta (ptr1),y
        iny
        lda ncase
        sta (ptr1),y
        ldx #2
@dt:    ldy dofs,x
        lda #<DATE
        sta (ptr1),y
        iny
        lda #>DATE
        sta (ptr1),y
        dex
        bpl @dt
        ldy #26
        lda V+FST
        sta (ptr1),y
        iny
        lda V+FST+1
        sta (ptr1),y
        ldy #20
        lda V+FST+2
        sta (ptr1),y
        iny
        lda V+FST+3
        sta (ptr1),y
        ldy #28
        lda csz
        sta (ptr1),y
        iny
        lda csz+1
        sta (ptr1),y
        lda #1
        sta c_dirty
        jsr flush
        bcs @dk
        lda isdir
        beq @scn
        jsr dots                    ; carpeta: entradas . y ..
        bcs @dk
        jsr scan
        bcs @dk
        jmp r_ok
@scn:   jsr scan                    ; rehace la tabla y vuelve a buscarlo
        bcs @dk
        lda found
        beq @dk
        jmp opened
@dk:    jmp r_dsk

; dots: escribe "." (FST) y ".." (CWD) al principio de la carpeta nueva FST,
; que ya esta a cero
dots:   ldy #FST
        jsr c2l
        jsr load
        bcs @r
        ldx #10
        lda #' '
@sp:    sta _secbuf,x
        sta _secbuf+32,x
        dex
        bpl @sp
        lda #'.'
        sta _secbuf
        sta _secbuf+32
        sta _secbuf+33
        lda #$10
        sta _secbuf+11
        sta _secbuf+43
        ldx #2
@dt:    ldy dofs,x
        lda #<DATE
        sta _secbuf,y
        sta _secbuf+32,y
        lda #>DATE
        sta _secbuf+1,y
        sta _secbuf+33,y
        dex
        bpl @dt
        ldx #1
@cl:    lda V+FST,x
        sta _secbuf+26,x
        lda V+FST+2,x
        sta _secbuf+20,x
        lda V+CWD,x
        sta _secbuf+58,x
        lda V+CWD+2,x
        sta _secbuf+52,x
        dex
        bpl @cl
        lda #1
        sta c_dirty
        jmp flush
@r:     rts

; alloc: reserva un cluster libre (buscando desde HINT), lo marca como fin
; de cadena y lo enlaza detras de PCL (si PCL = 0 es el primero: FST).
; PCL = el cluster nuevo. C = 1 si error: A = 1 (disco) o 4 (lleno).
alloc:  ldx #CL
        ldy #HINT
        jsr mov4
@ff:    jsr fat_get
        bcs @dsk
        lda V+NV
        ora V+NV+1
        ora V+NV+2
        ora V+NV+3
        beq @got
        ldx #CL
        jsr inc4
        ldy #NCLUS
        jsr cmp4
        bcc @w
        jsr clr4                    ; al final vuelve al cluster 2
        lda #2
        sta V+CL
@w:     ldy #HINT
        jsr cmp4
        bne @ff
        lda #4                      ; disco lleno
        sec
        rts
@dsk:   lda #1
        rts
@got:   ldx #HINT
        ldy #CL
        jsr mov4
        jsr seteoc
        jsr fat_set
        bcs @dsk
        lda V+PCL
        ora V+PCL+1
        ora V+PCL+2
        ora V+PCL+3
        bne @lnk
        ldx #FST                    ; primer cluster
        ldy #CL
        jsr mov4
        jmp @nc
@lnk:   ldx #NV                     ; FAT[PCL] = CL
        ldy #CL
        jsr mov4
        ldx #CL
        ldy #PCL
        jsr mov4
        jsr fat_set
        bcs @dsk
        ldx #CL
        ldy #NV
        jsr mov4
@nc:    ldx #PCL
        ldy #CL
        jsr mov4
        clc
        rts

; zclus: llena de ceros el cluster V[Y] (usa la tabla como sector de ceros)
zclus:  jsr c2l
        jsr flush
        bcs @r
        jsr inval
        jsr zft
        lda spc
        sta zcnt
@l:     jsr zw
        bcs @r
        dec zcnt
        bne @l
@r:     rts

dofs:   .byte 16, 18, 24            ; fechas de creacion, acceso y escritura

; uint8_t mfs_list(uint8_t index, mfs_fileinfo_t *info)
_mfs_list:
        sta ptr2
        stx ptr2+1
        jsr popa
        sta ci
        cmp #16
        bcs @nf
        ldx #<FILES
        ldy #>FILES
        jsr rowp
        ldy #0
        lda (ptr1),y
        beq @nf
@c:     lda (ptr1),y
        sta (ptr2),y
        beq @s
        iny
        cpy #11
        bne @c
        lda #0
        sta (ptr2),y
@s:     ldy #14
        lda (ptr1),y
        ldy #12
        sta (ptr2),y
        ldy #15
        lda (ptr1),y
        ldy #13
        sta (ptr2),y
        iny
        lda ci
        sta (ptr2),y
        jmp r_ok
@nf:    jmp r_nf

; uint8_t mfs_seek(uint16_t offset)
_mfs_seek:
        ldy f_open
        beq @nf
        cpx f_size+1
        beq @lo
        bcs @nf
        bcc @ok
@lo:    cmp f_size
        beq @ok
        bcs @nf
@ok:    sta f_pos
        stx f_pos+1
        jsr flush
        jmp r_ok
@nf:    jmp r_nf

; uint16_t mfs_read(void *buf, uint16_t len) / mfs_write / mfs_read_ext
_mfs_read_ext:
        ldy $F0
        sty ubuf
        ldy $F1
        sty ubuf+1
        lda $F2
        ldx $F3
        ldy #0
        beq rw0
_mfs_read:
        ldy #0
        .byte $2C
_mfs_write:
        ldy #$80
        sty dir
        sta len
        stx len+1
        jsr popax
        sta ubuf
        stx ubuf+1
        jmp rw
rw0:    sty dir
        sta len
        stx len+1
rw:     lda #0
        sta tot
        sta tot+1
        lda f_open
        bne :+
        jmp @fin
:
@lp:    lda len
        ora len+1
        bne :+
        jmp @fin
:
        sec                         ; rem = f_size - f_pos
        lda f_size
        sbc f_pos
        sta rem
        lda f_size+1
        sbc f_pos+1
        sta rem+1
        ora rem
        bne :+
        jmp @fin
:
        jsr locate
        bcc :+
        jmp @fin
:
        lda f_pos+1                 ; ch/tmp1 = 512 - (f_pos & 511)
        and #1
        sta tmp1
        sec
        lda #0
        sbc f_pos
        sta ch
        lda #2
        sbc tmp1
        sta tmp1
        ldy #len-ubuf               ; ... min(len, rem), y como mucho 255
        jsr minw
        ldy #rem-ubuf
        jsr minw
        lda tmp1                    ; mas de 255: 255
        beq @c
        lda #$FF
        sta ch
@c:     clc                         ; ptr1 = secbuf + offset, ptr2 = buffer
        lda f_pos
        adc #<_secbuf
        sta ptr1
        lda f_pos+1
        and #1
        adc #>_secbuf
        sta ptr1+1
        lda ubuf
        sta ptr2
        lda ubuf+1
        sta ptr2+1
        ldy #0
        ldx ch
        bit dir
        bmi @wr
@rd:    lda (ptr1),y
        sta (ptr2),y
        iny
        dex
        bne @rd
        beq @adv
@wr:    lda (ptr2),y
        sta (ptr1),y
        iny
        dex
        bne @wr
        lda #1
        sta c_dirty
@adv:   ldx #ubuf-ubuf
        jsr addch
        ldx #f_pos-ubuf
        jsr addch
        ldx #tot-ubuf
        jsr addch
        sec
        lda len
        sbc ch
        sta len
        bcc :+
        jmp @lp
:
        dec len+1
        jmp @lp
@fin:   lda tot
        ldx tot+1
        rts

; minw: ch/tmp1 = min(ch/tmp1, palabra en ubuf+Y)
minw:   lda tmp1
        cmp ubuf+1,y
        bcc @r
        bne @s
        lda ch
        cmp ubuf,y
        bcc @r
@s:     lda ubuf,y
        sta ch
        lda ubuf+1,y
        sta tmp1
@r:     rts

; addch: palabra en ubuf+X += ch
addch:  clc
        lda ubuf,x
        adc ch
        sta ubuf,x
        bcc @r
        inc ubuf+1,x
@r:     rts

; locate: carga en secbuf el sector de f_pos. C = 1 si error.
locate: lda f_pos+1
        lsr a
        sta sif                     ; sector dentro del archivo
        ldy shift
        beq @c
@s:     lsr a
        dey
        bne @s
@c:     sta ci                      ; cluster dentro de la cadena
        cmp fcidx
        bcs @fw
        ldx #FCL                    ; hacia atras: desde el principio
        ldy #FST
        jsr mov4
        lda #0
        sta fcidx
@fw:    lda fcidx
        cmp ci
        beq @here
        ldx #CL
        ldy #FCL
        jsr mov4
        jsr fat_get
        bcs @r
        ldx #NV
        jsr valid
        bcs @r
        ldx #FCL
        ldy #NV
        jsr mov4
        inc fcidx
        jmp @fw
@here:  ldx #FCL
        jsr valid
        bcs @r
        ldy #FCL
        jsr c2l
        ldx spc
        dex
        txa
        and sif
        ldx #LBA
        jsr addA
        jmp load
@r:     rts

; ===========================================================================
; uint8_t fat_ps_load(ps_load_t *p)                         (v3.7.0)
; ===========================================================================
; Copia un archivo de la carpeta actual (o un trozo) a la PSRAM, por el
; puerto de bancos ($C063-$C066). Con tamaños de 32 bits: sirve para
; archivos de mas de 64 KB, que mfs_read no puede leer.
;   p+0  nombre (puntero)
;   p+2  desplazamiento dentro del archivo (32 bits)
;   p+6  bytes a copiar (32 bits; 0 = hasta el final). Al volver: copiados
;   p+10 direccion de la PSRAM (22 bits)
;   p+14 al volver: tamaño del archivo (32 bits)
; Devuelve 0 OK, 1 DISK (cadena de clusters rota o error de la SD),
; 3 NOTFOUND. Un desplazamiento mas alla del final copia 0 bytes (OK): asi
; se pide solo el tamaño. Deja el archivo cerrado y el puntero de la PSRAM
; justo detras del ultimo byte. Usa PCL, NX, SFDL y SFST de V (de create,
; delete, rmdir y mount, que no corren a la vez) y fsz4.
PS_PTR  = $C063
PS_DATA = $C066
POS     = PCL                       ; byte del archivo al principio del sector
BEG     = NX                        ; primer byte a copiar
PEND    = SFDL                      ; ultimo byte a copiar + 1
PTMP    = SFST

_fat_ps_load:
        sta ubuf                    ; ubuf = p (mfs_open no lo toca)
        stx ubuf+1
        jsr psp
        ldy #2                      ; BEG = p+2, PEND = p+6 (len por ahora)
        ldx #0
@cp:    lda (ptr2),y
        sta V+BEG,x
        iny
        iny
        iny
        iny
        lda (ptr2),y
        sta V+PEND,x
        dey
        dey
        dey
        inx
        cpx #4
        bne @cp
        ldy #10                     ; puntero de la PSRAM
        lda (ptr2),y
        sta PS_PTR
        iny
        lda (ptr2),y
        sta PS_PTR+1
        iny
        lda (ptr2),y
        sta PS_PTR+2
        ldy #1                      ; abrir
        lda (ptr2),y
        tax
        dey
        lda (ptr2),y
        jsr _mfs_open
        cmp #0
        beq :+
        rts
:       jsr psp                     ; p+14 = PTMP = tamaño
        ldy #14
        ldx #0
@sz:    lda fsz4,x
        sta V+PTMP,x
        sta (ptr2),y
        iny
        inx
        cpx #4
        bne @sz
        ; PTMP = tamaño - BEG; si BEG >= tamaño no hay nada que copiar
        ldx #PTMP
        ldy #BEG
        jsr sub4
        bcs :+
        jmp @nada
:       lda V+PTMP
        ora V+PTMP+1
        ora V+PTMP+2
        ora V+PTMP+3
        bne :+
        jmp @nada
:
        ; len = 0 o len > disponible: len = disponible
        lda V+PEND
        ora V+PEND+1
        ora V+PEND+2
        ora V+PEND+3
        beq @todo
        ldx #PEND
        ldy #PTMP
        jsr cmp4
        bcc @fin0
@todo:  ldx #PEND
        ldy #PTMP
        jsr mov4
@fin0:  ldx #PEND                   ; PEND = BEG + len
        ldy #BEG
        jsr add4
        ldx #POS
        jsr clr4
@cl:    ldx #POS                    ; terminado antes de pedir otro cluster
        ldy #PEND
        jsr cmp4
        bcc :+
        jmp @ok
:       ldx #FCL                    ; cluster nuevo
        jsr valid
        bcc :+
        jmp @dsk
:
        ldy #FCL
        jsr c2l
        lda #0
        sta sif
@sec:   ldx #POS                    ; POS >= PEND: terminado
        ldy #PEND
        jsr cmp4
        bcs @ok
        ldx #PTMP                   ; PTMP = BEG - POS
        ldy #BEG
        jsr mov4
        ldy #POS
        jsr sub4
        bcc @lee                    ; BEG < POS: el sector entero desde 0
        lda V+PTMP+3
        ora V+PTMP+2
        bne @skip
        lda V+PTMP+1
        cmp #2
        bcs @skip                   ; BEG >= POS + 512: saltar el sector
        jsr copia
        bcs @dsk
        jmp @next
@lee:   ldx #PTMP
        jsr clr4
        jsr copia
        bcs @dsk
@skip:
@next:  lda #2                      ; POS += 512
        sta tmp1
        lda #0
        ldx #POS
        jsr addw
        ldx #LBA
        jsr inc4
        inc sif
        lda sif
        cmp spc
        bne @sec
        ldx #CL                     ; siguiente cluster
        ldy #FCL
        jsr mov4
        jsr fat_get
        bcs @dsk
        ldx #FCL
        ldy #NV
        jsr mov4
        jmp @cl
@nada:  ldx #PEND                   ; 0 bytes
        ldy #BEG
        jsr mov4
@ok:    ldx #PEND                   ; p+6 = PEND - BEG
        ldy #BEG
        jsr sub4
        jsr psp
        ldy #6
        ldx #0
@ln:    lda V+PEND,x
        sta (ptr2),y
        iny
        inx
        cpx #4
        bne @ln
        jsr _mfs_close
        jmp r_ok
@dsk:   jsr _mfs_close
        jmp r_dsk

; ptr2 = p
psp:    lda ubuf
        sta ptr2
        lda ubuf+1
        sta ptr2+1
        rts

; copia: carga el sector LBA y pasa a la PSRAM sus bytes desde PTMP (0-511)
; hasta min(512, PEND - POS). C = 1 si hay error. Conserva LBA.
copia:  jsr load                    ; (flush conserva LBA)
        bcs @r
        ldx #NV                     ; NV = PEND - POS, como mucho 512
        ldy #PEND
        jsr mov4
        ldy #POS
        jsr sub4
        lda V+NV+3
        ora V+NV+2
        bne @512
        lda V+NV+1
        cmp #2
        bcc @n
@512:   lda #0
        sta V+NV
        lda #2
        sta V+NV+1
@n:     sec                         ; tmp1/tmp2 = fin - inicio (1-512)
        lda V+NV
        sbc V+PTMP
        sta tmp1
        lda V+NV+1
        sbc V+PTMP+1
        sta tmp2
        clc                         ; ptr1 = secbuf + inicio
        lda #<_secbuf
        adc V+PTMP
        sta ptr1
        lda #>_secbuf
        adc V+PTMP+1
        sta ptr1+1
        ldy #0
        ldx tmp1
        beq @c0
        inc tmp2                    ; resto != 0: una vuelta mas de X
@c0:    lda tmp2
        beq @ok
@c:     lda (ptr1),y
        sta PS_DATA
        iny
        bne @x
        inc ptr1+1
@x:     dex
        bne @c
        dec tmp2
        bne @c
@ok:    clc
@r:     rts

; ===========================================================================
; uint8_t mfs_format(void)
; ===========================================================================
_mfs_format:
        jsr _mfs_close
        jsr probe
        cmp #1
        bne :+
        jmp @ret
:
        cmp #0
        beq @q
        jsr zsb                     ; sin FAT: MBR + FAT16 de 8 MB
        ldx #15
@pt:    lda ptbl,x
        sta _secbuf+$1BE,x
        dex
        bpl @pt
        ldx #LBA
        jsr clr4
        jsr wsig
        bcc :+
        jmp @dsk
:
        jsr zsb
        ldx #bpbend-bpbt-1
@bp:    lda bpbt,x
        sta _secbuf,x
        dex
        bpl @bp
        lda #>2048
        sta V+LBA+1
        jsr wsig
        bcs @dsk
        jsr probe
        cmp #0
        bne @ret
@q:     jsr zft                     ; borra las FAT (y el raiz de FAT16)
        ldx #LBA
        ldy #FATL
        jsr mov4
@zf:    ldx #LBA
        ldy #DATA
        jsr cmp4
        beq @zr
        jsr zw
        bcs @dsk
        jmp @zf
@zr:    lda ftype
        beq @fe
        ldy #ROOT                   ; FAT32: el cluster del raiz
        jsr c2l
        lda spc
        sta zcnt
@zz:    jsr zw
        bcs @dsk
        dec zcnt
        bne @zz
@fe:    jsr inval
        ldx #CL                     ; FAT[0] = $FFF8, FAT[1] = fin
        jsr clr4
        jsr seteoc
        lda #$F8
        sta V+NV
        jsr fat_set
        bcs @dsk
        inc V+CL
        jsr seteoc
        jsr fat_set
        bcs @dsk
        lda ftype
        beq @fs
        ldx #CL                     ; FAT32: el raiz ocupa un cluster
        ldy #ROOT
        jsr mov4
        jsr fat_set
        bcs @dsk
@fs:    jsr fsinv
        jsr flush
        bcs @dsk
        jsr cdroot                  ; las carpetas ya no existen
        jmp _mfs_mount
@dsk:   lda #1
@ret:   ldx #0
        rts

; zsb: secbuf a cero (y sin sector valido)
zsb:    jsr inval
        lda #0
        tay
@l:     sta _secbuf,y
        sta _secbuf+256,y
        iny
        bne @l
        rts

; wsig: firma $55AA y escribe secbuf en LBA
wsig:   lda #$55
        sta _secbuf+$1FE
        lda #$AA
        sta _secbuf+$1FF
        jmp wr

; Particion 1 del MBR: FAT16, sectores 2048 a 2048+16383
ptbl:   .byte $00, $FE, $FF, $FF, $06, $FE, $FF, $FF
        .dword 2048, 16384

; Sector de arranque: 8 MB, 2 sectores por cluster, 2 FAT de 32 sectores,
; 512 entradas en el raiz -> 8143 clusters (FAT16)
bpbt:   .byte $EB, $3C, $90, "MSWIN4.1"
        .word 512                   ; bytes por sector
        .byte 2                     ; sectores por cluster
        .word 1                     ; reservados
        .byte 2                     ; FAT
        .word 512                   ; entradas del raiz
        .word 16384                 ; sectores
        .byte $F8                   ; medio
        .word 32                    ; sectores por FAT
        .word 63, 255               ; sectores por pista, cabezas
        .dword 2048                 ; sectores ocultos
        .dword 0                    ; sectores (32 bits)
        .byte $80, 0, $29           ; unidad, reservado, firma
        .byte "6502"                ; numero de serie
        .byte "NO NAME    FAT16   "
bpbend:
