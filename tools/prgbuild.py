#!/usr/bin/env python3
"""
prgbuild.py - builds a GEMDOS program from the source written by
tools/prgdis.py (NAME.s + NAME.sym) and, with --check, compares it with the
original file

usage: prgbuild.py NAME.s OUT.PRG [--check ORIGINAL.PRG]

The program is assembled twice, at two base addresses: the longs that move
with the base are the relocations (the loader of GEMDOS adds the load address
to them); the symbol table comes from NAME.sym with the labels' values.
"""
import argparse
import os
import re
import struct
import subprocess
import sys

VASM = os.environ.get('VASM', 'vasmm68k_mot')


def assemble(src, base, tmp):
    out = os.path.join(tmp, 'b%x.bin' % base)
    lst = os.path.join(tmp, 'b%x.lst' % base)
    cmd = [VASM, '-quiet', '-m68000', '-Fbin', '-no-opt', '-nowarn=51',
           '-I', os.path.dirname(os.path.abspath(src)),
           '-DBASE=%d' % base, '-o', out, '-L', lst, '-Lnf', src]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode:
        sys.stderr.write(r.stdout + r.stderr)
        raise SystemExit('vasm failed')
    syms = {}
    for l in open(lst, errors='replace'):
        m = re.match(r'^(\w+)\s+[A-Z]:([0-9A-F]+)$', l.strip())
        if m:
            syms[m.group(1)] = int(m.group(2), 16)
        m = re.match(r'^([0-9A-F]{8}) [A-Z]+ (\w+)$', l.strip())
        if m:
            syms[m.group(2)] = int(m.group(1), 16)
    return open(out, 'rb').read(), syms


def relocations(i0, i1, delta):
    offs = []
    k = 0
    n = len(i0)
    while k < n:
        if i0[k] == i1[k]:
            k += 1
            continue
        for s in (k - 1, k):
            if s >= 0 and s + 4 <= n:
                a = struct.unpack_from('>L', i0, s)[0]
                b = struct.unpack_from('>L', i1, s)[0]
                if (b - a) & 0xFFFFFFFF == delta and (not offs or s >= offs[-1] + 4):
                    offs.append(s)
                    k = s + 4
                    break
        else:
            raise SystemExit('byte +%X moves with the base but is not a long' % k)
    return offs


def encode_relocs(offs):
    if not offs:
        return struct.pack('>L', 0)
    out = bytearray(struct.pack('>L', offs[0]))
    prev = offs[0]
    for o in offs[1:]:
        g = o - prev
        while g > 254:
            out.append(1)
            g -= 254
        out.append(g)
        prev = o
    out.append(0)
    return bytes(out)


def build(src, tmp):
    delta = 0x10000
    i0, s0 = assemble(src, 0, tmp)
    i1, s1 = assemble(src, delta, tmp)
    if len(i0) != len(i1):
        raise SystemExit('size depends on the base')
    offs = relocations(i0, i1, delta)
    tsize = s0['__data']
    dsize = s0['__end_data'] - tsize
    assert len(i0) == tsize + dsize, (len(i0), tsize, dsize)
    symfile = os.path.splitext(src)[0] + '.sym'
    syms = bytearray()
    hdr = (0, 0, 0, 0)
    pad = 0
    for l in open(symfile):
        if l.startswith('#') or not l.strip():
            continue
        f = l.rstrip('\n').split('\t')
        if f[0] == 'pad':
            pad = int(f[1])          # zero bytes after the relocation table (the file is a whole number of records)
            continue
        if f[0] == 'hdr':
            hdr = tuple(int(x) for x in f[1:5])
            continue
        name, ty, val = f
        v = int(val[1:]) if val.startswith('#') else s0[val]
        syms += name.encode('latin1').ljust(8, b'\0') + struct.pack('>HL', int(ty, 16), v)
    head = struct.pack('>HLLLLLLH', 0x601A, tsize, dsize, hdr[3], len(syms),
                       hdr[0], hdr[1], hdr[2])
    return head + i0 + bytes(syms) + encode_relocs(offs) + bytes(pad)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('src')
    ap.add_argument('out')
    ap.add_argument('--check')
    ap.add_argument('--tmp', default='/tmp')
    a = ap.parse_args()
    prg = build(a.src, a.tmp)
    open(a.out, 'wb').write(prg)
    if a.check:
        orig = open(a.check, 'rb').read()
        if orig == prg:
            print('%s: identical to %s (%d bytes)' % (a.out, a.check, len(prg)))
        else:
            k = next((i for i in range(min(len(orig), len(prg))) if orig[i] != prg[i]),
                     min(len(orig), len(prg)))
            print('%s: DIFFERENT from %s (first difference at +%d; sizes %d / %d)'
                  % (a.out, a.check, k, len(prg), len(orig)))
            sys.exit(1)


if __name__ == '__main__':
    main()
