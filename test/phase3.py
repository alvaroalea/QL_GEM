#!/usr/bin/env python3
"""Phase 3 test (GENonQDOS.md): the platform layer and the VDI as a QDOS job.
qgem3 draws a synthetic desktop and reports mouse, keys, clock and tick in a
log (flp1_q3log) when ESC is pressed. Two runs per ROM:
  QIMI  + built-in key table      mouse moved (+40,+20), left click, keys a Return Left
  QIMSI + custom flp1_GEM_KEY     the same, 'a' must come out as 'X' (the file is read)
  THOR, ICE                       the same as QIMI (ICE with the mICE ROM in the ROM port, its start routine patched to an RTS: the original starts its own desktop)
usage: test/phase3.py [js|min ...]     needs `python3 tools/qbuild.py` first
"""
import datetime, os, re, shutil, struct, sys, tempfile, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'phase0'))
import qrun
ROMS = {'js': 'js.rom', 'min': 'MIN198.rom'}
ROMDIR = os.path.expanduser('~/src/sQLux-mcp/build/roms')
Q = os.path.join(ROOT, 'build', 'q')


def run(rom, mouse, custom_keys, work, alive=False):
    d = tempfile.mkdtemp(prefix='q3_', dir=work)
    shutil.copy(os.path.join(Q, 'qgem3'), d)
    if custom_keys:                      # 'a' -> scan $1E, 'X'
        t = bytearray(open(os.path.join(Q, 'GEM_KEY_EN'), 'rb').read())
        struct.pack_into('>H', t, 4 + 2 * 0x61, (0x1E << 8) | 0x58)
        open(os.path.join(d, 'GEM_KEY'), 'wb').write(t)
    open(os.path.join(d, 'boot'), 'w', newline='\n').write(
        '10 EXEC_W flp1_qgem3\n20 MODE 8: CLS\n30 OPEN_NEW #3,flp1_done: CLOSE #3\n'
        + ('40 n=0\n50 REPeat lp\n60 PAUSE 50\n70 n=n+1\n'
           '80 OPEN_NEW #3,\'flp1_tk\'&n: CLOSE #3\n90 END REPeat lp\n' if alive else ''))
    open(os.path.join(d, 'GEM_MOUSE'), 'w').write(mouse + '\n')
    if mouse == 'ICE':                   # the mICE ROM starts its own desktop: its start routine becomes an RTS
        mr = bytearray(open(os.path.join(ROMDIR, 'mICE_21.rom'), 'rb').read())
        i = (mr[6] << 8) | mr[7]
        mr[i:i + 2] = b'\x4e\x75'
        open(os.path.join(d, 'mice_noinit.rom'), 'wb').write(mr)
        shutil.copy(os.path.join(ROMDIR, ROMS[rom]), d)      # (ROMPORT is relative to ROMDIR)
    ini = os.path.join(d, 'sqlux.ini')
    open(ini, 'w').write('SYSROM = %s\nROMDIR = %s\nRAMTOP = 640\nSPEED = 1.0\n'
                         'SKIP_BOOT = 1\nFAST_STARTUP = 1\nBOOT_DEVICE = flp1\nMOUSE = %s\n%s'
                         'DEVICE = flp1,%s/,qdos-like\n' % (ROMS[rom], d if mouse == 'ICE' else ROMDIR, mouse,
                                                           'ROMPORT = mice_noinit.rom\n' if mouse == 'ICE' else '', d))
    q = qrun.Q(ini)
    try:
        time.sleep(5)
        if mouse == 'ICE':               # a bus mouse has to be sampled while it moves: single steps, like a slow hand
            for k in range(12):          # (the frame interrupt blinds the sampling for some ms: fast moves lose steps)
                q.call('mouse_move', dx=1, dy=1); time.sleep(0.5)
        else:
            for _ in range(4):
                q.call('mouse_move', dx=10, dy=5); time.sleep(0.3)
        q.call('mouse_buttons', buttons=['left']); time.sleep(0.6)
        q.call('mouse_buttons', buttons=[]); time.sleep(0.6)
        for k in ('a', 'Return', 'Left'):
            q.call('press_key', key=k); time.sleep(0.6)
        time.sleep(1.2)
        q.shot(os.path.join(d, 'shot.png'))
        q.call('press_key', key='Escape'); time.sleep(3)
        if alive:                        # QIMI, THOR: the routine must stay resident
            for _ in range(8):
                q.call('mouse_move', dx=7, dy=-3); time.sleep(0.5)
    finally:
        q.close()
    log = os.path.join(d, 'q3log')
    return d, open(log).read().splitlines() if os.path.exists(log) else None, \
        os.path.exists(os.path.join(d, 'done'))


def check(name, ok, info):
    print('  %-34s %s %s' % (name, 'PASS' if ok else 'FAIL', info))
    return ok


def main():
    work = os.environ.get('QTMP', tempfile.gettempdir())
    ok = True
    for rom in sys.argv[1:] or ['js', 'min']:
        for mouse, custom in (('QIMI', False), ('QIMSI', True), ('THOR', False), ('ICE', False)):
            print('%s %s%s' % (rom, mouse, ' + custom keys' if custom else ''))
            d, log, done = run(rom, mouse, custom, work, alive=(mouse in ('QIMI', 'THOR')))
            print('  dir', d)
            if not log or len(log) < 4:
                ok = False; check('log written', False, log); continue
            print('  ' + '\n  '.join(log))
            m = re.match(r'MOUSE=(\w+) X=(-?\d+) Y=(-?\d+) BTN=(\d+) CLK=(\d+)', log[0])
            k = re.match(r'KEY=([0-9A-F]{4}) FIRST=([0-9A-F]{4}) SH=(\d+) NKEYS=(\d+)', log[1])
            dt = re.match(r'DATE=(\d+)-(\d+)-(\d+) (\d+):(\d+):(\d+)', log[2])
            tk = re.match(r'TICKS=(\d+)', log[3])
            r = [check('back to BASIC after ESC', done, ''),
                 check('mouse detected', bool(m) and m.group(1) == mouse, log[0][:12]),
                 check('cursor moved ' + ('right and down' if mouse == 'ICE' else '+40,+20'), bool(m) and (
                       (int(m.group(2)) >= 256 + 8 and int(m.group(3)) >= 128 + 8) if mouse == 'ICE' else
                       (int(m.group(2)), int(m.group(3))) == (296, 148)), m and (m.group(2), m.group(3))),
                 check('left click seen', bool(m) and int(m.group(5)) == 1 and m.group(4) == '0', m and m.group(4, 5)),
                 check('4 keys, last ESC', bool(k) and k.group(1) == '011B' and k.group(4) == '4', k and k.groups()),
                 check('key table (a -> %s)' % ('X' if custom else 'a'), bool(k) and k.group(2) == ('1E58' if custom else '1E61'), k and k.group(2)),
                 check('clock = host clock (+-2 min)', bool(dt) and abs(
                     (datetime.datetime(*map(int, dt.groups())) - datetime.datetime.now()).total_seconds()) < 120,
                     log[2]),
                 check('tick ~50 Hz (the run lasts ~8 s)', bool(tk) and 300 < int(tk.group(1)) < (1000 if mouse == 'ICE' else 600), tk and tk.group(1))]
            if mouse in ('QIMI', 'THOR'):
                tk = len([f for f in os.listdir(d) if f.startswith('tk')])
                r.append(check('BASIC alive with the mouse moving', tk >= 3, '%d loop files' % tk))
            ok = ok and all(r)
    sys.exit(0 if ok else 1)


main()
