; =====================================================================
; objects.asm - Satelliti (animati, oscillazione indipendente), asteroide e barriere elettriche
;
; Satelliti: compaiono direttamente a raggio SAT_R davanti alla nave, spaziati di SAT_GAP,
;   animati (pallina centrale + 3 satellitini rotanti, 15x15) con oscillazione casuale
;   indipendente. Quello centrale (lampeggiante) da' il colpo doppio finche' non si perde una vita.
; Asteroide: esce dal centro verso la nave accelerando. Non si distrugge: ferma gli spari.
; Barriera elettrica: 2 generatori collegati da un arco elettrico escono dal centro;
;   colpirne uno distrugge tutta la barriera.
; =====================================================================
SAT_R           equ 26          ; raggio base dei satelliti (-16 px indietro)
SAT_GAP         equ 28          ; distanza angolare fra i 3 satelliti
SAT_WAIT        equ 80          ; attese in unita' di 4 frame (Nettuno 6.4..8.9 s)
SAT_MIN         equ 35          ; minimo per sat_timer (Terra 2.8..5.3 s)
SAT_STAY        equ 125         ; 125 * 4 frame = 500 frame = 10 secondi
AST_WAIT        equ 50          ; Nettuno 4.0..6.5 s
AST_MIN         equ 25          ; Terra 2.0..4.5 s
AST_END         equ 108         ; raggio a cui l'asteroide e' uscito
BAR_WAIT        equ 110         ; Nettuno 8.8..11.3 s
BAR_MIN         equ 45          ; Terra 3.6..6.1 s
BAR_END         equ 92          ; sempre dentro 0..191 (SHIP_R = 84)
BAR_HALF        equ 24          ; semilarghezza angolare della barriera (48 = ~67 gradi)
OBJ_GAP         equ 13          ; distanza minima garantita tra spawn (~1.04 s = 52 fr)
BEAM_N          equ 3           ; 3 scintille Cylon (finestra mobile su 7 posizioni 1/8..7/8)

update_objects:
        ld  a, (chance_mode)
        or  a
        jr  z, uo_normal
        ld  a, 2
        ld  (ship_inv), a       ; bit 2 = 0: invulnerabile senza lampeggio
        ld  a, 10
        ld  (ef_wait), a        ; nessun nemico spara nel Chance Stage
        ret
uo_normal:
        ld  a, (frame)
        and 3
        ld  (ob_tick), a        ; 0 ogni 4 frame
        ld  hl, sat_phase       ; ciclo 0, 1, 2 (satelliti 100/010/001, sparo sat 1 on / 2 off)
        ld  a, (hl)
        inc a
        cp  3
        jr  c, uo_sp
        xor a
uo_sp:  ld  (hl), a

; --- Satelliti ---
        ld  hl, sat_state
        ld  a, (hl)
        or  a
        jr  z, sa_wait
        dec a
        jp  z, sa_active
        jp  update_asteroid     ; >= 2: gia' passati in questo livello

sa_wait:
        ld  a, (alive_n)        ; niente nuovi oggetti se le navicelle sono finite
        or  a
        jp  z, update_asteroid
        call sa_timer
        jp  nz, update_asteroid
        ld  a, (ship_dead)
        or  a
        jp  nz, sa_retry
        inc (hl)                ; sat_state = 1 (compaiono anche con double=1, senza powerup)
        ld  a, SAT_STAY
        ld  (sat_timer), a
        ld  a, 3
        ld  (sat_left), a
        xor a
        ld  (sat_exit), a
        call obj_space          ; distanzia eventuali altri spawn di almeno ~1 s
        call aim_predict        ; angolo casuale entro ±90° rispetto alla nave
        sub SAT_GAP
        ld  e, a
        ld  ix, sats
        ld  b, 3
sa_init:
        push bc
        ld  (ix+EN_STATE), 1
        ld  (ix+EN_RESTR), SAT_R
        ld  (ix+EN_RESTA), e
        ld  a, b                ; fase iniziale diversa per ciascuno dei 3 satelliti
        dec a
        jr  z, sai_2
        dec a
        jr  z, sai_1
        ld  (ix+EN_R+1), SAT_R + 6
        ld  (ix+EN_R), 0
        ld  (ix+EN_DR), 0
        ld  (ix+EN_DR+1), 0
        ld  (ix+EN_A+1), e
        ld  (ix+EN_A), 0
        ld  (ix+EN_DA), $60
        ld  (ix+EN_DA+1), $01
        jr  sai_done
sai_1:  ld  (ix+EN_R+1), SAT_R
        ld  (ix+EN_R), 0
        ld  (ix+EN_DR), 0
        ld  (ix+EN_DR+1), $01
        ld  a, e
        sub 8
        ld  (ix+EN_A+1), a
        ld  (ix+EN_A), 0
        ld  (ix+EN_DA), 0
        ld  (ix+EN_DA+1), 0
        jr  sai_done
sai_2:  ld  (ix+EN_R+1), SAT_R - 6
        ld  (ix+EN_R), 0
        ld  (ix+EN_DR), 0
        ld  (ix+EN_DR+1), 0
        ld  (ix+EN_A+1), e
        ld  (ix+EN_A), 0
        ld  (ix+EN_DA), $A0
        ld  (ix+EN_DA+1), $FE
sai_done:
        ld  a, e
        add a, SAT_GAP
        ld  e, a
        push de
        ld  de, EN_SIZE
        add ix, de
        pop de
        pop bc
        dec b
        jp  nz, sa_init
        jr  sa_active
sa_retry:
        inc a
        ld  (sat_timer), a
        jp  update_asteroid

sa_active:
        ld  a, (ob_tick)
        or  a
        jr  nz, sa_draw
        ld  hl, sat_anim        ; rotazione dei 3 satellitini (8 frame, ciclo & 7)
        ld  a, (hl)
        inc a
        and 3                   ; 4 frame palle esterne (0..3)
        ld  (hl), a
        ld  a, (sat_exit)
        or  a
        jr  nz, sa_draw
        call sa_timer
        jr  nz, sa_draw
        ld  a, 1
        ld  (sat_exit), a       ; dopo 10 s escono dallo schermo (pericolosi!)

sa_draw:
        ld  ix, sats
        ld  bc, 3 * 256         ; C = quanti ne restano
sa_loop:
        ld  a, (ix+EN_STATE)
        or  a
        jp  z, sa_next
        inc c
        push bc

        ld  a, (sat_exit)
        or  a
        jr  z, sa_osc
        ; Fase di uscita lenta: orbita e oscillazione mantenute, raggio cresce +1 ogni 2 frame (+25 px/s)
        ld  a, (ob_tick)
        and 1
        jr  nz, sa_ex_chk
        inc (ix+EN_RESTR)       ; raddoppiata rispetto a prima (+1 ogni 4 frame)
        ld  a, (ticks)
        rrca
        jr  c, sa_ex_chk
        inc (ix+EN_RESTA)       ; leggera orbita lenta mentre escono
sa_ex_chk:
        ld  a, (ix+EN_R+1)
        cp  BAR_END
        jr  c, sa_ex_in
        ld  (ix+EN_STATE), 0
        call clear_old
        pop bc
        dec c
        jp  sa_next
sa_ex_in:
        sub SHIP_R - 8
        cp  16
        jr  nc, sa_osc
        ld  c, 6
        call near_ship
        call c, hit_ship

sa_osc:
        ; Oscillazione armonica fluida e indipendente intorno a (EN_RESTR, EN_RESTA)
        ld  a, (ix+EN_RESTR)
        sub (ix+EN_R+1)
        push ix
        pop hl
        ld  de, EN_DR
        add hl, de
        call sa_axis            ; aggiorna R e DR -> H = nuovo R+1
        push hl
        ld  a, (ix+EN_RESTA)
        sub (ix+EN_A+1)
        push ix
        pop hl
        ld  de, EN_DA
        add hl, de
        call sa_axis            ; aggiorna A e DA -> H = nuovo A+1
        ld  e, h                ; E = angolo
        pop hl
        ld  d, h                ; D = raggio
sa_pos_ok:
        ld  (ix+EN_R+1), d      ; sempre aggiornato per test_shots
        ld  (ix+EN_A+1), e
        jr  sa_vis_chk
; HL punta a velocita' (DR/DA) seguita da posizione (R/A), A = errore -> aggiorna entrambe, H = pos+1
sa_axis:
        push hl
        call sa_spring
        ex  de, hl              ; DE = spinta
        pop hl
        ld  a, (hl)
        add a, e
        ld  (hl), a
        ld  e, a
        inc l
        ld  a, (hl)
        adc a, d
        ld  (hl), a
        ld  d, a
        inc l
        ld  a, (hl)
        add a, e
        ld  (hl), a
        inc l
        ld  a, (hl)
        adc a, d
        ld  (hl), a
        ld  h, a
        ret
sa_vis_chk:
        ; Visualizzazione interlacciata: tutti e 3 sempre visibili (I-E-I <-> E-I-E a 25 Hz)
        pop bc
        push bc
sa_vis:
        call draw_sat           ; B = 3 sx, 2 centro, 1 dx
        call sat_fire
sa_chk: call test_shots
        jr  nc, sa_miss
        ld  (ix+EN_STATE), 0
        call explode
        pop bc
        push bc
        ld  a, b
        cp  2                   ; powerup SOLO colpendo il satellite centrale (b=2)
        jr  nz, sa_miss
        ld  a, (double)
        or  a
        jr  nz, sa_miss
        inc a
        ld  (double), a
        ld  a, 5                ; +500 pt bonus satelliti
        call add_score
        call ay_sfx_levelup
sa_miss:
        pop bc
sa_next:
        ld  de, EN_SIZE
        add ix, de
        dec b
        jp  nz, sa_loop
        ld  a, c
        or  a
        jr  nz, update_asteroid
        xor a                   ; comparsa multipla nello stesso livello: ricarica timer
        ld  (sat_state), a
        ld  a, SAT_WAIT
        ld  b, SAT_MIN
        call obj_wait
        ld  (sat_timer), a
        jr  update_asteroid

; Input: A = base wait, B = min wait -> A = max(min, base - min(15, level-1)*5) + (random & 31)
; Diminuisce a ogni livello fino al minimo alla Terra (livello 16) e poi resta fisso al minimo.
obj_wait:
        push bc
        ld  c, a
        ld  a, (after_earth)
        or  a
        jr  nz, ow_min_pop
        ld  a, (level)
        or  a
        jr  z, ow_lv0
        dec a
ow_lv0: cp  16
        jr  c, ow_lvk
        ld  a, 15               ; evita overflow 8 bit e fissa al minimo dalla Terra in poi
ow_lvk: ld  b, a
        add a, a                ; *2
        add a, a                ; *4
        add a, b                ; *5 (0..75)
        ld  b, a
        ld  a, c
        sub b
        pop bc
        jr  c, ow_min
        cp  b
        jr  nc, ow_ok
ow_min: ld  a, b
ow_ok:  ld  b, a
        call random
        and 31
        add a, b
        ret
ow_min_pop:
        pop bc
        jr  ow_min

; Angolo casuale entro ±90° (±64 unita' su 256) rispetto alla nave
aim_predict:
        call random
        and 127
        sub 64
        ld  c, a
        ld  a, (ship_pos)
        add a, a
        add a, c
        ret

; Assicura almeno OBJ_GAP (~1.04 s) prima dello spawn degli altri oggetti in attesa
obj_space:
        ld  a, (sat_state)
        or  a
        ld  hl, sat_timer
        call z, os_one
        ld  hl, ast_timer
        call os_one
        ld  hl, bar_timer
os_one: ld  a, (hl)
        cp  OBJ_GAP
        ret nc
        ld  (hl), OBJ_GAP
        ret

; Z = tempo scaduto. Conserva HL
sa_timer:
        ld  a, (ob_tick)
        or  a
        ret nz
        ld  a, (sat_timer)
        dec a
        ld  (sat_timer), a
        ret

; --- Asteroide ---
update_asteroid:
        ld  ix, asteroid
        ld  a, (ix+EN_STATE)
        or  a
        jr  nz, as_move
        ld  a, (alive_n)
        or  a
        jp  z, update_barrier
        ld  a, (ob_tick)
        or  a
        jp  nz, update_barrier
        ld  hl, ast_timer
        dec (hl)
        jp  nz, update_barrier
        inc (hl)
        ld  a, (ship_dead)
        or  a
        jp  nz, update_barrier
        ld  a, (level)          ; prima del livello 3 niente sovrapposizione con la barriera
        cp  3
        jr  nc, as_go
        ld  a, (bar_state)
        or  a
        jp  nz, update_barrier
as_go:  call obj_space          ; distanzia eventuali altri spawn di almeno ~1 s
        ld  a, AST_WAIT
        ld  b, AST_MIN
        call obj_wait
        ld  (ast_timer), a
        call aim_predict        ; angolo casuale entro ±90° rispetto alla nave
        ld  (ix+EN_A+1), a
        ld  (ix+EN_R+1), 12     ; fuori dal pianetino centrale (r > 8)
        ld  (ix+EN_DR), $50
        ld  (ix+EN_DR+1), 0
        ld  (ix+EN_STATE), 1
as_move:
        ld  a, (level)          ; accelera nei livelli alti (5..8)
        srl a
        cp  4
        jr  c, as_ac
        ld  a, 3
as_ac:  add a, 7
        ld  e, a
        ld  d, 0
        ld  l, (ix+EN_DR)
        ld  h, (ix+EN_DR+1)
        add hl, de
        ld  (ix+EN_DR), l
        ld  (ix+EN_DR+1), h
        ld  e, (ix+EN_R)
        ld  d, (ix+EN_R+1)
        add hl, de
        ld  (ix+EN_R), l
        ld  (ix+EN_R+1), h
        ld  a, h
        cp  AST_END
        jr  c, as_in
        ld  (ix+EN_STATE), 0
        call clear_old
        jr  update_barrier
as_in:  ld  d, h
        ld  e, (ix+EN_A+1)
        ld  hl, ob_ast7
        cp  R_MED
        jr  c, as_size
        ld  hl, ob_ast11
        cp  R_BIG
        jr  c, as_size
        ld  hl, ob_ast15
as_size:
        ld  a, (frame)
        and 8
        call place_flip
        call test_shots
        call c, ay_sfx_clink    ; "clink" metallico quando si colpisce l'asteroide
        ld  a, (ix+EN_R+1)
        sub SHIP_R - 10
        cp  20
        jr  nc, update_barrier
        ld  c, 6
        call near_ship
        call c, hit_ship

; --- Barriere elettriche: due generatori collegati da un arco elettrico ---
update_barrier:
        ld  a, (bar_state)
        or  a
        jr  nz, ba_move
        ld  a, (alive_n)
        or  a
        ret z
        ld  a, (ob_tick)
        or  a
        ret nz
        ld  hl, bar_timer
        dec (hl)
        ret nz
        inc (hl)
        ld  a, (ship_dead)
        or  a
        ret nz
        ld  a, (level)          ; prima del livello 3 niente sovrapposizione con l'asteroide
        cp  3
        jr  nc, ba_go
        ld  a, (asteroid+EN_STATE)
        or  a
        ret nz
ba_go:  call obj_space          ; distanzia eventuali altri spawn di almeno ~1 s
        ld  a, BAR_WAIT
        ld  b, BAR_MIN
        call obj_wait
        ld  (bar_timer), a
        call aim_predict        ; angolo casuale entro ±90° rispetto alla nave
        ld  (bar_a), a
        ld  hl, 16 * 256
        ld  (bar_r), hl
        ld  hl, $0038
        ld  (bar_dr), hl
        ld  a, 1
        ld  (bar_state), a
        ld  (bar1+EN_STATE), a
        ld  (bar2+EN_STATE), a
        ld  a, (bar_a)
        sub BAR_HALF
        ld  (bar1+EN_A+1), a
        add a, BAR_HALF * 2
        ld  (bar2+EN_A+1), a
        ret

ba_move:
        ld  a, (level)          ; accelera nei livelli alti (3..5)
        srl a
        srl a
        cp  3
        jr  c, ba_ac
        ld  a, 2
ba_ac:  add a, 3
        ld  e, a
        ld  d, 0
        ld  hl, (bar_dr)
        add hl, de
        ld  (bar_dr), hl
        ld  de, (bar_r)
        add hl, de
        ld  (bar_r), hl
        ld  a, h
        cp  BAR_END + 14        ; 106: lascia il centro dell'arco (r*cos 33.75°) raggiungere la nave (r=84)!
        jr  nc, bar_off

        ld  ix, bar1
        call ba_step_one
        ld  ix, bar2
        call ba_step_one

        ld  a, (bar1+EN_STATE)
        ld  b, a
        ld  a, (bar2+EN_STATE)
        ld  c, a
        or  b
        jr  z, bar_done         ; entrambi distrutti
        ld  a, c
        and b
        jr  z, ba_single
        ld  a, (bar_r+1)
        cp  22                  ; troppo vicini: salta il calcolo finche' r < 22
        call nc, update_beam
        ld  ix, bar1            ; attributi emettitori dopo le scintille (restano magenta)
        call ba_attr
        ld  ix, bar2
        call ba_attr

        ; Collisione nave con tutta l'ampiezza della barriera (fino all'uscita)
        call ba_col_chk         ; Carry=1 -> spegni barriera (bar_off)
        ret nc
bar_off:
        xor a
        ld  (bar_state), a
        ld  (bar1+EN_STATE), a
        ld  (bar2+EN_STATE), a
        ld  ix, bar1
        call clear_old
        ld  ix, bar2
        call clear_old
        jp  clear_beam
bar_done:
        xor a
        ld  (bar_state), a
        ret

; Collisione col solo terminale rimasto
ba_single:
        ld  a, (bar_r+1)
        sub SHIP_R - 8
        cp  16
        ret nc
        ld  ix, bar1
        ld  a, (ix+EN_STATE)
        or  a
        jr  nz, bs_chk
        ld  ix, bar2
bs_chk: ld  c, 5
        call near_ship
        ret nc
        call hit_ship
        ret nc
        jr  bar_off

ba_step_one:
        ld  a, (ix+EN_STATE)
        or  a
        ret z
        ld  a, (bar_r+1)
        ld  d, a
        call ba_one
        ret nc
        ld  (ix+EN_STATE), 0
        call explode
        jp  clear_beam

; Disegna un generatore IX a raggio D; Carry = colpito da sparo
ba_one:
        ld  (ix+EN_R+1), d
        ld  e, (ix+EN_A+1)
        ld  a, d
        ld  hl, ob_bar5
        cp  R_MED
        jr  c, bao_sz
        ld  hl, ob_bar7
bao_sz: call bao_place
        jp  test_shots

; Ripristina l'attributo magenta ($43) dell'emettitore IX dopo le scintille dell'arco
ba_attr:
        ld  a, (ix+EN_STATE)
        or  a
        ret z
        ld  a, (ix+EN_OSIZE)
        inc a
        ret z
        ld  a, (ix+EN_Y)        ; 1 sola cella 8x8 centrata su (EN_X, EN_Y)
        cp  192
        ret nc
        rrca
        rrca
        rrca
        and $1F
        ld  h, 0
        ld  l, a
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ld  a, (ix+EN_X)
        rrca
        rrca
        rrca
        and $1F
        ld  e, a
        ld  d, $58
        add hl, de
        ld  a, (ix+EN_ATTR)
        ld  (hl), a
        ret

; --- Arco elettrico tra bar1 e bar2 ---
update_beam:
        ld  a, (sat_state)      ; se ci sono satelliti visibili, dimezza frequenza arco (25 Hz)
        or  a
        jr  z, ub_go
        ld  a, (frame)
        and 1
        ret nz
ub_go:
        call clear_beam
        ld  a, (bar1+EN_X)
        ld  c, a
        ld  a, (bar2+EN_X)
        sub c
        call ub_step32
        ld  (ub_dx+1), hl
        ld  a, (bar1+EN_Y)
        ld  c, a
        ld  a, (bar2+EN_Y)
        sub c
        call ub_step32
        ld  (ub_dy+1), hl

        ld  a, (bar1+EN_X)
        ld  h, a
        ld  l, 0
        ld  (ub_x), hl
        ld  a, (bar1+EN_Y)
        ld  h, a
        ld  l, 0
        ld  (ub_y), hl
        call ub_cylon           ; avanza finestra Cylon (0..4) prima di disegnare 3 scintille

        ld  iy, beam_hist
        ld  b, BEAM_N
ub_loop:
        push bc
        ld  hl, (ub_x)
ub_dx:  ld  de, 0
        add hl, de
        ld  (ub_x), hl
        ld  b, h
        ld  hl, (ub_y)
ub_dy:  ld  de, 0
        add hl, de
        ld  (ub_y), hl
        ld  c, h

        call random             ; scintillio elettrico ±1 px
        and 3
        dec a
        cp  2
        jr  z, ub_jx
        add a, b
        ld  b, a
ub_jx:  call random
        and 3
        dec a
        cp  2
        jr  z, ub_jy
        add a, c
        ld  c, a
ub_jy:
        ld  a, c
        cp  192
        jr  nc, ub_skip
        cp  24
        jr  nc, ub_ok
        ld  a, b
        sub 32
        cp  192
        jr  nc, ub_skip
ub_ok:  ld  a, b
        cp  254
        jr  nc, ub_skip
        call plot_addr          ; DE = VRAM, A = maschera
        ld  c, a
        srl a
        or  c
        ld  c, a
        ld  a, (de)
        or  c
        ld  (de), a
        ld  (iy+0), e
        ld  (iy+1), d
        ld  (iy+2), c
        ; Colore cella occhio Cylon (ciano brillante)
        ld  a, d
        rrca
        rrca
        rrca
        and 3
        or  $58
        ld  d, a
        ld  a, $45
        ld  (de), a
ub_skip:
        inc iy
        inc iy
        inc iy
        pop bc
        djnz ub_loop
        ret

; HL = A (signed 8-bit) * 32 (7 passi: 32/256 .. 224/256 = 1/8 .. 7/8)
ub_step32:
        ld  l, a
        rla
        sbc a, a
        ld  h, a
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ret

clear_beam:
        ld  hl, beam_hist
        ld  b, BEAM_N
cbm_loop:
        ld  e, (hl)
        inc hl
        ld  d, (hl)
        inc hl
        ld  a, d
        or  a
        jr  z, cbm_next
        dec hl
        ld  (hl), 0
        inc hl
        ld  a, (hl)
        cpl
        ex  de, hl
        and (hl)
        ld  (hl), a
        call ue_attr_white      ; ripristina attributo bianco ($47) nella cella lasciata
        ex  de, hl
cbm_next:
        inc hl
        djnz cbm_loop
        ret

; HL = descrizione dell'oggetto, D = raggio, E = angolo, IX = record
place_object:
        xor a
place_flip:
        ld  (pl_flip), a
        push hl
        call polar
        pop hl
        ld  (ix+EN_X), b
        ld  (ix+EN_Y), c
po_after_polar:
        ld  a, c
        sub (hl)
        ld  c, a
        ld  a, b
        sub (hl)
        ld  b, a
        inc hl
        ld  e, (hl)             ; byte per copia
        ld  d, 0
        inc hl
        ld  a, (hl)
        inc hl
        push hl
        ld  h, (hl)
        ld  l, a                ; HL = copia non spostata
        ld  a, b
        and 7
        jr  z, po_img
po_add: add hl, de
        dec a
        jr  nz, po_add
po_img: ld  a, b
        rrca
        rrca
        rrca
        and 31
        ld  b, a
        ex  (sp), hl
        inc hl
        ld  e, (hl)
        inc hl
        ld  d, (hl)
        pop hl
        push de
        ret                     ; salta a place_*

; Disegna il satellite IX a raggio D, angolo E: usa dsh_place (shift diretto -> VRAM, 0 buffer)
draw_sat:
        call polar
        ld  (ix+EN_X), b
        ld  (ix+EN_Y), c
        ld  a, c
        sub 7
        ld  c, a                ; C = riga superiore (box 15x15)
        ld  a, b
        sub 7
        ld  b, a                ; B = pixel x sinistro
        and 7
        ld  d, a                ; D = shift destro 0..7
        ld  a, b
        rrca
        rrca
        rrca
        and 31
        ld  b, a                ; B = colonna 0..31
        ; Alternanza interlacciata 2 fasi (15x15): I-E-I <-> E-I-E a 25 Hz
        ; pari = palle esterne ($43), dispari = palla interna ($45/$46)
        ; Negli ultimi 2 s (sat_timer <= 25): solo palle esterne piene ($43).
        push de
        push bc
        ld  a, (sat_timer)
        cp  26
        jr  c, ds_ext
        ld  a, ixl
        sub low sats
        rlca
        rlca
        rlca
        and 3                   ; 0 = sx, 1 = centro, 2 = dx
        ld  hl, ticks
        add a, (hl)
        and 1
        jr  z, ds_ext
        ld  a, 4                ; frame 4 = sola palla interna
        ld  d, $45              ; ciano per satelliti normali
        ld  a, ixl              ; centro = sats + EN_SIZE
        cp  low (sats + EN_SIZE)
        jr  nz, ds_in
        ld  a, (double)
        or  a
        jr  nz, ds_in
        ld  d, $46              ; giallo per centrale con powerup disponibile
ds_in:  ld  a, d
        ld  (ds_col+1), a
        ld  a, (sat_phase)      ; 3 frame palla interna con spuntoni controrotanti (4..6)
        add a, 4
        jr  ds_frm
ds_ext: ld  a, $43              ; magenta per le palle esterne
        ld  (ds_col+1), a
        ld  a, (sat_anim)
ds_frm: add a, a                ; *2
        ld  e, a
        ld  d, 0
        ld  l, a
        ld  h, 0
        add hl, hl              ; *4
        add hl, hl              ; *8
        add hl, hl              ; *16
        add hl, hl              ; *32
        or  a
        sbc hl, de              ; *30
        ld  de, sats_raw
        add hl, de
        pop bc
        pop de
        xor a
        ld  (pl_flip), a
        ; Flag same-cell+same-color prima di dsh_place (evita scritture attributi ridondanti)
        ld  a, (ix+EN_OCOL)
        cp  b
        jr  nz, ds_dc
        ld  a, (ix+EN_OY)
        xor c
        and $F8
        jr  nz, ds_dc
        ld  a, (ds_col+1)
        cp  (ix+EN_ATTR)
        jr  nz, ds_dc
        ld  a, 1
        jr  ds_ds
ds_dc:  xor a
ds_ds:  ld  (ds_same+1), a
        call dsh_place          ; shift diretto in VRAM + clear_old/near/far + store
        ld  a, c
        cp  176                 ; evita attributi oltre la riga 23
        ret nc
ds_same:
        ld  a, 0                ; automodificato: 1 = stessa cella e colore -> salta repaint!
        or  a
        ret nz
        ld  a, b                ; evita wrap attributi da col 31 a col 0
        cp  30
        ret nc
        ld  a, (ds_col+1)
        ld  (ix+EN_ATTR), a
        ld  a, c
        and $F8
        ld  l, a
        ld  h, $58 / 4
        add hl, hl
        add hl, hl
        ld  a, l
        or  b
        ld  l, a
        ld  de, 30
ds_col: ld  a, $43              ; patchato: $43 esterne, $45 ciano interno, $46 giallo centrale
        rept 3
        ld  (hl), a
        inc l
        ld  (hl), a
        inc l
        ld  (hl), a
        add hl, de
        endm
        ret

; Descrizioni: meta', byte per copia, immagini, routine
ob_ast7:        db 3, 14
                dw OBJ_SPR, place_small
ob_ast11:       db 5, 33
                dw OBJ_SPR + 112, place_mid
ob_ast15:       db 7, 45
                dw OBJ_SPR + 376, place_big

ob_bar5:        db 3, 14
                dw OBJ_SPR + 736, place_small
ob_bar7:        db 3, 14
                dw OBJ_SPR + 848, place_small

sat_state:      db 0            ; 0 = attesa, 1 = attivi, >=2 = finiti
sat_timer:      db 0
sat_anim:       db 0
sat_left:       db 0            ; quanti satelliti mancano per il bonus sparo
ast_timer:      db 0
bar_state:      db 0
bar_timer:      db 0
bar_r:          dw 0
bar_dr:         dw 0
bar_a:          db 0
ob_tick:        db 0
ub_x:           dw 0
ub_y:           dw 0
sats_raw:       incbin "sats_raw.bin"
