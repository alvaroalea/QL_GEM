#!/usr/bin/env python3
"""
gemdisks.py - the other disks of the distribution (FAT12 720K, no directories)

  gem_dev.img     DRI's C development system for the 68000 (ISV/3, ISV/4 and
                  ISV/1 of GEMPORT, tools/getkit.py): compiler, assembler,
                  linker, runtime and GEM bindings, with examples
  gem_dev2.img    the rest: debugger, other tools, DOODLE's source...
  gem_extra.img   KERMIT and MINCE (only if getkit.py --extra got them: they
                  are not part of the repository)

usage: gemdisks.py OUTDIR
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import fatimg  # noqa: E402

DEV = os.path.join(ROOT, 'gemport', 'dev')
# disk 1: what is needed to compile a console program and a GEM program
DEV1 = '''CP68.PRG C068.PRG C168.PRG AS68.PRG AS68INIT AS68SYMB.DAT LO68.PRG
LINK68.PRG RELMOD.PRG CLINK.BAT CLIB LIBF.A S.O STDIO.H CTYPE.H AESBIND.A
VDIBIND.A APSTART.O LARGE.O OPTIMIZE.O TCRTL.O GEMDOSIF.O CRYSLIB.S GEMBIND.H
OBDEFS.H MACHINE.H PORTAB.H RSRCLIB.H TREEADDR.H DESKACC.H HELLO.C
HELLO.INP'''.split()
# disk 2: everything else of gemport/dev (debugger, other tools, DOODLE...)


def disk(out, files):
    free = fatimg.new(out, 1440, files)
    print('%s: %d files, %dK free' % (os.path.basename(out), len(files),
                                      free * 1024 // 1024))


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    names = sorted(os.listdir(DEV))
    files = [(os.path.join(DEV, n), n) for n in names if n in DEV1]
    files.append((os.path.join(ROOT, 'gemsrc', 'dev', 'TEST.C'), 'TEST.C'))
    files.append((os.path.join(ROOT, 'gemsrc', 'dev', 'README.TXT'),
                  'README.TXT'))
    disk(os.path.join(out, 'gem_dev.img'), files)
    files = [(os.path.join(DEV, n), n) for n in names if n not in DEV1]
    files.append((os.path.join(ROOT, 'gemsrc', 'dev', 'README2.TXT'),
                  'README.TXT'))
    disk(os.path.join(out, 'gem_dev2.img'), files)
    extra = os.path.join(ROOT, 'kit', 'extra')
    if os.path.isdir(extra):
        files = [(os.path.join(extra, n), n) for n in sorted(os.listdir(extra))]
        files.append((os.path.join(ROOT, 'gemsrc', 'dev', 'EXTRA.TXT'),
                      'README.TXT'))
        disk(os.path.join(out, 'gem_extra.img'), files)
    else:
        print('no kit/extra: no gem_extra.img (tools/getkit.py --extra)')


main()
