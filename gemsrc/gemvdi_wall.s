; =============================================================================
; gemvdi_wall.s - desktop wallpaper: an 8x8 pixel, 4 colour tile
;
; The AES paints the desktop with vr_recfl, fill style "pattern 4" and colour
; 4 (the 50% grey of GEM.RSC's desktop tree). When a wallpaper is set that
; one fill uses the tile instead. Private escapes of this VDI (v_escape, 5),
; sub function in contrl[5]; a tile is 8 words in intin, one per row, two bits
; per pixel (the first pixel in bits 15-14) with a GEM colour index 0..3:
;   1000  set the wallpaper (intin: tile)
;   1001  no wallpaper (the grey pattern again)
;   1002  intout[0] = 1 if there is one
;   1003  fill the rectangle of ptsin (2 points) with the tile of intin (does
;         not change the wallpaper: for previews)
;   1004  intout[0] = letter of the boot drive
; At the first v_opnwk the tile is read from WALLPAPR.DAT in the root of the
; boot drive (16 bytes: the 8 words, big endian), if it exists (the distribution
; has one with green bricks, as if FONDO.APP had saved it).
; =============================================================================

esc_wall:                               ; d0 = contrl[5] (>= 1000)
        sub.w   #1000,d0
        beq     .set
        subq.w  #1,d0
        beq     .off
        subq.w  #1,d0
        beq     .get
        subq.w  #1,d0
        beq     .tile
        subq.w  #1,d0
        beq     .drv
        rts
.set    move.l  v_intin,a0
        lea     wall_file,a1            ; the words, for escape 1002
        moveq   #7,d0
.sc     move.w  (a0)+,(a1)+
        dbra    d0,.sc
        lea     wall_file,a0
        lea     wall_rows,a1
        bsr     tile_conv
        move.w  #1,wall_on
        rts
.off    clr.w   wall_on
        rts
.get    move.l  v_intout,a0             ; intout[0] = 1 if set, then its 8 words
        move.w  wall_on,(a0)+
        lea     wall_file,a1
        moveq   #7,d0
.gc     move.w  (a1)+,(a0)+
        dbra    d0,.gc
        moveq   #9,d0
        bra     nint
.tile   move.l  v_intin,a0
        lea     wall_tmp,a1
        bsr     tile_conv
        bsr     mouse_off_if
        movem.w (a3),d0-d3
        lea     wall_tmp,a1
        bsr     tile_fill
        bra     mouse_on_if
.drv    moveq   #0,d0
        move.b  name_gem,d0
        bra     ret1

; a0 = 8 words of colour indexes (2 bits per pixel) -> a1 = 8 screen words
; (green byte, red byte: bit 7 of each is the first pixel)
tile_conv:
        movem.l d0-d5/a0-a2,-(sp)
        moveq   #7,d5
.row    move.w  (a0)+,d0
        moveq   #0,d1                   ; green byte
        moveq   #0,d2                   ; red byte
        moveq   #7,d4
.px     rol.w   #2,d0
        moveq   #3,d3
        and.w   d0,d3                   ; colour index
        lea     vpen,a2
        move.b  0(a2,d3.w),d3           ; its pen
        and.w   #3,d3
        add.w   d3,d3
        lea     penw(pc),a2
        move.w  0(a2,d3.w),d3           ; screen word of the pen
        lsl.b   #1,d1
        lsl.b   #1,d2
        btst    #8,d3
        beq     .ng
        or.b    #1,d1
.ng     btst    #0,d3
        beq     .nr
        or.b    #1,d2
.nr     dbra    d4,.px
        lsl.w   #8,d1
        or.w    d2,d1
        move.w  d1,(a1)+
        dbra    d5,.row
        movem.l (sp)+,d0-d5/a0-a2
        rts

; word at (a0) = (word & ~d4) | (d6 & d4)   (d4, d7 destroyed)
tfa:    move.w  d6,d7
        and.w   d4,d7
        not.w   d4
        and.w   (a0),d4
        or.w    d7,d4
        move.w  d4,(a0)
        rts

; rectangle d0-d3 = x1 y1 x2 y2 (any order, clipped) with the tile a1 (8
; screen words); the tile starts at the corner of the screen
tile_fill:
        movem.l d0-d7/a0-a3,-(sp)
        cmp.w   d0,d2
        bge     .a
        exg     d0,d2
.a      cmp.w   d1,d3
        bge     .b
        exg     d1,d3
.b      cmp.w   clx1,d0
        bge     .c1
        move.w  clx1,d0
.c1     cmp.w   cly1,d1
        bge     .c2
        move.w  cly1,d1
.c2     cmp.w   clx2,d2
        ble     .c3
        move.w  clx2,d2
.c3     cmp.w   cly2,d3
        ble     .c4
        move.w  cly2,d3
.c4     cmp.w   d0,d2
        blt     .x
        cmp.w   d1,d3
        blt     .x
        move.w  d0,d4                   ; mask of the first word
        and.w   #7,d4
        move.w  #$FF,d5
        lsr.w   d4,d5
        move.w  d5,d4
        lsl.w   #8,d4
        or.w    d4,d5
        move.w  d5,a2
        move.w  d2,d4                   ; and of the last
        and.w   #7,d4
        moveq   #7,d5
        sub.w   d4,d5
        move.w  #$FF,d6
        lsl.w   d5,d6
        and.w   #$FF,d6
        move.w  d6,d5
        lsl.w   #8,d5
        or.w    d6,d5
        move.w  d5,a3
        lsr.w   #3,d0                   ; first and last word of the row
        lsr.w   #3,d2
.row    cmp.w   d3,d1
        bgt     .x
        move.w  d1,d4
        and.w   #7,d4
        add.w   d4,d4
        move.w  0(a1,d4.w),d6           ; the row of the tile
        lea     SCREEN,a0
        move.w  d1,d4
        mulu    #SCRB,d4
        add.l   d4,a0
        move.w  d0,d4
        add.w   d4,d4
        add.w   d4,a0
        move.w  d2,d5
        sub.w   d0,d5                   ; words after the first
        bne     .multi
        move.w  a2,d4
        move.w  a3,d5
        and.w   d5,d4
        bsr     tfa
        bra     .next
.multi  move.w  a2,d4
        bsr     tfa
        addq.l  #2,a0
        subq.w  #2,d5                   ; words between the first and the last
        bmi     .last
.mid    move.w  d6,(a0)+
        dbra    d5,.mid
.last   move.w  a3,d4
        bsr     tfa
.next   addq.w  #1,d1
        bra     .row
.x      movem.l (sp)+,d0-d7/a0-a3
        rts

; at the first v_opnwk: WALLPAPR.DAT of the boot drive
load_wall:
        movem.l d0-d7/a0-a6,-(sp)
        lea     fnt_path,a0
        move.b  name_gem,(a0)+
        move.b  #':',(a0)+
        move.b  #'\',(a0)+
        lea     s_wall(pc),a2
        bsr     strcpy
        lea     fnt_path,a0
        lea     wall_file,a1
        moveq   #16,d1
        bsr     read_file
        cmp.l   #16,d0
        bne     .x
        lea     wall_file,a0
        lea     wall_rows,a1
        bsr     tile_conv
        move.w  #1,wall_on
.x      movem.l (sp)+,d0-d7/a0-a6
        rts
s_wall: dc.b    "WALLPAPR.DAT",0
        even
