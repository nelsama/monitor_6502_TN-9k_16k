; ============================================================================
; xmodem.s - Recepcion XMODEM (checksum, bloques de 128 bytes)
; ============================================================================
;   int xmodem_receive(unsigned int dest_addr);
; dest_addr en A/X. Devuelve los bytes recibidos (multiplo de 128), o
;   -1 si nadie envia (60 NAK sin respuesta) y -2 si el emisor cancela (CAN).
; Mismo protocolo que la version en C (src/xmodem.c hasta v2.9.0).
;
; Tiempos de espera a 3,375 MHz (los mismos que la version en C):
;   - entre NAK:    6 x 65536 vueltas de 16 ciclos = ~1,86 s (C: ~1,87 s)
;   - entre bloques: 8 x 65536 vueltas            = ~2,49 s (C: ~2,24 s)
;
; Temporales: ptr1 (destino), ptr2 (bytes), ptr3 (suma, bloque),
;   ptr4 y sreg (contador de espera y complemento), tmp1, tmp2.
; ============================================================================

        .export _xmodem_receive
        .import _uart_putc
        .importzp ptr1, ptr2, ptr3, ptr4, sreg, tmp1, tmp2

UART_DATA   = $C020
UART_STATUS = $C021
RX_VALID    = $02

SOH = $01
EOT = $04
ACK = $06
NAK = $15
CAN = $18

dest     = ptr1
bytes    = ptr2
sum      = ptr3
blk      = ptr3+1
cnt      = ptr4             ; 3 bytes: ptr4, ptr4+1, sreg
inv      = sreg+1
expected = tmp1
naks     = tmp2

        .segment "CODE"

_xmodem_receive:
        sta dest
        stx dest+1
        lda #1
        sta expected
        lda #0
        sta bytes
        sta bytes+1
        lda #60
        sta naks
@nak:   lda #NAK
        jsr _uart_putc
        ldx #6
        jsr header                  ; C = 1: llego algo valido
        bcs blockh
        dec naks
        bne @nak
        lda #$FF                    ; -1: sin respuesta
        tax
        rts

; ---------------------------------------------------------------------------
; header: espera un byte de cabecera X x 65536 vueltas.
;   SOH -> C = 1 ; EOT -> responde ACK y termina devolviendo bytes ;
;   CAN -> termina devolviendo -2 ; tiempo agotado -> C = 0.
;   Otros bytes se ignoran sin reiniciar la espera.
; ---------------------------------------------------------------------------
header: stx sreg
        lda #0
        sta cnt
        sta cnt+1
@w:     lda UART_STATUS             ; 4
        and #RX_VALID               ; 2
        bne @rx                     ; 2
        dec cnt                     ; 5
        bne @w                      ; 3   -> 16 ciclos por vuelta
        dec cnt+1
        bne @w
        dec sreg
        bne @w
        clc
        rts
@rx:    lda UART_DATA
        cmp #SOH
        beq @soh
        cmp #EOT
        beq @eot
        cmp #CAN
        bne @w
        pla                         ; fuera del llamador
        pla
        lda #$FE                    ; -2: cancelado
        ldx #$FF
        rts
@soh:   sec
        rts
@eot:   lda #ACK
        jsr _uart_putc
        pla                         ; fuera del llamador
        pla
retb:   lda bytes
        ldx bytes+1
        rts

; getc: espera y devuelve el siguiente byte en A. Conserva X e Y.
getc:   lda UART_STATUS
        and #RX_VALID
        beq getc
        lda UART_DATA
        rts

; ---------------------------------------------------------------------------
; blockh: llego SOH. Lee numero, complemento, 128 datos y checksum.
; ---------------------------------------------------------------------------
blockh: jsr getc
        sta blk
        jsr getc
        sta inv
        ldy #0
        sty sum
@d:     jsr getc
        sta (dest),y
        clc
        adc sum
        sta sum
        iny
        bpl @d                      ; 128 bytes
        jsr getc                    ; checksum
        cmp sum
        bne @old
        lda blk                     ; bloque + complemento = 255
        clc
        adc inv
        bcs @old
        cmp #$FF
        bne @old
        lda blk
        cmp expected
        bne @old
        lda dest                    ; bloque bueno: avanzar
        clc
        adc #128
        sta dest
        bcc @n1
        inc dest+1
@n1:    lda bytes
        clc
        adc #128
        sta bytes
        bcc @n2
        inc bytes+1
@n2:    inc expected
        bne @ack                    ; siempre (expected se compara en 8 bits)
@ack:   lda #ACK
        bne @resp
@old:   ldx expected                ; repeticion del bloque anterior: ACK
        dex
        cpx blk
        beq @ack
        lda #NAK
@resp:  jsr _uart_putc
        ldx #8
        jsr header
        bcs blockh
        bcc retb                    ; tiempo agotado: fin
