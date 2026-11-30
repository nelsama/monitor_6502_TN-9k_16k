; ============================================================================
; sdcard.s - Driver de SD Card por SPI (sustituye a sdcard.c y sdcard_asm.s)
; ============================================================================
; Misma interfaz C que sdcard-spi-6502-cc65 (sdcard.h):
;   uint8_t sd_init(void);
;   uint8_t sd_read_sector (uint32_t sector, uint8_t *buf);
;   uint8_t sd_write_sector(uint32_t sector, const uint8_t *buf);
;   uint8_t sd_is_ready(void);
;   uint8_t sd_get_type(void);              0 = ninguna, 1 = SD, 2 = SDHC
; El sector llega en la pila de cc65 (4 bytes, byte bajo primero) y el
; puntero en A/X. Devuelven el codigo en A, con X = 0.
;
; sd_rd y sd_wr (para fat.s) hacen lo mismo con el sector en sd_lba (4 bytes,
; byte bajo primero) en lugar de la pila.
;
; Mismo protocolo y mismos codigos de error que la version en C. Los limites
; de espera estan multiplicados por 3: cada vuelta es mas rapida que en C y
; asi el tiempo maximo de espera no baja.
;
; Temporales: ptr1 (buffer), ptr2 (contador), ptr3/ptr4 (argumento del
; comando, byte alto primero), tmp1, tmp2.
; ============================================================================

        .export _sd_init, _sd_read_sector, _sd_write_sector
        .export _sd_is_ready, _sd_get_type
        .export sd_rd, sd_wr
        .import incsp4, sd_lba
        .importzp c_sp, ptr1, ptr2, ptr3, ptr4, tmp1, tmp2

SPI_RX_DATA = $C040
SPI_TX_DATA = $C041
SPI_STATUS  = $C042
SPI_SS_MASK = $C044
SPI_CS_EN   = $C045
TRDY        = $20
RRDY        = $40

CMD0   = $40                ; GO_IDLE_STATE
CMD8   = $48                ; SEND_IF_COND
CMD17  = $51                ; READ_SINGLE_BLOCK
CMD24  = $58                ; WRITE_BLOCK
CMD55  = $77                ; APP_CMD
CMD58  = $7A                ; READ_OCR
ACMD41 = $69                ; SD_SEND_OP_COND

ERR_TIMEOUT = $01
ERR_CMD     = $02
ERR_INIT    = $03
ERR_WRITE   = $05

ARG = ptr3                  ; 4 bytes: ptr3, ptr3+1, ptr4, ptr4+1 (alto -> bajo)

        .segment "BSS"
sd_type:  .res 1
sd_ready: .res 1

        .segment "CODE"

; ---------------------------------------------------------------------------
; xfer: envia A y devuelve en A el byte recibido. Conserva X e Y.
; xff:  lo mismo enviando $FF.
; ---------------------------------------------------------------------------
xff:    lda #$FF
xfer:   pha
@tx:    lda SPI_STATUS
        and #TRDY
        beq @tx
        pla
        sta SPI_TX_DATA
@rx:    lda SPI_STATUS
        and #RRDY
        beq @rx
        lda SPI_RX_DATA
        rts

cs_low: lda #$01
        sta SPI_SS_MASK
        sta SPI_CS_EN
        rts

cs_high:
        lda #$00
        sta SPI_CS_EN
        rts

; cs_high y un byte de relleno
cs_end: jsr cs_high
        jmp xff

arg0:   lda #0
        sta ARG
        sta ARG+1
        sta ARG+2
        sta ARG+3
        rts

; ---------------------------------------------------------------------------
; cmd: A = comando, X = CRC, ARG = argumento. Devuelve la respuesta R1 en A
; ($FF si no contesta en 10 bytes).
; ---------------------------------------------------------------------------
cmd:    pha
        jsr xff
        pla
        jsr xfer
        lda ARG
        jsr xfer
        lda ARG+1
        jsr xfer
        lda ARG+2
        jsr xfer
        lda ARG+3
        jsr xfer
        txa
        jsr xfer
        ldx #10
@r:     jsr xff
        cmp #$FF
        bne @ok
        dex
        bne @r
@ok:    rts

; xff N veces (N en X)
xffn:   jsr xff
        dex
        bne xffn
        rts

; ---------------------------------------------------------------------------
; uint8_t sd_init(void)
; ---------------------------------------------------------------------------
_sd_init:
        lda #0
        sta sd_ready
        sta sd_type
        sta SPI_SS_MASK             ; spi_init
        sta SPI_CS_EN
        ldx #10                     ; 80 ciclos de reloj con CS alto
        jsr xffn

        ; CMD0 hasta 10 veces, con ~5 ms entre intentos: recien alimentada (o
        ; si quedo a medias de una operacion) una tarjeta puede no contestar
        ; al primero. El contador va en la pila: una variable nueva moveria
        ; la tabla de archivos de $0254.
        lda #10
        pha
@c0:    jsr cs_low                  ; CMD0
        jsr arg0
        lda #CMD0
        ldx #$95
        jsr cmd
        sta tmp1
        jsr cs_end
        lda tmp1
        cmp #$01
        beq @c0ok
        ldx #13                     ; ~5 ms
@d:     dey
        bne @d
        dex
        bne @d
        ldx #10                     ; y 80 ciclos de reloj con CS alto
        jsr xffn
        tsx
        dec $0101,x
        bne @c0
        pla
        lda #ERR_INIT
        jmp ret
@c0ok:  pla

@cmd8:  jsr cs_low                  ; CMD8: $000001AA
        lda #$01
        sta ARG+2
        lda #$AA
        sta ARG+3
        lda #CMD8
        ldx #$87
        jsr cmd
        ldy #1                      ; SDv1
        cmp #$01
        bne @t
        ldx #4
        jsr xffn
        ldy #2                      ; SDv2 (posible SDHC)
@t:     sty sd_type
        jsr cs_end

        lda #<3000                  ; ACMD41 hasta 3000 veces
        sta ptr2
        lda #>3000
        sta ptr2+1
@acmd:  jsr cs_low
        jsr arg0
        lda #CMD55
        ldx #$65
        jsr cmd
        lda sd_type                 ; HCS solo en SDv2
        cmp #2
        bne @a
        lda #$40
        sta ARG
@a:     lda #ACMD41
        ldx #$FF
        jsr cmd
        sta tmp1
        jsr cs_end
        lda tmp1
        beq @ready
        jsr dec2
        bne @acmd
        lda #ERR_TIMEOUT
        bne ret

@ready: lda sd_type                 ; CMD58: CCS = 0 -> no es SDHC
        cmp #2
        bne @ok
        jsr cs_low
        jsr arg0
        lda #CMD58
        ldx #$FF
        jsr cmd
        cmp #0
        bne @e58
        jsr xff
        sta tmp2                    ; OCR byte alto
        ldx #3
        jsr xffn
        lda tmp2
        and #$40
        bne @e58
        lda #1
        sta sd_type
@e58:   jsr cs_end
@ok:    lda #1
        sta sd_ready
        lda #0
ret:    ldx #0
        rts

; fail: CS alto y devuelve el error de A
fail:   pha
        jsr cs_high
        pla
        jmp ret

; ptr2-- ; Z = 1 al llegar a 0
dec2:   lda ptr2
        bne @l
        dec ptr2+1
@l:     dec ptr2
        lda ptr2
        ora ptr2+1
        rts

; ---------------------------------------------------------------------------
; sector: guarda el buffer (A/X) en ptr1, saca el sector de la pila de cc65
; y lo deja en ARG (byte alto primero), en bytes si la tarjeta no es SDHC.
; ---------------------------------------------------------------------------
sector: sta ptr1
        stx ptr1+1
        ldy #0
        lda (c_sp),y
        sta ARG+3
        iny
        lda (c_sp),y
        sta ARG+2
        iny
        lda (c_sp),y
        sta ARG+1
        iny
        lda (c_sp),y
        sta ARG
        jsr incsp4
        jmp shft

; lbarg: lo mismo con el sector en sd_lba
lbarg:  sta ptr1
        stx ptr1+1
        ldx #3
        ldy #0
@c:     lda sd_lba,x
        sta ARG,y
        iny
        dex
        bpl @c
shft:   lda sd_type
        cmp #2
        beq fin
        ldx #9                      ; SDSC: direccion en bytes (x512)
@sh:    asl ARG+3
        rol ARG+2
        rol ARG+1
        rol ARG
        dex
        bne @sh
fin:    rts

; ---------------------------------------------------------------------------
; uint8_t sd_read_sector(uint32_t sector, uint8_t *buf)
; ---------------------------------------------------------------------------
_sd_read_sector:
        jsr sector
        jmp rdgo
sd_rd:  jsr lbarg
rdgo:   jsr cs_low
        lda #CMD17
        ldx #$FF
        jsr cmd
        cmp #0
        beq @tok
        lda #ERR_CMD
        jmp fail

@tok:   lda #<15000                 ; token $FE
        sta ptr2
        lda #>15000
        sta ptr2+1
@w:     jsr xff
        cmp #$FE
        beq @data
        jsr dec2
        bne @w
        lda #ERR_TIMEOUT
        jmp fail

@data:  ldx #2                      ; 512 bytes
        ldy #0
@b:     jsr xff
        sta (ptr1),y
        iny
        bne @b
        inc ptr1+1
        dex
        bne @b
        ldx #2                      ; CRC
        jsr xffn
done:   jsr cs_end
        lda #0
        jmp ret

; ---------------------------------------------------------------------------
; uint8_t sd_write_sector(uint32_t sector, const uint8_t *buf)
; ---------------------------------------------------------------------------
_sd_write_sector:
        jsr sector
        jmp wrgo
sd_wr:  jsr lbarg
wrgo:   jsr cs_low
        lda #CMD24
        ldx #$FF
        jsr cmd
        cmp #0
        beq @go
        lda #ERR_CMD
        jmp fail

@go:    jsr xff                     ; byte de relleno
        lda #$FE                    ; token
        jsr xfer
        ldx #2                      ; 512 bytes
        ldy #0
@b:     lda (ptr1),y
        jsr xfer
        iny
        bne @b
        inc ptr1+1
        dex
        bne @b
        ldx #2                      ; CRC
        jsr xffn
        jsr xff                     ; respuesta: xxx00101 = aceptado
        and #$1F
        cmp #$05
        beq @busy
        lda #ERR_WRITE
        jmp fail

@busy:  lda #<30000                 ; esperar fin de la escritura (busy = $00)
        sta ptr2
        lda #>30000
        sta ptr2+1
@w:     jsr xff
        cmp #0
        bne done
        jsr dec2
        bne @w
        beq done

; ---------------------------------------------------------------------------
_sd_is_ready:
        lda sd_ready
        ldx #0
        rts

_sd_get_type:
        lda sd_type
        ldx #0
        rts
