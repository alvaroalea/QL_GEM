; execsz.s - test program (phase 7): as GEM_PRG it runs  SIZE68 A:\HELLO.APP  with Pexec(0): the
; DRI C library of SIZE68 opens, reads and prints through the console of QOS
        ifnd    BASE
BASE    equ     0
        endc
        org     BASE
__start:
        move.l  4(sp),a5                ; basepage
        move.l  $30(a5),a4
        move.l  (a4),a3                 ; qos_call
        move.l  #$1000,-(sp)            ; Mshrink(0, basepage, $1000): the rest is for the child
        move.l  a5,-(sp)
        clr.w   -(sp)
        move.w  #$4A,-(sp)
        jsr     (a3)
        lea     12(sp),sp
        clr.l   -(sp)                   ; Pexec(0, "A:\SIZE68.PRG", cmd, 0)
        pea     cmd(pc)
        pea     fname(pc)
        clr.w   -(sp)
        move.w  #$4B,-(sp)
        jsr     (a3)
        lea     16(sp),sp
        clr.w   -(sp)                   ; Pterm0
        jsr     (a3)
__data:
fname:  dc.b    "A:\SIZE68.PRG",0
cmd:    dc.b    13," A:\HELLO_APP",0    ; length, the text (the DRI library skips the first character)
        even
__end_data:
