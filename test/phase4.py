#!/usr/bin/env python3
"""Phase 4 test (GENonQDOS.md): QOS, the GEMDOS replacement on QDOS.
qgem4 runs q4test (memory, files, search, drives, errors) and leaves PASS/FAIL
lines in flp1_q4log. The host directory has games/pong.prg ("pong") and a
games/sub directory. Drive A: = FLP1 (default table).
usage: test/phase4.py [js|min ...]     needs `python3 tools/qbuild.py` first
"""
import os, shutil, sys, tempfile, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'phase0'))
import qrun
ROMS = {'js': 'js.rom', 'min': 'MIN198.rom'}
ROMDIR = os.path.expanduser('~/src/sQLux-mcp/build/roms')
Q = os.path.join(ROOT, 'build', 'q')


def run(rom, work):
    d = tempfile.mkdtemp(prefix='q4_', dir=work)
    shutil.copy(os.path.join(Q, 'qgem4'), d)
    shutil.copy(os.path.join(Q, 'HELLO5.PRG'), os.path.join(d, 'HELLO5_PRG'))
    os.makedirs(os.path.join(d, 'games', 'sub'))
    open(os.path.join(d, 'games', 'pong.prg'), 'w').write('pong')
    open(os.path.join(d, 'games', 'sub', 'x.txt'), 'w').write('x')
    open(os.path.join(d, 'boot'), 'w', newline='\n').write(
        '10 D$="A=FLP1,G=RAM1"\n15 EXEC_W flp1_qgem4\n20 MODE 8: CLS\n30 OPEN_NEW #3,flp1_done: CLOSE #3\n')
    ini = os.path.join(d, 'sqlux.ini')
    open(ini, 'w').write('SYSROM = %s\nROMDIR = %s\nRAMTOP = 640\nSPEED = 1.0\n'
                         'SKIP_BOOT = 1\nFAST_STARTUP = 1\nBOOT_DEVICE = flp1\n'
                         'DEVICE = flp1,%s/,qdos-like\n' % (ROMS[rom], ROMDIR, d))
    q = qrun.Q(ini)
    try:
        for _ in range(int(os.environ.get('Q4WAIT', '60'))):
            time.sleep(1)
            if os.path.exists(os.path.join(d, 'done')):
                break
        time.sleep(1)
        q.shot(os.path.join(d, 'shot.png'))
    finally:
        q.close()
    log = os.path.join(d, 'q4log')
    return d, open(log).read().splitlines() if os.path.exists(log) else None, \
        os.path.exists(os.path.join(d, 'done'))


def main():
    work = os.environ.get('QTMP', tempfile.gettempdir())
    ok = True
    for rom in sys.argv[1:] or ['js', 'min']:
        d, log, done = run(rom, work)
        print('%s  (%s)' % (rom, d))
        if not log:
            print('  NO LOG; back to BASIC:', done); ok = False; continue
        for l in log:
            if not l.startswith('PASS'):
                print('  ' + l)
        npass = sum(l.startswith('PASS') for l in log)
        nfail = sum(l.startswith('FAIL') for l in log)
        print('  %d PASS, %d FAIL, back to BASIC: %s' % (npass, nfail, done))
        ok = ok and nfail == 0 and done and npass > 50
    print('PASS' if ok else 'FAIL')
    sys.exit(0 if ok else 1)


main()
