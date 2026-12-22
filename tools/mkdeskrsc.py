#!/usr/bin/env python3
"""
mkdeskrsc.py IN.RSC OUT.RSC - the "Desktop info" box (tree ADDINFO = 4 of DESKTOP.RSC) of this port

  * the title line becomes "GEM Desktop 1.1.0 for Sinclair QL, December 21,2026"
  * the empty line under "Jim Bourne" (object 9 of the tree) becomes "A.Alea & claude-code"
The new title (51 characters) does not fit the 48-column box: the box is widened to 56 columns, the
lines are moved to keep them centred and the OK button stays at the right. The new strings are
appended to the file (the old ones stay, unused) and rssize of the header grows.
(the layout of the tree was read with an RSC dump: 12 objects, all G_STRING but the box, the icon and the button)
"""
import struct
import sys

TITLE = b'GEM Desktop 1.1.0 for Sinclair QL, December 21,2026'
CREDIT = b'A.Alea & claude-code'
TREE = 4
WIDTH = 56                      # columns of the box (was 48)
OLDW = 48


def main():
    d = bytearray(open(sys.argv[1], 'rb').read())
    trindex, rssize = struct.unpack_from('>H', d, 18)[0], struct.unpack_from('>H', d, 34)[0]
    assert rssize == len(d), 'rssize != file size'
    tree = struct.unpack_from('>L', d, trindex + 4 * TREE)[0]

    def obj(i):
        return tree + 24 * i

    def getx(i, k):             # k: 0 x, 1 y, 2 w, 3 h
        return struct.unpack_from('>h', d, obj(i) + 16 + 2 * k)[0]

    def setx(i, k, v):
        struct.pack_into('>h', d, obj(i) + 16 + 2 * k, v)

    def addstr(b):
        if len(d) % 2:
            d.append(0)
        off = len(d)
        d.extend(b + b'\0')
        return off

    assert getx(0, 2) == OLDW and getx(2, 2) == 32 and getx(9, 2) == 0 and getx(8, 2) == 10, 'not the expected tree'
    delta = (WIDTH - OLDW) // 2
    setx(0, 2, WIDTH)
    for i in (3, 4, 5, 6, 7, 8, 10):      # centred lines
        setx(i, 0, getx(i, 0) + delta)
    setx(11, 0, getx(11, 0) + WIDTH - OLDW)   # OK: at the right
    # title: object 2
    setx(2, 0, (WIDTH - len(TITLE)) // 2)
    setx(2, 2, len(TITLE))
    struct.pack_into('>L', d, obj(2) + 12, addstr(TITLE))
    # credit under "Jim Bourne": object 9 (empty), same row + 1
    setx(9, 2, len(CREDIT))
    setx(9, 0, WIDTH // 2 - len(CREDIT) // 2)
    struct.pack_into('>L', d, obj(9) + 12, addstr(CREDIT))
    struct.pack_into('>H', d, 34, len(d))
    open(sys.argv[2], 'wb').write(d)


if __name__ == '__main__':
    main()
