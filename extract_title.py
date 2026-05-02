#!/usr/bin/env python3
"""Extract title screen data from jsw.asm."""

import re
import os

def parse_defb_line(line):
    line = line.strip()
    m = re.match(r'\s*(DEFB|DEFM)\s+(.*)', line, re.IGNORECASE)
    if not m:
        return b''
    directive = m.group(1).upper()
    args_str = m.group(2)
    args_str = re.sub(r'\s*;.*$', '', args_str)
    
    if directive == 'DEFM':
        result = b''
        # Handle: DEFM "string" or DEFM 127,"string"
        while args_str:
            args_str = args_str.strip()
            if not args_str:
                break
            if args_str.startswith('"'):
                end = args_str.index('"', 1)
                result += args_str[1:end].encode('ascii', errors='replace')
                args_str = args_str[end+1:].strip()
                if args_str.startswith(','):
                    args_str = args_str[1:]
            else:
                # numeric value before comma or end
                comma = args_str.find(',')
                if comma >= 0:
                    val_str = args_str[:comma].strip()
                    args_str = args_str[comma+1:]
                else:
                    val_str = args_str.strip()
                    args_str = ''
                if val_str:
                    try:
                        result += bytes([int(val_str) & 0xFF])
                    except:
                        pass
        return result
    
    # DEFB
    result = b''
    for part in args_str.split(','):
        part = part.strip()
        if part:
            try:
                result += bytes([int(part) & 0xFF])
            except:
                pass
    return result

def extract(lines, start_line, end_line):
    result = b''
    for i in range(start_line - 1, min(end_line, len(lines))):
        line = lines[i]
        s = line.strip()
        if not s or s.startswith(';'):
            continue
        if re.match(r'^[A-Z_][A-Z0-9_]*:', s, re.IGNORECASE):
            after = re.sub(r'^[A-Z_][A-Z0-9_]*:\s*', '', s, flags=re.IGNORECASE)
            if after:
                result += parse_defb_line(after)
            continue
        if re.match(r'\s*(DEFB|DEFM)\s', s, re.IGNORECASE):
            result += parse_defb_line(s)
    return result

def find_label(lines, label):
    for i, line in enumerate(lines):
        if re.match(r'\s*' + re.escape(label) + r':', line):
            return i + 1
    return None

def main():
    with open('jsw.asm', 'r') as f:
        lines = f.readlines()
    
    outdir = 'src/data'
    
    # ATTRSUPPER: 512 bytes (16 rows × 32 bytes)
    start = find_label(lines, 'ATTRSUPPER')
    end = find_label(lines, 'ATTRSLOWER')
    if start and end:
        data = extract(lines, start, end - 1)
        print(f'ATTRSUPPER: {len(data)} bytes (expect 512)')
        with open(os.path.join(outdir, 'attrsupper.bin'), 'wb') as f:
            f.write(data)
    
    # TRIANGLE UDGs: 32 bytes (4 × 8)
    start = find_label(lines, 'TRIANGLE0')
    if start:
        data = extract(lines, start, start + 7)
        print(f'TRIANGLES: {len(data)} bytes (expect 32)')
        with open(os.path.join(outdir, 'triangles.bin'), 'wb') as f:
            f.write(data)
    
    # MSG_INTRO: scrolling message (~256 bytes)
    start = find_label(lines, 'MSG_INTRO')
    if start:
        data = extract(lines, start, start + 10)
        print(f'MSG_INTRO: {len(data)} bytes')
        # Verify content
        print(f'  First 40 chars: {data[:40]}')
        with open(os.path.join(outdir, 'msgintro.bin'), 'wb') as f:
            f.write(data)

if __name__ == '__main__':
    main()
