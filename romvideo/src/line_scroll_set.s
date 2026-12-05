; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_line_scroll_set
        .segment "CODE"
_vc_line_scroll_set:
        ldy #1
        jsr vc_args
        jmp $BEE8
