#!/usr/bin/env python3
"""
aobjdis.py - lists the modules of a DRI (Alcyon / CP/M-68K) object library

  aobjdis.py LIB.A [MODULE ...]      disassembly of the modules (all if none)
  aobjdis.py --calls LIB.A           one line per module: the values it stores in
                                     the VDI / AES arrays (contrl[0], [1], [3], [5], ...)

The DRI libraries (AESBIND.A, VDIBIND.A of the development disks) are archives:
the magic word $FF65 and then, for each module, a header of 28 bytes (name 14, date 4, uid,
  gid, mode 2, size 4, 2 padding) and then an object:
  $601A header (28 bytes: text, data, bss, symbols, ...), text, data, the symbol table
  (14 bytes: name 8, type 2, value 4) and the relocation (one word per word of
  text and data: 0 absolute, 1 data, 2 text, 3 bss, 4 undefined symbol (number << 3),
  5 first half of a long, 7 instruction).
It is used to check the C sources of libgem against the original binding.
"""
import struct
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import m68kdis  # noqa: E402


def modules(path):
    d = open(path, 'rb').read()
    if d[:2] != b'\xff\x65':
        raise SystemExit('not a DRI archive')
    pos = 2                      # after the magic word $FF65
    while pos + 28 <= len(d):
        name = d[pos:pos + 14].rstrip(b'\0').decode('latin-1')
        size = struct.unpack('>L', d[pos + 22:pos + 26])[0]
        if not name:
            break
        yield name, d[pos + 28:pos + 28 + size]
        pos += 28 + size + (size & 1)


class Obj:
    def __init__(self, b):
        magic, self.tsz, self.dsz, self.bsz, self.ssz = struct.unpack('>HLLLL', b[:18])
        if magic != 0x601A:
            raise ValueError('not an object')
        self.text = b[28:28 + self.tsz]
        o = 28 + self.tsz + self.dsz
        self.data = b[28 + self.tsz:o]
        self.syms = []
        for i in range(self.ssz // 14):
            e = b[o + 14 * i:o + 14 * i + 14]
            self.syms.append((e[:8].rstrip(b'\0').decode('latin-1'),
                              struct.unpack('>H', e[8:10])[0], struct.unpack('>L', e[10:14])[0]))
        o += self.ssz
        n = (self.tsz + self.dsz) // 2
        self.reloc = list(struct.unpack('>%dH' % n, b[o:o + 2 * n]))

    def refname(self, pos):
        """what the long at text position pos refers to (or None)"""
        i = pos // 2
        if i + 1 >= len(self.reloc):
            return None
        r = self.reloc[i]
        if r & 7 == 5:
            r2 = self.reloc[i + 1]
            if r2 & 7 == 4:
                return self.syms[r2 >> 3][0]
            return {1: 'data', 2: 'text', 3: 'bss'}.get(r2 & 7, 'abs')
        return None


def disasm(o):
    """[(pos, text, Ins)]"""
    out = []
    pos = 0
    while pos < len(o.text):
        try:
            ins = m68kdis.decode(o.text, pos)
        except Exception:
            ins = None
        if ins is None:
            out.append((pos, 'dc.w    $%04x' % struct.unpack('>H', o.text[pos:pos + 2])[0], None))
            pos += 2
            continue

        def sym(kind, value, p, pos=pos):
            if kind == 'br':
                return 'L%04x' % value
            if p is None:
                return None
            n = o.refname(p)
            if n is None:
                return None
            return '%s%+d' % (n, value) if value else n
        out.append((pos, m68kdis.render(ins, sym), ins))
        pos += ins.length
    return out


def main():
    args = sys.argv[1:]
    calls = '--calls' in args
    args = [a for a in args if a != '--calls']
    lib, want = args[0], args[1:]
    for name, b in modules(lib):
        if want and name not in want and name.replace('.o', '') not in want:
            continue
        try:
            o = Obj(b)
        except ValueError:
            continue
        lines = disasm(o)
        if calls:
            stores = []
            for pos, t, ins in lines:
                if t.startswith('move.w') and t.split()[1].startswith('#') and 'contrl' in t:
                    stores.append(t.split(None, 1)[1])
            print('%-12s %s' % (name, '  '.join(stores)))
            continue
        print('== %s  text %d data %d' % (name, o.tsz, o.dsz))
        for pos, t, ins in lines:
            print('  %04x  %s' % (pos, t))
        print('  symbols: ' + ' '.join(s[0] for s in o.syms))


main()
