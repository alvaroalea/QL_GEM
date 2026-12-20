#!/usr/bin/env python3
"""mkkeys.py - keyboard tables for GEM on QDOS (phase 3 of GENonQDOS.md).

A table maps what QDOS gives (IO.FBYTE code 0..255) to what GEM wants:
one word per code = (AES scan code << 8) | character (Latin-1; 0 = none).
File: 'GKY1' + 256 words, big endian (516 bytes). The loader reads
flp1_GEM_KEY if it exists, else the table built into the image (en).

usage: mkkeys.py OUTDIR      -> OUTDIR/GEM_KEY_EN, OUTDIR/GEM_KEY_ES
"""
import os
import struct
import sys

# Atari ST scan codes of the unshifted keys (US layout)
ROWS = [('1234567890-=', 0x02), ('qwertyuiop[]', 0x10), ("asdfghjkl;'`", 0x1E),
        ('\\', 0x2B), ('zxcvbnm,./', 0x2C)]
SHIFTED = {'!': '1', '@': '2', '#': '3', '$': '4', '%': '5', '^': '6', '&': '7',
           '*': '8', '(': '9', ')': '0', '_': '-', '+': '=', '{': '[', '}': ']',
           ':': ';', '"': "'", '~': '`', '|': '\\', '<': ',', '>': '.', '?': '/'}
SCAN = {}
for chars, first in ROWS:
    for i, c in enumerate(chars):
        SCAN[c] = first + i
SCAN['\\'] = 0x2B
SCAN[' '] = 0x39

def scan_of(c):
    if c in SCAN:
        return SCAN[c]
    if c.lower() in SCAN:
        return SCAN[c.lower()]
    if c in SHIFTED:
        return SCAN[SHIFTED[c]]
    return 0

# QL character set, extended part, as seen on a QL screen (JS ROM, 2026-12-20):
# $80 ae.. row 1 / row 2 / row 3 (capitals). Only the letters verified there.
QL_EXT = {
    0x80: 'ä', 0x81: 'ã', 0x82: 'å', 0x83: 'é', 0x84: 'ö', 0x85: 'õ',
    0x86: 'ø', 0x87: 'ü', 0x88: 'ç', 0x89: 'ñ', 0x8A: 'æ', 0x8C: 'á',
    0x8D: 'à', 0x8E: 'â', 0x8F: 'ë', 0x90: 'è', 0x91: 'ê', 0x92: 'ï',
    0x93: 'í', 0x94: 'ì', 0x95: 'î', 0x96: 'ó', 0x97: 'ò', 0x98: 'ô',
    0x99: 'ú', 0x9A: 'ù', 0x9B: 'û', 0x9C: 'ß',
    0xA0: 'Ä', 0xA1: 'Ã', 0xA2: 'Å', 0xA3: 'É', 0xA4: 'Ö', 0xA5: 'Õ',
    0xA6: 'Ø', 0xA7: 'Ü', 0xA8: 'Ç', 0xA9: 'Ñ', 0xAA: 'Æ',
}

def table(lang):
    t = [0] * 256
    for c in range(0x20, 0x7F):
        t[c] = (scan_of(chr(c)) << 8) | c
    t[0x60] = (0x29 << 8) | 0xA3          # QL: $60 is the pound sign
    t[0x7F] = 0                           # copyright sign: not in the keyboard
    t[0x0A] = (0x1C << 8) | 0x0D          # ENTER
    t[0x09] = (0x0F << 8) | 0x09          # TAB
    t[0x1B] = (0x01 << 8) | 0x1B          # ESC
    t[0xC2] = (0x0E << 8) | 0x08          # CTRL+left: delete left
    t[0xCA] = (0x53 << 8) | 0x7F          # CTRL+right: delete right
    for code, scan in ((0xC0, 0x4B), (0xC8, 0x4D), (0xD0, 0x48), (0xD8, 0x50)):
        t[code] = scan << 8               # cursors (modifiers are folded)
    for i, code in enumerate((0xE8, 0xEC, 0xF0, 0xF4, 0xF8)):
        t[code] = (0x3B + i) << 8         # F1..F5
    if lang == 'es':
        for code, ch in QL_EXT.items():
            t[code] = ord(ch.encode('latin-1'))   # (scan code 0: unknown)
    return t

def main_out(out):
    os.makedirs(out, exist_ok=True)
    for lang in ('en', 'es'):
        t = table(lang)
        with open(os.path.join(out, 'GEM_KEY_' + lang.upper()), 'wb') as f:
            f.write(b'GKY1' + b''.join(struct.pack('>H', w) for w in t))

def main():
    main_out(sys.argv[1])


if __name__ == '__main__':
    main()
