#!/usr/bin/env python3
"""Phase 6 test (GENonQDOS.md), stage (a) of the paths: the Desktop of qgem5 drives
QOS through the mouse and keyboard, and the GEMDOS calls it makes are read back from
the QOS trace ring (qos_trb, QOS_TRACE in qsys5.s).
  1. double click on the FLP1 icon  -> Dsetpath/Fsfirst "A:\\*.*" = 0, Fsnext ... until -49
  2. File > New Folder, "new", Return -> Dcreate("A:\\NEW") = 0, and the listing has one more entry
usage: test/phase6.py [js|min]        needs tools/qbuild.py first
"""
import os, re, sys, tempfile, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'phase0')); sys.path.insert(0, os.path.join(ROOT, 'test'))
import qrun, phase5
Q = os.path.join(ROOT, 'build', 'q')
MEM0 = 0x28000          # the job's memory is somewhere above this
BASE0 = 0x65000          # qsys5 is linked at this address (the loader moves it)
ok_all = True


def check(name, cond, info=''):
    global ok_all
    ok_all &= bool(cond)
    print('  %-4s %s %s' % ('PASS' if cond else 'FAIL', name, info))


def trace(q, base, syms):
    """the last 32 GEMDOS calls, oldest first: (function, result, first argument, text)"""
    mem = b''.join(q.mem(a, 0x8000) for a in range(MEM0, 0xC8000, 0x8000))
    def at(n, l): o = base + syms[n] - BASE0 - MEM0; return mem[o:o + l]
    tp = int.from_bytes(at('qos_trp', 2), 'big'); tb = at('qos_trb', 256)
    out = []
    for k in range(32):
        o = (tp + 8 * k) % 256
        fn = int.from_bytes(tb[o:o + 2], 'big'); r = int.from_bytes(tb[o + 2:o + 4], 'big', signed=True)
        a0 = int.from_bytes(tb[o + 4:o + 8], 'big'); st = ''
        if fn in (0x39, 0x3b, 0x3c, 0x3d, 0x41, 0x4e, 0x56) and MEM0 <= a0 < 0xC8000:
            st = q.mem(a0, 40).split(b'\0')[0].decode('latin1')
        if fn: out.append((fn, r, a0, st))
    return out


def run(rom):
    d = tempfile.mkdtemp(prefix='q6_')
    phase5.populate(d)
    open(os.path.join(d, 'boot'), 'w', newline='\n').write('10 EXEC_W flp1_qgem5\n20 MODE 8: CLS\n')
    ini = os.path.join(d, 'sqlux.ini')
    open(ini, 'w').write('SYSROM = %s\nROMDIR = %s\nRAMTOP = 640\nSPEED = 1.0\nSKIP_BOOT = 1\nFAST_STARTUP = 1\n'
                         'BOOT_DEVICE = flp1\nMOUSE = QIMI\nDEVICE = flp1,%s/,qdos-like\n' % (phase5.ROMS[rom], phase5.ROMDIR, d))
    img = open(os.path.join(Q, 'qimage.bin'), 'rb').read()
    lst = open(os.path.join(Q, 'qsys5.s.lst')).read()
    syms = {m.group(1): int(m.group(2), 16) for m in re.finditer(r'^(\w+)\s+[EA]:([0-9A-F]{8})', lst, re.M)}
    sig = img[img.find(b'A:\\GEM.PRG') - 2:][:16]
    q = qrun.Q(ini)
    try:
        time.sleep(14)
        mem = b''.join(q.mem(a, 0x8000) for a in range(MEM0, 0xC8000, 0x8000))
        base, i = None, mem.find(sig)
        while i >= 0:          # (the loader leaves an unrelocated copy too: the real one has the table pointing into itself)
            b = MEM0 + i - img.find(sig); o = b + syms['qsys_tab'] - BASE0 - MEM0
            if 0 <= o < len(mem) - 4 and int.from_bytes(mem[o:o + 4], 'big') == b + syms['qos_call'] - BASE0: base = b
            i = mem.find(sig, i + 1)
        q.call('mouse_move', dx=-700, dy=-300); time.sleep(0.5); q.call('mouse_move', dx=36, dy=32); time.sleep(0.5)
        for _ in range(2):          # double click (fast: the AES counts ticks of 20 ms)
            q.call('mouse_buttons', buttons=['left']); time.sleep(0.06)
            q.call('mouse_buttons', buttons=[]); time.sleep(0.06)
        time.sleep(9)
        t = trace(q, base, syms)
        i = max((k for k, e in enumerate(t) if e[0] == 0x4e and e[3] in ('A:\\*.*', 'A:\\*_*')), default=-1)
        check('double click: Fsfirst("A:\\*.*") = 0', i >= 0 and t[i][1] == 0, t[i] if i >= 0 else t[-3:])
        nxt = [e[1] for e in t[i + 1:] if e[0] == 0x4f]
        n1 = len(nxt)
        check('listing ends with ENMFIL (-49)', nxt and nxt[-1] == -49 and all(r == 0 for r in nxt[:-1]), nxt)
        # File > New Folder
        q.call('mouse_move', dx=-700, dy=-300); time.sleep(0.5); q.call('mouse_move', dx=66, dy=6); time.sleep(0.5)
        for dxy in ((0, 0), (-10, 38)):
            if dxy == (0, 0):
                q.call('mouse_buttons', buttons=['left']); time.sleep(0.4); q.call('mouse_buttons', buttons=[]); time.sleep(4)
            else:
                q.call('mouse_move', dx=dxy[0], dy=dxy[1]); time.sleep(1)
                q.call('mouse_buttons', buttons=['left']); time.sleep(0.4); q.call('mouse_buttons', buttons=[]); time.sleep(6)
        for k in ('n', 'e', 'w', 'Return'):
            q.call('press_key', key=k); time.sleep(0.5)
        time.sleep(4)
        t = trace(q, base, syms)
        mk = [e for e in t if e[0] == 0x39]
        check('New Folder: Dcreate("A:\\NEW") = 0', mk and mk[-1][3] == 'A:\\NEW' and mk[-1][1] == 0, mk[-1:] )
        j = max((k for k, e in enumerate(t) if e[0] == 0x39), default=-1)
        nxt2 = [e[1] for e in t[j + 1:] if e[0] == 0x4f]
        check('listing after it has one more entry', len(nxt2) == n1 + 1, '%d -> %d' % (n1, len(nxt2)))
        q.shot(os.path.join(d, 'shot.png'))
    finally:
        q.close()
    print('  screen:', os.path.join(d, 'shot.png'))


if __name__ == '__main__':
    for rom in [x for x in sys.argv[1:] if x in phase5.ROMS] or ['js']:
        print(rom)
        run(rom)
    print('PASS' if ok_all else 'FAIL')
    sys.exit(0 if ok_all else 1)
