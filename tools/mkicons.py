#!/usr/bin/env python3
"""
mkicons.py - the Desktop's icon file (DESKLO.ICN) with the icons of the
             programs of this project

  mkicons.py OUT.ICN

DESKHI.ICN of GEMPORT: an array of 48 ICONBLK records of 34 bytes (the bitmaps
are numbered, not addressed: ib_pmask and ib_pdata are indexes) followed by the
32x32 monochrome bitmaps of 128 bytes. The Desktop's DESKTOP.INF refers to an
icon by its number (#G 0D FF   FONDO.APP@ @). The Desktop has a fixed number
of icons and the size of the file is fixed too, so the bitmaps of four program
icons nothing uses are replaced by ours (FONDO 0x0D, MINES 0x17, KLONDIKE 0x0B,
FREECELL 0x09, NOTEPAD 0x0F, and 0x28, the icon of .TXT documents), drawn from QMac's (gemsrc/icons/q*_ico: 32x24, 4 colours with
mask): black stays black, red and green become a dither.
"""
import os
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ICONS = ['qback', 'qmines', 'qsol', 'qfree', 'qedit', 'txt']
NREC, REC, BMP = 48, 34, 128
# the Desktop has a fixed set of 48 icons (and reads a fixed size): the ones of
# our programs go over program icons that nothing here uses (OUTPUT.APP's 0x17,
# PAINT.APP's 0x0D, and two of the ones for "Install Application")
SLOTS = [0x0D, 0x17, 0x0B, 0x09, 0x0F, 0x28]     # (0x28: a document icon)


def mono(name):
    """(data, mask): 32 rows of 4 bytes each"""
    d = open(os.path.join(ROOT, 'gemsrc', 'icons', name + '_ico'), 'rb').read()
    w, h = d[4], d[5]
    rows, mask = d[8:8 + h * 8], d[8 + h * 8:8 + h * 8 + h * 4]
    data, msk = bytearray(32 * 4), bytearray(32 * 4)
    for y in range(h):
        for x in range(w):
            g = rows[y * 8 + (x // 8) * 2]
            r = rows[y * 8 + (x // 8) * 2 + 1]
            b = 7 - x % 8
            col = ((g >> b) & 1) << 1 | ((r >> b) & 1)      # 0 blk 1 red 2 grn 3 wht
            m = (mask[y * 4 + x // 8] >> b) & 1
            yy = y + (32 - h) // 2
            bit = 0x80 >> (x % 8)
            if m:
                msk[yy * 4 + x // 8] |= bit
                ink = (col == 0 or (col == 1 and (x + y) % 2 == 0)
                       or (col == 2 and x % 2 == 0 and y % 2 == 0))
                if ink:
                    data[yy * 4 + x // 8] |= bit
    return bytes(data), bytes(msk)


def main():
    d = bytearray(open(os.path.join(ROOT, 'gemport', 'gem', 'DESKHI.ICN'),
                       'rb').read())
    for n, rec in zip(ICONS, SLOTS):
        data, _ = mono(n)
        pm, pd = struct.unpack_from('>LL', d, rec * REC)
        assert pm in (8, 26) and pd not in (0xFFFFFFFF, 9), (rec, pm, pd)
        o = NREC * REC + pd * BMP
        d[o:o + BMP] = data                              # its own bitmap
    open(sys.argv[1], 'wb').write(bytes(d))


main()
