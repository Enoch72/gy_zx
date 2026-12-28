; =====================================================================
; ov_ui.asm - Overlay UI compresso LZ77 (org SLOT0 + $600 = $A020)
; Contiene title_screen, game_over_screen, solar_map_anim e testi titolo.
; Convive con ov_flyby ($9A20) dentro SLOT0 ($9A20-$B400).
; =====================================================================
        include "../build/ov_syms.asm"
        org SLOT0 + $600
        jp  title_screen        ; OV_UI + 0
        jp  ov_ui_noop          ; OV_UI + 3 (game_over_screen spostata in cold.asm)
        jp  solar_map_anim      ; OV_UI + 6
        jp  dsm_swap            ; OV_UI + 9 (alterna i 6 minipianeti su riga 18)
ov_ui_noop:     ret

title_screen:
        ld  a, 1
        ld  (ui_busy), a
        ld  (star_clip), a
        ld  hl, sr_title
        ld  (star_rects), hl
        ld  hl, txt_1up
        ld  bc, $0100           ; col 1, riga 0
        ld  a, $42              ; rosso brillante
        call print_at
        ld  hl, txt_toearth
        ld  bc, $1700           ; col 23, riga 0
        ld  a, $45
        call print_at
        ld  hl, txt_hi          ; HI record in alto al centro (magenta + giallo)
        ld  bc, $0B00
        ld  a, $43
        call print_at
        ld  de, $400E           ; riga 0, col 14: 6 cifre reali (HI 000000)
        ld  hl, hi_digits
        ld  b, 4
ts_hi:  ld  a, (hl)
        add a, '0'
        push hl
        push bc
        call print_char
        pop bc
        pop hl
        inc hl
        djnz ts_hi
        ld  a, '0'
        call print_char
        ld  a, '0'
        call print_char
        ld  bc, $0E00
        ld  de, $0601
        ld  a, $46
        call set_attr_rect
        call draw_logo          ; disegna logo corrente (tasto L commuta GYZX <-> Gyruss)
        ld  hl, txt_st1
        ld  bc, $0308
        ld  a, $47
        call print_at
        ld  hl, txt_st2
        ld  bc, $0309
        ld  a, $45
        call print_at
        ld  hl, txt_st3
        ld  bc, $060A
        ld  a, $46
        call print_at
        ld  c, 13               ; rotta del sistema solare alle righe 13..15
        call draw_solar_map
        ld  hl, txt_ctrl
        ld  bc, $0512           ; riga 18
        ld  a, $45
        call print_at
        ld  hl, txt_start
        ld  bc, $0615           ; riga 21
        ld  a, $46
        call print_at
        call ts_noay_msg        ; se chip AY assente, mostra "AY RECOMMENDED"
        xor a
        ld  (ts_cnt), a
ts_up:  call ts_step
        jr  nz, ts_up           ; aspetta rilascio SPAZIO
ts_loop:
        call ts_step
        jr  z, ts_loop
        xor a
        ld  (star_clip), a
        ld  (ui_busy), a
        ret

ts_step:
        call wait_vblank
        call dsm_swap           ; alterna i 6 minipianeti a 2 colori su riga 13
        call update_points
        call show_fps
        ld  hl, ts_cnt
        inc (hl)
        ld  a, (hl)
        and 16
        ld  a, $46
        jr  z, ts_vis
        xor a
ts_vis: ld  bc, $0615
        ld  de, $1401
        call set_attr_rect
        ld  a, $7F
        in  a, ($FE)
        cpl
        and 1
        ret


txt_1up:        db "1UP", 0
txt_toearth:    db "TO EARTH", 0
txt_st1:        db "2 BILLION MILES FROM EARTH", 0
txt_st2:        db "FIGHT THROUGH THE PLANETS", 0
txt_st3:        db "AND RETURN TO EARTH!", 0
txt_ctrl:       db "Z/X:ROT M:FIRE S:STARS", 0
txt_start:      db "PRESS SPACE TO START", 0


; --- Animazione mappa solare: freccia dal pianeta precedente a quello raggiunto ---
; Su Nettuno (planet=0) parte dall'estrema sinistra (col 0 -> 3)
solar_map_anim:
        ld  b, 0                ; azzera righe 18..20 (y=144..167): rimuove stelle gia' presenti!
        ld  c, 144
        ld  d, 32
        ld  e, 24
        call clear_box
        ld  c, 18
        call draw_solar_map
        ld  a, (planet)
        or  a
        jr  nz, sma_prev
        ld  b, 0                ; Nettuno: entra da sinistra
        ld  d, 3
        jr  sma_mv
sma_prev:
        dec a                   ; pianeta precedente -> attuale (5 colonne)
        ld  b, a
        add a, a
        add a, a
        add a, b
        add a, 3
        ld  b, a
        ld  d, 5
sma_mv: push bc
        push de
        ld  bc, $0013           ; riga 19 intera giallo brillante ($46) per scroll fluido
        ld  de, $2001
        ld  a, $46
        call set_attr_rect
        pop de
        pop bc
        push de                 ; print_at dentro sma_arrow sovrascrive D (colonne da shiftare)!
        call sma_arrow          ; disegna la freccia nella colonna iniziale B
        pop de
        ld  a, d                ; D colonne * 8 pixel = D*8 shift da 1 bit
        add a, a
        add a, a
        add a, a
        ld  e, a
sma_px: push de
        ld  b, 2                ; 2 frame/pixel = ~1.6 s su 5 colonne
        call sma_wait
        ld  h, $50              ; scanline 0..7 di riga 19 ($5060..$5760)
        ld  c, 8
sma_r:  ld  l, $60
        ld  b, 32
        or  a                   ; Carry = 0: entra 0 da sinistra
sma_s:  rr  (hl)                ; sposta tutta la riga di 1 pixel verso destra
        inc l
        djnz sma_s
        inc h
        dec c
        jr  nz, sma_r
        pop de
        dec e
        jr  nz, sma_px
        ld  b, 55               ; tiene la freccia ferma sotto il pianeta raggiunto
        call sma_wait
        ld  a, 1                ; attiva Chance Stage dopo l'arrivo al pianeta
        ld  (chance_mode), a
        xor a
        ld  (chance_kills), a
        jp  chance_song_start   ; avvia melodia bonus a volume molto basso


txt_hi:         db "HI", 0

; --- Banner warp spostato prima di rows3d ($8F54-$8FFF) ---

; --- Mappa rotta solare a riga C (icone su C, tratteggio, sigle su C+2) ---
draw_solar_map:
        ld  a, c
        ld  (dsm_row), a
        xor a
dsm_loop:
        push af
        ld  b, a
        add a, a
        add a, a
        add a, b                ; * 5
        add a, 3
        ld  b, a                ; col = 3 + i*5
        ld  a, (dsm_row)
        ld  c, a
        pop af
        push af
        push bc
        call get_pl_mini
        pop bc
        push bc
        ld  a, c
        add a, a
        add a, a
        add a, a
        ld  c, a
        ld  de, $0108
        call blit_box
        pop bc
        pop af
        push af
        push bc
        call get_pl_attr_a
        ld  de, $0101
        call set_attr_rect
        pop bc
        pop af
        push af
        push bc
        cp  5
        jr  z, dsm_no_dash
        inc b
        inc b
        ld  hl, txt_dash
        ld  a, $45
        call print_at
dsm_no_dash:
        pop bc
        pop af
        push af
        dec b                   ; col - 1
        inc c
        inc c                   ; riga + 2
        call char_vram
        pop af
        push af
        push de
        add a, a
        add a, a                ; * 4 (primi 3 caratteri di pl_short)
        ld  e, a
        ld  d, 0
        ld  hl, pl_short
        add hl, de
        pop de
        ld  b, 3
dsm_ab: ld  a, (hl)
        push hl
        push bc
        call print_char
        pop bc
        pop hl
        inc hl
        djnz dsm_ab
        pop af
        inc a
        cp  6
        jr  nz, dsm_loop
        ret
dsm_row:        db 0

; Alterna a 50 Hz i 6 minipianeti 8x8 della mappa solare sulla riga (dsm_row)
; Usata sia da solar_map_anim (riga 18) sia da title_screen (riga 13)
dsm_swap:
        ld  a, (dsm_row)
        cp  18
        ld  hl, $505A           ; riga 18: bitmap $5040, attr $5A40
        ld  c, $43
        jr  z, dsw_row
        ld  hl, $4859           ; riga 13: bitmap $48A0, attr $59A0
        ld  c, $A3
dsw_row:
        ld  a, h
        ld  (dsw_bh+1), a
        ld  a, l
        ld  (dsw_ah+1), a
        ld  a, c
        add a, 30
        ld  (dsw_end+1), a
        ld  a, (ticks)
        rrca
        ld  hl, planets_sm
        ld  ix, pl_attr
        jr  nc, dsw_lp
        ld  hl, planets_sm2
        ld  ix, pl_attr2
dsw_lp:
dsw_bh: ld  d, $50              ; bitmap hi (patchato: $50 riga 18, $48 riga 13)
        ld  e, c
        ld  b, 8
dsw_r:  ld  a, (hl)
        ld  (de), a
        inc hl
        inc d
        djnz dsw_r
dsw_ah: ld  d, $5A              ; attr hi (patchato: $5A riga 18, $59 riga 13)
        ld  a, (ix+0)
        ld  (de), a
        inc ix
        ld  a, c
        add a, 5
        ld  c, a
dsw_end:
        cp  $43 + 30
        jr  nz, dsw_lp
        ret
