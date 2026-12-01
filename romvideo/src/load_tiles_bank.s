; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_load_tiles_bank
        .segment "CODE"
_vc_load_tiles_bank:
        ldy #4
        jsr vc_args
        jmp $BEDC
