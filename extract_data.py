#!/usr/bin/env python3
"""Extract binary game data from jsw.asm into .bin files for INCBIN."""

import re
import os
import struct

def parse_defb_line(line):
    """Parse a DEFB/DEFM/DEFS line and return bytes."""
    # Strip comments (but be careful with strings containing ';')
    # First handle DEFM with strings
    line = line.strip()
    
    # Match DEFB, DEFM, DEFS, DEFW
    m = re.match(r'\s*(DEFB|DEFM|DEFS|DEFW)\s+(.*)', line, re.IGNORECASE)
    if not m:
        return b''
    
    directive = m.group(1).upper()
    args_str = m.group(2)
    
    if directive == 'DEFS':
        # DEFS n - reserve n zero bytes
        args_str = re.sub(r'\s*;.*$', '', args_str)
        try:
            n = int(args_str.strip().split(',')[0].strip())
            return b'\x00' * n
        except:
            return b''
    
    if directive == 'DEFW':
        # DEFW - list of 16-bit words (little-endian)
        result = b''
        args_str = re.sub(r'\s*;.*$', '', args_str)
        for part in args_str.split(','):
            part = part.strip()
            if not part:
                continue
            try:
                val = parse_number(part)
                result += struct.pack('<H', val & 0xFFFF)
            except:
                pass
        return result
    
    if directive == 'DEFM':
        # DEFM "string" possibly followed by more bytes
        result = b''
        args_str = re.sub(r'\s*;.*$', '', args_str)
        # Extract quoted string
        m2 = re.match(r'"(.*?)"(.*)', args_str)
        if m2:
            s = m2.group(1)
            # Handle the copyright symbol (127)
            result += s.encode('ascii', errors='replace')
            rest = m2.group(2).strip()
            if rest.startswith(','):
                for part in rest[1:].split(','):
                    part = part.strip()
                    if part:
                        try:
                            result += bytes([parse_number(part)])
                        except:
                            pass
        return result
    
    # DEFB - list of byte values
    result = b''
    args_str = re.sub(r'\s*;.*$', '', args_str)
    
    for part in args_str.split(','):
        part = part.strip()
        if not part:
            continue
        try:
            val = parse_number(part)
            result += bytes([val & 0xFF])
        except:
            pass
    
    return result


def parse_number(s):
    """Parse a number from assembly (decimal, hex, binary)."""
    s = s.strip()
    if s.startswith('%'):
        return int(s[1:], 2)
    if s.startswith('$'):
        return int(s[1:], 16)
    if s.startswith('0x'):
        return int(s, 16)
    return int(s)


def extract_section(lines, start_line, end_line):
    """Extract binary data from assembly lines between start and end (1-indexed)."""
    result = b''
    for i in range(start_line - 1, min(end_line, len(lines))):
        line = lines[i]
        stripped = line.strip()
        if not stripped or stripped.startswith(';'):
            continue
        # Skip labels
        if re.match(r'^[A-Z_][A-Z0-9_]*:', stripped, re.IGNORECASE):
            # Label line - may have data after it
            after = re.sub(r'^[A-Z_][A-Z0-9_]*:\s*', '', stripped, flags=re.IGNORECASE)
            if after:
                result += parse_defb_line(after)
            continue
        if re.match(r'\s*(DEFB|DEFM|DEFS|DEFW)\s', stripped, re.IGNORECASE):
            result += parse_defb_line(stripped)
    return result


def find_label_line(lines, label):
    """Find the line number (1-indexed) of a label."""
    for i, line in enumerate(lines):
        if re.match(r'\s*' + re.escape(label) + r':', line):
            return i + 1
    return None


def find_room_lines(lines):
    """Find start/end line numbers for all room definitions."""
    rooms = []
    for i, line in enumerate(lines):
        m = re.match(r'^; Room (\d+):', line)
        if m:
            rooms.append((int(m.group(1)), i + 1))
    return rooms


def main():
    asmpath = r'c:\code\Tiki-JSW\jsw.asm'
    outdir = r'c:\code\Tiki-JSW\src\data'
    os.makedirs(outdir, exist_ok=True)
    
    with open(asmpath, 'r') as f:
        lines = f.readlines()
    
    print(f"Read {len(lines)} lines from jsw.asm")
    
    # =============================================
    # 1. Extract room definitions (61 rooms, 256 bytes each)
    # =============================================
    room_lines = find_room_lines(lines)
    print(f"Found {len(room_lines)} room definitions")
    
    all_rooms = b''
    for idx, (room_num, start) in enumerate(room_lines):
        # End is start of next room or end of room section
        if idx + 1 < len(room_lines):
            end = room_lines[idx + 1][1] - 1
        else:
            end = start + 100  # last room
        
        room_data = extract_section(lines, start, end)
        if len(room_data) != 256:
            print(f"  WARNING: Room {room_num} has {len(room_data)} bytes (expected 256)")
            # Pad or truncate
            if len(room_data) < 256:
                room_data += b'\x00' * (256 - len(room_data))
            else:
                room_data = room_data[:256]
        
        all_rooms += room_data
        print(f"  Room {room_num}: {len(room_data)} bytes, name='{room_data[128:160].decode('ascii', errors='replace').strip()}'")
    
    with open(os.path.join(outdir, 'rooms.bin'), 'wb') as f:
        f.write(all_rooms)
    print(f"Wrote rooms.bin: {len(all_rooms)} bytes ({len(all_rooms)//256} rooms)")
    
    # =============================================
    # 2. Extract Willy sprites (MANDAT) - 8 frames × 32 bytes = 256 bytes
    # =============================================
    mandat_line = find_label_line(lines, 'MANDAT')
    if mandat_line:
        # MANDAT to WILLYR2 spans 8 frames of 32 bytes each
        # Each frame: 16 rows × 2 bytes = 32 bytes
        # Total 8 frames = 256 bytes
        mandat_data = extract_section(lines, mandat_line, mandat_line + 30)
        print(f"MANDAT: {len(mandat_data)} bytes at line {mandat_line}")
        with open(os.path.join(outdir, 'willy.bin'), 'wb') as f:
            f.write(mandat_data)
    
    # =============================================
    # 3. Extract entity definitions (ENTITYDEFS)
    # 128 entries × 8 bytes = 1024 bytes (entity 0 through 127)
    # ENTITY127 is 7 bytes + FIRSTITEM (1 byte) = 8 bytes
    # =============================================
    entitydefs_line = find_label_line(lines, 'ENTITYDEFS')
    firstitem_line = find_label_line(lines, 'FIRSTITEM')
    if entitydefs_line and firstitem_line:
        # Extract from ENTITYDEFS to FIRSTITEM (inclusive - FIRSTITEM is the 
        # last byte of ENTITY127's 8-byte slot)
        entitydefs_data = extract_section(lines, entitydefs_line, firstitem_line + 2)
        print(f"ENTITYDEFS: {len(entitydefs_data)} bytes (expected 1024)")
        if len(entitydefs_data) != 1024:
            print(f"  WARNING: got {len(entitydefs_data)} bytes, padding/truncating to 1024")
            entitydefs_data = (entitydefs_data + b'\x00' * 1024)[:1024]
        with open(os.path.join(outdir, 'entitydefs.bin'), 'wb') as f:
            f.write(entitydefs_data)
    
    # =============================================
    # 4. Extract guardian graphics (GUARDIANS to room data)
    # Also extract flying pig sprites
    # =============================================
    guardians_line = find_label_line(lines, 'GUARDIANS')
    if guardians_line:
        room0_line = room_lines[0][1] if room_lines else guardians_line + 500
        guardians_data = extract_section(lines, guardians_line, room0_line - 1)
        print(f"GUARDIANS: {len(guardians_data)} bytes")
        with open(os.path.join(outdir, 'guardians.bin'), 'wb') as f:
            f.write(guardians_data)
    
    # =============================================
    # 5. Extract item tables (ITEMTABLE1, ITEMTABLE2)
    # =============================================
    itemtable1_line = find_label_line(lines, 'ITEMTABLE1')
    itemtable2_line = find_label_line(lines, 'ITEMTABLE2')
    if itemtable1_line and itemtable2_line:
        # ITEMTABLE1: 256 bytes (173 unused + 83 item entries)
        itemtable1_data = extract_section(lines, itemtable1_line, itemtable2_line - 1)
        # ITEMTABLE2: 256 bytes
        # Find end of ITEMTABLE2
        itemtable2_end = itemtable2_line + 100
        itemtable2_data = extract_section(lines, itemtable2_line, itemtable2_end)
        print(f"ITEMTABLE1: {len(itemtable1_data)} bytes")
        print(f"ITEMTABLE2: {len(itemtable2_data)} bytes")
        # Pad to 256 bytes each
        itemtable1_data = (itemtable1_data + b'\x00' * 256)[:256]
        itemtable2_data = (itemtable2_data + b'\x00' * 256)[:256]
        with open(os.path.join(outdir, 'itemtable1.bin'), 'wb') as f:
            f.write(itemtable1_data)
        with open(os.path.join(outdir, 'itemtable2.bin'), 'wb') as f:
            f.write(itemtable2_data)
    
    # =============================================
    # 6. Extract rope animation table (ROPEANIM)
    # =============================================
    ropeanim_line = find_label_line(lines, 'ROPEANIM')
    if ropeanim_line:
        # 256 bytes total
        begin_line = find_label_line(lines, 'BEGIN')
        end = begin_line - 1 if begin_line else ropeanim_line + 40
        ropeanim_data = extract_section(lines, ropeanim_line, end)
        print(f"ROPEANIM: {len(ropeanim_data)} bytes")
        with open(os.path.join(outdir, 'ropeanim.bin'), 'wb') as f:
            f.write(ropeanim_data)
    
    # =============================================
    # 7. Extract left-right movement table (16 bytes)
    # =============================================
    lr_line = find_label_line(lines, 'LRMOVEMENT')
    tri_line = find_label_line(lines, 'TRIANGLE0')
    if lr_line:
        # 16 bytes: 4 groups of 4 entries
        end = tri_line - 1 if tri_line else lr_line + 40
        lrdata = extract_section(lines, lr_line, end)
        print(f"LRMOVEMENT: {len(lrdata)} bytes (expected 16)")
        lrdata = (lrdata + b'\x00' * 16)[:16]
        with open(os.path.join(outdir, 'lrmovement.bin'), 'wb') as f:
            f.write(lrdata)
    
    # =============================================
    # 8. Extract tune data
    # =============================================
    theme_line = find_label_line(lines, 'THEMETUNE')
    game_tune_line = find_label_line(lines, 'GAMETUNE')
    if theme_line:
        # Find end (GAMETUNE comes after THEMETUNE)
        theme_data = extract_section(lines, theme_line, game_tune_line - 1 if game_tune_line else theme_line + 10)
        print(f"THEMETUNE: {len(theme_data)} bytes")
        with open(os.path.join(outdir, 'themetune.bin'), 'wb') as f:
            f.write(theme_data)
    if game_tune_line:
        # 64 bytes
        gametune_data = extract_section(lines, game_tune_line, game_tune_line + 10)
        print(f"GAMETUNE: {len(gametune_data)} bytes")
        with open(os.path.join(outdir, 'gametune.bin'), 'wb') as f:
            f.write(gametune_data)
    
    # =============================================
    # 9. Extract messages
    # =============================================
    for label in ['MSG_INTRO', 'MSG_STATUS', 'MSG_GAME', 'MSG_OVER', 'MSG_ITEMS', 'MSG_CURTIME', 'MSG_7AM']:
        label_line = find_label_line(lines, label)
        if label_line:
            msg_data = extract_section(lines, label_line, label_line + 5)
            print(f"{label}: {len(msg_data)} bytes = '{msg_data.decode('ascii', errors='replace')}'")
    
    # =============================================
    # 10. Extract triangle UDGs
    # =============================================
    tri_line = find_label_line(lines, 'TRIANGLE0')
    if tri_line:
        tri_data = extract_section(lines, tri_line, tri_line + 10)
        print(f"TRIANGLE UDGs: {len(tri_data)} bytes")
    
    # =============================================
    # 11. Extract WRITETYPER data
    # =============================================
    wt_line = find_label_line(lines, 'WRITETYPER')
    if wt_line:
        wt_data = extract_section(lines, wt_line - 2, wt_line + 15)
        print(f"WRITETYPER: {len(wt_data)} bytes")
    
    # =============================================
    # 12. Extract FIRSTITEM
    # =============================================
    fi_line = find_label_line(lines, 'FIRSTITEM')
    if fi_line:
        fi_data = extract_section(lines, fi_line, fi_line + 2)
        print(f"FIRSTITEM: value={fi_data[0] if fi_data else 'N/A'}")
    
    print("\nExtraction complete!")
    
    # =============================================
    # 13. Extract Maria sprites (4 frames × 32 bytes = 128 bytes)
    # =============================================
    maria_line = find_label_line(lines, 'MARIA0')
    mandat_start = find_label_line(lines, 'MANDAT')
    if maria_line and mandat_start:
        maria_data = extract_section(lines, maria_line, mandat_start - 1)
        print(f"MARIA: {len(maria_data)} bytes")
        with open(os.path.join(outdir, 'maria.bin'), 'wb') as f:
            f.write(maria_data)
    
    # =============================================
    # 14. Extract ATTRSLOWER (256 bytes)
    # =============================================
    attrs_line = find_label_line(lines, 'ATTRSLOWER')
    numkeys_line = find_label_line(lines, 'NUMBERKEYS')
    if attrs_line and numkeys_line:
        attrs_data = extract_section(lines, attrs_line, numkeys_line - 1)
        print(f"ATTRSLOWER: {len(attrs_data)} bytes")
        with open(os.path.join(outdir, 'attrslower.bin'), 'wb') as f:
            f.write(attrs_data)
    
    # =============================================
    # 15. Extract NUMBERKEYS (4 × 16 = 64 bytes)
    # =============================================
    codeattrs_line = find_label_line(lines, 'CODEATTRS')
    if numkeys_line and codeattrs_line:
        numkeys_data = extract_section(lines, numkeys_line, codeattrs_line - 1)
        print(f"NUMBERKEYS: {len(numkeys_data)} bytes")
    
    print("\nAll extractions done!")


if __name__ == '__main__':
    main()
