; TIKI JET SET WILLY — screen.asm
; Low-level VRAM routines for TIKI-100 mode 3 (256x256, 16 colours, 4bpp).
;
; VRAM layout:
;   128 bytes per scanline, 256 scanlines = 32768 bytes
;   2 pixels per byte: bits 3-0 = left (even x), bits 7-4 = right (odd x)
;   Byte address = y * 128 + x / 2
;
; All routines in SECTION code_graphics (above $8000) so they remain
; accessible when VRAM is banked into $0000-$7FFF.

    SECTION code_graphics

    PUBLIC  _vid_clear_asm
    PUBLIC  _vid_plot_gfx
    PUBLIC  _vid_hline_gfx
    PUBLIC  _vid_fill_rect_gfx
    PUBLIC  _vid_begin_vram_asm
    PUBLIC  _vid_end_vram_asm

    EXTERN  swapgfxbk
    EXTERN  swapgfxbk1

; ============================================================
; Global parameter block for C -> ASM communication
; ============================================================
    SECTION bss_graphics

    PUBLIC  _gfx_x1
    PUBLIC  _gfx_y1
    PUBLIC  _gfx_x2
    PUBLIC  _gfx_y2
    PUBLIC  _gfx_colour
    PUBLIC  _gfx_width
    PUBLIC  _gfx_height

_gfx_x1:       defs 2
_gfx_y1:       defs 2
_gfx_x2:       defs 2
_gfx_y2:       defs 2
_gfx_colour:   defs 1
_gfx_width:    defs 1
_gfx_height:   defs 1

; Scratch for hline
_hl_base:      defs 2
_hl_x1:        defs 1
_hl_x2:        defs 1
_hl_colbyte:   defs 1
_hl_colnib:    defs 1

    SECTION code_graphics

; ============================================================
; vid_clear_asm — zero all 32K VRAM (black screen)
; ============================================================
_vid_clear_asm:
    call    swapgfxbk
    ld      hl, 0
    ld      de, 1
    ld      bc, 32767
    ld      (hl), 0
    ldir
    call    swapgfxbk1
    ret

; ============================================================
; vid_plot_gfx — plot single pixel
; Params: _gfx_x1, _gfx_y1, _gfx_colour
; ============================================================
_vid_plot_gfx:
    ld      hl, (_gfx_y1)
    ld      a, h
    or      a
    ret     nz              ; y >= 256
    ld      d, l            ; D = y

    ld      hl, (_gfx_x1)
    ld      a, h
    or      a
    ret     nz              ; x >= 256
    ld      e, l            ; E = x

    ld      a, (_gfx_colour)
    ld      c, a

    ; VRAM address = y * 128 + x / 2
    ld      a, d
    srl     a
    ld      h, a
    ld      a, d
    rrca
    and     $80
    ld      l, a
    ld      a, e
    srl     a
    add     a, l
    ld      l, a
    jr      nc, plot_noc
    inc     h
plot_noc:
    call    swapgfxbk
    bit     0, e
    jr      nz, plot_odd
    ; Even pixel: low nibble
    ld      a, c
    and     $0F
    ld      b, a
    ld      a, (hl)
    and     $F0
    or      b
    ld      (hl), a
    call    swapgfxbk1
    ret
plot_odd:
    ; Odd pixel: high nibble
    ld      a, c
    rlca
    rlca
    rlca
    rlca
    and     $F0
    ld      b, a
    ld      a, (hl)
    and     $0F
    or      b
    ld      (hl), a
    call    swapgfxbk1
    ret

; ============================================================
; vid_hline_gfx — fast horizontal line (3-phase: left partial,
;   middle full bytes, right partial)
; Params: _gfx_x1, _gfx_x2, _gfx_y1, _gfx_colour
; ============================================================
_vid_hline_gfx:
    ld      hl, (_gfx_y1)
    ld      a, h
    or      a
    ret     nz

    ; Compute scanline base: y * 128
    ld      a, l
    srl     a
    ld      h, a
    ld      a, (_gfx_y1)
    rrca
    and     $80
    ld      l, a
    ld      (_hl_base), hl

    ; Sort x1, x2
    ld      a, (_gfx_x1)
    ld      b, a
    ld      a, (_gfx_x2)
    ld      c, a
    ld      a, b
    cp      c
    jr      c, hl_sorted
    jr      z, hl_sorted
    ld      b, c
    ld      c, a
hl_sorted:
    ld      a, b
    ld      (_hl_x1), a
    ld      a, c
    ld      (_hl_x2), a

    ; Build colour bytes
    ld      a, (_gfx_colour)
    and     $0F
    ld      (_hl_colnib), a
    ld      b, a
    rlca
    rlca
    rlca
    rlca
    or      b
    ld      (_hl_colbyte), a

    call    swapgfxbk
    call    hline_raw_body
    call    swapgfxbk1
    ret

; ---- hline_raw_body: draws hline with VRAM already banked in ----
hline_raw_body:
    ; Phase 1: Left partial byte (x1 odd)
    ld      a, (_hl_x1)
    bit     0, a
    jr      z, hl_no_left

    srl     a
    ld      hl, (_hl_base)
    add     a, l
    ld      l, a
    jr      nc, hl_lp_noc
    inc     h
hl_lp_noc:
    ld      a, (_hl_colbyte)
    and     $F0
    ld      b, a
    ld      a, (hl)
    and     $0F
    or      b
    ld      (hl), a

    ld      a, (_hl_x1)
    inc     a
    ld      (_hl_x1), a
    ld      b, a
    ld      a, (_hl_x2)
    cp      b
    jp      c, hl_done_raw

hl_no_left:
    ; Phase 3: Right partial byte (x2 even)
    ld      a, (_hl_x2)
    bit     0, a
    jr      nz, hl_no_right

    srl     a
    ld      hl, (_hl_base)
    add     a, l
    ld      l, a
    jr      nc, hl_rp_noc
    inc     h
hl_rp_noc:
    ld      a, (_hl_colnib)
    ld      b, a
    ld      a, (hl)
    and     $F0
    or      b
    ld      (hl), a

    ld      a, (_hl_x2)
    dec     a
    ld      (_hl_x2), a
    ld      b, a
    ld      a, (_hl_x1)
    ld      c, a
    ld      a, b
    cp      c
    jp      c, hl_done_raw

hl_no_right:
    ; Phase 2: Middle full bytes
    ld      a, (_hl_x1)
    srl     a
    ld      c, a

    ld      a, (_hl_x2)
    srl     a
    sub     c
    inc     a
    ld      b, a

    ld      hl, (_hl_base)
    ld      a, c
    add     a, l
    ld      l, a
    jr      nc, hl_mid_noc
    inc     h
hl_mid_noc:
    ld      a, (_hl_colbyte)

hl_fill:
    ld      (hl), a
    inc     hl
    djnz    hl_fill

hl_done_raw:
    ret

; ---- hline_raw: hline with VRAM already banked in ----
; Params already in _gfx_x1, _gfx_y1, _gfx_x2, _gfx_colour.
hline_raw:
    ld      hl, (_gfx_y1)
    ld      a, h
    or      a
    ret     nz
    ld      a, l
    srl     a
    ld      h, a
    ld      a, (_gfx_y1)
    rrca
    and     $80
    ld      l, a
    ld      (_hl_base), hl
    ld      a, (_gfx_x1)
    ld      b, a
    ld      a, (_gfx_x2)
    ld      c, a
    ld      a, b
    cp      c
    jr      c, hlr_sorted
    jr      z, hlr_sorted
    ld      b, c
    ld      c, a
hlr_sorted:
    ld      a, b
    ld      (_hl_x1), a
    ld      a, c
    ld      (_hl_x2), a
    ld      a, (_gfx_colour)
    and     $0F
    ld      (_hl_colnib), a
    ld      b, a
    rlca
    rlca
    rlca
    rlca
    or      b
    ld      (_hl_colbyte), a
    jp      hline_raw_body

; ---- fill_rect_raw: filled rect, VRAM already banked in ----
; Params: _gfx_x1, _gfx_y1, _gfx_width, _gfx_height, _gfx_colour
    PUBLIC fill_rect_raw
fill_rect_raw:
    ld      hl, (_gfx_x1)
    ld      a, (_gfx_width)
    dec     a
    add     a, l
    ld      l, a
    ld      a, 0
    adc     a, h
    ld      h, a
    ld      (_gfx_x2), hl
    ld      a, (_gfx_height)
    ld      b, a
    or      a
    ret     z
frr_loop:
    push    bc
    call    hline_raw
    pop     bc
    ld      hl, (_gfx_y1)
    inc     hl
    ld      (_gfx_y1), hl
    ld      a, h
    or      a
    ret     nz
    djnz    frr_loop
    ret

; ============================================================
; vid_fill_rect_gfx — fast filled rectangle (with bank switch)
; Params: _gfx_x1, _gfx_y1, _gfx_width, _gfx_height, _gfx_colour
; ============================================================
_vid_fill_rect_gfx:
    ld      hl, (_gfx_x1)
    ld      a, (_gfx_width)
    dec     a
    add     a, l
    ld      l, a
    ld      a, 0
    adc     a, h
    ld      h, a
    ld      (_gfx_x2), hl

    ld      a, (_gfx_height)
    ld      b, a
    or      a
    ret     z

    call    swapgfxbk
fr_loop:
    push    bc
    call    hline_raw
    pop     bc
    ld      hl, (_gfx_y1)
    inc     hl
    ld      (_gfx_y1), hl
    ld      a, h
    or      a
    jr      nz, fr_done
    djnz    fr_loop
fr_done:
    call    swapgfxbk1
    ret

; ============================================================
; vid_begin_vram / vid_end_vram — bracket for batched VRAM ops
; ============================================================
_vid_begin_vram_asm:
    call    swapgfxbk
    ret

_vid_end_vram_asm:
    call    swapgfxbk1
    ret

; ============================================================
; Frame counter & vsync ISR
; CP/M interrupt handler at $F057 is patched to jump to our
; tiny ISR that increments a frame counter.
; ============================================================
    SECTION bss_graphics

    PUBLIC  _frame_counter
_frame_counter:  defs 1
_saved_f057:     defs 3

    SECTION code_graphics

    PUBLIC  _wait_vsync_asm
    PUBLIC  _vsync_init_asm
    PUBLIC  _vsync_shutdown_asm

; ISR — increment frame counter
_frame_isr:
    push    af
    ld      a, (_frame_counter)
    inc     a
    ld      (_frame_counter), a
    pop     af
    ret

; Install ISR: save original $F057-$F059, patch with JP _frame_isr
_vsync_init_asm:
    ld      a, ($F057)
    ld      (_saved_f057), a
    ld      a, ($F058)
    ld      (_saved_f057+1), a
    ld      a, ($F059)
    ld      (_saved_f057+2), a
    ld      a, $C3              ; JP opcode
    ld      ($F057), a
    ld      hl, _frame_isr
    ld      ($F058), hl
    xor     a
    ld      (_frame_counter), a
    ret

; Restore original bytes at $F057
_vsync_shutdown_asm:
    ld      a, (_saved_f057)
    ld      ($F057), a
    ld      a, (_saved_f057+1)
    ld      ($F058), a
    ld      a, (_saved_f057+2)
    ld      ($F059), a
    ret

; Wait until frame_counter changes (spin-wait, ~50 Hz)
_wait_vsync_asm:
    ld      a, (_frame_counter)
_wv_loop:
    ld      b, a
    ld      a, (_frame_counter)
    cp      b
    jr      z, _wv_loop
    ret
