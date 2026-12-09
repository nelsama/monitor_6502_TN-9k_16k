; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_read
        .segment "CODE"
_vc_read:
        ldy #0
        jsr vc_args
        jmp $BDE1
