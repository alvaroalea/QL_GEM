#!/usr/bin/env python3
"""Phase 2 test (GENonQDOS.md): qboot as a QDOS job in sQLux (JS and Minerva).
 1. 100 times EXEC_W qboot_t: every cycle must leave MT.FREE as it was
    (qboot_t makes a file flp1_fr<MT.FREE>: one file = no leak)
 2. qboot (waits for a key): the pattern is on the screen, a key from the
    host makes it return to BASIC
usage: test/phase2.py [js|min ...]      needs `python3 tools/qbuild.py` first
"""
import os, shutil, sys, tempfile, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'phase0'))
import qrun
ROMS = {'js': 'js.rom', 'min': 'MIN198.rom'}
ROMDIR = os.path.expanduser('~/src/sQLux-mcp/build/roms')
Q = os.path.join(ROOT, 'build', 'q')


def run(rom, boot, work, secs, key=None):
    d = tempfile.mkdtemp(prefix='q2_', dir=work)
    for f in ('qboot', 'qboot_t'):
        shutil.copy(os.path.join(Q, f), d)
    open(os.path.join(d, 'boot'), 'w', newline='\n').write(boot)
    ini = os.path.join(d, 'sqlux.ini')
    open(ini, 'w').write('SYSROM = %s\nROMDIR = %s\nRAMTOP = 640\nSPEED = 1.0\n'
                         'SKIP_BOOT = 1\nFAST_STARTUP = 1\nBOOT_DEVICE = flp1\n'
                         'DEVICE = flp1,%s/,qdos-like\n' % (ROMS[rom], ROMDIR, d))
    q = qrun.Q(ini)
    shot = None
    try:
        time.sleep(secs[0])
        shot = os.path.join(d, 'shot.png')
        q.shot(shot)
        if key:
            q.call('press_key', key=key)
        time.sleep(secs[1])
    finally:
        q.close()
    return d, shot


def main():
    roms = sys.argv[1:] or ['js', 'min']
    work = os.environ.get('QTMP', tempfile.gettempdir())
    ok = True
    for rom in roms:
        d, _ = run(rom, '10 FOR i=1 TO 100\n20 EXEC_W flp1_qboot_t\n30 END FOR i\n'
                   '40 MODE 8: CLS\n50 OPEN_NEW #3,flp1_done: CLOSE #3\n',
                   work, (4, 150))
        fr = [f for f in os.listdir(d) if f.startswith('fr')]
        r1 = os.path.exists(os.path.join(d, 'done')) and len(fr) == 1
        print('%s cycles: done=%s free-files=%s -> %s'
              % (rom, os.path.exists(os.path.join(d, 'done')), fr, 'PASS' if r1 else 'FAIL'))
        d, shot = run(rom, '10 EXEC_W flp1_qboot\n20 MODE 8: CLS\n'
                      '30 OPEN_NEW #3,flp1_done: CLOSE #3\n', work, (4, 3), key='a')
        r2 = os.path.exists(os.path.join(d, 'done'))
        print('%s key: back to BASIC=%s (screen: %s)' % (rom, r2, shot))
        ok = ok and r1 and r2
    sys.exit(0 if ok else 1)


main()
