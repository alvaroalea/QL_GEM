; fonttest.s - GEMDOS program that takes the place of GEM.PRG in the test RAM
; disk: opens a VDI workstation, loads the fonts of ASSIGN.SYS (vst_load_fonts)
; and prints what the VDI says about them with the system font, in cells of
; the 80x25 text grid so qlemu's "expect" can read it. Position independent.
; build: vasmm68k_mot -Fbin -m68000 -o fonttest.bin fonttest.s  (+ header)

        rsset   0
d_contrl        rs.w    12
d_intin         rs.w    80
d_ptsin         rs.w    16
d_intout        rs.w    80
d_ptsout        rs.w    16
d_pblock        rs.l    5
d_handle        rs.w    1
d_buf           rs.b    40
d_name          rs.b    40
d_qtab          rs.l    1               ; QDOS: system table (basepage+$30)
d_SIZE          rs.b    0

; With QDOS defined (GEM on QDOS, GENonQDOS.md) the VDI is called through the table
; of the system (basepage+$30, +4) instead of trap #2
VDITRAP macro
        ifd     QDOS
        movea.l d_qtab(a4),a0           ; (a0 is not live after d1 = the parameter block)
        movea.l 4(a0),a0
        jsr     (a0)
        else
        trap    #2
        endc
        endm

; vdi opcode, nptsin, nintin (handle in contrl[6])
VDI     macro
        move.w  #\1,d_contrl(a4)
        move.w  #\2,d_contrl+2(a4)
        move.w  #\3,d_contrl+6(a4)
        move.w  d_handle(a4),d_contrl+12(a4)
        clr.w   d_contrl+10(a4)
        lea     d_pblock(a4),a0
        move.l  a0,d1
        move.w  #$73,d0
        VDITRAP
        endm

start:
        ifd     QDOS
        movea.l 4(sp),a0
        move.l  $30(a0),d0
        else
        moveq   #0,d0
        endc
        lea     stack_end(pc),sp
        lea     appdata(pc),a4
        move.l  d0,d_qtab(a4)
        ; parameter block
        lea     d_pblock(a4),a0
        lea     d_contrl(a4),a1
        move.l  a1,(a0)+
        lea     d_intin(a4),a1
        move.l  a1,(a0)+
        lea     d_ptsin(a4),a1
        move.l  a1,(a0)+
        lea     d_intout(a4),a1
        move.l  a1,(a0)+
        lea     d_ptsout(a4),a1
        move.l  a1,(a0)+
        ; v_opnwk
        clr.w   d_handle(a4)
        moveq   #9,d0
        lea     d_intin(a4),a0
.i      move.w  #1,(a0)+
        dbra    d0,.i
        move.w  #2,d_intin+18(a4)
        VDI     1,0,10
        move.w  d_contrl+12(a4),d_handle(a4)
        move.w  d_intout+20(a4),d4      ; faces at open
        lea     s_faces0(pc),a0
        moveq   #0,d5
        moveq   #1,d6
        bsr     say_num
        ; vst_load_fonts
        clr.w   d_intin(a4)
        VDI     119,0,1
        move.w  d_intout(a4),d4
        lea     s_loaded(pc),a0
        moveq   #2,d6
        bsr     say_num
        ; the faces: vqt_name(1..4)
        moveq   #1,d7
.nm     move.w  d7,d_intin(a4)
        VDI     130,0,1
        lea     d_name(a4),a1
        lea     d_intout+2(a4),a2
        moveq   #31,d0
.c      move.w  (a2)+,d1
        move.b  d1,(a1)+
        dbra    d0,.c
        clr.b   (a1)
        move.w  d_intout(a4),d4
        move.w  d7,d6
        addq.w  #2,d6                   ; rows 3..
        lea     s_face(pc),a0
        bsr     say_num
        lea     d_name(a4),a0           ; the name after it
        moveq   #14,d5
        move.w  d7,d6
        addq.w  #2,d6
        bsr     say
        addq.w  #1,d7
        cmp.w   #6,d7
        bne     .nm
        ; a sample of each face (row, face, point size, effects)
        lea     s_big(pc),a0
        moveq   #9,d6
        moveq   #10,d3
        moveq   #16,d2
        moveq   #0,d5
        bsr     sample
        lea     s_prop(pc),a0
        moveq   #11,d6
        moveq   #11,d3
        moveq   #8,d2
        moveq   #0,d5
        bsr     sample
        lea     s_bold(pc),a0
        moveq   #12,d6
        moveq   #1,d5
        bsr     sample
        lea     s_ital(pc),a0
        moveq   #13,d6
        moveq   #4,d5
        bsr     sample
        lea     s_ul(pc),a0
        moveq   #14,d6
        moveq   #8,d5
        bsr     sample
        lea     s_light(pc),a0
        moveq   #15,d6
        moveq   #2,d5
        bsr     sample
        ; GEMPORT's Helvetica, face 2: 10, 14, 18 and 36 points
        lea     s_sw10(pc),a0
        moveq   #16,d6
        moveq   #2,d3
        moveq   #10,d2
        moveq   #0,d5
        bsr     sample
        lea     s_sw14(pc),a0
        moveq   #17,d6
        moveq   #14,d2
        bsr     sample
        lea     s_sw18(pc),a0
        moveq   #19,d6
        moveq   #18,d2
        bsr     sample
        lea     s_sw36(pc),a0
        moveq   #21,d6
        moveq   #36,d2
        bsr     sample
        ; widths in face 11: vqt_width('i'), ('W'), extent("Hello")
        moveq   #11,d0
        bsr     font_sel3
        move.w  #'i',d_intin(a4)
        VDI     117,0,1
        move.w  d_ptsout(a4),d4
        lea     s_wi(pc),a0
        moveq   #3,d6
        moveq   #40,d5
        bsr     say_num
        moveq   #11,d0
        bsr     font_sel3
        move.w  #'W',d_intin(a4)
        VDI     117,0,1
        move.w  d_ptsout(a4),d4
        lea     s_wW(pc),a0
        moveq   #4,d6
        moveq   #40,d5
        bsr     say_num
        moveq   #11,d0
        bsr     font_sel3
        lea     d_intin(a4),a1
        moveq   #4,d0
        lea     s_hello(pc),a0
.h      moveq   #0,d1
        move.b  (a0)+,d1
        move.w  d1,(a1)+
        dbra    d0,.h
        VDI     116,0,5
        move.w  d_ptsout+4(a4),d4
        lea     s_ext(pc),a0
        moveq   #5,d6
        moveq   #40,d5
        bsr     say_num
        ; swiss 14 points: width of 'W' and extent of "Hello" (a proportional
        ; font with the characters made on the 8086)
        moveq   #2,d0
        move.w  d0,d_intin(a4)
        VDI     21,0,1
        move.w  #14,d_intin(a4)
        VDI     107,0,1
        lea     d_intin(a4),a1
        moveq   #4,d0
        lea     s_hello(pc),a0
.h2     moveq   #0,d1
        move.b  (a0)+,d1
        move.w  d1,(a1)+
        dbra    d0,.h2
        VDI     116,0,5
        move.w  d_ptsout+4(a4),d4
        lea     s_ext2(pc),a0
        moveq   #6,d6
        moveq   #40,d5
        bsr     say_num
        ; unload: face 10 does not exist any more (-> id 1)
        VDI     120,0,0
        move.w  #10,d_intin(a4)
        VDI     21,0,1
        move.w  d_intout(a4),d4
        lea     s_after(pc),a0
        moveq   #7,d6
        moveq   #40,d5
        bsr     say_num
        lea     s_done(pc),a0
        moveq   #8,d6
        moveq   #40,d5
        bsr     say
.halt   bra     .halt

; d0 = face: selects it at 8 points
font_sel3:
        move.w  d0,d_intin(a4)
        VDI     21,0,1
        move.w  #8,d_intin(a4)
        VDI     107,0,1
        rts

; string a0, row d6, face d3, size d2, effects d5: drawn at x = 0 with the
; top of the cells on the row
sample:
        movem.l d0-d7/a0-a3,-(sp)
        move.l  a0,a3
        move.w  d3,d_intin(a4)
        VDI     21,0,1
        move.w  d2,d_intin(a4)
        VDI     107,0,1
        mulu    #10,d6
        add.w   d_ptsout+2(a4),d6       ; + distance base line - top line
        move.w  d5,d_intin(a4)
        VDI     106,0,1
        moveq   #0,d0
        move.w  d6,d1
        move.l  a3,a0
        bsr     gtext
        movem.l (sp)+,d0-d7/a0-a3
        rts

; v_gtext: string a0 at x = d0, base line y = d1
gtext:
        movem.l d0-d7/a0-a2,-(sp)
        move.w  d0,d_ptsin(a4)
        move.w  d1,d_ptsin+2(a4)
        lea     d_intin(a4),a1
        moveq   #0,d2
.g      moveq   #0,d1
        move.b  (a0)+,d1
        beq     .e
        move.w  d1,(a1)+
        addq.w  #1,d2
        bra     .g
.e      move.w  d2,d_contrl+6(a4)
        move.w  #8,d_contrl(a4)
        move.w  #1,d_contrl+2(a4)
        move.w  d_handle(a4),d_contrl+12(a4)
        lea     d_pblock(a4),a0
        move.l  a0,d1
        move.w  #$73,d0
        VDITRAP
        movem.l (sp)+,d0-d7/a0-a2
        rts

; ----- text in the system font, effects off: row d6, column d5, string a0
say:
        movem.l d0-d7/a0-a2,-(sp)
        movem.l d5-d6/a0,-(sp)
        move.w  #1,d_intin(a4)
        VDI     21,0,1
        move.w  #9,d_intin(a4)
        VDI     107,0,1
        clr.w   d_intin(a4)
        VDI     106,0,1
        movem.l (sp)+,d5-d6/a0
        mulu    #6,d5
        mulu    #10,d6
        move.w  d5,d0
        move.w  d6,d1
        add.w   #7,d1
        bsr     gtext
        movem.l (sp)+,d0-d7/a0-a2
        rts

; "label" a0, then the number d4 in decimal at row d6, column d5
say_num:
        movem.l d0-d7/a0-a3,-(sp)
        lea     d_buf(a4),a1
.l      move.b  (a0)+,(a1)+
        bne     .l
        subq.l  #1,a1
        ext.l   d4
        tst.l   d4
        bpl     .p
        move.b  #'-',(a1)+
        neg.l   d4
.p      lea     d_buf+30(a4),a2
        clr.b   -(a2)
.d      divu    #10,d4
        swap    d4
        add.b   #'0',d4
        move.b  d4,-(a2)
        clr.w   d4
        swap    d4
        bne     .d
.c      move.b  (a2)+,(a1)+
        bne     .c
        lea     d_buf(a4),a0
        bsr     say
        movem.l (sp)+,d0-d7/a0-a3
        rts

s_faces0:       dc.b    "FACES0=",0
s_loaded:       dc.b    "LOADED=",0
s_face:         dc.b    "FACE ID=",0
s_big:          dc.b    "Big Font ABC",0
s_prop:         dc.b    "Proportional iiiWWW",0
s_bold:         dc.b    "Bold iiiWWW",0
s_ital:         dc.b    "Italic iiiWWW",0
s_ul:           dc.b    "Underline iiiWWW",0
s_light:        dc.b    "Light iiiWWW",0
s_wi:           dc.b    "WIDTH i=",0
s_wW:           dc.b    "WIDTH W=",0
s_sw10:         dc.b    "Helvetica 10 point Hamburgefons",0
s_sw14:         dc.b    "Helvetica 14 point Hamburgefons",0
s_sw18:         dc.b    "Helvetica 18 point Hamburg",0
s_sw36:         dc.b    "Helvetica 36pt",0
s_ext2:         dc.b    "EXTENT SWISS14=",0
s_hello:        dc.b    "Hello"
s_ext:          dc.b    "EXTENT=",0
s_after:        dc.b    "AFTER UNLOAD ID=",0
s_done:         dc.b    "DONE",0
        even
appdata:        dcb.b   d_SIZE,0
                dcb.b   2048,0
stack_end:
