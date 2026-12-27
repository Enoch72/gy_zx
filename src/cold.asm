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
        jp  points_init

; Fine livello: via satelliti, asteroide, barriera e spari nemici; ripartono le attese
objects_off:
        call sats_off
        xor a
        ld  (sat_state), a
        call objs_wait_init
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

; Decompressore tiny-LZ77 (28 B): HL = src compressa, DE = dst
;   ctrl 0 = fine; 1..127 = letterali; 128..255 = len=(ctrl-125), dist=(next+1)
lz77_unpack:
        ld  a, (hl)
        inc hl
        or  a
        ret z
        jp  m, lzu_mat
        ld  b, 0
        ld  c, a
        ldir
        jr  lz77_unpack
lzu_mat:
        sub 125
        ld  c, a
        ld  b, 0
        ld  a, (hl)
        inc hl
        push hl
        cpl
        ld  l, a
        ld  h, $FF
        add hl, de
        ldir
        pop hl
        jr  lz77_unpack

; Flyby precalcolato a 50 Hz in 8.8 (velocita' ~0.65 px/fr, 50% piu' lento, ampio margine dal pianeta).
; Ogni segmento usa la tangente esatta dell'angolo quantizzato ship_pos!
; Carry = 1 se indirizzo VRAM HL e' sulla riga 11 ($4860..$4F7F) mentre c'e' un banner
; r11_agate e' patchato 1x/frame da sync_row11_guard: $C9 (ret) = off (36 T), $00 (nop) = on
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
        sub $67                 ; riga 11, sole colonne 7..24 ($67..$78)
        cp  18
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
; Input: A = L = ship_pos (0..127). Imposta pl_flip e ritorna HL = entry ship_tab (4 B)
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
