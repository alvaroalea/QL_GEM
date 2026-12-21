#!/usr/bin/env python3
"""qbuild.py - builds the QDOS port (phases 2-3 of GENonQDOS.md): each image
(src/qtest.s, src/qsys3.s) at three addresses -> relocation table, and the
QDOS executable src/qboot.s with it.

usage: qbuild.py [OUTDIR] [--rom ROM]     (default build/q)
Writes OUTDIR/qboot       phase 2 test image, waits for a key for ever
       OUTDIR/qboot_t     same, 5-frame timeout, logs MT.FREE as a file name
       OUTDIR/qgem3       phase 3: platform layer + VDI + test program
       OUTDIR/qgem5_t     qgem5 that logs MT.FREE as a file name (phase 8)
       OUTDIR/qgem4       phase 4: QOS + its test program (Q4DRV=A drive letter)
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
    end = syms0.get('bss_end')
    if end is None:                 # (an image with variables must export it:
        end = base + len(image)     #  `IMG_END equ bss_end`, or the span is too short)
        if 'bss_start' in syms0:
            sys.exit('%s: bss_end is not exported (add IMG_END equ bss_end)' % src)
    span = (end - base + 255) & ~255
    return image, offs, entry, span


def build_loader(out, name, image, offs, entry, span, extra, heap=0):
    base = BASES[0]
    image = image + b'\0' * (-len(image) % 4)    # qboot copies whole longs: a last word would be lost
    open(os.path.join(out, 'qimage.bin'), 'wb').write(image)
    open(os.path.join(out, 'qreloc.bin'), 'wb').write(reloc.table(offs))
    d = {'IMG_BASE': base, 'IMG_LEN': len(image), 'IMG_SPAN': span,
         'IMG_ENTRY': entry}
    d['HEAP_LEN'] = heap
    d.update(extra)
    p = os.path.join(out, name)
    common.vasm(os.path.join(common.SRC, 'qboot.s'), p, d,
                os.path.join(out, name + '.lst'), incs=[out])
    n = os.path.getsize(p)
    raw = open(p, 'rb').read()
    open(p + '.raw', 'wb').write(raw)
    with open(p, 'ab') as f:                    # sQLux "qdos-like" trailer
        f.write(b'XTcc' + struct.pack('>L', DATASPACE + heap))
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
    rf = common.font_from_rom(rom)              # (the 6 x 10 system font)
    open(os.path.join(out, 'font.bin'), 'wb').write(rf)
    common.sysfont(rf, os.path.join(out, 'sysfont.bin'))
    # phase 2: test image and the two loaders
    image, offs, entry, span = build_image(out, 'qtest.s')
    build_loader(out, 'qboot', image, offs, entry, span, {})
    build_loader(out, 'qboot_t', image, offs, entry, span,
                 {'QTEST': 1, 'KEY_TIMEOUT': 5})
    # phase 3: platform + VDI + test program
    image, offs, entry, span = build_image(out, 'qsys3.s', [GSRC],
                                           {k: os.environ[k] for k in ('NOKEYROW', 'Q3_SECS', 'NOLOG')
                                            if k in os.environ})
    build_loader(out, 'qgem3', image, offs, entry, span, {}, int(os.environ.get('HEAP3_K', '0')) * 1024)
    # phase 4/5: QOS and its test program (with a test .PRG for Pexec)
    subprocess.run([sys.executable, os.path.join(common.HERE, 'prgbuild.py'),
                    os.path.join(common.ROOT, 'test', 'prg', 'hello5.s'),
                    os.path.join(out, 'HELLO5.PRG'), '--tmp', out], check=True)
    subprocess.run([sys.executable, os.path.join(common.HERE, 'mkgem.py'), '-o', os.path.join(out, 'FPTEST.PRG'),
                    os.path.join(common.ROOT, 'test', 'prg', 'fptest.c')], check=True)
    subprocess.run([sys.executable, os.path.join(common.HERE, 'prgbuild.py'),
                    os.path.join(common.ROOT, 'test', 'prg', 'clock7.s'),
                    os.path.join(out, 'CLOCK7.PRG'), '--tmp', out], check=True)
    subprocess.run([sys.executable, os.path.join(common.HERE, 'prgbuild.py'),
                    os.path.join(common.ROOT, 'test', 'prg', 'execsz.s'),
                    os.path.join(out, 'EXECSZ.PRG'), '--tmp', out], check=True)
    for n in ('quit8', 'pexec8'):          # phase 8
        subprocess.run([sys.executable, os.path.join(common.HERE, 'prgbuild.py'),
                        os.path.join(common.ROOT, 'test', 'prg', n + '.s'),
                        os.path.join(out, n.upper() + '.PRG'), '--tmp', out], check=True)
    subprocess.run([sys.executable, os.path.join(common.HERE, 'mkgem.py'), '-o', os.path.join(out, 'QUITAPP.APP'),
                    os.path.join(common.ROOT, 'test', 'prg', 'quitapp.c')], check=True)
    for k in (1, 2, 3):                    # phase 9: applications that fail (divide, address error, illegal)
        subprocess.run([sys.executable, os.path.join(common.HERE, 'mkgem.py'), '-o', os.path.join(out, 'CRASH%d.APP' % k),
                        '-D', 'CRASH=%d' % k, os.path.join(common.ROOT, 'test', 'prg', 'crash9.c')], check=True)
    q4 = {'Q4DRV': ord(os.environ.get('Q4DRV', 'A'))}
    if 'Q4MASK' in os.environ:
        q4['Q4MASK'] = int(os.environ['Q4MASK'])
    if 'Q4PARAM' in os.environ:
        q4['Q4PARAM'] = 1
    if 'Q4SKIP' in os.environ:
        q4['Q4SKIP'] = 1
    image, offs, entry, span = build_image(out, 'qsys4.s', [], q4)
    heap4 = int(os.environ.get('HEAP_K', '256')) * 1024
    build_loader(out, 'qgem4', image, offs, entry, span, {'QTEST': 1} if os.environ.get('Q4QT') else {}, heap4)
    # phase 5: the AES and the Desktop for QDOS (tools/qpatch.py) and the image
    qp = os.path.join(out, 'qpatch')
    subprocess.run([sys.executable, os.path.join(common.HERE, 'qpatch.py'), qp], check=True)
    # (and the example programs of the kit without source: DATE, TIME, SIZE68, RCS)
    for src, prg in (('gem_q.s', 'GEM.PRG'), ('desktop_q.s', 'DESKTOP.APP'),
                     ('date_q.s', 'DATE.PRG'), ('time_q.s', 'TIME.PRG'), ('size68_q.s', 'SIZE68.PRG'),
                     ('rcs_q.s', 'RCS.PRG')):
        tmp = os.path.join(qp, prg)          # (the listings b0.lst / b10000.lst stay for debugging)
        os.makedirs(tmp, exist_ok=True)
        subprocess.run([sys.executable, os.path.join(common.HERE, 'prgbuild.py'),
                        os.path.join(qp, src), os.path.join(out, prg), '--tmp', tmp], check=True)
    # the examples of the kit that have their C source (HELLO.C, DOODLE.C): compiled with c68
    # and linked with libgem (gemsrc/libgem, tools/mkgem.py)
    for c, prg in (('hello.c', 'HELLO.APP'), ('doodle.c', 'DOODLE.APP')):
        subprocess.run([sys.executable, os.path.join(common.HERE, 'mkgem.py'),
                        '-o', os.path.join(out, prg), os.path.join(common.ROOT, 'gemsrc', 'apps', c),
                        '-I', os.path.join(common.ROOT, 'gemsrc', 'apps')], check=True)
    # the apps of the Desktop: NOTEPAD for the QDOS runtime (no traps)
    subprocess.run([sys.executable, os.path.join(common.HERE, 'mkgame.py'), 'notepad',
                    os.path.join(out, 'NOTEPAD.APP'), 'en', '--qdos'], check=True)
    image, offs, entry, span = build_image(out, 'qsys5.s', [GSRC])
    heap5 = int(os.environ.get('HEAP5_K', '360')) * 1024
    build_loader(out, 'qgem5', image, offs, entry, span, {}, heap5)
    build_loader(out, 'qgem5_t', image, offs, entry, span, {'QTEST': 1}, heap5)    # logs MT.FREE (phase 8)
    raw = []
    for name in ('qboot', 'qboot_t', 'qgem3', 'qgem4', 'qgem5'):
        raw.append('%s.raw=%s:exec=%d' % (os.path.join(out, name), name,
                                          DATASPACE + {'qgem4': heap4, 'qgem5': heap5}.get(name, 0)))
    subprocess.run([sys.executable, os.path.join(common.HERE, 'mkqldisk.py'),
                    os.path.join(out, 'q.img'), 'QBOOT'] + raw, check=True,
                   stdout=subprocess.DEVNULL)


if __name__ == '__main__':
    main()
