; pexec8.s - test program (phase 8): as GEM_PRG it launches A:\HELLO5.PRG 100 times with Pexec(0)
; (HELLO5 ends with Pterm(7) and writes A:\HELLO5.OUT). Writes A:\PEXEC8.OUT:
;   count of runs that returned 7 .l, free before .l, free after .l (Malloc(-1)), runs .l
        ifnd    BASE
BASE    equ     0
        endc
        org     BASE
RUNS    equ     100
__start:
        move.l  4(sp),a5                ; basepage
        move.l  $30(a5),a4
        move.l  (a4),a3                 ; qos_call
        move.l  #$1000,-(sp)            ; Mshrink(0, basepage, $1000): the rest is for the children
        move.l  a5,-(sp)
        clr.w   -(sp)
        move.w  #$4A,-(sp)
        jsr     (a3)
        lea     12(sp),sp
        move.l  #-1,-(sp)               ; Malloc(-1)
        move.w  #$48,-(sp)
        jsr     (a3)
        addq.l  #6,sp
        move.l  d0,out+4
        moveq   #0,d5                   ; d5 = ok count, d6 = runs
        moveq   #0,d6
.loop   clr.l   -(sp)                   ; Pexec(0, "A:\HELLO5.PRG", cmd, 0)
        pea     cmd(pc)
        pea     prg(pc)
        clr.w   -(sp)
        move.w  #$4B,-(sp)
        jsr     (a3)
        lea     16(sp),sp
        addq.l  #1,d6
        cmp.l   #7,d0
        bne.s   .nx
        addq.l  #1,d5
.nx     cmp.l   #RUNS,d6
        blo.s   .loop
        move.l  d5,out
        move.l  d6,out+12
        move.l  #-1,-(sp)               ; Malloc(-1)
        move.w  #$48,-(sp)
        jsr     (a3)
        addq.l  #6,sp
        move.l  d0,out+8
        clr.w   -(sp)                   ; Fcreate(name, 0)
        pea     fname(pc)
        move.w  #$3C,-(sp)
        jsr     (a3)
        addq.l  #8,sp
        tst.l   d0
        bmi.s   .end
        move.w  d0,d4
        pea     out(pc)                 ; Fwrite(h, 16, out)
        move.l  #16,-(sp)
        move.w  d4,-(sp)
        move.w  #$40,-(sp)
        jsr     (a3)
        lea     12(sp),sp
        move.w  d4,-(sp)                ; Fclose
        move.w  #$3E,-(sp)
        jsr     (a3)
        addq.l  #2,sp
.end    clr.w   -(sp)                   ; Pterm0
        jsr     (a3)
__data:
prg:    dc.b    "A:\HELLO5.PRG",0
fname:  dc.b    "A:\PEXEC8.OUT",0
cmd:    dc.b    0,0
        even
out:    dc.l    0,0,0,0
__end_data:
