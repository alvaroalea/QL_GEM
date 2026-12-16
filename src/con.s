; =============================================================================
; con.s - console output: 80x25 characters on the QL mode 4 screen
;
; Cell 6x10 pixels (font 9 rows from the QL ROM + 1 blank), 480x250 used.
; Mode 4 memory: each word = 8 pixels, even byte green, odd byte red.
; White = green+red. MOVEP reaches the green (or red) bytes of two
; consecutive words at once, which is what a 6 pixel cell needs.
;
; Control codes (ADM-3A + VT52 subset, what most CP/M software can use):
;   07 BEL  08 BS/left  09 TAB  0A LF  0B up  0C right  0D CR  1A clear
;   1E home  ESC = r c / ESC Y r c (row/col + 32)  ESC A B C D (up down
;   right left)  ESC H home  ESC E / ESC * clear  ESC J clear to end of
;   screen  ESC K / ESC T clear to end of line  ESC L insert line
;   ESC M delete line  ESC p / ESC q reverse video on / off
; =============================================================================

COLS            equ     80
ROWS            equ     25
CELLH           equ     10
LINEB           equ     128             ; bytes per pixel line
ROWB            equ     LINEB*CELLH     ; bytes per text row (1280)

con_init:
        move.b  #0,MC_STAT              ; mode 4, screen 0, display on
        clr.w   cur_x
        clr.w   cur_y
        clr.w   esc_state
        clr.b   inverse
        clr.b   cur_vis
        bra     cls

; ---- BIOS 2: console status
f_const:
        moveq   #0,d0
        move.w  kb_head,d1
        cmp.w   kb_tail,d1
        beq.s   .x
        moveq   #-1,d0
        and.l   #$FF,d0
.x      rts

; ---- BIOS 3: console input (waits; dirty disk buffers are written while idle)
f_conin:
        bsr     flush_all
        bsr     cursor_on
.wait   move.w  kb_head,d1
        cmp.w   kb_tail,d1
        bne.s   .got
        stop    #$2000                  ; sleep until the next interrupt
        bra.s   .wait
.got    bsr     cursor_off
        bsr     kb_get
        and.l   #$FF,d0
        rts

; ---- BIOS 4: console output, d1.b = character
f_conout:
        move.b  d1,d0
; conout with character in d0 (used by the BIOS itself too)
conout:
        movem.l d0-d7/a0-a3,-(sp)
        bsr     cursor_off
        and.w   #$FF,d0
        move.w  esc_state,d1
        bne     esc_seq
        cmp.b   #$20,d0
        blo.s   .ctrl
        cmp.b   #$7F,d0
        bhs     .done
        bsr     put_printable
        bra     .done
.ctrl   cmp.b   #$0D,d0
        bne.s   .nl
        clr.w   cur_x
        bra     .done
.nl     cmp.b   #$0A,d0
        bne.s   .bs
        bsr     linefeed
        bra     .done
.bs     cmp.b   #$08,d0
        bne.s   .tab
        bsr     clamp_x
        tst.w   cur_x
        beq     .done
        subq.w  #1,cur_x
        bra     .done
.tab    cmp.b   #$09,d0
        bne.s   .bel
        bsr     clamp_x
        move.w  cur_x,d1
        addq.w  #8,d1
        and.w   #-8,d1
        cmp.w   #COLS-1,d1
        bls.s   .tab1
        moveq   #COLS-1,d1
.tab1   move.w  d1,cur_x
        bra     .done
.bel    cmp.b   #$07,d0
        bne.s   .up
        bsr     beep
        bra     .done
.up     cmp.b   #$0B,d0
        bne.s   .right
        bsr     cur_up
        bra     .done
.right  cmp.b   #$0C,d0
        bne.s   .clr
        bsr     cur_right
        bra     .done
.clr    cmp.b   #$1A,d0
        bne.s   .home
        bsr     cls
        bra     .done
.home   cmp.b   #$1E,d0
        bne.s   .esc
        clr.w   cur_x
        clr.w   cur_y
        bra     .done
.esc    cmp.b   #$1B,d0
        bne     .done
        move.w  #1,esc_state
.done   movem.l (sp)+,d0-d7/a0-a3
        rts

; ---- escape sequences (state in esc_state, d1 = state, d0 = char)
esc_seq:
        cmp.w   #1,d1
        bne     .args
        clr.w   esc_state
        cmp.b   #'Y',d0
        beq.s   .addr
        cmp.b   #'=',d0
        bne.s   .a
.addr   move.w  #2,esc_state
        bra     .x
.a      cmp.b   #'A',d0
        bne.s   .bbx
        bsr     cur_up
        bra     .x
.bbx      cmp.b   #'B',d0
        bne.s   .c
        cmp.w   #ROWS-1,cur_y
        bhs     .x
        addq.w  #1,cur_y
        bra     .x
.c      cmp.b   #'C',d0
        bne.s   .d
        bsr     cur_right
        bra     .x
.d      cmp.b   #'D',d0
        bne.s   .h
        bsr     clamp_x
        tst.w   cur_x
        beq     .x
        subq.w  #1,cur_x
        bra     .x
.h      cmp.b   #'H',d0
        bne.s   .e
        clr.w   cur_x
        clr.w   cur_y
        bra     .x
.e      cmp.b   #'E',d0
        beq.s   .cls
        cmp.b   #'*',d0
        bne.s   .j
.cls    bsr     cls
        bra     .x
.j      cmp.b   #'J',d0
        bne.s   .k
        bsr     clr_eol
        move.w  cur_y,d1
.jl     addq.w  #1,d1
        cmp.w   #ROWS,d1
        bhs     .x
        bsr     clr_row
        bra.s   .jl
.k      cmp.b   #'K',d0
        beq.s   .eol
        cmp.b   #'T',d0
        bne.s   .llx
.eol    bsr     clr_eol
        bra     .x
.llx      cmp.b   #'L',d0
        bne.s   .m
        bsr     ins_line
        bra     .x
.m      cmp.b   #'M',d0
        bne.s   .p
        bsr     del_line
        bra     .x
.p      cmp.b   #'p',d0
        bne.s   .q
        st      inverse
        bra     .x
.q      cmp.b   #'q',d0
        bne     .x
        clr.b   inverse
        bra     .x
.args   cmp.w   #2,d1                   ; row
        bne.s   .col
        sub.w   #32,d0
        bpl.s   .r1
        moveq   #0,d0
.r1     cmp.w   #ROWS-1,d0
        bls.s   .r2
        moveq   #ROWS-1,d0
.r2     move.w  d0,esc_row
        move.w  #3,esc_state
        bra.s   .x
.col    clr.w   esc_state               ; column
        sub.w   #32,d0
        bpl.s   .c1
        moveq   #0,d0
.c1     cmp.w   #COLS-1,d0
        bls.s   .c2
        moveq   #COLS-1,d0
.c2     move.w  d0,cur_x
        move.w  esc_row,cur_y
.x      movem.l (sp)+,d0-d7/a0-a3
        rts

; ---- printable character d0 at the cursor, with deferred wrap
put_printable:
        cmp.w   #COLS,cur_x
        blo.s   .ok
        clr.w   cur_x
        bsr     linefeed
.ok     move.w  cur_x,d1
        move.w  cur_y,d2
        move.b  inverse,d3
        bsr     draw_char
        addq.w  #1,cur_x
        rts

clamp_x:
        cmp.w   #COLS,cur_x
        blo.s   .x
        move.w  #COLS-1,cur_x
.x      rts

cur_up: tst.w   cur_y
        beq.s   .x
        subq.w  #1,cur_y
.x      rts

cur_right:
        bsr     clamp_x
        cmp.w   #COLS-1,cur_x
        bhs.s   .x
        addq.w  #1,cur_x
.x      rts

linefeed:
        cmp.w   #ROWS-1,cur_y
        bhs.s   .scroll
        addq.w  #1,cur_y
        rts
.scroll moveq   #0,d1                   ; scroll from row 0
        bra     scroll_up_from

; ---- draw character d0 at column d1, row d2; d3.b <> 0 = reverse video
draw_char:
        sub.w   #$1F,d0
        bcs.s   .blank
        cmp.w   #$60,d0
        bls.s   .inr
.blank  moveq   #1,d0                   ; space
.inr    lea     font,a1
        mulu    #9,d0
        add.w   d0,a1
        move.w  d1,d4
        mulu    #6,d4                   ; pixel x
        moveq   #7,d5
        and.w   d4,d5                   ; shift 0,2,4,6
        lsr.w   #3,d4
        add.w   d4,d4                   ; byte offset of the word
        mulu    #ROWB,d2
        lea     SCREEN,a0
        add.l   d2,a0
        add.w   d4,a0
        move.w  #$FC00,d6
        lsr.w   d5,d6
        not.w   d6                      ; keep mask
        moveq   #CELLH-1,d7
.row    moveq   #0,d1
        cmp.w   #CELLH-1,d7
        beq.s   .last                   ; first row blank (font has no gap)
        move.b  (a1)+,d1
.last   tst.b   d3
        beq.s   .norm
        not.b   d1
.norm   and.w   #$FC,d1
        lsl.w   #8,d1
        lsr.w   d5,d1
        movep.w 0(a0),d2
        and.w   d6,d2
        or.w    d1,d2
        movep.w d2,0(a0)                ; green
        movep.w d2,1(a0)                ; red
        lea     LINEB(a0),a0
        dbra    d7,.row
        rts

; ---- cursor: reverse the cell (only shown while waiting for a key)
cursor_on:
        tst.b   cur_vis
        bne.s   .x
        st      cur_vis
        bra.s   cursor_xor
.x      rts
cursor_off:
        tst.b   cur_vis
        beq.s   .x
        clr.b   cur_vis
        bra.s   cursor_xor
.x      rts
cursor_xor:
        movem.l d0-d3/a0,-(sp)
        move.w  cur_x,d1
        cmp.w   #COLS,d1
        blo.s   .ok
        moveq   #COLS-1,d1
.ok     mulu    #6,d1
        moveq   #7,d2
        and.w   d1,d2
        lsr.w   #3,d1
        add.w   d1,d1
        move.w  cur_y,d0
        mulu    #ROWB,d0
        lea     SCREEN,a0
        add.l   d0,a0
        add.w   d1,a0
        move.w  #$FC00,d3
        lsr.w   d2,d3
        moveq   #CELLH-1,d0
.row    movep.w 0(a0),d1
        eor.w   d3,d1
        movep.w d1,0(a0)
        movep.w d1,1(a0)
        lea     LINEB(a0),a0
        dbra    d0,.row
        movem.l (sp)+,d0-d3/a0
        rts

; ---- clear screen and home
cls:    lea     SCREEN,a0
        move.w  #$8000/16-1,d0
        moveq   #0,d1
.c      move.l  d1,(a0)+
        move.l  d1,(a0)+
        move.l  d1,(a0)+
        move.l  d1,(a0)+
        dbra    d0,.c
        clr.w   cur_x
        clr.w   cur_y
        rts

; ---- clear text row d1
clr_row:
        movem.l d0-d1/a0,-(sp)
        mulu    #ROWB,d1
        lea     SCREEN,a0
        add.l   d1,a0
        move.w  #ROWB/16-1,d0
        moveq   #0,d1
.c      move.l  d1,(a0)+
        move.l  d1,(a0)+
        move.l  d1,(a0)+
        move.l  d1,(a0)+
        dbra    d0,.c
        movem.l (sp)+,d0-d1/a0
        rts

; ---- clear from the cursor to the end of the line
clr_eol:
        bsr     clamp_x
        move.w  cur_x,d4
.llx      move.w  d4,d1
        move.w  cur_y,d2
        moveq   #' ',d0
        moveq   #0,d3
        movem.l d4,-(sp)
        bsr     draw_char
        movem.l (sp)+,d4
        addq.w  #1,d4
        cmp.w   #COLS,d4
        blo.s   .llx
        rts

; ---- scroll rows d1+1..24 up one row, clear row 24
scroll_up_from:
        move.w  #ROWS-1,d2
        sub.w   d1,d2                   ; rows to move
        mulu    #ROWB,d1
        lea     SCREEN,a0
        add.l   d1,a0                   ; destination
        lea     ROWB(a0),a1             ; source
        mulu    #ROWB/32,d2
        bra.s   .e
.m      movem.l (a1)+,d0/d3-d7/a2/a3    ; 32 bytes (a2/a3 saved by conout)
        movem.l d0/d3-d7/a2/a3,(a0)
        lea     32(a0),a0
.e      dbra    d2,.m
        moveq   #ROWS-1,d1
        bra     clr_row

; ---- ESC M: delete cursor line (rows below move up)
del_line:
        move.w  cur_y,d1
        bsr     scroll_up_from
        clr.w   cur_x
        rts

; ---- ESC L: insert a blank line at the cursor row
ins_line:
        move.w  #ROWS-1,d2
        sub.w   cur_y,d2                ; rows to move down
        lea     SCREEN+ROWS*ROWB,a1     ; end of row 24 (source end)
        lea     -ROWB(a1),a1
        lea     ROWB(a1),a0             ; destination end
        mulu    #ROWB/32,d2
        bra.s   .e
.m      lea     -32(a1),a1
        movem.l (a1),d0/d3-d7/a2/a3
        movem.l d0/d3-d7/a2/a3,-(a0)
.e      dbra    d2,.m
        move.w  cur_y,d1
        bsr     clr_row
        clr.w   cur_x
        rts

; ---- BIOS output helpers
puts:   move.b  (a0)+,d0
        beq.s   .x
        bsr     conout
        bra.s   puts
.x      rts

putdec: movem.l d0-d2,-(sp)             ; d0.l unsigned < 655360
        moveq   #0,d2
.div    divu    #10,d0
        swap    d0
        move.w  d0,-(sp)
        clr.w   d0
        swap    d0
        addq.w  #1,d2
        tst.l   d0
        bne.s   .div
.out    move.w  (sp)+,d0
        add.b   #'0',d0
        bsr     conout
        subq.w  #1,d2
        bne.s   .out
        movem.l (sp)+,d0-d2
        rts

puthex6:
        movem.l d0-d2,-(sp)
        move.l  d0,d1
        moveq   #5,d2
        lsl.l   #8,d1
.llx      rol.l   #4,d1
        moveq   #15,d0
        and.b   d1,d0
        move.b  hexd(pc,d0.w),d0
        bsr     conout
        dbra    d2,.llx
        movem.l (sp)+,d0-d2
        rts
hexd:   dc.b    "0123456789ABCDEF"

; ---- short delay (a few us), used after WD1770 command writes
delay_short:
        move.w  #20,d0
.d      dbra    d0,.d
        rts

; ---- delay d0.w milliseconds using the ZX8302 65536 Hz bit (PC_INTR bit 5)
delay_ms:
        movem.l d0-d3,-(sp)
        mulu    #66,d0                  ; ~65.5 edges per ms
        move.b  PC_INTR,d1
        and.b   #$20,d1
        move.l  #$100000,d3             ; safety
.llx      subq.l  #1,d3
        beq.s   .x
        move.b  PC_INTR,d2
        and.b   #$20,d2
        cmp.b   d1,d2
        beq.s   .llx
        move.b  d2,d1
        subq.l  #1,d0
        bne.s   .llx
.x      movem.l (sp)+,d0-d3
        rts
