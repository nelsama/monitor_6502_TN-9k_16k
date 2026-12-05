; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_line_scroll_fill
        .segment "CODE"
_vc_line_scroll_fill:
        ldy #0
        jsr vc_args
        jmp $BEE5
