#!/usr/bin/env python3
"""qbuild.py - builds the QDOS-port skeleton (phase 2 of GENonQDOS.md):
the test image (src/qtest.s) at three addresses -> relocation table, and
the QDOS executable src/qboot.s with it.

usage: qbuild.py [OUTDIR]     (default build/q)
Writes OUTDIR/qboot       (waits for a key for ever)
       OUTDIR/qboot_t     (QTEST: 5-frame timeout, logs MT.FREE as a file name)
Both as host files of a "qdos-like" sQLux directory (XTcc trailer) and
OUTDIR/q.img (QDOS floppy image made with tools/mkqldisk.py).
"""
import os
import struct
import subprocess
import sys

import common
import reloc

BASES = (0x41000, 0x53000, 0x65000)     # (any three: only differences matter)
DATASPACE = 1024


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(common.BUILD, 'q')
    os.makedirs(out, exist_ok=True)
    builds = []
    for base in BASES:
        b = os.path.join(out, 'qimage_%X.bin' % base)
        syms = common.vasm(os.path.join(common.SRC, 'qtest.s'), b,
                           {'IMG_BASE': base}, os.path.join(out, 'qtest.lst'))
        builds.append((base, open(b, 'rb').read()))
        os.remove(b)
    base, image = builds[0]
    offs = reloc.find(builds)
    open(os.path.join(out, 'qimage.bin'), 'wb').write(image)
    open(os.path.join(out, 'qreloc.bin'), 'wb').write(reloc.table(offs))
    # (the listing is of the last build: the offsets are the same)
    entry = syms['entry'] - BASES[-1] + BASES[0]
    span = (len(image) + 255) & ~255
    print('image: %d bytes, %d relocations' % (len(image), len(offs)))
    defs = {'IMG_BASE': base, 'IMG_LEN': len(image), 'IMG_SPAN': span,
            'IMG_ENTRY': entry}
    files = []
    for name, extra in (('qboot', {}),
                        ('qboot_t', {'QTEST': 1, 'KEY_TIMEOUT': 5})):
        d = dict(defs)
        d.update(extra)
        p = os.path.join(out, name)
        common.vasm(os.path.join(common.SRC, 'qboot.s'), p, d,
                    os.path.join(out, name + '.lst'), incs=[out])
        n = os.path.getsize(p)
        with open(p, 'ab') as f:                # sQLux "qdos-like" trailer
            f.write(b'XTcc' + struct.pack('>L', DATASPACE))
        print('%s: %d bytes' % (name, n))
        files.append('%s=%s:exec=%d' % (p, name, DATASPACE))
    # the disk image wants the file without the trailer
    raw = []
    for name in ('qboot', 'qboot_t'):
        p = os.path.join(out, name)
        data = open(p, 'rb').read()[:-8]
        open(p + '.raw', 'wb').write(data)
        raw.append('%s.raw=%s:exec=%d' % (p, name, DATASPACE))
    subprocess.run([sys.executable, os.path.join(common.HERE, 'mkqldisk.py'),
                    os.path.join(out, 'q.img'), 'QBOOT'] + raw, check=True)


if __name__ == '__main__':
    main()
