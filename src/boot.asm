; =====================================================================
; boot.asm - Codice e grafica usati solo all'avvio (org SLOT0, $9A00)
;   Vengono sovrascritti da expand_step al primo livello.
; =====================================================================
        org SLOT0

; Satellite, asteroide e generatore barriera: 8 copie spostate
expand_objects:
        ld  hl, pa_segs_src     ; copia tabella curva flyby + stelle in $5B60 (dopo CLEAR 24575!)
        ld  de, $5B60
        ld  bc, pa_segs_end - pa_segs_src
        ldir
        ld  hl, raw_objects
        ld  iy, OBJ_SPR         ; asteroide (7, 11, 15): 736 + barriera (7, 7): 224 = 960 B
        call eo_7_11_15
        ld  bc, 7 * 256 + 2
        call eo_one
        ld  bc, 7 * 256 + 2
        jp  eo_one
eo_7_11_15:
        ld  bc, 7 * 256 + 2
        call eo_one
        ld  bc, 11 * 256 + 3
        call eo_one
        ld  bc, 15 * 256 + 3
eo_one: xor a
eo_shift:
        push af
        push bc
        push hl
eo_row: push bc
        ld  d, (hl)
        inc hl
        ld  e, (hl)
        inc hl
        ld  c, 0
        ld  b, a
        inc b
        jr  eo_in
eo_shr: srl d
        rr  e
        rr  c
eo_in:  djnz eo_shr
        ld  (iy+0), d
        ld  (iy+1), e
        ld  (iy+2), c
        pop bc
        ld  e, c
        ld  d, 0
        add iy, de
        djnz eo_row
        pop de
        pop bc
        pop af
        inc a
        cp  8
        ret z
        ex  de, hl
        jr  eo_shift

; title_screen e logo_gfx spostati in presentation.asm (RAM permanente)
raw_objects:    incbin "objects.bin"
pa_segs_src:
        db  64, 84, $21         ; ingresso basso-sx/dx (+56°)
        db 120, 88, $20         ; passaggio morbido sotto pianeta (+68°)
        db 160, 80, $21         ; inizio virata (+45°)
        db 200, 76, $12         ; salita curva (+34°)
        db 255, 72, $12         ; uscita morbida alto-dx/sx (+22°)
; pss_is_r = $5B60 + 15 = $5B6F
        ld  a, (planet)
        and 1
        ret
; pa_stars_step = $5B60 + 21 = $5B75
        ld  a, (ts_cnt)
        and 3
        ret nz
        ld  hl, points
        ld  b, 32               ; 32 stelle (raddoppiate!)
psst_l: push bc
        push hl
        ld  e, (hl)
        inc hl
        ld  a, (hl)
        cp  192
        jr  c, psst_ok
        sub 192
psst_ok:
        ld  d, a
        call pa_st_ok
        call c, psst_px
        pop hl
        inc hl
        inc (hl)
        ld  a, (hl)
        cp  192
        jr  c, psst_y
        sub 192
        ld  (hl), a
psst_y: ld  d, a
        dec hl
        ld  e, (hl)
        push hl
        ld  a, (ts_cnt)
        rrca
        rrca
        xor b
        and 7
        jr  z, psst_n           ; luccichio sfalsato piu' morbido (1/8 frame spento per stella)
        call pa_st_ok
        call c, psst_set
psst_n: pop hl
        inc hl
        inc hl
        pop bc
        djnz psst_l
        ret
; sma_active = $5B60 + (sma_active_src - pa_segs_src)
sma_active_src:
        db  0
pa_st_clip_src:
        ld  a, d
        cp  32
        ccf
        ret nc
        push af
        ld  a, (sma_active)
        or  a
        jr  z, pscs_ok
        pop af
        cp  144
        ret c
        cp  168
        ccf
        ret
pscs_ok:
        pop af
        scf
        ret
ue_attr_box_src:                ; A = attr, IX = exp_rec (3x3 celle se col < 30 e top_y < 176)
        ld  e, a
        ld  c, (ix+2)
        ld  a, c
        cp  176
        ret nc
        ld  a, (ix+1)
        cp  30
        ret nc
        ld  a, c
        and $F8
        ld  l, a
        ld  h, $58 / 4
        add hl, hl
        add hl, hl
        ld  a, l
        or  (ix+1)
        ld  l, a
        ld  a, e
        ld  de, 30
        ld  b, 3
ue_ab:  ld  (hl), a
        inc l
        ld  (hl), a
        inc l
        ld  (hl), a
        add hl, de
        djnz ue_ab
        ret
pa_segs_end:
