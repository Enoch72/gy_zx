; =====================================================================
; sprites.asm - Copia di sprite gia' spostati e pulizia di cio' che resta scoperto
;
; copy<larghezza>x<righe><d|u>: HL = immagine, DE = indirizzo della prima riga
;   d = verso il basso, u = verso l'alto (navicelle ribaltate). Clobber: A, BC, DE, HL
; Le righe sono srotolate a blocchi di 8, quante ne ha una cella: si entra nel blocco al punto
; che ne lascia il numero giusto. Una riga da 3 byte costa 56 T, da 2 costa 40.
; =====================================================================
ROWS3 macro step
        rept 8
        ldi
        ldi
        ldi
        ld  e, a                ; A = byte basso della riga
        step d
        endm
        ret
        endm

ROWS2 macro step
        rept 8
        ldi
        ldi
        ld  e, a
        step d
        endm
        ret
        endm

; Cella sotto o sopra: A ed E = byte basso, D = byte alto
CELL_DOWN macro
        local same
        add a, 32
        ld  e, a
        jr  c, same
        ld  c, a
        ld  a, d
        sub 8
        ld  d, a
        ld  a, c
same:
        endm

CELL_UP macro
        local same
        sub 32
        ld  e, a
        jr  c, same
        ld  c, a
        ld  a, d
        add a, 8
        ld  d, a
        ld  a, c
same:
        endm

; A = posto della prima riga nella cella, contato nel verso di disegno
FIRST_DOWN macro
        ld  a, d
        and 7
        endm

FIRST_UP macro
        ld  a, d
        cpl
        and 7
        endm

COPY15 macro first, cell, block
        local aligned, one, three
        first
        jr  z, aligned
        add a, a
        add a, a
        add a, a
        add a, low block
        ld  (one+1), a          ; 8 - A righe
        ld  c, a
        ld  a, low (2 * (low block) + 72)
        sub c
        ld  (three+1), a        ; A - 1 righe
        ld  a, e
one:    call block
        cell
        call block
        cell
three:  jp  block
aligned:
        ld  a, e
        call block
        cell
        jp  block + 8
        endm

COPY11 macro first, cell, block
        local long, one, two, lone, three
        first
        cp  6
        jr  nc, long
        add a, a
        add a, a
        add a, a
        add a, low block
        ld  (one+1), a          ; 8 - A righe
        ld  c, a
        ld  a, low (2 * (low block) + 40)
        sub c
        ld  (two+1), a          ; 3 + A righe
        ld  a, e
one:    call block
        cell
two:    jp  block
long:   add a, a
        add a, a
        add a, a
        add a, low block
        ld  (lone+1), a
        ld  c, a
        ld  a, low (2 * (low block) + 104)
        sub c
        ld  (three+1), a        ; A - 5 righe
        ld  a, e
lone:   call block
        cell
        call block
        cell
three:  jp  block
        endm

COPY7 macro first, cell, block
        local whole, one, two
        first
        cp  2
        jr  c, whole
        ld  c, a
        add a, a
        add a, c
        add a, a
        add a, low block
        ld  (one+1), a          ; 8 - A righe
        ld  c, a
        ld  a, low (2 * (low block) + 54)
        sub c
        ld  (two+1), a          ; A - 1 righe
        ld  a, e
one:    call block
        cell
two:    jp  block
whole:  ld  a, e
        jp  block + 6
        endm

copy3x15d:      COPY15 FIRST_DOWN, CELL_DOWN, rows3d
copy3x15u:      COPY15 FIRST_UP, CELL_UP, rows3u

; =====================================================================
; PLACE: porta lo sprite del record IX nella nuova posizione
; Input: HL = immagine, B = colonna, C = riga in alto, (pl_flip) <> 0 = disegna dal basso
; Copia la nuova immagine, poi azzera le righe e le colonne della vecchia rimaste fuori.
; Colora le celle solo se sono cambiate.
; =====================================================================
PLACE macro sz, rows, w, copyd, copyu
        local near, far, fresh, dyok, dcok, up, dorows, cols, left, docols, paint, store, flip, draw
        ld  a, (ix+EN_OSIZE)
        cp  sz
        jr  nz, far
        ld  a, c
        sub (ix+EN_OY)
        jr  nc, dyok
        neg
dyok:   cp  rows
        jr  nc, far
        ld  a, b
        sub (ix+EN_OCOL)
        jr  nc, dcok
        neg
dcok:   cp  w
        jr  c, near
far:    push hl
        push bc
        call clear_old
        pop bc
        pop hl
        call draw
        jr  paint

near:   call draw
        ld  a, c
        sub (ix+EN_OY)
        jr  z, cols
        ld  e, (ix+EN_OY)
        jr  nc, dorows          ; scesa: restano scoperte le righe in alto
        neg
        ld  d, a
        ld  a, e                ; salita: quelle in basso
        add a, rows
        sub d
        ld  e, a
        ld  a, d
dorows: call clear_rows + (3 - w) * (clear_rows2 - clear_rows)
cols:   ld  a, b
        sub (ix+EN_OCOL)
        ld  e, (ix+EN_OCOL)
        jr  z, fresh
        jr  nc, docols
        neg
        ld  d, a
        ld  a, e
        add a, w
        sub d
        ld  e, a
        ld  a, d
docols: ld  d, rows
        call clear_cols
        jr  paint
fresh:  ld  a, c                ; stessa colonna: e stessa riga di celle?
        xor (ix+EN_OY)
        and $F8
        jr  z, store

paint:  ld  a, c
        and $F8
        ld  l, a
        ld  h, $58 / 4
        add hl, hl
        add hl, hl
        ld  a, l
        or  b
        ld  l, a
        ld  de, 33 - w
        ld  a, (ix+EN_ATTR)
        rept w
        rept w - 1
        ld  (hl), a
        inc l
        endm
        ld  (hl), a
        add hl, de
        endm

store:  ld  (ix+EN_OSIZE), sz
        ld  (ix+EN_OCOL), b
        ld  (ix+EN_OY), c
        ret

draw:   push bc
        ex  de, hl
        ld  h, high Y_LO
        ld  a, (pl_flip)
        or  a
        jr  nz, flip
        ld  l, c
        ld  a, (hl)
        or  b
        inc h
        ld  h, (hl)
        ld  l, a
        ex  de, hl
        call copyd
        pop bc
        ret
flip:   ld  a, c
        add a, rows - 1
        ld  l, a
        ld  a, (hl)
        or  b
        inc h
        ld  h, (hl)
        ld  l, a
        ex  de, hl
        call copyu
        pop bc
        ret
        endm

; 7x7 (sz=0), 11x11 (sz=1) e 15x15 se big_n<=4 (sz=2): OR / AND~ srotolato con skip byte 0
place_small:
        xor a
        jr  or_place
place_mid:
        ld  a, 1
or_place:
        push af
        push bc
        push hl
        ; Salva flag same-cell (1 = stessa sz, col e riga cella 8x8 -> salta repaint attributi!)
        xor (ix+EN_OSIZE)
        jr  nz, op_dc
        ld  a, b
        xor (ix+EN_OCOL)
        jr  nz, op_dc
        ld  a, c
        xor (ix+EN_OY)
        and $F8
        jr  nz, op_dc
        ld  a, 1
        jr  op_ds
op_dc:  xor a
op_ds:  ld  (op_same+1), a
        call clear_old
        pop hl
        pop bc
        pop af
        ld  (ix+EN_OSIZE), a
        ld  (ix+EN_OCOL), b
        ld  (ix+EN_OY), c
        ld  (ix+EN_OPTR), l
        ld  (ix+EN_OPTR+1), h
        ld  e, a                ; E = sz (0, 1 o 2)
        ld  a, (pl_flip)
        or  $80                 ; bit 7 = disegnato in OR (usato da clear_old per sz=2)
        ld  (ix+EN_OFLIP), a
        ld  d, a                ; D = flip|80
        ex  de, hl              ; DE = sprite, H = flip|80, L = sz
        push bc
        push hl
        ld  a, (ix+EN_R+1)      ; adattivo: r < 28 -> OR/AND~, r >= 28 -> OB_BYTE_LD veloce!
        cp  28
        jr  c, op_do_or
        res 7, (ix+EN_OFLIP)    ; segna disegnato con ldi
        call ob_go_ldi
        jr  op_aft
op_do_or:
        call ob_go_or
op_aft: pop hl                  ; L = sz (0 o 1)
        pop bc                  ; B = col, C = top_y
op_same:
        ld  a, 0                ; automodificato: 1 = stessa cella 8x8, salta repaint!
        or  a
        ret nz
        ld  a, b                ; evita wrap attributi da col 31 a col 0
        cp  30
        ret nc
        ld  a, l
        or  a
        ld  d, 3                ; w = 3 per sz=1
        jr  nz, op_w3
        ld  d, 2                ; w = 2 per sz=0
op_w3:  ld  a, c
        and $F8
        ld  l, a
        ld  h, $58 / 4
        add hl, hl
        add hl, hl
        ld  a, l
        or  b
        ld  l, a
        ld  a, 32
        sub d
        ld  e, a
        ld  a, (ix+EN_ATTR)
        ld  b, d
op_ar:  push bc
        ld  b, d
op_ac:  ld  (hl), a
        inc l
        djnz op_ac
        ld  c, e
        ld  b, 0
        add hl, bc
        pop bc
        djnz op_ar
        ret

or_erase:
        ld  l, a                ; L = sz (0 o 1)
        ld  e, (ix+EN_OPTR)
        ld  d, (ix+EN_OPTR+1)
        ld  b, (ix+EN_OCOL)
        ld  c, (ix+EN_OY)
        ld  h, (ix+EN_OFLIP)
        jp  ob_go_and

OB_BYTE_OR macro
        ld  a, (de)             ; 27 T fissi (< 29 T su byte 0, < 38 T su byte != 0!)
        inc de
        or  (hl)
        ld  (hl), a
        endm

OB_BYTE_AND macro
        ld  a, (de)             ; 31 T fissi (-11 T su byte != 0, +2 T su byte 0)
        inc de
        cpl
        and (hl)
        ld  (hl), a
        endm

OB_STEP_UP macro
        local nx
        dec h
        ld  a, h
        and 7
        cp  7
        jr  nz, nx
        ld  a, l
        sub 32
        ld  l, a
        jr  c, nx
        ld  a, h
        add a, 8
        ld  h, a
nx:
        endm

OB_STEP_DN macro
        local nx
        inc h
        ld  a, h
        and 7
        jr  nz, nx
        ld  a, l
        add a, 32
        ld  l, a
        jr  c, nx
        ld  a, h
        sub 8
        ld  h, a
nx:
        endm

ob_go_or:
        ld  a, l
        or  a
        ld  a, 7
        jr  z, ogo_2
        ld  a, 11
        call ob_addr
        jr  z, ogo3_dn
ogo3_up: OB_BYTE_OR
        inc l
        OB_BYTE_OR
        inc l
        OB_BYTE_OR
        dec l
        dec l
        OB_STEP_UP
        djnz ogo3_up
        ret
ogo3_dn: OB_BYTE_OR
        inc l
        OB_BYTE_OR
        inc l
        OB_BYTE_OR
        dec l
        dec l
        OB_STEP_DN
        djnz ogo3_dn
        ret
ogo_2:  call ob_addr
        jr  z, ogo2_dn
ogo2_up: OB_BYTE_OR
        inc l
        OB_BYTE_OR
        dec l
        OB_STEP_UP
        djnz ogo2_up
        ret
ogo2_dn: OB_BYTE_OR
        inc l
        OB_BYTE_OR
        dec l
        OB_STEP_DN
        djnz ogo2_dn
        ret

ob_go_and:
        ld  a, l
        or  a
        ld  a, 7
        jr  z, oga_2
        ld  a, 11
        call ob_addr
        jr  z, oga3_dn
oga3_up: OB_BYTE_AND
        inc l
        OB_BYTE_AND
        inc l
        OB_BYTE_AND
        dec l
        dec l
        OB_STEP_UP
        djnz oga3_up
        ret
oga3_dn: OB_BYTE_AND
        inc l
        OB_BYTE_AND
        inc l
        OB_BYTE_AND
        dec l
        dec l
        OB_STEP_DN
        djnz oga3_dn
        ret
oga_2:  call ob_addr
        jr  z, oga2_dn
oga2_up: OB_BYTE_AND
        inc l
        OB_BYTE_AND
        dec l
        OB_STEP_UP
        djnz oga2_up
        ret
oga2_dn: OB_BYTE_AND
        inc l
        OB_BYTE_AND
        dec l
        OB_STEP_DN
        djnz oga2_dn
        ret

; Disegno diretto veloce (senza OR) per 7x7 (w=2) e 11x11 (w=3) quando r >= 34
; Input: DE = sprite, B = col, C = top_y, H = flip|80, L = sz (0=7x7/w2, 1=11x11/w3)
OB_BYTE_LD macro
        ld  a, (de)             ; 20 T fissi (piu' veloce di ldi + push/pop bc/de!)
        inc de
        ld  (hl), a
        endm

ob_go_ldi:
        ld  a, l
        or  a
        ld  a, 7
        jr  z, ogl_2
        ld  a, 11
        call ob_addr
        jr  z, ogl3_dn
ogl3_up: OB_BYTE_LD
        inc l
        OB_BYTE_LD
        inc l
        OB_BYTE_LD
        dec l
        dec l
        OB_STEP_UP
        djnz ogl3_up
        ret
ogl3_dn: OB_BYTE_LD
        inc l
        OB_BYTE_LD
        inc l
        OB_BYTE_LD
        dec l
        dec l
        OB_STEP_DN
        djnz ogl3_dn
        ret
ogl_2:  call ob_addr
        jr  z, ogl2_dn
ogl2_up: OB_BYTE_LD
        inc l
        OB_BYTE_LD
        dec l
        OB_STEP_UP
        djnz ogl2_up
        ret
ogl2_dn: OB_BYTE_LD
        inc l
        OB_BYTE_LD
        dec l
        OB_STEP_DN
        djnz ogl2_dn
        ret

; Input: A = rows, B = col, C = top_y, H = flip (bit 7 ignorato)
; Output: HL = VRAM prima riga, B = rows, Z=1 down / Z=0 up
ob_addr:
        ld  l, a                ; L = rows
        ld  a, h
        and $7F
        ld  h, a                ; H = flip (0 o <>0)
        push hl                 ; salva H=flip, L=rows
        jr  z, oba_dn
        ld  a, c
        add a, l
        dec a
        ld  c, a
oba_dn: ld  h, high Y_LO
        ld  l, c
        ld  a, (hl)
        or  b
        inc h
        ld  h, (hl)
        ld  l, a                ; HL = VRAM
        pop bc                  ; B = flip, C = rows
        ld  a, b
        ld  b, c                ; B = rows
        or  a                   ; Z=1 down, Z=0 up
        ret

place_big:
        ld  a, c
        cp  CLIP_Y
        jp  nc, place_clip
        ld  a, (ix+EN_OY)       ; anche se e' appena rientrata del tutto
        cp  CLIP_Y
        jr  c, place_big_ldi
        ld  a, (ix+EN_OSIZE)
        cp  2
        jp  z, place_clip
place_big_ldi:
        PLACE 2, 15, 3, copy3x15d, copy3x15u

; A righe da azzerare, da E in giu', alla colonna EN_OCOL. Conserva BC
clear_rows:
        push bc
        ld  b, a
        call clr_addr
cr3_loop:
        ld  (hl), 0
        inc l
        ld  (hl), 0
        inc l
        ld  (hl), 0
        dec l
        dec l
        inc h
        ld  a, h
        and 7
        call z, clr_cell
        djnz cr3_loop
        pop bc
        ret
clear_rows2:
        push bc
        ld  b, a
        call clr_addr
cr2_loop:
        ld  (hl), 0
        inc l
        ld  (hl), 0
        dec l
        inc h
        ld  a, h
        and 7
        call z, clr_cell
        djnz cr2_loop
        pop bc
        ret

; HL = indirizzo di riga E, colonna EN_OCOL
clr_addr:
        ld  l, e
        ld  h, high Y_LO
        ld  a, (hl)
        or  (ix+EN_OCOL)
        inc h
        ld  h, (hl)
        ld  l, a
        ret

clr_cell:
        ld  a, l
        add a, 32
        ld  l, a
        jr  c, cc_ovf
        ld  a, h
        sub 8
        ld  h, a
        ret
cc_ovf: ld  a, h
        cp  $58                 ; oltre y=191: punta alla ROM ($00xx) per non azzerare gli attributi!
        ret nz
        ld  h, 0
        ret

; A colonne da azzerare da E, D righe da EN_OY. Conserva BC
clear_cols:
        push bc
        ld  c, a
        ld  b, d
cc_next:
        push bc
        ld  l, (ix+EN_OY)
        ld  h, high Y_LO
        ld  a, (hl)
        or  e
        inc h
        ld  h, (hl)
        ld  l, a
cc_loop:
        ld  (hl), 0
        inc h
        ld  a, h
        and 7
        call z, clr_cell
        djnz cc_loop
        pop bc
        inc e
        dec c
        jr  nz, cc_next
        pop bc
        ret

; Toglie del tutto l'immagine del record IX. Clobber: A, BC, DE, HL
clear_old:
        ld  a, (ix+EN_OSIZE)
        ld  (ix+EN_OSIZE), $FF
        cp  3
        jr  z, erase_dot
        ret nc
        cp  2
        jr  z, co_big
        bit 7, (ix+EN_OFLIP)    ; bit 7=1 -> AND~ esatto, bit 7=0 -> ldi (clear_rows)
        jp  nz, or_erase
        ld  e, (ix+EN_OY)
        or  a
        ld  a, 7
        jp  z, clear_rows2
        ld  a, 11
        jp  clear_rows
co_big: ld  e, (ix+EN_OY)
        ld  d, a
        ld  a, e
        cp  CLIP_Y
        ld  c, CLIP_Y + 38      ; nessuna riga in comune con questa
        jp  nc, clear_clip
        ld  a, d
        add a, a
        add a, a
        add a, 7
        jp  clear_rows

; Puntino a riposo: EN_OCOL, EN_OY = indirizzo, EN_DMASK = maschera
erase_dot:
        ld  l, (ix+EN_OCOL)
        ld  h, (ix+EN_OY)
        ld  a, (ix+EN_DMASK)
        cpl
        ld  c, a
        and (hl)
        ld  (hl), a
        ld  a, h                ; evita spill su cella verticale successiva (y & 7 == 7)
        inc a
        and 7
        ret z
        inc h
        ld  a, (hl)
        and c
        ld  (hl), a
        ret

pl_flip:        db 0

; --- HUD pianeta e warp spostati qui nel gap prima dell'allineamento a $9000 ---
show_planet:
        ld  a, (planet)
        add a, a
        add a, a
        ld  e, a
        ld  d, 0
        ld  hl, pl_short
        add hl, de
        ld  de, $401C           ; riga 0, col 28
        ld  b, 4
sp_ch:  ld  a, (hl)
        push hl
        push bc
        call print_char
        pop bc
        pop hl
        inc hl
        djnz sp_ch
        ld  hl, txt_wrp
        ld  de, $403C           ; riga 1, col 28
        call print
        ld  a, (warps_left)
        add a, '0'
        call print_char
paint_planet_attr:
        call get_pl_attr
        ld  bc, $1C00           ; col 28, riga 0
        ld  de, $0401
        call set_attr_rect
        ld  hl, $585A           ; col 26..31, riga 2: score 6 cifre giallo brillante
        ld  bc, $0646
        call ppa_fill
        ld  l, $00              ; col 0..2, riga 0: LEV ciano
        ld  bc, $0345
        call ppa_fill
        jp  hec_2
ppa_fill:
        ld  (hl), c
        inc l
        djnz ppa_fill
        ret

; Chance Stage: emette 10 flotte x 4 = 40 navicelle (max 2 in volo) riusando i 4 slot
ss_chance:
        ld  hl, sq_entered
        ld  a, (hl)
        cp  CHANCE_SQUADS
        ret nc
        ld  b, a
        ld  a, c
        cp  2
        ret nc
        ld  a, b
        and 3
        ld  b, a
        inc a
        ld  c, a
        ld  a, (sq_flying)
ssc_sh: rrca
        dec c
        jr  nz, ssc_sh
        ret c                   ; slot B ancora in volo: aspetta
        inc (hl)                ; sq_entered++
        ld  hl, sq_turn
        inc (hl)                ; varia traiettoria fra le 10 flotte
        ld  a, b
        rrca
        ld  l, 0
        rr  l
        and 1
        add a, high enemies
        ld  h, a
        ld  de, EN_SIZE
        ld  c, SQUAD_N
ssc_rs: ld  (hl), ST_OUT
        add hl, de
        dec c
        jr  nz, ssc_rs
        jp  sse_ext

        ds ($100 - ($ and $FF)) and $FF
rows3d:         ROWS3 inc       ; 65 byte
rows3u:         ROWS3 dec
rows2d:         ROWS2 inc       ; 49 byte
rows2u:         ROWS2 dec       ; in tutto 228: una pagina
