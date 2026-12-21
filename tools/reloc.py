#!/usr/bin/env python3
"""
reloc.py - relocation table for a system image, found by building it at
three different base addresses.

Every long word that differs between two builds by exactly the difference
of their bases is an address: the loader adds (final base - built base) to
it. The table is checked by rebuilding the second and third images from the
first one; anything that would not move linearly with the base makes the
build fail instead of producing a system that crashes at another address.

Table format (read by src/loader.s): long = number of words that follow,
then one word per entry: the distance in bytes from the previous patched
long (from the start of the image for the first one); 0 = move on $FFFE
bytes without patching.
"""
import struct


def find(builds):
    """builds: list of (base, bytes), at least 3, same length"""
    (b0, i0), (b1, i1) = builds[0], builds[1]
    d = (b1 - b0) & 0xFFFFFFFF
    if len(i0) != len(i1):
        raise SystemExit('reloc: image size depends on the base address')
    offs = []
    i = 0
    n = len(i0) - 3
    while i < n:
        if i0[i:i + 2] != i1[i:i + 2]:      # (high word of an address:
                                            #  the bases differ by >= 64K)
            a = struct.unpack_from('>L', i0, i)[0]
            b = struct.unpack_from('>L', i1, i)[0]
            if (b - a) & 0xFFFFFFFF == d and not i & 1:
                offs.append(i)
                i += 4
                continue
            raise SystemExit('reloc: byte at +%X does not move with the base'
                             % i)
        i += 2
    for base, img in builds[1:]:
        if apply(i0, offs, base - b0) != img:
            raise SystemExit('reloc: build at %X not reproduced' % base)
    return offs


def apply(img, offs, delta):
    out = bytearray(img)
    for o in offs:
        v = struct.unpack_from('>L', out, o)[0]
        struct.pack_into('>L', out, o, (v + delta) & 0xFFFFFFFF)
    return bytes(out)


def table(offs):
    words = []
    prev = 0
    for o in offs:
        gap = o - prev
        while gap > 0xFFFE:
            words.append(0)
            gap -= 0xFFFE
        words.append(gap)
        prev = o
    return struct.pack('>L', len(words)) + b''.join(
        struct.pack('>H', w) for w in words)


def gemdos_table(offs):
    """GEMDOS relocation: first long = offset of the first one, then bytes
    (1 = add 254, 2..254 = distance to the next), 0 = end"""
    if not offs:
        return (0).to_bytes(4, 'big')
    t = bytearray(offs[0].to_bytes(4, 'big'))
    prev = offs[0]
    for o in offs[1:]:
        d = o - prev
        while d > 254:
            t.append(1)
            d -= 254
        t.append(d)
        prev = o
    t.append(0)
    return bytes(t)
