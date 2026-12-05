; ============================================
; simple_vectors.s - Vectores de interrupción 6502
; ============================================
; Define los vectores NMI, RESET e IRQ
; El vector RESET apunta al startup (_init)
; ============================================

.import _init        ; Punto de entrada del startup

.segment "CODE"

; Vector de IRQ en RAM (v3.6.0): la IRQ (y BRK) salta por IRQ_VEC, que el
; arranque deja apuntando a irq_rti. Un programa instala su rutina ahi (con
; SEI antes de cambiarlo). El monitor lo restaura al volver de un programa.
IRQ_VEC = $077E

.export irq_rti, IRQ_VEC

; Manejadores de interrupción
nmi_handler:
    rti

irq_handler:
    jmp (IRQ_VEC)

irq_rti:
    rti

; Reset por software - salta al vector RESET ($FFFC)
; Equivalente a presionar el botón de reset
.export _soft_reset
_soft_reset:
    jmp ($fffc)

.segment "VECTORS"

; Tabla de vectores del 6502 ($BFFA-$BFFF)
.addr   nmi_handler  ; $BFFA: NMI
.addr   _init        ; $BFFC: RESET -> startup
.addr   irq_handler  ; $BFFE: IRQ
