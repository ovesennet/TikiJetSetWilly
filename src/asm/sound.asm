; TIKI JET SET WILLY — sound.asm
; AY-3-8912 PSG driver for TIKI-100.
; Uses out (n),a instructions instead of out (c),a.

    SECTION code_graphics

    PUBLIC  _sound_init
    PUBLIC  _sound_off
    PUBLIC  _play_note
    PUBLIC  SND_PLAY_A
    PUBLIC  SND_PLAY_B
    PUBLIC  SND_SILENCE_A
    PUBLIC  SND_SILENCE_B
    PUBLIC  SND_FX_TICK
    PUBLIC  snd_fx_frames

    SECTION bss_compiler
snd_fx_frames:  defs 1

    SECTION code_graphics

; psg_write — A=register, E=data. Preserves A.
psg_write:
    out     ($16), a        ; select AY register
    push    af
    ld      a, e
    out     ($17), a        ; write data
    pop     af
    ret

_sound_init:
    ld      a, 7
    ld      e, $FC          ; mixer: tone A+B on, noise off
    call    psg_write
    ; fall through

_sound_off:
    ld      a, 8
    ld      e, 0
    call    psg_write
    inc     a               ; 9
    call    psg_write
    inc     a               ; 10
    call    psg_write
    xor     a
    ld      (snd_fx_frames), a
    ret

_play_note:
    ret

SND_PLAY_A:
    ld      c, 0
    ld      b, 10
    jr      snd_play

SND_PLAY_B:
    ld      c, 2
    ld      b, 12

snd_play:
    ld      l, a
    ld      h, 0
    ld      d, h
    ld      e, a
    add     hl, hl
    add     hl, de          ; TP = A * 3
    ld      a, c
    ld      e, l
    call    psg_write       ; tone fine (A preserved)
    inc     a
    ld      e, h
    call    psg_write       ; tone coarse (A preserved)
    ld      a, c
    srl     a
    add     a, 8            ; vol reg 8 or 9
    ld      e, b
    call    psg_write
    sub     9
    ret     nz              ; ch A done
    ld      a, 2
    ld      (snd_fx_frames), a
    ret

SND_SILENCE_A:
    ld      a, 8
    ld      e, 0
    jp      psg_write

SND_SILENCE_B:
    xor     a
    ld      (snd_fx_frames), a
    ld      a, 9
    ld      e, 0
    jp      psg_write

SND_FX_TICK:
    ld      a, (snd_fx_frames)
    or      a
    ret     z
    dec     a
    ld      (snd_fx_frames), a
    ret     nz
    ld      a, 9
    ld      e, 0
    jp      psg_write
