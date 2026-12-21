; With QDOS defined (tools/mkgame.py --qdos) the programs run in the QDOS port
; (GENonQDOS.md): there are no traps, the calls go through the system table whose
; address is in the basepage at +$30: +0 GEMDOS (QOS), +4 VDI/AES.
GEMDOS_CALL     macro
        ifd     QDOS
        movea.l q_tab,a0
        movea.l (a0),a0
        jsr     (a0)
        else
        GEMDOS_CALL
        endc
        endm
AES_CALL        macro
        ifd     QDOS
        movea.l q_tab,a1
        movea.l 4(a1),a1
        jsr     (a1)
        else
        AES_CALL
        endc
        endm

; qm_rt.s - run time of the QMac games on GEM (c68 code, vasm syntax)
; C68 calling convention: arguments on the stack (4 bytes each), the caller
; removes them, result in d0, d0-d2/a0-a1 are free. The helpers of 32 bit
; arithmetic (X_lmul...) remove their two arguments themselves.
; The program is one block (code, data and zeroed variables, see c68asm.py;
; the stack is its last 8K) with a relocation table (tools/mkgame.py).

start:
        move.l  4(sp),a0                ; the basepage (its command line is at +$80)
        ifd     QDOS
        move.l  $30(a0),q_tab
        endc
        lea     stack_top,sp
        move.l  a0,-(sp)                ; argv: the basepage
        ; give back the memory the program does not use: GEMDOS lends it all, and
        ; then the AES cannot Malloc for the file selector (fsel_input would return
        ; without showing anything). Mshrink(0, basepage, bss end - basepage)
        move.l  24(a0),d0
        add.l   28(a0),d0
        sub.l   a0,d0
        move.l  d0,-(sp)
        move.l  a0,-(sp)
        clr.w   -(sp)
        move.w  #$4A,-(sp)
        GEMDOS_CALL
        lea     12(sp),sp
        clr.l   -(sp)                   ; argc
        jsr     _main
        move.w  d0,-(sp)                ; Pterm(d0)
        move.w  #$4C,-(sp)
        GEMDOS_CALL
.halt   bra     .halt

; long qg_aes(long pb) / qg_vdi(long pb): trap #2 (the AES may change registers)
_qg_aes:
        movem.l d2-d7/a2-a6,-(sp)
        move.l  48(sp),d1
        move.w  #$C8,d0
        AES_CALL
        movem.l (sp)+,d2-d7/a2-a6
        rts
_qg_vdi:
        movem.l d2-d7/a2-a6,-(sp)
        move.l  48(sp),d1
        move.w  #$73,d0
        AES_CALL
        movem.l (sp)+,d2-d7/a2-a6
        rts

; long qg_ticks(void): 50 Hz counter (BIOS function 12 of this system)
_qg_ticks:
        ifd     QDOS
        move.w  #$FF,-(sp)              ; (QOS function: the 50 Hz counter)
        GEMDOS_CALL
        addq.l  #2,sp
        rts
        else
        move.w  #12,-(sp)
        trap    #13
        addq.l  #2,sp
        rts
        endc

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

; ---- string functions
_memset:                                ; memset(p, c, n)
        move.l  4(sp),a0
        move.l  8(sp),d0
        move.l  12(sp),d1
        move.l  a0,a1
        subq.l  #1,d1
        bmi.s   .e
.l      move.b  d0,(a0)+
        subq.l  #1,d1
        bpl.s   .l
.e      move.l  a1,d0
        rts
_memcpy:                                ; memcpy(d, s, n)
        move.l  4(sp),a0
        move.l  8(sp),a1
        move.l  12(sp),d1
        move.l  a0,d0
        subq.l  #1,d1
        bmi.s   .e
.l      move.b  (a1)+,(a0)+
        subq.l  #1,d1
        bpl.s   .l
.e      rts
_strlen:
        move.l  4(sp),a0
        move.l  a0,a1
.l      tst.b   (a0)+
        bne.s   .l
        move.l  a0,d0
        sub.l   a1,d0
        subq.l  #1,d0
        rts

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

; ---- GEMDOS file calls (trap #1); all of them save what C expects kept
; long qg_fopen(char *name, int mode)
_qg_fopen:
        movem.l d2/a2,-(sp)
        move.l  16(sp),d0
        move.w  d0,-(sp)
        move.l  14(sp),-(sp)
        move.w  #$3D,-(sp)
        GEMDOS_CALL
        lea     8(sp),sp
        movem.l (sp)+,d2/a2
        rts
; long qg_fcreate(char *name, int attr)
_qg_fcreate:
        movem.l d2/a2,-(sp)
        move.l  16(sp),d0
        move.w  d0,-(sp)
        move.l  14(sp),-(sp)
        move.w  #$3C,-(sp)
        GEMDOS_CALL
        lea     8(sp),sp
        movem.l (sp)+,d2/a2
        rts
; long qg_fread(int h, long n, void *buf)
_qg_fread:
        movem.l d2/a2,-(sp)
        move.l  20(sp),-(sp)
        move.l  20(sp),-(sp)
        move.l  20(sp),d0
        move.w  d0,-(sp)
        move.w  #$3F,-(sp)
        GEMDOS_CALL
        lea     12(sp),sp
        movem.l (sp)+,d2/a2
        rts
; long qg_fwrite(int h, long n, void *buf)
_qg_fwrite:
        movem.l d2/a2,-(sp)
        move.l  20(sp),-(sp)
        move.l  20(sp),-(sp)
        move.l  20(sp),d0
        move.w  d0,-(sp)
        move.w  #$40,-(sp)
        GEMDOS_CALL
        lea     12(sp),sp
        movem.l (sp)+,d2/a2
        rts
; void qg_fclose(int h)
_qg_fclose:
        movem.l d2/a2,-(sp)
        move.l  12(sp),d0
        move.w  d0,-(sp)
        move.w  #$3E,-(sp)
        GEMDOS_CALL
        addq.l  #4,sp
        movem.l (sp)+,d2/a2
        rts
; long qg_fseek(long off, int h, int mode)
_qg_fseek:
        movem.l d2/a2,-(sp)
        move.l  20(sp),d0
        move.w  d0,-(sp)                ; mode
        move.l  18(sp),d0
        move.w  d0,-(sp)                ; handle
        move.l  16(sp),-(sp)            ; offset
        move.w  #$42,-(sp)
        GEMDOS_CALL
        lea     10(sp),sp
        movem.l (sp)+,d2/a2
        rts
; int qg_dgetdrv(void)
_qg_dgetdrv:
        movem.l d2/a2,-(sp)
        move.w  #$19,-(sp)
        GEMDOS_CALL
        addq.l  #2,sp
        movem.l (sp)+,d2/a2
        rts
; void qg_fsetdta(void *dta)
_qg_fsetdta:
        movem.l d2/a2,-(sp)
        move.l  12(sp),-(sp)
        move.w  #$1A,-(sp)
        GEMDOS_CALL
        addq.l  #6,sp
        movem.l (sp)+,d2/a2
        rts
; long qg_fsfirst(char *name, int attr)
_qg_fsfirst:
        movem.l d2/a2,-(sp)
        move.l  16(sp),d0
        move.w  d0,-(sp)
        move.l  14(sp),-(sp)
        move.w  #$4E,-(sp)
        GEMDOS_CALL
        lea     8(sp),sp
        movem.l (sp)+,d2/a2
        rts
; long qg_fsnext(void)
_qg_fsnext:
        movem.l d2/a2,-(sp)
        move.w  #$4F,-(sp)
        GEMDOS_CALL
        addq.l  #2,sp
        movem.l (sp)+,d2/a2
        rts
; void qg_dsetdrv(int d)
_qg_dsetdrv:
        movem.l d2/a2,-(sp)
        move.l  12(sp),d0
        move.w  d0,-(sp)
        move.w  #$0E,-(sp)
        GEMDOS_CALL
        addq.l  #4,sp
        movem.l (sp)+,d2/a2
        rts

        ifd     QDOS
q_tab:  dc.l    0
        endc
