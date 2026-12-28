; =====================================================================
; Prototipo: sparatutto ad anello per ZX Spectrum 48K (sintassi Pasmo)
;
; Le navicelle stanno grezze (295 byte per tipo) nella memoria contesa; a ogni
; livello se ne scelgono 2, che la transizione espande, una posa per frame, in
; tutte le 16 direzioni x 8 spostamenti x 3 dimensioni (6624 byte per tipo).
;
; Il fondo e' nero e tutto si ridisegna di continuo, quindi niente XOR: gli sprite si copiano
; e si azzera solo cio' che resta scoperto della posizione precedente.
; =====================================================================

; --- Mappa della memoria ---
RAW_SPR         equ $6000       ; navicelle grezze e traiettorie (contesa)
SLOT0           equ $9A20       ; navicelle espanse del livello, primo tipo (SLOT1 finisce esatto a $CE00)
SLOT_STEP       equ $1A00       ; distanza del secondo tipo (6624 byte arrotondati a pagina)
PTR_TAB         equ $CE00       ; indirizzi delle navicelle espanse: pagina bassa, pagina alta
POLAR_TAB       equ $D000       ; raggio 42..83 * seno, 10.5 pagine ($D000-$DA7F)
SHIP_TAB        equ $DB00       ; posti della nave (512 byte)
STAR_DIR        equ $DD00       ; 64 direzioni x 4 byte, a pagina
AY_TABLES       equ $DE00       ; strumenti (una pagina)
AY_SONGS        equ $DF00       ; brani compressi, poi altro codice fin sotto lo stack
Y_LO            equ $FC00       ; poi Y_HI, X_OFF, X_MASK: una pagina ciascuna
X_OFF           equ $FE00
STACK           equ $F8FF
OBJ_SPR         equ $5C00       ; satellite e asteroide espansi (1000 byte, al posto del BASIC)

; --- Costanti di gioco ---
SQUADS          equ 4           ; squadriglie per livello
SQUAD_N         equ 4           ; navicelle per squadriglia
MAX_ENEMIES     equ SQUADS * SQUAD_N
CHANCE_SQUADS   equ 10          ; Chance Stage: 10 flotte x 4 = 40 navicelle
CHANCE_N        equ CHANCE_SQUADS * SQUAD_N
SPAWN_GAP       equ 12          ; frame fra due navicelle (piu' separazione tra sprite)
SQUAD_GAP       equ 30          ; frame fra due partenze
        if defined STRESS
SQUADS_ENTER    equ 4           ; prova: tutte in volo
SQUADS_FLY      equ 4
        else
SQUADS_ENTER    equ 1           ; squadriglie in volo mentre il livello si popola
SQUADS_FLY      equ 2           ; e dopo, quando sono entrate tutte
        endif
R_MED           equ 32          ; da questo raggio la navicella e' media
R_BIG           equ 58          ; e da questo grande
R_ENTRY         equ 116         ; raggio da cui entrano (ENTRY_R in gen_data.py)
CLIP_Y          equ 176         ; da riga 22 in poi usa place_clip (evita attr riga 24 in $5B00!)
FIRE_DELAY      equ 14          ; ripetizione tenendo premuto SPAZIO (-1/3 freq)
LIVES           equ 3
SHIP_R          equ 84          ; raggio dell'anello della nave
DEAD_TIME       equ 110         ; frame fra l'esplosione e la nave nuova
INV_TIME        equ 100         ; poi invulnerabile
STARS_N         equ 10
POINTS_N        equ STARS_N
TYPES_N         equ 8           ; navicelle grezze disponibili
RAW_LEN         equ 295         ; 5 pose x (7 + 22 + 30)
EXP_STEPS       equ 54          ; 2 tipi x 3 dimensioni x 9 pose

        org RAW_SPR
raw_sprites:    incbin "sprites_raw.bin"
        include "paths.asm"
        include "clip.asm"
planets_sm:     incbin "planets_sm.bin"
pl64_0:         incbin "pl64_0.lz"
pl64_1:         incbin "pl64_1.lz"
pl64_2:         incbin "pl64_2.lz"
pl64_3:         incbin "pl64_3.lz"
pl64_4:         incbin "pl64_4.lz"
        include "cold.asm"
contended_end:                  ; deve restare sotto MUS_CHORDS ($7B00)

        org $8000
start:
        di
        ld  sp, STACK
        xor a
        out ($FE), a
        call init_im2
        ld  hl, $4000           ; schermo nero, inchiostro bianco
        ld  de, $4001
        ld  bc, $17FF
        ld  (hl), 0
        ldir
        call clear_attrs
        call expand_objects
        call points_init
        xor a                   ; rileva chip AY al boot prima del titolo (musica parte muta)
        ld  (song), a
        call ay_init
        ei
        call ov_ui_load         ; decomprime title/gameover/solar_map in OV_UI ($A020)
        call OV_UI              ; title_screen
        call new_game
        call next_level

main_loop:
        call wait_vblank
        call read_input
        call update_shots
        call ship_step
        call update_enemies
        call squads_step
        call enemy_fire
        call update_objects
        call update_points
        call draw_ship          ; sempre per ultima: sopra a nemici, oggetti e stelle!
        call show_fps

        ld  a, (game_over)
        or  a
        jr  nz, main_over
        ld  hl, (ship_dead)     ; finito il livello? Aspetta nave e tutti gli altri oggetti
        ld  a, (alive_n)
        or  l
        ld  hl, asteroid + EN_STATE
        or  (hl)
        ld  hl, bar_state
        or  (hl)
        jr  nz, ml_stay
        ld  a, (sat_state)
        dec a                   ; 1 = satelliti ancora attivi sullo schermo
        call nz, level_cleared
ml_stay:
        ld  a, (skip_key)
        or  a
        call nz, next_level
        jr  main_loop
main_over:
        call main_over_ui       ; game_over + fade + cls + title (libera spazio prima di enemies)
        call new_game
        call ay_rst_game        ; ricarica Toccata da capo (muta durante titolo/warp)
        call next_level
        jr  main_loop

; =====================================================================
; LIVELLI E TRANSIZIONE
; =====================================================================
; Cancella le navicelle rimaste, espande i due tipi del nuovo livello mentre le stelle
; corrono, poi prepara le squadriglie. La nave resta comandabile.
next_level:
        ld  ix, enemies
        ld  b, MAX_ENEMIES
nl_erase:
        push bc
        ld  (ix+EN_STATE), 0
        call clear_old
        ld  de, EN_SIZE
        add ix, de
        pop bc
        djnz nl_erase

        call objects_off        ; satelliti, asteroide e spari nemici
        ld  a, (chance_mode)    ; fine CHANCE STAGE -> bonus PERFECT e nuovo pianeta
        or  a
        jp  nz, nl_chance_end
        ld  hl, level
        inc (hl)
        ld  hl, warps_left
        dec (hl)
        jr  nz, nl_same_pl
        inc (hl)                ; resta 1 durante l'avvicinamento: minipianeta centrale visibile
        call ov_load            ; decomprime overlay flyby + warp_approach in SLOT0 ($9A20)
        call SLOT0              ; warp_approach: ~5.2 s, nave verso r=32, rotazione+sparo + whoosh
        call clear_all_shots
        xor a
        ld  (warps_left), a
        ld  ix, ship_rec        ; arrivo al pianeta: toglie nave
        call clear_old
        ld  a, $FF
        ld  (ship_old), a
        call ay_sfx_planet
        ld  a, 10               ; +1000 pt arrivo al pianeta
        call add_score
        call ay_fade_out
        call SLOT0 + 3          ; planet_arrival (gia' decompresso in SLOT0!)
        ld  a, (planet)
        inc a
        cp  6
        jr  c, nl_pl_ok
        ld  a, 1
        ld  (after_earth), a    ; dopo la Terra: frequenza massima fissa per sat/ast/bar
        xor a
nl_pl_ok:
        ld  (planet), a
        ld  a, 3
        ld  (warps_left), a
nl_same_pl:
nl_hud:
        ld  a, (chance_mode)    ; whoosh su tutti i warp (no partenza livello 1, no chance stage)
        or  a
        jr  nz, nlh_nowarp
        ld  a, (level)
        dec a
        call nz, ay_sfx_warp
nlh_nowarp:
        call show_level
        ld  a, (level)          ; tipi 2n e 2n+1
        dec a
        add a, a
        ld  b, a
        call expand_init
        ld  a, 1
        ld  (ui_busy), a
        ld  (star_clip), a
        ld  hl, sr_warp
        ld  (star_rects), hl
        call show_stage_banner
        ld  b, WARP_STEPS
nl_warp:
        push bc
        call wait_vblank
        call read_input
        call ship_step
        call draw_ship
        call update_shots
        call update_points
        pop bc
        push bc
        ld  a, b
        cp  WARP_STEPS - EXP_STEPS + 1
        call nc, expand_step
        call show_fps
        pop bc
        djnz nl_warp
        call clear_warp_banner
        xor a
        ld  (star_clip), a
        ld  (ui_busy), a
        call clear_attrs        ; via le scie colorate
        call paint_planet_attr
        call level_song
        ld  hl, song
        cp  (hl)
        jr  nz, nl_new_song
        call ay_fade_in         ; stesso brano: riprende da dov'era a volume crescente
        jr  nl_song
nl_new_song:
        ld  (hl), a
        ld  a, (ay_enabled)
        or  a
        ld  a, (hl)
        call nz, ay_set_song
nl_song:
        call pause_2s
        call init_enemies
nl_key:
        ld  a, $7F              ; aspetta che N sia rilasciato
        in  a, ($FE)
        bit 3, a
        ret nz
        call wait_vblank
        jr  nl_key

level:          db 0
planet:         db 0
warps_left:     db 3
song:           db 0
ui_busy:        db 0
star_clip:      db 0

        include "expand.asm"
        include "enemies.asm"
        include "sprites.asm"
        include "points.asm"
        include "ship.asm"
        include "system.asm"
        include "ay.asm"
code_end:                       ; deve restare sotto SLOT0

        include "boot.asm"      ; org SLOT0 ($9A00), sovrascritto al primo livello
        include "tables.asm"    ; ha i suoi org
        org AY_TABLES
        include "ay_tables.asm"
ay_tables_end:                  ; deve restare nella pagina
; Fine Chance Stage: contatore progressivo a centro schermo, PERFECT! se 16/16, pausa 2 s
nl_chance_end:
        ld  a, 1
        ld  (ui_busy), a
        call sync_row11_guard
        xor a
        ld  (chance_mode), a
        ld  hl, txt_bonus
        ld  bc, $0B0B           ; col 11, riga 11 ("BONUS 0000")
        ld  a, $45              ; ciano brillante
        call print_at
        ld  c, 0                ; contatore 0..chance_kills
nce_lp: push bc
        ld  de, $4871           ; riga 11, col 17 (due cifre centinaia)
        call print_dec
        call ay_sfx_clink
        ld  b, 4                ; ~0.08 s per step (0000..4000 in ~3.2 s)
nce_wt: push bc
        call wait_vblank
        call read_input
        call update_shots
        call ship_step
        call draw_ship
        call update_points
        call show_fps
        pop bc
        djnz nce_wt
        pop bc
        ld  a, (chance_kills)
        cp  c
        jr  z, nce_done
        inc c
        jr  nce_lp
nce_done:
        cp  CHANCE_N
        jr  nz, nce_wait
        ld  a, 100 - CHANCE_N   ; +6000 pt -> totale Chance Stage 10000 pt (4000 + 6000)
        call add_score
        call ay_sfx_planet
        call clear_warp_banner
        ld  hl, txt_perfect
        ld  bc, $050B           ; col 5, riga 11 ("PERFECT ! 10000 PTS !")
        ld  a, $44              ; verde brillante
        call print_at
nce_wait:
        call pause_2s
        call clear_warp_banner
        xor a
        ld  (chance_kills), a
        ld  (ui_busy), a
        call nce_rst_mus        ; sync_row11_guard + reset musica a step 174 (muta)
        jp  nl_hud
; Colora vite verdi (H=$58)
hec_3:  ld  l, $40              ; col 0..3, riga 2: vite verdi
        ld  bc, $0444
        jp  ppa_fill
chance_end:                     ; deve restare sotto AY_SONGS ($DF00)
        org AY_SONGS
        include "ay_songs.asm"
        include "shots.asm"
        include "objects.asm"
        include "presentation.asm"
        include "ay_fade.asm"
upper_end:                      ; lasciare almeno 100 byte allo stack

        org $F900               ; RAM di lavoro libera prima di IM2_JP ($F9F9)
shots_n:        db 0            ; spari del giocatore in volo
us_enemy:       db 0
ef_wait:        db 0            ; cooldown tra due spari nemici
shots:          ds (PSHOTS + ESHOTS) * SH_SIZE
shots_end:
beam_hist:      ds BEAM_N * 3
pa_ship_y:      db 0            ; y corrente della nave durante planet_arrival
pa_ship_sz:     db 0            ; 0=15x15, 1=11x11, 2=7x7
sat_exit:       db 0            ; 1 = satelliti in fuga verso l'esterno (dopo 10 s)
sat_phase:      db 0            ; 0, 1, 2 ciclico (satelliti 100/010/001, sparo sat 1 on / 2 off)
after_earth:    db 0            ; 1 = dopo la Terra (frequenza massima fissa per sat/ast/bar)
ship_turn:      db 0            ; +1 orario (Z), -1 antiorario (X), 0 ferma
score_digits:   ds 4            ; punteggio decimale (x100 pt: 0000..9999)
hi_digits:      ds 4            ; record HI
hud_row:        db 0            ; riga 0..6 corrente
sfx_fire_cnt:   db 0            ; durata effetto "pew" sparo giocatore
last_10k:       db 0            ; cifra delle decine di migliaia per vita extra 1UP
chance_mode:    db 0            ; 1 = Chance Stage attivo (dopo ogni pianeta)
chance_kills:   db 0            ; nemici abbattuti nel Chance Stage
work_end:                       ; deve restare sotto IM2_JP ($F9F9)

; Coda buzz elettrico: A = bar_r+1 (>=22), calcola |dA|<45° e volume da (dA, r)
abe_vol:
        rrca
        rrca
        rrca
        and $0F
        ld  b, a                ; B = pR = r/8 (2..11)
        ld  a, (ship_pos)
        add a, a
        ld  hl, bar_a
        sub (hl)
        jp  p, abe_abs
        neg
abe_abs:
        sub BAR_HALF            ; distanza dal polo piu' vicino (0 se tra i due emettitori!)
        jr  nc, abe_oa
        xor a                   ; dentro l'arco: distanza = 0 (volume massimo!)
abe_oa: cp  60                  ; >= ~84° (+40° extra) dal singolo emettitore: silenzio
        jp  nc, ay_after_buzz
        cp  15
        jr  c, abe_b0
        cp  30
        jr  c, abe_b1
        cp  45
        jr  c, abe_b2
        srl b                   ; 33..45°: pR/2 (1..5)
        jr  abe_vc
abe_b2: dec b                   ; 22..33°: pR-1 (1..10)
        jr  abe_vc
abe_b1: inc b                   ; 11..22°: pR+1 (3..12)
        jr  abe_vc
abe_b0: inc b                   ;  0..11°: pR+3 (5..14)
        inc b
        inc b
abe_vc: ld  a, b
        cp  16
        jr  c, abe_ok
        ld  a, 15               ; volume massimo 15
abe_ok: or  a
        jp  z, ay_after_buzz
        ld  (abe_v+1), a        ; salva volume (1..15)
        ld  e, 180              ; onda quadra pura tagliente: R2=180/240, R3=0 (~610/460 Hz)
        ld  a, (music_tick)
        and 1
        jr  z, abe_f1
        ld  e, 240
abe_f1: ld  a, 2
        call ay_write
        ld  a, 3
        ld  e, 0
        call ay_write
        jp  abe_out
pss_exh_clr:
        ld  hl, (pa_exh_a)
        ld  a, h
        or  a
        ret z
        xor a
        ld  (pa_exh_a+1), a
pa_exh_m:
        ld  a, 0
        cpl
        and (hl)
        ld  (hl), a
        ret
pa_exh_a: dw 0
buzz_end:                       ; deve restare sotto IM2_JP ($F9F9)

        org $FB01               ; spazio libero dopo IM2_TAB ($FA00-$FB00)
        include "ay_unpack.asm"

        org $DA80               ; gap libero dopo meta' POLAR_TAB ($D000-$DA7F)
sat_fire:
        ld  a, (ship_dead)
        or  a
        ret nz
        ld  a, (ef_wait)
        or  a
        ret nz
        call random
        cp  8                   ; bassa frequenza per satellite visibile
        ret nc
        ld  a, (ix+EN_R+1)
        cp  63
        ret nc
        ld  c, a
        ld  hl, shots + PSHOTS * SH_SIZE
        ld  de, SH_SIZE
        ld  b, ESHOTS
sf_find:
        ld  a, (hl)
        or  a
        jr  z, sf_got
        add hl, de
        djnz sf_find
        ret
sf_got: ld  (hl), c
        inc hl
        call shot_emit_a
        ld  (hl), a
        jp  ef_set_cd
sat_fire_end:                   ; deve restare sotto SHIP_TAB ($DB00)
sma_arrow:
        ld  hl, txt_marker
        ld  c, 19
        ld  a, $46
        jp  print_at
; Input: IX = nemico/satellite -> A = EN_A+1 spostato di ~4° opposto al moto (EN_DA)
shot_emit_a:
        ld  a, (ix+EN_DA)
        or  (ix+EN_DA+1)
        ld  a, (ix+EN_A+1)
        ret z
        bit 7, (ix+EN_DA+1)
        jr  nz, sea_pos
        sub 3
        ret
sea_pos:
        add a, 3
        ret
; Carry = 1 se C=y e' sulla riga 11 (88..95) mentre c'e' un banner (DOUBLE! o WARP)
; r11_gate e' patchato 1x/frame da sync_row11_guard: $C9 (ret) = off (38 T), $00 (nop) = on
sh_chk_row11:
        or  a                   ; Carry=0
r11_gate:
        ret                     ; patchato a nop ($00) quando banner attivo
        jp  sh_chk_r11_x
hec_2:  ld  l, $3C              ; col 28..31, riga 1: WRP magenta
        ld  bc, $0443
        call ppa_fill
        jp  hec_3
pa_stars_init:
        ld  hl, points
        ld  b, 64               ; 32 stelle x 2 byte (x, y)
psi_l:  push hl
        call random
        pop hl
        ld  (hl), a
        inc hl
        djnz psi_l
        ret
pss_exh_plot:
        ld  b, a
        call plot_addr
        ld  (pa_exh_a), de
        ld  (pa_exh_m+1), a
        ex  de, hl
        or  (hl)
        ld  (hl), a
        ret
gap_da_end:                     ; deve restare sotto SHIP_TAB ($DB00)

; Copiati a runtime da boot.asm (expand_objects) per mantenere il TAP >= $6000 (CLEAR 24575!)
pa_segs         equ $5B60
pss_is_r        equ $5B6F
pa_stars_step   equ $5B75
sma_active      equ $5B60 + (sma_active_src - pa_segs_src)
pa_st_clip_sma  equ $5B60 + (pa_st_clip_src - pa_segs_src)
ue_attr_box     equ $5B60 + (ue_attr_box_src - pa_segs_src)

; solar_map_anim spostata in presentation.asm (RAM permanente)
        end start
