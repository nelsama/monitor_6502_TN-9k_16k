; ============================================================================
; video.s - Rutinas del core de video para la ROM API (tabla en vctable.s)
; ============================================================================
; Adaptado de videocore-6502-cc65. CONVENCION: el ultimo parametro llega en A
; (o A/X) y los anteriores en $F0.. , en el orden en que estan en la pila de
; cc65 (el mas cercano al ultimo, primero; los de 16 bits, byte bajo primero).
; No usan la pila de cc65: la del programa y la del monitor son distintas.
;
; Temporales: ptr1-ptr4 y tmp1-tmp2 del monitor ($16-$1F). NO usar tmp3/tmp4:
; estan en $20/$21, que es pagina cero de los programas.
; ============================================================================

        .importzp ptr1, ptr2, ptr3, ptr4, tmp1, tmp2

VID_BASE        = $D800
VID_ADDR_LO     = VID_BASE + $00
VID_ADDR_HI     = VID_BASE + $01
VID_DATA        = VID_BASE + $02
VID_STATUS      = VID_BASE + $03
VID_SCROLL_X_LO = VID_BASE + $04
VID_SCROLL_X_HI = VID_BASE + $05
VID_SCROLL_Y_LO = VID_BASE + $06
VID_SCROLL_Y_HI = VID_BASE + $07
VID_RASTER_L0   = VID_BASE + $09
VID_BAND2_X_LO  = VID_BASE + $0A
VID_BAND2_X_HI  = VID_BASE + $0B
VID_BAND2_Y_LO  = VID_BASE + $0C
VID_BAND2_Y_HI  = VID_BASE + $0D
VID_RASTER_L1   = VID_BASE + $0E
VID_PAL_PTR     = VID_BASE + $13
VID_PAL_LO      = VID_BASE + $14
VID_PAL_HI      = VID_BASE + $15
VID_SETUP       = VID_BASE + $16
VID_SETUP_ST    = VID_BASE + $17
VID_FONT_COLOR  = VID_BASE + $18
VID_LS_CTRL     = VID_BASE + $19        ; tabla de scroll por linea: control
VID_LS_LINE     = VID_BASE + $1A        ;   linea a escribir (avanza sola)
VID_LS_LO       = VID_BASE + $1B        ;   valor bits 7:0
VID_LS_HI       = VID_BASE + $1C        ;   bits 2:0 + bit 7 (tabla Y): escribe
VID_OAM_COMMIT  = VID_BASE + $1D        ; copiar la OAM sombra a la OAM en el proximo VBLANK
VID_OAM_SHADOW  = $D900                 ; OAM sombra: 160 bytes de lectura y escritura ($D900-$D99F)

AREA_TILEMAP    = $00
AREA_ATTR       = $40
AREA_PAT_BG0    = $80
AREA_PAT_BG1    = $A0
AREA_PAT_BG0_B1 = $90                   ; patrones de fondo, banco 1 (tiles 256-511)
AREA_PAT_BG1_B1 = $B0
AREA_OAM       = $C0
AREA_PAT_SPR0   = $C8
AREA_PAT_SPR1   = $E8

VC_SPR_XBIT8    = $04
VC_SPR_DISABLED = 248
ST_SOLID        = $20
ST_READY        = $10
SCREEN_COLS     = 40
SCREEN_ROWS     = 30

; contrato de oam_write
VC_SPRIDX = tmp1        ; sprite
VC_FIELD  = tmp2        ; campo (oam_write lo incrementa)
; contrato de vc_cellwr
VC_ROW    = tmp2
VC_COL    = ptr4

; BIT abs: salta los 2 bytes siguientes
.macro SKIP2
        .byte $2C
.endmacro

        .segment "CODE"

; void vc_set_band2_scroll(uint16_t x, uint16_t y) / vc_set_band3_scroll
;   Los registros de la banda 3 estan 5 bytes despues de los de la banda 2.
        .export _vc_set_band2_scroll, _vc_set_band3_scroll
_vc_set_band3_scroll:
        ldy #5
        SKIP2
_vc_set_band2_scroll:
        ldy #0
        sty tmp1
        pha
        txa
        pha
        lda $F0
        ldx $F1
        ldy tmp1
        sta VID_BAND2_X_LO,y
        txa
        and #$07
        sta VID_BAND2_X_HI,y
        pla
        and #$07
        sta VID_BAND2_Y_HI,y
        pla
        sta VID_BAND2_Y_LO,y
        rts

; void vc_set_bgcolor(uint16_t rgb444)   BG_COLOR = entrada 15
        .export _vc_set_bgcolor
_vc_set_bgcolor:
        ldy #15
        sty VID_PAL_PTR
        sta VID_PAL_LO
        stx VID_PAL_HI
        rts

; void vc_blit_screen(const uint8_t *src)   copia 40x30 bytes al tilemap
        .export _vc_blit_screen
_vc_blit_screen:
        sta ptr2
        stx ptr2+1
        ldx #0                  ; area tilemap
        stx VC_COL
        stx VC_ROW
        ldy #0
@loop:  lda (ptr2),y
        jsr vc_cellwr
        iny
        bne @nc
        inc ptr2+1
@nc:    jsr vc_cellnext
        lda VC_ROW
        cmp #SCREEN_ROWS
        bne @loop
        rts

; uint8_t vc_box_contains(const vc_box_t *b, uint16_t px, uint16_t py)
        .export _vc_box_contains
_vc_box_contains:
        sta ptr3                ; py (contiguo a ptr2)
        stx ptr3+1
        lda $F0
        ldx $F1
        sta ptr2                ; px
        stx ptr2+1
        lda $F2
        ldx $F3
        sta ptr1
        stx ptr1+1
        ldx #0                  ; eje: 0 = x, 2 = y
        ldy #0
@eje:   lda ptr2,x
        cmp (ptr1),y
        iny
        lda ptr2+1,x
        sbc (ptr1),y
        bcc @no                 ; p < pos
        dey
        lda (ptr1),y            ; tmp1:tmp2 = pos + tam
        iny
        iny
        iny
        iny
        clc
        adc (ptr1),y
        sta tmp1
        dey
        dey
        dey
        lda (ptr1),y
        iny
        iny
        iny
        iny
        adc (ptr1),y
        sta tmp2
        lda ptr2,x
        cmp tmp1
        lda ptr2+1,x
        sbc tmp2
        bcs @no                 ; p >= pos + tam
        dey                     ; Y: 5 -> 2
        dey
        dey
        inx
        inx
        cpx #4
        bne @eje
        lda #1
        SKIP2
@no:    lda #0
        ldx #0
        rts

; void vc_box_from_sprite(vc_box_t *box, uint16_t x, uint16_t y, uint8_t size)
        .export _vc_box_from_sprite
_vc_box_from_sprite:
        sta tmp1
        lda $F0
        ldx $F1
        sta ptr3                ; y (contiguo a ptr2)
        stx ptr3+1
        lda $F2
        ldx $F3
        sta ptr2                ; x
        stx ptr2+1
        lda $F4
        ldx $F5
        sta ptr1
        stx ptr1+1
        ldy #3
@pos:   lda ptr2,y
        sta (ptr1),y
        dey
        bpl @pos
        ldy #4
@tam:   lda tmp1
        sta (ptr1),y
        iny
        lda #0
        sta (ptr1),y
        iny
        cpy #8
        bne @tam
        rts

; uint8_t vc_box_overlap(const vc_box_t *a, const vc_box_t *b)
;   AABB de 16 bits sin signo. Solapan si en ningun eje P.pos >= Q.pos + Q.tam,
;   probado con (P,Q) = (a,b) y (b,a).
        .export _vc_box_overlap
_vc_box_overlap:
        sta ptr2
        stx ptr2+1
        lda $F0
        ldx $F1
        sta ptr1
        stx ptr1+1
        jsr lado
        bcs @no
        ldx #1                  ; intercambiar ptr1 y ptr2
@swap:  lda ptr1,x
        ldy ptr2,x
        sta ptr2,x
        sty ptr1,x
        dex
        bpl @swap
        jsr lado
@no:    lda #0
        tax
        bcs @fin
        lda #1
@fin:   rts

; lado: C=1 si en algun eje ptr1->pos >= ptr2->pos + ptr2->tam
lado:   ldy #0
        jsr eje
        bcs salir
        ldy #2
eje:    lda (ptr2),y            ; tmp1:tmp2 = pos + tam
        iny
        iny
        iny
        iny
        clc
        adc (ptr2),y
        sta tmp1
        dey
        dey
        dey
        lda (ptr2),y
        iny
        iny
        iny
        iny
        adc (ptr2),y
        sta tmp2
        tya
        sec
        sbc #5
        tay
        lda (ptr1),y
        cmp tmp1
        iny
        lda (ptr1),y
        sbc tmp2
salir:  rts

; uint16_t vc_cell(uint8_t col, uint8_t row) = row*64 + col
        .export _vc_cell
_vc_cell:
        sta ptr1+1
        lda #0
        lsr ptr1+1
        ror a
        lsr ptr1+1
        ror a                   ; A = (row & 3) << 6 ; ptr1+1 = row >> 2 ; C = 0
        sta ptr1
        lda $F0
        clc
        adc ptr1
        ldx ptr1+1
        bcc @ok
        inx
@ok:    rts

; void vc_set_cell_attr(uint8_t col, uint8_t row, uint8_t paleta, uint8_t flags)
;   atributo = (flags & $F8) | (paleta & $07)
;   flags = VC_ATTR_* (PRIO, FLIP_Y, FLIP_X, SOLID y BANK1 = bits 7:3)
        .export _vc_set_cell_attr
_vc_set_cell_attr:
        and #$F8
        sta tmp1
        lda $F0
        and #$07
        ora tmp1
        ldy $F1
        sty VC_ROW
        ldy $F2
        sty VC_COL
        ldx #AREA_ATTR
        jmp vc_cellwr

; vc_cellnext: avanza (VC_COL, VC_ROW) a la celda visible siguiente.
vc_cellnext:
        inc VC_COL
        lda VC_COL
        cmp #SCREEN_COLS
        bcc @ok
        lda #0
        sta VC_COL
        inc VC_ROW
@ok:    rts

; void vc_clear_attr(void)
        .export _vc_clear_attr
_vc_clear_attr:
        lda #0
        ldx #AREA_ATTR
        ldy #8
        jmp vc_fill

; void vc_clear_bg_patterns(void)   OJO: borra la fuente ($20-$7F)
;   Borra los dos bancos (512 tiles). El plano 0 solo carga el temporal del
;   core (0); el plano 1 graba la palabra. Con un bitstream de un solo banco,
;   las areas $90/$B0 caen sobre $80/$A0 y solo vuelven a escribir ceros.
        .export _vc_clear_bg_patterns
_vc_clear_bg_patterns:
        lda #0                  ; vc_fill conserva A
        ldx #AREA_PAT_BG0
        ldy #8
        jsr vc_fill
        ldx #AREA_PAT_BG1
        ldy #8
        jsr vc_fill
        ldx #AREA_PAT_BG0_B1    ; banco 1 (tiles 256-511)
        ldy #8
        jsr vc_fill
        ldx #AREA_PAT_BG1_B1
        ldy #8
        jmp vc_fill

; void vc_clear_oam(void)   Y = 248 y COLL = 0 en los 48 sprites (v3.8.0;
;   con el core de 32 sprites las direcciones 160-239 no hacen nada)
        .export _vc_clear_oam
_vc_clear_oam:
        lda #AREA_OAM
        sta VID_ADDR_HI
        ldx #0
@loop:  inx
        stx VID_ADDR_LO         ; Y
        lda #VC_SPR_DISABLED
        sta VID_DATA
        inx
        inx
        inx
        stx VID_ADDR_LO         ; COLL
        lda #0
        sta VID_DATA
        inx
        cpx #240
        bne @loop
        rts

; void vc_clear_spr_patterns(void)   2048 palabras por plano (256 patrones)
;   Con un bitstream antiguo de 64 o 128 patrones, las paginas de mas se
;   pliegan sobre las primeras y solo vuelven a escribir ceros.
        .export _vc_clear_spr_patterns
_vc_clear_spr_patterns:
        lda #0                  ; vc_fill conserva A
        ldx #AREA_PAT_SPR0
        ldy #8
        jsr vc_fill
        ldx #AREA_PAT_SPR1
        ldy #8
        jmp vc_fill

; void vc_clear_vram(void)
;   Setup por hardware ($D816): limpia tilemap, atributos, patrones de fondo 0-7
;   y de sprite 0-2, y re-expande la fuente. El setup NO toca el OAM: se apaga
;   aparte. Espera a BUSY=0 porque mientras tanto el core ignora las escrituras.
        .export _vc_clear_vram
_vc_clear_vram:
        lda #1
        sta VID_SETUP
        jsr _vc_wait_setup
        jmp _vc_clear_oam

; void vc_copy_tilemap(const uint8_t *src) / vc_copy_attr(const uint8_t *src)
        .export _vc_copy_tilemap, _vc_copy_attr
_vc_copy_attr:
        ldy #AREA_ATTR
        SKIP2
_vc_copy_tilemap:
        ldy #AREA_TILEMAP
        sta ptr1
        stx ptr1+1
        tya
        tax
        ldy #8
        sty tmp1
        ldy #0
@page:  stx VID_ADDR_HI
@loop:  sty VID_ADDR_LO
        lda (ptr1),y
        sta VID_DATA
        iny
        bne @loop
        inc ptr1+1
        inx
        dec tmp1
        bne @page
        rts

; vc_fill: A = valor, X = area|pagina inicial, Y = paginas de 256 bytes
vc_fill:
        sty tmp1
        ldy #0
@page:  stx VID_ADDR_HI
@loop:  sty VID_ADDR_LO
        sta VID_DATA
        iny
        bne @loop
        inx
        dec tmp1
        bne @page
        rts

; void vc_fill_tilemap(uint8_t tile)
        .export _vc_fill_tilemap
_vc_fill_tilemap:
        ldx #AREA_TILEMAP
        ldy #8
        jmp vc_fill

; void vc_set_font_color(uint8_t color)   se aplica en el siguiente SETUP
        .export _vc_set_font_color
_vc_set_font_color:
        and #$03
        sta VID_FONT_COLOR
        rts

; void vc_free_cell(uint8_t col, uint8_t row)   tile 0 y atributo 0
        .export _vc_free_cell
_vc_free_cell:
        sta VC_ROW
        lda $F0
        sta VC_COL
        lda #0
        tax
        jsr vc_cellwr           ; tilemap
        ldx #AREA_ATTR
        jmp vc_cellwr

; void vc_load_bg_pattern(uint8_t tile, const uint8_t *plan0, const uint8_t *plan1)
; void vc_load_spr_pattern(uint8_t spr, const uint8_t *plan0, const uint8_t *plan1)
; void vc_load_bg_pattern_bank(uint8_t banco, uint8_t tile,
;                              const uint8_t *plan0, const uint8_t *plan1)
;   spr = 0-255 (core de 256 patrones; los 3 bits altos del indice van en los
;   bits 2:0 de $D801). banco 0 = tiles 0-255 (area $80/$A0), 1 = tiles
;   256-511 ($90/$B0); vc_load_bg_pattern() es el banco 0.
        .export _vc_load_bg_pattern, _vc_load_spr_pattern, _vc_load_bg_pattern_bank
_vc_load_bg_pattern_bank:
        pha
        lda $F3                 ; banco
        jsr vc_bank_a
        pla
        jmp lbp_y
_vc_load_spr_pattern:
        ldy #AREA_PAT_SPR0 >> 3
        SKIP2
_vc_load_bg_pattern:
        ldy #AREA_PAT_BG0 >> 3
lbp_y:  sty tmp1
        sta ptr2                ; plano 1
        stx ptr2+1
        lda $F0
        ldx $F1
        sta ptr1                ; plano 0
        stx ptr1+1
        lda $F2                ; indice
        ldy tmp1
; vc_patwr: A = indice, Y = area>>3, ptr1/ptr2 = planos. Destruye tmp1.
;   El indice (0-255) * 8 ocupa 11 bits: los 3 altos van a $D801 bits 2:0.
;   area|dir_alta = (area>>3):indice << 3 ; dir_baja = indice << 3 (0 en 2:0)
vc_patwr:
        sty tmp1
        ldy #3
@shl:   asl a
        rol tmp1
        dey
        bne @shl                ; al salir Y = 0
        tax
@loop:  stx VID_ADDR_LO
        lda tmp1
        sta VID_ADDR_HI
        lda (ptr1),y
        sta VID_DATA
        lda tmp1
        ora #$20                ; plano 1
        sta VID_ADDR_HI
        lda (ptr2),y
        sta VID_DATA
        inx
        iny
        cpy #8
        bne @loop
        rts

; void vc_load_tiles(uint8_t tile_base, uint8_t count,
;                    const uint8_t *pat0, const uint8_t *pat1)
; void vc_load_tiles_bank(uint8_t banco, uint8_t tile_base, uint8_t count,
;                         const uint8_t *pat0, const uint8_t *pat1)
;   banco 0 = tiles 0-255, banco 1 = tiles 256-511. vc_load_tiles() = banco 0.
;   No cruza de banco: tile_base + count debe ser <= 256.
        .export _vc_load_tiles, _vc_load_tiles_bank
_vc_load_tiles_bank:
        pha
        lda $F4                 ; banco
        jsr vc_bank_a
        pla
        jmp lt_y
_vc_load_tiles:
        ldy #AREA_PAT_BG0 >> 3
lt_y:   sty ptr3                ; area>>3 del banco
        sta ptr2
        stx ptr2+1
        lda $F0
        ldx $F1
        sta ptr1
        stx ptr1+1
        lda $F2
        sta tmp2                ; count
        lda $F3
        sta ptr4                ; tile
        lda tmp2
        beq @fin
@loop:  lda ptr4
        ldy ptr3
        jsr vc_patwr
        ldx #2                  ; ptr2 y luego ptr1 += 8 (son contiguos)
@add:   lda ptr1,x
        clc
        adc #8
        sta ptr1,x
        bcc @nc
        inc ptr1+1,x
@nc:    dex
        dex
        bpl @add
        inc ptr4
        dec tmp2
        bne @loop
@fin:   rts

; vc_bank_a: A = banco (bit 0) -> Y = area>>3 de sus patrones de fondo.
;   Conserva X.
vc_bank_a:
        ldy #AREA_PAT_BG0 >> 3
        lsr a
        bcc @b0
        ldy #AREA_PAT_BG0_B1 >> 3
@b0:    rts

; void vc_oam_put(uint8_t spr, uint8_t field, uint8_t data)
;
; oam_write: escribe A en el campo VC_FIELD del sprite VC_SPRIDX e incrementa
;   VC_FIELD. Destruye A.
        .export _vc_oam_put
_vc_oam_put:
        pha
        lda $F0
        sta VC_FIELD
        lda $F1
        sta VC_SPRIDX
        pla
oam_write:
        pha
        lda VC_SPRIDX
        asl a
        asl a
        clc
        adc VC_SPRIDX           ; *5
        clc
        adc VC_FIELD
        sta VID_ADDR_LO
        lda #AREA_OAM
        sta VID_ADDR_HI
        pla
        sta VID_DATA
        inc VC_FIELD
        rts

; void vc_pal_load(uint8_t entrada, const uint16_t *colores, uint8_t count)
        .export _vc_pal_load
_vc_pal_load:
        sta tmp1
        lda $F0
        ldx $F1
        sta ptr1
        stx ptr1+1
        lda $F2
; vc_palcopy: A = entrada, ptr1 = colores, tmp1 = cuantos
vc_palcopy:
        sta VID_PAL_PTR
        ldy #0
@loop:  lda (ptr1),y
        sta VID_PAL_LO
        iny
        lda (ptr1),y
        sta VID_PAL_HI          ; escribe y PAL_PTR++
        iny
        dec tmp1
        bne @loop
        rts

; void vc_pal_load_bg (uint8_t paleta, const uint16_t *colores4)
; void vc_pal_load_spr(uint8_t paleta, const uint16_t *colores4)
;   paleta 0-7 (las 4-7 van a las entradas 32-63, ver vc_pal_entry).
        .export _vc_pal_load_bg, _vc_pal_load_spr
_vc_pal_load_spr:
        ldy #16
        SKIP2
_vc_pal_load_bg:
        ldy #0
        sty tmp1
        sta ptr1
        stx ptr1+1
        lda $F0                 ; paleta
        jsr vc_pal_entry        ; A = entrada inicial
        ldy #4
        sty tmp1
        jmp vc_palcopy

; void vc_pal_ptr(uint8_t entrada)
        .export _vc_pal_ptr
_vc_pal_ptr:
        sta VID_PAL_PTR
        rts

; void vc_pal_set(uint8_t entrada, uint16_t rgb444)
        .export _vc_pal_set
_vc_pal_set:
        pha
        lda $F0                
        sta VID_PAL_PTR
        pla
        sta VID_PAL_LO
        stx VID_PAL_HI          ; escribe la entrada y PAL_PTR++
        rts

; vc_pal_entry: A = paleta, tmp1 = base (0 fondo / 16 sprite, + color).
;   La paleta vale 0-7, o $08-$0B (forma de FLAGS de sprite: bit 3 = paleta
;   alta), que se trata como 4-7. A = paleta*4 + tmp1, +16 si paleta >= 4.
;   Conserva X e Y. Mapa de PAL_PTR (6 bits, core de 8+8 paletas):
;     0-15 fondo 0-3 | 16-31 sprite 0-3 | 32-47 fondo 4-7 | 48-63 sprite 4-7
vc_pal_entry:
        and #$0F
        cmp #$08
        bcc @norm               ; 0-7: tal cual
        and #$03                ; $08-$0B -> 4-7
        ora #$04
@norm:  asl a
        asl a                   ; paleta*4 (0-28), C = 0
        cmp #16
        bcc @lo
        adc #15                 ; C = 1 -> +16 (paletas 4-7)
@lo:    clc
        adc tmp1
        rts

; void vc_pal_set_bg (uint8_t paleta, uint8_t color, uint16_t rgb444)
; void vc_pal_set_spr(uint8_t paleta, uint8_t color, uint16_t rgb444)
;   paleta 0-7 (las 4-7 van a las entradas 32-63, ver vc_pal_entry).
        .export _vc_pal_set_bg, _vc_pal_set_spr
_vc_pal_set_spr:
        ldy #16
        SKIP2
_vc_pal_set_bg:
        ldy #0
        sty tmp1
        pha
        lda $F0                ; color 
        clc
        adc tmp1
        sta tmp1
        lda $F1                ; paleta
        jsr vc_pal_entry        ; A = entrada (paleta*4 + base + color)
        sta VID_PAL_PTR
        pla
        sta VID_PAL_LO
        stx VID_PAL_HI
        rts

; void vc_put_cell(uint8_t col, uint8_t row, uint8_t tile)
; void vc_put_char(uint8_t col, uint8_t row, char c)      (es lo mismo)
; void vc_put_attr(uint8_t col, uint8_t row, uint8_t attr)
        .export _vc_put_cell, _vc_put_char, _vc_put_attr
_vc_put_attr:
        ldx #AREA_ATTR
        SKIP2
_vc_put_cell:
_vc_put_char:
        ldx #AREA_TILEMAP
        pha
        lda $F0                
        sta VC_ROW
        lda $F1
        sta VC_COL
        pla
; vc_cellwr: escribe A en la celda (VC_COL, VC_ROW) del area X.
;   Conserva A, X, Y. Destruye ptr1.
vc_cellwr:
        pha
        lda VC_ROW
        sta ptr1+1
        lda #0
        lsr ptr1+1
        ror a
        lsr ptr1+1
        ror a                   ; C = 0
        adc VC_COL
        sta VID_ADDR_LO
        txa
        adc ptr1+1
        sta VID_ADDR_HI
        pla
        sta VID_DATA
        rts

; void vc_put_str(uint8_t col, uint8_t row, const char *s)
; void vc_put_str_pal(uint8_t col, uint8_t row, const char *s, uint8_t paleta)
;   Envuelve en la columna 40. vc_put_str no toca los atributos.
        .export _vc_put_str, _vc_put_str_pal
_vc_put_str_pal:
        and #$07                ; paleta de fondo 0-7
        sta tmp1                ; atributo
        ldy $F2
        sty VC_ROW
        ldy $F3
        sty VC_COL
        lda $F0
        ldx $F1
        jmp go
_vc_put_str:
        ldy #$FF
        sty tmp1                ; bit 7 = sin atributo
        ldy $F0
        sty VC_ROW
        ldy $F1
        sty VC_COL
go:     sta ptr2
        stx ptr2+1
@loop:  ldy #0
        lda (ptr2),y
        beq @fin
        ldx #AREA_TILEMAP
        jsr vc_cellwr
        lda tmp1
        bmi @sin
        ldx #AREA_ATTR
        jsr vc_cellwr
@sin:   inc ptr2
        bne @nc
        inc ptr2+1
@nc:    jsr vc_cellnext
        jmp @loop
@fin:   rts

; void vc_set_raster(uint8_t line0, uint8_t line1)
        .export _vc_set_raster
_vc_set_raster:
        pha
        lda $F0
        sta VID_RASTER_L0
        pla
        sta VID_RASTER_L1
        rts

; void vc_set_scroll_x(uint16_t x)
        .export _vc_set_scroll_x
_vc_set_scroll_x:
        sta VID_SCROLL_X_LO
        txa
        and #$07
        sta VID_SCROLL_X_HI
        rts

; void vc_set_scroll_y(uint16_t y)
        .export _vc_set_scroll_y
_vc_set_scroll_y:
        sta VID_SCROLL_Y_LO
        txa
        and #$07
        sta VID_SCROLL_Y_HI
        rts

; uint8_t vc_solid_hit(void)   0 o 1 (no la mascara). 1 frame de latencia.
        .export _vc_solid_hit
_vc_solid_hit:
        lda VID_STATUS
        and #ST_SOLID
        beq @no
        lda #1
@no:    ldx #0
        rts

; void vc_sprite16_set(uint8_t first, uint16_t x, uint8_t y,
;                      uint8_t tile0, uint8_t flags)
;   4 sprites: (x,y) (x+8,y) (x,y+8) (x+8,y+8), tile0..tile0+3, COLL = centro.
        .export _vc_sprite16_set
xlo     = ptr1
xhi     = ptr1+1
sy      = ptr2
stile   = ptr2+1
sflags  = ptr3
xt      = ptr3+1
_vc_sprite16_set:
        and #<(~VC_SPR_XBIT8)   ; el bit 8 de X lo pone la rutina; el bit 3
                                ; (paleta alta, 4-7) se respeta
        sta sflags
        lda $F0
        sta stile
        lda $F1
        sta sy
        lda $F2
        ldx $F3
        sta xlo
        stx xhi
        lda $F4
        sta VC_SPRIDX
        jsr fila
        lda sy
        clc
        adc #8
        sta sy
fila:   lda #0
        jsr cuad
        lda #8
cuad:   clc                     ; A = desplazamiento en X
        adc xlo
        pha
        lda #0
        sta VC_FIELD
        adc xhi                 ; C sigue siendo el acarreo de X
        sta xt
        pla
        jsr oam_write           ; X
        lda sy
        jsr oam_write           ; Y
        lda stile
        inc stile
        jsr oam_write           ; TILE
        lda sflags
        ldx xt
        beq @nb
        ora #VC_SPR_XBIT8
@nb:    jsr oam_write           ; FLAGS
        lda #$24
        jsr oam_write           ; COLL = centro
        inc VC_SPRIDX
        rts

; void vc_sprite_disable(uint8_t spr)
;   Y=248 solo apaga el DIBUJADO: el barrido de colision no filtra por Y. Por
;   eso tambien X=0, FLAGS=0 y COLL=0: el punto cae en la fila 31, columna 0
;   (no la marques como solida).
        .export _vc_sprite_disable
_vc_sprite_disable:
        sta VC_SPRIDX
        lda #0
        sta VC_FIELD
        jsr oam_write           ; X = 0
        lda #VC_SPR_DISABLED
        jsr oam_write           ; Y
        inc VC_FIELD            ; salta TILE
        lda #0
        jsr oam_write           ; FLAGS
        lda #0
        jmp oam_write           ; COLL

; void vc_sprite_move(uint8_t spr, uint16_t x, uint8_t y, uint8_t base_flags)
;   X, Y y FLAGS. El bit 8 de X manda sobre el bit 2 de base_flags.
        .export _vc_sprite_move
_vc_sprite_move:
        and #<(~VC_SPR_XBIT8)
        sta ptr2                ; flags
        lda $F0
        sta ptr2+1              ; y
        lda $F1
        ldx $F2
        sta ptr1                ; x lo
        stx ptr1+1              ; x hi
        lda $F3
        sta VC_SPRIDX
        lda #0
        sta VC_FIELD
        lda ptr1
        jsr oam_write
        lda ptr2+1
        jsr oam_write
        inc VC_FIELD            ; salta TILE
        lda ptr2
        ldx ptr1+1
        beq @wr
        ora #VC_SPR_XBIT8
@wr:    jmp oam_write

; void vc_sprite_set(uint8_t spr, const vc_sprite_t *s)   los 5 campos
        .export _vc_sprite_set
_vc_sprite_set:
        sta ptr1
        stx ptr1+1
        lda $F0
        sta VC_SPRIDX
        ldy #0
        sty VC_FIELD
@loop:  lda (ptr1),y
        jsr oam_write
        ldy VC_FIELD
        cpy #5
        bne @loop
        rts

; uint8_t vc_status(void)
        .export _vc_status
_vc_status:
        lda VID_STATUS
        ldx #0
        rts

; void vc_text_init(void)   espacios en las 40x30 celdas visibles
        .export _vc_text_init
_vc_text_init:
        ldx #0                  ; area tilemap
        stx VC_COL
        stx VC_ROW
@loop:  lda #$20
        jsr vc_cellwr
        jsr vc_cellnext
        lda VC_ROW
        cmp #SCREEN_ROWS
        bne @loop
        rts

; void vc_wait_ready(void)
        .export _vc_wait_ready
_vc_wait_ready:
        lda VID_STATUS
        and #ST_READY
        beq _vc_wait_ready
        rts

; void vc_wait_setup(void)   espera BUSY=0 (bit 0 de $D817)
        .export _vc_wait_setup
_vc_wait_setup:
        lda VID_SETUP_ST
        lsr a
        bcs _vc_wait_setup
        rts

; void vc_wait_vblank(void)   espera a ENTRAR en VBLANK (bit 7 = 1)
        .export _vc_wait_vblank
_vc_wait_vblank:
        bit VID_STATUS
        bpl _vc_wait_vblank
        rts

; void vc_wait_vblank_end(void)   espera a SALIR de VBLANK
        .export _vc_wait_vblank_end
_vc_wait_vblank_end:
        bit VID_STATUS
        bmi _vc_wait_vblank_end
        rts

; void vc_write(uint8_t area_dir_hi, uint16_t addr, uint8_t data)
;   area_dir_hi ya viene formado; de addr solo se usa el byte bajo.
        .export _vc_write
_vc_write:
        pha
        lda $F0
        ldx $F1
        sta VID_ADDR_LO
        lda $F2
        sta VID_ADDR_HI
        pla
        sta VID_DATA
        rts

; ============================================================================
; Tabla de scroll por linea ($D819-$D81C) y OAM sombra ($D900-$D99F, $D81D)
; (tabla de video version 4, monitor v3.5.0)
; ============================================================================

; void vc_line_scroll_enable(uint8_t ejes)   VC_LS_X (1) | VC_LS_Y (2), 0 = apagada
        .export _vc_line_scroll_enable
_vc_line_scroll_enable:
        and #$03
        sta VID_LS_CTRL
        rts

; ls_sel: A = eje (VC_LS_X = 1, VC_LS_Y = 2) -> tmp2 = $80 (tabla Y) o $00 (X)
ls_sel:
        and #$02
        beq @x
        lda #$80
@x:     sta tmp2
        rts

; ls_put: escribe ptr1 (valor, 11 bits) en la entrada actual de la tabla tmp2.
;   No toca Y.
ls_put:
        lda ptr1
        sta VID_LS_LO
        lda ptr1+1
        and #$07
        ora tmp2
        sta VID_LS_HI           ; escribe y LS_LINE++
        rts

; void vc_line_scroll_set(uint8_t eje, uint8_t linea, uint16_t valor)
;   A/X = valor, $F0 = linea, $F1 = eje
        .export _vc_line_scroll_set
_vc_line_scroll_set:
        sta ptr1
        stx ptr1+1
        lda $F0
        sta VID_LS_LINE
        lda $F1
        jsr ls_sel
        jmp ls_put

; void vc_line_scroll_run(uint8_t eje, uint8_t primera, uint8_t cuantas,
;                         uint16_t valor)   (v3.11.0, core Fase 28)
;   El mismo valor en 'cuantas' lineas seguidas (0 = 256, sin pasar de la 255)
;   con UNA escritura: LS_COUNT ($D828) y deja LS_COUNT = 1 al salir.
;   A/X = valor, $F0 = cuantas, $F1 = primera, $F2 = eje
        .export _vc_line_scroll_run
_vc_line_scroll_run:
        sta ptr1
        stx ptr1+1
        lda $F0
        sta VID_BASE + $28      ; LS_COUNT
        lda $F1
        sta VID_LS_LINE
        lda $F2
        jsr ls_sel
        jsr ls_put
        lda #1
        sta VID_BASE + $28      ; LS_COUNT = 1, como lo esperan las demas
        rts

; void vc_line_scroll_fill(uint8_t eje, uint16_t valor)   las 256 entradas
;   A/X = valor, $F0 = eje
        .export _vc_line_scroll_fill
_vc_line_scroll_fill:
        sta ptr1
        stx ptr1+1
        lda $F0
        jsr ls_sel
        lda #0
        sta VID_LS_LINE
        tay                     ; 256 escrituras (LS_LINE satura en 255)
@loop:  jsr ls_put
        dey
        bne @loop
        rts

; void vc_line_scroll_load(uint8_t eje, uint8_t primera, uint8_t cuantas,
;                          const uint16_t *valores)
;   A/X = valores, $F0 = cuantas, $F1 = primera, $F2 = eje
        .export _vc_line_scroll_load
_vc_line_scroll_load:
        sta ptr2
        stx ptr2+1
        lda $F0
        sta tmp1                ; cuantas
        lda $F1
        sta VID_LS_LINE         ; primera
        lda $F2
        jsr ls_sel
        lda tmp1
        beq @fin
        ldy #0
@loop:  lda (ptr2),y
        sta VID_LS_LO
        iny
        lda (ptr2),y
        and #$07
        ora tmp2
        sta VID_LS_HI
        iny
        bne @nc
        inc ptr2+1              ; mas de 128 entradas: siguiente pagina
@nc:    dec tmp1
        bne @loop
@fin:   rts

; void vc_oam_dma(const vc_sprite_t *oam)   A/X = oam
;   Copia los 160 bytes (32 sprites x 5 campos) a la OAM sombra ($D900) y pide
;   la copia a la OAM, que el hardware hace al empezar el proximo VBLANK.
;   Sigue en 160 con el core de 48 sprites: los programas que la llaman pasan
;   un array de 32 (los sprites 32-47 se escriben en $D9A0-$D9EF).
; void vc_oam_commit(void)
;   Solo pide la copia (para quien escribe la sombra directamente).
        .export _vc_oam_dma, _vc_oam_commit
_vc_oam_dma:
        sta ptr1
        stx ptr1+1
        ldy #159
@copia: lda (ptr1),y
        sta VID_OAM_SHADOW,y
        dey
        bne @copia
        lda (ptr1),y            ; Y = 0
        sta VID_OAM_SHADOW
_vc_oam_commit:
        sta VID_OAM_COMMIT      ; cualquier valor: pide la copia
        rts
