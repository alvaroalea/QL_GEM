#!/usr/bin/env python3
"""ppm2png.py IN.ppm OUT.png [SCALE] - P6 screenshot of qlemu to PNG"""
import struct
import sys
import zlib


def main():
    d = open(sys.argv[1], 'rb').read()
    scale = int(sys.argv[3]) if len(sys.argv) > 3 else 2
    parts = d.split(None, 4)
    w, h = int(parts[1]), int(parts[2])
    px = d[len(d) - w * h * 3:]
    raw = bytearray()
    for y in range(h):
        row = bytearray()
        for x in range(w):
            row += px[(y * w + x) * 3:(y * w + x) * 3 + 3] * scale
        for _ in range(scale):
            raw += b'\0' + row

    def chunk(t, c):
        x = struct.pack('>I', len(c)) + t + c
        return x + struct.pack('>I', zlib.crc32(t + c))
    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack(
        '>IIBBBBB', w * scale, h * scale, 8, 2, 0, 0, 0)) \
        + chunk(b'IDAT', zlib.compress(bytes(raw))) + chunk(b'IEND', b'')
    open(sys.argv[2], 'wb').write(png)


main()
