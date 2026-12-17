; =============================================================================
; gemvdi.s - GEM VDI screen driver for the Sinclair QL (mode 4, 512 x 256)
;
; Called by GEMDOS as _GSX_ENT (trap #2, d0 = 115, d1 = parameter block:
; contrl, intin, ptsin, intout, ptsout). Raster coordinates only (origin top
; left), as the GEM AES and Desktop use them.
;
; Screen: QL mode 4, each word = 8 pixels, even byte green, odd byte red,
; bit 7 = leftmost. The VDI works with "pens" (the pixel values a GEM
; program sees in device format forms): pen bit 0 = NOT green, bit 1 = NOT
; red, so pen 0 = white, 1 = red, 2 = green, 3 = black, the same as the
; Atari ST medium resolution palette (colour index 0 white, 1 black, 2 red,
; 3 green). Device format memory forms (2 planes) have the screen layout
; (bytes of plane 0 and plane 1 interleaved per 8 pixels) with pen bits.
;
; Workstations: handle 1 = physical (v_opnwk), 2..NWS = virtual (v_opnvwk),
; each with its own attributes and clipping rectangle.
; Mouse: QIMI, through vdi_mouse_move / vdi_buttons / vdi_tick, called by
; the BIOS level 2 interrupt.
; =============================================================================

NWS             equ     8               ; workstations
VXMAX           equ     511
VYMAX           equ     255
SCRB            equ     128             ; bytes per screen line
MAXPTS          equ     512             ; vertices per call

; workstation attributes (words)
W_USED          equ     0
W_WMODE         equ     2
W_LTYPE         equ     4
W_LCOL          equ     6
W_LWIDTH        equ     8
W_LBEG          equ     10
W_LEND          equ     12
W_UDSTY         equ     14
W_MTYPE         equ     16
W_MCOL          equ     18
W_MH            equ     20
W_TFONT         equ     22              ; index in fonttab
W_TCOL          equ     24
W_TEFF          equ     26
W_THAL          equ     28
W_TVAL          equ     30
W_TPT           equ     32
W_FINT          equ     34
W_FSTYLE        equ     36
W_FCOL          equ     38
W_FPERIM        equ     40
W_CLIP          equ     42
W_CX1           equ     44
W_CY1           equ     46
W_CX2           equ     48
W_CY2           equ     50
W_INMODE        equ     52              ; 4 words: locator valuator choice string
W_UDPAT         equ     60              ; 16 words
WS_SIZE         equ     92

; font descriptor (an entry of fonttab: the built-in 6x6 and 6x10 cell fonts,
; then the fonts loaded from .FNT files by vst_load_fonts)
FT_DATA         equ     0               ; .l cell font: glyphs, FT_CH bytes
                                        ;     each; .FNT: the font form
FT_OFF          equ     4               ; .l .FNT: offset table (0: cell font)
FT_NAME         equ     8               ; .l name (32 bytes)
FT_CW           equ     12              ; max cell width
FT_CH           equ     14              ; cell height
FT_TOP          equ     16
FT_ASC          equ     18
FT_HALF         equ     20
FT_DESC         equ     22
FT_BOT          equ     24
FT_W            equ     26              ; max character width
FT_PT           equ     28              ; point size
FT_ID           equ     30              ; face id
FT_FIRST        equ     32              ; first ADE
FT_LAST         equ     34              ; last ADE
FT_FW           equ     36              ; .FNT: bytes per line of the form
FT_THICK        equ     38              ; pixels added by bold
FT_ULSZ         equ     40              ; underline thickness
FT_LIGHT        equ     42              ; light mask
FT_SKEW         equ     44              ; italic mask
FT_MISS         equ     46              ; the offset table has the extra
                                        ; "missing character"
FT_SIZE         equ     48
NFONT           equ     18              ; 2 built-in + 16 loaded

; double the low byte of a word register: $00ab -> $abab (tmp destroyed)
DBL     macro
        move.w  \1,\2
        lsl.w   #8,\2
        move.b  \1,\2
        move.w  \2,\1
        endm

; =============================================================================
; entry
; =============================================================================
gsx_vdi:
        movem.l d1-d7/a0-a6,-(sp)
        move.l  d1,a0
        movem.l (a0),a1-a5              ; contrl intin ptsin intout ptsout
        movem.l a1-a5,v_contrl
        clr.w   4(a1)
        clr.w   8(a1)
        move.w  (a1),d0
        cmp.w   #1,d0
        beq     .opn
        cmp.w   #100,d0
        beq     .opnv
        lea     optab1(pc),a0
        subq.w  #1,d0
        cmp.w   #39-1,d0
        bls     .tab
        lea     optab2(pc),a0
        sub.w   #99,d0
        cmp.w   #131-99,d0
        bhi     .unk
.tab    add.w   d0,d0
        move.w  0(a0,d0.w),d0
        beq     .unk
        add.w   d0,a0
        move.w  12(a1),d1
        bsr     ws_find
        beq     .done
        move.l  a6,v_ws
        bsr     clip_load
        jsr     (a0)
.done   movem.l (sp)+,d1-d7/a0-a6
        moveq   #0,d0
        rts
.opn    bsr     v_opnwk
        bra     .done
.opnv   bsr     v_opnvwk
        bra     .done
.unk    move.w  (a1),d0                 ; remember what is missing
        move.w  vdi_nunk,d1
        and.w   #15,d1
        add.w   d1,d1
        lea     vdi_unk,a0
        move.w  d0,0(a0,d1.w)
        addq.w  #1,vdi_nunk
        bra     .done

; d1 = handle -> a6 = workstation, Z set if not open
ws_find:
        subq.w  #1,d1
        cmp.w   #NWS-1,d1
        bhi     .bad
        mulu    #WS_SIZE,d1
        lea     wstab,a6
        add.l   d1,a6
        tst.w   W_USED(a6)
        rts
.bad    moveq   #0,d1
        rts

; clipping rectangle of a6 (or the screen) -> clx1 cly1 clx2 cly2
clip_load:
        movem.l d0-d3,-(sp)
        moveq   #0,d0
        moveq   #0,d1
        move.w  #VXMAX,d2
        move.w  #VYMAX,d3
        tst.w   W_CLIP(a6)
        beq     .s
        cmp.w   W_CX1(a6),d0
        bge     .a
        move.w  W_CX1(a6),d0
.a      cmp.w   W_CY1(a6),d1
        bge     .b
        move.w  W_CY1(a6),d1
.b      cmp.w   W_CX2(a6),d2
        ble     .c
        move.w  W_CX2(a6),d2
.c      cmp.w   W_CY2(a6),d3
        ble     .s
        move.w  W_CY2(a6),d3
.s      movem.w d0-d3,clx1
        movem.l (sp)+,d0-d3
        rts

optab1: dc.w    0,v_clswk-optab1,v_clrwk-optab1,v_nop-optab1      ; 1-4
        dc.w    v_escape-optab1,v_pline-optab1,v_pmarker-optab1   ; 5-7
        dc.w    v_gtext-optab1,v_fillarea-optab1,v_nop-optab1     ; 8-10
        dc.w    v_gdp-optab1,vst_height-optab1,vst_rotation-optab1 ; 11-13
        dc.w    vs_color-optab1,vsl_type-optab1,vsl_width-optab1  ; 14-16
        dc.w    vsl_color-optab1,vsm_type-optab1,vsm_height-optab1 ; 17-19
        dc.w    vsm_color-optab1,vst_font-optab1,vst_color-optab1 ; 20-22
        dc.w    vsf_interior-optab1,vsf_style-optab1              ; 23-24
        dc.w    vsf_color-optab1,vq_color-optab1,v_nop-optab1     ; 25-27
        dc.w    v_locator-optab1,v_valuator-optab1                ; 28-29
        dc.w    v_choice-optab1,v_string-optab1,vswr_mode-optab1  ; 30-32
        dc.w    vsin_mode-optab1,0,vql_attr-optab1                ; 33-35
        dc.w    vqm_attr-optab1,vqf_attr-optab1,vqt_attr-optab1   ; 36-38
        dc.w    vst_alignment-optab1                              ; 39
optab2: dc.w    0,v_clsvwk-optab2,vq_extnd-optab2                 ; 100-102
        dc.w    v_contourfill-optab2,vsf_perimeter-optab2         ; 103-104
        dc.w    v_get_pixel-optab2,vst_effects-optab2             ; 105-106
        dc.w    vst_point-optab2,vsl_ends-optab2,vro_cpyfm-optab2 ; 107-109
        dc.w    vr_trnfm-optab2,vsc_form-optab2,vsf_udpat-optab2  ; 110-112
        dc.w    vsl_udsty-optab2,vr_recfl-optab2,vqin_mode-optab2 ; 113-115
        dc.w    vqt_extent-optab2,vqt_width-optab2,vex_timv-optab2 ; 116-118
        dc.w    vst_load_fonts-optab2,vst_unload_fonts-optab2     ; 119-120
        dc.w    vrt_cpyfm-optab2,v_show_c-optab2,v_hide_c-optab2  ; 121-123
        dc.w    vq_mouse-optab2,vex_butv-optab2,vex_motv-optab2   ; 124-126
        dc.w    vex_curv-optab2,vq_key_s-optab2,vs_clip-optab2    ; 127-129
        dc.w    vqt_name-optab2,vqt_fontinfo-optab2               ; 130-131

v_nop:  rts

; ---- parameter helpers (a1 contrl, a2 intin, a3 ptsin, a4 intout, a5 ptsout
;      are loaded by the entry; v_* hold them too)
; set #intout = d0
nint:   move.l  v_contrl,a0
        move.w  d0,8(a0)
        rts
; set #ptsout = d0
npts:   move.l  v_contrl,a0
        move.w  d0,4(a0)
        rts
; intout[0] = d0, #intout = 1
ret1:   move.l  v_intout,a0
        move.w  d0,(a0)
        moveq   #1,d0
        bra     nint

; colour index d0 -> valid index (out of range: 1)
colidx: cmp.w   #15,d0
        bls     .x
        moveq   #1,d0
.x      rts

; =============================================================================
; open / close
; =============================================================================
v_opnwk:
        lea     wstab,a6
        tst.w   W_USED(a6)
        bne     .again
        bsr     mouse_init
        lea     vpen,a0                 ; default palette
        lea     def_pen(pc),a1
        moveq   #16-1,d0
.p      move.b  (a1)+,(a0)+
        dbra    d0,.p
        lea     vrgb,a0
        lea     def_rgb(pc),a1
        moveq   #16*3-1,d0
.r      move.w  (a1)+,(a0)+
        dbra    d0,.r
        bsr     ws_init
        bsr     scr_clear
        bsr     load_wall               ; WALLPAPR.DAT, if there is one
.again  moveq   #1,d0
        move.l  v_contrl,a0
        move.w  d0,12(a0)
        bra     work_out

v_opnvwk:
        lea     wstab+WS_SIZE,a6
        moveq   #2,d1
.f      tst.w   W_USED(a6)
        beq     .got
        lea     WS_SIZE(a6),a6
        addq.w  #1,d1
        cmp.w   #NWS,d1
        bls     .f
        move.l  v_contrl,a0             ; none free
        clr.w   12(a0)
        rts
.got    move.l  v_contrl,a0
        move.w  d1,12(a0)
        bsr     ws_init
        bra     work_out

; attributes of a6 from intin[1..9]
ws_init:
        move.l  a6,a0
        moveq   #WS_SIZE/2-1,d0
.c      clr.w   (a0)+
        dbra    d0,.c
        move.l  v_intin,a2
        move.w  #1,W_USED(a6)
        move.w  #1,W_WMODE(a6)
        move.w  #1,W_LWIDTH(a6)
        move.w  #-1,W_UDSTY(a6)
        move.w  #9,W_MH(a6)
        move.w  #1,W_FPERIM(a6)
        move.w  #1,W_TFONT(a6)
        move.w  #9,W_TPT(a6)
        lea     W_UDPAT(a6),a0
        lea     def_udpat(pc),a1
        moveq   #16-1,d0
.u      move.w  (a1)+,(a0)+
        dbra    d0,.u
        move.w  2(a2),d0
        bsr     set_ltype
        move.w  4(a2),d0
        bsr     colidx
        move.w  d0,W_LCOL(a6)
        move.w  6(a2),d0
        bsr     set_mtype
        move.w  8(a2),d0
        bsr     colidx
        move.w  d0,W_MCOL(a6)
        move.w  12(a2),d0
        bsr     colidx
        move.w  d0,W_TCOL(a6)
        move.w  14(a2),d0
        bsr     set_interior
        move.w  16(a2),d0
        bsr     set_style
        move.w  18(a2),d0
        bsr     colidx
        move.w  d0,W_FCOL(a6)
        rts

; device description -> intout[0..44], ptsout[0..5]
work_out:
        move.l  v_intout,a0
        lea     dev_tab(pc),a1
        moveq   #45-1,d0
.d      move.w  (a1)+,(a0)+
        dbra    d0,.d
        move.l  v_ptsout,a0
        lea     siz_tab(pc),a1
        moveq   #12-1,d0
.s      move.w  (a1)+,(a0)+
        dbra    d0,.s
        moveq   #45,d0
        bsr     nint
        bsr     nfaces                  ; faces: the system font + loaded
        move.l  v_intout,a0
        move.w  d0,10*2(a0)
        moveq   #6,d0
        bra     npts

v_clswk:
        bsr     hide_c
        lea     wstab,a0                ; closes every workstation
        move.w  #NWS*WS_SIZE/2-1,d0
.c      clr.w   (a0)+
        dbra    d0,.c
        rts

v_clsvwk:
        cmp.l   #wstab,a6
        beq     .x
        clr.w   W_USED(a6)
.x      rts

; extended inquire: intin[0] = 0 like v_opnwk, 1 = more
vq_extnd:
        tst.w   (a2)
        beq     work_out
        move.l  v_intout,a0
        lea     inq_tab(pc),a1
        moveq   #45-1,d0
.d      move.w  (a1)+,(a0)+
        dbra    d0,.d
        move.l  v_intout,a0
        move.w  W_CLIP(a6),19*2(a0)
        moveq   #45,d0
        bsr     nint
        move.l  v_ptsout,a0             ; clipping rectangle
        movem.w clx1,d0-d3
        movem.w d0-d3,(a0)
        clr.l   8(a0)
        clr.l   12(a0)
        clr.l   16(a0)
        moveq   #6,d0
        bra     npts

v_clrwk:
        bsr     hide_c
        bsr     scr_clear
        moveq   #1,d0
        bra     show_c

; whole screen to pen of colour 0
scr_clear:
        movem.l d0-d1/a0,-(sp)
        moveq   #0,d0
        move.b  vpen,d0
        add.w   d0,d0
        move.w  penw(pc,d0.w),d0
        move.w  d0,d1
        swap    d0
        move.w  d1,d0
        lea     SCREEN,a0
        move.w  #32768/16-1,d1
.c      move.l  d0,(a0)+
        move.l  d0,(a0)+
        move.l  d0,(a0)+
        move.l  d0,(a0)+
        dbra    d1,.c
        movem.l (sp)+,d0-d1/a0
        rts

; pen -> screen word
penw:   dc.w    $FFFF,$00FF,$FF00,$0000

; =============================================================================
; escapes: the text console on the same screen
; =============================================================================
v_escape:
        move.w  10(a1),d0
        cmp.w   #1000,d0                ; private escapes (gemvdi_wall.s)
        bhs     esc_wall
        cmp.w   #1,d0
        bne     .e2
        move.l  v_intout,a0             ; 1: rows, columns
        move.w  #ROWS,(a0)+
        move.w  #COLS,(a0)
        moveq   #2,d0
        bra     nint
.e2     cmp.w   #2,d0                   ; 2: exit alpha mode
        bne     .e3
        bsr     cursor_off
        bra     v_clrwk
.e3     cmp.w   #3,d0                   ; 3: enter alpha mode
        bne     .e4
        bsr     cls
        clr.w   cur_x
        clr.w   cur_y
        rts
.e4     cmp.w   #12,d0                  ; 12: text
        bne     .e11
        move.w  6(a1),d1
        bra     .te
.tl     move.w  (a2)+,d0
        bsr     conout
.te     dbra    d1,.tl
        rts
.e11    cmp.w   #11,d0                  ; 11: cursor to row, column (1..)
        bne     .e15
        move.w  (a2),d0
        subq.w  #1,d0
        move.w  d0,cur_y
        move.w  2(a2),d0
        subq.w  #1,d0
        move.w  d0,cur_x
        rts
.e15    cmp.w   #15,d0                  ; 15: where is the cursor
        bne     .ec
        move.l  v_intout,a0
        move.w  cur_y,d0
        addq.w  #1,d0
        move.w  d0,(a0)+
        move.w  cur_x,d0
        addq.w  #1,d0
        move.w  d0,(a0)
        moveq   #2,d0
        bra     nint
.ec     lea     esc_codes(pc),a0        ; 4..10, 13, 14: ESC sequences
        cmp.w   #14,d0
        bhi     .x
        move.b  -4(a0,d0.w),d1
        beq     .x
        moveq   #27,d0
        bsr     conout
        move.b  d1,d0
        bra     conout
.x      rts
esc_codes:
        dc.b    'A','B','C','D','H','J','K',0,0,'p','q'
        even                    ; 4 up 5 down 6 right 7 left 8 home 9 eos
                                ; 10 eol 13/14 reverse on/off

; =============================================================================
; attributes
; =============================================================================
set_ltype:
        subq.w  #1,d0
        cmp.w   #6,d0
        bls     .ok
        moveq   #0,d0
.ok     addq.w  #1,d0
        move.w  d0,W_LTYPE(a6)
        rts
vsl_type:
        move.w  (a2),d0
        bsr     set_ltype
        bra     ret1
vsl_width:
        move.w  (a3),d0                 ; widths 1 and 3, 5 ... as asked
        bgt     .p
        moveq   #1,d0
.p      cmp.w   #15,d0
        bls     .q
        moveq   #15,d0
.q      bset    #0,d0
        move.w  d0,W_LWIDTH(a6)
        move.l  v_ptsout,a0
        move.w  d0,(a0)+
        clr.w   (a0)
        moveq   #1,d0
        bra     npts
vsl_color:
        move.w  (a2),d0
        bsr     colidx
        move.w  d0,W_LCOL(a6)
        bra     ret1
vsl_ends:
        move.w  (a2),W_LBEG(a6)
        move.w  2(a2),W_LEND(a6)
        rts
vsl_udsty:
        move.w  (a2),W_UDSTY(a6)
        rts
set_mtype:
        subq.w  #1,d0
        cmp.w   #5,d0
        bls     .ok
        moveq   #2,d0
.ok     addq.w  #1,d0
        move.w  d0,W_MTYPE(a6)
        rts
vsm_type:
        move.w  (a2),d0
        bsr     set_mtype
        bra     ret1
vsm_height:
        move.w  2(a3),d0
        cmp.w   #3,d0
        bge     .a
        moveq   #3,d0
.a      cmp.w   #64,d0
        ble     .b
        moveq   #64,d0
.b      move.w  d0,W_MH(a6)
        move.l  v_ptsout,a0
        move.w  d0,(a0)+
        move.w  d0,(a0)
        moveq   #1,d0
        bra     npts
vsm_color:
        move.w  (a2),d0
        bsr     colidx
        move.w  d0,W_MCOL(a6)
        bra     ret1
vst_color:
        move.w  (a2),d0
        bsr     colidx
        move.w  d0,W_TCOL(a6)
        bra     ret1
vst_effects:
        move.w  (a2),d0
        and.w   #$1F,d0
        move.w  d0,W_TEFF(a6)
        bra     ret1
vst_alignment:
        move.w  (a2),d0
        cmp.w   #2,d0
        bls     .h
        moveq   #0,d0
.h      move.w  d0,W_THAL(a6)
        move.w  2(a2),d1
        cmp.w   #5,d1
        bls     .v
        moveq   #0,d1
.v      move.w  d1,W_TVAL(a6)
        move.l  v_intout,a0
        move.w  d0,(a0)+
        move.w  d1,(a0)
        moveq   #2,d0
        bra     nint
set_interior:
        cmp.w   #4,d0
        bls     .ok
        moveq   #0,d0
.ok     move.w  d0,W_FINT(a6)
        rts
vsf_interior:
        move.w  (a2),d0
        bsr     set_interior
        bra     ret1
set_style:
        tst.w   d0
        bgt     .p
        moveq   #1,d0
.p      cmp.w   #24,d0
        bls     .ok
        moveq   #1,d0
.ok     move.w  d0,W_FSTYLE(a6)
        rts
vsf_style:
        move.w  (a2),d0
        bsr     set_style
        bra     ret1
vsf_color:
        move.w  (a2),d0
        bsr     colidx
        move.w  d0,W_FCOL(a6)
        bra     ret1
vsf_perimeter:
        move.w  (a2),d0
        sne     d0
        and.w   #1,d0
        move.w  d0,W_FPERIM(a6)
        bra     ret1
vsf_udpat:
        lea     W_UDPAT(a6),a0
        moveq   #16-1,d0
.c      move.w  (a2)+,(a0)+
        dbra    d0,.c
        rts
vswr_mode:
        move.w  (a2),d0
        subq.w  #1,d0
        cmp.w   #3,d0
        bls     .ok
        moveq   #0,d0
.ok     addq.w  #1,d0
        move.w  d0,W_WMODE(a6)
        bra     ret1
vsin_mode:
        move.w  (a2),d1                 ; device 1..4
        subq.w  #1,d1
        cmp.w   #3,d1
        bhi     .x
        add.w   d1,d1
        move.w  2(a2),d0
        move.w  d0,W_INMODE(a6,d1.w)
        bra     ret1
.x      rts
vqin_mode:
        move.w  (a2),d1
        subq.w  #1,d1
        cmp.w   #3,d1
        bhi     .x
        add.w   d1,d1
        move.w  W_INMODE(a6,d1.w),d0
        bra     ret1
.x      rts
vs_clip:
        move.w  (a2),W_CLIP(a6)
        movem.w (a3),d0-d3
        cmp.w   d0,d2
        bge     .a
        exg     d0,d2
.a      cmp.w   d1,d3
        bge     .b
        exg     d1,d3
.b      movem.w d0-d3,W_CX1(a6)
        rts

; ---- colours: vs_color maps the RGB (0..1000) to the nearest QL colour
vs_color:
        move.w  (a2),d0
        cmp.w   #15,d0
        bhi     .x
        lea     vrgb,a0
        move.w  d0,d1
        mulu    #6,d1
        add.w   d1,a0
        move.w  2(a2),(a0)+
        move.w  4(a2),(a0)+
        move.w  6(a2),(a0)+
        moveq   #3,d1                   ; pen: bit 0 = no green, 1 = no red
        cmp.w   #500,4(a2)
        blt     .g
        bclr    #0,d1
.g      cmp.w   #500,2(a2)
        blt     .r
        bclr    #1,d1
.r      lea     vpen,a0
        move.b  d1,0(a0,d0.w)
.x      rts
vq_color:
        move.w  (a2),d0
        cmp.w   #15,d0
        bhi     .bad
        move.l  v_intout,a0
        move.w  d0,(a0)+
        tst.w   2(a2)
        bne     .act
        lea     vrgb,a1                 ; as set
        mulu    #6,d0
        add.w   d0,a1
        move.w  (a1)+,(a0)+
        move.w  (a1)+,(a0)+
        move.w  (a1)+,(a0)+
        bra     .n
.act    lea     vpen,a1                 ; as shown
        moveq   #0,d1
        move.b  0(a1,d0.w),d1
        clr.w   (a0)
        btst    #1,d1
        bne     .ar
        move.w  #1000,(a0)
.ar     clr.w   2(a0)
        btst    #0,d1
        bne     .ag
        move.w  #1000,2(a0)
.ag     clr.w   4(a0)
.n      moveq   #4,d0
        bra     nint
.bad    move.l  v_intout,a0
        move.w  #-1,(a0)
        moveq   #1,d0
        bra     nint

; ---- inquiries
vql_attr:
        move.l  v_intout,a0
        move.w  W_LTYPE(a6),(a0)+
        move.w  W_LCOL(a6),(a0)+
        move.w  W_WMODE(a6),(a0)+
        move.w  W_LBEG(a6),(a0)+
        move.w  W_LEND(a6),(a0)+
        moveq   #5,d0
        bsr     nint
        move.l  v_ptsout,a0
        move.w  W_LWIDTH(a6),(a0)+
        clr.w   (a0)
        moveq   #1,d0
        bra     npts
vqm_attr:
        move.l  v_intout,a0
        move.w  W_MTYPE(a6),(a0)+
        move.w  W_MCOL(a6),(a0)+
        move.w  W_WMODE(a6),(a0)+
        moveq   #3,d0
        bsr     nint
        move.l  v_ptsout,a0
        move.w  W_MH(a6),(a0)+
        move.w  W_MH(a6),(a0)
        moveq   #1,d0
        bra     npts
vqf_attr:
        move.l  v_intout,a0
        move.w  W_FINT(a6),(a0)+
        move.w  W_FCOL(a6),(a0)+
        move.w  W_FSTYLE(a6),(a0)+
        move.w  W_WMODE(a6),(a0)+
        move.w  W_FPERIM(a6),(a0)+
        moveq   #5,d0
        bra     nint

vq_key_s:
        moveq   #0,d0
        move.b  kb_mods,d1              ; 4 shift 2 ctrl 1 alt
        btst    #2,d1
        beq     .c
        or.b    #3,d0
.c      btst    #1,d1
        beq     .a
        or.b    #4,d0
.a      btst    #0,d1
        beq     .x
        or.b    #8,d0
.x      bra     ret1

; =============================================================================
; drawing set up: colour, writing mode, pattern
; =============================================================================
; d0 = colour index -> fgw, bgw (screen words), pmode (writing mode routine)
set_draw:
        movem.l d0-d1/a0-a1,-(sp)
        lea     vpen,a0
        lea     penw(pc),a1
        and.w   #15,d0
        moveq   #0,d1
        move.b  0(a0,d0.w),d1
        add.w   d1,d1
        move.w  0(a1,d1.w),fgw
        move.b  (a0),d1
        add.w   d1,d1
        move.w  0(a1,d1.w),bgw
        move.w  W_WMODE(a6),d0
        subq.w  #1,d0
        and.w   #3,d0
        lsl.w   #2,d0
        move.l  pmodes(pc,d0.w),pmode
        movem.l (sp)+,d0-d1/a0-a1
        rts
pmodes: dc.l    pm_rep,pm_tr,pm_xor,pm_rtr

; writing mode routines: a0 = screen word, d0 = mask, d1 = pattern bits
; (both bytes the same, 1 = foreground). d0-d2 destroyed.
pm_rep: move.w  fgw,d2
        and.w   d1,d2
        not.w   d1
        and.w   bgw,d1
        or.w    d1,d2
        and.w   d0,d2
        not.w   d0
        and.w   (a0),d0
        or.w    d2,d0
        move.w  d0,(a0)
        rts
pm_rtr: not.w   d1
pm_tr:  and.w   d1,d0
        move.w  fgw,d2
        and.w   d0,d2
        not.w   d0
        and.w   (a0),d0
        or.w    d2,d0
        move.w  d0,(a0)
        rts
pm_xor: and.w   d1,d0
        eor.w   d0,(a0)
        rts

; fill pattern of a6 -> patp (16 words)
set_fpat:
        movem.l d0/a0,-(sp)
        move.w  W_FINT(a6),d0
        lea     pat_hollow(pc),a0
        beq     .x
        lea     pat_solid(pc),a0
        subq.w  #1,d0
        beq     .x
        lea     W_UDPAT(a6),a0
        subq.w  #3,d0
        beq     .x
        lea     pat_tab,a0
        tst.w   d0
        bmi     .st
        lea     hat_tab,a0
        move.w  W_FSTYLE(a6),d0
        cmp.w   #12,d0
        bls     .s
        moveq   #1,d0
        bra     .s
.st     move.w  W_FSTYLE(a6),d0
.s      subq.w  #1,d0
        lsl.w   #5,d0
        add.w   d0,a0
.x      move.l  a0,patp
        movem.l (sp)+,d0/a0
        rts
pat_hollow:
        dcb.w   16,0
pat_solid:
        dcb.w   16,$FFFF

; =============================================================================
; horizontal span: d0 = x1, d1 = x2, d2 = y, d3 = pattern word (pixel x uses
; bit 15 - (x & 15)); clipped; writing mode pmode, colours fgw/bgw
; =============================================================================
hspan:  movem.l d0-d7/a0-a3,-(sp)
        cmp.w   cly1,d2
        blt     .x
        cmp.w   cly2,d2
        bgt     .x
        cmp.w   d0,d1
        bge     .o
        exg     d0,d1
.o      cmp.w   clx1,d0
        bge     .a
        move.w  clx1,d0
.a      cmp.w   clx2,d1
        ble     .b
        move.w  clx2,d1
.b      cmp.w   d0,d1
        blt     .x
        lea     SCREEN,a0
        mulu    #SCRB,d2
        add.l   d2,a0
        move.w  d3,d6                   ; d6 = bits for even groups
        lsr.w   #8,d6
        DBL     d6,d2
        moveq   #0,d7                   ; d7 = bits for odd groups
        move.b  d3,d7
        DBL     d7,d2
        move.w  d0,d4                   ; left mask
        and.w   #7,d4
        move.w  #$FF,d3
        lsr.w   d4,d3
        move.w  d1,d2                   ; right mask
        and.w   #7,d2
        addq.w  #1,d2
        move.w  #$FF00,d4
        lsr.w   d2,d4
        and.w   #$FF,d4
        lsr.w   #3,d0
        lsr.w   #3,d1
        move.w  d1,d5
        sub.w   d0,d5                   ; groups - 1
        btst    #0,d0
        beq     .ev
        exg     d6,d7
.ev     add.w   d0,d0
        add.w   d0,a0
        move.l  pmode,a1
        tst.w   d5
        bne     .multi
        and.w   d4,d3
        DBL     d3,d2
        move.w  d3,d0
        move.w  d6,d1
        jsr     (a1)
        bra     .x
.multi  DBL     d3,d2
        move.w  d3,d0
        move.w  d6,d1
        jsr     (a1)
        addq.l  #2,a0
        exg     d6,d7
        subq.w  #2,d5
        bmi     .last
        cmp.l   #pm_rep,a1
        beq     .fast
.mid    moveq   #-1,d0
        move.w  d6,d1
        jsr     (a1)
        addq.l  #2,a0
        exg     d6,d7
        dbra    d5,.mid
        bra     .last
.fast   move.w  d6,a2                   ; replace: whole words
        move.w  d7,a3
        move.w  fgw,d0
        move.w  bgw,d1
        move.w  d6,d2
        and.w   d0,d2
        not.w   d6
        and.w   d1,d6
        or.w    d2,d6
        move.w  d7,d2
        and.w   d0,d2
        not.w   d7
        and.w   d1,d7
        or.w    d2,d7
.fl     move.w  d6,(a0)+
        exg     d6,d7
        exg     a2,a3
        dbra    d5,.fl
        move.w  a2,d6
.last   DBL     d4,d2
        move.w  d4,d0
        move.w  d6,d1
        jsr     (a1)
.x      movem.l (sp)+,d0-d7/a0-a3
        rts

; rectangle d0-d3 = x1 y1 x2 y2 (any order) with the fill pattern patp
fill_rect:
        movem.l d0-d4/a0,-(sp)
        cmp.w   d0,d2
        bge     .a
        exg     d0,d2
.a      cmp.w   d1,d3
        bge     .b
        exg     d1,d3
.b      cmp.w   cly1,d1
        bge     .c
        move.w  cly1,d1
.c      cmp.w   cly2,d3
        ble     .d
        move.w  cly2,d3
.d      move.w  d2,d4                   ; d0 x1 d4 x2 d1 y d3 y2
        move.l  patp,a0
.l      cmp.w   d3,d1
        bgt     .x
        movem.w d0-d1/d3-d4,-(sp)
        move.w  d1,d2
        and.w   #15,d2
        add.w   d2,d2
        move.w  0(a0,d2.w),d3
        move.w  d1,d2
        move.w  d4,d1
        bsr     hspan
        movem.w (sp)+,d0-d1/d3-d4
        addq.w  #1,d1
        bra     .l
.x      movem.l (sp)+,d0-d4/a0
        rts

; =============================================================================
; lines
; =============================================================================
; line style of a6 -> lpat
set_lstyle:
        move.w  W_LTYPE(a6),d0
        cmp.w   #7,d0
        bne     .p
        move.w  W_UDSTY(a6),lpat
        rts
.p      subq.w  #1,d0
        add.w   d0,d0
        move.w  line_sty(pc,d0.w),lpat
        rts
line_sty:
        dc.w    $FFFF,$FFF0,$C0C0,$FF18,$FF00,$F191

; line d0,d1 -> d2,d3, clipped, style lpat (rotates), pmode, fgw/bgw
line:   movem.l d0-d7/a0-a2,-(sp)
        ; ---- Cohen-Sutherland
.cs     bsr     outcode                 ; d4 = code of (d0,d1)
        exg     d0,d2
        exg     d1,d3
        move.w  d4,d5
        bsr     outcode                 ; d4 = code of (d2,d3) (now in d0,d1)
        exg     d0,d2
        exg     d1,d3
        move.w  d4,d6                   ; d5 = p1, d6 = p2
        move.w  d5,d7
        or.w    d6,d7
        beq     .draw
        move.w  d5,d7
        and.w   d6,d7
        bne     .x
        tst.w   d5                      ; move an outside point
        bne     .p1
        exg     d0,d2
        exg     d1,d3
        move.w  d6,d5
.p1     ; (d0,d1) outside with code d5, (d2,d3) the other end
        btst    #2,d5
        beq     .nt
        move.w  cly1,d7
        bra     .hy
.nt     btst    #3,d5
        beq     .nb
        move.w  cly2,d7
.hy     move.w  d2,d4                   ; x = x1 + (x2-x1)*(yc-y1)/(y2-y1)
        sub.w   d0,d4
        move.w  d7,a0
        sub.w   d1,d7
        muls    d7,d4
        move.w  d3,d7
        sub.w   d1,d7
        divs    d7,d4
        add.w   d4,d0
        move.w  a0,d1
        bra     .cs
.nb     btst    #0,d5
        beq     .nl
        move.w  clx1,d7
        bra     .hx
.nl     move.w  clx2,d7
.hx     move.w  d3,d4                   ; y = y1 + (y2-y1)*(xc-x1)/(x2-x1)
        sub.w   d1,d4
        move.w  d7,a0
        sub.w   d0,d7
        muls    d7,d4
        move.w  d2,d7
        sub.w   d0,d7
        divs    d7,d4
        add.w   d4,d1
        move.w  a0,d0
        bra     .cs
        ; ---- Bresenham
.draw   move.l  pmode,a2
        move.w  lpat,d7
        moveq   #1,d4                   ; sx
        sub.w   d0,d2                   ; dx
        bpl     .dxp
        neg.w   d2
        moveq   #-1,d4
.dxp    moveq   #1,d5                   ; sy
        sub.w   d1,d3
        bpl     .dyp
        neg.w   d3
        moveq   #-1,d5
.dyp    swap    d4                      ; d4 = sx.w : err.w
        swap    d5                      ; d5 = sy.w : count
        cmp.w   d3,d2
        blo     .steep
        move.w  d2,d4
        lsr.w   #1,d4                   ; err
        move.w  d2,d5                   ; count
.xl     bsr     .plot
        sub.w   d3,d4
        bpl     .xn
        add.w   d2,d4
        swap    d5
        add.w   d5,d1
        swap    d5
.xn     swap    d4
        add.w   d4,d0
        swap    d4
        dbra    d5,.xl
        bra     .done
.steep  move.w  d3,d4
        lsr.w   #1,d4
        move.w  d3,d5
.yl     bsr     .plot
        sub.w   d2,d4
        bpl     .yn
        add.w   d3,d4
        swap    d4
        add.w   d4,d0
        swap    d4
.yn     swap    d5
        add.w   d5,d1
        swap    d5
        dbra    d5,.yl
.done   move.w  d7,lpat
.x      movem.l (sp)+,d0-d7/a0-a2
        rts
.plot   movem.l d0-d2,-(sp)             ; (d0,d1) with the next style bit
        lea     SCREEN,a0
        move.w  d1,d2
        mulu    #SCRB,d2
        add.l   d2,a0
        move.w  d0,d2
        lsr.w   #3,d2
        add.w   d2,d2
        add.w   d2,a0
        and.w   #7,d0
        add.w   d0,d0
        move.w  bitw(pc,d0.w),d0
        moveq   #0,d1
        rol.w   #1,d7
        bcc     .p0
        moveq   #-1,d1
.p0     jsr     (a2)
        movem.l (sp)+,d0-d2
        rts

bitw:   dc.w    $8080,$4040,$2020,$1010,$0808,$0404,$0202,$0101

; d4 = outcode of (d0,d1): 1 left 2 right 4 above 8 below
outcode:
        moveq   #0,d4
        cmp.w   clx1,d0
        bge     .a
        moveq   #1,d4
.a      cmp.w   clx2,d0
        ble     .b
        moveq   #2,d4
.b      cmp.w   cly1,d1
        bge     .c
        addq.w  #4,d4
.c      cmp.w   cly2,d1
        ble     .d
        addq.w  #8,d4
.d      rts

; polyline of d2 points at (a0), line attributes already set up (set_draw,
; lpat). Wide lines (lwidth > 1) are drawn as several parallel lines.
polyline:
        movem.l d0-d7/a0,-(sp)
        subq.w  #2,d2
        bmi     .x
        move.w  d2,d6
.l      movem.w (a0),d0-d3
        addq.l  #4,a0
        move.w  W_LWIDTH(a6),d7
        cmp.w   #1,d7
        bne     .wide
        bsr     line
        bra     .n
.wide   bsr     wide_line
.n      dbra    d6,.l
.x      movem.l (sp)+,d0-d7/a0
        rts

; wide line: parallel copies of the line, offset across its main direction
wide_line:
        movem.l d0-d7,-(sp)
        move.w  d2,d6
        sub.w   d0,d6
        bpl     .a
        neg.w   d6
.a      move.w  d3,d4
        sub.w   d1,d4
        bpl     .b
        neg.w   d4
.b      move.w  W_LWIDTH(a6),d5
        lsr.w   #1,d5                   ; half width
        move.w  d5,d7
        neg.w   d7                      ; offset -h .. +h
.l      movem.l d0-d3,-(sp)
        cmp.w   d4,d6
        blo     .v
        add.w   d7,d1                   ; mostly horizontal: move in y
        add.w   d7,d3
        bra     .d
.v      add.w   d7,d0
        add.w   d7,d2
.d      move.w  lpat,-(sp)
        bsr     line
        move.w  (sp)+,lpat
        movem.l (sp)+,d0-d3
        addq.w  #1,d7
        cmp.w   d5,d7
        ble     .l
        movem.l (sp)+,d0-d7
        rts

; ---- v_pline: ptsin points
v_pline:
        bsr     mouse_off_if
        move.w  W_LCOL(a6),d0
        bsr     set_draw
        bsr     set_lstyle
        move.w  2(a1),d2
        cmp.w   #MAXPTS,d2
        bls     .n
        move.w  #MAXPTS,d2
.n      move.l  a3,a0
        bsr     polyline
        bra     mouse_on_if

; mouse off while drawing when the cursor is shown and the caller did not
; hide it (the AES always does, plain VDI programs may not)
mouse_off_if:
        tst.w   hide_cnt
        bne     .x
        st      m_auto
        bra     hide_c
.x      rts
mouse_on_if:
        tst.b   m_auto
        beq     .x
        clr.b   m_auto
        moveq   #1,d0
        bra     show_c
.x      rts

; =============================================================================
; markers
; =============================================================================
v_pmarker:
        bsr     mouse_off_if
        move.w  W_MCOL(a6),d0
        bsr     set_draw
        move.w  #$FFFF,lpat
        move.w  2(a1),d7
        subq.w  #1,d7
        bmi     .x
        move.l  a3,a4
.l      movem.w (a4)+,d0-d1
        bsr     marker
        dbra    d7,.l
.x      bra     mouse_on_if

; marker at d0,d1 of type W_MTYPE, size W_MH
marker: movem.l d0-d7/a0,-(sp)
        move.w  W_MTYPE(a6),d2
        subq.w  #1,d2
        bne     .shape
        move.w  d0,d2                   ; dot
        move.w  d1,d3
        bsr     line
        bra     .x
.shape  add.w   d2,d2
        lea     mk_tab(pc),a0
        add.w   0(a0,d2.w),a0
        move.w  W_MH(a6),d6             ; scale: size / 2 per unit of 4
        move.w  d0,d4
        move.w  d1,d5
.seg    move.b  (a0)+,d0
        cmp.b   #$7F,d0
        beq     .x
        ext.w   d0
        move.b  (a0)+,d1
        ext.w   d1
        move.b  (a0)+,d2
        ext.w   d2
        move.b  (a0)+,d3
        ext.w   d3
        muls    d6,d0
        asr.w   #3,d0
        muls    d6,d1
        asr.w   #3,d1
        muls    d6,d2
        asr.w   #3,d2
        muls    d6,d3
        asr.w   #3,d3
        add.w   d4,d0
        add.w   d5,d1
        add.w   d4,d2
        add.w   d5,d3
        bsr     line
        bra     .seg
.x      movem.l (sp)+,d0-d7/a0
        rts
mk_tab: dc.w    0,mk_plus-mk_tab,mk_star-mk_tab,mk_square-mk_tab
        dc.w    mk_cross-mk_tab,mk_dmnd-mk_tab
mk_plus:        dc.b    -4,0,4,0, 0,-4,0,4, $7F
mk_star:        dc.b    -4,0,4,0, 0,-4,0,4, -3,-3,3,3, -3,3,3,-3, $7F
mk_square:      dc.b    -4,-4,4,-4, 4,-4,4,4, 4,4,-4,4, -4,4,-4,-4, $7F
mk_cross:       dc.b    -4,-4,4,4, -4,4,4,-4, $7F
mk_dmnd:        dc.b    -4,0,0,-4, 0,-4,4,0, 4,0,0,4, 0,4,-4,0, $7F
        even

; =============================================================================
; filled areas
; =============================================================================
v_fillarea:
        move.w  2(a1),d2
        cmp.w   #MAXPTS,d2
        bls     .n
        move.w  #MAXPTS,d2
.n      move.l  a3,a0
        bsr     mouse_off_if
        bsr     fill_poly
        bra     mouse_on_if

; polygon of d2 points at (a0): fill with the fill attributes, then the
; outline when the perimeter is on
fill_poly:
        movem.l d0-d7/a0-a4,-(sp)
        cmp.w   #2,d2
        blt     .x
        move.w  W_FCOL(a6),d0
        bsr     set_draw
        bsr     set_fpat
        move.w  d2,d7                   ; points
        move.l  a0,a4
        ; y range
        move.w  #32767,d5
        move.w  #-32768,d6
        move.l  a4,a0
        move.w  d7,d0
        subq.w  #1,d0
.yr     move.w  2(a0),d1
        addq.l  #4,a0
        cmp.w   d5,d1
        bge     .y1
        move.w  d1,d5
.y1     cmp.w   d6,d1
        ble     .y2
        move.w  d1,d6
.y2     dbra    d0,.yr
        cmp.w   cly1,d5
        bge     .c1
        move.w  cly1,d5
.c1     cmp.w   cly2,d6
        ble     .scan
        move.w  cly2,d6
.scan   cmp.w   d6,d5
        bgt     .perim
        ; crossings of scan line d5 (sampled at y + 0.5)
        lea     v_xs,a3
        moveq   #0,d4                   ; count
        move.l  a4,a0
        move.w  d7,d0
        subq.w  #1,d0
.e      movem.w (a0),d1-d2              ; this point
        tst.w   d0
        bne     .nx
        movem.w (a4),a1-a2              ; last edge back to the first point
        bra     .gp
.nx     movem.w 4(a0),a1-a2
.gp     addq.l  #4,a0
        move.w  a2,d3                   ; d1,d2 = x1,y1  a1,d3 = x2,y2
        cmp.w   d2,d3
        beq     .en                     ; horizontal edge
        bgt     .ord
        exg     d2,d3                   ; y1 < y2
        exg     d1,a1
.ord    cmp.w   d2,d5                   ; y1 <= y < y2
        blt     .en
        cmp.w   d3,d5
        bge     .en
        movem.l d0/d5,-(sp)             ; x = x1 + (x2-x1)*(2(y-y1)+1)/(2(y2-y1))
        move.w  a1,d0
        sub.w   d1,d0                   ; x2 - x1
        sub.w   d2,d5
        add.w   d5,d5
        addq.w  #1,d5
        muls    d5,d0
        sub.w   d2,d3
        add.w   d3,d3
        divs    d3,d0
        add.w   d1,d0
        move.w  d0,(a3)+
        movem.l (sp)+,d0/d5
        addq.w  #1,d4
.en     dbra    d0,.e
        ; sort (insertion) and fill the pairs
        lea     v_xs,a0
        moveq   #1,d0
.so     cmp.w   d4,d0
        bge     .sd
        move.w  d0,d1
        add.w   d1,d1
        move.w  0(a0,d1.w),d2
.si     tst.w   d1
        beq     .sp
        cmp.w   -2(a0,d1.w),d2
        bge     .sp
        move.w  -2(a0,d1.w),0(a0,d1.w)
        subq.w  #2,d1
        bra     .si
.sp     move.w  d2,0(a0,d1.w)
        addq.w  #1,d0
        bra     .so
.sd     lsr.w   #1,d4
        subq.w  #1,d4
        bmi     .nexty
        move.l  patp,a1
        move.w  d5,d2
        and.w   #15,d2
        add.w   d2,d2
        move.w  0(a1,d2.w),d3
        move.w  d5,d2
.fp     move.w  (a0)+,d0
        move.w  (a0)+,d1
        bsr     hspan
        dbra    d4,.fp
.nexty  addq.w  #1,d5
        bra     .scan
.perim  tst.w   W_FPERIM(a6)
        beq     .x
        move.w  #$FFFF,lpat
        move.l  a4,a0
        move.w  d7,d2
        bsr     polyline
        move.w  d7,d0                   ; closing edge
        subq.w  #1,d0
        lsl.w   #2,d0
        movem.w 0(a4,d0.w),d0-d1
        movem.w (a4),d2-d3
        bsr     line
.x      movem.l (sp)+,d0-d7/a0-a4
        rts

; vr_recfl: rectangle in ptsin, fill attributes, no outline
vr_recfl:
        bsr     mouse_off_if
        tst.w   wall_on                 ; the desktop (pattern 4, colour 4)
        beq     .std                    ; with a wallpaper set
        cmp.w   #2,W_FINT(a6)
        bne     .std
        cmp.w   #4,W_FSTYLE(a6)
        bne     .std
        cmp.w   #4,W_FCOL(a6)
        bne     .std
        movem.w (a3),d0-d3
        lea     wall_rows,a1
        bsr     tile_fill
        bra     mouse_on_if
.std    move.w  W_FCOL(a6),d0
        bsr     set_draw
        bsr     set_fpat
        movem.w (a3),d0-d3
        bsr     fill_rect
        bra     mouse_on_if

; v_get_pixel: intout[0] = pen, intout[1] = colour index
v_get_pixel:
        movem.w (a3),d0-d1
        bsr     get_pen
        move.l  v_intout,a0
        move.w  d2,(a0)
        lea     vpen,a1                 ; first index shown with this pen
        moveq   #0,d0
.f      cmp.b   0(a1,d0.w),d2
        beq     .g
        addq.w  #1,d0
        cmp.w   #16,d0
        blo     .f
        moveq   #0,d0
.g      move.w  d0,2(a0)
        moveq   #2,d0
        bra     nint

; pen of pixel d0,d1 -> d2 (out of the screen: 0)
get_pen:
        movem.l d0-d1/a0,-(sp)
        moveq   #0,d2
        cmp.w   #VXMAX,d0
        bhi     .x
        cmp.w   #VYMAX,d1
        bhi     .x
        lea     SCREEN,a0
        mulu    #SCRB,d1
        add.l   d1,a0
        move.w  d0,d1
        lsr.w   #3,d1
        add.w   d1,d1
        add.w   d1,a0
        not.w   d0
        and.w   #7,d0
        btst    d0,(a0)                 ; green: pen bit 0 = 0
        bne     .g
        addq.w  #1,d2
.g      btst    d0,1(a0)
        bne     .x
        addq.w  #2,d2
.x      movem.l (sp)+,d0-d1/a0
        rts

        include "gemvdi_text.s"
        include "gemvdi_font.s"
        include "gemvdi_wall.s"
        include "gemvdi_blit.s"
        include "gemvdi_mouse.s"
        include "gemvdi_gdp.s"

; =============================================================================
; tables
; =============================================================================
dev_tab:
        dc.w    VXMAX,VYMAX,0,254,381   ; size, exact, pixel size (um)
        dc.w    2,7,0,6,8,1,24,12,4,10  ; heights styles widths markers ...
                                        ; (4 colours: the AES takes the
                                        ;  number of planes from it)
        dc.w    1,2,3,4,5,6,7,8,9,10    ; GDPs
        dc.w    3,0,3,3,3,0,3,0,3,2     ; GDP attributes
        dc.w    1,0,1,0,4               ; colour, rotation, fill, cells, palette
        dc.w    2,1,1,1,2               ; locator valuator choice string, i/o
siz_tab:
        dc.w    5,4,5,7                 ; char width/height min, max
        dc.w    1,0,15,0                ; line width min, max
        dc.w    5,5,64,64               ; marker min, max
inq_tab:
        dc.w    4,4,$0F,0,2,0,10,1,0,4  ; screen, bkgd colours, effects, ..
        dc.w    2,1,0,0,MAXPTS,-1,2,0,0,0 ; planes 2, input, align, vertices
        dcb.w   25,0
def_pen:
        dc.b    0,3,1,2, 3,2,0,1, 0,3,1,2, 3,2,0,1
def_rgb:
        dc.w    1000,1000,1000, 0,0,0, 1000,0,0, 0,1000,0
        dc.w    0,0,1000, 0,1000,1000, 1000,1000,0, 1000,0,1000
        dc.w    752,752,752, 501,501,501, 1000,501,501, 501,1000,501
        dc.w    501,501,1000, 501,1000,1000, 1000,1000,501, 1000,501,1000
def_udpat:
        dc.w    $07E0,$0FF0,$1FD8,$1808,$1808,$1008,$1E78,$1348
        dc.w    $1108,$0810,$0B70,$0650,$07A0,$1E20,$1BC0,$1800
        include "gemvdi_tab.inc"
        even
