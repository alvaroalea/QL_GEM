#!/usr/bin/env python3
"""qbuild.py - builds the QDOS port (phases 2-3 of GENonQDOS.md): each image
(src/qtest.s, src/qsys3.s) at three addresses -> relocation table, and the
QDOS executable src/qboot.s with it.

usage: qbuild.py [OUTDIR] [--rom ROM]     (default build/q)
Writes OUTDIR/qboot       phase 2 test image, waits for a key for ever
       OUTDIR/qboot_t     same, 5-frame timeout, logs MT.FREE as a file name
       OUTDIR/qgem3       phase 3: platform layer + VDI + test program
       OUTDIR/GEM_KEY_EN, GEM_KEY_ES   key tables (tools/mkkeys.py)
The executables are host files of a "qdos-like" sQLux directory (XTcc
trailer); OUTDIR/q.img is a QDOS floppy image (tools/mkqldisk.py).
Environment (debugging): Q3_SECS=n (qgem3 ends by itself after n seconds,
default 60), NOLOG=1 (no q3log), NOKEYROW=1 (no KEYROW call).
"""
import os
import struct
import subprocess
import sys

import common
import mkkeys
import reloc

BASES = (0x41000, 0x53000, 0x65000)     # (any three: only differences matter)
DATASPACE = 8192
GSRC = os.path.join(common.ROOT, 'gemsrc')


def build_image(out, src, extra_incs=(), defs=None):
    """src at three addresses -> (image, offsets, entry, span)"""
    builds = []
    for base in BASES:
        b = os.path.join(out, 'qimage_%X.bin' % base)
        d = dict(defs or {})
        d['IMG_BASE'] = base
        syms = common.vasm(os.path.join(common.SRC, src), b, d,
                           os.path.join(out, src + '.lst'),
                           incs=[out] + list(extra_incs))
        builds.append((base, open(b, 'rb').read()))
        os.remove(b)
        if base == BASES[0]:
            syms0 = syms
    base, image = builds[0]
    offs = reloc.find(builds)
    entry = syms0['entry']
    end = syms0.get('bss_end', base + len(image))
    span = (end - base + 255) & ~255
    return image, offs, entry, span


def build_loader(out, name, image, offs, entry, span, extra):
    base = BASES[0]
    open(os.path.join(out, 'qimage.bin'), 'wb').write(image)
    open(os.path.join(out, 'qreloc.bin'), 'wb').write(reloc.table(offs))
    d = {'IMG_BASE': base, 'IMG_LEN': len(image), 'IMG_SPAN': span,
         'IMG_ENTRY': entry}
    d.update(extra)
    p = os.path.join(out, name)
    common.vasm(os.path.join(common.SRC, 'qboot.s'), p, d,
                os.path.join(out, name + '.lst'), incs=[out])
    n = os.path.getsize(p)
    raw = open(p, 'rb').read()
    open(p + '.raw', 'wb').write(raw)
    with open(p, 'ab') as f:                    # sQLux "qdos-like" trailer
        f.write(b'XTcc' + struct.pack('>L', DATASPACE))
    print('%s: %d bytes loader + %d image (%d relocations, span %d)'
          % (name, n - len(image) - len(reloc.table(offs)), len(image),
             len(offs), span))


def main():
    args = sys.argv[1:]
    rom = os.environ.get('QLROM', os.path.expanduser(
        '~/src/sQLux-mcp/build/roms/MIN198.rom'))
    if '--rom' in args:
        i = args.index('--rom')
        rom = args[i + 1]
        del args[i:i + 2]
    out = args[0] if args else os.path.join(common.BUILD, 'q')
    os.makedirs(out, exist_ok=True)
    mkkeys.main_out(out)
    rf = common.font_from_rom(rom)              # (as tools/gembuild.py does)
    open(os.path.join(out, 'font.bin'), 'wb').write(rf)
    import gembuild
    gembuild.sysfont(rf, os.path.join(out, 'sysfont.bin'))
    # phase 2: test image and the two loaders
    image, offs, entry, span = build_image(out, 'qtest.s')
    build_loader(out, 'qboot', image, offs, entry, span, {})
    build_loader(out, 'qboot_t', image, offs, entry, span,
                 {'QTEST': 1, 'KEY_TIMEOUT': 5})
    # phase 3: platform + VDI + test program
    image, offs, entry, span = build_image(out, 'qsys3.s', [GSRC],
                                           {k: os.environ[k] for k in ('NOKEYROW', 'Q3_SECS', 'NOLOG')
                                            if k in os.environ})
    build_loader(out, 'qgem3', image, offs, entry, span, {})
    raw = []
    for name in ('qboot', 'qboot_t', 'qgem3'):
        raw.append('%s.raw=%s:exec=%d' % (os.path.join(out, name), name,
                                          DATASPACE))
    subprocess.run([sys.executable, os.path.join(common.HERE, 'mkqldisk.py'),
                    os.path.join(out, 'q.img'), 'QBOOT'] + raw, check=True,
                   stdout=subprocess.DEVNULL)


if __name__ == '__main__':
    main()
