; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_free_cell
        .segment "CODE"
_vc_free_cell:
        ldy #0
        jsr vc_args
        jmp $BE94
