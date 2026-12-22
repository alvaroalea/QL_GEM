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
; Mouse (file GEM_MOUSE): QIMSI (polled, PS/2 packets), QIMI or THOR (interrupt
; routine that sums the steps; buttons polled), ICE (bus mouse: sampled in bursts
; by mouse_read), else the keyboard. Probing only reads $FEDF and
; $1BF9C: reading $1BFBE would enable the QIMI interrupt without a routine.
; =============================================================================

QIMI_BUT        equ     $1BF9C
QIMI_MOVE       equ     $1BFBC
QIMI_ACK        equ     $1BFBE
QIMSI_STAT      equ     $FEDF
QIMSI_DATA      equ     $FEDD
QIMSI_ACKB      equ     $FEDE
THOR_DA         equ     $FE040          ; Thor: MC6821 PIA, A side = the mouse (data / direction, control)
THOR_CA         equ     $FE044
ICE_PORT        equ     $FFFE           ; mICE: last two bytes of the ROM port (bus mouse, no interrupts)

M_NONE          equ     0
M_QIMSI         equ     1
M_QIMI          equ     2
M_KEYS          equ     3               ; no mouse: Ctrl+cursors move the pointer, Ctrl+Return clicks
M_THOR          equ     4               ; CST Thor: PIA, external interrupt routine like QIMI's
M_ICE           equ     5               ; Eidersoft mICE: bus mouse, sampled in bursts from mouse_read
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
        ; ---- mouse: it cannot be detected, the file flp1_GEM_MOUSE says which one: QIMSI, QIMI,
        ; THOR, ICE or KEYS (or no file): the keyboard
        bsr     mouse_cfg               ; d0 = M_xxx
        cmp.b   #M_QIMI,d0
        beq.s   .qi
        cmp.b   #M_THOR,d0
        beq.s   .th
        cmp.b   #M_ICE,d0
        beq.s   .ic
        move.b  d0,q_mouse
        bra.s   .keys
.qi     bsr     qimi_setup              ; (set q_mouse)
        bra.s   .keys
.th     bsr     thor_setup
        bra.s   .keys
.ic     bsr     ice_setup
.keys   tst.b   q_mouse
        bne.s   .kl
        move.b  #M_KEYS,q_mouse
.kl     bsr     key_load
        movem.l (sp)+,d0-d7/a0-a6
        rts

; Resident external interrupt routines (QIMI, Thor): res_setup looks for the routine left by a
; previous run (signature d6 at +2 of its code), else leaves a new one resident (heap block owned
; by job 0: it survives the job, and QDOS keeps calling it after we are gone).
; in: a4 = template, d6 = signature, d7 = size, d5 = offset of its variables
; out: d0 = 0 failed, 1 found, 2 new one (the interrupt is yours to enable); q_qvars -> variables
res_setup:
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
        cmp.l   2(a1),d6
        beq.s   .found
        move.l  (a5),a5
        bra.s   .w
.found  lea     q_dummy,a0
        moveq   #MT_RXINT,d0
        trap    #1
        adda.w  d5,a5                   ; (the link is at the block start)
        move.l  a5,q_qvars
        moveq   #1,d0
        rts
.new    moveq   #MT_ALCHP,d0
        move.l  d7,d1
        moveq   #0,d2                   ; owner: job 0
        trap    #1
        tst.l   d0
        bne.s   .fail
        move.l  a0,a5
        move.l  a4,a1
        move.l  d7,d0
        lsr.l   #1,d0
        subq.w  #1,d0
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
        adda.w  d5,a5
        move.l  a5,q_qvars
        moveq   #2,d0
        rts
.fail   lea     q_dummy,a0
        moveq   #MT_RXINT,d0
        trap    #1
        moveq   #0,d0
        rts

qimi_setup:
        lea     qimi_tpl(pc),a4
        move.l  #'QGM1',d6
        move.l  #qimi_end-qimi_tpl,d7
        moveq   #qimi_vars-qimi_tpl,d5
        bsr     res_setup
        tst.l   d0
        beq.s   .x
        subq.l  #2,d0
        bne.s   .set                    ; (found: the interrupt is already enabled)
        tst.b   QIMI_ACK                ; enable the interrupt
.set    move.b  #M_QIMI,q_mouse
.x      rts

; Thor: the PIA's A side. The routine keeps the last value of the port at +8 of the variables.
thor_setup:
        lea     thor_tpl(pc),a4
        move.l  #'QGT1',d6
        move.l  #thor_end-thor_tpl,d7
        moveq   #thor_vars-thor_tpl,d5
        bsr     res_setup
        tst.l   d0
        beq.s   .x
        moveq   #0,d0
        move.b  d0,THOR_CA              ; control 0: the direction register is selected
        move.b  d0,THOR_DA              ; the whole A port is input
        move.b  #$0D,THOR_CA            ; data register; CA1 and CA2 (input) with interrupt
        move.b  THOR_DA,d1              ; (read: clears the flags)
        move.l  q_qvars,a0
        move.b  d1,8(a0)
        move.b  #M_THOR,q_mouse
.x      rts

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

; The resident Thor routine (position independent, supervisor mode, for every external interrupt):
; CA1 flag (bit 7 of the control register) = a step in X, CA2 flag (bit 6) = a step in Y; reading
; the port clears them. PA6 = 1: X to the left; PA7 = 1: Y down.
thor_tpl:
        dc.l    0,0                     ; link: next, routine
        bra.s   .go
        dc.b    'QGT1'
.go:    movem.l d0/d1/a0,-(sp)
        move.b  THOR_CA,d0
        move.b  d0,d1
        and.b   #$C0,d1
        beq.s   .out                    ; not ours
        lea     thor_vars(pc),a0
        move.b  THOR_DA,d1              ; (clears the flags)
        move.b  d1,8(a0)
        tst.b   d0
        bpl.s   .y
        btst    #6,d1
        bne.s   .xl
        addq.l  #1,(a0)
        bra.s   .y
.xl     subq.l  #1,(a0)
.y      btst    #6,d0
        beq.s   .out
        btst    #7,d1
        beq.s   .yu
        addq.l  #1,4(a0)
        bra.s   .out
.yu     subq.l  #1,4(a0)
.out    movem.l (sp)+,d0/d1/a0
        rts
thor_vars:
        dc.l    0,0                     ; xs, ys
        dc.b    0,0                     ; the last value of the port
thor_end:

; ---- mouse: d2 = dx, d3 = dy (screen), d0 = buttons (bit 0 left, 1 right)
mouse_read:
        moveq   #0,d2
        moveq   #0,d3
        move.b  q_mouse,d0
        cmp.b   #M_QIMI,d0
        beq     .qimi
        cmp.b   #M_QIMSI,d0
        beq     .qimsi
        cmp.b   #M_KEYS,d0
        beq.s   .kmouse
        cmp.b   #M_THOR,d0
        beq     .thor
        cmp.b   #M_ICE,d0
        bne.s   .nice
        bsr     ice_read                ; (+ what q_idle's sampling took)
        add.l   q_icpx,d2
        add.l   q_icpy,d3
        clr.l   q_icpx
        clr.l   q_icpy
        rts
.nice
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
        tst.b   q_khold
        beq.s   .kh
        or.l    #1,d0
.kh     rts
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
.thor   move.l  q_qvars,a0
        move.l  (a0),d2
        sub.l   d2,(a0)
        move.l  4(a0),d3
        sub.l   d3,4(a0)
        move.b  THOR_CA,d1              ; flags pending: the routine's copy of the port; none: read it
        and.b   #$C0,d1                 ; (reading the port clears them)
        bne.s   .tp
        move.b  THOR_DA,8(a0)
.tp     move.b  8(a0),d1                ; 0 = pressed; PA3 left, PA4 right
        not.b   d1
        moveq   #0,d0
        btst    #3,d1
        beq.s   .tr
        bset    #0,d0
.tr     btst    #4,d1
        beq.s   .tq
        bset    #1,d0
.tq     rts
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

; ---- mICE: bus mouse, no interrupts. D0-D2 buttons (1 = pressed), D4/D7 phases A/B of X and D5/D6 of Y
; (Gray code: 00 01 11 10 one way, the other way the other). A sample every 20 ms would see jumps of
; several positions, so when the phase moves it is sampled in a burst until it is quiet for ice_q
; samples (about 5 ms) or q_icm in all (about 80 ms); the burst length is calibrated against the 50 Hz
; tick (ice_setup). q_idle does not sleep with this mouse: it samples the port all the frame long. Increasing phase = right / down. A jump of 2 positions between two samples (or the
; first one after a pause) goes the way it was going.
; q_icx: phase X, phase Y, direction X, direction Y (+1 / -1), last raw phase bits, moving
; out: d0 = buttons, d2 = dx, d3 = dy
ice_read:
        moveq   #0,d2
        moveq   #0,d3
        moveq   #0,d4                   ; quiet samples
        moveq   #0,d6
        move.w  q_icm,d6                ; samples left
        moveq   #0,d7
        move.b  q_icmv,d7               ; the first change comes after a pause unless it was moving
        lea     ICE_PORT,a1
        lea     q_icx,a2
.lp     move.b  (a1),d0
        moveq   #0,d1
        move.b  d0,d1
        and.b   #$F0,d1
        cmp.b   4(a2),d1
        bne.s   .ch
        btst    #8,d7                   ; unchanged
        beq.s   .done                   ; (and not started: it is still)
        addq.w  #1,d4
        cmp.w   q_icq,d4
        bhs.s   .done
        subq.w  #1,d6
        bne.s   .lp
        bra.s   .done
.ch     move.b  d1,4(a2)
        bset    #8,d7
        moveq   #0,d4
        bsr     ice_phx
        bsr     ice_ax                  ; d1 = steps in X
        add.l   d1,d2
        bsr     ice_phy
        addq.l  #1,a2
        bsr     ice_ax
        subq.l  #1,a2
        add.l   d1,d3
        clr.b   d7                      ; the next ones are consecutive samples
        subq.w  #1,d6
        bne.s   .lp
.done   move.l  d2,d1
        or.l    d3,d1
        sne     q_icmv
        and.l   #3,d0
        rts

; d0 = port -> d1 = phase 0-3 of X / of Y (the Gray code decoded)
ice_phx:
        moveq   #0,d1
        move.b  d0,d1
        lsr.b   #4,d1
        and.b   #1,d1                   ; D4 = A
        move.b  d0,d5
        lsr.b   #6,d5
        and.b   #2,d5                   ; D7 = B
        or.b    d5,d1
        bra.s   ice_gr
ice_phy:
        moveq   #0,d1
        move.b  d0,d1
        lsr.b   #5,d1
        and.b   #3,d1                   ; D5 = A, D6 = B
ice_gr: move.b  d1,d5
        lsr.b   #1,d5
        eor.b   d5,d1
        rts

; d1 = new phase, a2 -> the axis' phase (its direction at +2), d7 low byte = after a pause -> d1 = signed steps
ice_ax: moveq   #0,d5
        move.b  (a2),d5
        move.b  d1,(a2)
        sub.b   d5,d1
        and.b   #3,d1
        beq.s   .z
        tst.b   d7
        beq.s   .c
        tst.b   2(a2)                   ; after a pause: it was going on in the old direction
        bpl.s   .z
        subq.w  #4,d1
        ext.l   d1
.z      rts
.c      cmp.b   #1,d1
        bne.s   .n1
        move.b  #1,2(a2)
        rts
.n1     cmp.b   #3,d1
        bne.s   .two
        move.b  #-1,2(a2)
        moveq   #-1,d1
        rts
.two    tst.b   2(a2)                   ; 2: no way to tell, the old direction
        bpl.s   .z
        moveq   #-2,d1
        rts

; init: phases from the port, the burst length from the number of samples in one tick
ice_setup:
        lea     q_icx,a2
        move.b  ICE_PORT,d0
        bsr     ice_phx
        move.b  d1,(a2)
        bsr     ice_phy
        move.b  d1,1(a2)
        move.b  #1,2(a2)
        move.b  #1,3(a2)
        and.b   #$F0,d0
        move.b  d0,4(a2)
        clr.b   5(a2)
        move.w  #100,q_icq              ; (without a clock)
        move.w  #400,q_icm
        move.l  q_tick,d2
        move.l  #300000,d3
.w1     cmp.l   q_tick,d2
        bne.s   .g
        subq.l  #1,d3
        bne.s   .w1
        bra.s   .e
.g      move.l  q_tick,d2
        moveq   #0,d3
        lea     ICE_PORT,a1
.c      move.b  (a1),d0                 ; the quiet path of the burst loop, as near as it gets
        and.b   #$F0,d0
        cmp.b   4(a2),d0
        addq.l  #1,d3
        cmp.l   q_tick,d2
        beq.s   .c
        cmp.l   #40000,d3
        bhi.s   .e
        cmp.l   #100,d3
        blo.s   .e
        divu    #8,d3                   ; ~2.5 ms (the burst loop is about twice as slow: 5 ms)
        move.w  d3,q_icq
        cmp.w   #4000,d3
        bls.s   .lm
        move.w  #4000,d3
.lm     lsl.w   #4,d3                   ; ~40 ms (80 ms): a gesture is one burst, as long as the pointer
        move.w  d3,q_icm                ; is drawn only after it (what is lost while drawing cannot be known)
.e      move.b  #M_ICE,q_mouse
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
        cmp.b   #M_ICE,q_mouse
        beq.s   .ice
.i      moveq   #MT_SUSJB,d0
        moveq   #-1,d1
        moveq   #1,d3
        lea     q_flag,a1
        trap    #1
        bsr     qpump
        cmp.l   q_tick,d4
        beq.s   .i
.out    movem.l (sp)+,d0-d3/a0-a3
        rts
; mICE: no interrupts, so a frame is not slept but spent sampling the port; a change of phase goes to
; qpump (ice_read samples the burst)
.ice    lea     ICE_PORT,a1
.sp     move.b  (a1),d0
        and.b   #$F0,d0
        cmp.b   q_icx+4,d0
        beq.s   .nc
        movem.l d4-d7/a1-a2,-(sp)       ; (qpump does a lot before it reads the mouse: take the burst now)
        bsr     ice_read
        add.l   d2,q_icpx
        add.l   d3,q_icpy
        movem.l (sp)+,d4-d7/a1-a2
        bsr     qpump
.nc     cmp.l   q_tick,d4
        beq.s   .sp
        bra.s   .out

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
        cmp.b   #2,d0                   ; CTRL+left / CTRL+right alone: delete left / right (they have their own
        bne.s   .c0                     ; entries in the table: $C2, $CA); except with the keyboard mouse
        cmp.b   #M_KEYS,q_mouse
        beq.s   .c0
        cmp.b   #$C0,d4
        beq.s   .bk
        cmp.b   #$C8,d4
        bne.s   .c0
.bk     or.b    #2,d4
        bra.s   .tb                     ; (d5 = 0: no Ctrl in the keystroke)
.c0     btst    #0,d0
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
        cmp.b   #$E8,d4                 ; F1 click, F2 double click, F3 button hold (drag)
        beq.s   .fk
        cmp.b   #$EC,d4
        beq.s   .fk
        cmp.b   #$F0,d4
        beq.s   .fk
        btst    #2,d5                   ; Ctrl held
        beq.s   .tb
        bsr     kmouse
        beq     .l                      ; it was a mouse key
        bra.s   .tb
.fk     bsr     kfkey
        bra     .l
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

; F1 = click, F2 = double click, F3 = hold the button (a second F3 lets it go: drag)
kfkey:  cmp.b   #$E8,d4
        bne.s   .f2
        addq.l  #1,q_kpend
        rts
.f2     cmp.b   #$EC,d4
        bne.s   .f3
        addq.l  #2,q_kpend
        rts
.f3     eor.b   #1,q_khold
        rts

; keyboard mouse (no QIMSI/QIMI): d4 = QDOS code, d5 = shift state, Ctrl held.
; Ctrl+cursor = 8 pixels (with Shift 2). (The buttons are F1/F2/F3: kfkey.) Z set = the key was used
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
        bra.s   .no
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

; the file P:\GEM_MOUSE (text: QIMSI, QIMI, THOR, ICE or KEYS; upper or lower case) -> d0 = M_xxx
; (M_KEYS, the keyboard, if there is no file or it says anything else; the disk images ship QIMSI)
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
        bne.s   .nk
        moveq   #M_QIMI,d7
        bra.s   .c
.nk     cmp.l   #'keys',d1
        bne.s   .nt
        moveq   #M_KEYS,d7
        bra.s   .c
.nt     cmp.l   #'thor',d1
        bne.s   .ni
        moveq   #M_THOR,d7
        bra.s   .c
.ni     and.l   #$FFFFFF00,d1           ; "ice" and anything after it
        cmp.l   #'ice'<<8,d1
        bne.s   .c
        moveq   #M_ICE,d7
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
; the prefix of the system drive P: (flp1, win2_gem, ... lower case; default flp1) + "_" + the name
q_cfgname:
        movem.l d0/a1-a2,-(sp)
        lea     q_pname+2,a1
        lea     qos_drv+15*16,a2        ; the system drive P:
        tst.b   (a2)
        bne.s   .p
        move.l  #'flp1',q_pname+2       ; (no drive P: the default)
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
