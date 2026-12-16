; =============================================================================
; kbd.s - QL keyboard through the IPC (8049), polled from the frame interrupt
;
; IPC link protocol (see Minerva inc/ipcmd): every bit is a write of
; %000011x0 to PC_IPCWR (x = bit to send, 1 when reading), then wait until
; bit 6 of PC_IPCRD is 0; bit 7 is then the bit sent back by the IPC.
;
; Key mapping for CP/M (ADM-3A cursor keys):
;   ENTER=CR  ESC=ESC  TAB=TAB  CTRL+SPACE=^C  LEFT=^H  RIGHT=^L  UP=^K
;   DOWN=^J  SHIFT+cursor = WordStar ^S ^D ^E ^X  CTRL+LEFT=DEL  ALT+x=x|$80
;   F1-F5 = ESC P .. ESC T   CAPSLOCK toggles caps
; =============================================================================

KBUFSZ          equ     64              ; power of 2

; ---- low level: send d2.w bits of d1 (msb first) / receive d2.w bits in d1
ipc_send:
        lea     PC_IPCWR,a1
        lea     PC_IPCRD,a0
.llx      subq.w  #1,d2
        bmi     .x
        moveq   #$0C,d0
        btst    d2,d1
        beq     .z
        moveq   #$0E,d0
.z      move.b  d0,(a1)
        bsr     ipc_wait
        bra     .llx
.x      rts

ipc_recv:
        lea     PC_IPCWR,a1
        lea     PC_IPCRD,a0
        moveq   #0,d1
.llx      move.b  #$0E,(a1)
        bsr     ipc_wait
        move.b  (a0),d0
        add.b   d0,d0                   ; bit 7 -> X
        addx.l  d1,d1
        subq.w  #1,d2
        bne     .llx
        rts

ipc_wait:
        move.w  #2000,d0                ; never hang if the IPC is dead
.wwx      btst    #6,(a0)
        dbeq    d0,.wwx
        rts

; ---- called every second frame from int_level2 (interrupts are off)
kbd_poll:
        moveq   #IPC_STAT,d1
        moveq   #4,d2
        bsr     ipc_send
        moveq   #8,d2
        bsr     ipc_recv
        btst    #0,d1                   ; keyboard data or key held?
        beq     .nokey
        moveq   #IPC_RDKB,d1
        moveq   #4,d2
        bsr     ipc_send
        moveq   #4,d2
        bsr     ipc_recv
        move.w  d1,d7                   ; bit 3 = last key still held
        moveq   #7,d6
        and.w   d1,d6                   ; number of keys
        beq     .held
.next   moveq   #4,d2
        bsr     ipc_recv
        move.w  d1,d5                   ; modifiers: 8 lost 4 shift 2 ctrl 1 alt
        moveq   #8,d2
        bsr     ipc_recv                ; key row/column 00cccrrr
        and.w   #$3F,d1
        move.w  d5,d2
        bsr     key_decode
        subq.w  #1,d6
        bne     .next
        move.w  #25,kb_rep              ; 1 s to auto repeat (polls at 25 Hz)
        bra     .ack
.held   btst    #3,d7
        beq     .nokey
        tst.w   kb_last
        beq     .ack
        subq.w  #1,kb_rep
        bne     .ack
        move.w  #2,kb_rep               ; 12 chars/s
        move.w  kb_last,d0
        bsr     kb_queue
        bra     .ack
.nokey  clr.w   kb_last
.ack    move.b  #PC_INTRI,PC_INTR       ; clear the IPC interface interrupt
        rts

; ---- translate key d1 (keyrow 0..63) with modifiers d2, queue result
key_decode:
        lea     keyscan(pc),a2          ; Atari style scan code for GEMDOS
        move.b  0(a2,d1.w),kb_scan
        move.b  d2,kb_mods
        lea     keytab(pc),a2
        moveq   #0,d0
        move.b  0(a2,d1.w),d0
        beq     .x                      ; unused position
        bmi     .special
        ; ---- ordinary character
        btst    #2,d2                   ; SHIFT?
        beq     .noshift
        cmp.b   #$60,d0                 ; `
        bne     .s1
        moveq   #'~',d0
        bra     .noshift
.s1     cmp.b   #$5B,d0
        blo     .misc
        eor.b   #$20,d0                 ; a-z -> A-Z, [\] -> {|}
        bra     .noshift
.misc   sub.b   #$27,d0                 ; $27..$3D through table
        lea     shiftab(pc),a2
        move.b  0(a2,d0.w),d0
.noshift
        tst.b   caps
        beq     .nocaps
        move.b  d0,d1
        or.b    #$20,d1
        cmp.b   #'a',d1
        blo     .nocaps
        cmp.b   #'z',d1
        bhi     .nocaps
        eor.b   #$20,d0
.nocaps btst    #1,d2                   ; CTRL?
        beq     .noctrl
        cmp.b   #$40,d0
        blo     .noctrl
        and.b   #$1F,d0
.noctrl btst    #0,d2                   ; ALT: set bit 7
        beq     .put
        or.b    #$80,d0
.put    bra     kb_put_code
.x      rts

.special
        cmp.b   #$FE,d0                 ; ENTER
        bne     .tab
        moveq   #$0D,d0
        bra     .put
.tab    cmp.b   #$FD,d0
        bne     .spc
        moveq   #$09,d0
        bra     .put
.spc    cmp.b   #$FC,d0
        bne     .esc
        moveq   #' ',d0
        btst    #1,d2
        beq     .put
        moveq   #$03,d0                 ; CTRL+SPACE = ^C (QL break)
        bra     .put
.esc    cmp.b   #$80,d0
        bne     .caps
        moveq   #$1B,d0
        bra     .put
.caps   cmp.b   #$9C,d0
        bne     .curs
        not.b   caps
        rts
.curs   cmp.b   #$98,d0
        blo     .fkey
        cmp.b   #$9B,d0
        bhi     .fkey
        tst.b   kb_gem                  ; GEM: scan code only
        beq     .cpm
        moveq   #0,d0
        bra     .put
.cpm    sub.b   #$98,d0                 ; 0 left 1 right 2 up 3 down
        btst    #2,d2
        beq     .c1
        lea     curs_ws(pc),a2
        move.b  0(a2,d0.w),d0     ; SHIFT: WordStar
        bra     .put
.c1     btst    #1,d2
        beq     .c2
        tst.b   d0
        bne     .c2
        moveq   #$7F,d0                 ; CTRL+LEFT: DEL
        bra     .put
.c2     lea     curs_adm(pc),a2
        move.b  0(a2,d0.w),d0
        bra     .put
.fkey   cmp.b   #$BA,d0
        blo     .x2
        cmp.b   #$BE,d0
        bhi     .x2
        tst.b   kb_gem
        beq     .fcpm
        moveq   #0,d0                   ; GEM: scan code only
        bra     kb_queue_s
.fcpm   sub.b   #$BA-'P',d0             ; F1..F5 -> ESC P..T
        move.w  d0,-(sp)
        moveq   #$1B,d0
        bsr     kb_queue
        move.w  (sp)+,d0
        bra     kb_queue                ; (function keys do not repeat)
.x2     rts

curs_adm:       dc.b    $08,$0C,$0B,$0A
curs_ws:        dc.b    $13,$04,$05,$18

; shifted $27..$3D:  ' ( ) * + , - . / 0 1 2 3 4 5 6 7 8 9 : ; < =
shiftab:
        dc.b    '"','(',')','*','+','<','_','>','?'
        dc.b    ')','!','@','#','$','%','^','&','*','('
        dc.b    ':',':','<','+'
        even

; queue character d0.b with the scan code of the key, remember it for
; auto repeat
kb_put_code:
        and.w   #$FF,d0
        move.b  kb_scan,-(sp)
        move.w  (sp)+,d1
        clr.b   d1
        or.w    d1,d0
        move.w  d0,kb_last
        bra     kb_queue
; queue d0.b with the current scan code (no repeat)
kb_queue_s:
        and.w   #$FF,d0
        move.b  kb_scan,-(sp)
        move.w  (sp)+,d1
        clr.b   d1
        or.w    d1,d0
        bra     kb_queue
; queue word d0 (scan << 8 | character), dropped when full
kb_queue:
        move.w  kb_tail,d1
        move.w  d1,d3
        addq.w  #1,d3
        and.w   #KBUFSZ-1,d3
        cmp.w   kb_head,d3
        beq     .full
        lea     kbuf,a0
        add.w   d1,d1
        move.w  d0,0(a0,d1.w)
        move.w  d3,kb_tail
.full   rts

; next key (one must be waiting) -> d0.w = scan << 8 | character
kb_get: move.w  kb_head,d1
        lea     kbuf,a0
        add.w   d1,d1
        move.w  0(a0,d1.w),d0
        lsr.w   #1,d1
        addq.w  #1,d1
        and.w   #KBUFSZ-1,d1
        move.w  d1,kb_head
        rts

; Atari ST scan codes of the QL keys (keyrow order), for GEMDOS/GEM
keyscan:
        dc.b    $00,$00,$00,$2D,$2F,$35,$31,$33   ; - - - x v / n ,
        dc.b    $09,$03,$07,$10,$12,$0B,$14,$16   ; 8 2 6 q e 0 t u
        dc.b    $0A,$11,$17,$0F,$13,$0C,$15,$18   ; 9 w i TAB r - y o
        dc.b    $26,$04,$23,$02,$1E,$19,$20,$24   ; l 3 h 1 a p d j
        dc.b    $1A,$3A,$25,$1F,$21,$0D,$22,$27   ; [ CAPS k s f = g ;
        dc.b    $1B,$2C,$34,$2E,$30,$29,$32,$28   ; ] z . c b ` m '
        dc.b    $1C,$4B,$48,$01,$4D,$2B,$39,$50   ; ENT LEFT UP ESC RIGHT \ SPC DOWN
        dc.b    $3E,$3B,$06,$3C,$3D,$3F,$05,$08   ; F4 F1 5 F2 F3 F5 4 7
        even

; ---- BEL: short beep through the IPC (interrupts off while talking to it)
beep:   move.w  sr,-(sp)
        or.w    #$0700,sr
        movem.l d0-d2/a0-a2,-(sp)
        moveq   #IPC_INSO,d1
        moveq   #4,d2
        bsr     ipc_send
        lea     beep_par(pc),a2
        moveq   #7,d3
.p      move.b  (a2)+,d1
        moveq   #8,d2
        move.w  d3,-(sp)
        bsr     ipc_send
        move.w  (sp)+,d3
        dbra    d3,.p
        move.b  #PC_INTRI,PC_INTR
        movem.l (sp)+,d0-d2/a0-a2
        move.w  (sp)+,sr
        rts
; pitch1, pitch2, interval (lsb,msb), duration (lsb,msb) in 72us, step/wrap,
; random/fuzz
beep_par:
        dc.b    20,20,0,0,$C4,$09,0,0
        even

; ---- QL keyrow -> character (from Minerva tb/english/kbenc.asm)
; $80 ESC, $98-$9B cursor, $9C CAPS, $BA-$BE F1-F5, $FC SPACE, $FD TAB,
; $FE ENTER, 0 = not a key
keytab:
        dc.b    0,0,0,$78,$76,$2f,$6e,$2c
        dc.b    $38,$32,$36,$71,$65,$30,$74,$75
        dc.b    $39,$77,$69,$fd,$72,$2d,$79,$6f
        dc.b    $6c,$33,$68,$31,$61,$70,$64,$6a
        dc.b    $5b,$9c,$6b,$73,$66,$3d,$67,$3b
        dc.b    $5d,$7a,$2e,$63,$62,$60,$6d,$27
        dc.b    $fe,$98,$9a,$80,$99,$5c,$fc,$9b
        dc.b    $bd,$ba,$35,$bb,$bc,$be,$34,$37
        even
