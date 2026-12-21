; quit8.s - test program (phase 8): as GEM_PRG it ends at once (Pterm0): a boot/exit cycle of the
; whole system (qgem5: loader, platform, VDI, AES, GEM.PRG) with nothing in the middle
        ifnd    BASE
BASE    equ     0
        endc
        org     BASE
__start:
        move.l  4(sp),a5                ; basepage
        move.l  $30(a5),a4
        move.l  (a4),a3                 ; qos_call
        clr.w   -(sp)                   ; Pterm0
        jsr     (a3)
__data:
__end_data:
