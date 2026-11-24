; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_set_cell_attr
        .segment "CODE"
_vc_set_cell_attr:
        ldy #2
        jsr vc_args
        jmp $BEC4
