; =============================================================================
; qpexec.s - Pexec / Pterm of QOS (phase 5 of GENonQDOS.md); included by qos.s
;
;   Pexec(mode.w, name.l, cmdline.l, env.l)
;     3  load, do not run: returns the basepage (the AES loads its programs so)
;     0  load and run: the program runs as a subroutine of the same QDOS job
;        (its own stack: its startup code sets it); Pterm / an rts ends it
;        and frees what it owns; returns its exit code
;   Pterm(code.w) / Pterm0: back to the Pexec(0) that started the program
;     (E_INVFN if there is none: an AES process that ends is killed by the AES)
;
; Programs: GEMDOS .PRG, $601A header; relocation table in the DRI format.
; The basepage has the address of the system table (qos_systab) at +$30: the
; programs call QOS and the VDI/AES through it instead of the traps.
; Every heap block records its owner (the basepage of the program that was
; running): the blocks of a program that ends are freed.
; =============================================================================

; ---- Pexec
qf_pexec:
        move.w  (a6),d0
        cmp.w   #3,d0
        beq     qos_pload
        tst.w   d0
        bne.s   .inv
        bsr     qos_pload               ; load, then run
        tst.l   d0
        bmi.s   .x
        move.l  d0,a4
        bra     qos_prun
.inv    moveq   #E_INVFN,d0
.x      rts

; the program in a4 runs as a subroutine; the frame (the old context pointer
; and the old owner) is what qos_pexit goes back to
qos_prun:
        addq.w  #1,qos_depth
        move.l  qos_pctx,-(sp)
        move.l  qos_cur_pd,-(sp)
        move.l  sp,qos_pctx
        move.l  a4,qos_cur_pd
        move.l  a4,-(sp)
        pea     qos_ptret(pc)
        move.l  8(a4),a0
        jmp     (a0)
qos_ptret:                              ; the program returned: exit code 0
        moveq   #0,d0
qos_pexit:                              ; d0 = exit code
        move.l  qos_pctx,sp
        move.l  d0,-(sp)
        bsr     qos_conend              ; a program that wrote on the console: the user reads it first
        move.l  qos_cur_pd,d1
        bsr     qos_freepd
        move.l  (sp)+,d0
        move.l  (sp)+,qos_cur_pd
        move.l  (sp)+,qos_pctx
        subq.w  #1,qos_depth
        rts                             ; (to the caller of qos_prun)

; the console of a TOS program (qos.s): "[Press a key]", a key, and the window is closed
; (the Desktop repaints the screen; GEM does not keep it)
qos_conend:
        move.l  qos_conch,d0
        beq.s   .x
        lea     qos_conmsg(pc),a5
.m      move.b  (a5)+,d1
        beq.s   .k
        move.l  qos_conch,a0
        bsr     qos_putc
        bra.s   .m
.k      move.l  qos_conch,a0
        moveq   #IO_FBYTE,d0
        moveq   #-1,d3
        trap    #3
        move.l  qos_conch,a0
        clr.l   qos_conch
        moveq   #IO_CLOSE,d0
        trap    #2
.x      rts
qos_conmsg:
        dc.b    10,"[Press a key]",0
        even

; frees every block owned by d1
qos_freepd:
        move.l  qos_heap,a0
        move.l  a0,d0
        beq.s   .x
        move.l  a0,a1
        add.l   qos_heap_len,a1
.l      cmp.l   a1,a0
        bhs.s   .d
        cmp.l   4(a0),d1
        bne.s   .n
        clr.l   4(a0)
.n      add.l   (a0),a0
        bra.s   .l
.d      bsr     qos_coalesce
.x      rts

qf_pterm0:
        moveq   #0,d0
        bra.s   qos_pt
qf_pterm:
        move.w  (a6),d0
        ext.l   d0
qos_pt: tst.l   qos_pctx
        beq.s   .none
        bra     qos_pexit
.none   moveq   #E_INVFN,d0
        rts

; ---- the loader: name in 2(a6) -> d0 = basepage or a GEMDOS error
qos_pload:
        lea     -32(sp),sp
        move.l  sp,a5                   ; a5 = the 28 bytes of the header
        clr.w   -(sp)                   ; Fopen(name, 0)
        move.l  2(a6),-(sp)
        move.w  #$3D,-(sp)
        jsr     qos_call
        addq.l  #8,sp
        tst.l   d0
        bmi     .out
        move.w  d0,d4                   ; d4 = handle
        moveq   #28,d1                  ; header
        move.l  a5,a0
        bsr     .rd
        cmp.l   #28,d0
        bne     .badfmt
        cmp.w   #$601A,(a5)
        bne     .badfmt
        ; ---- the TPA: the largest free block
        move.l  #-1,-(sp)
        move.w  #$48,-(sp)
        jsr     qos_call
        addq.l  #6,sp
        move.l  d0,d6                   ; d6 = its size
        move.l  2(a5),d1
        add.l   6(a5),d1
        add.l   10(a5),d1
        add.l   #$100,d1                ; needed
        cmp.l   d1,d6
        blo     .nomem
        move.l  d6,-(sp)
        move.w  #$48,-(sp)
        jsr     qos_call
        addq.l  #6,sp
        move.l  d0,d5                   ; d5 = basepage = start of the TPA
        beq     .nomem
        move.l  d5,a4
        subq.l  #8,a4
        move.l  d5,4(a4)                ; the block is owned by the program
        ; ---- basepage
        move.l  d5,a0
        moveq   #$100/4-1,d0
.c      clr.l   (a0)+
        dbra    d0,.c
        move.l  d5,a0
        move.l  a0,(a0)                 ; +00 lowtpa
        move.l  a0,d0
        add.l   d6,d0
        move.l  d0,4(a0)                ; +04 hitpa
        lea     $100(a0),a1
        move.l  a1,8(a0)                ; +08 tbase
        move.l  2(a5),$C(a0)            ; +0C tlen
        add.l   2(a5),a1
        move.l  a1,$10(a0)              ; +10 dbase
        move.l  6(a5),$14(a0)           ; +14 dlen
        add.l   6(a5),a1
        move.l  a1,$18(a0)              ; +18 bbase
        move.l  10(a5),$1C(a0)          ; +1C blen
        lea     $80(a0),a1
        move.l  a1,$20(a0)              ; +20 dta
        move.l  qos_cur_pd,$24(a0)      ; +24 parent
        lea     qos_noenv,a1
        move.l  10(a6),d0
        beq.s   .e0
        move.l  d0,a1
.e0     move.l  a1,$2C(a0)              ; +2C environment
        move.l  qos_systab,$30(a0)      ; +30 system table
        move.l  6(a6),d0                ; +80 command line: length byte + text
        beq.s   .nocmd
        move.l  d0,a1
        lea     $80(a0),a2
        moveq   #0,d0
        move.b  (a1),d0
        cmp.b   #124,d0
        bls.s   .cl
        moveq   #124,d0
.cl     move.b  d0,(a2)+
        addq.l  #1,a1
        subq.w  #1,d0
        bmi.s   .nocmd
.cm     move.b  (a1)+,(a2)+
        dbra    d0,.cm
.nocmd
        ; ---- text + data
        move.l  d5,a0
        move.l  8(a0),a0                ; tbase
        move.l  2(a5),d1
        add.l   6(a5),d1
        bsr     .rd
        move.l  2(a5),d1
        add.l   6(a5),d1
        cmp.l   d1,d0
        bne     .badfmt2
        ; ---- bss: cleared
        move.l  d5,a0
        move.l  $18(a0),a1
        move.l  $1C(a0),d0
        beq.s   .nb
.zb     clr.b   (a1)+
        subq.l  #1,d0
        bne.s   .zb
.nb
        ; ---- relocation (unless the program says it has none)
        tst.w   26(a5)
        bne     .done
        move.l  2(a5),d2
        add.l   6(a5),d2
        add.l   14(a5),d2
        add.l   #28,d2                  ; position of the table
        clr.w   -(sp)                   ; Fseek(pos, handle, 0)
        move.w  d4,-(sp)
        move.l  d2,-(sp)
        move.w  #$42,-(sp)
        jsr     qos_call
        lea     10(sp),sp
        lea     -4(sp),sp               ; first offset
        move.l  sp,a0
        moveq   #4,d1
        bsr     .rd
        cmp.l   #4,d0
        bne.s   .norel
        move.l  (sp)+,d2
        beq.s   .done
        move.l  d5,a0
        move.l  8(a0),d3                ; d3 = tbase (the amount to add)
        move.l  d3,a3
        add.l   d2,a3                   ; a3 -> first long to relocate
        add.l   d3,(a3)
        lea     -256(sp),sp
.rl     move.l  sp,a0
        move.l  #256,d1
        bsr     .rd
        tst.l   d0
        ble.s   .rdone
        move.l  sp,a1
        move.l  d0,d7
        subq.l  #1,d7
.rb     moveq   #0,d0
        move.b  (a1)+,d0
        beq.s   .rdone
        cmp.b   #1,d0
        bne.s   .ra
        add.l   #254,a3
        bra.s   .rn
.ra     add.l   d0,a3
        add.l   d3,(a3)
.rn     dbra    d7,.rb
        bra.s   .rl
.rdone  lea     256(sp),sp
        bra.s   .done
.norel  addq.l  #4,sp
.done   move.w  d4,-(sp)                ; Fclose
        move.w  #$3E,-(sp)
        jsr     qos_call
        addq.l  #4,sp
        move.l  d5,d0
        bra.s   .out
.nomem  moveq   #E_NSMEM,d0
        bra.s   .fail
.badfmt2 move.l d5,d1                   ; (the TPA is given back)
        move.l  d5,-(sp)
        move.w  #$49,-(sp)
        jsr     qos_call
        addq.l  #6,sp
.badfmt moveq   #E_PLFMT,d0
.fail   move.l  d0,d5
        move.w  d4,-(sp)
        move.w  #$3E,-(sp)
        jsr     qos_call
        addq.l  #4,sp
        move.l  d5,d0
.out    lea     32(sp),sp
        rts
; Fread(handle d4, d1 bytes, buffer a0) -> d0
.rd     move.l  a0,-(sp)
        move.l  d1,-(sp)
        move.w  d4,-(sp)
        move.w  #$3F,-(sp)
        jsr     qos_call
        lea     12(sp),sp
        rts
