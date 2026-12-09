; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_write_n
        .segment "CODE"
_vc_write_n:
        ldy #4
        jsr vc_args
        jmp $BDE4
