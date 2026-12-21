#!/usr/bin/env python3
"""
mkgem.py - builds a GEM program (.PRG / .APP) from C sources and libgem

  mkgem.py -o OUT.APP SRC.c [SRC.c ...] [-I DIR] [-D NAME[=V]] [--stack N] [--bss N] [--map FILE]

The sources are compiled with c68 (xtc68, `qcc -S`) with a 16 bit int, like the C
of Digital Research (portab.h: WORD = int = 16 bits) for which the programs of the GEM
kit were written. They are linked with libgem (gemsrc/libgem): the AES and VDI bindings,
the DOS library, the strings and the run time (src/rtl.s). Only the modules of the
library that the program needs go in (a module is one .c: aes_wind.c, vdi_out.c ...).
The result is one block (code, data, zeroed variables and the stack) assembled with vasm
at three addresses to find the relocations, and written as a GEMDOS program (tools/reloc.py).
The variables, the stack and --bss N bytes more are the bss of the program: they are not in the file.
A source can also be a .s (68000, vasm syntax).
"""
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
LIB = os.path.join(ROOT, 'gemsrc', 'libgem')
CACHE = os.path.join(ROOT, 'build', 'libgem')
sys.path.insert(0, HERE)
import common  # noqa: E402
import reloc  # noqa: E402

BASES = (0x41000, 0x53000, 0x65000)
CFLAGS = ['-Qint=16']                  # the int of the C of DRI
DEF_RE = re.compile(r'^(_[A-Za-z0-9_]+|\.[XY][a-z0-9]+):', re.M)
REF_RE = re.compile(r'(?<![A-Za-z0-9_])(_[A-Za-z][A-Za-z0-9_]*|\.[XY][a-z0-9]+)')


def compile_c(src, out_s, incs, defs):
    """c68: src.c -> out_s"""
    d = tempfile.mkdtemp(prefix='mkgemc')
    try:
        base = os.path.basename(src)
        shutil.copy(src, os.path.join(d, base))
        cmd = ['qcc'] + CFLAGS + ['-I' + i for i in incs] + ['-D' + x for x in defs] + \
              ['-S', os.path.join(d, base)]
        r = subprocess.run(cmd, capture_output=True, text=True, stdin=subprocess.DEVNULL,
                           timeout=300, cwd=d)
        s = os.path.join(d, os.path.splitext(base)[0] + '.s')
        err = [l for l in (r.stdout + r.stderr).split('\n')
               if 'error' in l or 'rror:' in l]
        if not os.path.exists(s) or err:
            sys.stderr.write(r.stdout + r.stderr)
            raise SystemExit('c68 failed on ' + src)
        shutil.copy(s, out_s)
    finally:
        shutil.rmtree(d, ignore_errors=True)


def symbols(path):
    """(defined, referenced) global names of a c68 or hand written .s"""
    text = open(path).read()
    defs = set(DEF_RE.findall(text))
    refs = set()
    for line in text.split('\n'):
        t = line.strip()
        if not t or t.startswith(('!', ';')) or t.startswith('.extern') or t.startswith('.globl'):
            continue
        body = line.split(':', 1)[1] if (line[:1] == '_' and ':' in line) else line
        body = body.split(';')[0]
        refs.update(REF_RE.findall(body))
    return defs, refs


def lib_modules(incs, defs):
    """{module: (path of its .s, defs, refs)}: the .s of each .c of libgem, from the cache"""
    os.makedirs(CACHE, exist_ok=True)
    mods = {}
    src = os.path.join(LIB, 'src')
    hdrs = [os.path.getmtime(os.path.join(LIB, 'include', h))
            for h in os.listdir(os.path.join(LIB, 'include'))]
    newest_h = max(hdrs) if hdrs else 0
    for f in sorted(os.listdir(src)):
        c = os.path.join(src, f)
        if f.endswith('.s') and f != 'rtl.s':       # a module in assembly
            d, r = symbols(c)
            mods[f[:-2]] = (c, d, r - d)
            continue
        if not f.endswith('.c'):
            continue
        s = os.path.join(CACHE, f[:-2] + '.s')
        if not os.path.exists(s) or os.path.getmtime(s) < max(os.path.getmtime(c), newest_h):
            compile_c(c, s, [os.path.join(LIB, 'include'), src], defs)
        d, r = symbols(s)
        mods[f[:-2]] = (s, d, r - d)
    return mods


def main():
    args = sys.argv[1:]
    out = None
    srcs, incs, defs = [], [], []
    stack, bss = 8192, 0
    mapf = None
    i = 0
    while i < len(args):
        a = args[i]
        if a == '-o':
            out = args[i + 1]
            i += 2
        elif a == '-I':
            incs.append(os.path.abspath(args[i + 1]))
            i += 2
        elif a.startswith('-I'):
            incs.append(os.path.abspath(a[2:]))
            i += 1
        elif a == '-D':
            defs.append(args[i + 1])
            i += 2
        elif a == '--stack':
            stack = int(args[i + 1])
            i += 2
        elif a == '--map':
            mapf = os.path.abspath(args[i + 1])
            i += 2
        elif a == '--bss':
            bss = int(args[i + 1])
            i += 2
        else:
            srcs.append(os.path.abspath(a))
            i += 1
    if not out or not srcs:
        raise SystemExit(__doc__)
    tmp = tempfile.mkdtemp(prefix='mkgem')
    try:
        libinc = os.path.join(LIB, 'include')
        files = []
        for k, s in enumerate(srcs):
            if s.endswith('.s'):
                files.append(s)
                continue
            o = os.path.join(tmp, 'app%d.s' % k)
            compile_c(s, o, [os.path.dirname(s)] + incs + [libinc], defs)
            files.append(o)
        rtl = os.path.join(LIB, 'src', 'rtl.s')
        mods = lib_modules(incs, defs)
        # link: add the modules of libgem that define what is missing
        have, need = {'_bigbuf'}, set()        # (_bigbuf: c68asm.py, the start of the memory after the stack)
        for f in files + [rtl]:
            d, r = symbols(f)
            have |= d
            need |= r
        extra = []
        need -= have
        while True:
            need = {n for n in need if n not in have}
            if not need:
                break
            n = sorted(need)[0]
            m = [k for k, (s, d, r) in mods.items() if n in d and s not in extra]
            if not m:
                if n.startswith('.X') and not any(n in d for s, d, r in mods.values()):
                    need.discard(n)
                    continue
                raise SystemExit('undefined: ' + ', '.join(sorted(need)))
            s, d, r = mods[m[0]]
            extra.append(s)
            have |= d
            need |= r
        asm = os.path.join(tmp, 'prog.s')
        env = dict(os.environ, C68ASM_STACK=str(stack), C68ASM_BSS=str(bss))
        subprocess.run([sys.executable, os.path.join(HERE, 'c68asm.py'), asm, rtl] + files + extra,
                       check=True, env=env)
        text = open(asm).read()
        builds = []
        for b in BASES:
            src = os.path.join(tmp, 'at%x.s' % b)
            open(src, 'w').write('        org     $%x\n' % b + text)
            binf = os.path.join(tmp, 'at%x.bin' % b)
            r = subprocess.run([common.VASM, '-quiet', '-m68000', '-Fbin', '-no-opt',
                                '-o', binf, src], capture_output=True, text=True)
            if r.returncode or not os.path.exists(binf):
                sys.stderr.write(r.stdout + r.stderr)
                raise SystemExit('vasm failed')
            builds.append((b, open(binf, 'rb').read()))
        r = subprocess.run([common.VASM, '-quiet', '-m68000', '-Fbin', '-no-opt', '-L',
                            os.path.join(tmp, 'l.lst'), '-o', os.path.join(tmp, 'l.bin'),
                            os.path.join(tmp, 'at%x.s' % BASES[0])], capture_output=True, text=True)
        symtab = {}
        for m in re.finditer(r'^(\S+)\s+[EA]:([0-9A-Fa-f]{8})', open(os.path.join(tmp, 'l.lst')).read(), re.M):
            symtab[m.group(1)] = int(m.group(2), 16) - BASES[0]
        if mapf:                  # symbol table (address from the start of the program), for debugging
            with open(mapf, 'w') as f:
                for k, v in symtab.items():
                    f.write('%s %x\n' % (k, v))
        offs = reloc.find(builds)
        image = reloc.apply(builds[0][1], offs, -builds[0][0])      # as built at 0
        # the zeroed variables and the stack (from bss_start) are not in the file: they go in the
        # bss segment of the program, that the loader clears
        cut = (symtab['bss_start'] + 1) & ~1
        bss += len(image) - cut
        image = image[:cut]
        hdr = struct.pack('>HLLLLLLH', 0x601A, len(image), 0, bss, 0, 0, 0, 0)
        with open(out, 'wb') as f:
            f.write(hdr + image + reloc.gemdos_table(offs))
        print('%s: %d bytes, %d relocations, libgem: %s' % (
            out, len(image), len(offs),
            ' '.join(os.path.basename(e)[:-2] for e in extra)))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


main()
