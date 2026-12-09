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

; uint8_t vc_rom_v2(void)   1 si la ROM tiene la segunda tabla "V2" (v3.9.0+):
;   vc_irq_*, vc_wait_frame, vc_spr_hit, vc_fade* y vc_frames/vc_fade_level
        .export _vc_rom_v2
_vc_rom_v2:
        ldx #0
        lda $BDC0
        cmp #'V'
        bne @no
        lda $BDC1
        cmp #'2'
        bne @no
        lda $BDC2
        beq @no
        lda #1
        rts
@no:    txa
        rts
