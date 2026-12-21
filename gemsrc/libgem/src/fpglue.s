; fpglue.s - libgem: glue between the floating point calls of c68 and fp.c
;
; c68 does not call functions for the operations with float and double: it pushes the operands
; (the first one last, so it ends on the top), does jsr .Ydfadd (.Ysfmul, .Yasdfadd ...) and
; expects the routine to remove them from the stack; the result is in d0 (float, long) or d0/d1
; (double). The functions of fp.c are normal C functions (the caller removes the arguments),
; so each routine here saves the return address, calls the C function and removes the arguments.
; .Xdfcmp/.Xsfcmp receive the addresses of the two operands and leave in the condition codes
; the comparison of the left one with the right one (they are used by Scc/Bcc).
; (c68asm.py turns .Y.. and .X.. into Y_.. and X_..)

        even
yret:   dc.l    0

.Ydfadd:
        move.l  (sp)+,yret
        jsr     _fp_dfadd
        lea     16(sp),sp
        move.l  yret,-(sp)
        rts

.Ydfsub:
        move.l  (sp)+,yret
        jsr     _fp_dfsub
        lea     16(sp),sp
        move.l  yret,-(sp)
        rts

.Ydfmul:
        move.l  (sp)+,yret
        jsr     _fp_dfmul
        lea     16(sp),sp
        move.l  yret,-(sp)
        rts

.Ydfdiv:
        move.l  (sp)+,yret
        jsr     _fp_dfdiv
        lea     16(sp),sp
        move.l  yret,-(sp)
        rts

.Ydfneg:
        move.l  (sp)+,yret
        jsr     _fp_dfneg
        lea     8(sp),sp
        move.l  yret,-(sp)
        rts

.Ydfltodf:
        move.l  (sp)+,yret
        jsr     _fp_dfltodf
        lea     4(sp),sp
        move.l  yret,-(sp)
        rts

.Ydfutodf:
        move.l  (sp)+,yret
        jsr     _fp_dfutodf
        lea     4(sp),sp
        move.l  yret,-(sp)
        rts

.Ydftol:
        move.l  (sp)+,yret
        jsr     _fp_dftol
        lea     8(sp),sp
        move.l  yret,-(sp)
        rts

.Ydftoul:
        move.l  (sp)+,yret
        jsr     _fp_dftoul
        lea     8(sp),sp
        move.l  yret,-(sp)
        rts

.Ysftodf:
        move.l  (sp)+,yret
        jsr     _fp_sftodf
        lea     4(sp),sp
        move.l  yret,-(sp)
        rts

.Ydftosf:
        move.l  (sp)+,yret
        jsr     _fp_dftosf
        lea     8(sp),sp
        move.l  yret,-(sp)
        rts

.Ysfadd:
        move.l  (sp)+,yret
        jsr     _fp_sfadd
        lea     8(sp),sp
        move.l  yret,-(sp)
        rts

.Ysfsub:
        move.l  (sp)+,yret
        jsr     _fp_sfsub
        lea     8(sp),sp
        move.l  yret,-(sp)
        rts

.Ysfmul:
        move.l  (sp)+,yret
        jsr     _fp_sfmul
        lea     8(sp),sp
        move.l  yret,-(sp)
        rts

.Ysfdiv:
        move.l  (sp)+,yret
        jsr     _fp_sfdiv
        lea     8(sp),sp
        move.l  yret,-(sp)
        rts

.Ysfneg:
        move.l  (sp)+,yret
        jsr     _fp_sfneg
        lea     4(sp),sp
        move.l  yret,-(sp)
        rts

.Ysfltosf:
        move.l  (sp)+,yret
        jsr     _fp_sfltosf
        lea     4(sp),sp
        move.l  yret,-(sp)
        rts

.Ysfutosf:
        move.l  (sp)+,yret
        jsr     _fp_sfutosf
        lea     4(sp),sp
        move.l  yret,-(sp)
        rts

.Ysftol:
        move.l  (sp)+,yret
        jsr     _fp_sftol
        lea     4(sp),sp
        move.l  yret,-(sp)
        rts

.Ysftoul:
        move.l  (sp)+,yret
        jsr     _fp_sftoul
        lea     4(sp),sp
        move.l  yret,-(sp)
        rts

.Yasdfadd:
        move.l  (sp)+,yret
        jsr     _fp_asdfadd
        lea     12(sp),sp
        move.l  yret,-(sp)
        rts

.Yasdfsub:
        move.l  (sp)+,yret
        jsr     _fp_asdfsub
        lea     12(sp),sp
        move.l  yret,-(sp)
        rts

.Yasdfmul:
        move.l  (sp)+,yret
        jsr     _fp_asdfmul
        lea     12(sp),sp
        move.l  yret,-(sp)
        rts

.Yasdfdiv:
        move.l  (sp)+,yret
        jsr     _fp_asdfdiv
        lea     12(sp),sp
        move.l  yret,-(sp)
        rts

.Yassfadd:
        move.l  (sp)+,yret
        jsr     _fp_assfadd
        lea     8(sp),sp
        move.l  yret,-(sp)
        rts

.Yassfsub:
        move.l  (sp)+,yret
        jsr     _fp_assfsub
        lea     8(sp),sp
        move.l  yret,-(sp)
        rts

.Yassfmul:
        move.l  (sp)+,yret
        jsr     _fp_assfmul
        lea     8(sp),sp
        move.l  yret,-(sp)
        rts

.Yassfdiv:
        move.l  (sp)+,yret
        jsr     _fp_assfdiv
        lea     8(sp),sp
        move.l  yret,-(sp)
        rts

.Ydfinc:
        move.l  (sp)+,yret
        jsr     _fp_dfinc
        lea     4(sp),sp
        move.l  yret,-(sp)
        rts

.Ydfdec:
        move.l  (sp)+,yret
        jsr     _fp_dfdec
        lea     4(sp),sp
        move.l  yret,-(sp)
        rts

.Ysfinc:
        move.l  (sp)+,yret
        jsr     _fp_sfinc
        lea     4(sp),sp
        move.l  yret,-(sp)
        rts

.Ysfdec:
        move.l  (sp)+,yret
        jsr     _fp_sfdec
        lea     4(sp),sp
        move.l  yret,-(sp)
        rts

.Xdfcmp:
        move.l  (sp)+,yret
        jsr     _fp_dfcmp
        lea     8(sp),sp
        move.l  yret,-(sp)
        tst.l   d0
        rts

.Xsfcmp:
        move.l  (sp)+,yret
        jsr     _fp_sfcmp
        lea     8(sp),sp
        move.l  yret,-(sp)
        tst.l   d0
        rts
