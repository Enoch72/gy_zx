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
        ld  a, FADE_STEP
        ld  (fade_cnt), a
        ret

; Imposta subito il volume pieno musica (attenuazione 3), salvo nel CHANCE STAGE
ay_fade_in:
        ld  a, (chance_mode)
        or  a
        ret nz                  ; silenzio totale durante il CHANCE STAGE
        xor a
        ld  (fade_cnt), a       ; ferma eventuale fade attivo
        ld  a, 3
        ld  (ay_att + 1), a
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
        cp  15
        ret nc
        inc a
        ld  (ay_att + 1), a
        ld  a, FADE_STEP
        ld  (fade_cnt), a
        ret

fade_cnt:       db 0

; Batteria originale Gyruss Bonus Stage (Track 12: K . H K S . K K, solo nel Chance Stage)
; Preserva D (mixer) ed E (volume basso). Periodi: 24=kick, 12=snare, 4=hat, 0=pausa.
ay_chk_ch_perc:
        ld  a, (chance_mode)
        or  a
        jp  z, ay_b_write
        ld  a, (music_sub)
        cp  10                  ; 1 solo frame nitido all'attacco (tempo_inc = 10)
        jp  nc, ay_b_write
        push de
        ld  a, (music_step)
        and 7
        ld  e, a
        ld  d, 0
        ld  hl, ch_drum
        add hl, de
        ld  a, (hl)
        pop de
        or  a
        jp  z, ay_b_write
        ld  b, 4                ; volume morbido: si mixa sotto basso/melodia senza coprirli
        jp  ay_noise
ch_drum:
        db 24, 0, 4, 24, 12, 0, 24, 24   ; K . H K S . K K

; Ricarica Toccata da capo (muta) al riavvio dopo Game Over
ay_rst_game:
        ld  a, (ay_enabled)
        or  a
        ret z
        xor a
        jp  ay_set_song
