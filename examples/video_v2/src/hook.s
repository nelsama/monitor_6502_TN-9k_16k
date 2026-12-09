; hook.s - rutina de la IRQ de linea de la prueba: solo cuenta.
; Corre dentro de la IRQ (la ROM ya guardo A, X e Y): sin runtime de cc65.
        .export _hook, _hook_cuenta

        .bss
_hook_cuenta:   .res 1

        .code
_hook:  inc _hook_cuenta
        rts
