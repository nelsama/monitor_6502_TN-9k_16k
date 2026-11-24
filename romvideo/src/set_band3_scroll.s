; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_set_band3_scroll
        .segment "CODE"
_vc_set_band3_scroll:
        ldy #1
        jsr vc_args
        jmp $BE9D
