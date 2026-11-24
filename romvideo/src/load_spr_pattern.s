; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_load_spr_pattern
        .segment "CODE"
_vc_load_spr_pattern:
        ldy #2
        jsr vc_args
        jmp $BEBE
