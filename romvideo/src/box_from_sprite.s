; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_box_from_sprite
        .segment "CODE"
_vc_box_from_sprite:
        ldy #5
        jsr vc_args
        jmp $BED6
