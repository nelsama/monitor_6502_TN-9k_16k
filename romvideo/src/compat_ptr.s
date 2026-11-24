; Simbolo historico 'ptr' (2 B de ZP), como en videocore-6502-cc65.
; Solo se enlaza si algun juego lo importa.
        .exportzp ptr
        .segment "ZEROPAGE"
ptr:    .res 2
