; =============================================================================
; loader.s - QDOS loader for CP/M-68K and GEM (Sinclair QL + Trump Card +
;            QICT OS card)
;
; From SuperBASIC:   a=RESPR(n): LBYTES flp1_cpm68k_bin,a: CALL a
; (the "boot" file on the disk does exactly that)
;
; Position independent. Steps:
;  1. supervisor mode (QDOS trap #0), interrupts off
;  2. find the RAM: 16K blocks from $40000 up (each one tested without
;     losing its contents; a ROM, a floating bus or the 1MB mirror of the
;     68008 bus end it). The system goes to the top of that RAM; it must
;     leave at least MIN_TPA for programs. GEM: the RAM disk (C:) goes
;     just below the system, only if DISK_TPA is still left after it.
;     Not enough RAM: back to BASIC with "out of memory".
;  3. page in the OS card RAM: save the ROM vectors, write $3FE (toggles the
;     card's flip-flop), check that $000-$3FF is now RAM, copy the ROM
;     vectors into it ($3FC-$3FF are never written: any write to $3FE would
;     toggle the card again). If there is no card, undo and return to BASIC
;     with "not found".
;  4. relocate the image (it was built at IMG_BASE) with the table made by
;     tools/reloc.py
;  5. copy a small stub to the screen and run it: it stops the hardware,
;     moves the image (and the RAM disk) to their place, clears the
;     variables and jumps to the cold start with d6 = lowest address used
;     by the system (end of the TPA) and d7 = RAM disk address (0: none).
; =============================================================================

        include "hw.inc"
        ifnd    IMG_BASE                ; (GEM: given with -D)
        include "image.inc"
        endif
        ifnd    DISK_LEN
DISK_LEN        equ     0
DISK_TPA        equ     0
        endif

STUB            equ     $27800          ; last 2K of screen 0 (rows 240-255)
EXP_RAM         equ     $40000          ; the system runs in expansion RAM
IMG_SPAN        equ     CLR_END-IMG_BASE

        org     0                       ; (position independent code)

start:  bra     go
        dc.b    "Loader for QL+Trump Card+QICT OS card",0
        even

go:     movem.l d1-d7/a0-a6,-(sp)
        move.w  sr,d6                   ; caller's mode (CALL: user)
        trap    #0                      ; QDOS: supervisor mode
        or.w    #$0700,sr

        ; ---- 2. memory
        bsr     ram_top                 ; d0 = end of the RAM
        sub.l   #IMG_SPAN+$400,d0       ; system base (+ room for its stack)
        and.w   #$F000,d0
        move.l  d0,a4                   ; a4 = system base
        cmp.l   #EXP_RAM,d0
        blo     .nomem
        sub.l   #TPA_LOW,d0             ; TPA (from TPA_LOW at the worst)
        cmp.l   #MIN_TPA,d0
        blo     .nomem
        move.l  a4,a5                   ; a5 = end of the TPA
        sub.l   a3,a3                   ; a3 = RAM disk (0 = none)
        move.l  #DISK_LEN,d0
        beq     .mok
        move.l  a4,d0
        sub.l   #DISK_LEN,d0
        and.w   #$F000,d0
        move.l  d0,d1
        sub.l   #TPA_LOW,d1
        cmp.l   #DISK_TPA,d1
        blo     .mok                    ; no room for the RAM disk
        move.l  d0,a3
        move.l  d0,a5
        move.w  d6,sr                   ; user mode again for QDOS I/O
        bsr     load_disk               ; Z set: loaded at disk_src
        beq     .dok
        sub.l   a3,a3                   ; could not: no RAM disk
        move.l  a4,a5
.dok    trap    #0
        or.w    #$0700,sr
.mok
        ; ---- 3. OS card
        bsr     vec_is_ram
        beq     .paged                  ; already RAM (latch modified card)
        lea     $0.w,a0                 ; save the ROM vectors
        lea     vsave(pc),a1
        move.w  #$3FC/4-1,d0
.sv     move.l  (a0)+,(a1)+
        dbra    d0,.sv
        move.b  d0,OSCARD_TOGGLE.w      ; page the card in
        bsr     vec_is_ram
        bne     .nocard
        lea     vsave(pc),a0            ; ROM vectors into the card RAM,
        lea     $0.w,a1                 ; so QDOS would still work
        move.w  #$3FC/4-1,d0
.rs     move.l  (a0)+,(a1)+
        dbra    d0,.rs
.paged
        ; ---- 4. relocation: + (a4 - IMG_BASE) to every address in the image
        move.l  a4,d5
        sub.l   #IMG_BASE,d5
        lea     image(pc),a0
        lea     reltab(pc),a1
        move.l  (a1)+,d0
        bra     .re
.rl     moveq   #0,d1
        move.w  (a1)+,d1
        bne     .rp
        add.l   #$FFFE,a0               ; long gap
        bra     .re
.rp     add.l   d1,a0
        add.l   d5,(a0)
.re     subq.l  #1,d0
        bpl     .rl
        ; ---- 5. stub
        lea     stub(pc),a0
        lea     STUB,a1
        move.w  #(stub_end-stub)/2-1,d0
.cs     move.w  (a0)+,(a1)+
        dbra    d0,.cs
        lea     image(pc),a0            ; system: from a0 to a4
        move.l  disk_src(pc),a1         ; RAM disk: from a1 to a3
        move.l  a4,a2
        add.l   #IMG_SPAN,a2            ; end of the variables
        move.l  #IMG_ENTRY,d4
        add.l   d5,d4                   ; entry point
        jmp     STUB

.nocard move.b  d0,OSCARD_TOGGLE.w      ; toggle back (original card)
        move.w  d6,sr                   ; back to the caller's mode and stack
        movem.l (sp)+,d1-d7/a0-a6
        moveq   #-7,d0                  ; QDOS "not found"
        rts
.nomem  move.w  d6,sr
        movem.l (sp)+,d1-d7/a0-a6
        moveq   #-3,d0                  ; QDOS "out of memory"
        rts

; d0 = end of the RAM that starts at $40000 ($40000: none)
ram_top:
        move.l  #EXP_RAM,a0
.l      cmp.l   #$1000000,a0
        bhs     .x
        bsr     is_ram
        bne     .x
        bsr     is_mirror
        beq     .x
        add.l   #$4000,a0
        bra     .l
.x      move.l  a0,d0
        rts

; Z set if the long at (a0) behaves as RAM (contents kept). Another long is
; written in between, so that a floating data bus cannot look like RAM.
is_ram: move.l  (a0),d1
        move.l  d1,d2
        not.l   d2
        move.l  d2,(a0)
        move.l  d1,-(sp)                ; (other bus traffic)
        move.l  (sp)+,d3
        cmp.l   (a0),d2
        bne     .no
        move.l  d1,(a0)
        moveq   #0,d0
        rts
.no     moveq   #1,d0
        rts

; Z set if (a0) is the same memory as (a0 & $FFFFF): the 20 bit bus of the
; 68008 repeats the first megabyte
is_mirror:
        cmp.l   #$100000,a0
        blo     .no
        move.l  a0,d0
        and.l   #$FFFFF,d0
        move.l  d0,a1
        move.l  (a1),d1
        move.l  (a0),d2
        move.l  #$12345678,(a1)
        move.l  #$87654321,(a0)
        cmp.l   #$87654321,(a1)
        seq     d3
        move.l  d2,(a0)
        move.l  d1,(a1)
        tst.b   d3
        eor.b   #4,ccr                  ; Z = mirrored
        rts
.no     moveq   #1,d0
        rts

; GEM: RAM disk image from the file "gem_rd" of the boot drive into a new
; QDOS resident area (below this loader, as RESPR allocates downwards).
; Z set if done. Registers d4-d7/a3-a6 kept.
load_disk:
        movem.l d4-d7/a3-a6,-(sp)
        moveq   #$0E,d0                 ; MT.ALRES
        move.l  #DISK_LEN,d1
        trap    #1
        tst.l   d0
        bne     .x
        move.l  a0,a6
        moveq   #1,d0                   ; IO.OPEN, old file, read only
        moveq   #-1,d1
        moveq   #1,d3
        lea     disk_name(pc),a0
        trap    #2
        tst.l   d0
        bne     .x
        move.l  a0,a4
        moveq   #$48,d0                 ; FS.LOAD
        move.l  #DISK_LEN,d2
        moveq   #-1,d3
        move.l  a6,a1
        trap    #3
        move.l  d0,d4
        moveq   #2,d0                   ; IO.CLOSE
        move.l  a4,a0
        trap    #2
        lea     disk_src(pc),a0
        move.l  a6,(a0)
        tst.l   d4
.x      movem.l (sp)+,d4-d7/a3-a6
        rts
disk_src:
        dc.l    0
disk_name:
        dc.w    11
        dc.b    "flp1_gem_rd"
        even

; Z set if $3F0 (vector 252) behaves as RAM
vec_is_ram:
        move.l  #$3F0,a0
        bra     is_ram

; ---- runs at STUB: a0 = image, a4 = its place, a1 = RAM disk, a3 = its
; place (0: none), a2 = end of the variables, d4 = entry, a5 = end of the
; TPA. The two moves are done in the order that cannot overwrite a source
; still needed (the RAM disk is below the system in both places).
stub:   lea     STUB,sp
        move.b  #$1F,PC_INTR            ; clear and mask ZX8302 interrupts
        move.b  #$1F,PC_INTR
        move.b  #0,FDCCTL               ; floppies off
        cmp.l   a0,a4
        bhi     .sysfirst
        bsr     .disk
        bsr     .sys
        bra     .clear
.sysfirst
        bsr     .sys
        bsr     .disk
.clear  move.l  a4,a1
        add.l   #IMG_LEN,a1
.cl     cmp.l   a2,a1                   ; variables
        bhs     .go
        clr.l   (a1)+
        bra     .cl
.go     move.l  a5,d6
        move.l  a3,d7
        move.l  d4,a0
        jmp     (a0)
.sys    move.l  a4,a6                   ; image a0 -> a4
        move.l  #IMG_LEN,d0
        bra     .move
.disk   move.l  a3,d0
        beq     .rts
        move.l  a0,-(sp)
        move.l  a3,a6                   ; RAM disk a1 -> a3
        move.l  a1,a0
        move.l  #DISK_LEN,d0
        bsr     .move
        move.l  (sp)+,a0
        rts
; copy d0 bytes (multiple of 4) from a0 to a6, overlapping allowed
.move   movem.l d0/a0/a6,-(sp)
        move.l  d0,d1
        lsr.l   #2,d1
        cmp.l   a0,a6
        bls     .fl
        add.l   d0,a0
        add.l   d0,a6
.bl     move.l  -(a0),-(a6)
        subq.l  #1,d1
        bne     .bl
        bra     .me
.fl     move.l  (a0)+,(a6)+
        subq.l  #1,d1
        bne     .fl
.me     movem.l (sp)+,d0/a0/a6
.rts    rts
stub_end:

        cnop    0,4
vsave:  ds.b    $3FC
        cnop    0,4
reltab: incbin  "reloc.bin"
        cnop    0,4
image:
        ifd     IMG_GEM
        incbin  "gem.sys"
        else
        incbin  "cpm68k.sys"
        endif
        cnop    0,4
