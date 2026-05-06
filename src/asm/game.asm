; TIKI JET SET WILLY — game.asm
; Core game engine ported from jsw.asm (ZX Spectrum original).
;
; Key changes from original:
;   - Linear screen buffer (_scr_buf: 192 rows × 32 bytes)
;     instead of ZX interleaved display file
;   - Attribute buffer _attr_buf replaces ZX attribute file
;   - _blit_screen replaces LDIR to display file
;   - TIKI keyboard replaces ZX IN/OUT
;   - Sound stubs replace ZX beeper OUT(254)
;   - All game logic preserved as faithfully as possible

    SECTION code_graphics

    PUBLIC  _game_begin

    ; blit.asm
    EXTERN  _blit_screen
    EXTERN  _scr_buf
    EXTERN  _attr_buf

    ; screen.asm
    EXTERN  _wait_vsync_asm
    EXTERN  _vid_clear_asm

    ; z88dk VRAM bank switching
    EXTERN  swapgfxbk
    EXTERN  swapgfxbk1

    ; keyboard.asm
    EXTERN  _kbd_scan

    ; sound.asm — AY PSG sound
    EXTERN  SND_PLAY_A
    EXTERN  SND_PLAY_B
    EXTERN  SND_SILENCE_A
    EXTERN  SND_SILENCE_B
    EXTERN  SND_FX_TICK
    EXTERN  _sound_off
    EXTERN  snd_fx_frames

    ; data.asm — read-only game data
    EXTERN  _rooms_data
    EXTERN  _entitydefs
    EXTERN  _guardians
    EXTERN  _willy_sprites
    EXTERN  _itemtable1
    EXTERN  _itemtable2
    EXTERN  _ropeanim
    EXTERN  _lrmovement
    EXTERN  _gametune
    EXTERN  _msg_status
    EXTERN  _attrslower
    EXTERN  _attrsupper
    EXTERN  _triangles
    EXTERN  _msgintro
    EXTERN  _blit_game
    EXTERN  _toilet_sprites
    EXTERN  _maria_sprites

; ============================================================
; GAME STATE VARIABLES
; Working copies of room data and Willy's state.
; These are in bss_compiler (low memory) since they
; must be accessible while VRAM is banked in.
; ============================================================
    SECTION bss_compiler

; -- Room working area (256 bytes copied from room definition) --
    PUBLIC _ROOMLAYOUT
    PUBLIC _ROOMNAME
    PUBLIC _BACKGROUND
    PUBLIC _FLOOR
    PUBLIC _WALL
    PUBLIC _NASTY
    PUBLIC _RAMP
    PUBLIC _CONVEYOR
    PUBLIC _CONVDIR
    PUBLIC _CONVLOC
    PUBLIC _CONVLEN
    PUBLIC _RAMPDIR
    PUBLIC _RAMPLOC
    PUBLIC _RAMPLEN
    PUBLIC _BORDER
    PUBLIC _ITEM
    PUBLIC _LEFT
    PUBLIC _RIGHT
    PUBLIC _ABOVE
    PUBLIC _BELOW
    PUBLIC _ENTITIES

_ROOMLAYOUT:    defs 128
_ROOMNAME:      defs 32
_BACKGROUND:    defs 9
_FLOOR:         defs 9
_WALL:          defs 9
_NASTY:         defs 9
_RAMP:          defs 9
_CONVEYOR:      defs 9
_CONVDIR:       defs 1
_CONVLOC:       defs 2
_CONVLEN:       defs 1
_RAMPDIR:       defs 1
_RAMPLOC:       defs 2
_RAMPLEN:       defs 1
_BORDER:        defs 1
_XROOM223:      defs 2
_ITEM:          defs 8
_LEFT:          defs 1
_RIGHT:         defs 1
_ABOVE:         defs 1
_BELOW:         defs 1
_XROOM237:      defs 3
_ENTITIES:      defs 16      ; 8 × 2 bytes

; -- Entity buffers (8 entities × 8 bytes + terminator) --
    PUBLIC _ENTITYBUF
_ENTITYBUF:     defs 65      ; 8*8 + 1 terminator

; -- Tile buffer: pristine room tiles (linear, 128 rows × 32 bytes) --
_tile_buf:      defs 4096

; -- Room attribute buffer: pristine attrs (16 rows × 32 cols) --
_room_attr:     defs 512

; -- Willy state --
    PUBLIC _ROOM
    PUBLIC _PIXEL_Y
    PUBLIC _DMFLAGS
    PUBLIC _AIRBORNE
    PUBLIC _FRAME
    PUBLIC _LOCATION
    PUBLIC _JUMPING
    PUBLIC _ROPE
    PUBLIC _LIVES
    PUBLIC _ITEMS
    PUBLIC _MODE
    PUBLIC _TICKS
    PUBLIC _INACTIVE
    PUBLIC _NOTEINDEX
    PUBLIC _MUSICFLAGS

_ROOM:          defs 1
_PIXEL_Y:       defs 1
_DMFLAGS:       defs 1
_AIRBORNE:      defs 1
_FRAME:         defs 1
_LOCATION:      defs 2
_JUMPING:       defs 1
_ROPE:          defs 1
_INITSTATE:     defs 7
_ITEMS:         defs 1
_MODE:          defs 1
_TICKS:         defs 1
_LIVES:         defs 1
_INACTIVE:      defs 1
_NOTEINDEX:     defs 1
_MUSICFLAGS:    defs 1
_FLASH:         defs 1
_TELEPORT:      defs 1

; -- Cheat flags --
    PUBLIC _CHEAT
_CHEAT:         defs 1       ; nonzero = god mode (no enemy collision kills)

; -- Mutable message strings --
_msg_items:     defs 3       ; "000"
_msg_curtime:   defs 6       ; " 7:00a"

; -- Keyboard state --
_KEYBITS:       defs 1       ; last keyboard scan result

; -- Status bar dirty flag (blit skips status rows when clean) --
    PUBLIC _status_dirty
_status_dirty:  defs 1

; -- Saved stack pointer for clean exit --
_saved_sp:      defs 2

; -- Local scratch --
_dr_cell_row:   defs 1
_dr_cell_col:   defs 1

; ============================================================
; CODE
; ============================================================
    SECTION code_graphics

; ============================================================
; game_begin — Entry point from C main().
; Sets up game state and enters the main loop.
; ============================================================
_game_begin:
    ; Save stack pointer for clean exit back to C
    ld      (_saved_sp), sp

    ; Silence any leftover sound from previous game
    call    _sound_off

    ; Draw credits text in VRAM below the game area (persists forever)
    call    DRAW_CREDITS

    ; Initialise game state
    ld      a, 33           ; Start in The Bathroom (room 33)
    ld      (_ROOM), a

    ld      a, 7            ; 7 lives
    ld      (_LIVES), a

    ld      a, 208          ; Willy's initial pixel y-coordinate (×2)
    ld      (_PIXEL_Y), a   ; Standing on bottom floor

    xor     a
    ld      (_DMFLAGS), a   ; Facing right, not moving
    ld      (_AIRBORNE), a  ; Not airborne
    ld      (_FRAME), a     ; Animation frame 0
    ld      (_JUMPING), a
    ld      (_ROPE), a
    ld      (_ITEMS), a
    ld      (_MODE), a
    ld      (_TICKS), a
    ld      (_INACTIVE), a
    ld      (_NOTEINDEX), a
    ld      (_MUSICFLAGS), a
    ld      (_FLASH), a
    ld      (_TELEPORT), a
    ld      (_CHEAT), a
    ld      (_status_dirty), a
    ld      (_dg_prev), a

    ; Initial LOCATION: attr buffer address for Willy at start
    ; PIXEL_Y=208 (×2), actual y=104, y_cell=104/8=13, x=15
    ; offset = 13*32 + 15 = 431
    ld      hl, _attr_buf
    ld      de, 431
    add     hl, de
    ld      (_LOCATION), hl

    ; Initialise items string
    ld      a, '0'
    ld      (_msg_items), a
    ld      (_msg_items+1), a
    ld      (_msg_items+2), a

    ; Copy initial time
    ld      hl, _msg_7am_local
    ld      de, _msg_curtime
    ld      bc, 6
    ldir

    ; Initialise item table - set collection flags
    ; In original, TITLESCREEN sets bit 6 of each used item
    ld      hl, _itemtable1 + 173
    ld      b, 83           ; items 173-255
gb_item_init:
    set     6, (hl)
    inc     hl
    djnz    gb_item_init

    ; Enter room
    jp      TITLESCREEN

_msg_7am_local:
    defm    " 7:00a"

; ============================================================
; TITLESCREEN — Display title screen (original JSW behaviour)
; Draws the triangle-UDG logo from attribute data, prints the
; scrolling message, checks for keypress.
; Ported from original routine at 34762 (screen prep at 34835+).
; ============================================================
TITLESCREEN:
    ; Drain any stale keypress (e.g. Enter from CP/M command line)
    call    _kbd_scan
    ld      a, l
    or      a
    jr      z, ts_keys_clear
ts_drain:
    call    _wait_vsync_asm
    call    _kbd_scan
    ld      a, l
    or      a
    jr      nz, ts_drain
ts_keys_clear:

    ; --- Prepare the screen ---
    ; Clear entire screen buffer (6144 bytes)
    ld      hl, _scr_buf
    ld      de, _scr_buf + 1
    ld      bc, 6143
    ld      (hl), 0
    ldir

    ; Copy ATTRSUPPER (512 bytes) to top 2/3 of attr buffer
    ld      hl, _attrsupper
    ld      de, _attr_buf
    ld      bc, 512
    ldir

    ; Copy ATTRSLOWER (256 bytes) to bottom 1/3 of attr buffer
    ld      hl, _attrslower
    ld      de, _attr_buf + 512
    ld      bc, 256
    ldir

    ; Set row 19 attributes to 70 (bright + yellow INK on black)
    ld      hl, _attr_buf + 19 * 32
    ld      de, _attr_buf + 19 * 32 + 1
    ld      bc, 31
    ld      (hl), 70
    ldir

    ; Print "+++++ Press ENTER to Start +++++" at row 19
    ; Row 19 in screen buffer = y=152, offset = 152*32 = 4864
    ld      ix, _msgintro
    ld      hl, _scr_buf + 152 * 32
    ld      c, 32
    call    print_msg_to_buf

    ; --- Draw triangle UDGs based on attribute values ---
    ; Scan top 2/3 of attributes (512 bytes, rows 0-15)
    ; For each non-zero attr (except 0, 9, 36, 45, 211),
    ; draw a triangle UDG at that position in scr_buf
    ld      de, 0           ; DE = attribute offset (0..511)

ts_scan_loop:
    push    de
    ld      hl, _attr_buf
    add     hl, de
    ld      a, (hl)         ; get attribute byte

    ; Skip values that don't get a triangle
    or      a
    jr      z, ts_scan_next ; 0 = skip
    cp      211
    jr      z, ts_scan_next ; 211 = skip (flash bit)
    cp      9
    jr      z, ts_scan_next ; 9 = skip
    cp      45
    jr      z, ts_scan_next ; 45 = skip
    cp      36
    jr      z, ts_scan_next ; 36 = skip

    ; Determine which triangle UDG to draw (0, 8, 16, or 24 offset)
    ld      c, 0            ; default UDG offset = 0
    cp      8
    jr      z, ts_draw_tri
    cp      41
    jr      z, ts_draw_tri
    cp      44
    jr      z, ts_tri_swap
    cp      5
    jr      z, ts_draw_tri
    ld      c, 16           ; UDG offset 16 for all others
    jr      ts_draw_tri

ts_tri_swap:
    ; Swap attr 44→37
    pop     de
    push    de
    ld      hl, _attr_buf
    add     hl, de
    ld      (hl), 37

ts_draw_tri:
    ; Select even/odd column variant
    pop     de
    push    de
    ld      a, e
    and     1               ; even/odd column
    rlca
    rlca
    rlca                    ; *8 → 0 or 8
    or      c               ; combine with UDG offset
    ld      c, a
    ld      b, 0
    ld      hl, _triangles
    add     hl, bc          ; HL = triangle UDG data pointer

    ; Compute screen buffer destination
    ; attr offset in DE; row = offset / 32, col = offset % 32
    ; screen dest = _scr_buf + row * 8 * 32 + col
    pop     de
    push    de
    ld      a, e
    and     31              ; column
    ld      c, a            ; save column
    ; row = DE / 32
    ld      a, d
    rrca
    rrca
    rrca                    ; A = high bits contribution
    ld      b, a
    and     $E0             ; keep top 3 bits of shifted value
    ld      b, a
    ld      a, e
    rlca
    rlca
    rlca
    and     $07             ; low 3 bits from E
    ; Actually: DE / 32. For 0..511, DE < 512 so D is 0 or 1
    ; Simple approach: shift DE right by 5
    ld      a, d            ; 0 or 1
    push    hl              ; save UDG pointer
    ld      h, d
    ld      l, e
    ; HL = attr offset (0..511)
    ; row = HL >> 5 = HL / 32 (0..15)
    ; We need dest = row * 256 + col = row * 8 * 32 + col
    ; = (offset AND $FFE0) * 8 + (offset AND 31)
    ld      a, l
    and     31
    ld      c, a            ; C = column
    ; (offset & $FFE0) = HL with low 5 bits cleared
    ld      a, l
    and     $E0             ; clear low 5 bits
    ld      l, a            ; HL = offset & $FFE0
    ; Now HL * 8: shift left 3 times
    add     hl, hl
    add     hl, hl
    add     hl, hl          ; HL = row * 256
    ld      b, 0
    add     hl, bc          ; + column
    ld      bc, _scr_buf
    add     hl, bc          ; HL = screen buffer destination

    pop     de              ; DE = UDG data pointer (was in HL)
    ; Draw 8 rows of UDG
    ld      b, 8
ts_draw_row:
    ld      a, (de)
    ld      (hl), a
    inc     de
    ; HL += 32 (next pixel row)
    ld      a, l
    add     a, 32
    ld      l, a
    jr      nc, ts_dr_nc
    inc     h
ts_dr_nc:
    djnz    ts_draw_row

ts_scan_next:
    pop     de
    inc     de
    ld      a, d
    cp      2               ; scanned 512 bytes? (D reaches 2)
    jp      nz, ts_scan_loop

    ; --- Blit the title screen ---
    call    _blit_screen

    ; --- Scroll message loop ---
    xor     a
    ld      (ts_msg_idx), a

ts_scroll_loop:
    ; Cycle INK/PAPER colours in top 2/3 of attr buffer
    call    ts_cycle_colours

    ; Set row 19 attributes to 79 (bright + white INK on blue PAPER)
    ld      hl, _attr_buf + 19 * 32
    ld      de, _attr_buf + 19 * 32 + 1
    ld      bc, 31
    ld      (hl), 79
    ldir

    ; Print 32 chars of scrolling message at row 19
    ld      a, (ts_msg_idx)
    ld      e, a
    ld      d, 0
    ld      ix, _msgintro
    add     ix, de
    ld      hl, _scr_buf + 152 * 32
    ld      c, 32
    call    print_msg_to_buf

    ; Check for keypress before slow blit
    call    _kbd_scan
    ld      a, l
    or      a
    jr      nz, ts_start_game

    ; Blit
    call    _blit_screen

    ; Check for keypress after blit
    call    _kbd_scan
    ld      a, l
    or      a
    jr      nz, ts_start_game

    ; Advance message index
    ld      a, (ts_msg_idx)
    inc     a
    cp      224             ; end of message?
    ld      (ts_msg_idx), a
    jr      nz, ts_scroll_loop

    ; Message finished — loop back to redraw title
    jp      TITLESCREEN

ts_start_game:
    ; Wait for key release
    call    _wait_vsync_asm
    call    _kbd_scan
    ld      a, l
    or      a
    jr      nz, ts_start_game
    jp      INITROOM

; --- Cycle INK/PAPER colours (simplified from original at 35563) ---
; Rotates the INK and PAPER fields of non-special attributes
; in the top 2/3 of the attribute buffer.
ts_cycle_colours:
    ld      hl, _attr_buf
    ld      de, 512
ts_cc_loop:
    ld      a, (hl)
    or      a
    jr      z, ts_cc_skip   ; skip zero attrs
    cp      211
    jr      z, ts_cc_skip   ; skip flash attrs
    ; Cycle INK: increment bits 0-2
    ld      b, a
    and     $F8             ; keep PAPER+BRIGHT+FLASH bits
    ld      c, a
    ld      a, b
    and     7               ; get INK
    inc     a
    and     7               ; wrap at 8
    or      c               ; combine
    ld      (hl), a
ts_cc_skip:
    inc     hl
    dec     de
    ld      a, d
    or      e
    jr      nz, ts_cc_loop
    ret

ts_msg_idx:
    defb    0

; ============================================================
; INITROOM — Load room data and draw room
; Copies 256 bytes of room definition into working area,
; initialises entity buffers, then draws the room.
; ============================================================
INITROOM:
    ; Compute source address: _rooms_data + ROOM * 256
    ld      a, (_ROOM)
    ld      h, a
    ld      l, 0            ; HL = ROOM * 256
    ld      de, _rooms_data
    add     hl, de          ; HL = &rooms_data[ROOM * 256]

    ; Copy 256 bytes into working area
    ld      de, _ROOMLAYOUT
    ld      bc, 256
    ldir

    ; Adjust CONVLOC: convert from ZX addr to our _room_attr offset
    ; Original stores absolute address relative to 24064
    ; We store address relative to _room_attr
    ld      hl, (_CONVLOC)
    ld      de, 24064
    or      a
    sbc     hl, de          ; HL = offset within attr buffer
    ld      de, _room_attr
    add     hl, de          ; HL = _room_attr + offset
    ld      (_CONVLOC), hl

    ; Adjust RAMPLOC similarly
    ld      hl, (_RAMPLOC)
    ld      de, 24064
    or      a
    sbc     hl, de
    ld      de, _room_attr
    add     hl, de
    ld      (_RAMPLOC), hl

    ; Initialise entity buffers from entity definitions
    ld      ix, _ENTITIES
    ld      de, _ENTITYBUF
    ld      a, 8            ; 8 entities max

ir_entity_loop:
    push    af
    ld      l, (ix+0)       ; entity spec byte 0 (entity def index)
    res     7, l
    ld      h, 0
    ; HL = entity index
    ; Entity def address = _entitydefs + index * 8
    add     hl, hl          ; *2
    add     hl, hl          ; *4
    add     hl, hl          ; *8
    ld      bc, _entitydefs
    add     hl, bc          ; HL = &entitydefs[index * 8]

    ; Copy first 2 bytes of entity definition
    ldi
    ldi
    ; Third byte = second byte of entity spec
    ld      a, (ix+1)
    ld      (de), a
    inc     de
    inc     hl              ; skip byte 2 of definition (will be replaced)
    ; Copy remaining 5 bytes of entity definition (bytes 3-7)
    ldi
    ldi
    ldi
    ldi
    ldi

    inc     ix              ; next entity spec (2 bytes)
    inc     ix

    pop     af
    dec     a
    jr      nz, ir_entity_loop

    ; Set terminator
    ld      a, 255
    ld      (de), a

    ; Save Willy's initial state for this room
    ld      hl, _PIXEL_Y
    ld      de, _INITSTATE
    ld      bc, 7
    ldir

    ; Draw the room
    call    DRAWROOM

    ; Clear status bar area (bottom 2048 bytes of _scr_buf = lines 128-191)
    ld      hl, _scr_buf + 4096
    ld      de, _scr_buf + 4097
    ld      bc, 2047
    ld      (hl), 0
    ldir

    ; Clear status bar attributes (rows 16-23)
    ld      hl, _attr_buf + 512
    ld      de, _attr_buf + 513
    ld      bc, 255
    ld      (hl), 0
    ldir

    ; --- Row 17: Room name (white on black) shifted down 10px ---
    ld      hl, _attr_buf + 17 * 32
    ld      de, _attr_buf + 17 * 32 + 1
    ld      bc, 31
    ld      (hl), $47       ; INK 7 (white), PAPER 0, BRIGHT 0
    ldir
    ld      ix, _ROOMNAME
    ld      hl, _scr_buf + 136 * 32
    ld      c, 32
    call    print_msg_to_buf

    ; --- Row 18: Build status line with live items/time ---
    call    UPDATE_STATUS_LINE

    ; --- Row 19 attributes: cycling colours ---
    ; "Items" in cyan, "collected" in green, NNN in yellow
    ; "Time" in cyan, clock in green/yellow
    ld      hl, _attr_buf + 19 * 32
    ld      b, 32
    ld      c, 0
ir_stat_attr:
    ld      a, c
    cp      16              ; first 16 chars: "Items collected "
    jr      nc, ir_sa_time
    ; Alternate: cyan/green/yellow for first part
    ld      a, c
    cp      5               ; "Items" = cyan
    jr      nc, ir_sa_coll
    ld      (hl), $45       ; bright cyan
    jr      ir_sa_next
ir_sa_coll:
    cp      6
    jr      c, ir_sa_next   ; space
    cp      16              ; "collected NNN" part
    jr      nc, ir_sa_time
    ld      (hl), $44       ; bright green
    jr      ir_sa_next
ir_sa_time:
    cp      20              ; "Time" portion (cols 20-23)
    jr      nc, ir_sa_clock
    ld      (hl), $45       ; bright cyan
    jr      ir_sa_next
ir_sa_clock:
    ld      (hl), $46       ; bright yellow
ir_sa_next:
    inc     hl
    inc     c
    djnz    ir_stat_attr

    ; --- Rows 20-21: Lives as Willy sprites ---
    call    DRAW_LIVES
    ; Force DRAW_GODMODE to trigger by invalidating edge state
    ld      a, $FF
    ld      (_dg_prev), a
    call    DRAW_GODMODE

    ; Full blit for room init (all 24 rows including status bar)
    call    _blit_screen

    ; Initialise rope status
    xor     a
    ld      (_ROPE), a

    ; Enter main loop
    jp      MAINLOOP

; ============================================================
; DRAWROOM — Draw room tiles to tile buffer + room attributes
; Fills _tile_buf (4096 bytes, linear) and _room_attr (512 bytes).
; ============================================================
DRAWROOM:
    call    ROOMATTRS       ; Fill _room_attr with attribute bytes

    ; Now draw tiles into _tile_buf
    ; Process all 512 cells (16 rows × 32 cols)
    ld      ix, _room_attr  ; attribute source
    xor     a
    ld      (_dr_cell_row), a

dr_outer:
    xor     a
    ld      (_dr_cell_col), a

dr_inner:
    ; Read attribute byte for this cell
    ld      a, (ix+0)
    inc     ix

    ; Find matching tile: search through BACKGROUND..CONVEYOR
    ; attributes (byte 0 of each 9-byte tile def, at offsets 0,9,18,27,36,45)
    ld      hl, _BACKGROUND
    ld      bc, 54          ; 6 tiles × 9 bytes
    cpir                    ; find attr byte match
    ; HL now points to byte AFTER the matching attr byte
    ; = first graphic byte of the matched tile
    ; (if CPIR found it; if not, HL is past the end, which is a bug
    ;  in the original too)

    ; Compute destination in _tile_buf
    ; dest = _tile_buf + cell_row * 256 + cell_col
    ld      a, (_dr_cell_row)
    ld      d, a
    ld      a, (_dr_cell_col)
    ld      e, a
    ; Save graphic pointer
    push    hl
    ; HL = _tile_buf + D*256 + E
    ex      de, hl          ; HL = (cell_row, cell_col) — but H=row, L=col
    ld      de, _tile_buf
    add     hl, de          ; HL = _tile_buf + cell_row*256 + cell_col
    ex      de, hl          ; DE = destination
    pop     hl              ; HL = graphic source

    ; Copy 8 graphic bytes, stride 32 between pixel rows
    ld      b, 8
dr_copy_tile:
    ld      a, (hl)
    ld      (de), a
    inc     hl              ; next graphic byte
    ; Advance DE by 32 (next pixel row in linear buffer)
    ld      a, e
    add     a, 32
    ld      e, a
    jr      nc, dr_copy_nc
    inc     d
dr_copy_nc:
    djnz    dr_copy_tile

    ; Next column
    ld      a, (_dr_cell_col)
    inc     a
    ld      (_dr_cell_col), a
    cp      32
    jp      nz, dr_inner

    ; Next row
    ld      a, (_dr_cell_row)
    inc     a
    ld      (_dr_cell_row), a
    cp      16
    jp      nz, dr_outer

    ret

; ============================================================
; ROOMATTRS — Fill room attribute buffer from room layout
; Reads 128 bytes of ROOMLAYOUT (2-bit packed, 4 tiles per byte)
; and writes 512 attribute bytes to _room_attr.
; Then applies conveyor and ramp overlays.
; ============================================================
ROOMATTRS:
    ld      hl, _ROOMLAYOUT
    ld      ix, _room_attr

ra_loop:
    ; Each byte encodes 4 tiles (bits 7-6, 5-4, 3-2, 1-0)
    ld      a, (hl)
    rlca                    ; bits 6-7 → bits 0-1
    rlca
    call    ROOMATTR        ; tile 0 (bits 7-6)

    ld      a, (hl)
    rrca                    ; bits 4-5 → bits 0-1
    rrca
    rrca
    rrca
    call    ROOMATTR        ; tile 1 (bits 5-4)

    ld      a, (hl)
    rrca                    ; bits 2-3 → bits 0-1
    rrca
    call    ROOMATTR        ; tile 2 (bits 3-2)

    ld      a, (hl)         ; bits 0-1 already in place
    call    ROOMATTR        ; tile 3 (bits 1-0)

    inc     hl
    ; Check if done: processed 128 bytes?
    ; HL started at _ROOMLAYOUT, ends at _ROOMLAYOUT + 128 = _ROOMNAME
    push    de
    ld      de, _ROOMNAME
    or      a
    sbc     hl, de
    add     hl, de          ; restore HL without affecting flags
    pop     de
    jr      nz, ra_loop

    ; Apply conveyor overlay
    ld      a, (_CONVLEN)
    or      a
    jr      z, ra_no_conv
    ld      hl, (_CONVLOC)  ; address within _room_attr
    ld      b, a
    ld      a, (_CONVEYOR)  ; conveyor attribute byte
ra_conv:
    ld      (hl), a
    inc     hl
    djnz    ra_conv
ra_no_conv:

    ; Apply ramp overlay
    ld      a, (_RAMPLEN)
    or      a
    ret     z
    ld      hl, (_RAMPLOC)  ; address within _room_attr
    ld      a, (_RAMPDIR)
    and     1
    rlca                    ; A = 0 or 2
    add     a, 223          ; A = 223 or 225
    ld      e, a            ; DE = -33 (up-left) or -31 (up-right)
    ld      d, 255
    ld      a, (_RAMPLEN)
    ld      b, a
    ld      a, (_RAMP)      ; ramp attribute byte
ra_ramp:
    ld      (hl), a
    add     hl, de
    djnz    ra_ramp
    ret

; ============================================================
; ROOMATTR — Write one tile attribute to _room_attr
; A = tile type (bits 0-1): 0=background, 1=floor, 2=wall, 3=nasty
; IX = destination pointer (incremented)
; ============================================================
ROOMATTR:
    and     3
    ld      c, a            ; save type
    rlca                    ; *2
    rlca                    ; *4
    rlca                    ; *8
    add     a, c            ; *9
    ; A = type * 9 = offset to tile definition
    ld      e, a
    ld      d, 0
    push    hl              ; save room layout pointer
    ld      hl, _BACKGROUND
    add     hl, de          ; HL = &tile_def[type]
    ld      a, (hl)         ; attribute byte
    ld      (ix+0), a       ; store in room attr buffer
    inc     ix
    pop     hl
    ret

; ============================================================
; MAINLOOP — Main game loop
; Follows the original JSW loop order faithfully.
; ============================================================
MAINLOOP:
    ; --- Step 0: Read keyboard first ---
    call    _kbd_scan
    ld      a, l
    ld      (_KEYBITS), a
    bit     3, a            ; KBIT_QUIT
    jp      nz, ml_quit

    ; --- Step 1: Restore pristine tiles to working buffer ---
    ; Copy _room_attr → _attr_buf (room area, 512 bytes)
    ld      hl, _room_attr
    ld      de, _attr_buf
    ld      a, 16           ; 16 × 32 = 512 bytes
    call    fast_copy_32

    ; Copy _tile_buf → _scr_buf (game area, 4096 bytes)
    ld      hl, _tile_buf
    ld      de, _scr_buf
    ld      a, 128          ; 128 × 32 = 4096 bytes
    call    fast_copy_32

    ; Re-scan keyboard after slow copies — OR into KEYBITS
    call    _kbd_scan
    ld      a, (_KEYBITS)
    or      l
    ld      (_KEYBITS), a

    ; --- Step 2: Move guardians ---
    call    MOVETHINGS

    ; --- Step 3: Move Willy (skip if head down toilet) ---
    ld      a, (_MODE)
    cp      3
    call    nz, MOVEWILLY1

    ; Check if Willy went above screen
    ld      a, (_PIXEL_Y)
    cp      225
    call    nc, ROOMABOVE

    ; --- Step 4: Check Willy's attributes + draw Willy (skip if head down toilet) ---
    ld      a, (_MODE)
    cp      3
    call    nz, WILLYATTRS

    ; --- Step 4b: Check if Willy reached the toilet ---
    ld      a, (_MODE)
    cp      2
    call    z, CHKTOILET

    ; --- Step 4c: Special rooms (Master Bedroom / Bathroom) ---
    call    BEDANDBATH

    ; --- Step 5: Draw guardians ---
    call    DRAWTHINGS

    ; --- Step 6: Move conveyor ---
    call    MVCONVEYOR

    ; --- Step 7: Draw items + collect ---
    call    DRAWITEMS

    ; --- Step 7b: Update god mode indicator ---
    call    DRAW_GODMODE

    ; --- Step 8: Blit game area only (16 rows, faster) ---
    call    _blit_game

    ; Re-scan keyboard after slow blit — OR into KEYBITS
    call    _kbd_scan
    ld      a, (_KEYBITS)
    or      l
    ld      (_KEYBITS), a

    ; --- Step 9: In-game music ---
    ; Toggle music on/off with S key (edge-triggered)
    ld      a, (_KEYBITS)
    bit     5, a            ; KBIT_MUSIC
    jr      z, step9_nokey
    ; M key pressed
    ld      a, (_MUSICFLAGS)
    bit     0, a            ; was it pressed last frame?
    jr      nz, step9_check ; still held, don't toggle
    xor     3               ; flip bit 0 (keypress) + bit 1 (music on/off)
    ld      (_MUSICFLAGS), a
    jr      step9_check
step9_nokey:
    ld      a, (_MUSICFLAGS)
    res     0, a            ; clear keypress flag
    ld      (_MUSICFLAGS), a
step9_check:
    bit     1, a            ; is music disabled?
    jr      nz, step9_silent

    ; Reset inactivity timer when music is playing
    xor     a
    ld      (_INACTIVE), a

    ; Advance and play next note from GAMETUNE
    ld      a, (_NOTEINDEX)
    inc     a
    ld      (_NOTEINDEX), a
    and     126             ; mask to 0-126 (even values)
    rrca                    ; index 0-63 into 64-byte table
    ld      e, a
    ld      d, 0
    ld      hl, _gametune
    add     hl, de
    ld      a, (_LIVES)
    rlca
    rlca
    sub     28
    neg                     ; A = 28 - 4*LIVES (pitch adjust)
    add     a, (hl)         ; A = D (tune note + pitch adjust)
    ; Play note on channel A
    call    SND_PLAY_A
    jr      step9_done

step9_silent:
    call    SND_SILENCE_A

step9_done:
    ; --- Effect tick (auto-silence expired effects) ---
    call    SND_FX_TICK

    ; --- Step 10: Check death flag ---
    ld      a, (_AIRBORNE)
    cp      255
    jp      z, LOSELIFE

    ; --- Step 11: Update time ---
    call    UPDATETIME

    ; Loop
    jp      MAINLOOP

ml_quit:
    ld      sp, (_saved_sp)
    ret                     ; return to C main()

; ============================================================
; UPDATELOCN — Recalculate LOCATION from PIXEL_Y and x-column.
; Our LOCATION = address in _attr_buf.
; _attr_buf is linear: y_cell*32 + x_col, where y_cell = PIXEL_Y >> 4
; (PIXEL_Y is ×2, so actual pixel y = PIXEL_Y/2, cell = PIXEL_Y/2/8 = PIXEL_Y/16)
; Preserves the x-column from current LOCATION (low 5 bits).
; Returns HL = new LOCATION.
; ============================================================
UPDATELOCN:
    ld      a, (_PIXEL_Y)
    and     240             ; keep upper nibble: y_cell * 16
    rrca
    rrca
    rrca
    rrca                    ; A = y_cell (0-15)
    ld      l, a
    ld      h, 0
    ; *32
    add     hl, hl
    add     hl, hl
    add     hl, hl
    add     hl, hl
    add     hl, hl          ; HL = y_cell * 32
    ; Extract x column from current LOCATION (properly)
    push    hl
    ld      hl, (_LOCATION)
    ld      de, _attr_buf
    or      a
    sbc     hl, de          ; HL = offset into attr_buf
    ld      a, l
    and     31              ; x column
    pop     hl              ; restore y_cell * 32
    or      l
    ld      l, a
    ; Add _attr_buf base
    ld      de, _attr_buf
    add     hl, de
    ld      (_LOCATION), hl
    ret

; ============================================================
; MOVEWILLY1 — Move Willy (1): Jump/fall logic
; Ported from original routine at 36307.
; ============================================================
MOVEWILLY1:
    ; If death flag is set, skip all movement
    ld      a, (_AIRBORNE)
    cp      255
    ret     z

    ; Check rope
    ld      a, (_ROPE)
    dec     a
    bit     7, a
    jp      z, MOVEWILLY2   ; on a rope → skip to keyboard

    ; Check airborne status
    ld      a, (_AIRBORNE)
    cp      1
    jr      nz, mw1_not_jumping

    ; === Willy is jumping ===
    ld      a, (_JUMPING)
    and     254             ; discard bit 0
    sub     8               ; -8 <= A <= 8, even
    ld      hl, _PIXEL_Y
    add     a, (hl)
    ld      (hl), a
    cp      240             ; above top of screen?
    jp      nc, ROOMABOVE

    call    UPDATELOCN      ; update LOCATION from new PIXEL_Y
    ; HL = new LOCATION

    ; Check wall collision at top of sprite
    ld      a, (_WALL)
    cp      (hl)
    jp      z, mw1_wall_hit
    inc     hl
    cp      (hl)
    jp      z, mw1_wall_hit

    ; Increment jumping counter
    ld      a, (_JUMPING)
    inc     a
    ld      (_JUMPING), a

    ; --- Jump sound effect ---
    push    af              ; save JUMPING value for checks below
    sub     8
    jp      p, js_pos
    neg
js_pos:
    inc     a               ; A = 1+|J-8|
    rlca
    rlca
    rlca                    ; A = D = 8*(1+|J-8|)
    call    SND_PLAY_B
    pop     af              ; restore JUMPING value

    cp      18              ; end of jump?
    jp      z, mw1_jump_end

    cp      16
    jr      z, mw1_check_floor
    cp      13
    jp      nz, MOVEWILLY3  ; continue walking left/right during jump
    ; Fall through to check floor at counter 13 or 16

    ; === Check floor below Willy ===
mw1_check_floor:
mw1_not_jumping:
    ld      a, (_PIXEL_Y)
    and     14              ; on cell boundary? (ramp check)
    jr      nz, mw1_falling_check

    ld      hl, (_LOCATION)
    ld      de, 64          ; two rows below top
    add     hl, de
    ; Check if below room floor
    ld      de, _attr_buf + 512
    or      a
    sbc     hl, de
    jp      nc, ROOMBELOW
    add     hl, de          ; restore HL

    ; Check nasty below left
    ld      a, (_NASTY)
    cp      (hl)
    jr      z, mw1_falling_check
    ; Check nasty below right
    inc     hl
    ld      a, (_NASTY)
    cp      (hl)
    jr      z, mw1_falling_check

    ; Check background (empty) below right
    ld      a, (_BACKGROUND)
    cp      (hl)
    dec     hl              ; back to left cell
    jp      nz, MOVEWILLY2  ; not empty → standing on something
    ; Check background below left
    cp      (hl)
    jp      nz, MOVEWILLY2  ; not empty → standing on something

    ; Both cells below are empty → will fall
mw1_falling_check:
    ld      a, (_AIRBORNE)
    cp      1
    jp      z, MOVEWILLY3   ; if jumping, continue jump movement

    ; Start or continue falling
    ld      hl, _DMFLAGS
    res     1, (hl)         ; stop horizontal movement

    ld      a, (_AIRBORNE)
    or      a
    jr      z, mw1_start_fall

    ; Continue falling
    inc     a
    cp      16
    jr      nz, mw1_fall_noclamp
    ld      a, 12           ; clamp at 12
mw1_fall_noclamp:
    ld      (_AIRBORNE), a

    ; --- Fall sound effect ---
    rlca
    rlca
    rlca
    rlca                    ; A = 16 * AIRBORNE
    call    SND_PLAY_B

    ; Move Willy down by 4 pixels (add 8 to PIXEL_Y since it's ×2)
    ld      a, (_PIXEL_Y)
    add     a, 8
    ld      (_PIXEL_Y), a
    call    UPDATELOCN
    ret

mw1_start_fall:
    ld      a, 2
    ld      (_AIRBORNE), a
    ret

mw1_jump_end:
    ; Finished jump → set airborne=6 (will fall unless on floor)
    ld      a, 6
    ld      (_AIRBORNE), a
    ret

mw1_wall_hit:
    ; Hit a wall above → push Willy down and start falling
    ld      a, (_PIXEL_Y)
    add     a, 16
    and     240             ; align to cell boundary
    ld      (_PIXEL_Y), a
    call    UPDATELOCN
    ld      a, 2
    ld      (_AIRBORNE), a
    ld      hl, _DMFLAGS
    res     1, (hl)
    ret

; ============================================================
; MOVEWILLY2 — Move Willy (2): Keyboard + direction
; Ported from original routine at 36564.
; Keyboard bits: 0=LEFT(A), 1=RIGHT(D), 2=JUMP(Space)
; ============================================================
MOVEWILLY2:
    ld      d, 0            ; D = direction flags: bit0=left, bit1=right

    ; Check rope status
    ld      a, (_ROPE)
    dec     a
    bit     7, a
    jr      z, mw2_on_rope

    ; Not on rope — check if fatal fall
    ld      a, (_AIRBORNE)
    cp      12
    jp      nc, KILLWILLY   ; fell too far → dead

    ; Reset airborne (landed safely)
    xor     a
    ld      (_AIRBORNE), a

    ; Check conveyor below Willy
    ld      hl, (_LOCATION)
    ld      de, 64          ; row below sprite (2 rows down)
    add     hl, de
    ld      a, (_CONVEYOR)
    cp      (hl)
    jr      z, mw2_on_conv
    inc     hl
    cp      (hl)
    jr      nz, mw2_on_rope
mw2_on_conv:
    ; Conveyor direction: CONVDIR 0=left, 1=right
    ld      a, (_CONVDIR)
    or      a
    jr      nz, mw2_conv_right
    set     0, d            ; conveyor pushes left
    jr      mw2_on_rope
mw2_conv_right:
    set     1, d            ; conveyor pushes right

mw2_on_rope:
    ; Read keyboard and merge with conveyor
    ld      a, (_KEYBITS)   ; bit0=LEFT(A), bit1=RIGHT(D)
    or      d               ; merge conveyor direction bits
    ld      d, a            ; D = combined direction + keys

    ; Compute C: left=4, right=8
    ld      c, 0
    bit     0, d            ; left?
    jr      z, mw2_no_left_flag
    ld      c, 4
    xor     a
    ld      (_INACTIVE), a
mw2_no_left_flag:
    bit     1, d            ; right?
    jr      z, mw2_no_right_flag
    set     3, c            ; C |= 8
    xor     a
    ld      (_INACTIVE), a
mw2_no_right_flag:

    ; Look up new DMFLAGS from movement table
    ld      a, (_DMFLAGS)
    add     a, c
    ld      c, a
    ld      b, 0
    ld      hl, _lrmovement
    add     hl, bc
    ld      a, (hl)
    ld      (_DMFLAGS), a

    ; Check jump key (bit 2)
    ld      a, (_KEYBITS)
    bit     2, a            ; KBIT_JUMP
    jr      z, mw2_no_jump
    ; Initiate jump
    xor     a
    ld      (_JUMPING), a
    ld      (_INACTIVE), a
    inc     a               ; A=1
    ld      (_AIRBORNE), a
    jp      MOVEWILLY3

mw2_no_jump:
    ; Fall through to MOVEWILLY3
    jp      MOVEWILLY3

; ============================================================
; MOVEWILLY3 — Move Willy (3): Left/right cell movement
; Ported from original routine at 36796.
; ============================================================
MOVEWILLY3:
    ld      a, (_DMFLAGS)
    and     2               ; moving?
    ret     z               ; not moving → done

    ; Check rope
    ld      a, (_ROPE)
    dec     a
    bit     7, a
    ret     z               ; on rope → don't move horizontally here

    ld      a, (_DMFLAGS)
    and     1               ; direction: 0=right, 1=left
    jp      z, mw3_right

    ; === Moving LEFT ===
    ld      a, (_FRAME)
    or      a
    jr      z, mw3_left_cross
    dec     a               ; decrement frame
    ld      (_FRAME), a
    ret

mw3_left_cross:
    ; Crossing cell boundary left
    ; Check ramp interaction (simplified: skip ramp for now, BC=0)
    ld      bc, 0
    ld      a, (_AIRBORNE)
    or      a
    jr      nz, mw3_left_nocheck_ramp
    ; Check ramp below-left
    ld      hl, (_LOCATION)
    ld      a, (_RAMPDIR)
    dec     a
    or      161
    xor     224             ; A=31 if ramp up-left, 65 if ramp up-right
    ld      e, a
    ld      d, 0
    add     hl, de
    ld      a, (_RAMP)
    cp      (hl)
    jr      nz, mw3_left_nocheck_ramp
    ; On a ramp
    ld      bc, 32          ; default: going down ramp
    ld      a, (_RAMPDIR)
    or      a               ; 0=up-left
    jr      nz, mw3_left_nocheck_ramp
    ld      bc, -32         ; going up-left

mw3_left_nocheck_ramp:
    ld      hl, (_LOCATION)
    push    hl
    ld      de, _attr_buf
    or      a
    sbc     hl, de
    ld      a, l
    and     31              ; x column
    pop     hl              ; restore LOCATION pointer
    jp      z, ROOMLEFT     ; at left edge → exit room

    add     hl, bc          ; adjust for ramp
    dec     hl              ; move left one cell
    ld      de, 32
    add     hl, de          ; cell below-left (y+1)

    ; Check wall
    ld      a, (_WALL)
    cp      (hl)
    ret     z               ; wall blocks movement

    ; Check if sprite occupies 3 rows
    ld      a, (_PIXEL_Y)
    ld      b, a            ; save original PIXEL_Y
    sra     c               ; halve ramp adjust: ±32→±16 (PIXEL_Y is ×2)
    add     a, c            ; adjust for ramp
    ld      b, a
    and     15
    jr      z, mw3_left_2row

    ; 3-row check: also check (x-1, y+2)
    ld      a, (_WALL)
    add     hl, de          ; next row down
    cp      (hl)
    ret     z               ; wall blocks
    or      a
    sbc     hl, de          ; back up

mw3_left_2row:
    ; Check cell at (x-1, y)
    or      a
    sbc     hl, de
    ld      (_LOCATION), hl
    ld      a, b
    ld      (_PIXEL_Y), a
    ld      a, 3            ; frame = 3 (crossed left)
    ld      (_FRAME), a
    ret

    ; === Moving RIGHT ===
mw3_right:
    ld      a, (_FRAME)
    cp      3
    jr      z, mw3_right_cross
    inc     a               ; increment frame
    ld      (_FRAME), a
    ret

mw3_right_cross:
    ; Crossing cell boundary right
    ld      bc, 0
    ld      a, (_AIRBORNE)
    or      a
    jr      nz, mw3_right_nocheck_ramp
    ; Check ramp below-right
    ld      hl, (_LOCATION)
    ld      a, (_RAMPDIR)
    dec     a
    or      157
    xor     191             ; A=64 if ramp up-left, 34 if ramp up-right
    ld      e, a
    ld      d, 0
    add     hl, de
    ld      a, (_RAMP)
    cp      (hl)
    jr      nz, mw3_right_nocheck_ramp
    ; On a ramp
    ld      bc, 32          ; default: going down
    ld      a, (_RAMPDIR)
    or      a
    jr      z, mw3_right_nocheck_ramp
    ld      bc, -32         ; going up-right

mw3_right_nocheck_ramp:
    ld      hl, (_LOCATION)
    add     hl, bc          ; adjust for ramp
    inc     hl
    inc     hl              ; cell at x+2
    push    hl
    ld      de, _attr_buf
    or      a
    sbc     hl, de
    ld      a, l
    and     31
    pop     hl              ; restore adjusted pointer
    jp      z, ROOMRIGHT    ; at right edge → exit room

    ld      de, 32
    ; Check wall at (x+2, y+1)
    ld      a, (_WALL)
    add     hl, de
    cp      (hl)
    ret     z               ; wall blocks

    ld      a, (_PIXEL_Y)
    sra     c               ; halve ramp adjust: ±32→±16 (PIXEL_Y is ×2)
    add     a, c
    ld      b, a
    and     15
    jr      z, mw3_right_2row

    ; 3-row check
    ld      a, (_WALL)
    add     hl, de
    cp      (hl)
    ret     z
    or      a
    sbc     hl, de

mw3_right_2row:
    ; Check wall at (x+2, y)
    ld      a, (_WALL)
    or      a
    sbc     hl, de
    cp      (hl)
    ret     z
    ; Move: update LOCATION to x+1
    dec     hl
    ld      (_LOCATION), hl
    xor     a               ; frame = 0 (crossed right)
    ld      (_FRAME), a
    ld      a, b
    ld      (_PIXEL_Y), a
    ret

; ============================================================
; KILLWILLY — Set death flag (airborne = 255)
; Original at 37046. Pops return address to skip back to main loop.
; ============================================================
KILLWILLY:
    pop     hl              ; drop return address from call MOVEWILLY1
    ld      a, 255
    ld      (_AIRBORNE), a
    jp      MAINLOOP        ; re-enter main loop (stack now has _game_begin ret addr)

KILLWILLY_INNER:
    ; Called from within WILLYATTRS / DRAWTHINGS / BEDANDBATH
    ; Cheat mode: skip enemy collision kills (nasties still kill)
    ld      a, (_CHEAT)
    or      a
    ret     nz              ; god mode → ignore collision
    ld      a, 255
    ld      (_AIRBORNE), a
    ret

; ============================================================
; LOSELIFE — Death animation + restart or game over
; Ported from original at 35841.
; ============================================================
LOSELIFE:
    ; Death animation: flash screen + descending sound
    ld      b, 8
ll_flash:
    push    bc

    ; --- Death sound (descending pitch: high→low as B counts 8→1) ---
    ld      a, 9
    sub     b               ; A = 9-B (1..8)
    rlca
    rlca
    rlca
    rlca                    ; A = (9-B)*16
    call    SND_PLAY_B

    ; Restore B for colour calculation
    pop     bc
    push    bc

    ; Fill attr_buf with solid colour
    ld      hl, _attr_buf
    ld      de, _attr_buf + 1
    ld      a, b
    add     a, 63           ; colour 64-71
    ld      (hl), a
    ld      bc, 511
    ldir

    call    _blit_screen
    ; no vsync wait — run at blit speed for fast death animation

    pop     bc
    djnz    ll_flash

    ; Silence after death animation
    call    SND_SILENCE_B

    ; Check lives
    ld      hl, _LIVES
    ld      a, (hl)
    or      a
    jp      z, ll_gameover

    dec     (hl)            ; lose a life

    ; Restore initial state
    ld      hl, _INITSTATE
    ld      de, _PIXEL_Y
    ld      bc, 7
    ldir

    jp      INITROOM        ; restart room

ll_gameover:
    ; Game over — restart from title screen
    jp      _game_begin

; ============================================================
; WILLYATTRS — Check Willy's cells for nasties + set white INK + draw sprite
; Ported from original at 38344 + 38430 + 38455.
; Computes ramp y-offset in B, checks 6 cells, then draws Willy.
; ============================================================
WILLYATTRS:
    ld      hl, (_LOCATION)
    ld      b, 0            ; B = ramp y-offset (default 0)

    ; Check if Willy is standing on a ramp
    ld      a, (_RAMPDIR)
    and     1
    add     a, 64           ; 64 (left foot) or 65 (right foot)
    ld      e, a
    ld      d, 0
    add     hl, de          ; HL = cell under Willy's foot
    ld      a, (_RAMP)
    cp      (hl)            ; is this cell a ramp tile?
    jr      nz, wa_noramp
    ld      a, (_AIRBORNE)
    or      a
    jr      nz, wa_noramp
    ; On a ramp: compute y-offset = 0, 4, 8 or 12
    ld      a, (_FRAME)
    and     3
    rlca
    rlca                    ; A = frame * 4 (0, 4, 8, 12)
    ld      b, a
    ld      a, (_RAMPDIR)
    and     1
    dec     a               ; 0→-1(FF), 1→0
    xor     12
    xor     b
    and     12
    ld      b, a            ; B = ramp y-offset

wa_noramp:
    ld      hl, (_LOCATION)
    ld      de, 31
    ld      c, 15           ; C=15 for top/mid rows (forces white INK)

    ; Top-left cell
    call    WILLYATTR
    ; Top-right cell
    inc     hl
    call    WILLYATTR
    ; Mid-left cell
    add     hl, de
    call    WILLYATTR
    ; Mid-right cell
    inc     hl
    call    WILLYATTR
    ; Bottom row: C = PIXEL_Y + B (true pixel y)
    ld      a, (_PIXEL_Y)
    add     a, b
    ld      c, a
    ; Bottom-left cell
    add     hl, de
    call    WILLYATTR
    ; Bottom-right cell
    inc     hl
    call    WILLYATTR

    ; Fall through to draw Willy (B still holds ramp offset)
    jp      DRAWWILLY

; ============================================================
; WILLYATTR — Check one cell for nasty, optionally set white INK
; C = 15 (top/mid rows) or pixel y (bottom row)
; HL = cell address in _attr_buf. Preserves HL, DE, B.
; ============================================================
WILLYATTR:
    ld      a, (_BACKGROUND)
    cp      (hl)
    jr      nz, wa_chk_nasty
    ; Background cell: set white INK if C AND 15 != 0
    ld      a, c
    and     15
    jr      z, wa_chk_nasty ; bottom row, cell-aligned → don't set INK
    ld      a, (hl)
    or      7               ; force white INK
    ld      (hl), a
wa_chk_nasty:
    ld      a, (_NASTY)
    cp      (hl)
    jp      z, KILLWILLY_INNER
    ret

; ============================================================
; DRAWWILLY — Draw Willy to working screen buffer
; Ported from original at 38455.
; B = ramp y-offset (0, 4, 8, or 12)
; ============================================================
DRAWWILLY:
    ; Compute sprite data pointer
    ld      a, (_DMFLAGS)
    and     1
    rrca                    ; 0→0, 1→128
    ld      e, a

    ld      a, (_FRAME)
    and     3
    rrca
    rrca
    rrca                    ; frame * 32
    or      e
    ld      e, a
    ld      d, 0

    ; Nightmare Room (29): use flying pig sprites + flip direction
    ld      a, (_ROOM)
    cp      29
    jr      nz, dw_normal
    ld      a, e
    xor     128             ; flip facing direction
    ld      e, a
    ld      hl, _guardians + 2816  ; page 182: (182-171)*256
    add     hl, de
    jr      dw_got_sprite
dw_normal:
    ld      hl, _willy_sprites
    add     hl, de
dw_got_sprite:
    push    hl
    pop     de              ; DE = sprite data

    ; Compute screen buffer destination
    ; PIXEL_Y is ×2; actual y = PIXEL_Y/2 + B/2 (ramp offset)
    ld      a, (_PIXEL_Y)
    add     a, b            ; add ramp y-offset (B is in ×2 units)
    srl     a               ; actual pixel y
    ld      l, a
    ld      h, 0
    add     hl, hl
    add     hl, hl
    add     hl, hl
    add     hl, hl
    add     hl, hl          ; HL = y * 32
    ; Extract x from LOCATION
    push    de
    push    hl
    ld      hl, (_LOCATION)
    ld      de, _attr_buf
    or      a
    sbc     hl, de
    ld      a, l
    and     31              ; x column
    pop     hl
    pop     de
    add     a, l
    ld      l, a
    jr      nc, dw_nc1
    inc     h
dw_nc1:
    ld      bc, _scr_buf
    add     hl, bc          ; HL = screen buffer dest

    ; Draw 16 rows × 2 bytes (OR merge)
    ld      b, 16
dw_row:
    push    bc
    push    hl

    ld      a, (de)
    or      (hl)
    ld      (hl), a
    inc     de
    inc     hl

    ld      a, (de)
    or      (hl)
    ld      (hl), a
    inc     de

    pop     hl
    ld      bc, 32
    add     hl, bc

    pop     bc
    djnz    dw_row
    ret

; ============================================================
; MOVETHINGS — Move guardians
; Ported from original at 37056.
; ============================================================
MOVETHINGS:
    ld      ix, _ENTITYBUF

mt_loop:
    ld      a, (ix+0)
    cp      255             ; terminator?
    ret     z

    and     3               ; entity type (bits 0-1)
    jp      z, mt_next      ; type 0 = unused/arrow, skip movement

    cp      1
    jr      z, mt_horizontal
    cp      2
    jr      z, mt_vertical
    ; type 3 = rope (skip for now)
    jp      mt_next

    ; === Horizontal guardian ===
mt_horizontal:
    bit     7, (ix+0)       ; direction: 0=right-to-left, 1=left-to-right
    jr      nz, mt_h_ltor

    ; Moving right-to-left
    ld      a, (ix+0)
    sub     32              ; decrement animation frame
    and     127             ; keep bit 7 clear
    ld      (ix+0), a
    cp      96
    jr      c, mt_next      ; not time to update x yet
    ; Update x
    ld      a, (ix+2)
    and     31
    cp      (ix+6)          ; reached left limit?
    jr      z, mt_h_rtol_reverse
    dec     (ix+2)          ; move left
    jr      mt_next

mt_h_rtol_reverse:
    ld      (ix+0), 129     ; reverse to left-to-right
    jr      mt_next

    ; Moving left-to-right
mt_h_ltor:
    ld      a, (ix+0)
    add     a, 32           ; increment animation frame
    or      128             ; keep bit 7 set
    ld      (ix+0), a
    cp      160
    jr      nc, mt_next     ; not time to update x yet
    ; Update x
    ld      a, (ix+2)
    and     31
    cp      (ix+7)          ; reached right limit?
    jr      z, mt_h_ltor_reverse
    inc     (ix+2)          ; move right
    jr      mt_next

mt_h_ltor_reverse:
    ld      (ix+0), 97      ; reverse to right-to-left
    jr      mt_next

    ; === Vertical guardian ===
mt_vertical:
    ; Toggle bit 3 (animation speed control)
    ld      a, (ix+0)
    xor     8
    ld      (ix+0), a
    and     24
    jr      z, mt_v_no_anim
    ; Update animation frame (bits 5-7)
    ld      a, (ix+0)
    add     a, 32
    ld      (ix+0), a
mt_v_no_anim:
    ; Update y-coordinate
    ld      a, (ix+3)
    add     a, (ix+4)       ; add velocity
    ld      (ix+3), a
    cp      (ix+7)          ; reached max y?
    jr      nc, mt_v_reverse
    cp      (ix+6)          ; compare with min y
    jr      z, mt_v_reverse
    jr      nc, mt_next     ; still in range
mt_v_reverse:
    ld      a, (ix+6)       ; clamp to minimum
    ld      (ix+3), a
    ; Only clamp if we went past max; otherwise we hit min
    ; Actually, just negate velocity
    ld      a, (ix+4)
    neg
    ld      (ix+4), a
    jr      mt_next

mt_next:
    ld      de, 8
    add     ix, de
    jp      mt_loop

; ============================================================
; DRAWTHINGS — Draw guardians to working screen buffer
; Ported from original at 37310.
; Draws horizontal and vertical guardians with collision detection.
; ============================================================
DRAWTHINGS:
    ld      ix, _ENTITYBUF

dt_loop:
    ld      a, (ix+0)
    cp      255
    ret     z

    and     7               ; entity type
    jp      z, dt_next      ; unused
    cp      3
    jp      z, dt_next      ; rope (skip for now)
    cp      4
    jp      z, dt_next      ; arrow (skip for now)

    ; === Horizontal or vertical guardian ===
    ; Compute y_cell from byte 3
    ld      a, (ix+3)       ; y-coordinate (in ×2 units like PIXEL_Y)
    srl     a               ; actual pixel y
    ld      c, a            ; save pixel y

    ; Compute attribute buffer location for guardian
    ; y_cell = pixel_y / 8 = (ix+3) / 16
    ld      a, (ix+3)
    and     240
    rrca
    rrca
    rrca
    rrca                    ; y_cell
    ld      l, a
    ld      h, 0
    add     hl, hl
    add     hl, hl
    add     hl, hl
    add     hl, hl
    add     hl, hl          ; y_cell * 32
    ld      a, (ix+2)
    and     31              ; x column
    or      l
    ld      l, a
    ld      de, _attr_buf
    add     hl, de          ; HL = attr address

    ; Set guardian attributes (INK colour from byte 1, PAPER from background)
    ld      a, (ix+1)
    and     15              ; INK colour + BRIGHT
    add     a, 56           ; shift BRIGHT from bit 3 to bit 6
    and     71              ; keep INK(0-2) + BRIGHT(6)
    ld      b, a            ; B = ink+bright
    ld      a, (hl)
    and     56              ; keep PAPER from background
    xor     b
    ld      b, a            ; B = final attribute
    ; Set 2×2 cell attributes (rows 0 and 1)
    ld      (hl), b
    inc     hl
    ld      (hl), b
    ld      de, 31
    add     hl, de
    ld      (hl), b
    inc     hl
    ld      (hl), b
    ; If not cell-aligned, sprite spans 3 rows → set row 2 attrs
    ld      a, (ix+3)       ; y-coordinate (×2)
    and     15              ; non-zero if not on cell boundary
    jr      z, dt_attrs_done
    add     hl, de          ; HL = third row, left cell
    ld      (hl), b
    inc     hl              ; third row, right cell
    ld      (hl), b
dt_attrs_done:

    ; Compute sprite graphic pointer
    ; Guardian graphic base page in byte 5
    ; Animation frame from bits 5-7 of byte 0, masked by bits 5-7 of byte 1
    ld      a, (ix+1)       ; frame mask bits
    and     (ix+0)          ; current frame bits
    or      (ix+2)          ; OR with base sprite index bits
    and     224             ; keep bits 5-7 only
    ld      e, a
    ld      d, (ix+5)       ; graphic page address high byte

    ; But we use _guardians as a flat array. The guardian graphics
    ; are at _guardians + (page - 0xAB) * 256 + offset.
    ; byte 5 holds the page number (0xAB = 171 for first page).
    ; So: addr = _guardians + (byte5 - 171) * 256 + E
    push    hl
    ld      a, (ix+5)
    sub     171             ; page offset from first guardian page
    ld      h, a
    ld      l, e            ; HL = (page-171)*256 + frame_offset
    ld      de, _guardians
    add     hl, de          ; HL = absolute graphic address
    push    hl
    pop     de              ; DE = graphic data
    pop     hl              ; (discard saved HL)

    ; Compute screen buffer destination
    ; dest = _scr_buf + pixel_y * 32 + x
    ld      a, c            ; pixel y (saved earlier)
    ld      l, a
    ld      h, 0
    add     hl, hl
    add     hl, hl
    add     hl, hl
    add     hl, hl
    add     hl, hl          ; *32
    ld      a, (ix+2)
    and     31
    or      l
    ld      l, a
    push    bc              ; save pixel y in C
    ld      bc, _scr_buf
    add     hl, bc
    pop     bc

    ; Draw 16 rows × 2 bytes with collision detection
    ld      b, 16
dt_draw_row:
    push    bc
    push    hl

    ; Left byte: check collision with Willy (white INK = 7)
    ld      a, (de)
    ld      c, a            ; save graphic byte
    and     (hl)            ; collision check
    jr      nz, dt_collision
    ld      a, c
    or      (hl)            ; merge
    ld      (hl), a
    inc     hl
    inc     de

    ; Right byte
    ld      a, (de)
    ld      c, a
    and     (hl)
    jr      nz, dt_collision_r
    ld      a, c
    or      (hl)
    ld      (hl), a
    inc     de

    pop     hl
    push    de
    ld      de, 32
    add     hl, de
    pop     de

    pop     bc
    djnz    dt_draw_row
    jp      dt_next

dt_collision:
dt_collision_r:
    pop     hl
    pop     bc
    ; Guardian collided with Willy
    call    KILLWILLY_INNER
    jp      dt_next

dt_next:
    ld      de, 8
    add     ix, de
    jp      dt_loop

; ============================================================
; DRAWITEMS — Draw items in current room and collect any Willy touches
; Ported from original at 37841.
; ============================================================
DRAWITEMS:
    ld      a, 173          ; FIRSTITEM index
    ld      l, a
    ld      h, 0
    ld      de, _itemtable1
    add     hl, de          ; HL = &_itemtable1[173]

di_loop:
    push    hl
    ld      a, (hl)
    ld      c, a            ; save byte 1

    ; Check if item is in current room and uncollected
    res     7, c
    ld      a, (_ROOM)
    or      64              ; set collection flag
    cp      c
    jp      nz, di_next

    ; Item is here and uncollected.
    ; Compute attribute buffer location for the item.
    ; First, get position from itemtable2
    pop     hl
    push    hl
    ld      de, _itemtable1
    or      a
    sbc     hl, de          ; HL = item index offset
    ld      de, _itemtable2
    add     hl, de
    ld      e, (hl)         ; E = byte 2 (position encoding)

    ; x = bits 0-4 of byte2
    ld      a, e
    and     31
    ld      b, a            ; B = x_cell

    ; y_cell: bit 7 of byte1 → bit 3, bits 5-7 of byte2 → bits 0-2
    ld      a, e
    rlca                    ; bits 5-7 → bits 6-0 (rotated)
    rlca
    rlca
    and     7               ; bits 0-2 of y
    ld      d, a
    ld      a, c            ; original byte1
    rlca                    ; bit 7 → bit 0 (carry then bit 0)
    and     1               ; just the carry-out bit (bit 7 was rotated to bit 0 from RES7 value... 
    ; Actually c has bit 7 reset. So bit 7 of ORIGINAL byte is in bit 7 of (hl) not c.
    ; Let me reconsider: c = byte1 with bit7 reset. We need original bit7.
    pop     hl
    push    hl
    ld      a, (hl)         ; re-read original byte 1
    rlca                    ; bit 7 → carry → can get as bit 0
    and     1
    rlca
    rlca
    rlca                    ; shift to bit 3
    or      d               ; combine with bits 0-2
    ; A = y_cell (0-15)

    ; Compute attr_buf address: _attr_buf + y_cell * 32 + x_cell
    push    bc              ; save B=x_cell
    ld      l, a
    ld      h, 0
    add     hl, hl
    add     hl, hl
    add     hl, hl
    add     hl, hl
    add     hl, hl          ; y_cell * 32
    ld      a, b            ; x_cell
    or      l
    ld      l, a
    ld      de, _attr_buf
    add     hl, de          ; HL = item attr address
    pop     bc

    ; Check if Willy is touching this item (white INK at item location)
    ld      a, (hl)
    and     7
    cp      7               ; white INK = Willy is here
    jr      nz, di_draw_item

    ; === Collect the item ===
    ; Increment items counter
    ld      ix, _msg_items + 2
    inc     (ix+0)          ; increment units digit
    ld      a, (ix+0)
    cp      '9' + 1
    jr      nz, di_collected
    ld      (ix+0), '0'
    dec     ix
    inc     (ix+0)          ; increment tens digit
    ld      a, (ix+0)
    cp      '9' + 1
    jr      nz, di_collected
    ld      (ix+0), '0'
    dec     ix
    inc     (ix+0)          ; increment hundreds digit

di_collected:
    ; Update remaining items counter
    ld      a, (_ITEMS)
    inc     a
    ld      (_ITEMS), a
    jr      nz, di_notall   ; still items remaining
    ld      a, 1
    ld      (_MODE), a      ; all items collected
di_notall:

    ; Refresh status line to show new item count
    call    UPDATE_STATUS_LINE

    ; Mark item as collected (reset bit 6)
    pop     hl
    push    hl
    res     6, (hl)

    ; --- Item collect sound (brief chirp) ---
    push    hl
    ld      a, 27           ; beeper delay 27 → period 81 (high chirp)
    call    SND_PLAY_B
    ld      a, 2            ; sustain for 2 frames (~40ms)
    ld      (snd_fx_frames), a
    pop     hl

    jr      di_next

    ; === Draw the item ===
di_draw_item:
    ; Set cycling INK colour
    ld      a, (_TICKS)
    pop     de              ; get HL (item pointer) into DE temporarily
    push    de
    add     a, e            ; add item index for variation
    and     3
    add     a, 3            ; colours 3-6
    ld      d, a
    ld      a, (hl)         ; current attr
    and     248             ; clear INK
    or      d               ; set new INK
    ld      (hl), a

    ; Draw item graphic to screen buffer
    ; dest = _scr_buf + y_cell * 256 + x_cell
    ld      a, (_ROOM)
    ; y_cell is still needed... recompute from attr address
    ; Actually, we computed y_cell*32+x in HL relative to _attr_buf
    ; Simpler: use the item graphic at _ITEM, draw at y*8*32+x = y*256+x
    ; We need absolute y_cell and x_cell. Get them from (HL - _attr_buf).
    push    hl
    ld      de, _attr_buf
    or      a
    sbc     hl, de          ; HL = offset in attr_buf
    ld      a, l
    and     31              ; x_cell
    ld      c, a
    ; y_cell = offset / 32
    ld      a, h
    rrca                    ; shift H:L >> 5
    ld      a, l
    rra
    rrca
    rrca
    rrca
    rrca
    and     15              ; y_cell (0-15)
    ld      h, a
    ld      l, c            ; HL = y_cell*256 + x_cell (since H=y_cell, L=x_cell)
    ld      de, _scr_buf
    add     hl, de          ; HL = screen dest

    ld      de, _ITEM
    ld      b, 8
di_draw_px:
    ld      a, (de)
    or      (hl)
    ld      (hl), a
    inc     de
    push    bc
    ld      bc, 32
    add     hl, bc
    pop     bc
    djnz    di_draw_px
    pop     hl              ; restore attr address (not needed, but clean)

di_next:
    pop     hl
    inc     hl
    ; Check if past item 255
    push    de
    ld      de, _itemtable1 + 256
    or      a
    sbc     hl, de
    add     hl, de
    pop     de
    jp      nz, di_loop
    ret

; ============================================================
; MVCONVEYOR — Animate conveyor tiles
; Rotates pixel rows 0 and 2 of each conveyor tile.
; Ported from original at 38137.
; ============================================================
MVCONVEYOR:
    ld      a, (_CONVLEN)
    or      a
    ret     z               ; no conveyor

    ; Find conveyor location in _tile_buf
    ; CONVLOC points into _room_attr, convert to _tile_buf offset
    ld      hl, (_CONVLOC)
    ld      de, _room_attr
    or      a
    sbc     hl, de          ; HL = offset in room_attr (y_cell*32 + x_cell)
    ; tile_buf offset = y_cell*256 + x_cell
    ; From attr offset: x = offset & 31, y = offset >> 5
    ld      a, l
    and     31
    ld      c, a            ; x_cell
    ld      a, h
    rrca
    ld      a, l
    rra
    rrca
    rrca
    rrca
    rrca
    and     15              ; y_cell
    ld      h, a
    ld      l, c            ; HL = y*256 + x

    ; HL points into _tile_buf
    ld      de, _tile_buf
    add     hl, de
    ; HL = first conveyor tile in _tile_buf (pixel row 0)

    ld      a, (_CONVLEN)
    ld      b, a

    ld      a, (_CONVDIR)
    or      a
    jr      nz, mvc_right

    ; Conveyor moving left: rotate row 0 left, row 2 right
mvc_left:
    push    hl
    ld      a, (hl)         ; row 0
    rlca
    rlca
    ld      c, a            ; save rotated row 0
    push    de
    ld      de, 64          ; row 2 = row 0 + 2*32
    add     hl, de
    pop     de
    ld      a, (hl)         ; row 2
    rrca
    rrca
    ld      (hl), a         ; write row 2
    pop     hl
    ld      (hl), c         ; write row 0
    inc     hl
    djnz    mvc_left
    ret

mvc_right:
    push    hl
    ld      a, (hl)
    rrca
    rrca
    ld      c, a
    push    de
    ld      de, 64
    add     hl, de
    pop     de
    ld      a, (hl)
    rlca
    rlca
    ld      (hl), a
    pop     hl
    ld      (hl), c
    inc     hl
    djnz    mvc_right
    ret

; ============================================================
; BEDANDBATH — Deal with special rooms (Master Bedroom, The Bathroom)
; Ported from original at 35606.
; ============================================================
BEDANDBATH:
    ld      a, (_ROOM)
    cp      35              ; Master Bedroom?
    jp      nz, DRAWTOILET
    ; --- Master Bedroom: Maria logic ---
    ld      a, (_MODE)
    or      a
    jr      nz, bb_allcollected
    ; Willy hasn't collected all items — Maria is on guard
    ld      a, (_TICKS)
    and     2
    rrca
    rrca
    rrca
    rrca
    or      128             ; E=128 (foot down) or 160 (foot raised)
    ld      e, a
    ld      a, (_PIXEL_Y)
    cp      208
    jr      z, bb_draw_maria
    ld      e, 192          ; E=192 (raising arm)
    cp      192
    jr      nc, bb_draw_maria
    ld      e, 224          ; E=224 (arm raised)
bb_draw_maria:
    ; Draw Maria at (11,14) — pixel y=88, x=14
    ld      d, 0
    ld      hl, _maria_sprites
    add     hl, de          ; HL = maria sprite data
    push    hl
    pop     de              ; DE = sprite data
    ; dest = _scr_buf + 88*32 + 14 = _scr_buf + 2830
    ld      hl, _scr_buf + 2830
    ld      b, 16
    ld      c, 1            ; collision mode
bb_maria_row:
    push    bc
    push    hl
    ld      a, (de)
    ld      c, a
    and     (hl)
    jr      nz, bb_maria_col
    ld      a, c
    or      (hl)
    ld      (hl), a
    inc     hl
    inc     de
    ld      a, (de)
    ld      c, a
    and     (hl)
    jr      nz, bb_maria_col2
    ld      a, c
    or      (hl)
    ld      (hl), a
    inc     de
    pop     hl
    ld      bc, 32
    add     hl, bc
    pop     bc
    djnz    bb_maria_row
    ; Set Maria's attribute bytes: top half = BRIGHT 1 + INK 5 (0x45)
    ; bottom half = INK 7 (0x07)
    ld      a, $45          ; bright cyan
    ld      hl, _attr_buf + 11*32 + 14
    ld      (hl), a
    inc     hl
    ld      (hl), a
    ld      a, $07          ; white
    ld      hl, _attr_buf + 12*32 + 14
    ld      (hl), a
    inc     hl
    ld      (hl), a
    ret
bb_maria_col2:
    inc     de
bb_maria_col:
    pop     hl
    pop     bc
    call    KILLWILLY_INNER
    ret
bb_allcollected:
    ; All items collected — check if Willy reached the bed (x<=5)
    ld      hl, (_LOCATION)
    ld      de, _attr_buf
    or      a
    sbc     hl, de
    ld      a, l
    and     31
    cp      6
    ret     nc              ; not there yet
    ld      a, 2
    ld      (_MODE), a      ; Willy is running to the toilet
    ret

; ============================================================
; CHKTOILET — Check if Willy reached the toilet
; Ported from original at 35618.
; ============================================================
CHKTOILET:
    ld      a, (_ROOM)
    cp      33              ; The Bathroom?
    ret     nz
    ld      hl, (_LOCATION)
    ld      de, _attr_buf
    or      a
    sbc     hl, de
    ld      a, l
    and     31
    cp      28              ; x=28 (toilet position)
    ret     nz
    ; Willy reached the toilet
    xor     a
    ld      (_TICKS), a     ; reset minute counter
    ld      a, 3
    ld      (_MODE), a      ; head down the toilet
    ret

; ============================================================
; DRAWTOILET — Draw the toilet in The Bathroom
; Ported from original at 35622.
; ============================================================
DRAWTOILET:
    ld      a, (_ROOM)
    cp      33              ; The Bathroom?
    ret     nz
    ; Pick animation frame based on TICKS
    ld      a, (_TICKS)
    and     1
    rrca
    rrca
    rrca                    ; E=0 or 32
    ld      e, a
    ld      a, (_MODE)
    cp      3               ; head down toilet?
    jr      nz, dt_nothd
    set     6, e            ; E=64 or 96
dt_nothd:
    ld      d, 0
    ld      hl, _toilet_sprites
    add     hl, de          ; HL = toilet sprite data
    push    hl
    pop     de              ; DE = sprite data
    ; Draw at (13,28) — pixel y = 13*8 = 104, x = 28
    ; dest = _scr_buf + 104*32 + 28 = _scr_buf + 3356
    ld      hl, _scr_buf + 3356
    ld      b, 16
dt_row:
    push    bc
    push    hl
    ld      a, (de)
    or      (hl)
    ld      (hl), a
    inc     hl
    inc     de
    ld      a, (de)
    or      (hl)
    ld      (hl), a
    inc     de
    pop     hl
    ld      bc, 32
    add     hl, bc
    pop     bc
    djnz    dt_row
    ; Set toilet attribute bytes: INK 7 (white on black) at (13,28) and (14,28)
    ld      a, $07
    ld      hl, _attr_buf + 13*32 + 28
    ld      (hl), a
    inc     hl
    ld      (hl), a
    ld      hl, _attr_buf + 14*32 + 28
    ld      (hl), a
    inc     hl
    ld      (hl), a
    ret

; ============================================================
; Room transitions
; ============================================================
ROOMLEFT:
    ld      a, (_LEFT)
    ld      (_ROOM), a
    ; Adjust LOCATION x to 30 (right edge)
    ld      hl, (_LOCATION)
    ld      de, _attr_buf
    or      a
    sbc     hl, de          ; HL = offset
    ld      a, l
    or      31
    and     254             ; x = 30
    ld      l, a
    add     hl, de          ; back to pointer
    ld      (_LOCATION), hl
    pop     hl              ; drop MOVEWILLY3 return address
    jp      INITROOM

ROOMRIGHT:
    ld      a, (_RIGHT)
    ld      (_ROOM), a
    ; Adjust LOCATION x to 0 (left edge)
    ld      hl, (_LOCATION)
    ld      de, _attr_buf
    or      a
    sbc     hl, de          ; HL = offset
    ld      a, l
    and     224             ; clear x bits
    ld      l, a
    add     hl, de          ; back to pointer
    ld      (_LOCATION), hl
    pop     hl
    jp      INITROOM

ROOMABOVE:
    ld      a, (_ABOVE)
    ld      (_ROOM), a
    ; Place Willy at bottom
    ld      a, 208
    ld      (_PIXEL_Y), a
    xor     a
    ld      (_AIRBORNE), a
    call    UPDATELOCN
    pop     hl              ; drop return address
    jp      INITROOM

ROOMBELOW:
    ld      a, (_BELOW)
    ld      (_ROOM), a
    ; Place Willy at top
    xor     a
    ld      (_PIXEL_Y), a
    ld      a, (_AIRBORNE)
    cp      11
    jr      nc, rb_keep_airborne
    ld      a, 2
rb_keep_airborne:
    ld      (_AIRBORNE), a
    call    UPDATELOCN
    pop     hl              ; drop return address
    jp      INITROOM

; ============================================================
; UPDATETIME — Increment game clock
; ============================================================
UPDATETIME:
    ld      a, (_TICKS)
    inc     a
    ld      (_TICKS), a
    ret     nz              ; tick counter hasn't wrapped → done

    ; A minute has passed — update time display
    ld      ix, _msg_curtime
    inc     (ix+4)          ; units of minutes
    ld      a, (ix+4)
    cp      '9' + 1
    jp      nz, UPDATE_STATUS_LINE  ; redraw status and return
    ld      (ix+4), '0'
    inc     (ix+3)          ; tens of minutes
    ld      a, (ix+3)
    cp      '5' + 1
    jp      nz, UPDATE_STATUS_LINE
    ld      (ix+3), '0'

    ; Increment hour
    ld      a, (ix+0)
    cp      '1'             ; tens of hour = '1'?
    jr      nz, ut_not_teen

    inc     (ix+1)
    ld      a, (ix+1)
    cp      '3'             ; was 12 → now 1pm or game over
    jr      nz, ut_done
    ; Check am/pm
    ld      a, (ix+5)
    cp      'p'
    ret     z               ; 1am → game should end (return, handled by main)
    ; Switch to pm
    ld      (ix+0), ' '
    ld      (ix+1), '1'
    ld      (ix+5), 'p'
    jp      UPDATE_STATUS_LINE

ut_not_teen:
    inc     (ix+1)
    ld      a, (ix+1)
    cp      '9' + 1
    jr      nz, ut_done
    ld      (ix+1), '0'
    ld      (ix+0), '1'
ut_done:
    jp      UPDATE_STATUS_LINE

; ============================================================
; UPDATE_STATUS_LINE — Build and print the status line at row 18
; Format: "Items collected NNN Time HH:MMxm"
; ============================================================
UPDATE_STATUS_LINE:
    ; Mark status bar dirty for blit
    ld      a, 1
    ld      (_status_dirty), a

    ; Build the 32-char status message in scratch
    ; Copy template "Items collected " (16 chars)
    ld      hl, _sl_template
    ld      de, _sl_buf
    ld      bc, 16
    ldir
    ; Copy items count (3 chars from _msg_items)
    ld      hl, _msg_items
    ld      bc, 3
    ldir
    ; " Time " (6 chars)
    ld      hl, _sl_time
    ld      bc, 6
    ldir
    ; Copy time (6 chars from _msg_curtime) " H:MMx"
    ld      hl, _msg_curtime
    ld      bc, 6
    ldir
    ; "m" (1 char)
    ld      a, 'm'
    ld      (de), a

    ; Clear row 19 pixel data (256 bytes) — shifted down 8px
    ld      hl, _scr_buf + 152 * 32
    ld      de, _scr_buf + 152 * 32 + 1
    ld      bc, 255
    ld      (hl), 0
    ldir

    ; Print to scr_buf at y=152 (row 19)
    ld      ix, _sl_buf
    ld      hl, _scr_buf + 152 * 32
    ld      c, 32
    call    print_msg_to_buf
    ret

_sl_template:
    defm    "Items collected "
_sl_time:
    defm    " Time "
_sl_buf:
    defs    32

; ============================================================
; DRAW_LIVES — Draw Willy sprites for remaining lives
; Drawn at y=168 of scr_buf (shifted down 8px)
; Each life is a 2-cell-wide Willy sprite in a cycling colour
; ============================================================
DRAW_LIVES:
    ld      a, (_LIVES)
    or      a
    ret     z

    ld      b, a            ; B = lives count
    ld      c, 0            ; C = x column

dl_loop:
    push    bc

    ; Dest in scr_buf: _scr_buf + 170*32 + column
    ld      a, c
    ld      e, a
    ld      d, 0
    ld      hl, _scr_buf + 168 * 32
    add     hl, de

    ; Source: _willy_sprites frame 0 (32 bytes, 16 rows × 2 bytes)
    ld      de, _willy_sprites

    ld      a, 16           ; 16 pixel rows
dl_row:
    push    af
    push    hl
    ld      a, (de)
    ld      (hl), a
    inc     de
    inc     hl
    ld      a, (de)
    ld      (hl), a
    inc     de
    pop     hl
    push    de
    ld      de, 32
    add     hl, de
    pop     de
    pop     af
    dec     a
    jr      nz, dl_row

    ; Set cycling colour attribute for this life sprite
    pop     bc              ; restore B=lives remaining, C=column
    ld      a, c
    srl     a               ; divide by 2 (sprite = 2 cells)
    inc     a               ; 1-based (avoid black)
    and     7
    or      a
    jr      nz, dl_col_ok
    inc     a
dl_col_ok:
    or      $40             ; BRIGHT
    push    bc
    ld      b, a            ; B = attr value
    ld      a, c
    ld      e, a
    ld      d, 0
    ; Set attrs at rows 21 and 22 (shifted down 10px)
    ld      hl, _attr_buf + 21 * 32
    add     hl, de
    ld      (hl), b
    inc     hl
    ld      (hl), b
    ld      hl, _attr_buf + 22 * 32
    add     hl, de
    ld      (hl), b
    inc     hl
    ld      (hl), b
    pop     bc

    ; Next life: column += 2
    ld      a, c
    add     a, 2
    ld      c, a

    dec     b
    jr      nz, dl_loop
    ret

; ============================================================
; DRAW_GODMODE — Show "GOD" at row 20, cols 29-31 when cheat is on.
; Edge-triggered: only draws/clears when cheat state changes.
; ============================================================
DRAW_GODMODE:
    ld      a, (_CHEAT)
    ld      hl, _dg_prev
    cp      (hl)
    ret     z               ; no change → skip
    ld      (hl), a         ; update previous state
    ; Mark status bar dirty so blit picks up the change
    push    af
    ld      a, 1
    ld      (_status_dirty), a
    pop     af
    or      a
    jr      z, dg_clear

    ; Print "GOD" at row 20 (y=160), cols 29-31
    ld      ix, dg_msg
    ld      hl, _scr_buf + 160 * 32 + 29
    ld      c, 3
    call    print_msg_to_buf

    ; Set bright red attribute for the 3 cells (rows 20-21)
    ld      a, $42          ; BRIGHT + INK 2 (red)
    ld      hl, _attr_buf + 20 * 32 + 29
    ld      (hl), a
    inc     hl
    ld      (hl), a
    inc     hl
    ld      (hl), a
    ld      hl, _attr_buf + 21 * 32 + 29
    ld      (hl), a
    inc     hl
    ld      (hl), a
    inc     hl
    ld      (hl), a
    ret

dg_clear:
    ; Clear the 3 columns at row 20 (8 pixel rows × 3 cols)
    ld      hl, _scr_buf + 160 * 32 + 29
    ld      b, 8
dg_clr_row:
    xor     a
    ld      (hl), a
    inc     hl
    ld      (hl), a
    inc     hl
    ld      (hl), a
    dec     hl
    dec     hl              ; back to col 29
    push    de
    ld      de, 32
    add     hl, de
    pop     de
    djnz    dg_clr_row
    ; Clear attributes
    xor     a
    ld      hl, _attr_buf + 20 * 32 + 29
    ld      (hl), a
    inc     hl
    ld      (hl), a
    inc     hl
    ld      (hl), a
    ld      hl, _attr_buf + 21 * 32 + 29
    ld      (hl), a
    inc     hl
    ld      (hl), a
    inc     hl
    ld      (hl), a
    ret

dg_msg:
    defm    "GOD"

    SECTION bss_compiler
_dg_prev:       defs 1       ; previous CHEAT state for edge detection
    SECTION code_graphics

; ============================================================
; DRAW_CREDITS — Write credits text directly to VRAM below the
; game area (y=235..250). This region is never touched by the
; blit, so the text persists across all screens.
; Two centred lines in green (colour 4).
;
; _font_data is below $8000, so we render each char to a
; scratch buffer (above $8000) first, then bank VRAM in to copy.
; ============================================================
DRAW_CREDITS:
    ; Line 1: "JET SET WILLY - TIKI 100" (24 chars, centred)
    ; y=235, x_byte=16 → VRAM = 235*128 + 16 = $7590
    ld      ix, cr_line1
    ld      hl, $7590
    ld      (cr_vram_ptr), hl
    ld      a, 24
    call    cr_print_line

    ; Line 2: "VERSION - ARCTIC RETRO" (22 chars, centred)
    ; y=243, x_byte=20 → VRAM = 243*128 + 20 = $7994
    ld      ix, cr_line2
    ld      hl, $7994
    ld      (cr_vram_ptr), hl
    ld      a, 22
    call    cr_print_line
    ret

; cr_print_line — Render text line to VRAM in green
; IX = text, A = char count, (cr_vram_ptr) = VRAM dest
cr_print_line:
    ld      (cr_count), a

cr_pl_char:
    ; --- Phase 1: Render font → scratch (VRAM NOT banked) ---
    ld      a, (ix+0)
    inc     ix
    sub     32
    jr      c, cr_space
    cp      96
    jr      nc, cr_space

    ; Look up font bitmap (below $8000, accessible now)
    ld      l, a
    ld      h, 0
    add     hl, hl
    add     hl, hl
    add     hl, hl          ; *8
    ld      de, _font_data
    add     hl, de          ; HL = font data ptr

    ; Render 8 rows × 4 bytes = 32 bytes into cr_scratch
    ld      de, cr_scratch
    ld      b, 8
cr_render_row:
    ld      a, (hl)
    inc     hl
    push    hl
    push    bc

    ld      c, a            ; C = font byte

    rlc     c
    sbc     a, a
    and     $04
    ld      b, a
    rlc     c
    sbc     a, a
    and     $40
    or      b
    ld      (de), a
    inc     de

    rlc     c
    sbc     a, a
    and     $04
    ld      b, a
    rlc     c
    sbc     a, a
    and     $40
    or      b
    ld      (de), a
    inc     de

    rlc     c
    sbc     a, a
    and     $04
    ld      b, a
    rlc     c
    sbc     a, a
    and     $40
    or      b
    ld      (de), a
    inc     de

    rlc     c
    sbc     a, a
    and     $04
    ld      b, a
    rlc     c
    sbc     a, a
    and     $40
    or      b
    ld      (de), a
    inc     de

    pop     bc
    pop     hl
    djnz    cr_render_row
    jr      cr_copy

cr_space:
    ; Clear scratch buffer (32 bytes of zero)
    ld      hl, cr_scratch
    ld      de, cr_scratch + 1
    ld      bc, 31
    ld      (hl), 0
    ldir

cr_copy:
    ; --- Phase 2: Copy scratch → VRAM (bank in) ---
    push    ix
    call    swapgfxbk

    ld      hl, cr_scratch
    ld      de, (cr_vram_ptr)
    ld      b, 8
cr_copy_row:
    ldi
    ldi
    ldi
    ldi                     ; copy 4 bytes
    ; Advance DE to next VRAM scanline (+124)
    push    hl
    ld      hl, 124
    add     hl, de
    ex      de, hl
    pop     hl
    djnz    cr_copy_row

    call    swapgfxbk1
    pop     ix

    ; Advance VRAM pointer by 4 (next char column)
    ld      hl, (cr_vram_ptr)
    ld      de, 4
    add     hl, de
    ld      (cr_vram_ptr), hl

    ld      a, (cr_count)
    dec     a
    ld      (cr_count), a
    jp      nz, cr_pl_char
    ret

cr_line1:
    defm    "JET SET WILLY - TIKI 100"
cr_line2:
    defm    "VERSION - ARCTIC RETRO"

    SECTION bss_graphics
cr_scratch:     defs 32     ; 8 rows × 4 bytes per char
cr_vram_ptr:    defs 2
cr_count:       defs 1

    SECTION code_graphics

; ============================================================
; fast_copy_32 — Semi-unrolled block copy, 32 bytes per iteration.
; HL = source, DE = dest, A = iteration count (32 bytes each).
; ~18 T/byte vs LDIR's 21 T/byte — saves ~15% on large copies.
; Destroys: AF, BC, DE, HL.
; ============================================================
fast_copy_32:
    push    af
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    pop     af
    dec     a
    jr      nz, fast_copy_32
    ret

; ============================================================
; print_msg_to_buf — Print text to screen buffer
; IX = message pointer, HL = screen buffer destination, C = length
; Uses ZX ROM font at address 0x3C00 (standard location).
; For TIKI/CP/M, we use an embedded minimal font.
; ============================================================
print_msg_to_buf:
    push    hl              ; save screen dest

pmb_char:
    ld      a, (ix+0)       ; get character
    inc     ix

    ; Compute font address: char * 8
    ; CP/M doesn't have ZX ROM, so we use a simple font
    ; Font base at _font_data, characters 32-127
    sub     32
    jr      c, pmb_space    ; unprintable → space
    cp      96
    jr      nc, pmb_space   ; out of range → space

    ld      l, a
    ld      h, 0
    add     hl, hl          ; *2
    add     hl, hl          ; *4
    add     hl, hl          ; *8
    ld      de, _font_data
    add     hl, de          ; HL = font bitmap address

    ; Copy 8 bytes of font data to screen buffer
    pop     de              ; DE = screen destination
    push    de
    ld      b, 8
pmb_copy:
    ld      a, (hl)
    ld      (de), a
    inc     hl
    ; DE += 32 (next row)
    ld      a, e
    add     a, 32
    ld      e, a
    jr      nc, pmb_nc
    inc     d
pmb_nc:
    djnz    pmb_copy

    ; Advance screen dest to next column
    pop     hl
    inc     hl
    push    hl

    dec     c
    jr      nz, pmb_char
    pop     hl
    ret

pmb_space:
    ; Space: just skip (buffer already zero)
    pop     hl
    inc     hl
    push    hl
    dec     c
    jr      nz, pmb_char
    pop     hl
    ret

; ============================================================
; Minimal 8×8 font — ASCII 32-127 (96 chars × 8 bytes = 768 bytes)
; Generated from standard 8×8 font bitmap.
; ============================================================
    SECTION rodata_compiler

_font_data:
    ; Space (32)
    defb $00,$00,$00,$00,$00,$00,$00,$00
    ; ! (33)
    defb $18,$18,$18,$18,$18,$00,$18,$00
    ; " (34)
    defb $6C,$6C,$00,$00,$00,$00,$00,$00
    ; # (35)
    defb $6C,$6C,$FE,$6C,$FE,$6C,$6C,$00
    ; $ (36)
    defb $18,$3E,$60,$3C,$06,$7C,$18,$00
    ; % (37)
    defb $00,$C6,$CC,$18,$30,$66,$C6,$00
    ; & (38)
    defb $38,$6C,$38,$76,$DC,$CC,$76,$00
    ; ' (39)
    defb $18,$18,$30,$00,$00,$00,$00,$00
    ; ( (40)
    defb $0C,$18,$30,$30,$30,$18,$0C,$00
    ; ) (41)
    defb $30,$18,$0C,$0C,$0C,$18,$30,$00
    ; * (42)
    defb $00,$66,$3C,$FF,$3C,$66,$00,$00
    ; + (43)
    defb $00,$18,$18,$7E,$18,$18,$00,$00
    ; , (44)
    defb $00,$00,$00,$00,$00,$18,$18,$30
    ; - (45)
    defb $00,$00,$00,$7E,$00,$00,$00,$00
    ; . (46)
    defb $00,$00,$00,$00,$00,$18,$18,$00
    ; / (47)
    defb $06,$0C,$18,$30,$60,$C0,$80,$00
    ; 0 (48)
    defb $7C,$C6,$CE,$D6,$E6,$C6,$7C,$00
    ; 1 (49)
    defb $18,$38,$18,$18,$18,$18,$7E,$00
    ; 2 (50)
    defb $3C,$66,$06,$1C,$30,$66,$7E,$00
    ; 3 (51)
    defb $3C,$66,$06,$1C,$06,$66,$3C,$00
    ; 4 (52)
    defb $1C,$3C,$6C,$CC,$FE,$0C,$1E,$00
    ; 5 (53)
    defb $7E,$62,$60,$3C,$06,$66,$3C,$00
    ; 6 (54)
    defb $3C,$66,$60,$7C,$66,$66,$3C,$00
    ; 7 (55)
    defb $7E,$66,$06,$0C,$18,$18,$18,$00
    ; 8 (56)
    defb $3C,$66,$66,$3C,$66,$66,$3C,$00
    ; 9 (57)
    defb $3C,$66,$66,$3E,$06,$66,$3C,$00
    ; : (58)
    defb $00,$00,$18,$00,$00,$18,$00,$00
    ; ; (59)
    defb $00,$00,$18,$00,$00,$18,$18,$30
    ; < (60)
    defb $0C,$18,$30,$60,$30,$18,$0C,$00
    ; = (61)
    defb $00,$00,$7E,$00,$7E,$00,$00,$00
    ; > (62)
    defb $30,$18,$0C,$06,$0C,$18,$30,$00
    ; ? (63)
    defb $3C,$66,$06,$0C,$18,$00,$18,$00
    ; @ (64)
    defb $7C,$C6,$DE,$DE,$DC,$C0,$7C,$00
    ; A (65)
    defb $18,$3C,$66,$66,$7E,$66,$66,$00
    ; B (66)
    defb $FC,$66,$66,$7C,$66,$66,$FC,$00
    ; C (67)
    defb $3C,$66,$C0,$C0,$C0,$66,$3C,$00
    ; D (68)
    defb $F8,$6C,$66,$66,$66,$6C,$F8,$00
    ; E (69)
    defb $FE,$62,$68,$78,$68,$62,$FE,$00
    ; F (70)
    defb $FE,$62,$68,$78,$68,$60,$F0,$00
    ; G (71)
    defb $3C,$66,$C0,$C0,$CE,$66,$3E,$00
    ; H (72)
    defb $66,$66,$66,$7E,$66,$66,$66,$00
    ; I (73)
    defb $7E,$18,$18,$18,$18,$18,$7E,$00
    ; J (74)
    defb $1E,$0C,$0C,$0C,$CC,$CC,$78,$00
    ; K (75)
    defb $E6,$66,$6C,$78,$6C,$66,$E6,$00
    ; L (76)
    defb $F0,$60,$60,$60,$62,$66,$FE,$00
    ; M (77)
    defb $C6,$EE,$FE,$FE,$D6,$C6,$C6,$00
    ; N (78)
    defb $C6,$E6,$F6,$DE,$CE,$C6,$C6,$00
    ; O (79)
    defb $38,$6C,$C6,$C6,$C6,$6C,$38,$00
    ; P (80)
    defb $FC,$66,$66,$7C,$60,$60,$F0,$00
    ; Q (81)
    defb $7C,$C6,$C6,$C6,$D6,$7C,$0E,$00
    ; R (82)
    defb $FC,$66,$66,$7C,$6C,$66,$E6,$00
    ; S (83)
    defb $3C,$66,$30,$18,$0C,$66,$3C,$00
    ; T (84)
    defb $7E,$5A,$18,$18,$18,$18,$3C,$00
    ; U (85)
    defb $66,$66,$66,$66,$66,$66,$3C,$00
    ; V (86)
    defb $66,$66,$66,$66,$66,$3C,$18,$00
    ; W (87)
    defb $C6,$C6,$C6,$D6,$FE,$EE,$C6,$00
    ; X (88)
    defb $C6,$C6,$6C,$38,$6C,$C6,$C6,$00
    ; Y (89)
    defb $66,$66,$66,$3C,$18,$18,$3C,$00
    ; Z (90)
    defb $FE,$C6,$8C,$18,$32,$66,$FE,$00
    ; [ (91)
    defb $3C,$30,$30,$30,$30,$30,$3C,$00
    ; \ (92)
    defb $C0,$60,$30,$18,$0C,$06,$02,$00
    ; ] (93)
    defb $3C,$0C,$0C,$0C,$0C,$0C,$3C,$00
    ; ^ (94)
    defb $10,$38,$6C,$C6,$00,$00,$00,$00
    ; _ (95)
    defb $00,$00,$00,$00,$00,$00,$00,$FE
    ; ` (96)
    defb $18,$18,$0C,$00,$00,$00,$00,$00
    ; a (97)
    defb $00,$00,$3C,$06,$3E,$66,$3B,$00
    ; b (98)
    defb $E0,$60,$7C,$66,$66,$66,$DC,$00
    ; c (99)
    defb $00,$00,$3C,$66,$60,$66,$3C,$00
    ; d (100)
    defb $1C,$0C,$3C,$6C,$CC,$CC,$76,$00
    ; e (101)
    defb $00,$00,$3C,$66,$7E,$60,$3C,$00
    ; f (102)
    defb $1C,$36,$30,$78,$30,$30,$78,$00
    ; g (103)
    defb $00,$00,$3B,$66,$66,$3E,$06,$7C
    ; h (104)
    defb $E0,$60,$6C,$76,$66,$66,$E6,$00
    ; i (105)
    defb $18,$00,$38,$18,$18,$18,$3C,$00
    ; j (106)
    defb $06,$00,$0E,$06,$06,$66,$66,$3C
    ; k (107)
    defb $E0,$60,$66,$6C,$78,$6C,$E6,$00
    ; l (108)
    defb $38,$18,$18,$18,$18,$18,$3C,$00
    ; m (109)
    defb $00,$00,$EC,$FE,$D6,$D6,$D6,$00
    ; n (110)
    defb $00,$00,$DC,$66,$66,$66,$66,$00
    ; o (111)
    defb $00,$00,$3C,$66,$66,$66,$3C,$00
    ; p (112)
    defb $00,$00,$DC,$66,$66,$7C,$60,$F0
    ; q (113)
    defb $00,$00,$76,$CC,$CC,$7C,$0C,$1E
    ; r (114)
    defb $00,$00,$DC,$76,$60,$60,$F0,$00
    ; s (115)
    defb $00,$00,$3E,$60,$3C,$06,$7C,$00
    ; t (116)
    defb $30,$30,$7C,$30,$30,$36,$1C,$00
    ; u (117)
    defb $00,$00,$66,$66,$66,$66,$3B,$00
    ; v (118)
    defb $00,$00,$66,$66,$66,$3C,$18,$00
    ; w (119)
    defb $00,$00,$C6,$D6,$D6,$FE,$6C,$00
    ; x (120)
    defb $00,$00,$C6,$6C,$38,$6C,$C6,$00
    ; y (121)
    defb $00,$00,$66,$66,$66,$3E,$06,$7C
    ; z (122)
    defb $00,$00,$7E,$4C,$18,$32,$7E,$00
    ; { (123)
    defb $0E,$18,$18,$70,$18,$18,$0E,$00
    ; | (124)
    defb $18,$18,$18,$00,$18,$18,$18,$00
    ; } (125)
    defb $70,$18,$18,$0E,$18,$18,$70,$00
    ; ~ (126)
    defb $76,$DC,$00,$00,$00,$00,$00,$00
    ; DEL (127) - copyright symbol
    defb $00,$7C,$C6,$C0,$C0,$C6,$7C,$00
