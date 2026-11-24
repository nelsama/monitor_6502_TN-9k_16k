; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_sprite_move
        .segment "CODE"
_vc_sprite_move:
        ldy #3
        jsr vc_args
        jmp $BECD
