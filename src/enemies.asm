; =====================================================================
; enemies.asm - Navicelle: movimento in coordinate polari, riposo, squadriglie
;
; Quelle in volo si aggiornano tutte a ogni frame. Quelle a riposo sono puntini 2x2 su due
; anelli che ruotano piano attorno al centro; se ne aggiorna un quarto per frame.
; =====================================================================
; Record di 32 byte allineati: dentro un record basta inc l. L'ordine segue move_enemy.
EN_STATE        equ 0           ; vedi ST_*
EN_COUNT        equ 1           ; frame rimasti nel tratto
EN_DR           equ 2           ; velocita' radiale 8.8
EN_R            equ 4           ; raggio 8.8
EN_DA           equ 6           ; velocita' angolare 8.8
EN_A            equ 8           ; angolo 8.8, 256 = giro, orario da 0 = alto
EN_HEAD         equ 10          ; direzione rispetto al raggio
EN_ATTR         equ 11
EN_TYPE         equ 12          ; 0 o high SLOT_STEP
EN_X            equ 13          ; centro sullo schermo
EN_Y            equ 14
EN_OSIZE        equ 15          ; immagine sullo schermo: 0-2, 3 = puntino, $FF = nessuna
EN_OCOL         equ 16
EN_OY           equ 17
EN_DMASK        equ 18
EN_PATH         equ 19          ; prossimo tratto; byte alto 0 = sta tornando a riposo
EN_RESTR        equ 21          ; posto a riposo: raggio, angolo
EN_RESTA        equ 22
EN_DELAY        equ 23
EN_SQUAD        equ 24          ; bit della squadriglia
EN_OVER         equ 25          ; 1 = sta entrando: vola sopra la nave, niente collisioni
EN_OPTR         equ 26          ; bitmap precedente (per OR / AND~ su 7x7 e 11x11)
EN_OFLIP        equ 28          ; pl_flip precedente
EN_SIZE         equ 32

ST_DEAD         equ 0
ST_FLY          equ 1
ST_WAIT         equ 2           ; in partenza tra EN_DELAY frame
ST_REST         equ 3
ST_OUT          equ 4           ; non ancora entrata

update_enemies:
        ld  hl, frame
        inc (hl)
        ld  a, (hl)
        rrca
        jr  c, ue_rot
        ld  hl, rest_rot        ; gli anelli ruotano
        inc (hl)
ue_rot: xor a
        ld  (sq_flying), a
        ld  ix, enemies
        ld  b, MAX_ENEMIES
ue_loop:
        ld  a, (ix+EN_STATE)
        or  a
        jr  z, ue_next
        cp  ST_REST
        jr  z, ue_rest
        jr  nc, ue_next
        ld  hl, sq_flying
        ld  c, a
        ld  a, (ix+EN_SQUAD)
        or  (hl)
        ld  (hl), a
        dec c
        jr  z, ue_fly
        dec (ix+EN_DELAY)
        jr  nz, ue_restq        ; finche' aspetta resta un puntino
        call clear_dot
        ld  (ix+EN_STATE), ST_FLY
ue_fly: push bc
        call move_enemy
        pop bc
        jr  ue_next
ue_restq:
        ld  a, (ix+EN_OSIZE)    ; chi entra adesso non ha ancora un puntino
        cp  3
        jr  nz, ue_next
ue_rest:
        ld  a, (frame)
        xor b
        and 1                   ; 2x piu' fluido (25 Hz invece di 12.5 Hz)
        jr  nz, ue_next
        push bc
        call move_dot
        pop bc
ue_next:
        ld  de, EN_SIZE
        add ix, de
        djnz ue_loop
        ret

; ---------------------------------------------------------------------
move_enemy:
        ld  a, ixh
        ld  h, a
        ld  a, ixl
        inc a
        ld  l, a
        ld  a, (hl)
        or  a
        jr  nz, me_go
        push hl
        call load_segment
        pop hl
        ret c                   ; arrivata al suo posto
me_go:  dec (hl)
        inc l
        ld  c, (hl)             ; raggio += dr
        inc l
        ld  b, (hl)
        inc l
        ld  a, (hl)
        add a, c
        ld  (hl), a
        inc l
        ld  a, (hl)
        adc a, b
        ld  (hl), a
        ld  d, a                ; D = raggio
        inc l
        ld  c, (hl)             ; angolo += da
        inc l
        ld  b, (hl)
        inc l
        ld  a, (hl)
        add a, c
        ld  (hl), a
        inc l
        ld  a, (hl)
        adc a, b
        ld  (hl), a
        ld  e, a                ; E = angolo
        inc l

        ; --- Posa * 8: 12-15 e 0-4 verso l'alto, 5-11 ribaltate ---
        add a, (hl)
        add a, 8
        rrca
        and $78
        add a, 32
        and $7F
        cp  72
        ld  c, 0
        jr  c, me_up
        cpl
        add a, 129
        inc c
me_up:  ld  (me_pose+1), a
        ld  a, c
        ld  (pl_flip), a
        inc l
        inc l
        ld  a, (hl)
        ld  (me_type+1), a
        push hl
        call polar              ; B = x, C = y
        pop hl
        inc l
        ld  (hl), b
        inc l
        ld  (hl), c

        ; --- Dimensione dal raggio, angolo in alto a sinistra ---
        ld  a, d
        ld  de, 5 * 256 + 72
        ld  hl, place_mid
        cp  R_MED
        jr  c, me_small
        cp  R_BIG
        jr  c, me_size
        ld  de, 7 * 256 + 144
        ld  hl, place_big
        jr  me_size
me_small:
        ld  de, 3 * 256
        ld  hl, place_small
me_size:
        ld  (me_place+1), hl
        ld  a, c
        sub d
        ld  c, a                ; C = riga in alto
        ld  a, b
        sub d
        ld  b, a
        and 7
me_pose:
        add a, 0                ; posa * 8, automodificato
        add a, e
        ld  l, a
        ld  h, high PTR_TAB
        ld  e, (hl)
        inc h
        ld  a, (hl)
me_type:
        add a, 0                ; tipo, automodificato
        ld  h, a
        ld  l, e                ; HL = immagine
        ld  a, b
        rrca
        rrca
        rrca
        and 31
        ld  b, a                ; B = colonna
me_place:
        call place_big

        call test_shots
        jr  c, kill_enemy

        ; --- Contro la nave: stesso raggio (84) e quasi lo stesso angolo ---
        ld  a, (ix+EN_R+1)
        cp  SHIP_R - 9
        ret c
        ld  a, (ix+EN_OVER)     ; chi entra vola sopra
        or  a
        ret nz
        ld  c, 5                ; 10 pixel
        call near_ship
        ret nc
        call hit_ship
        ret nc                  ; nave gia' distrutta o invulnerabile
; Navicella IX distrutta
kill_enemy:
        ld  (ix+EN_STATE), ST_DEAD
        ld  hl, alive_n
        dec (hl)
        call chk_squad_bonus
; Toglie l'oggetto IX con un'esplosione
explode:
        ld  a, 1                ; +100 pt
        call add_score
        call clear_old
        call ay_sfx_explode
        ld  b, (ix+EN_X)
        ld  c, (ix+EN_Y)
        ld  a, (ix+EN_R+1)
        jp  spawn_sparks

; Carry = angolo di IX entro C dalla nave
near_ship:
        ld  a, (ship_pos)
        add a, a
        sub (ix+EN_A+1)
        add a, c
        ld  b, a
        ld  a, c
        add a, a
        cp  b                   ; B <= 2C?
        ccf
        ret

; Carry = uno sparo del giocatore ha colpito IX (e finisce al prossimo giro)
test_shots:
        ld  a, (shots_n)
        or  a
        ret z
        add a, 4                ; tolleranza polare: 4 (lontani), 5 (medi), 6 (vicini)
        ld  c, a
        ld  d, (ix+EN_R+1)
        ld  e, (ix+EN_A+1)
        ld  hl, shots
        ld  b, PSHOTS
mh_loop:
        ld  a, (hl)
        or  a
        jr  z, mh_next
        push hl
        inc hl                  ; SH_A: prima l'angolo
        ld  a, (hl)
        sub e
        add a, c                ; |da| < C?
        srl a
        cp  c
        jr  nc, mh_no
        dec hl                  ; SH_R: poi il raggio
        ld  a, (hl)
        sub d
        add a, c
        srl a
        cp  c
        jr  nc, mh_no
        pop hl
        ld  (hl), SH_KILL
        scf
        ret
mh_no:  pop hl
mh_next:
        ld  a, l
        add a, SH_SIZE
        ld  l, a
        jr  nc, mh_nc
        inc h
mh_nc:  djnz mh_loop
        or  a
        ret

; Tratto successivo. Carry = traiettoria e rientro finiti: la navicella ora riposa
load_segment:
        ld  h, (ix+EN_PATH+1)
        inc h
        dec h
        jr  z, ls_rest
        ld  l, (ix+EN_PATH)
        ld  a, (hl)
        or  a
        jr  z, ls_home
        ld  (ix+EN_COUNT), a
        inc hl
        ld  a, (hl)
        ld  (ix+EN_DR), a
        inc hl
        ld  a, (hl)
        ld  (ix+EN_DR+1), a
        inc hl
        ld  a, (hl)
        ld  (ix+EN_DA), a
        inc hl
        ld  a, (hl)
        ld  (ix+EN_DA+1), a
        inc hl
        ld  a, (hl)
        ld  (ix+EN_HEAD), a
        inc hl
        ld  (ix+EN_PATH), l
        ld  (ix+EN_PATH+1), h
        or  a
        ret

ls_home:                        ; 16 frame per raggiungere il posto a riposo
        ld  (ix+EN_PATH+1), 0
        ld  (ix+EN_COUNT), 16
        ld  (ix+EN_HEAD), 128   ; punta verso il centro
        ld  a, (ix+EN_RESTR)
        sub (ix+EN_R+1)
        call ls_16th
        ld  (ix+EN_DR), l
        ld  (ix+EN_DR+1), h
        ld  a, (rest_rot)
        add a, 8                ; dove sara' tra 16 frame
        add a, (ix+EN_RESTA)
        sub (ix+EN_A+1)
        call ls_16th
        ld  (ix+EN_DA), l
        ld  (ix+EN_DA+1), h
        or  a
        ret

ls_16th:                        ; HL = A (con segno) * 256 / 16
        ld  l, a
        rlca
        sbc a, a
        ld  h, a
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ret

ls_rest:
        ld  a, (chance_mode)
        or  a
        jp  nz, chance_exit     ; nel Chance Stage: esce fuori schermo invece di restare al centro
        ld  (ix+EN_STATE), ST_REST
        ld  (ix+EN_OVER), 0
        call clear_old
        call move_dot
        scf
        ret

; --- Puntino a riposo: x e y pari, cosi' sta in un byte e in una cella ---
move_dot:
        ld  d, (ix+EN_RESTR)
        ld  (ix+EN_R+1), d      ; da qui ripartira'
        ld  a, (rest_rot)
        add a, (ix+EN_RESTA)
        ld  (ix+EN_A+1), a
        ld  e, a
        call polar
        ld  (ix+EN_X), b
        ld  (ix+EN_Y), c
        call plot_addr          ; DE = indirizzo, A = maschera (pixel-per-pixel!)
        ld  c, a
        srl a
        or  c
        ld  b, a
        push bc
        ld  a, (ix+EN_OSIZE)
        cp  3
        call z, erase_dot
        pop bc
        ld  (ix+EN_OSIZE), 3
        ld  (ix+EN_OCOL), e
        ld  (ix+EN_OY), d
        ld  (ix+EN_DMASK), b
        ld  a, (de)
        or  b
        ld  (de), a
        ld  a, d                ; evita spill su cella verticale successiva (y & 7 == 7)
        inc a
        and 7
        jr  z, md_attr
        inc d
        ld  a, (de)
        or  b
        ld  (de), a
md_attr:
        ld  a, d                ; colore
        rrca
        rrca
        rrca
        and 3
        or  $58
        ld  d, a
        ld  a, (ix+EN_ATTR)
        ld  (de), a
        ret

clear_dot:
        push bc
        call clear_old
        pop bc
        ret

; Sparo IX (vicino al centro) contro i puntini. Conserva IX
hit_resting:
        ld  d, (ix+SH_X)
        ld  e, (ix+SH_Y)
        ld  hl, enemies
        ld  b, MAX_ENEMIES
hr_loop:
        ld  a, (hl)
        cp  ST_WAIT
        jr  z, hr_test
        cp  ST_REST
        jr  nz, hr_next
hr_test:
        set 3, l                ; EN_X = 13, EN_Y = 14
        set 2, l
        inc l
        ld  a, (hl)
        sub d
        add a, 4                ; |dx| <= 4
        cp  9
        jr  nc, hr_no
        inc l
        ld  a, (hl)
        sub e
        add a, 4
        cp  9
        jr  c, hr_hit
hr_no:  ld  a, l
        and $E0
        ld  l, a
hr_next:
        ld  a, l
        add a, EN_SIZE
        ld  l, a
        jr  nc, hr_nc
        inc h
hr_nc:  djnz hr_loop
        ret
hr_hit: ld  (ix+SH_R), SH_KILL
        ld  a, l
        and $E0
        ld  l, a
        push ix
        push hl
        pop ix
        call kill_enemy
        pop ix
        ret

; ---------------------------------------------------------------------
; Da polari a schermo. Input: D = raggio (0-166), E = angolo. Output: B = x, C = y
; Conserva D, E
polar_far:                      ; oltre la tabella: somma di due meta'
        push de
        srl a
        ld  d, a
        push af
        call polar
        pop af
        pop de
        push de
        push bc
        neg
        add a, d
        ld  d, a
        call polar
        pop hl
        ld  a, b
        add a, h
        sub 128
        ld  b, a
        ld  a, c
        add a, l
        sub 96
        ld  c, a
        pop de
        ret
polar:
        ld  a, d
        cp  84
        jr  nc, polar_far
        cp  42
        jr  c, po_small
        call po_lookup
po_quad:
        ld  a, e
        rlca
        jr  c, po_left
        rlca
        ld  a, 128
        jr  c, po_q1
        add a, c                ; in alto a destra
        ld  l, a
        ld  a, 96
        sub b
        ld  c, a
        ld  b, l
        ret
po_q1:  add a, b                ; in basso a destra
        ld  b, a
        ld  a, 96
        add a, c
        ld  c, a
        ret
po_left:
        rlca
        ld  a, 128
        jr  c, po_q3
        sub c                   ; in basso a sinistra
        ld  l, a
        ld  a, 96
        add a, b
        ld  c, a
        ld  b, l
        ret
po_q3:  sub b                   ; in alto a sinistra
        ld  b, a
        ld  a, 96
        sub c
        ld  c, a
        ret

po_small:
        or  a
        jr  z, po_zero
        ld  b, 0
po_dbl: inc b
        add a, a
        cp  42
        jr  c, po_dbl
        push bc
        call po_lookup
        pop af
po_shr: dec a
        jr  z, po_last
        srl b
        srl c
        jr  po_shr
po_last:
        srl b
        jr  nc, po_lc
        inc b
po_lc:  srl c
        jr  nc, po_quad
        inc c
        jr  po_quad
po_zero:
        ld  bc, $8060
        ret

; Input: A = raggio in 42..83, E = angolo. Output: C = sin, B = cos
po_lookup:
        sub 42
        rrca
        rrca
        ld  h, a
        and $C0
        ld  l, a
        xor h
        add a, high POLAR_TAB
        ld  h, a
        ld  a, e
        and 63
        or  l
        ld  l, a
        ld  c, (hl)             ; C = seno, B = coseno (nel quarto di giro)
        xor 63
        ld  l, a
        ld  b, (hl)
        ret

; =====================================================================
; Squadriglie. Prima entrano una alla volta da fuori schermo e si mettono a riposo; quando ci sono tutte
; ripartono a turno, SQUADS_FLY per volta.
; =====================================================================
init_enemies:
        ld  ix, enemies
        ld  c, 0                ; C = numero della navicella
ie_loop:
        push ix                 ; azzera il record
        pop hl
        ld  b, EN_SIZE
ie_clr: ld  (hl), 0
        inc hl
        djnz ie_clr
        ld  (ix+EN_STATE), ST_OUT
        ld  (ix+EN_OSIZE), $FF
        ld  a, c
        rrca
        rrca
        and SQUADS - 1          ; squadriglia
        ld  e, a
        ld  d, 0
        ld  hl, squad_attr
        add hl, de
        ld  a, (hl)
        ld  (ix+EN_ATTR), a
        bit 0, e                ; squadriglie dispari: secondo tipo
        jr  z, ie_type
        ld  (ix+EN_TYPE), high SLOT_STEP
ie_type:
        inc e
        ld  a, $80
ie_bit: rlca
        dec e
        jr  nz, ie_bit
        ld  (ix+EN_SQUAD), a
        ld  a, c
        rrca
        ld  (ix+EN_RESTR), 12
        jr  nc, ie_ring
        ld  (ix+EN_RESTR), 20
ie_ring:
        ld  a, c
        add a, a
        add a, a
        add a, a
        add a, a
        ld  (ix+EN_RESTA), a
        ld  de, EN_SIZE
        add ix, de
        inc c
        ld  a, c
        cp  MAX_ENEMIES
        jr  nz, ie_loop
        ld  (alive_n), a
        xor a
        ld  (sq_entered), a
        ld  (sq_flying), a
        ld  (sq_turn), a
        inc a
        ld  (sq_wait), a
        ret

squads_step:
        ld  a, (ship_dead)      ; niente partenze mentre la nave non c'e'
        or  a
        ret nz
        ld  hl, sq_wait
        ld  a, (hl)
        or  a
        jr  z, ss_ready
        dec (hl)
        ret
ss_ready:
        ld  a, (sq_flying)      ; quante sono in volo?
        ld  bc, 4 * 256
ss_cnt: rrca
        jr  nc, ss_c
        inc c
ss_c:   djnz ss_cnt
        ld  a, (sq_entered)
        cp  SQUADS
        jr  nc, ss_attack
        ld  b, a
        if defined STRESS
        ld  a, c
        cp  SQUADS_ENTER
        else
        ld  a, (level)          ; da livello 2 entrano 2 squadriglie alla volta
        cp  2
        ld  a, SQUADS_ENTER
        jr  c, ss_ent_ok
        inc a
ss_ent_ok:
        cp  c
        jr  z, ss_ent_no
        jr  c, ss_ent_no
        jr  ss_ent_go
ss_ent_no:
        ret
ss_ent_go:
        endif
        if defined STRESS
        ret nc
        endif
        ld  hl, sq_entered
        inc (hl)
        ld  a, (chance_mode)
        or  a
        jr  nz, sse_ext         ; chance stage: solo esterni
        ld  a, (warps_left)
        cp  3
        jr  nc, sse_ext         ; warp 3: solo esterni
        cp  2
        jr  nz, sse_w1
        bit 0, b                ; warp 2: 50/50 (squadriglie 1, 3 dal centro)
        jr  z, sse_ext
        jr  sse_ctr
sse_w1: ld  a, b                ; warp 1: 75% dal centro (squadriglie 1, 2, 3)
        or  a
        jr  z, sse_ext
sse_ctr:
        call sse_pick_ov        ; imposta la_ov+1 (0=attacco attivo, 1=EN_OVER; Terra=100%)
        ld  de, attack_list
        ld  a, 16               ; parte dal pianeta/centro
        jr  sse_go
sse_ext:
        ld  a, 1
        ld  (la_ov+3), a        ; entrata esterna: sempre EN_OVER = 1
        ld  de, entry_list
        ld  a, R_ENTRY          ; parte dall'esterno (116)
sse_go: ld  (la_er+1), a
        ld  c, ST_OUT
        jr  launch
ss_attack:
        if defined STRESS
        ld  a, c
        cp  SQUADS_FLY
        ret nc
        else
        ld  a, (level)          ; da livello 3 attaccano 3 squadriglie insieme
        cp  3
        ld  a, SQUADS_FLY
        jr  c, ss_fly_ok
        inc a
ss_fly_ok:
        cp  c
        ret z
        ret c
        endif
        ld  hl, sq_turn
        ld  a, (hl)
        inc (hl)
        and SQUADS - 1
        ld  b, a
        ld  de, attack_list
        ld  c, ST_REST          ; una squadriglia in volo o distrutta non ne ha: tocca alla dopo

; Fa partire le navicelle della squadriglia B che sono nello stato C. DE = elenco traiettorie
launch: ld  a, (level)          ; traiettoria: (livello * 3 + turno + squadriglia) mod 8
        ld  l, a
        add a, a
        add a, l
        add a, b
        ld  hl, sq_turn
        add a, (hl)
        and 7
        add a, a
        ld  l, a
        ld  h, 0
        add hl, de
        ld  e, (hl)
        inc hl
        ld  d, (hl)
        ld  a, b                ; prima navicella: squadriglia * 4 * 32
        rrca
        ld  l, a
        and $7F
        add a, high enemies
        ld  h, a
        ld  a, l
        and $80
        ld  l, a
        push hl
        pop ix
        ld  l, b                ; L = squadriglia, H = attesa
        ld  h, 1
        ld  b, SQUAD_N
la_loop:
        ld  a, (ix+EN_STATE)
        cp  c
        jr  nz, la_next
        ld  (ix+EN_STATE), ST_WAIT
        ld  (ix+EN_DELAY), h
        ld  (ix+EN_PATH), e
        ld  (ix+EN_PATH+1), d
        ld  (ix+EN_COUNT), 0
        ld  a, (level)          ; pausa fra partenze piu' breve nei livelli alti
        cp  6
        ld  a, 16
        jr  nc, la_wq
        ld  a, (level)
        cp  3
        ld  a, 22
        jr  nc, la_wq
        ld  a, 26
la_wq:  ld  (sq_wait), a
        ld  a, c
        cp  ST_OUT
        jr  nz, la_gap
la_ov:  ld  (ix+EN_OVER), 1     ; 1 = sorvola la nave, 0 = attacco (collisione attiva)
la_er:  ld  a, R_ENTRY
        ld  (ix+EN_R+1), a
        cp  R_ENTRY
        ld  a, l
        jr  z, la_oa
        rrca                    ; centro: 4 direzioni (0, 64, 128, 192)
        rrca
        and $C0
        jr  la_sa
la_oa:  rrca                    ; esterno: alto (0) o basso (128)
        and $80
la_sa:  ld  (ix+EN_A+1), a
la_gap: ld  a, h
        add a, SPAWN_GAP
        ld  h, a
la_next:
        push de
        ld  de, EN_SIZE
        add ix, de
        pop de
        djnz la_loop
        ret

squad_attr:     db $46, $45, $43, $44   ; giallo, ciano, magenta, verde (brillanti)
frame:          db 0
rest_rot:       db 0
alive_n:        db 0
sq_flying:      db 0            ; un bit per squadriglia
sq_entered:     db 0
sq_turn:        db 0
sq_wait:        db 0

; Sprite ridotti della nave del giocatore (gap prima di $8800, 29 B)
ship_med:                       ; 11x11 in 2 byte x 11 righe
        db $01, $00, $01, $00, $03, $80, $03, $80, $07, $C0, $0F, $E0
        db $1D, $70, $37, $D8, $24, $48, $04, $40, $00, $00
ship_sm:                        ; 7x7 in 1 byte x 7 righe
        db $08, $08, $1C, $3E, $77, $49, $08

; Fine livello normale (0 navi e 0 oggetti): attesa 2 s, poi next_level
level_cleared:
        call pause_2s
        jp  next_level

; Pausa di 2 secondi (100 frame a 50 Hz) con nave, spari e stelle veloci attivi
pause_2s:
        ld  b, 100
p2_loop:
        push bc
        call wait_vblank
        call read_input
        call update_shots
        call ship_step
        call draw_ship
        call update_points
        call show_fps
        pop bc
        ld  a, (skip_key)
        or  a
        ret nz
        djnz p2_loop
        ret

        ds ($100 - ($ and $FF)) and $FF
enemies:        ds MAX_ENEMIES * EN_SIZE
; Record della nave (solo colore e posizione precedente), dei 3 satelliti, dell'asteroide e barriera
ship_rec:       ds EN_SIZE
sats:           ds 3 * EN_SIZE
asteroid:       ds EN_SIZE
bar1:           ds EN_SIZE
bar2:           ds EN_SIZE
