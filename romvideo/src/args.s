; vc_args: pasa Y+1 bytes de la pila cc65 del programa a $F0.. y los retira.
;   Conserva A y X (el ultimo parametro). Destruye Y y tmp1 del programa.
        .importzp c_sp, tmp1
        .export vc_args
        .segment "CODE"
vc_args:
        pha
        sty tmp1
@loop:  lda (c_sp),y
        sta $00F0,y
        dey
        bpl @loop
        lda tmp1
        sec                     ; + 1
        adc c_sp
        sta c_sp
        bcc @ok
        inc c_sp+1
@ok:    pla
        rts
