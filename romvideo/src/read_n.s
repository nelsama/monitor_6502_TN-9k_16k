; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_read_n
        .segment "CODE"
_vc_read_n:
        ldy #4
        jsr vc_args
        jmp $BDE7
