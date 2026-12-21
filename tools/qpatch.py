#!/usr/bin/env python3
"""
qpatch.py - GEM.PRG and DESKTOP.APP for QDOS (phase 5 of GENonQDOS.md)

Takes the reassemblable sources of gemsrc/dri (byte-identical to the GEMPORT
binaries: `make dri-check` keeps checking them) and applies the changes that
the programs need to run in USER mode inside one QDOS job, without traps:

  * `trap #1` (GEMDOS) and `trap #2` (VDI / AES) become `jsr` through the
    system table whose address is in the basepage (+$30):
        +0 qos_call   +4 sys_trap2   +8 -> the AES lock word   +12 AES entry
  * the AES dispatcher (usp/rte/sr) becomes a coroutine switch: the registers
    of a process are saved in its UDA as before, "rte" is "restore the lock
    word and rts"; `_cli/_sti` set a lock word that the platform pump looks at
    (the hooks of the interrupts run from the pump, not from an interrupt)
  * the entry from an application (old trap #2 handler) pushes the registers
    on the caller's stack, keeps its sp in the UDA and goes to the process's
    own kernel stack; _supret does the way back
  * no Setexc, no Super, no 68010 test

usage: qpatch.py OUTDIR      -> OUTDIR/gem_q.s, desktop_q.s (+ .sym, gemdefs.inc)
"""
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DRI = os.path.join(os.path.dirname(HERE), 'gemsrc', 'dri')

# every GEMDOS call: the table entry 0 (qos_call); the stack has the function
# word and the arguments, the jsr pushes the return address on top of them
GEMDOS = ('        movea.l _qtab.l,a0\n'
          '        movea.l (a0),a0\n'
          '        jsr     (a0)\n')
# trap #2: entry 1 (sys_trap2)
TRAP2 = ('        movea.l _qtab.l,a1\n'
         '        movea.l 4(a1),a1\n'
         '        jsr     (a1)\n')


class Patcher:
    def __init__(self, text):
        self.t = text

    def sub(self, old, new, count=1):
        n = self.t.count(old)
        if n != count:
            raise SystemExit('patch: expected %d x, found %d x:\n%s' % (count, n, old))
        self.t = self.t.replace(old, new)

    def between(self, start, end, new):
        """replaces from `start` (inclusive) up to `end` (exclusive)"""
        i = self.t.index(start)
        j = self.t.index(end, i)
        if self.t.count(start) != 1:
            raise SystemExit('patch: %r is not unique' % start)
        self.t = self.t[:i] + new + self.t[j:]


QTAB = '''
; ---- system table of the QDOS port (basepage +$30); see tools/qpatch.py
_qtab:  dc.l    0
_lock:  dc.w    0                           ; != 0: critical section (the pump waits)
'''


def gem(text):
    p = Patcher(text)
    # --- startup: system table first (the first call is a GEMDOS one)
    p.sub('''        movea.l 4(a5),a5
        move.l  a5,d0
        add.l   #$80,d0
        move.l  d0,_ad_ctai.l''', '''        movea.l 4(a5),a5
        move.l  $30(a5),_qtab.l
        movea.l _qtab.l,a0
        move.l  #_lock,8(a0)                ; the pump reads the lock word
        move.l  a5,d0
        add.l   #$80,d0
        move.l  d0,_ad_ctai.l''')
    p.sub('        trap    #1                          ; GEMDOS Mshrink\n        adda.l  #$c,a7\n',
          GEMDOS + '        adda.l  #$c,a7\n')
    # no 68010 test, no Super
    p.between('        movea.l a7,a0\n        movea.l $20.l,a1', '        move.l  $2c(a5),_ad_envrn.l',
              '        movea.l a7,a0\n')
    p.sub('''        move.l  #0,-(a7)
        trap    #1

;------------------------------------------------------------------------------
; _gemdos''', '''        move.l  #0,-(a7)
''' + GEMDOS + '''
;------------------------------------------------------------------------------
; _gemdos''')
    p.sub('        trap    #1                          ; GEMDOS Pterm0\n        cmp.l   #0,d0\n',
          GEMDOS + '        cmp.l   #0,d0\n')
    p.sub('''        move.l  6(a7),d1
        trap    #2
        rts''', '''        move.l  6(a7),d1
''' + TRAP2 + '''        rts''')
    p.sub('        trap    #2                          ; TRAP2 VDI\n', TRAP2)
    # --- critical sections: a lock word (no interrupts to mask)
    p.between('_cli:\n', '_gotopgm:', '''_cli:
        move.w  _lock.l,B_0096.l
        move.w  #1,_lock.l
        rts

;------------------------------------------------------------------------------
; _sti  ($1da0)
;------------------------------------------------------------------------------
_sti:
        move.w  B_0096.l,_lock.l
        rts

;------------------------------------------------------------------------------
; _hcli  ($1da8)
;------------------------------------------------------------------------------
_hcli:
        move.w  #1,_lock.l
        rts

;------------------------------------------------------------------------------
; _hsti  ($1dae)
;------------------------------------------------------------------------------
_hsti:
        clr.w   _lock.l
        rts

;------------------------------------------------------------------------------
; _gotopgm  ($1db4)
;------------------------------------------------------------------------------
''')
    p.sub('''        move.w  sr,-(a7)
        move.l  a0,-(a7)
        jmp     _disp.l''', '''        move.w  _lock.l,-(a7)
        move.l  a0,-(a7)
        jmp     _disp.l''')
    # --- _gotopgm: starts the program of the process on its own stack
    p.between('_gotopgm:\n', ';------------------------------------------------------------------------------\n; _savesta',
              '''_gotopgm:
        move.w  _lock.l,B_0096.l
        move.w  #1,_lock.l
        movea.l _rlr.l,a0
        movea.l $18(a0),a0
        movea.l $18(a0),a1
        adda.l  $1c(a0),a1
        adda.l  $20(a0),a1
        move.l  a0,-(a1)
        move.l  #_back,-(a1)
        movea.l 8(a0),a0
        move.w  B_0096.l,_lock.l
        movea.l a1,a7
        jmp     (a0)

''')
    # --- _savesta
    p.sub('''_savesta:
        move.w  sr,B_0094.l
        ori.w   #$700,sr
        tst.b   _indisp.l
        beq.s   L_1E14
        unlk    a6
        movea.l (a7)+,a0
        rte''', '''_savesta:
        move.w  _lock.l,B_0094.l
        move.w  #1,_lock.l
        tst.b   _indisp.l
        beq.s   L_1E14
        unlk    a6
        movea.l (a7)+,a0
        move.w  (a7)+,_lock.l
        rts''')
    p.sub('''        move.l  usp,a5
        move.l  a5,$40(a6)
        movea.l a7,a6''', '''        movea.l a7,a6''')
    p.sub('''        lea     B_031A.l,a7
        move.w  B_0094.l,sr
        jmp     (a0)''', '''        lea     B_031A.l,a7
        move.w  B_0094.l,_lock.l
        jmp     (a0)''')
    # --- _switcht
    p.between('_switcht:\n', ';------------------------------------------------------------------------------\n; _TAS', '''_switcht:
        move.w  _lock.l,B_0094.l
        move.w  #1,_lock.l
        addq.l  #4,a7
        movea.l (a7),a7
        addq.l  #2,a7
        movem.l (a7)+,d0-d7/a0-a5
        movea.l (a7)+,a6
        movea.l (a7),a7
        clr.b   _indisp.l
        move.w  B_0094.l,_lock.l
        addq.l  #2,a7
        rts

''')
    # --- _psetup
    p.sub('''_psetup:
        move.w  sr,B_0098.l
        ori.w   #$700,sr''', '''_psetup:
        move.w  _lock.l,B_0098.l
        move.w  #1,_lock.l''')
    p.sub('''        move.l  a2,$3e(a1)
        move.w  B_0098.l,sr
        rts''', '''        move.l  a2,$3e(a1)
        move.w  B_0098.l,_lock.l
        rts''')
    # --- the entry of the AES: the table slot replaces the trap #2 vector
    p.sub('''_givecpm:
        move.l  B_0322.l,$88.l              ; vector: trap #2
        rts''', '''_givecpm:
        movea.l _qtab.l,a0
        clr.l   12(a0)
        rts''')
    p.sub('''_takecpm:
        move.l  $88.l,B_0322.l              ; vector: trap #2
        move.l  #L_2102,$88.l               ; vector: trap #2
        rts''', '''_takecpm:
        movea.l _qtab.l,a0
        move.l  #L_2102,12(a0)
        rts''')
    p.sub('''_retake:
        move.l  #L_2102,$88.l               ; vector: trap #2
        move.l  #_err_tra,d0
L_1F1C:
        move.l  d0,-(a7)
        move.w  #$101,-(a7)
        move.w  #BIOS_Setexc,-(a7)
        trap    #13                         ; BIOS Setexc
        addq.w  #8,a7
        rts''', '''_retake:
        movea.l _qtab.l,a0
        move.l  #L_2102,12(a0)
        move.l  #_err_tra,d0
L_1F1C:
        moveq   #0,d0                       ; (no critical error vector on QDOS)
        rts''')
    # --- the trap #2 handler -> entry called by jsr
    p.sub('''        move.l  B_0322.l,-(a7)
        rts
''', '''        rts
''')
    p.sub('''        move.w  #GEMDOS_Pterm,-(a7)
        trap    #1                          ; GEMDOS Pterm
L_2126:
        bsr.w   _cli
        move.l  usp,a0
        movem.l d1-d7/a0-a6,-(a0)
        move.l  a0,usp
        movea.l _rlr.l,a6
        movea.l 8(a6),a6
        move.w  #1,(a6)
        move.l  a0,$42(a6)
        move.l  a7,$46(a6)
        movea.l $3e(a6),a7''', '''        move.w  #GEMDOS_Pterm,-(a7)
''' + GEMDOS + '''Lq_dead:
        bra.s   Lq_dead
L_2126:
        bsr.w   _cli
        movem.l d1-d7/a0-a6,-(a7)
        movea.l a7,a0
        movea.l _rlr.l,a6
        movea.l 8(a6),a6
        move.w  #1,(a6)
        move.l  a0,$42(a6)
        movea.l $3e(a6),a7''')
    p.sub('''        movea.l $46(a0),a7
        movea.l $42(a0),a0
        movem.l (a0)+,d1-d7/a0-a6
        move.l  a0,usp
        bsr.w   _sti
        rte''', '''        movea.l $42(a0),a7
        movem.l (a7)+,d1-d7/a0-a6
        bsr.w   _sti
        rts''')
    # --- Pexec for TOS programs
    p.sub('        trap    #1                          ; GEMDOS Pexec\n        adda.l  #$10,a7',
          GEMDOS + '        adda.l  #$10,a7')
    # --- "move sr,d0 ... move d0,ccr": the Z flag only (privileged from the 68010 on)
    for _ in range(2):
        i = p.t.index('        move.w  sr,d0\n')      # (the cli/sti ones are gone by now)
        p.t = p.t[:i] + ('        beq.s   Lq_z%d\n        moveq   #0,d0\n        bra.s   Lq_n%d\nLq_z%d:\n'
                         '        moveq   #4,d0\nLq_n%d:\n' % ((_,) * 4)) + p.t[i + len('        move.w  sr,d0\n'):]
    # the variables live in the text (a writable copy in RAM)
    p.sub('''_gemdos:
        move.l  (a7)+,B_0000.l''', QTAB + '''_gemdos:
        move.l  (a7)+,B_0000.l''')
    return p.t


def desktop(text):
    p = Patcher(text)
    p.sub('''        movea.l 4(a5),a5
        move.l  $c(a5),d0''', '''        movea.l 4(a5),a5
        move.l  $30(a5),_qtab.l
        move.l  $c(a5),d0''')
    p.sub('        trap    #1                          ; GEMDOS Mshrink\n', GEMDOS)
    p.sub('''        move.l  #0,-(a7)
        trap    #1
''', '''        move.l  #0,-(a7)
''' + GEMDOS)
    p.sub('        trap    #1                          ; GEMDOS Pterm0\n        cmp.l   #0,d0\n',
          GEMDOS + '        cmp.l   #0,d0\n')
    p.sub('        trap    #2                          ; TRAP2 AES\n', TRAP2)
    p.sub('        trap    #2                          ; TRAP2 VDI\n', TRAP2)
    p.sub('''_gemdos:
        move.l  (a7)+,B_0000.l''', '''_qtab:  dc.l    0
_gemdos:
        move.l  (a7)+,B_0000.l''')
    return p.t


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    shutil.copy(os.path.join(DRI, 'gemdefs.inc'), out)
    for name, fn in (('gem', gem), ('desktop', desktop)):
        t = open(os.path.join(DRI, name + '.s'), encoding='latin1').read()
        open(os.path.join(out, name + '_q.s'), 'w', encoding='latin1').write(fn(t))
        shutil.copy(os.path.join(DRI, name + '.sym'), os.path.join(out, name + '_q.sym'))


if __name__ == '__main__':
    main()
