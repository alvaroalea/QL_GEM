#!/usr/bin/env python3
"""
qdisk.py - the distribution of GEM on QDOS (GENonQDOS.md, phase 7)

  qdisk.py [--lang en|es] [--out DIR]       needs tools/qbuild.py first

Writes, in DIR (build/q by default):
  gemql/        the files of the disk, for sQLux (DEVICE = flp1,<path>/,qdos-like)
  gemql.img     the same as a QDOS 720K floppy (QL5A), boot with  LRUN flp1_boot
It holds: boot (BASIC), qgem5 (the loader), GEM_PRG, GEM_RSC, DESKTOP_APP,
DESKTOP_RSC, DESKTOP_INF, DESKLO_ICN/DESKHI_ICN, GEM_KEY_xx (reconfigurable key
table, see qplat.s), and the apps built for QDOS (NOTEPAD, MINES, KLONDIKE,
FREECELL) with their icons in DESKTOP_INF.
"""
import os
import shutil
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import common  # noqa: E402

DATASPACE_FILE = 'qgem5'
APPS = (('qmines', 'MINES_APP'), ('qsol', 'KLONDIKE_APP'),
        ('qfree', 'FREECELL_APP'), ('notepad', 'NOTEPAD_APP'))
# desktop.inf line of each app: icon, document icon, documents
INF_APPS = {'HELLO_APP': '#G 16 27   HELLO_APP@ @ ',
            'DOODLE_APP': '#G 0C 1D   DOODLE_APP@ *_DOO@ ',
            'RCS_PRG': '#G 15 26   RCS_PRG@ *_RSC@ ',
            'DATE_PRG': '#P 08 19   DATE_PRG@ @ ',
            'TIME_PRG': '#P 08 19   TIME_PRG@ @ ',
            'SIZE68_PRG': '#P 08 19   SIZE68_PRG@ @ ',
            'FONDO_APP': '#G 0D FF   FONDO_APP@ @ ',
            'MINES_APP': '#G 17 FF   MINES_APP@ @ ',
            'KLONDIKE_APP': '#G 0B FF   KLONDIKE_APP@ @ ',
            'FREECELL_APP': '#G 09 FF   FREECELL_APP@ @ ',
            'NOTEPAD_APP': '#G 0F 28   NOTEPAD_APP@ *_TXT@ '}


def run_py(script, *a):
    subprocess.run([sys.executable, os.path.join(HERE, script)] + list(a), check=True,
                   stdout=subprocess.DEVNULL)


def main():
    args = sys.argv[1:]
    lang = 'en'
    out = os.path.join(common.BUILD, 'q')
    if '--lang' in args:
        i = args.index('--lang')
        lang = args[i + 1]
        del args[i:i + 2]
    if '--out' in args:
        i = args.index('--out')
        out = args[i + 1]
        del args[i:i + 2]
    gem = os.path.join(ROOT, 'gemport', 'gem')
    d = os.path.join(out, 'gemql')
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d)
    files = []          # (host path, qdos name)

    def add(src, name, data=None):
        dst = os.path.join(d, name)
        if data is None:
            shutil.copy(src, dst)
        else:
            open(dst, 'wb').write(data)
        files.append((dst, name))

    add(None, 'boot', b'10 EXEC_W flp1_qgem5\n20 MODE 8: CLS\n')
    add(os.path.join(out, 'qgem5'), 'qgem5')
    add(os.path.join(out, 'GEM.PRG'), 'GEM_PRG')
    add(os.path.join(gem, 'GEM.RSC'), 'GEM_RSC')
    add(os.path.join(out, 'DESKTOP.APP'), 'DESKTOP_APP')
    add(os.path.join(gem, 'DESKTOP.RSC'), 'DESKTOP_RSC')
    icn = os.path.join(out, 'DESKLO_ICN')
    subprocess.run([sys.executable, os.path.join(HERE, 'mkicons.py'), icn], check=True)
    add(icn, 'DESKLO_ICN')
    add(icn, 'DESKHI_ICN')
    for k in ('en', 'es'):
        add(os.path.join(out, 'GEM_KEY_' + k.upper()), 'GEM_KEY_' + k.upper())
    add(os.path.join(out, 'GEM_KEY_' + lang.upper()), 'GEM_KEY')

    # the apps (c68 + tools/mkgame.py --qdos)
    built = []
    if shutil.which('qcc'):
        for g, nm in APPS:
            tmp = os.path.join(out, nm)
            subprocess.run([sys.executable, os.path.join(HERE, 'mkgame.py'), g, tmp, lang, '--qdos'],
                           check=True, stdout=subprocess.DEVNULL)
            add(tmp, nm)
            built.append(nm)
    else:
        print('no qcc (xtc68): the apps are not built')
        if os.path.exists(os.path.join(out, 'NOTEPAD.APP')):
            add(os.path.join(out, 'NOTEPAD.APP'), 'NOTEPAD_APP')
            built.append('NOTEPAD_APP')

    # the example programs of the kit, ported from their sources (gemsrc/dri, tools/qpatch.py):
    # HELLO, DOODLE (+ DOODLE_RSC), RCS (+ RCS_RSC), and the console tools DATE, TIME, SIZE68
    for prg, rscs in (('HELLO.APP', ()), ('DOODLE.APP', (('gem', 'DOODLE.RSC'),)),
                      ('RCS.PRG', (('apps', 'RCS.RSC'),)), ('DATE.PRG', ()), ('TIME.PRG', ()),
                      ('SIZE68.PRG', ())):
        add(os.path.join(out, prg), prg.replace('.', '_'))
        built.append(prg.replace('.', '_'))
        for d_, r in rscs:
            add(os.path.join(ROOT, 'gemport', d_, r), r.replace('.', '_'))

    # FONDO: the wallpaper editor (gemsrc/apps/fondo.s, assembled with QDOS: no traps)
    run_py('mkfondo.py', lang, os.path.join(out, 'fondo_tree.inc'))
    common.vasm(os.path.join(ROOT, 'gemsrc', 'apps', 'fondo.s'), os.path.join(out, 'fondo.bin'),
                {'QDOS': 1}, None, incs=[out])
    run_py('mkprg.py', os.path.join(out, 'fondo.bin'), os.path.join(out, 'FONDO.APP'))
    add(os.path.join(out, 'FONDO.APP'), 'FONDO_APP')
    built.append('FONDO_APP')

    # the wallpaper the VDI loads at start (gemvdi_wall.s): green bricks, as saved by FONDO
    add(None, 'WALLPAPR_DAT', struct.pack('>8H', 0xFCFF, 0xFCFF, 0xFCFF, 0, 0xFFCF, 0xFFCF, 0xFFCF, 0))

    # the fonts of vst_load_fonts: ASSIGN_SYS names them (the VDI reads "A:\ASSIGN.SYS"
    # and the font files named in it; QOS turns each "." into "_")
    fdir = os.path.join(out, 'fonts')
    run_py('mkfnt.py', fdir)
    fnts = []
    for src in sorted(os.listdir(os.path.join(ROOT, 'gemport', 'fonts'))):
        add(os.path.join(ROOT, 'gemport', 'fonts', src), src.replace('.', '_'))
        fnts.append(src.replace('.', '_'))
    for src in ('BIG6.FNT', 'PROP.FNT'):
        add(os.path.join(fdir, src), src.replace('.', '_'))
        fnts.append(src.replace('.', '_'))
    # the mouse cannot be detected: QIMSI, QIMI or KEYS (Ctrl+cursors move, Ctrl+Return clicks)
    add(None, 'GEM_MOUSE', b'KEYS\r\n')
    add(None, 'ASSIGN_SYS', ('; fonts for vst_load_fonts\r\n' + ''.join(n + '\r\n' for n in fnts)).encode())

    # DESKTOP_INF: the base one + the apps that were built
    base = open(os.path.join(ROOT, 'gemsrc', 'DESKTOP_QL.INF'), 'rb').read().split(b'\r\n')
    keep = [l for l in base if l and not l.startswith(b'#G 0F 28')]
    tail = [l for l in keep if l.startswith(b'#G 12 23')]
    keep = [l for l in keep if not l.startswith(b'#G 12 23')]
    apps = [INF_APPS[n].encode('latin1') for n in built]
    inf = b'\r\n'.join(keep + apps + tail) + b'\r\n'
    add(None, 'DESKTOP_INF', inf)

    # the floppy
    args = [os.path.join(d, 'boot') + '=boot']
    for dst, name in files:
        if name == 'boot':
            continue
        if name == DATASPACE_FILE:
            args.append('%s=%s:exec=%d' % (os.path.join(out, 'qgem5.raw'), name, exec_space(dst)))
        else:
            args.append('%s=%s' % (dst, name))
    img = os.path.join(out, 'gemql.img')
    subprocess.run([sys.executable, os.path.join(HERE, 'mkqldisk.py'), img, 'GEMQL'] + args, check=True)


def exec_space(path):
    """the data space the loader asks for: it is in its "XTcc" trailer"""
    b = open(path, 'rb').read()
    i = b.rfind(b'XTcc')
    return int.from_bytes(b[i + 4:i + 8], 'big')


if __name__ == '__main__':
    main()
