#!/usr/bin/env python3
"""
prgdis.py - disassembles a GEMDOS program (.PRG/.APP, DRI symbol table) into a
vasm source that assembles back to the identical file (see tools/prgbuild.py)

usage: prgdis.py IN.PRG OUT.s [--name NAME] [--csrc DIR]

* the text and data segments are one image from address 0 (the loader adds the
  base to the relocated longs); bss only has addresses
* labels: the program's symbol table (DRI format, names cut to 8 characters)
  plus L_xxxx for the branch and reference targets that have no symbol
* the code is found by following the program from every text symbol and every
  text address that the program references (recursive descent); what is not
  reached is data. Whatever the assembler would encode differently is written
  as raw words (the original instruction goes in the comment)
* OUT.sym keeps the original symbol table (name, type, value) and the header
"""
import argparse
import os
import re
import struct
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import m68kdis                                    # noqa: E402
import prgannot                                   # noqa: E402

VASM = os.environ.get('VASM', 'vasmm68k_mot')


# ------------------------------------------------------------------ the file
class Prg:
    def __init__(self, path):
        d = open(path, 'rb').read()
        (self.magic, self.tsize, self.dsize, self.bsize, self.ssize,
         self.res1, self.res2, self.flags) = struct.unpack('>HLLLLLLH', d[:28])
        assert self.magic == 0x601A
        t, da, s = self.tsize, self.dsize, self.ssize
        self.image = bytearray(d[28:28 + t + da])
        self.syms = []
        sy = d[28 + t + da:28 + t + da + s]
        i = 0
        while i < s:
            name = sy[i:i + 8].rstrip(b'\0').decode('latin1')
            ty, val = struct.unpack('>HL', sy[i + 8:i + 14])
            self.syms.append((name, ty, val))
            i += 14
        rel = d[28 + t + da + s:]
        self.reloc_raw = rel
        self.relocs = []
        self.pad = 0                      # zero bytes after the relocation table (CP/M records)
        if len(rel) >= 4:
            off = struct.unpack('>L', rel[:4])[0]
            used = 4
            if off:
                self.relocs.append(off)
                for b in rel[4:]:
                    used += 1
                    if b == 0:
                        break
                    if b == 1:
                        off += 254
                    else:
                        off += b
                        self.relocs.append(off)
            self.pad = len(rel) - used
        self.origin = path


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


# ------------------------------------------------------------- the analysis
class Dis:
    def __init__(self, prg, ann=None):
        self.ann = ann
        self.p = prg
        self.img = prg.image
        self.T = prg.tsize
        self.D = prg.dsize
        self.N = self.T + self.D
        self.relocs = set(prg.relocs)
        self.code = {}                 # addr -> Ins
        self.covered = bytearray(self.N)
        self.names = {}                # addr -> [names]
        self.bssnames = {}
        self.autobss = set()
        self.fakes = set()             # raw (not reassembled) addresses
        self.labels = set()
        self.data_labels = set()
        self.syms()
        self.find_code()

    # symbols -> labels
    def syms(self):
        used = {}
        self.symlab = []
        self.origname = {}
        self.symat = {}                # text address -> original symbol name
        self.dbgframe = {}             # text address -> {offset: name} (debug symbols)
        ann = self.ann
        curfn = None
        for name, ty, val in self.p.syms:
            seg = ty & 0x0700
            if ty & 0xF000 == 0xC000 and name.startswith('~') and curfn is not None:
                self.dbgframe.setdefault(curfn, {})[val - (1 << 32 if val & 0x80000000 else 0)] = name[1:]
            if not ty & 0x8000 or seg not in (0x0100, 0x0200, 0x0400):
                self.symlab.append(None)
                continue
            cand = None
            if seg == 0x0200 and name.startswith('~~'):
                cand = name[2:]                  # a function of the debug info
                curfn = val
            elif seg == 0x0200:
                curfn = val
                if ann:
                    cand = ann.text_label(name)
            elif ann:
                cand = ann.data_label(name)
            n = self.clean(cand or name, used)
            self.symlab.append(n)
            self.origname[n] = name
            if seg == 0x0100:                  # DRI: 0100 bss, 0200 text, 0400 data
                self.bssnames.setdefault(val, []).append(n)
            else:
                self.names.setdefault(val, []).append(n)
                self.labels.add(val)
                if seg == 0x0200:
                    self.symat.setdefault(val, name)
        self.symname = {}

    def clean(self, name, used):
        n = re.sub(r'[^A-Za-z0-9_.]', '_', name)
        if n[0].isdigit():
            n = '_' + n
        if n in used:
            used[n] += 1
            n = '%s_%d' % (n, used[n])
        else:
            used[n] = 0
        return n

    # ---- recursive descent
    def find_code(self):
        T = self.T
        roots = [0]
        for a in self.labels:
            if a < T:
                roots.append(a)
        for o in self.relocs:                  # words that point into the text
            v = struct.unpack_from('>L', self.img, o)[0]
            if v < T and not v & 1:
                roots.append(v)
        roots = sorted(set(roots))
        work = list(roots)
        self.roots = set(roots)
        while work:
            a = work.pop()
            while 0 <= a < T and a not in self.code and not a & 1:
                if self.covered[a]:
                    break
                ins = m68kdis.decode(self.img, a)
                if ins is None or a + ins.length > T:
                    break
                if not self.valid(ins, a):
                    break
                self.code[a] = ins
                for i in range(a, a + ins.length):
                    self.covered[i] = 1
                for tgt in ins.targets:
                    if 0 <= tgt < T and tgt not in self.code:
                        work.append(tgt)
                for o in ins.ops:             # pc-relative operands
                    if o[0] in ('pcd', 'pci'):
                        self.labels.add(o[1])
                if ins.mn.startswith('bsr') or ins.mn.startswith('jsr'):
                    pass
                if ins.flow == 'end':
                    break
                a += ins.length
        self.fill_gaps()
        for a, ins in self.code.items():
            for tgt in ins.targets:
                self.labels.add(tgt)

    def fill_gaps(self):
        """dead code between reached code (e.g. a branch nobody takes):
        accepted when it decodes cleanly up to the end of the gap"""
        T = self.T
        a = 0
        while a < T:
            if self.covered[a]:
                a += 1
                continue
            b = a
            while b < T and not self.covered[b]:
                b += 1
            if a & 1 or any(self.img[a:b]) is False:
                a = b
                continue
            got = []
            x = a
            while x < b:
                ins = m68kdis.decode(self.img, x)
                if ins is None or x + ins.length > b or not self.valid(ins, x):
                    got = None
                    break
                got.append((x, ins))
                x += ins.length
            if got:
                for x, ins in got:
                    self.code[x] = ins
                    for i in range(x, x + ins.length):
                        self.covered[i] = 1
                    for o in ins.ops:
                        if o[0] in ('pcd', 'pci'):
                            self.labels.add(o[1])
            a = b

    def valid(self, ins, a):
        for tgt in ins.targets:
            if not (0 <= tgt < self.T) or tgt & 1:
                return False
        for o in ins.ops:
            if o[0] in ('pcd', 'pci'):
                if not (0 <= o[1] < self.N):
                    return False
        # a relocated long must be an absolute long or an immediate long,
        # never the middle of an instruction
        for r in self.relocs:
            if a < r < a + ins.length:
                ok = False
                for o in ins.ops:
                    if o[0] == 'absl' and o[2] == r:
                        ok = True
                    if o[0] == 'imm' and o[2] == 'l' and o[3] == r:
                        ok = True
                if not ok:
                    return False
        return True


# ---------------------------------------------------------------- the writer
def printable(b):
    return 0x20 <= b < 0x7F or b in (9, 10, 13)


class Item:
    __slots__ = ('addr', 'len', 'text', 'kind', 'ins', 'comment')

    def __init__(self, addr, length, text, kind, ins=None):
        self.addr = addr
        self.len = length
        self.text = text
        self.kind = kind
        self.ins = ins
        self.comment = ''


class Writer:
    def __init__(self, dis, name, ann=None, descr='', notes=None):
        self.d = dis
        self.name = name
        self.ann = ann
        self.descr = descr
        self.notes = notes or ({}, {})   # (function name -> lines, address -> comment): see read_notes
        self.img = dis.img
        self.T, self.N = dis.T, dis.N
        self.items = []
        self.headers = {}                 # address -> comment lines before it
        self.lineof = {}                  # source line -> Item
        self.extra = set()                # labels created by references
        self.collect_refs()

    # every relocated long is an address: it needs a label
    def collect_refs(self):
        d = self.d
        refs = set()
        for r in d.relocs:
            v = struct.unpack_from('>L', self.img, r)[0]
            refs.add(v)
        for a, ins in d.code.items():
            for o in ins.ops:
                if o[0] == 'absl' and o[2] in d.relocs:
                    refs.add(o[1])
                if o[0] == 'imm' and o[2] == 'l' and o[3] in d.relocs:
                    refs.add(o[1])
        self.refs = refs
        for v in refs:
            if v >= self.N and v not in d.bssnames:
                d.bssnames[v] = ['B_%04X' % (v - self.N)]
                d.autobss.add(v)
        for v in refs:
            if v < self.N and v not in d.names:
                d.labels.add(v)
                self.extra.add(v)
        # labels at addresses inside an instruction cannot be placed
        bad = []
        for a in list(d.labels):
            if a < self.N and d.covered[a] and a not in d.code:
                bad.append(a)
        self.badlabels = set(bad)
        for a in bad:
            d.labels.discard(a)

    def lname(self, a):
        d = self.d
        if a in d.names:
            return d.names[a][0]
        return 'L_%04X' % a

    def expr(self, v):
        """label expression for an address (value of a relocated long)"""
        d = self.d
        if v >= self.N:
            base = self.N
            if v in d.bssnames:
                return d.bssnames[v][0]
            return '__bss+$%x' % (v - self.N) if v > self.N else '__bss'
        if v in d.labels and v not in self.badlabels:
            return self.lname(v)
        # inside something: nearest label before
        a = v
        while a > 0 and not (a in d.labels and a not in self.badlabels):
            a -= 1
        return '%s+%d' % (self.lname(a), v - a) if v - a < 10 else '%s+$%x' % (self.lname(a), v - a)

    def sym(self, kind, value, pos):
        if kind == 'br':
            return self.expr(value)
        if pos in self.d.relocs:
            return self.expr(value)
        return None

    # ---- items
    def build(self):
        d = self.d
        a = 0
        T, N = self.T, self.N
        while a < N:
            if a in d.code and a not in d.fakes:
                ins = d.code[a]
                txt = m68kdis.render(ins, self.sym)
                self.items.append(Item(a, ins.length, txt, 'code', ins))
                a += ins.length
                continue
            if a in d.code and a in d.fakes:
                ins = d.code[a]
                txt = m68kdis.render(ins, self.sym)
                words = ','.join('$%04x' % (self.img[a + i] << 8 | self.img[a + i + 1])
                                 for i in range(0, ins.length, 2))
                self.items.append(Item(a, ins.length, 'dc.w    %s    ; %s' % (words, txt), 'raw', ins))
                a += ins.length
                continue
            a = self.data_item(a)

    def next_stop(self, a):
        """the next address where a data run must end"""
        d = self.d
        n = a + 1
        while n < self.N:
            if n in d.code or n in d.labels or n == self.T:
                break
            if n in d.relocs:
                break
            if n - 1 in d.relocs or n - 2 in d.relocs or n - 3 in d.relocs:
                n += 1
                continue
            n += 1
        return n

    def data_item(self, a):
        d = self.d
        img = self.img
        if a in d.relocs:
            v = struct.unpack_from('>L', img, a)[0]
            self.items.append(Item(a, 4, 'dc.l    %s' % self.expr(v), 'data'))
            return a + 4
        stop = self.next_stop(a)
        # (a string must stay inside the run)
        end = a
        while end < stop and printable(img[end]):
            end += 1
        if end < stop and img[end] == 0 and end - a >= 3:
            # string with its NUL
            txt = self.strtxt(img[a:end]) + ',0'
            self.items.append(Item(a, end + 1 - a, 'dc.b    ' + txt, 'str'))
            return end + 1
        if end >= stop and end - a >= 4 and stop == end:
            pass
        # zeros
        z = a
        while z < stop and img[z] == 0:
            z += 1
        if z - a >= 8:
            self.items.append(Item(a, z - a, 'dcb.b   %d,0' % (z - a), 'zero'))
            return z
        if a & 1 or stop - a < 2:
            self.items.append(Item(a, 1, 'dc.b    $%02x' % img[a], 'data'))
            return a + 1
        n = min((stop - a) // 2, 8)
        # do not take a printable string start into the words
        w = []
        for i in range(n):
            if i and self.string_at(a + 2 * i, stop):
                n = i
                break
            w.append('$%04x' % (img[a + 2 * i] << 8 | img[a + 2 * i + 1]))
        w = w[:n]
        self.items.append(Item(a, 2 * n, 'dc.w    ' + ','.join(w), 'data'))
        return a + 2 * n

    def string_at(self, a, stop):
        img = self.img
        e = a
        while e < stop and printable(img[e]):
            e += 1
        return e < stop and img[e] == 0 and e - a >= 3

    def strtxt(self, b):
        out = []
        cur = ''
        for c in b:
            if c in (9, 10, 13) or c == 0x22:
                if cur:
                    out.append('"%s"' % cur)
                    cur = ''
                out.append('%d' % c)
            else:
                cur += chr(c)
        if cur:
            out.append('"%s"' % cur)
        return ','.join(out)

    # ---- annotations
    def annotate(self):
        d = self.d
        ann = self.ann
        T = self.T
        if 0 not in d.symat:                              # the startup code
            d.symat[0] = '__start'
            d.names.setdefault(0, ['__start'])
            d.labels.add(0)
        starts = sorted(a for a in d.symat)             # function entries
        import bisect
        by_fn = {}
        for it in self.items:
            if it.kind in ('code', 'raw') and it.addr < T and starts:
                k = bisect.bisect_right(starts, it.addr) - 1
                if k >= 0:
                    by_fn.setdefault(starts[k], []).append(it)
        # banners of the C modules: runs of at least two functions of one file
        banner = {}
        if ann:
            seq = []
            for fa in starts:
                f = ann.lookup_func(d.symat[fa])
                seq.append((fa, f.file if f else None))
            i = 0
            last = None
            while i < len(seq):
                j = i
                while j < len(seq) and seq[j][1] == seq[i][1]:
                    j += 1
                if seq[i][1] and j - i >= 2 and seq[i][1] != last:
                    banner[seq[i][0]] = seq[i][1]
                    last = seq[i][1]
                i = max(j, i + 1)
        for nm_, lines_ in self.notes[0].items():     # a note on a label that is no function symbol (L_XXXX):
            m_ = re.match(r'^L_([0-9A-Fa-f]{4,6})$', nm_)   # a header of its own for the routine that starts there
            if m_ and int(m_.group(1), 16) not in d.symat and int(m_.group(1), 16) < T:
                self.headers.setdefault(int(m_.group(1), 16), []).append((lines_, 'func'))
        for fa in starts:
            its = by_fn.get(fa, [])
            sym = d.symat[fa]
            lines = []
            frame = {}
            if ann:
                body = [(it.addr, it.ins) for it in its if it.ins]
                lines, frame = ann.function(sym, body)
                if fa in banner:
                    self.headers.setdefault(fa, []).append(
                        ('=== %s (module of the GEM/3 sources) ===' % banner[fa], 'module'))
            if not frame and fa in d.dbgframe:
                frame = d.dbgframe[fa]
                lines = lines + ['frame: ' + ', '.join(
                    '%d(a6)=%s' % (k, v) for k, v in sorted(frame.items(), reverse=True))]
            for nm in d.names.get(fa, [sym]):       # notes written by hand (--notes)
                lines = lines + self.notes[0].get(nm, [])
            hdr = self.headers.setdefault(fa, [])
            hdr.append((lines, 'func'))
            for it in its:
                if it.addr in self.notes[1]:
                    it.comment = self.notes[1][it.addr]
            prev = None
            for it in its:
                ins = it.ins
                if ins is None:
                    continue
                for o in ins.ops:
                    if o[0] == 'disp' and o[1] == 6 and o[2] in frame:
                        it.comment = frame[o[2]]
                    if o[0] == 'absl' and o[1] < 0x400 and o[2] not in d.relocs:
                        v = prgannot.vector_name(o[1])
                        if v:
                            it.comment = v
                if ann and prev is not None:
                    tgt = None
                    if ins.mn[:3] in ('jsr', 'bsr'):
                        for o in ins.ops:
                            if o[0] == 'br':
                                tgt = d.names.get(o[1], [None])[0]
                            if o[0] == 'absl':
                                tgt = d.names.get(o[1], [None])[0]
                    r = ann.call_names(prev.ins, ins, tgt)
                    if r:
                        v, nm = r
                        old = '#%d' % v if prev.ins.mn == 'moveq' else '#' + m68kdis.hexv(v)
                        if old in prev.text:
                            prev.text = prev.text.replace(old, '#' + nm, 1)
                            it.comment = it.comment or nm.replace('_', ' ', 1)
                prev = it
            self.fn_name = None

    # ---- text
    def render(self):
        d = self.d
        L = []
        L.append('; %s - disassembly of %s' % (self.name, os.path.basename(d.p.origin)))
        for l in self.descr.split('\n'):
            L.append('; ' + l if l else ';')
        L.append(';')
        L.append('; generated by tools/prgdis.py; tools/prgbuild.py assembles it back to the')
        L.append('; identical file (the symbol table is in %s.sym)' % self.name.lower())
        L.append('')
        L.append('        ifnd    BASE')
        L.append('BASE    equ     0')
        L.append('        endc')
        if self.ann:
            L.append('        include "gemdefs.inc"')
        L.append('        org     BASE')
        L.append('')
        for it in self.items:
            a = it.addr
            if a == self.T:
                L.append('')
                L.append(';' + '=' * 78)
                L.append('; data segment')
                L.append(';' + '=' * 78)
                L.append('__data:')
            for (lines, kind) in self.headers.get(a, []):
                if kind == 'module':
                    L.append('')
                    L.append(';' + '=' * 78)
                    L.append('; ' + lines)
                    L.append(';' + '=' * 78)
                else:
                    L.append('')
                    L.append(';' + '-' * 78)
                    nm = d.names.get(a, [self.lname(a)])[0]
                    L.append('; %s  ($%04x)' % (nm, a))
                    for x in lines:
                        L.append('; ' + x)
                    L.append(';' + '-' * 78)
            lab = []
            if a in d.labels and a not in self.badlabels:
                lab.append(self.lname(a))
                for extra in d.names.get(a, [])[1:]:
                    lab.append(extra)
            if a >= self.T and lab and self.ann:
                nm, g = self.ann.lookup_glob(d.origname.get(lab[0], ''))
                if g:
                    L.append('; C: %s  (%s)' % (g[2], g[0]))
            for l in lab:
                L.append('%s:' % l)
            txt = '        %s' % it.text
            if it.comment:
                txt = '%-44s; %s' % (txt, it.comment)
            self.lineof[len(L) + 1] = it
            L.append(txt)
        L.append('')
        L.append('__end_data:')
        L.append('__bss     equ     __end_data')
        L.append('')
        L.append(';' + '=' * 78)
        L.append('; bss: %d bytes (addresses only; the program has no bytes here)' % d.p.bsize)
        L.append(';' + '=' * 78)
        for v in sorted(d.bssnames):
            for n in d.bssnames[v]:
                c = ''
                if self.ann and v not in d.autobss:
                    nm, g = self.ann.lookup_glob(d.origname.get(n, ''))
                    if g:
                        c = '   ; %s' % g[2].replace('\t', ' ')
                L.append('%-16s equ     __bss+$%x%s' % (n, v - self.N, c))
        L.append('; (the size of the bss is in the .sym file)')
        return '\n'.join(L) + '\n'

def write_sym(prg, dis, path):
    """the original symbol table: name, type, value (a label or #number)"""
    with open(path, 'w') as f:
        f.write('# symbol table of the program: name, type, value (label or #number)\n')
        f.write('hdr\t%d\t%d\t%d\t%d\n' % (prg.res1, prg.res2, prg.flags, prg.bsize))
        if prg.pad:
            f.write('pad\t%d\n' % prg.pad)
        for (name, ty, val), lab in zip(prg.syms, dis.symlab):
            if ty & 0x0700 == 0x0100:          # bss: fixed addresses
                lab = None
            f.write('%s\t%04x\t%s\n' % (name, ty, lab if lab else '#%d' % val))


# --------------------------------------------------------------- the checks
def assemble(src, out, lst=None, base=0):
    cmd = [VASM, '-quiet', '-m68000', '-Fbin', '-no-opt', '-nowarn=51',
           '-I', os.path.dirname(os.path.abspath(src)), '-DBASE=%d' % base, '-o', out]
    if lst:
        cmd += ['-L', lst, '-Lnf']
    cmd.append(src)
    r = subprocess.run(cmd, capture_output=True, text=True)
    return r.returncode, r.stdout + r.stderr


def read_notes(path):
    """the notes of a program, written by hand after reading its code (NAME.notes):
         @function            the lines that follow go in the header of that function
         $ADDR text           a comment on the instruction at that text address (hex)
         # ...                not used
       -> ({function: [lines]}, {address: text})"""
    fn, at = {}, {}
    cur = None
    for l in open(path).read().split('\n'):
        if l.startswith('#'):
            continue
        if l.startswith('@'):
            cur = l[1:].strip()
            fn.setdefault(cur, [])
        elif l.startswith('$'):
            a, _, t = l[1:].partition(' ')
            at[int(a, 16)] = t.strip()
        elif cur is not None and (l.strip() or fn[cur]):
            fn[cur].append(l.rstrip())
    for k in fn:
        while fn[k] and not fn[k][-1]:
            fn[k].pop()
    return fn, at


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('prg')
    ap.add_argument('out')
    ap.add_argument('--name')
    ap.add_argument('--tmp', default='/tmp')
    ap.add_argument('--csrc', help='GEM/3 sources (kit/gem3src): names and comments')
    ap.add_argument('--kind', default='', help='desktop or aes (which C sources)')
    ap.add_argument('--descr', default='', help='file with the description of the program')
    ap.add_argument('--notes', default='', help='file with the notes written by hand (functions, instructions)')
    a = ap.parse_args()
    prg = Prg(a.prg)
    name = a.name or os.path.splitext(os.path.basename(a.prg))[0].lower()
    import gemcsrc
    import prgannot
    ann = prgannot.Annot([gemcsrc.Index(a.csrc, a.kind)] if a.csrc and a.kind else [], a.csrc)
    if a.csrc:
        prgannot.write_defs(os.path.join(os.path.dirname(os.path.abspath(a.out)), 'gemdefs.inc'), a.csrc)
    elif not os.path.exists(os.path.join(os.path.dirname(os.path.abspath(a.out)), 'gemdefs.inc')):
        raise SystemExit('gemdefs.inc is missing: give --csrc once')
    descr = open(a.descr).read().rstrip() if a.descr else ''
    notes = read_notes(a.notes) if a.notes and os.path.exists(a.notes) else None
    dis = Dis(prg, ann)
    # iterate: whatever vasm does not reproduce is written raw
    for it in range(2000):
        wr = Writer(dis, name, ann, descr, notes)
        wr.build()
        wr.annotate()
        src = wr.render()
        open(a.out, 'w').write(src)
        out = os.path.join(a.tmp, name + '.bin')
        rc, msg = assemble(a.out, out, os.path.join(a.tmp, name + '.lst'))
        if rc:
            m = re.search(r'line (\d+) of', msg)
            if not m:
                sys.stderr.write(msg)
                raise SystemExit('vasm failed')
            ln = int(m.group(1))
            addr = line_addr(src, wr, ln)
            if addr is None or addr in dis.fakes or addr not in dis.code:
                sys.stderr.write(msg)
                raise SystemExit('vasm failed at line %d (address %s)' % (ln, addr))
            dis.fakes.add(addr)
            continue
        got = open(out, 'rb').read()
        want = bytes(prg.image)
        if got[:len(want)] == want and len(got) >= len(want):
            break
        n = min(len(got), len(want))
        k = next((i for i in range(n) if got[i] != want[i]), n)
        item = None
        for it_ in wr.items:
            if it_.addr <= k < it_.addr + it_.len:
                item = it_
                break
        if item is None or item.kind != 'code':
            sys.stderr.write('mismatch at +%X in %s\n' % (k, item and item.text))
            raise SystemExit(1)
        dis.fakes.add(item.addr)
    else:
        raise SystemExit('too many iterations')
    write_sym(prg, dis, os.path.splitext(a.out)[0] + '.sym')
    print('%s: %d instructions (%d written raw), %d relocations'
          % (name, len(dis.code), len(dis.fakes), len(dis.relocs)))
    print('  code %d of %d text bytes' % (sum(dis.covered), dis.T))
    if ann:
        print('  annotated: %s' % ann.stats)


def line_addr(src, wr, ln):
    """address of the item written at line number ln of the source"""
    it = wr.lineof.get(ln)
    return it.addr if it else None


if __name__ == '__main__':
    main()
