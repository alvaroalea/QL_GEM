"""
prgannot.py - comments and names for tools/prgdis.py

* full names of the functions and globals (the symbol table cuts them to 8
  characters) from the C sources of GEM/3 (tools/gemcsrc.py)
* a header in front of every function: the C declaration, the comment of the
  source, the frame (parameters at 8(a6)..., locals)
* names for the stack frame accesses (`8(a6)` -> `; defbut`)
* symbolic constants (gemsrc/dri/gemdefs.inc) for the calls of GEMDOS, BIOS,
  XBIOS, AES and VDI

Only what can be checked against the code is written: the parameters of a
function are named only if every access to the frame lands on a parameter,
the locals only if their sizes add up to the size of the frame.
"""
import re

# ------------------------------------------------------------ the constants
GEMDOS = {
    0x00: 'Pterm0', 0x01: 'Cconin', 0x02: 'Cconout', 0x03: 'Cauxin',
    0x04: 'Cauxout', 0x05: 'Cprnout', 0x06: 'Crawio', 0x07: 'Crawcin',
    0x08: 'Cnecin', 0x09: 'Cconws', 0x0A: 'Cconrs', 0x0B: 'Cconis',
    0x0E: 'Dsetdrv', 0x10: 'Cconos', 0x11: 'Cprnos', 0x12: 'Cauxis',
    0x13: 'Cauxos', 0x19: 'Dgetdrv', 0x1A: 'Fsetdta', 0x20: 'Super',
    0x2A: 'Tgetdate', 0x2B: 'Tsetdate', 0x2C: 'Tgettime', 0x2D: 'Tsettime',
    0x2F: 'Fgetdta', 0x30: 'Sversion', 0x31: 'Ptermres', 0x36: 'Dfree',
    0x39: 'Dcreate', 0x3A: 'Ddelete', 0x3B: 'Dsetpath', 0x3C: 'Fcreate',
    0x3D: 'Fopen', 0x3E: 'Fclose', 0x3F: 'Fread', 0x40: 'Fwrite',
    0x41: 'Fdelete', 0x42: 'Fseek', 0x43: 'Fattrib', 0x45: 'Fdup',
    0x46: 'Fforce', 0x47: 'Dgetpath', 0x48: 'Malloc', 0x49: 'Mfree',
    0x4A: 'Mshrink', 0x4B: 'Pexec', 0x4C: 'Pterm', 0x4E: 'Fsfirst',
    0x4F: 'Fsnext', 0x56: 'Frename', 0x57: 'Fdatime',
}
BIOS = {0: 'Getmpb', 1: 'Bconstat', 2: 'Bconin', 3: 'Bconout', 4: 'Rwabs',
        5: 'Setexc', 6: 'Tickcal', 7: 'Getbpb', 8: 'Bcostat', 9: 'Mediach',
        10: 'Drvmap', 11: 'Kbshift'}
XBIOS = {0: 'Initmouse', 2: 'Physbase', 3: 'Logbase', 4: 'Getrez',
         5: 'Setscreen', 6: 'Setpalette', 7: 'Setcolor', 8: 'Floprd',
         9: 'Flopwr', 10: 'Flopfmt', 12: 'Mfpint', 13: 'Iorec',
         14: 'Rsconf', 15: 'Keytbl', 17: 'Random', 18: 'Protobt',
         19: 'Flopver', 20: 'Scrdmp', 21: 'Cursconf', 22: 'Settime',
         23: 'Gettime', 24: 'Bioskeys', 25: 'Ikbdws', 26: 'Jdisint',
         27: 'Jenabint', 28: 'Giaccess', 29: 'Offgibit', 30: 'Ongibit',
         31: 'Xbtimer', 32: 'Dosound', 33: 'Setprt', 34: 'Kbdvbase',
         35: 'Kbrate', 36: 'Prtblk', 37: 'Vsync', 38: 'Supexec',
         39: 'Puntaes'}
TRAP2 = {0xC8: 'AES', 0x73: 'VDI'}
VECTORS = {2: 'bus error', 3: 'address error', 4: 'illegal instruction',
           5: 'zero divide', 6: 'CHK', 7: 'TRAPV', 8: 'privilege violation',
           9: 'trace', 10: 'line A', 11: 'line F', 24: 'spurious interrupt'}


def vector_name(addr):
    """comment for an absolute address in the exception vector table"""
    if addr & 3 or addr >= 0x400:
        return None
    n = addr >> 2
    if n in VECTORS:
        return 'vector: ' + VECTORS[n]
    if 25 <= n <= 31:
        return 'vector: autovector level %d interrupt' % (n - 24)
    if 32 <= n <= 47:
        return 'vector: trap #%d' % (n - 32)
    return None

AES_RE = re.compile(r'^#define\s+([A-Z_0-9]+)\s+(\d+)\s*(?:/\*.*)?$')


def aes_opcodes(csrc_root):
    """{number: NAME} from GEMBIND.H of the Desktop sources"""
    import os
    path = os.path.join(csrc_root, 'GEM', 'MRS', 'GEM3X', 'DESKTOP', 'DISK1OF3', 'GEMBIND.H')
    ops = {}
    for l in open(path, encoding='latin1').read().replace('\r', '').split('\n'):
        l = l.replace('\t', ' ')
        m = AES_RE.match(l.strip())
        if m and 10 <= int(m.group(2)) <= 131 and '_' in m.group(1) \
                and m.group(1).split('_')[0] in (
                    'APPL', 'EVNT', 'MENU', 'OBJC', 'FORM', 'PROC', 'GRAF',
                    'SCRP', 'FSEL', 'WIND', 'RSRC', 'SHEL', 'XGRF'):
            ops[int(m.group(2))] = m.group(1)
    return ops


def write_defs(path, csrc_root):
    ops = aes_opcodes(csrc_root)
    L = ['; gemdefs.inc - names for the numbers that the GEM programs use',
         '; (GEMDOS/BIOS/XBIOS functions, AES opcodes of GEMBIND.H of the GEM/3',
         '; sources, object types, flags and states of OBDEFS.H, structures)',
         '; written by tools/prgannot.py',
         '']
    L.append('; trap #2: d0 = function')
    for k, v in sorted(TRAP2.items()):
        L.append('%-24s equ     $%02x' % ('TRAP2_' + v, k))
    for title, pre, tab in (('GEMDOS (trap #1)', 'GEMDOS_', GEMDOS),
                            ('BIOS (trap #13)', 'BIOS_', BIOS),
                            ('XBIOS (trap #14)', 'XBIOS_', XBIOS)):
        L.append('')
        L.append('; ' + title)
        for k, v in sorted(tab.items()):
            L.append('%-24s equ     $%02x' % (pre + v, k))
    L.append('')
    L.append('; AES opcodes (control[0])')
    for k, v in sorted(ops.items()):
        L.append('%-24s equ     %d' % ('OP_' + v, k))
    L.append('')
    L.append(OBJ_DEFS)
    open(path, 'w').write('\n'.join(L) + '\n')


OBJ_DEFS = '''; object types (ob_type)
G_BOX           equ     20
G_TEXT          equ     21
G_BOXTEXT       equ     22
G_IMAGE         equ     23
G_USERDEF       equ     24
G_IBOX          equ     25
G_BUTTON        equ     26
G_BOXCHAR       equ     27
G_STRING        equ     28
G_FTEXT         equ     29
G_FBOXTEXT      equ     30
G_ICON          equ     31
G_TITLE         equ     32

; object flags (ob_flags)
OF_SELECTABLE   equ     $0001
OF_DEFAULT      equ     $0002
OF_EXIT         equ     $0004
OF_EDITABLE     equ     $0008
OF_RBUTTON      equ     $0010
OF_LASTOB       equ     $0020
OF_TOUCHEXIT    equ     $0040
OF_HIDETREE     equ     $0080
OF_INDIRECT     equ     $0100

; object states (ob_state)
OS_SELECTED     equ     $0001
OS_CROSSED      equ     $0002
OS_CHECKED      equ     $0004
OS_DISABLED     equ     $0008
OS_OUTLINED     equ     $0010
OS_SHADOWED     equ     $0020

; OBJECT (24 bytes): the tree of a dialog, a menu or the desktop
OB_NEXT         equ     0       ; word: next sibling (-1: none)
OB_HEAD         equ     2       ; word: first child
OB_TAIL         equ     4       ; word: last child
OB_TYPE         equ     6       ; word
OB_FLAGS        equ     8       ; word
OB_STATE        equ     10      ; word
OB_SPEC         equ     12      ; long: string, TEDINFO, ICONBLK... or colour word
OB_X            equ     16      ; word, relative to the parent
OB_Y            equ     18
OB_W            equ     20
OB_H            equ     22
OB_SIZE         equ     24

; the AES parameter arrays (offsets in words)
; control[0]=opcode [1]=ints in [2]=ints out [3]=addresses in [4]=addresses out
; global[0]=version [1]=number of applications [2]=ap_id

; window gadget kinds (wind_create)
NAME            equ     $0001
CLOSER          equ     $0002
FULLER          equ     $0004
MOVER           equ     $0008
INFO            equ     $0010
SIZER           equ     $0020
UPARROW         equ     $0040
DNARROW         equ     $0080
VSLIDE          equ     $0100
LFARROW         equ     $0200
RTARROW         equ     $0400
HSLIDE          equ     $0800

; messages (msg[0])
MN_SELECTED     equ     10
WM_REDRAW       equ     20
WM_TOPPED       equ     21
WM_CLOSED       equ     22
WM_FULLED       equ     23
WM_ARROWED      equ     24
WM_HSLID        equ     25
WM_VSLID        equ     26
WM_SIZED        equ     27
WM_MOVED        equ     28
WM_NEWTOP       equ     29
AC_OPEN         equ     40
AC_CLOSE        equ     41
'''


# ------------------------------------------------------------- C declarations
WORD_TYPES = {'WORD', 'UWORD', 'BYTE', 'UBYTE', 'int', 'short', 'char', 'BOOLEAN',
              'unsigned', 'unsigned int', 'COUNT', 'UCOUNT'}
LONG_TYPES = {'LONG', 'ULONG', 'long', 'ADDR', 'LPTR', 'LPBYTE'}


def type_size(t):
    """size of a parameter/local of C type t on the stack (None: unknown)"""
    t = t.strip()
    if '*' in t or '[' in t:
        return 4
    t = re.sub(r'\b(unsigned|const)\b', '', t).strip()
    if t in WORD_TYPES or t == '':
        return 2
    if t in LONG_TYPES:
        return 4
    return None


def local_decls(body):
    """locals declared at the start of the function body, in order:
    [(name, type)], or None if something is not understood or lives in a
    register"""
    out = []
    started = False
    for l in body:
        s = l.split('/*')[0].strip()
        if not s:
            continue
        if s.startswith('{') and not started:
            started = True
            s = s[1:].strip()
            if not s:
                continue
        m = re.match(r'^((?:register|REG)\s+)?((?:unsigned\s+)?[A-Za-z_]\w*)\s+(.+?);$', s)
        if not m:
            break
        if m.group(1):
            return None
        ty = m.group(2)
        if type_size(ty) is None:
            return None
        for part in m.group(3).split(','):
            part = part.strip()
            mm = re.match(r'^(\*?\s*)(\w+)((?:\[[^\]]*\])*)$', part)
            if not mm or mm.group(3):
                return None
            out.append((mm.group(2), ty + (' *' if '*' in mm.group(1) else '')))
    return out


# the glue and runtime routines that are not in the C sources
NOTES = {
    '_crystal': ['AES entry: trap #2 with d0 = $c8 and d1 = the address of the',
                 'parameter block (control, global, int_in, int_out, addr_in, addr_out)'],
    '_gemdos': ['GEMDOS entry from C: trap #1 with the function number and the',
                'arguments on the stack; the result comes back in d0'],
    '_gsx2': ['VDI entry: trap #2 with d0 = $73 and d1 = the address of the VDI',
              'parameter block (contrl, intin, ptsin, intout, ptsout)'],
    'lmul': ['C runtime of the DRI compiler: long multiplication (a * b)'],
    'ldiv': ['C runtime of the DRI compiler: long division (a / b)'],
    '_far_draw': ['calls the draw code of a user defined object (USERBLK) on a stack',
                  'of its own: the AES gives the address in drawaddr'],
    '_max': ['max(a, b)'],
    '_min': ['min(a, b)'],
    '_mul_div': ['mul_div(m1, m2, d1) = (m1 * m2 + d1 / 2) / d1, rounded'],
    '_umul_div': ['umul_div(m1, m2, d1): the same with unsigned numbers'],
}
AES_IF = ('_crys_if', '_gem_if')
GEMDOS_ENTRY = ('_gemdos', '___BDOS')


class Annot:
    def __init__(self, indexes, csrc_root):
        self.ix = indexes
        self.root = csrc_root
        self.aes = aes_opcodes(csrc_root) if csrc_root else {}
        self.stats = {'funcs': 0, 'params': 0, 'locals': 0}

    # ---- full names
    def lookup_func(self, sym):
        for ix in self.ix:
            f = ix.lookup(sym)
            if f:
                return f
        return None

    def lookup_glob(self, sym):
        base = sym[1:] if sym.startswith('_') else sym
        for ix in self.ix:
            if base in ix.globs:
                return base, ix.globs[base]
        for ix in self.ix:
            c = [k for k in ix.globs if k.startswith(base) and len(base) >= 7]
            if len(c) == 1:
                return c[0], ix.globs[c[0]]
        return None, None

    def text_label(self, sym):
        f = self.lookup_func(sym)
        return '_' + f.name if f else None

    def data_label(self, sym):
        n, g = self.lookup_glob(sym)
        return '_' + n if n else None

    # ---- a function
    def function(self, sym, items):
        """sym: symbol name; items: [(addr, Ins)] of its code.
        -> (comment lines, {frame offset: name})"""
        f = self.lookup_func(sym)
        if not f:
            lines = []
            sym = sym if sym in NOTES else ('_far_draw' if sym == '_far_dra' else sym)
            for ix in self.ix:
                a = ix.lookup_asm(sym)
                if a:
                    lines.append('reference: %s line %d (8086 assembly of GEM/3)' % (a[0], a[1]))
                    lines += ['| ' + d if d else '|' for d in a[2][:25]]
                    break
            note = NOTES.get(sym)
            if note:
                lines += note
            return lines, {}
        self.stats['funcs'] += 1
        lines = []
        proto = '%s %s(%s)' % (f.ret or 'WORD', f.name,
                               ', '.join('%s %s' % (t, n) for n, t in f.params))
        lines.append('%s' % proto)
        lines.append('reference: %s line %d (GEM/3 source; may differ from this binary)'
                     % (f.file, f.line))
        for d in f.doc:
            d = d.strip().lstrip('/').lstrip('*').rstrip('/').rstrip('*').strip()
            if d and not set(d) <= set('-=*'):
                lines.append('| ' + d)
        frame = {}
        acc = set()
        F = None
        for a, ins in items:
            if ins.mn == 'link' and F is None:
                v = ins.ops[1][1]
                F = (0x10000 - v) if v & 0x8000 else v
            for o in ins.ops:
                if o[0] == 'disp' and o[1] == 6:
                    acc.add(o[2])
        starts = {}
        off = 8
        ok = True
        for n, t in f.params:
            sz = type_size(t)
            if sz is None:
                ok = False
                break
            starts[off] = n
            off += sz
        if ok and {d for d in acc if d >= 8} <= set(starts):
            frame.update(starts)
            self.stats['params'] += len(starts)
        neg = {d for d in acc if d < 0}
        if neg:
            dec = local_decls(f.body)
            if dec:
                for order in (dec, dec[::-1]):
                    tot = 0
                    ls = {}
                    for n, t in order:
                        tot += type_size(t)
                        ls[-tot] = n
                    if neg <= set(ls) and F is not None and F in (tot, tot + 4):
                        frame.update(ls)
                        self.stats['locals'] += len(ls)
                        break
        if frame:
            lines.append('frame: ' + ', '.join('%d(a6)=%s' % (k, v) for k, v in sorted(frame.items(), reverse=True)))
        return lines, frame

    # ---- calls
    def call_names(self, prev, ins, target):
        """(old, new, comment): the immediate of prev (a move of the function
        number) gets a name; target: label name of a jsr/bsr or None"""
        if prev is None or not prev.ops or prev.ops[0][0] not in ('imm', 'q8'):
            return None
        v = prev.ops[0][1]
        if ins.mn == 'trap':
            n = ins.ops[0][1]
            if n == 1 and v in GEMDOS and prev.mn == 'move.w':
                return v, 'GEMDOS_' + GEMDOS[v]
            if n == 13 and v in BIOS and prev.mn == 'move.w':
                return v, 'BIOS_' + BIOS[v]
            if n == 14 and v in XBIOS and prev.mn == 'move.w':
                return v, 'XBIOS_' + XBIOS[v]
            if n == 2 and v in TRAP2 and prev.mn in ('move.w', 'moveq') and prev.ops[1] == ('dn', 0):
                return v, 'TRAP2_' + TRAP2[v]
        elif ins.mn[:3] in ('jsr', 'bsr') and target:
            if target in GEMDOS_ENTRY and prev.mn == 'move.w' and v in GEMDOS:
                return v, 'GEMDOS_' + GEMDOS[v]
            if target in AES_IF and prev.mn == 'move.w' and v in self.aes:
                return v, 'OP_' + self.aes[v]
        return None
