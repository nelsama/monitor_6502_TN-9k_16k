; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_set_raster
        .segment "CODE"
_vc_set_raster:
        ldy #0
        jsr vc_args
        jmp $BE88
