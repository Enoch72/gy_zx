; =====================================================================
; system.asm - Interrupt, attesa del frame, scritte (font della ROM)
; =====================================================================
IM2_JP          equ $F9F9
IM2_TAB         equ $FA00

init_im2:
        ld  hl, IM2_TAB
        ld  de, IM2_TAB + 1
        ld  bc, 256
        ld  (hl), $F9
        ldir
        ld  a, $C3
        ld  (IM2_JP), a
        ld  hl, isr
        ld  (IM2_JP + 1), hl
        ld  a, high IM2_TAB
        ld  i, a
        im  2
        ret

isr:    push af
        push bc
        push de
        push hl
        ld  a, 1
        ld  (vblank_flag), a
        ld  hl, ticks
        inc (hl)
        ld  hl, music_tick
        inc (hl)
        ld  a, (ay_enabled)     ; il driver non tocca IX, IY e registri ombra
        or  a
        call nz, ay_update
        call mini_pl_isr        ; alterna minipianeta centrale a 50 Hz fissi (anche se si saltano frame)
        pop hl
        pop de
        pop bc
        pop af
        ei
        ret

; Si ferma solo se l'interrupt non e' gia' scattato: un frame lungo non ne costa due
wait_vblank:
        ld  hl, loops
        inc (hl)
        ld  a, (vblank_flag)
        or  a
        jr  nz, wv_missed
        halt
wv_missed:
        xor a
        ld  (vblank_flag), a
        ret

; Una volta al secondo: giri completati negli ultimi 50 interrupt; ogni frame aggiorna 1 scanline HUD
show_fps:
        call update_hud_row
        ld  a, (ticks)
        cp  50
        ret c
        xor a
        ld  (ticks), a
        ld  a, (loops)
        ld  (last_fps), a
        xor a
        ld  (loops), a
        ret

; Vite rimaste: frecce in su (font della ROM) in riga 2
show_lives:
        ld  a, (lives)
        ld  c, a
        ld  de, $4040
        ld  b, 4
sl_loop:
        ld  a, '^'
        dec c
        jp  p, sl_put
        ld  a, ' '
sl_put: push bc
        call print_char
        pop bc
        djnz sl_loop
        ret

show_level:
        call show_lives
        call show_planet
        ld  hl, txt_level
        ld  de, $4000
        call print
        ld  a, (level)
        ld  c, a
        ld  de, $4020

; C = numero 0-99, DE = indirizzo video
print_dec:
        ld  a, c
        ld  b, '0' - 1
pd_ten: inc b
        sub 10
        jr  nc, pd_ten
        add a, '0' + 10
        ld  c, a
        ld  a, b
        push bc
        call print_char
        pop bc
        ld  a, c
        jr  print_char

; Effetto occhio Cylon per arco elettrico: avanza (ub_x, ub_y) di s=0..4 passi prima di disegnare 3 px
ub_cylon:
        ld  a, (frame)
        and 7
        cp  5
        jr  c, ubc_ok
        cpl
        add a, 9                ; 5->3, 6->2, 7->1
ubc_ok: or  a
        ret z
        ld  b, a
ubc_lp: ld  hl, (ub_x)
        ld  de, (ub_dx+1)
        add hl, de
        ld  (ub_x), hl
        ld  hl, (ub_y)
        ld  de, (ub_dy+1)
        add hl, de
        ld  (ub_y), hl
        djnz ubc_lp
        ret

; Carry = 1 solo se (B, C) cade nella finestra banner riga 11, col 5..25 (x=40..207, y=88..95)
sh_chk_r11_x:
        ld  a, c
        sub 88
        cp  8
        ret nc
        ld  a, b
        sub 40
        cp  168
        ret

; Input: B = anticipo angolare stimato. Output: C = ship_turn * B
ap_lead:
        ld  a, (ship_turn)      ; -1, 0, +1
        ld  c, 0
        or  a
        ret z
        ld  c, b
        rla
        ret nc
        ld  a, b
        neg
        ld  c, a
        ret

print:  ld  a, (hl)
        or  a
        ret z
        push hl
        call print_char
        pop hl
        inc hl
        jr  print

print_char:                     ; avanza DE di una colonna (font futuristico in RAM)
        jp  print_char_fut

txt_level:      db "LEV", 0
vblank_flag:    db 0
ticks:          db 0
loops:          db 0
last_fps:       db 0
