; TIKI JET SET WILLY — data.asm
; All static game data from original Jet Set Willy.
; Binary data extracted from jsw.asm disassembly.

    SECTION rodata_compiler

; ============================================================
; Room definitions — 61 rooms × 256 bytes = 15616 bytes
;
; Room layout (256 bytes each):
;   Bytes 0-127:   ROOMLAYOUT (2-bit packed tile IDs, 4 per byte)
;   Bytes 128-159: ROOMNAME (32 chars)
;   Bytes 160-168: Background tile (1 attr + 8 graphic bytes)
;   Bytes 169-177: Floor tile
;   Bytes 178-186: Wall tile
;   Bytes 187-195: Nasty tile
;   Bytes 196-204: Ramp tile
;   Bytes 205-213: Conveyor tile
;   Byte  214:     Conveyor direction
;   Bytes 215-216: Conveyor location (attr buffer offset)
;   Byte  217:     Conveyor length
;   Byte  218:     Ramp direction
;   Bytes 219-220: Ramp location (attr buffer offset)
;   Byte  221:     Ramp length
;   Byte  222:     Border colour
;   Bytes 223-224: Unused
;   Bytes 225-232: Item graphic (8 bytes)
;   Byte  233:     Room left
;   Byte  234:     Room right
;   Byte  235:     Room above
;   Byte  236:     Room below
;   Bytes 237-239: Unused
;   Bytes 240-255: Entity specs (8 × 2 bytes)
; ============================================================
    PUBLIC _rooms_data
_rooms_data:
    BINARY "src/data/rooms.bin"

; ============================================================
; Entity definitions — 128 entries × 8 bytes = 1024 bytes
; ============================================================
    PUBLIC _entitydefs
_entitydefs:
    BINARY "src/data/entitydefs.bin"

; ============================================================
; Guardian graphic data — 5376 bytes
; ============================================================
    PUBLIC _guardians
_guardians:
    BINARY "src/data/guardians.bin"

; ============================================================
; Willy sprite data — 8 frames × 32 bytes = 256 bytes
; ============================================================
    PUBLIC _willy_sprites
_willy_sprites:
    BINARY "src/data/willy.bin"

; ============================================================
; Maria sprite data — 4 frames × 32 bytes = 128 bytes
; ============================================================
    PUBLIC _maria_sprites
_maria_sprites:
    BINARY "src/data/maria.bin"

; ============================================================
; Toilet sprite data — 4 frames × 32 bytes = 128 bytes
; ============================================================
    PUBLIC _toilet_sprites
_toilet_sprites:
    BINARY "src/data/toilet.bin"

; ============================================================
; Item tables — 256 bytes each
; ============================================================
    PUBLIC _itemtable1
    PUBLIC _itemtable2
_itemtable1:
    BINARY "src/data/itemtable1.bin"
_itemtable2:
    BINARY "src/data/itemtable2.bin"

; ============================================================
; Rope animation table — 256 bytes
; ============================================================
    PUBLIC _ropeanim
_ropeanim:
    BINARY "src/data/ropeanim.bin"

; ============================================================
; Left-right movement table — 16 bytes
; ============================================================
    PUBLIC _lrmovement
_lrmovement:
    BINARY "src/data/lrmovement.bin"

; ============================================================
; Tune data
; ============================================================
    PUBLIC _themetune
    PUBLIC _gametune
_themetune:
    BINARY "src/data/themetune.bin"
_gametune:
    BINARY "src/data/gametune.bin"

; ============================================================
; Status bar attributes — 256 bytes
; ============================================================
    PUBLIC _attrslower
_attrslower:
    BINARY "src/data/attrslower.bin"

; ============================================================
; Title screen attributes — top 2/3 (512 bytes)
; ============================================================
    PUBLIC _attrsupper
_attrsupper:
    BINARY "src/data/attrsupper.bin"

; ============================================================
; Triangle UDGs — 4 × 8 bytes = 32 bytes
; ============================================================
    PUBLIC _triangles
_triangles:
    BINARY "src/data/triangles.bin"

; ============================================================
; Scrolling intro message — 256 bytes
; ============================================================
    PUBLIC _msgintro
_msgintro:
    BINARY "src/data/msgintro.bin"

; ============================================================
; Messages
; ============================================================
    PUBLIC _msg_status
    PUBLIC _msg_game
    PUBLIC _msg_over
    PUBLIC _msg_7am

_msg_status:
    defm "Items collected 000 Time 00:00 m"

_msg_game:
    defm "Game"

_msg_over:
    defm "Over"

_msg_7am:
    defm " 7:00a"
