#!/usr/bin/env python3
"""Phase 9 test (GENonQDOS.md): the optional items and the distribution.
  crash1/2/3  a Desktop application (CRASH1..3.APP: divide by zero, address error, illegal
              instruction; test/prg/crash9.c) fails: MT.TRAPV catches it, the AES is told
              (appl_exit) and the Desktop goes on: its menu bar is intact and the Options menu opens
  win         boot from the hard disk image build/q/gemql_win.win (QLWA; boot path win1_, drive A: = WIN1)
  winsub      the same with the files in a directory, boot path win2_gem_ (build/q/gemql_sub.win)
usage: test/phase9.py [js|min] [crash1|crash2|crash3|win|winsub]     needs `make ql` first
(the .win of winsub is made here: tools/qdisk.py --boot win2_gem_ --win 8 --name gemql_sub)
"""
import os, shutil, subprocess, sys, tempfile, time, zlib
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'phase0')); sys.path.insert(0, os.path.join(ROOT, 'test'))
import qrun, phase5
BQ = os.path.join(ROOT, 'build', 'q')
ok_all = True


def check(name, cond, info=''):
    global ok_all
    ok_all &= bool(cond)
    print('  %-4s %s %s' % ('PASS' if cond else 'FAIL', name, info), flush=True)


def menubar(q):
    """CRC of the menu bar rows of the screen (the first 9 lines of 128 bytes)"""
    return zlib.crc32(q.mem(0x20000, 128 * 9))


def ini(rom, d, devices):
    p = os.path.join(d, 'sqlux.ini')
    open(p, 'w').write('SYSROM = %s\nROMDIR = %s\nRAMTOP = 640\nSPEED = 1.0\nFAST_STARTUP = 1\nSKIP_BOOT = 1\n'
                       'BOOT_DEVICE = flp1\nMOUSE = QIMI\n%s' % (phase5.ROMS[rom], phase5.ROMDIR, devices))
    return p


def click(q, n=1):
    for _ in range(n):
        q.call('mouse_buttons', buttons=['left']); time.sleep(0.06)
        q.call('mouse_buttons', buttons=[]); time.sleep(0.06)


def goto(q, x, y):
    q.call('mouse_move', dx=-700, dy=-300); time.sleep(0.5)
    while x > 0 or y > 0:
        dx, dy = min(x, 120), min(y, 120)
        x -= dx; y -= dy
        q.call('mouse_move', dx=dx, dy=dy); time.sleep(0.3)


def flp_host(crash=0):
    d = tempfile.mkdtemp(prefix='q9_')
    host = os.path.join(d, 'flp1')
    shutil.copytree(os.path.join(BQ, 'gemql'), host)
    open(os.path.join(host, 'GEM_MOUSE'), 'w').write('QIMI\n')
    open(os.path.join(host, 'boot'), 'w', newline='\n').write('10 EXEC_W flp1_qgem5\n20 MODE 8: CLS\n')
    if crash:
        shutil.copy(os.path.join(BQ, 'CRASH%d.APP' % crash), os.path.join(host, 'DOODLE_APP'))
    return d, host


def crash(rom, k):
    d, host = flp_host(k)
    q = qrun.Q(ini(rom, d, 'DEVICE = flp1,%s/,qdos-like\n' % host))
    try:
        time.sleep(26)
        base = menubar(q)
        goto(q, 36, 32); click(q, 2); time.sleep(14)              # the window of FLP1
        goto(q, 415, 58); click(q, 2); time.sleep(30)             # DOODLE_APP = CRASHk.APP (its icon, first row of the window): 1.5 s, then it fails
        after = menubar(q)
        q.shot(os.path.join(d, 'after.png'))
        before = zlib.crc32(q.mem(0x20000, 128 * 80))
        goto(q, 66, 5); click(q); time.sleep(3)                   # (File menu: the Desktop answers)
        menu = zlib.crc32(q.mem(0x20000, 128 * 80))
        q.call('mouse_move', dx=0, dy=60); time.sleep(0.5)
        q.shot(os.path.join(d, 'menu.png'))
    finally:
        q.close()
    check('%s CRASH%d: back to the Desktop (menu bar as at the start)' % (rom, k), after == base, os.path.join(d, 'after.png'))
    check('%s CRASH%d: the Desktop answers (a menu opens)' % (rom, k), menu != before,
          os.path.join(d, 'menu.png'))


def winboot(rom, sub):
    name, prefix = ('gemql_sub', 'win2_gem_') if sub else ('gemql_win', 'win1_')
    if sub:
        subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'qdisk.py'), '--boot', prefix, '--win', '8',
                        '--name', name], check=True, stdout=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
    d = tempfile.mkdtemp(prefix='q9w_')
    os.makedirs(os.path.join(d, 'fl'))
    shutil.copy(os.path.join(BQ, name + '.win'), os.path.join(d, 'gem.win'))
    unit = prefix[:4]
    open(os.path.join(d, 'fl', 'boot'), 'w', newline='\n').write('10 LRUN %sboot\n' % prefix)
    q = qrun.Q(ini(rom, d, 'DEVICE = flp1,%s/fl/,qdos-like\nDEVICE = %s,%s/gem.win,qdos-fs\n' % (d, unit, d)))
    try:
        time.sleep(50)
        n = sum(1 for b in q.mem(0x20000, 0x8000) if b)
        bar = menubar(q)
        q.shot(os.path.join(d, 'desk.png'))
    finally:
        q.close()
    d0, host0 = flp_host()
    q = qrun.Q(ini(rom, d0, 'DEVICE = flp1,%s/,qdos-like\n' % host0))
    try:
        time.sleep(26)
        ref = menubar(q)
    finally:
        q.close()
    check('%s boot from %s (%s.win): the Desktop is up (menu bar as from the floppy)' % (rom, prefix, name),
          n > 8000 and bar == ref, '(%d bytes lit) %s' % (n, os.path.join(d, 'desk.png')))


if __name__ == '__main__':
    roms = [x for x in sys.argv[1:] if x in phase5.ROMS] or ['js']
    sel = [x for x in sys.argv[1:] if x not in phase5.ROMS]
    for rom in roms:
        print(rom)
        for k in (1, 2, 3):
            if not sel or 'crash%d' % k in sel:
                crash(rom, k)
        if not sel or 'win' in sel:
            winboot(rom, False)
        if not sel or 'winsub' in sel:
            winboot(rom, True)
    print('PASS' if ok_all else 'FAIL')
    sys.exit(0 if ok_all else 1)
