/* TIKI JET SET WILLY — input.c
 * Keyboard input: state tracking with edge detection.
 */

#include "defs.h"

static uint8_t s_cur;
static uint8_t s_prev;

void input_init(void)
{
    s_cur = 0;
    s_prev = 0;
}

void input_poll(void)
{
    s_prev = s_cur;
    s_cur = kbd_scan();
}

uint8_t input_held(uint8_t bit)
{
    return (s_cur & bit) ? 1 : 0;
}

uint8_t input_pressed(uint8_t bit)
{
    return ((s_cur & bit) && !(s_prev & bit)) ? 1 : 0;
}
