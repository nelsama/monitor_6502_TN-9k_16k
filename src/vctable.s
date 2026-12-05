; GENERADO por scripts/gen_romvideo.py: no editar a mano
; Tabla de saltos de video, fija en $BE40 (firma "VC" + version)
.segment "VCTAB"
        .byte "VC", 4
        .import _vc_wait_ready
        jmp _vc_wait_ready              ; $BE43
        .import _vc_wait_vblank
        jmp _vc_wait_vblank             ; $BE46
        .import _vc_wait_vblank_end
        jmp _vc_wait_vblank_end         ; $BE49
        .import _vc_status
        jmp _vc_status                  ; $BE4C
        .import _vc_wait_setup
        jmp _vc_wait_setup              ; $BE4F
        .import _vc_clear_vram
        jmp _vc_clear_vram              ; $BE52
        .import _vc_text_init
        jmp _vc_text_init               ; $BE55
        .import _vc_clear_attr
        jmp _vc_clear_attr              ; $BE58
        .import _vc_clear_bg_patterns
        jmp _vc_clear_bg_patterns       ; $BE5B
        .import _vc_clear_spr_patterns
        jmp _vc_clear_spr_patterns      ; $BE5E
        .import _vc_clear_oam
        jmp _vc_clear_oam               ; $BE61
        .import _vc_solid_hit
        jmp _vc_solid_hit               ; $BE64
        .import _vc_set_font_color
        jmp _vc_set_font_color          ; $BE67
        .import _vc_fill_tilemap
        jmp _vc_fill_tilemap            ; $BE6A
        .import _vc_copy_tilemap
        jmp _vc_copy_tilemap            ; $BE6D
        .import _vc_copy_attr
        jmp _vc_copy_attr               ; $BE70
        .import _vc_blit_screen
        jmp _vc_blit_screen             ; $BE73
        .import _vc_set_scroll_x
        jmp _vc_set_scroll_x            ; $BE76
        .import _vc_set_scroll_y
        jmp _vc_set_scroll_y            ; $BE79
        .import _vc_pal_ptr
        jmp _vc_pal_ptr                 ; $BE7C
        .import _vc_set_bgcolor
        jmp _vc_set_bgcolor             ; $BE7F
        .import _vc_sprite_disable
        jmp _vc_sprite_disable          ; $BE82
        .import _vc_cell
        jmp _vc_cell                    ; $BE85
        .import _vc_set_raster
        jmp _vc_set_raster              ; $BE88
        .import _vc_pal_set
        jmp _vc_pal_set                 ; $BE8B
        .import _vc_pal_load_bg
        jmp _vc_pal_load_bg             ; $BE8E
        .import _vc_pal_load_spr
        jmp _vc_pal_load_spr            ; $BE91
        .import _vc_free_cell
        jmp _vc_free_cell               ; $BE94
        .import _vc_sprite_set
        jmp _vc_sprite_set              ; $BE97
        .import _vc_set_band2_scroll
        jmp _vc_set_band2_scroll        ; $BE9A
        .import _vc_set_band3_scroll
        jmp _vc_set_band3_scroll        ; $BE9D
        .import _vc_pal_set_bg
        jmp _vc_pal_set_bg              ; $BEA0
        .import _vc_pal_set_spr
        jmp _vc_pal_set_spr             ; $BEA3
        .import _vc_put_cell
        jmp _vc_put_cell                ; $BEA6
        .import _vc_put_char
        jmp _vc_put_char                ; $BEA9
        .import _vc_put_attr
        jmp _vc_put_attr                ; $BEAC
        .import _vc_put_str
        jmp _vc_put_str                 ; $BEAF
        .import _vc_oam_put
        jmp _vc_oam_put                 ; $BEB2
        .import _vc_box_overlap
        jmp _vc_box_overlap             ; $BEB5
        .import _vc_write
        jmp _vc_write                   ; $BEB8
        .import _vc_load_bg_pattern
        jmp _vc_load_bg_pattern         ; $BEBB
        .import _vc_load_spr_pattern
        jmp _vc_load_spr_pattern        ; $BEBE
        .import _vc_pal_load
        jmp _vc_pal_load                ; $BEC1
        .import _vc_set_cell_attr
        jmp _vc_set_cell_attr           ; $BEC4
        .import _vc_put_str_pal
        jmp _vc_put_str_pal             ; $BEC7
        .import _vc_load_tiles
        jmp _vc_load_tiles              ; $BECA
        .import _vc_sprite_move
        jmp _vc_sprite_move             ; $BECD
        .import _vc_box_contains
        jmp _vc_box_contains            ; $BED0
        .import _vc_sprite16_set
        jmp _vc_sprite16_set            ; $BED3
        .import _vc_box_from_sprite
        jmp _vc_box_from_sprite         ; $BED6
        .import _vc_load_bg_pattern_bank
        jmp _vc_load_bg_pattern_bank    ; $BED9
        .import _vc_load_tiles_bank
        jmp _vc_load_tiles_bank         ; $BEDC
        .import _vc_line_scroll_enable
        jmp _vc_line_scroll_enable      ; $BEDF
        .import _vc_oam_dma
        jmp _vc_oam_dma                 ; $BEE2
        .import _vc_line_scroll_fill
        jmp _vc_line_scroll_fill        ; $BEE5
        .import _vc_line_scroll_set
        jmp _vc_line_scroll_set         ; $BEE8
        .import _vc_line_scroll_load
        jmp _vc_line_scroll_load        ; $BEEB
        .import _vc_oam_commit
        jmp _vc_oam_commit              ; $BEEE
; entradas reservadas: no hacen nada
        .repeat 5
        jmp reserved
        .endrepeat
.segment "CODE"
reserved:
        rts
