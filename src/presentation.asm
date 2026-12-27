; =====================================================================
; presentation.asm - HUD pianeti, banner warp, grafica grande e helper
; =====================================================================
WARP_STEPS      equ 150         ; durata transizione warp (3 s a 50 Hz)
ARRIVAL_FRAMES  equ 240         ; durata flyby cinematografico fluido (~4.8 s a 50 Hz)

; --- HUD pianeta e warp spostati prima di rows3d ($8F54-$8FFF) ---

; --- Schermata titolo stile arcade (in RAM permanente per il ritorno da Game Over) ---
OV_UI           equ SLOT0 + $600
ov_ui_load:
        ld  hl, ov_ui_lz
        ld  de, OV_UI
        di
        call lz77_unpack
        ei
        ret
ov_ui_lz:       incbin "ov_ui.lz"

sr_title:       db 0, 8, 0, 255
                db 24, 48, 48, 208
                db 64, 88, 24, 232
                db 104, 128, 16, 240
                db 144, 152, 40, 216
                db 168, 176, 48, 208
                db $FF

; Rotazione tangenziale stelle attorno a (128, 96), k = 1/32 (Opzione A)
; Input: IX = stella, A = ship_turn (+1 orario -> stelle antiorarie, -1 antiorario -> orarie)
; Output: Carry = uscita dallo schermo (da rigenerare). Conserva BC.
rot_star:
        push bc
        ld  c, a                ; C = +1 o -1
        ld  a, (ix+PT_Y+1)
        sub 96                  ; dy = y - 96
        bit 7, c
        jr  z, rs_x
        neg                     ; -dy se nave antioraria
rs_x:   call rs_mul8
        ld  e, (ix+PT_X)
        ld  d, (ix+PT_X+1)
        add hl, de
        ld  (ix+PT_X), l
        ld  (ix+PT_X+1), h

        ld  a, (ix+PT_X+1)
        sub 128                 ; dx = x - 128
        bit 7, c
        jr  nz, rs_y
        neg                     ; -dx se nave oraria (stelle antiorarie)
rs_y:   call rs_mul8
        ld  e, (ix+PT_Y)
        ld  d, (ix+PT_Y+1)
        add hl, de
        ld  (ix+PT_Y), l
        ld  (ix+PT_Y+1), h

        ; Controllo bordi (x: 8..247, y: 0..191, scritte in alto y < 24)
        ld  a, (ix+PT_X+1)
        ld  b, a
        sub 8
        cp  240
        jr  nc, rs_dead
        ld  a, (ix+PT_Y+1)
        cp  192
        jr  nc, rs_dead
        cp  24
        jr  nc, rs_ok
        ld  a, b
        sub 32
        cp  192
        jr  nc, rs_dead
rs_ok:
        ; Ruota anche la velocita' (PT_VX, PT_VY) con lo stesso k = 1/32 (HL << 3 -> H = HL/32)
        ld  l, (ix+PT_VY)
        ld  h, (ix+PT_VY+1)
        call rs_shr5
        bit 7, c
        jr  z, rs_vx
        neg
rs_vx:  call rs_s16
        ld  e, (ix+PT_VX)
        ld  d, (ix+PT_VX+1)
        add hl, de
        push de                 ; salva vx originale per calcolo dvy senza deriva
        ld  (ix+PT_VX), l
        ld  (ix+PT_VX+1), h

        pop hl                  ; HL = vx originale
        call rs_shr5
        bit 7, c
        jr  nz, rs_vy
        neg
rs_vy:  call rs_s16
        ld  e, (ix+PT_VY)
        ld  d, (ix+PT_VY+1)
        add hl, de
        ld  (ix+PT_VY), l
        ld  (ix+PT_VY+1), h

        pop bc
        or  a
        ret
rs_dead:
        pop bc
        scf
        ret
rs_shr5:                        ; A = signed8(HL / 32) tramite (HL << 3) >> 8
        add hl, hl
        add hl, hl
        add hl, hl
        ld  a, h
        ret
rs_s16:                         ; HL = signed8(A)
        ld  l, a
        rla
        sbc a, a
        ld  h, a
        ret
rs_mul8:                        ; HL = signed8(A) * 32 (x4 rispetto a prima: equiv. A/8 in 8.8)
        call rs_s16
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ret

random:                         ; A a caso; tocca solo HL
        ld  hl, (seed)
        ld  a, h
        rra
        ld  a, l
        rra
        xor h
        ld  h, a
        ld  a, l
        rra
        ld  a, h
        rra
        xor l
        ld  l, a
        xor h
        ld  h, a
        ld  (seed), hl
        ret

; --- Game Over con auto-ritorno al titolo dopo 10 s (500 frame) o SPAZIO ---
; --- Effetto "pew" breve per sparo giocatore (non interrompe esplosioni/warp/fanfara) ---
ay_fire_step:
        dec (hl)
        ld  a, 4
        sub (hl)
        rlca
        rlca
        rlca
        rlca
        add a, 44               ; sale rapido di periodo (tono scende: classico "pew")
        ld  e, a
        ld  a, 2
        call ay_write
        ld  e, 0
        ld  a, 3
        call ay_write
        ld  e, 9
        ld  d, %00111000
        jp  ay_b_write

; Breve "clink" metallico quando un colpo colpisce l'asteroide (non si distrugge)
ay_sfx_clink:
        push af
        ld  a, 2
        ld  (sfx_fire_cnt), a
        pop af
        ret
go_space:
        call wait_vblank
        ld  a, $7F
        in  a, ($FE)
        cpl
        and 1
        ret

; --- Punteggio decimale (4 cifre x 100 pt) e refresh stile geom_zx (1 riga/frame) ---
score_reset:
        ld  hl, score_digits
        xor a
        ld  (hl), a
        inc hl
        ld  (hl), a
        inc hl
        ld  (hl), a
        inc hl
        ld  (hl), a
        ld  (hud_row), a
        ld  (last_10k), a
        ld  (chance_mode), a
        ld  (chance_kills), a
        ret

; Input: A = centinaia di punti da aggiungere (1 = +100, 5 = +500, 10 = +1000)
add_score:
        push bc
        push hl
        ld  b, a
as_lp:  ld  hl, score_digits + 3
        ld  c, 4
as_inc: inc (hl)
        ld  a, (hl)
        cp  10
        jr  c, as_ok
        ld  (hl), 0
        dec hl
        dec c
        jr  nz, as_inc
as_ok:  djnz as_lp
        ; Aggiorna record HI se score > hi
        ld  hl, score_digits
        ld  de, hi_digits
        ld  b, 4
as_cmp: ld  a, (de)
        cp  (hl)
        jr  c, as_newhi
        jr  nz, as_done
        inc hl
        inc de
        djnz as_cmp
        jr  as_done
as_newhi:
        ld  hl, score_digits
        ld  de, hi_digits
        ld  bc, 4
        ldir
as_done:
        ; Vita extra 1UP ogni 30.000 pt (ogni +3 su score_digits[1], max 4 vite)
        ld  a, (score_digits + 1)
        ld  hl, last_10k
        sub (hl)
        cp  3
        jr  c, as_no1up
        add a, (hl)
        ld  (hl), a
        ld  hl, lives
        ld  a, (hl)
        cp  4                   ; max 4 vite (4 colonne protette in alto a sinistra)
        jr  nc, as_no1up
        inc (hl)
        call show_lives
        call ay_sfx_1up
as_no1up:
        pop hl
        pop bc
        ret

; Chiamata da show_fps (main_loop, warp, pause_2s, chance_end):
; riscrive sempre 1 scanline (0..6) di score (riga 2, col 26..31), tranne durante planet_arrival
; e controlla il tasto S per attivare/disattivare il fondo stellato
update_hud_row:
        ld  hl, (star_rects)
        ld  a, l
        cp  low sr_arrival
        jr  nz, uhr_nt
        ld  a, h
        cp  high sr_arrival
        ret z
uhr_nt: ld  a, l
        cp  low sr_title
        jr  nz, uhr_go
        ld  a, h
        cp  high sr_title
        ret z
uhr_go:
        ld  a, $FD              ; riga A-S-D-F-G, bit 1 = S
        in  a, ($FE)
        bit 1, a
        jr  nz, uhr_sr
        ld  hl, s_hold
        ld  a, (hl)
        or  a
        jr  nz, uhr_sk
        inc (hl)
        ld  hl, stars_on
        ld  a, (hl)
        xor 1
        ld  (hl), a
        call z, erase_all_stars
        jr  uhr_sk
uhr_sr: xor a
        ld  (s_hold), a
uhr_sk: ld  a, (hud_row)
        ld  c, a                ; C = scanline 0..6
        inc a
        cp  7
        jr  c, uhr_rk
        xor a
uhr_rk: ld  (hud_row), a
        ld  a, c
        add a, 16               ; riga 2 = y 16..22
        ld  h, high Y_LO
        ld  l, a
        ld  e, (hl)
        inc h
        ld  d, (hl)
        ld  a, e
        or  26                  ; col 26..31: 6 cifre reali (es. 000100)
        ld  e, a                ; DE = VRAM scanline C
        ld  hl, score_digits
        ld  b, 4
uhr_dg: push bc
        push hl
        ld  a, (hl)             ; 0..9 -> indice font_data: digit * 7 + 182 (26*7)
        call uhr_put
        pop hl
        inc hl
        pop bc
        djnz uhr_dg
        xor a                   ; due '0' finali fissi (centinaia reali)
        call uhr_put
        xor a
        call uhr_put
        ld  hl, $585A           ; score sempre giallo ($46) anche dopo esplosioni/proiettili
        ld  bc, $0646
        jp  ppa_fill

; Alterna il pianetino 8x8 al centro (col 15, riga 11, y=88..95) a 50 Hz fissi nell'ISR.
; Solo a 1 warp, senza banner (ui_busy=0) e fuori dal Game Over. Non tocca IX, IY, AF' o ombra.
mini_pl_isr:
        ld  a, (ui_busy)
        or  a
        ret nz
        ld  a, (game_over)
        or  a
        ret nz
        ld  a, (warps_left)
        dec a
        ret nz
        ld  a, (ticks)
        rrca                    ; Carry = bit 0 (alterna ogni frame @ 50 Hz)
        ld  a, (planet)
        ld  hl, planets_sm
        jr  nc, dcp_go
        add a, 6                ; offset in pl_attr2 (subito dopo pl_attr)
        ld  hl, planets_sm2
dcp_go: push af                 ; salva indice colore (planet o planet+6)
        push hl
        ld  a, (planet)
        add a, a
        add a, a
        add a, a
        ld  e, a
        ld  d, 0
        pop hl
        add hl, de
        ld  de, $486F           ; col 15, riga 11 (stessa cella, basta inc d!)
        ld  b, 8
dcp_lp: ld  a, (hl)
        ld  (de), a
        inc hl
        inc d
        djnz dcp_lp
        pop af
        call get_pl_attr_a
        ld  ($596F), a          ; attributo cella (col 15, riga 11)
        ret
uhr_put:
        ld  l, a
        ld  h, 0
        ld  a, l
        add a, a
        add a, a
        add a, a
        sub l                   ; * 7
        add a, c                ; + riga 0..6
        ld  l, a
        push bc
        ld  bc, font_data + 26 * 7
        add hl, bc
        pop bc
        ld  a, (hl)
        ld  (de), a
        inc e
        ret


; --- Helper comuni ---
cls_and_stars:
        ld  hl, $4000
        ld  de, $4001
        ld  bc, $17FF
        ld  (hl), 0
        ldir
        call clear_attrs
        ld  hl, points
        ld  de, points + 1
        ld  bc, STARS_N * PT_SIZE - 1
        ld  (hl), 0
        ldir
        jp  points_init

clear_all_shots:
        ld  hl, shots
        ld  de, shots + 1
        ld  bc, shots_end - shots - 1
        ld  (hl), 0
        ldir
        ret

; B = col, C = riga char, HL = stringa, A = attr
print_at:
        push af
        push bc
        push hl
        call char_vram
        pop hl
        call print
        pop bc
        ld  a, e
        and 31
        sub b
        ld  d, a
        ld  e, 1
        pop af
        jp  set_attr_rect

print_pl_name:
        push af
        push bc
        ld  e, a
        ld  d, 0
        ld  hl, pl_names
        add hl, de
        add hl, de
        ld  e, (hl)
        inc hl
        ld  h, (hl)
        ld  l, e
        pop bc
        pop af
        push af
        push hl
        call get_pl_attr_a
        pop hl
        call print_at
        pop af
        ret

get_pl_attr:
        ld  a, (planet)
get_pl_attr_a:
        ld  e, a
        ld  d, 0
        ld  hl, pl_attr
        add hl, de
        ld  a, (hl)
        ret

get_pl_mini:
        add a, a
        add a, a
        add a, a
        ld  e, a
        ld  d, 0
        ld  hl, planets_sm
        add hl, de
        ret

pl_name_len:
        ld  e, a
        ld  d, 0
        ld  hl, pl_lens
        add hl, de
        ld  c, (hl)
        ret

; B = col, C = riga char (0..23) -> DE = indirizzo video
char_vram:
        ld  a, c
        add a, a
        add a, a
        add a, a
        ld  l, a
        ld  h, high Y_LO
        ld  e, (hl)
        inc h
        ld  d, (hl)
        ld  a, e
        or  b
        ld  e, a
        ret

; HL = sorgente, B = col, C = riga pixel, D = byte/riga, E = righe pixel
blit_box:
        ld  a, d
        ld  (bb_w+1), a
bb_row: push bc
        push de
        push hl
        ld  h, high Y_LO
        ld  l, c
        ld  a, (hl)
        or  b
        inc h
        ld  d, (hl)
        ld  e, a
        pop hl
bb_w:   ld  bc, 0
        ldir
        pop de
        pop bc
        inc c
        dec e
        jr  nz, bb_row
        ret

; B = col, C = riga pixel, D = byte/riga, E = righe pixel
clear_box:
cb_row: push bc
        push de
        ld  h, high Y_LO
        ld  l, c
        ld  a, (hl)
        or  b
        inc h
        ld  h, (hl)
        ld  l, a
        xor a
cb_col: ld  (hl), a
        inc l
        dec d
        jr  nz, cb_col
        pop de
        pop bc
        inc c
        dec e
        jr  nz, cb_row
        ret

; B = col, C = riga char, D = larghezza, E = altezza, A = attributo
set_attr_rect:
        push af
        ld  a, c
        add a, a
        add a, a
        add a, a
        ld  l, a
        ld  h, $58 / 4
        add hl, hl
        add hl, hl
        ld  a, l
        or  b
        ld  l, a
        pop af
sar_row:
        push hl
        ld  b, d
sar_col:
        ld  (hl), a
        inc l
        djnz sar_col
        pop hl
        ld  bc, 32
        add hl, bc
        dec e
        jr  nz, sar_row
        ret

; B = x, C = y -> Carry = punto nascosto sotto una scritta/grafica di (star_rects)
check_star_rects:
        ld  hl, (star_rects)
csr_loop:
        ld  a, (hl)
        cp  $FF
        ret z
        inc hl
        ld  a, c
        cp  (hl)
        jr  nc, csr_skip3
        dec hl
        cp  (hl)
        inc hl
        jr  c, csr_skip3
        inc hl
        ld  a, b
        cp  (hl)
        jr  c, csr_skip2
        inc hl
        cp  (hl)
        ret c
        inc hl
        jr  csr_loop
csr_skip3:
        inc hl
csr_skip2:
        inc hl
        inc hl
        jr  csr_loop

; --- Dati e tabelle ---
ts_cnt:         db 0
star_rects:     dw 0

sr_warp:        db 88, 96, 56, 200, $FF
sr_arrival:     db 32, 48, 0, 255
                db 80, 104, 112, 144
                db 144, 168, 16, 240
                db $FF

pl_attr:        db $45, $05, $46, $05, $42, $41
pl_attr2:       db $41, $47, $47, $42, $46, $44  ; colori secondari (maschera buchi interni)
planets_sm2:    ; 6 maschere 8x8 esatte dei buchi interni di src/planets_sm.bin
        db $00, $04, $28, $00, $30, $42, $00, $00 ; neptune (blu)
        db $00, $00, $08, $14, $28, $10, $00, $00 ; uranus  (bianco)
        db $00, $00, $00, $10, $08, $00, $00, $00 ; saturn  (bianco)
        db $00, $24, $3C, $04, $34, $00, $00, $00 ; jupiter (rosso)
        db $00, $00, $34, $08, $60, $20, $08, $00 ; mars    (giallo)
        db $00, $0C, $58, $10, $4C, $72, $24, $00 ; earth   (verde)
pl_short:       db "NEPTURANSATUJUPIMARSEART"
pl_abbr:        db "NEPURASATJUPMAREAR"
pl_lens:        db 7, 6, 6, 7, 4, 5
pl_names:       dw pn_0, pn_1, pn_2, pn_3, pn_4, pn_5
pn_0:           db "NEPTUNE", 0
pn_1:           db "URANUS", 0
pn_2:           db "SATURN", 0
pn_3:           db "JUPITER", 0
pn_4:           db "MARS", 0
pn_5:           db "EARTH", 0

pl64_ptr:       dw pl64_0, pl64_1, pl64_2, pl64_3, pl64_4, pl64_5

txt_wrp:        db "WRP", 0
txt_warp1:      db " WARP TO ", 0
txt_warps:      db " WARPS TO ", 0
txt_arrived:    db "ARRIVED AT ", 0
txt_next:       db "NEXT: ", 0
txt_cleared:    db "SOLAR SYSTEM CLEARED!", 0
txt_dash:       db "--", 0
txt_marker:     db "^", 0

pl64_5:         incbin "pl64_5.lz"
ship_sprites:   incbin "ship_dedup.bin"  ; 17 pose uniche x 30 B = 510 B (RAM veloce!)
ship_buf:       ds 45
ship_buf_pos:   db $FF          ; ultimo ship_pos gia' shiftato in ship_buf
; Input: HL = entry ship_tab (dw ptr, db col|(shift<<5), db row)
; Output: HL = ship_buf (shiftato in cache solo al cambio ship_pos), B = col (0..31), C = riga
dsh_shift:
        ld  e, (hl)
        inc hl
        ld  d, (hl)
        inc hl
        ld  a, (hl)             ; colonna (bit 0..4) | shift destro (bit 5..7)
        inc hl
        ld  c, (hl)             ; riga superiore
        push af
        and 31
        ld  b, a
        pop af
        rlca
        rlca
        rlca
        and 7
        ex  de, hl              ; HL = ship_sprites + pose*30
        ld  d, a                ; D = shift (0..7)
        ld  a, (ship_pos)
        ld  e, a
        ld  a, (ship_buf_pos)
        cp  e
        jr  nz, dsh_do
        ld  hl, ship_buf
        ret
dsh_do: ld  a, e
        ld  (ship_buf_pos), a
dsh_to_buf:
        push bc
        ld  a, d
        ld  e, a
        add a, a
        add a, e
        add a, a                ; *6 (ogni step: srl a; rr c; rr b = 6 B)
        ld  e, a
        ld  a, 42
        sub e
        ld  (dtb_jp+1), a
        ld  de, ship_buf
        ld  a, 15
dtb_rl: ex  af, af'
        push bc
        ld  a, (hl)
        inc hl
        ld  c, (hl)
        inc hl
        ld  b, 0
dtb_jp: jr  dtb_sh7
dtb_sh7:
        rept 7
        srl a
        rr  c
        rr  b
        endm
        ex  de, hl              ; HL = ship_buf, DE = sprite
        ld  (hl), a
        inc hl
        ld  (hl), c
        inc hl
        ld  (hl), b
        inc hl
        ex  de, hl              ; HL = sprite, DE = ship_buf
        pop bc
        ex  af, af'
        dec a
        jr  nz, dtb_rl
        pop bc
        ld  hl, ship_buf
        ret
; Entry per satelliti (dsh_place): HL = sprite raw (30 B), B = col (0..31), C = riga top, D = shift (0..7)
dsh_place:
        ld  a, d
        ld  (dsh_sh_val), a
        ld  a, (ix+EN_OSIZE)
        cp  2
        jr  nz, dsh_far
        ld  a, c
        sub (ix+EN_OY)
        jr  nc, dsh_dy
        neg
dsh_dy: cp  15
        jr  nc, dsh_far
        ld  a, b
        sub (ix+EN_OCOL)
        jr  nc, dsh_dc
        neg
dsh_dc: cp  3
        jr  c, dsh_near
dsh_far:
        push hl
        push bc
        call clear_old
        pop bc
        pop hl
        call dsh_blit
        jr  dsh_st
dsh_near:
        call dsh_blit
        ld  a, c
        sub (ix+EN_OY)
        jr  z, dsh_cl
        ld  e, (ix+EN_OY)
        jr  nc, dsh_dr
        neg
        ld  d, a
        ld  a, e
        add a, 15
        sub d
        ld  e, a
        ld  a, d
dsh_dr: call clear_rows
dsh_cl: ld  a, b
        sub (ix+EN_OCOL)
        ld  e, (ix+EN_OCOL)
        jr  z, dsh_st
        jr  nc, dsh_dc2
        neg
        ld  d, a
        ld  a, e
        add a, 3
        sub d
        ld  e, a
        ld  a, d
dsh_dc2:
        ld  d, 15
        call clear_cols
dsh_st: ld  (ix+EN_OSIZE), 2
        ld  (ix+EN_OCOL), b
        ld  (ix+EN_OY), c
        ret

; Shift diretto 15 righe x 3 byte -> VRAM, unrollato (0 buffer), gestisce (pl_flip) e clip >= 192
; Input: HL = sprite raw (30 B), B = col (0..31), C = riga top, (dsh_sc+1) = shift (0..7)
; Conserva BC e IX
dsh_blit:
        push bc
        ld  a, (dsh_sh_val)
        ld  e, a
        add a, a                ; *2
        add a, e                ; *3
        add a, a                ; *6 (ogni step: srl a; rr c; rr b = 6 B)
        ld  e, a
        ld  a, 42               ; 7 * 6
        sub e
        ld  (dsh_jp+1), a       ; offset in dsh_sh7 (0..42)
        ld  (dsh_fjp+1), a      ; stesso offset per il fast path
        ld  a, (pl_flip)
        or  a
        jr  nz, dsh_slow
        ld  a, c
        cp  177                 ; 100% in schermo (y..y+14 <= 190): 1 solo lookup + CELL_DOWN!
        jr  nc, dsh_slow
        ; --- Fast path: 1 lookup Y_LO/Y_HI iniziale + inc h / CELL_DOWN ---
        ld  d, high Y_LO
        ld  e, c
        ld  a, (de)
        or  b
        inc d
        ex  de, hl              ; DE = sprite, HL = Y_HI[c]
        ld  h, (hl)
        ld  l, a                ; HL = VRAM addr
        ex  de, hl              ; HL = sprite, DE = VRAM addr
        ld  a, 15
dsh_frl:
        ex  af, af'
        ld  a, (hl)
        inc hl
        ld  c, (hl)
        inc hl
        ld  b, a
        or  c
        ld  a, b
        ld  b, 0
        jr  z, dsh_fwr          ; riga vuota (0,0): salta shift!
dsh_fjp: jr dsh_fsh7
dsh_fsh7:
        rept 7
        srl a
        rr  c
        rr  b
        endm
dsh_fwr:
        ex  de, hl              ; HL = VRAM addr, DE = sprite
        ld  (hl), a
        inc l
        ld  (hl), c
        inc l
        ld  (hl), b
        dec l
        dec l
        inc h
        ld  a, h
        and 7
        jr  nz, dsh_fnx
        ld  a, l
        add a, 32
        ld  l, a
        jr  c, dsh_fnx
        ld  a, h
        sub 8
        ld  h, a
dsh_fnx:
        ex  de, hl              ; HL = sprite, DE = VRAM addr
        ex  af, af'
        dec a
        jr  nz, dsh_frl
        pop bc
        ret
dsh_slow:
        ld  a, (pl_flip)
        or  a
        ld  a, 1
        jr  z, dsh_f0
        ld  a, c
        add a, 14
        ld  c, a
        ld  a, -1
dsh_f0: ld  (dsh_step+1), a
        ld  a, 15
dsh_rl: ex  af, af'
        ld  a, c
        cp  192
        jr  nc, dsh_sk
        ; DE = VRAM addr da Y_LO/Y_HI
        ld  d, high Y_LO
        ld  e, a
        ld  a, (de)
        or  b
        inc d
        ex  de, hl              ; DE = sprite, HL = Y_HI[C]
        ld  h, (hl)
        ld  l, a                ; HL = VRAM addr
        ex  de, hl              ; HL = sprite, DE = VRAM addr
        push bc
        ld  a, (hl)
        inc hl
        ld  c, (hl)
        inc hl
        ld  b, a
        or  c
        ld  a, b
        ld  b, 0
        jr  z, dsh_wr           ; riga vuota (0,0): salta tutti gli shift!
dsh_jp: jr  dsh_sh7             ; patchato: offset 0..42 (7..0 shift)
dsh_sh7:
        rept 7
        srl a
        rr  c
        rr  b
        endm
dsh_wr: ex  de, hl              ; HL = VRAM addr, DE = sprite
        ld  (hl), a
        inc l
        ld  (hl), c
        inc l
        ld  (hl), b
        ex  de, hl              ; HL = sprite
        pop bc
        jr  dsh_nx
dsh_sk: inc hl
        inc hl
dsh_nx: ld  a, c
dsh_step:
        add a, 1
        ld  c, a
        ex  af, af'
        dec a
        jr  nz, dsh_rl
        pop bc
        ret
stars_on:       db 1            ; 1 = stelle attive, 0 = disattivate (tasto S)
s_hold:         db 0

; Cancella subito a schermo le 12 stelle quando l'utente le disattiva (tasto S)
erase_all_stars:
        push ix
        ld  ix, points
        ld  b, STARS_N
eas_lp: push bc
        call pt_erase
        pop bc
        ld  de, PT_SIZE
        add ix, de
        djnz eas_lp
        pop ix
        ret

dsh_sh_val:     db 0
psst_px:
        call psst_adr
        cpl
        and (hl)
        ld  (hl), a
        ret
psst_set:
        call psst_adr
        or  (hl)
        ld  (hl), a
        ret
pa_st_ok:
        call pa_st_clip_sma     ; in high_end: protegge pianeti mappa solare (y=144..167)
        ret nc
        cp  48
        ret c
        cp  112
        ccf
        ret c
        ld  a, e
        cp  88
        ret c
        cp  168
        ccf
        ret

; --- Font futuristico 7x7 (da geom_zx) ---
print_char_fut:
        cp  ' '
        jr  z, pcf_space
        cp  'Z' + 1
        jr  nc, pcf_sym
        cp  'A'
        jr  c, pcf_digit
        sub 'A'
        jr  pcf_idx
pcf_digit:
        cp  '0'
        jr  c, pcf_sym
        cp  ':'
        jr  z, pcf_colon
        jr  nc, pcf_sym
        sub '0' - 26
        jr  pcf_idx
pcf_colon:
        ld  a, 39
        jr  pcf_idx
pcf_sym:
        ld  b, 36
        cp  '!'
        jr  z, pcf_b
        inc b
        cp  '-'
        jr  z, pcf_b
        inc b
        cp  '/'
        jr  z, pcf_b
        ld  b, 40               ; '^'
pcf_b:  ld  a, b
pcf_idx:
        ld  l, a
        ld  h, 0
        ld  b, h
        ld  c, l
        add hl, hl              ; * 2
        add hl, hl              ; * 4
        add hl, hl              ; * 8
        or  a
        sbc hl, bc              ; * 7
        ld  bc, font_data
        add hl, bc
        push de
        ld  b, 7
pcf_row:
        ld  a, (hl)
        ld  (de), a
        inc hl
        inc d
        djnz pcf_row
        xor a
        ld  (de), a
        pop de
        inc e
        ret
pcf_space:
        push de
        ld  b, 8
        xor a
pcf_sp: ld  (de), a
        inc d
        djnz pcf_sp
        pop de
        inc e
        ret

; Aggiorna 1x/frame i gate SMC di sh_chk_row11 / sh_addr_row11 ($C9=ret off, $00=nop on)
sync_row11_guard:
        ld  a, (ui_busy)
        or  a
        ld  a, $C9
        jr  z, srg_set
        xor a
srg_set:
        ld  (r11_gate), a
        ld  (r11_agate), a
        ret

; Bonus eliminazione squadriglia completa (+1000 pt, come nell'arcade Gyruss)
chk_squad_bonus:
        ld  a, (chance_mode)
        or  a
        jr  z, csb_norm
        ld  hl, chance_kills
        inc (hl)
        ret                     ; niente bonus squadriglia nel Chance Stage (PERFECT totale = 10000)
csb_norm:
        ld  c, (ix+EN_SQUAD)
        ld  a, c
        or  a
        ret z
        ld  hl, enemies
        ld  de, EN_SQUAD
        ld  b, MAX_ENEMIES
csb_lp: ld  a, (hl)             ; EN_STATE != ST_DEAD?
        or  a
        jr  z, csb_nxt
        push hl
        add hl, de
        ld  a, (hl)
        pop hl
        cp  c
        ret z                   ; almeno una nave della stessa squadriglia ancora viva
csb_nxt:
        ld  a, l
        add a, EN_SIZE
        ld  l, a
        jr  nc, csb_nc
        inc h
csb_nc: djnz csb_lp
        ld  a, 10               ; +1000 pt bonus squadriglia! (senza effetto sonoro)
        jp  add_score

show_stage_banner:
        call sync_row11_guard
        ld  a, (chance_mode)
        or  a
        jp  z, show_warp_banner
        ld  hl, txt_chance
        ld  bc, $0A0B           ; col 10, riga 11 ("CHANCE STAGE")
        ld  a, $43              ; magenta brillante
        jp  print_at

txt_chance:     db "CHANCE STAGE", 0
txt_bonus:      db "BONUS 0000", 0
txt_perfect:    db "PERFECT ! 10000 PTS !", 0

; Suono evidente di vita extra (1UP): sfx_mode=3 (+1 ottava su ay_lvl_notes, 48 fr)
ay_sfx_1up:
        ld  a, 3
        ld  (sfx_mode), a
        ld  a, SFX_LVL_LEN
        ld  (sfx_lvl_cnt), a
        ret

; Percorso di uscita delle navi nel Chance Stage (non restano a centro schermo!)
chance_exit:
        ld  a, (ix+EN_OVER)     ; 1 = appena entrata, 0 = uscita completata
        or  a
        jr  z, ce_gone
        xor a
        ld  (ix+EN_OVER), a
        ld  (ix+EN_COUNT), 128  ; ~2.56 s verso l'esterno (ancora piu' lento e colpibile!)
        ld  (ix+EN_DR), $C0
        ld  (ix+EN_DR+1), a     ; +0.75 px/frame verso l'esterno
        ld  (ix+EN_DA), $80     ; curva dolce controllata: ±0.5 ang/frame (~90 gradi in 128 fr)
        ld  a, (ix+EN_SQUAD)
        and $55                 ; squadriglie alternate: +$0080 (orario) o -$0080 (antiorario)
        ld  c, 24               ; muso inclinato nella direzione effettiva di moto (~+34°)
        jr  z, ce_da            ; Carry=0 garantito da and $55!
        ld  a, $FF              ; -$0080
        ld  c, -24              ; muso inclinato ~-34°
ce_da:  ld  (ix+EN_DA+1), a
        ld  (ix+EN_HEAD), c
        ret                     ; Carry=0 (da and $55): continua a volare
ce_gone:
        ld  (ix+EN_STATE), ST_DEAD
        ld  hl, alive_n
        dec (hl)
        call clear_old
        scf                     ; Carry=1: rimossa senza esplosione ne' punti
        ret

ay_buzz_chk:
        ld  a, (bar1+EN_STATE)  ; se bar_state=0 anche bar1 e bar2 sono 0!
        ld  hl, bar2+EN_STATE
        and (hl)
        jr  z, abc_no
        ld  a, (bar_r+1)
        cp  22
        jp  nc, abe_vol
abc_no: ld  a, (abe_v+1)        ; decay graduale (-1/frame fino a 0, ~0.28 s)
        or  a
        jr  z, abc_fire
        dec a
        ld  (abe_v+1), a
        jp  abe_out
abc_fire:
        ld  hl, sfx_fire_cnt
        ld  a, (hl)
        or  a
        jp  nz, ay_fire_step
        jp  ay_after_buzz

font_data:      incbin "font.bin"
exp_recs:       ds EXP_N * EXP_SIZE
pt_phase:       db 0
seed:           dw $5A17
; Input: B = x, C = y. Output: DE = indirizzo, A = maschera
plot_addr:
        ld  h, high Y_LO
        ld  l, c
        ld  a, (hl)
        inc h
        ld  d, (hl)
        ld  h, high X_OFF
        ld  l, b
        or  (hl)
        ld  e, a
        inc h
        ld  a, (hl)
        ret
; Spostate da cold.asm (RAM veloce, zero ULA contention!)
sh_addr_row11:
        or  a                   ; Carry=0
r11_agate:
        ret                     ; patchato a nop ($00) quando banner attivo
        push af
        ld  a, h
        and $F8
        cp  $48
        jr  nz, sar_no
        ld  a, l
        sub $65                 ; riga 11, colonne 5..25 ($65..$79, 21 char: "PERFECT ! 10000 PTS !")
        cp  21
        jr  nc, sar_no
        pop af
        scf
        ret
sar_no: pop af
        or  a
        ret
sa_spring:
        ld  l, a
        rla
        sbc a, a
        ld  h, a
        add hl, hl
        add hl, hl
        add hl, hl
        ret
dsh_pose:
        sub 33                  ; meta' bassa (posti 33-95): dal basso in alto
        cp  63
        sbc a, a
        ld  (pl_flip), a
        ld  h, 0
        add hl, hl
        add hl, hl
        ld  a, h
        add a, high ship_tab
        ld  h, a
        ret
ba_col_chk:
        ld  a, (bar_r+1)
        sub SHIP_R - 8
        cp  30                  ; r in 76..105 (copre il passaggio del centro dell'arco a r=84!)
        jr  nc, bcc_end
        ld  a, (ship_pos)
        add a, a
        ld  hl, bar_a
        sub (hl)
        add a, BAR_HALF + 4
        cp  (BAR_HALF + 4) * 2 + 1
        jr  nc, bcc_end
        call hit_ship
        ret c
bcc_end:
        ld  a, (bar_r+1)
        cp  BAR_END + 10        ; 102: spegne la barriera solo dopo che l'arco ha attraversato r=84
        ccf
        ret
; Decide ingresso iniziale dal centro/pianeta (Carry=1) o dall'esterno (Carry=0)
; Terra (planet>=5) -> 100% dal centro; tutti i primi ingressi restano innocui (EN_OVER=1)
sse_pick_ctr:
        ld  a, (planet)
        cp  5
        ccf
        ret c                   ; Terra: 100% dal centro
        ld  l, a
        ld  h, 0
        ld  de, atk_prob
        add hl, de
        ld  c, (hl)
        call random
        cp  c                   ; Carry=1 se random < atk_prob[planet]
        ret
atk_prob:
        db 32, 64, 128, 192, 224 ; ~12%, 25%, 50%, 75%, 88% (Terra=5 -> 100%)
