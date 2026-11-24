; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_box_contains
        .segment "CODE"
_vc_box_contains:
        ldy #3
        jsr vc_args
        jmp $BED0
