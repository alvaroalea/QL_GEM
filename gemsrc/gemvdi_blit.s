; =============================================================================
; gemvdi_blit.s - raster operations: vro_cpyfm, vrt_cpyfm, vr_trnfm
;
; A form is described by (F_ADDR, F_STRIDE bytes per line, F_W, F_H,
; F_PL planes, F_STEP bytes between 8 pixel groups, F_INV $FF for the
; screen, whose bits are the complement of the pens).
; Device format with 2 planes = the screen layout: per 8 pixels one byte of
; plane 0 and one of plane 1. With 1 plane: plain bitmap (= standard).
; Every line is first gathered into rowbuf, aligned to the destination,
; so overlapping copies on the screen are right as long as the lines are
; done in the right order.
; =============================================================================

F_ADDR          equ     0
F_STRIDE        equ     4
F_W             equ     6
F_H             equ     8
F_PL            equ     10
F_STEP          equ     12
F_INV           equ     14
F_SIZE          equ     16

; a0 = MFDB -> form at (a1)
get_form:
        movem.l d0-d1,-(sp)
        move.l  (a0),d0
        bne     .mem
        move.l  #SCREEN,F_ADDR(a1)
        move.w  #SCRB,F_STRIDE(a1)
        move.w  #VXMAX+1,F_W(a1)
        move.w  #VYMAX+1,F_H(a1)
        move.w  #2,F_PL(a1)
        move.w  #2,F_STEP(a1)
        move.w  #$FF,F_INV(a1)
        bra     .x
.mem    move.l  d0,F_ADDR(a1)
        move.w  4(a0),F_W(a1)
        move.w  6(a0),F_H(a1)
        move.w  8(a0),d0                ; words per plane line
        add.w   d0,d0
        move.w  12(a0),d1               ; planes: 1, or 2 (the screen has
        cmp.w   #2,d1                   ; 2; more would land on the next
        bls     .pl                     ; group of 8 pixels)
        moveq   #2,d1
.pl     move.w  d1,F_PL(a1)
        clr.w   F_INV(a1)
        cmp.w   #1,d1
        bne     .dev
        move.w  d0,F_STRIDE(a1)
        move.w  #1,F_STEP(a1)
        bra     .x
.dev    add.w   d0,d0
        move.w  d0,F_STRIDE(a1)
        move.w  #2,F_STEP(a1)
.x      movem.l (sp)+,d0-d1
        rts

; ---- common set up: forms from contrl[7..10], rectangles from ptsin,
; clipped. -> bsx bsy bdx bdy bw bh, Z set when nothing to do
blt_setup:
        move.l  v_contrl,a1
        move.l  14(a1),a0
        lea     fsrc,a1
        bsr     get_form
        move.l  v_contrl,a1
        move.l  18(a1),a0
        lea     fdst,a1
        bsr     get_form
        move.l  v_ptsin,a0
        movem.w (a0),d0-d7              ; src x1 y1 x2 y2, dst x1 y1 x2 y2
        cmp.w   d0,d2
        bge     .a
        exg     d0,d2
.a      cmp.w   d1,d3
        bge     .b
        exg     d1,d3
.b      cmp.w   d4,d6                   ; destination: top left corner
        bge     .c
        move.w  d6,d4
.c      cmp.w   d5,d7
        bge     .d
        move.w  d7,d5
.d      sub.w   d0,d2
        addq.w  #1,d2                   ; width
        sub.w   d1,d3
        addq.w  #1,d3                   ; height
        ; d0 sx d1 sy d4 dx d5 dy d2 w d3 h
        ; source bounds
        moveq   #0,d6
        move.w  #0,d7
        lea     fsrc,a0
        bsr     .clip_src
        ; destination bounds: clip rectangle on the screen, else the form
        lea     fdst,a0
        cmp.l   #SCREEN,F_ADDR(a0)
        bne     .df
        movem.w clx1,d6-d7
        move.w  clx2,a2
        move.w  cly2,a3
        bra     .dc
.df     moveq   #0,d6
        moveq   #0,d7
        move.w  F_W(a0),a2
        subq.w  #1,a2
        move.w  F_H(a0),a3
        subq.w  #1,a3
.dc     exg     d0,d4                   ; same clip with the roles swapped
        exg     d1,d5
        bsr     .clip_gen
        exg     d0,d4
        exg     d1,d5
        movem.w d0-d5,bsx               ; bsx bsy bw bh bdx bdy
        tst.w   d2
        ble     .none
        tst.w   d3
        ble     .none
        moveq   #1,d0                   ; Z clear
        rts
.none   moveq   #0,d0
        rts
.clip_src
        moveq   #0,d6
        moveq   #0,d7
        move.w  F_W(a0),a2
        subq.w  #1,a2
        move.w  F_H(a0),a3
        subq.w  #1,a3
; clip rectangle (d0,d1) size d2,d3 to d6..a2, d7..a3, moving (d4,d5) along
.clip_gen
        move.w  d6,a4
        sub.w   d0,d6                   ; left: d6 - x > 0 -> cut
        ble     .l
        add.w   d6,d0
        add.w   d6,d4
        sub.w   d6,d2
.l      move.w  a4,d6
        move.w  d7,a4
        sub.w   d1,d7                   ; top
        ble     .t
        add.w   d7,d1
        add.w   d7,d5
        sub.w   d7,d3
.t      move.w  a4,d7
        move.w  a2,a4                   ; right: x + w - 1 > xmax -> cut
        move.w  d0,a5
        add.w   d2,a5
        subq.w  #1,a5
        sub.w   a2,a5                   ; excess
        cmp.w   #0,a5
        ble     .r
        sub.w   a5,d2
.r      move.w  d1,a5                   ; bottom
        add.w   d3,a5
        subq.w  #1,a5
        sub.w   a3,a5
        cmp.w   #0,a5
        ble     .bo
        sub.w   a5,d3
.bo     rts

; =============================================================================
; vro_cpyfm: intin[0] = logic operation
; =============================================================================
vro_cpyfm:
        bsr     blt_setup
        beq     .x
        move.l  v_intin,a2
        move.w  (a2),d0
        and.w   #15,d0
        move.w  d0,bop
        lea     ops(pc),a0
        add.w   d0,d0
        add.w   0(a0,d0.w),a0
        move.l  a0,bopr
        clr.b   bmono
        bsr     blit
.x      rts

; vrt_cpyfm: monochrome source, intin[0] = writing mode, intin[1..2] =
; colours of the 1 and 0 bits
vrt_cpyfm:
        bsr     blt_setup
        beq     .x
        cmp.w   #1,fsrc+F_PL
        bne     .x
        move.l  v_intin,a2
        move.w  (a2),d0
        subq.w  #1,d0
        and.w   #3,d0
        move.w  d0,bop
        lea     vpen,a0
        move.w  2(a2),d0
        and.w   #15,d0
        move.b  0(a0,d0.w),bfg
        move.w  4(a2),d0
        and.w   #15,d0
        move.b  0(a0,d0.w),bbg
        st      bmono
        bsr     blit
.x      rts

; ---- the copy: bsx bsy bw bh bdx bdy, fsrc fdst, bmono (vrt) / bopr (vro)
; Line by line: the source line (a2) is gathered into rowbuf aligned to the destination
; (once for a 1 plane source), and put on each plane of the destination line (a3).
; The groups in the middle of a line (all 8 bits are changed) go through short loops chosen
; once per line and plane; only the two edge groups use the masks.
blit:   movem.l d0-d7/a0-a6,-(sp)
        ; line order: bottom up when the destination is lower in the same form
        moveq   #1,d7                   ; line step
        move.w  bsy,d0
        move.w  bdy,d1
        move.l  fsrc+F_ADDR,d2
        cmp.l   fdst+F_ADDR,d2
        bne     .fwd
        cmp.w   d0,d1
        ble     .fwd
        moveq   #-1,d7
        add.w   bh,d0
        subq.w  #1,d0
        add.w   bh,d1
        subq.w  #1,d1
.fwd    move.w  d0,bcsy
        move.w  d1,bcdy
        ; groups of the destination line and edge masks
        move.w  bdx,d0
        move.w  d0,d1
        add.w   bw,d1
        subq.w  #1,d1
        move.w  d0,d2
        and.w   #7,d2
        move.w  #$FF,d3
        lsr.w   d2,d3
        move.b  d3,blm
        move.w  d1,d2
        and.w   #7,d2
        addq.w  #1,d2
        move.w  #$FF00,d3
        lsr.w   d2,d3
        move.b  d3,brm
        lsr.w   #3,d0
        lsr.w   #3,d1
        sub.w   d0,d1
        move.w  d1,bng                  ; groups - 1
        move.w  bdx,d0                  ; source bit of the first group bit
        and.w   #7,d0
        neg.w   d0
        add.w   bsx,d0
        move.w  d0,bsb
        ; line addresses, steps between lines, offset of the first group
        lea     fsrc,a0
        lea     fdst,a1
        move.w  F_STRIDE(a0),d0
        ext.l   d0
        move.w  F_STRIDE(a1),d1
        ext.l   d1
        tst.w   d7
        bpl     .pos
        neg.l   d0
        neg.l   d1
.pos    move.l  d0,bssz
        move.l  d1,bdsz
        move.w  bcsy,d0
        mulu    F_STRIDE(a0),d0
        add.l   F_ADDR(a0),d0
        move.l  d0,a2                   ; source line
        move.w  bcdy,d0
        mulu    F_STRIDE(a1),d0
        add.l   F_ADDR(a1),d0
        move.l  d0,a3                   ; destination line
        move.w  bsb,d0
        asr.w   #3,d0
        muls    F_STEP(a0),d0
        move.l  d0,bsoff
        move.w  bdx,d0
        lsr.w   #3,d0
        mulu    F_STEP(a1),d0
        move.l  d0,bdoff
        move.w  bh,bcnt
.line   clr.w   bpl                     ; plane
.plane  tst.w   bpl
        beq     .g
        cmp.w   #1,fsrc+F_PL            ; a 1 plane source is the same for every plane
        bls     .ng
.g      bsr     gath
.ng     bsr     put
        addq.w  #1,bpl
        move.w  bpl,d0
        cmp.w   fdst+F_PL,d0
        blo     .plane
        add.l   bssz,a2
        add.l   bdsz,a3
        subq.w  #1,bcnt
        bne     .line
        movem.l (sp)+,d0-d7/a0-a6
        rts

; source line a2, plane bpl (or the last plane of the source) -> rowbuf
gath:   lea     fsrc,a1
        move.w  F_PL(a1),d0
        subq.w  #1,d0
        move.w  bpl,d4
        cmp.w   d0,d4
        bls     .p
        move.w  d0,d4
.p      move.l  a2,a0
        add.w   d4,a0
        add.l   bsoff,a0
        move.w  F_STEP(a1),d4
        move.b  F_INV+1(a1),d3
        move.w  bsb,d1
        and.w   #7,d1                   ; shift
        lea     rowbuf,a1
        move.w  bng,d2
        tst.w   d1
        bne     .sh
.c      move.b  (a0),d0                 ; aligned: a plain copy
        eor.b   d3,d0
        move.b  d0,(a1)+
        add.w   d4,a0
        dbra    d2,.c
        rts
.sh     move.b  (a0),d5
        add.w   d4,a0
.l      move.b  d5,d0
        lsl.w   #8,d0
        move.b  (a0),d0
        move.b  d0,d5
        add.w   d4,a0
        lsl.w   d1,d0
        lsr.w   #8,d0
        eor.b   d3,d0
        move.b  d0,(a1)+
        dbra    d2,.l
        rts

; rowbuf -> destination line a3, plane bpl (the first group in a0, d4 = step, d3 = invert)
put:    lea     fdst,a4
        move.l  a3,a0
        add.w   bpl,a0
        add.l   bdoff,a0
        move.w  F_STEP(a4),d4
        move.b  F_INV+1(a4),d3
        lea     rowbuf,a1
        move.w  bng,d7
        tst.b   bmono
        bne     .mono
        ; ---- vro_cpyfm: S op D
        move.l  bopr,a5
        move.b  blm,d6
        tst.w   d7
        bne     .v1
        and.b   brm,d6
        bra     vone
.v1     bsr     vone                    ; the first group
        subq.w  #2,d7
        bmi     .vl
        cmp.w   #3,bop
        bne     .vg
.vc     move.b  (a1)+,d0                ; S only: a copy
        eor.b   d3,d0
        move.b  d0,(a0)
        add.w   d4,a0
        dbra    d7,.vc
        bra     .vl
.vg     moveq   #-1,d6
.vg1    bsr     vone
        dbra    d7,.vg1
.vl     move.b  brm,d6
        bra     vone

        ; ---- vrt_cpyfm: the 1 bits of the source in the colour F, the 0 bits in B (this plane: d1, d2)
.mono   moveq   #0,d1
        move.w  bpl,d0
        btst    d0,bfg
        beq     .f0
        moveq   #-1,d1
.f0     moveq   #0,d2
        btst    d0,bbg
        beq     .b0
        moveq   #-1,d2
.b0     move.w  d1,a4                   ; a4 = F (a word), d2 = B
        move.b  blm,d6
        tst.w   d7
        bne     .m1
        and.b   brm,d6
        bra     mone
.m1     bsr     mone                    ; the first group
        subq.w  #2,d7                   ; the groups in the middle - 1
        bmi     .ml
        move.w  a4,d1
        move.w  bop,d0
        beq     .krep
        cmp.w   #1,d0
        beq     .ktr
        moveq   #-1,d6                  ; xor, reverse transparent: the general one
.mg     bsr     mone
        dbra    d7,.mg
        bra     .ml
.krep   cmp.b   d1,d2                   ; replace: F = B is a constant, else S or ~S
        bne     .rcopy
        move.b  d3,d0                   ; (the stored bits are the complement on the screen)
        tst.b   d1
        beq     .fill0
        not.b   d0
.fill0  lea     1(a1,d7.w),a1
.fill   move.b  d0,(a0)
        add.w   d4,a0
        dbra    d7,.fill
        bra     .ml
.rcopy  move.b  d3,d5
        tst.b   d1
        bne     .rc
        not.b   d5
.rc     move.b  (a1)+,d0
        eor.b   d5,d0
        move.b  d0,(a0)
        add.w   d4,a0
        dbra    d7,.rc
        bra     .ml
.ktr    move.b  d1,d0                   ; transparent: F set -> D | S, else D & ~S (the other way round on the screen)
        eor.b   d3,d0
        beq     .tand
.tor    move.b  (a1)+,d0
        or.b    d0,(a0)
        add.w   d4,a0
        dbra    d7,.tor
        bra     .ml
.tand   move.b  (a1)+,d0
        not.b   d0
        and.b   d0,(a0)
        add.w   d4,a0
        dbra    d7,.tand
.ml     move.b  brm,d6
        bra     mone

; one group of the monochrome copy: d6 = mask, a4 = F, d2 = B
mone:   move.b  (a1)+,d0                ; S
        move.b  (a0),d1
        eor.b   d3,d1                   ; D
        move.w  bop,d5
        beq     .rep
        subq.w  #2,d5
        bmi     .tr
        beq     .xor
        not.b   d0                      ; reverse transparent
.tr     move.w  a4,d5                   ; R = D & ~S | S & F
        and.b   d0,d5
        not.b   d0
        and.b   d1,d0
        or.b    d5,d0
        bra     .m
.xor    eor.b   d1,d0
        bra     .m
.rep    move.w  a4,d5                   ; R = S & F | ~S & B
        and.b   d0,d5
        not.b   d0
        and.b   d2,d0
        or.b    d5,d0
.m      and.b   d6,d0
        not.b   d6
        and.b   d6,d1
        not.b   d6
        or.b    d1,d0
        eor.b   d3,d0
        move.b  d0,(a0)
        add.w   d4,a0
        rts

vone:   move.b  (a1)+,d0                ; S
        move.b  (a0),d1
        eor.b   d3,d1                   ; D
        move.b  d1,d2
        jsr     (a5)                    ; d0 = op(S, D)
        and.b   d6,d0
        not.b   d6
        and.b   d6,d2
        not.b   d6
        or.b    d2,d0
        eor.b   d3,d0
        move.b  d0,(a0)
        add.w   d4,a0
        rts

; logic operations: d0 = S, d1 = D -> d0
ops:    dc.w    op0-ops,op1-ops,op2-ops,op3-ops,op4-ops,op5-ops,op6-ops
        dc.w    op7-ops,op8-ops,op9-ops,op10-ops,op11-ops,op12-ops
        dc.w    op13-ops,op14-ops,op15-ops
op0:    moveq   #0,d0
        rts
op1:    and.b   d1,d0
        rts
op2:    move.b  d1,d5
        not.b   d5
        and.b   d5,d0
        rts
op3:    rts
op4:    not.b   d0
        and.b   d1,d0
        rts
op5:    move.b  d1,d0
        rts
op6:    eor.b   d1,d0
        rts
op7:    or.b    d1,d0
        rts
op8:    or.b    d1,d0
        not.b   d0
        rts
op9:    eor.b   d1,d0
        not.b   d0
        rts
op10:   move.b  d1,d0
        not.b   d0
        rts
op11:   move.b  d1,d5
        not.b   d5
        or.b    d5,d0
        rts
op12:   not.b   d0
        rts
op13:   not.b   d0
        or.b    d1,d0
        rts
op14:   and.b   d1,d0
        not.b   d0
        rts
op15:   moveq   #-1,d0
        rts

; =============================================================================
; vr_trnfm: standard <-> device format (contrl[7..8] source, [9..10] dest.)
; =============================================================================
vr_trnfm:
        movem.l d0-d7/a0-a5,-(sp)
        move.l  14(a1),a4               ; source MFDB
        move.l  18(a1),a5               ; destination MFDB
        move.w  8(a4),d6                ; words per plane line
        move.w  6(a4),d7                ; lines
        mulu    d6,d7                   ; words per plane
        move.w  12(a4),d5               ; planes
        moveq   #1,d0
        sub.w   10(a4),d0               ; new format flag
        move.w  d0,10(a5)
        move.l  (a4),a0
        move.l  (a5),a1
        cmp.w   #1,d5
        bne     .two
        cmp.l   a0,a1                   ; one plane: the same layout
        beq     .x
        bra     .ce
.cl     move.w  (a0)+,(a1)+
.ce     subq.l  #1,d7
        bpl     .cl
        bra     .x
.two    cmp.w   #2,d5
        bne     .x
        move.l  d7,d0                   ; bytes = words * 4
        lsl.l   #2,d0
        cmp.l   a0,a1
        bne     .go
        cmp.l   trn_max,d0              ; in place: through a buffer
        bhi     .x
        move.l  trn_p,a2
        move.l  d7,d1
        add.l   d1,d1
        bra     .ce2
.cl2    move.w  (a0)+,(a2)+
.ce2    subq.l  #1,d1
        bpl     .cl2
        move.l  trn_p,a0
.go     move.l  d7,d1
        add.l   d1,d1                   ; plane 1 offset in bytes
        tst.w   10(a5)
        beq     .todev
        ; device -> standard: words i: bytes p0 p1 p0 p1 -> plane words
        move.l  a1,a2
        add.l   d1,a2
        bra     .se
.sl     move.b  (a0)+,(a1)+
        move.b  (a0)+,(a2)+
        move.b  (a0)+,(a1)+
        move.b  (a0)+,(a2)+
.se     subq.l  #1,d7
        bpl     .sl
        bra     .x
.todev  move.l  a0,a2                   ; standard -> device
        add.l   d1,a2
        bra     .de
.dl     move.b  (a0)+,(a1)+
        move.b  (a2)+,(a1)+
        move.b  (a0)+,(a1)+
        move.b  (a2)+,(a1)+
.de     subq.l  #1,d7
        bpl     .dl
.x      movem.l (sp)+,d0-d7/a0-a5
        rts
