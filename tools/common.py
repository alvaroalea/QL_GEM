"""common helpers for the QL build scripts (run vasm, font from the ROM...)"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, 'src')
BUILD = os.path.join(ROOT, 'build')
VASM = os.environ.get('VASM', 'vasmm68k_mot')


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode:
        sys.stderr.write(r.stdout + r.stderr)
        raise SystemExit('failed: ' + ' '.join(cmd))
    return r.stdout + r.stderr


def vasm(src, out, defs, listing=None, incs=()):
    cmd = [VASM, '-quiet', '-m68000', '-Fbin', '-o', out]
    for i in list(incs) + [SRC, BUILD]:
        cmd += ['-I', i]
    for k, v in defs.items():
        cmd += ['-D%s=%s' % (k, v)]
    if listing:
        cmd += ['-L', listing, '-Lnf']
    cmd.append(src)
    run(cmd)
    syms = {}
    if listing:
        for l in open(listing, errors='replace'):
            m = re.match(r'^(\w+)\s+[A-Z]:([0-9A-F]+)$', l.strip())
            if m:
                syms[m.group(1)] = int(m.group(2), 16)
            m = re.match(r'^([0-9A-F]{8}) [A-Z]+ (\w+)$', l.strip())
            if m:
                syms[m.group(2)] = int(m.group(1), 16)
    return syms


def font_from_rom(rom):
    """QL ROM font: header $1F,$60 then 97 chars x 9 bytes ('A' known)."""
    d = open(rom, 'rb').read()
    A = bytes([0x38, 0x44, 0x44, 0x7C, 0x44, 0x44, 0x44, 0x00, 0x00])
    for i in range(len(d) - 900):
        if d[i] == 0x1F and d[i + 1] == 0x60:
            f = d[i + 2:i + 2 + 97 * 9]
            if f[(0x41 - 0x1F) * 9:(0x42 - 0x1F) * 9] == A:
                return f
    raise SystemExit('font not found in ' + rom)


def write_inc(path, syms):
    with open(path, 'w') as f:
        for k, v in syms.items():
            f.write('%-16s equ     $%X\n' % (k, v))


# GEM window gadget glyphs (6 x 10, bits 7..2), characters 1-8
GADGETS = {
    1: '..#... .###.. #####. ..#... ..#... ..#... ..#...',
    2: '..#... ..#... ..#... ..#... #####. .###.. ..#...',
    3: '...... ...#.. ...##. ###### ...##. ...#..',
    4: '...... ..#... .##... ###### .##... ..#...',
    5: '#....# .#..#. ..##.. ..##.. .#..#. #....#',
    6: '###... #.#... ####.. ..#.#. ..#.#. ..###.',
    7: '..#... .###.. #####. ###### #####. .###.. ..#...',
    8: '.....# ....## #..##. ##.#.. .###.. ..#...',
}


def sysfont(rom, out):
    """6 x 10 system font: QL ROM characters $1F-$7F (5 x 9, bits 6..2) with
    one blank line on top; GEM gadgets as characters 1-8"""
    f = bytearray(256 * 10)
    for i in range(97):
        c = 0x1F + i
        f[c * 10 + 1:c * 10 + 10] = rom[i * 9:i * 9 + 9]
    for c, rows in GADGETS.items():
        rows = rows.split()
        top = 1 + (7 - len(rows)) // 2
        for r, bits in enumerate(rows):
            f[c * 10 + top + r] = int(bits.replace('.', '0').replace('#', '1')
                                      + '00', 2)
    open(out, 'wb').write(f)
