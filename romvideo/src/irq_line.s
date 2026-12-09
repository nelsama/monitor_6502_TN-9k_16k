; GENERADO por scripts/gen_romvideo.py: no editar a mano
        .import vc_args
        .export _vc_irq_line
        .segment "CODE"
_vc_irq_line:
        ldy #0
        jsr vc_args
        jmp $BDCC
