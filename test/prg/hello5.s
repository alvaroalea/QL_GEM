; hello5.s - test program for Pexec (phase 5): a GEMDOS .PRG that uses the
; system table of its basepage (+$30) to call QOS. Writes A:\HELLO5.OUT ("hi")
; and ends with Pterm(7); 8 = bss not cleared, 9 = relocation wrong, 10 = no table
        ifnd    BASE
BASE    equ     0
        endc
        org     BASE
__start:
        move.l  4(sp),a5                ; basepage
        move.l  $30(a5),d0
        beq     .notab
        move.l  d0,a4
        move.l  (a4),a3                 ; qos_call
        move.l  $18(a5),a0              ; bss: cleared?
        tst.l   (a0)
        bne.s   .nobss
        move.l  chk(pc),d0              ; a relocated long: must be the
        lea     fname(pc),a0            ;   real address of the name
        cmp.l   a0,d0
        bne.s   .badrel
        move.l  #fname,d0               ; (absolute: relocated too)
        cmp.l   a0,d0
        bne.s   .badrel
        clr.w   -(sp)                   ; Fcreate(name, 0)
        move.l  d0,-(sp)
        move.w  #$3C,-(sp)
        jsr     (a3)
        addq.l  #8,sp
        tst.l   d0
        bmi.s   .end
        move.w  d0,d4
        pea     msg(pc)                 ; Fwrite(h, 2, msg)
        move.l  #2,-(sp)
        move.w  d4,-(sp)
        move.w  #$40,-(sp)
        jsr     (a3)
        lea     12(sp),sp
        move.w  d4,-(sp)                ; Fclose
        move.w  #$3E,-(sp)
        jsr     (a3)
        addq.l  #4,sp
.end    move.w  #7,-(sp)                ; Pterm(7)
        move.w  #$4C,-(sp)
        jsr     (a3)
        rts
.nobss  moveq   #8,d0
        bra.s   .ex
.badrel moveq   #9,d0
        bra.s   .ex
.notab  moveq   #10,d0
.ex     move.w  d0,-(sp)
        move.w  #$4C,-(sp)
        jsr     (a3)
        rts
fname:  dc.b    "A:\HELLO5.OUT",0
msg:    dc.b    "hi"
        even
chk:    dc.l    fname
__data:
__end_data:
