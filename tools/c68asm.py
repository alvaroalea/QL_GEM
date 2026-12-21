#!/usr/bin/env python3
"""
c68asm.py - c68 (xtc68) assembler output -> one vasm (Motorola syntax) file

  c68asm.py OUT.s RT.s FILE.s ...

RT.s is hand written vasm code (it goes first: the entry point). Each c68 file
has its own local labels (I_n): they get a prefix per file. The sections are
put in order: all the code, the data (strings, tables) and the variables
(zeroed), then the stack (8K or C68ASM_STACK bytes; label stack_top): the program is one block.
c68 helper routines (.Xlmul ...) become X_lmul ... (qm_rt.s).
"""
import os
import re
import sys


def esc_bytes(s):
    """the bytes of a C string literal body"""
    out, i = [], 0
    while i < len(s):
        c = s[i]
        if c == '\\' and i + 1 < len(s):
            n = s[i + 1]
            m = {'n': 10, 't': 9, 'r': 13, '\\': 92, '"': 34, "'": 39, '0': 0}
            if n in 'x':
                j = i + 2
                while j < len(s) and s[j] in '0123456789abcdefABCDEF':
                    j += 1
                out.append(int(s[i + 2:j], 16) & 255)
                i = j
                continue
            if n.isdigit():
                j = i + 1
                while j < len(s) and j < i + 4 and s[j] in '01234567':
                    j += 1
                out.append(int(s[i + 1:j], 8) & 255)
                i = j
                continue
            out.append(m.get(n, ord(n)))
            i += 2
            continue
        out.append(ord(c))
        i += 1
    return out


def num(x):
    return re.sub(r'\b0x([0-9a-fA-F]+)', r'$\1', x)


def conv_file(path, k):
    sect = {'text': [], 'data': [], 'bss': []}
    cur = 'text'
    pre = 'I%d_' % k

    def lab(t):
        t = re.sub(r'\bI_(\d+)', r'%s\1' % pre, t)
        return t.replace('.X', 'X_').replace('.Y', 'Y_')
    for line in open(path):
        line = line.rstrip('\n')
        if line.startswith('!') or not line.strip():
            continue
        if not line[0].isspace():                      # label
            sect[cur].append(lab(line))
            continue
        t = line.strip()
        parts = t.split(None, 1)
        op = parts[0]
        args = parts[1].strip() if len(parts) > 1 else ''
        if op == '.sect':
            cur = {'.text': 'text', '.rom': 'data', '.data': 'data',
                   '.bss': 'bss'}[args]
        elif op == '.align':
            sect[cur].append('        even')
        elif op in ('.extern', '.globl', '.define'):
            pass
        elif op == '.space':
            sect[cur].append('        ds.b    %s' % args)
        elif op == '.ascii':
            body = args[1:-1]
            bs = esc_bytes(body)
            for i in range(0, len(bs), 16):
                sect[cur].append('        dc.b    ' + ','.join(
                    '$%02x' % b for b in bs[i:i + 16]))
        elif op in ('.data1', '.data2', '.data4'):
            d = {'.data1': 'dc.b', '.data2': 'dc.w', '.data4': 'dc.l'}[op]
            sect[cur].append('        %s    %s' % (d, lab(num(args))))
        elif op == 'pea' and re.fullmatch(r'-?(0x[0-9a-fA-F]+|\d+)', args):
            sect[cur].append('        move.l  #%s,-(a7)' % num(args))
        else:
            sect[cur].append('        %s    %s' % (op, lab(num(args))))
    return sect


def main():
    out, rt, files = sys.argv[1], sys.argv[2], sys.argv[3:]
    text, data, bss = [], [], []
    for k, f in enumerate(files):
        s = conv_file(f, k)
        text += s['text']
        data += s['data']
        bss += s['bss']
    with open(out, 'w') as o:
        o.write(open(rt).read())
        o.write('\n; ---- code (c68)\n')
        o.write('\n'.join(text) + '\n        even\n')
        o.write('; ---- data\n')
        o.write('\n'.join(data) + '\n        even\n')
        o.write('; ---- variables\nbss_start:\n')
        o.write('\n'.join(bss) + '\n        even\n')
        o.write('        ds.b    %d\nstack_top:' % int(os.environ.get('C68ASM_STACK', '8192')) + '\n        ds.w    1\n_bigbuf:\n')   # (the program's bss, if any, goes here)


main()
