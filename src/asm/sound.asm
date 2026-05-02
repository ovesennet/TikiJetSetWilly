; TIKI JET SET WILLY — sound.asm
; PSG sound stubs. Actual sound uses z88dk psg_* functions from C.
; These are minimal ASM stubs that the C code calls.

    SECTION code_graphics

    PUBLIC  _sound_init
    PUBLIC  _sound_off
    PUBLIC  _play_note

; Stubs — real implementation calls psg_* from C via sound wrappers
_sound_init:
    ret

_sound_off:
    ret

_play_note:
    ret
