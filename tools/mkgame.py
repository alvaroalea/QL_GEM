#!/usr/bin/env python3
"""
mkgame.py - builds one QMac game as a GEM program (.APP)

  mkgame.py NAME OUT.APP [es|en]

NAME: qmines, qsol or qfree (gemsrc/qmgem/NAME.c). The C is compiled with c68
(qcc -S, xtc68), turned into vasm syntax by c68asm.py, assembled at three
addresses to find the relocations, and written as a GEMDOS program with
its relocation table.
"""
import os
import shutil
import struct
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, 'gemsrc', 'qmgem')
sys.path.insert(0, HERE)
import common  # noqa: E402
import reloc  # noqa: E402

GAMES = {'qmines': ['qmines'], 'qsol': ['qsol', 'cards'],
         'qfree': ['qfree', 'cards'], 'notepad': ['notepad']}
BSS = {'notepad': 90000}      # zeroed memory after the program (_bigbuf)
SHIM = ['qm_gem', 'qm_libc']
BASES = (0x41000, 0x53000, 0x65000)


def gemdos_table(offs):
    """GEMDOS relocation: first long = offset of the first one, then bytes
    (1 = add 254, 2..254 = distance to the next), 0 = end"""
    if not offs:
        return (0).to_bytes(4, 'big')
    t = bytearray(offs[0].to_bytes(4, 'big'))
    prev = offs[0]
    for o in offs[1:]:
        d = o - prev
        while d > 254:
            t.append(1)
            d -= 254
        t.append(d)
        prev = o
    t.append(0)
    return bytes(t)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    qdos = '--qdos' in sys.argv      # for the QDOS port: no traps, the calls go through the system table
    name, out = args[0], args[1]
    lang = args[2] if len(args) > 2 else 'en'
    tmp = tempfile.mkdtemp(prefix='mkgame')
    try:
        parts = GAMES[name] + SHIM
        asms = []
        for p in parts:
            shutil.copy(os.path.join(SRC, p + '.c'), tmp)
            r = subprocess.run(['qcc', '-S', '-I' + SRC, '-DQM_LANG=_' + lang,
                                os.path.join(tmp, p + '.c')],
                               capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=120)
            s = os.path.join(tmp, p + '.s')
            if not os.path.exists(s) or 'rror' in r.stdout + r.stderr:
                sys.stderr.write(r.stdout + r.stderr)
                raise SystemExit('c68 failed on ' + p)
            asms.append(s)
        full = os.path.join(tmp, name + '.s')
        subprocess.run([sys.executable, os.path.join(HERE, 'c68asm.py'), full,
                        os.path.join(SRC, 'qm_rt.s')] + asms, check=True)
        text = open(full).read()
        if qdos:
            text = 'QDOS    equ     1\n' + text
        builds = []
        for b in BASES:
            src = os.path.join(tmp, 'at%x.s' % b)
            open(src, 'w').write('        org     $%x\n' % b + text)
            binf = os.path.join(tmp, 'at%x.bin' % b)
            r = subprocess.run([common.VASM, '-quiet', '-m68000', '-Fbin',
                                '-no-opt', '-o', binf, src],
                               capture_output=True, text=True)
            if r.returncode or not os.path.exists(binf):
                sys.stderr.write(r.stdout + r.stderr)
                raise SystemExit('vasm failed')
            builds.append((b, open(binf, 'rb').read()))
        offs = reloc.find(builds)
        image = reloc.apply(builds[0][1], offs, -builds[0][0])   # as built at 0
        image += bytes(-len(image) & 1)
        hdr = struct.pack('>HLLLLLLH', 0x601A, len(image), 0, BSS.get(name, 0),
                         0, 0, 0, 0)
        with open(out, 'wb') as f:
            f.write(hdr + image + gemdos_table(offs))
        print('%s: %d bytes, %d relocations' % (out, len(image), len(offs)))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


main()
