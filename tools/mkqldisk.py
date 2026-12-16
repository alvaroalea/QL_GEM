#!/usr/bin/env python3
"""
mkqldisk.py - create a QDOS 720K (QL5A, level 1) floppy image, raw sector
order (cylinder, side, sector 1..9), as written by FORMAT flp1_ on a
Trump Card. Write it to a real disk with e.g. a Greaseweazle/KryoFlux
(IBM MFM 80x2x9x512) or use it with an emulator.

usage: mkqldisk.py OUT.img NAME file[=qdosname][:exec=DATASPACE] ...
"""
import struct
import sys

LGPH = [0, 3, 6, 0x80, 0x83, 0x86, 1, 4, 7, 0x81, 0x84, 0x87,
        2, 5, 8, 0x82, 0x85, 0x88]
PHLG = [0, 6, 12, 1, 7, 13, 2, 8, 14, 3, 9, 15, 4, 10, 16, 5, 11, 17]
SOFF = 5
TOTAL = 1440
ALLC = 3
GROUPS = TOTAL // ALLC


def lsec_to_off(ls):
    cyl, rem = divmod(ls, 18)
    t = LGPH[rem]
    side = t >> 7
    s = ((t & 0x7F) + SOFF * cyl) % 9
    return ((cyl * 2 + side) * 9 + s) * 512


def main():
    out, name = sys.argv[1], sys.argv[2]
    files = []
    for arg in sys.argv[3:]:
        ds = 0
        if ':exec=' in arg:
            arg, ds = arg.split(':exec=')
            ds = int(ds, 0)
        src, _, qn = arg.partition('=')
        if not qn:
            qn = src.split('/')[-1]
        files.append((qn, open(src, 'rb').read(), ds))

    img = bytearray(TOTAL * 512)
    gmap = [(0xFDF, 0xFFF)] * GROUPS          # free
    gmap[0] = (0xF80, 0)                        # the map itself
    gmap[1] = (0, 0)                            # directory block 0
    nextg = 2
    groups = {0: [1]}                           # file -> list of groups

    def header(n, data, ds, qn):
        h = bytearray(64)
        struct.pack_into('>L', h, 0, len(data) + 64)
        h[5] = 1 if ds else 0
        struct.pack_into('>L', h, 6, ds)
        nb = qn.encode('latin1')[:36]
        struct.pack_into('>H', h, 14, len(nb))
        h[16:16 + len(nb)] = nb
        struct.pack_into('>H', h, 58, n)        # file number (as QDOS does)
        return h

    contents = {}
    dirfile = bytearray(64)
    for i, (qn, data, ds) in enumerate(files):
        n = i + 1
        h = header(n, data, ds, qn)
        body = h + data
        contents[n] = body
        need = (len(body) + ALLC * 512 - 1) // (ALLC * 512)
        groups[n] = []
        for b in range(need):
            if nextg >= GROUPS:
                raise SystemExit('disk full')
            gmap[nextg] = (n, b)
            groups[n].append(nextg)
            nextg += 1
        dirfile += h
    # the directory may need more groups
    struct.pack_into('>L', dirfile, 0, len(dirfile))
    need = (len(dirfile) + ALLC * 512 - 1) // (ALLC * 512)
    for b in range(1, need):
        gmap[nextg] = (0, b)
        groups[0].append(nextg)
        nextg += 1
    contents[0] = dirfile

    # map sector(s)
    m = bytearray(b'\xff' * (ALLC * 512))
    m[0:4] = b'QL5A'
    m[4:14] = name.encode('latin1')[:10].ljust(10)
    struct.pack_into('>HLHHHHHHH', m, 14, 0x1234, 1,
                     TOTAL - nextg * ALLC, TOTAL, TOTAL, 9, 18, 80, ALLC)
    eod_blk, eod_byte = divmod(len(dirfile), 512)   # in 512 byte sectors
    struct.pack_into('>HHH', m, 34, eod_blk, eod_byte, SOFF)
    m[40:58] = bytes(LGPH)
    m[58:76] = bytes(PHLG)
    m[76:96] = bytes(20)
    for g, (f, b) in enumerate(gmap):
        m[96 + 3 * g] = f >> 4
        m[97 + 3 * g] = ((f & 15) << 4) | (b >> 8)
        m[98 + 3 * g] = b & 0xFF
    contents[-1] = m
    groups[-1] = [0]

    for f, body in contents.items():
        for b, g in enumerate(groups[f]):
            chunk = body[b * ALLC * 512:(b + 1) * ALLC * 512]
            for s in range(ALLC):
                part = chunk[s * 512:(s + 1) * 512]
                o = lsec_to_off(g * ALLC + s)
                img[o:o + len(part)] = part
    open(out, 'wb').write(img)
    print('%s: %d files, %d of %d sectors used' % (out, len(files),
                                                   nextg * ALLC, TOTAL))


if __name__ == '__main__':
    main()
