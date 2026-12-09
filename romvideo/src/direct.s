; GENERADO por scripts/gen_romvideo.py: no editar a mano
; Sin parametros en la pila: la llamada va directa a la ROM (0 bytes)
        .export _vc_wait_ready          := $BE43
        .export _vc_wait_vblank         := $BE46
        .export _vc_wait_vblank_end     := $BE49
        .export _vc_status              := $BE4C
        .export _vc_wait_setup          := $BE4F
        .export _vc_clear_vram          := $BE52
        .export _vc_text_init           := $BE55
        .export _vc_clear_attr          := $BE58
        .export _vc_clear_bg_patterns   := $BE5B
        .export _vc_clear_spr_patterns  := $BE5E
        .export _vc_clear_oam           := $BE61
        .export _vc_solid_hit           := $BE64
        .export _vc_set_font_color      := $BE67
        .export _vc_fill_tilemap        := $BE6A
        .export _vc_copy_tilemap        := $BE6D
        .export _vc_copy_attr           := $BE70
        .export _vc_blit_screen         := $BE73
        .export _vc_set_scroll_x        := $BE76
        .export _vc_set_scroll_y        := $BE79
        .export _vc_pal_ptr             := $BE7C
        .export _vc_set_bgcolor         := $BE7F
        .export _vc_sprite_disable      := $BE82
        .export _vc_line_scroll_enable  := $BEDF
        .export _vc_oam_commit          := $BEEE
        .export _vc_irq_install         := $BDC3
        .export _vc_irq_remove          := $BDC6
        .export _vc_wait_frame          := $BDC9
        .export _vc_spr_hit             := $BDCF
        .export _vc_fade                := $BDD2
        .export _vc_fade_out            := $BDD5
        .export _vc_fade_in             := $BDD8
        .export _vc_vram_step           := $BDDE
; Variables de la ROM en direcciones fijas (v3.9.0)
        .export _vc_frames              := $0770
        .export _vc_fade_level          := $0771
