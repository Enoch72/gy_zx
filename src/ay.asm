; =====================================================================
; ay.asm - Driver audio AY-3-8912 a 3 voci, preso da GeomZX (la' c'e' anche il buzzer)
; Senza chip AY ay_enabled resta 0: niente musica e nessun costo.
;
; Brani (composizioni di pubblico dominio; li alterna level_song):
;   0 = Mozart, Rondo alla Turca              1 = Grieg, Nell'antro del re della montagna
;   2 = Bach, Toccata BWV 565 (organo)        3 = Rimsky-Korsakov, Il volo del calabrone
;
; Canali:
;   A = accompagnamento, C = tema, B = basso + percussioni ed esplosioni (rumore).
;   Solo nave colpita e fine livello tolgono del tutto il canale B al basso.
; Strumenti e percussioni: ay_tables.asm. Brani e organo: ay_songs.asm
;
; Brano in corso, scompattato da ay_set_song: un accordo per passo (indice in MUS_TAB, che
; da' le note di basso e accompagnamento) e il tema (0 = pausa, 1 = tenuta, bit 7 = attacco)
; Voce: nota(0), eta(1), inviluppo(2, 3), modi(4)
; =====================================================================

AY_REG  equ $FFFD
AY_DATA equ $BFFD
; Buffer in fondo alla memoria contesa ($5B00 no: ci cade il colore delle navicelle in basso)
MUS_CHORDS equ $7B00            ; 512 byte
MUS_LEAD   equ $7D00            ; 512 byte
MUS_TAB    equ $7F00            ; 64 note del basso, 64 dell'accompagnamento (una pagina)
AGE_RELEASE equ 24              ; prima eta' della parte di rilascio degli inviluppi
SFX_HIT_LEN equ 48
SFX_LVL_LEN equ 48
SFX_EXP_LEN equ 24              ; ~0.48 s: esplosione sfumata (0 = mute)

; Cerca il chip rileggendo un registro, poi avvia il brano A
ay_init:
        push af
        xor a
        ld  e, $5A
        call ay_write
        ld  bc, AY_REG
        in  a, (c)
        cp  $5A
        pop bc
        ret nz                  ; niente AY
        ld  a, b
        push af
        xor a
        ld  (sfx_exp_cnt), a
        ld  (sfx_hit_cnt), a
        ld  (sfx_lvl_cnt), a
        pop af
        xor a                   ; brano 0 all'avvio: Toccata
        call ay_set_song

        ; Mixer (R7): toni A,B,C ON (bit 0,1,2=0), rumore OFF (bit 3,4,5=1)
        ld  a, 7
        ld  e, %00111000
        call ay_write
        ld  e, 0                ; volumi a 0
        ld  a, 8
        call ay_write
        inc a
        call ay_write
        inc a
        call ay_write

        xor a
        ld  (music_tick), a
        inc a
        ld  (ay_enabled), a
        ret

; Avvia da capo il brano A (0-3). Scompattarlo dura piu' di un frame: si perde qualche
; interrupt, ma la musica qui e' ferma
; Carica brano A (0 = Toccata, 1 = Chance Stage)
ay_set_song:
        di                      ; l'interrupt non deve vedere un brano a meta'
        ld  hl, ay_songs
        or  a
        jr  z, ass_go
        ld  de, AY_SONG_SIZE
        add hl, de
ass_go: ld  e, (hl)
        inc hl
        ld  d, (hl)
        inc hl
        push hl
        ex  de, hl
        ld  de, MUS_CHORDS      ; i primi due flussi riempiono buffer contigui
        call ay_unpack
        call ay_unpack
        ld  de, MUS_TAB
        call ay_unpack
        call ay_undiff
        pop hl
        ld  de, v_bass
        ld  b, 3
ass_voice:
        xor a                   ; nessuna nota finche' non ne attacca una
        ld  (de), a
        inc de
        ld  (de), a
        inc de
        push bc
        ld  bc, 3
        ldir                    ; inviluppo e modi
        pop bc
        djnz ass_voice
        ld  a, (hl)
        ld  (cur_tempo_inc), a
        inc hl                  ; salta byte percussioni (rimosse)
        inc hl
        ld  a, (hl)
        inc hl
        ld  h, (hl)
        ld  l, a
        ld  (cur_len), hl
        call ay_vol_init        ; volume musica -6 dB, fade_cnt = 0, step = 173 (in cold.asm)
        ld  a, 49
        ld  (music_sub), a
        ei
        ret

; Scrive E nel registro AY numero A (clobber BC)
ay_write:
        ld  bc, AY_REG
        out (c), a
        ld  b, high AY_DATA
        out (c), e
        ret

; --- Trigger effetti sonori ---
ay_sfx_explode:
        ld  a, SFX_EXP_LEN      ; solo rumore, il basso continua sotto
        ld  (sfx_exp_cnt), a
        ret

ay_sfx_hit:
        ld  a, SFX_HIT_LEN
        ld  (sfx_hit_cnt), a
        ret

ay_sfx_levelup:
        xor a
        ld  (sfx_mode), a
        ld  a, SFX_LVL_LEN
        ld  (sfx_lvl_cnt), a
        ret

ay_sfx_warp:
        ld  a, 1
        ld  (sfx_mode), a
        ld  a, SFX_WARP_LEN
        ld  (sfx_lvl_cnt), a
        ret

ay_sfx_planet:
        ld  a, 2
        ld  (sfx_mode), a
        ld  a, SFX_FAN_LEN
        ld  (sfx_lvl_cnt), a
        ret
ay_sfx_fire:
        ld  a, 4
        ld  (sfx_fire_cnt), a
        ret

; Passo nuovo (HL = music_step) per le tre voci
ay_step:
        push hl
        ld  de, MUS_LEAD
        add hl, de
        ld  a, (hl)
        ld  hl, v_lead
        or  a
        jr  z, ays_rest
        jp  p, ays_chord        ; nota tenuta
        and $7F
        call ay_attack
        jr  ays_chord
ays_rest:
        inc hl
        ld  a, (hl)
        cp  AGE_RELEASE
        jr  nc, ays_chord       ; gia' in rilascio
        ld  (hl), AGE_RELEASE
ays_chord:
        pop hl
        ld  de, MUS_CHORDS
        add hl, de
        ld  l, (hl)
        ld  h, high MUS_TAB
        ld  a, (hl)
        set 6, l
        ld  e, (hl)
        ld  hl, v_bass
        call ay_attack
        ld  a, e
        cp  1
        jr  nz, ays_mel
        ld  a, (v_lead)         ; raddoppia il tema un'ottava sotto
        sub 12
ays_mel:
        ld  hl, v_mel
; La voce HL attacca la nota A (0 = nessun attacco, continua quella di prima)
ay_attack:
        or  a
        ret z
        ld  (hl), a
        inc hl
        ld  (hl), 0
        ret

; Un frame di una voce. Input: HL = voce, A = registro del periodo. Output: A = volume
; Il periodo si scrive solo quando cambia: primi 2 frame della nota e vibrato.
ay_voice:
        ld  (ayv_reg+1), a
        ld  a, (hl)
        or  a
        ret z                   ; ancora nessuna nota
        ld  b, a                ; B = nota
        inc hl
        ld  a, (hl)
        ld  c, a                ; C = eta'
        inc a
        cp  AGE_RELEASE
        jr  z, ayv_aged         ; tenuta: resta sull'ultimo posto
        cp  32
        jr  z, ayv_aged         ; spenta
        ld  (hl), a
ayv_aged:
        inc hl
        ld  a, (hl)
        add a, c
        ld  e, a
        inc hl
        ld  d, (hl)
        inc hl
        ld  h, (hl)             ; H = modi
        ld  a, (de)
        ld  (ayv_vol+1), a
        ld  a, c
        cp  2
        jr  c, ayv_pitch
        bit 1, h
        jr  z, ayv_vol
        cp  8
        jr  c, ayv_vol          ; vibrato solo sulle note tenute
ayv_pitch:
        push hl
        ld  d, 0
        ld  e, b
        ld  hl, ay_note_lo - 1
        add hl, de
        ld  a, (hl)
        ld  e, 60
        add hl, de
        ld  d, (hl)
        ld  e, a                ; DE = periodo
        pop hl
        ld  a, c
        cp  2
        jr  nc, ayv_vibrato
        or  a
        jr  nz, ayv_write
        bit 0, h
        jr  z, ayv_write
ayv_octave:
        srl d                   ; primo frame un'ottava sopra: il colpo del martelletto
        rr  e
        jr  ayv_write
ayv_vibrato:
        ld  a, (music_tick)
        and 7
        add a, low ay_vib
        ld  l, a
        ld  h, high ay_vib
        ld  a, (hl)
        ld  l, a
        rla
        sbc a, a
        ld  h, a
        add hl, de
        ex  de, hl
ayv_write:
ayv_reg:
        ld  a, 0                ; automodificato
        call ay_write
        inc a
        ld  e, d
        call ay_write
ayv_vol:
        ld  a, 0                ; automodificato
; Volume A meno la dissolvenza (gli effetti sonori non passano di qui)
ay_att:
        sub 0                   ; automodificato: 0..15
        ret nc
        xor a
        ret

; --- Chiamata 1 volta per frame dall'ISR 50 Hz ---
ay_update:
        call ay_fade_step
        ld  a, (ay_att + 1)
        cp  15
        jr  z, ay_voices        ; musica muta: non avanzare il brano (titolo / warp iniziale)
        ld  a, (cur_tempo_inc)
        ld  hl, music_sub
        add a, (hl)
        cp  50
        jr  c, ay_sub_ok
        sub 50
        ld  (hl), a

        ; Avanza music_step (0..cur_len - 1, loop continuo)
        ld  hl, (music_step)
        inc hl
        ld  de, (cur_len)
        or  a
        sbc hl, de
        add hl, de              ; non tocca Z
        jr  nz, ay_step_ok
        ld  hl, 0
ay_step_ok:
        ld  (music_step), hl
        call ay_step
        jr  ay_voices
ay_sub_ok:
        ld  (hl), a

ay_voices:
        ld  hl, v_mel           ; canale A
        xor a
        call ay_voice
        ld  e, a
        ld  a, 8
        call ay_write
        ld  hl, v_lead          ; canale C
        ld  a, 4
        call ay_voice
        ld  e, a
        ld  a, 10
        call ay_write

        ; Canale B: nave colpita -> fine livello -> basso
        ld  hl, sfx_hit_cnt
        ld  a, (hl)
        or  a
        jp  nz, ay_hit
        ld  hl, sfx_lvl_cnt
        ld  a, (hl)
        or  a
        jp  nz, ay_level
        jp  ay_buzz_chk         ; priorita' al "bzzz" elettrico barriera (<45°, r>=22)
ay_after_buzz:
        ld  hl, v_bass
        ld  a, 2
        call ay_voice
        ld  e, a                ; E = volume, D = mixer
        ld  d, %00111000
        ld  hl, sfx_exp_cnt
        ld  a, (hl)
        or  a
        jp  z, ay_chk_ch_perc
        dec (hl)
        srl a
        ld  b, a                ; esplosione sfumata: volume 12 -> 0
        cpl
        add a, 30               ; rumore morbido e cupo: periodo 17 -> 29
ay_noise:
        ld  c, a
        ld  a, b
        cp  e
        jr  c, ay_noise_mix
        ld  e, a                ; il rumore copre il basso: per questi frame suona solo lui
        set 1, d
ay_noise_mix:
        res 4, d
        ld  b, e
        ld  e, c
        ld  c, b
        push bc
        ld  a, 6
        call ay_write
        pop bc
        ld  e, c
ay_b_write:
        ld  a, 9
        call ay_write
ay_write_mixer:
        ld  a, 7
        ld  e, d
        jp  ay_write

abe_out:
abe_v:  ld  e, 0                ; R9 = volume 1..15 (onda quadra pura, no AND-gate noise!)
        ld  d, %00111000        ; solo tono B attivo: 4x piu' forte del mix con rumore!
        jp  ay_b_write

; Nave colpita: boato che scende di tono e si spegne
ay_hit:
        dec (hl)
        call z, ay_free_bass
        ld  d, a                ; D = 48..1
        ld  a, SFX_HIT_LEN
        sub d
        ld  h, a                ; H = 0..47
        rra
        and $1F
        add a, 4
        ld  e, a                ; rumore sempre piu' cupo
        ld  a, 6
        call ay_write
        ld  a, (music_tick)
        rrca
        and $80                 ; tremolio
        ld  e, a
        ld  a, 2
        call ay_write
        ld  a, h
        rrca
        rrca
        rrca
        and 7
        add a, 2
        ld  e, a
        ld  a, 3
        call ay_write
        ld  a, d
        srl a
        cp  15
        jr  c, ay_hit_vol
        ld  a, 15
ay_hit_vol:
        ld  e, a
        ld  d, %00101000        ; tono e rumore sul canale B
        jp  ay_b_write

; Fine livello: delega a ay_level_ext (in memoria alta) in base a sfx_mode
ay_level:
        jp  ay_level_ext

; Finito l'effetto il basso tace fino al prossimo attacco (il periodo non e' piu' il suo)
ay_free_bass:
        push af
        xor a
        ld  (v_bass), a
        pop af
        ret

; --- Tabella periodi AY-3-8912 (120 B, MIDI 32..91) ---
        include "ay_periods.asm"

; --- Variabili audio ---
sfx_exp_cnt:    db 0
sfx_hit_cnt:    db 0
sfx_lvl_cnt:    db 0
sfx_mode:       db 0            ; 0=bonus satelliti, 1=warp swoosh, 2=fanfara pianeta, 3=1UP
cur_tempo_inc:  db 7
music_step:     dw 0
music_sub:      db 0
cur_len:        dw 512
; Voci (vedi in testa). Contigue: le riempie ay_set_song
v_bass:         ds 5
v_lead:         ds 5
v_mel:          ds 5
music_tick:     db 0
ay_enabled:     db 0
