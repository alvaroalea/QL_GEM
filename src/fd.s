; =============================================================================
; fd.s - Trump Card floppies: track buffer cache and WD1770 driver
;        (shared by the CP/M-68K BIOS and the GEMDOS BIOS)
;
; Physical sector number (LBA) = (cyl*2+side)*9 + sector-1. A track side
; is read in one go into a track buffer (ids 1..9 are in physical order on
; QL/IBM formatted disks). Writes stay in the buffer (dirty bits) until
; flushed.
; Needs: trkbuf, headpos, fd_last*, fd_busy, need_settle, motor_timer,
;        cur_tb, cur_sec, age_ctr, delay_ms, delay_short.
; =============================================================================

TB_DRV          equ     0               ; .b drive, $FF = free
TB_VALID        equ     2               ; .w sectors read ok (bit 0 = sector 1)
TB_DIRTY        equ     4               ; .w sectors to write
TB_TS           equ     6               ; .w cyl*2+side
TB_AGE          equ     8               ; .l LRU stamp
TB_DATA         equ     12
TB_SIZE         equ     TB_DATA+9*512

SECS            equ     9
STEP_RATE       equ     0               ; WD1770 r1r0: 0=6ms 1=12 2=20 3=30
MOTOR_TICKS     equ     150             ; motor off after 3 s idle
selcodes:
        dc.b    $02,$01,$10,$20         ; FLP1 DS0, FLP2 DS1, FLP3 DS3, FLP4 DS2


; =============================================================================
; track buffer cache
; =============================================================================

; get sector d1 (lba) of drive d0 -> a0 = data, d0/Z = 0 ok
; cur_tb/cur_sec are left for the caller (dirty marking)
; keeps d2, d6, d7
get_sector:
        movem.l d2-d7/a1-a3,-(sp)
        move.w  d0,d7
        and.l   #$FFFF,d1
        divu    #SECS,d1
        move.w  d1,d6                   ; ts
        swap    d1
        move.w  d1,d5                   ; sector 0..8
        move.w  d5,cur_sec
        bsr     tb_find                 ; a3 = buffer of d7/d6 or 0
        bne.s   .have
        bsr     tb_alloc                ; a3 = free buffer (written back)
        bne.s   .err
        move.b  d7,TB_DRV(a3)
        move.w  d6,TB_TS(a3)
        clr.w   TB_DIRTY(a3)
        bsr     tb_read_track
.have   addq.l  #1,age_ctr
        move.l  age_ctr,TB_AGE(a3)
        move.l  a3,cur_tb
        move.w  TB_VALID(a3),d0
        btst    d5,d0
        bne.s   .ok
        bsr     tb_read_one             ; try again with full retries
        bne.s   .err
.ok     lea     TB_DATA(a3),a0
        move.w  d5,d0
        mulu    #512,d0
        add.l   d0,a0
        moveq   #0,d0
        movem.l (sp)+,d2-d7/a1-a3
        rts
.err    moveq   #1,d0
        movem.l (sp)+,d2-d7/a1-a3
        rts

; a3 = buffer holding drive d7 track side d6, Z clear if found
tb_find:
        lea     trkbuf,a3
        moveq   #NTRKBUF-1,d0
.llx      cmp.b   TB_DRV(a3),d7
        bne.s   .n
        cmp.w   TB_TS(a3),d6
        beq.s   .f
.n      lea     TB_SIZE(a3),a3
        dbra    d0,.llx
        moveq   #0,d0                   ; Z set: not found
        rts
.f      moveq   #1,d0
        rts

; a3 = least recently used buffer, written back first; d0/Z = 0 ok
tb_alloc:
        lea     trkbuf,a0
        move.l  a0,a3
        moveq   #NTRKBUF-1,d0
.llx      tst.b   TB_DRV(a0)
        bmi.s   .free
        move.l  TB_AGE(a0),d1
        cmp.l   TB_AGE(a3),d1
        bhs.s   .n
        move.l  a0,a3
.n      lea     TB_SIZE(a0),a0
        dbra    d0,.llx
        bsr     tb_flush                ; write back the victim (an error
        move.b  #$FF,TB_DRV(a3)         ; here cannot be reported sensibly)
        moveq   #0,d0
        rts
.free   move.l  a0,a3
        moveq   #0,d0
        rts

; read the whole track side of buffer a3 (one pass, no retries)
tb_read_track:
        clr.w   TB_VALID(a3)
        moveq   #0,d4
.llx      bsr     tb_xfer_read
        bne.s   .n
        move.w  TB_VALID(a3),d0
        bset    d4,d0
        move.w  d0,TB_VALID(a3)
.n      addq.w  #1,d4
        cmp.w   #SECS,d4
        blo.s   .llx
        rts

; read sector d5 (0..8) of buffer a3 with retries
tb_read_one:
        moveq   #4,d3
.r      move.w  d5,d4
        bsr     tb_xfer_read
        beq.s   .ok
        cmp.w   #2,d3
        bhi.s   .n
        move.b  TB_DRV(a3),d0           ; re-calibrate on later retries
        ext.w   d0
        lea     headpos,a0
        move.b  #$FF,0(a0,d0.w)
.n      dbra    d3,.r
        moveq   #1,d0
        rts
.ok     move.w  TB_VALID(a3),d0
        bset    d5,d0
        move.w  d0,TB_VALID(a3)
        moveq   #0,d0
        rts

; read sector d4 (0..8) of buffer a3, one attempt
tb_xfer_read:
        move.w  d4,d0
        mulu    #512,d0
        lea     TB_DATA(a3),a1
        add.l   d0,a1
        moveq   #0,d0
        bra.s   tb_xfer

; write sector d4 (0..8) of buffer a3, one attempt
tb_xfer_write:
        move.w  d4,d0
        mulu    #512,d0
        lea     TB_DATA(a3),a1
        add.l   d0,a1
        moveq   #1,d0
; d0 = 0 read / 1 write, a1 = data, a3 = buffer, d4 = sector 0..8
tb_xfer:
        movem.l d1-d4,-(sp)
        move.b  TB_DRV(a3),d1
        ext.w   d1
        move.w  TB_TS(a3),d2
        moveq   #1,d3
        and.w   d2,d3                   ; side
        lsr.w   #1,d2                   ; cylinder
        addq.w  #1,d4                   ; sector id 1..9
        bsr     fd_sector
        movem.l (sp)+,d1-d4
        tst.l   d0
        rts

; write back dirty sectors of buffer a3 (all in one pass, then retries)
tb_flush:
        tst.b   TB_DRV(a3)
        bmi.s   .ok
        tst.w   TB_DIRTY(a3)
        beq.s   .ok
        movem.l d3-d5,-(sp)
        moveq   #0,d5                   ; error flag
        moveq   #3,d3                   ; passes
.pass   moveq   #0,d4
.ssx      move.w  TB_DIRTY(a3),d0
        btst    d4,d0
        beq.s   .n
        bsr     tb_xfer_write
        bne.s   .n
        move.w  TB_DIRTY(a3),d0
        bclr    d4,d0
        move.w  d0,TB_DIRTY(a3)
.n      addq.w  #1,d4
        cmp.w   #SECS,d4
        blo.s   .ssx
        tst.w   TB_DIRTY(a3)
        beq.s   .done
        move.b  TB_DRV(a3),d0
        ext.w   d0
        lea     headpos,a0
        move.b  #$FF,0(a0,d0.w)         ; re-calibrate and try again
        dbra    d3,.pass
        moveq   #1,d5                   ; give up: data lost, report it
        clr.w   TB_DIRTY(a3)
.done   move.l  d5,d0
        movem.l (sp)+,d3-d5
        rts
.ok     moveq   #0,d0
        rts

; write back every buffer, d0 = 0 or 1 if any write failed
flush_all:
        movem.l d1-d7/a0-a3,-(sp)
        st      fd_busy
        moveq   #0,d7
        lea     trkbuf,a3
        moveq   #NTRKBUF-1,d6
.llx      bsr     tb_flush
        or.l    d0,d7
        lea     TB_SIZE(a3),a3
        dbra    d6,.llx
        move.w  #MOTOR_TICKS,motor_timer
        clr.b   fd_busy
        move.l  d7,d0
        movem.l (sp)+,d1-d7/a0-a3
        rts

; write back the buffers of drive d0
flush_drive:
        movem.l d1-d7/a0-a3,-(sp)
        move.w  d0,d5
        moveq   #0,d7
        lea     trkbuf,a3
        moveq   #NTRKBUF-1,d6
.llx      cmp.b   TB_DRV(a3),d5
        bne.s   .n
        bsr     tb_flush
        or.l    d0,d7
.n      lea     TB_SIZE(a3),a3
        dbra    d6,.llx
        move.l  d7,d0
        movem.l (sp)+,d1-d7/a0-a3
        rts

; write back and forget the buffers of drive d0
drop_drive:
        movem.l d1-d7/a0-a3,-(sp)
        move.w  d0,d5
        bsr     flush_drive
        move.l  d0,d7
        lea     trkbuf,a3
        moveq   #NTRKBUF-1,d6
.llx      cmp.b   TB_DRV(a3),d5
        bne.s   .n
        move.b  #$FF,TB_DRV(a3)
.n      lea     TB_SIZE(a3),a3
        dbra    d6,.llx
        move.l  d7,d0
        movem.l (sp)+,d1-d7/a0-a3
        rts

; =============================================================================
; WD1770 low level
; =============================================================================

; one sector transfer: d0 = 0 read / 1 write, d1 = drive, d2 = cylinder,
; d3 = side, d4 = sector id, a1 = 512 byte buffer. d0 = 0 ok else status
fd_sector:
        movem.l d1-d7/a0-a2,-(sp)
        move.w  d0,d7
        bsr     fd_select
        bsr     fd_seek
        bne     .x
        lea     FDC,a2
        move.b  d4,FDC_SEC(a2)
        moveq   #0,d0
        move.b  #WD_READ,d0
        tst.w   d7
        beq.s   .cmd
        move.b  #WD_WRITE,d0
.cmd    tst.b   need_settle
        beq.s   .ns
        or.b    #WD_E,d0
        clr.b   need_settle
.ns     move.w  sr,-(sp)
        or.w    #$0700,sr               ; no interrupts while bytes fly
        move.b  d0,FDC_CMD(a2)
        move.w  #511,d5
        move.l  #$60000,d6              ; timeout (~2 s)
        tst.w   d7
        bne.s   .wr
.rw     move.b  (a2),d0                 ; status: S1 = DRQ, S0 = busy
        btst    #1,d0
        bne.s   .rb
        subq.l  #1,d6
        beq.s   .tmo
        btst    #0,d0
        bne.s   .rw
        bra.s   .end                    ; finished early: error
.rb     move.b  FDC_DATA(a2),(a1)+
        dbra    d5,.rw
        bra.s   .end
.wr     move.b  (a2),d0
        btst    #1,d0
        bne.s   .wb
        subq.l  #1,d6
        beq.s   .tmo
        btst    #0,d0
        bne.s   .wr
        bra.s   .end
.wb     move.b  (a1)+,FDC_DATA(a2)
        dbra    d5,.wr
.end    move.w  (sp)+,sr
        bsr     fd_wait                 ; end of command
        moveq   #$5C,d1                 ; WP, RNF, CRC, lost data
        and.b   d0,d1
        move.l  d1,d0
        cmp.w   #-1,d5                  ; all 512 bytes moved?
        beq.s   .x
        or.b    #$80,d0
.x      movem.l (sp)+,d1-d7/a0-a2
        tst.l   d0
        rts
.tmo    move.w  (sp)+,sr
        move.b  #WD_FINT,FDC_CMD(a2)
        bsr     delay_short
        moveq   #-1,d0
        bra.s   .x

; select drive d1 side d3, motor on (with spin up delay if it was off)
fd_select:
        movem.l d0-d2/a0,-(sp)
        lea     selcodes(pc),a0
        move.b  0(a0,d1.w),d0
        or.b    #FDCTL_MOTOR,d0
        tst.w   d3
        beq.s   .s0
        or.b    #FDCTL_SIDE,d0
.s0     cmp.b   fd_lastctl,d0
        beq.s   .same
        move.b  fd_lastctl,d2           ; $FF = deselected, motor off
        move.b  d0,FDCCTL
        move.b  d0,fd_lastctl
        cmp.b   fd_lastdrv,d1
        beq.s   .samedrv
        move.b  d1,fd_lastdrv           ; the WD1770 track register is shared:
        lea     headpos,a0              ; load this drive's head position
        move.b  0(a0,d1.w),d0
        cmp.b   #$FF,d0
        beq.s   .samedrv
        move.b  d0,FDC+FDC_TRK
.samedrv
        cmp.b   #$FF,d2                 ; the motor line is common to all
        beq.s   .spin                   ; drives: spin up only if it was off
        btst    #2,d2
        bne.s   .same
.spin   move.w  #500,d0
        bsr     delay_ms
.same   move.w  #MOTOR_TICKS,motor_timer
        movem.l (sp)+,d0-d2/a0
        rts

; seek drive d1 to cylinder d2. d0/Z = 0 ok
fd_seek:
        movem.l d1-d3/a0,-(sp)
        lea     headpos,a0
        add.w   d1,a0
        cmp.b   #$FF,(a0)
        bne.s   .known
        move.b  #WD_RESTORE+STEP_RATE,FDC+FDC_CMD
        bsr     delay_short
        bsr     fd_wait
        bmi.s   .err
        btst    #2,d0                   ; track 0?
        beq.s   .err
        clr.b   (a0)
        st      need_settle
.known  cmp.b   (a0),d2
        beq.s   .ok
        move.b  d2,FDC+FDC_DATA
        move.b  #WD_SEEK+STEP_RATE,FDC+FDC_CMD
        bsr     delay_short
        bsr     fd_wait
        bmi.s   .err
        move.b  d2,(a0)
        st      need_settle
.ok     moveq   #0,d0
        movem.l (sp)+,d1-d3/a0
        rts
.err    move.b  #$FF,(a0)
        moveq   #1,d0
        movem.l (sp)+,d1-d3/a0
        rts

; wait while the WD1770 is busy. d0 = status, negative on timeout
fd_wait:
        move.l  d1,-(sp)
        move.l  #$100000,d1
.wwx      move.b  FDC+FDC_STAT,d0
        btst    #0,d0
        beq.s   .x
        subq.l  #1,d1
        bne.s   .wwx
        move.b  #WD_FINT,FDC+FDC_CMD
        bsr     delay_short
        moveq   #-1,d0
        move.l  (sp)+,d1
        tst.l   d0
        rts
.x      and.l   #$FF,d0
        move.l  (sp)+,d1
        tst.l   d0
        rts

drop_all_buffers:
        lea     trkbuf,a3
        moveq   #NTRKBUF-1,d0
.llx      move.b  #$FF,TB_DRV(a3)
        lea     TB_SIZE(a3),a3
        dbra    d0,.llx
        rts

; format track side d6 of drive d7 (IBM/QL layout, 9 x 512, ids 1..9)
fmt_track:
        lea     trkbuf+TB_DATA,a1       ; 6656 byte image in the cache area
        move.l  a1,a2
        moveq   #60-1,d0
        bsr     .fill4e
        move.w  d6,d2
        lsr.w   #1,d2                   ; cylinder
        moveq   #1,d3
        and.w   d6,d3                   ; side
        moveq   #1,d4                   ; sector id
.sec    moveq   #12-1,d0
        moveq   #0,d1
        bsr     .fill
        moveq   #3-1,d0
        moveq   #-11,d1                 ; $F5 -> A1 sync
        bsr     .fill
        move.b  #$FE,(a1)+              ; id address mark
        move.b  d2,(a1)+
        move.b  d3,(a1)+
        move.b  d4,(a1)+
        move.b  #2,(a1)+                ; 512 bytes
        move.b  #$F7,(a1)+              ; crc
        moveq   #22-1,d0
        bsr     .fill4e
        moveq   #12-1,d0
        moveq   #0,d1
        bsr     .fill
        moveq   #3-1,d0
        moveq   #-11,d1
        bsr     .fill
        move.b  #$FB,(a1)+              ; data address mark
        move.w  #512-1,d0
        moveq   #-$1B,d1                ; $E5
        bsr     .fill
        move.b  #$F7,(a1)+
        moveq   #84-1,d0
        bsr     .fill4e
        addq.w  #1,d4
        cmp.w   #SECS,d4
        bls.s   .sec
        move.w  #6656,d0                ; fill to the end
        add.l   a2,d0
        sub.l   a1,d0
        subq.w  #1,d0
        bsr     .fill4e
        ; write it
        move.w  d7,d1
        bsr     fd_select
        bsr     fd_seek
        bne.s   .x
        move.w  #30,d0
        bsr     delay_ms                ; head settle
        lea     FDC,a0
        move.l  a2,a1
        move.w  sr,-(sp)
        or.w    #$0700,sr
        move.b  #WD_WTRACK,FDC_CMD(a0)
        move.w  #6656-1,d5
        move.l  #$100000,d1
.wwx      move.b  (a0),d0
        btst    #1,d0
        bne.s   .wb
        subq.l  #1,d1
        beq.s   .tmo
        btst    #0,d0
        bne.s   .wwx
        bra.s   .end
.wb     move.b  (a1)+,FDC_DATA(a0)
        dbra    d5,.wwx
.fl     move.b  (a0),d0                 ; keep feeding $4E until the index
        btst    #0,d0
        beq.s   .end
        btst    #1,d0
        beq.s   .fl
        move.b  #$4E,FDC_DATA(a0)
        bra.s   .fl
.end    move.w  (sp)+,sr
        bsr     fd_wait
        and.b   #$44,d0                 ; write protect, lost data
.x      rts
.tmo    move.w  (sp)+,sr
        move.b  #WD_FINT,FDC_CMD(a0)
        moveq   #1,d0
        rts
.fill4e moveq   #$4E,d1
.fill   move.b  d1,(a1)+
        dbra    d0,.fill
        rts
