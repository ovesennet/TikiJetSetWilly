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
;   Bit 5: MUSIC  (M key)
;   Bit 6: ENTER
;   Bit 7: ANY    (any key pressed)

    SECTION code_driver

    PUBLIC  _kbd_scan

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
    bit     3, c            ; 'm': bit 3
    jr      nz, ks_no_m
    set     5, e            ; KBIT_MUSIC
ks_no_m:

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
