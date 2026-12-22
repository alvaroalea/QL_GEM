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


    def region(self, label, fn):
        """applies fn(text) to the function that starts at `label:` (up to the next function header)"""
        i = self.t.index('\n' + label + ':\n') + 1
        j = self.t.find('\n;----------', i)
        self.t = self.t[:i] + fn(self.t[i:j]) + self.t[j:]


QTAB = '''
; ---- system table of the QDOS port (basepage +$30); see tools/qpatch.py
_qtab:  dc.l    0
_lock:  dc.w    0                           ; != 0: critical section (the pump waits)
'''


WILDCMP_Q = '_wildcmp:\n        link    a6,#0\n        movem.l d3-d4/a2-a5,-(a7)\n        movea.l 8(a6),a5                    ; the list of patterns "*_PRG,*_APP"\nLq_w0:  cmpi.b  #$2a,(a5)                   ; "*.*" and "*_*" match everything\n        bne.s   Lq_w1\n        move.b  1(a5),d0\n        cmpi.b  #$2e,d0\n        beq.s   Lq_w01\n        cmpi.b  #$5f,d0\n        bne.s   Lq_w1\nLq_w01: cmpi.b  #$2a,2(a5)\n        bne.s   Lq_w1\n        move.b  3(a5),d0\n        beq.w   Lq_yes\n        cmpi.b  #$2c,d0\n        beq.w   Lq_yes\nLq_w1:  movea.l a5,a0                       ; a0 = pattern, a1 = name\n        movea.l $c(a6),a1\n        suba.l  a2,a2                       ; the pattern after the last "*"\n        suba.l  a3,a3                       ; where that "*" resumes in the name\nLq_lp:  move.b  (a0),d0\n        beq.s   Lq_pe\n        cmpi.b  #$2c,d0\n        beq.s   Lq_pe\n        cmpi.b  #$2a,d0\n        bne.s   Lq_ns\n        addq.l  #1,a0\n        movea.l a0,a2\n        movea.l a1,a3\n        bra.s   Lq_lp\nLq_ns:  tst.b   (a1)\n        beq.s   Lq_bk\n        cmpi.b  #$3f,d0\n        beq.s   Lq_ad\n        cmpi.b  #$2e,d0                     ; the "." of a pattern is the "_" of the names\n        bne.s   Lq_c1\n        moveq   #$5f,d0\nLq_c1:  move.b  (a1),d1\n        cmpi.b  #$61,d0                     ; (no case)\n        blo.s   Lq_c2\n        cmpi.b  #$7a,d0\n        bhi.s   Lq_c2\n        subi.b  #$20,d0\nLq_c2:  cmpi.b  #$61,d1\n        blo.s   Lq_c3\n        cmpi.b  #$7a,d1\n        bhi.s   Lq_c3\n        subi.b  #$20,d1\nLq_c3:  cmp.b   d0,d1\n        bne.s   Lq_bk\nLq_ad:  addq.l  #1,a0\n        addq.l  #1,a1\n        bra.s   Lq_lp\nLq_pe:  tst.b   (a1)                        ; pattern over: the name has to be over too\n        beq.s   Lq_yes\nLq_bk:  move.l  a2,d0                       ; try again with the "*" eating one more\n        beq.s   Lq_nx\n        tst.b   (a3)\n        beq.s   Lq_nx\n        addq.l  #1,a3\n        movea.l a3,a1\n        movea.l a2,a0\n        bra.s   Lq_lp\nLq_nx:  move.b  (a5)+,d0                    ; next pattern of the list\n        beq.s   Lq_no\n        cmpi.b  #$2c,d0\n        bne.s   Lq_nx\n        bra.w   Lq_w0\nLq_no:  clr.w   d0\n        bra.s   Lq_wx\nLq_yes: moveq   #1,d0\nLq_wx:  movem.l (a7)+,d3-d4/a2-a5\n        unlk    a6\n        rts\n'


def gem(text):
    p = Patcher(text)
    # the DTA of the AES (shel_find, file selector) has room for a 37 character name
    p.sub('B_3FB4           equ     __bss+$3fb4\nB_3FC9           equ     __bss+$3fc9\nB_3FD1           equ     __bss+$3fd1\nB_3FD2           equ     __bss+$3fd2\n',
          '_qxbss           equ     __bss+%d\nB_3FB4           equ     _qxbss\nB_3FC9           equ     _qxbss+$15\n'
          'B_3FD1           equ     _qxbss+$1d\nB_3FD2           equ     _qxbss+$1e\n' % GEM_BSS)
    # the file selector of the AES (fs_active) filters with wildcmp: the "." of a pattern ("*.TXT") is the "_" of the names
    p.region('_wildcmp', lambda t: WILDCMP_Q)
    # the name of a process (p_nameit): the original copies up to the "." of "NOTEPAD.APP" with strscn, without a
    # limit: a QDOS name ("NOTEPAD_APP", up to 36 characters, no ".") overflowed the 8 bytes of p_name over
    # p_cda and the next fields of the PD, and the process no longer got events (hang of NOTEPAD when it asks
    # for a file). Here: 8 characters at most, up to ".", "_" or the end.
    p.sub('''        move.w  #$2e,(a7)
        move.l  8(a6),-(a7)                 ; p
        addi.l  #$c,(a7)
        move.l  $c(a6),-(a7)                ; pname
        jsr     _strscn.l
        addq.l  #8,a7
        unlk    a6
        rts
''', '''        movea.l $c(a6),a0                   ; pname
        movea.l 8(a6),a1
        lea     $c(a1),a1                   ; p_name[8]
        moveq   #7,d1
Lq_pn1: move.b  (a0)+,d0
        beq.s   Lq_pn9
        cmpi.b  #$2e,d0
        beq.s   Lq_pn9
        cmpi.b  #$5f,d0
        beq.s   Lq_pn9
        move.b  d0,(a1)+
        dbra    d1,Lq_pn1
Lq_pn9: unlk    a6
        rts
''')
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
    # --- fs_sset: the copy is cut to te_txtlen-1 characters, as in the GEM/3 source (OPTIMIZE.C).
    # The Atari binary used LSTCPY with no limit: the long QDOS names of the drive P: (FREECELL_APP,
    # IBMHSS10_FNT...) overran the text buffer of a row of the file selector and trashed the next
    # rows (blank or garbled lines when the list is scrolled)
    p.sub('''        move.l  (a0),(a5)
        move.l  $e(a6),(a7)                 ; pstr
        move.l  (a5),-(a7)
        jsr     _LSTCPY.l
        addq.l  #4,a7
        movea.l $16(a6),a0                  ; ptxtlen''', '''        move.l  (a0),(a5)
        movea.l d7,a1
        move.w  $18(a1),d6                  ; te_txtlen
        subq.w  #1,d6                       ; room for the NUL
        movea.l (a5),a1                     ; the text of the object
        movea.l $e(a6),a0                   ; pstr
Lq_ss0: tst.w   d6
        ble.s   Lq_ss1
        move.b  (a0)+,(a1)+
        beq.s   Lq_ss2
        subq.w  #1,d6
        bra.s   Lq_ss0
Lq_ss1: clr.b   (a1)
Lq_ss2:
        movea.l $16(a6),a0                  ; ptxtlen''')
    # the variables live in the text (a writable copy in RAM)
    p.sub('''_gemdos:
        move.l  (a7)+,B_0000.l''', QTAB + '''_gemdos:
        move.l  (a7)+,B_0000.l''')
    return p.t


# ---- the Desktop with names of up to 36 characters (phase 6 of GENonQDOS.md)
# extra bss after the original one: a DTA with room for a 37 byte name (the offsets
# of the GEMDOS DTA are kept), the DTAs of d_doop, and the file nodes
DT_BSS = 39842                       # the bss of the original DESKTOP.APP (desktop.sym)
DTA_SZ = 0x48
FN_SZ = 0x4c                         # FNODE: the original 0x24 bytes, then name[38] at +0x24
FN_NAME = 0x24
FN_N = 256
XB_DTA, XB_DTAA = 0, DTA_SZ
XB_FN = XB_DTAA + 8 * DTA_SZ
XB_ROW = XB_FN + FN_N * FN_SZ
XB_END = XB_ROW + 96
GEM_BSS = 19098                      # the bss of the original GEM.PRG
BSS_EXTRA = {'desktop': XB_END, 'gem': DTA_SZ}


def names_desktop(p):
    p.sub('B_48F2           equ     __bss+$48f2\nB_4906           equ     __bss+$4906\nB_4910           equ     __bss+$4910\n',
          '_qxbss           equ     __bss+%d\nB_48F2           equ     _qxbss+%d\nB_4906           equ     _qxbss+%d+$14\n'
          'B_4910           equ     _qxbss+%d+$1e\n_qdtaa           equ     _qxbss+%d\n_qfn             equ     _qxbss+%d\n_qrow            equ     _qxbss+%d\n'
          % (DT_BSS, XB_DTA, XB_DTA, XB_DTA, XB_DTAA, XB_FN, XB_ROW))

    def doop(t):
        t = t.replace('muls.w  #$2c,d0\n        add.l   #_G,d0', 'muls.w  #$%x,d0\n        add.l   #_qdtaa-$544a,d0' % DTA_SZ)
        return t
    p.region('_d_doop', doop)

    def fninit(t):
        t = t.replace('muls.w  #$24,d0', 'muls.w  #$%x,d0' % FN_SZ).replace('muls.w  #$24,d1', 'muls.w  #$%x,d1' % FN_SZ)
        return t.replace('#_G,', '#_qfn,').replace('move.w  #$18e,-2(a6)', 'move.w  #%d,-2(a6)' % (FN_N - 2))
    p.region('_fn_init', fninit)
    p.sub('L_9E5A:\n        bra.s   L_9EC8\n', 'L_9E5A:\n        bra.w   L_9EC8\n')
    p.sub('        cmpi.b  #$2e,B_4910.l\n        beq.s   L_9EBE\n        move.l  -$a(a6),(a7)\n        addq.l  #4,(a7)\n        move.l  #B_4906',
          '        cmpi.b  #$2e,B_4910.l\n        beq.w   L_9EBE\n        move.l  -$a(a6),(a7)\n        addq.l  #4,(a7)\n        move.l  #B_4906')
    # a directory entry: the long name goes to the end of the node, the old field is cut to 13 characters
    p.sub('''        move.w  #$17,-(a7)
        jsr     _movs.l
        addq.l  #6,a7
        movea.l -$a(a6),a0
        movea.l 8(a6),a1                    ; thepath
''', '''        move.w  #$17,-(a7)
        jsr     _movs.l
        addq.l  #6,a7
        movea.l -$a(a6),a0
        clr.b   $1b(a0)
        lea     $%x(a0),a0
        lea     B_4910.l,a1
Lq_fn1: move.b  (a1)+,(a0)+
        bne.s   Lq_fn1
        movea.l -$a(a6),a0
        movea.l 8(a6),a1                    ; thepath
''' % FN_NAME)


    # the extension is what follows the LAST "_" (scasb is only used by the sort by type)
    p.region('_scasb', lambda t: '''_scasb:
        link    a6,#0
        movem.l d6-d7/a5,-(a7)
        movea.l 8(a6),a5
        suba.l  a0,a0                       ; the last "_"
Lq_sc1: tst.b   (a5)
        beq.s   Lq_sc3
        cmpi.b  #$5f,(a5)
        bne.s   Lq_sc2
        movea.l a5,a0
Lq_sc2: addq.l  #1,a5
        bra.s   Lq_sc1
Lq_sc3: move.l  a0,d0
        bne.s   Lq_sc4
        move.l  a5,d0
Lq_sc4: tst.l   (a7)+
        movem.l (a7)+,d7/a5
        unlk    a6
        rts
''')
    # names in the fields of the dialogs are plain: no 8+3 layout
    p.region('_fmt_str', lambda t: '''_fmt_str:
        link    a6,#0
        movea.l 8(a6),a0
        movea.l $c(a6),a1
Lq_f1:  move.b  (a0)+,(a1)+
        bne.s   Lq_f1
        unlk    a6
        rts
''')
    p.region('_unfmt_str', lambda t: '''_unfmt_str:
        link    a6,#0
        movea.l 8(a6),a0
        movea.l $c(a6),a1
Lq_u1:  move.b  (a0)+,d0
        cmpi.b  #$20,d0                     ; (trailing blanks of a field)
        bne.s   Lq_u2
        tst.b   (a0)
        beq.s   Lq_u3
Lq_u2:  move.b  d0,(a1)+
        tst.b   d0
        bne.s   Lq_u1
        bra.s   Lq_u4
Lq_u3:  clr.b   (a1)+
Lq_u4:  unlk    a6
        rts
''')

    def sfcb(t):                                   # the row of the text view of a window
        for old, new in (('        lea     -$e(a6),a0\n        move.l  a0,-$20(a6)\n',
                          '        movea.l 8(a6),a0\n        lea     $1f(a0),a0\n        move.l  a0,-$20(a6)\n'),
                         ('cmpi.b  #$2e,(a0)', 'cmpi.b  #$ff,(a0) '),
                         ('cmp.l   #$c,d0', 'cmp.l   #$27,d0'),
                         ('cmp.l   #$10,d0', 'cmp.l   #$27,d0')):
            if t.count(old) != 1:
                raise SystemExit('patch: ob_sfcb %r x%d' % (old, t.count(old)))
            t = t.replace(old, new)
        return t
    p.region('_ob_sfcb', sfcb)
    p.region('_dr_fnode', lambda t: t.replace('#B_6466', '#_qrow'))
    p.sub('muls.w  #$2d,d0', 'muls.w  #$44,d0', 2)
    p.region('_wildcmp', lambda t: WILDCMP_Q)
    # a filespec: the extension is after the last "_" of the last component
    def parse(t):
        old = '''L_9888:
        movea.l 8(a6),a0                    ; pspec
        cmpi.b  #$5c,(a0)
        bne.s   L_9898
        move.l  8(a6),-$c(a6)               ; pspec
L_9898:
        movea.l 8(a6),a0                    ; pspec
        cmpi.b  #$2e,(a0)'''
        new = '''L_9888:
        movea.l 8(a6),a0                    ; pspec
        cmpi.b  #$5c,(a0)
        bne.s   L_9898
        move.l  8(a6),-$c(a6)               ; pspec
        clr.l   -$10(a6)                    ; (a "_" before the last "\\" is not an extension)
L_9898:
        movea.l 8(a6),a0                    ; pspec
        cmpi.b  #$5f,(a0)'''
        if t.count(old) != 1:
            raise SystemExit('patch: fpd_parse')
        return t.replace(old, new)
    p.region('_fpd_parse', parse)
    p.region('_fpd_bldspec', lambda t: t.replace('move.b  #$2e,(a0)', 'move.b  #$5f,(a0)'))
    p.sub('''        movea.l $16(a6),a0                  ; pname
        cmpi.b  #$2e,(a0)
        bne.s   L_1E42
''', '''        movea.l $16(a6),a0                  ; pname
        tst.b   (a0)
        beq.s   Lq_ao1
        cmpi.b  #$2e,(a0)
        bne.s   L_1E42
Lq_ao1:
''')
    # the title of a window: "FLP1_DIR_" instead of "A:\DIR\" (the unit of the letter comes from QOS)
    p.region('_win_sname', lambda t: '''_win_sname:
        link    a6,#-12
        movea.l 8(a6),a0                    ; pw
        move.l  $18(a0),d0
        addq.l  #8,d0
        move.l  d0,-4(a6)
        move.l  8(a6),d0                    ; pw
        add.l   #$1c,d0
        move.l  d0,-8(a6)
        movea.l -8(a6),a0
        move.b  #$20,(a0)
        addq.l  #1,-8(a6)
        movea.l -4(a6),a0
        cmpi.b  #$3a,1(a0)                  ; "X:"
        bne.s   Lq_t1
        move.b  (a0),d0
        movea.l _qtab.l,a1
        movea.l 16(a1),a1                   ; qos_unit: a0 = the unit of the letter d0, or 0
        jsr     (a1)
        move.l  a0,d0
        beq.s   Lq_t1
        movea.l -8(a6),a1
        move.b  (a0)+,(a1)+
        move.b  (a0)+,(a1)+
        move.b  (a0)+,(a1)+
        move.b  (a0)+,(a1)+
        move.b  #$5f,(a1)+
        move.l  a1,-8(a6)
        addq.l  #2,-4(a6)
        movea.l -4(a6),a0
        cmpi.b  #$5c,(a0)
        bne.s   Lq_t1
        addq.l  #1,-4(a6)
Lq_t1:  movea.l -4(a6),a0
        move.b  (a0),d0
        beq.s   Lq_t3
        cmpi.b  #$2a,d0
        beq.s   Lq_t3
        cmpi.b  #$5c,d0
        bne.s   Lq_t2
        moveq   #$5f,d0
Lq_t2:  movea.l -8(a6),a1
        move.b  d0,(a1)
        addq.l  #1,-4(a6)
        addq.l  #1,-8(a6)
        bra.s   Lq_t1
Lq_t3:  movea.l -8(a6),a0
        move.b  #$20,(a0)
        addq.l  #1,-8(a6)
        movea.l -8(a6),a0
        clr.b   (a0)
        unlk    a6
        rts
''')
    # every place that takes the address of f_name (+$e) of a file node: the long name
    for fn, old, n in (('_i_find', 'add.l   #$e,d0', 1), ('_do_filemenu', 'addi.l  #$e,(a7)', 1), ('_do_optnmenu', 'addi.l  #$e,(a7)', 1),
                       ('_do_open', 'addi.l  #$e,(a7)', 2), ('_fun_wdst', 'addi.l  #$e,(a7)', 1),
                       ('_dir_op', 'addi.l  #$e,(a7)', 5), ('_inf_file', 'addi.l  #$e,(a7)', 2),
                       ('_inf_folder', 'addi.l  #$e,(a7)', 2), ('_win_icalc', 'addi.l  #$e,(a7)', 2),
                       ('_win_bldview', 'add.l   #$e,d0', 1), ('_pn_fcomp', 'add.l   #$e,d0', 2)):
        def one(t, old=old, n=n, fn=fn):
            if t.count(old) != n:
                raise SystemExit('patch: %s has %d x %r, expected %d' % (fn, t.count(old), old, n))
            return t.replace(old, old.replace('$e', '$%x' % FN_NAME))
        p.region(fn, one)


def desktop(text):
    p = Patcher(text)
    names_desktop(p)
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


# ---------------------------------------------------------------------------
# the example programs of the kit (DATE, TIME, SIZE68, RCS): the same
# change as the AES and the Desktop, on their reassemblable sources (gemsrc/dri/NAME.s)
QTAB1 = ('; ---- system table of the QDOS port (basepage +$30); see tools/qpatch.py\n'
         '_qtab:  dc.l    0\n')
EXAMPLES = ('date', 'time', 'size68', 'rcs')


def example(name, text):
    import re
    p = Patcher(text)
    # --- the table of the system, from the basepage: where each program starts
    if name in ('date', 'time'):              # no startup: main(basepage), 8(a6)
        p.sub('_main:\n        link    a6,#-12\n',
              '_main:\n        link    a6,#-12\n        movea.l 8(a6),a0\n        move.l  $30(a0),_qtab.l\n')
    elif name == 'size68':                    # CP/M-68K runtime: basepage at 4(a7)
        p.sub('        movea.l 4(a7),a0\n        move.l  a0,B_0000.l\n',
              '        movea.l 4(a7),a0\n        move.l  a0,B_0000.l\n        move.l  $30(a0),_qtab.l\n')
    else:                                     # GEMDOS runtime of DRI: a5 = the basepage
        p.region('__start', lambda t: t.replace('        movea.l 4(a5),a5\n',
                                                '        movea.l 4(a5),a5\n        move.l  $30(a5),_qtab.l\n', 1))
        assert '$30(a5)' in p.t, name
    # --- the traps: GEMDOS and VDI/AES through the table
    p.t, n1 = re.subn(r'^        trap    #1.*\n', lambda m: GEMDOS, p.t, flags=re.M)
    p.t, n2 = re.subn(r'^        trap    #2.*\n', lambda m: TRAP2, p.t, flags=re.M)
    assert n1 and (n2 or name in ('date', 'time', 'size68')), (name, n1, n2)
    assert not re.search(r'^\s+trap\s', p.t, flags=re.M), name
    # --- where the table pointer lives: in the code, before the call routine
    for lab in ('\n_gemdos:\n', '\nL_242E:\n', '\n_bdos:\n'):
        if lab in p.t:
            p.sub(lab, '\n' + QTAB1.rstrip('\n') + lab)
            break
    else:
        raise SystemExit('patch: no place for _qtab in ' + name)
    if name == 'rcs':       # the extension of a name is what follows the last "_" (GENonQDOS.md, phase 6)
        p.region('_r_to_xf', lambda t: t.replace('#$2e', '#$5f'))
        p.region('_rsc_tit', lambda t: t.replace('#$2e', '#$5f'))
        # Dgetpath returns "\DIR" (root: "\"), the GEMDOS way; this RCS (DOS version) writes it after "A:\"
        # and wants "DIR" (root: ""): the AES strips the "\" in dos_gdir; here the same, or the selector
        # shows "A:\\\*.RSC" and finds nothing
        p.region('_dos_gdi', lambda t: t.replace('        addq.l  #6,a7\n        unlk    a6\n',
            '        addq.l  #6,a7\n        movea.l $a(a6),a0\n        cmpi.b  #$5c,(a0)\n        bne.s   QG_DGN\n'
            '        movea.l a0,a1\n        addq.l  #1,a1\nQG_DGC:\n        move.b  (a1)+,(a0)+\n        bne.s   QG_DGC\n'
            'QG_DGN:\n        unlk    a6\n', 1))
        assert 'QG_DGN' in p.t
    if name == 'rcs':
        # double click on a *_RSC in the Desktop: the Desktop runs RCS with the name in the command tail
        # (basepage +$80: length, " NAME"). The original RCS ignores it (main has no arguments) and opens empty:
        # here main calls q_cmdopen, which does what File > Open does once the name is chosen
        p.region('__start', lambda t: t.replace('        move.l  $30(a5),_qtab.l\n',
                                                '        move.l  $30(a5),_qtab.l\n        move.l  a5,_qbp.l\n', 1))
        p.sub('_qtab:  dc.l    0\n', '_qtab:  dc.l    0\n_qbp:   dc.l    0\n')
        p.sub('        move.l  #_rcs_rms,_ad_rmsg.l\nL_2AE0:\n',
              '        move.l  #_rcs_rms,_ad_rmsg.l\n        bsr.w   _q_cmdopen\nL_2AE0:\n')
        p.sub(';------------------------------------------------------------------------------\n; _get_fil  (',
'''_q_cmdopen:
        link    a6,#-4
        movea.l _qbp.l,a0
        lea     $80(a0),a0
        moveq   #0,d1
        move.b  (a0)+,d1                    ; length of the tail
        beq.s   Lq_co9
        cmp.w   #60,d1
        bhi.s   Lq_co9
        subq.w  #1,d1
        lea     _rcs_rfi.l,a1
        moveq   #0,d2                       ; characters of the name
Lq_co1: move.b  (a0)+,d0
        cmpi.b  #$20,d0
        bhi.s   Lq_co2
        tst.w   d2
        beq.s   Lq_co3                      ; leading blank
        bra.s   Lq_co4                      ; blank after the name: end
Lq_co2: move.b  d0,(a1)+
        addq.w  #1,d2
Lq_co3: dbra    d1,Lq_co1
Lq_co4: tst.w   d2
        beq.s   Lq_co9
        clr.b   (a1)
        move.l  #L_F850,(a7)                ; the .DEF name from the .RSC one
        move.l  #_rcs_dfi,-(a7)
        bsr.w   _r_to_xf
        addq.l  #4,a7
        move.w  #1,(a7)                     ; open_fi(1): the name is already there
        jsr     _open_fi.l
        tst.w   d0
        beq.s   Lq_co9
        jsr     _read_fi.l
        tst.w   d0
        beq.s   Lq_co8
        move.w  #1,(a7)
        jsr     _new_sta.l
        bsr.w   _rsc_tit
Lq_co8: jsr     _redo_tr.l
Lq_co9: unlk    a6
        rts

;------------------------------------------------------------------------------
; _get_fil  (''')
    return p.t


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    shutil.copy(os.path.join(DRI, 'gemdefs.inc'), out)
    for name, fn in (('gem', gem), ('desktop', desktop)):
        t = open(os.path.join(DRI, name + '.s'), encoding='latin1').read()
        open(os.path.join(out, name + '_q.s'), 'w', encoding='latin1').write(fn(t))
        sym = open(os.path.join(DRI, name + '.sym')).read()
        if name in BSS_EXTRA:        # the extra bss: the header of the symbol file has its size
            lines = sym.split('\n')
            for k, l in enumerate(lines):
                if l.startswith('hdr\t'):
                    f = l.split('\t'); f[4] = str(int(f[4]) + BSS_EXTRA[name]); lines[k] = '\t'.join(f)
            sym = '\n'.join(lines)
        open(os.path.join(out, name + '_q.sym'), 'w').write(sym)
    for name in EXAMPLES:
        t = open(os.path.join(DRI, name + '.s'), encoding='latin1').read()
        open(os.path.join(out, name + '_q.s'), 'w', encoding='latin1').write(example(name, t))
        shutil.copy(os.path.join(DRI, name + '.sym'), os.path.join(out, name + '_q.sym'))


if __name__ == '__main__':
    main()
