; =====================================================================
; ship.asm - Comandi e nave del giocatore, sempre sull'anello
; =====================================================================

; Z = senso orario, X = antiorario (in basso: sinistra e destra), M = spara, N = livello, S = stelle
read_input:
        xor a
        ld  (ship_turn), a
        ld  a, $7F
        in  a, ($FE)
        cpl
        ld  b, a                ; B: bit 2 = M (fire), bit 3 = N (livello)
        and 8
        ld  (skip_key), a
        ld  a, (ship_dead)
        or  a
        ret nz
        ld  a, $FE
        in  a, ($FE)
        cpl
        rrca
        and 3                   ; bit 0 = Z, bit 1 = X
        ld  c, a
        ld  hl, hold
        jr  z, ri_free
        cp  3
        jr  z, ri_free
        ld  a, (hl)             ; primi 6 frame a mezza velocita', per mirare
        inc (hl)
        jr  nz, ri_h
        dec (hl)
ri_h:   cp  6
        jr  nc, ri_turn
        rrca
        jr  c, ri_fire
ri_turn:
        ld  hl, ship_pos
        ld  a, (hl)
        ld  d, 1                ; +1 orario (Z) -> stelle antiorarie
        inc a
        bit 0, c
        jr  nz, ri_set
        sub 2
        ld  d, -1               ; -1 antiorario (X) -> stelle orarie
ri_set: and 127
        ld  (hl), a
        ld  a, d
        ld  (ship_turn), a
        jr  ri_fire
ri_free:
        ld  (hl), 0

; Ogni pressione spara subito; tenendo premuto si ripete ogni FIRE_DELAY frame
ri_fire:
        ld  hl, fire_wait
        bit 2, b
        jr  nz, ri_down
        ld  (hl), 1
        ret
ri_down:
        dec (hl)
        ret nz
        ld  a, (double)         ; con colpo doppio raffica piu' rapida (10 vs 14)
        or  a
        ld  a, FIRE_DELAY
        jr  z, ri_fd
        ld  a, 10
ri_fd:  ld  (hl), a
        jp  fire

; Esplosione, attesa, ritorno in basso con qualche secondo di invulnerabilita'
ship_step:
        ld  hl, ship_dead
        ld  a, (hl)
        or  a
        jr  z, sp_inv
        dec (hl)
        jr  z, sp_back
        cp  DEAD_TIME - 30
        ret c
        ld  a, (ship_pos)       ; pioggia di scintille: 4 per frame, a velocita' diverse
        add a, a
        ld  e, a
        ld  d, SHIP_R
        call polar
        ld  a, 4
sp_rain:
        push af
        push bc
        call random
        and 3
        add a, 3
        ld  hl, 47 * 256 + 1    ; vivono abbastanza da uscire dallo schermo
        call emit_sparks
        pop bc
        pop af
        dec a
        jr  nz, sp_rain
        ret
sp_back:
        ld  a, (lives)
        or  a
        jr  nz, sp_new
        inc a
        ld  (game_over), a
        ret
sp_new: ld  a, 64
        ld  (ship_pos), a
        ld  a, INV_TIME
        ld  (ship_inv), a
        ret
sp_inv: inc hl                  ; ship_inv
        ld  a, (hl)
        or  a
        ret z
        dec (hl)
        ret

; La nave e' colpita. Carry = colpo valido (era presente e vulnerabile). Conserva IX
hit_ship:
        ld  hl, (ship_dead)     ; ship_dead, ship_inv
        ld  a, h
        or  l
        ret nz
        ld  a, DEAD_TIME
        ld  (ship_dead), a
        ld  a, (double)         ; se si perde il colpo doppio, i satelliti potranno tornare
        or  a
        jr  z, hs_nodbl
        xor a
        ld  (double), a
        ld  (sat_state), a
        ld  a, 40
        ld  (sat_timer), a
hs_nodbl:
        ld  hl, lives
        dec (hl)
        push ix
        ld  ix, ship_rec
        call clear_old
        call show_lives
        pop ix
        call ay_sfx_hit
        scf
        ret

; Ridisegnata a ogni spostamento; da ferma un frame si' e uno no, perche' stelle e navicelle
; che le passano sopra la cancellano
draw_ship:
        ld  hl, (ship_dead)
        ld  a, l
        or  a
        ret nz
        bit 2, h                ; invulnerabile: lampeggia
        jr  z, dsh_vis
        ld  ix, ship_rec
        jp  clear_old
dsh_vis:
        ld  a, (ship_pos)
        ld  hl, ship_old
        cp  (hl)
        jr  nz, dsh_go
        ld  a, (ticks)
        rrca
        ret c
        ld  a, (hl)
dsh_go: ld  (hl), a
        ld  l, a
        sub 33                  ; meta' bassa (posti 33-95): dal basso in alto
        cp  63
        sbc a, a
        ld  (pl_flip), a
        ld  h, 0
        add hl, hl
        add hl, hl
        ld  de, ship_tab
        add hl, de
        call dsh_shift          ; carica sprite, decodifica col+shift, cache in ship_buf (45 B)
        ld  ix, ship_rec
        call place_big
        ld  a, c                ; sempre bianca, anche se una navicella ci e' passata sopra
        and $F8
        ld  l, a
        ld  h, $58 / 4
        add hl, hl
        add hl, hl
        ld  a, l
        or  b
        ld  l, a
        ld  de, 30
        ld  a, $47
        rept 3
        ld  (hl), a
        inc l
        ld  (hl), a
        inc l
        ld  (hl), a
        add hl, de
        endm
        ret

ship_pos:       db 0
ship_old:       db $FF
hold:           db 0
fire_wait:      db 1
ship_dead:      db 0            ; frame prima di riapparire
ship_inv:       db 0            ; frame di invulnerabilita' (deve seguire ship_dead)
lives:          db LIVES
double:         db 0            ; 1 = colpo doppio, dal satellite centrale
game_over:      db 0
skip_key:       db 0
