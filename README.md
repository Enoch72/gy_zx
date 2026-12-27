# GYZX

**A Gyruss-style circular tube shooter for the ZX Spectrum 48K and 128K, written in Z80 assembly.**

![Platform](https://img.shields.io/badge/platform-ZX%20Spectrum%2048K%20%2F%20128K-black)
![Language](https://img.shields.io/badge/language-Z80%20assembly-red)
![Assembler](https://img.shields.io/badge/assembler-Pasmo-yellow)

<p align="center">
  <img src="docs/img/title.png" width="512" alt="GYZX title screen">
</p>

Two billion miles from Earth: fight your way from Neptune back home through Uranus, Saturn, Jupiter and Mars, orbiting the edge of the screen while enemy squadrons sweep in along curved polar trajectories.

<p align="center">
  <img src="docs/img/action.gif" width="512" alt="Gameplay with incoming enemy fleets, electric barrier and satellites">
</p>

## Features

- **50 frames per second** target on a stock ZX Spectrum, with **no XOR** drawing: adaptive pixel-exact `OR`/`AND~` (`r < 28`) for overlapping `7×7` and `11×11` enemies, fast direct blit when separated (`r >= 28`), and direct `ldi` for `15×15`
- **Solar system journey** across 6 planets (**Neptune → Uranus → Saturn → Jupiter → Mars → Earth**) with **64×64 multicolor ZX0-compressed planets** (80×64 Saturn), warp approach transition, animated **planet flyby** with fading exhaust particles, and a **1-pixel smooth scrolled solar map arrow**
- **8 enemy ship types** (2 active per level, expanded from 295 B raw silhouettes during the warp transition) with up to 16 enemies in 4 squadrons, smooth spiral trajectories (`>= 16.8 px` outer separation, `SPAWN_GAP = 12`), warp-dependent center/outer entry mixes, and **pixel-smooth 25 Hz resting formation dots**
- **7-frame counter-rotating satellites** (25 Hz interlaced outer orbs + hollow spiky core, frequent multiple spawns per level, powerup on center satellite only, animated/orbiting exit after 10 s), **indestructible asteroids**, and **electric barriers** with Cylon arc (full-width collision through `r = 84`, planet-scaled random timing locked at max frequency after Earth)
- **2-layer interlaced explosions** (pixel-exact `OR`/`AND~` yellow/red particles with exact 8×8 cell overlap rejection and ×2 unrolled blitter)
- **Chance Stage** after each planet with progressive bonus counter and `PERFECT!` reward (16/16)
- **Live animated Game Over** (erases player ship, yellow `GAME OVER` banner while all on-screen entities keep animating)
- **Single fused `GYZX` title logo** (ZX0-compressed) and **destination mini-planet** at screen center when 1 warp remains
- **ZX0 runtime overlays** (`ov_flyby`, `ov_ui`) unpacked on demand into `SLOT0`
- **Bright blue starfield** (10 stars, 5 updated/frame with same-cell fast-path, clipped around the score, optional `S` toggle)
- **Continuous HUD score refresh** (1 scanline/frame, always yellow) and **1UP** extra life every 30,000 points

| | |
|:---:|:---:|
| ![Title screen](docs/img/title.png) | ![In-game action](docs/img/action.png) |
| Title screen | Gameplay |
| ![Planet arrival flyby at Neptune](docs/img/flyby.png) | ![Solar map route animation](docs/img/solar_map.png) |
| Planet arrival flyby | Solar map progression |

## How to play

1. Open `build/zx_gyryss.tap` in a ZX Spectrum emulator such as [Fuse](https://fuse-emulator.sourceforge.net/): the game starts automatically.
2. Press `SPACE` on the title screen to start.

### Controls

| Key | Action | On title screen |
|:---:|---|---|
| `Z` / `X` | Rotate clockwise / counter-clockwise | — |
| `M` | Fire (up to 3 shots in flight; faster when tapped) | — |
| `S` | Toggle background starfield on / off | — |
| `SPACE` | Restart after Game Over | Start game |
| `N` | Skip to next level | — |

## Building

You need `bash`, `python3` and [`pasmo`](https://pasmo.speccy.org/) on your `PATH`. On Windows, use Git Bash or WSL.

```bash
./build.sh
```

This runs `tools/gen_data.py` to generate raw sprites, ship poses, satellite frames, mini-planets, font, paths and lookup tables, builds and ZX0-compresses the runtime overlays via `tools/build_overlay.py`, assembles `build/zx_gyryss.tap` + `build/zx_gyryss.sym`, and checks every memory region against its hard limit.

For a worst-case stress test with all 16 enemies flying at once:

```bash
pasmo --equ STRESS=1 -I src --tapbas src/main.asm build/stress.tap build/stress.sym
```

## Project layout

```text
build.sh    build script and memory-map checker
src/        Z80 assembly sources (entry: main.asm), ZX0-compressed assets, overlays and generated data
tools/      Python asset generators, ZX0 codec and overlay build pipeline
build/      compiled .tap binary, overlay artifacts and symbol table
docs/       technical notes and screenshots
```

See **[docs/TECHNICAL.md](docs/TECHNICAL.md)** for the full memory map, rendering engine, flyby trajectory math, audio driver and architecture notes.

## Acknowledgements

GYZX is a hobby prototype inspired by Konami's *Gyruss* and built on techniques from [GeomZX](https://github.com/Enoch72/geom_zx). It is not affiliated with or endorsed by the owners of those trademarks.
