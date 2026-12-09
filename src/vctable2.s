; GENERADO por scripts/gen_romvideo.py: no editar a mano
; Tabla de saltos de video, fija en $BDC0 (firma "V2" + version)
.segment "VCTAB2"
        .byte "V2", 1
        .import _vc_irq_install
        jmp _vc_irq_install             ; $BDC3
        .import _vc_irq_remove
        jmp _vc_irq_remove              ; $BDC6
        .import _vc_wait_frame
        jmp _vc_wait_frame              ; $BDC9
        .import _vc_irq_line
        jmp _vc_irq_line                ; $BDCC
        .import _vc_spr_hit
        jmp _vc_spr_hit                 ; $BDCF
        .import _vc_fade
        jmp _vc_fade                    ; $BDD2
        .import _vc_fade_out
        jmp _vc_fade_out                ; $BDD5
        .import _vc_fade_in
        jmp _vc_fade_in                 ; $BDD8
        .import _vc_oam_dma48
        jmp _vc_oam_dma48               ; $BDDB
; entradas reservadas: no hacen nada
        .repeat 32
        jmp reserved2
        .endrepeat
.segment "CODE"
reserved2:
        rts
