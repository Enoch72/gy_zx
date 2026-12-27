; =====================================================================
; shots.asm - Spari, in coordinate polari: cambia solo il raggio
;   PSHOTS del giocatore, verso il centro: 3 colpi, ognuno con il suo gemello per il colpo
;   doppio (i due si avvicinano da soli, come vuole la prospettiva). ESHOTS nemici.
;   Si disegna la testa e si cancella il punto di 2 frame prima: resta una scia di 2 punti.
; =====================================================================
SHOTS           equ 3
PSHOTS          equ SHOTS * 2
ESHOTS          equ 4
SH_R            equ 0           ; raggio, 0 = libero
SH_A            equ 1
SH_X            equ 2
SH_Y            equ 3
SH_H1           equ 4           ; indirizzo (alto 0 = niente), maschera
SH_H2           equ 7
SH_SIZE         equ 10
SH_KILL         equ $F0         ; in SH_R: finisce al prossimo giro
SH_MAX          equ 96          ; oltre (o sotto zero) lo sparo e' finito
R_THIN          equ 48          ; piu' lontano di cosi' e' largo 1 pixel
EF_WAIT         equ 10          ; frame minimi tra due spari nemici

update_shots:
        call sync_row11_guard
        xor a
        ld  (shots_n), a
        ld  (us_enemy), a
        ld  a, -2               ; velocita' spari giocatore: 2 px/frame
        ld  (us_step+1), a
        ld  ix, shots
        ld  b, PSHOTS
        call us_loop
        ld  a, 1
        ld  (us_step+1), a
        ld  (us_enemy), a
        ld  b, ESHOTS
us_loop:
        ld  a, (ix+SH_R)
        or  a
        jp  z, us_next
        push bc
        call us_erase
        ld  l, (ix+SH_H1)       ; H2 = H1
        ld  h, (ix+SH_H1+1)
        ld  a, (ix+SH_H1+2)
        ld  (ix+SH_H2), l
        ld  (ix+SH_H2+1), h
        ld  (ix+SH_H2+2), a
        ld  (ix+SH_H1+1), 0
us_move:
        ld  a, (ix+SH_R)
us_step:
        add a, 0                ; automodificato
        dec a                   ; cattura anche A == 0 (con passo -2): 0 -> $FF >= SH_MAX-1
        cp  SH_MAX - 1
        jp  nc, us_dead
        inc a
        ld  (ix+SH_R), a
        ld  d, a
        ld  e, (ix+SH_A)
        call polar
        ld  (ix+SH_X), b
        ld  (ix+SH_Y), c
        ld  a, d
        cp  R_THIN              ; Carry=1 se r < 48 (1 px), 0 se r >= 48 (2 px)
        call us_plot
        ld  a, (us_enemy)
        or  a
        jr  nz, us_fhit

        ld  hl, shots_n
        inc (hl)
        ld  a, (ix+SH_R)        ; vicino al centro: colpisce chi e' a riposo?
        cp  24
        call c, hit_resting
        jp  us_done

us_fhit:
        ld  a, (ix+SH_R)        ; alla distanza della nave?
        sub SHIP_R - 6
        cp  10
        jr  nc, us_done
        ld  a, (ship_pos)
        add a, a
        sub (ix+SH_A)
        add a, 4                ; 8 pixel
        cp  9
        jr  nc, us_done
        call hit_ship
        jr  nc, us_done
        ld  (ix+SH_R), SH_KILL
        jr  us_done
us_dead:
        call us_erase
        ld  (ix+SH_R), 0
us_done:
        pop bc
us_next:
        ld  de, SH_SIZE
        add ix, de
        dec b
        jp  nz, us_loop
        ret

; Accende B = x, C = y. Carry = largo 1 pixel, altrimenti 2. Output: DE = indirizzo, C = maschera
us_plot:
        push af
        call sh_chk_row11
        jr  c, ups_skip
        ; plot_addr inlined (risparmia call/ret = 27 T per sparo)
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
        ld  c, a
        pop af
        jr  c, up_thin
        ld  a, c
        srl a
        or  c
        ld  c, a
up_thin:
        ld  a, (de)
        or  c
        ld  (de), a
        call us_set_attr
        ld  (ix+SH_H1), e
        ld  (ix+SH_H1+1), d
        ld  (ix+SH_H1+2), c
        ret
us_set_attr:
        ld  a, (ticks)
        and 2                   ; tutti i proiettili: giallo ($46) / rosso ($42) ogni 2 frame
        add a, a
        xor $46
        push af
        ld  a, d
        rrca
        rrca
        rrca
        and 3
        or  $58
        ld  h, a
        ld  l, e
        pop af
        ld  (hl), a
        ret
ups_skip:
        pop af
        ld  de, 0
        ld  c, 0
        ret

us_erase:
        ld  h, (ix+SH_H2+1)
        inc h
        dec h
        ret z
        ld  (ix+SH_H2+1), 0
        ld  l, (ix+SH_H2)
        call sh_addr_row11
        ret c
        ld  a, (ix+SH_H2+2)
        cpl
        and (hl)
        ld  (hl), a
ue_attr_white:                  ; ripristina attributo bianco ($47) nella cella HL
        ld  a, h
        rrca
        rrca
        rrca
        and 3
        or  $58
        ld  h, a
        ld  (hl), $47
        ret

; Un colpo del giocatore, se ce n'e' uno libero; doppio con il bonus
fire:   ld  ix, shots
        ld  de, SH_SIZE
        ld  b, SHOTS
fi_find:
        ld  a, (ix+SH_R)
        or  (ix+SHOTS*SH_SIZE+SH_R)
        jr  z, fi_got
        add ix, de
        djnz fi_find
        ret
fi_got: ld  a, (ship_pos)
        add a, a
        ld  c, a
        ld  (ix+SH_R), SHIP_R - 6
        ld  a, (double)
        or  a
        jr  z, fi_one
        ld  a, c
        add a, 3
        ld  (ix+SHOTS*SH_SIZE+SH_A), a
        ld  (ix+SHOTS*SH_SIZE+SH_R), SHIP_R - 6
        dec c
        dec c
        dec c
fi_one: ld  (ix+SH_A), c
        jp  ay_sfx_fire

; Ogni tanto una navicella in attacco spara verso il giocatore; piu' spesso nei livelli alti
; e quando restano meno di 3 navicelle. Cooldown ef_wait scalato per livello (10..6).
enemy_fire:
        ld  a, (ship_dead)
        or  a
        ret nz
        ld  hl, ef_wait
        ld  a, (hl)
        or  a
        jr  z, ef_go
        dec (hl)
        ret
ef_go:  ld  a, (level)
        cp  10
        jr  c, ef_lev
        ld  a, 10
ef_lev: ld  c, a
        add a, a
        add a, a
        add a, a
        add a, a                ; * 16
        sub c
        sub c                   ; * 14
        add a, 28               ; liv 1 = 42 (~16%), liv 5 = 98 (~38%), liv 10+ = 168 (~66%)
        ld  c, a
        ld  a, (alive_n)
        cp  3
        ld  e, a                ; E = alive_n (riutilizzato sotto)
        jr  nc, ef_prob
        ld  a, c
        add a, 64               ; < 3 navicelle: +64 (max 255)
        jr  nc, ef_pcap
        sbc a, a                ; Carry=1 -> $FF (1 byte)
ef_pcap:
        ld  c, a
ef_prob:
        call random
        cp  c
        ret nc
        ld  b, 8                ; round-robin: fino a 8 slot consecutivi
ef_try: push bc
        ld  a, (frame)          ; scorre gli slot 0..15 senza casualita'
        add a, b
        and MAX_ENEMIES - 1
        rrca
        rrca
        rrca
        ld  l, a
        and $1F
        add a, high enemies
        ld  h, a
        ld  a, l
        and $E0
        ld  l, a
        ld  a, (hl)
        dec a                   ; ST_FLY
        jr  nz, ef_next
        push hl
        pop ix
        ld  a, (level)          ; r_max = min(63, 38 + level * 2): liv 1=40, liv 13+=63
        add a, a
        add a, 38
        cp  64
        jr  c, ef_rm
        ld  a, 63
ef_rm:  ld  c, a
        ld  a, (ix+EN_R+1)      ; evita r=0
        or  a
        jr  z, ef_next
        cp  c
        jr  nc, ef_next
        ld  c, a
        ld  a, e                ; con < 3 nemici spara anche fuori finestra
        cp  3
        jr  c, ef_slot
        ld  a, (ship_pos)
        add a, a
        sub (ix+EN_A+1)
        add a, 40               ; finestra ±40 (~±56 gradi)
        cp  81
        jr  c, ef_slot
ef_next:
        pop bc
        djnz ef_try
        ret
ef_slot:
        pop bc
        ld  hl, shots + PSHOTS * SH_SIZE
        ld  de, SH_SIZE
        ld  b, ESHOTS
ef_find:
        ld  a, (hl)
        or  a
        jr  z, ef_got
        add hl, de
        djnz ef_find
        ret
ef_got: ld  a, (ix+EN_R+1)      ; vero raggio della nave (pop bc aveva sovrascritto C!)
        ld  (hl), a
        inc hl
        call shot_emit_a
        ld  (hl), a
ef_set_cd:
        ld  a, (level)          ; cooldown 10 (liv 1) -> 6 (liv 5+)
        cp  5
        jr  c, ef_cd
        ld  a, 5
ef_cd:  cpl
        add a, 12               ; 11 - a (risparmia 1 B)
        ld  (ef_wait), a
        ret
