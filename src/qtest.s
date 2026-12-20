; =============================================================================
; qtest.s - test image for qboot (phase 2): paints a pattern on the screen
; (mode 4, $20000), waits for a key through QDOS and returns.
; Built at three addresses (tools/qbuild.py) to get the relocation table:
; the table of pointers below must be patched by the loader.
; In: a0 = console channel, d3 = key timeout (-1 = wait). Out: d0 = error/0.
; =============================================================================
        include "qdos.inc"

SCREEN          equ     $20000

        org     IMG_BASE

entry:  movem.l d1-d7/a0-a6,-(sp)
        move.l  a0,a4
        move.l  d3,d4
        lea     rows(pc),a3             ; (pc-relative: nothing to patch)
        move.l  #SCREEN,a1
        moveq   #0,d2
.row    move.w  d2,d0
        and.w   #3,d0
        lsl.w   #2,d0
        move.l  ptrs(pc,d0.w),a2        ; absolute pointer: relocated
        move.l  (a2),d1
        moveq   #31,d0
.fl     move.l  d1,(a1)+
        dbra    d0,.fl
        addq.w  #1,d2
        cmp.w   #256,d2
        blo.s   .row
.key    move.l  a4,a0
        move.l  d4,d3
        moveq   #IO_FBYTE,d0
        trap    #3
        cmp.l   #ERR_NC,d0              ; no key yet (timeout)
        beq.s   .out
        tst.l   d0
        bne.s   .out
        moveq   #0,d0                   ; got a key
.out    movem.l (sp)+,d1-d7/a0-a6
        rts

        cnop    0,4
ptrs:   dc.l    pat0,pat1,pat2,pat3
pat0:   dc.l    $00FF00FF
pat1:   dc.l    $FF00FF00
pat2:   dc.l    $AAAAAAAA
pat3:   dc.l    $55555555
rows:
        cnop    0,4
img_end:
