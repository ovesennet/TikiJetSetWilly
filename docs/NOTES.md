# TIKI JET SET WILLY — Technical Notes

## Overview

Tiki Jet Set Willy is a port of **Jet Set Willy** (ZX Spectrum, 1984) to the
**TIKI-100** computer — a Norwegian Z80-based CP/M machine from the 1980s.
Written in Z80 assembly and C using the **z88dk** toolchain (sccz80 compiler).
Outputs a CP/M .COM executable and a raw 400K disk image for the Djupdal emulator.

The game engine is based on the annotated disassembly by Richard Dymond
([skoolkit.ca](https://skoolkit.ca)). All room data, sprites, guardian logic,
and game mechanics are preserved from the original. The original Z80 assembly
source is included as `jsw.asm` for reference.

NOTE: The game is not bug-free, but playable. You are welcome to contribute by fixing bugs.

## Target Hardware

- **CPU:** Z80 @ 4 MHz
- **RAM:** 64 KB (shared with VRAM when banked)
- **Display:** Mode 3 — 256×256 pixels, 16 colours
- **Sound:** AY-3-8912 PSG — 3 tone channels, accessed via ports $16/$17
- **VRAM:** 32 KB mapped at $0000–$7FFF when system register port $1C bit 3 is set
- **VRAM layout:** 128 bytes/scanline × 256 scanlines. 2 pixels per byte:
  low nibble (bits 3–0) = even pixel, high nibble (bits 7–4) = odd pixel
- **Byte address formula:** `y × 128 + x / 2`
- **Palette:** 8-bit GRB encoding — CGA-like 16-colour palette

## Toolchain

- **Compiler:** z88dk sccz80 (`zcc +cpm -subtype=tiki100_400k -compiler=sccz80`)
- **Target:** CP/M with TIKI-100 400K disk subtype (links `-ltiki100` library)
- **Startup:** `-startup=0` (minimal CRT)
- **Disk image:** `-Cz--container=raw` produces a raw .img renamed to .dsk
- **Build:** PowerShell script `build.ps1`, deploy via `deploy.ps1`

## Memory Architecture

Code is split between normal memory and **high memory** (above $8000):

- **C code and read-only data** live in normal sections (loaded at $0100+ by CP/M).
  Room definitions, sprites, and tunes are in `SECTION rodata_compiler` below $8000.
- **Assembly routines** live in `SECTION code_graphics` (above $8000) so they
  remain accessible when VRAM is banked into $0000–$7FFF.
- **Screen buffers** (`_scr_buf`, `_attr_buf`) live in `SECTION bss_graphics`
  (above $8000) so they are accessible during VRAM bank switches.
- **Game state variables** live in `SECTION bss_compiler` (normal memory).
- **Keyboard scanning** lives in `SECTION code_driver`.

The z88dk library provides `swapgfxbk` / `swapgfxbk1` to bank VRAM in and out.

## Porting Architecture

The ZX Spectrum and TIKI-100 have fundamentally different display hardware:

| Feature | ZX Spectrum | TIKI-100 |
|---------|-------------|----------|
| Display | 256×192, 1bpp + attributes | 256×256, 4bpp (16 colours) |
| VRAM | Linear at $4000 (6912 bytes) | Bank-switched at $0000 (32 KB) |
| Sound | 1-bit beeper via OUT 254 | AY-3-8912 PSG chip |
| Keyboard | Half-row matrix via IN | 12-column sequential scan via port $00 |
| OS | None (bare metal) | CP/M 2.2 |

The port uses an intermediate buffer strategy: the game engine writes to a
ZX-compatible 1bpp linear screen buffer (`_scr_buf`, 6144 bytes) plus an
attribute buffer (`_attr_buf`, 768 bytes), then a blit routine converts this
to TIKI 4bpp VRAM each frame.

## C ↔ Assembly Interface

C calls `game_begin()` which is the assembly entry point. The game engine is
entirely in assembly (`game.asm`). C handles only init/shutdown:
`vid_init()` → `sound_init()` → `input_init()` → `game_begin()` → `sound_off()` → `vid_shutdown()`.

Graphics primitives use a parameter block in `bss_graphics`: C writes `gfx_x1`,
`gfx_y1`, `gfx_colour`, etc., then calls the assembly routine.

## Source Structure

### C files (`src/c/`)

| File | Purpose |
|------|---------|
| `main.c` | Entry point (init → game → shutdown) |
| `video.c` | Graphics mode 3, CGA palette, vsync ISR setup |
| `input.c` | State tracking with edge detection for keyboard |
| `defs.h` | Screen geometry, palette indices, extern declarations |

### Assembly (`src/asm/`)

| File | Purpose |
|------|---------|
| `game.asm` | Core game engine — full port from jsw.asm (title screen, main loop, room drawing, Willy movement, guardians, items, ropes, conveyors, death, game over) |
| `blit.asm` | Screen buffer → VRAM blit with hash-skip dirty cell detection and attribute LUT |
| `screen.asm` | VRAM primitives (clear, plot, hline, fill_rect, vsync ISR) |
| `sprites.asm` | Sprite rendering to screen buffer (stub) |
| `keyboard.asm` | Direct keyboard matrix scanning via port $00 |
| `sound.asm` | AY-3-8912 PSG sound driver |
| `data.asm` | Binary includes for all game data |

### Data (`src/data/`)

| File | Size | Contents |
|------|------|----------|
| `rooms.bin` | 15616 | 61 rooms × 256 bytes (layout, tiles, names, connections) |
| `entitydefs.bin` | 1024 | 128 entity definitions × 8 bytes |
| `guardians.bin` | 5376 | Guardian graphic data |
| `willy.bin` | 256 | 8 Willy sprite frames × 32 bytes |
| `maria.bin` | 128 | 4 Maria sprite frames × 32 bytes |
| `toilet.bin` | 128 | 4 toilet sprite frames × 32 bytes |
| `itemtable1.bin` | 256 | Item room/state table |
| `itemtable2.bin` | 256 | Item position table |
| `ropeanim.bin` | 256 | Rope animation data |
| `lrmovement.bin` | 16 | Left-right movement lookup |
| `gametune.bin` | 64 | In-game music note sequence |

## Blit System (blit.asm)

The most performance-critical routine. Converts the ZX-format intermediate
buffers to TIKI 4bpp VRAM:

- **Attribute LUT:** 256-entry × 2-byte lookup table, built at init. Maps each
  ZX attribute byte directly to `{inkpair, pappair}` nibble-doubled colour bytes.
  Eliminates per-cell colour decode overhead.

- **Hash-skip dirty detection:** Each 8×8 cell gets a 1-byte hash (attribute XOR
  rotated with all 8 pixel rows). If the hash matches the previous frame, the
  cell is skipped — no VRAM write. Uses XOR-rotate to prevent false matches
  when cell content is rearranged (e.g. toilet animation).

- **Fast paths:** All-ink ($FF) and all-paper ($00) pixel rows write 4 identical
  bytes. Mixed rows use a branchless bit-decode: `RLC C / SBC A,A / AND diff / XOR pap`.

- **Split blit:** `_blit_game` blits only 16 game-area rows. The 8 status bar
  rows are skipped unless `_status_dirty` is set, saving ~104K T-states on
  most frames.

- **Single bank switch:** VRAM is banked in once for the entire blit, since both
  `_scr_buf` and `_attr_buf` are above $8000.

## Game Engine (game.asm)

Faithful port of the original JSW game loop. Each frame follows these steps:

1. **Keyboard scan** — read input, OR multiple scans for responsiveness
2. **Restore buffers** — copy pristine room tiles/attrs back to working buffers
   (semi-unrolled LDI, 32 bytes/iteration, ~15% faster than LDIR)
3. **Move guardians** — update positions and animation frames
4. **Move Willy** — walking, jumping, falling, rope swinging
5. **Check attributes** — collision with nasties, walls, floor, ramp, conveyor
6. **Draw guardians** — render to screen buffer
7. **Move conveyor** — animate conveyor belt tiles
8. **Draw items** — render uncollected items, check for collection
9. **Blit game area** — convert to VRAM (16 rows + conditional status)
10. **Music** — advance in-game tune on channel A (toggle with S key)
11. **Effect tick** — auto-silence expired sound effects
12. **Death check** — if AIRBORNE=255, trigger LOSELIFE
13. **Update time** — increment game clock, redraw status on wrap

### Room Structure (256 bytes each)

- **Bytes 0–127:** Room layout — 2-bit packed tile IDs (4 tiles per byte, 32×16 cells)
- **Bytes 128–159:** Room name (32 ASCII characters)
- **Bytes 160–213:** 6 tile definitions (background, floor, wall, nasty, ramp, conveyor)
  — each 1 attribute byte + 8 graphic bytes
- **Bytes 214–221:** Conveyor/ramp parameters (direction, location, length)
- **Bytes 225–232:** Item graphic (8 bytes)
- **Bytes 233–236:** Room connections (left, right, above, below)
- **Bytes 240–255:** Entity specifications (8 × 2 bytes)

## Sound (sound.asm)

Uses the AY-3-8912 PSG via ports $16 (register select) and $17 (data write).

**Critical constraint:** Must use `out ($16), a` / `out ($17), a` (opcode D3)
instead of `out (c), a` (ED-prefixed). The Djupdal emulator crashes on
ED-prefixed OUT instructions to AY ports.

### Channel Allocation

| Channel | Register | Usage |
|---------|----------|-------|
| **A** | R0/R1, R8 | In-game music (volume 10) |
| **B** | R2/R3, R9 | Sound effects (volume 12, auto-silence) |

### Sound Effects

| Effect | Tone Period | Duration | Description |
|--------|------------|----------|-------------|
| Jump | A × 3 | 2 frames | Brief tone burst, pitch from jump table |
| Fall | A × 3 | 2 frames | Descending tone as fall progresses |
| Item collect | 81 (A=27) | 2 frames | High chirp |
| Death | (9−B)×48 | 8 iterations | Descending pitch sequence, no vsync wait |

### Tone Conversion

Original ZX Spectrum beeper delays are converted to AY tone periods:
`period = delay × 3`. The `psg_write` helper preserves register A via
push/pop for chained writes.

### Music

The in-game tune is a 64-note sequence played on channel A. The note index
advances each frame, and pitch is adjusted by `28 − 4 × LIVES`. Music is
toggled on/off with the S key (edge-triggered via MUSICFLAGS).

## Keyboard (keyboard.asm)

Direct hardware scanning via port $00 — no BIOS, no buffering.

- **Matrix:** 8 rows × 12 columns, read sequentially per column
- **Protocol:** Write to port $00 to reset scan, then read 12 times for
  columns 1–12. Bit clear = key pressed, bit set = key released.
- **Output bitmask:** bit0=left(A), bit1=right(D), bit2=jump(Space),
  bit3=quit(Q), bit4=pause(P), bit5=music(S), bit6=enter, bit7=any
- **Edge detection:** O key (god mode toggle) uses a previous-state variable
  for single-press edge triggering inside the keyboard scanner itself
- **Any-key detection:** All column reads are CPL'd and OR'd into an
  accumulator; if non-zero, KBIT_ANY is set

## Performance Optimizations

- **Hash-skip blit** — only changed 8×8 cells are written to VRAM; unchanged
  cells are detected by a 1-byte XOR-rotate hash comparison
- **Split blit** — game area (16 rows) blitted every frame; status bar
  (8 rows) only blitted when `_status_dirty` flag is set
- **Semi-unrolled LDI** — 32× unrolled LDI loop for buffer copies
  (~18 T/byte vs LDIR's 21 T/byte, ~15% faster)
- **Attribute LUT** — 512-byte pre-computed lookup table eliminates
  per-cell colour calculation during blit
- **Single bank switch** — VRAM banked in once per blit (buffers above $8000)
- **Edge-triggered DRAW_GODMODE** — only updates status bar cells when cheat
  state actually changes
- **Fast pixel paths** — all-ink and all-paper rows write 4 identical bytes,
  skipping the bit-decode loop

## Game Screen Layout

- **Game area:** Rows 0–15 (128 pixel lines) — room tiles, guardians, Willy, items
- **Room name:** Row 17 (y=136) — white on black
- **Status line:** Row 19 (y=152) — "Items collected NNN Time HH:MMxm"
- **Lives display:** Row 20+ (y=168) — Willy sprites for remaining lives
- **God mode:** Row 20, cols 29–31 — "GOD" in bright red when cheat is active
- **Credits:** Rows 22–23 — drawn once to VRAM at game start, never overwritten

## Build & Deploy

```
.\build.ps1              # Build tikijsw.com + tikijsw.dsk
.\build.ps1 -Clean       # Clean first
.\deploy.ps1             # Build, copy to work.dsk, launch emulator
```

The deploy script uses a custom CP/M disk image writer in PowerShell — it
reads the base disk, finds free directory slots and blocks, writes the .COM
file data, and saves the modified image. No external CP/M disk tools needed.