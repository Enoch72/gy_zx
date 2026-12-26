; =====================================================================
; expand.asm - Dalle navicelle grezze a quelle ruotate, specchiate e spostate
;
; Una navicella grezza ha 5 pose (0, 22.5, 45, 67.5, 90 gradi). Le 4 verso sinistra si
; ottengono specchiando i bit, quelle verso il basso a video, disegnando dal basso in alto.
; Ogni passo espande una posa di una dimensione: 8 spostamenti, 2 byte per riga le 7x7 e 3
; le altre. Nello stesso giro si scrivono i puntatori in PTR_TAB.
; =====================================================================

; B = primo tipo del livello (modulo TYPES_N)
expand_init:
        ld  a, b
        and TYPES_N - 1
        ld  hl, raw_sprites
        ld  de, RAW_LEN
        or  a
        jr  z, ei_ok
        ld  b, a
ei_add: add hl, de
        djnz ei_add
ei_ok:  ld  (ex_raw), hl
        ld  hl, SLOT0
        ld  (ex_out), hl
        xor a
        ld  (ex_slot), a
        ld  (ex_size), a
        ld  (ex_pose), a
        ret

expand_step:
        ; --- Dati della dimensione: righe, byte per riga ---
        ld  a, (ex_size)
        add a, a
        add a, a
        add a, 7                ; 7, 11, 15
        ld  (ex_rows), a
        ld  c, a

        ; --- Posa grezza: |posa - 4| ---
        ld  a, (ex_pose)
        sub 4
        ld  (ex_mirror), a      ; negativa = da specchiare
        jp  p, es_abs
        neg
es_abs: ld  b, a
        ld  hl, (ex_raw)
        ld  a, (ex_size)
        or  a
        ld  a, 7                ; byte per posa: 7, 22, 30
        jr  z, es_len
        ld  a, c
        add a, a
es_len: ld  e, a
        ld  d, 0
        inc b
        jr  es_skip
es_add: add hl, de
es_skip:
        djnz es_add

        ; --- Copia in ex_tmp righe da 3 byte, specchiate se serve ---
        ld  ix, ex_tmp
        ld  b, c
es_copy:
        ld  d, (hl)
        inc hl
        ld  e, 0
        ld  a, (ex_size)
        or  a
        jr  z, es_got
        ld  e, (hl)
        inc hl
es_got: ld  a, (ex_mirror)
        or  a
        jp  p, es_store
        push bc
        push hl
        ex  de, hl              ; inverte i 16 bit di HL in DE
        ld  b, 16
es_rev: add hl, hl
        rr  d
        rr  e
        djnz es_rev
        ld  a, 16               ; e riallinea a sinistra
        sub c
        cp  9
        jr  c, es_al
        sub 8                   ; dimensione 7: un byte intero, poi il resto
        ld  d, e
        ld  e, 0
es_al:  ld  b, a
        ex  de, hl
es_shl: add hl, hl
        djnz es_shl
        ex  de, hl
        pop hl
        pop bc
es_store:
        ld  (ix+0), d
        ld  (ix+1), e
        ld  (ix+2), 0
        inc ix
        inc ix
        inc ix
        djnz es_copy

        ; --- 8 spostamenti: ogni copia nasce dalla precedente, un bit piu' a destra ---
        xor a
        ld  (ex_shift), a
es_shift:
        ; puntatore: posto dimensione * 72 + posa * 8 + spostamento, in due pagine
        ld  b, a
        ld  a, (ex_slot)
        or  a
        jr  nz, es_noptr        ; il secondo tipo ha la stessa disposizione
        ld  a, (ex_size)
        add a, a
        add a, a
        add a, a
        ld  c, a
        ld  a, (ex_size)
        add a, c                ; * 9
        ld  c, a
        ld  a, (ex_pose)
        add a, c
        add a, a
        add a, a
        add a, a
        add a, b
        ld  l, a
        ld  h, high PTR_TAB
        ld  de, (ex_out)
        ld  (hl), e
        inc h
        ld  (hl), d
es_noptr:
        ld  iy, (ex_out)
        ld  ix, ex_tmp
        ld  a, (ex_rows)
        ld  b, a
        ld  a, (ex_size)
        ld  d, a
es_row: ld  h, (ix+0)
        ld  l, (ix+1)
        ld  c, (ix+2)
        ld  (iy+0), h
        ld  (iy+1), l
        inc iy
        inc iy
        inc d
        dec d
        jr  z, es_next
        ld  (iy+0), c
        inc iy
es_next:
        srl h
        rr  l
        rr  c
        ld  (ix+0), h
        ld  (ix+1), l
        ld  (ix+2), c
        inc ix
        inc ix
        inc ix
        djnz es_row
        ld  (ex_out), iy
        ld  hl, ex_shift
        inc (hl)
        ld  a, (hl)
        cp  8
        jp  nz, es_shift

        ; --- Posa, dimensione, tipo successivi ---
        ld  hl, ex_pose
        inc (hl)
        ld  a, (hl)
        cp  9
        ret nz
        ld  (hl), 0
        ld  hl, (ex_raw)        ; le grezze della prossima dimensione: 5 pose piu' avanti
        ld  a, (ex_size)
        ld  de, 5 * 7
        or  a
        jr  z, es_raw
        ld  de, 5 * 22
        dec a
        jr  z, es_raw
        ld  de, 5 * 30
es_raw: add hl, de
        ld  (ex_raw), hl
        ld  hl, ex_size
        inc (hl)
        ld  a, (hl)
        cp  3
        ret nz
        ld  (hl), 0
        ld  hl, ex_slot
        inc (hl)
        ld  hl, SLOT0 + SLOT_STEP
        ld  (ex_out), hl
        ret

ex_raw:         dw 0
ex_out:         dw 0
ex_slot:        db 0
ex_size:        db 0
ex_pose:        db 0
ex_mirror:      db 0
ex_rows:        db 0
ex_shift:       db 0
ex_tmp:         ds 45
