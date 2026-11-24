; uint8_t vc_rom_present(void)   1 si la ROM tiene el video (firma "VC", version >= 1)
        .export _vc_rom_present
        .segment "CODE"
_vc_rom_present:
        ldx #0
        lda $BE40
        cmp #'V'
        bne @no
        lda $BE41
        cmp #'C'
        bne @no
        lda $BE42
        beq @no
        lda #1
        rts
@no:    txa
        rts
