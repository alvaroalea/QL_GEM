#!/usr/bin/env python3
"""Phase 8 test (GENonQDOS.md): the matrix. JS and Minerva 1.98 (neither has TK2: the sQLux ini loads
no extension), the disk of build/q/gemql/ as flp1.
  matrix  RAM 640K / 768K / 4M: boots to the Desktop and stays there
  cycles  100 times EXEC_W qgem5_t, the Desktop being QUITAPP.APP (appl_init, 0.4 s, appl_exit): every
          cycle must leave MT.FREE as it was (qgem5_t makes a file flp1_fr<MT.FREE>: one file = no leak)
  pexec   PEXEC8.PRG as GEM.PRG: 100 Pexec(0) of HELLO5.PRG; all end with 7 and Malloc(-1) is the same after
  keys    NOTEPAD as the shell and 300 keys typed at full speed: the queue drops keys but nothing hangs,
          and the text is on the screen
  nomouse GEM_MOUSE says KEYS (the mouse cannot be detected; it is named in flp1_GEM_MOUSE): Ctrl+cursors move the pointer, Ctrl+D double clicks (opens FLP1)
usage: test/phase8.py [js|min] [matrix|cycles|pexec|keys|nomouse]     needs `make ql` first
"""
import os, shutil, sys, tempfile, time, zlib
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'phase0')); sys.path.insert(0, os.path.join(ROOT, 'test'))
import qrun, phase5
GQ = os.path.join(ROOT, 'build', 'q', 'gemql')
BQ = os.path.join(ROOT, 'build', 'q')
ok_all = True


def check(name, cond, info=''):
    global ok_all
    ok_all &= bool(cond)
    print('  %-4s %s %s' % ('PASS' if cond else 'FAIL', name, info), flush=True)


def newhost(extra=(), mouse='QIMI'):
    d = tempfile.mkdtemp(prefix='q8_')
    host = os.path.join(d, 'flp1'); shutil.copytree(GQ, host)
    open(os.path.join(host, 'GEM_MOUSE'), 'w').write(mouse + '\n')
    for src, dst in extra:
        shutil.copy(os.path.join(BQ, src), os.path.join(host, dst))
    return d, host


def ini(rom, d, host, ram=640, mouse='QIMI'):
    p = os.path.join(d, 'sqlux.ini')
    open(p, 'w').write('SYSROM = %s\nROMDIR = %s\nRAMTOP = %d\nSPEED = 1.0\nFAST_STARTUP = 1\nSKIP_BOOT = 1\n'
                       'BOOT_DEVICE = flp1\n%sDEVICE = flp1,%s/,qdos-like\n'
                       % (phase5.ROMS[rom], phase5.ROMDIR, ram, ('MOUSE = %s\n' % mouse) if mouse else '', host))
    return p


def boot(rom, d, host, wait, ram=640, mouse='QIMI', script='10 EXEC_W flp1_qgem5\n20 MODE 8: CLS\n30 OPEN_NEW #3,flp1_done: CLOSE #3\n'):
    open(os.path.join(host, 'boot'), 'w', newline='\n').write(script)
    q = qrun.Q(ini(rom, d, host, ram, mouse))
    time.sleep(wait)
    return q


def lit(q):
    return sum(1 for b in q.mem(0x20000, 0x8000) if b)


def matrix(rom):
    for ram in (640, 768, 4096):
        d, host = newhost()
        q = boot(rom, d, host, 26, ram)
        try:
            n = lit(q); shot = os.path.join(d, 'shot.png'); q.shot(shot)
        finally:
            q.close()
        check('%s %dK: Desktop up and still running' % (rom, ram), n > 8000 and not os.path.exists(os.path.join(host, 'done')),
              '(%d bytes lit) %s' % (n, shot))


def cycles(rom, n=100):
    d, host = newhost([('QUITAPP.APP', 'DESKTOP_APP'), ('qgem5_t', 'qgem5_t')])
    q = boot(rom, d, host, 0, script='10 FOR i=1 TO %d\n20 EXEC_W flp1_qgem5_t\n30 END FOR i\n40 MODE 8: CLS\n'
             '50 OPEN_NEW #3,flp1_done: CLOSE #3\n' % n)
    try:
        t0 = time.time()
        while time.time() - t0 < 3600 and not os.path.exists(os.path.join(host, 'done')):
            time.sleep(2)
    finally:
        q.close()
    fr = [f for f in os.listdir(host) if f.startswith('fr')]
    check('%s %d boot/exit cycles: back to BASIC, MT.FREE unchanged' % (rom, n), os.path.exists(os.path.join(host, 'done')) and len(fr) == 1,
          '(%.0f s) %s' % (time.time() - t0, fr))


def pexec(rom):
    d, host = newhost([('PEXEC8.PRG', 'GEM_PRG'), ('HELLO5.PRG', 'HELLO5_PRG')])
    q = boot(rom, d, host, 40, script='10 EXEC_W flp1_qgem5\n20 MODE 8: CLS\n30 OPEN_NEW #3,flp1_done: CLOSE #3\n')
    q.close()
    out = os.path.join(host, 'PEXEC8_OUT')
    g = open(out, 'rb').read() if os.path.exists(out) else b''
    v = [int.from_bytes(g[i:i + 4], 'big') for i in range(0, 16, 4)] if len(g) == 16 else [0, 0, 0, 0]
    check('%s Pexec x100: all %d end with 7' % (rom, v[3]), v[3] == 100 and v[0] == 100, v)
    check('%s Pexec x100: Malloc(-1) before = after' % rom, v[1] > 0 and v[1] == v[2], '%d %d' % (v[1], v[2]))


def settle(q, secs=90):
    """waits until the screen stops changing (the Desktop is slow in JS); returns its CRC"""
    last, t0, same = None, time.time(), 0
    while time.time() - t0 < secs:
        c = zlib.crc32(q.mem(0x20000, 0x8000))
        same = same + 1 if c == last else 0
        last = c
        if same >= 3:
            break
        time.sleep(2)
    return last


def keys(rom):
    d, host = newhost([('NOTEPAD_APP', 'DESKTOP_APP')])
    q = boot(rom, d, host, 26)
    try:
        c0 = settle(q)
        text = 'the quick brown fox jumps over the lazy dog 0123456789 ' * 5   # 285 characters
        for ch in text:
            q.call('press_key', key='space' if ch == ' ' else ch)
        c1 = settle(q)
        shot = os.path.join(d, 'shot.png'); q.shot(shot)
        q.call('press_key', key='Z'); q.call('press_key', key='Z')   # still alive: it answers a later key
        c2 = settle(q)
        alive = not os.path.exists(os.path.join(host, 'done'))
    finally:
        q.close()
    check('%s 285 keys at full speed: text appears, then it answers a later key' % rom, c1 != c0 and c2 != c1 and alive, shot)


def nomouse(rom):
    d, host = newhost(mouse='KEYS')
    q = boot(rom, d, host, 26, mouse=None)
    try:
        s0 = zlib.crc32(q.mem(0x20000, 0x8000))
        def key(k, m, n=1):
            for _ in range(n):       # (held 0.4 s: the shift state is read with KEYROW when the key is taken from the queue)
                q.call('press_key', key=k, modifiers=m, hold_ms=400); time.sleep(0.15)
        key('Left', ['ctrl'], 40); key('Up', ['ctrl'], 12)        # (256,128) -> x clamped to 0, y = 32 (not the menu bar)
        key('Right', ['ctrl'], 4)                                 # x = 32: on the FLP1 icon
        s1 = zlib.crc32(q.mem(0x20000, 0x8000))
        key('d', ['ctrl']); time.sleep(8)
        s2 = zlib.crc32(q.mem(0x20000, 0x8000))
        shot = os.path.join(d, 'shot.png'); q.shot(shot)
        alive = not os.path.exists(os.path.join(host, 'done'))
    finally:
        q.close()
    check('%s no mouse: Ctrl+cursors move the pointer' % rom, s1 != s0, '')
    check('%s no mouse: Ctrl+D (double click) opens the FLP1 window' % rom, s2 != s1 and alive, shot)


if __name__ == '__main__':
    a = sys.argv[1:]
    roms = [x for x in a if x in phase5.ROMS] or ['js', 'min']
    what = [x for x in a if x in ('matrix', 'cycles', 'pexec', 'keys', 'nomouse')] or ['matrix', 'cycles', 'pexec', 'keys', 'nomouse']
    for rom in roms:
        print(rom, flush=True)
        for w in what:
            globals()[w](rom)
    print('PASS' if ok_all else 'FAIL')
    sys.exit(0 if ok_all else 1)
