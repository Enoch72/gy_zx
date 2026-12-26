# CLAUDE.md

Guida per chi lavora su questo repository (Claude Code compreso). Il `README.md` descrive comandi e gioco; qui ci sono memoria, regole e misure. Se i due differiscono dai sorgenti, valgono i sorgenti.

zx_gyryss e' il prototipo di uno sparatutto ad anello in stile Gyruss per ZX Spectrum 48K, in assembly Z80 (sintassi Pasmo). Nasce dalle tecniche di GeomZX (cartella accanto, `../geom_zx`), ma con un disegno diverso: **niente XOR**. Commenti, output degli strumenti e documentazione sono in italiano.

## Compilazione

`./build.sh` (Git Bash; servono `python3` e `pasmo` nel PATH) esegue `tools/gen_data.py`, assembla `build/zx_gyryss.tap` + `.sym` e si ferma con un errore se una zona di memoria supera il suo limite. Prova del caso peggiore, con tutte e 16 le navicelle in volo: `pasmo --equ STRESS=1 -I src --tapbas src/main.asm stress.tap stress.sym`.

`tools/test/run.sh`, dopo la compilazione, fa sette prove in parallelo in un emulatore a riga di comando (servono node e Pillow; la prima volta scarica `z80-emulator` con `npm ci`) e stampa fps, residui a schermo, carico e frame saltati; dettagli e immagini in `build/test/`. I controlli leggono i record in memoria: se cambiano i formati o i nomi delle routine va aggiornato `tools/test/emu.mjs`. Le tre "scritture sospette" elencate (`$768B`, `$7684`, `$5B8F`) sono normali. L'emulatore non ha la ROM (scritte finte) e non fa sentire l'audio: resta da provare `build/zx_gyryss.tap` in un emulatore vero, in modello 128K per la musica (senza AY il gioco e' muto). Il numero in alto a destra deve restare 50.

## File generati: non modificarli a mano

- Da `gen_data.py`, a ogni compilazione: `sprites_raw.bin`, `ship.bin`, `objects.bin`, `logo.bin`, `planets_sm.bin`, `planets_lg.bin`, `paths.asm`, `tables.asm`. Le sagome si cambiano in `tools/shapes.py`, logo e pianeti in `tools/planets.py`, le traiettorie in `ENTRY` / `ATTACK`, la velocita' generale in `SLOW` (in `gen_data.py`).
- Da `convert_classics.py`, non eseguito dalla compilazione: i brani `*.lz` e `ay_periods.asm`. Copiato da GeomZX con i MIDI e gli arrangiamenti (`arrangements.py`). La provenienza dei file MIDI non e' nota: chi ne reclama i diritti verra' citato, oppure i file saranno rimossi.

## Mappa della memoria

| Indirizzo | Contenuto |
|---|---|
| `$5C00` | `OBJ_SPR`: asteroide e barriera 5x5/7x7 espansi (960 byte), solo dopo l'avvio, al posto del BASIC. `$5B00-$5BFF` va lasciata libera: ci finiscono i colori fuori schermo |
| `$6000` | contesa: navicelle grezze, traiettorie, nave, `clip.asm`, `planets_sm.bin`, `cold.asm` (`planet_arrival`); fino a `contended_end`, sotto `$7B00` |
| `$7B00-$7F7F` | brano in esecuzione, scompattato |
| `$8000` | codice, variabili, record; fino a `code_end`, sotto `$9A00` |
| `$9A00`, `$B400` | all'avvio `boot.asm` (`expand_objects`, `raw_objects`, `title_screen`, `logo.bin`), poi i 2 tipi di navicella del livello espansi (6624 byte l'uno) |
| `$CE00` | `PTR_TAB`: puntatori alle immagini espanse |
| `$D000` | `POLAR_TAB`: raggio 42..83 x seno, 10,5 pagine (`$D000-$DA7F`) |
| `$DB00`, `$DD00` | posti della nave (`512` B), direzioni delle stelle (`256` B) |
| `$DE00` | strumenti AY (una pagina) |
| `$DF00` | brani compressi, `shots.asm`, `objects.asm` (`obj_spr2`), `presentation.asm` (`planets_lg.bin`); fino a `upper_end`, sotto `$F890` |
| `$F8FF` | stack, verso il basso |
| `$F9F9`, `$FA00-$FB00` | salto e tabella IM 2, scritti all'avvio |
| `$FB01` | `ay_unpack.asm` (`high_end`, sotto `$FC00`) |
| `$FC00-$FFFF` | `Y_LO`, `Y_HI`, `X_OFF`, `X_MASK` (allineate, in quest'ordine) |

Liberi al 25/12/2026: 193 byte nella contesa, 34 nel blocco `$8000`, 682 in alto (`upper_end`), 201 in `high_end` (piu' `$F900-$F9F8` inutilizzati). Il codice usato una sola volta all'avvio va in `boot.asm`, quello usato di rado in `cold.asm`.

## Regole da rispettare

- **Coordinate**: raggio e angolo in 8.8; 256 = giro intero, 0 = alto, senso orario; centro (128,96). `polar` (D = raggio, E = angolo -> B = x, C = y) conserva DE e accetta raggi fino a 166; usa mezza `POLAR_TAB` (`r = 42..83`, con raddoppio/shift sotto `42`), mediana ~224 T, 95% ~663 T oltre `84`.
- **Disegno**: il fondo e' nero. Le macro `PLACE` copiano l'immagine nuova e azzerano solo cio' che resta scoperto della vecchia. Ogni oggetto ha un record con `EN_OSIZE` / `EN_OCOL` / `EN_OY` (`$FF` = niente a schermo) e si toglie solo con `clear_old`; altrimenti restano residui. Punti, spari e arco elettrico (`beam_hist`): OR per accendere, AND per spegnere, con l'indirizzo salvato nel record.
- **Record**: `enemies` (16), `ship_rec`, `sats` (3), `asteroid`, `bar1`, `bar2` sono contigui, di 32 byte allineati a 32: dentro un record basta `inc l`.
- **Bordi**: le righe 192-255 di `Y_LO`/`Y_HI` puntano alla ROM, quindi scriverci non ha effetto. In orizzontale non c'e' ritaglio.
- **Scritte**: gli angoli in alto (y < 24, x < 32 o >= 224) sono riservati; punti e traiettorie d'ingresso li evitano (`check_entry` lo verifica).
- **Interrupt**: `ay_update` gira nell'interrupt; il codice chiamato da li' non deve toccare IX, IY, AF' e i registri ombra.
- **Collisioni**: con la nave si confrontano raggio (84) e angolo. Le navicelle con `EN_OVER` = 1 stanno entrando e volano sopra la nave: non la colpiscono.
- **Stati** (`EN_STATE`): morta, in volo, in partenza, a riposo (puntino 2x2 su due anelli), non ancora entrata.
- `ship_inv` deve seguire subito `ship_dead`: vengono letti insieme.

## Decisioni prese con l'autore

- 2 tipi di navicella per livello, scelti fra 8 grezzi ed espansi durante la transizione. Schermata titolo arcade all'avvio (`boot.asm`), rotta dei 6 pianeti (`NEPTUNE` 2 warp, poi `URANUS`, `SATURN`, `JUPITER`, `MARS`, `EARTH` 3 warp ciascuno) con sequenza di avvicinamento.
- Musica solo AY.
- Prima entra una squadriglia alla volta, dall'esterno verso il centro; poi ne volano 2. Le altre stanno a riposo.
- Al massimo 3 colpi del giocatore e 3 nemici. SPAZIO tenuto premuto ripete ogni 9 frame, a colpetti e' piu' veloce. Da lontano i colpi sono larghi 1 pixel.
- Le particelle vanno piu' piano quanto piu' l'esplosione e' lontana; quella della nave e' una pioggia che esce dallo schermo.

## Budget (misurato in emulazione, 69.888 T per frame)

| Voce | Tipico | Picco |
|---|---:|---:|
| Navicelle (circa 3.500 T l'una in volo) | 11.000-16.000 | 38.000 |
| Stelle e scintille | 5.900 | 15.300 |
| Nave | 2.100-2.500 | 3.800 |
| Spari | 800-3.700 | 15.300 |
| Satelliti e asteroide | 200 / 7.000 se presenti | 17.000 |
| Musica AY | 1.500 | 3.000 |
| Totale | 21.000-29.000 | 56.000 (99% dei frame) |

L'esplosione della nave con molte navicelle in volo supera i 60.000 T per una decina di frame, senza saltarne. Gli unici frame saltati sono al cambio di brano e al riavvio dopo il Game Over. Con tutte e 16 le navicelle in volo se ne perdono 19 su 1.535.

## Da fare

Punteggio; frequenza dei colpi nemici da tarare giocando; ascolto dell'audio e prova su una macchina vera; pose a 45 gradi disegnate a mano (facoltativo).
