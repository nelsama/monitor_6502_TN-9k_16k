; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_sprite_set
        .segment "CODE"
_vc_sprite_set:
        ldy #0
        jsr vc_args
        jmp $BE97
