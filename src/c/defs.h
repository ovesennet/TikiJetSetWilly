/* TIKI JET SET WILLY — defs.h
 * Hardware constants, ZX-to-TIKI colour mapping, and extern declarations.
 */

#ifndef DEFS_H
#define DEFS_H

#include <stdint.h>

/* ── TIKI-100 Screen: 256x256 mode 3 (16 colours, 4bpp) ──────── */
#define SCREEN_W        256
#define SCREEN_H        256
#define BYTES_PER_LINE  128     /* 256 pixels / 2 pixels per byte */
#define VRAM_SIZE       32768   /* 256 * 128 */

/* ── ZX Spectrum original resolution ──────────────────────────── */
#define ZX_SCREEN_W     256
#define ZX_SCREEN_H     192
#define ZX_CELLS_X      32      /* 256 / 8 */
#define ZX_CELLS_Y      24      /* 192 / 8 */
#define ZX_PIX_SIZE     6144    /* 32 * 192 bytes (1bpp) */
#define ZX_ATTR_SIZE    768     /* 32 * 24 bytes */

/* ── Intermediate screen buffer layout (linear, 1bpp) ─────────── */
/* Game logic writes here in ZX-compatible format, then blit_screen
 * converts to 4bpp TIKI VRAM.  Linear addressing: addr = y*32 + x/8 */
#define SCRBUF_BYTES_PER_LINE  32
#define SCRBUF_SIZE     6144    /* 32 * 192 */

/* ── Status bar area (bottom 64 lines of TIKI screen, y=192..255) */
#define STATUS_Y        192
#define STATUS_H        64

/* ── TIKI-100 palette indices (CGA-like) ─────────────────────── */
#define COL_BLACK       0
#define COL_BLUE        1
#define COL_GREEN       2
#define COL_CYAN        3
#define COL_RED         4
#define COL_MAGENTA     5
#define COL_ORANGE      6       /* brown/dark yellow */
#define COL_LTGREY      7
#define COL_DKGREY      8
#define COL_BRBLUE      9
#define COL_BRGREEN     10
#define COL_BRCYAN      11
#define COL_BRRED       12
#define COL_PINK        13
#define COL_YELLOW      14
#define COL_WHITE       15

/* ── ZX Spectrum colour indices ───────────────────────────────── */
#define ZX_BLACK        0
#define ZX_BLUE         1
#define ZX_RED          2
#define ZX_MAGENTA      3
#define ZX_GREEN        4
#define ZX_CYAN         5
#define ZX_YELLOW       6
#define ZX_WHITE        7

/* ── ZX → TIKI colour mapping table ──────────────────────────── *
 * Indexed by: (bright << 3) | zx_colour
 * Normal (bright=0): indices 0..7
 * Bright (bright=1): indices 8..15
 */
#define ZX_COL_TABLE_SIZE  16

/* Normal ZX colours → TIKI palette:
 *   ZX 0 Black   → TIKI 0  COL_BLACK
 *   ZX 1 Blue    → TIKI 1  COL_BLUE
 *   ZX 2 Red     → TIKI 4  COL_RED
 *   ZX 3 Magenta → TIKI 5  COL_MAGENTA
 *   ZX 4 Green   → TIKI 2  COL_GREEN
 *   ZX 5 Cyan    → TIKI 3  COL_CYAN
 *   ZX 6 Yellow  → TIKI 6  COL_ORANGE  (dark yellow)
 *   ZX 7 White   → TIKI 7  COL_LTGREY
 *
 * Bright ZX colours → TIKI palette:
 *   ZX 0 Black   → TIKI 0  COL_BLACK   (bright black = still black)
 *   ZX 1 Blue    → TIKI 9  COL_BRBLUE
 *   ZX 2 Red     → TIKI 12 COL_BRRED
 *   ZX 3 Magenta → TIKI 13 COL_PINK
 *   ZX 4 Green   → TIKI 10 COL_BRGREEN
 *   ZX 5 Cyan    → TIKI 11 COL_BRCYAN
 *   ZX 6 Yellow  → TIKI 14 COL_YELLOW
 *   ZX 7 White   → TIKI 15 COL_WHITE
 */

/* ── ZX Spectrum attribute byte layout ────────────────────────── *
 *  Bit 7:   Flash (ignored on TIKI)
 *  Bit 6:   Bright
 *  Bit 5-3: PAPER (background) colour 0-7
 *  Bit 2-0: INK (foreground) colour 0-7
 */
#define ZX_ATTR_INK_MASK    0x07
#define ZX_ATTR_PAPER_MASK  0x38
#define ZX_ATTR_PAPER_SHIFT 3
#define ZX_ATTR_BRIGHT_BIT  0x40
#define ZX_ATTR_FLASH_BIT   0x80

/* ── TIKI-100 hardware palette data (GRB byte format) ─────────── */
/* Palette loaded via gr_setpalette(16, tiki_palette)               */

/* ── Game constants ───────────────────────────────────────────── */
#define JSW_NUM_ROOMS   61
#define JSW_ROOM_SIZE   256     /* bytes per room definition */
#define JSW_START_LIVES 7
#define JSW_TOTAL_ITEMS 256

/* ── Input key bits (returned by kbd_scan) ────────────────────── */
#define KBIT_LEFT       0x01
#define KBIT_RIGHT      0x02
#define KBIT_JUMP       0x04
#define KBIT_QUIT       0x08
#define KBIT_PAUSE      0x10
#define KBIT_MUSIC      0x20
#define KBIT_ENTER      0x40
#define KBIT_ANY        0x80

/* ── Extern declarations: ASM routines ────────────────────────── */

/* screen.asm — TIKI VRAM primitives */
extern void vid_clear_asm(void);
extern void vsync_init_asm(void);
extern void vsync_shutdown_asm(void);
extern void wait_vsync_asm(void);
extern uint8_t frame_counter;

/* blit.asm — screen buffer → VRAM conversion */
extern void blit_screen(void);
extern void blit_init(void);

/* keyboard.asm — TIKI keyboard scanning */
extern uint8_t kbd_scan(void);

/* sound.asm — PSG sound */
extern void sound_init(void);
extern void sound_off(void);
extern void play_note(uint8_t channel, uint16_t period, uint8_t volume);

/* game.asm — main game engine (called from C, runs the game) */
extern void game_begin(void);

#endif /* DEFS_H */
