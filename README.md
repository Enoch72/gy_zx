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

- **50 frames per second** target on a stock ZX Spectrum, with **no XOR** drawing (direct sprite copy and differential row/column erase)
- **Solar system journey** across 6 planets (**Neptune → Uranus → Saturn → Jupiter → Mars → Earth**) with **64×64 multicolor LZ77 planets** (80×64 Saturn) and an animated **planet flyby** with fading exhaust particles
- **8 enemy ship types** (2 active per level, expanded from 295 B raw silhouettes during the warp transition) with up to 16 enemies in 4 squadrons
- **8-frame animated satellites** (direct unrolled register-shift to VRAM, double-shot bonus), **indestructible asteroids**, and **electric barriers** with Cylon arc and proximity buzz SFX
- **Chance Stage** after each planet with progressive bonus counter and `PERFECT!` reward (16/16)
- **Title screen dual logo** (`GYZX` composed from `G`+`Y` + custom `ZX` patch, or full 160×24 `GYRUSS` via the `L` key)
- **Destination mini-planet** shown at screen center when 1 warp remains
- **AY-3-8912 soundtrack** (J. S. Bach's *Toccata in D minor*, BWV 565) with continuous playback across warps, fade-out on planet arrival, −6 dB music level, and dedicated SFX (shots, hits, explosions, clink, warp, level-up, planet fanfare, 1UP, barrier buzz)
- **Continuous HUD score refresh** (1 scanline/frame) and **1UP** extra life every 10,000 points
- **Optional starfield toggle** (`S` key) that skips background star processing completely while keeping explosion sparks active

| | |
|:---:|:---:|
| ![Planet arrival flyby at Neptune](docs/img/flyby.png) | ![Solar map route animation](docs/img/solar_map.png) |
| Planet arrival flyby | Solar map progression |
| ![In-game action](docs/img/action.png) | ![Title screen](docs/img/title.png) |
| In play | Title screen |

## How to play

1. Open `build/zx_gyryss.tap` in a ZX Spectrum emulator such as [Fuse](https://fuse-emulator.sourceforge.net/): the game starts automatically.
2. A **128K** (or AY-equipped 48K) model is recommended for music and sound effects; without an AY chip the game runs silently.
3. Press `SPACE` on the title screen to start.

### Controls

| Key | Action | On title screen |
|:---:|---|---|
| `Z` / `X` | Rotate clockwise / counter-clockwise | — |
| `M` | Fire (up to 3 shots in flight; faster when tapped) | — |
| `S` | Toggle background starfield on / off | — |
| `L` | — | Switch logo (`GYZX` ↔ `GYRUSS`) |
| `SPACE` | Restart after Game Over | Start game |
| `N` | Skip to next level | — |

## Building

You need `bash`, `python3` and [`pasmo`](https://pasmo.speccy.org/) on your `PATH`. On Windows, use Git Bash or WSL.

```bash
./build.sh
```

This runs `tools/gen_data.py` to generate raw sprites, ship poses, satellite frames, mini-planets, font, paths and lookup tables, assembles `build/zx_gyryss.tap` + `build/zx_gyryss.sym`, and checks every memory region against its hard limit.

For a worst-case stress test with all 16 enemies flying at once:

```bash
pasmo --equ STRESS=1 -I src --tapbas src/main.asm build/stress.tap build/stress.sym
```

## Project layout

```text
build.sh    build script and memory-map checker
src/        Z80 assembly sources (entry: main.asm), compressed assets and generated data
tools/      Python asset generators (sprites, ships, planets, font, paths, audio)
build/      compiled .tap binary and symbol table
docs/       technical notes and screenshots
```

See **[docs/TECHNICAL.md](docs/TECHNICAL.md)** for the full memory map, rendering engine, flyby trajectory math, audio driver and architecture notes.

## Music

The background music adapts J. S. Bach's *Toccata in D minor*, BWV 565 (public domain) to the AY-3-8912 chip, derived from `tools/bwv565.mid` and the converter from [GeomZX](https://github.com/Enoch72/geom_zx).

> [!NOTE]
> The exact origin of the MIDI files in `tools/` (`bwv565.mid`, `bumblebee.mid`, `rondo_alla_turca.mid`, `gyruss_arcade.mid`) is unknown. If you authored any of these transcriptions, please open an issue to be credited or have the file removed.

## Acknowledgements

GYZX is a hobby prototype inspired by Konami's *Gyruss* and built on techniques from [GeomZX](https://github.com/Enoch72/geom_zx). It is not affiliated with or endorsed by the owners of those trademarks.
