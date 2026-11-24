; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_box_overlap
        .segment "CODE"
_vc_box_overlap:
        ldy #1
        jsr vc_args
        jmp $BEB5
