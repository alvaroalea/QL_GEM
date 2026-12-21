; =============================================================================
; fondo.s - FONDO.APP: edits the desktop wallpaper of GEM on the QL
;
; GEM version of QMac's "Fondo del escritorio" (qback.c, QL_Mac): an 8x8
; pixel, 4 colour pattern on a grid, 20 preset patterns, a preview, Apply.
; Apply uses this VDI's private escape 1000 (gemvdi_wall.s) and saves the
; pattern in WALLPAPR.DAT in the root of the boot drive (the VDI loads it at
; start). Position independent (no relocations): the tree is fixed up at start.
; Texts and tree: tools/mkfondo.py -> fondo_tree.inc
; =============================================================================

        rsset   0
ctl             rs.w    5
glb             rs.w    15
ain             rs.w    16
aout            rs.w    16
aadr_in         rs.l    4
aadr_out        rs.l    4
aes_pb          rs.l    6
vctl            rs.w    12
vin             rs.w    24
vpts            rs.w    8
vout            rs.w    48
vptso           rs.w    16
vdi_pb          rs.l    5
vh              rs.w    1
cur             rs.w    1               ; preset shown (-1: edited)
top             rs.w    1               ; first preset of the list
col             rs.w    1               ; colour (GEM index) painted
done            rs.w    1               ; 1: leave
whandle         rs.w    1               ; the window
wx              rs.w    1               ; the work area of the window (the dialog)
wy              rs.w    1
evs             rs.w    1               ; events of the last evnt_multi
msg             rs.w    8               ; the message buffer
tile            rs.b    64
pwords          rs.w    8
path            rs.b    24
qtab            rs.l    1               ; QDOS: the system table (basepage+$30)
d_SIZE          rs.b    0

DLG_X           equ     98
DLG_Y           equ     30
WKIND           equ     $0B             ; name, closer, mover
FIRSTROW        equ     70
O_PAL           equ     65
O_UP            equ     77
O_DOWN          equ     78
O_TRACK         equ     79
O_SLIDER        equ     80
O_APPLY         equ     82
O_CLOSE         equ     83
TRK_Y           equ     35              ; the track of the scroll bar
TRK_H           equ     67
SL_H            equ     TRK_H*7/20      ; the slider (7 of the 20 presets)
SL_RANGE        equ     TRK_H-SL_H

; With QDOS defined (GEM on QDOS, GENonQDOS.md) there are no traps: the calls go
; through the table of the system, whose address is in the basepage at +$30
; (+0 GEMDOS = QOS, +4 VDI/AES). a4 = appdata; a0/a1 are free at those places.
GEMDOS  macro
        ifd     QDOS
        movea.l qtab(a4),a1
        movea.l (a1),a1
        jsr     (a1)
        else
        trap    #1
        endc
        endm
GEMAES  macro
        ifd     QDOS
        movea.l qtab(a4),a1
        movea.l 4(a1),a1
        jsr     (a1)
        else
        trap    #2
        endc
        endm

AES     macro                           ; op, ints in, ints out, addr in, addr out
        move.w  #\1,ctl(a4)
        move.w  #\2,ctl+2(a4)
        move.w  #\3,ctl+4(a4)
        move.w  #\4,ctl+6(a4)
        move.w  #\5,ctl+8(a4)
        bsr     aes_call
        endm

VDI     macro                           ; op, points, ints, sub function
        move.w  #\1,vctl(a4)
        move.w  #\2,vctl+2(a4)
        move.w  #\3,vctl+6(a4)
        move.w  #\4,vctl+10(a4)
        move.w  vh(a4),vctl+12(a4)
        bsr     vdi_call
        endm

app_base:
start:
        ifd     QDOS
        movea.l 4(sp),a0                ; the basepage
        move.l  $30(a0),d0              ; the table of the system
        else
        moveq   #0,d0
        endc
        lea     stack_end(pc),sp
        lea     appdata(pc),a4
        move.l  d0,qtab(a4)
        lea     aes_pb(a4),a0
        lea     ctl(a4),a1
        move.l  a1,(a0)+
        lea     glb(a4),a1
        move.l  a1,(a0)+
        lea     ain(a4),a1
        move.l  a1,(a0)+
        lea     aout(a4),a1
        move.l  a1,(a0)+
        lea     aadr_in(a4),a1
        move.l  a1,(a0)+
        lea     aadr_out(a4),a1
        move.l  a1,(a0)+
        lea     vdi_pb(a4),a0
        lea     vctl(a4),a1
        move.l  a1,(a0)+
        lea     vin(a4),a1
        move.l  a1,(a0)+
        lea     vpts(a4),a1
        move.l  a1,(a0)+
        lea     vout(a4),a1
        move.l  a1,(a0)+
        lea     vptso(a4),a1
        move.l  a1,(a0)+
        bsr     reloc_tree
        AES     10,0,1,0,0              ; appl_init
        AES     77,0,5,0,0              ; graf_handle
        move.w  aout(a4),vh(a4)
        clr.w   ain(a4)                 ; graf_mouse(arrow)
        AES     78,1,1,0,0
        moveq   #9,d0                   ; v_opnvwk
        lea     vin(a4),a0
.i      move.w  #1,(a0)+
        dbra    d0,.i
        move.w  #2,vin+18(a4)
        move.w  #2,vin+20(a4)
        VDI     100,0,11,0
        move.w  vctl+12(a4),vh(a4)
        lea     tree(pc),a0             ; the dialog in the middle
        move.w  #1,col(a4)              ; black
        bsr     start_tile              ; the current wallpaper, or Gray 50%
        bsr     set_rows
        bsr     set_pal
        bsr     open_window
        bsr     redraw_work

.ev     move.w  #$12,ain(a4)            ; evnt_multi: button | message
        move.w  #1,ain+2(a4)
        move.w  #1,ain+4(a4)
        move.w  #1,ain+6(a4)
        lea     ain+8(a4),a0
        moveq   #9,d0
.z      clr.w   (a0)+                   ; no rectangles, no timer
        dbra    d0,.z
        lea     msg(a4),a0
        move.l  a0,aadr_in(a4)
        AES     25,16,7,1,0
        move.w  aout(a4),evs(a4)
        btst    #1,evs+1(a4)            ; a click on the dialog
        beq     .nb
        move.w  aout+2(a4),d0
        move.w  aout+4(a4),d1
        bsr     find
        bsr     dispatch
.nb     btst    #4,evs+1(a4)            ; a message of the window manager
        beq     .nm
        bsr     message
.nm     tst.w   done(a4)
        beq     .ev
        move.w  whandle(a4),ain(a4)     ; wind_close, wind_delete
        AES     102,1,1,0,0
        move.w  whandle(a4),ain(a4)
        AES     103,1,1,0,0
        VDI     101,0,0,0               ; v_clsvwk
        AES     19,0,1,0,0              ; appl_exit
        clr.w   -(sp)                   ; Pterm0
        GEMDOS
.halt   bra     .halt

; ---- calls
aes_call:
        movem.l d1-d7/a0-a6,-(sp)
        cmp.w   #25,ctl(a4)             ; evnt_multi brings its own buffer
        beq     .own
        lea     tree(pc),a0
        move.l  a0,aadr_in(a4)
.own    lea     aes_pb(a4),a0
        move.l  a0,d1
        move.w  #$C8,d0
        GEMAES
        movem.l (sp)+,d1-d7/a0-a6
        rts
vdi_call:
        movem.l d1-d7/a0-a6,-(sp)
        clr.w   vctl+8(a4)
        lea     vdi_pb(a4),a0
        move.l  a0,d1
        move.w  #$73,d0
        GEMAES
        movem.l (sp)+,d1-d7/a0-a6
        rts

; ---- the window: the dialog is its work area
open_window:
        clr.w   ain(a4)                 ; wind_calc(WC_BORDER, kind, work area)
        move.w  #WKIND,ain+2(a4)
        move.w  #DLG_X,ain+4(a4)
        move.w  #DLG_Y,ain+6(a4)
        move.w  #DLG_W,ain+8(a4)
        move.w  #DLG_H,ain+10(a4)
        AES     108,6,5,0,0
        move.w  #WKIND,ain(a4)          ; wind_create
        move.w  aout+2(a4),ain+2(a4)
        move.w  aout+4(a4),ain+4(a4)
        move.w  aout+6(a4),ain+6(a4)
        move.w  aout+8(a4),ain+8(a4)
        AES     100,5,1,0,0
        move.w  aout(a4),whandle(a4)
        move.w  ain+2(a4),d4            ; keep the rectangle for wind_open
        move.w  ain+4(a4),d5
        move.w  ain+6(a4),d6
        move.w  ain+8(a4),d7
        move.w  whandle(a4),ain(a4)     ; wind_set(WF_NAME)
        move.w  #2,ain+2(a4)
        lea     str_title(pc),a0
        move.l  a0,d0
        swap    d0
        move.w  d0,ain+4(a4)
        swap    d0
        move.w  d0,ain+6(a4)
        clr.w   ain+8(a4)
        clr.w   ain+10(a4)
        AES     105,6,1,0,0
        move.w  whandle(a4),ain(a4)     ; wind_open
        move.w  d4,ain+2(a4)
        move.w  d5,ain+4(a4)
        move.w  d6,ain+6(a4)
        move.w  d7,ain+8(a4)
        AES     101,5,1,0,0
        bra     get_work
get_work:                               ; wx, wy = the work area; the tree goes there
        move.w  whandle(a4),ain(a4)
        move.w  #4,ain+2(a4)
        AES     104,2,5,0,0
        move.w  aout+2(a4),wx(a4)
        move.w  aout+4(a4),wy(a4)
        lea     tree(pc),a0
        move.w  wx(a4),16(a0)
        move.w  wy(a4),18(a0)
        rts

; the messages of the window manager
message:
        move.w  msg(a4),d0
        cmp.w   #20,d0                  ; WM_REDRAW
        bne     .t
        movem.w msg+8(a4),d4-d7
        bra     redraw
.t      cmp.w   #21,d0                  ; WM_TOPPED
        bne     .c
        move.w  whandle(a4),ain(a4)
        move.w  #10,ain+2(a4)           ; WF_TOP
        clr.w   ain+4(a4)
        clr.w   ain+6(a4)
        clr.w   ain+8(a4)
        clr.w   ain+10(a4)
        AES     105,6,1,0,0
        rts
.c      cmp.w   #22,d0                  ; WM_CLOSED
        bne     .m
        move.w  #1,done(a4)
        rts
.m      cmp.w   #28,d0                  ; WM_MOVED
        bne     .x
        move.w  whandle(a4),ain(a4)
        move.w  #5,ain+2(a4)            ; WF_CURRXYWH
        move.w  msg+8(a4),ain+4(a4)
        move.w  msg+10(a4),ain+6(a4)
        move.w  msg+12(a4),ain+8(a4)
        move.w  msg+14(a4),ain+10(a4)
        AES     105,6,1,0,0
        bsr     get_work
        bra     redraw_work
.x      rts

; redraw the dialog where it is in view, inside the rectangle d4-d7 (x, y, w, h)
redraw_work:
        move.w  wx(a4),d4
        move.w  wy(a4),d5
        move.w  #DLG_W,d6
        move.w  #DLG_H,d7
redraw:
        add.w   d4,d6                   ; -> x2, y2
        add.w   d5,d7
        movem.w d4-d7,msg+8(a4)         ; (the message is done with)
        move.w  #1,ain(a4)
        AES     107,1,1,0,0             ; wind_update(BEG_UPDATE)
        move.w  whandle(a4),ain(a4)
        move.w  #11,ain+2(a4)           ; WF_FIRSTXYWH
.r      AES     104,2,5,0,0
        move.w  aout+6(a4),d0
        ble     .e
        move.w  aout+8(a4),d1
        ble     .e
        movem.w aout+2(a4),d4-d5        ; the part in view: x, y
        move.w  d4,d6
        add.w   d0,d6                   ; x2
        move.w  d5,d7
        add.w   d1,d7                   ; y2
        cmp.w   msg+8(a4),d4            ; with the rectangle
        bge     .a
        move.w  msg+8(a4),d4
.a      cmp.w   msg+10(a4),d5
        bge     .b
        move.w  msg+10(a4),d5
.b      cmp.w   msg+12(a4),d6
        ble     .c
        move.w  msg+12(a4),d6
.c      cmp.w   msg+14(a4),d7
        ble     .d
        move.w  msg+14(a4),d7
.d      sub.w   d4,d6                   ; w, h
        ble     .n
        sub.w   d5,d7
        ble     .n
        movem.w d4-d7,-(sp)
        move.w  d4,vpts(a4)             ; vs_clip
        move.w  d5,vpts+2(a4)
        add.w   d4,d6
        add.w   d5,d7
        subq.w  #1,d6
        subq.w  #1,d7
        move.w  d6,vpts+4(a4)
        move.w  d7,vpts+6(a4)
        move.w  #1,vin(a4)
        VDI     129,2,1,0
        movem.w (sp)+,d4-d7
        moveq   #0,d0
        moveq   #8,d3
        bsr     draw_rect
        bsr     draw_preview
.n      move.w  whandle(a4),ain(a4)
        move.w  #12,ain+2(a4)           ; WF_NEXTXYWH
        bra     .r
.e      clr.w   vin(a4)                 ; no clip
        VDI     129,2,1,0
        clr.w   ain(a4)
        AES     107,1,1,0,0             ; wind_update(END_UPDATE)
        rts

reloc_tree:                             ; string pointers + app_base
        lea     tree(pc),a0
        lea     app_base(pc),a1
        move.l  a1,d1
        moveq   #NOBJ-1,d0
.l      move.w  6(a0),d2
        cmp.w   #26,d2
        beq     .r
        cmp.w   #28,d2
        bne     .n
.r      add.l   d1,12(a0)
.n      lea     24(a0),a0
        dbra    d0,.l
        rts

; objc_draw(tree, d0 object, d3 depth) clipped to the rectangle d4-d7 (screen)
draw_rect:
        move.w  d0,ain(a4)
        move.w  d3,ain+2(a4)
        move.w  d4,ain+4(a4)
        move.w  d5,ain+6(a4)
        move.w  d6,ain+8(a4)
        move.w  d7,ain+10(a4)
        AES     42,6,1,1,0
        rts
draw_all:
        bra     redraw_work
; part of the dialog (x, y, w, h relative to it): root drawn clipped to it
draw_part:                              ; d4-d7 relative -> absolute
        add.w   wx(a4),d4
        add.w   wy(a4),d5
        moveq   #0,d0
        moveq   #1,d3
        bra     draw_rect
draw_cells:
        moveq   #10,d4
        moveq   #22,d5
        moveq   #114,d6
        moveq   #114,d7
        bra     draw_part
draw_list:
        move.w  #140,d4
        moveq   #22,d5
        move.w  #175,d6                 ; (with the scroll bar)
        moveq   #94,d7
        bra     draw_part
draw_pal:
        moveq   #5,d4
        move.w  #151,d5
        moveq   #116,d6
        moveq   #32,d7
        bra     draw_part
; one object (d0) alone
draw_obj:
        movem.l d0-d7/a0,-(sp)
        move.w  d0,d1
        bsr     objaddr
        move.w  16(a0),d4
        move.w  18(a0),d5
        move.w  20(a0),d6
        move.w  22(a0),d7
        add.w   wx(a4),d4
        add.w   wy(a4),d5
        subq.w  #2,d4
        subq.w  #2,d5
        add.w   #4,d6
        add.w   #4,d7
        moveq   #0,d3
        bsr     draw_rect
        movem.l (sp)+,d0-d7/a0
        rts

; a0 = address of object d1
objaddr:
        move.l  d1,-(sp)
        and.l   #$FFFF,d1
        mulu    #24,d1
        lea     tree(pc),a0
        add.l   d1,a0
        move.l  (sp)+,d1
        rts

; d0,d1 = x,y of the mouse -> d0 = object there (-1: none)
find:
        clr.w   ain(a4)
        move.w  #8,ain+2(a4)
        move.w  d0,ain+4(a4)
        move.w  d1,ain+6(a4)
        AES     43,4,1,1,0
        move.w  aout(a4),d0
        rts

; ---- the tile
; the tile to start with: the wallpaper that is set (escape 1002) and the preset
; it is, if it is one; else Gray 50% (the GEM's own)
start_tile:
        VDI     5,0,0,1002
        clr.w   top(a4)
        tst.w   vout(a4)
        beq     .def
        moveq   #0,d5                   ; the presets, one by one
.p      lea     presets(pc),a2
        move.w  d5,d0
        lsl.w   #4,d0
        add.w   d0,a2
        lea     vout+2(a4),a3
        moveq   #7,d1
.c      cmp.w   (a2)+,(a3)+
        bne     .n
        dbra    d1,.c
        move.w  d5,d0                   ; it is this preset: scroll the list to it
        move.w  d0,d1
        subq.w  #3,d1
        bpl     .t1
        moveq   #0,d1
.t1     cmp.w   #NPRE-7,d1
        ble     .t2
        moveq   #NPRE-7,d1
.t2     move.w  d1,top(a4)
        bra     load_preset
.n      addq.w  #1,d5
        cmp.w   #NPRE,d5
        blo     .p
        move.w  #-1,cur(a4)             ; not a preset: just the tile
        lea     vout+2(a4),a0
        bra     load_words
.def    moveq   #2,d0
        bra     load_preset

load_preset:                            ; d0 = preset
        move.w  d0,cur(a4)
        lea     presets(pc),a0
        lsl.w   #4,d0
        add.w   d0,a0
load_words:                             ; a0 = 8 words -> tile, cells
        lea     tile(a4),a1
        moveq   #7,d2
.r      move.w  (a0)+,d0
        moveq   #7,d1
.c      rol.w   #2,d0
        move.w  d0,d3
        and.w   #3,d3
        move.b  d3,(a1)+
        dbra    d1,.c
        dbra    d2,.r
        ; the cells show it
sync_cells:
        lea     tile(a4),a1
        lea     tree(pc),a0
        lea     24(a0),a0               ; object 1
        moveq   #63,d1
.s      moveq   #0,d0
        move.b  (a1)+,d0
        move.w  14(a0),d2
        and.w   #$FFF0,d2
        or.w    d0,d2
        move.w  d2,14(a0)
        lea     24(a0),a0
        dbra    d1,.s
        rts

pack_tile:                              ; tile -> pwords
        lea     tile(a4),a0
        lea     pwords(a4),a1
        moveq   #7,d2
.r      moveq   #0,d0
        moveq   #7,d1
.c      lsl.w   #2,d0
        moveq   #0,d3
        move.b  (a0)+,d3
        or.w    d3,d0
        dbra    d1,.c
        move.w  d0,(a1)+
        dbra    d2,.r
        rts

draw_preview:                           ; v_escape 1003
        bsr     pack_tile
        lea     pwords(a4),a0
        lea     vin(a4),a1
        moveq   #7,d0
.c      move.w  (a0)+,(a1)+
        dbra    d0,.c
        move.w  wx(a4),d0
        move.w  wy(a4),d1
        add.w   #244,d0
        add.w   #134,d1
        move.w  d0,vpts(a4)
        move.w  d1,vpts+2(a4)
        add.w   #55,d0
        add.w   #39,d1
        move.w  d0,vpts+4(a4)
        move.w  d1,vpts+6(a4)
        VDI     5,2,8,1003
        rts

; ---- list of presets: the 7 rows show top.. and highlight cur
set_rows:
        lea     name_offs(pc),a2
        lea     app_base(pc),a3
        moveq   #0,d1
.r      move.w  top(a4),d2
        add.w   d1,d2
        cmp.w   #NPRE,d2
        bhs     .e
        lsl.w   #2,d2
        move.l  0(a2,d2.w),d0
        add.l   a3,d0                   ; name
        move.w  top(a4),d2
        add.w   d1,d2
        moveq   #0,d3
        cmp.w   cur(a4),d2
        bne     .st
        moveq   #1,d3                   ; SELECTED
        bra     .st
.e      lea     str_empty(pc),a0
        move.l  a0,d0
        moveq   #0,d3
.st     move.w  d1,d4
        add.w   #FIRSTROW,d4
        move.w  d4,-(sp)
        move.l  d1,-(sp)
        move.w  d4,d1
        bsr     objaddr
        move.l  (sp)+,d1
        addq.l  #2,sp
        move.l  d0,12(a0)
        move.w  d3,10(a0)
        addq.w  #1,d1
        cmp.w   #7,d1
        blo     .r
        ; the slider: SL_RANGE * top / (NPRE - 7)
        move.w  top(a4),d0
        mulu    #SL_RANGE,d0
        divu    #NPRE-7,d0
        add.w   #TRK_Y,d0
        lea     tree(pc),a0
        move.w  d0,O_SLIDER*24+18(a0)
        rts

set_pal:                                ; mark of the colour
        lea     tree(pc),a0
        lea     O_PAL*24(a0),a0
        moveq   #0,d1
.p      moveq   #0,d0
        move.w  14(a0),d2
        and.w   #$F,d2
        cmp.w   col(a4),d2
        bne     .n
        moveq   #$10,d0                 ; OUTLINED
.n      move.w  d0,10(a0)
        lea     24(a0),a0
        addq.w  #1,d1
        cmp.w   #4,d1
        blo     .p
        rts

; ---- a click on object d0 (done(a4) = 1 to leave)
dispatch:
        tst.w   d0
        ble     .x
        cmp.w   #64,d0
        bhi     .nc
        bra     paint                   ; a cell: paint and drag
.nc     cmp.w   #O_PAL+3,d0
        bhi     .np
        cmp.w   #O_PAL,d0
        blo     .x
        lea     tree(pc),a0             ; a colour of the palette
        move.w  d0,d1
        mulu    #24,d1
        move.w  14(a0,d1.l),d1
        and.w   #$F,d1
        move.w  d1,col(a4)
        bsr     set_pal
        bra     draw_pal
.np     cmp.w   #FIRSTROW,d0
        blo     .x
        cmp.w   #FIRSTROW+6,d0
        bhi     .nr
        sub.w   #FIRSTROW,d0            ; a preset
        add.w   top(a4),d0
        cmp.w   #NPRE,d0
        bhs     .x
        bsr     load_preset
        bsr     set_rows
        bsr     draw_cells
        bsr     draw_list
        bra     draw_preview
.nr     cmp.w   #O_UP,d0
        bne     .nu
        tst.w   top(a4)
        beq     .x
        subq.w  #1,top(a4)
        bra     scrolled
.nu     cmp.w   #O_DOWN,d0
        bne     .nd
        cmp.w   #NPRE-7,top(a4)
        bhs     .x
        addq.w  #1,top(a4)
        bra     scrolled
.nd     cmp.w   #O_SLIDER,d0
        beq     drag_slider
        cmp.w   #O_TRACK,d0             ; the track: a page up or down
        bne     .nt
        lea     tree(pc),a0
        move.w  O_SLIDER*24+18(a0),d1
        add.w   wy(a4),d1               ; top of the slider on the screen
        move.w  top(a4),d2
        cmp.w   aout+4(a4),d1           ; the mouse above it?
        bgt     .pgup
        add.w   #7,d2
        cmp.w   #NPRE-7,d2
        ble     .pg
        moveq   #NPRE-7,d2
        bra     .pg
.pgup   sub.w   #7,d2
        bpl     .pg
        moveq   #0,d2
.pg     cmp.w   top(a4),d2
        beq     .x
        move.w  d2,top(a4)
        bra     scrolled
.nt     cmp.w   #O_APPLY,d0
        beq     apply
        cmp.w   #O_CLOSE,d0
        bne     .x
        move.w  #1,done(a4)
.x      rts
scrolled:
        bsr     set_rows
        bra     draw_list

; the slider follows the mouse while the button is down
drag_slider:
        lea     tree(pc),a0
        move.w  O_SLIDER*24+18(a0),d3
        add.w   wy(a4),d3
        move.w  aout+4(a4),d4
        sub.w   d3,d4                   ; where it was grabbed
        move.w  d4,d5
.dl     AES     79,0,5,0,0              ; graf_mkstate
        btst    #0,aout+6(a4)
        beq     .dx
        move.w  aout+4(a4),d0
        sub.w   d5,d0
        sub.w   wy(a4),d0
        sub.w   #TRK_Y,d0               ; y of the slider in the track
        bpl     .p1
        moveq   #0,d0
.p1     cmp.w   #SL_RANGE,d0
        ble     .p2
        moveq   #SL_RANGE,d0
.p2     mulu    #NPRE-7,d0
        add.w   #SL_RANGE/2,d0
        divu    #SL_RANGE,d0            ; the first preset shown
        cmp.w   top(a4),d0
        beq     .dl
        move.w  d0,top(a4)
        movem.l d5,-(sp)
        bsr     set_rows
        bsr     draw_list
        movem.l (sp)+,d5
        bra     .dl
.dx     rts

; paint the cell d0 and the ones the mouse goes over while the button is down
paint:
.again  subq.w  #1,d0                   ; cell index 0..63
        lea     tile(a4),a1
        move.w  col(a4),d1
        cmp.b   0(a1,d0.w),d1
        beq     .same
        move.b  d1,0(a1,d0.w)
        move.w  d0,d2
        addq.w  #1,d2
        mulu    #24,d2                  ; its object
        lea     tree(pc),a0
        move.w  14(a0,d2.l),d3
        and.w   #$FFF0,d3
        or.w    d1,d3
        move.w  d3,14(a0,d2.l)
        move.w  d0,-(sp)
        addq.w  #1,d0
        bsr     draw_obj
        tst.w   cur(a4)                 ; no longer a preset
        bmi     .ed
        move.w  #-1,cur(a4)
        bsr     set_rows
        bsr     draw_list
.ed     bsr     draw_preview
        move.w  (sp)+,d0

.same   AES     79,0,5,0,0              ; graf_mkstate
        btst    #0,aout+6(a4)
        beq     .done
        move.w  aout+2(a4),d0
        move.w  aout+4(a4),d1
        bsr     find
        cmp.w   #1,d0
        blt     .same
        cmp.w   #64,d0
        bgt     .same
        bra     .again
.done   rts

; Apply: wallpaper (escape 1000), WALLPAPR.DAT, redraw the desktop
apply:
        bsr     pack_tile
        lea     pwords(a4),a0
        lea     vin(a4),a1
        moveq   #7,d0
.c      move.w  (a0)+,(a1)+
        dbra    d0,.c
        VDI     5,0,8,1000
        VDI     5,0,0,1004              ; boot drive
        lea     path(a4),a0
        move.w  vout(a4),d0
        move.b  d0,(a0)+
        move.b  #':',(a0)+
        move.b  #'\',(a0)+
        lea     s_file(pc),a1
.p      move.b  (a1)+,(a0)+
        bne     .p
        clr.w   -(sp)                   ; Fcreate(path, 0)
        pea     path(a4)
        move.w  #$3C,-(sp)
        GEMDOS
        addq.l  #8,sp
        tst.l   d0
        bmi     .nf
        move.w  d0,d3
        pea     pwords(a4)              ; Fwrite(handle, 16, pwords)
        move.l  #16,-(sp)
        move.w  d3,-(sp)
        move.w  #$40,-(sp)
        GEMDOS
        lea     12(sp),sp
        move.w  d3,-(sp)                ; Fclose
        move.w  #$3E,-(sp)
        GEMDOS
        addq.l  #4,sp
.nf     move.w  #3,ain(a4)              ; the desktop is painted again
        clr.w   ain+2(a4)
        clr.w   ain+4(a4)
        clr.w   ain+6(a4)
        clr.w   ain+8(a4)
        clr.w   ain+10(a4)
        clr.w   ain+12(a4)
        move.w  #512,ain+14(a4)
        move.w  #256,ain+16(a4)
        AES     51,9,1,0,0
        bra     redraw_work

s_file: dc.b    "WALLPAPR.DAT",0
        even

        include "fondo_tree.inc"

appdata:        dcb.b   d_SIZE,0
                dcb.b   1024,0
stack_end:
