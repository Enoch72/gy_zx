; =====================================================================
; clip.asm - Navicelle grandi a cavallo del bordo alto o basso (solo in ingresso)
;   Le righe 192-255 di Y_LO/Y_HI puntano alla ROM: scriverci non ha effetto, quindi basta
;   ricalcolare l'indirizzo di ogni riga. Lento ma raro: sta nella memoria contesa.
; =====================================================================
; Come place_big, per righe in alto da CLIP_Y in poi (225-255 = sopra lo schermo)
place_clip:
        ld  a, b
        ld  (pk_col+1), a
        push bc
        ld  iyl, c
        ld  c, 1
        ld  a, (pl_flip)
        or  a
        jr  z, pk_dir
        ld  a, iyl
        add a, 14
        ld  iyl, a
        ld  c, $FF
pk_dir: ld  a, c
        ld  (pk_step+1), a
        ld  iyh, 15
pk_row: push hl
        ld  a, iyl
        ld  l, a
pk_step:
        add a, 0                ; automodificato: +1 o -1
        ld  iyl, a
        ld  h, high Y_LO
        ld  a, (hl)
pk_col: or  0                   ; automodificato
        inc h
        ld  d, (hl)
        ld  e, a
        pop hl
        ldi
        ldi
        ldi
        dec iyh
        jr  nz, pk_row
        pop bc
        ld  a, (ix+EN_OSIZE)
        cp  2
        call z, clear_clip
        ld  (ix+EN_OSIZE), 2
        ld  (ix+EN_OCOL), b
        ld  (ix+EN_OY), c

        ; colore: 3 righe di celle, modulo 32 (dalla 24 in poi cadono sotto gli attributi)
        ld  a, c
        ld  c, 3
pk_attr:
        push af
        cp  192                 ; fuori schermo (>= riga 24): non sporcare $5B00-$5BFF!
        jr  nc, pk_ask
        and $F8
        ld  l, a
        ld  h, $58 / 4
        add hl, hl
        add hl, hl
        ld  a, l
        or  b
        ld  l, a
        ld  a, (ix+EN_ATTR)
        ld  (hl), a
        inc l
        ld  (hl), a
        inc l
        ld  (hl), a
pk_ask: pop af
        add a, 8
        dec c
        jr  nz, pk_attr
        ret

; Azzera la vecchia immagine 15x15 tranne cio' che sta nella nuova (B = colonna, C = riga).
; Conserva BC
clear_clip:
        ld  e, (ix+EN_OY)
        ld  iyh, 15
cl_row: ld  a, e
        sub c
        cp  15
        ld  d, 3                ; D = larghezza protetta: 0 se la riga e' fuori dalla nuova
        jr  c, cl_in
        ld  d, 0
cl_in:  jr  nc, cl_do
        ld  a, (ix+EN_OCOL)     ; riga e colonna in comune: niente da fare
        cp  b
        jr  z, cl_next
cl_do:  ld  l, e
        ld  h, high Y_LO
        ld  a, (hl)
        or  (ix+EN_OCOL)
        inc h
        ld  h, (hl)
        ld  l, a
        ld  iyl, 3
cl_byte:
        ld  a, l
        and 31
        sub b
        cp  d
        jr  c, cl_keep
        ld  (hl), 0
cl_keep:
        inc hl                  ; 16-bit come ldi in place_clip (evita wrap su col 30/31)
        dec iyl
        jr  nz, cl_byte
cl_next:
        inc e
        dec iyh
        jr  nz, cl_row
        ret
