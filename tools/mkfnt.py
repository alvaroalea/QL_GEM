#!/usr/bin/env python3
"""
mkfnt.py - sample GEM fonts (.FNT, 68000 byte order) made from the GEMPORT
           6x6 font (gemsrc/gemvdi_tab.inc), to try vst_load_fonts

  mkfnt.py OUTDIR      writes BIG6.FNT (12x12, id 10, monospaced) and
                       PROP.FNT (proportional 6 pixel high, id 11)

Header layout: see gemsrc/gemvdi_font.s.
"""
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TAB = os.path.join(os.path.dirname(HERE), 'gemsrc', 'gemvdi_tab.inc')


def font6x6():
    rows, on = [], False
    for l in open(TAB):
        if l.startswith('font6x6:'):
            on = True
            continue
        if on:
            m = re.match(r'\s+dc\.b\s+(.*)', l)
            if not m:
                break
            rows.append([int(x[1:], 16) for x in m.group(1).split(',')])
    assert len(rows) == 256
    # glyph as list of rows of strings of 0/1, 6 pixels (bits 7..2)
    return [[format(b >> 2, '06b') for b in g] for g in rows]


NARROW = {
    'i': ['1', '0', '1', '1', '1', '1'],
    'l': ['1', '1', '1', '1', '1', '1'],
    '.': ['0', '0', '0', '0', '0', '1'],
    ',': ['0', '0', '0', '0', '1', '1'],
    ':': ['0', '1', '0', '0', '1', '0'],
    '!': ['1', '1', '1', '1', '0', '1'],
    '|': ['1', '1', '1', '1', '1', '1'],
}


def build(name, fid, pt, glyphs, top, bottom, first=32, last=126,
          thick=1, skew=0x5555):
    """glyphs: {code: [row strings]} all rows of the same height"""
    codes = list(range(first, last + 1))
    miss = [r for r in glyphs[0x7F]] if 0x7F in glyphs else None
    h = len(next(iter(glyphs.values())))
    box = ['1' * 4] + ['1' + '0' * 2 + '1'] * (h - 2) + ['1' * 4]
    cols = [glyphs.get(c, ['0' * len(glyphs[65][0])] * h) for c in codes]
    cols.append(box)                                    # missing character
    width = sum(len(g[0]) for g in cols)
    offs, x = [], 0
    for g in cols:
        offs.append(x)
        x += len(g[0])
    offs.append(x)
    fw = (width + 15) // 16 * 2
    form = bytearray(fw * h)
    for g, o in zip(cols, offs):
        for r, row in enumerate(g):
            for i, ch in enumerate(row):
                if ch == '1':
                    p = o + i
                    form[r * fw + p // 8] |= 0x80 >> (p % 8)
    maxw = max(len(g[0]) for g in cols)
    hdr_len = 88
    off_pos = hdr_len
    dat_pos = off_pos + len(offs) * 2
    hdr = struct.pack('>HH32s16HLLLHHL', fid, pt,
                      name.encode().ljust(32, b'\0'), first, last,
                      top, top * 3 // 4, top // 2, 1, bottom,
                      maxw, maxw, 0, 0, thick, 1, 0x5555, skew,
                      8 if maxw == min(len(g[0]) for g in cols) else 0,
                      0, off_pos, dat_pos, fw, h, 0)
    assert len(hdr) == hdr_len, len(hdr)
    return hdr + struct.pack('>%dH' % len(offs), *offs) + bytes(form)


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    f = font6x6()
    big, prop = {}, {}
    for c in range(32, 127):
        g = f[c]
        rows12 = []
        for row in g:
            d = ''.join(ch * 2 for ch in row)
            rows12 += [d, d]
        big[c] = rows12
        # proportional: trim each glyph to its lit columns plus one blank;
        # a few narrow ones are drawn by hand
        if chr(c) in NARROW:
            prop[c] = [row + '0' for row in NARROW[chr(c)]]
            continue
        lit = [i for row in g for i, ch in enumerate(row) if ch == '1']
        if not lit:
            prop[c] = ['000'] * len(g)              # space
        else:
            prop[c] = [row[min(lit):max(lit) + 1] + '0' for row in g]
    open(os.path.join(out, 'BIG6.FNT'), 'wb').write(
        build('Big six', 10, 16, big, 9, 2))
    open(os.path.join(out, 'PROP.FNT'), 'wb').write(
        build('Proportional', 11, 8, prop, 4, 1))
    open(os.path.join(out, 'ASSIGN.SYS'), 'w', newline='') .write(
        '; GEM fonts for vst_load_fonts\r\nBIG6.FNT\r\nPROP.FNT\r\n')


if __name__ == '__main__':
    main()
