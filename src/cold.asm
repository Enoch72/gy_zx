; =====================================================================
; cold.asm - Codice usato di rado, nella memoria contesa
; =====================================================================
; Partita nuova: schermo, nave, vite. Il livello lo prepara next_level
new_game:
        ld  hl, $4000
        ld  de, $4001
        ld  bc, $17FF
        ld  (hl), 0
        ldir
        call clear_attrs
        xor a
        ld  (level), a
        ld  (planet), a
        ld  (after_earth), a
        ld  (double), a
        ld  (game_over), a
        ld  (ship_dead), a
        ld  (ship_inv), a
        ld  a, 3                ; primo next_level porta a 2 WARPS TO NEPTUNE
        ld  (warps_left), a
        ld  a, LIVES
        ld  (lives), a
        ld  a, 64
        ld  (ship_pos), a       ; nave in basso
        call clear_entities
        ld  hl, beam_hist
        ld  de, beam_hist + 1
        ld  bc, BEAM_N * 3 - 1
        ld  (hl), 0
        ldir
        ld  hl, shots
        ld  de, shots + 1
        ld  bc, shots_end - shots - 1
        ld  (hl), 0
        ldir
        ld  hl, points
        ld  de, points + 1
        ld  bc, STARS_N * PT_SIZE - 1
        ld  (hl), 0
        ldir
        call score_reset
        call objs_wait_init
        jp  points_init

; Fine livello: via satelliti, asteroide, barriera e spari nemici (i timer continuano tra i warp)
objects_off:
        call sats_off
        xor a
        ld  (sat_state), a
        ld  ix, asteroid
        ld  (ix+EN_STATE), 0
        call clear_old
        call bar_off
        ld  hl, shots + PSHOTS * SH_SIZE
        ld  de, SH_SIZE
        ld  b, ESHOTS
oo_shot:
        ld  a, (hl)
        or  a
        jr  z, oo_next
        ld  (hl), SH_KILL
oo_next:
        add hl, de
        djnz oo_shot
        ret

sats_off:
        ld  a, 4
        ld  (sat_state), a
        ld  ix, sats
        ld  b, 3
so_loop:
        push bc
        ld  (ix+EN_STATE), 0
        call clear_old
        ld  de, EN_SIZE
        add ix, de
        pop bc
        djnz so_loop
        ret

; game_over_screen spostata in presentation.asm (RAM permanente, libera spazio in contended)

; --- Sequenza di avvicinamento al pianeta raggiunto (nella contesa) ---
; Decomprime overlay flyby/warp_approach in SLOT0 ($9A20)
ov_load:
        ld  hl, ov_flyby_lz
        ld  de, SLOT0
        di
        call lz77_unpack
        ei
        ret
ov_flyby_lz:    incbin "ov_flyby.lz"

; Azzera stato e ripristina attributi di tutte le 23 entita' (enemies..bar2)
; Necessaria dopo l'uso di enemies ($8800) come buffer temporaneo di decompressione!
clear_entities:
        ld  hl, enemies + EN_STATE
        ld  de, EN_SIZE
ng_none:
        ld  (hl), 0
        push hl
        ld  bc, EN_OSIZE
        add hl, bc
        ld  (hl), $FF
        pop hl
        add hl, de
        ld  a, l
        cp  low (bar2 + EN_SIZE)
        jr  nz, ng_none
        ld  a, h
        cp  high (bar2 + EN_SIZE)
        jr  nz, ng_none
        ld  a, $47
        ld  (ship_rec+EN_ATTR), a
        ld  (asteroid+EN_ATTR), a
        ld  a, $43              ; magenta: satelliti ed emettitori barriere
        ld  (sats+EN_ATTR), a
        ld  (sats+EN_SIZE+EN_ATTR), a
        ld  (sats+EN_SIZE*2+EN_ATTR), a
        ld  (bar1+EN_ATTR), a
        ld  (bar2+EN_ATTR), a
        ret

; Decompressore ZX0 (compatibile con tools/zx0.py): HL = src compressa, DE = dst
lz77_unpack:
zx0_unpack:
        xor a
        ld  (zx_cnt), a
        ld  (zx_off+1), a
        inc a
        ld  (zx_off), a         ; last_off = 1
zx_lit: call zx_elias           ; length >= 1 in BC
        ldir
        call zx_bit
        jr  c, zx_new           ; bit 1 -> new offset
zx_rep: call zx_elias           ; bit 0 -> repeat last_off
zx_cpy: push hl                 ; salva src
        push de                 ; salva dst
        ld  hl, (zx_off)
        ex  de, hl              ; HL = dst, DE = last_off
        or  a
        sbc hl, de              ; HL = dst - last_off
        pop de                  ; DE = dst
        ldir
        pop hl                  ; ripristina src
        call zx_bit
        jr  nc, zx_lit          ; bit 0 -> literals
zx_new: call zx_elias           ; BC = msb (1..256; 256 -> B=1, C=0)
        ld  a, b
        or  a
        ret nz                  ; msb == 256 -> EOF
        dec c
        ld  b, c                ; high(offset - 1)
        ld  c, (hl)             ; low(offset - 1)
        inc hl
        inc bc                  ; BC = offset
        ld  (zx_off), bc
        call zx_elias           ; BC = len - 1
        inc bc                  ; BC = len (>= 2)
        jr  zx_cpy
zx_elias:
        ld  bc, 1
zxe_lp: call zx_bit
        ret c
        call zx_bit
        rl  c
        rl  b
        jr  zxe_lp
zx_bit: ld  a, (zx_cnt)
        dec a
        jp  p, zxb_ok
        ld  a, (hl)
        inc hl
        ld  (zx_cur), a
        ld  a, 7
zxb_ok: ld  (zx_cnt), a
        ld  a, (zx_cur)
        add a, a
        ld  (zx_cur), a
        ret
zx_cnt: db 0
zx_cur: db 0
zx_off: dw 1

; Flyby precalcolato a 50 Hz in 8.8 (velocita' ~0.65 px/fr, 50% piu' lento, ampio margine dal pianeta).
; Ogni segmento usa la tangente esatta dell'angolo quantizzato ship_pos!
; sh_addr_row11, sa_spring, dsh_pose spostate in presentation.asm (RAM veloce, zero ULA contention!)

; Helper di solar_map_anim (in cold.asm): cancella freccia su riga 13 e attende
sma_blank:
        push bc
        push de
        ld  c, 19
        call char_vram
        ld  a, ' '
        call print_char
        pop de
        pop bc
        ret
sma_hold:
        call sma_arrow
        ld  b, 55
sma_wait:
        push bc
        call wait_vblank
        call SLOT0 + 6          ; pa_exh_step: lascia decadere le particelle residue dello scarico
        ld  hl, ts_cnt          ; mantiene lo stesso ritmo del flyby (pa_stars_step testa ts_cnt&3)
        inc (hl)
        call pa_stars_step      ; mantiene le stelle verticali del flyby (niente dispersione dal centro!)
        call OV_UI + 9          ; dsm_swap: alterna i 6 minipianeti a 2 colori su riga 18
        call show_fps
        pop bc
        djnz sma_wait
        ret

clear_attrs:
        ld  hl, $5800
        ld  de, $5801
        ld  bc, $2FF
        ld  (hl), $47
        ldir
        ret

; --- Logo titolo unico GYZX (128x24 = 16 B x 24, in contesa) ---
gyzx_logo:      incbin "gyzx.lz"
draw_logo:
        ld  hl, gyzx_logo
        ld  de, enemies
        call lz77_unpack
        ld  hl, enemies
        ld  bc, $0818           ; col 8, y=24 (16 B x 24)
        ld  de, $1018
        call blit_box
        call clear_entities
        ld  bc, $0603
        ld  de, $1401
        ld  a, $47
        call set_attr_rect
        ld  bc, $0604
        ld  de, $1402
        ld  a, $07
        jp  set_attr_rect
ay_vol_init:
        ld  a, 15
        ld  (ay_att+1), a       ; parte muta (sfuma a -6 dB solo a inizio combattimento!)
        xor a
        ld  (fade_cnt), a
        ld  hl, 173             ; primo avanzamento -> step 174
        ld  (music_step), hl
        ret

; --- Routine fredde spostate da sprites.asm / points.asm / presentation.asm ---
show_warp_banner:
        ld  a, (warps_left)
        dec a
        ld  a, 10               ; "X WARP TO "
        jr  z, swb_len
        inc a                   ; "X WARPS TO "
swb_len:
        push af
        ld  a, (planet)
        call pl_name_len
        pop af
        add a, c
        ld  c, a
        ld  a, 32
        sub c
        srl a
        ld  b, a
        ld  c, 11
        push bc
        call char_vram
        ld  a, (warps_left)
        add a, '0'
        push af
        call print_char
        pop af
        cp  '1'
        ld  hl, txt_warp1
        jr  z, swb_p
        ld  hl, txt_warps
swb_p:  call print
        pop bc
        ld  a, e
        and 31
        ld  d, a
        ld  e, c
        sub b
        push de
        ld  d, a
        ld  e, 1
        ld  a, $45
        call set_attr_rect
        pop bc
        ld  a, (planet)
        jp  print_pl_name

clear_warp_banner:
        ld  b, 0
        ld  c, 88
        ld  d, 32
        ld  e, 8
        jp  clear_box

objs_wait_init:
        ld  a, SAT_WAIT
        ld  b, SAT_MIN
        call obj_wait
        ld  (sat_timer), a
        ld  a, AST_WAIT
        ld  b, AST_MIN
        call obj_wait
        ld  (ast_timer), a
        ld  a, BAR_WAIT
        ld  b, BAR_MIN
        call obj_wait
        ld  (bar_timer), a
        ret

ts_noay_msg:
        ld  a, (ay_enabled)
        or  a
        ret nz
        ld  hl, txt_noay
        ld  bc, $0913
        ld  a, $42
        jp  print_at
txt_noay:       db "AY RECOMMENDED", 0

nce_rst_mus:
        call sync_row11_guard
        xor a                   ; ricarica Toccata (brano 0) dopo il Chance Stage
        call ay_set_song
        ld  a, 49
        ld  (music_sub), a
        ret

chance_song_start:
        ld  a, 1                ; carica brano 1: Chance Stage
        call ay_set_song
        ld  a, 4                ; volume chiaro e bilanciato per il Bonus Stage autentico
        ld  (ay_att + 1), a
        xor a
        ld  (music_step), a
        ld  (music_step + 1), a
        ld  (music_sub), a
        ret

SONG_CHANCE_DATA:
        incbin "chance_song.lz"

points_init:
        xor a
        ld  hl, exp_recs
        ld  de, exp_recs + 1
        ld  bc, EXP_N * EXP_SIZE - 1
        ld  (hl), a
        ldir
        ld  ix, points
        ld  b, STARS_N
pi_loop:
        push bc
        ld  a, b
        add a, a
        add a, a
        add a, 14
        ld  b, a
        call random
        call new_star
        ld  de, PT_SIZE
        add ix, de
        pop bc
        djnz pi_loop
        ret

; --- Game Over in contesa: SLOT0 resta intatto, anima TUTTI gli oggetti a video ---
main_over_ui:
        ld  ix, ship_rec        ; cancella lo sprite della nave prima del GAME OVER
        call clear_old
        call game_over_screen
        call ay_fade_out
        call cls_and_stars
        call ov_ui_load         ; carica overlay UI solo quando serve title_screen
        jp   OV_UI

game_over_screen:
        ld  b, 50
go_wait:
        push bc
        call go_step
        pop bc
        djnz go_wait
        ld  de, 500
go_up:  push de
        call go_step_sp
        pop de
        jr  z, go_down
        dec de
        ld  a, d
        or  e
        jr  nz, go_up
        ret
go_down:
        push de
        call go_step_sp
        pop de
        ret nz
        dec de
        ld  a, d
        or  e
        jr  nz, go_down
        ret
go_step_sp:
        call go_step
        ld  a, $7F
        in  a, ($FE)
        cpl
        and 1
        ret
go_step:
        call wait_vblank
        call update_enemies
        call update_shots
        call update_objects
        call update_points
        call show_fps
        ld  hl, txt_over
        ld  bc, $0B0B           ; col 11, riga 11
        ld  a, $46              ; giallo brillante (redraw incondizionato sopra oggetti)
        jp  print_at
txt_over:       db "GAME OVER", 0

; Nasconde i generatori della barriera fuori da 3 <= y <= 188: evita overflow
; di OB_STEP_DN / clr_cell in $5800 (attributi impossibili) e di or_place in $5B00/$5C00
bao_place:
        push hl
        call polar
        pop hl
        ld  (ix+EN_X), b
        ld  (ix+EN_Y), c
        ld  a, c
        sub 3
        cp  184                 ; 3 <= y <= 186 -> top_y in 0..183 (7 righe in 0..189, attr in righe 0..23)
        jp  nc, clear_old
        xor a
        ld  (pl_flip), a
        jp  po_after_polar
