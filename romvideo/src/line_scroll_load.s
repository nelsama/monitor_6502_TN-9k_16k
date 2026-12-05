; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_line_scroll_load
        .segment "CODE"
_vc_line_scroll_load:
        ldy #2
        jsr vc_args
        jmp $BEEB
