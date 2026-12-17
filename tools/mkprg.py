#!/usr/bin/env python3
"""mkprg.py IN.bin OUT.PRG - GEMDOS program header (no relocation) for a
position independent binary (used by test/fonttest.s)"""
import struct
import sys
d = open(sys.argv[1], 'rb').read()
hdr = struct.pack('>HLLLLLLH', 0x601A, len(d), 0, 0, 0, 0, 0, 0)
open(sys.argv[2], 'wb').write(hdr + d + struct.pack('>L', 0))
