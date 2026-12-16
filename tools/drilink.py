#!/usr/bin/env python3
"""
drilink.py - minimal linker for Digital Research CP/M-68K object files (.o)
and AR68 archives (CPMLIB, CLIB).

It does what  "lo68 -s -T<base> -ucpm -o cpm.sys cpmlib bios.o clib"  does,
but on Linux, so the DRI BDOS/CCP library can be linked at any address
without running the Alcyon tools under an emulator.

Object format (CP/M-68K Programmer's Guide, appendix "object file format"):
  header  0x601A (contiguous): magic.w tsize.l dsize.l bsize.l ssize.l
          stksz.l entry.l relflag.w                     (28 bytes)
  text, data, symbol table (14 bytes/entry: name[8] flags.w value.l),
  relocation words: one per word of text+data.
Symbol values and relocatable addends are relative to the start of their own
segment (text, data or bss), as found by comparing with DRI's CPM400.SR.

Relocation word, bits 2..0:
  0 absolute   1 data based   2 text based   3 bss based
  4 external (symbol index in bits 15..3)
  5 upper word of a 32 bit value: the NEXT word's code applies to the long
  6 external, PC relative 16 bit       7 first word of instruction (abs)

Usage:
  drilink.py -b BASE [-D sym=value ...] [-u sym ...] -o out.bin -m out.map
             objs_and_libs...
Output: raw binary of text+data loaded at BASE; bss follows (not stored).
"""
import argparse
import struct
import sys

SYM_DEF = 0x8000
SYM_EQU = 0x4000
SYM_GLB = 0x2000
SYM_REG = 0x1000
SYM_EXT = 0x0800
SYM_DATA = 0x0400
SYM_TEXT = 0x0200
SYM_BSS = 0x0100


class Obj:
    def __init__(self, name, raw):
        self.name = name
        (magic, self.tsize, self.dsize, self.bsize, ssize, _stk, _entry,
         relflag) = struct.unpack('>HLLLLLLH', raw[:28])
        if magic != 0x601A:
            raise ValueError('%s: unsupported magic %04x' % (name, magic))
        p = 28
        self.text = bytearray(raw[p:p + self.tsize]); p += self.tsize
        self.data = bytearray(raw[p:p + self.dsize]); p += self.dsize
        self.syms = []
        for i in range(ssize // 14):
            n, fl, v = struct.unpack('>8sHl', raw[p + 14 * i:p + 14 * i + 14])
            self.syms.append((n.rstrip(b'\0').decode('latin1'), fl, v))
        p += ssize
        nwords = (self.tsize + self.dsize) // 2
        if relflag != 0:
            raise ValueError('%s: no relocation info' % name)
        self.rel = struct.unpack('>%dH' % nwords, raw[p:p + 2 * nwords])
        # placement (filled by the linker)
        self.tbase = self.dbase = self.bbase = 0

    def exports(self):
        return [s for s in self.syms
                if (s[1] & SYM_DEF) and (s[1] & SYM_GLB)
                and not (s[1] & SYM_EXT)]

    def imports(self):
        return [s for s in self.syms if s[1] & SYM_EXT]


def read_archive(path):
    raw = open(path, 'rb').read()
    if raw[:2] != b'\xff\x65':
        return [Obj(path, raw)]
    objs = []
    p = 2
    while p + 28 <= len(raw):
        name = raw[p:p + 14].rstrip(b'\0').decode('latin1')
        if not name:
            break
        size = struct.unpack('>L', raw[p + 22:p + 26])[0]
        p += 28                       # 14 name, 4 date, uid, gid, mode.w, size.l, pad.w
        objs.append(Obj('%s(%s)' % (path, name), raw[p:p + size]))
        p += size + (size & 1)
    return objs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('-b', '--base', required=True)
    ap.add_argument('-D', action='append', default=[], help='sym=value')
    ap.add_argument('-u', action='append', default=[], help='undefined sym')
    ap.add_argument('-o', required=True)
    ap.add_argument('-m')
    ap.add_argument('files', nargs='+')
    a = ap.parse_args()
    base = int(a.base, 0)

    absdefs = {}
    for d in a.D:
        k, v = d.split('=')
        absdefs[k] = int(v, 0)

    # Load: plain objects are always linked, archive members on demand
    # (repeat library scan until nothing new is pulled, like lo68).
    linked, libs = [], []
    for f in a.files:
        objs = read_archive(f)
        if open(f, 'rb').read(2) == b'\xff\x65':
            libs.append(objs)
        else:
            linked.extend(objs)

    defined = dict(absdefs)
    owner = {}
    undef = set(a.u)

    def add(o):
        linked.append(o) if o not in linked else None
        for n, fl, v in o.exports():
            if n in owner and n not in absdefs:
                raise SystemExit('duplicate symbol %s in %s and %s'
                                 % (n, owner[n].name, o.name))
            owner[n] = o

    for o in list(linked):
        add(o)

    def unresolved():
        need = set(undef)
        for o in linked:
            for n, fl, v in o.imports():
                need.add(n)
        # common blocks (external with size) do not pull library members
        # (lo68 behaviour: CCP's 'int index' must not drag in CLIB index())
        for o in linked:
            for n, fl, v in o.imports():
                if v:
                    need.discard(n)
        return {n for n in need if n not in owner and n not in absdefs}

    changed = True
    while changed:
        changed = False
        for lib in libs:
            progress = True
            while progress:
                progress = False
                need = unresolved()
                for o in lib:
                    if o in linked:
                        continue
                    if any(n in need for n, fl, v in o.exports()):
                        add(o)
                        progress = changed = True
                        need = unresolved()

    # common blocks: external with non zero value and no definition
    commons = {}
    for o in linked:
        for n, fl, v in o.imports():
            if v and n not in owner and n not in absdefs:
                commons[n] = max(commons.get(n, 0), v)
    missing = {n for n in unresolved() if n not in commons}
    if missing:
        raise SystemExit('undefined symbols: ' + ' '.join(sorted(missing)))

    # layout: all text, then all data, then all bss, then commons
    addr = base
    for o in linked:
        o.tbase = addr; addr += o.tsize
    tend = addr
    for o in linked:
        o.dbase = addr; addr += o.dsize
    dend = addr
    for o in linked:
        o.bbase = addr; addr += o.bsize
    comaddr = {}
    for n, sz in sorted(commons.items()):
        addr = (addr + 1) & ~1
        comaddr[n] = addr; addr += sz
    end = (addr + 1) & ~1

    def symval(o, fl, v):
        if fl & SYM_TEXT:
            return o.tbase + v
        if fl & SYM_DATA:
            return o.dbase + v
        if fl & SYM_BSS:
            return o.bbase + v
        return v  # absolute / equate

    glob = dict(absdefs)
    for o in linked:
        for n, fl, v in o.exports():
            glob[n] = symval(o, fl, v)
    glob.update(comaddr)
    for k, v in (('_etext', tend), ('_edata', dend), ('_end', end)):
        glob.setdefault(k, v)

    def ext(o, idx):
        n, fl, v = o.syms[idx]
        if not (fl & SYM_EXT):     # local reference through the table
            return symval(o, fl, v)
        return glob[n]

    def reloc_value(o, code, val, idx):
        if code == 1:
            return val + o.dbase
        if code == 2:
            return val + o.tbase
        if code == 3:
            return val + o.bbase
        if code == 4:
            return val + ext(o, idx)
        return val

    image = bytearray(end - base)
    for o in linked:
        seg = o.text + o.data
        r = o.rel
        i = 0
        while i < len(r):
            code = r[i] & 7
            if code == 5:                 # long: use next word's code
                c2 = r[i + 1] & 7
                val = struct.unpack('>l', seg[2 * i:2 * i + 4])[0]
                val = reloc_value(o, c2, val, r[i + 1] >> 3) & 0xffffffff
                if c2 == 6:
                    raise SystemExit('%s: pc-rel long?' % o.name)
                seg[2 * i:2 * i + 4] = struct.pack('>L', val)
                i += 2
                continue
            if code in (1, 2, 3, 4):      # 16 bit absolute
                val = struct.unpack('>h', seg[2 * i:2 * i + 2])[0]
                val = reloc_value(o, code, val, r[i] >> 3)
                if not -0x8000 <= val <= 0xffff:
                    raise SystemExit('%s: 16 bit reloc overflow at %x'
                                     % (o.name, 2 * i))
                seg[2 * i:2 * i + 2] = struct.pack('>H', val & 0xffff)
            elif code == 6:               # 16 bit pc-relative external
                val = struct.unpack('>h', seg[2 * i:2 * i + 2])[0]
                pc = (o.tbase + 2 * i) if 2 * i < o.tsize else \
                     (o.dbase + 2 * i - o.tsize)
                val = val + ext(o, r[i] >> 3) - pc
                if not -0x8000 <= val <= 0x7fff:
                    raise SystemExit('%s: pc-rel overflow' % o.name)
                seg[2 * i:2 * i + 2] = struct.pack('>h', val)
            i += 1
        image[o.tbase - base:o.tbase - base + o.tsize] = seg[:o.tsize]
        image[o.dbase - base:o.dbase - base + o.dsize] = seg[o.tsize:]

    stored = dend - base
    open(a.o, 'wb').write(image[:stored])
    if a.m:
        with open(a.m, 'w') as f:
            f.write('base %06X text_end %06X data_end %06X end %06X\n'
                    % (base, tend, dend, end))
            for o in linked:
                f.write('# %-28s T %06X+%04X D %06X+%04X B %06X+%04X\n'
                        % (o.name.split('/')[-1], o.tbase, o.tsize, o.dbase,
                           o.dsize, o.bbase, o.bsize))
            for n, v in sorted(glob.items(), key=lambda x: x[1]):
                f.write('%-10s %06X\n' % (n, v))
    print('%s: %d modules, text %X data %X bss %X, %06X-%06X'
          % (a.o, len(linked), tend - base, dend - tend, end - dend, base,
             end), file=sys.stderr)


if __name__ == '__main__':
    main()
