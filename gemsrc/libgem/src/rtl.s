; rtl.s - the run time of libgem: the entry of a GEM program on QDOS (GENonQDOS.md),
; the calls to the GEMDOS, the AES and the VDI, and the helpers of c68.
;
; The programs run in the QDOS port: there are no traps, the calls go through the
; system table whose address is in the basepage at +$30: +0 GEMDOS (QOS), +4 VDI/AES.
; (The games of the QMac, gemsrc/qmgem, use this run time too.)
; The C is c68 with 16 bit int (qcc -Qint=16): arguments on the stack (an int 2
; bytes, a long or a pointer 4), the caller removes them, result in d0, d0-d2/a0-a1
; are free. The helpers of 32 bit arithmetic (X_lmul...) remove their own arguments.
; The program is one block (code, data and zeroed variables, see c68asm.py; the
; stack is its last bytes) with a relocation table (tools/mkgem.py).

start:
        move.l  4(sp),a0                ; the basepage (its command line is at +$80)
        move.l  $30(a0),q_tab
        move.l  a0,d4                   ; (QOS keeps d3-d7)
        lea     stack_top,sp
        ; give back the memory the program does not use: GEMDOS lends it all, and
        ; then the AES cannot Malloc for the file selector. Mshrink(0, basepage, size)
        move.l  24(a0),d0
        add.l   28(a0),d0
        sub.l   a0,d0
        move.l  d0,-(sp)
        move.l  a0,-(sp)
        clr.w   -(sp)
        move.w  #$4A,-(sp)
        bsr     gemdos_call
        lea     12(sp),sp
        move.l  d4,-(sp)                ; argv: the basepage (the command line is at +$80)
        clr.l   -(sp)                   ; argc
        jsr     _main
        clr.w   -(sp)                   ; Pterm(0)
        move.w  #$4C,-(sp)
        bsr     gemdos_call
.halt   bra     .halt

; the call of the GEMDOS: the function and its arguments are on the stack
gemdos_call:
        movea.l q_tab,a0
        movea.l (a0),a0
        jmp     (a0)

; WORD gem(pblock): the AES (d0 = $C8, d1 = the parameter block). The AES may
; change the registers.
_gem:
        movem.l d2-d7/a2-a6,-(sp)
        move.l  48(sp),d1
        move.w  #$C8,d0
        movea.l q_tab,a1
        movea.l 4(a1),a1
        jsr     (a1)
        movem.l (sp)+,d2-d7/a2-a6
        rts

; WORD gsx_trap(pblock): the VDI (d0 = $73, d1 = the parameter block)
_gsx_trap:
        movem.l d2-d7/a2-a6,-(sp)
        move.l  48(sp),d1
        move.w  #$73,d0
        movea.l q_tab,a1
        movea.l 4(a1),a1
        jsr     (a1)
        movem.l (sp)+,d2-d7/a2-a6
        rts

; ---- 32 bit multiplication: 4(sp) * 8(sp)
X_lmul:
X_ulmul:
        move.l  (sp)+,a0                ; return address
        move.l  (sp)+,d0
        move.l  (sp)+,d1
        move.l  d3,a1
        move.l  d0,d2
        swap    d2                      ; high word of a
        move.l  d1,d3
        swap    d3                      ; high word of b
        mulu    d1,d2                   ; ah * bl
        mulu    d0,d3                   ; bh * al
        add.w   d3,d2
        swap    d2
        clr.w   d2
        mulu    d1,d0                   ; al * bl
        add.l   d2,d0
        move.l  a1,d3
        jmp     (a0)
; *(long *)4(sp) *= 8(sp); d0 = result
X_aslmul:
        move.l  (sp)+,a0                ; return address
        move.l  (sp)+,a1                ; address
        move.l  (sp)+,d1                ; multiplier
        move.l  (a1),d0
        movem.l d1/a0/a1,-(sp)
        move.l  d1,-(sp)
        move.l  d0,-(sp)
        jsr     X_lmul
        movem.l (sp)+,d1/a0/a1
        move.l  d0,(a1)
        jmp     (a0)
; unsigned d0 / d1 -> d0 quotient, d1 remainder (d2, a1 destroyed)
udiv32:
        tst.l   d1
        beq.s   .zero
        move.l  d3,a1
        moveq   #0,d2
        moveq   #31,d3
.l      add.l   d0,d0
        addx.l  d2,d2
        cmp.l   d1,d2
        bcs.s   .n
        sub.l   d1,d2
        addq.l  #1,d0
.n      dbra    d3,.l
        move.l  d2,d1
        move.l  a1,d3
        rts
.zero   move.l  d0,d1
        moveq   #-1,d0
        rts
; 4(sp) / 8(sp) (the first argument pushed is the divisor)
X_uldiv:
        move.l  (sp)+,a0
        move.l  (sp)+,d0
        move.l  (sp)+,d1
        bsr     udiv32
        jmp     (a0)
X_ulrem:
        move.l  (sp)+,a0
        move.l  (sp)+,d0
        move.l  (sp)+,d1
        bsr     udiv32
        move.l  d1,d0
        jmp     (a0)
X_ldiv:
        move.l  (sp)+,a0
        move.l  (sp)+,d0
        move.l  (sp)+,d1
        clr.w   -(sp)
        tst.l   d0
        bpl.s   .a
        neg.l   d0
        eor.w   #1,(sp)
.a      tst.l   d1
        bpl.s   .b
        neg.l   d1
        eor.w   #1,(sp)
.b      bsr     udiv32
        tst.w   (sp)+
        beq.s   .c
        neg.l   d0
.c      jmp     (a0)
X_lrem:
        move.l  (sp)+,a0
        move.l  (sp)+,d0
        move.l  (sp)+,d1
        clr.w   -(sp)
        tst.l   d0
        bpl.s   .a
        neg.l   d0
        move.w  #1,(sp)
.a      tst.l   d1
        bpl.s   .b
        neg.l   d1
.b      bsr     udiv32
        move.l  d1,d0
        tst.w   (sp)+
        beq.s   .c
        neg.l   d0
.c      jmp     (a0)
; assignment forms: *(long *)4(sp) op= 8(sp); d0 = result
X_asldiv:
        lea     X_ldiv(pc),a1
        bra.s   asop
X_aslrem:
        lea     X_lrem(pc),a1
        bra.s   asop
X_asuldiv:
        lea     X_uldiv(pc),a1
        bra.s   asop
X_asulrem:
        lea     X_ulrem(pc),a1
asop:
        move.l  (sp)+,a0                ; return address
        move.l  (sp)+,d2                ; address of the variable
        move.l  (sp)+,d1                ; right operand
        movem.l a0/d2,-(sp)
        move.l  d1,-(sp)                ; divisor
        move.l  d2,a0
        move.l  (a0),-(sp)              ; dividend (on top)
        jsr     (a1)
        movem.l (sp)+,a0/d2
        move.l  d2,a1
        move.l  d0,(a1)
        jmp     (a0)

        even
q_tab:  dc.l    0                       ; the system table of the QDOS port
