; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_pal_set_bg
        .segment "CODE"
_vc_pal_set_bg:
        ldy #1
        jsr vc_args
        jmp $BEA0
