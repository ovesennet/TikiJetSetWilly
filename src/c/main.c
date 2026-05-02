/* TIKI JET SET WILLY — main.c
 * Entry point: initialise hardware, run game, clean up.
 */

#include "defs.h"

/* C wrappers defined in video.c */
extern void vid_init(void);
extern void vid_shutdown(void);

/* C wrappers defined in input.c */
extern void input_init(void);

int main(void)
{
    vid_init();
    sound_init();
    input_init();

    /* Run the game (assembly entry point — handles title screen,
       code entry, game loop, game over, and returns on quit) */
    game_begin();

    sound_off();
    vid_shutdown();
    return 0;
}
