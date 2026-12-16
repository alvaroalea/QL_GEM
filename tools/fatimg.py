#!/usr/bin/env python3
"""
fatimg.py - FAT12 disk images (MS-DOS / Atari ST layout) for GEMDOS

  fatimg.py new IMG [--sectors N] [--free K] FILE[=NAME] ...
      makes an image; with --free the size is the files plus K kilobytes
      (used for the RAM disk C:), default 1440 sectors (720K, 80x2x9)
  fatimg.py ls IMG
  fatimg.py get IMG NAME OUT
"""
import struct
import sys
import os


def bpb_for(sectors):
    """returns (spc, root_entries, fat_sectors, spt, heads)"""
    if sectors == 1440:
        return 2, 112, 3, 9, 2
    spc = 1 if sectors < 4000 else 2
    root = 64
    rdsec = root * 32 // 512
    fat = 1
    while True:
        data = sectors - 1 - 2 * fat - rdsec
        ncl = data // spc
        if (ncl + 2) * 3 // 2 <= fat * 512:
            break
        fat += 1
    return spc, root, fat, 9, 2


def name83(n):
    n = n.upper()
    b, _, e = n.partition('.')
    return (b[:8].ljust(8) + e[:3].ljust(3)).encode('ascii')


def new(img, sectors, files):
    spc, root, fsz, spt, heads = bpb_for(sectors)
    d = bytearray(sectors * 512)
    bs = bytearray(512)
    bs[0:3] = b'\xEB\x34\x90'
    bs[3:11] = b'QL GEM  '
    struct.pack_into('<HBHBHHBHHHL', bs, 11, 512, spc, 1, 2, root, sectors,
                     0xF9, fsz, spt, heads, 0)
    bs[39:43] = b'\x12\x34\x56\x78'           # serial (Atari: offset 8..10)
    bs[8:11] = b'\x51\x4C\x47'
    bs[510:512] = b'\x55\xAA'
    d[0:512] = bs
    fat0 = 512
    rd = 512 * (1 + 2 * fsz)
    data0 = rd + root * 32
    ncl = (sectors - data0 // 512) // spc
    fat = [0] * (ncl + 2)
    fat[0] = 0xFF9
    fat[1] = 0xFFF
    cl = 2
    for i, (src, name) in enumerate(files):
        body = open(src, 'rb').read()
        n = (len(body) + 512 * spc - 1) // (512 * spc)
        first = cl if n else 0
        for k in range(n):
            fat[cl + k] = cl + k + 1 if k < n - 1 else 0xFFF
            off = data0 + (cl + k - 2) * spc * 512
            chunk = body[k * spc * 512:(k + 1) * spc * 512]
            d[off:off + len(chunk)] = chunk
        cl += n
        if cl > ncl + 2:
            raise SystemExit('image full')
        e = name83(name) + bytes([0x20]) + bytes(10)
        e += struct.pack('<HHHL', 0x6000, 0x598F, first, len(body))
        d[rd + 32 * i:rd + 32 * i + 32] = e
    fb = bytearray(fsz * 512)
    for i in range(0, len(fat), 2):
        a = fat[i]
        b = fat[i + 1] if i + 1 < len(fat) else 0
        o = i * 3 // 2
        fb[o] = a & 0xFF
        fb[o + 1] = (a >> 8) | ((b & 0xF) << 4)
        fb[o + 2] = b >> 4
    for k in range(2):
        o = fat0 + k * fsz * 512
        d[o:o + len(fb)] = fb
    open(img, 'wb').write(d)
    return ncl - (cl - 2)


def entries(d):
    bps, spc, res, nf, root, tot, med, fsz = struct.unpack_from(
        '<HBHBHHBH', d, 11)
    rd = bps * (res + nf * fsz)
    for i in range(root):
        e = d[rd + 32 * i:rd + 32 * i + 32]
        if e[0] in (0, 0xE5):
            continue
        yield e


def read_file(d, name):
    bps, spc, res, nf, root, tot, med, fsz = struct.unpack_from(
        '<HBHBHHBH', d, 11)
    rd = bps * (res + nf * fsz)
    data0 = rd + root * 32
    fat = d[bps * res:bps * (res + fsz)]
    for e in entries(d):
        if e[0:11] == name83(name):
            cl, size = struct.unpack_from('<HL', e, 26)
            out = b''
            while 2 <= cl < 0xFF0:
                o = data0 + (cl - 2) * spc * bps
                out += d[o:o + spc * bps]
                v = struct.unpack_from('<H', fat, cl * 3 // 2)[0]
                cl = v >> 4 if cl & 1 else v & 0xFFF
            return out[:size]
    raise SystemExit(name + ' not found')


def main():
    a = sys.argv[1:]
    if not a:
        raise SystemExit(__doc__)
    if a[0] == 'new':
        img = a[1]
        sectors, free = 1440, None
        rest = a[2:]
        files = []
        i = 0
        while i < len(rest):
            if rest[i] == '--sectors':
                sectors = int(rest[i + 1]); i += 2; continue
            if rest[i] == '--free':
                free = int(rest[i + 1]); i += 2; continue
            src, _, name = rest[i].partition('=')
            files.append((src, name or os.path.basename(src)))
            i += 1
        if free is not None:
            tot = sum((os.path.getsize(s) + 511) // 512 for s, _ in files)
            sectors = tot + free * 2 + 16
            sectors += (sectors * 3 // 2 // 512) * 2 + 8
            sectors = (sectors + 17) // 18 * 18
        left = new(img, sectors, files)
        print('%s: %d sectors, %d clusters free' % (img, sectors, left))
    elif a[0] == 'ls':
        d = open(a[1], 'rb').read()
        for e in entries(d):
            print('%-11s %6d' % (e[0:11].decode(), struct.unpack_from(
                '<L', e, 28)[0]))
    elif a[0] == 'get':
        d = open(a[1], 'rb').read()
        open(a[3], 'wb').write(read_file(d, a[2]))


if __name__ == '__main__':
    main()
