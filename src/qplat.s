; =============================================================================
; qplat.s - platform layer of GEM on QDOS (phase 3 of GENonQDOS.md)
;
; Everything here runs in user mode inside the QDOS job; the only code that
; runs outside is the 50 Hz poll routine (q_poll: one instruction) and, with
; a QIMI mouse, the resident external interrupt routine (qimi_tpl).
;
;   plat_init(a0 = console channel)   link the tick, find the mouse, load
;                                     the key table (flp1_GEM_KEY)
;   plat_exit                         unlink the tick (the QIMI routine stays)
;   qpump                             tick -> VDI, mouse -> VDI, keys -> queue
;   kb_head/kb_tail/kb_get            key queue (word: scan << 8 | char);
;                                     q_kbsh = shift state of the last key
;   plat_clock                        d0 = DOS date << 16 | time
;   q_idle                            pump and wait one frame (v_locator...)
;
; Mouse: QIMSI (polled, PS/2 packets), else QIMI (interrupt routine that sums
; the steps; buttons polled), else none. Probing only reads $FEDF and
; $1BF9C: reading $1BFBE would enable the QIMI interrupt without a routine.
; =============================================================================

QIMI_BUT        equ     $1BF9C
QIMI_MOVE       equ     $1BFBC
QIMI_ACK        equ     $1BFBE
QIMSI_STAT      equ     $FEDF
QIMSI_DATA      equ     $FEDD
QIMSI_ACKB      equ     $FEDE

M_NONE          equ     0
M_QIMSI         equ     1
M_QIMI          equ     2
M_KEYS          equ     3               ; no mouse: Ctrl+cursors move the pointer, Ctrl+Return clicks
KQ_SIZE         equ     16              ; key queue (words)

; ---- QDOS poll routine: A3 = system variables, called 50 times a second in
; supervisor mode (nothing but this)
q_poll: addq.l  #1,q_tick
        rts

plat_init:
        movem.l d0-d7/a0-a6,-(sp)
        move.l  a0,q_chan
        lea     q_plink,a0              ; 50 Hz tick
        clr.l   (a0)
        lea     q_poll(pc),a1
        move.l  a1,4(a0)
        moveq   #MT_LPOLL,d0
        trap    #1
        ; ---- mouse: it cannot be detected, the file flp1_GEM_MOUSE says which one: QIMSI, QIMI
        ; or KEYS (or no file): the keyboard
        bsr     mouse_cfg               ; d0 = M_xxx
        cmp.b   #M_QIMI,d0
        bne.s   .nq
        bsr     qimi_setup              ; (sets q_mouse)
        bra.s   .keys
.nq     move.b  d0,q_mouse
.keys   tst.b   q_mouse
        bne.s   .kl
        move.b  #M_KEYS,q_mouse
.kl     bsr     key_load
        movem.l (sp)+,d0-d7/a0-a6
        rts

; QIMI: find the routine left by a previous run (signature "QGM1" at +2 of its
; code), else leave a new one resident (heap block owned by job 0: it
; survives the job, and QDOS keeps calling it after we are gone).
qimi_setup:
        lea     q_dummy,a0              ; a link that does nothing, only to
        clr.l   (a0)                    ; read the head of the list
        lea     q_rts(pc),a1
        move.l  a1,4(a0)
        moveq   #MT_LXINT,d0
        trap    #1
        move.l  q_dummy,a5              ; next = old head
.w      move.l  a5,d0
        beq.s   .new
        move.l  4(a5),a1
        cmp.l   #'QGM1',2(a1)
        beq.s   .found
        move.l  (a5),a5
        bra.s   .w
.found  lea     q_dummy,a0
        moveq   #MT_RXINT,d0
        trap    #1
        lea     qimi_vars-qimi_tpl(a5),a5   ; (the link is at the block start)
        move.l  a5,q_qvars
        move.b  #M_QIMI,q_mouse
        rts
.new    moveq   #MT_ALCHP,d0
        move.l  #qimi_end-qimi_tpl,d1
        moveq   #0,d2                   ; owner: job 0
        trap    #1
        tst.l   d0
        bne.s   .fail
        move.l  a0,a5
        lea     qimi_tpl(pc),a1
        move.w  #(qimi_end-qimi_tpl)/2-1,d0
.cp     move.w  (a1)+,(a0)+
        dbra    d0,.cp
        lea     8(a5),a1                ; the routine follows the link
        move.l  a1,4(a5)
        clr.l   (a5)
        lea     q_dummy,a0
        moveq   #MT_RXINT,d0
        trap    #1
        move.l  a5,a0
        moveq   #MT_LXINT,d0
        trap    #1
        tst.b   QIMI_ACK                ; enable the interrupt
        lea     qimi_vars-qimi_tpl(a5),a5
        move.l  a5,q_qvars
        move.b  #M_QIMI,q_mouse
        rts
.fail   lea     q_dummy,a0
        moveq   #MT_RXINT,d0
        trap    #1
        rts
q_rts:  rts

plat_exit:
        movem.l d0-d3/a0-a3,-(sp)
        lea     q_plink,a0
        moveq   #MT_RPOLL,d0
        trap    #1
        movem.l (sp)+,d0-d3/a0-a3
        rts

; The resident QIMI routine (copied as it is; position independent). Called
; by QDOS in supervisor mode for every step: sums it into xs/ys (the VDI's
; screen directions) and acknowledges.
qimi_tpl:
        dc.l    0,0                     ; link: next, routine
        bra.s   .go
        dc.b    'QGM1'
.go:    movem.l d0/a0,-(sp)
        move.b  QIMI_MOVE,d0
        lea     qimi_vars(pc),a0
        btst    #2,d0
        beq.s   .y
        btst    #4,d0
        beq.s   .xl
        addq.l  #1,(a0)
        bra.s   .y
.xl     subq.l  #1,(a0)
.y      btst    #5,d0
        beq.s   .done
        btst    #0,d0
        beq.s   .yd
        subq.l  #1,4(a0)                ; up
        bra.s   .done
.yd     addq.l  #1,4(a0)
.done   tst.b   QIMI_ACK
        movem.l (sp)+,d0/a0
        rts
qimi_vars:
        dc.l    0,0                     ; xs, ys
qimi_end:

; ---- mouse: d2 = dx, d3 = dy (screen), d0 = buttons (bit 0 left, 1 right)
mouse_read:
        moveq   #0,d2
        moveq   #0,d3
        move.b  q_mouse,d0
        cmp.b   #M_QIMI,d0
        beq.s   .qimi
        cmp.b   #M_QIMSI,d0
        beq     .qimsi
        cmp.b   #M_KEYS,d0
        beq.s   .kmouse
        moveq   #0,d0
        rts
.kmouse move.l  q_kdx,d2                ; (written by key_poll, same job: no race)
        clr.l   q_kdx
        move.l  q_kdy,d3
        clr.l   q_kdy
        move.l  q_kmask,d4              ; click pattern (bit 0 first, a 1 above the last bit marks the end):
        cmp.l   #1,d4                   ;   one step per tick, so that no state is skipped
        bhi.s   .kg
        tst.l   q_kpend                 ; nothing running: start the next queued click
        beq.s   .kr
        subq.l  #1,q_kpend
        moveq   #5,d4
.kg
        move.l  q_tick,d1
        cmp.l   q_kt0,d1
        beq.s   .kr
        move.l  d1,q_kt0
        move.l  d4,d1
        and.l   #1,d1
        move.l  d1,q_kbtn
        lsr.l   #1,d4
        move.l  d4,q_kmask
.kr     move.l  q_kbtn,d0
        rts
.qimi   move.l  q_qvars,a0
        move.l  (a0),d2
        sub.l   d2,(a0)                 ; (one instruction: the interrupt
        move.l  4(a0),d3                ;  can only come between them)
        sub.l   d3,4(a0)
        move.b  QIMI_BUT,d1             ; 0 = pressed; bit 5 left, bit 4 right
        not.b   d1
        moveq   #0,d0
        btst    #5,d1
        beq.s   .r
        bset    #0,d0
.r      btst    #4,d1
        beq.s   .q
        bset    #1,d0
.q      rts
.qimsi  moveq   #0,d4                   ; PS/2 (IntelliMouse) packets, 4 bytes
.n      btst    #0,QIMSI_STAT
        beq.s   .end
        moveq   #0,d1
        move.b  QIMSI_DATA,d1
        tst.b   QIMSI_ACKB              ; (read: acknowledge)
        moveq   #0,d5
        move.b  q_pk,d5
        bne.s   .st
        btst    #3,d1                   ; first byte always has bit 3: resync
        beq.s   .n
.st     lea     q_pb,a0
        move.b  d1,0(a0,d5.w)
        addq.b  #1,d5
        cmp.b   #4,d5
        blo.s   .keep
        moveq   #0,d5
        moveq   #0,d1
        move.b  1(a0),d1                ; dx
        btst    #4,(a0)
        beq.s   .px
        sub.w   #256,d1
.px     add.w   d1,d2
        moveq   #0,d1
        move.b  2(a0),d1                ; dy (PS/2: up is positive)
        btst    #5,(a0)
        beq.s   .py
        sub.w   #256,d1
.py     sub.w   d1,d3
        move.b  (a0),d1
        and.b   #3,d1
        move.b  d1,q_pbtn
.keep   move.b  d5,q_pk
        bra.s   .n
.end    ext.l   d2
        ext.l   d3
        moveq   #0,d0
        move.b  q_pbtn,d0
        rts

; ---- the pump: call it often (every AES/VDI entry, every wait loop)
qpump:  movem.l d0-d7/a0-a6,-(sp)
        move.l  q_tick,d0
        move.l  d0,d1
        sub.l   q_seen,d1               ; new ticks since the last time
        beq.s   .mouse
        move.l  d0,q_seen
        cmp.l   #5,d1
        bls.s   .tk
        moveq   #5,d1                   ; (do not catch up on a long stall)
.tk     move.w  d1,q_ntk
.tl     bsr     vdi_tick                ; mouse cursor, vex_timv
        addq.l  #1,q_ticks20
        subq.w  #1,q_ntk
        bne.s   .tl
.mouse  bsr     mouse_read
        move.w  d0,q_btnnew
        tst.l   d2
        bne.s   .mv
        tst.l   d3
        beq.s   .bt
.mv     bsr     vdi_mouse_move
.bt     move.w  q_btnnew,d0
        cmp.w   q_btn,d0
        beq.s   .key
        move.w  q_btn,d1                ; count left presses
        not.w   d1
        and.w   d0,d1
        btst    #0,d1
        beq.s   .nc
        addq.w  #1,q_nclick
.nc     move.w  d0,q_btn
        bsr     vdi_buttons
.key    bsr     key_poll
        movem.l (sp)+,d0-d7/a0-a6
        rts

; wait one frame (50 Hz), pumping
q_idle: bsr     qpump
        movem.l d0-d3/a0-a3,-(sp)
        move.l  q_tick,d4
.i      moveq   #MT_SUSJB,d0
        moveq   #-1,d1
        moveq   #1,d3
        lea     q_flag,a1
        trap    #1
        bsr     qpump
        cmp.l   q_tick,d4
        beq.s   .i
        movem.l (sp)+,d0-d3/a0-a3
        rts

; ---- keyboard
; fetch every key waiting in the console channel into the queue
key_poll:
.l      move.l  q_chan,d0
        beq     .x
        move.l  d0,a0
        moveq   #IO_FBYTE,d0
        moveq   #0,d3
        trap    #3
        tst.l   d0
        bne     .x                      ; none (ERR_NC) or an error
        moveq   #0,d4
        move.b  d1,d4                   ; QDOS code
        moveq   #0,d5                   ; shift state (Atari kbshift)
        cmp.b   #$C0,d4
        blo.s   .row
        cmp.b   #$DF,d4
        bhi.s   .row
        move.b  d4,d0                   ; cursors: bits 0-2 = alt ctrl shift
        and.b   #7,d0
        and.b   #$F8,d4
        btst    #0,d0
        beq.s   .c1
        or.b    #8,d5
.c1     btst    #1,d0
        beq.s   .c2
        or.b    #4,d5
.c2     btst    #2,d0
        beq.s   .tab
        or.b    #3,d5
        bra.s   .tab
.row
        ifnd    NOKEYROW
        bsr     keyrow7
        move.l  d0,d5
        endif
.tab    cmp.b   #M_KEYS,q_mouse
        bne.s   .tb
        btst    #2,d5                   ; Ctrl held
        beq.s   .tb
        bsr     kmouse
        beq     .l                      ; it was a mouse key
.tb     add.w   d4,d4
        lea     q_ktab,a1
        move.w  0(a1,d4.w),d0
        beq     .l                      ; not mapped
        move.b  d5,q_kbsh
        move.w  kb_head,d1
        move.w  d1,d2
        addq.w  #1,d2
        and.w   #KQ_SIZE-1,d2
        cmp.w   kb_tail,d2
        beq     .l                      ; full: drop
        add.w   d1,d1
        lea     q_kbuf,a1
        move.w  d0,0(a1,d1.w)
        move.w  d2,kb_head
        bra     .l
.x      rts

; keyboard mouse (no QIMSI/QIMI): d4 = QDOS code, d5 = shift state, Ctrl held.
; Ctrl+cursor = 8 pixels (with Shift 2), Ctrl+Return = click, Ctrl+D
; = double click. Z set = the key was used
kmouse: moveq   #8,d0
        btst    #0,d5
        beq.s   .st
        moveq   #2,d0
.st     cmp.b   #$C0,d4
        beq.s   .lf
        cmp.b   #$C8,d4
        beq.s   .rt
        cmp.b   #$D0,d4
        beq.s   .up
        cmp.b   #$D8,d4
        beq.s   .dn
        cmp.b   #$04,d4                 ; Ctrl+D (the code is 4, or the letter with Ctrl held)
        beq.s   .dbl
        move.b  d4,d0
        or.b    #$20,d0
        cmp.b   #'d',d0
        beq.s   .dbl
        cmp.b   #$0A,d4
        bne.s   .no
        addq.l  #1,q_kpend              ; Ctrl+Return: click = down, up (queued)
        bra.s   .ok
.dbl    addq.l  #2,q_kpend              ; Ctrl+D: double click
        bra.s   .ok
.lf     sub.l   d0,q_kdx
        bra.s   .ok
.rt     add.l   d0,q_kdx
        bra.s   .ok
.up     sub.l   d0,q_kdy
        bra.s   .ok
.dn     add.l   d0,q_kdy
.ok     moveq   #0,d0
        rts
.no     moveq   #1,d0
        rts

; d0 = Atari shift state from KEYROW(7): shift -> 3, ctrl -> 4, alt -> 8
keyrow7:
        movem.l d1/d5/d7/a3,-(sp)
        move.l  #$00000702,-(sp)        ; (command block as qdos-gcc's KEYROW)
        move.l  #$09010000,-(sp)
        move.l  sp,a3
        moveq   #MT_IPCOM,d0
        trap    #1
        addq.l  #8,sp
        moveq   #0,d0
        btst    #0,d1
        beq.s   .a
        or.b    #3,d0
.a      btst    #1,d1
        beq.s   .b
        or.b    #4,d0
.b      btst    #2,d1
        beq.s   .c
        or.b    #8,d0
.c      movem.l (sp)+,d1/d5/d7/a3
        rts

; d0 = next key (scan << 8 | char), the queue's tail moves
kb_get: move.w  kb_tail,d1
        add.w   d1,d1
        lea     q_kbuf,a0
        moveq   #0,d0
        move.w  0(a0,d1.w),d0
        move.w  kb_tail,d1
        addq.w  #1,d1
        and.w   #KQ_SIZE-1,d1
        move.w  d1,kb_tail
        rts

; the file flp1_GEM_MOUSE (text: QIMSI, QIMI or KEYS; upper or lower case) -> d0 = M_xxx
; (M_KEYS if there is no file or it says anything else)
mouse_cfg:
        movem.l d1-d7/a0-a6,-(sp)
        moveq   #M_KEYS,d7
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #1,d3                   ; old file
        lea     q_mousename(pc),a0
        bsr     q_cfgname
        trap    #2
        tst.l   d0
        bne.s   .x
        move.l  a0,a4
        clr.l   q_kbuf2
        moveq   #IO_FSTRG,d0
        move.w  #5,d2
        moveq   #-1,d3
        lea     q_kbuf2,a1
        trap    #3                      ; (a short file: ERR_EF, the bytes read stay)
        move.l  q_kbuf2,d1
        or.l    #$20202020,d1           ; lower case
        cmp.l   #'qims',d1
        bne.s   .qi
        moveq   #M_QIMSI,d7
        bra.s   .c
.qi     cmp.l   #'qimi',d1
        bne.s   .c
        moveq   #M_QIMI,d7
.c      move.l  a4,a0
        moveq   #IO_CLOSE,d0
        trap    #2
.x      move.l  d7,d0
        movem.l (sp)+,d1-d7/a0-a6
        rts
q_mousename:
        dc.b    "GEM_MOUSE",0
        even

; a0 = a file name of the boot path (C string, no drive) -> a0 = QL string in q_pname:
; the prefix of drive A: (flp1, win2_gem, ... lower case; default flp1) + "_" + the name
q_cfgname:
        movem.l d0/a1-a2,-(sp)
        lea     q_pname+2,a1
        lea     qos_drv,a2
        tst.b   (a2)
        bne.s   .p
        move.l  #'FLP1',q_pname+2       ; (no drive A: the default)
        addq.l  #4,a1
        bra.s   .u
.p      move.b  (a2)+,d0
        beq.s   .u
        cmp.b   #'A',d0                 ; lower case (only the letters)
        blo.s   .lc
        cmp.b   #'Z',d0
        bhi.s   .lc
        or.b    #$20,d0
.lc
        move.b  d0,(a1)+
        bra.s   .p
.u      move.b  #'_',(a1)+
.n      move.b  (a0)+,(a1)+
        bne.s   .n
        subq.l  #1,a1
        lea     q_pname,a0
        move.l  a1,d0
        sub.l   a0,d0
        subq.l  #2,d0
        move.w  d0,(a0)
        movem.l (sp)+,d0/a1-a2
        rts

; the table of the file flp1_GEM_KEY, if there is one (516 bytes: GKY1 +
; 256 words); else the one built into the image stays
key_load:
        movem.l d0-d7/a0-a6,-(sp)
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #1,d3                   ; old file
        lea     q_keyname(pc),a0
        bsr     q_cfgname
        trap    #2
        tst.l   d0
        bne.s   .x
        move.l  a0,a4
        moveq   #IO_FSTRG,d0
        move.w  #516,d2
        moveq   #-1,d3
        lea     q_kbuf2,a1
        trap    #3
        cmp.l   #'GKY1',q_kbuf2
        bne.s   .c
        tst.l   d0
        bne.s   .c
        lea     q_kbuf2+4,a1            ; (error or short read: kept as is)
        lea     q_ktab,a0
        move.w  #256-1,d0
.cp     move.w  (a1)+,(a0)+
        dbra    d0,.cp
.c      move.l  a4,a0
        moveq   #IO_CLOSE,d0
        trap    #2
.x      movem.l (sp)+,d0-d7/a0-a6
        rts
q_keyname:
        dc.b    "GEM_KEY",0
        even

; ---- clock: MT.RCLCK -> DOS date/time (d0 = date << 16 | time), see qutil.s
plat_clock:
        movem.l d1-d3/a0-a3,-(sp)
        moveq   #MT_RCLCK,d0
        trap    #1
        move.l  d1,d0
        movem.l (sp)+,d1-d3/a0-a3
        bra     secs2dos
