; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_put_str_pal
        .segment "CODE"
_vc_put_str_pal:
        ldy #3
        jsr vc_args
        jmp $BEC7
