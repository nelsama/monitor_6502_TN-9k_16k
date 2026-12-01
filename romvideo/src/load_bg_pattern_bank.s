; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_load_bg_pattern_bank
        .segment "CODE"
_vc_load_bg_pattern_bank:
        ldy #3
        jsr vc_args
        jmp $BED9
