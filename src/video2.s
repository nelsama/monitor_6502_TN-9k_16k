; ============================================================================
; video2.s - Rutinas de video de la segunda tabla ("V2", vctable2.s, v3.9.0)
; ============================================================================
; IRQ de video, fundido, colision sprite<->sprite de 48 sprites y OAM DMA de
; 240 bytes. Adaptado de videocore-6502-cc65 (irq.s, fade.s, spr_hit.s,
; oam_dma.s) a la CONVENCION de la ROM (video.s): el ultimo parametro en A
; (o A/X) y los anteriores en $F0..
;
; Variables en direcciones FIJAS ($0770-$0777, segmento VCBSS): son parte de
; la API (romapi.h publica frames y fade_level). irq_reset (startup.s) las
; deja a cero al arrancar y al volver de un programa.
; ============================================================================

        .importzp ptr1, tmp1
        .import IRQ_VEC
        .import _vc_wait_vblank, _vc_wait_vblank_end
        .export _vc_irq_install, _vc_irq_remove, _vc_wait_frame, _vc_irq_line
        .export _vc_spr_hit, _vc_fade, _vc_fade_out, _vc_fade_in, _vc_oam_dma48
        .export vc2_reset

VID_OAM_COMMIT  = $D81D
VID_IRQ_CTRL    = $D81E
VID_IRQ_LINE    = $D81F
VID_IRQ_STAT    = $D820
VID_SPR_COLL    = $D821                 ; 0-31; los 32-47 en $D826-$D827
VID_FADE        = $D825
VID_OAM_SHADOW  = $D900

        .segment "VCBSS"
frames:         .res 1                  ; $0770 (publica): +1 en cada VBLANK
fade_level:     .res 1                  ; $0771 (publica): ultimo FADE escrito
visto:          .res 1                  ; frames en la ultima wait_frame
ctrl:           .res 1                  ; copia de IRQ_CTRL (solo escritura)
hook:           .res 2                  ; rutina de la IRQ de linea
previo:         .res 2                  ; vector de IRQ anterior

        .code

; vc2_reset: estado de la IRQ y del fundido a cero (lo llama irq_reset, que
; ya apaga IRQ_CTRL y FADE en el hardware). Destruye A.
vc2_reset:
        lda #0
        sta ctrl
        sta fade_level
        sta hook
        sta hook+1
        rts

; ---------------------------------------------------------------------------
; Manejador de IRQ: acuse en IRQ_STAT y, si no era del video, vector anterior
; ---------------------------------------------------------------------------
manejador:
        pha
        txa
        pha
        tya
        pha
        lda VID_IRQ_STAT
        and ctrl                        ; solo las habilitadas
        beq @otra                       ; ninguna: no es del video
        sta VID_IRQ_STAT                ; acuse
        lsr a                           ; bit0 VBLANK -> C
        bcc @linea
        inc frames
@linea: lsr a                           ; bit1 LINEA -> C
        bcc @fin
        jsr @llama
@fin:   pla
        tay
        pla
        tax
        pla
        rti
@llama: jmp (hook)
@otra:  pla
        tay
        pla
        tax
        pla
        jmp (previo)

; void vc_irq_install(void)   instala el manejador y activa la IRQ de VBLANK
_vc_irq_install:
        php
        sei
        lda IRQ_VEC
        cmp #<manejador
        bne @guarda
        lda IRQ_VEC+1
        cmp #>manejador
        beq @ya                         ; ya instalado: no pisar 'previo'
@guarda:
        lda IRQ_VEC
        sta previo
        lda IRQ_VEC+1
        sta previo+1
        lda #<manejador
        sta IRQ_VEC
        lda #>manejador
        sta IRQ_VEC+1
@ya:    lda #3
        sta VID_IRQ_STAT                ; nada pendiente de antes
        lda frames
        sta visto
        lda ctrl
        ora #1
        sta ctrl
        sta VID_IRQ_CTRL
        plp
        cli
        rts

; void vc_irq_remove(void)    apaga las IRQ de video y deja el vector anterior
_vc_irq_remove:
        sei
        lda #0
        sta ctrl
        sta VID_IRQ_CTRL
        lda #3
        sta VID_IRQ_STAT
        lda IRQ_VEC
        cmp #<manejador
        bne @fin
        lda IRQ_VEC+1
        cmp #>manejador
        bne @fin
        lda previo
        sta IRQ_VEC
        lda previo+1
        sta IRQ_VEC+1
@fin:   cli
        rts

; uint8_t vc_wait_frame(void) espera el siguiente VBLANK (con la IRQ
;   instalada); devuelve cuantos frames pasaron desde la llamada anterior
_vc_wait_frame:
@espera:
        lda frames
        cmp visto
        beq @espera
        tax
        sec
        sbc visto
        stx visto
        ldx #0
        rts

; void vc_irq_line(uint8_t linea, void (*rutina)(void))
;   linea en $F0, rutina en A/X (0 = desactivar la IRQ de linea)
_vc_irq_line:
        php
        sei
        sta hook
        stx hook+1
        ora hook+1
        beq @off
        lda ctrl
        ora #2
        bne @pon
@off:   lda ctrl
        and #<~2
@pon:   sta ctrl
        lda $F0
        sta VID_IRQ_LINE
        lda #2
        sta VID_IRQ_STAT                ; sin una de linea vieja pendiente
        lda ctrl
        sta VID_IRQ_CTRL
        plp
        rts

; uint8_t vc_spr_hit(uint8_t n)   != 0 si el sprite n (0-47) toco a otro
;   (n/8 = 4 y 5 estan en $D826-$D827, despues de FADE)
_vc_spr_hit:
        tay
        and #7
        tax
        tya
        lsr a
        lsr a
        lsr a
        and #7
        cmp #4
        bcc @byte
        adc #0                          ; C = 1: 4 -> 5, 5 -> 6
@byte:  tay
        lda VID_SPR_COLL,y
        and bits,x
        ldx #0
        rts
bits:   .byte $01, $02, $04, $08, $10, $20, $40, $80

; void vc_fade(uint8_t valor)     FADE: bits 3:0 nivel, bit 4 a blanco
_vc_fade:
        and #$1F
        sta fade_level
        sta VID_FADE
        rts

; void vc_fade_out(uint8_t frames)  sube el nivel hasta 15, un paso cada
;   'frames' VBLANK (0 = 1). No necesita la IRQ instalada.
_vc_fade_out:
        jsr pasos
@l:     lda fade_level
        and #$0F
        cmp #$0F
        beq @fin
        jsr espera
        inc fade_level                  ; nivel < 15: no toca el bit 4
        lda fade_level
        sta VID_FADE
        jmp @l
@fin:   rts

; void vc_fade_in(uint8_t frames)   baja el nivel hasta 0
_vc_fade_in:
        jsr pasos
@l:     lda fade_level
        and #$0F
        beq @fin
        jsr espera
        dec fade_level                  ; nivel > 0: no toca el bit 4
        lda fade_level
        sta VID_FADE
        jmp @l
@fin:   rts

pasos:  cmp #0
        bne :+
        lda #1
:       sta tmp1
        rts

espera: ldx tmp1
@e:     jsr _vc_wait_vblank_end
        jsr _vc_wait_vblank
        dex
        bne @e
        rts

; void vc_oam_dma48(const vc_sprite_t *oam)   copia los 240 bytes (48 sprites)
;   a la OAM sombra y pide la copia en el proximo VBLANK
_vc_oam_dma48:
        sta ptr1
        stx ptr1+1
        ldy #239
@copia: lda (ptr1),y
        sta VID_OAM_SHADOW,y
        dey
        bne @copia
        lda (ptr1),y                    ; Y = 0
        sta VID_OAM_SHADOW
        sta VID_OAM_COMMIT
        rts

; ---------------------------------------------------------------------------
; PUERTO DE VRAM CON LECTURA (core Fase 27, monitor v3.10.0)
;   area = valor de $D801 sin la direccion: $00 tilemap, $40 atributos, $80/$90
;   patrones de fondo (banco 0/1), $C8 patrones de sprite. En los patrones los
;   bloques van con los planos alternados (plano 0, plano 1, fila siguiente).
;   Los bloques usan el paso de vc_vram_step (1 al arrancar; 64 = columna).
; ---------------------------------------------------------------------------
        .export _vc_vram_step, _vc_read, _vc_write_n, _vc_read_n

; void vc_vram_step(uint8_t paso)
_vc_vram_step:
        sta $D82E
        rts

; uint8_t vc_read(uint8_t area, uint16_t addr)   area en $F0, addr en A/X
_vc_read:
        sta $D800
        txa
        ora $F0
        sta $D801
        lda $D802               ; el dato ya esta (lectura por adelantado)
        ldx #0
        rts

; void vc_write_n(uint8_t area, uint16_t addr, const uint8_t *src, uint8_t n)
; void vc_read_n (uint8_t area, uint16_t addr, uint8_t *dst, uint8_t n)
;   n en A (0 = 256), ptr en $F0-$F1, addr en $F2-$F3, area en $F4
_vc_write_n:
        jsr fija
@w:     lda ($F0),y
        sta $D82F
        iny
        dex
        bne @w
        rts

_vc_read_n:
        jsr fija
@r:     lda $D82F
        sta ($F0),y
        iny
        dex
        bne @r
        rts

; fija la direccion; X = n (0 -> 256 vueltas), Y = 0
fija:   tax
        lda $F2
        sta $D800
        lda $F3
        ora $F4
        sta $D801
        ldy #0
        rts
