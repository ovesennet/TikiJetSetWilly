# TIKI JET SET WILLY

A port of **Jet Set Willy** (1984, Software Projects) from the ZX Spectrum to the **TIKI-100** computer, written in Z80 assembly and C using the z88dk toolchain.

![TIKI-100](https://upload.wikimedia.org/wikipedia/commons/thumb/6/6f/Tiki_100.jpg/320px-Tiki_100.jpg)

## Origin

Jet Set Willy was originally written by Matthew Smith and published by Software Projects in 1984 for the ZX Spectrum 48K. It is the sequel to Manic Miner and one of the most iconic platform games of the 8-bit era. Willy must collect all the items scattered across 60+ rooms in his mansion before Maria will let him go to bed.

The game engine in this port is based on the annotated disassembly by **Richard Dymond**, available at [skoolkit.ca](https://skoolkit.ca). The original Z80 assembly source is included as [jsw.asm](jsw.asm) for reference. All room data, sprites, guardian logic, and game mechanics are preserved from the original.

## Porting to the TIKI-100

The TIKI-100 is a Norwegian Z80-based CP/M computer (4 MHz) with significantly different hardware from the ZX Spectrum:

| Feature | ZX Spectrum | TIKI-100 |
|---|---|---|
| Display | 256×192, 1bpp + attributes | 256×256, 4bpp (16 colours) |
| VRAM | Linear at $4000 (6912 bytes) | Bank-switched at $0000 (32 KB) |
| Sound | 1-bit beeper via OUT 254 | AY-3-8912 PSG chip |
| Keyboard | Half-row matrix via IN | 12-column sequential scan |
| OS | None (bare metal) | CP/M 2.2 |

### Key porting decisions

- **Screen buffer**: The game writes to a ZX-compatible 1bpp linear buffer (`_scr_buf`, 6144 bytes) plus an attribute buffer (`_attr_buf`, 768 bytes). A blit routine converts this to the TIKI's 4bpp VRAM format each frame, using a hash-based dirty-region optimiser to skip unchanged rows.

- **Colour mapping**: ZX Spectrum INK/PAPER/BRIGHT attributes are mapped to a CGA-inspired 16-colour palette via a lookup table.

- **Sound**: The original beeper delays are converted to AY PSG tone periods (period = delay × 3). Channel A is used for in-game music, channel B for sound effects. Port writes use `out (n), a` instructions rather than `out (c), a` due to a bug in the Djupdal emulator.

- **Keyboard**: The TIKI-100 keyboard matrix is scanned column-by-column via port $00, mapping physical keys to the game's input bitmask.

- **Memory layout**: Code and BSS above $8000 live in `code_graphics` and `bss_graphics` sections, which are safe from VRAM bank-switching. Read-only data (room definitions, sprites, tunes) is in `rodata_compiler` below $8000.

## Building

### Prerequisites

- [z88dk](https://z88dk.org/) installed at `C:\z88dk` (or adjust `build.ps1`)
- PowerShell 5+ (Windows)

### Build

```powershell
.\build.ps1
```

This produces:
- `build/tikijsw.com` — CP/M executable
- `build/tikijsw.dsk` — 400K TIKI-100 disk image
- `build/tikijsw.map` — Linker map file

### Deploy and run

```powershell
.\deploy.ps1
```

Copies the built `.com` file onto a CP/M disk image and launches the Djupdal TIKI-100 emulator. The game starts automatically from the `MENY.TXT` autoexec.

To run manually in CP/M: `TIKIJSW`

## Controls

| Key | Action |
|---|---|
| A | Move left |
| D | Move right |
| Space | Jump |
| P | Pause |
| S | Toggle in-game music on/off |
| Q | Quit to title screen |
| O | Toggle god mode (invincibility) |
| Enter | Start game (from title screen) |

## Project structure

```
jsw.asm              Original ZX Spectrum disassembly (reference)
build.ps1            Build script (z88dk)
deploy.ps1           Deploy to emulator
src/
  asm/
    game.asm         Core game engine (ported from jsw.asm)
    blit.asm         Screen buffer → VRAM blit with dirty-region skip
    screen.asm       VRAM primitives (plot, hline, fill, vsync ISR)
    sprites.asm      Sprite rendering to screen buffer
    keyboard.asm     TIKI-100 keyboard matrix scanner
    sound.asm        AY-3-8912 PSG sound driver
    data.asm         Binary includes (room data, sprites, tunes)
  c/
    main.c           Entry point (init → game → shutdown)
    video.c          Graphics mode, palette, vsync setup
    input.c          C wrapper for keyboard scan
    defs.h           Shared declarations
  data/              Extracted game data (rooms, sprites, graphics)
```

## Credits

- **Jet Set Willy** © 1984 Software Projects Ltd, written by Matthew Smith
- **Disassembly** © 2012–2019 Richard Dymond ([skoolkit.ca](https://skoolkit.ca))
- **TIKI-100 emulator** by Asbjørn Djupdal
- **z88dk** — Z80 C compiler and assembler ([z88dk.org](https://z88dk.org))
- **TIKI-100 port** by Arctic Retro (Tommy Ovesen)

