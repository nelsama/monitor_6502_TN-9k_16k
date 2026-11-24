; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_put_char
        .segment "CODE"
_vc_put_char:
        ldy #1
        jsr vc_args
        jmp $BEA9
