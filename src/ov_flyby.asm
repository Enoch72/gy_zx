; =====================================================================
; ov_flyby.asm - Overlay compresso LZ77 (org SLOT0 = $9A20)
; Contiene warp_approach, planet_arrival, curva flyby e scarico.
; Decompresso in SLOT0 solo fuori combattimento (libera contended + code_end).
; =====================================================================
        include "../build/ov_syms.asm"
        org SLOT0
        jp  warp_approach       ; SLOT0 + 0
        jp  planet_arrival      ; SLOT0 + 3
        jp  pa_exh_step         ; SLOT0 + 6

; Transizione pre-flyby (~4.4 s = 220 frame): nave avanza da r=83 a r=29 verso il pianeta,
; rotazione e sparo attivi, volume melodia in dissolvenza graduale fino al silenzio.
warp_approach:
        ld  bc, $5300           ; B = r (83..29), C = contatore 0..3 (55*4 = 220 fr)
wa_lp:  push bc
        call wait_vblank
        ld  a, 5
        ld  (fire_wait), a      ; disabilita nuovi spari durante l'approccio al pianeta
        call read_input
        call update_shots       ; gestisce comunque i proiettili residui gia' in volo
        call ship_step
        call update_points
        pop bc
        push bc
        ld  a, c
        or  a
        jr  nz, wa_nf
        ld  a, b
        and 3
        jr  nz, wa_nf
        ld  a, (ay_att + 1)     ; ogni 16 frame: alza attenuazione fino a 15 (silenzio)
        cp  15
        jr  nc, wa_nf
        inc a
        ld  (ay_att + 1), a
wa_nf:  ld  d, b                ; D = r corrente (83..21)
        ld  a, d
        cp  42
        jr  nc, wa_p0
        sla d                   ; r in 21..41 -> 2*r in 42..82 (esattamente in POLAR_TAB!)
wa_p0:  ld  a, (ship_pos)
        add a, a
        ld  e, a                ; E = angolo (0..254)
        call polar              ; B = x, C = y
        pop hl                  ; H = r reale, L = sub-frame
        push hl
        ld  a, h
        cp  42
        jr  nc, wa_p1
        srl b                   ; x = 128 + (x-128)/2 = x/2 + 64 (esatto per x unsigned)
        ld  a, b
        add a, 64
        ld  b, a
        srl c                   ; y = 96 + (y-96)/2 = y/2 + 48
        ld  a, c
        add a, 48
        ld  c, a
wa_p1:  ld  a, (ship_pos)
        ld  l, a
        call dsh_pose           ; HL = entry ship_tab, imposta pl_flip
        ld  a, (hl)
        inc hl
        ld  h, (hl)
        ld  l, a                ; HL = ptr sprite raw nave (30 B)
        ld  a, b
        sub 7
        ld  d, a
        and 7
        ld  e, a                ; E = shift (0..7)
        ld  a, d
        rrca
        rrca
        rrca
        and 31
        ld  b, a                ; B = col
        ld  a, c
        sub 7
        ld  c, a                ; C = top_y
        ld  d, e                ; D = shift
        ld  ix, ship_rec
        call dsh_place
        call dsh_attr           ; nave sempre bianca ($47)
        call show_fps
        pop bc
        inc c
        ld  a, c
        cp  4
        jr  c, wa_lp
        ld  c, 0
        dec b
        ld  a, b
        cp  28                  ; 29 - 1 (termina 8 px prima del minipianeta centrale)
        jp  nz, wa_lp
        ld  a, 15               ; garantisce silenzio completo a fine approccio
        ld  (ay_att + 1), a
        ret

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
        call ov_ui_load
        call OV_UI + 6          ; solar_map_anim: mappa solare, freccia e avvio chance_song_start
        xor a
        ld  (sma_active), a
        ld  (star_clip), a
        ld  (ui_busy), a
        jp  cls_and_stars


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
        add a, 48 + 6           ; 6 fr (~4 px) invisibile + ttl 48..63 (~0.96..1.26 s)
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
        ld  (hl), $80 | 6       ; bit 7 = delay 6 fr (~4 px) invisibile prima della gestione normale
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
        ; (saltato finche' bit 7 di on_len e' attivo = fase iniziale invisibile)
        ld  c, a                ; C = nuovo ttl
        push hl
        ld  de, 8
        add hl, de
        bit 7, (hl)
        pop hl
        jr  nz, pes_dc_ok
        ld  a, c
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
        ; Controlla delay iniziale (bit 7) e duty cycle nella finestra di 8 frame
        pop hl
        push hl
        push hl
        ld  de, 8
        add hl, de
        ld  d, (hl)             ; D = on_len (0..8) o $80|delay
        bit 7, d
        jr  z, pes_vis_dc
        dec d
        ld  a, d
        and $7F
        jr  nz, pes_dly_st
        ld  d, 8                ; fine delay: torna alla gestione normale (8/8 visibile)
pes_dly_st:
        ld  (hl), d
        pop hl
        jr  pes_nxt
pes_vis_dc:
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

