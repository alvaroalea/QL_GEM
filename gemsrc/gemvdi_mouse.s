; =============================================================================
; gemvdi_mouse.s - mouse cursor, exchange vectors, input devices
;
; The BIOS interrupt calls vdi_mouse_move (d2 = dx, d3 = dy) for every
; QIMI step, vdi_buttons (d0 = bit 0 left, bit 1 right) and vdi_tick at
; 50 Hz. As on the Atari ST: motion -> user_mot (may change d0/d1) ->
; position -> user_cur (default: schedule a redraw for the next tick);
; button change -> user_but; every tick -> user_tim.
; =============================================================================

mouse_init:
        move.w  #(VXMAX+1)/2,gcurx
        move.w  #(VYMAX+1)/2,gcury
        move.w  #1,hide_cnt             ; hidden until v_show_c
        clr.b   m_drawn
        clr.b   draw_flag
        clr.w   mbut
        lea     m_rts(pc),a0
        move.l  a0,user_but
        move.l  a0,user_mot
        move.l  a0,user_tim
        lea     mov_cur(pc),a0
        move.l  a0,user_cur
        lea     arrow(pc),a0
        bra     set_form
m_rts:  rts

; ---- from the interrupt
vdi_mouse_move:
        move.w  gcurx,d0
        add.w   d2,d0
        move.w  gcury,d1
        add.w   d3,d1
        bsr     scrn_clip
        move.l  user_mot,a0
        jsr     (a0)
        bsr     scrn_clip
        move.w  d0,gcurx
        move.w  d1,gcury
        movem.w d0-d1,-(sp)
        move.l  user_cur,a0
        jsr     (a0)
        movem.w (sp)+,d0-d1
        bra     mov_cur                 ; (the GEMPORT AES sets user_cur
                                        ;  to an rts and moves the cursor
                                        ;  from its dispatcher, which does
                                        ;  not run during disk accesses)

mov_cur:
        move.w  d0,newx
        move.w  d1,newy
        st      draw_flag
        rts

vdi_buttons:
        cmp.w   mbut,d0
        beq     .x
        move.w  d0,mbut
        move.l  user_but,a0
        jmp     (a0)
.x      rts

vdi_tick:
        move.l  user_tim,a0
        jsr     (a0)
        tst.b   draw_flag
        beq     .x
        tst.w   hide_cnt
        bne     .x
        clr.b   draw_flag
        bsr     cur_undraw
        move.w  newx,d0
        move.w  newy,d1
        bra     cur_draw
.x      rts

scrn_clip:
        tst.w   d0
        bpl     .a
        moveq   #0,d0
.a      cmp.w   #VXMAX,d0
        ble     .b
        move.w  #VXMAX,d0
.b      tst.w   d1
        bpl     .c
        moveq   #0,d1
.c      cmp.w   #VYMAX,d1
        ble     .d
        move.w  #VYMAX,d1
.d      rts

; ---- show / hide
hide_c:
        addq.w  #1,hide_cnt
        cmp.w   #1,hide_cnt
        bne     .x
        bsr     cur_undraw
.x      rts

; d0 = 0: show whatever the count, else undo one hide
show_c:
        tst.w   hide_cnt
        beq     .x
        tst.w   d0
        bne     .dec
        clr.w   hide_cnt
        bra     .draw
.dec    subq.w  #1,hide_cnt
        bne     .x
.draw   clr.b   draw_flag
        movem.l d0-d1,-(sp)
        move.w  gcurx,d0
        move.w  gcury,d1
        bsr     cur_draw
        movem.l (sp)+,d0-d1
.x      rts

v_hide_c:
        bra     hide_c
v_show_c:
        move.w  (a2),d0
        bra     show_c

; ---- cursor at d0,d1: save what is under it, draw mask then data
; (screen word W: W ^= (W ^ colour) & mask)
cur_draw:
        movem.l d0-d7/a0-a5,-(sp)
        sub.w   m_hx,d0
        sub.w   m_hy,d1
        move.w  d1,a4                   ; y
        lea     sav_buf,a2
        moveq   #0,d7                   ; saved words
        move.w  d0,d6
        asr.w   #3,d6                   ; first group
        and.w   #7,d0
        move.w  d0,m_shift
        lea     m_form,a1               ; 16 mask words, 16 data words
        move.w  #15,-(sp)
.row    move.w  a4,d1
        cmp.w   #VYMAX,d1
        bhi     .nr
        lea     SCREEN,a0
        mulu    #SCRB,d1
        add.l   d1,a0
        move.w  m_shift,d0
        move.w  (a1),d3                 ; mask
        swap    d3
        clr.w   d3
        lsr.l   d0,d3
        move.w  32(a1),d4               ; data
        swap    d4
        clr.w   d4
        lsr.l   d0,d4
        move.w  d6,d2                   ; group
        move.w  #2,a5
.g      rol.l   #8,d3
        rol.l   #8,d4
        cmp.w   #VXMAX/8,d2
        bhi     .ng
        move.b  d3,d1
        or.b    d4,d1
        beq     .ng
        move.w  d2,d1
        add.w   d1,d1
        lea     0(a0,d1.w),a3
        move.w  (a3),d1
        move.l  a3,(a2)+
        move.w  d1,(a2)+
        addq.w  #1,d7
        move.b  d3,d0                   ; mask -> background colour
        lsl.w   #8,d0
        move.b  d3,d0
        move.w  m_bgw,d5
        eor.w   d1,d5
        and.w   d0,d5
        eor.w   d5,d1
        move.b  d4,d0                   ; data -> foreground colour
        lsl.w   #8,d0
        move.b  d4,d0
        move.w  m_fgw,d5
        eor.w   d1,d5
        and.w   d0,d5
        eor.w   d5,d1
        move.w  d1,(a3)
.ng     addq.w  #1,d2
        subq.w  #1,a5
        cmp.w   #0,a5
        bge     .g
.nr     addq.l  #2,a1
        addq.w  #1,a4
        subq.w  #1,(sp)
        bpl     .row
        addq.l  #2,sp
        move.w  d7,sav_n
        st      m_drawn
        movem.l (sp)+,d0-d7/a0-a5
        rts

cur_undraw:
        tst.b   m_drawn
        beq     .x
        movem.l d0-d1/a0-a1,-(sp)
        lea     sav_buf,a0
        move.w  sav_n,d0
        mulu    #6,d0
        add.w   d0,a0
        move.w  sav_n,d0
        bra     .e
.l      move.w  -(a0),d1
        move.l  -(a0),a1
        move.w  d1,(a1)
.e      dbra    d0,.l
        clr.b   m_drawn
        movem.l (sp)+,d0-d1/a0-a1
.x      rts

; ---- vsc_form: intin = hot x, hot y, planes, mask colour, data colour,
;      16 mask words, 16 data words
vsc_form:
        move.l  a2,a0
set_form:
        move.b  m_drawn,-(sp)
        bsr     cur_undraw
        move.w  (a0)+,m_hx
        move.w  (a0)+,m_hy
        addq.l  #2,a0
        lea     vpen,a1
        lea     penw(pc),a3
        move.w  (a0)+,d0
        and.w   #15,d0
        moveq   #0,d1
        move.b  0(a1,d0.w),d1
        add.w   d1,d1
        move.w  0(a3,d1.w),m_bgw
        move.w  (a0)+,d0
        and.w   #15,d0
        moveq   #0,d1
        move.b  0(a1,d0.w),d1
        add.w   d1,d1
        move.w  0(a3,d1.w),m_fgw
        lea     m_form,a1
        moveq   #32-1,d0
.c      move.w  (a0)+,(a1)+
        dbra    d0,.c
        tst.b   (sp)+
        beq     .x
        move.w  gcurx,d0
        move.w  gcury,d1
        bsr     cur_draw
.x      rts

arrow:  dc.w    0,0,1,0,1
        dc.w    $C000,$E000,$F000,$F800,$FC00,$FE00,$FF00,$FF80
        dc.w    $FFC0,$FE00,$EF00,$CF00,$8780,$0780,$0380,$0000
        dc.w    $0000,$4000,$6000,$7000,$7800,$7C00,$7E00,$7F00
        dc.w    $7C00,$6C00,$4600,$0600,$0300,$0300,$0000,$0000

; ---- exchange vectors: contrl[7..8] new, [9..10] old
vex_butv:
        lea     user_but,a0
        bra     vex
vex_motv:
        lea     user_mot,a0
        bra     vex
vex_curv:
        lea     user_cur,a0
        bra     vex
vex_timv:
        moveq   #20,d0                  ; ms per tick
        bsr     ret1
        lea     user_tim,a0
vex:    move.l  v_contrl,a1
        move.l  (a0),18(a1)
        move.l  14(a1),(a0)
        rts

vq_mouse:
        move.w  mbut,d0
        bsr     ret1
        move.l  v_ptsout,a0
        move.w  gcurx,(a0)+
        move.w  gcury,(a0)
        moveq   #1,d0
        bra     npts

; ---- input devices
; locator: sample = position now, request = wait for a button
v_locator:
        cmp.w   #2,W_INMODE(a6)
        beq     .out
.w      tst.w   mbut
        bne     .p
        bsr     q_idle                  ; (was: stop) pump events, wait a frame
        bra     .w
.p      moveq   #$20,d0                 ; terminator: left button
        btst    #1,mbut+1
        beq     .t
        moveq   #$21,d0
.t      bsr     ret1
.u      tst.w   mbut                    ; wait for the release
        beq     .out
        bsr     q_idle                  ; (was: stop) pump events, wait a frame
        bra     .u
.out    move.l  v_ptsout,a0
        move.w  gcurx,(a0)+
        move.w  gcury,(a0)
        moveq   #1,d0
        bra     npts

v_valuator:
        move.w  (a2),d0
        bra     ret1

; choice: a function key F1-F5 (scan $3B..) or a digit
v_choice:
        cmp.w   #2,W_INMODE+4(a6)
        bne     .req
        move.w  kb_head,d0
        cmp.w   kb_tail,d0
        beq     .x
        bsr     .key
        bra     ret1
.req    move.w  kb_head,d0
        cmp.w   kb_tail,d0
        bne     .k
        bsr     q_idle                  ; (was: stop) pump events, wait a frame
        bra     .req
.k      bsr     .key
        bra     ret1
.key    bsr     kb_get
        move.w  d0,d1
        lsr.w   #8,d1
        sub.w   #$3B-1,d1
        cmp.w   #10,d1
        bls     .f
        and.w   #$FF,d0
        sub.w   #'0',d0
        rts
.f      move.w  d1,d0
.x      rts

; string: intin[0] = maximum length (negative: 16 bit codes, scan code in
; the high byte); request mode waits and ends with RETURN (not returned),
; sample mode returns the keys waiting, RETURN included
v_string:
        move.w  #$FF,d5                 ; mask
        move.w  (a2),d7
        bpl     .p
        neg.w   d7
        moveq   #-1,d5
.p      move.l  v_intout,a4
        moveq   #0,d6
.l      cmp.w   d7,d6
        bhs     .x
        move.w  kb_head,d0
        cmp.w   kb_tail,d0
        bne     .k
        cmp.w   #2,W_INMODE+6(a6)
        beq     .x
        bsr     q_idle                  ; (was: stop) pump events, wait a frame
        bra     .l
.k      bsr     kb_get
        cmp.b   #13,d0
        bne     .s
        cmp.w   #2,W_INMODE+6(a6)
        bne     .x
.s      tst.b   d0                      ; a cursor key (no character, scan code in the high byte): the AES
        bne.s   .mk                     ; (gsx_char, 8 bit mode) wants the old control codes: left ^S, right ^D,
        tst.w   d5                      ; up ^E, down ^X; with the mask they would be lost
        bmi.s   .mk
        move.w  d0,d1
        lsr.w   #8,d1
        moveq   #$13,d2
        cmp.b   #$4B,d1
        beq.s   .ar
        moveq   #4,d2
        cmp.b   #$4D,d1
        beq.s   .ar
        moveq   #5,d2
        cmp.b   #$48,d1
        beq.s   .ar
        moveq   #$18,d2
        cmp.b   #$50,d1
        bne.s   .mk
.ar     move.w  d2,d0
.mk     and.w   d5,d0
        move.w  d0,(a4)+
        addq.w  #1,d6
        bra     .l
.x      move.w  d6,d0
        bra     nint
