; =============================================================================
; gembios.s - GEMDOS BIOS for the Sinclair QL + Trump Card + QICT OS card
;
; Runs Digital Research's GEMDOS (kernel objects from the GPL GEMPORT kit)
; with the GEM AES and Desktop on top, and the resident VDI of this project
; (src/gsx.s) as _GSX_ENT.
;
; Drives: A: FLP1_  B: FLP2_  (720K FAT12, MS-DOS/Atari layout)
;         C: RAM disk loaded with the system (GEM files), boot drive
; BIOS = trap #13, functions 0-$10 (GEMPORT/Lisa numbering, same as Atari):
;   0 getmpb 1 bconstat 2 bconin 3 bconout 4 rwabs 5 setexc 6 tickcal
;   7 getbpb 8 bcostat 9 mediach 10 drvmap 11 kbshift 12-15 ioctl (error)
;   16 char vector exchange (3 = clock tick, 4 = mouse)
; Arguments are on the caller's stack (C convention, int = 16 bits).
; =============================================================================

        include "hw.inc"
        include "gemsyms.inc"           ; generated: kernel symbols, layout

        org     BIOS_BASE

NDRIVES         equ     4               ; for the shared floppy code
NQLDRV          equ     0
NTRKBUF         equ     2               ; (GEMDOS has its own sector cache)
EXP_RAM         equ     $40000
TPA_BIG         equ     256*1024        ; expansion RAM for the TPA to be there
FF_DONE_SIZE    equ     (VXMAX+1)*(VYMAX+1)/8
FF_STACK_SIZE   equ     8192
TRN_BIG         equ     8192
VBIG_SIZE       equ     FF_DONE_SIZE+FF_STACK_SIZE+TRN_BIG
FONT_POOL       equ     64*1024         ; loaded .FNT fonts (vst_load_fonts)
MIN_TPA_FONTS   equ     200*1024        ; the pool only if this much stays
FDRIVES         equ     2               ; GEMDOS A: B:
RAMDRV          equ     2               ; C:
E_OK            equ     0
E_ERROR         equ     -1
E_READF         equ     -11
E_MEDIA         equ     -7
E_WRITF         equ     -10
E_SEEK          equ     -6
E_UNIT          equ     -15

; =============================================================================
; cold start from the loader (SR = $2700)
; =============================================================================
gem_start:                              ; d6 = end of the TPA (from the
        move.w  #$2700,sr               ; loader), d7 = RAM disk (0: none)
        lea     sys_stack,sp
        lea     bss_start,a0
        lea     bss_end,a1
.clr    clr.w   (a0)+
        cmp.l   a1,a0
        blo.s   .clr
        move.l  d7,ramdisk
        bsr     mem_init                ; d6: TPA, big VDI buffers
        bsr     vec_init
        bsr     hw_init
        bsr     con_init
        bsr     mouse_init              ; VDI mouse vectors (used by the IRQ)
        bsr     font_init               ; VDI font table
        st      kb_gem
        lea     msg_banner(pc),a0
        bsr     puts
        move.l  tpa_len,d0              ; "nnnK TPA"
        moveq   #10,d1
        lsr.l   d1,d0
        bsr     putdec
        lea     msg_tpa(pc),a0
        bsr     puts
        bsr     buf_init
        move.l  #clk_default,clkvec
        move.l  #rts_only,mousevec
        move.l  #rts_only,v100          ; timer tick
        move.l  #crit_default,v100+4    ; critical error: give up
        move.l  #rts_only,v100+8        ; process terminate
        tst.b   QIMI_ACK                ; enable the QIMI interrupt

        jsr     _osinit                 ; GEMDOS: installs trap #1 and #2
        move.w  #$2000,sr

        ; GEM.PRG from C: (RAM disk), else from B: or A: (FAT floppies)
        lea     boot_order(pc),a4
        tst.l   ramdisk
        bne     .try
        addq.l  #1,a4
.try    moveq   #0,d0
        move.b  (a4)+,d0
        bmi     .none
        move.w  d0,-(sp)                ; Dsetdrv
        move.w  #$0E,-(sp)
        trap    #1
        addq.l  #4,sp
        move.b  -1(a4),d0
        add.b   #'A',d0
        lea     name_gem,a0
        move.b  d0,(a0)
        lea     msg_gem(pc),a0
        bsr     puts
        lea     name_gem,a0
        bsr     puts
        lea     msg_crlf(pc),a0
        bsr     puts
        pea     env(pc)                 ; Pexec(0, "X:\GEM.PRG", "", env)
        pea     tail(pc)
        pea     name_gem
        clr.w   -(sp)
        move.w  #$4B,-(sp)
        trap    #1
        lea     16(sp),sp
        cmp.l   #-33,d0                 ; not there (file / path not found)
        beq     .try
        cmp.l   #-34,d0
        beq     .try
        tst.l   d0
        bmi     .try                    ; (unreadable disk...)
        lea     msg_ret(pc),a0          ; GEM ended: a command line
        bsr     puts
.cmd    pea     env(pc)
        pea     tail(pc)
        pea     name_cmd(pc)
        clr.w   -(sp)
        move.w  #$4B,-(sp)
        trap    #1
        lea     16(sp),sp
.halt   stop    #$2000
        bra     .halt
.none   lea     msg_nogem(pc),a0
        bsr     puts
        bra     .halt

boot_order:
        dc.b    2,1,0,-1                ; C: B: A:
        even

; ---- memory: TPA = $40000 .. d6 when there is a lot of expansion RAM, else
; it starts in the free internal RAM (TPA_LOW). With a lot of RAM the big
; VDI buffers (contour fill, in place transforms) are taken from its end.
mem_init:
        move.l  d6,d1
        sub.l   #EXP_RAM,d1
        cmp.l   #TPA_BIG,d1
        blo.s   .small
        sub.l   #VBIG_SIZE,d6
        move.l  d6,ff_done_p
        move.l  d6,a0
        add.l   #FF_DONE_SIZE,a0
        move.l  a0,ff_stack_p
        add.l   #FF_STACK_SIZE,a0
        move.l  a0,ff_stack_end_p
        move.l  a0,trn_p
        move.l  #TRN_BIG,trn_max
        move.l  d6,d1                   ; the pool for fonts if the TPA
        sub.l   #EXP_RAM+FONT_POOL,d1   ; stays big enough
        cmp.l   #MIN_TPA_FONTS,d1
        blo.s   .nopool
        sub.l   #FONT_POOL,d6
        move.l  d6,font_pool_p
        move.l  #FONT_POOL,font_pool_len
.nopool move.l  #EXP_RAM,d0
        bra.s   .set
.small  move.l  #trnbuf,trn_p
        move.l  #TRN_MAX,trn_max
        move.l  #TPA_LOW,d0
.set    move.l  d0,tpa_start
        sub.l   d0,d6
        move.l  d6,tpa_len
        rts

rts_only:
        rts
crit_default:                           ; (error.w, drive.w) -> error
        move.w  4(sp),d0
        ext.l   d0
        rts
clk_default:                            ; until GEMDOS takes the clock
        rts

; GEMDOS sector buffers: two lists (FAT, directory/data) of two BCBs each
; BCB: link.l drive.w type.w record.w dirty.w dm.l buffer.l  (20 bytes)
buf_init:
        lea     bcbs,a0
        lea     secbufs,a1
        moveq   #3,d0
.b      clr.l   (a0)
        move.w  #-1,4(a0)
        clr.w   6(a0)
        clr.w   8(a0)
        clr.w   10(a0)
        clr.l   12(a0)
        move.l  a1,16(a0)
        lea     512(a1),a1
        lea     20(a0),a0
        dbra    d0,.b
        lea     bcbs,a0
        move.l  #bcbs+20,(a0)           ; 0 -> 1
        move.l  #bcbs+60,40(a0)         ; 2 -> 3
        move.l  #bcbs,_bufl
        move.l  #bcbs+40,_bufl+4
        rts

env:    dc.b    "PATH=;C:\",0,0
tail:   dc.b    0,0
name_gem:
        dc.b    "C:\GEM.PRG",0
name_cmd:
        dc.b    "C:\COMMAND.PRG",0
        even

; -----------------------------------------------------------------------------
vec_init:
        lea     $8,a0
        lea     unexpected(pc),a1
        move.w  #254-2,d0               ; vectors 2..254, NOT 255 ($3FC-$3FF)
.v      move.l  a1,(a0)+
        dbra    d0,.v
        lea     int_rte(pc),a1
        move.l  a1,24*4.w               ; spurious
        lea     25*4.w,a0
        moveq   #6,d0
.av     move.l  a1,(a0)+                ; autovectors 1..7
        dbra    d0,.av
        lea     gint2(pc),a1
        move.l  a1,26*4.w
        lea     bios_trap13(pc),a1
        move.l  a1,45*4.w
        lea     xbios_trap14(pc),a1
        move.l  a1,46*4.w
        rts
int_rte:
        rte

unexpected:
        move.w  #$2700,sr
        move.l  sp,a6
        lea     msg_unexp(pc),a0
        bsr     puts
        move.l  2(a6),d0                ; (bus/address errors: 10(a6))
        bsr     puthex6
        lea     msg_sp(pc),a0
        bsr     puts
        move.l  a6,d0
        bsr     puthex6
.halt   bra.s   .halt

; no XBIOS on this machine: return 0
xbios_trap14:
        moveq   #0,d0
        rte

hw_init:
        move.b  #$1F,PC_INTR            ; clear, mask transmit/IPC/gap
        move.b  #$1F,PC_INTR
        move.b  #0,PC_TCTRL
        move.b  #2,PC_MCTRL
        moveq   #7,d0
.mdv    move.b  #2,PC_MCTRL
        move.b  #0,PC_MCTRL
        dbra    d0,.mdv
        move.b  #2,PC_MCTRL
        move.b  #0,FDCCTL
        move.b  #WD_FINT,FDC+FDC_CMD
        bsr     delay_short
        move.b  FDC+FDC_STAT,d0
        moveq   #NDRIVES-1,d0
        lea     headpos,a0
.hp     move.b  #$FF,(a0)+
        dbra    d0,.hp
        move.b  #$FF,fd_lastctl
        move.b  #$FF,fd_lastdrv
        moveq   #NTRKBUF-1,d0
        lea     trkbuf,a0
.tb     move.b  #$FF,TB_DRV(a0)
        lea     TB_SIZE(a0),a0
        dbra    d0,.tb
        rts

; =============================================================================
; level 2 interrupt: frame (50 Hz), QIMI mouse (external interrupt)
; =============================================================================
gint2:  movem.l d0-d7/a0-a6,-(sp)
        move.b  PC_INTR,d0
        and.b   #$1F,d0
        move.b  d0,PC_INTR
        btst    #4,d0                   ; QIMI: one step of movement
        beq.s   .nomou
        move.w  d0,-(sp)
        bsr     qimi_int
        move.w  (sp)+,d0
.nomou  btst    #3,d0
        beq     .out
        addq.l  #1,ticks
        tst.w   motor_timer
        beq.s   .nomot
        subq.w  #1,motor_timer
        bne.s   .nomot
        tst.b   fd_busy
        bne.s   .nomot
        move.b  #0,FDCCTL
        move.b  #$FF,fd_lastctl
.nomot  btst    #0,ticks+3
        bne.s   .nokbd
        bsr     kbd_poll
.nokbd  bsr     qimi_buttons
        bsr     vdi_tick                ; mouse cursor, vex_timv
        move.l  #20,-(sp)               ; GEMDOS clock: (flags, msecs)
        move.l  #1,-(sp)
        move.l  clkvec,a0
        jsr     (a0)
        addq.l  #8,sp
.out    movem.l (sp)+,d0-d7/a0-a6
        rte

; QIMI movement byte: bit 2 x moved (bit 4 = right), bit 5 y moved (bit 0 = up)
qimi_int:
        move.b  QIMI_MOVE,d1
        tst.b   QIMI_ACK                ; re-enable the next interrupt
        moveq   #0,d2                   ; dx
        moveq   #0,d3                   ; dy (screen, down +)
        btst    #2,d1
        beq.s   .y
        moveq   #-1,d2
        btst    #4,d1
        beq.s   .y
        moveq   #1,d2
.y      btst    #5,d1
        beq.s   .go
        moveq   #1,d3
        btst    #0,d1
        beq.s   .go
        moveq   #-1,d3
.go     bra     vdi_mouse_move

; buttons: bit 5 left, bit 4 right, 0 = pressed -> GEM: bit 0 left, 1 right
qimi_buttons:
        move.b  QIMI_BUT,d1
        not.b   d1
        moveq   #0,d0
        btst    #5,d1
        beq.s   .r
        bset    #0,d0
.r      btst    #4,d1
        beq.s   .x
        bset    #1,d0
.x      bra     vdi_buttons

; =============================================================================
; trap #13: BIOS
; =============================================================================
bios_trap13:
        movem.l d1-d7/a0-a6,-(sp)
        move.l  usp,a0
        btst    #5,14*4(sp)             ; caller in supervisor mode?
        beq.s   .user
        lea     14*4+6(sp),a0           ; arguments after SR and PC
.user   move.w  (a0)+,d0
        cmp.w   #$10,d0
        bhi.s   .bad
        add.w   d0,d0
        move.w  btab(pc,d0.w),d0
        jsr     btab(pc,d0.w)
.ret    movem.l (sp)+,d1-d7/a0-a6
        rte
.bad    moveq   #E_ERROR,d0
        bra.s   .ret

btab:   dc.w    b_getmpb-btab,b_bconstat-btab,b_bconin-btab,b_bconout-btab
        dc.w    b_rwabs-btab,b_setexc-btab,b_tickcal-btab,b_getbpb-btab
        dc.w    b_bcostat-btab,b_mediach-btab,b_drvmap-btab,b_kbshift-btab
        dc.w    b_gettick-btab,b_err-btab,b_err-btab,b_err-btab,b_chsvec-btab

b_err:  moveq   #E_ERROR,d0
        rts

; 12: gettick() -> the 50 Hz counter (private: the games' qm_ticks)
b_gettick:
        move.l  ticks,d0
        rts

; 0: getmpb(MPB *p): one memory descriptor for the TPA
b_getmpb:
        move.l  (a0),a1
        lea     mdx,a2
        move.l  a2,(a1)                 ; free list
        clr.l   4(a1)                   ; allocated list
        move.l  a2,8(a1)                ; rover
        clr.l   (a2)                    ; MD: link, start, length, owner
        move.l  tpa_start,4(a2)
        move.l  tpa_len,8(a2)
        clr.l   12(a2)
        moveq   #0,d0
        rts

; 1: bconstat(dev)
b_bconstat:
        moveq   #0,d0
        cmp.w   #2,(a0)
        bne.s   .x
        move.w  kb_head,d1
        cmp.w   kb_tail,d1
        beq.s   .x
        moveq   #-1,d0
.x      rts

; 2: bconin(dev) -> scan << 16 | character
b_bconin:
        cmp.w   #2,(a0)
        bne.s   b_err
.w      move.w  kb_head,d1
        cmp.w   kb_tail,d1
        bne.s   .got
        bsr     flush_all
        stop    #$2000
        bra.s   .w
.got    bsr     kb_get
        moveq   #0,d1
        move.b  d0,d1                   ; character
        lsr.w   #8,d0
        swap    d0
        clr.w   d0
        or.l    d1,d0
        rts

; 3: bconout(dev, c)
b_bconout:
        cmp.w   #2,(a0)
        bne.s   .x
        move.w  2(a0),d0
        bsr     conout
.x      moveq   #-1,d0
        rts

; 8: bcostat(dev)
b_bcostat:
        moveq   #-1,d0
        rts

; 5: setexc(number, vector) -> old vector (vector -1: only read)
b_setexc:
        move.w  (a0)+,d1
        move.l  (a0),d2
        cmp.w   #$100,d1
        bhs.s   .ext
        cmp.w   #255,d1                 ; $3FE toggles the OS card
        beq.s   .ro
        cmp.w   #26,d1                  ; level 2 is ours
        beq.s   .ro
        and.l   #$FF,d1
        lsl.w   #2,d1
        move.l  d1,a1
        bra.s   .set
.ext    sub.w   #$100,d1                ; $100 timer, $101 critical, $102 term
        cmp.w   #2,d1
        bhi.s   .no
        lsl.w   #2,d1
        lea     v100,a1
        add.w   d1,a1
.set    move.l  (a1),d0
        cmp.l   #-1,d2
        beq.s   .x
        move.l  d2,(a1)
.x      rts
.ro     and.l   #$FF,d1
        lsl.w   #2,d1
        move.l  d1,a1
        move.l  (a1),d0
        rts
.no     moveq   #E_ERROR,d0
        rts

; 6: tickcal -> milliseconds per tick
b_tickcal:
        moveq   #20,d0
        rts

; 10: drvmap: A B C
b_drvmap:
        moveq   #3,d0                   ; A: B:, and C: with the RAM disk
        tst.l   ramdisk
        beq.s   .x
        moveq   #7,d0
.x      rts

; 11: kbshift(mode) -> Atari bits: 1 right shift, 2 left shift, 4 ctrl, 8 alt
b_kbshift:
        moveq   #0,d0
        move.b  kb_mods,d1
        btst    #2,d1
        beq.s   .c
        or.b    #2,d0
.c      btst    #1,d1
        beq.s   .a
        or.b    #4,d0
.a      btst    #0,d1
        beq.s   .x
        or.b    #8,d0
.x      tst.b   caps
        beq.s   .y
        or.b    #$10,d0
.y      rts

; 16: character vector exchange (device, routine) -> old routine
b_chsvec:
        move.w  (a0)+,d1
        move.l  (a0),d2
        lea     clkvec,a1
        cmp.w   #3,d1
        beq.s   .s
        lea     mousevec,a1
        cmp.w   #4,d1
        bne.s   .no
.s      move.l  (a1),d0
        cmp.l   #-1,d2
        beq.s   .x
        move.l  d2,(a1)
.x      rts
.no     moveq   #E_ERROR,d0
        rts

; 9: mediach(drive): 0 no, 1 maybe, 2 changed
b_mediach:
        moveq   #0,d0
        move.w  (a0),d1
        cmp.w   #FDRIVES,d1
        bhs.s   .x
        lea     drv_last,a1             ; idle for more than 2 s: maybe
        add.w   d1,d1
        add.w   d1,d1
        move.l  ticks,d2
        sub.l   0(a1,d1.w),d2
        cmp.l   #100,d2
        blo.s   .x
        moveq   #1,d0
.x      rts

; 7: getbpb(drive) -> BPB from the boot sector (0 = error)
b_getbpb:
        move.w  (a0),d7
        cmp.w   #RAMDRV,d7
        beq.s   .ram
        cmp.w   #FDRIVES,d7
        bhs     .bad
.again  st      fd_busy
        move.w  d7,d0
        bsr     drop_drive              ; a new disk may be in there
        move.w  d7,d0
        moveq   #0,d1
        bsr     get_sector
        bne     .badf
        bsr     .parse
        bsr     fd_done
        tst.l   d0
        bne.s   .ok
        moveq   #E_MEDIA,d0             ; not a FAT disk (a QL disk...)
        bra.s   .crit
.ok     rts
.badf   bsr     fd_done
        moveq   #E_READF,d0
.crit   move.w  d7,d1                   ; the AES shows an alert
        bsr     critic
        cmp.l   #$10000,d0
        beq     .again                  ; retry
        moveq   #0,d0
        rts
.ram    move.l  ramdisk,d0
        beq     .bad
        move.l  d0,a0
.parse  ; a0 = boot sector -> BPB of drive d7
        move.w  d7,d0
        mulu    #18,d0
        lea     bpbs,a1
        add.w   d0,a1
        moveq   #0,d0
        move.b  12(a0),d0               ; bytes per sector (little endian)
        lsl.w   #8,d0
        move.b  11(a0),d0
        cmp.w   #512,d0
        bne     .bad
        move.w  d0,(a1)                 ; recsiz
        moveq   #0,d1
        move.b  13(a0),d1               ; sectors per cluster
        beq     .bad
        move.w  d1,2(a1)                ; clsiz
        mulu    #512,d1
        move.w  d1,4(a1)                ; clsizb
        moveq   #0,d2
        move.b  18(a0),d2               ; root entries
        lsl.w   #8,d2
        move.b  17(a0),d2
        lsr.w   #4,d2                   ; / 16 per sector
        move.w  d2,6(a1)                ; rdlen
        moveq   #0,d3
        move.b  23(a0),d3               ; sectors per FAT
        lsl.w   #8,d3
        move.b  22(a0),d3
        move.w  d3,8(a1)                ; fsiz
        moveq   #0,d4
        move.b  15(a0),d4               ; reserved sectors
        lsl.w   #8,d4
        move.b  14(a0),d4
        move.w  d4,d5
        add.w   d3,d5
        move.w  d5,10(a1)               ; fatrec: second FAT
        moveq   #0,d6
        move.b  16(a0),d6               ; number of FATs
        mulu    d3,d6
        add.w   d4,d6
        add.w   d2,d6
        move.w  d6,12(a1)               ; datrec
        moveq   #0,d0
        move.b  20(a0),d0               ; total sectors
        lsl.w   #8,d0
        move.b  19(a0),d0
        sub.w   d6,d0
        and.l   #$FFFF,d0
        divu    2(a1),d0
        move.w  d0,14(a1)               ; numcl
        clr.w   16(a1)                  ; 12 bit FAT
        move.l  a1,d0
        rts
.bad    moveq   #0,d0
        rts

fd_done:
        move.w  #MOTOR_TICKS,motor_timer
        clr.b   fd_busy
        lea     drv_last,a1
        move.w  d7,d1
        add.w   d1,d1
        add.w   d1,d1
        move.l  ticks,0(a1,d1.w)
        rts

; 4: rwabs(rw, buffer, count, record, drive)
b_rwabs:
        move.w  (a0)+,d5                ; bit 0: write
        move.l  (a0)+,a3                ; buffer
        move.w  (a0)+,d4                ; count
        move.w  (a0)+,d6                ; first record
        move.w  (a0)+,d7                ; drive
        cmp.w   #RAMDRV,d7
        bne.s   .nram
        tst.l   ramdisk
        bne     .ram
.nram   cmp.w   #FDRIVES,d7
        bhs     .unit
        st      fd_busy
        bra.s   .e
.l      move.w  d7,d0
        move.w  d6,d1
        bsr     get_sector
        bne     .err
        btst    #0,d5
        bne.s   .wr
        move.l  a3,a1                   ; sector -> buffer
        bsr     copy512
        bra.s   .n
.wr     move.l  a0,a1                   ; buffer -> sector, dirty
        move.l  a3,a0
        bsr     copy512
        move.l  cur_tb,a2
        move.w  cur_sec,d0
        move.w  TB_DIRTY(a2),d1
        bset    d0,d1
        move.w  d1,TB_DIRTY(a2)
.n      lea     512(a3),a3
        addq.w  #1,d6
.e      dbra    d4,.l
        moveq   #0,d0
        btst    #0,d5
        beq.s   .done
.flush  move.w  d7,d0                   ; write through
        bsr     flush_drive
        tst.l   d0
        beq.s   .done
        bsr     fd_done
        moveq   #E_WRITF,d0
        move.w  d7,d1
        bsr     critic
        cmp.l   #$10000,d0
        bne.s   .x
        st      fd_busy
        bra     .flush                  ; retry
.done   bsr     fd_done
.x      rts
.err    bsr     fd_done
        moveq   #E_READF,d0
        move.w  d7,d1
        bsr     critic
        cmp.l   #$10000,d0
        bne.s   .x
        st      fd_busy
        bra     .l                      ; retry this sector
.unit   moveq   #E_UNIT,d0
        rts
.ram    move.l  d6,d0                   ; RAM disk
        and.l   #$FFFF,d0
        move.w  d4,d1
        add.l   d0,d1
        cmp.l   #RAMDISK_SECTORS,d1
        bhi.s   .seek
        moveq   #9,d1
        lsl.l   d1,d0
        add.l   ramdisk,d0
        move.l  d0,a0
        bra.s   .re
.rl     btst    #0,d5
        bne.s   .rw
        move.l  a3,a1
        bsr     copy512
        bra.s   .rn
.rw     move.l  a0,a1
        move.l  a3,a0
        bsr     copy512
        move.l  a1,a0
        bra.s   .rn2
.rn
.rn2    lea     512(a3),a3
.re     dbra    d4,.rl
        moveq   #0,d0
        rts
.seek   moveq   #E_SEEK,d0
        rts

; disk error d0 on drive d1: the critical error handler (the AES shows an
; alert) -> d0 = error, or $10000 to retry
critic: movem.l d1-d7/a0-a6,-(sp)
        move.w  d1,-(sp)
        move.w  d0,-(sp)
        move.l  v100+4,a0
        jsr     (a0)
        addq.l  #4,sp
        movem.l (sp)+,d1-d7/a0-a6
        rts

; copy 512 bytes (a0)+ -> (a1)+, any alignment
copy512:
        move.w  a0,d0
        btst    #0,d0
        bne.s   .b
        move.w  a1,d0
        btst    #0,d0
        bne.s   .b
        moveq   #512/16-1,d0
.l      move.l  (a0)+,(a1)+
        move.l  (a0)+,(a1)+
        move.l  (a0)+,(a1)+
        move.l  (a0)+,(a1)+
        dbra    d0,.l
        rts
.b      move.w  #511,d0
.bl     move.b  (a0)+,(a1)+
        dbra    d0,.bl
        rts

        include "con.s"
        include "kbd.s"
        include "fd.s"
        include "gemvdi.s"

msg_banner:
        dc.b    $1A,"GEMDOS (c) 1985 Digital Research - GPL release",13,10
        dc.b    "QL BIOS: Trump Card, QICT OS card, QIMI mouse",13,10,0
msg_gem:        dc.b    "Starting ",0
msg_tpa:        dc.b    "K TPA",13,10,0
msg_crlf:       dc.b    13,10,0
msg_nogem:      dc.b    "GEM.PRG not found on C:, B: or A:",13,10,0
msg_ret:        dc.b    13,10,"GEM.PRG returned $",0
msg_unexp:      dc.b    13,10,"BIOS: unexpected exception at $",0
msg_sp:         dc.b    " SP=$",0
        even
layout: dc.l    SYS_END,BUF_END,TPA_LOW ; (for the symbol table)
font:   incbin  "font.bin"
        even
code_end:

; =============================================================================
; variables (rs counters, cleared at start)
; =============================================================================
bss_start       equ     (code_end+3)&-4
        rsset   bss_start
mrt_count       rs.w    1               ; (con.s needs nothing of these, but
mrt_base        rs.l    1               ;  the shared bss.inc expects them)
mrt_len         rs.l    1
                rs.w    1
ticks           rs.l    1
clkvec          rs.l    1
mousevec        rs.l    1
v100            rs.l    3
_bufl           rs.l    2
ramdisk         rs.l    1               ; RAM disk address (0: none)
tpa_start       rs.l    1
tpa_len         rs.l    1
ff_done_p       rs.l    1               ; big VDI buffers (0: none)
ff_stack_p      rs.l    1
ff_stack_end_p  rs.l    1
trn_p           rs.l    1
trn_max         rs.l    1
mdx             rs.l    4
bcbs            rs.b    4*20
bpbs            rs.b    FDRIVES*18+18   ; A B C
        include "bss.inc"
        include "gemvdi.inc"
                rs.b    2048
sys_stack       rs.l    1
bss_end         rs.b    0
SYS_END         equ     bss_end

        rsset   BUFBASE
trkbuf          rs.b    NTRKBUF*TB_SIZE
secbufs         rs.b    4*512
fmt_sector      rs.b    512
        include "gemvdibuf.inc"
BUF_END         rs.b    0
TPA_LOW         equ     (BUF_END+$3FF)&-$400
; (gembuild.py checks that BUF_END <= $40000 and SYS_END <= $100000)

QIMI_BUT        equ     $1BF9C
QIMI_MOVE       equ     $1BFBC
QIMI_ACK        equ     $1BFBE
