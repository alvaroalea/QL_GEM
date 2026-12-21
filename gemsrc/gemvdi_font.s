; =============================================================================
; gemvdi_font.s - loading GEM fonts (.FNT, 68000 byte order) for the VDI
;
; vst_load_fonts (119) reads ASSIGN.SYS from the root of the boot drive (the
; one GEM.PRG came from) and loads the fonts it names into the font pool
; (FONT_POOL bytes taken from the end of the TPA at start, see mem_init; no
; pool when there is little RAM: then no font is loaded). Each font gets an
; entry in fonttab (gemvdi_text.s). vst_unload_fonts (120) frees them all.
;
; ASSIGN.SYS, one entry per line:
;   ; comment
;   path = C:\FONTS\      where the fonts are (default: root of the boot drive)
;   FONT1.FNT             a font file (a leading word "font" is ignored)
;   01 SCREEN.SYS         lines starting with a digit (GDOS device drivers)
;                         are ignored
; =============================================================================

; ---- file access from inside the VDI (vst_load_fonts / ASSIGN.SYS / WALLPAPR.DAT)
; There is no GEMDOS: with QOS (QOS_PRESENT) these three call it; the phase 3
; test image has no QOS and every open fails (d0 < 0).
; a0 = path -> d0 = handle (< 0: error)
        ifd     QOS_PRESENT
gd_open:
        clr.w   -(sp)
        move.l  a0,-(sp)
        move.w  #$3D,-(sp)
        jsr     qos_call
        lea     8(sp),sp
        rts
; d0.w = handle, d1 = bytes, a0 = buffer -> d0 = bytes read (< 0: error)
gd_read:
        move.l  a0,-(sp)
        move.l  d1,-(sp)
        move.w  d0,-(sp)
        move.w  #$3F,-(sp)
        jsr     qos_call
        lea     12(sp),sp
        rts
; d0.w = handle
gd_close:
        move.w  d0,-(sp)
        move.w  #$3E,-(sp)
        jsr     qos_call
        addq.l  #4,sp
        rts
        else
gd_open:
        moveq   #-1,d0
        rts
gd_read:
        moveq   #-1,d0
        rts
gd_close:
        rts
        endif

; a0 = path, a1 = buffer, d1 = size -> d0 = bytes read (< 0: error)
; qos_call changes d0-d2/a0-a1 (the GEMDOS rule), so what has to survive goes on the
; stack; d1, d2 and a1 come back as they were (the callers use them)
read_file:
        movem.l d1-d2/a1,-(sp)          ; (sp) d1 = size, 4(sp) d2, 8(sp) a1 = buffer
        bsr     gd_open
        tst.l   d0
        bmi     .x
        move.w  d0,-(sp)                ; the handle: now 2(sp) d1, 10(sp) a1
        move.l  2(sp),d1
        move.l  10(sp),a0
        bsr     gd_read
        move.l  d0,-(sp)                ; the count
        move.w  4(sp),d0
        bsr     gd_close
        move.l  (sp)+,d0
        addq.l  #2,sp
.x      movem.l (sp)+,d1-d2/a1
        rts

; copies the string a2 to a0; leaves a0 at the NUL
strcpy: move.b  (a2)+,(a0)+
        bne     strcpy
        subq.l  #1,a0
        rts

; Z if the strings a0 and a1 are equal
streq:  move.b  (a0)+,d0
        cmp.b   (a1)+,d0
        bne     .n
        tst.b   d0
        bne     streq
.n      rts

; =============================================================================
vst_load_fonts:
        tst.w   font_tried
        bne     .ret
        move.w  #1,font_tried
        tst.l   font_pool_len
        beq     .ret
        bsr     load_assign
.ret    move.w  font_nload,d0
        bra     ret1

vst_unload_fonts:
        move.w  #2,font_n               ; only the built-in fonts
        clr.w   font_nload
        clr.w   font_tried
        clr.l   font_pool_use
        rts

; reads ASSIGN.SYS (at the end of the pool) and loads the fonts it names
load_assign:
        movem.l d0-d7/a0-a6,-(sp)
        move.l  font_pool_p,a1
        add.l   font_pool_len,a1
        lea     -2048(a1),a1            ; text buffer
        move.l  a1,a4
        lea     fnt_prefix,a0           ; "X:\" of the boot drive
        move.b  name_gem,(a0)+
        move.b  #':',(a0)+
        move.b  #'\',(a0)+
        clr.b   (a0)
        lea     fnt_path,a0
        lea     fnt_prefix,a2
        bsr     strcpy
        lea     s_assign(pc),a2
        bsr     strcpy
        lea     fnt_path,a0
        move.l  #2047,d1
        bsr     read_file
        tst.l   d0
        ble     .x
        clr.b   0(a4,d0.l)
        bsr     parse_assign
.x      movem.l (sp)+,d0-d7/a0-a6
        rts

; a4 = text of ASSIGN.SYS (NUL at the end)
parse_assign:
.next   move.b  (a4),d0
        beq     .end
        cmp.b   #' ',d0
        bhi     .nws
        addq.l  #1,a4                   ; blanks and line ends
        bra     .next
.nws    cmp.b   #';',d0
        beq     .eol
        cmp.b   #'0',d0                 ; a digit: device line, ignored
        blo     .tok
        cmp.b   #'9',d0
        bhi     .tok
.eol    move.b  (a4),d0                 ; to the end of the line
        beq     .end
        cmp.b   #10,d0
        beq     .next
        cmp.b   #13,d0
        beq     .next
        addq.l  #1,a4
        bra     .eol
.tok    move.l  a4,a3                   ; start of the word
        lea     fnt_tok,a0              ; upper case copy
        moveq   #46,d1
.tc     move.b  (a4),d0
        cmp.b   #' ',d0
        bls     .te
        addq.l  #1,a4
        cmp.b   #'a',d0
        blo     .u
        cmp.b   #'z',d0
        bhi     .u
        sub.b   #32,d0
.u      tst.w   d1
        beq     .tc
        move.b  d0,(a0)+
        subq.w  #1,d1
        bra     .tc
.te     clr.b   (a0)
        cmp.l   #'PATH',fnt_tok         ; path = ...
        bne     .nopath
        lea     4(a3),a4
.ps     move.b  (a4),d0
        cmp.b   #' ',d0
        beq     .psk
        cmp.b   #9,d0
        beq     .psk
        cmp.b   #'=',d0
        bne     .pv
.psk    addq.l  #1,a4
        bra     .ps
.pv     lea     fnt_prefix,a0
        moveq   #61,d1
.pc     move.b  (a4),d0
        cmp.b   #' ',d0
        bls     .pe
        addq.l  #1,a4
        cmp.b   #'a',d0
        blo     .pu
        cmp.b   #'z',d0
        bhi     .pu
        sub.b   #32,d0
.pu     tst.w   d1
        beq     .pc
        move.b  d0,(a0)+
        subq.w  #1,d1
        bra     .pc
.pe     lea     fnt_prefix,a1
        cmp.l   a1,a0
        beq     .pz                     ; empty
        move.b  -1(a0),d0
        cmp.b   #'\',d0
        beq     .pz
        cmp.b   #':',d0
        beq     .pz
        move.b  #'\',(a0)+
.pz     clr.b   (a0)
        bra     .next
.nopath lea     fnt_tok,a0
        lea     s_font(pc),a1
        bsr     streq
        beq     .next
        lea     fnt_tok,a0
        lea     s_fonts(pc),a1
        bsr     streq
        beq     .next
        lea     fnt_path,a0             ; the file
        lea     fnt_tok,a1              ; with its own drive or directory?
.ab     move.b  (a1)+,d0
        beq     .rel
        cmp.b   #':',d0
        beq     .abs
        cmp.b   #'\',d0
        bne     .ab
        bra     .abs
.rel    lea     fnt_prefix,a2
        bsr     strcpy
.abs    lea     fnt_tok,a2
        bsr     strcpy
        bsr     load_fnt
        bra     .next
.end    rts

; the font file named in fnt_path -> pool -> fonttab
load_fnt:
        movem.l d0-d7/a0-a6,-(sp)
        cmp.w   #NFONT,font_n
        bhs     .x
        move.l  font_pool_p,a4
        add.l   font_pool_use,a4        ; where it goes (long aligned)
        move.l  font_pool_len,d1
        sub.l   #2048,d1                ; (ASSIGN.SYS buffer at the end)
        sub.l   font_pool_use,d1        ; room
        cmp.l   #512,d1
        ble     .x
        move.l  a4,a1
        lea     fnt_path,a0
        bsr     read_file
        tst.l   d0
        ble     .x
        cmp.l   d1,d0                   ; filled all the room: too big
        bhs     .x
        move.l  d0,d6                   ; file length
        bsr     fnt_register
        bne     .x
        add.l   #3,d6
        and.l   #-4,d6
        add.l   d6,font_pool_use
.x      movem.l (sp)+,d0-d7/a0-a6
        rts

; header (88 bytes): 0 id, 2 point size, 4 name[32], 36 first ADE, 38 last,
; 40 top, 42 ascent, 44 half, 46 descent, 48 bottom, 50 widest character,
; 52 widest cell, 54 left offset, 56 right offset, 58 thicken, 60 underline
; size, 62 light mask, 64 italic mask, 66 flags (bit 2: byte swapped form),
; 68 horizontal offsets, 72 offset table, 76 form, 80 bytes per form line,
; 82 form height. The offset table has the offsets of the characters (first
; to last), of the "missing character" (optional) and the end of the last one
SWW     macro
        move.w  \1(a4),d0
        ror.w   #8,d0
        move.w  d0,\1(a4)
        endm
SWL     macro
        move.l  \1(a4),d0
        ror.w   #8,d0
        swap    d0
        ror.w   #8,d0
        move.l  d0,\1(a4)
        endm

; a4 = font file, d6 = its length: Z if the header is a good one (68000 order)
fnt_check:
        movem.l d0-d4,-(sp)
        moveq   #1,d4                   ; (bad until the end)
        cmp.l   #88,d6
        blo     .x
        move.w  36(a4),d0               ; first ADE
        move.w  38(a4),d1               ; last
        cmp.w   d0,d1
        blo     .x
        cmp.w   #255,d1
        bhi     .x
        btst    #2,67(a4)               ; flag: swapped form, not supported
        bne     .x
        move.w  82(a4),d2               ; form height
        beq     .x
        cmp.w   #64,d2
        bhi     .x
        move.w  80(a4),d3               ; bytes per line
        beq     .x
        mulu    d2,d3
        add.l   76(a4),d3               ; end of the form
        cmp.l   d6,d3
        bhi     .x
        move.l  72(a4),d3               ; offset table
        btst    #0,d3
        bne     .x
        move.l  76(a4),d2
        sub.l   d3,d2
        bmi     .x
        lsr.l   #1,d2                   ; entries it has
        sub.w   d0,d1
        addq.w  #2,d1                   ; at least characters + end
        and.l   #$FFFF,d1
        cmp.l   d1,d2
        blo     .x
        moveq   #0,d4
.x      tst.w   d4
        movem.l (sp)+,d0-d4
        rts

; a4 = font file made on the 8086 (the GEMPORT ones are): byte swaps the
; header and the offset table (the form is bytes)
fnt_swap:
        movem.l d0-d2/a0,-(sp)
        SWW     0
        SWW     2
        lea     36(a4),a0
        moveq   #15,d1
.h      move.w  (a0),d0
        ror.w   #8,d0
        move.w  d0,(a0)+
        dbra    d1,.h
        SWL     68
        SWL     72
        SWL     76
        SWW     80
        SWW     82
        SWL     84
        move.l  72(a4),d1
        move.l  76(a4),d2
        sub.l   d1,d2
        bmi     .x
        lsr.l   #1,d2                   ; entries of the offset table
        cmp.l   #300,d2
        bhi     .x
        move.l  d1,d0
        add.l   d2,d0
        add.l   d2,d0
        cmp.l   d6,d0
        bhi     .x
        lea     0(a4,d1.l),a0
        subq.w  #1,d2
        bmi     .x
.t      move.w  (a0),d0
        ror.w   #8,d0
        move.w  d0,(a0)+
        dbra    d2,.t
.x      movem.l (sp)+,d0-d2/a0
        rts

; a4 = font file, d6 = its length: checks the header (swapping it if it is
; in 8086 order) and adds the entry to fonttab. Z if it is a good font
fnt_register:
        movem.l d0-d5/a0-a1,-(sp)
        moveq   #1,d5                   ; (bad until the end)
        bsr     fnt_check
        beq     .fill
        bsr     fnt_swap
        bsr     fnt_check
        bne     .x
.fill   cmp.w   #NFONT,font_n
        bhs     .x
        move.w  36(a4),d0               ; first ADE
        move.w  38(a4),d1               ; last
        move.l  72(a4),d4               ; offset table
        move.l  76(a4),d2
        sub.l   d4,d2
        lsr.l   #1,d2                   ; its entries
        move.w  font_n,d3
        mulu    #FT_SIZE,d3
        lea     fonttab,a0
        add.l   d3,a0
        moveq   #0,d3                   ; with the missing character?
        move.w  d1,d5
        sub.w   d0,d5
        addq.w  #3,d5
        and.l   #$FFFF,d5
        cmp.l   d5,d2
        blo     .nm
        moveq   #1,d3
.nm     move.w  d3,FT_MISS(a0)
        move.l  a4,d3
        add.l   76(a4),d3
        move.l  d3,FT_DATA(a0)
        move.l  a4,d3
        add.l   d4,d3
        move.l  d3,FT_OFF(a0)
        lea     4(a4),a1
        move.l  a1,FT_NAME(a0)
        move.w  52(a4),FT_CW(a0)
        move.w  82(a4),FT_CH(a0)
        move.w  40(a4),FT_TOP(a0)
        move.w  42(a4),FT_ASC(a0)
        move.w  44(a4),FT_HALF(a0)
        move.w  46(a4),FT_DESC(a0)
        move.w  48(a4),FT_BOT(a0)
        move.w  50(a4),FT_W(a0)
        move.w  2(a4),FT_PT(a0)
        move.w  (a4),FT_ID(a0)
        move.w  d0,FT_FIRST(a0)
        move.w  d1,FT_LAST(a0)
        move.w  80(a4),FT_FW(a0)
        move.w  58(a4),FT_THICK(a0)
        move.w  60(a4),FT_ULSZ(a0)
        move.w  62(a4),FT_LIGHT(a0)
        move.w  64(a4),FT_SKEW(a0)
        addq.w  #1,font_n
        addq.w  #1,font_nload
        moveq   #0,d5
.x      tst.w   d5
        movem.l (sp)+,d0-d5/a0-a1
        rts

s_assign:       dc.b    "ASSIGN.SYS",0
s_font:         dc.b    "FONT",0
s_fonts:        dc.b    "FONTS",0
                even
