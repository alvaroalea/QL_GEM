#!/usr/bin/env python3
"""
qdisk.py - the distribution of GEM on QDOS (GENonQDOS.md, phase 7)

  qdisk.py [--lang en|es] [--out DIR] [--boot PREFIX] [--win MB]    needs tools/qbuild.py first

--boot PREFIX  where GEM lives = the system drive P: (default flp1_; win1_; win2_gem_ ...). It is
               defined once, in the `boot` file (D$=\"win2_gem\" + EXEC_W win2_gem_qgem5); everything
               else (GEM_DRV, GEM_MOUSE, GEM_KEY, fonts, RSC) is read from P:. With --win also the
               names inside the image.
--drives L=PFX,...  the drives of GEM_DRV and their icons (default A=FLP1,B=FLP2,C=WIN1,M=RAM1)
--win MB       write NAME.win (QLWA, MB megabytes, with qxltool) instead of the floppy NAME.img
--name NAME    base name of the outputs (default gemql: gemql/ and gemql.img)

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
    boot_prefix = 'flp1_'
    if '--boot' in args:
        i = args.index('--boot')
        boot_prefix = args[i + 1].lower()
        del args[i:i + 2]
        if not boot_prefix.endswith('_'):
            boot_prefix += '_'
    oname = 'gemql'
    if '--name' in args:
        i = args.index('--name')
        oname = args[i + 1]
        del args[i:i + 2]
    drv_arg = 'A=FLP1,B=FLP2,C=WIN1,M=RAM1'
    if '--drives' in args:
        i = args.index('--drives')
        drv_arg = args[i + 1].upper()
        del args[i:i + 2]
    win_mb = 0
    if '--win' in args:
        i = args.index('--win')
        win_mb = int(args[i + 1])
        del args[i:i + 2]
    unit = boot_prefix[:-1].upper()               # "FLP1", "WIN2_GEM": the system drive P:
    # the other drives (GEM_DRV; no detection): letter -> QDOS prefix; the Desktop gets an icon of each
    drives = [x.split('=') for x in drv_arg.split(',')]
    dstr = 'D$="%s": ' % unit
    gem = os.path.join(ROOT, 'gemport', 'gem')
    d = os.path.join(out, oname)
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

    add(None, 'boot', ('10 %sEXEC_W %sqgem5\n20 MODE 8: CLS\n' % (dstr, boot_prefix)).encode())
    add(os.path.join(out, 'qgem5'), 'qgem5')
    add(os.path.join(out, 'GEM.PRG'), 'GEM_PRG')
    add(os.path.join(gem, 'GEM.RSC'), 'GEM_RSC')
    add(os.path.join(out, 'DESKTOP.APP'), 'DESKTOP_APP')
    rsc = os.path.join(out, 'DESKTOP.RSC')     # the original with the "Desktop info" box of this port
    subprocess.run([sys.executable, os.path.join(HERE, 'mkdeskrsc.py'), os.path.join(gem, 'DESKTOP.RSC'), rsc],
                   check=True)
    add(rsc, 'DESKTOP_RSC')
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
                           check=True, stdout=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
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
    # the mouse cannot be detected: QIMSI (what the images ship), QIMI or KEYS (the default without the file:
    # Ctrl+cursors move; F1 click, F2 double click, F3 holds the button)
    add(None, 'GEM_MOUSE', b'QIMSI\r\n')
    add(None, 'config', config_basic(boot_prefix, lang))
    add(None, 'GEM_DRV', ''.join('%s=%s\r\n' % (a, b) for a, b in drives).encode())
    add(None, 'ASSIGN_SYS', ('; fonts for vst_load_fonts\r\n' + ''.join(n + '\r\n' for n in fnts)).encode())

    # DESKTOP_INF: the base one + the apps that were built
    base = open(os.path.join(ROOT, 'gemsrc', 'DESKTOP_QL.INF'), 'rb').read().split(b'\r\n')
    keep = [l for l in base if l and not l.startswith(b'#G 0F 28') and not l.startswith(b'#M ')]
    mlines = [('#M %02X %02X %s FF %s %s@ @ ' % (k // 4, k % 4, '01' if lab.startswith('FLP') else '00', ltr, lab)).encode()
              for k, (ltr, lab) in enumerate(drives)]       # 4 x 4 icons at most (columns of 4)
    keep = keep[:5] + mlines + keep[5:]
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
    img = os.path.join(out, oname + '.img')
    if not win_mb:
        subprocess.run([sys.executable, os.path.join(HERE, 'mkqldisk.py'), img, 'GEMQL'] + args, check=True)

    if win_mb:
        # the hard disk image (QLWA, as QXL.WIN: sQLux, QL emulators, Q68/QL-SD via qxltool/qltools).
        # The files go under the subdirectory of the boot prefix, if it has one (win2_gem_ -> gem_NAME)
        sub = boot_prefix.split('_', 1)[1] if '_' in boot_prefix[:-1] else ''
        win = os.path.join(out, oname + '.win')
        if os.path.exists(win):
            os.remove(win)
        subprocess.run(['qxltool', '-w', win, str(win_mb), 'GEMQL'], check=True, stdout=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
        cmds = []
        if sub:
            cmds.append('mkdir ' + sub.rstrip('_'))
        for dst, name in files:
            if name == DATASPACE_FILE:                # the XTcc trailer of the file gives the data space
                dst = os.path.join(d, name)   # (already)
            cmds.append('wr %s %s%s' % (dst, sub, name))
        subprocess.run(['qxltool', '-w', '-c', ';'.join(cmds), win], check=True, stdout=subprocess.DEVNULL, stdin=subprocess.DEVNULL)


def config_basic(dev, lang):
    """the SuperBASIC program `config` (LRUN dev_config): menu of the mouse, rewrites P:\\GEM_MOUSE.
    The boot path is written in it (LRUN clears the variables: D$ of `boot` is gone)"""
    t = {'en': ('GEM mouse setup', 'Choose the mouse of GEM:', 'keyboard, no mouse',
                'X - exit without changes', 'Choice? ', 'Written: ', 'GEM_MOUSE = ', 'No changes.'),
         'es': ('Configuracion del raton de GEM', 'Elige el raton de GEM:', 'teclado, sin raton',
                'X - salir sin cambios', 'Opcion? ', 'Escrito: ', 'GEM_MOUSE = ', 'Sin cambios.')}[lang]
    L = ['100 dev$ = "%s"' % dev,
         '110 CLS',
         '120 PRINT "%s"' % t[0],
         '130 PRINT',
         '140 PRINT "%s"' % t[1],
         '150 PRINT " 1 - QIMSI"',
         '160 PRINT " 2 - QIMI"',
         '170 PRINT " 3 - KEYS (%s)"' % t[2],
         '172 PRINT " 4 - THOR"',
         '174 PRINT " 5 - ICE"',
         '180 PRINT " %s"' % t[3],
         '190 PRINT',
         '200 PRINT "%s";' % t[4],
         '210 REPeat ask',
         '220   k$ = INKEY$(-1)',
         '230   IF k$ INSTR "12345xX" THEN EXIT ask',
         '240 END REPeat ask',
         '250 PRINT k$',
         '260 IF k$ INSTR "xX" THEN PRINT "%s": STOP' % t[7],
         '270 IF k$ == "1" THEN m$ = "QIMSI"',
         '280 IF k$ == "2" THEN m$ = "QIMI"',
         '290 IF k$ == "3" THEN m$ = "KEYS"',
         '292 IF k$ == "4" THEN m$ = "THOR"',
         '294 IF k$ == "5" THEN m$ = "ICE"',
         '300 WHEN ERRor',
         '310   CONTINUE',
         '320 END WHEN',
         '330 DELETE dev$ & "GEM_MOUSE"',
         '340 WHEN ERRor',
         '350 END WHEN',
         '360 OPEN_NEW #3, dev$ & "GEM_MOUSE"',
         '370 PRINT #3; m$',
         '380 CLOSE #3',
         '390 PRINT "%s" & m$ & " (" & dev$ & "GEM_MOUSE)"' % t[6]]
    return ('\n'.join(L) + '\n').encode()


def exec_space(path):
    """the data space the loader asks for: it is in its "XTcc" trailer"""
    b = open(path, 'rb').read()
    i = b.rfind(b'XTcc')
    return int.from_bytes(b[i + 4:i + 8], 'big')


if __name__ == '__main__':
    main()
