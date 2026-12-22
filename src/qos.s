; =============================================================================
; qos.s - QOS: the GEMDOS replacement on top of QDOS (phase 4 of GENonQDOS.md)
;
; Same call convention as the GEMDOS trap #1 the DRI binaries use, but with a
; subroutine call:      <push arguments, right to left>
;                       move.w  #function,-(sp)
;                       jsr     qos_call
;                       <pop>
; Function numbers are GEMDOS's. Result in d0 (negative: GEMDOS error). d3-d7
; and a3-a6 are kept; d0-d2/a0-a2 are not.
;
;   memory   Malloc $48, Mfree $49, Mshrink $4A       own allocator on one
;                                                      QDOS heap block
;   files    Fcreate $3C Fopen $3D Fclose $3E Fread $3F Fwrite $40 Fdelete $41
;            Fseek $42 Fattrib $43 Frename $56 Fdatime $57
;   search   Fsetdta $1A Fsfirst $4E Fsnext $4F
;   drives   Dsetdrv $0E Dgetdrv $19 Dfree $36 Dcreate $39 Ddelete $3A
;            Dsetpath $3B Dgetpath $47
;   others   Super $20 (always "user"), Cconout/Cprnout/Crawio (nothing),
;            Pexec $4B (modes 0 and 3) / Pterm $4C / Pterm0 $00: qpexec.s
;
; Names (stage "a" of section 4): GEMDOS paths X:\DIR\NAME.EXT become QDOS
; names UUUU_DIR_NAME_EXT; the unit of each drive letter is in the table
; qos_drv (defaults A=FLP1 B=FLP2 C=RAM1 D=WIN1, or the file flp1_GEM_DRV,
; one "X=UUUU" per line). Directory entries are shown as NAME.EXT: the part
; after the last "_" is the extension; names that do not fit 8+3 are hidden.
;
; Registers across QDOS traps: only d4-d7/a4-a6 and memory are safe.
; =============================================================================

QOS_SYS         equ     15              ; the system drive P:
QOS_DRVSZ       equ     16              ; bytes of each entry of qos_drv: prefix, NUL ended
QOS_HDR         equ     8               ; heap block header: size, used flag
QOS_MINHEAP     equ     32*1024

; ---------------------------------------------------------------- init / exit
; In: a1 = start and d1 = length of the memory for the heap, a3 = command string. Out: d0 = 0 or a GEMDOS error.
qos_init:
        movem.l d1-d7/a0-a6,-(sp)
        ; ---- default drives: A=FLP1 B=FLP2 C=WIN1 M=RAM1, P = the system drive (D$)
        lea     qos_drv,a0
        move.w  #QOS_DRVSZ*16/4-1,d0
.z      clr.l   (a0)+
        dbra    d0,.z
        lea     qos_drv,a0
        move.l  #'FLP1',(a0)
        move.l  #'FLP2',QOS_DRVSZ(a0)
        move.l  #'WIN1',2*QOS_DRVSZ(a0)
        move.l  #'RAM1',12*QOS_DRVSZ(a0)
        move.l  #'FLP1',QOS_SYS*QOS_DRVSZ(a0)
        bsr     qos_loadcfg
        bsr     qos_readdrv
        move.w  #QOS_SYS,qos_curdrv     ; the programs find GEM.RSC, ASSIGN.SYS... in the current drive
.cdok   lea     qos_hand,a0
        moveq   #QOS_NHAND-1,d0
.h      clr.l   (a0)+
        dbra    d0,.h
        lea     qos_dtab,a0
        move.w  #QOS_NDTA*QOS_DTASZ/4-1,d0
.t      clr.l   (a0)+
        dbra    d0,.t
        lea     qos_path,a0
        move.w  #16*64/4-1,d0
.p      clr.l   (a0)+
        dbra    d0,.p
        lea     qos_defdta,a0
        move.l  a0,qos_dta
        ; ---- the heap: a1 = start, d1 = bytes (the data space of the QDOS job)
        ;      (MT.ALCHP is not used: a big request hangs JS in sQLux, and the
        ;      common heap may be in the slow internal RAM)
        move.l  a1,d0
        addq.l  #7,d0
        and.l   #-8,d0                  ; aligned start
        sub.l   a1,d0
        sub.l   d0,d1
        add.l   d0,a1
        and.l   #-8,d1
        cmp.l   #QOS_MINHEAP,d1
        blt.s   .nomem
        move.l  a1,qos_heap
        move.l  d1,qos_heap_len
        move.l  d1,(a1)                 ; one free block
        clr.l   4(a1)
        moveq   #0,d0
        bra.s   .x
.nomem  moveq   #E_NSMEM,d0
.x      movem.l (sp)+,d1-d7/a0-a6
        rts

; the unit of a drive letter: d0.b = letter -> a0 = "FLP1" (4 bytes, not NUL ended) or 0
qos_unit:
        and.w   #$FF,d0
        bsr     qos_upc
        sub.b   #'A',d0
        bcs.s   .no
        cmp.b   #16,d0
        bhs.s   .no
        and.w   #$FF,d0
        lsl.w   #4,d0
        lea     qos_drv,a0
        add.w   d0,a0
        tst.b   (a0)
        bne.s   .x
.no     suba.l  a0,a0
.x      rts

; closes everything and gives the heap back
qos_exit:
        movem.l d0-d7/a0-a6,-(sp)
        lea     qos_hand,a5
        moveq   #QOS_NHAND-1,d6
.h      move.l  (a5),d0
        beq.s   .nh
        move.l  d0,a0
        moveq   #IO_CLOSE,d0
        trap    #2
        clr.l   (a5)
.nh     addq.l  #4,a5
        dbra    d6,.h
        move.l  qos_conch,d0            ; the console of the TOS programs
        beq.s   .nc
        move.l  d0,a0
        moveq   #IO_CLOSE,d0
        trap    #2
        clr.l   qos_conch
.nc     lea     qos_dtab,a5
        moveq   #QOS_NDTA-1,d6
.d      move.l  4(a5),d0
        beq.s   .nd
        move.l  d0,a0
        moveq   #IO_CLOSE,d0
        trap    #2
        clr.l   4(a5)
.nd     lea     QOS_DTASZ(a5),a5
        dbra    d6,.d
        clr.l   qos_heap                ; (the heap is the job's: nothing to give back)
.x      movem.l (sp)+,d0-d7/a0-a6
        rts

; The system drive P: (where GEM lives: GEM_PRG, the .RSC, fonts, GEM_DRV, GEM_MOUSE, GEM_KEY...)
; is the prefix in the command string (the SuperBASIC D$ of qboot): "FLP1", "WIN1", "WIN2_GEM"
; (a trailing "_" is ignored; up to 15 characters). a3 = QL string (word length + text) or 0 (FLP1).
qos_loadcfg:
        movem.l d1-d2/a0-a3,-(sp)
        move.l  a3,d0
        beq.s   .x
        moveq   #0,d2
        move.w  (a3)+,d2
        beq.s   .x
        lea     qos_drv+QOS_SYS*QOS_DRVSZ,a1
        moveq   #QOS_DRVSZ/4-1,d1
.z      clr.l   (a1)+
        dbra    d1,.z
        lea     qos_drv+QOS_SYS*QOS_DRVSZ,a1
        moveq   #QOS_DRVSZ-2,d1
.c      subq.w  #1,d2
        bmi.s   .e
        move.b  (a3)+,d0
        cmp.b   #' ',d0
        bls.s   .e
        cmp.b   #',',d0
        beq.s   .e
        bsr     qos_upc
        move.b  d0,(a1)+
        dbra    d1,.c
.e      lea     qos_drv+QOS_SYS*QOS_DRVSZ,a0
        tst.b   (a0)
        bne.s   .s
        move.l  #'FLP1',(a0)            ; (empty: the default)
        bra.s   .x
.s      cmp.b   #'_',-1(a1)
        bne.s   .x
        clr.b   -1(a1)
.x      movem.l (sp)+,d1-d2/a0-a3
        rts

; The other drives: the text file P:\GEM_DRV, "A=FLP1 B=FLP2 C=WIN1 M=RAM1 E=WIN2_GAMES ..." (separators:
; comma, blank, line end; a letter A-O and a QDOS prefix of up to 15 characters). If there is no file (or it
; is empty) the defaults stay: A=FLP1 B=FLP2 C=WIN1 M=RAM1. There is no detection: only those drives exist.
qos_readdrv:
        movem.l d1-d7/a0-a6,-(sp)
        lea     qos_tmp+2,a1
        lea     qos_drv+QOS_SYS*QOS_DRVSZ,a0
.p      move.b  (a0)+,d0
        beq.s   .pe
        move.b  d0,(a1)+
        bra.s   .p
.pe     lea     qos_drvname(pc),a0
.n      move.b  (a0)+,(a1)+
        bne.s   .n
        subq.l  #1,a1
        lea     qos_tmp,a0
        move.l  a1,d0
        sub.l   a0,d0
        subq.l  #2,d0
        move.w  d0,(a0)
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #1,d3                   ; old file, shared
        trap    #2
        tst.l   d0
        bne     .x
        move.l  a0,a4
        moveq   #IO_FSTRG,d0
        moveq   #0,d1
        move.w  #511,d2
        moveq   #-1,d3
        lea     qos_cfg,a1
        trap    #3                      ; (ERR.EF at the end: the bytes read stay)
        moveq   #0,d5
        move.w  d1,d5
        move.l  a4,a0
        moveq   #IO_CLOSE,d0
        trap    #2
        lea     qos_cfg,a0
        clr.b   0(a0,d5.w)
        tst.w   d5
        beq.s   .x
        lea     qos_drv,a1              ; the file replaces the defaults (not P:)
        move.w  #QOS_SYS*QOS_DRVSZ/4-1,d0
.c      clr.l   (a1)+
        dbra    d0,.c
.l      move.b  (a0)+,d0
        beq.s   .x
        cmp.b   #' ',d0
        bls.s   .l
        cmp.b   #',',d0
        beq.s   .l
        bsr     qos_upc
        sub.b   #'A',d0
        bcs.s   .skip
        cmp.b   #QOS_SYS,d0             ; (P: is the system drive, set by D$)
        bhs.s   .skip
        cmp.b   #'=',(a0)
        bne.s   .skip
        and.w   #$FF,d0
        lsl.w   #4,d0
        lea     qos_drv,a1
        add.w   d0,a1
        addq.l  #1,a0
        moveq   #QOS_DRVSZ-2,d1
.u      move.b  (a0)+,d0
        cmp.b   #' ',d0
        bls.s   .short
        cmp.b   #',',d0
        beq.s   .short
        bsr     qos_upc
        move.b  d0,(a1)+
        dbra    d1,.u
        bra.s   .skip
.short  subq.l  #1,a0
        cmp.b   #'_',-1(a1)             ; "WIN2_GEM_" = "WIN2_GEM"
        bne.s   .skip
        clr.b   -1(a1)
.skip   move.b  (a0)+,d0                ; to the next separator
        beq.s   .x
        cmp.b   #' ',d0
        bls.s   .l
        cmp.b   #',',d0
        bne.s   .skip
        bra.s   .l
.x      movem.l (sp)+,d1-d7/a0-a6
        rts
qos_drvname:
        dc.b    "_GEM_DRV",0
        even

qos_upc:
        cmp.b   #'a',d0
        blo.s   .x
        cmp.b   #'z',d0
        bhi.s   .x
        sub.b   #32,d0
.x      rts

; ---------------------------------------------------------------- dispatcher
qos_call:
        movem.l d3-d7/a3-a6,-(sp)
        lea     36+4(sp),a6             ; the function word
        move.w  (a6)+,d0                ; a6 = the arguments
        lea     qos_fntab(pc),a0
.f      move.w  (a0)+,d1
        bmi.s   .bad
        move.w  (a0)+,d2
        cmp.w   d0,d1
        bne.s   .f
        lea     qos_fntab(pc),a1
        add.w   d2,a1
        jsr     (a1)
        bra.s   .x
.bad    moveq   #E_INVFN,d0
.x
        ifd     QOS_TRACE
        movem.l d1/a0,-(sp)             ; ring of the last calls: function.w, result.w, 1st argument.l
        move.w  qos_trp,d1
        lea     qos_trb,a0
        move.w  -2(a6),0(a0,d1.w)       ; (a6 is past the function word)
        move.w  d0,2(a0,d1.w)
        move.l  (a6),4(a0,d1.w)
        addq.w  #8,d1
        and.w   #255,d1
        move.w  d1,qos_trp
        movem.l (sp)+,d1/a0
        endc
        movem.l (sp)+,d3-d7/a3-a6
        rts

QF      macro
        dc.w    \1,\2-qos_fntab
        endm
qos_fntab:
        QF      $00,qf_pterm0
        QF      $01,qf_conin
        QF      $02,qf_cconout
        QF      $05,qf_none
        QF      $06,qf_none
        QF      $07,qf_conin
        QF      $08,qf_conin
        QF      $09,qf_cconws
        QF      $0B,qf_cconis
        QF      $0E,qf_dsetdrv
        QF      $19,qf_dgetdrv
        QF      $1A,qf_fsetdta
        QF      $20,qf_super
        QF      $2A,qf_tgetdate
        QF      $2B,qf_tsetdate
        QF      $2C,qf_tgettime
        QF      $2D,qf_tsettime
        QF      $36,qf_dfree
        QF      $39,qf_dcreate
        QF      $3A,qf_ddelete
        QF      $3B,qf_dsetpath
        QF      $3C,qf_fcreate
        QF      $3D,qf_fopen
        QF      $3E,qf_fclose
        QF      $3F,qf_fread
        QF      $40,qf_fwrite
        QF      $41,qf_fdelete
        QF      $42,qf_fseek
        QF      $43,qf_fattrib
        QF      $47,qf_dgetpath
        QF      $48,qf_malloc
        QF      $49,qf_mfree
        QF      $4A,qf_mshrink
        QF      $4B,qf_pexec
        QF      $4C,qf_pterm
        QF      $4E,qf_fsfirst
        QF      $4F,qf_fsnext
        QF      $56,qf_frename
        QF      $57,qf_fdatime
        ifd     QOS_PRESENT
        QF      $FF,qf_ticks
        endc
        dc.w    -1

qf_none:
        moveq   #0,d0
        rts
        ifd     QOS_PRESENT
qf_ticks:                               ; the 50 Hz counter (QM games: qg_ticks)
        move.l  q_tick,d0
        rts
        endc
qf_super:                               ; there is no supervisor: always "user"
        moveq   #0,d0
        rts

; QDOS error (d0) -> GEMDOS error
qos_err:
        move.l  d0,qos_lerr             ; (the last QDOS error, for debugging)
        cmp.l   #ERR_NF,d0
        bne.s   .1
        moveq   #E_FILNF,d0
        rts
.1      cmp.l   #-12,d0                 ; bad name
        bne.s   .2
        moveq   #E_PTHNF,d0
        rts
.2      cmp.l   #ERR_EX,d0              ; exists, in use, read only
        beq.s   .acc
        cmp.l   #ERR_IU,d0
        beq.s   .acc
        cmp.l   #-20,d0
        beq.s   .acc
        cmp.l   #-3,d0                  ; out of memory
        bne.s   .3
        moveq   #E_NSMEM,d0
        rts
.3      cmp.l   #-6,d0                  ; channel not open
        bne.s   .4
        moveq   #E_IHNDL,d0
        rts
.4      cmp.l   #-11,d0                 ; drive full
        bne.s   .5
        moveq   #E_WRITF,d0
        rts
.5      moveq   #E_ERROR,d0
        rts
.acc    moveq   #E_ACCDN,d0
        rts

; ---------------------------------------------------------------- memory
; heap = blocks of: size.l (with the header, multiple of 8), used.l, data.
; Malloc(size.l): -1 = size of the largest free block
qf_malloc:
        move.l  (a6),d1
        move.l  qos_heap,a0
        move.l  qos_heap,d0
        beq     .none
        cmp.l   #-1,d1
        beq.s   .largest
        tst.l   d1
        bmi     .none
        addq.l  #7,d1
        and.l   #-8,d1
        add.l   #QOS_HDR,d1             ; d1 = block size needed
        move.l  a0,a1
        add.l   qos_heap_len,a1         ; a1 = end
.s      cmp.l   a1,a0
        bhs     .none
        tst.l   4(a0)
        bne.s   .nx
        move.l  (a0),d2
        cmp.l   d1,d2
        bhs.s   .fit
.nx     add.l   (a0),a0
        bra.s   .s
.fit    sub.l   d1,d2                   ; split if what is left can be a block
        cmp.l   #QOS_HDR+8,d2
        blo.s   .take
        move.l  d1,(a0)
        lea     0(a0,d1.l),a2
        move.l  d2,(a2)
        clr.l   4(a2)
.take   move.l  qos_cur_pd,d0           ; the owner (1 if none)
        bne.s   .own
        moveq   #1,d0
.own    move.l  d0,4(a0)
        lea     QOS_HDR(a0),a0
        move.l  a0,d0
        rts
.none   moveq   #0,d0
        rts
.largest:
        moveq   #0,d0
        move.l  a0,a1
        add.l   qos_heap_len,a1
.l      cmp.l   a1,a0
        bhs.s   .ld
        tst.l   4(a0)
        bne.s   .ln
        move.l  (a0),d2
        sub.l   #QOS_HDR,d2
        cmp.l   d0,d2
        bls.s   .ln
        move.l  d2,d0
.ln     add.l   (a0),a0
        bra.s   .l
.ld     rts

; the block whose data starts at d1 -> a0 (or Z flag clear/ d0 = E_IMBA)
qos_findblk:
        move.l  qos_heap,a0
        move.l  a0,d0
        beq.s   .bad
        move.l  a0,a1
        add.l   qos_heap_len,a1
        lea     QOS_HDR(a0),a2
.s      cmp.l   a1,a0
        bhs.s   .bad
        lea     QOS_HDR(a0),a2
        cmp.l   a2,d1
        bne.s   .n
        tst.l   4(a0)
        beq.s   .bad                    ; free block
        moveq   #0,d0
        rts
.n      add.l   (a0),a0
        bra.s   .s
.bad    moveq   #E_IMBA,d0
        rts

; merges every free block with the free one after it
qos_coalesce:
        move.l  qos_heap,a0
        move.l  a0,a1
        add.l   qos_heap_len,a1
.s      cmp.l   a1,a0
        bhs.s   .x
        move.l  (a0),d0
        lea     0(a0,d0.l),a2
        tst.l   4(a0)
        bne.s   .n
        cmp.l   a1,a2
        bhs.s   .x
        tst.l   4(a2)
        bne.s   .n
        add.l   (a2),d0                 ; absorb the next one, look again
        move.l  d0,(a0)
        bra.s   .s
.n      move.l  a2,a0
        bra.s   .s
.x      rts

qf_mfree:
        move.l  (a6),d1
        bsr     qos_findblk
        tst.l   d0
        bne.s   .x
        clr.l   4(a0)
        bsr     qos_coalesce
        moveq   #0,d0
.x      rts

; Mshrink(0.w, addr.l, newsize.l)
qf_mshrink:
        move.l  2(a6),d1
        bsr     qos_findblk
        tst.l   d0
        bne.s   .x
        move.l  6(a6),d1
        addq.l  #7,d1
        and.l   #-8,d1
        add.l   #QOS_HDR,d1
        move.l  (a0),d2
        cmp.l   d2,d1
        bhi.s   .grow                   ; (only shrinking)
        sub.l   d1,d2
        cmp.l   #QOS_HDR+8,d2
        blo.s   .ok
        move.l  d1,(a0)
        lea     0(a0,d1.l),a2
        move.l  d2,(a2)
        clr.l   4(a2)
        bsr     qos_coalesce
.ok     moveq   #0,d0
.x      rts
.grow   moveq   #E_NSMEM,d0
        rts

; ---------------------------------------------------------------- names
; xlate: a0 = GEMDOS path (C string) -> qos_nm1 = QDOS name (word length +
; text), d2.w = drive. d0 = 0 or a GEMDOS error. Uses d1-d3/a0-a3.
;   "C:\GAMES\PONG.PRG"  -> "RAM1_GAMES_PONG_PRG"   (C: = RAM1)
;   "NAME.EXT"           -> current drive and directory, then NAME_EXT
;   "." and ".." components are resolved here
xlate:  moveq   #0,d2
        move.w  qos_curdrv,d2
        move.b  (a0),d0
        beq.s   .drv
        cmp.b   #':',1(a0)
        bne.s   .drv
        bsr     qos_upc
        sub.b   #'A',d0
        bcs     .baddrv
        cmp.b   #16,d0
        bhs     .baddrv
        moveq   #0,d2
        move.b  d0,d2
        addq.l  #2,a0
.drv    move.w  d2,d1
        lsl.w   #4,d1
        lea     qos_drv,a1
        add.w   d1,a1
        tst.b   (a1)
        beq     .baddrv
        lea     qos_nm1+2,a2
.pf     move.b  (a1)+,d0
        beq.s   .pfe
        move.b  d0,(a2)+
        bra.s   .pf
.pfe    move.b  #'_',(a2)+
        move.l  a2,a3                   ; a3 = start of what follows the unit (the prefix of the drive)
        lea     qos_nm1+2,a1
        move.l  a2,d0
        sub.l   a1,d0
        move.w  d0,qos_pfl
        move.b  (a0),d0
        cmp.b   #'\',d0
        beq.s   .abs
        cmp.b   #'/',d0
        beq.s   .abs
        move.w  d2,d1                   ; relative: the current directory first
        lsl.w   #6,d1
        lea     qos_path,a1
        add.w   d1,a1
.cd     move.b  (a1)+,d0
        beq.s   .cdd
        move.b  d0,(a2)+
        bra.s   .cd
.cdd    bra.s   .nxt
.abs    addq.l  #1,a0
.nxt    lea     qos_nm1+2+41,a1
        cmp.l   a1,a2
        bhs     .long
        move.b  (a0)+,d0
        beq     .done
        cmp.b   #'\',d0
        beq.s   .sep
        cmp.b   #'/',d0
        beq.s   .sep
        cmp.b   #'.',d0
        bne.s   .ch
        cmp.l   a3,a2                   ; a dot at the start of a component?
        beq.s   .cs
        cmp.b   #'_',-1(a2)
        bne.s   .ext
.cs     move.b  (a0),d1
        beq.s   .one                    ; "." at the end
        cmp.b   #'\',d1
        beq.s   .one1
        cmp.b   #'.',d1
        bne.s   .ext                    ; ".name": a plain dot
        move.b  1(a0),d1
        beq.s   .up
        cmp.b   #'\',d1
        beq.s   .up
        bra.s   .ext
.one1   addq.l  #1,a0                   ; ".\" : nothing
.one    bra.s   .nxt
.up     addq.l  #1,a0                   ; ".." : drop the last component
        cmp.l   a3,a2
        bls.s   .upd
        subq.l  #1,a2                   ; its closing "_"
.u3     cmp.l   a3,a2
        bls.s   .upd
        cmp.b   #'_',-1(a2)
        beq.s   .upd
        subq.l  #1,a2
        bra.s   .u3
.upd    move.b  (a0),d1                 ; skip the "\" after ".."
        cmp.b   #'\',d1
        bne.s   .nxt
        addq.l  #1,a0
        bra     .nxt
.sep    move.b  #'_',(a2)+
        bra     .nxt
.ext    move.b  #'_',(a2)+              ; the dot between name and extension
        bra     .nxt
.ch     move.b  d0,(a2)+
        bra     .nxt
.done   lea     qos_nm1+2,a1
        move.l  a2,d0
        sub.l   a1,d0
        move.w  d0,qos_nm1
        moveq   #0,d0
        rts
.baddrv moveq   #E_DRIVE,d0
        rts
.long   moveq   #E_PTHNF,d0
        rts

; a name that is a directory path (ends in "\"): qos_nm1 already ends in "_"

; copies the QDOS name of qos_nm1 to a C string at a1 (for debugging) -- unused

; ---------------------------------------------------------------- handles
; d0.w = handle -> d0.l = QDOS channel or 0
qos_h2ch:
        and.l   #$FFFF,d0
        sub.w   #6,d0
        bcs.s   .no
        cmp.w   #QOS_NHAND,d0
        bhs.s   .no
        lsl.w   #2,d0
        lea     qos_hand,a0
        move.l  0(a0,d0.w),d0
        rts
.no     moveq   #0,d0
        rts

; stores the QDOS channel d1 in a free handle -> d0.w = handle or E_NHNDL
qos_newh:
        lea     qos_hand,a0
        moveq   #0,d0
.s      tst.l   (a0)+
        beq.s   .got
        addq.w  #1,d0
        cmp.w   #QOS_NHAND,d0
        blo.s   .s
        moveq   #E_NHNDL,d0
        rts
.got    move.l  d1,-4(a0)
        add.w   #6,d0
        rts

; ---------------------------------------------------------------- files
; Fopen(name.l, mode.w)
qf_fopen:
        move.l  (a6),a0
        bsr     xlate
        tst.l   d0
        bne.s   .x
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #1,d3                   ; old file, shared (read only)
        tst.w   4(a6)
        beq.s   .ro
        moveq   #0,d3                   ; to write: exclusive (and Frename needs it)
.ro     lea     qos_nm1,a0
        trap    #2
        tst.l   d0
        bne.s   .err
        move.l  a0,d1
        bsr     qos_newh
        tst.l   d0
        bpl.s   .x
        move.l  d1,a0                   ; no free handle: close it again
        move.l  d0,d4
        moveq   #IO_CLOSE,d0
        trap    #2
        move.l  d4,d0
.x      rts
.err    bra     qos_err

; Fcreate(name.l, attr.w): overwrites (QDOS "new" refuses an existing file)
qf_fcreate:
        move.l  (a6),a0
        bsr     xlate
        tst.l   d0
        bne.s   .x
        moveq   #IO_DELET,d0
        moveq   #-1,d1
        lea     qos_nm1,a0
        trap    #2                      ; (error ignored: it may not exist)
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #2,d3                   ; new
        lea     qos_nm1,a0
        trap    #2
        tst.l   d0
        bne.s   .err
        move.l  a0,d1
        bsr     qos_newh
        tst.l   d0
        bpl.s   .x
        move.l  d1,a0
        move.l  d0,d4
        moveq   #IO_CLOSE,d0
        trap    #2
        move.l  d4,d0
.x      rts
.err    bra     qos_err

; Fclose(handle.w)
qf_fclose:
        move.w  (a6),d4
        move.w  d4,d0
        bsr     qos_h2ch
        tst.l   d0
        beq.s   .bad
        move.l  d0,a0
        sub.w   #6,d4
        lsl.w   #2,d4
        lea     qos_hand,a1
        clr.l   0(a1,d4.w)
        moveq   #IO_CLOSE,d0
        trap    #2
        moveq   #0,d0
        rts
.bad    moveq   #E_IHNDL,d0
        rts

; Fread(handle.w, count.l, buffer.l) -> bytes read
qf_fread:
        move.w  (a6),d0
        cmp.w   #-1,d0
        beq     qos_conread
        cmp.w   #2,d0
        bls     qos_conread             ; handles 0..2 and -1: the console
        bsr     qos_h2ch
        tst.l   d0
        beq.s   .bad
        move.l  d0,a4                   ; channel
        move.l  2(a6),d5                ; left
        move.l  6(a6),a5                ; where
        moveq   #0,d6                   ; done
.l      tst.l   d5
        ble.s   .end
        move.l  d5,d2
        cmp.l   #16384,d2
        bls.s   .c
        move.l  #16384,d2
.c      move.l  a5,a1
        move.l  a4,a0
        moveq   #IO_FSTRG,d0
        moveq   #-1,d3
        trap    #3
        move.l  d0,d7
        add.l   d1,d6
        add.l   d1,a5
        sub.l   d1,d5
        tst.l   d7
        bne.s   .stop                   ; end of file or an error
        tst.l   d1
        bne.s   .l
.stop   tst.l   d7
        beq.s   .end
        cmp.l   #ERR_EF,d7
        beq.s   .end
        tst.l   d6
        bne.s   .end
        move.l  d7,d0
        bra     qos_err
.end    move.l  d6,d0
        rts
.bad    moveq   #E_IHNDL,d0
        rts

; Fwrite(handle.w, count.l, buffer.l) -> bytes written
qf_fwrite:
        move.w  (a6),d0
        cmp.w   #-1,d0
        beq     qos_conwrite
        cmp.w   #2,d0
        bls     qos_conwrite
        bsr     qos_h2ch
        tst.l   d0
        beq.s   .bad
        move.l  d0,a4
        move.l  2(a6),d5
        move.l  6(a6),a5
        moveq   #0,d6
.l      tst.l   d5
        ble.s   .end
        move.l  d5,d2
        cmp.l   #16384,d2
        bls.s   .c
        move.l  #16384,d2
.c      move.l  a5,a1
        move.l  a4,a0
        moveq   #IO_SSTRG,d0
        moveq   #-1,d3
        trap    #3
        move.l  d0,d7
        add.l   d1,d6
        add.l   d1,a5
        sub.l   d1,d5
        tst.l   d7
        beq.s   .l
        tst.l   d6
        bne.s   .end
        move.l  d7,d0
        bra     qos_err
.end    move.l  d6,d0
        rts
.bad    moveq   #E_IHNDL,d0
        rts

; Fdelete(name.l)
qf_fdelete:
        move.l  (a6),a0
        bsr     xlate
        tst.l   d0
        bne.s   .x
        moveq   #IO_DELET,d0
        moveq   #-1,d1
        lea     qos_nm1,a0
        trap    #2
        tst.l   d0
        beq.s   .x
        bra     qos_err
.x      rts

; Fseek(offset.l, handle.w, mode.w) -> new position (0 start, 1 here, 2 end)
qf_fseek:
        move.w  4(a6),d0
        bsr     qos_h2ch
        tst.l   d0
        beq.s   .bad
        move.l  d0,a4
        move.l  (a6),d4                 ; offset
        move.w  6(a6),d5
        cmp.w   #1,d5
        beq.s   .rel
        cmp.w   #2,d5
        bne.s   .abs
        lea     qos_ebuf,a1             ; from the end: length from the header
        move.l  a4,a0
        moveq   #FS_HEADR,d0
        moveq   #64,d2
        moveq   #-1,d3
        trap    #3
        tst.l   d0
        bne.s   .err
        move.l  qos_ebuf,d0
        add.l   d0,d4
.abs    move.l  d4,d1
        move.l  a4,a0
        moveq   #FS_POSAB,d0
        moveq   #-1,d3
        trap    #3
        bra.s   .res
.rel    move.l  d4,d1
        move.l  a4,a0
        moveq   #FS_POSRE,d0
        moveq   #-1,d3
        trap    #3
.res    tst.l   d0
        bne.s   .err
        move.l  d1,d0
        rts
.err    bra     qos_err
.bad    moveq   #E_IHNDL,d0
        rts

; Fattrib(name.l, flag.w, attr.w): there are no attributes: exists -> 0
qf_fattrib:
        move.l  (a6),a0
        bsr     xlate
        tst.l   d0
        bne.s   .x
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #1,d3
        lea     qos_nm1,a0
        trap    #2
        tst.l   d0
        bne.s   .err
        moveq   #IO_CLOSE,d0
        trap    #2
        moveq   #0,d0
.x      rts
.err    bra     qos_err

; Frename(0.w, old.l, new.l): FS.RENAME wants the new name WITHOUT the unit
qf_frename:
        move.l  2(a6),a0
        bsr     xlate
        tst.l   d0
        bne     .x
        lea     qos_nm1,a0              ; keep it: xlate of the new name
        lea     qos_nm2,a1              ; overwrites qos_nm1
        moveq   #64/4-1,d0
.c      move.l  (a0)+,(a1)+
        dbra    d0,.c
        move.l  6(a6),a0
        bsr     xlate
        tst.l   d0
        bne.s   .x
        lea     qos_nm1+2,a0            ; same unit?
        lea     qos_nm2+2,a1
        moveq   #3,d1
.u      move.b  (a0)+,d0
        cmp.b   (a1)+,d0
        dbne    d1,.u
        bne.s   .acc
        lea     qos_tmp,a1              ; QL string: new name without the unit
        move.w  qos_nm1,d0
        subq.w  #5,d0
        move.w  d0,(a1)+
        lea     qos_nm1+2+5,a0
        subq.w  #1,d0
        bmi.s   .acc
.n      move.b  (a0)+,(a1)+
        dbra    d0,.n
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #0,d3                   ; exclusive: shared files cannot be renamed
        lea     qos_nm2,a0
        trap    #2
        tst.l   d0
        bne.s   .err
        move.l  a0,a4
        lea     qos_tmp,a1
        moveq   #FS_RENAME,d0
        moveq   #-1,d3
        trap    #3
        move.l  d0,d4
        move.l  a4,a0
        moveq   #IO_CLOSE,d0
        trap    #2
        move.l  d4,d0
        beq.s   .x
        bra     qos_err
.x      rts
.acc    moveq   #E_ACCDN,d0
        rts
.err    bra     qos_err

; Fdatime(buf.l, handle.w, flag.w): flag 0 reads (time.w, date.w); setting is ignored
qf_fdatime:
        move.w  4(a6),d0
        bsr     qos_h2ch
        tst.l   d0
        beq.s   .bad
        tst.w   6(a6)
        bne.s   .ok                     ; set: not supported, no error
        move.l  d0,a0
        lea     qos_ebuf,a1
        moveq   #FS_HEADR,d0
        moveq   #64,d2
        moveq   #-1,d3
        trap    #3
        tst.l   d0
        bne.s   .err
        move.l  qos_ebuf+52,d0
        bsr     secs2dos                ; date << 16 | time
        move.l  (a6),a0
        move.w  d0,(a0)+                ; time
        swap    d0
        move.w  d0,(a0)                 ; date
.ok     moveq   #0,d0
        rts
.err    bra     qos_err
.bad    moveq   #E_IHNDL,d0
        rts

; ---------------------------------------------------------------- console
; The TOS programs (DATE, TIME, SIZE68...) write on the console: Cconws, Cconout, Fwrite to
; the handles 0..2 / -1. There is no console in the GEM screen, so the first use opens a
; QDOS window over the whole screen (CON_512x256a0x0) and clears it; the Desktop repaints
; it afterwards (GEM does not keep the screen). CR is dropped: the QDOS newline is LF.
qos_con:                                ; -> a0 = the channel, d0 = 0 / a QDOS error
        move.l  qos_conch,d0
        beq.s   .open
        move.l  d0,a0
        moveq   #0,d0
        rts
.open   moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #0,d3                   ; old (a console is always "old")
        lea     qos_connm(pc),a0
        trap    #2
        tst.l   d0
        bne.s   .x
        move.l  a0,qos_conch
        moveq   #SD_CLEAR,d0
        moveq   #-1,d3
        trap    #3
        move.l  qos_conch,a0
        moveq   #0,d0
.x      rts
qos_connm:
        dc.w    15
        dc.b    "CON_512x256a0x0"
        even

; a0 = the channel, d1.b = the character (the registers of the trap are not kept: a0 is)
qos_putc:
        cmp.b   #13,d1
        beq.s   .x
        cmp.b   #9,d1                   ; TAB: spaces up to the next column of 8 (the QDOS console has no tabs)
        beq.s   .tab
        cmp.b   #10,d1
        bne.s   .nl
        clr.w   qos_concol
        bra.s   .o
.nl     cmp.b   #32,d1
        blo.s   .o
        addq.w  #1,qos_concol
.o      moveq   #IO_SBYTE,d0
        moveq   #-1,d3
        trap    #3
.x      rts
.tab    move.l  a0,a4                   ; (a4: kept by the traps)
.t      moveq   #32,d1
        bsr.s   qos_putc
        move.l  a4,a0
        move.w  qos_concol,d0
        and.w   #7,d0
        bne.s   .t
        rts

; Cconout(char.w). BEL (7) is the AES's "beep" (a click outside a dialog): not text, it must not open the
; console window (that covered the whole screen). There is no sound: it does nothing.
qf_cconout:
        cmp.b   #7,1(a6)
        bne.s   .t
        moveq   #0,d0
        rts
.t      bsr     qos_con
        tst.l   d0
        bne.s   .x
        move.b  1(a6),d1
        bsr     qos_putc
        moveq   #0,d0
.x      rts

; Cconws(string.l)
qf_cconws:
        bsr     qos_con
        tst.l   d0
        bne.s   .x
        move.l  a0,a4
        move.l  (a6),a5
.l      move.b  (a5)+,d1
        beq.s   .e
        move.l  a4,a0
        bsr     qos_putc
        bra.s   .l
.e      moveq   #0,d0
.x      rts

; Fwrite(handle.w, count.l, buffer.l) to the console -> count
qos_conwrite:
        bsr     qos_con
        tst.l   d0
        bne.s   .x
        move.l  a0,a4
        move.l  2(a6),d5
        move.l  6(a6),a5
        move.l  d5,d6
        tst.l   d5
        ble.s   .e
.l      move.b  (a5)+,d1
        move.l  a4,a0
        bsr     qos_putc
        subq.l  #1,d5
        bgt.s   .l
.e      move.l  d6,d0
.x      rts

; Fread(handle.w, count.l, buffer.l) from the console: a line (QDOS gives it with the LF)
qos_conread:
        bsr     qos_con
        tst.l   d0
        bne.s   .x
        move.l  2(a6),d2
        move.l  6(a6),a1
        moveq   #IO_FLINE,d0
        moveq   #-1,d3
        trap    #3
        tst.l   d0
        bne.s   .err
        move.l  d1,d0
.x      rts
.err    bra     qos_err

; Cconin / Crawcin / Cnecin: a key (Cconin echoes it) -> d0 = the character
qf_conin:
        bsr     qos_con
        tst.l   d0
        bne.s   .x
        move.l  a0,a4
        move.w  -2(a6),d5               ; (the function number the dispatcher left before the arguments)
        moveq   #IO_FBYTE,d0
        moveq   #-1,d3
        trap    #3
        tst.l   d0
        bne.s   .err
        moveq   #0,d0
        move.b  d1,d0
        cmp.w   #1,d5
        bne.s   .x
        move.l  d0,d5
        move.l  a4,a0
        bsr     qos_putc
        move.l  d5,d0
.x      rts
.err    bra     qos_err

; Cconis: -1 if a key is waiting, 0 if not
qf_cconis:
        bsr     qos_con
        tst.l   d0
        bne.s   .x
        moveq   #IO_PEND,d0
        moveq   #0,d3
        trap    #3
        tst.l   d0
        bne.s   .no
        moveq   #-1,d0
        rts
.no     moveq   #0,d0
.x      rts

; ---------------------------------------------------------------- date and time
qos_now:                                ; -> d0 = DOS date << 16 | time
        moveq   #MT_RCLCK,d0
        trap    #1
        move.l  d1,d0
        bra     secs2dos

qf_tgetdate:
        bsr     qos_now
        swap    d0
        and.l   #$FFFF,d0
        rts
qf_tgettime:
        bsr     qos_now
        and.l   #$FFFF,d0
        rts

; Tsetdate(date.w) / Tsettime(time.w): the other half stays as it is; a wrong value is E_ERROR
qf_tsetdate:
        move.w  (a6),d4
        move.w  d4,d0                   ; month 1..12, day 1..31, year to 2099 (7 bits from 1980)
        lsr.w   #5,d0
        and.w   #$F,d0
        beq.s   .bad
        cmp.w   #12,d0
        bhi.s   .bad
        move.w  d4,d0
        and.w   #$1F,d0
        beq.s   .bad
        bsr     qos_now
        swap    d4                      ; new date in the high word, the time as it is
        move.w  d0,d4
        move.l  d4,d0
        bra.s   qos_setclk
.bad    moveq   #E_ERROR,d0
        rts
qf_tsettime:
        move.w  (a6),d4
        move.w  d4,d0
        lsr.w   #8,d0
        lsr.w   #3,d0
        cmp.w   #23,d0
        bhi.s   .bad
        move.w  d4,d0
        lsr.w   #5,d0
        and.w   #$3F,d0
        cmp.w   #59,d0
        bhi.s   .bad
        move.w  d4,d0
        and.w   #$1F,d0
        cmp.w   #29,d0
        bhi.s   .bad
        bsr     qos_now
        swap    d0                      ; the date of now, the new time
        move.w  d0,d4                   ; (d4.w = the date)
        move.w  (a6),d0
        swap    d4
        move.w  d0,d4
        move.l  d4,d0
        bra.s   qos_setclk
.bad    moveq   #E_ERROR,d0
        rts
qos_setclk:                             ; d0 = DOS date << 16 | time -> the QDOS clock
        bsr     dos2secs
        move.l  d0,d1
        moveq   #MT_SCLCK,d0
        trap    #1
        moveq   #0,d0
        rts

; ---------------------------------------------------------------- drives
qf_dsetdrv:
        move.w  (a6),d0
        cmp.w   #16,d0
        bhs.s   .map
        move.w  d0,d1
        lsl.w   #4,d1
        lea     qos_drv,a0
        tst.b   0(a0,d1.w)
        beq.s   .map
        move.w  d0,qos_curdrv
.map    moveq   #0,d0                   ; bit i set: drive i exists
        lea     qos_drv,a0
        moveq   #0,d1
.m      tst.b   (a0)
        beq.s   .n
        bset    d1,d0
.n      add.w   #QOS_DRVSZ,a0
        addq.w  #1,d1
        cmp.w   #16,d1
        blo.s   .m
        rts

qf_dgetdrv:
        moveq   #0,d0
        move.w  qos_curdrv,d0
        rts

qf_fsetdta:
        move.l  (a6),qos_dta
        moveq   #0,d0
        rts

; Dgetpath(buf.l, drive.w): "\A\B" (root: "\"), drive 0 = current
qf_dgetpath:
        move.w  4(a6),d0
        bne.s   .d
        move.w  qos_curdrv,d0
        bra.s   .g
.d      subq.w  #1,d0
.g      cmp.w   #16,d0
        bhs.s   .bad
        move.w  d0,d1
        lsl.w   #4,d1
        lea     qos_drv,a0
        tst.b   0(a0,d1.w)
        beq.s   .bad
        lsl.w   #6,d0
        lea     qos_path,a1
        add.w   d0,a1
        move.l  (a6),a0
        move.b  #'\',(a0)+
.c      move.b  (a1)+,d0
        beq.s   .e
        cmp.b   #'_',d0
        bne.s   .p
        moveq   #'\',d0
.p      move.b  d0,(a0)+
        bra.s   .c
.e      move.l  a0,d1                   ; no closing "\" (except the root's)
        sub.l   (a6),d1
        cmp.l   #1,d1
        bls.s   .z
        cmp.b   #'\',-1(a0)
        bne.s   .z
        subq.l  #1,a0
.z      clr.b   (a0)
        moveq   #0,d0
        rts
.bad    moveq   #E_DRIVE,d0
        rts

; Dsetpath(path.l): the directory has to exist (entry of type 255 in its parent)
qf_dsetpath:
        move.l  (a6),a0
        bsr     xlate
        tst.l   d0
        bne     .x
        move.w  d2,d4                   ; drive
        lea     qos_nm1,a0
        move.w  (a0),d0
        lea     2(a0),a1
        add.w   d0,a1
        cmp.b   #'_',-1(a1)
        beq.s   .cl
        move.b  #'_',(a1)               ; make it "...DIR_"
        addq.w  #1,d0
        move.w  d0,(a0)
.cl     move.w  qos_pfl,d0
        cmp.w   qos_nm1,d0              ; the root of the drive
        bhs.s   .store
        move.w  d4,-(sp)
        bsr     qos_isdir
        move.w  (sp)+,d4
        tst.l   d0
        bne.s   .x
.store  move.w  d4,d0
        lsl.w   #6,d0
        lea     qos_path,a1
        add.w   d0,a1
        move.w  qos_nm1,d0
        sub.w   qos_pfl,d0
        cmp.w   #60,d0
        bhi.s   .long
        lea     qos_nm1+2,a0
        add.w   qos_pfl,a0
        tst.w   d0
        beq.s   .term
        subq.w  #1,d0
.c      move.b  (a0)+,(a1)+
        dbra    d0,.c
.term   clr.b   (a1)
        moveq   #0,d0
.x      rts
.long   moveq   #E_PTHNF,d0
        rts

; is qos_nm1 ("UUUU_A_B_") an existing directory? Looks for the entry "A_B" or
; "B" (type 255) in the listing of its parent. d0 = 0 or E_PTHNF.
qos_isdir:
        lea     qos_nm1+2,a0
        move.w  qos_nm1,d1
        lea     0(a0,d1.w),a1           ; end
        subq.l  #1,a1                   ; the closing "_"
        move.l  a1,a2
.b      cmp.b   #'_',-1(a2)             ; leaf starts after the previous "_"
        beq.s   .l
        subq.l  #1,a2
        bra.s   .b
.l      move.l  a2,a3                   ; a3 = leaf, a1 = its end (the "_")
        move.l  a1,d4
        sub.l   a3,d4                   ; leaf length
        move.l  a3,d5
        sub.l   a0,d5                   ; parent name length ("UUUU_A_")
        lea     qos_tmp+64,a1           ; the parent as a QDOS name
        move.w  d5,(a1)+
        subq.w  #1,d5
.cp     move.b  (a0)+,(a1)+
        dbra    d5,.cp
        move.l  a3,a5                   ; leaf text
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #4,d3
        lea     qos_tmp+64,a0
        trap    #2
        tst.l   d0
        bne.s   .no
        move.l  a0,a4
        move.l  a5,d7                   ; leaf
.r      bsr     qos_readent
        tst.l   d0
        bne.s   .nf
        cmp.b   #255,qos_ebuf+5
        bne.s   .r
        moveq   #0,d0
        move.w  qos_ebuf+14,d0
        move.w  qos_ebuf+14,d2
        sub.w   d4,d2                   ; the entry may carry the parent prefix
        bmi.s   .r
        lea     qos_ebuf+16,a0
        add.w   d2,a0                   ; compare the last d4 characters
        tst.w   d2
        beq.s   .eq
        cmp.b   #'_',-1(a0)             ; (after a prefix ending in "_")
        bne     .r
.eq     move.l  d7,a1
        move.w  d4,d1
        subq.w  #1,d1
.q      move.b  (a0)+,d0
        bsr     qos_upc
        move.b  d0,d3
        move.b  (a1)+,d0
        bsr     qos_upc
        cmp.b   d3,d0
        dbne    d1,.q
        bne.s   .r
        move.l  a4,a0                   ; found
        moveq   #IO_CLOSE,d0
        trap    #2
        moveq   #0,d0
        rts
.nf     move.l  a4,a0
        moveq   #IO_CLOSE,d0
        trap    #2
.no     moveq   #E_PTHNF,d0
        rts

; reads the next directory entry of channel a4 into qos_ebuf; d0 = 0 or error
qos_readent:
        lea     qos_ebuf,a1
        move.l  a4,a0
        moveq   #64,d2
        moveq   #IO_FSTRG,d0
        moveq   #-1,d3
        moveq   #0,d1
        trap    #3
        tst.l   d0
        bne.s   .x
        and.l   #$FFFF,d1
        cmp.w   #64,d1
        beq.s   .x
        moveq   #ERR_EF,d0              ; (a short entry: the end)
.x      rts

; Dfree(buf.l, drive.w): free, total, 512, 1 (a cluster is a sector)
qf_dfree:
        move.w  4(a6),d0
        bne.s   .d
        move.w  qos_curdrv,d0
        bra.s   .g
.d      subq.w  #1,d0
.g      cmp.w   #16,d0
        bhs     .bad
        lsl.w   #4,d0
        lea     qos_drv,a0
        add.w   d0,a0
        tst.b   (a0)
        beq.s   .bad
        lea     qos_tmp+2,a1
.pf     move.b  (a0)+,d0
        beq.s   .pfe
        move.b  d0,(a1)+
        bra.s   .pf
.pfe    move.b  #'_',(a1)+
        lea     qos_tmp,a0
        move.l  a1,d0
        sub.l   a0,d0
        subq.l  #2,d0
        move.w  d0,(a0)
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #4,d3
        lea     qos_tmp,a0
        trap    #2
        tst.l   d0
        bne.s   .err
        move.l  a0,a4
        lea     qos_tmp+64,a1
        moveq   #FS_MDINF,d0
        moveq   #-1,d3
        trap    #3
        move.l  d0,d4
        move.l  d1,d5
        move.l  a4,a0
        moveq   #IO_CLOSE,d0
        trap    #2
        tst.l   d4
        bne.s   .err4
        move.l  (a6),a0
        moveq   #0,d0
        move.w  d5,d0
        move.l  d0,(a0)+                ; free
        swap    d5
        moveq   #0,d0
        move.w  d5,d0
        move.l  d0,(a0)+                ; total
        move.l  #512,(a0)+
        move.l  #1,(a0)
        moveq   #0,d0
        rts
.err4   move.l  d4,d0
.err    bra     qos_err
.bad    moveq   #E_DRIVE,d0
        rts

; Dcreate(path.l): a directory is a file whose header says type 255
qf_dcreate:
        move.l  (a6),a0
        bsr     xlate
        tst.l   d0
        bne.s   .x
        moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #2,d3                   ; new
        lea     qos_nm1,a0
        trap    #2
        tst.l   d0
        bne.s   .err
        move.l  a0,a4
        lea     qos_ebuf,a1             ; header: length 0, access 0, type 255
        moveq   #64/2-1,d0
.h      clr.w   (a1)+
        dbra    d0,.h
        move.b  #255,qos_ebuf+5
        lea     qos_ebuf,a1
        move.l  a4,a0
        moveq   #FS_HEADS,d0
        moveq   #14,d2
        moveq   #-1,d3
        trap    #3
        move.l  d0,d4
        move.l  a4,a0
        moveq   #IO_CLOSE,d0
        trap    #2
        move.l  d4,d0
        beq.s   .x
.err    bra     qos_err
.x      rts

qf_ddelete:
        move.l  (a6),a0
        bsr     xlate
        tst.l   d0
        bne.s   .x
        moveq   #IO_DELET,d0
        moveq   #-1,d1
        lea     qos_nm1,a0
        trap    #2
        tst.l   d0
        beq.s   .x
        bra     qos_err
.x      rts

; ---------------------------------------------------------------- search
; Fsfirst(pattern.l, attr.w), Fsnext(): the state is in qos_dtab (one entry
; per DTA address): dta.l, channel.l, attr.w, prefix length.w, pattern: base
; (9 bytes) and extension (4 bytes) from +12 (QOS_UNDER: the whole pattern from
; +12), prefix text from +54.
        ifd     QOS_UNDER
QPAT    equ     112
QPLEN   equ     40
        else
QPAT    equ     96
QPLEN   equ     12
        endc
qf_fsfirst:
        cmp.w   #8,4(a6)                ; the volume label: there is none
        bne.s   .nl
        moveq   #E_FILNF,d0
        rts
.nl
        move.l  (a6),a0                 ; copy the specification
        lea     qos_tmp,a1
        moveq   #0,d1                   ; (index of the last "\" or ":" + 1)
        moveq   #0,d0
.c      move.b  (a0)+,d2
        move.b  d2,(a1)+
        beq.s   .cd
        addq.w  #1,d0
        cmp.b   #'\',d2
        beq.s   .m
        cmp.b   #':',d2
        bne.s   .nm
.m      move.w  d0,d1
.nm     cmp.w   #100,d0
        blo.s   .c
        moveq   #E_PTHNF,d0
        rts
.cd     move.w  d1,d6                   ; d6 = length of the directory part
        lea     qos_tmp,a0
        clr.b   0(a0,d6.w)
        move.l  (a6),a2                 ; the pattern part of the original
        add.w   d6,a2                   ;   (qos_tmp+QPAT, in capitals)
        lea     qos_tmp+QPAT,a1
        moveq   #QPLEN,d0               ; (at most QPLEN characters are looked at)
.pc     move.b  (a2)+,d1
        bsr     .up
        ifd     QOS_UNDER
        cmp.b   #'.',d1                 ; the extension separator is "_"
        bne.s   .pk
        moveq   #'_',d1
.pk
        endc
        move.b  d1,(a1)+
        beq.s   .pd
        dbra    d0,.pc
        clr.b   (a1)
.pd     lea     qos_tmp,a0
        bsr     xlate                   ; the directory
        tst.l   d0
        bne     .x
        ; ---- find the slot of this DTA
        move.l  qos_dta,d1
        lea     qos_dtab,a5
        moveq   #QOS_NDTA-1,d7
.f      cmp.l   (a5),d1
        beq.s   .slot
        lea     QOS_DTASZ(a5),a5
        dbra    d7,.f
        lea     qos_dtab,a5             ; not there: a free one
        moveq   #QOS_NDTA-1,d7
.g      tst.l   4(a5)
        beq.s   .slot
        lea     QOS_DTASZ(a5),a5
        dbra    d7,.g
        lea     qos_dtab,a5             ; none: the first one
.slot   move.l  4(a5),d0
        beq.s   .fresh
        move.l  d0,a0                   ; close the old search
        moveq   #IO_CLOSE,d0
        trap    #2
.fresh  clr.l   4(a5)
        move.l  qos_dta,(a5)
        move.w  4(a6),8(a5)             ; attr
        move.w  qos_nm1,d0              ; prefix = what follows the unit
        subq.w  #5,d0
        move.w  d0,10(a5)
        lea     qos_nm1+2+5,a0
        lea     54(a5),a1
        subq.w  #1,d0
        bmi.s   .np
.pf     move.b  (a0)+,(a1)+
        dbra    d0,.pf
.np
        ifd     QOS_UNDER
        lea     qos_tmp+QPAT,a0         ; the pattern is matched against the whole name;
        cmp.b   #'*',(a0)               ;   "*_*" (GEMDOS "*.*") is "*"
        bne.s   .pu0
        cmp.b   #'_',1(a0)
        bne.s   .pu0
        cmp.b   #'*',2(a0)
        bne.s   .pu0
        tst.b   3(a0)
        bne.s   .pu0
        clr.b   1(a0)
.pu0    lea     12(a5),a1
.pu     move.b  (a0)+,(a1)+
        bne.s   .pu
        bra     .open
        endc
        lea     qos_tmp+QPAT,a0         ; pattern -> base (8) and extension (3)
        lea     12(a5),a1
        moveq   #0,d1
.pb     move.b  (a0)+,d0
        beq.s   .noext
        cmp.b   #'.',d0
        beq.s   .ext
        cmp.w   #8,d1
        bhs.s   .pb
        move.b  d0,(a1)+
        addq.w  #1,d1
        bra.s   .pb
.noext  clr.b   (a1)
        cmp.w   #1,d1                   ; "*" alone is "*.*"
        bne.s   .e0
        cmp.b   #'*',12(a5)
        bne.s   .e0
        move.b  #'*',21(a5)
        clr.b   22(a5)
        bra.s   .open
.e0     clr.b   21(a5)
        bra.s   .open
.ext    clr.b   (a1)
        lea     21(a5),a1
        moveq   #0,d1
.pe     move.b  (a0)+,d0
        beq.s   .ee
        cmp.w   #3,d1
        bhs.s   .pe
        move.b  d0,(a1)+
        addq.w  #1,d1
        bra.s   .pe
.ee     clr.b   (a1)
.open   moveq   #IO_OPEN,d0
        moveq   #-1,d1
        moveq   #4,d3
        lea     qos_nm1,a0
        trap    #2
        cmp.l   #ERR_IU,d0              ; the directory is open in another search:
        bne.s   .o2                     ;   QDOS lets it be open once, so the
        bsr     qos_closesrch           ;   older searches are given up
        bra.s   .open
.o2     tst.l   d0
        bne.s   .oerr
        move.l  a0,4(a5)
        bra.s   qos_search
.oerr   clr.l   (a5)
        bra     qos_err
.x      rts
.up     cmp.b   #'a',d1
        blo.s   .ux
        cmp.b   #'z',d1
        bhi.s   .ux
        sub.b   #32,d1
.ux     rts

; closes the channel of every search but the one in a5 (their Fsnext ends)
qos_closesrch:
        movem.l d7/a4-a5,-(sp)
        move.l  a5,a4
        lea     qos_dtab,a5
        moveq   #QOS_NDTA-1,d7
.l      cmp.l   a4,a5
        beq.s   .n
        move.l  4(a5),d0
        beq.s   .n
        clr.l   4(a5)
        move.l  d0,a0
        moveq   #IO_CLOSE,d0
        trap    #2
.n      lea     QOS_DTASZ(a5),a5
        dbra    d7,.l
        movem.l (sp)+,d7/a4-a5
        rts

qf_fsnext:
        move.l  qos_dta,d1
        lea     qos_dtab,a5
        moveq   #QOS_NDTA-1,d7
.f      cmp.l   (a5),d1
        bne.s   .n
        tst.l   4(a5)
        bne.s   qos_search
.n      lea     QOS_DTASZ(a5),a5
        dbra    d7,.f
        moveq   #E_NMFIL,d0
        rts

; a5 = the search: next matching entry into the DTA, or E_NMFIL
qos_search:
        move.l  4(a5),a4
.next   bsr     qos_readent
        tst.l   d0
        bne     .end
        move.w  qos_ebuf+14,d6          ; name length
        beq.s   .next
        cmp.w   #36,d6
        bhi.s   .next
        lea     qos_ebuf+16,a0
        move.w  10(a5),d1               ; prefix?
        beq.s   .np
        cmp.w   d1,d6
        bls     .next
        lea     54(a5),a1
        move.l  a0,a2
        move.w  d1,d2
        subq.w  #1,d2
.pc     move.b  (a2)+,d0
        bsr     qos_upc
        move.b  d0,d3
        move.b  (a1)+,d0
        bsr     qos_upc
        cmp.b   d3,d0
        dbne    d2,.pc
        bne     .next                   ; (not in this directory)
        add.w   d1,a0                   ; strip it
        sub.w   d1,d6
.np     lea     qos_tmp+32,a1           ; the name in capitals, NUL ended
        move.w  d6,d2
        subq.w  #1,d2
.cu     move.b  (a0)+,d0
        ifd     QOS_UNDER
        move.b  d0,72-32(a1)            ; (original case at qos_tmp+72)
        endc
        bsr     qos_upc
        move.b  d0,(a1)+
        dbra    d2,.cu
        clr.b   (a1)
        ifd     QOS_UNDER
        clr.b   72-32(a1)
        cmp.b   #255,qos_ebuf+5         ; directories only if asked for
        bne.s   .upat
        btst    #4,9(a5)
        beq     .next
.upat   lea     12(a5),a0
        lea     qos_tmp+32,a1
        bsr     qos_wmatch
        bne     .next
        bra     .udta
        endc
        ; ---- name / extension
        moveq   #-1,d5                  ; position of the last "_"
        cmp.b   #255,qos_ebuf+5
        beq.s   .nosplit                ; directories: no extension
        lea     qos_tmp+32,a0
        moveq   #0,d1
.sp     move.b  (a0)+,d0
        beq.s   .spd
        cmp.b   #'_',d0
        bne.s   .spn
        move.w  d1,d5
.spn    addq.w  #1,d1
        bra.s   .sp
.spd    tst.w   d5
        bmi.s   .nosplit
        beq.s   .nosplit                ; (starts with "_")
        addq.w  #1,d5
        cmp.w   d6,d5
        bhs.s   .nosplit                ; (ends with "_")
        subq.w  #1,d5
        bra.s   .split
.nosplit moveq  #-1,d5
.split  lea     qos_tmp+32,a0           ; base -> qos_tmp (8), ext -> qos_tmp+16 (3)
        lea     qos_tmp,a1
        lea     qos_tmp+16,a2
        move.w  d6,d3                   ; base length
        tst.w   d5
        bmi.s   .b
        move.w  d5,d3
.b      cmp.w   #8,d3
        bhi     .next
        move.w  d3,d2
        beq     .next
        subq.w  #1,d2
.bc     move.b  (a0)+,(a1)+
        dbra    d2,.bc
        clr.b   (a1)
        clr.b   (a2)
        tst.w   d5
        bmi.s   .m
        addq.l  #1,a0                   ; the "_"
        move.w  d6,d2
        sub.w   d5,d2
        subq.w  #1,d2                   ; extension length
        cmp.w   #3,d2
        bhi     .next
        subq.w  #1,d2
.ec     move.b  (a0)+,(a2)+
        dbra    d2,.ec
        clr.b   (a2)
        ; ---- attributes and pattern
.m      cmp.b   #255,qos_ebuf+5
        bne.s   .pat
        btst    #4,9(a5)                ; directories only if asked for
        beq     .next
.pat    lea     12(a5),a0
        lea     qos_tmp,a1
        bsr     qos_wmatch
        bne     .next
        lea     21(a5),a0
        lea     qos_tmp+16,a1
        bsr     qos_wmatch
        bne     .next
        ; ---- the DTA
.udta   move.l  (a5),a3
        clr.b   21(a3)
        cmp.b   #255,qos_ebuf+5
        bne.s   .fa
        move.b  #$10,21(a3)
.fa     move.l  qos_ebuf+52,d0
        bsr     secs2dos
        swap    d0
        move.l  d0,22(a3)               ; time.w, date.w
        move.l  qos_ebuf,d0
        sub.l   #64,d0
        bpl.s   .sz
        moveq   #0,d0
.sz     cmp.b   #255,qos_ebuf+5
        bne.s   .sz2
        moveq   #0,d0
.sz2    move.l  d0,26(a3)
        lea     30(a3),a1
        ifd     QOS_UNDER
        lea     qos_tmp+72,a0           ; (the whole name, 36 characters at most)
.nmu    move.b  (a0)+,(a1)+
        bne.s   .nmu
        bra.s   .ok
        endc
        lea     qos_tmp,a0
.nm     move.b  (a0)+,(a1)+
        bne.s   .nm
        lea     qos_tmp+16,a0
        tst.b   (a0)
        beq.s   .ok
        move.b  #'.',-1(a1)
.ne     move.b  (a0)+,(a1)+
        bne.s   .ne
.ok     moveq   #0,d0
        rts
.end    move.l  a4,a0                   ; no more: close it
        moveq   #IO_CLOSE,d0
        trap    #2
        clr.l   4(a5)
        clr.l   (a5)
        moveq   #E_NMFIL,d0
        rts

; wildcard match: pattern a0 against a1 (capitals, NUL ended): "*" and "?".
; Z set if it matches.
qos_wmatch:
        sub.l   a2,a2                   ; a2 = pattern after the last "*"
        sub.l   a3,a3                   ; a3 = where that "*" resumes in the text
.l      move.b  (a0),d0
        cmp.b   #'*',d0
        bne.s   .nostar
        addq.l  #1,a0
        move.l  a0,a2
        move.l  a1,a3
        bra.s   .l
.nostar tst.b   d0
        bne.s   .chr
        tst.b   (a1)                    ; pattern over: text must be over too
        beq.s   .yes
        bra.s   .back
.chr    tst.b   (a1)
        beq.s   .back
        cmp.b   #'?',d0
        beq.s   .adv
        cmp.b   (a1),d0
        bne.s   .back
.adv    addq.l  #1,a0
        addq.l  #1,a1
        bra.s   .l
.back   move.l  a2,d0                   ; try again with the star eating one more
        beq.s   .no
        tst.b   (a3)
        beq.s   .no
        addq.l  #1,a3
        move.l  a3,a1
        move.l  a2,a0
        bra.s   .l
.yes    moveq   #0,d0
        rts
.no     moveq   #1,d0
        rts

        include "qpexec.s"
