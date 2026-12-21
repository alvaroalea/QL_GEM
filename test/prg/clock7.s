; clock7.s - test program for the clock of QOS (phase 7): Tsetdate / Tsettime / Tgetdate / Tgettime
; and the answer for a wrong date. Writes A:\CLOCK7.OUT: date.w time.w badresult.l
        ifnd    BASE
BASE    equ     0
        endc
        org     BASE
__start:
        move.l  4(sp),a5                ; basepage
        move.l  $30(a5),a4
        move.l  (a4),a3                 ; qos_call
        move.w  #$5D99,-(sp)            ; Tsetdate(2026-12-25)
        move.w  #$2B,-(sp)
        jsr     (a3)
        addq.l  #4,sp
        move.w  #$528F,-(sp)            ; Tsettime(10:20:30)
        move.w  #$2D,-(sp)
        jsr     (a3)
        addq.l  #4,sp
        move.w  #$2A,-(sp)              ; Tgetdate
        jsr     (a3)
        addq.l  #2,sp
        move.w  d0,out
        move.w  #$2C,-(sp)              ; Tgettime
        jsr     (a3)
        addq.l  #2,sp
        move.w  d0,out+2
        move.w  #$5DAD,-(sp)            ; Tsetdate(month 13): must be an error
        move.w  #$2B,-(sp)
        jsr     (a3)
        addq.l  #4,sp
        move.l  d0,out+4
        clr.w   -(sp)                   ; Fcreate(name, 0)
        pea     fname(pc)
        move.w  #$3C,-(sp)
        jsr     (a3)
        addq.l  #8,sp
        tst.l   d0
        bmi.s   .end
        move.w  d0,d4
        pea     out(pc)                 ; Fwrite(h, 8, out)
        move.l  #8,-(sp)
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
fname:  dc.b    "A:\CLOCK7.OUT",0
        even
out:    dc.l    0,0
__end_data:
