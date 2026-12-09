; ============================================================================
; monitor.s - Monitor interactivo por UART (sustituye a monitor.c y main.c)
; ============================================================================
; Mismos comandos, textos y casos limite que la version en C (v2.9.1).
;
; Interfaz C que usa la ROM API (romapi.s):
;   void mon_sd_load(const char *name, uint16_t addr);   name en la pila cc65
;   void mon_execute(uint16_t addr);                     addr en A/X
;
; Pagina cero:
;   A0, L0, V0 ($02-$07: los punteros de startup.s, libres tras el arranque)
;     guardan argumentos y contadores que deben sobrevivir al FAT.
;   ptr1-ptr4, tmp1, tmp2: temporales (el FAT y uart_puts los destruyen).
; Los valores de 16 bits se guardan en la pila del 6502 con el byte bajo
; primero (el alto queda encima).
;
; Variables: 69 bytes de BSS y ninguno de DATA, como monitor.c, para que la
; tabla de archivos siga en $0254 (assembler_4mon la lee directamente).
; ============================================================================

        .export _main, _mon_sd_load, _mon_execute
        .import _uart_init, _uart_putc, _uart_getc, _uart_puts, _uart_rx_ready
        .import _sd_init, _sd_get_type
        .import _mfs_mount, _mfs_format, _mfs_open, _mfs_close, _mfs_create
        .import _mfs_delete, _mfs_read, _mfs_write, _mfs_list, _mfs_get_size
        .import _fat_cd, _fat_mkdir, _fat_rmdir, _fat_cwd, _fat_dirlist, _fat_readdir
        .import _xmodem_receive, _soft_reset, irq_reset
        .import _fat_ps_load, _get_micros
        .import pushax, pusha, popax
        .import _filetab, fat_type
        .importzp sptr1, sptr2, scount, ptr1, ptr2, ptr3, ptr4, tmp1, tmp2, sreg

        .assert _filetab = $0254, lderror, "la tabla de archivos debe quedar en $0254 (assembler_4mon la lee)"
        .assert ptr4 = ptr3 + 2, lderror, "PLOAD copia ptr3/ptr4 como 4 bytes seguidos"

A0 = sptr1                  ; direccion
L0 = sptr2                  ; longitud / bytes hechos
V0 = scount                 ; valor / tamano / total

LEDS      = $C001
LEDS_CONF = $C003
SYSFLAGS  = $C004           ; bit 0 = 1: no ejecutar BOOT.INI al reiniciar
PS_PTR    = $C063           ; puntero del puerto de la PSRAM (22 bits, v3.7.0)
PS_DATA   = $C066           ; dato en el puntero, y puntero + 1

BUFSIZE = 64

        .segment "BSS"
ibuf:       .res BUFSIZE    ; linea de entrada; tambien buffer de datos
ipos:       .res 1
last_addr:  .res 2
sd_inited:  .res 1
fs_mounted: .res 1

; Version en texto, desde -D VMAJ/VMIN/VPATCH (makefile)
.macro VERSTR
        .byte "v", VMAJ + '0', '.'
.if VMIN > 9
        .byte VMIN / 10 + '0'
.endif
        .byte VMIN .mod 10 + '0', '.'
.if VPATCH > 9
        .byte VPATCH / 10 + '0'
.endif
        .byte VPATCH .mod 10 + '0'
.endmacro

        .segment "CODE"

; ===========================================================================
; Salida
; ===========================================================================

putc = _uart_putc           ; A; conserva X e Y

; print: imprime la cadena (terminada en 0) que sigue al JSR.
; Destruye A, Y y ptr1; conserva X.
print:  pla
        sta ptr1
        pla
        sta ptr1+1
        ldy #0
@l:     inc ptr1
        bne @c
        inc ptr1+1
@c:     lda (ptr1),y
        beq @fin
        jsr putc
        jmp @l
@fin:   lda ptr1+1
        pha
        lda ptr1
        pha
        rts

newline:
        lda #13
        jsr putc
        lda #10
        jmp putc

space:  lda #' '
        jmp putc

; hex16: X = alto, A = bajo. hex8: A. Conservan X e Y.
hex16:  pha
        txa
        jsr hex8
        pla
hex8:   pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr @dig
        pla
@dig:   and #$0F
        cmp #10
        bcc @d
        adc #6                      ; C = 1: +7
@d:     adc #'0'
        jmp putc

hexnl:  jsr hex8
        jmp newline

; dec16: A = bajo, X = alto. Sin ceros a la izquierda ("0" si vale 0).
dec16:  sta ptr2
        stx ptr2+1
        lda #0
        sta tmp1                    ; bit 7 = ya se imprimio un digito
        ldx #0
@pow:   ldy #'0'-1
@sub:   iny
        lda ptr2
        sec
        sbc pw_lo,x
        pha
        lda ptr2+1
        sbc pw_hi,x
        bcc @neg
        sta ptr2+1
        pla
        sta ptr2
        bcs @sub
@neg:   pla
        tya
        cmp #'0'
        bne @out
        bit tmp1
        bpl @skip
@out:   jsr putc
        lda #$80
        sta tmp1
@skip:  inx
        cpx #4
        bne @pow
        lda ptr2
        ora #'0'
        jmp putc
pw_lo:  .byte <10000, <1000, <100, <10
pw_hi:  .byte >10000, >1000, >100, >10

hexA0:  lda A0
        ldx A0+1
        jmp hex16
decL0:  lda L0
        ldx L0+1
        jmp dec16
hexL0:  lda L0
        ldx L0+1
        jmp hex16

; hexend: imprime A0 + L0 - 1 en hexadecimal
hexend: lda A0
        clc
        adc L0
        tay
        lda A0+1
        adc L0+1
        tax
        tya
        bne @n
        dex
@n:     sec
        sbc #1
        jmp hex16

; err: "ERR: " + cadena (A/X) + salto de linea
err:    pha
        txa
        pha
        jsr print
        .byte "ERR: ", 0
        pla
        tax
        pla
        jsr _uart_puts
        jmp newline

; printc: A como caracter si es imprimible, si no '.'. Conserva X e Y.
printc: cmp #$20
        bcc @p
        cmp #$7F
        bcc @ok
@p:     lda #'.'
@ok:    jmp putc

; peek: A/X = el valor de 16 bits que el llamador guardo en la pila
; (pha bajo, pha alto)
peek:   tsx
        lda $0104,x                 ; bajo
        tay
        lda $0103,x                 ; alto
        tax
        tya
        rts

; ===========================================================================
; Analisis de la linea (Y = posicion en ibuf)
; ===========================================================================

; hexval: A = caracter -> A = valor y C = 1; C = 0 si no es hexadecimal
hexval: cmp #'0'
        bcc @no
        cmp #'9'+1
        bcc @dec
        and #$DF                    ; a-f -> A-F
        cmp #'A'
        bcc @no
        cmp #'F'+1
        bcs @no
        sbc #'A'-11                 ; C = 0: - ('A' - 10)
        sec
        rts
@dec:   sbc #'0'-1                  ; C = 0: - '0'
        sec
        rts
@no:    clc
        rts

; hex: salta espacios y lee un numero hexadecimal en ptr4 (0 si no hay).
; Y queda en el primer caracter que no es hexadecimal.
hex:    lda #0
        sta ptr4
        sta ptr4+1
@sp:    lda ibuf,y
        cmp #' '
        bne @dig
        iny
        bne @sp
@dig:   lda ibuf,y
        jsr hexval
        bcc @fin
        ldx #4
@sh:    asl ptr4
        rol ptr4+1
        dex
        bne @sh
        ora ptr4
        sta ptr4
        iny
        bne @dig
@fin:   rts

hexA:   jsr hex
        lda ptr4
        sta A0
        lda ptr4+1
        sta A0+1
        rts
hexL:   jsr hex
        lda ptr4
        sta L0
        lda ptr4+1
        sta L0+1
        rts
hexV:   jsr hex
        lda ptr4
        sta V0
        lda ptr4+1
        sta V0+1
        rts

; A0 = last_addr si A0 = 0
deflast:
        lda A0
        ora A0+1
        bne @f
        lda last_addr
        sta A0
        lda last_addr+1
        sta A0+1
@f:     rts

; A0 = $0800 si A0 = 0
def800: lda A0
        ora A0+1
        bne @f
        lda #$08
        sta A0+1
@f:     rts

; last_addr = A0 + 1 / last_addr = A0
setlast1:
        lda A0
        clc
        adc #1
        sta last_addr
        lda A0+1
        adc #0
        sta last_addr+1
        rts
setlastA0:
        lda A0
        sta last_addr
        lda A0+1
        sta last_addr+1
        rts

; upper: A a mayuscula si es a-z. Conserva X e Y.
upper:  cmp #'a'
        bcc @f
        cmp #'z'+1
        bcs @f
        sbc #$1F                    ; C = 0: - $20
@f:     rts

; match: compara ibuf+Y con el patron (en mayusculas, terminado en 0) de
; ptr2, sin distinguir mayusculas; detras tiene que haber espacio o fin.
; C = 1 si coincide. Conserva Y. Destruye ptr3 y tmp1.
match:  sty tmp2
        tya
        clc
        adc #<ibuf
        sta ptr3
        lda #>ibuf
        adc #0
        sta ptr3+1
        ldy #0
@l:     lda (ptr2),y
        beq @end
        sta tmp1
        lda (ptr3),y
        jsr upper
        cmp tmp1
        bne @no
        iny
        bne @l
@end:   lda (ptr3),y
        beq @yes
        cmp #' '
        beq @yes
@no:    ldy tmp2
        clc
        rts
@yes:   ldy tmp2
        sec
        rts

; matchp: match con el patron como cadena tras el JSR
matchp: pla
        sta ptr2
        pla
        sta ptr2+1
        inc ptr2                    ; la cadena empieza tras el JSR
        bne @n
        inc ptr2+1
@n:     lda ptr2                    ; ptr4 = fin de la cadena (su 0)
        sta ptr4
        lda ptr2+1
        sta ptr4+1
        sty tmp2
        ldy #0
@f:     lda (ptr4),y
        beq @z
        inc ptr4
        bne @f
        inc ptr4+1
        bne @f
@z:     ldy tmp2
        jsr match
        lda ptr4+1                  ; (lda y pha no cambian C)
        pha
        lda ptr4
        pha
        rts

; fname: salta espacios y pasa a mayusculas, en ibuf, hasta 12 caracteres (fnamex: hasta X)
; (hasta espacio o fin). ptr3 = nombre; tmp2 = donde termina, que hay que
; poner a 0 (endname) cuando se acabe de leer la linea. C = 1 si no es vacio.
fname:  ldx #12
fnamex: lda ibuf,y                  ; X = largo maximo
        cmp #' '
        bne @s
        iny
        bne fnamex
@s:     tya
        clc
        adc #<ibuf
        sta ptr3
        lda #>ibuf
        adc #0
        sta ptr3+1
        sty tmp1
@l:     lda ibuf,y
        beq @e
        cmp #' '
        beq @e
        jsr upper
        sta ibuf,y
        iny
        dex
        bne @l
@e:     sty tmp2
        cpy tmp1
        beq @z
        sec
        rts
@z:     clc
        rts

; endname: termina el nombre en tmp2 y lo devuelve en A/X
endname:
        ldy tmp2
        lda #0
        sta ibuf,y
        lda ptr3
        ldx ptr3+1
        rts

; ===========================================================================
; Arranque y bucle principal
; ===========================================================================

_main:  lda #$C0                    ; bits 7,6 entrada; 5-0 salida (LEDs)
        sta LEDS_CONF
        lda #$00
        sta LEDS
        jsr _uart_init
        jsr print
        .byte "Tang Nano 9K - 6502 @ 3.375 MHz", 13, 10, 0
        lda #<$0200
        sta last_addr
        lda #>$0200
        sta last_addr+1
        lda #$FF                    ; LEDs apagados
        sta LEDS
        jsr print
        .byte 13, 10, "--- Monitor 6502 "
        VERSTR
        .byte " ---", 13, 10, "H=ayuda, SD=SD Card, Q=reset", 0
        jsr newline
        jsr sd_mount
        jsr pause                   ; que la SD se estabilice
        jsr autoboot
loop:   jsr newline                 ; prompt: ">" o "/JUEGOS>"
        lda fs_mounted
        beq @p
        jsr _fat_cwd
        sta ptr1
        stx ptr1+1
        ldy #1
        lda (ptr1),y
        beq @p                      ; en el raiz solo ">"
        lda ptr1
        jsr _uart_puts
@p:     lda #'>'
        jsr putc
        jsr readline
        jsr command
        jmp loop

; pause: unas 2M de ciclos (~0,6 s), algo mas que el bucle de 30000 en C
pause:  ldy #4
        ldx #0
@o:     lda #0
        sta tmp1
@i:     dec tmp1
        bne @i
        dex
        bne @o
        dey
        bne @o
        rts

; ---------------------------------------------------------------------------
; readline: lee una linea en ibuf (Enter termina, ESC cancela, BS borra)
; ---------------------------------------------------------------------------
readline:
        lda #0
        sta ipos
@k:     jsr _uart_getc
        cmp #13
        beq @cr
        cmp #10
        beq @cr
        cmp #$08
        beq @bs
        cmp #$7F
        beq @bs
        cmp #$1B
        beq @esc
        cmp #$20
        bcc @k
        cmp #$7F
        bcs @k
        ldy ipos
        cpy #BUFSIZE-1
        bcs @k
        sta ibuf,y
        inc ipos
        jsr putc
        jmp @k
@bs:    lda ipos
        beq @k
        dec ipos
        lda #$08
        jsr putc
        jsr space
        lda #$08
        jsr putc
        jmp @k
@cr:    ldy ipos
        lda #0
        sta ibuf,y
        jmp newline
@esc:   lda #0
        sta ipos
        sta ibuf
        jsr print
        .byte " [ESC]", 13, 10, 0
        rts

; ===========================================================================
; Comandos
; ===========================================================================

command:
        ldy #0
@sp:    lda ibuf,y
        cmp #' '
        bne @go
        iny
        bne @sp
@go:    tax
        bne @c
        rts                         ; linea vacia
@c:     jsr matchp
        .byte "SAVE", 0
        bcc @n1
        jmp c_save
@n1:    jsr matchp
        .byte "LOAD", 0
        bcc @n2
        jmp c_load
@n2:    jsr matchp
        .byte "DEL", 0
        bcc @n3
        jmp c_del
@n3:    jsr matchp
        .byte "CAT", 0
        bcc @n4
        jmp c_cat
@n4:    jsr matchp
        .byte "LS", 0
        bcc @n5
        jmp sd_list
@n5:    jsr matchp
        .byte "SD", 0
        bcc @n6
        jmp sd_mount
@n6:    jsr matchp
        .byte "SDFMT", 0
        bcc @n7
        jmp c_sdfmt
@n7:    jsr matchp
        .byte "XRECV", 0
        bcc @n8
        jmp c_xrecv
@n8:    jsr matchp
        .byte "CD", 0
        bcc @n10
        iny
        iny
        lda #<_fat_cd
        ldx #>_fat_cd
        jmp dircmd
@n10:   jsr matchp
        .byte "MKDIR", 0
        bcc @n11
        lda #<_fat_mkdir
        ldx #>_fat_mkdir
        jmp dircmd5
@n11:   jsr matchp
        .byte "RMDIR", 0
        bcc @n12
        lda #<_fat_rmdir
        ldx #>_fat_rmdir
        jmp dircmd5
@n12:   jsr matchp
        .byte "QB", 0
        bcc @n13
        lda #0                      ; permitir autoboot en el proximo reset
        sta SYSFLAGS
        jsr print
        .byte "Reset con boot...", 13, 10, 0
        jmp _soft_reset
@n13:   jsr matchp
        .byte "PLOAD", 0
        bcc @n14
        jmp c_pload
@n14:   jsr matchp
        .byte "PD", 0
        bcc @n9
        jmp c_pd

@n9:    sty tmp2                    ; tmp2 = inicio del comando (para RD)
        lda ibuf,y
        jsr upper
        iny                         ; Y = cmd + 1
        ldx #ncmds-1
@t:     cmp cmd_ch,x
        beq @hit
        dex
        bpl @t
        lda #<s_unknown
        ldx #>s_unknown
        jmp err
@hit:   lda cmd_hi,x
        pha
        lda cmd_lo,x
        pha
        rts

cmd_ch: .byte "RWDLFMISTVQH?"
ncmds = * - cmd_ch
cmd_lo: .lobytes c_r-1, c_w-1, c_d-1, c_l-1, c_f-1, c_m-1, c_i-1
        .lobytes c_stv-1, c_stv-1, c_stv-1, c_q-1, c_h-1, c_h-1
cmd_hi: .hibytes c_r-1, c_w-1, c_d-1, c_l-1, c_f-1, c_m-1, c_i-1
        .hibytes c_stv-1, c_stv-1, c_stv-1, c_q-1, c_h-1, c_h-1

s_unknown:
        .byte "Comando desconocido. H=ayuda", 0

; ---------------------------------------------------------------------------
; R [dir]   ejecutar          RD [dir]   leer un byte
; ---------------------------------------------------------------------------
c_r:    lda ibuf,y
        beq @run
        cmp #' '
        beq @run
        and #$DF
        cmp #'D'
        bne @run
        lda ibuf+1,y
        beq @rd
        cmp #' '
        bne @run
@rd:    iny                         ; Y = cmd + 2
        jsr hexA
        lda A0
        ora A0+1
        bne @show
        tya                         ; sin numero: cursor aun en cmd + 2
        sec
        sbc tmp2
        cmp #2
        bne @show
        lda last_addr
        sta A0
        lda last_addr+1
        sta A0+1
@show:  lda #'$'
        jsr putc
        jsr hexA0
        jsr print
        .byte " = $", 0
        ldy #0
        lda (A0),y
        jsr hexnl
        jmp setlast1
@run:   jsr hexA
        jsr deflast
        lda A0
        ldx A0+1
        jmp _mon_execute

; ---------------------------------------------------------------------------
; W dir val
; ---------------------------------------------------------------------------
c_w:    jsr hexA
        jsr hexV
        lda V0
        ldy #0
        sta (A0),y
        lda #'$'
        jsr putc
        jsr hexA0
        jsr print
        .byte " <- $", 0
        lda V0
        jsr hexnl
        jmp setlast1

; ---------------------------------------------------------------------------
; D dir [n]   volcado hexadecimal
; ---------------------------------------------------------------------------
; PD dir [n]  lo mismo de la PSRAM (v3.7.0): dir de 22 bits, por el puerto.
;             V0 = bits 23:16 de la direccion, V0+1 bit 7 = PSRAM.
; ---------------------------------------------------------------------------
c_pd:   iny
        iny
        jsr hex24
        lda ptr4
        sta A0
        sta PS_PTR
        lda ptr4+1
        sta A0+1
        sta PS_PTR+1
        lda V0
        sta PS_PTR+2
        lda #$80
        bne cd2
c_d:    jsr hexA
        lda #0
cd2:    sta V0+1
        jsr hexL
        lda L0
        ora L0+1
        bne @row
        lda #64
        sta L0
@row:   lda L0                      ; quedan L0 bytes
        ora L0+1
        bne @go
        jmp setlastA0               ; last_addr = dir + n
@go:    bit V0+1
        bpl @a16
        lda V0
        jsr hex8
@a16:   jsr hexA0
        jsr print
        .byte ": ", 0
        ldx #16                     ; n = min(16, L0)
        lda L0+1
        bne @n
        lda L0
        cmp #16
        bcs @n
        tax
@n:     stx tmp2
        ldy #0
@rd:    bit V0+1
        bmi @ps
        lda (A0),y                  ; cada byte se lee una sola vez
        jmp @st
@ps:    lda PS_DATA                 ; PSRAM: el puerto avanza solo
@st:    sta ibuf,y
        jsr hex8
        jsr space
        iny
        cpy tmp2
        bne @rd
        jsr pad16
        jsr bars
        lda A0                      ; A0 += n ; L0 -= n
        clc
        adc tmp2
        sta A0
        bcc @a
        inc A0+1
        bne @a
        inc V0                      ; PD: bits 23:16
@a:     lda L0
        sec
        sbc tmp2
        sta L0
        bcs @row
        dec L0+1
        jmp @row

; pad16: "   " desde la columna Y hasta la 16
pad16:  cpy #16
        bcs @f
        tya
        pha
        jsr print
        .byte "   ", 0
        pla
        tay
        iny
        bne pad16
@f:     rts

; bars: "|" + los tmp2 bytes de ibuf en ASCII + "|\r\n"
bars:   lda #'|'
        jsr putc
        ldy #0
@l:     cpy tmp2
        beq @e
        lda ibuf,y
        jsr printc
        iny
        bne @l
@e:     jsr print
        .byte "|", 13, 10, 0
        rts

; ---------------------------------------------------------------------------
; L [dir]   carga hexadecimal interactiva (termina con '.')
; ---------------------------------------------------------------------------
c_l:    jsr hexA
        jsr deflast
        jsr print
        .byte "Modo carga en $", 0
        jsr hexA0
        jsr print
        .byte " (terminar con '.')", 13, 10, ":", 0
        lda #0
        sta L0                      ; bytes cargados
        sta L0+1
        sta V0                      ; byte en curso
        sta V0+1                    ; nibbles leidos
@k:     jsr _uart_getc
        cmp #'.'
        beq @end
        cmp #13
        beq @cr
        cmp #10
        beq @cr
        cmp #' '
        beq @sp
        pha
        jsr hexval
        bcc @skip
        tax
        pla
        jsr putc                    ; eco
        asl V0
        asl V0
        asl V0
        asl V0
        txa
        ora V0
        sta V0
        inc V0+1
        lda V0+1
        cmp #2
        bne @k
        lda V0
        ldy #0
        sta (A0),y
        inc A0
        bne @i
        inc A0+1
@i:     inc L0
        bne @j
        inc L0+1
@j:     lda #0
        sta V0
        sta V0+1
        beq @k
@skip:  pla
        jmp @k
@cr:    jsr print
        .byte 13, 10, ":", 0
        jmp @k
@sp:    jsr putc
        jmp @k
@end:   jsr print
        .byte 13, 10, "Cargados ", 0
        jsr decL0
        jsr print
        .byte " bytes ($", 0
        jsr hexL0
        jsr print
        .byte ")", 13, 10, 0
        jmp setlastA0

; ---------------------------------------------------------------------------
; F dir n val   rellenar
; ---------------------------------------------------------------------------
c_f:    jsr hexA
        jsr hexL
        jsr hexV
        lda A0                      ; ptr2 = destino, ptr3 = contador
        sta ptr2
        lda A0+1
        sta ptr2+1
        lda L0
        sta ptr3
        lda L0+1
        sta ptr3+1
        ldy #0
@l:     lda ptr3
        ora ptr3+1
        beq @done
        lda V0
        sta (ptr2),y
        inc ptr2
        bne @c
        inc ptr2+1
@c:     lda ptr3
        bne @d
        dec ptr3+1
@d:     dec ptr3
        jmp @l
@done:  jsr print
        .byte "Filled $", 0
        jsr hexA0
        jsr print
        .byte "-$", 0
        jsr hexend
        jsr print
        .byte " con $", 0
        lda V0
        jmp hexnl

; ---------------------------------------------------------------------------
; M [dir] [n]   desensamblar
; ---------------------------------------------------------------------------
c_m:    jsr hexA
        jsr deflast
        jsr hexL
        lda L0
        ora L0+1
        bne @lim
        lda #16
        sta L0
@lim:   lda L0+1
        beq @line
        jsr print
        .byte "Max 255 (FF) lineas", 13, 10, 0
        lda #255
        sta L0
@line:  ldy #0
        lda (A0),y                  ; opcode
        jsr oplen
        sta V0+1                    ; longitud
        ldy #0
@rb:    lda (A0),y                  ; bytes de la instruccion (como en C, el
        sta ibuf,y                  ; opcode se vuelve a leer)
        iny
        cpy V0+1
        bne @rb
        jsr hexA0
        jsr print
        .byte "  ", 0
        ldy #0
@hx:    cpy V0+1
        bcs @no
        lda ibuf,y
        jsr hex8
        jmp @s
@no:    jsr space
        jsr space
@s:     jsr space
        iny
        cpy #3
        bne @hx
        lda ibuf                    ; mnemonico
        jsr mnem
        jsr _uart_puts
        lda V0+1
        cmp #2
        bcc @nl
        jsr print
        .byte " $", 0
        lda V0+1
        cmp #3
        bne @b1
        lda ibuf+2
        jsr hex8
@b1:    lda ibuf+1
        jsr hex8
@nl:    jsr newline
        lda A0
        clc
        adc V0+1
        sta A0
        bcc @c
        inc A0+1
@c:     dec L0
        bne @line
        jmp setlastA0

; oplen: A = opcode -> A = longitud (simplificada, como en C)
oplen:  ldx #nlen1-1
@l:     cmp len1,x
        beq @one
        dex
        bpl @l
        cmp #$20
        beq @three
        cmp #$4C
        beq @three
        cmp #$6C
        beq @three
        and #$0F
        cmp #$0D
        beq @three
        cmp #$0E
        beq @three
        lda #2
        rts
@three: lda #3
        rts
@one:   lda #1
        rts

len1:   .byte $00, $40, $60, $E8, $C8, $CA, $88, $18
        .byte $38, $D8, $F8, $58, $78, $EA, $AA, $A8
        .byte $8A, $98, $9A, $BA, $48, $68, $08, $28
nlen1 = * - len1

; mnem: A = opcode -> A/X = nombre ("???" si no esta en la tabla)
mnem:   ldx #0
@l:     cmp opc,x
        beq @f
        inx
        cpx #nopc
        bne @l
@f:     stx tmp1                    ; saltar tmp1 nombres
        lda #<opname
        sta ptr2
        lda #>opname
        sta ptr2+1
        ldy #0
@s:     lda tmp1
        beq @r
@z:     lda (ptr2),y
        inc ptr2
        bne @n
        inc ptr2+1
@n:     tax
        bne @z
        dec tmp1
        jmp @s
@r:     lda ptr2
        ldx ptr2+1
        rts

opc:    .byte $00, $20, $40, $60, $4C, $6C, $A9, $A5
        .byte $AD, $A2, $A0, $85, $8D, $86, $84, $E8
        .byte $C8, $CA, $88, $18, $38, $D8, $F8, $58
        .byte $78, $EA, $AA, $A8, $8A, $98, $9A, $BA
        .byte $48, $68, $08, $28, $69, $E9, $C9, $E0
        .byte $C0, $29, $09, $49, $D0, $F0, $10, $30
        .byte $90, $B0, $50, $70
nopc = * - opc
opname: .byte "BRK",0,"JSR",0,"RTI",0,"RTS",0,"JMP",0,"JMP()",0
        .byte "LDA#",0,"LDAzp",0,"LDAab",0,"LDX#",0,"LDY#",0
        .byte "STAzp",0,"STAab",0,"STXzp",0,"STYzp",0
        .byte "INX",0,"INY",0,"DEX",0,"DEY",0,"CLC",0,"SEC",0,"CLD",0
        .byte "SED",0,"CLI",0,"SEI",0,"NOP",0,"TAX",0,"TAY",0,"TXA",0
        .byte "TYA",0,"TXS",0,"TSX",0,"PHA",0,"PLA",0,"PHP",0,"PLP",0
        .byte "ADC#",0,"SBC#",0,"CMP#",0,"CPX#",0,"CPY#",0,"AND#",0
        .byte "ORA#",0,"EOR#",0,"BNE",0,"BEQ",0,"BPL",0,"BMI",0
        .byte "BCC",0,"BCS",0,"BVC",0,"BVS",0,"???",0

; ---------------------------------------------------------------------------
c_i:    jsr print
        .byte 13, 10, "=== MAPA MEMORIA ===", 13, 10, 13, 10
        .byte "ZP:  $0002-$00FF", 13, 10
        .byte "RAM: $0100-$7FFF", 13, 10
        .byte "Stk: $0660-$07FF", 13, 10
        .byte "ROM: $8000-$BFFF", 13, 10
        .byte "I/O: $C000-$C0FF", 13, 10, 13, 10
        .byte "Progs: $0800-$7FFF", 13, 10, 0
        rts

c_stv:  jsr print
        .byte "Cmd deshabilitado p/ XMODEM", 13, 10, 0
        rts

c_q:    lda #$01                    ; no ejecutar BOOT.INI
        sta SYSFLAGS
        jsr print
        .byte "Reset...", 13, 10, 0
        jmp _soft_reset

; ---------------------------------------------------------------------------
; H [cmd]   ayuda
; ---------------------------------------------------------------------------
c_h:    lda ibuf,y
        cmp #' '
        bne @a
        iny
        bne c_h
@a:     tax
        beq @gen
        jmp @arg
@gen:   jsr print
        .byte 13, 10, "=== 6502 MONITOR "
        VERSTR
        .byte " ===", 13, 10
        .byte "H cmd=ayuda", 13, 10
        .byte "RD Leer", 13, 10
        .byte "W addr val Escribir", 13, 10
        .byte "D d len Dump hex", 13, 10
        .byte "L addr Carga hex", 13, 10
        .byte "R [addr] Run", 13, 10
        .byte "F d l v Fill", 13, 10
        .byte "M [n] Desensamblar", 13, 10
        .byte "XRECV [dir] XMODEM", 13, 10
        .byte "I Info mem", 13, 10
        .byte "SD: LS SAVE LOAD DEL CAT SDFMT", 13, 10
        .byte "PSRAM: PLOAD nom dir, PD dir [n]", 13, 10
        .byte "Carpetas: CD MKDIR RMDIR", 13, 10
        .byte "Q Reset, QB Reset+boot", 13, 10, 0
        rts
@arg:   ldx #0                      ; comandos SD de varias letras
@sd:    lda sdp_lo,x
        sta ptr2
        lda sdp_hi,x
        sta ptr2+1
        txa
        pha
        jsr match
        pla
        tax
        bcs @sdhit
        inx
        cpx #9
        bne @sd
        lda ibuf,y                  ; comando de una letra
        jsr upper
        pha
        jsr newline
        pla
        ldx #nhelp-1
@t:     cmp help_ch,x
        beq @hit
        dex
        bpl @t
        jsr print
        .byte "Cmd desconocido", 13, 10, 0
        rts
@hit:   lda help_lo,x
        pha
        lda help_hi,x
        tax
        pla
        jmp _uart_puts
@sdhit: txa
        pha
        jsr newline
        pla
        tax
        lda sdt_lo,x
        pha
        lda sdt_hi,x
        tax
        pla
        jsr _uart_puts
        jmp newline

help_ch: .byte "RWDLFMIQ"
nhelp = * - help_ch
help_lo: .lobytes h_r, h_w, h_d, h_l, h_f, h_m, h_i, h_q
help_hi: .hibytes h_r, h_w, h_d, h_l, h_f, h_m, h_i, h_q
h_r:    .byte "R [dir] Run", 13, 10, "Dir default=$0800", 13, 10
        .byte "Terminar con RTS", 13, 10, "RD dir Leer byte", 13, 10, 0
h_w:    .byte "W dir val Escribir", 13, 10, 0
h_d:    .byte "D dir [n] Dump hex", 13, 10, "n default=64", 13, 10, 0
h_l:    .byte "L dir Carga hex int", 13, 10, "Escribe bytes, '.' fin", 13, 10, 0
h_f:    .byte "F dir n val Fill", 13, 10, 0
h_m:    .byte "M dir [n] Desensamblar", 13, 10, "n=instrucciones (def 16)", 13, 10, 0
h_i:    .byte "I - Info mapa memoria", 13, 10, 0
h_q:    .byte "Q Reset sin boot", 13, 10, "QB Reset con boot (BOOT.INI)", 13, 10, 0

sdp_lo: .lobytes p_sd, p_ls, p_save, p_load, p_del, p_cat, p_cd, p_md, p_rd
sdp_hi: .hibytes p_sd, p_ls, p_save, p_load, p_del, p_cat, p_cd, p_md, p_rd
sdt_lo: .lobytes t_sd, t_ls, t_save, t_load, t_del, t_cat, t_cd, t_md, t_rd
sdt_hi: .hibytes t_sd, t_ls, t_save, t_load, t_del, t_cat, t_cd, t_md, t_rd
p_cd:   .byte "CD", 0
p_md:   .byte "MKDIR", 0
p_rd:   .byte "RMDIR", 0
t_cd:   .byte "CD dir Entrar (.. sube, / raiz)", 0
t_md:   .byte "MKDIR dir Crear carpeta", 0
t_rd:   .byte "RMDIR dir Borrar carpeta vacia", 0
p_sd:   .byte "SD", 0
p_ls:   .byte "LS", 0
p_save: .byte "SAVE", 0
p_load: .byte "LOAD", 0
p_del:  .byte "DEL", 0
p_cat:  .byte "CAT", 0
t_sd:   .byte "SD - Inicializar SD", 0
t_ls:   .byte "LS - Listar archivos", 0
t_save: .byte "SAVE file dir n Guardar", 0
t_load: .byte "LOAD file [dir] Cargar", 0
t_del:  .byte "DEL file Eliminar", 0
t_cat:  .byte "CAT file Ver hex", 0

; ===========================================================================
; Ejecucion
; ===========================================================================

; void mon_execute(uint16_t addr): A/X = direccion. La direccion queda en la
; pila del 6502 mientras corre el programa, que puede usar cualquier variable
; del monitor.
_mon_execute:
        pha
        txa
        pha
        jsr print
        .byte "Ejecutando en $", 0
        jsr peek
        jsr hex16
        jsr print
        .byte "...", 13, 10, 0
        jsr peek
        sta ptr4
        stx ptr4+1
        jsr @go
        jsr irq_reset               ; el programa pudo dejar su IRQ instalada
        jsr print
        .byte 13, 10, "Retorno de $", 0
        pla
        tax
        pla
        jsr hex16
        jmp newline
@go:    jmp (ptr4)

; ===========================================================================
; SD
; ===========================================================================

; fsok: si la SD no esta montada imprime el aviso y saca al llamador
fsok:   lda fs_mounted
        bne @f
        pla
        pla
        jsr print
        .byte "SD no montada", 13, 10, 0
@f:     rts

; ---------------------------------------------------------------------------
; sd_mount: SD + FAT (al arrancar y con el comando SD)
; ---------------------------------------------------------------------------
sd_mount:
        jsr print
        .byte "Inicializando SD Card...", 13, 10, 0
        jsr _sd_init
        cmp #0
        beq @ok
        pha
        jsr print
        .byte "  Error SD: ", 0
        pla
        jsr hexnl
        lda #0
        sta sd_inited
        sta fs_mounted
        rts
@ok:    lda #1
        sta sd_inited
        jsr print
        .byte "  SD OK, tipo: ", 0
        jsr _sd_get_type
        cmp #2
        beq @h
        lda #'S'
        bne @t
@h:     lda #'H'
@t:     jsr putc
        jsr print
        .byte "D", 13, 10, "Montando FAT...", 13, 10, 0
        jsr _mfs_mount
        cmp #2                      ; MFS_ERR_NOFS
        bne @res
        jsr print
        .byte "  Sin FS. Formatear? (S/N): ", 0
        jsr _uart_getc              ; como en C: 'S', o una segunda tecla 's'
        cmp #'S'
        beq @fmt
        jsr _uart_getc
        cmp #'s'
        beq @fmt
        jmp newline
@fmt:   jsr print
        .byte 13, 10, "  Formateando...", 0
        jsr _mfs_format
        cmp #0
        bne @res
        jsr print
        .byte "OK", 13, 10, 0
        jsr _mfs_mount
@res:   cmp #0
        bne @bad
        lda #1
        sta fs_mounted
        lda #<s_root                ; montar de nuevo: al raiz
        ldx #>s_root
        jsr _fat_cd
        jsr print
        .byte "  FAT", 0
        lda fat_type                ; 0 = FAT16, 1 = FAT32
        beq @16
        jsr print
        .byte "32", 0
        jmp @mo
@16:    jsr print
        .byte "16", 0
@mo:    jsr print
        .byte " montado OK", 0
        jmp newline
@bad:   pha
        jsr print
        .byte "  Error FS: ", 0
        pla
        jmp hexnl

; ---------------------------------------------------------------------------
; CD nombre | .. | /     MKDIR nombre     RMDIR nombre
; ---------------------------------------------------------------------------
dircmd5:
        iny                         ; tras "MKDIR" o "RMDIR"
        iny
        iny
        iny
        iny
; dircmd: A/X = la funcion (fat_cd, fat_mkdir, fat_rmdir); nombre en ibuf+Y
dircmd: sta A0
        stx A0+1
        jsr fsok
        ldx #39                     ; CD acepta rutas
        jsr fnamex
        php
        jsr endname
        plp
        bcs @go
        lda #<s_udir
        ldx #>s_udir
        jmp err
@go:    jsr @call
        cmp #0
        beq @ok
        cmp #7
        bcc @e
        lda #1
@e:     tay
        lda fse_lo-1,y
        ldx fse_hi-1,y
        jmp err
@ok:    rts
@call:  jmp (A0)
s_udir: .byte "Uso: CD|MKDIR|RMDIR nombre", 0
fse_lo: .lobytes e_dsk, e_nofs, e_nf, e_full, e_ex, e_ne
fse_hi: .hibytes e_dsk, e_nofs, e_nf, e_full, e_ex, e_ne
e_dsk:  .byte "Error de disco", 0
e_nofs: .byte "SD sin FAT", 0
e_nf:   .byte "No encontrado", 0
e_full: .byte "Sin espacio", 0
e_ex:   .byte "Ya existe", 0
e_ne:   .byte "Carpeta no vacia", 0

; ---------------------------------------------------------------------------
; LS
; ---------------------------------------------------------------------------
sd_list:
        lda fs_mounted
        bne @go
        jsr print
        .byte "SD no montada. Use SD primero", 13, 10, 0
        rts
@go:    jsr print
        .byte "Archivos:", 13, 10, 0
        lda #0                      ; V0 = archivos listados
        sta V0
        sta V0+1
        lda #1                      ; A0 = tipo que se lista: 1 carpetas, 0 archivos
        sta A0
@pass:  lda #0                      ; L0 = primera entrada del bloque
        sta L0
        sta L0+1
@blk:   lda #<ibuf                  ; fat_readdir: 4 registros de 16 bytes en ibuf
        sta $F0
        lda #>ibuf
        sta $F1
        lda L0
        sta $F2
        lda L0+1
        sta $F3
        lda #4
        sta $F4
        jsr _fat_readdir
        sta A0+1                    ; A0+1 = registros leidos
        cmp #0
        bne :+
        jmp @endp
:       lda #0                      ; ptr3 = desplazamiento del registro
        sta ptr3
@rec:   ldx ptr3
        lda ibuf+14,x
        cmp A0
        bne @skip
        jsr print
        .byte "  ", 0
        lda ptr3
        clc
        adc #<ibuf
        ldx #>ibuf
        bcc :+
        inx
:       jsr _uart_puts
        lda A0
        beq @file
        jsr print
        .byte "  <DIR>", 13, 10, 0
        jmp @skip
@file:  jsr print
        .byte "  ", 0
        ldx ptr3
        lda ibuf+13,x
        pha
        lda ibuf+12,x
        tay
        pla
        tax
        tya
        jsr dec16
        jsr print
        .byte " bytes", 13, 10, 0
        inc V0
        bne @skip
        inc V0+1
@skip:  lda ptr3
        clc
        adc #16
        sta ptr3
        lsr a
        lsr a
        lsr a
        lsr a
        cmp A0+1
        bne @rec
        lda L0                      ; siguiente bloque
        clc
        adc A0+1
        sta L0
        bcc :+
        inc L0+1
:       lda A0+1
        cmp #4
        bne @endp
        jmp @blk
@endp:  lda A0
        beq @fin
        dec A0                      ; ahora los archivos
        jmp @pass
@fin:   lda V0
        ora V0+1
        bne @tot
        jsr print
        .byte "  (vacio)", 13, 10, 0
@tot:   jsr print
        .byte "Total: ", 0
        lda V0
        ldx V0+1
        jsr dec16
        jsr print
        .byte " archivos", 13, 10, 0
        rts

; ---------------------------------------------------------------------------
; SAVE nombre dir n
; ---------------------------------------------------------------------------
c_save: iny                         ; tras "SAVE"
        iny
        iny
        iny
        jsr fname
        php
        ldy tmp2
        jsr hexA
        jsr hexL
        jsr endname
        plp
        bcc @use
        ldy A0
        bne @a
        ldy A0+1
        beq @use
@a:     ldy L0
        bne save
        ldy L0+1
        bne save
@use:   lda #<s_usave
        ldx #>s_usave
        jmp err
s_usave: .byte "Uso: SAVE nombre addr len", 0

; save: nombre en A/X, A0 = direccion, L0 = longitud
save:   pha
        txa
        pha
        lda fs_mounted
        bne @m
        pla
        pla
        jmp fsok                    ; imprime el aviso
@m:     lda L0                      ; 1-$8000
        ora L0+1
        beq @len
        lda L0+1
        cmp #$80
        bcc @okl
        bne @len
        lda L0
        beq @okl
@len:   pla
        pla
        jsr print
        .byte "Len invalido (1-8000h)", 13, 10, 0
        rts
@okl:   jsr peek                    ; eliminar si existe
        jsr _mfs_delete
        jsr peek
        jsr pushax
        lda L0
        ldx L0+1
        jsr _mfs_create
        cmp #0
        beq @cr
        tay
        pla
        pla
        tya
        pha
        jsr print
        .byte "Error crear: ", 0
        pla
        jmp hexnl
@cr:    jsr print
        .byte "Guardando $", 0
        jsr hexA0
        jsr print
        .byte "-$", 0
        jsr hexend
        jsr print
        .byte " -> ", 0
        pla
        tax
        pla
        jsr _uart_puts
        jsr newline
        lda #0                      ; V0 = bytes escritos
        sta V0
        sta V0+1
@l:     lda V0                      ; mientras V0 < L0
        cmp L0
        lda V0+1
        sbc L0+1
        bcs @fin
        lda L0                      ; chunk = min(64, L0 - V0)
        sec
        sbc V0
        tax
        lda L0+1
        sbc V0+1
        bne @c64
        cpx #64
        bcc @ch
@c64:   ldx #64
@ch:    stx tmp2
        lda A0                      ; copiar a ibuf, como el buffer de C
        clc
        adc V0
        sta ptr3
        lda A0+1
        adc V0+1
        sta ptr3+1
        ldy #0
@cp:    lda (ptr3),y
        sta ibuf,y
        iny
        cpy tmp2
        bne @cp
        lda tmp2
        pha
        lda #<ibuf
        ldx #>ibuf
        jsr pushax
        pla
        pha
        ldx #0
        jsr _mfs_write
        pla
        clc
        adc V0
        sta V0
        bcc @p
        inc V0+1
@p:     lda V0
        ldx V0+1
        jsr dot
        jmp @l
@fin:   jsr _mfs_close
        jsr print
        .byte 13, 10, "Guardado: ", 0
        lda V0
        ldx V0+1
        jsr dec16
        jsr print
        .byte " bytes ($", 0
        lda V0
        ldx V0+1
        jsr hex16
        jsr print
        .byte ")", 13, 10, 0
        rts

; dot: '.' si A/X es multiplo de 1 KB
dot:    cmp #0
        bne @f
        txa
        and #$03
        bne @f
        lda #'.'
        jmp putc
@f:     rts

; ---------------------------------------------------------------------------
; PLOAD nombre dir   archivo de la SD -> PSRAM, en la direccion fisica dir
;                    (22 bits). Sin limite de 64 KB. (v3.7.0)
; ---------------------------------------------------------------------------
PBLK = ibuf + 40                    ; ps_load_t (18 bytes) + hora de inicio
c_pload:
        iny
        iny
        iny
        iny
        iny
        jsr fname
        php
        ldy tmp2
        jsr hex24
        jsr endname
        plp
        bcc @uso
        ldy tmp2                    ; el nombre tiene que acabar antes de PBLK
        cpy #40
        bcc @ok
@uso:   lda #<s_upl
        ldx #>s_upl
        jmp err
@ok:    sta PBLK
        stx PBLK+1
        jsr fsok
        lda #0
        ldx #7
@z:     sta PBLK+2,x                ; desplazamiento 0, todo el archivo
        dex
        bpl @z
        sta PBLK+13
        lda ptr4
        sta PBLK+10
        lda ptr4+1
        sta PBLK+11
        lda V0
        sta PBLK+12
        jsr print
        .byte "Cargando ", 0
        lda PBLK
        ldx PBLK+1
        jsr _uart_puts
        jsr print
        .byte " -> PSRAM $", 0
        lda PBLK+12
        jsr hex8
        lda PBLK+10
        ldx PBLK+11
        jsr hex16
        jsr newline
        jsr _get_micros
        sta PBLK+18
        stx PBLK+19
        lda sreg
        sta PBLK+20
        lda sreg+1
        sta PBLK+21
        lda #<PBLK
        ldx #>PBLK
        jsr _fat_ps_load
        cmp #0
        beq @fin
        cmp #3
        bne @dsk
        jsr print
        .byte "No encontrado", 13, 10, 0
        rts
@dsk:   lda #<s_sderr
        ldx #>s_sderr
        jmp err
@fin:   jsr _get_micros             ; ms = (ahora - inicio) / 1000
        sec
        sbc PBLK+18
        sta ptr3
        txa
        sbc PBLK+19
        sta ptr3+1
        lda sreg
        sbc PBLK+20
        sta ptr4
        lda sreg+1
        sbc PBLK+21
        sta ptr4+1
        lda #<1000
        ldx #>1000
        jsr udiv
        ldx #3
@ms:    lda ptr3,x                  ; (ptr3/ptr4 seguidos en la ZP de cc65)
        sta PBLK+18,x
        dex
        bpl @ms
        jsr print
        .byte "OK: ", 0
        ldx #6
        jsr ld32
        jsr dec32
        jsr print
        .byte " de ", 0
        ldx #14
        jsr ld32
        jsr dec32
        jsr print
        .byte " bytes en ", 0
        ldx #18
        jsr ld32
        jsr dec32
        jsr print
        .byte " ms", 0
        lda PBLK+20                 ; KB/s = bytes / ms, si ms cabe en 16 bits
        ora PBLK+21
        bne @nl
        lda PBLK+18
        ora PBLK+19
        beq @nl
        ldx #6
        jsr ld32
        lda PBLK+18
        ldx PBLK+19
        jsr udiv
        jsr print
        .byte " (", 0
        jsr dec32
        jsr print
        .byte " KB/s)", 0
@nl:    jmp newline
s_upl:  .byte "Uso: PLOAD nombre dir_psram", 0
s_sderr: .byte "SD", 0

; hex24: como hex, hasta 6 cifras: bits 15:0 en ptr4 y 23:16 en V0
hex24:  lda #0
        sta V0
        sta ptr4
        sta ptr4+1
@sp:    lda ibuf,y
        cmp #' '
        bne @dig
        iny
        bne @sp
@dig:   lda ibuf,y
        jsr hexval
        bcc @fin
        ldx #4
@sh:    asl ptr4
        rol ptr4+1
        rol V0
        dex
        bne @sh
        ora ptr4
        sta ptr4
        iny
        bne @dig
@fin:   rts

; ld32: N (ptr3, ptr3+1, ptr4, ptr4+1) = PBLK+X (4 bytes)
ld32:   lda PBLK,x
        sta ptr3
        lda PBLK+1,x
        sta ptr3+1
        lda PBLK+2,x
        sta ptr4
        lda PBLK+3,x
        sta ptr4+1
        rts

; udiv: N /= A/X (16 bits, < 32768); resto en ptr1. Destruye A, X, Y, ptr2.
udiv:   sta ptr2
        stx ptr2+1
        lda #0
        sta ptr1
        sta ptr1+1
        ldx #32
@l:     asl ptr3
        rol ptr3+1
        rol ptr4
        rol ptr4+1
        rol ptr1
        rol ptr1+1
        lda ptr1
        sec
        sbc ptr2
        tay
        lda ptr1+1
        sbc ptr2+1
        bcc @n
        sta ptr1+1
        sty ptr1
        inc ptr3
@n:     dex
        bne @l
        rts

; dec32: imprime N en decimal (lo deja en 0)
dec32:  lda #0
        pha                         ; marca de fin
@d:     lda #10
        ldx #0
        jsr udiv
        lda ptr1
        ora #'0'
        pha
        lda ptr3
        ora ptr3+1
        ora ptr4
        ora ptr4+1
        bne @d
@p:     pla
        beq @r
        jsr putc
        jmp @p
@r:     rts

; ---------------------------------------------------------------------------
; LOAD nombre [dir]
; ---------------------------------------------------------------------------
c_load: iny
        iny
        iny
        iny
        jsr fname
        php
        ldy tmp2
        jsr hexA
        jsr def800
        jsr endname
        plp
        bcs load
        lda #<s_uload
        ldx #>s_uload
        jmp err
s_uload: .byte "Uso: LOAD nombre [addr]", 0

; void mon_sd_load(const char *name, uint16_t addr)
_mon_sd_load:
        sta A0
        stx A0+1
        jsr popax                   ; nombre

; load: nombre en A/X, A0 = direccion
load:   pha
        txa
        pha
        lda fs_mounted
        bne @m
        pla
        pla
        jmp fsok
@m:     jsr peek
        jsr _mfs_open
        cmp #0
        beq @ok
        jsr print
        .byte "No encontrado: ", 0
        pla
        tax
        pla
        jsr _uart_puts
        jmp newline
@ok:    jsr print
        .byte "Cargando ", 0
        pla
        tax
        pla
        jsr _uart_puts
        jsr _mfs_get_size
        sta V0                      ; V0 = tamano
        stx V0+1
        jsr print
        .byte " (", 0
        lda V0
        ldx V0+1
        jsr dec16
        jsr print
        .byte " bytes, $", 0
        lda V0
        ldx V0+1
        jsr hex16
        jsr print
        .byte ") -> $", 0
        jsr hexA0
        jsr newline
        lda #0                      ; L0 = cargados
        sta L0
        sta L0+1
@l:     lda L0                      ; mientras L0 < V0
        cmp V0
        lda L0+1
        sbc V0+1
        bcs @fin
        lda #<ibuf
        ldx #>ibuf
        jsr pushax
        lda #64
        ldx #0
        jsr _mfs_read
        sta tmp2                    ; (<= 64)
        cmp #0
        beq @fin
        lda A0                      ; copiar a A0 + L0
        clc
        adc L0
        sta ptr3
        lda A0+1
        adc L0+1
        sta ptr3+1
        ldy #0
@cp:    lda ibuf,y
        sta (ptr3),y
        iny
        cpy tmp2
        bne @cp
        lda L0
        clc
        adc tmp2
        sta L0
        bcc @p
        inc L0+1
@p:     lda L0
        ldx L0+1
        jsr dot
        jmp @l
@fin:   jsr _mfs_close
        jsr print
        .byte 13, 10, "OK: ", 0
        jsr decL0
        jsr print
        .byte " bytes ($", 0
        jsr hexL0
        jsr print
        .byte ") en $", 0
        jsr hexA0
        jsr print
        .byte " -$", 0
        jsr hexend
        jsr newline
        jmp setlastA0

; ---------------------------------------------------------------------------
; DEL nombre
; ---------------------------------------------------------------------------
c_del:  iny
        iny
        iny
        jsr fname
        php
        jsr endname
        plp
        bcs @go
        lda #<s_udel
        ldx #>s_udel
        jmp err
@go:    pha
        txa
        pha
        jsr fsok
        jsr peek
        jsr _mfs_delete
        cmp #0
        bne @e
        jsr print
        .byte "Eliminado: ", 0
        pla
        tax
        pla
        jsr _uart_puts
        jmp newline
@e:     tay
        pla
        pla
        tya
        pha
        jsr print
        .byte "Error: ", 0
        pla
        jmp hexnl
s_udel: .byte "Uso: DEL nombre", 0

; ---------------------------------------------------------------------------
; CAT nombre   primeros 256 bytes en hexadecimal
; ---------------------------------------------------------------------------
c_cat:  iny
        iny
        iny
        jsr fname
        php
        jsr endname
        plp
        bcs @go
        lda #<s_ucat
        ldx #>s_ucat
        jmp err
@go:    pha
        txa
        pha
        jsr fsok
        jsr peek
        jsr _mfs_open
        cmp #0
        beq @ok
        pla
        pla
        jsr print
        .byte "No encontrado", 13, 10, 0
        rts
@ok:    jsr print
        .byte "=== ", 0
        pla
        tax
        pla
        jsr _uart_puts
        jsr print
        .byte " ===", 13, 10, 0
        lda #0                      ; V0 = total
        sta V0
        sta V0+1
@l:     lda #<ibuf
        ldx #>ibuf
        jsr pushax
        lda #16
        ldx #0
        jsr _mfs_read
        sta tmp2                    ; n
        cmp #0
        beq @fin
        lda V0
        ldx V0+1
        jsr hex16
        jsr print
        .byte ": ", 0
        ldy #0
@hx:    lda ibuf,y
        jsr hex8
        jsr space
        iny
        cpy tmp2
        bne @hx
        jsr pad16
        jsr bars
        lda V0
        clc
        adc tmp2
        sta V0
        bcc @t
        inc V0+1
@t:     lda V0+1                    ; total >= 256: cortar
        beq @l
        jsr print
        .byte "...(", 0
        lda V0
        ldx V0+1
        jsr dec16
        jsr print
        .byte " bytes mostrados)", 13, 10, 0
@fin:   jmp _mfs_close
s_ucat: .byte "Uso: CAT nombre", 0

; ---------------------------------------------------------------------------
; SDFMT
; ---------------------------------------------------------------------------
c_sdfmt:
        jsr print
        .byte "Formateando SD...", 13, 10, 0
        jsr _mfs_format
        cmp #0
        bne @e
        jsr print
        .byte "OK: SD formateada", 0
        jmp newline
@e:     pha
        jsr print
        .byte "Error: ", 0
        pla
        jmp hexnl

; ---------------------------------------------------------------------------
; XRECV [dir]
; ---------------------------------------------------------------------------
c_xrecv:
        iny
        iny
        iny
        iny
        iny
        jsr hexA
        jsr def800
        jsr print
        .byte "Listo para XMODEM en $", 0
        jsr hexA0
        jsr print
        .byte 13, 10, "Inicie transferencia...", 13, 10, 0
        lda A0
        ldx A0+1
        jsr _xmodem_receive
        sta L0                      ; bytes (int)
        stx L0+1
        jsr pause                   ; pausa y vaciar la UART
@fl:    jsr _uart_rx_ready
        cmp #0
        beq @v
        jsr _uart_getc
        jmp @fl
@v:     lda L0+1                    ; bytes > 0 (con signo)
        bmi @err
        ora L0
        beq @err
        jsr print
        .byte 13, 10, "OK: ", 0
        jsr decL0
        jsr print
        .byte " bytes ($", 0
        jsr hexL0
        jsr print
        .byte ") en $", 0
        jsr hexA0
        jsr print
        .byte " -$", 0
        jsr hexend
        jsr newline
        jmp setlastA0
@err:   jsr print
        .byte 13, 10, "Error XMODEM: ", 0
        lda #0                      ; (uint8)(-bytes)
        sec
        sbc L0
        jmp hexnl

; ---------------------------------------------------------------------------
; autoboot: carga y ejecuta el archivo que nombra BOOT.INI (salvo que el
; bit 0 de $C004 lo impida)
; ---------------------------------------------------------------------------
autoboot:
        lda SYSFLAGS
        and #$01
        beq @try
        rts
@try:   ldx #8                      ; "BOOT.INI"
@c1:    lda s_boot,x
        sta ibuf,x
        dex
        bpl @c1
        lda #<ibuf
        ldx #>ibuf
        jsr _mfs_open
        cmp #0
        beq @rd
        ldx #7                      ; "boot.ini"
@c2:    lda s_boot,x
        ora #$20
        sta ibuf,x
        dex
        bpl @c2
        lda #<ibuf
        ldx #>ibuf
        jsr _mfs_open
        cmp #0
        beq @rd
        rts
@rd:    lda #<ibuf
        ldx #>ibuf
        jsr pushax
        lda #12
        ldx #0
        jsr _mfs_read
        sta V0                      ; n
        jsr _mfs_close
        ldy V0
@tr:    lda #0                      ; terminar y quitar espacios del final
        sta ibuf,y
        tya
        beq @ret
        lda ibuf-1,y
        cmp #' '+1
        bcs @up
        dey
        bne @tr
        lda #0
        sta ibuf
@ret:   rts
@up:    dey                         ; a mayusculas
        lda ibuf,y
        jsr upper
        sta ibuf,y
        tya
        bne @up
        lda #$00                    ; cargar en $0800
        sta A0
        lda #$08
        sta A0+1
        lda #<ibuf
        ldx #>ibuf
        jsr load
        lda last_addr
        bne @f
        lda last_addr+1
        cmp #$08
        bne @f
        lda #$00
        ldx #$08
        jmp _mon_execute
@f:     rts
s_boot: .byte "BOOT.INI", 0
s_root: .byte "/", 0
