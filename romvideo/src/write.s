; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_write
        .segment "CODE"
_vc_write:
        ldy #2
        jsr vc_args
        jmp $BEB8
