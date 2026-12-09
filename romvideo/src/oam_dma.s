; void vc_oam_dma(const vc_sprite_t *oam)   A/X = oam
;   Copia los 240 bytes (48 sprites, VC_NUM_SPRITES de videocore-6502-cc65) a
;   la OAM sombra y pide la copia a la OAM en el proximo VBLANK. Va en el
;   puente y no en la ROM: la entrada $BEE2 de la tabla 1 copia 160 bytes (los
;   programas viejos le pasan arrays de 32) y la de 240 (rom_vc_oam_dma48)
;   solo existe desde la v3.9.0. Asi funciona con cualquier ROM.
        .importzp ptr1
        .export _vc_oam_dma
        .segment "CODE"
_vc_oam_dma:
        sta ptr1
        stx ptr1+1
        ldy #239
@copia: lda (ptr1),y
        sta $D900,y
        dey
        bne @copia
        lda (ptr1),y
        sta $D900
        sta $D81D
        rts
