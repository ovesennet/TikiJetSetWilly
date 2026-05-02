/* TIKI JET SET WILLY — video.c
 * Video init/shutdown and C wrappers for ASM graphics routines.
 */

#include <arch/tiki100.h>
#include "defs.h"

/* Palette: CGA-like 16 colours (GRB byte format for TIKI-100) */
static const char palette[16] = {
    0x00, 0x03, 0x1C, 0x1F, 0xE0, 0xE3, 0xF0, 0xDB,
    0x49, 0x4B, 0x5C, 0x5F, 0xEC, 0xF3, 0xFC, 0xFF,
};

void vid_init(void)
{
    gr_defmod(3);                   /* 256x256, 16 colours */
    gr_setpalette(16, palette);
    vsync_init_asm();               /* Install frame counter ISR */
    vid_clear_asm();                /* Clear VRAM to black */
    blit_init();                    /* Pre-compute attribute LUT */
}

void vid_shutdown(void)
{
    vsync_shutdown_asm();           /* Restore original ISR */
    gr_defmod(1);                   /* Back to text mode */
}
