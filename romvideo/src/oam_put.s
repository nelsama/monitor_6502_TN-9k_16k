; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_oam_put
        .segment "CODE"
_vc_oam_put:
        ldy #1
        jsr vc_args
        jmp $BEB2
