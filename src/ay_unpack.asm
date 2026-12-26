; =====================================================================
; ay_unpack.asm - Scompatta i brani (formato in tools/convert_classics.py di GeomZX)
; =====================================================================
; Un flusso LZ. HL = dati, DE = destinazione; in uscita puntano subito dopo. Clobber: A, BC
ay_unpack:
        ld  a, (hl)
        inc hl
        cp  189
        jr  nc, ayu_match
        ld  (de), a
        inc de
        jr  ay_unpack
ayu_match:
        inc a
        ret z                   ; 255: fine del flusso
        sub 188
        ld  c, a
        ld  b, 0                ; BC = 2..67 byte gia' visti
        ld  a, (hl)
        inc hl
        push hl
        cpl
        ld  l, a
        ld  h, $FF
        add hl, de              ; HL = DE - 1 - distanza
        ldir
        pop hl
        jr  ay_unpack

; Tema: da differenze a note, sul posto (0 = pausa, 1 = tenuta, bit 7 = attacco)
ay_undiff:
        ld  hl, MUS_LEAD
        ld  c, 32
ayd_loop:
        ld  a, (hl)
        cp  2
        jr  c, ayd_next
        add a, c
        sub 64
        ld  c, a
        or  $80
        ld  (hl), a
ayd_next:
        inc hl
        ld  a, h
        cp  high (MUS_LEAD + 512)
        jr  nz, ayd_loop
        ret
high_end:                       ; deve restare sotto Y_LO ($FC00)

; =====================================================================
; Effetti di fine livello stile arcade Gyruss (nel gap $DA80-$DAFF dopo POLAR_TAB)
;   ay_sfx_warp   -> sweep ascendente scintillante + rumore (72 fr = 1.44 s)
;   ay_sfx_planet -> fanfara ascendente + trillo C6/G6 (96 fr = 1.92 s)
; Non tocca IX, IY, AF' ne' registri ombra (gira nell'ISR IM2).
; =====================================================================
SFX_WARP_LEN    equ 72
SFX_FAN_LEN     equ 96

ay_level_ext:
        dec (hl)
        call z, ay_free_bass
        ld  d, a                ; D = contatore residuo prima del dec
        ld  a, (sfx_mode)
        dec a
        jr  z, al_warp
        dec a
        jr  z, al_fan
        dec a                   ; Z = sfx_mode 3 (1UP extra life: +1 ottava!)
        push af

        ; sfx_mode = 0: chime bonus satelliti (originale, 48 fr)
        ; sfx_mode = 3: fanfara 1UP (+1 ottava, squillante)
        ld  a, SFX_LVL_LEN
        sub d
        rrca
        rrca
        and $0F
        add a, low ay_lvl_notes
        ld  l, a
        ld  h, high ay_lvl_notes
        ld  e, (hl)
        pop af
        jr  nz, al_sat_n
        srl e                   ; +1 ottava: squillo 1UP inconfondibile!
al_sat_n:
        ld  a, 2
        call ay_write
        ld  e, 0
        ld  a, 3
        call ay_write
        ld  a, d
        dec a
        and 3
        add a, a
        add a, 7
        ld  e, a                ; 13, 11, 9, 7
        ld  d, %00111000
        jp  ay_b_write

        ; sfx_mode = 1: warp swoosh (tono ascendente tremulo + rumore filtrato)
al_warp:
        ld  a, d
        rrca
        rrca
        rrca
        rrca
        and $07                 ; R3: 4 -> 0 (periodo cala, tono sale)
        ld  e, a
        ld  a, 3
        call ay_write
        ld  a, d
        rlca
        rlca
        rlca
        rlca
        and $F0
        bit 0, d                ; tremolio scintillante rapido
        jr  z, alw_fl
        xor $30
alw_fl: ld  e, a
        ld  a, 2
        call ay_write
        ld  a, d                ; rumore (R6): 22 -> 4
        rrca
        rrca
        and $1F
        add a, 4
        ld  e, a
        ld  a, 6
        call ay_write
        ld  a, d                ; volume: sale rapido, tiene alto, sfuma negli ultimi 16 fr
        cp  16
        jr  c, alw_vol
        ld  a, SFX_WARP_LEN
        sub d
        cp  14
        jr  c, alw_vol
        ld  a, 14
alw_vol:
        ld  e, a
        ld  d, %00101000        ; tono + rumore sul canale B
        jp  ay_b_write

        ; sfx_mode = 2: fanfara arrivo pianeta (12 note + trillo C6/G6)
al_fan:
        ld  a, SFX_FAN_LEN
        sub d                   ; 0..95
        cp  48
        jr  nc, alf_trill
        rrca
        rrca
        and $0F
        add a, low ay_fan_notes
        ld  l, a
        ld  h, high ay_fan_notes
        jr  nc, alf_ok
        inc h
alf_ok: ld  e, (hl)
        ld  a, d
        dec a
        and 3
        add a, a
        add a, 8                ; 14, 12, 10, 8
        jr  alf_out
alf_trill:
        ld  e, 106              ; C6
        bit 1, d
        jr  z, alf_tv
        ld  e, 71               ; G6
alf_tv: ld  a, d                ; coda sfumata 14 -> 0
        rrca
        rrca
        and $0F
        cp  15
        jr  c, alf_out
        ld  a, 14
alf_out:
        push af
        ld  a, 2
        call ay_write
        ld  e, 0
        ld  a, 3
        call ay_write
        pop af
        ld  e, a
        ld  d, %00111000        ; solo tono sul canale B
        jp  ay_b_write
psst_adr:
        ld  b, e
        ld  c, d
        call plot_addr
        ex  de, hl
        ret
ay_sfx_end:                     ; deve restare sotto SHIP_TAB ($DB00)
