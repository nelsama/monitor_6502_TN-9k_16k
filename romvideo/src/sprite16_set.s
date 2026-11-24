; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_sprite16_set
        .segment "CODE"
_vc_sprite16_set:
        ldy #4
        jsr vc_args
        jmp $BED3
