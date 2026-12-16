; =============================================================================
; gemvdi_gdp.s - generalized drawing primitives (v_gdp 1-10) and contour fill
; Curves are polygons: points computed with a 1 degree sine table.
; =============================================================================

v_gdp:  bsr     mouse_off_if
        move.w  10(a1),d0
        subq.w  #1,d0
        cmp.w   #9,d0
        bhi     .x
        add.w   d0,d0
        lea     gdp_tab(pc),a0
        add.w   0(a0,d0.w),a0
        jsr     (a0)
.x      bra     mouse_on_if
gdp_tab:
        dc.w    g_bar-gdp_tab,g_arc-gdp_tab,g_pie-gdp_tab,g_circle-gdp_tab
        dc.w    g_ellipse-gdp_tab,g_earc-gdp_tab,g_epie-gdp_tab
        dc.w    g_rbox-gdp_tab,g_rfbox-gdp_tab,g_just-gdp_tab

; 1: bar, fill attributes, outline when the perimeter is on
g_bar:  move.w  W_FCOL(a6),d0
        bsr     set_draw
        bsr     set_fpat
        movem.w (a3),d0-d3
        bsr     fill_rect
        tst.w   W_FPERIM(a6)
        beq     .x
        move.w  #$FFFF,lpat
        lea     v_pts,a0
        movem.w (a3),d0-d3
        move.w  d0,(a0)+
        move.w  d1,(a0)+
        move.w  d2,(a0)+
        move.w  d1,(a0)+
        move.w  d2,(a0)+
        move.w  d3,(a0)+
        move.w  d0,(a0)+
        move.w  d3,(a0)+
        move.w  d0,(a0)+
        move.w  d1,(a0)+
        lea     v_pts,a0
        moveq   #5,d2
        bsr     polyline
.x      rts

; centre (ptsin 0,1), radii -> d0 d1 d2 d3; angles intin 0,1 -> d4 d5
arc_par:
        movem.w (a3),d0-d1
        move.w  12(a3),d2               ; circle: ptsin[6]
        move.w  d2,d3
        moveq   #0,d4
        move.w  #3600,d5
        rts
earc_par:
        movem.w (a3),d0-d3
        moveq   #0,d4
        move.w  #3600,d5
        rts
angles: movem.w (a2),d4-d5
        rts

g_arc:  bsr     arc_par
        bsr     angles
        bra     curve_line
g_pie:  bsr     arc_par
        bsr     angles
        bra     curve_pie
g_circle:
        movem.w (a3),d0-d1
        move.w  8(a3),d2                ; ptsin[4]
        move.w  d2,d3
        moveq   #0,d4
        move.w  #3600,d5
        bra     curve_fill
g_ellipse:
        bsr     earc_par
        bra     curve_fill
g_earc: bsr     earc_par
        bsr     angles
        bra     curve_line
g_epie: bsr     earc_par
        bsr     angles
        bra     curve_pie

; outline of an arc with the line attributes
curve_line:
        lea     v_pts,a0
        bsr     gen_arc
        move.l  a0,d2
        sub.l   #v_pts,d2
        lsr.w   #2,d2
        move.w  W_LCOL(a6),d0
        bsr     set_draw
        bsr     set_lstyle
        lea     v_pts,a0
        bra     polyline
; filled closed curve
curve_fill:
        lea     v_pts,a0
        bsr     gen_arc
        bra     fill_pts
; pie: centre + arc
curve_pie:
        lea     v_pts,a0
        move.w  d0,(a0)+
        move.w  d1,(a0)+
        bsr     gen_arc
fill_pts:
        move.l  a0,d2
        sub.l   #v_pts,d2
        lsr.w   #2,d2
        lea     v_pts,a0
        bra     fill_poly

; points of the arc centre d0,d1 radii d2,d3 from angle d4 to d5 (tenths
; of degree, counter clockwise from 3 o'clock) -> (a0)+
gen_arc:
        movem.l d0-d7/a1,-(sp)
        cmp.w   d4,d5
        bge     .o
        add.w   #3600,d5
.o      sub.w   d4,d5                   ; sweep
        move.w  d2,d6                   ; segments: (rx + ry) / 2 per circle,
        add.w   d3,d6                   ; 8 .. 64
        lsr.w   #1,d6
        cmp.w   #8,d6
        bge     .s1
        moveq   #8,d6
.s1     cmp.w   #64,d6
        ble     .s2
        moveq   #64,d6
.s2     mulu    d5,d6
        divu    #3600,d6
        cmp.w   #2,d6
        bge     .s3
        moveq   #2,d6
.s3     moveq   #0,d7                   ; i = 0 .. n
.l      move.w  d5,d1                   ; angle = beg + sweep * i / n
        mulu    d7,d1
        divu    d6,d1
        add.w   d4,d1
        and.l   #$FFFF,d1
        divu    #10,d1                  ; degrees
        move.w  d1,a1
        add.w   #90,d1
        bsr     sin_deg                 ; x = cx + rx cos
        muls    d2,d1
        add.l   d1,d1
        swap    d1
        add.w   2(sp),d1
        move.w  d1,(a0)+
        move.w  a1,d1                   ; y = cy - ry sin
        bsr     sin_deg
        muls    d3,d1
        add.l   d1,d1
        swap    d1
        neg.w   d1
        add.w   6(sp),d1
        move.w  d1,(a0)+
        addq.w  #1,d7
        cmp.w   d6,d7
        bls     .l
        movem.l (sp)+,d0-d7/a1
        rts

; d1 = degrees (any) -> d1 = 32767 sin
sin_deg:
        movem.l d0/a0,-(sp)
        ext.l   d1
        divs    #360,d1
        swap    d1
        tst.w   d1
        bpl     .p
        add.w   #360,d1
.p      moveq   #0,d0                   ; sign
        cmp.w   #180,d1
        blt     .h
        sub.w   #180,d1
        moveq   #1,d0
.h      cmp.w   #90,d1
        ble     .q
        neg.w   d1
        add.w   #180,d1
.q      add.w   d1,d1
        lea     sintab(pc),a0
        move.w  0(a0,d1.w),d1
        ext.l   d1
        tst.w   d0
        beq     .x
        neg.l   d1
.x      movem.l (sp)+,d0/a0
        rts

; rounded box (ptsin x1 y1 x2 y2) -> v_pts, d2 = points
rbox_pts:
        movem.w (a3),d0-d3
        cmp.w   d0,d2
        bge     .a
        exg     d0,d2
.a      cmp.w   d1,d3
        bge     .b
        exg     d1,d3
.b      move.w  d2,d6                   ; radius: min(8, w/2, h/2)
        sub.w   d0,d6
        lsr.w   #1,d6
        move.w  d3,d7
        sub.w   d1,d7
        lsr.w   #1,d7
        cmp.w   d6,d7
        bge     .c
        move.w  d7,d6
.c      cmp.w   #8,d6
        ble     .d
        moveq   #8,d6
.d      movem.w d0-d3,-(sp)
        lea     v_pts,a0
        move.w  6(sp),d0                ; top right: x2 - r, y1 + r, 0..90
        sub.w   d6,d0
        move.w  2(sp),d1
        add.w   d6,d1
        moveq   #0,d4
        move.w  #900,d5
        bsr     .corner
        move.w  (sp),d0                 ; top left
        add.w   d6,d0
        move.w  #900,d4
        move.w  #1800,d5
        bsr     .corner
        move.w  4(sp),d1                ; bottom left
        sub.w   d6,d1
        move.w  #1800,d4
        move.w  #2700,d5
        bsr     .corner
        move.w  6(sp),d0                ; bottom right
        sub.w   d6,d0
        move.w  #2700,d4
        move.w  #3600,d5
        bsr     .corner
        move.l  v_pts,(a0)+             ; closed
        addq.l  #8,sp
        move.l  a0,d2
        sub.l   #v_pts,d2
        lsr.w   #2,d2
        rts
.corner move.w  d6,d2
        move.w  d6,d3
        bra     gen_arc

g_rbox: bsr     rbox_pts
        move.w  d2,-(sp)
        move.w  W_LCOL(a6),d0
        bsr     set_draw
        bsr     set_lstyle
        move.w  (sp)+,d2
        lea     v_pts,a0
        bra     polyline
g_rfbox:
        bsr     rbox_pts
        subq.w  #1,d2
        lea     v_pts,a0
        bra     fill_poly

; 10: justified text: ptsin 0,1 position; intin 2.. the characters
g_just: movem.w (a3),d0-d1
        lea     4(a2),a4
        move.w  6(a1),d7
        subq.w  #2,d7
        bra     text_draw

sintab: dc.w    0,572,1144,1715,2286,2856,3425,3993,4560,5126
        dc.w    5690,6252,6813,7371,7927,8481,9032,9580,10126,10668
        dc.w    11207,11743,12275,12803,13328,13848,14364,14876,15383,15886
        dc.w    16383,16876,17364,17846,18323,18794,19260,19720,20173,20621
        dc.w    21062,21497,21925,22347,22762,23170,23571,23964,24351,24730
        dc.w    25101,25465,25821,26169,26509,26841,27165,27481,27788,28087
        dc.w    28377,28659,28932,29196,29451,29697,29934,30162,30381,30591
        dc.w    30791,30982,31163,31335,31498,31650,31794,31927,32051,32165
        dc.w    32269,32364,32448,32523,32587,32642,32687,32722,32747,32762
        dc.w    32767

; =============================================================================
; v_contourfill: ptsin = seed, intin[0] = colour of the border (< 0: fill
; the area that has the colour of the seed). Scan line seed fill, with a
; bitmap of the pixels already done (the pattern may leave holes).
; =============================================================================
v_contourfill:
        bsr     mouse_off_if
        movem.l d0-d7/a0-a5,-(sp)
        tst.l   ff_done_p               ; (not with little RAM)
        beq     .x
        move.w  W_FCOL(a6),d0
        bsr     set_draw
        bsr     set_fpat
        move.l  ff_done_p,a0            ; clear the bitmap
        move.w  #(VXMAX+1)*(VYMAX+1)/32-1,d0
.c      clr.l   (a0)+
        dbra    d0,.c
        movem.w (a3),d0-d1
        bsr     ff_clipped
        bne     .x
        move.w  (a2),d3
        bmi     .same
        lea     vpen,a0
        and.w   #15,d3
        move.b  0(a0,d3.w),d3
        and.w   #3,d3
        move.w  d3,ff_pen
        clr.b   ff_mode                 ; stop at pen ff_pen
        bra     .go
.same   bsr     get_pen
        move.w  d2,ff_pen
        st      ff_mode                 ; fill while pen = ff_pen
.go     move.l  ff_stack_p,a5
        move.w  d0,(a5)+
        move.w  d1,(a5)+
.pop    cmp.l   ff_stack_p,a5
        bls     .x
        move.w  -(a5),d1
        move.w  -(a5),d0
        bsr     ff_in
        beq     .pop
        move.w  d0,d4                   ; left end
.lft    subq.w  #1,d0
        bsr     ff_in
        beq     .le
        move.w  d0,d4
        bra     .lft
.le     move.w  d4,d0
        move.w  d4,d5                   ; right end
.rgt    addq.w  #1,d0
        bsr     ff_in
        beq     .re
        move.w  d0,d5
        bra     .rgt
.re     move.w  d4,d0                   ; mark done
.mk     bsr     ff_mark
        addq.w  #1,d0
        cmp.w   d5,d0
        ble     .mk
        move.l  patp,a0                 ; draw
        move.w  d1,d2
        and.w   #15,d2
        add.w   d2,d2
        move.w  0(a0,d2.w),d3
        move.w  d4,d0
        move.w  d1,d2
        move.w  d5,d1
        bsr     hspan
        move.w  d2,d1
        subq.w  #1,d1                   ; seeds in the lines above and below
        bsr     .seeds
        addq.w  #2,d1
        bsr     .seeds
        bra     .pop
.x      movem.l (sp)+,d0-d7/a0-a5
        bra     mouse_on_if
; one seed per run of inside pixels in line d1, x = d4..d5
.seeds  move.w  d4,d0
        moveq   #0,d6                   ; in a run
.sl     bsr     ff_in
        beq     .so
        tst.w   d6
        bne     .sn
        moveq   #1,d6
        move.l  ff_stack_end_p,d7
        subq.l  #4,d7
        cmp.l   d7,a5
        bhs     .sn
        move.w  d0,(a5)+
        move.w  d1,(a5)+
        bra     .sn
.so     moveq   #0,d6
.sn     addq.w  #1,d0
        cmp.w   d5,d0
        ble     .sl
        rts

; Z clear if d0,d1 is outside the clipping rectangle
ff_clipped:
        cmp.w   clx1,d0
        blt     .o
        cmp.w   clx2,d0
        bgt     .o
        cmp.w   cly1,d1
        blt     .o
        cmp.w   cly2,d1
        bgt     .o
        moveq   #0,d7
        rts
.o      moveq   #1,d7
        rts

; Z clear if d0,d1 is to be filled
ff_in:  movem.l d0-d3/a0,-(sp)
        bsr     ff_clipped
        bne     .no
        bsr     ff_bit
        btst    d3,0(a0,d2.l)
        bne     .no
        bsr     get_pen
        cmp.w   ff_pen,d2
        seq     d2
        tst.b   ff_mode
        bne     .t
        not.b   d2
.t      tst.b   d2
        movem.l (sp)+,d0-d3/a0
        rts
.no     moveq   #0,d0
        movem.l (sp)+,d0-d3/a0
        rts
; done bitmap: byte d2.l at a0, bit d3
ff_bit: move.l  ff_done_p,a0
        moveq   #0,d2
        move.w  d1,d2
        lsl.l   #6,d2                   ; 64 bytes per line
        move.w  d0,d3
        lsr.w   #3,d3
        add.w   d3,d2
        move.w  d0,d3
        not.w   d3
        and.w   #7,d3
        rts
ff_mark:
        movem.l d2-d3/a0,-(sp)
        bsr     ff_bit
        bset    d3,0(a0,d2.l)
        movem.l (sp)+,d2-d3/a0
        rts
