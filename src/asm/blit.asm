; TIKI JET SET WILLY — blit.asm
; Convert ZX Spectrum-format screen buffer (1bpp) + attribute buffer
; to TIKI-100 4bpp VRAM (mode 3).
;
; _scr_buf is in bss_graphics (above $8000) so it remains accessible
; while VRAM is banked into $0000-$7FFF. This allows a SINGLE bank
; switch per frame — no per-row copy/swap overhead.
;
; _attr_buf is in bss_compiler but also above $8000, so also accessible.

    SECTION code_graphics

    PUBLIC  _blit_screen
    PUBLIC  _blit_game
    PUBLIC  _blit_init

    EXTERN  swapgfxbk
    EXTERN  swapgfxbk1

; ============================================================
; Buffers
; ============================================================
    SECTION bss_graphics

    PUBLIC  _scr_buf
    PUBLIC  _attr_buf

_scr_buf:   defs 6144       ; 256x192 at 1bpp (above $8000 — VRAM-safe)
    ALIGN 32
_attr_buf:  defs 768        ; 32x24 colour attributes (above $8000 — VRAM-safe)

    SECTION code_graphics

; ============================================================
; Attribute lookup table: 256 entries × 2 bytes = 512 bytes
; Entry[attr] = { inkpair, pappair }
; Eliminates per-cell colour decode overhead.
; ============================================================
_attr_lut:
    defs    512

; ZX → TIKI colour mapping (used by init only)
_zx_to_tiki:
    defb    0, 1, 4, 5, 2, 3, 6, 7     ; normal
    defb    0, 9, 12, 13, 10, 11, 14, 15 ; bright

; ============================================================
; _blit_init — Build the 256-entry attribute lookup table
; Call once at startup before any blitting.
; ============================================================
_blit_init:
    ld      hl, _attr_lut
    ld      c, 0            ; attr byte 0..255
bi_loop:
    ld      a, c
    ; bright: bit 6 → offset 0 or 8
    ld      b, a
    and     $40
    rrca
    rrca
    rrca
    ld      d, a            ; D = 0 or 8

    ; INK pair
    ld      a, b
    and     $07
    or      d
    push    hl
    push    bc
    ld      e, a
    ld      d, 0
    ld      hl, _zx_to_tiki
    add     hl, de
    ld      a, (hl)
    pop     bc
    pop     hl
    ld      e, a
    rlca
    rlca
    rlca
    rlca
    or      e
    ld      (hl), a         ; inkpair
    inc     hl

    ; PAPER pair
    ld      a, b
    and     $38
    rrca
    rrca
    rrca
    or      d
    push    hl
    push    bc
    ld      e, a
    ld      d, 0
    ld      hl, _zx_to_tiki
    add     hl, de
    ld      a, (hl)
    pop     bc
    pop     hl
    ld      e, a
    rlca
    rlca
    rlca
    rlca
    or      e
    ld      (hl), a         ; pappair
    inc     hl

    inc     c
    jr      nz, bi_loop
    ret

; ============================================================
; _blit_game — blit 16 game rows + conditionally blit status rows
; _blit_screen — blit all 24 rows (forced, no hash-skip)
;
; Single bank switch per frame. All source data above $8000.
; ============================================================
    EXTERN  _status_dirty

_blit_game:
    ld      a, 1
    ld      (bs_skip_en), a     ; enable hash-skip
    ld      a, 16               ; game area only (rows 0-15)
    jr      bs_start
_blit_screen:
    xor     a
    ld      (bs_skip_en), a     ; disable hash-skip (force full blit)
    ld      a, 24
bs_start:
    ld      (bs_row_max), a

    call    swapgfxbk       ; bank VRAM in once

    ld      hl, _scr_buf
    ld      (bs_scr_ptr), hl
    ld      hl, _attr_buf
    ld      (bs_attr_ptr), hl
    ld      hl, 0
    ld      (bs_vram_ptr), hl
    ld      hl, _cell_hash
    ld      (bs_hash_ptr), hl
    xor     a
    ld      (bs_cell_row), a

bs_row_loop:
    xor     a
    ld      (bs_cell_col), a

bs_col_loop:
    ; === HASH CHECK: skip unchanged cells ===
    ; Read attr byte for this cell
    ld      hl, (bs_attr_ptr)
    ld      a, (bs_cell_col)
    ld      e, a
    ld      d, 0
    add     hl, de
    ld      a, (hl)         ; attribute byte
    ld      b, a            ; B = attr byte (preserved for LUT)

    ; XOR-rotate hash: attr RLCA XOR row0 RLCA XOR row1 ...
    ; RLCA between XORs makes hash position-sensitive,
    ; preventing collisions when rows are swapped/rotated
    ; (e.g. toilet animation frames).
    ld      hl, (bs_scr_ptr)
    add     hl, de          ; HL = first screen byte (DE = col offset)
    xor     (hl)
    ld      de, 32
    rlca
    add     hl, de
    xor     (hl)
    rlca
    add     hl, de
    xor     (hl)
    rlca
    add     hl, de
    xor     (hl)
    rlca
    add     hl, de
    xor     (hl)
    rlca
    add     hl, de
    xor     (hl)
    rlca
    add     hl, de
    xor     (hl)
    rlca
    add     hl, de
    xor     (hl)
    ; A = cell hash

    ; Update hash buffer and optionally skip if unchanged
    ld      c, a            ; C = hash
    ld      a, (bs_cell_col)
    ld      e, a
    ld      d, 0
    ld      hl, (bs_hash_ptr)
    add     hl, de          ; HL = &hash[row][col]
    ld      a, (bs_skip_en)
    or      a
    jr      z, bs_hash_store ; full blit mode → just store hash

    ; Compare hash: skip cell if unchanged
    ld      a, c
    cp      (hl)
    jp      z, bs_next_col  ; VRAM already correct → skip cell
    ld      (hl), a         ; store new hash
    jr      bs_do_blit

bs_hash_store:
    ld      a, c
    ld      (hl), a         ; store hash (no comparison)

bs_do_blit:
    ; --- Fast attribute decode via LUT ---
    ld      l, b            ; B = attr byte from hash check
    ld      h, 0
    add     hl, hl          ; ×2
    ld      de, _attr_lut
    add     hl, de
    ld      a, (hl)         ; inkpair
    ld      (bs_ink_reg), a
    inc     hl
    ld      a, (hl)         ; pappair
    ld      (bs_pap_reg), a
    ld      c, a
    ld      a, (bs_ink_reg)
    xor     c
    ld      (bs_diff), a

    ; Source: _scr_buf + row_offset + col
    ld      hl, (bs_scr_ptr)
    ld      a, (bs_cell_col)
    ld      e, a
    ld      d, 0
    add     hl, de
    ex      de, hl          ; DE = source

    ; Dest: VRAM
    ld      hl, (bs_vram_ptr)
    ld      a, (bs_cell_col)
    rlca
    rlca
    and     $FC
    ld      c, a
    ld      b, 0
    add     hl, bc          ; HL = VRAM dest

    ; 8 pixel rows
    ld      b, 8

bs_pixrow_loop:
    ld      a, (de)

    ; Fast path: all paper ($00)
    or      a
    jr      nz, bs_not_pap
    ld      a, (bs_pap_reg)
    ld      (hl), a
    inc     hl
    ld      (hl), a
    inc     hl
    ld      (hl), a
    inc     hl
    ld      (hl), a
    jr      bs_next_row

bs_not_pap:
    ; Fast path: all ink ($FF)
    inc     a
    jr      nz, bs_mixed
    ld      a, (bs_ink_reg)
    ld      (hl), a
    inc     hl
    ld      (hl), a
    inc     hl
    ld      (hl), a
    inc     hl
    ld      (hl), a
    jr      bs_next_row

bs_mixed:
    dec     a
    ld      c, a
    push    de
    push    bc              ; save row counter in B
    ld      a, (bs_diff)
    ld      b, a
    ld      a, (bs_pap_reg)
    ld      d, a

    rlc     c
    sbc     a, a
    and     b
    xor     d
    and     $0F
    ld      e, a
    rlc     c
    sbc     a, a
    and     b
    xor     d
    and     $F0
    or      e
    ld      (hl), a
    inc     hl

    rlc     c
    sbc     a, a
    and     b
    xor     d
    and     $0F
    ld      e, a
    rlc     c
    sbc     a, a
    and     b
    xor     d
    and     $F0
    or      e
    ld      (hl), a
    inc     hl

    rlc     c
    sbc     a, a
    and     b
    xor     d
    and     $0F
    ld      e, a
    rlc     c
    sbc     a, a
    and     b
    xor     d
    and     $F0
    or      e
    ld      (hl), a
    inc     hl

    rlc     c
    sbc     a, a
    and     b
    xor     d
    and     $0F
    ld      e, a
    rlc     c
    sbc     a, a
    and     b
    xor     d
    and     $F0
    or      e
    ld      (hl), a

    pop     bc              ; restore row counter
    pop     de              ; restore source

bs_next_row:
    ; Advance VRAM: +125 (start+3 → start+128)
    push    bc
    ld      bc, 125
    add     hl, bc
    pop     bc
    ; Advance source: DE += 32
    ld      a, e
    add     a, 32
    ld      e, a
    jr      nc, bs_nr_nc
    inc     d
bs_nr_nc:
    dec     b
    jp      nz, bs_pixrow_loop

bs_next_col:
    ; Next column
    ld      a, (bs_cell_col)
    inc     a
    ld      (bs_cell_col), a
    cp      32
    jp      nz, bs_col_loop

    ; Next row
    ld      a, (bs_cell_row)
    inc     a
    ld      (bs_cell_row), a
    ld      hl, bs_row_max
    cp      (hl)
    jr      z, bs_done

    ld      hl, (bs_scr_ptr)
    ld      bc, 256
    add     hl, bc
    ld      (bs_scr_ptr), hl

    ld      hl, (bs_attr_ptr)
    ld      bc, 32
    add     hl, bc
    ld      (bs_attr_ptr), hl

    ld      hl, (bs_vram_ptr)
    ld      bc, 1024
    add     hl, bc
    ld      (bs_vram_ptr), hl

    ld      hl, (bs_hash_ptr)
    ld      bc, 32
    add     hl, bc
    ld      (bs_hash_ptr), hl

    jp      bs_row_loop

bs_done:
    ; If we only blitted 16 rows, check if status area needs updating
    ld      a, (bs_row_max)
    cp      24
    jr      z, bs_truly_done    ; full blit already done
    ld      a, (_status_dirty)
    or      a
    jr      z, bs_truly_done    ; status clean → skip
    xor     a
    ld      (_status_dirty), a  ; clear dirty flag
    ld      a, 1
    ld      (bs_skip_en), a     ; hash-skip for status rows too
    ld      a, 24
    ld      (bs_row_max), a     ; extend to 24 rows
    jp      bs_row_loop         ; continue from row 16 (pointers already set)

bs_truly_done:
    call    swapgfxbk1      ; unbank VRAM once
    ret

; ============================================================
; Local variables (in bss_graphics)
; ============================================================
    SECTION bss_graphics

bs_cell_row:    defs 1
bs_cell_col:    defs 1
bs_ink_reg:     defs 1
bs_pap_reg:     defs 1
bs_diff:        defs 1
bs_row_max:     defs 1
bs_skip_en:     defs 1
bs_vram_ptr:    defs 2
bs_scr_ptr:     defs 2
bs_attr_ptr:    defs 2
bs_hash_ptr:    defs 2
_cell_hash:     defs 768        ; 24 × 32 cell hash buffer for skip detection
