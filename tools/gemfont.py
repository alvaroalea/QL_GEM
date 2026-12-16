#!/usr/bin/env python3
"""gemfont.py - parse a GEM font in C source (GEMPORT 6X6.C, 8X12.C ...)
returns list of 256 glyphs, each a list of row ints (left aligned in width)"""
import re


def parse(path):
    s = open(path, encoding='latin1').read().replace('\r', '')
    def arr(name):
        m = re.search(r'%s\s*\[\d*\]\s*=\s*\{(.*?)\}' % name, s, re.S)
        return [int(x, 0) for x in re.findall(r'0[xX][0-9A-Fa-f]+|\d+',
                                                m.group(1))]
    head = re.search(r'struct font_head \w+\s*=\s*\{(.*?)\};', s, re.S).group(1)
    head = re.sub(r'/\*.*?\*/', '', head, flags=re.S)
    head = re.sub(r'"[^"]*"', '0', head)
    toks = [t.strip() for t in head.split(',')]
    vals = []
    for t in toks:
        try:
            vals.append(int(t, 0))
        except ValueError:
            vals.append(t)
    names = ['id', 'point', 'name', 'first', 'last', 'top', 'ascent',
             'half', 'descent', 'bottom', 'maxw', 'cellw', 'lofs', 'rofs',
             'thicken', 'ul', 'lighten', 'skew', 'flags', 'hor', 'off',
             'dat', 'formw', 'formh']
    h = dict(zip(names, vals))
    offn = re.search(r'UWORD\s+(off_\w+)\s*\[', s).group(1)
    datn = re.search(r'UWORD\s+(dat_\w+)\s*\[', s).group(1)
    off = arr(offn)
    dat = arr(datn)
    fw, fh = h['formw'], h['formh']
    bits = []
    for r in range(fh):
        row = dat[r * fw // 2:(r + 1) * fw // 2]
        v = 0
        for w in row:
            v = (v << 16) | w
        bits.append((v, fw * 8))
    glyphs = []
    for c in range(256):
        if c < h['first'] or c > h['last']:
            glyphs.append([0] * fh)
            continue
        i = c - h['first']
        a, b = off[i], off[i + 1]
        g = []
        for v, n in bits:
            x = (v >> (n - b)) & ((1 << (b - a)) - 1)
            g.append(x << (8 - (b - a)) if b - a <= 8 else x >> (b - a - 8))
        glyphs.append(g)
    return h, glyphs


if __name__ == '__main__':
    import sys
    h, g = parse(sys.argv[1])
    print({k: v for k, v in h.items() if k not in ('off', 'dat', 'hor')})
    for c in [int(x, 0) for x in sys.argv[2:]]:
        print(c)
        for r in g[c]:
            print(format(r, '08b').replace('0', '.').replace('1', '#'))
