; =============================================================================
; qboot.s - QDOS executable that starts the GEM system as a normal job
;
; From SuperBASIC:   EXEC_W flp1_qboot
;
; No hardware is touched, nothing is stopped, there is no trap/vector. The
; whole thing runs in user mode as a QDOS job:
;  1. save the display mode; mode 4; open a 512x256 console and clear it
;  2. MT_ALCHP a block for the image (+ its variables), copy the image and
;     relocate it with the table of tools/reloc.py (as the old loader did)
;  3. call the image (jsr) with a0 = console channel, d3 = key timeout,
;     a3 = SuperBASIC's D$ value (word length + text, or 0), a1/d1 = a free memory area (the top of the data space: HEAP_LEN bytes)
;     (-1 = wait for ever); it returns d0 = QDOS error / 0
;  4. free the block, close the console, restore the mode, MT_FRJOB (self)
; The screen is not saved: SuperBASIC's windows are redrawn by its MODE/CLS.
;
; Position independent. Assembled with -D IMG_BASE, IMG_LEN, IMG_SPAN,
; IMG_ENTRY (see tools/qbuild.py). With -D QTEST=1 it also records MT_FREE
; as the name of a file (flp1_fr<hex>) so that a leak shows as many files.
; =============================================================================

        include "qdos.inc"

FAST_RAM        equ     $40000          ; start of the expansion RAM

        ifnd    QTEST
QTEST           equ     0
        endif
        ifnd    HEAP_LEN
HEAP_LEN        equ     0               ; bytes of the data space given to the image
        endif
STACK_RES       equ     4096
        ifnd    KEY_TIMEOUT
KEY_TIMEOUT     equ     -1
        endif

        org     0

start:  bra.s   go
        dc.l    0
        dc.w    $4AFB
        dc.w    5
        dc.b    "qboot"
        even

go:     move.l  sp,-(sp)                ; (entry sp: the top of our data space)
        moveq   #MT_INF,d0
        trap    #1
        move.l  d1,d7                   ; d7 = our job id
        ; ---- 1. screen
        moveq   #MT_DMODE,d0
        moveq   #-1,d1
        moveq   #-1,d2
        trap    #1
        move.l  d1,d6                   ; d6 = mode, d5 = display
        move.l  d2,d5
        moveq   #MT_DMODE,d0
        moveq   #0,d1                   ; mode 4 (512x256)
        moveq   #-1,d2
        trap    #1
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #0,d3
        lea     conname(pc),a0
        trap    #2
        tst.l   d0
        bne     .restore
        move.l  a0,a4                   ; a4 = console channel
        moveq   #SD_CLEAR,d0
        moveq   #-1,d3
        trap    #3
        move.l  a4,a0
        moveq   #SD_DCUR,d0
        moveq   #-1,d3
        trap    #3
        ; ---- 2. image
        ; The code must run in the expansion RAM ($40000 up): the internal
        ; 128K is shared with the display and the CPU waits for it. QDOS hands
        ; out the lowest free block, so blocks that land below $40000 are kept
        ; (up to 8) until one lands above, and then given back.
        sub.l   a6,a6                   ; a6 = chain of the rejected blocks
        moveq   #8,d4
.try    moveq   #MT_ALCHP,d0
        move.l  #IMG_SPAN,d1
        moveq   #-1,d2
        trap    #1
        tst.l   d0
        bne.s   .nofast                 ; (no more memory: use what we have)
        cmp.l   #FAST_RAM,a0
        bhs.s   .got
        move.l  a6,(a0)                 ; rejected: chain it
        move.l  a0,a6
        subq.w  #1,d4
        bne.s   .try
        bra.s   .nofast
.got    move.l  a0,a5
.free   move.l  a6,d0                   ; give the rejected ones back
        beq.s   .freed
        move.l  a6,a0
        move.l  (a0),a6
        moveq   #MT_RECHP,d0
        trap    #1
        bra.s   .free
.freed  move.l  a5,d0
        bra.s   .have
.nofast move.l  a6,d0                   ; the last rejected one will do
        beq     .close
        move.l  d0,a5
        move.l  (a5),a6
        bra.s   .free
.have   move.l  a5,a0
        lea     image(pc),a1
        move.l  #IMG_LEN/4-1,d0
.cp     move.l  (a1)+,(a0)+
        dbra    d0,.cp
        move.l  #(IMG_SPAN-IMG_LEN)/4,d0 ; variables: cleared
        beq.s   .nz
        subq.l  #1,d0
.cz     clr.l   (a0)+
        dbra    d0,.cz
.nz     move.l  a5,d4
        sub.l   #IMG_BASE,d4            ; d4 = relocation distance
        move.l  a5,a0
        lea     reltab(pc),a1
        move.l  (a1)+,d0
        bra.s   .re
.rl     moveq   #0,d1
        move.w  (a1)+,d1
        bne.s   .rp
        add.l   #$FFFE,a0               ; long gap
        bra.s   .re
.rp     add.l   d1,a0
        add.l   d4,(a0)
.re     subq.l  #1,d0
        bpl.s   .rl
        ; ---- 3. run
        move.l  a5,a2
        add.l   #IMG_ENTRY-IMG_BASE,a2
        move.l  (sp),a1                 ; the heap: the top of our data space
        lea     -STACK_RES(a1),a1       ;   (below a stack) HEAP_LEN bytes
        sub.l   #HEAP_LEN,a1
        move.l  #HEAP_LEN,d1
        bsr     basic_d                 ; a3 = the value of the SuperBASIC variable D$ (or 0)
        move.l  a4,a0
        move.l  #KEY_TIMEOUT,d3
        jsr     (a2)
        ; ---- 4. leave
        move.l  a5,a0
        moveq   #MT_RECHP,d0
        trap    #1
.close  move.l  a4,a0
        moveq   #IO_CLOSE,d0
        trap    #2
.restore
        moveq   #MT_DMODE,d0
        move.l  d6,d1
        move.l  d5,d2
        trap    #1
        if      QTEST
        bsr     logfree
        endif
        moveq   #MT_FRJOB,d0
        move.l  d7,d1
        moveq   #0,d3
        trap    #1
.hang   bra.s   .hang                   ; (not reached)

; a3 = pointer to the value (word length + text) of the SuperBASIC string D$,
; or 0. Read from the SuperBASIC job (sysvar SV_BASIC $10 -> job; its name
; table, as QL_XCom/QL_Mac do); sQLux checked: EXEC prog;"text" does not
; deliver the text on the stack.
basic_d:
        movem.l d1-d3/a0-a2/a4-a6,-(sp)
        moveq   #MT_INF,d0
        trap    #1                      ; a0 = system variables
        move.l  $20(a0),d2              ; end of RAM
        cmp.l   #$20000,d2
        bls   .none
        cmp.l   #$1000000,d2
        bhi   .none
        move.l  $10(a0),d0              ; SuperBASIC's job
        cmp.l   #$20000,d0
        blo   .none
        cmp.l   d2,d0
        bhs   .none
        move.l  d0,a6
        lea     $68(a6),a6              ; its data area
        move.l  a6,a1
        add.l   $18(a6),a1              ; a1 = names table
        move.l  a6,a2
        add.l   $1C(a6),a2              ; a2 = its end
        move.l  a6,a4
        add.l   $20(a6),a4              ; a4 = name list
        move.l  a6,a5
        add.l   $28(a6),a5              ; a5 = values
        cmp.l   a2,a1
        bhi   .none
.l      cmp.l   a2,a1
        bhs   .none
        cmp.b   #1,1(a1)                ; a string
        bne.s   .n
        tst.l   4(a1)
        bmi.s   .n
        move.w  2(a1),d0
        lea     0(a4,d0.w),a0           ; the name: length byte + text
        cmp.b   #2,(a0)
        bne.s   .n
        move.b  1(a0),d0
        and.b   #$DF,d0
        cmp.b   #'D',d0
        bne.s   .n
        cmp.b   #'$',2(a0)
        bne.s   .n
        move.l  a5,a3
        add.l   4(a1),a3
        cmp.l   #$20000,a3
        blo   .none
        cmp.l   d2,a3
        bhs   .none
        bra.s   .x
.n      addq.l  #8,a1
        bra.s   .l
.none   sub.l   a3,a3
.x      movem.l (sp)+,d1-d3/a0-a2/a4-a6
        rts

        if      QTEST
; creates the (empty) file flp1_fr<MT_FREE in hex>; "already exists" is the
; expected result when nothing has leaked
logfree:
        moveq   #MT_FREE,d0
        trap    #1
        move.l  d1,d2
        lea     -24(sp),sp
        lea     2(sp),a1
        move.b  #'f',(a1)+
        move.b  #'l',(a1)+
        move.b  #'p',(a1)+
        move.b  #'1',(a1)+
        move.b  #'_',(a1)+
        move.b  #'f',(a1)+
        move.b  #'r',(a1)+
        moveq   #7,d0
.h      rol.l   #4,d2
        move.w  d2,d1
        and.w   #15,d1
        add.w   #'0',d1
        cmp.w   #'9',d1
        bls.s   .d
        addq.w  #7,d1
.d      move.b  d1,(a1)+
        dbra    d0,.h
        move.w  #15,(sp)
        move.l  sp,a0
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #2,d3
        trap    #2
        tst.l   d0
        bne.s   .x
        moveq   #IO_CLOSE,d0
        trap    #2
.x      lea     24(sp),sp
        rts
        endif

conname:
        dc.w    15
        dc.b    "con_512x256a0x0"
        even
        cnop    0,4
reltab: incbin  "qreloc.bin"
        cnop    0,4
image:  incbin  "qimage.bin"
