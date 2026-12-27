; =====================================================================
; points.asm - Stelle di sfondo (10, 5/frame) ed esplosioni sprite 15x15 a 2 layer ($46/$42)
; =====================================================================
PT_LIFE         equ 0           ; 0 = libero
PT_X            equ 1           ; 8.8
PT_Y            equ 3
PT_VX           equ 5
PT_VY           equ 7
PT_HIST         equ 9           ; indirizzo (alto 0 = niente), maschera
PT_SIZE         equ 12

EXP_N           equ 4           ; max 4 esplosioni simultanee
EXP_LIFE        equ 18          ; 18 frame @ 50 Hz = 0.36 s (+50%)
EXP_SIZE        equ 5           ; +0 life, +1 col, +2 top_y, +3 top_x, +4 prev_frame ($FF=nessuno)

; Aggiorna le esplosioni sprite e un mezzo gruppo di stelle (5 stelle per frame)
update_points:
        call sync_row11_guard
        call update_exp
        ld  a, (stars_on)
        or  a
        ret z
        ld  hl, pt_phase
        ld  a, (hl)
        xor 1
        ld  (hl), a
        ld  ix, points
        jr  z, up_start
        ld  ix, points + PT_SIZE
up_start:
        ld  b, STARS_N / 2
up_loop:
        ld  a, (ix+PT_LIFE)
        or  a
        jp  z, up_next
        push bc
        ld  a, (ship_turn)      ; rotazione tangenziale stelle quando la nave gira
        or  a
        jr  z, up_step
        call rot_star
        jp  c, up_dead
up_step:
        ld  a, (ix+PT_LIFE)
        dec a
        ld  (ix+PT_LIFE), a
        jp  z, up_dead
        ld  l, (ix+PT_VX)       ; carica VX/VY in HL/DE tramite push ix / pop hl (risparmia IX)
        ld  h, (ix+PT_VX+1)
        ld  e, (ix+PT_VY)
        ld  d, (ix+PT_VY+1)
        and 15
        jr  nz, up_move
        add hl, hl              ; prospettiva: accelera
        ex  de, hl
        add hl, hl
        ex  de, hl
        ld  (ix+PT_VX), l
        ld  (ix+PT_VX+1), h
        ld  (ix+PT_VY), e
        ld  (ix+PT_VY+1), d
up_move:
        ld  c, (ix+PT_X)
        ld  b, (ix+PT_X+1)
        add hl, bc
        ld  a, h
        sub 8                   ; campo: x 8-247, y 0-191
        cp  240
        jp  nc, up_dead
        ld  (ix+PT_X), l
        ld  (ix+PT_X+1), h
        ld  b, h
        ld  l, (ix+PT_Y)
        ld  h, (ix+PT_Y+1)
        add hl, de
        ld  a, h
        cp  192
        jp  nc, up_dead
        ld  (ix+PT_Y), l
        ld  (ix+PT_Y+1), h
        ld  c, h
        ld  a, h
        cp  24
        jr  nc, up_twk
        ld  a, b                ; fuori dalle scritte negli angoli in alto (esclude col 26..31 dello score)
        sub 32
        cp  176
        jp  nc, up_dead
up_twk: ld  a, (ticks)
        add a, ixl
        and 15
        jp  z, up_skip
        ld  b, (ix+PT_X+1)
        ld  c, (ix+PT_Y+1)
        call sh_chk_row11
        jp  c, up_done
        ld  a, (star_clip)
        or  a
        jr  z, up_vis
        call check_star_rects
        jp  c, up_skip
up_vis: ; plot_addr inlined (risparmia call/ret = 27 T/stella)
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
        cp  (ix+PT_HIST+2)
        jr  nz, up_draw
        ld  c, a
        ld  a, (ix+PT_HIST)
        cp  e
        ld  a, c
        jr  nz, up_draw
        ld  a, (ix+PT_HIST+1)
        cp  d
        ld  a, c
        jr  z, up_done
up_draw:
        ld  c, a
        ; Fast-path stessa cella 8x8: salta ue_attr_white, up_emp e riscrittura $41!
        ld  h, (ix+PT_HIST+1)
        ld  a, h
        or  a
        jr  z, up_chg           ; nessuna stella precedente
        ld  l, (ix+PT_HIST)
        ld  a, l
        cp  e
        jr  nz, up_chg
        ld  a, h
        xor d
        and $F8
        jr  nz, up_chg
        ; Stessa cella 8x8: cancella solo il vecchio pixel (senza toccare attributi!)
        call sh_addr_row11
        jr  c, up_plot
        ld  a, (ix+PT_HIST+2)
        cpl
        and (hl)
        ld  (hl), a
        jr  up_plot
up_chg:
        call pt_erase
        ; Colora la stella in blu + BRIGHT ($41) se la cella e' bianca ($47) o vuota
        ld  h, d
        ld  l, e
        ld  a, h
        rrca
        rrca
        rrca
        and 3
        or  $58
        ld  h, a
        ld  a, (hl)
        cp  $47
        jr  z, up_col
        cp  $41
        jr  z, up_plot
        push hl                 ; controlla se la cella 8x8 e' davvero vuota (unroll 8 scanline)
        ld  a, d
        and $F8
        ld  h, a
        ld  l, e
        xor a
        rept 7
        or  (hl)
        inc h
        endm
        or  (hl)
        pop hl
        or  a
        jr  nz, up_plot
up_col: ld  (hl), $41
up_plot:
        ld  a, (de)
        or  c
        ld  (de), a
        ld  (ix+PT_HIST), e
        ld  (ix+PT_HIST+1), d
        ld  (ix+PT_HIST+2), c
up_done:
        pop bc
up_next:
        ld  de, PT_SIZE * 2
        add ix, de
        dec b
        jp  nz, up_loop
        ret
up_skip:
        call pt_erase
        jr  up_done
up_dead:
        call pt_erase
        call random
        ld  b, 64
        call new_star
        jr  up_done

pt_erase:
        ld  h, (ix+PT_HIST+1)
        inc h
        dec h
        ret z
        ld  l, (ix+PT_HIST)
        call sh_addr_row11
        ret c
        ld  a, (ix+PT_HIST+2)
        cpl
        and (hl)
        ld  (hl), a
        ld  (ix+PT_HIST+1), 0
        jp  ue_attr_white       ; ripristina $47 nel playfield (lo score e' gia' protetto da cp 176)

; Direzione A (0-63), vita B, stella IX: velocita' iniziale da STAR_DIR
new_star:
        and 63
        add a, a
        add a, a
        ld  l, a
        ld  h, high STAR_DIR
        ld  (ix+PT_LIFE), b
        ld  e, (hl)
        inc l
        ld  d, (hl)
        inc l
        ld  c, (hl)
        inc l
        ld  b, (hl)
        ld  (ix+PT_VX), e
        ld  (ix+PT_VX+1), d
        ld  (ix+PT_VY), c
        ld  (ix+PT_VY+1), b
        ld  h, d                ; STAR_DIR e' 1024 (4.0 px/passo): *2 = r 8 px (1o pixel > 8)
        ld  l, e
        add hl, hl
        ld  a, h
        add a, 128
        ld  (ix+PT_X), l
        ld  (ix+PT_X+1), a
        ld  h, b
        ld  l, c
        add hl, hl
        ld  a, h
        add a, 96
        ld  (ix+PT_Y), l
        ld  (ix+PT_Y+1), a
        ret

; Avvia un'esplosione sprite 15x15 centrata in (B=x, C=y). Conserva IX
; Rifiuta se si sovrappone o tocca (celle 8x8) un'altra esplosione attiva.
spawn_sparks:
emit_sparks:
        push ix
        ld  a, b
        sub 7
        ld  l, a                ; L = top_x
        rrca
        rrca
        rrca
        and 31
        ld  b, a                ; B = new_col (0..31)
        ld  a, c
        sub 7
        ld  c, a                ; C = new_top_y
        rrca
        rrca
        rrca
        and 31
        ld  h, a                ; H = new_row (0..31)
        push hl                 ; salva H=new_row, L=top_x
        ld  de, 0               ; DE = primo slot libero (0 = nessuno)
        ld  ix, exp_recs
        ld  a, EXP_N
se_lp:  ex  af, af'
        ld  a, (ix+0)           ; life == 0?
        or  a
        jr  nz, se_chk
        ld  a, d
        or  e
        jr  nz, se_nxt
        push ix
        pop de                  ; DE = primo slot libero
        jr  se_nxt
se_chk: ld  a, b                ; rifiuta solo se coincidono le coordinate 8x8 (col, row)
        cp  (ix+1)
        jr  nz, se_nxt
        ld  a, (ix+2)
        rrca
        rrca
        rrca
        and 31
        cp  h
        jr  z, se_rej           ; stessa cella 8x8!
se_nxt: push de
        ld  de, EXP_SIZE
        add ix, de
        pop de
        ex  af, af'
        dec a
        jr  nz, se_lp
        ld  a, d
        or  e
        jr  z, se_rej           ; tutti gli slot occupati: rifiuta
        pop hl                  ; H=new_row, L=shift
        push de
        pop ix
        ld  (ix+0), EXP_LIFE
        ld  (ix+1), b
        ld  (ix+2), c
        ld  (ix+3), l
        ld  (ix+4), $FF         ; nessun frame precedente disegnato
        pop ix
        ret
se_rej: pop hl
        pop ix
        ret

; Aggiorna tutte le esplosioni attive (2 layer alternati: $46 giallo / $42 rosso)
; Usa OR / AND~ sui soli pixel attivi: non cancella gli sprite vicini!
update_exp:
        ld  ix, exp_recs
        ld  b, EXP_N
ue_lp:  ld  a, (ix+0)
        or  a
        jr  z, ue_nxt
        push bc
        dec a
        ld  (ix+0), a
        ; prima cancella il frame precedente (se presente) con AND ~
        ld  a, (ix+4)
        cp  $FF
        jr  z, ue_noc
        ld  e, 0
        call exp_pts_blit
ue_noc: ld  a, (ix+0)
        or  a
        jr  nz, ue_drw
        ld  a, $47              ; esplosione finita: ripristina attributo bianco
        call ue_attr_box
        jr  ue_pop
ue_drw: ; stage = (EXP_LIFE - 1 - life) / 5  (0..3), b = stage * 2
        ld  c, a                ; C = nuovo life (1..17)
        ld  a, EXP_LIFE - 1
        sub c                   ; 0..16
        ld  b, -2
ue_div: inc b
        inc b
        sub 5
        jr  nc, ue_div
        ld  a, c
        and 1                   ; parity 0/1 -> Layer A ($46) / Layer B ($42)
        or  b                   ; frame_idx 0..7
        ld  (ix+4), a
        ld  e, 1
        call exp_pts_blit
        ; Colora 3x3 celle: $46 (giallo) sui frame pari, $42 (rosso) sui dispari
        ld  a, (ix+0)
        and 1
        ld  a, $46              ; Layer A: giallo
        jr  z, ue_col
        ld  a, $42              ; Layer B: rosso
ue_col: call ue_attr_box
ue_pop: pop bc
ue_nxt: ld  de, EXP_SIZE
        add ix, de
        djnz ue_lp
        ret

EPB_ONE macro is_draw, tx, ty
        local sk
        push hl
        ld  a, (hl)             ; (dy << 4) | dx
        ld  c, a
        and 15
tx:     add a, 0                ; (automodificato: top_x)
        ld  b, a
        ld  a, c
        rrca
        rrca
        rrca
        rrca
        and 15
ty:     add a, 0                ; (automodificato: top_y)
        cp  192
        jr  nc, sk
        ld  c, a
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
        ex  de, hl
        if is_draw
        or  (hl)
        else
        cpl
        and (hl)
        endif
        ld  (hl), a
sk:     pop hl
        inc hl
        endm

exp_pts_blit:
        ld  b, a
        add a, a                ; *2
        add a, b                ; *3
        add a, a                ; *6
        ld  c, a
        ld  b, 0
        ld  hl, exp_raw
        add hl, bc
        ld  a, (ix+2)           ; top_y
        ld  (ed0y+1), a
        ld  (ed1y+1), a
        ld  (ee0y+1), a
        ld  (ee1y+1), a
        ld  a, (ix+3)           ; top_x
        ld  (ed0x+1), a
        ld  (ed1x+1), a
        ld  (ee0x+1), a
        ld  (ee1x+1), a
        dec e
        ld  a, 3                ; 3 iterazioni x 2 particelle = 6 particelle
        jr  nz, epb_er
epb_dr: ex  af, af'
        EPB_ONE 1, ed0x, ed0y
        EPB_ONE 1, ed1x, ed1y
        ex  af, af'
        dec a
        jr  nz, epb_dr
        ret
epb_er: ex  af, af'
        EPB_ONE 0, ee0x, ee0y
        EPB_ONE 0, ee1x, ee1y
        ex  af, af'
        dec a
        jr  nz, epb_er
        ret

points:         ds STARS_N * PT_SIZE
exp_raw:        incbin "exp_raw.bin"

; Transizione pre-flyby (~5.2 s = 260 frame): nave avanza da r=83 a r=32 verso il pianeta,
; rotazione e sparo attivi, whoosh corto a frequenza crescente.
