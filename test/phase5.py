#!/usr/bin/env python3
"""Phase 5 test (GENonQDOS.md): GEM.PRG (the AES) and DESKTOP.APP as programs
of the QDOS job started by qgem5. The host directory is flp1 (A:) and holds the
files with the QOS names (GEM.RSC -> GEM_RSC...). Takes screenshots.
usage: test/phase5.py [js|min] [--wait S] [--keep]     needs tools/qbuild.py first
"""
import os, shutil, subprocess, sys, tempfile, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'phase0'))
import qrun
ROMS = {'js': 'js.rom', 'min': 'MIN198.rom'}
ROMDIR = os.path.expanduser('~/src/sQLux-mcp/build/roms')
Q = os.path.join(ROOT, 'build', 'q')
GEM = os.path.join(ROOT, 'gemport', 'gem')


def populate(d, mouse='QIMI'):
    open(os.path.join(d, 'GEM_MOUSE'), 'w').write(mouse + '\n')
    shutil.copy(os.path.join(Q, 'qgem5'), d)
    open(os.path.join(d, 'THIS_IS_A_LONG_NAME_FILE_TXT'), 'w').write('long name file\n')   # 28 characters
    open(os.path.join(d, 'HELLO_TXT'), 'w').write('hello from a .TXT\n')
    for src, dst in ((os.path.join(Q, 'GEM.PRG'), 'GEM_PRG'),
                     (os.path.join(Q, 'DESKTOP.APP'), 'DESKTOP_APP'),
                     (os.path.join(GEM, 'GEM.RSC'), 'GEM_RSC'),
                     (os.path.join(GEM, 'DESKTOP.RSC'), 'DESKTOP_RSC'),
                     (os.path.join(Q, 'NOTEPAD.APP'), 'NOTEPAD_APP'),
                     (os.path.join(ROOT, 'gemsrc', 'DESKTOP_QL.INF'), 'DESKTOP_INF')):
        shutil.copy(src, os.path.join(d, dst))
    icn = os.path.join(d, 'DESKLO_ICN')
    subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'mkicons.py'), icn], check=True)
    shutil.copy(icn, os.path.join(d, 'DESKHI_ICN'))


def run(rom, wait, keep):
    d = tempfile.mkdtemp(prefix='q5_')
    populate(d)
    open(os.path.join(d, 'boot'), 'w', newline='\n').write(
        '10 EXEC_W flp1_qgem5\n20 MODE 8: CLS\n30 OPEN_NEW #3,flp1_done: CLOSE #3\n')
    ini = os.path.join(d, 'sqlux.ini')
    open(ini, 'w').write('SYSROM = %s\nROMDIR = %s\nRAMTOP = 640\nSPEED = 1.0\n'
                         'SKIP_BOOT = 1\nFAST_STARTUP = 1\nBOOT_DEVICE = flp1\n'
                         'DEVICE = flp1,%s/,qdos-like\n' % (ROMS[rom], ROMDIR, d))
    q = qrun.Q(ini)
    try:
        t0 = time.time()
        n = 0
        while time.time() - t0 < wait:
            time.sleep(1)
            n += 1
            if os.path.exists(os.path.join(d, 'done')):
                break
        q.shot(os.path.join(d, 'shot.png'))
        scr = q.mem(0x20000, 0x8000)
        lit = sum(1 for b in scr if b)
        # the Desktop: grey pattern + menu bar + icons; black screen = GEM did not start
        ok = lit > 8000 and not os.path.exists(os.path.join(d, 'done'))
        print('  screen bytes lit: %d  GEM still running (no done): %s' % (lit, not os.path.exists(os.path.join(d, 'done'))))
        print('PASS' if ok else 'FAIL')
    finally:
        q.close()
    print('%s: %s' % (rom, d))
    return d


if __name__ == '__main__':
    a = sys.argv[1:]
    wait = 30
    if '--wait' in a:
        i = a.index('--wait'); wait = float(a[i + 1]); del a[i:i + 2]
    keep = '--keep' in a
    for rom in [x for x in a if x in ROMS] or ['js']:
        run(rom, wait, keep)
