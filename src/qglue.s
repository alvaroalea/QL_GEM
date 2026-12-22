; =============================================================================
; qglue.s - what the GEM programs (GEM.PRG = AES, DESKTOP.APP, apps) see of the
; system, in the phase 5 image
;
;   qsys_tab, whose address is in every basepage (+$30):
;       +0  qos_call     GEMDOS: move.w #fn,-(sp) ... jsr (a0)
;       +4  sys_trap2    the old trap #2: d0 = $73 VDI, $c8/$c9 AES, d1 = block
;       +8  -> the AES lock word (the pump does not run hooks while it is != 0)
;       +12 the entry of the AES (the AES puts it there: _takecpm)
;   q5_pump: the platform pump (tick, mouse, keys -> the hooks the AES gave to
;       the VDI), called on every VDI/AES entry
;   q5_main: boot: QOS, platform, VDI buffers, Pexec(GEM.PRG), exit
; =============================================================================
GM      macro                           ; d0 = Malloc(\1)
        move.l  #\1,-(sp)
        move.w  #$48,-(sp)
        jsr     qos_call
        addq.l  #6,sp
        endm

VDISTK_SIZE     equ     8192
FF_DONE_SIZE    equ     (VXMAX+1)*(VYMAX+1)/8
FF_STACK_SIZE   equ     8192
TRN_BIG         equ     8192
FONT_POOL       equ     64*1024

qsys_tab:
        dc.l    qos_call
        dc.l    sys_trap2
        dc.l    0
        dc.l    0
        dc.l    qos_unit                ; +16: d0.b = drive letter -> a0 = its unit (4 characters) or 0

sys_trap2:
        cmp.w   #$73,d0
        beq.s   .vdi
        cmp.w   #$C8,d0
        beq.s   .aes
        cmp.w   #$C9,d0
        beq.s   .aes
        rts
.aes:   bsr     q5_log
        bsr     q5_track
        bsr     q5_pump
        move.l  qsys_tab+12,a0
        jmp     (a0)
.vdi:   bsr     q5_log
        bsr     q5_pump
        cmp.l   #vdistk,sp              ; already on the VDI stack (a hook)?
        blo.s   .sw
        cmp.l   #vdistk+VDISTK_SIZE,sp
        blo.s   .on
.sw:    move.l  sp,a0
        lea     vdistk+VDISTK_SIZE,sp
        move.l  a0,-(sp)
        bsr     gsx_vdi
        move.l  (sp),sp
        rts
.on:    bra     gsx_vdi

; appl_init (10) / appl_exit (19) of a program run by Pexec(0): q5_appl says that it is in the AES
q5_track:
        movem.l d0/a0,-(sp)
        cmp.w   #2,qos_depth
        blo.s   .x
        move.l  d1,a0
        move.l  (a0),a0
        move.w  (a0),d0
        cmp.w   #10,d0
        bne.s   .e
        st      q5_appl
        bra.s   .x
.e:     cmp.w   #19,d0
        bne.s   .x
        clr.b   q5_appl
.x:     movem.l (sp)+,d0/a0
        rts

; (debugging) ring of the last 16 calls: function.w, opcode.w
q5_log: movem.l d0/d2/a0-a1,-(sp)
        move.w  q5_ring,d2
        lea     q5_ringb,a0
        move.w  d0,0(a0,d2.w)
        move.l  d1,a1
        move.l  (a1),a1
        move.w  (a1),2(a0,d2.w)
        addq.w  #4,d2
        and.w   #63,d2
        move.w  d2,q5_ring
        movem.l (sp)+,d0/d2/a0-a1
        rts

q5_pump:
        movem.l d0/a0,-(sp)
        tst.w   q5_norec                ; (a recovered fault is forgotten after 300 calls)
        beq.s   .nr
        subq.w  #1,q5_norec
.nr:
        tst.b   q5_inpump
        bne.s   .x
        tst.l   user_tim                ; (the VDI is not open yet: no hooks)
        beq.s   .x
        move.l  qsys_tab+8,d0
        beq.s   .go
        move.l  d0,a0
        tst.w   (a0)
        bne.s   .x                      ; the AES is in a critical section
.go:    st      q5_inpump
        bsr     qpump
        clr.b   q5_inpump
.x:     movem.l (sp)+,d0/a0
        rts

; ---- CPU exceptions of this job (MT.TRAPV table: slot k at +4k = 0 address error,
; 1 illegal, 2 divide, 3 CHK, 4 TRAPV, 5 privilege violation, 6 trace), entered in
; supervisor mode with the hardware frame on the system stack. A fault of the
; program is recorded (vector, frame, registers) and the job parks in q5_dead
; instead of the ROM's default path, which retries the instruction for ever.
EXH     macro
q5_exh\1:
        move.w  #\1,q5_exv
        move.w  #\2,q5_exfs
        bra     q5_exh
        endm
        EXH     0,8
        EXH     1,0
        EXH     2,0
        EXH     3,0
        EXH     4,0
        EXH     5,0
        EXH     6,0
q5_exh: movem.l d0-d7/a0-a6,q5_exr
        move.l  usp,a0
        move.l  a0,q5_exu
        moveq   #0,d0
        move.w  q5_exfs,d0
        move.l  sp,a0
        lea     q5_exf,a2
        moveq   #14-1,d1
.c:     move.b  (a0)+,(a2)+
        dbra    d1,.c
        lea     0(sp,d0.l),sp           ; (an address error has 8 more bytes)
        clr.w   (sp)                    ; back in user mode, at the recovery (or parked)
        move.l  #q5_dead,2(sp)
        tst.w   q5_norec
        bne.s   .go                     ; a fault while recovering from another: park
        cmp.w   #2,qos_depth
        blo.s   .go                     ; GEM.PRG itself (the AES): nothing to save
        move.l  qsys_tab+8,d0           ; the AES lock word must be free (else the AES failed)
        beq.s   .ok
        move.l  d0,a0
        tst.w   (a0)
        bne.s   .go
.ok:    move.l  #q5_rec,2(sp)           ; a program run by Pexec(0) (a Desktop application)
        move.w  #300,q5_norec
.go:    rte

; A program run by Pexec(0) faulted (the exception left us in user mode, its stack may be
; anything). If it was in the AES (it called appl_init and not yet appl_exit): a form_alert
; and appl_exit, as the program would have done; then Pterm(-1): the Pexec(0) of the AES
; returns an error and the Desktop goes on.
q5_rec:
        lea     q5_estk_end,sp
        tst.b   q5_appl
        beq.s   .px
        clr.b   q5_appl
        lea     q5_pb,a0
        lea     q5_ctl,a1
        move.l  a1,(a0)
        lea     q5_glb,a1
        move.l  a1,4(a0)
        lea     q5_ii,a1
        move.l  a1,8(a0)
        lea     q5_io,a1
        move.l  a1,12(a0)
        lea     q5_ai,a1
        move.l  a1,16(a0)
        lea     q5_ao,a1
        move.l  a1,20(a0)
        lea     q5_ctl,a1               ; form_alert(1, text)
        move.w  #52,(a1)+
        move.w  #1,(a1)+
        move.w  #1,(a1)+
        move.w  #1,(a1)+
        clr.w   (a1)
        move.w  #1,q5_ii
        lea     q5_altxt(pc),a1
        move.l  a1,q5_ai
        ifd     Q5_ALERT
        bsr.s   q5_aes
        endif
        lea     q5_ctl,a1               ; appl_exit()
        move.w  #19,(a1)+
        clr.w   (a1)+
        move.w  #1,(a1)+
        clr.w   (a1)+
        clr.w   (a1)
        bsr.s   q5_aes
.px:    moveq   #0,d0
        bra     qos_pexit
q5_aes: move.l  #q5_pb,d1
        move.w  #$C8,d0
        bra     sys_trap2
q5_altxt:
        dc.b    "[3][The program failed|and was ended.][ OK ]",0
        even
q5_dead:
        moveq   #MT_SUSJB,d0
        moveq   #-1,d1
        moveq   #-1,d3
        lea     q_flag,a1
        trap    #1
        bra.s   q5_dead

q5_exc_setup:
        lea     q5_extab,a1
        move.l  #q5_exh0,(a1)
        move.l  #q5_exh1,4(a1)
        move.l  #q5_exh2,8(a1)
        move.l  #q5_exh3,12(a1)
        move.l  #q5_exh4,16(a1)
        move.l  #q5_exh5,20(a1)
        move.l  #q5_exh6,24(a1)
        moveq   #7,d0                   ; MT.TRAPV for this job
        moveq   #-1,d1
        trap    #1
        rts

; ---- boot. In: a0 = console channel; a1/d1 = memory for the heap; a3 = D$
q5_main:
        movem.l d1-d7/a0-a6,-(sp)
        move.l  a0,d7                   ; d7 = console
        bsr     qos_init                ; (a1, d1, a3 as qboot gives them)
        tst.l   d0
        bne     .out
        move.l  #qsys_tab,qos_systab
        bsr     q5_exc_setup
        move.l  d7,a0
        bsr     plat_init
        ; ---- the VDI: buffers from the QOS heap, fonts
        GM      FF_DONE_SIZE+FF_STACK_SIZE+TRN_BIG
        move.l  d0,ff_done_p
        beq.s   .nobig
        add.l   #FF_DONE_SIZE,d0
        move.l  d0,ff_stack_p
        add.l   #FF_STACK_SIZE,d0
        move.l  d0,ff_stack_end_p
        move.l  d0,trn_p
        move.l  #TRN_BIG,trn_max
        bra.s   .fp
.nobig: lea     trnbuf,a0
        move.l  a0,trn_p
        move.l  #TRN_MAX,trn_max
.fp:    GM      FONT_POOL
        move.l  d0,font_pool_p
        beq.s   .nopool
        move.l  #FONT_POOL,font_pool_len
.nopool bsr     font_init
        ; ---- GEM.PRG
        clr.l   -(sp)                   ; Pexec(0, "P:\GEM.PRG", "", 0)
        pea     q5_tail(pc)
        pea     q5_gem(pc)
        clr.w   -(sp)
        move.w  #$4B,-(sp)
        jsr     qos_call
        lea     16(sp),sp
        move.l  d0,d6
        bsr     plat_exit
        bsr     qos_exit
        move.l  d6,d0
        bpl.s   .out
        moveq   #-1,d0                  ; (GEM.PRG could not be run)
.out:   movem.l (sp)+,d1-d7/a0-a6
        rts

q5_gem: dc.b    "P:\GEM.PRG",0
q5_tail: dc.b   0,0
        even
