; =====================================================================
; ay_fade.asm - Dissolvenza in uscita/entrata (volume crescente senza riavviare)
; =====================================================================
FADE_STEP       equ 4           ; frame per gradino di volume

; A = brano del livello: solo Bach Toccata (indice 0) su tutti i livelli
level_song:
        xor a
        ret

; Avvia dissolvenza in uscita (ay_att -> 15, pausa morbida)
ay_fade_out:
        ld  a, 1
        jr  af_set

; Avvia dissolvenza in entrata (ay_att -> 2, continua dal punto in cui era rimasta)
ay_fade_in:
        ld  a, (chance_mode)
        or  a
        ret nz                  ; silenzio totale durante il CHANCE STAGE
        xor a
af_set: ld  (fade_dir), a
        ld  a, FADE_STEP
        ld  (fade_cnt), a
        ret

; Chiamata a ogni frame da ay_update (non tocca IX, IY, AF', registri ombra)
ay_fade_step:
        ld  hl, fade_cnt
        ld  a, (hl)
        or  a
        ret z
        dec (hl)
        ret nz
        ld  a, (ay_att + 1)
        ld  hl, fade_dir
        bit 0, (hl)
        jr  z, af_in
        cp  15
        ret nc
        inc a
        jr  af_st
af_in:  cp  2                   ; volume pieno musica: ay_att = 2 (~-6 dB)
        ret z
        dec a
af_st:  ld  (ay_att + 1), a
        ld  a, FADE_STEP
        ld  (fade_cnt), a
        ret

fade_cnt:       db 0
