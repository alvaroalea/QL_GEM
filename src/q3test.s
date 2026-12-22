; =============================================================================
; q3test.s - phase 3 test program: the VDI draws a synthetic desktop and the
; platform layer feeds it: mouse (cursor), keys, clock, tick. Status lines
; in a window; the same text is written to flp1_q3log when it ends (ESC key
; or Q3_SECS seconds). Entry as qboot calls it: a0 = console, d3 ignored.
; =============================================================================
        ifnd    Q3_SECS
Q3_SECS         equ     60
        endif

q3_main:
        movem.l d1-d7/a0-a6,-(sp)
        bsr     plat_init               ; a0 = console channel
        lea     trnbuf,a0
        move.l  a0,trn_p
        move.l  #TRN_MAX,trn_max
        bsr     font_init
        lea     t_contrl,a0             ; the parameter block of every call
        lea     t_pb,a1
        move.l  a0,(a1)+
        lea     t_intin,a0
        move.l  a0,(a1)+
        lea     t_ptsin,a0
        move.l  a0,(a1)+
        lea     t_intout,a0
        move.l  a0,(a1)+
        lea     t_ptsout,a0
        move.l  a0,(a1)+
        ; ---- v_opnwk (clears the screen, starts the mouse form)
        lea     t_intin,a0
        moveq   #10-1,d0
.o      move.w  #1,(a0)+
        dbra    d0,.o
        move.w  #2,-2(a0)               ; raster coordinates
        moveq   #1,d0
        moveq   #0,d1
        moveq   #10,d2
        moveq   #0,d3
        bsr     vdi
        ; ---- desktop: grey pattern
        moveq   #23,d0                  ; vsf_interior = pattern
        move.w  #2,d4
        bsr     vdi_i1
        moveq   #24,d0                  ; vsf_style
        moveq   #4,d4
        bsr     vdi_i1
        moveq   #25,d0                  ; vsf_color
        moveq   #3,d4
        bsr     vdi_i1
        moveq   #0,d4
        moveq   #0,d5
        move.w  #511,d6
        move.w  #255,d7
        bsr     vbar
        ; menu bar and window: solid white with a black frame
        moveq   #23,d0
        moveq   #1,d4
        bsr     vdi_i1
        moveq   #25,d0
        moveq   #0,d4
        bsr     vdi_i1
        moveq   #0,d4
        moveq   #0,d5
        move.w  #511,d6
        moveq   #15,d7
        bsr     vbar
        moveq   #60,d4
        moveq   #40,d5
        move.w  #450,d6
        move.w  #190,d7
        bsr     vbar
        moveq   #17,d0                  ; vsl_color = black
        moveq   #1,d4
        bsr     vdi_i1
        moveq   #0,d4
        moveq   #16,d5
        move.w  #511,d6
        moveq   #16,d7
        bsr     vline
        moveq   #60,d4
        moveq   #40,d5
        move.w  #450,d6
        moveq   #40,d7
        bsr     vline
        moveq   #60,d4
        move.w  #190,d5
        move.w  #450,d6
        move.w  #190,d7
        bsr     vline
        moveq   #60,d4
        moveq   #40,d5
        moveq   #60,d6
        move.w  #190,d7
        bsr     vline
        move.w  #450,d4
        moveq   #40,d5
        move.w  #450,d6
        move.w  #190,d7
        bsr     vline
        moveq   #22,d0                  ; vst_color = black
        moveq   #1,d4
        bsr     vdi_i1
        lea     s_menu(pc),a0
        moveq   #8,d4
        moveq   #12,d5
        bsr     gtext
        lea     s_title(pc),a0
        moveq   #70,d4
        moveq   #54,d5
        bsr     gtext
        moveq   #0,d0                   ; v_show_c (reset)
        bsr     show_cursor
        ; ---- main loop
        clr.w   q_nkeys
        clr.w   q_lastkey
        clr.b   q_lastsh
        clr.b   q3_done
.loop   bsr     q_idle
.keys   move.w  kb_head,d0
        cmp.w   kb_tail,d0
        beq.s   .nokey
        bsr     kb_get
        move.w  d0,q_lastkey
        tst.w   q_nkeys
        bne.s   .nf
        move.w  d0,q_firstkey
.nf     move.b  q_kbsh,q_lastsh
        addq.w  #1,q_nkeys
        cmp.b   #27,d0
        bne.s   .keys
        st      q3_done
        bra.s   .keys
.nokey  bsr     build_report
        lea     rbuf,a0                 ; (the TICKS line changes every
        lea     rbuf_old,a1             ;  frame: not compared)
        move.w  #3*RLINE/4-1,d0
.cmp    cmpm.l  (a0)+,(a1)+
        dbne    d0,.cmp
        beq.s   .same
        lea     rbuf,a0                 ; changed: redraw the status lines
        lea     rbuf_old,a1
        move.w  #RBUF_LEN/4-1,d0
.sv     move.l  (a0)+,(a1)+
        dbra    d0,.sv
        bsr     draw_report
.same   tst.b   q3_done
        bne.s   .end
        cmp.l   #Q3_SECS*50,q_tick
        blo     .loop
.end
        bsr     write_log
        bsr     plat_exit
        moveq   #0,d0
        movem.l (sp)+,d1-d7/a0-a6
        rts

; ---- VDI helpers
; d0 = opcode, d1 = #ptsin, d2 = #intin, d3 = sub-opcode
vdi:    lea     t_contrl,a0
        move.w  d0,(a0)
        move.w  d1,2(a0)
        move.w  d2,6(a0)
        move.w  d3,10(a0)
        move.w  #1,12(a0)
        lea     t_pb,a0
        move.l  a0,d1
        bra     gsx_vdi
; d0 = opcode with one intin = d4
vdi_i1: move.w  d4,t_intin
        moveq   #0,d1
        moveq   #1,d2
        moveq   #0,d3
        bra     vdi
; bar (d4,d5)-(d6,d7)
vbar:   lea     t_ptsin,a0
        move.w  d4,(a0)+
        move.w  d5,(a0)+
        move.w  d6,(a0)+
        move.w  d7,(a0)
        moveq   #11,d0
        moveq   #2,d1
        moveq   #0,d2
        moveq   #1,d3
        bra     vdi
; polyline (d4,d5)-(d6,d7)
vline:  lea     t_ptsin,a0
        move.w  d4,(a0)+
        move.w  d5,(a0)+
        move.w  d6,(a0)+
        move.w  d7,(a0)
        moveq   #6,d0
        moveq   #2,d1
        moveq   #0,d2
        moveq   #0,d3
        bra     vdi
; text a0 (asciiz) at (d4,d5)
gtext:  lea     t_intin,a1
        moveq   #0,d2
.c      moveq   #0,d0
        move.b  (a0)+,d0
        beq.s   .e
        move.w  d0,(a1)+
        addq.w  #1,d2
        bra.s   .c
.e      move.w  d4,t_ptsin
        move.w  d5,t_ptsin+2
        moveq   #8,d0
        moveq   #1,d1
        moveq   #0,d3
        bra     vdi
show_cursor:                            ; d0 = 0: v_show_c(reset)
        move.w  d0,t_intin
        moveq   #122,d0
        moveq   #0,d1
        moveq   #1,d2
        moveq   #0,d3
        bra     vdi
hide_cursor:
        moveq   #123,d0
        moveq   #0,d1
        moveq   #0,d2
        moveq   #0,d3
        bra     vdi

; ---- the report: 4 lines of text (zero terminated, RLINE bytes each)
RLINE           equ     64
RBUF_LEN        equ     4*RLINE

build_report:
        lea     rbuf,a0
        move.w  #RBUF_LEN/4-1,d0
.z      clr.l   (a0)+
        dbra    d0,.z
        lea     rbuf,a0                 ; line 1: mouse
        lea     s_mouse(pc),a1
        bsr     cat
        move.b  q_mouse,d0
        lea     s_mn(pc),a1             ; names, 6 bytes each
        and.w   #7,d0
        mulu    #6,d0
        add.w   d0,a1
        bsr     cat
        lea     s_x(pc),a1
        bsr     cat
        move.w  gcurx,d0
        bsr     catdec
        lea     s_y(pc),a1
        bsr     cat
        move.w  gcury,d0
        bsr     catdec
        lea     s_b(pc),a1
        bsr     cat
        move.w  q_btn,d0
        bsr     catdec
        lea     s_clk(pc),a1
        bsr     cat
        move.w  q_nclick,d0
        bsr     catdec
        lea     rbuf+RLINE,a0           ; line 2: keys
        lea     s_key(pc),a1
        bsr     cat
        move.w  q_lastkey,d0
        bsr     cathex4
        lea     s_first(pc),a1
        bsr     cat
        move.w  q_firstkey,d0
        bsr     cathex4
        lea     s_sh(pc),a1
        bsr     cat
        moveq   #0,d0
        move.b  q_lastsh,d0
        bsr     catdec
        lea     s_nk(pc),a1
        bsr     cat
        move.w  q_nkeys,d0
        bsr     catdec
        lea     rbuf+2*RLINE,a0         ; line 3: date and time
        lea     s_date(pc),a1
        bsr     cat
        bsr     plat_clock
        move.l  d0,d7
        swap    d0
        move.w  d0,d1
        lsr.w   #8,d1
        lsr.w   #1,d1
        moveq   #0,d0
        move.w  d1,d0
        add.w   #1980,d0
        bsr     catdec
        move.b  #'-',(a0)+
        move.l  d7,d0
        swap    d0
        lsr.w   #5,d0
        and.w   #15,d0
        bsr     catdec2
        move.b  #'-',(a0)+
        move.l  d7,d0
        swap    d0
        and.w   #31,d0
        bsr     catdec2
        move.b  #' ',(a0)+
        move.w  d7,d0
        lsr.w   #8,d0
        lsr.w   #3,d0
        bsr     catdec2
        move.b  #':',(a0)+
        move.w  d7,d0
        lsr.w   #5,d0
        and.w   #63,d0
        bsr     catdec2
        move.b  #':',(a0)+
        move.w  d7,d0
        and.w   #31,d0
        add.w   d0,d0
        bsr     catdec2
        lea     rbuf+3*RLINE,a0         ; line 4: ticks
        lea     s_tk(pc),a1
        bsr     cat
        move.l  q_tick,d0
        bsr     catdec
        lea     s_dr(pc),a1
        bsr     cat
        move.w  q_ndraw,d0
        bsr     catdec
        rts

cat:    move.b  (a1)+,d1                ; append asciiz a1 at a0
        beq.s   .x
        move.b  d1,(a0)+
        bra.s   cat
.x      rts

catdec2:                                ; two digits
        and.l   #$FFFF,d0
        divu    #10,d0
        add.b   #'0',d0
        move.b  d0,(a0)+
        swap    d0
        add.b   #'0',d0
        move.b  d0,(a0)+
        rts
catdec: ext.l   d0                      ; signed word/long -> decimal
        tst.l   d0
        bpl.s   .p
        move.b  #'-',(a0)+
        neg.l   d0
.p      lea     -12(sp),sp
        move.l  sp,a2
        moveq   #0,d2
.d      move.l  d0,d1                   ; (d0 / 10 by udiv32)
        move.l  d0,d0
        move.l  #10,d1
        bsr     udiv32
        add.b   #'0',d1
        move.b  d1,(a2)+
        addq.w  #1,d2
        tst.l   d0
        bne.s   .d
.r      move.b  -(a2),(a0)+
        subq.w  #1,d2
        bne.s   .r
        lea     12(sp),sp
        rts
cathex4:
        moveq   #3,d2
.h      rol.w   #4,d0
        move.w  d0,d1
        and.w   #15,d1
        add.b   #'0',d1
        cmp.b   #'9',d1
        bls.s   .o
        addq.b  #7,d1
.o      move.b  d1,(a0)+
        dbra    d2,.h
        rts

draw_report:
        addq.w  #1,q_ndraw
        bsr     hide_cursor
        moveq   #25,d0                  ; clear the status area (white)
        moveq   #0,d4
        bsr     vdi_i1
        moveq   #70,d4
        moveq   #62,d5
        move.w  #440,d6
        move.w  #185,d7
        bsr     vbar
        moveq   #22,d0
        moveq   #1,d4
        bsr     vdi_i1
        lea     rbuf,a0
        moveq   #78,d5
        moveq   #3,d3
.l      movem.l d3/d5/a0,-(sp)
        moveq   #70,d4
        bsr     gtext
        movem.l (sp)+,d3/d5/a0
        lea     RLINE(a0),a0
        add.w   #16,d5
        dbra    d3,.l
        moveq   #0,d0
        bra     show_cursor

write_log:
        ifd NOLOG
        rts
        endif
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #2,d3                   ; new
        lea     s_logname(pc),a0
        trap    #2
        tst.l   d0
        bne.s   .x
        move.l  a0,a4
        lea     rbuf,a5
        moveq   #3,d6
.w      move.l  a5,a1
        moveq   #0,d2
.n      tst.b   (a1)+
        bne.s   .n
        move.l  a1,d2
        sub.l   a5,d2                   ; length + NUL
        move.b  #10,-1(a1)              ; NUL -> newline
        move.l  a4,a0
        move.l  a5,a1
        moveq   #IO_SSTRG,d0
        moveq   #-1,d3
        trap    #3
        lea     RLINE(a5),a5
        dbra    d6,.w
        move.l  a4,a0
        moveq   #IO_CLOSE,d0
        trap    #2
.x      rts

s_menu: dc.b    "Desk   File   View   Options",0
s_title:
        dc.b    "GEM on QDOS - platform test (ESC: quit)",0
s_mouse:        dc.b    "MOUSE=",0
s_mn:   dc.b    "NONE",0,0,"QIMSI",0,"QIMI",0,0,"KEYS",0,0,"THOR",0,0,"ICE",0,0,0
s_x:    dc.b    " X=",0
s_y:    dc.b    " Y=",0
s_b:    dc.b    " BTN=",0
s_clk:  dc.b    " CLK=",0
s_key:  dc.b    "KEY=",0
s_first:        dc.b    " FIRST=",0
s_sh:   dc.b    " SH=",0
s_nk:   dc.b    " NKEYS=",0
s_date: dc.b    "DATE=",0
s_tk:   dc.b    "TICKS=",0
s_dr:   dc.b    " DRAWS=",0
        even
s_logname:
        dc.w    10
        dc.b    "flp1_q3log"
        even
