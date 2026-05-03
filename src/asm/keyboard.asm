; TIKI JET SET WILLY — keyboard.asm
; Direct keyboard matrix scanning via port $00.
; Copied from TikiArkanoid (proven working) with JSW keys added.
;
; TIKI-100 keyboard: 8 rows x 12 columns on port $00.
;   - Write to port $00 to reset scan to column 1
;   - Read port $00 returns one column per read (columns 1-12)
;   - Bit SET = key NOT pressed, bit CLEAR = key pressed
;
; Returns a bitmask in L (uint8_t):
;   Bit 0: LEFT   (A key)
;   Bit 1: RIGHT  (D key)
;   Bit 2: JUMP   (Space)
;   Bit 3: QUIT   (Q key)
;   Bit 4: PAUSE  (P key)
;   Bit 5: MUSIC  (S key)
;   Bit 6: ENTER
;   Bit 7: ANY    (any key pressed)
;
; Also updates _CHEAT toggle (O key, column 7 bit 2)

    SECTION code_driver

    PUBLIC  _kbd_scan

    EXTERN  _CHEAT

_kbd_scan:
    ld      e, 0            ; result bitmask
    ld      d, 0            ; anykey accumulator

    ; Reset scan to column 1
    out     ($00), a

    ; --- Column 1 ---
    in      a, ($00)
    ld      c, a
    ld      a, c
    cpl
    or      d
    ld      d, a
    bit     4, c            ; space: bit4, 0=pressed
    jr      nz, ks_no_spc
    set     2, e            ; KBIT_JUMP
ks_no_spc:

    ; --- Column 2 ---
    in      a, ($00)
    ld      c, a
    ld      a, c
    cpl
    or      d
    ld      d, a
    bit     3, c            ; 'a': bit 3
    jr      nz, ks_no_a
    set     0, e            ; KBIT_LEFT
ks_no_a:
    bit     6, c            ; 'q': bit 6
    jr      nz, ks_no_q
    set     3, e            ; KBIT_QUIT
ks_no_q:

    ; --- Column 3 ---
    in      a, ($00)
    ld      c, a
    ld      a, c
    cpl
    or      d
    ld      d, a
    bit     6, c            ; 'd': bit 6
    jr      nz, ks_no_d
    set     1, e            ; KBIT_RIGHT
ks_no_d:
    bit     2, c            ; 's': bit 2
    jr      nz, ks_no_s
    set     5, e            ; KBIT_MUSIC
ks_no_s:

    ; --- Column 4 (skip, accumulate any) ---
    in      a, ($00)
    cpl
    or      d
    ld      d, a

    ; --- Column 5 (skip, accumulate any) ---
    in      a, ($00)
    cpl
    or      d
    ld      d, a

    ; --- Column 6 ---
    in      a, ($00)
    ld      c, a
    ld      a, c
    cpl
    or      d
    ld      d, a

    bit     5, c            ; 'o': bit 5 (column 6)
    jr      nz, ks_no_o
    ; Toggle cheat on key-down edge (only when O first pressed)
    ld      a, (ks_o_prev)
    or      a
    jr      nz, ks_o_held   ; already held → don't toggle again
    ld      a, (_CHEAT)
    xor     1
    ld      (_CHEAT), a
ks_o_held:
    ld      a, 1
    ld      (ks_o_prev), a
    jr      ks_after_o
ks_no_o:
    xor     a
    ld      (ks_o_prev), a
ks_after_o:

    ; --- Column 7 ---
    in      a, ($00)
    ld      c, a
    ld      a, c
    cpl
    or      d
    ld      d, a
    bit     1, c            ; 'p': bit 1
    jr      nz, ks_no_p
    set     4, e            ; KBIT_PAUSE
ks_no_p:

    ; --- Columns 8-10 (skip, accumulate any) ---
    in      a, ($00)
    cpl
    or      d
    ld      d, a

    in      a, ($00)
    cpl
    or      d
    ld      d, a

    in      a, ($00)
    cpl
    or      d
    ld      d, a

    ; --- Column 11 ---
    in      a, ($00)
    ld      c, a
    ld      a, c
    cpl
    or      d
    ld      d, a
    bit     6, c            ; Enter: bit 6
    jr      nz, ks_no_enter
    set     6, e            ; KBIT_ENTER
ks_no_enter:

    ; --- Column 12 (skip, accumulate any) ---
    in      a, ($00)
    cpl
    or      d
    ld      d, a

    ; Set ANY bit if any key pressed anywhere
    ld      a, d
    or      a
    jr      z, ks_no_any
    set     7, e            ; KBIT_ANY
ks_no_any:

    ld      l, e
    ret

    SECTION bss_compiler
ks_o_prev:  defs 1          ; edge detect for O key
