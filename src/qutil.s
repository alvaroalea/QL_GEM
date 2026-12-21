; =============================================================================
; qutil.s - small routines shared by the platform layer and QOS
; =============================================================================

; secs2dos: d0 = seconds since 1961-01-01 (QDOS clock and file dates) ->
; d0 = DOS date << 16 | DOS time (date: year-1980 << 9 | month << 5 | day;
; time: hours << 11 | minutes << 5 | seconds / 2). Valid to 2099.
secs2dos:
        movem.l d1-d7/a0-a1,-(sp)
        move.l  #86400,d1
        bsr     udiv32                  ; d0 = days, d1 = seconds of the day
        move.l  d1,d6
        move.l  d0,d5                   ; d5 = days since 1961-01-01
        ; time = h << 11 | m << 5 | s / 2
        move.l  d6,d0
        move.l  #3600,d1
        bsr     udiv32                  ; d0 = hours, d1 = rest
        move.l  d0,d3
        move.l  d1,d0
        moveq   #60,d1
        bsr     udiv32                  ; d0 = minutes, d1 = seconds
        lsl.w   #8,d3
        lsl.w   #3,d3                   ; hours << 11
        lsl.w   #5,d0
        or.w    d0,d3
        lsr.w   #1,d1
        or.w    d1,d3                   ; d3 = time word
        ; date: year from 1961, then month
        move.w  #1961,d4
.yr     move.l  #365,d0
        move.w  d4,d1
        and.w   #3,d1
        bne.s   .nl
        addq.w  #1,d0                   ; (leap: 1964..2096)
.nl     cmp.l   d0,d5
        blo.s   .mo
        sub.l   d0,d5
        addq.w  #1,d4
        bra.s   .yr
.mo     lea     q_mdays(pc),a0
        moveq   #1,d2                   ; month
.ml     moveq   #0,d0
        move.b  (a0)+,d0
        cmp.w   #2,d2
        bne.s   .nf
        move.w  d4,d1
        and.w   #3,d1
        bne.s   .nf
        addq.w  #1,d0
.nf     cmp.l   d0,d5
        blo.s   .dd
        sub.l   d0,d5
        addq.w  #1,d2
        bra.s   .ml
.dd     addq.w  #1,d5                   ; day 1..31
        sub.w   #1980,d4
        lsl.w   #8,d4
        lsl.w   #1,d4                   ; year << 9
        lsl.w   #5,d2
        or.w    d2,d4
        or.w    d5,d4                   ; d4 = date word
        swap    d4
        move.w  d3,d4
        move.l  d4,d0
        movem.l (sp)+,d1-d7/a0-a1
        rts
; dos2secs: d0 = DOS date << 16 | time -> d0 = seconds since 1961-01-01 (the inverse of
; secs2dos; the date has to be valid: see qos_chkdt)
dos2secs:
        movem.l d1-d7/a0,-(sp)
        move.l  d0,d7                   ; d7 = date << 16 | time
        swap    d0                      ; the date word
        move.w  d0,d1
        and.w   #$1F,d1
        subq.w  #1,d1                   ; day - 1
        move.w  d0,d2
        lsr.w   #5,d2
        and.w   #$F,d2                  ; month
        lsr.w   #8,d0
        lsr.w   #1,d0                   ; year - 1980
        add.w   #1980,d0
        move.w  d0,d4                   ; d4 = year
        moveq   #0,d5                   ; days since 1961-01-01
        move.w  #1961,d3
.y      cmp.w   d4,d3
        bhs.s   .m
        add.l   #365,d5
        move.w  d3,d0
        and.w   #3,d0
        bne.s   .ny
        addq.l  #1,d5
.ny     addq.w  #1,d3
        bra.s   .y
.m      lea     q_mdays(pc),a0
        moveq   #1,d6
.ml     cmp.w   d2,d6
        bhs.s   .d
        moveq   #0,d0
        move.b  (a0)+,d0
        cmp.w   #2,d6
        bne.s   .nf
        move.w  d4,d3
        and.w   #3,d3
        bne.s   .nf
        addq.w  #1,d0
.nf     add.l   d0,d5
        addq.w  #1,d6
        bra.s   .ml
.d      and.l   #$FFFF,d1
        add.l   d1,d5                   ; d5 = days
        move.l  d5,d0
        swap    d0                      ; (days < 65536: days * 86400 = days * $15180)
        clr.w   d0                      ; days << 16
        mulu.w  #$5180,d5
        add.l   d5,d0                   ; d0 = days * 86400
        move.w  d7,d1                   ; the time word
        move.w  d1,d2
        lsr.w   #8,d2
        lsr.w   #3,d2                   ; hours
        mulu.w  #3600,d2
        add.l   d2,d0
        move.w  d1,d2
        lsr.w   #5,d2
        and.w   #$3F,d2                 ; minutes
        mulu.w  #60,d2
        add.l   d2,d0
        and.w   #$1F,d1                 ; seconds / 2
        add.w   d1,d1
        and.l   #$FFFF,d1
        add.l   d1,d0
        movem.l (sp)+,d1-d7/a0
        rts
q_mdays:
        dc.b    31,28,31,30,31,30,31,31,30,31,30,31
        even

; d0 / d1 -> d0 = quotient, d1 = remainder (unsigned 32 bit)
udiv32: movem.l d2-d3,-(sp)
        moveq   #0,d2                   ; remainder
        moveq   #31,d3
.l      add.l   d0,d0
        addx.l  d2,d2
        cmp.l   d1,d2
        blo.s   .n
        sub.l   d1,d2
        addq.l  #1,d0
.n      dbra    d3,.l
        move.l  d2,d1
        movem.l (sp)+,d2-d3
        rts
