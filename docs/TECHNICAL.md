# GYZX — Technical Notes

This document describes the architecture, memory layout, graphics engine, planet flyby sequence, audio driver and build pipeline of **GYZX** (`zx_gyryss`), a Z80 assembly shooter for the ZX Spectrum 48K/128K (Pasmo syntax).

---

## 1. Memory Map

Every region is checked automatically at build time against its hard boundary (`code_end` and `upper_end` reflect the latest ZX0 build):

| Address | Size / End | Region | Contents |
|---|---:|---|---|
| `$5B60–$5BD0` | 112 B | Low RAM (copied at boot) | `pa_segs`, `pss_is_r`, `pa_stars_step`, `sma_active`, `pa_st_clip_sma` (48 B free before `$5C00`) |
| `$5C00–$5FC0` | 960 B | `OBJ_SPR` (ex-BASIC) | Pre-shifted asteroid (7/11/15) and barrier pod (7/7) sprites (64 B free before `$6000`) |
| `$6000–$7ACB` | 6,859 B | Contended RAM | `sprites_raw.bin` (2,360 B), `paths.asm` (444 B), `clip.asm` (166 B), `planets_sm.bin` (48 B), `pl64_0..4.lz` ZX0 (1,565 B), `gyzx.lz` ZX0 (264 B), `ov_flyby.lz` ZX0 (976 B, 8 B aligned), `ov_ui.lz` ZX0 (496 B, 8 B aligned), `chance_song.lz` (241 B), `cold.asm` (incl. `zx0_unpack`, `ay_vol_init`, `show_warp_banner`, `clear_warp_banner`, `objs_wait_init`, `ts_noay_msg`, `nce_rst_mus`, `points_init`, `game_over_screen`, `main_over_ui`, `chance_song_start`) — **53 B free** before `$7B00` |
| `$7B00–$7EFF` | 1,024 B | AY unpack buffer | `MUS_CHORDS` (`$7B00`), `MUS_LEAD` (`$7D00`) |
| `$7F00–$7FFF` | 256 B | `MUS_TAB` | Chord note lookup table |
| `$8000–$9A0F` | 6,671 B | Main code | `main.asm`, `expand.asm`, `enemies.asm`, `sprites.asm` (`rows3d` at `$9000`), `points.asm` (incl. ×2 unrolled `exp_pts_blit`), `ship.asm`, `system.asm`, `ay.asm` — **17 B free** before `$9A20` |
| `$9A20–$B400` | 6,624 B | `SLOT0` | At boot: `boot.asm` + `ov_ui.lz` overlay (`$A020`). Transitions: `ov_flyby.lz` overlay (`$9A20`). Runtime: expanded enemy type 0 |
| `$B400–$CDE0` | 6,624 B | `SLOT1` | Runtime: expanded enemy type 1 (ends exact at `PTR_TAB`) |
| `$CE00–$CFFF` | 512 B | `PTR_TAB` | Expanded enemy sprite pointers (low/high pages) |
| `$D000–$DA7F` | 2,688 B | `POLAR_TAB` | Half polar lookup table (`r = 42..83 × sin`) |
| `$DA80–$DAFE` | 126 B | Gap | `sat_fire`, `shot_emit_a`, `sh_chk_row11`, `hec_2`, `pa_stars_init`, `pss_exh_plot` — **2 B free** |
| `$DB00–$DCFF` | 512 B | `SHIP_TAB` | 128 ring positions: `(ptr, col \| (shift << 5), row)` |
| `$DD00–$DDFF` | 256 B | `STAR_DIR` | 64 initial radial star/spark velocity vectors |
| `$DE00–$DF00` | 256 B | `AY_TABLES` + Chance | Envelopes/notes (`$DE00–$DE80`) + `nl_chance_end` / `chance_end` (`$DEFD`, **3 B free**) |
| `$DF00–$F888` | 6,536 B | Upper fast RAM | `ay_songs.asm` (2 songs: `SONG_TOCCATA` + `SONG_CHANCE`, `ay_songs_end = $DF1E`), `toccata_nobass.lz` (238 B), `shots.asm` (inlined `plot_addr`), `objects.asm` (incl. `sats_raw.bin`, 210 B), `presentation.asm` (incl. `ship_sprites`, 510 B, `ship_buf`, 45 B, `pl64_5.lz`, 474 B, `font.bin`, 287 B, `sh_addr_row11`, `sa_spring`, `dsh_pose`), `ay_fade.asm` (incl. `ay_chk_ch_perc` + `ch_drum`) — **8 B free** before `$F890` |
| `$F890–$F8FF` | 112 B | Stack | Z80 hardware stack growing downward from `$F8FF` |
| `$F900–$F9F3` | 243 B | Work RAM + Buzz | Runtime variables + barrier buzz SFX (`abe_vol`) — **6 B free** before `$F9F9` |
| `$F9F9–$FB00` | 264 B | IM 2 | Interrupt vector jump and table |
| `$FB01–$FBFE` | 253 B | High RAM | `ay_unpack.asm` + extended AY SFX (`ay_level_ext`, `al_warp`, `al_fan`) — **2 B free** |
| `$FC00–$FFFF` | 1,024 B | Display LUTs | `Y_LO`, `Y_HI`, `X_OFF`, `X_MASK` (rows `192–255` map to ROM `$0000`, making vertical clipping a no-op) |

---

## 2. Graphics & Sprite Engine (No XOR)

The background is pure black and entities are redrawn continuously, so **no XOR** is used:

- **Adaptive `OR/AND~` vs direct blit** (`src/sprites.asm`):
  - For **`7×7` and `11×11` enemies** when `r < 28` (crowded inner zone): pixel-exact `OR`/`AND~` (`ob_go_or` / `ob_go_and`, `OB_BYTE_OR` 27 T fixed, `OB_BYTE_AND` 31 T fixed) prevents erasing overlapping neighbor sprites; `or_place` caches same-cell flag and guards `col < 30` to prevent row-wrap attribute artifacts.
  - For **`7×7` and `11×11` enemies** when `r >= 28` (well separated): fast direct write (`ob_go_ldi` using `OB_BYTE_LD`: `ld a,(de)` / `inc de` / `ld (hl),a`, 20 T/byte without `push/pop bc/de`), clearing via `clear_rows2` / `clear_rows` (tracked by bit 7 of `EN_OFLIP`).
  - For **`15×15` enemies**: direct `ldi` (`rows3d`/`rows3u`/`rows2d`/`rows2u` aligned at `$9000`).
- **Resting formation dots** (`src/enemies.asm`, `src/sprites.asm`): `move_dot` and `erase_dot` operate at **1-pixel resolution** (no `res 0, b / res 0, c`) at **25 Hz** (`and 1`), with a vertical `y & 7 == 7` guard preventing spill into the cell below.
- **Enemies** (`src/expand.asm`, `src/enemies.asm`): 8 raw types (`295 B` each: 5 poses 0°–90° × sizes 7, 11, 15). During each level warp, 2 types are expanded into `SLOT0`/`SLOT1` (`6,624 B` each, 1 pose/frame) for zero-shift rendering during gameplay. Center/outer entry mixes depend on remaining warps (`warp 3`: 100% outer, `warp 2`: 50/50, `warp 1`: 75% center via `attack_list`, random `EN_OVER = 0` escalating to 100% on Earth `planet = 5`), `SPAWN_GAP = 12`.
- **Player Ship** (`src/ship.asm`, `src/presentation.asm`): `tools/gen_data.py` stores only the **17 unique rotated raw poses** (`17 × 30 B = 510 B`) in `ship_dedup.bin`, placed in **upper fast RAM**. `dsh_shift` shifts into a **45 B cache (`ship_buf`)** only when `ship_pos` changes. `dsh_attr` refreshes `$47` bright white every frame (unrolled `rept 3`) so the ship always keeps priority over nearby enemies. `dsh_blit` has a fast-path for `pl_flip == 0 && c < 177`.
- **Satellites** (`src/objects.asm`): 7 raw 15×15 frames (`7 × 30 B = 210 B`) in `sats_raw.bin`: frames `0..3` are 3D outer orbs (`+30°`), frames `4..6` are a hollow spiky core (`-30°`, driven by `sat_phase`). Displayed in **25 Hz interlaced `E-I-E` ↔ `I-E-I`** mode (outer-only in final 2 s). Multiple spawns per level (`SAT_WAIT = 96`, `SAT_MIN = 36`); powerup is granted only by the center satellite when `double == 0`. After 10 s (`sat_exit = 1`), satellites exit smoothly (`EN_RESTR += 1` every 2 frames = `+25 px/s`, `EN_RESTA += 1` every 2 ticks) while keeping animation and orbit active (`sa_osc`). `hit_ship` preserves `sat_state`/`sat_timer`.
- **Explosions** (`src/points.asm`): 2-layer sparse coordinate explosions (`src/exp_raw.bin` = `48 B`, 6 `(dy<<4|dx)` pixels × 8 layers), drawn pixel-exact with `OR`/`AND~` (`exp_pts_blit`: split `epb_dr`/`epb_er` loops, counter in `AF'`, unrolled ×2), alternating bright yellow (`$46`) and bright red (`$42`), exact `col`/`row` overlap rejection, `EXP_LIFE = 18` (`0.36 s`).
- **Single Title Logo**: `src/gyzx.lz` (`384 B` raw → `264 B` ZX0) stores the fused `GYZX` bitmap directly (dual `GYZX`/`GYRUSS` toggle removed to save fast RAM).

---

## 3. Coordinates & Polar Projection

- Positions are stored in **8.8 fixed-point polar coordinates** `(r, a)`, where `256` = full circle, `0` = top, clockwise, centered at `(128, 96)`.
- `polar` (`D = r, E = a → B = x, C = y`) uses half of `POLAR_TAB` (`r = 42..83`, doubling/shifting below `42`, ~224 T median).
- Shots, stars, sparks and the electric barrier arc use `OR` to plot and `AND` to erase with saved VRAM addresses.
- **Minimum center clearance** (`r > 8`): resting enemies `12..20`, paths `16..28`, satellites `20..32`, barriers `16`, asteroid spawn `12`, player shots despawn at `r = 9`, radial stars spawn at `16` half-pixel steps (`r = 8`, first drawn pixel `> 8`).
- Barrier beam collision covers `r = 76..105` (`ba_col_chk`, beam turns off at `r = 102` / `ba_move` at `106` so the arc midpoint `r × cos(33.75°)` reaches `SHIP_R = 84`). Beam redraw throttles to **25 Hz** when `sat_state != 0`. Object spawn timers scale randomly with planet index (`obj_wait`: `max(min, base - planet*12) + (random & 31)`); once Earth is completed (`after_earth = 1`), satellites, asteroids and barriers remain locked at maximum frequency (`SAT_MIN = 36`, `AST_MIN = 35`, `BAR_MIN = 40`).
- **Enemy path spacing** (`tools/gen_data.py` → `src/paths.asm`): all 4 `ENTRY` and 4 `ATTACK` curves are smooth spirals with no outer hairpin reversals (`>= 16.8 px` minimum separation at `r >= 65` with `SPAWN_GAP = 12`).
- The destination **8×8 mini-planet** (`planets_sm.bin`, 48 B) is drawn at center cell `(col 15, row 11)` (`$486F`) only when `warps_left == 1` and no banner is active.

---

## 4. ZX0 Compression, Runtime Overlays & Planet Flyby

- **ZX0 codec** (`tools/zx0.py` + `zx0_unpack` aliased as `lz77_unpack` in `src/cold.asm`): recompresses `pl64_0..4.lz`, `gyzx.lz`, `ov_flyby.lz` and `ov_ui.lz`, saving **~647 B** over tiny-LZ77.
- **Two runtime overlays in `SLOT0`**, built and verified iteratively by `tools/build_overlay.py` (padded to 8-byte multiples to guarantee fixed-point convergence):
  - `ov_flyby.asm` (`$9A20`, `1,221 → 976 B` ZX0): `warp_approach` (`r = 83 → 21`, no whoosh, gradual music fade, firing disabled while residual shots finish) and `planet_arrival`.
  - `ov_ui.asm` (`$A020`, `578 → 496 B` ZX0): `title_screen`, `solar_map_anim` (clears rows `18..20` via `clear_box`, smooth 1-pixel `rr (hl)` arrow scroll across row 19), `draw_solar_map` and UI strings. `game_over_screen` lives in `cold.asm` so `SLOT0` stays intact and all entities animate live behind `"GAME OVER"`.
- **Planet Arrival Flyby**: decompresses the planet (`pl64_0..5.lz`) using `enemies` (`$8800`) as scratch RAM, restores entities with `clear_entities`, masks top rows `0..1` at `attr = 0`, flies the 9-segment 8.8 curve (`pa_curve`, ~10.6 s), emits fading exhaust particles (`pa_exh_buf`), and keeps 32 vertical stars running (`pa_stars_step` in `$5B60`) through `solar_map_anim`.

---

## 5. Audio (AY-3-8912)

- Runs inside the 50 Hz **IM 2** interrupt (`isr` → `ay_update`); must not clobber `IX`, `IY`, `AF'` or shadow registers.
- Two LZ-compressed tracks (`ay_songs.asm`, `ay_unpack.asm`):
  - **Song `0`**: `toccata_nobass.lz` (238 B, 512 steps, `tempo_inc = 7`, `ay_att = 3`).
  - **Song `1` (Chance Stage)**: `chance_song.lz` (241 B, 256 steps, `tempo_inc = 10`, `ay_att = 4`), converted from the authentic *Gyruss* NES/FDS Bonus Stage MIDI (`tools/gen_chance_song.py`), with octave-below lead doubling (`cp 1`) and original Track 12 drum pattern (`K . H K S . K K`) in `ay_fade.asm` (`ay_chk_ch_perc`).
- **Boot probe & playback policy**: AY chip presence is probed before `title_screen` (displays `"AY RECOMMENDED"` in red `$42` at col 9, row 19 if absent). `ay_vol_init` initializes `ay_att+1 = 15` (muted); `ay_fade_in` jumps immediately to **`ay_att = 3`** (no fade-in ramp) at combat start (`chance_mode == 0`), `chance_song_start` launches song `1` after `solar_map_anim`, `nce_rst_mus` reloads song `0` at **step `174`** (`173`, `music_sub = 49`) after the Chance Stage, and `warp_approach` / Game Over fade out to silence. Whoosh SFX plays on all warps including Warp 3. SFX bypass `ay_att`.

---

## 6. HUD & Starfield

- **`update_hud_row`** runs inside `show_fps` across gameplay, warp, level-clear pause and Chance Stage (skipped on title screen and `planet_arrival`), redrawing 1 scanline (`0..6`) of the 6-digit score every frame and keeping score cells `$585A..$585F` always bright yellow (`$46`).
- **Starfield (`src/points.asm`)**: bright blue (`$41`), **10 stars (`STARS_N = 10`) updated in 2 phases (5 stars/frame, 25 Hz per star)** with same-cell fast-path (skips `ue_attr_white`/`up_emp`/`$41`), inlined `plot_addr`, unrolled 8-scanline empty-cell check, and `cp 176` clip protecting score cols `26..31`.
- **Starfield toggle (`S`)**: erases all background stars immediately (`erase_all_stars`) and skips them at the top of `update_points` while keeping explosion sparks active.

---

## 7. Performance Snapshot (50 Hz = 69,888 T/frame)

Measured with the headless Z80 emulator (`bot_dot_px`, 2,000 frames, `AY=1`, `INV=1`):

| Metric | Value |
|---|---|
| Target / actual frame rate | **50 fps** (`0.997` loops/frame; `in volo 8`: **`1.000`** over 76 frames) |
| **Skipped frames** | **`22`** (only during simultaneous barrier + satellites + enemy peaks) |
| `CARICO` median / 95% / max | **40,760 T / 69,888 T / 69,888 T** |
| Free CPU median / min | **47% / 0%** |
| `draw_ship` median / 95% | **2,198 T / 7,630 T** |
| `draw_sprite` mean (`7` / `11` / `15`) | **2,857 T** (`2,485 T` / `3,439 T` / `2,642 T`) |
| `update_enemies` median / 95% | **11,699 T / 28,331 T** |
| `update_objects` median / 95% | **487 T / 27,974 T** |
| `update_points` median / 95% | **8,470 T / 16,018 T** |
| `update_shots` median / 95% | **3,357 T / 9,656 T** |
| `ay_update` median / 95% | **1,318 T / 2,246 T** |
| Corrupted text bytes | **`0`** |
