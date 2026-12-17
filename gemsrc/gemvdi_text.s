; =============================================================================
; gemvdi_text.s - VDI text: font table (built-in 6x6 and 6x10 cell fonts and
;                 the GEM .FNT fonts loaded by gemvdi_font.s), effects (bold,
;                 light, italic, underline), alignment, inquiries
; =============================================================================

; ---- the two built-in fonts: the first entries of fonttab
font_tmpl:
        dc.l    font6x6,0,name_sys
        dc.w    6,6,4,4,3,1,1,5,8       ; cell w h, top asc half desc bot, w, pt
        dc.w    1,0,255,1               ; face id, first, last ADE, form stride
        dc.w    1,1,$5555,$5555         ; bold, underline, light, italic
        dc.w    0                       ; no missing character
        dc.l    sysfont,0,name_sys
        dc.w    6,10,7,6,4,2,2,5,9
        dc.w    1,0,255,1
        dc.w    1,1,$5555,$5555
        dc.w    0
name_sys:
        dc.b    "System font",0
        dcb.b   20,0
        even

font_init:
        lea     fonttab,a0
        lea     font_tmpl(pc),a1
        moveq   #2*FT_SIZE/2-1,d0
.c      move.w  (a1)+,(a0)+
        dbra    d0,.c
        move.w  #2,font_n
        rts

; a5 = font of a6 (an entry that is gone after vst_unload_fonts: the system font)
cur_font:
        move.l  d0,-(sp)
        move.w  W_TFONT(a6),d0
        cmp.w   font_n,d0
        blo     .ok
        moveq   #1,d0
.ok     mulu    #FT_SIZE,d0
        lea     fonttab,a5
        add.l   d0,a5
        move.l  (sp)+,d0
        rts

; d0 = number of faces (different ids in fonttab)
nfaces:
        movem.l d1-d2/a0-a1,-(sp)
        moveq   #0,d0
        lea     fonttab,a0
        move.w  font_n,d1
        subq.w  #1,d1
.i      lea     fonttab,a1
.j      cmp.l   a0,a1
        beq     .new                    ; none before it with the same id
        move.w  FT_ID(a0),d2
        cmp.w   FT_ID(a1),d2
        beq     .next
        lea     FT_SIZE(a1),a1
        bra     .j
.new    addq.w  #1,d0
.next   lea     FT_SIZE(a0),a0
        dbra    d1,.i
        movem.l (sp)+,d1-d2/a0-a1
        rts

; d0 = face number (0..) -> a0 = its first fonttab entry, 0 if there is none
face_nth:
        movem.l d1-d2/a1,-(sp)
        lea     fonttab,a0
        move.w  font_n,d1
        subq.w  #1,d1
.i      lea     fonttab,a1
.j      cmp.l   a0,a1
        beq     .new
        move.w  FT_ID(a0),d2
        cmp.w   FT_ID(a1),d2
        beq     .next
        lea     FT_SIZE(a1),a1
        bra     .j
.new    subq.w  #1,d0
        bmi     .x
.next   lea     FT_SIZE(a0),a0
        dbra    d1,.i
        sub.l   a0,a0
.x      movem.l (sp)+,d1-d2/a1
        rts

; d0 = face id, d2 = wanted size, d3 = FT_PT (point size) or FT_TOP (height):
; the largest font of that face not above it, else the smallest. Sets W_TFONT
; and W_TPT of a6. d0 = 1 if the face exists (0: nothing changed)
select_font:
        movem.l d1-d7/a0-a1,-(sp)
        moveq   #0,d4                   ; best: largest not above
        moveq   #-1,d5                  ; its size
        moveq   #0,d6                   ; smallest
        move.w  #$7FFF,d7               ; its size
        lea     fonttab,a0
        move.w  font_n,d1
        mulu    #FT_SIZE,d1
        lea     fonttab,a1
        add.l   d1,a1                   ; end of the table
.l      cmp.l   a1,a0
        bhs     .e
        cmp.w   FT_ID(a0),d0
        bne     .n
        move.w  0(a0,d3.w),d1           ; its size
        cmp.w   d7,d1
        bhs     .nm
        move.w  d1,d7
        move.l  a0,d6
.nm     cmp.w   d2,d1
        bhi     .n
        cmp.w   d5,d1
        blt     .n
        move.w  d1,d5
        move.l  a0,d4
.n      lea     FT_SIZE(a0),a0
        bra     .l
.e      move.l  d4,d1
        bne     .set
        move.l  d6,d1
        beq     .none
.set    move.l  d1,a0
        sub.l   #fonttab,d1
        divu    #FT_SIZE,d1
        move.w  d1,W_TFONT(a6)
        move.w  FT_PT(a0),W_TPT(a6)
        moveq   #1,d0
        bra     .x
.none   moveq   #0,d0
.x      movem.l (sp)+,d1-d7/a0-a1
        rts

; ptsout = char width, height (top), cell width, height of the font of a6
font_size_out:
        bsr     cur_font
        move.l  v_ptsout,a0
        move.w  FT_W(a5),(a0)+
        move.w  FT_TOP(a5),(a0)+
        move.w  FT_CW(a5),(a0)+
        move.w  FT_CH(a5),(a0)+
        moveq   #2,d0
        bra     npts

vst_height:
        bsr     cur_font
        move.w  FT_ID(a5),d0
        move.w  2(a3),d2
        moveq   #FT_TOP,d3
        bsr     select_font
        bra     font_size_out

vst_point:
        bsr     cur_font
        move.w  FT_ID(a5),d0
        move.w  (a2),d2
        moveq   #FT_PT,d3
        bsr     select_font
        move.w  W_TPT(a6),d0
        bsr     ret1
        bra     font_size_out

; intin[0] = face id (unknown: the system font), keeps the point size
vst_font:
        move.w  (a2),d0
        move.w  W_TPT(a6),d2
        moveq   #FT_PT,d3
        bsr     select_font
        tst.w   d0
        bne     .ok
        moveq   #1,d0
        move.w  W_TPT(a6),d2
        moveq   #FT_PT,d3
        bsr     select_font
.ok     bsr     cur_font
        move.w  FT_ID(a5),d0
        bra     ret1

vst_rotation:
        moveq   #0,d0
        bra     ret1

; ---- character metrics
; d4.b = character, font a5 -> d6 = advance (with the bold widening),
; d3 = x of the glyph in the form (.FNT fonts)
char_w:
        moveq   #0,d3
        tst.l   FT_OFF(a5)
        bne     .fnt
        move.w  FT_CW(a5),d6
        bra     .b
.fnt    movem.l d2/a0,-(sp)
        move.w  d4,d2
        and.w   #$FF,d2
        move.w  FT_LAST(a5),d6
        sub.w   FT_FIRST(a5),d6
        addq.w  #1,d6                   ; number of characters
        sub.w   FT_FIRST(a5),d2
        blt     .miss
        cmp.w   d6,d2
        blt     .ok
.miss   tst.w   FT_MISS(a5)
        beq     .none
        move.w  d6,d2                   ; the extra "missing character"
.ok     add.w   d2,d2
        move.l  FT_OFF(a5),a0
        move.w  0(a0,d2.w),d3
        move.w  2(a0,d2.w),d6
        sub.w   d3,d6
        movem.l (sp)+,d2/a0
.b      tst.w   d6
        ble     .x
        btst    #0,W_TEFF+1(a6)         ; bold: wider
        beq     .x
        add.w   FT_THICK(a5),d6
.x      rts
.none   moveq   #0,d3                   ; no such character: no width
        moveq   #0,d6
        movem.l (sp)+,d2/a0
        rts

; d7 characters (words) at (a4), font a5 -> d2 = width
text_width:
        movem.l d3-d4/d6-d7/a4,-(sp)
        moveq   #0,d2
.l      move.w  (a4)+,d4
        bsr     char_w
        add.w   d6,d2
        subq.w  #1,d7
        bne     .l
        movem.l (sp)+,d3-d4/d6-d7/a4
        rts

vqt_extent:
        bsr     cur_font
        move.w  6(a1),d7
        move.l  a2,a4
        moveq   #0,d2
        tst.w   d7
        ble     .z
        bsr     text_width
.z      move.w  d2,d0
        move.w  FT_CH(a5),d1
        move.l  v_ptsout,a0
        clr.l   (a0)+
        move.w  d0,(a0)+
        clr.w   (a0)+
        move.w  d0,(a0)+
        move.w  d1,(a0)+
        clr.w   (a0)+
        move.w  d1,(a0)+
        moveq   #4,d0
        bra     npts

; intin[0] = character -> intout[0] = it (-1: not in the font), ptsout[0] = width
vqt_width:
        bsr     cur_font
        move.w  (a2),d4
        move.w  d4,d0
        cmp.w   FT_FIRST(a5),d4
        blt     .bad
        cmp.w   FT_LAST(a5),d4
        bgt     .bad
        bsr     char_w
        bra     .ok
.bad    moveq   #-1,d0
        moveq   #0,d6
.ok     bsr     ret1
        move.l  v_ptsout,a0
        move.w  d6,(a0)+
        clr.w   (a0)+
        clr.l   (a0)+
        clr.l   (a0)+
        moveq   #3,d0
        bra     npts

vqt_attr:
        bsr     cur_font
        move.l  v_intout,a0
        move.w  FT_ID(a5),(a0)+
        move.w  W_TCOL(a6),(a0)+
        clr.w   (a0)+
        move.w  W_THAL(a6),(a0)+
        move.w  W_TVAL(a6),(a0)+
        move.w  W_WMODE(a6),(a0)+
        moveq   #6,d0
        bsr     nint
        bra     font_size_out

; intin[0] = face number (1..) -> intout[0] = id, [1..32] = name
vqt_name:
        move.w  (a2),d0
        subq.w  #1,d0
        bmi     .bad
        bsr     face_nth
        move.l  a0,d1
        bne     .got
.bad    lea     fonttab,a0              ; unknown: the system font
.got    move.l  v_intout,a1
        move.w  FT_ID(a0),(a1)+
        move.l  FT_NAME(a0),a0
        moveq   #32-1,d0
.c      moveq   #0,d1
        move.b  (a0)+,d1
        move.w  d1,(a1)+
        dbra    d0,.c
        moveq   #33,d0
        bra     nint

vqt_fontinfo:
        bsr     cur_font
        move.l  v_intout,a0
        move.w  FT_FIRST(a5),(a0)+
        move.w  FT_LAST(a5),(a0)+
        moveq   #2,d0
        bsr     nint
        move.l  v_ptsout,a0
        move.w  FT_CW(a5),(a0)+         ; widest cell
        move.w  FT_BOT(a5),(a0)+        ; bottom line
        move.w  FT_THICK(a5),(a0)+      ; widening by bold
        move.w  FT_DESC(a5),(a0)+       ; descent line
        clr.w   (a0)+                   ; italic: left overhang
        move.w  FT_HALF(a5),(a0)+       ; half line
        clr.w   (a0)+                   ; italic: right overhang
        move.w  FT_ASC(a5),(a0)+        ; ascent line
        clr.w   (a0)+
        move.w  FT_TOP(a5),(a0)+        ; top line
        moveq   #5,d0
        bra     npts

sysfont:
        incbin  "sysfont.bin"           ; generated by tools/gembuild.py
        even

; ---- v_gtext: ptsin = position, intin = characters
v_gtext:
        bsr     mouse_off_if
        movem.w (a3),d0-d1
        move.l  a2,a4
        move.w  6(a1),d7
        bsr     text_draw
        bra     mouse_on_if

; text at d0,d1 (alignment of a6), d7 characters (words) at (a4)
text_draw:
        movem.l d0-d7/a0-a5,-(sp)
        tst.w   d7
        ble     .x
        move.w  d0,-(sp)
        move.w  W_TCOL(a6),d0
        bsr     set_draw
        move.w  (sp)+,d0
        bsr     cur_font
        bsr     text_width              ; d2 = width of the string
        move.w  W_THAL(a6),d3
        beq     .va
        subq.w  #1,d3
        bne     .right
        lsr.w   #1,d2
.right  sub.w   d2,d0
.va     move.w  W_TVAL(a6),d3           ; top of the cells -> d1
        move.w  FT_TOP(a5),d4
        subq.w  #1,d3
        bmi     .vs                     ; 0 base line
        bne     .v2
        sub.w   FT_HALF(a5),d4          ; 1 half line
        bra     .vs
.v2     subq.w  #1,d3
        bne     .v3
        sub.w   FT_ASC(a5),d4           ; 2 ascent line
        bra     .vs
.v3     subq.w  #1,d3
        bne     .v4
        add.w   FT_BOT(a5),d4           ; 3 bottom line
        bra     .vs
.v4     subq.w  #1,d3
        bne     .v5
        add.w   FT_DESC(a5),d4          ; 4 descent line
        bra     .vs
.v5     moveq   #0,d4                   ; 5 top line
.vs     sub.w   d4,d1
.l      move.w  (a4)+,d4
        cmp.w   clx2,d0
        bgt     .x
        bsr     char_w                  ; d6 advance, d3 glyph x
        move.w  d0,d2
        add.w   d6,d2
        add.w   #16,d2                  ; (italic overhang)
        cmp.w   clx1,d2
        blt     .n
        bsr     vdi_char
.n      add.w   d6,d0
        subq.w  #1,d7
        bne     .l
.x      movem.l (sp)+,d0-d7/a0-a5
        rts

; character d4 at d0 (left), d1 (top of the cell); font a5, advance d6 and
; glyph x in the form d3 (char_w). The rows go from the bottom one up so the
; italic offset (skew_tab) grows. A row is a long: up to 32 pixels wide
vdi_char:
        movem.l d0-d7/a0-a2,-(sp)
        tst.w   d6
        ble     .x
        move.w  W_TEFF(a6),d7
        ; glyph width -> mask of its pixels
        move.w  d6,d2
        btst    #0,d7
        beq     .nbw
        sub.w   FT_THICK(a5),d2
.nbw    cmp.w   #32,d2
        bls     .gw
        moveq   #32,d2
.gw     moveq   #32,d5
        sub.w   d2,d5
        moveq   #-1,d2
        lsl.l   d5,d2
        move.l  d2,vc_mask
        ; address of the bottom row, shift and stride
        move.w  FT_CH(a5),d5
        move.l  FT_DATA(a5),a0
        tst.l   FT_OFF(a5)
        bne     .fnt
        and.w   #$FF,d4
        mulu    d5,d4
        add.l   d4,a0                   ; glyph of the cell font
        clr.w   vc_sh
        move.w  #1,vc_str
        bra     .st
.fnt    move.w  d3,d4
        lsr.w   #3,d4
        add.w   d4,a0
        and.w   #7,d3
        move.w  d3,vc_sh
        move.w  FT_FW(a5),vc_str
.st     subq.w  #1,d5                   ; d5 = row of the bottom line
        move.w  d5,d4
        mulu    vc_str,d4
        add.l   d4,a0
        add.w   d5,d1                   ; y of the bottom row
        ; italic offsets
        btst    #2,d7
        beq     .noskew
        move.w  FT_SKEW(a5),d2
        moveq   #0,d4                   ; offset
        lea     skew_tab,a1
        move.w  d5,d3
.sk     move.b  d4,0(a1,d3.w)
        ror.w   #1,d2
        bcc     .sk1
        addq.w  #1,d4
.sk1    subq.w  #1,d3
        bpl     .sk
.noskew
.row    cmp.w   cly2,d1                 ; below the clip: skip
        bgt     .nxt
        cmp.w   cly1,d1                 ; above: done
        blt     .x
        moveq   #0,d3
        tst.l   FT_OFF(a5)
        bne     .f5
        move.b  (a0),d3                 ; cell font: 8 bits
        lsl.w   #8,d3
        swap    d3
        bra     .bits
.f5     move.b  (a0),d3                 ; 32 bits + 5th byte, shifted
        lsl.l   #8,d3
        move.b  1(a0),d3
        lsl.l   #8,d3
        move.b  2(a0),d3
        lsl.l   #8,d3
        move.b  3(a0),d3
        move.w  vc_sh,d4
        lsl.l   d4,d3
        neg.w   d4
        add.w   #8,d4
        moveq   #0,d2
        move.b  4(a0),d2
        lsr.w   d4,d2
        or.l    d2,d3
.bits   and.l   vc_mask,d3
        btst    #0,d7                   ; bold: smear to the right
        beq     .nb
        move.w  FT_THICK(a5),d2
        beq     .nb
        subq.w  #1,d2
        move.l  d3,d4
.bl     lsr.l   #1,d4
        or.l    d4,d3
        dbra    d2,.bl
.nb     btst    #1,d7                   ; light
        beq     .nl
        move.w  FT_LIGHT(a5),d2
        btst    #0,d1
        bne     .l1
        rol.w   #1,d2
.l1     move.w  d2,d4
        swap    d2
        move.w  d4,d2
        and.l   d2,d3
.nl     btst    #3,d7                   ; underline: under the base line
        beq     .nu
        move.w  d5,d2
        sub.w   FT_TOP(a5),d2
        ble     .nu
        cmp.w   FT_ULSZ(a5),d2
        bhi     .nu
        moveq   #-1,d3
.nu     moveq   #0,d4
        btst    #2,d7
        beq     .px
        lea     skew_tab,a1
        move.b  0(a1,d5.w),d4
.px     move.w  d6,d2
        cmp.w   #32,d2
        bls     .pw
        moveq   #32,d2
.pw     add.w   d4,d0
        move.l  d3,-(sp)                ; (first 16 pixels, then the rest)
        move.w  d2,-(sp)
        swap    d3
        cmp.w   #16,d2
        bls     .a
        moveq   #16,d2
.a      bsr     put_bits
        move.w  (sp)+,d2
        move.l  (sp)+,d3
        cmp.w   #16,d2
        bls     .nr
        sub.w   #16,d2
        add.w   #16,d0
        bsr     put_bits
        sub.w   #16,d0
.nr     sub.w   d4,d0
.nxt    sub.w   vc_str,a0
        subq.w  #1,d1
        subq.w  #1,d5
        bpl     .row
.x      movem.l (sp)+,d0-d7/a0-a2
        rts

; d2 pixels (1..16) at d0,d1 from the bits of d3 (bit 15 first), clipped
; horizontally (the caller checks y); pmode, fgw, bgw
put_bits:
        movem.l d0-d7/a0-a1,-(sp)
        move.w  #$FFFF,d4               ; mask of the d2 pixels
        moveq   #16,d5
        sub.w   d2,d5
        lsl.w   d5,d4
        move.w  clx1,d5                 ; left clip
        sub.w   d0,d5
        ble     .nl
        cmp.w   #16,d5
        bge     .x
        move.w  #$FFFF,d6
        lsr.w   d5,d6
        and.w   d6,d4
.nl     move.w  clx2,d5                 ; right clip
        sub.w   d0,d5
        bmi     .x
        cmp.w   #15,d5
        bge     .nr
        moveq   #15,d6
        sub.w   d5,d6
        move.w  #$FFFF,d5
        lsl.w   d6,d5
        and.w   d5,d4
.nr     lea     SCREEN,a0
        mulu    #SCRB,d1
        add.l   d1,a0
        move.w  d0,d5
        asr.w   #3,d5
        add.w   d5,d5
        add.w   d5,a0
        and.w   #7,d0
        swap    d4
        clr.w   d4
        lsr.l   d0,d4
        swap    d3
        clr.w   d3
        lsr.l   d0,d3
        move.l  pmode,a1
        moveq   #2,d7
.g      rol.l   #8,d4
        rol.l   #8,d3
        tst.b   d4
        beq     .s
        move.b  d4,d0
        DBL     d0,d2
        move.b  d3,d1
        DBL     d1,d2
        jsr     (a1)
.s      addq.l  #2,a0
        dbra    d7,.g
.x      movem.l (sp)+,d0-d7/a0-a1
        rts
