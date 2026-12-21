#!/usr/bin/env python3
"""Phase 7 test (GENonQDOS.md): the disk built by tools/qdisk.py.
  1. boots from the directory build/q/gemql/ (sQLux flp1) and from the image build/q/gemql.img
     (QL5A floppy): the Desktop comes up (screen lit, no "done" file)
  2. vst_load_fonts: test/fonttest.s (QDOS=1) instead of GEM_PRG reads ASSIGN_SYS and loads
     the 6 fonts through QOS (LOADED=6, as in the original test/gem06_fonts.txt); checked
     by the CRC of the screen
  3. the clock of QOS (test/prg/clock7.s as GEM_PRG): Tsetdate/Tsettime/Tgetdate/Tgettime and the
     error for a wrong date
  4. the console tools DATE and TIME (as GEM_PRG): the text they write on the QDOS console
  5. each app (NOTEPAD, MINES, KLONDIKE, FREECELL) runs as the shell (copied over DESKTOP_APP):
     the AES loads it, it draws its window and keeps running
usage: test/phase7.py [js|min] [dir|img|apps]       needs tools/qbuild.py and tools/qdisk.py first
"""
import os, shutil, subprocess, sys, tempfile, time, zlib
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'phase0')); sys.path.insert(0, os.path.join(ROOT, 'test'))
import qrun, phase5
GQ = os.path.join(ROOT, 'build', 'q', 'gemql')
IMG = os.path.join(ROOT, 'build', 'q', 'gemql.img')
ok_all = True
FONT_REF = 0xF7B7D3FE     # CRC32 of the screen memory when fonttest is done (checked by eye: LOADED=6, EXTENT SWISS14=39)
OPT = [x.upper() for x in sys.argv[1:] if x.upper() in ('FONDO', 'NOTEPAD', 'MINES', 'KLONDIKE', 'FREECELL', 'HELLO', 'DOODLE', 'RCS')]


def check(name, cond, info=''):
    global ok_all
    ok_all &= bool(cond)
    print('  %-4s %s %s' % ('PASS' if cond else 'FAIL', name, info))


FONT_CRC = {}      # filled the first time the reference is known: see run()


def boot(rom, d, dev, wait, crc=False, gone_check=True):
    """starts sQLux with flp1 = dev, waits, returns (lit bytes, shot path)"""
    ini = os.path.join(d, 'sqlux.ini')
    open(ini, 'w').write('SYSROM = %s\nROMDIR = %s\nRAMTOP = 640\nSPEED = 1.0\nFAST_STARTUP = 1\n'
                         'SKIP_BOOT = 1\nBOOT_DEVICE = flp1\nMOUSE = QIMI\nDEVICE = flp1,%s\n' % (phase5.ROMS[rom], phase5.ROMDIR, dev))
    q = qrun.Q(ini)
    try:
        time.sleep(wait)
        shot = os.path.join(d, 'shot.png')
        q.shot(shot)
        # "done" is made by the boot file when EXEC_W returns: GEM ended (or did not start)
        gone = gone_check and os.path.exists(os.path.join(os.path.dirname(dev.split(',')[0]) if dev.endswith('.img') else dev.split(',')[0], 'done')) \
            or os.path.exists(os.path.join(d, 'done'))
        scr = q.mem(0x20000, 0x8000)
        if crc:
            return zlib.crc32(scr), shot
        return (0 if gone else sum(1 for b in scr if b)), shot
    finally:
        q.close()


def testboot(host):
    open(os.path.join(host, 'boot'), 'w', newline='\n').write(
        '10 EXEC_W flp1_qgem5\n20 MODE 8: CLS\n30 OPEN_NEW #3,flp1_done: CLOSE #3\n')


def run(rom, what):
    if what in ('dir', 'all'):
        d = tempfile.mkdtemp(prefix='q7_')
        host = os.path.join(d, 'flp1'); shutil.copytree(GQ, host); testboot(host)
        lit, shot = boot(rom, d, host + '/,qdos-like', 26)
        check('directory: boots to the Desktop', lit > 8000, '(%d bytes lit) %s' % (lit, shot))
    if what in ('img', 'all'):
        d = tempfile.mkdtemp(prefix='q7_')
        lit, shot = boot(rom, d, shutil.copy(IMG, os.path.join(d, 'gemql.img')) + ',qdos-native', 30)
        check('image: boots to the Desktop (BASIC screen = ~19900 lit)', lit > 25000, '(%d bytes lit) %s' % (lit, shot))
    if what in ('fonts', 'all'):
        d = tempfile.mkdtemp(prefix='q7_')
        host = os.path.join(d, 'flp1'); shutil.copytree(GQ, host); testboot(host)
        sys.path.insert(0, os.path.join(ROOT, 'tools')); import common
        common.vasm(os.path.join(ROOT, 'test', 'fonttest.s'), os.path.join(d, 'fonttest.bin'), {'QDOS': 1}, None)
        subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'mkprg.py'), os.path.join(d, 'fonttest.bin'),
                        os.path.join(host, 'GEM_PRG')], check=True)
        crc, shot = boot(rom, d, host + '/,qdos-like', 26, crc=True)
        check('fonts: 6 loaded through ASSIGN_SYS (screen CRC)', crc == FONT_REF, '%08X %s' % (crc, shot))
    if what in ('clock', 'all'):
        d = tempfile.mkdtemp(prefix='q7_')
        host = os.path.join(d, 'flp1'); shutil.copytree(GQ, host); testboot(host)
        shutil.copy(os.path.join(ROOT, 'build', 'q', 'CLOCK7.PRG'), os.path.join(host, 'GEM_PRG'))
        boot(rom, d, host + '/,qdos-like', 24)
        out = os.path.join(host, 'CLOCK7_OUT')
        got = open(out, 'rb').read() if os.path.exists(out) else b''
        dt, tm, bad = (int.from_bytes(got[0:2], 'big'), int.from_bytes(got[2:4], 'big'),
                       int.from_bytes(got[4:8], 'big', signed=True)) if len(got) == 8 else (0, 0, 0)
        check('clock: Tsetdate(2026-12-25) / Tgetdate', dt == 0x5D99, '%04X' % dt)
        check('clock: Tsettime(10:20:30) / Tgettime (hours and minutes)', tm >> 5 == 0x528F >> 5, '%04X' % tm)
        check('clock: a wrong date is an error', bad < 0, bad)
    if what in ('fp', 'all'):
        # the floating point of libgem (fp.c, m_*.c, compiled by c68 with int = 16 bits) against the FPU of the host
        import math, struct
        d = tempfile.mkdtemp(prefix='q7_')
        host = os.path.join(d, 'flp1'); shutil.copytree(GQ, host)
        shutil.copy(os.path.join(ROOT, 'build', 'q', 'FPTEST.PRG'), os.path.join(host, 'GEM_PRG'))
        testboot(host)
        boot(rom, d, host + '/,qdos-like', 24)
        out = os.path.join(host, 'FPTEST_OUT')
        got = open(out, 'rb').read() if os.path.exists(out) else b''
        check('fptest: the program writes its results', len(got) == 25 * 8 + 40 + 144 * 8, len(got))
        if len(got) == 25 * 8 + 40 + 144 * 8:
            md = struct.unpack('>25d', got[:200]); lo = struct.unpack('>10l', got[200:240]); ar = struct.unpack('>144d', got[240:])
            dv = [1.5, -2.25, 3.0e10, 1.0e-5, 7.0, 0.1]
            f32 = lambda x: struct.unpack('>l', struct.pack('>f', x))[0]
            fv = [1.5, -2.25, 0.1]
            exp = []
            for a in dv:
                for b in dv: exp += [a + b, a - b, a * b, a / b]
            check('fptest: + - * / of 36 pairs (exact)', all(abs(x - y) <= abs(y) * 2.3e-16 for x, y in zip(ar, exp)),
                  [(x, y) for x, y in zip(ar, exp) if abs(x - y) > abs(y) * 2.3e-16][:2])
            h = 0
            for a in dv:
                for b in dv: h = (h * 3 + (a < b) + 2 * (a == b)) & 0xFFFFFFFF
            check('fptest: comparisons', lo[0] & 0xFFFFFFFF == h, '%08X %08X' % (lo[0] & 0xFFFFFFFF, h))
            r32 = lambda x: struct.unpack('>f', struct.pack('>f', x))[0]
            x = r32(0.1)
            want = (f32(1.5), f32(-0.75), f32(r32(1.5 * x)), f32(r32(1.5 / x)))
            check('fptest: float + * /', tuple(lo[1:5]) == want, (lo[1:5], want))
            a = ((1.5 - 2.25) * 2.0 - 1.0) / 3.0
            check('fptest: op=, ++, conversions', abs(md[0] - a) < 1e-15 and abs(md[1] - a) < 1e-15 and abs(md[2] - (a + 1)) < 1e-15 and
                  md[3] == 123456789 and md[4] == 12345 and md[5] == -5 and md[6] == 3e9 and lo[5] == -2 and lo[6] == 1000000000 and
                  abs(md[7] - struct.unpack('>f', struct.pack('>f', 0.1))[0]) < 1e-9, (md[:8], lo[5:7]))
            ref = [math.sqrt(2), math.sin(1), math.cos(1), math.e, math.log(10), 2 ** .5, math.atan(1), -3.0, 3.0, math.tan(.5),
                   math.atan2(1, 2), math.sinh(1), math.fmod(10.5, 3), 3.0, math.asin(.5), 1024.0, 1000.0]
            bad = [(i + 8, md[i + 8], r) for i, r in enumerate(ref) if abs(md[i + 8] - r) > abs(r) * 1e-13]
            check('fptest: sqrt sin cos exp log pow atan floor fabs tan atan2 sinh fmod log10 asin ldexp', not bad, bad[:3])
            check('fptest: ints and floats compared', lo[8] == 7, lo[8])
    if what in ('cli', 'all'):
        for prg in ('DATE', 'TIME', 'SIZE68'):
            d = tempfile.mkdtemp(prefix='q7_')
            host = os.path.join(d, 'flp1'); shutil.copytree(GQ, host)
            open(os.path.join(host, 'boot'), 'w', newline='\n').write(
                '10 MODE 8: CLS\n20 EXEC_W flp1_qgem5\n30 PAUSE 2000\n')
            shutil.copy(os.path.join(host, prg + '_PRG'), os.path.join(host, 'GEM_PRG'))
            lit, shot = boot(rom, d, host + '/,qdos-like', 26, gone_check=False)
            check('%s on the QDOS console (black screen, a few lines of text)' % prg, 60 < lit < 4000,
                  '(%d bytes lit) %s' % (lit, shot))
    if what in ('sz', 'all'):
        d = tempfile.mkdtemp(prefix='q7_')
        host = os.path.join(d, 'flp1'); shutil.copytree(GQ, host)
        open(os.path.join(host, 'boot'), 'w', newline='\n').write(
            '10 MODE 8: CLS\n20 EXEC_W flp1_qgem5\n30 PAUSE 2000\n')
        shutil.copy(os.path.join(ROOT, 'build', 'q', 'EXECSZ.PRG'), os.path.join(host, 'GEM_PRG'))
        lit, shot = boot(rom, d, host + '/,qdos-like', 26, gone_check=False)
        check('SIZE68 A:\\HELLO.APP: opens, reads and prints the sizes (screen of text, see the picture)', 200 < lit < 6000,
              '(%d bytes lit) %s' % (lit, shot))
    if what in ('apps', 'all'):
        apps = [x for x in ('FONDO', 'NOTEPAD', 'MINES', 'KLONDIKE', 'FREECELL', 'HELLO', 'DOODLE', 'RCS') if x in OPT or not OPT]
        for app in apps:
            d = tempfile.mkdtemp(prefix='q7_')
            host = os.path.join(d, 'flp1'); shutil.copytree(GQ, host); testboot(host)
            shutil.copy(os.path.join(host, app + ('_PRG' if app == 'RCS' else '_APP')), os.path.join(host, 'DESKTOP_APP'))
            lit, shot = boot(rom, d, host + '/,qdos-like', 26)
            check('%s as the shell: draws its window' % app, lit > 8000, '(%d bytes lit) %s' % (lit, shot))


if __name__ == '__main__':
    a = sys.argv[1:]
    rom = next((x for x in a if x in phase5.ROMS), 'js')
    what = next((x for x in a if x in ('dir', 'img', 'apps', 'fonts', 'clock', 'cli', 'sz', 'fp')), 'all')
    print(rom); run(rom, what)
    print('PASS' if ok_all else 'FAIL')
    sys.exit(0 if ok_all else 1)
