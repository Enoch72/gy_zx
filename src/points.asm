; =====================================================================
; points.asm - Stelle e scintille
; =====================================================================
PT_LIFE         equ 0           ; 0 = libero
PT_X            equ 1           ; 8.8
PT_Y            equ 3
PT_VX           equ 5
PT_VY           equ 7
PT_HIST         equ 9           ; indirizzo (alto 0 = niente), maschera
PT_SIZE         equ 12

; Le stelle nascono al centro e raddoppiano la velocita' ogni 16 passi. Si muovono un
; mezzo gruppo per frame; una stella uscita rinasce, una scintilla no.
update_points:
        call sparks_tick        ; emette 2 scintille in sospeso (esplosione su 3 frame)
        ld  hl, pt_phase
        ld  a, (hl)
        xor 1
        ld  (hl), a
        ld  ix, points
        jr  z, up_start
        ld  ix, points + PT_SIZE
up_start:
        call up_start_b         ; se stars_on=0 salta le 6 stelle (e ritorna se sparks_alive=0)
        ret c
up_loop:
        ld  a, (ix+PT_LIFE)
        or  a
        jp  z, up_next
        push bc
        ld  a, b                ; stelle (prime STARS_N/2 del mezzo giro): velocita' dimezzata
        cp  SPARKS_N / 2 + 1
        jr  c, up_step
        ld  a, (ship_turn)      ; Opzione A: rotazione tangenziale stelle quando la nave gira
        or  a
        jr  z, up_norot
        call rot_star
        jp  c, up_dead
up_norot:
        ld  a, (ticks)          ; si muovono 1 mezzo giro si e 1 no (12.5 Hz), anche in pausa/warp
        and 2
        jr  nz, up_twk
up_step:
        ld  a, (ix+PT_LIFE)
        dec a
        ld  (ix+PT_LIFE), a
        jp  z, up_dead
        ld  l, (ix+PT_VX)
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
        jr  nc, up_plot
        ld  a, b                ; fuori dalle scritte negli angoli in alto
        sub 32
        cp  192
        jp  nc, up_dead
up_plot:
        pop bc                  ; scintillio asincrono solo per le stelle
        push bc
        ld  a, b
        cp  SPARKS_N / 2 + 1
        jr  c, up_chk
up_twk: ld  a, (ticks)
        add a, ixl
        and 15
        jr  z, up_skip
        ld  a, (ticks)
        and 2
        jr  z, up_chk
        ld  a, (ship_turn)      ; mentre la nave ruota, ridisegna la stella ruotata ogni frame
        or  a
        jr  z, up_done
up_chk: ld  b, (ix+PT_X+1)
        ld  c, (ix+PT_Y+1)
        call sh_chk_row11
        jr  c, up_done
        ld  a, (star_clip)
        or  a
        jr  z, up_vis
        call check_star_rects
        jr  c, up_skip
up_vis: call plot_addr          ; DE = indirizzo, A = maschera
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
        call pt_erase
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
        jr  z, up_ret
        ld  a, b                ; finite le 6 stelle, salta le 12 scintille se nessuna attiva
        cp  SPARKS_N / 2
        jp  nz, up_loop
        ld  a, (sparks_alive)
        or  a
        jp  nz, up_loop
up_ret: ret
up_skip:
        call pt_erase
        jr  up_done
up_dead:
        call pt_erase
        ld  (ix+PT_LIFE), 0
        pop bc
        push bc
        ld  a, b                ; le prime STARS_N / 2 di ogni mezzo giro sono stelle
        cp  SPARKS_N / 2 + 1
        jr  c, up_spk_dead
        call random
        ld  b, 64
        call new_star
        jr  up_done
up_spk_dead:
        ld  hl, sparks_alive
        ld  a, (hl)
        or  a
        jr  z, up_done
        dec (hl)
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
        ret

; Input: B = x, C = y. Output: DE = indirizzo, A = maschera
plot_addr:
        ld  h, high Y_LO
        ld  l, c
        ld  e, (hl)
        inc h
        ld  d, (hl)
        inc h
        ld  l, b
        ld  a, (hl)
        or  e
        ld  e, a
        inc h
        ld  a, (hl)
        ret

; Stella al centro. A = direzione a caso, B = vita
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
        ld  h, d                ; parte a 16 passi dal centro (r = 8 px, 1o pixel > 8)
        ld  l, e
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ld  a, h
        add a, 128
        ld  (ix+PT_X), l
        ld  (ix+PT_X+1), a
        ld  h, b
        ld  l, c
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ld  a, h
        add a, 96
        ld  (ix+PT_Y), l
        ld  (ix+PT_Y+1), a
        ret

points_init:
        xor a
        ld  (sparks_alive), a
        ld  (sk_pend), a
        ld  ix, points
        ld  b, STARS_N
pi_loop:
        push bc
        ld  a, b                ; vite sfalsate, cosi' non escono tutte insieme
        add a, a
        add a, a
        add a, 14
        ld  b, a
        call random
        call new_star
        ld  de, PT_SIZE
        add ix, de
        pop bc
        djnz pi_loop
        ret

; 6 scintille da B = x, C = y, A = raggio. Conserva IX
; La velocita' cresce col raggio, come la prospettiva: al centro (lontano) 0.5 pixel per
; passo, vicino al giocatore 3
spawn_sparks:
        push ix
        rrca
        rrca
        rrca
        rrca
        and 15
        inc a
        jp  sp_queue            ; 2 subito + 2 al frame+1 + 2 al frame+2 (in upper)
; H = vita, L = numero, A = velocita', B = x, C = y
emit_sparks:
        push ix
        ld  (sk_speed+1), a
sk_go:  ld  a, h
        ld  (sk_life+1), a
        ld  a, l
        ld  (sk_count+1), a
        ld  (sk_xy), bc
        ld  ix, points + STARS_N * PT_SIZE
        ld  b, SPARKS_N
sk_count:
        ld  c, 0                ; automodificato
sk_loop:
        ld  a, (ix+PT_LIFE)
        or  a
        jr  nz, sk_next
        push bc
        call random
sk_life:
        ld  b, 0                ; automodificato
        call new_star
        ld  bc, (sk_xy)
        ld  (ix+PT_X+1), b
        ld  (ix+PT_Y+1), c
        ld  e, (ix+PT_VX)
        ld  d, (ix+PT_VX+1)
        call sk_scale
        ld  (ix+PT_VX), l
        ld  (ix+PT_VX+1), h
        ld  e, (ix+PT_VY)
        ld  d, (ix+PT_VY+1)
        call sk_scale
        ld  (ix+PT_VY), l
        ld  (ix+PT_VY+1), h
        ld  hl, sparks_alive
        inc (hl)
        pop bc
        dec c
        jr  z, sk_end
sk_next:
        ld  de, PT_SIZE
        add ix, de
        djnz sk_loop
sk_end: pop ix
        ret

pt_phase:       db 0
seed:           dw $5A17
sk_xy:          dw 0
points:         ds POINTS_N * PT_SIZE
