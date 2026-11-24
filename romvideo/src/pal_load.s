; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_pal_load
        .segment "CODE"
_vc_pal_load:
        ldy #2
        jsr vc_args
        jmp $BEC1
