#!/usr/bin/env python3
"""def2h.py NAME.DEF NAME.h [NAME=index ...] - the C header that the RCS writes from a .DEF

.DEF: word count, 3 words; then count records of 16 bytes: tree (byte),
object (byte), type (word: 2 menu, 3 dialog, 4 free string, 0x100 object),
name (8 bytes, NUL padded)."""
import struct
import sys

d = open(sys.argv[1], 'rb').read()
n = struct.unpack('>H', d[:2])[0]
out = []
for k in range(n):
    r = d[2 + 16 * k:18 + 16 * k]
    tree, idx, typ = r[2], r[3], struct.unpack('>H', r[4:6])[0]
    name = r[6:14].rstrip(b'\0').decode()
    if typ == 0x100:
        out.append('#define %s %d  \t/* OBJECT in TREE #%d */' % (name, idx, tree))
    elif typ == 4:
        out.append('#define %s %d  \t/* STRING */' % (name, idx))
    else:
        out.append('#define %s %d  \t/* TREE */' % (name, idx))
for e in sys.argv[3:]:      # objects that the .DEF does not name
    k, v = e.split('=')
    out.append('#define %s %s  \t/* OBJECT (not in the .DEF) */' % (k, v))
open(sys.argv[2], 'w').write('\n'.join(out) + '\n')
