# GYZX — Technical Notes

This document describes the architecture, memory layout, graphics engine, planet flyby sequence, audio driver and build pipeline of **GYZX** (`zx_gyryss`), a Z80 assembly shooter for the ZX Spectrum 48K/128K (Pasmo syntax).

---

## 1. Memory Map

Every region is checked automatically at build time against its hard boundary:

| Address | Size / End | Region | Contents |
|---|---:|---|---|
| `$5B60–$5BD0` | 112 B | Low RAM (copied at boot) | `pa_segs`, `pss_is_r`, `pa_stars_step`, `sma_active`, `pa_st_clip_sma` (48 B free before `$5C00`) |
| `$5C00–$5FC0` | 960 B | `OBJ_SPR` (ex-BASIC) | Pre-shifted asteroid (7/11/15) and barrier pod (7/7) sprites (64 B free before `$6000`) |
| `$6000–$7AF2` | 6,898 B | Contended RAM | `sprites_raw.bin` (2,360 B), `paths.asm` (444 B), `clip.asm` (166 B), `planets_sm.bin` (48 B), `pl64_0..4.lz` (2,116 B), `cold.asm` (incl. `planet_arrival`, `logo_160.lz`, `ay_vol_init`) — **14 B free** before `$7B00` |
| `$7B00–$7EFF` | 1,024 B | AY unpack buffer | `MUS_CHORDS` (`$7B00`), `MUS_LEAD` (`$7D00`) |
| `$7F00–$7FFF` | 256 B | `MUS_TAB` | Chord note lookup table |
| `$8000–$99F6` | 6,646 B | Main code | `main.asm`, `expand.asm`, `enemies.asm`, `sprites.asm`, `points.asm`, `ship.asm`, `system.asm`, `ay.asm` — **10 B free** before `$9A00` |
| `$9A00–$B3E0` | 6,624 B | `SLOT0` | At boot: `boot.asm` (`expand_objects`, `objects.bin`, `$5B60` payload). Runtime: expanded enemy type 0 |
| `$B400–$CDE0` | 6,624 B | `SLOT1` | Runtime: expanded enemy type 1 |
| `$CE00–$CFFF` | 512 B | `PTR_TAB` | Expanded enemy sprite pointers (low/high pages) |
| `$D000–$DA7F` | 2,688 B | `POLAR_TAB` | Half polar lookup table (`r = 42..83 × sin`) |
| `$DA80–$DAFE` | 126 B | Gap | `sat_fire`, `shot_emit_a`, `sh_chk_row11`, `hec_2`, `pa_stars_init`, `pss_exh_plot` — **2 B free** |
| `$DB00–$DCFF` | 512 B | `SHIP_TAB` | 128 ring positions: `(ptr, col \| (shift << 5), row)` |
| `$DD00–$DDFF` | 256 B | `STAR_DIR` | 64 initial radial star/spark velocity vectors |
| `$DE00–$DF00` | 256 B | `AY_TABLES` + Chance | Envelopes/notes (128 B) + `nl_chance_end` / `hec_3` (128 B) |
| `$DF00–$F88C` | 6,540 B | Upper fast RAM | `ay_songs.asm` + `toccata_nobass.lz`, `shots.asm`, `objects.asm` (incl. `sats_raw.bin`, 240 B), `presentation.asm` (incl. `ship_sprites`, 510 B, `ship_buf`, 45 B, `zx_patch.lz`, 178 B, `pl64_5.lz`, 474 B, `font.bin`, 287 B), `ay_fade.asm` — **4 B free** before `$F890` |
| `$F890–$F8FF` | 112 B | Stack | Z80 hardware stack growing downward from `$F8FF` |
| `$F900–$F9F8` | 248 B | Work RAM + Buzz | Runtime variables + barrier buzz SFX (`abe_vol`) — **1 B free** |
| `$F9F9–$FB00` | 264 B | IM 2 | Interrupt vector jump and table |
| `$FB01–$FBFE` | 253 B | High RAM | `ay_unpack.asm` + extended AY SFX (`ay_level_ext`, `al_warp`, `al_fan`) — **2 B free** |
| `$FC00–$FFFF` | 1,024 B | Display LUTs | `Y_LO`, `Y_HI`, `X_OFF`, `X_MASK` (rows `192–255` map to ROM `$0000`, making vertical clipping a no-op) |

---

## 2. Graphics & Sprite Engine (No XOR)

The background is pure black and entities are redrawn continuously, so **no XOR** is used:

- **`PLACE` macro** (`src/sprites.asm`): copies the new sprite directly into VRAM (`ldi` blocks unrolled 8 rows at a time in `rows3d`/`rows3u`/`rows2d`/`rows2u`) and clears only the rows/columns of the previous bounding box (`EN_OSIZE`, `EN_OCOL`, `EN_OY`) that are no longer covered.
- **Enemies** (`src/expand.asm`, `src/enemies.asm`): 8 raw types (`295 B` each: 5 poses 0°–90° × sizes 7, 11, 15). During each level warp, 2 types are expanded into `SLOT0`/`SLOT1` (`6,624 B` each, 1 pose/frame) for zero-shift rendering during gameplay.
- **Player Ship** (`src/ship.asm`, `src/presentation.asm`): `tools/gen_data.py` stores only the **17 unique rotated raw poses** (`17 × 30 B = 510 B`) in `ship_dedup.bin`, placed in **upper fast RAM**. `dsh_shift` shifts into a **45 B cache (`ship_buf`)** using an **unrolled computed jump** (`dsh_to_buf`) only when `ship_pos` changes, then draws via the fast `place_big` path (`draw_ship` median **~2,249 T**).
- **Satellites** (`src/objects.asm`): 8 raw 15×15 rotated frames (`8 × 30 B = 240 B`, step 15°, symmetric 8×15° = 120° cycle) stored in `sats_raw.bin`. Cycle logic is a simple `inc a / and 7`. Drawing uses **`dsh_place` / `dsh_blit`** — **zero intermediate buffer**, unrolled register-shift directly to VRAM with per-row `y >= 192` clipping. Time-multiplexed 1/3 for the first 8 s, solid 3/3 in the final 2 s and exit.
- **Dual Title Logo**: `logo_160.lz` (`160×24`, 357 B in contended RAM) holds the full `GYRUSS` bitmap. Default `GYZX` mode unpacks `logo_160.lz`, copies `G`+`Y` (`col 8..14`, masking the last byte with `and $F0` to clip the leading pixels of `R`), and patches `zx_patch.lz` (`8×24 B`, 178 B LZ77) at `col 16..23`. Pressing `L` toggles between `GYZX` and `GYRUSS`.

---

## 3. Coordinates & Polar Projection

- Positions are stored in **8.8 fixed-point polar coordinates** `(r, a)`, where `256` = full circle, `0` = top, clockwise, centered at `(128, 96)`.
- `polar` (`D = r, E = a → B = x, C = y`) uses half of `POLAR_TAB` (`r = 42..83`, doubling/shifting below `42`, ~223 T median).
- Shots, stars, sparks and the electric barrier arc use `OR` to plot and `AND` to erase with saved VRAM addresses.
- **Minimum center clearance** (`r > 8`): resting enemies `12..20`, paths `16..28`, satellites `20..32`, barriers `16`, asteroid spawn `12`, player shots despawn at `r = 9`, radial stars spawn at `16` half-pixel steps (`r = 8`, first drawn pixel `> 8`).
- The destination **8×8 mini-planet** (`planets_sm.bin`, 48 B) is drawn at center cell `(col 15, row 11)` (`$486F`) only when `warps_left == 1` and no banner is active.

---

## 4. Planet Arrival Flyby & Solar Map

Implemented in `src/cold.asm` (`planet_arrival`) and `src/presentation.asm` (`solar_map_anim`):

- Decompresses the planet (`pl64_0..5.lz`, 64×64 multicolor or 80×64 Saturn) with `lz77_unpack` using `enemies` (`$8800`) as temporary scratch RAM, then restores entities with `clear_entities`.
- **Top margin mask**: rows `0..1` (`$5800–$583F`) are kept at **`attr = 0` (black)**. When `pa_ship_y < 16`, the ship draws via `dsh_place` (no attribute writes), preventing any white attribute flash as it slips behind the top margin.
- **Precalculated 8.8 curve (`pa_curve`)**: 9 segments at 50 Hz (~0.65 px/frame, 530 frames ≈ 10.6 s) matching the exact tangent angle of the quantized ship poses `96, 92, 88, 84, 80, 76, 72, 68, 64` (mirrored horizontally on odd planets).
- **Exhaust particles (`pa_exh_buf`)**: 8 slots, emitted every 5 frames at the tail offset derived from `(pa_vx88, pa_vy88) >> 5`, with random velocity dispersion and **low-frequency 8-frame duty-cycle fading** (`on_len = clamp((ttl >> 3) + (rand & 3) - 1, 0, 8)`), inheriting background attributes.
- **Continuous starfield**: 32 vertical stars (`pa_stars_step` in `$5B60`) with staggered twinkle; `pa_st_clip_sma` protects both the 64×64 planet (`y = 48..111, x = 88..167`) and the solar map row (`y = 144..167`) during `solar_map_anim`, while `pa_exh_step` lets remaining exhaust particles decay naturally.

---

## 5. Audio (AY-3-8912)

- Runs inside the 50 Hz **IM 2** interrupt (`isr` → `ay_update`); must not clobber `IX`, `IY`, `AF'` or shadow registers.
- Single LZ-compressed track: `toccata_nobass.lz` (238 B, 512 steps, `ay_unpack.asm`).
- **Attenuation & playback policy**: global music attenuation `ay_att` starts at **`2` (~−6 dB)** while SFX bypass `ay_att`. Playback starts at **step `174`**, continues seamlessly across all warps of the same planet, fades out on planet arrival, and resets to **step `174`** via `ay_vol_init` after `solar_map_anim` (silent during the Chance Stage).

---

## 6. HUD & Starfield Toggle

- **`update_hud_row`** runs inside `show_fps` across gameplay, warp, level-clear pause and Chance Stage (skipped on title screen and `planet_arrival`), redrawing 1 scanline (`0..6`) of the 6-digit score every frame so explosion sparks self-heal within 7 frames.
- **Starfield toggle (`S`)**: erases all 12 background stars immediately (`erase_all_stars`) and skips them at the top of `update_points` (`up_start_b`), saving **~4,500–5,000 T/frame** while keeping explosion sparks active.

---

## 7. Performance Snapshot (50 Hz = 69,888 T/frame)

Measured with the headless Z80 emulator (`AY=1`):

| Metric | Value |
|---|---|
| Target frame rate | **50 fps** |
| `draw_ship` median | **~2,249 T** |
| `draw_sprite` mean | **~2,269–2,319 T** |
| `update_objects` median / 95% | **~396–487 T / ~15,034 T** |
| `update_points` median (stars on) | **~6,600–8,800 T** |
| `ay_update` median | **~1,226–1,320 T** |
| Dirty pixels / corrupted text | **0 / 0** |
