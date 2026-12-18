"""
m68kdis.py - MC68000 instruction decoder for tools/prgdis.py

decode(mem, pos, base_ok) -> Ins or None (not an instruction)

An instruction is decoded into a mnemonic (with size suffix, vasm Motorola
syntax) and a list of operands. The operands keep the information that the
disassembler needs to write labels instead of numbers (relocated absolute
addresses, branch and PC-relative targets): see render().

Only the 68000 instruction set. Line A/F, MOVES, 68010+ opcodes and
addressing modes that the 68000 does not have decode to None, so that the
caller writes them as data.
"""
import struct

CC = ['t', 'f', 'hi', 'ls', 'cc', 'cs', 'ne', 'eq', 'vc', 'vs', 'pl', 'mi',
      'ge', 'lt', 'gt', 'le']
SZ = {0: 'b', 1: 'w', 2: 'l'}


class Ins:
    __slots__ = ('length', 'mn', 'ops', 'flow', 'targets', 'op')

    def __init__(self, length, mn, ops, flow='', op=0):
        self.length = length
        self.mn = mn
        self.ops = ops
        self.flow = flow      # '' falls through, 'end' (rts, jmp, bra...), 'br' (conditional)
        self.targets = []     # code addresses the instruction can go to
        self.op = op


class Bad(Exception):
    pass


def s16(v):
    return v - 0x10000 if v & 0x8000 else v


def s8(v):
    return v - 0x100 if v & 0x80 else v


class Dec:
    def __init__(self, mem, pos):
        self.m = mem
        self.p = pos
        self.start = pos

    def w(self):
        if self.p + 2 > len(self.m):
            raise Bad
        v = (self.m[self.p] << 8) | self.m[self.p + 1]
        self.p += 2
        return v

    def l(self):
        h = self.w()
        return (h << 16) | self.w()


# EA validity classes
ALL = 'all'       # every mode (immediate and PC relative included)
DATA = 'data'     # all but An
ALT = 'alt'       # alterable: all but PC relative and immediate
DALT = 'dalt'     # data alterable
MALT = 'malt'     # memory alterable
CTL = 'ctl'       # control: (An), d(An), d(An,Xn), abs, d(PC), d(PC,Xn)
CTLP = 'ctlp'     # control or (An)+ (movem to regs)
CTLM = 'ctlm'     # control or -(An) (movem to memory)


def ok_mode(mode, reg, cls):
    if cls == ALL:
        return mode < 7 or reg <= 4
    if mode == 7 and reg > 4:
        return False
    if cls == DATA:
        return mode != 1
    if cls == ALT:
        return not (mode == 7 and reg >= 2)
    if cls == DALT:
        return mode != 1 and not (mode == 7 and reg >= 2)
    if cls == MALT:
        return mode >= 2 and not (mode == 7 and reg >= 2)
    if cls in (CTL, CTLP, CTLM):
        if mode == 2 or mode == 5 or mode == 6:
            return True
        if mode == 7 and reg <= 3:
            return True
        if cls == CTLP and mode == 3:
            return True
        if cls == CTLM and mode == 4:
            return True
        return False
    raise Bad


def ea(d, mode, reg, size, cls):
    """size: 'b','w','l' (immediate size) -> operand tuple"""
    if not ok_mode(mode, reg, cls):
        raise Bad
    if mode == 0:
        return ('dn', reg)
    if mode == 1:
        return ('an', reg)
    if mode == 2:
        return ('ind', reg)
    if mode == 3:
        return ('post', reg)
    if mode == 4:
        return ('pre', reg)
    if mode == 5:
        pos = d.p
        return ('disp', reg, s16(d.w()), pos)
    if mode == 6:
        pos = d.p
        x = d.w()
        if x & 0x0100:
            raise Bad          # 68020 full extension word
        return ('idx', reg, s8(x & 0xFF), 'da'[x >> 15], (x >> 12) & 7,
                'wl'[(x >> 11) & 1], pos)
    if reg == 0:
        pos = d.p
        return ('absw', d.w(), pos)
    if reg == 1:
        pos = d.p
        return ('absl', d.l(), pos)
    if reg == 2:
        pos = d.p
        disp = s16(d.w())
        return ('pcd', pos + disp, pos)
    if reg == 3:
        pos = d.p
        x = d.w()
        if x & 0x0100:
            raise Bad
        return ('pci', pos + s8(x & 0xFF), 'da'[x >> 15], (x >> 12) & 7,
                'wl'[(x >> 11) & 1], pos)
    if reg == 4:
        pos = d.p
        if size == 'l':
            return ('imm', d.l(), 'l', pos)
        v = d.w()
        if size == 'b':
            if v & 0xFF00:
                raise Bad
        return ('imm', v, size, pos)
    raise Bad


def regmask_list(mask, pre):
    """MOVEM register mask -> 'd0-d3/a2'. pre: -(An) mask (bit 0 = a7)"""
    regs = []
    for i in range(16):
        bit = (15 - i) if pre else i
        if mask >> bit & 1:
            regs.append(i)
    out = []
    i = 0
    while i < len(regs):
        j = i
        while (j + 1 < len(regs) and regs[j + 1] == regs[j] + 1
               and (regs[j + 1] // 8) == (regs[i] // 8)):
            j += 1
        name = lambda r: ('d%d' % r) if r < 8 else ('a%d' % (r - 8))
        out.append(name(regs[i]) if j == i else '%s-%s' % (name(regs[i]), name(regs[j])))
        i = j + 1
    return '/'.join(out)


def decode(mem, pos):
    d = Dec(mem, pos)
    try:
        ins = _decode(d)
    except (Bad, IndexError, struct.error):
        return None
    if ins is None:
        return None
    ins.length = d.p - pos
    return ins


def _decode(d):
    op = d.w()
    hi = op >> 12
    mode = (op >> 3) & 7
    reg = op & 7
    rx = (op >> 9) & 7
    size3 = (op >> 6) & 3
    if hi == 0:
        return _group0(d, op, mode, reg, rx, size3)
    if hi in (1, 2, 3):
        sz = {1: 'b', 3: 'w', 2: 'l'}[hi]
        src = ea(d, mode, reg, sz, ALL)
        dmode = (op >> 6) & 7
        if hi == 1 and mode == 1:
            raise Bad          # byte from An
        dst = ea(d, dmode, rx, sz, ALT if dmode != 1 else ALL)
        if dmode == 1:
            if hi == 1:
                raise Bad
            return Ins(0, 'movea.' + sz, [src, dst], op=op)
        return Ins(0, 'move.' + sz, [src, dst], op=op)
    if hi == 4:
        return _group4(d, op, mode, reg, rx, size3)
    if hi == 5:
        if size3 == 3:
            cc = (op >> 8) & 15
            if mode == 1:
                pos = d.p
                disp = s16(d.w())
                i = Ins(0, 'db' + ('ra' if cc == 1 else CC[cc]),
                        [('dn', reg), ('br', pos + disp)], 'br', op)
                i.targets = [pos + disp]
                return i
            return Ins(0, 's' + CC[cc], [ea(d, mode, reg, 'b', DALT)], op=op)
        n = rx or 8
        o = ea(d, mode, reg, SZ[size3], ALT)
        if mode == 1 and size3 == 0:
            raise Bad
        return Ins(0, ('subq.' if op & 0x100 else 'addq.') + SZ[size3],
                   [('q', n), o], op=op)
    if hi == 6:
        cc = (op >> 8) & 15
        pos = d.p
        disp = s8(op & 0xFF)
        sfx = 's'
        if (op & 0xFF) == 0:
            disp = s16(d.w())
            sfx = 'w'
        elif (op & 0xFF) == 0xFF:
            raise Bad          # 68020 long branch
        tgt = pos + disp
        name = {0: 'bra', 1: 'bsr'}.get(cc) or 'b' + CC[cc]
        i = Ins(0, name + '.' + sfx, [('br', tgt)],
                'end' if cc == 0 else ('' if cc == 1 else 'br'), op)
        i.targets = [tgt]
        return i
    if hi == 7:
        if op & 0x100:
            raise Bad
        return Ins(0, 'moveq', [('q8', s8(op & 0xFF)), ('dn', rx)], op=op)
    if hi == 8 or hi == 0xC:
        return _group8C(d, op, hi, mode, reg, rx, size3)
    if hi == 9 or hi == 0xD:
        return _group9D(d, op, hi, mode, reg, rx, size3)
    if hi == 0xB:
        om = (op >> 6) & 7
        if om < 3:
            return Ins(0, 'cmp.' + SZ[om], [ea(d, mode, reg, SZ[om], ALL) if not (om == 0 and mode == 1) else _bad(),
                                            ('dn', rx)], op=op)
        if om == 3 or om == 7:
            sz = 'w' if om == 3 else 'l'
            return Ins(0, 'cmpa.' + sz, [ea(d, mode, reg, sz, ALL), ('an', rx)], op=op)
        if mode == 1:
            return Ins(0, 'cmpm.' + SZ[om - 4], [('post', reg), ('post', rx)], op=op)
        return Ins(0, 'eor.' + SZ[om - 4], [('dn', rx), ea(d, mode, reg, SZ[om - 4], DALT)], op=op)
    if hi == 0xE:
        return _shift(d, op, mode, reg, rx, size3)
    return None                 # line A, line F


def _bad():
    raise Bad


def _group0(d, op, mode, reg, rx, size3):
    if op & 0x100:
        if mode == 1:                       # MOVEP
            sz = 'l' if size3 & 1 else 'w'
            pos = d.p
            m = ('disp', reg, s16(d.w()), pos)
            if size3 & 2:                   # reg -> mem
                return Ins(0, 'movep.' + sz, [('dn', rx), m], op=op)
            return Ins(0, 'movep.' + sz, [m, ('dn', rx)], op=op)
        name = ['btst', 'bchg', 'bclr', 'bset'][size3]
        e = ea(d, mode, reg, 'b', DATA if size3 == 0 else DALT)
        return Ins(0, name, [('dn', rx), e], op=op)
    t = (op >> 9) & 7
    if t == 4:                              # BTST..BSET #n,<ea>
        name = ['btst', 'bchg', 'bclr', 'bset'][size3]
        if size3 == 0 and mode == 7 and reg == 4:
            raise Bad
        pos = d.p
        n = d.w()
        if n & 0xFF00:
            raise Bad
        e = ea(d, mode, reg, 'b', DATA if size3 == 0 else DALT)
        return Ins(0, name, [('imm', n, 'b', pos), e], op=op)
    if t == 7 or size3 == 3:
        raise Bad
    name = {0: 'ori', 1: 'andi', 2: 'subi', 3: 'addi', 5: 'eori', 6: 'cmpi'}[t]
    sz = SZ[size3]
    if t in (0, 1, 5) and mode == 7 and reg == 4:
        pos = d.p
        if size3 == 0:
            v = d.w()
            if v & 0xFF00:
                raise Bad
            return Ins(0, name + '.b', [('imm', v, 'b', pos), ('ccr',)], op=op)
        if size3 == 1:
            return Ins(0, name + '.w', [('imm', d.w(), 'w', pos), ('sr',)], op=op)
        raise Bad
    pos = d.p
    if size3 == 2:
        v = d.l()
    else:
        v = d.w()
        if size3 == 0 and v & 0xFF00:
            raise Bad
    e = ea(d, mode, reg, sz, DALT)
    return Ins(0, name + '.' + sz, [('imm', v, sz, pos), e], op=op)


def _group4(d, op, mode, reg, rx, size3):
    if op == 0x4E70:
        return Ins(0, 'reset', [], op=op)
    if op == 0x4E71:
        return Ins(0, 'nop', [], op=op)
    if op == 0x4E72:
        pos = d.p
        return Ins(0, 'stop', [('imm', d.w(), 'w', pos)], op=op)
    if op == 0x4E73:
        return Ins(0, 'rte', [], 'end', op)
    if op == 0x4E75:
        return Ins(0, 'rts', [], 'end', op)
    if op == 0x4E76:
        return Ins(0, 'trapv', [], op=op)
    if op == 0x4E77:
        return Ins(0, 'rtr', [], 'end', op)
    if op == 0x4AFC:
        return Ins(0, 'illegal', [], 'end', op)
    if (op & 0xFFF0) == 0x4E40:
        return Ins(0, 'trap', [('imm', op & 15, 'b', None)], op=op)
    if (op & 0xFFF8) == 0x4E50:
        pos = d.p
        return Ins(0, 'link', [('an', reg), ('imm', d.w(), 'w', pos)], op=op)
    if (op & 0xFFF8) == 0x4E58:
        return Ins(0, 'unlk', [('an', reg)], op=op)
    if (op & 0xFFF8) == 0x4E60:
        return Ins(0, 'move.l', [('an', reg), ('usp',)], op=op)
    if (op & 0xFFF8) == 0x4E68:
        return Ins(0, 'move.l', [('usp',), ('an', reg)], op=op)
    if (op & 0xFFC0) == 0x4E80:
        i = Ins(0, 'jsr', [ea(d, mode, reg, 'l', CTL)], op=op)
        return i
    if (op & 0xFFC0) == 0x4EC0:
        return Ins(0, 'jmp', [ea(d, mode, reg, 'l', CTL)], 'end', op)
    if (op & 0xF1C0) == 0x41C0:
        return Ins(0, 'lea', [ea(d, mode, reg, 'l', CTL), ('an', rx)], op=op)
    if (op & 0xF1C0) == 0x4180:
        return Ins(0, 'chk.w', [ea(d, mode, reg, 'w', DATA), ('dn', rx)], op=op)
    if (op & 0xFFC0) == 0x40C0:
        return Ins(0, 'move.w', [('sr',), ea(d, mode, reg, 'w', DALT)], op=op)
    if (op & 0xFFC0) == 0x44C0:
        return Ins(0, 'move.w', [ea(d, mode, reg, 'w', DATA), ('ccr',)], op=op)
    if (op & 0xFFC0) == 0x46C0:
        return Ins(0, 'move.w', [ea(d, mode, reg, 'w', DATA), ('sr',)], op=op)
    if (op & 0xFFF8) == 0x4880:
        return Ins(0, 'ext.w', [('dn', reg)], op=op)
    if (op & 0xFFF8) == 0x48C0:
        return Ins(0, 'ext.l', [('dn', reg)], op=op)
    if (op & 0xFFF8) == 0x4840:
        return Ins(0, 'swap', [('dn', reg)], op=op)
    if (op & 0xFFC0) == 0x4840:
        return Ins(0, 'pea', [ea(d, mode, reg, 'l', CTL)], op=op)
    if (op & 0xFFC0) == 0x4800:
        return Ins(0, 'nbcd', [ea(d, mode, reg, 'b', DALT)], op=op)
    if (op & 0xFB80) == 0x4880:
        sz = 'l' if op & 0x40 else 'w'
        pos = d.p
        mask = d.w()
        if op & 0x400:
            e = ea(d, mode, reg, sz, CTLP)
            return Ins(0, 'movem.' + sz, [e, ('regs', mask, False)], op=op)
        e = ea(d, mode, reg, sz, CTLM)
        return Ins(0, 'movem.' + sz, [('regs', mask, mode == 4), e], op=op)
    if (op & 0xFFC0) == 0x4AC0:
        return Ins(0, 'tas', [ea(d, mode, reg, 'b', DALT)], op=op)
    t = (op >> 8) & 15
    name = {0: 'negx', 2: 'clr', 4: 'neg', 6: 'not', 0xA: 'tst'}.get(t)
    if name and size3 != 3:
        return Ins(0, name + '.' + SZ[size3],
                   [ea(d, mode, reg, SZ[size3], DALT if name != 'tst' else DALT)], op=op)
    raise Bad


def _group8C(d, op, hi, mode, reg, rx, size3):
    om = (op >> 6) & 7
    name = 'or' if hi == 8 else 'and'
    if om == 3:
        return Ins(0, 'divu.w' if hi == 8 else 'mulu.w', [ea(d, mode, reg, 'w', DATA), ('dn', rx)], op=op)
    if om == 7:
        return Ins(0, 'divs.w' if hi == 8 else 'muls.w', [ea(d, mode, reg, 'w', DATA), ('dn', rx)], op=op)
    if om == 4 and mode < 2:
        nm = 'sbcd' if hi == 8 else 'abcd'
        if mode == 0:
            return Ins(0, nm, [('dn', reg), ('dn', rx)], op=op)
        return Ins(0, nm, [('pre', reg), ('pre', rx)], op=op)
    if hi == 0xC and om in (5, 6) and mode < 2:
        if om == 5 and mode == 0:
            return Ins(0, 'exg', [('dn', rx), ('dn', reg)], op=op)
        if om == 5 and mode == 1:
            return Ins(0, 'exg', [('an', rx), ('an', reg)], op=op)
        if om == 6 and mode == 1:
            return Ins(0, 'exg', [('dn', rx), ('an', reg)], op=op)
        raise Bad
    if om < 3:
        return Ins(0, name + '.' + SZ[om], [ea(d, mode, reg, SZ[om], DATA), ('dn', rx)], op=op)
    return Ins(0, name + '.' + SZ[om - 4], [('dn', rx), ea(d, mode, reg, SZ[om - 4], MALT)], op=op)


def _group9D(d, op, hi, mode, reg, rx, size3):
    om = (op >> 6) & 7
    name = 'sub' if hi == 9 else 'add'
    if om == 3 or om == 7:
        sz = 'w' if om == 3 else 'l'
        return Ins(0, name + 'a.' + sz, [ea(d, mode, reg, sz, ALL), ('an', rx)], op=op)
    if om >= 4 and mode < 2:
        sz = SZ[om - 4]
        if mode == 0:
            return Ins(0, name + 'x.' + sz, [('dn', reg), ('dn', rx)], op=op)
        return Ins(0, name + 'x.' + sz, [('pre', reg), ('pre', rx)], op=op)
    if om < 3:
        if om == 0 and mode == 1:
            raise Bad
        return Ins(0, name + '.' + SZ[om], [ea(d, mode, reg, SZ[om], ALL), ('dn', rx)], op=op)
    return Ins(0, name + '.' + SZ[om - 4], [('dn', rx), ea(d, mode, reg, SZ[om - 4], MALT)], op=op)


def _shift(d, op, mode, reg, rx, size3):
    kinds = ['as', 'ls', 'rox', 'ro']
    dr = 'l' if op & 0x100 else 'r'
    if size3 == 3:
        k = kinds[(op >> 9) & 3]
        return Ins(0, k + dr + '.w', [ea(d, mode, reg, 'w', MALT)], op=op)
    k = kinds[(op >> 3) & 3]
    sz = SZ[size3]
    if op & 0x20:
        return Ins(0, k + dr + '.' + sz, [('dn', rx), ('dn', reg)], op=op)
    return Ins(0, k + dr + '.' + sz, [('q', rx or 8), ('dn', reg)], op=op)


# ---------------------------------------------------------------- output
def hexv(v, size='l'):
    if v < 0:
        v &= 0xFFFFFFFF
    return '$%x' % v if v > 9 else '%d' % v


def render(ins, sym):
    """text of the instruction. sym(kind, value, pos) -> label expression or
    None: kind 'abs' (absolute address with relocation), 'imm' (immediate long
    with relocation), 'br' (branch/pc target)."""
    if not ins.ops:
        return ins.mn
    if ins.mn == 'trap':
        return 'trap    #%d' % ins.ops[0][1]
    ops = ','.join(_op(o, sym, ins.mn) for o in ins.ops)
    return '%-8s%s' % (ins.mn, ops) if len(ins.mn) < 8 else '%s %s' % (ins.mn, ops)


def _xn(kind, n, sz):
    return '%s%d.%s' % (kind, n, sz)


def _op(o, sym, mn=''):
    k = o[0]
    if k == 'dn':
        return 'd%d' % o[1]
    if k == 'an':
        return 'a%d' % o[1]
    if k == 'ind':
        return '(a%d)' % o[1]
    if k == 'post':
        return '(a%d)+' % o[1]
    if k == 'pre':
        return '-(a%d)' % o[1]
    if k == 'disp':
        return '%s(a%d)' % (_sd(o[2]), o[1])
    if k == 'idx':
        return '%s(a%d,%s)' % (_sd(o[2]), o[1], _xn(o[3], o[4], o[5]))
    if k == 'absw':
        return '$%x.w' % o[1] if o[1] < 0x8000 else '$%x.w' % (0xFFFF0000 | o[1])
    if k == 'absl':
        s = sym('abs', o[1], o[2])
        return (s if s else '$%x' % o[1]) + '.l'
    if k == 'pcd':
        return '%s(pc)' % sym('br', o[1], o[2])
    if k == 'pci':
        return '%s(pc,%s)' % (sym('br', o[1], o[5]), _xn(o[2], o[3], o[4]))
    if k == 'imm':
        if o[2] == 'l':
            s = sym('imm', o[1], o[3])
            if s:
                return '#' + s
        if mn == 'link' and o[1] & 0x8000:
            return '#%d' % (o[1] - 0x10000)
        return '#' + hexv(o[1])
    if k == 'q':
        return '#%d' % o[1]
    if k == 'q8':
        return '#%d' % o[1]
    if k == 'br':
        return sym('br', o[1], None)
    if k == 'regs':
        return regmask_list(o[1], o[2])
    if k == 'ccr':
        return 'ccr'
    if k == 'sr':
        return 'sr'
    if k == 'usp':
        return 'usp'
    raise ValueError(o)


def _sd(v):
    return '%d' % v if -10 < v < 10 else ('-$%x' % -v if v < 0 else '$%x' % v)
