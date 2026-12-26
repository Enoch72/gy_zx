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
        ld  bc, POINTS_N * PT_SIZE - 1
        ld  (hl), 0
        ldir
        call score_reset
        jp  points_init

; Fine livello: via satelliti, asteroide, barriera e spari nemici; ripartono le attese
objects_off:
        call sats_off
        xor a
        ld  (sat_state), a
        ld  a, SAT_WAIT
        ld  (sat_timer), a
        ld  a, AST_WAIT
        ld  (ast_timer), a
        ld  ix, asteroid
        ld  (ix+EN_STATE), 0
        call clear_old
        call bar_off
        ld  a, BAR_WAIT
        ld  (bar_timer), a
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
planet_arrival:
        call cls_and_stars
        ld  a, 1
        ld  (ui_busy), a
        ld  (star_clip), a
        ld  hl, sr_arrival
        ld  (star_rects), hl

        ; "ARRIVED AT <PIANETA>" centrato alla riga 4
        ld  a, (planet)
        call pl_name_len
        ld  a, 11
        add a, c
        ld  c, a
        ld  a, 32
        sub c
        srl a
        ld  b, a
        ld  c, 2                ; riga 2: lascia spazio al pianeta 64x64 (righe 5..12)
        push bc
        ld  hl, txt_arrived
        ld  a, $47
        call print_at
        pop bc
        ld  a, b
        add a, 11
        ld  b, a
        ld  a, (planet)
        call print_pl_name

        ; Riga 3: destinazione successiva (o sistema completato sulla Terra)
        ld  a, (planet)
        cp  5
        jr  nz, pa_next
        ld  hl, txt_cleared
        ld  bc, $0503           ; col 5, riga 3 (21 char)
        ld  a, $46
        call print_at
        jr  pa_go
pa_next:
        inc a
        push af
        call pl_name_len
        ld  a, 6
        add a, c
        ld  c, a
        ld  a, 32
        sub c
        srl a
        ld  b, a
        ld  c, 3
        push bc
        ld  hl, txt_next
        ld  a, $45
        call print_at
        pop bc
        ld  a, b
        add a, 6
        ld  b, a
        pop af
        call print_pl_name

        ; Pianeta 64x64 (Saturno 80x64) multicolor reale 8x8, scompattato in $8800
pa_go:  xor a
        ld  (ts_cnt), a
        ld  a, (planet)
        ld  e, a
        ld  d, 0
        ld  hl, pl64_ptr
        add hl, de
        add hl, de
        ld  e, (hl)
        inc hl
        ld  d, (hl)
        ex  de, hl              ; HL = sorgente compressa
        ld  de, enemies         ; buffer temporaneo ($8800, 736 B; resettato da next_level)
        di
        call lz77_unpack
        ld  a, (planet)
        cp  2                   ; Saturno: 80x64 (col 11, 10x64)
        ld  bc, $0C30           ; col 12, y=48 (righe 6..13: +1 carattere in giu')
        ld  de, $0840           ; 8 byte x 64 righe
        jr  nz, pa_d64
        ld  b, 11               ; col 11
        ld  d, 10               ; 10 byte x 64 righe
pa_d64: push bc
        push de
        ld  hl, enemies
        call blit_box
        pop de
        pop bc
        ; Copia attributi 8x8 subito dopo la bitmap (enemies + 512 o + 640)
        ld  a, d
        cp  10
        ld  hl, enemies + 512
        jr  nz, pa_at0
        ld  hl, enemies + 640
pa_at0: ld  c, d                ; C = larghezza in celle (8 o 10)
        ld  d, $58
        ld  e, $C0              ; riga 6 ($5800 + 6*32 = $58C0)
        ld  a, e
        add a, b                ; + col (12 o 11)
        ld  e, a
        ld  b, 8                ; 8 righe attributi (righe 6..13)
pa_al:  push bc
        push de
        ld  b, 0
        ldir
        pop de
        pop bc
        ld  a, e
        add a, 32
        ld  e, a
        jr  nc, pa_an
        inc d
pa_an:  djnz pa_al
        call clear_entities     ; ripristina EN_STATE=0, EN_OSIZE=$FF, EN_ATTR di nave/sat/ast/bar!
        ei
        ; Maschera nera (attr 0) sulle prime 2 righe (0..1, $5800-$583F): la nave esce dietro il margine!
        ld  hl, $5800
        ld  de, $5801
        ld  bc, 63
        ld  (hl), 0
        ldir
        ld  a, 5
        ld  (pa_exh_cnt), a
        ld  hl, pa_exh_buf
        ld  de, pa_exh_buf + 1
        ld  bc, PA_EXH_N * 9 - 1
        ld  (hl), 0
        ldir
        call pa_ship_init       ; inizializza flyby UNA sola volta (evita loop al wrap di ts_cnt!)
        call pa_stars_init      ; 16 stelle piatte lente e tremolanti
pa_loop:
pa_wait:
        call pa_ship_step
        push af                 ; Carry = 1 se flyby terminato
        call pa_exh_step
        call wait_vblank
        call pa_stars_step      ; scorrimento verticale lento (zero scie sul pianeta!)
        call show_fps
        ld  hl, ts_cnt
        inc (hl)
        pop af
        jr  nc, pa_loop

        ld  ix, ship_rec
        call clear_old
        ld  a, $FF
        ld  (ship_buf_pos), a   ; invalida cache ship_buf per il gioco
        ld  a, 64
        ld  (ship_pos), a       ; ripristina nave in basso per il gioco
        ld  a, 1
        ld  (sma_active), a     ; protegge mappa solare dalle stelle verticali
        call solar_map_anim     ; mostra la mappa solare sotto il pianeta e sposta la freccia
        xor a
        ld  (sma_active), a
        call ay_vol_init        ; dopo il pianeta la musica riparte dallo step 174 a -6 dB
        ld  a, 49
        ld  (music_sub), a
        xor a
        ld  (star_clip), a
        ld  (ui_busy), a
        jp  cls_and_stars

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
PA_EXH_N        equ 8
pa_curve:
        db  70                  ; 90.00 deg -> ( 49.4, 170.0)
        dw $00A6, $0000
        db  96
        db  70                  ; 78.75 deg -> ( 94.0, 161.2)
        dw $00A3, $FFE0
        db  92
        db  68                  ; 67.50 deg -> (134.9, 144.2)
        dw $009A, $FFC0
        db  88
        db  62                  ; 56.25 deg -> (168.3, 122.0)
        dw $008A, $FFA4
        db  84
        db  56                  ; 45.00 deg -> (194.1,  96.2)
        dw $0076, $FF8A
        db  80
        db  52                  ; 33.75 deg -> (212.8,  68.1)
        dw $005C, $FF76
        db  76
        db  52                  ; 22.50 deg -> (225.8,  36.8)
        dw $0040, $FF66
        db  72
        db  52                  ; 11.25 deg -> (232.3,   3.7)
        dw $0020, $FF5D
        db  68
        db  48                  ;  0.00 deg -> (232.3, -27.4) esce dietro le righe 0-1 nere
        dw $0000, $FF5A
        db  64
        db   0

pa_ship_init:
        ld  hl, pa_curve
        ld  (pa_cur_ptr), hl
        xor a
        ld  (pa_seg_rem), a
        ld  hl, 170 * 256
        ld  (pa_y88), hl
        call pss_is_r
        ld  hl, 4 * 256         ; pari: x=4 (sx -> dx)
        jr  z, psi_sc
        ld  hl, 236 * 256       ; dispari: x=236 (dx -> sx)
psi_sc: ld  (pa_x88), hl
        ret

; Output: Carry = 1 quando il flyby e' finito
pa_ship_step:
pss_step:
        ld  a, (pa_seg_rem)
        or  a
        jr  nz, pss_adv
        ld  hl, (pa_cur_ptr)
        ld  a, (hl)
        or  a
        jp  z, pss_end          ; fine tabella -> Carry = 1
        ld  (pa_seg_rem), a
        inc hl
        ld  e, (hl)
        inc hl
        ld  d, (hl)
        inc hl
        ld  (pa_vx88), de
        ld  e, (hl)
        inc hl
        ld  d, (hl)
        inc hl
        ld  (pa_vy88), de
        ld  a, (hl)
        inc hl
        ld  (pa_cur_pos), a
        ld  (pa_cur_ptr), hl
pss_adv:
        ld  hl, pa_seg_rem
        dec (hl)
        ld  de, (pa_vx88)
        call pss_is_r
        jr  z, pss_dxok
        xor a
        sub e
        ld  e, a
        sbc a, a
        sub d
        ld  d, a
pss_dxok:
        ld  hl, (pa_x88)
        add hl, de
        ld  (pa_x88), hl
        ld  a, h
        ld  (pa_ship_sz), a     ; pixel x intero
        ld  de, (pa_vy88)
        ld  hl, (pa_y88)
        add hl, de
        ld  (pa_y88), hl
        ld  a, h
        cp  190
        jp  nc, pss_end
        ld  (pa_ship_y), a      ; pixel y intero
        ld  a, (pa_cur_pos)
        ld  b, a
        call pss_is_r
        ld  a, b
        jr  z, pss_draw
        ld  a, 128
        sub b
pss_draw:
        ld  (ship_pos), a
        ld  l, a
        ld  h, 0
        add hl, hl
        add hl, hl
        ld  de, ship_tab
        add hl, de
        ld  e, (hl)
        inc hl
        ld  d, (hl)
        inc hl
        ld  a, (hl)
        rlca
        rlca
        rlca
        and 7
        ex  de, hl              ; HL = ship_sprites + pose*30
        ld  e, a                ; E = base_shift
        ld  a, (pa_ship_sz)     ; x intero corrente
        ld  c, a
        and 7
        add a, e
        ld  d, a                ; D = shift totale
        ld  a, c
        rrca
        rrca
        rrca
        and $1F
        ld  b, a                ; B = colonna
        ld  a, d
        cp  8
        jr  c, pss_sh
        sub 8
        ld  d, a
        inc b
pss_sh: ld  a, (ship_pos)
        sub 33                  ; stessa regola esatta di ship.asm: meta' bassa (33..95) = flip
        cp  63
        sbc a, a
        ld  (pl_flip), a
        ld  a, (pa_ship_y)
        ld  c, a
        ld  ix, ship_rec
        cp  16                  ; righe 0-1 (maschera nera): disegna senza toccare attributi!
        jr  c, pss_top
        push bc
        call dsh_to_buf         ; shifta in ship_buf (x variano pixel-per-pixel)
        pop bc
        call place_big
        ld  a, c
        rrca
        rrca
        rrca
        and $1F
        cp  2                   ; righe 0-1 restano nere (attr 0) come margine superiore!
        jr  c, pss_noat
        ld  c, a
        ld  de, $0303
        ld  a, $47
        call set_attr_rect
        jr  pss_noat
pss_top:
        call dsh_place          ; shift diretto in VRAM, ZERO scritture su $5800-$583F!
pss_noat:
        ; Emette 1 particella scarico lenta ogni 5 frame (senza scrivere attributi)
        ld  hl, pa_exh_cnt
        dec (hl)
        jr  nz, pss_ok
        ld  (hl), 5
        call pa_exh_emit
pss_ok: or  a                   ; Carry = 0: continua
        ret
pss_end:
        ld  ix, ship_rec
        call clear_old
        scf                     ; Carry = 1: flyby completato
        ret

; Scarico lento con dispersione casuale e fading a DC decrescente (finestra 8 frame, NO attributi)
; Slot (9 B): +0 ttl, +1 x_int, +2 x_frac, +3 y_int, +4 y_frac, +5 addr_lo, +6 addr_hi, +7 mask, +8 on_len
pa_exh_emit:
        ld  hl, pa_exh_buf
        ld  b, PA_EXH_N
pee_lp: ld  a, (hl)             ; ttl == 0?
        or  a
        jr  z, pee_got
        ld  de, 9
        add hl, de
        djnz pee_lp
        ret
pee_got:
        push hl
        call random
        and 15
        add a, 48               ; ttl 48..63 (~0.96..1.26 s, 6..8 finestre da 8 frame)
        pop hl
        ld  (hl), a
        inc hl
        ; Offset coda opposto al moto (vx_88 >> 5, vy_88 >> 5, con segno corretto per sx/dx)
        push hl
        call random
        and 3
        sub 1                   ; jitter iniziale -1..+2 px
        ld  c, a
        ld  de, (pa_vx88)       ; DE sempre > 0 (pari = sx->dx, dispari = dx->sx)
        ld  a, e
        srl d
        rra                     ; >> 1
        srl d
        rra
        srl d
        rra
        srl d
        rra
        srl d
        rra                     ; >> 5 -> magnitudine 2..5 px
        and 7
        ld  b, a
        call pss_is_r
        ld  a, b
        jr  z, pee_xok
        neg                     ; dispari (dx->sx): coda a destra (+b)
pee_xok:
        ld  b, a                ; B = dx_tail signed
        ld  a, (pa_ship_sz)
        add a, 7                ; centro nave x
        sub b
        add a, c
        pop hl
        ld  (hl), a
        inc hl
        push hl
        call random             ; x_frac casuale
        pop hl
        ld  (hl), a
        inc hl
        push hl
        call random
        and 3
        sub 1
        ld  c, a
        ld  de, (pa_vy88)       ; DE <= 0 ($0000..$FF76)
        ld  a, d
        or  a
        ld  b, 0
        jr  z, pee_yok          ; moto orizzontale -> coda a centro verticale (y+7)
        ld  a, e
        cpl
        inc a                   ; -vy_lo (0..138)
        rrca
        rrca
        rrca
        rrca
        rrca
        and 7                   ; magnitudine 0..4 px
        ld  b, a
pee_yok:
        ld  a, (pa_ship_y)
        add a, 7                ; centro nave y
        add a, b                ; coda sotto il centro quando la nave sale
        add a, c
        pop hl
        ld  (hl), a
        inc hl
        push hl
        call random
        pop hl
        ld  (hl), a             ; y_frac casuale
        inc hl
        ld  (hl), 0             ; addr lo
        inc hl
        ld  (hl), 0             ; addr hi
        inc hl
        ld  (hl), 0             ; mask
        inc hl
        ld  (hl), 8             ; on_len iniziale = 8/8 (accesa piena nella prima finestra)
        ret

pa_exh_step:
        ld  hl, pa_exh_buf
        ld  b, PA_EXH_N
pes_lp: push bc
        push hl
        ld  a, (hl)             ; ttl
        or  a
        jp  z, pes_nxt
        push af
        ; Cancella pixel precedente se presente (NO attributi!)
        ld  de, 5
        add hl, de
        ld  e, (hl)
        inc hl
        ld  d, (hl)
        ld  a, d
        or  a
        jr  z, pes_noc
        ld  (hl), 0
        inc hl
        ld  a, (hl)
        cpl
        ex  de, hl
        and (hl)
        ld  (hl), a
pes_noc:
        pop af
        pop hl
        push hl
        dec a
        ld  (hl), a             ; nuovo ttl
        jp  z, pes_nxt
        ; Ogni 8 frame (ttl & 7 == 7) ricalcola on_len = clamp((ttl>>3) + (rand&3 - 1), 0, 8)
        ld  c, a                ; C = nuovo ttl
        and 7
        cp  7
        jr  nz, pes_dc_ok
        push bc
        push hl
        call random
        and 3
        dec a                   ; -1, 0, +1, +2
        ld  d, a
        pop hl
        pop bc
        ld  a, c
        rrca
        rrca
        rrca
        and 7                   ; base decadente: 7 -> 6 -> ... -> 0
        add a, d
        jp  p, pes_clamp
        xor a
pes_clamp:
        cp  9
        jr  c, pes_onok
        ld  a, 8
pes_onok:
        push hl
        ld  de, 8
        add hl, de
        ld  (hl), a             ; salva nuovo on_len per questa finestra di 8 frame
        pop hl
pes_dc_ok:
        ; Movimento lento con dispersione casuale attorno alla scia
        inc hl                  ; x int
        ld  c, (hl)
        inc hl                  ; x frac
        ld  b, (hl)
        push bc
        push hl
        call random
        and 63                  ; jitter 0..63 (-0.12..+0.12 px/fr)
        sub 32
        ld  e, a
        call pss_is_r
        ld  a, -40              ; deriva base -0.16 px/fr opposta al moto
        jr  z, pes_vx
        ld  a, 40
pes_vx: add a, e
        ld  e, a
        rla
        sbc a, a
        ld  d, a                ; DE signed 8.8
        pop hl
        pop bc
        ld  a, b
        add a, e
        ld  (hl), a
        dec hl
        ld  a, c
        adc a, d
        ld  (hl), a
        ld  b, a                ; B = nuovo x
        inc hl
        inc hl                  ; y int
        ld  c, (hl)
        inc hl                  ; y frac
        push bc
        push hl
        call random
        and 63
        sub 16                  ; deriva verticale lenta (-0.06..+0.18 px/fr)
        ld  e, a
        rla
        sbc a, a
        ld  d, a
        pop hl
        pop bc
        ld  a, (hl)
        add a, e
        ld  (hl), a
        dec hl
        ld  a, c
        adc a, d
        ld  (hl), a
        ld  c, a                ; C = nuovo y
        cp  192
        jr  nc, pes_kill
        ld  a, b
        cp  255
        jr  nc, pes_kill
        ; Controlla duty cycle nella finestra di 8 frame: accesa solo se (ttl & 7) < on_len
        pop hl
        push hl
        ld  a, (hl)             ; ttl
        and 7
        ld  e, a                ; E = posizione 0..7 nella finestra
        push hl
        ld  de, 8
        add hl, de
        ld  d, (hl)             ; D = on_len (0..8)
        pop hl
        ld  a, (hl)
        and 7
        cp  d                   ; Carry=1 se pos < on_len -> visibile!
        jr  nc, pes_nxt
        push hl
        call plot_addr          ; DE = VRAM, A = maschera
        pop hl
        ld  c, a
        push de
        push hl
        ld  de, 5
        add hl, de
        pop de                  ; skip
        pop de                  ; DE = VRAM
        ld  (hl), e
        inc hl
        ld  (hl), d
        inc hl
        ld  (hl), c
        ex  de, hl
        ld  a, c
        or  (hl)                ; accende pixel (NO attributi!)
        ld  (hl), a
        jr  pes_nxt
pes_kill:
        pop hl
        push hl
        ld  (hl), 0
pes_nxt:
        pop hl
        ld  de, 9
        add hl, de
        pop bc
        dec b
        jp  nz, pes_lp
        ret

pa_cur_ptr:     dw 0
pa_seg_rem:     db 0
pa_cur_pos:     db 0
pa_x88:         dw 0
pa_y88:         dw 0
pa_vx88:        dw 0
pa_vy88:        dw 0
pa_exh_cnt:     db 5
pa_exh_buf:     ds PA_EXH_N * 9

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
        call pa_exh_step        ; lascia decadere le particelle residue dello scarico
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

; --- Doppio logo titolo (contesa): tasto L commuta GYZX (128x24) <-> Gyruss (160x24) ---
logo_160:       incbin "logo_160.lz"
draw_logo:
        ld  hl, logo_160        ; Gyruss 160x24 (20 B x 24)
        ld  de, enemies
        call lz77_unpack
        ld  a, (logo_mode)
        or  a
        jr  nz, dl_160
        call dl_gy_blit         ; in presentation.asm (RAM alta)
        ld  hl, logo_gfx        ; patch ZX 64x24 (8 B x 24)
        ld  de, enemies
        call lz77_unpack
        ld  hl, enemies
        ld  bc, $1018           ; col 16, y=24
        ld  de, $0818           ; 8 B x 24
        jr  dl_blit
dl_160: ld  hl, enemies
        ld  bc, $0618           ; col 6, y=24
        ld  de, $1418           ; 20 B x 24
dl_blit:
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
        ld  a, 2
        ld  (ay_att+1), a       ; volume musica -6 dB (SFX invariati)
        xor a
        ld  (fade_cnt), a
        ld  hl, 173             ; primo avanzamento -> step 174
        ld  (music_step), hl
        ret
