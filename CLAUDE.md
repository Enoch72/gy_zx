# CLAUDE.md

Guida per chi lavora su questo repository (Claude Code compreso). Il `README.md` descrive comandi e gioco; qui ci sono memoria, regole e misure. Se i due differiscono dai sorgenti, valgono i sorgenti.

zx_gyryss e' il prototipo di uno sparatutto ad anello in stile Gyruss per ZX Spectrum 48K, in assembly Z80 (sintassi Pasmo). Nasce dalle tecniche di GeomZX (cartella accanto, `../geom_zx`), ma con un disegno diverso: **niente XOR**. Commenti, output degli strumenti e documentazione sono in italiano.

## Compilazione

`python tools/build_overlay.py` (oppure `./build.sh` in Git Bash) genera gli overlay (`ov_flyby.asm`, `ov_ui.asm`), li comprime con **ZX0** (`tools/zx0.py`), verifica il round-trip bit-exact, itera fino a punto fisso e assembla `build/zx_gyryss.tap` + `.sym`. Prova del caso peggiore, con tutte e 16 le navicelle in volo: `pasmo --equ STRESS=1 -I src --tapbas src/main.asm stress.tap stress.sym`.

`tools/test/run.sh`, dopo la compilazione, fa sette prove in parallelo in un emulatore a riga di comando (servono node e Pillow; la prima volta scarica `z80-emulator` con `npm ci`) e stampa fps, residui a schermo, carico e frame saltati; dettagli e immagini in `build/test/`. I controlli leggono i record in memoria: se cambiano i formati o i nomi delle routine va aggiornato `tools/test/emu.mjs` (nota: con la decompressione ZX0 all'avvio conviene premere `SPACE` a `f=14..17` invece di `f=8..11`). Le scritture in `$5B60..$5B62` da `$9A2B` (`SLOT0`, overlay `ov_ui`) sono normali. L'emulatore non ha la ROM (scritte finte) e non fa sentire l'audio: resta da provare `build/zx_gyryss.tap` in un emulatore vero, in modello 128K per la musica (senza AY il gioco e' muto e all'avvio compare `AY RECOMMENDED`). Il numero in alto a destra deve restare 50.

## File generati: non modificarli a mano

- Da `gen_data.py`: `sprites_raw.bin`, `ship_dedup.bin`, `objects.bin`, `planets_sm.bin`, `paths.asm`, `tables.asm`, `sats_raw.bin` (`210 B`), `exp_raw.bin` (`48 B`). Le sagome si cambiano in `tools/shapes.py`, logo e pianeti in `tools/planets.py`, le traiettorie in `ENTRY` / `ATTACK`, la velocita' generale in `SLOW` (in `gen_data.py`).
- Da `tools/build_overlay.py` (con `tools/zx0.py`, padding a multipli di 8 B): `ov_flyby.lz` (`976 B`), `ov_ui.lz` (`496 B`), `build/ov_syms.asm`.
- Da `tools/gen_chance_song.py`: `chance_song.lz` (`241 B`, dal MIDI *Gyruss* Bonus Stage NES/FDS, formato `ay_unpack` con `187 + best_len` e `best_dist - 1`).
- Da `convert_classics.py`, non eseguito dalla compilazione: `toccata_nobass.lz` (`238 B`) e `ay_periods.asm`.

## Mappa della memoria

| Indirizzo | Contenuto |
|---|---|
| `$5B60` | payload copiato all'avvio (`pa_segs`, `pss_is_r`, `pa_stars_step`, `sma_active`, `pa_st_clip_sma`) |
| `$5C00` | `OBJ_SPR`: asteroide e barriera 7x7/11x11/15x15 espansi (960 byte), al posto del BASIC |
| `$6000` | contesa: navicelle grezze, traiettorie, `clip.asm`, `planets_sm.bin`, `pl64_0..4.lz` ZX0, `gyzx.lz` ZX0 (`264 B`), `ov_flyby.lz` ZX0 (`976 B`), `ov_ui.lz` ZX0 (`496 B`), `chance_song.lz` (`241 B`), `cold.asm` (incl. `game_over_screen`, `main_over_ui`, `show/clear_warp_banner`, `objs_wait_init`, `points_init`, `nce_rst_mus`, `chance_song_start`); fino a `contended_end` (`$7ACB`, sotto `$7B00`) |
| `$7B00-$7F7F` | brano in esecuzione, scompattato |
| `$8000` | codice, variabili, record (`rows3d` allineato a `$9000`); fino a `code_end` (`$9A0F`, sotto `$9A20`) |
| `$9A20`, `$B400` | `SLOT0` / `SLOT1`: overlay (`ov_flyby` a `$9A20`, `ov_ui` a `$A020`) oppure i 2 tipi di navicella del livello espansi (6624 byte l'uno) |
| `$CE00` | `PTR_TAB`: puntatori alle immagini espanse |
| `$D000` | `POLAR_TAB`: raggio 42..83 x seno, 10,5 pagine (`$D000-$DA7F`) |
| `$DB00`, `$DD00` | posti della nave (`512` B), direzioni delle stelle (`256` B) |
| `$DE00` | strumenti AY (`$DE00-$DE80`) + Chance Stage (`chance_end = $DEFD`, sotto `$DF00`) |
| `$DF00` | `ay_songs.asm` (2 brani: Toccata + Chance), `shots.asm`, `objects.asm` (`sats_raw.bin`), `presentation.asm`, `ay_fade.asm` (`ay_chk_ch_perc` + `ch_drum`); fino a `upper_end` (`$F888`, sotto `$F890`) |
| `$F8FF` | stack, verso il basso |
| `$F900` | variabili runtime + buzz barriera (`buzz_end = $F9F3`, sotto `$F9F9`) |
| `$F9F9`, `$FA00-$FB00` | salto e tabella IM 2, scritti all'avvio |
| `$FB01` | `ay_unpack.asm` + SFX AY estesi (`ay_sfx_end = $FBFE`, sotto `$FC00`) |
| `$FC00-$FFFF` | `Y_LO`, `Y_HI`, `X_OFF`, `X_MASK` (allineate, in quest'ordine) |

Liberi al 27/12/2026: **53 B** nella contesa (`$7ACB`), **17 B** nel blocco `$8000` (`$9A0F`), **8 B** in alto (`$F888`), **3 B** in `chance_end` (`$DEFD`), **6 B** in `buzz_end` (`$F9F3`), **2 B** in `ay_sfx_end` (`$FBFE`). Il codice usato una sola volta all'avvio va in `ov_ui.asm`, quello delle transizioni pianeta in `ov_flyby.asm`, quello freddo permanente in `cold.asm`.

## Regole da rispettare

- **Coordinate**: raggio e angolo in 8.8; 256 = giro intero, 0 = alto, senso orario; centro (128,96). `polar` (D = raggio, E = angolo -> B = x, C = y) conserva DE e accetta raggi fino a 166; usa mezza `POLAR_TAB` (`r = 42..83`, con raddoppio/shift sotto `42`), mediana ~224 T, 95% ~663 T oltre `84`.
- **Disegno**: il fondo e' nero, **niente XOR**. Per nemici `7×7` e `11×11`: `OR`/`AND~` (`ob_go_or`/`ob_go_and`) se `r < 28`, scrittura diretta `OB_BYTE_LD` (`ob_go_ldi`) + `clear_rows2`/`clear_rows` se `r >= 28` (tracciato da bit 7 di `EN_OFLIP`). Guard `cp 30` su `or_place` e `draw_sat` (evita wrap attributi). Puntini in formazione `move_dot`/`erase_dot` pixel-per-pixel a **25 Hz** (`and 1`) con guard verticale `y & 7 == 7`. Esplosioni a 2 layer di coordinate (`exp_raw.bin`, `OR`/`AND~`, giallo `$46` / rosso `$42`, `exp_pts_blit` srotolata ×2 con contatore in `AF'`). Game Over in `cold.asm` (mantiene `SLOT0` integro, anima tutto dietro `"GAME OVER"` giallo `$46`).
- **Record**: `enemies` (16), `ship_rec`, `sats` (3), `asteroid`, `bar1`, `bar2` sono contigui, di 32 byte allineati a 32: dentro un record basta `inc l`.
- **Bordi**: le righe 192-255 di `Y_LO`/`Y_HI` puntano alla ROM, quindi scriverci non ha effetto. Stelle clippate a `cp 176` (colonne score `26..31` sempre `$46`).
- **Scritte**: gli angoli in alto (y < 24, x < 32 o >= 224) sono riservati; score aggiornato 1 scanline/frame in `update_hud_row`.
- **Interrupt**: `ay_update` gira nell'interrupt; il codice chiamato da li' non deve toccare IX, IY, AF' e i registri ombra.
- **Collisioni**: con la nave si confrontano raggio (84) e angolo; barriera intatta `r = 76..105` (`ba_col_chk`, spegnimento `102/106` così il centro dell'arco raggiunge `r = 84`, arco a 25 Hz se `sat_state != 0`). Le navicelle con `EN_OVER` = 1 stanno entrando e volano sopra la nave: non la colpiscono.
- **Musica AY**: 2 brani (`0` = Toccata `ay_att = 3`, `1` = Chance Stage *Gyruss Bonus Stage* `256` passi `150 BPM` `ay_att = 4` + batteria `K . H K S . K K`). `nce_rst_mus` ricarica Toccata (step `174`) dopo il Chance Stage. Whoosh su tutti i warp (incluso Warp 3).
- `ship_inv` deve seguire subito `ship_dead`: vengono letti insieme.

## Decisioni prese con l'autore

- 2 tipi di navicella per livello, scelti fra 8 grezzi ed espansi durante la transizione. Logo singolo fuso `GYZX` (`gyzx.lz`). Rotta dei 6 pianeti (`NEPTUNE` 2 warp, poi `URANUS`, `SATURN`, `JUPITER`, `MARS`, `EARTH` 3 warp ciascuno) con `warp_approach` e `planet_arrival`.
- Ingressi warp: `warp 3` 100% esterni, `warp 2` 50/50, `warp 1` 75% dal centro (`attack_list`, `EN_OVER = 0` casuale fino al 100% sulla Terra), `SPAWN_GAP = 12`.
- Musica solo AY (`ay_att = 3`), probe al boot (`AY RECOMMENDED` in rosso se assente).
- Satelliti multipli per livello (`SAT_WAIT = 96`, `SAT_MIN = 36`), powerup solo dal satellite centrale se `double == 0`. Timer satelliti, asteroidi e barriere casuali scalati per pianeta; dopo la Terra (`after_earth = 1`) restano fissati alla frequenza massima.
- Stelle: `STARS_N = 10` in 2 fasi (5/frame, 25 Hz) con fast-path stessa cella, `plot_addr` inlinata e `up_emp` srotolata.
- Mappa solare: `clear_box` su righe `18..20` (`y = 144..167`) e scroll fluido a 1 pixel (`rr (hl)`) della freccia sulla riga `19`.

## Budget (misurato in emulazione, `bot_dot_px`, 2000 frame, 69.888 T/frame)

| Voce | Mediana | 95% | Max |
|---|---:|---:|---:|
| `update_enemies` | 11.699 T | 28.331 T | 39.829 T |
| `update_objects` | 487 T | 27.974 T | 35.088 T |
| `update_points` (5 stelle/fr + esplosioni) | 8.470 T | 16.018 T | 23.423 T |
| `draw_ship` | 2.198 T | 7.630 T | 10.288 T |
| `update_shots` | 3.357 T | 9.656 T | 14.456 T |
| `ay_update` | 1.318 T | 2.246 T | 2.510 T |
| **Totale `CARICO`** | **40.760 T** | **69.888 T** | **69.888 T** |

**22 frame saltati** su 1.549 frame di gioco (`fps segnati 50`, `giri/fr 0.997`, `in volo 8`: **`1.000`** su 76 fr, libero mediano 47%, `byte di scritte rovinati 0`).

## Da fare

Punteggio; frequenza dei colpi nemici da tarare giocando; ascolto dell'audio e prova su una macchina vera; pose a 45 gradi disegnate a mano (facoltativo).
