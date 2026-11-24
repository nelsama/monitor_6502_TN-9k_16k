; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_pal_load_spr
        .segment "CODE"
_vc_pal_load_spr:
        ldy #0
        jsr vc_args
        jmp $BE91
