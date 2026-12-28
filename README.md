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

- **Smooth 50 fps gameplay** on a stock ZX Spectrum 48K / 128K
- **Solar system journey** across 6 planets (**Neptune → Uranus → Saturn → Jupiter → Mars → Earth**) with colorful planetary artwork, warp approach transition, animated **planet flyby** with fading exhaust trails, and a smooth **solar map route** animation
- **8 enemy ship types** (2 active per level) with up to 16 enemies in 4 squadrons, sweeping in from both outer space and the planet center with smooth curved trajectories
- **Rotating satellites** (multiple spawns per level, central satellite grants double-shot powerup), **indestructible asteroids**, and **electric barriers** with sweeping arcs, escalating as you reach Earth and staying at peak intensity beyond
- **Layered yellow/red explosions** and **destination mini-planet** visible at screen center on the final warp
- **Chance Stage** after each planet with progressive bonus counter and `PERFECT!` reward (16/16)
- **Live animated Game Over** screen with all on-screen action continuing behind the banner
- **Optional starfield toggle** (`S` key) for the bright blue background stars
- **Continuous HUD score display** and **1UP** extra life every 30,000 points

| | |
|:---:|:---:|
| ![Title screen](docs/img/title.png) | ![In-game action](docs/img/action.png) |
| Title screen | Gameplay |
| ![Planet arrival flyby at Neptune](docs/img/flyby.png) | ![Solar map route animation](docs/img/solar_map.png) |
| Planet arrival flyby | Solar map progression |

<p align="center">
  <img src="docs/img/planets.png" width="512" alt="All six planets: Neptune, Uranus, Saturn, Jupiter, Mars and Earth">
</p>

## Experimental `bicolour` release

An experimental [**`bicolour`** prerelease (`v1.1.0-bicolour`)](https://github.com/Enoch72/gy_zx/releases/tag/v1.1.0-bicolour) (branch [`bicolour`](https://github.com/Enoch72/gy_zx/tree/bicolour)) is available with **50 Hz alternating two-color 8×8 mini-planets** on the title screen, solar map route, and center planet during the final warp.

> **Note:** because it alternates two bitmaps/attributes every frame at 50 Hz, you need a **CRT monitor** or an emulator with **phosphor persistence / interlace blending** enabled to appreciate the effect (otherwise it will visibly flicker on sharp LCD panels).

<p align="center">
  <img src="docs/img/bicolour_planets.png" width="768" alt="Simulated 50 Hz interlaced bicolour 8x8 mini-planets">
</p>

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
