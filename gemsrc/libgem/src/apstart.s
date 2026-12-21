; apstart.s - libgem: the entry of the user defined objects (G_USERDEF)
;
; The AES calls the code of a user object (ub_code of a USERBLK) on its own small
; stack and with the pointer to a PARMBLK on the top. The programs of DRI take the
; address of this routine from the variable drawaddr and the routine changes to a private
; stack, calls the function dr_code(pparms) of the program (C), and returns. It was the
; APSTART.O of the kit; here it is only linked by the programs that use drawaddr.

_drawaddr:
        dc.l    user_obj

user_obj:
        move.l  4(sp),d0
        move.l  sp,uo_save
        lea     uo_top,sp
        move.l  d0,-(sp)
        jsr     _dr_code
        movea.l uo_save,sp
        rts

        even
uo_save: dc.l   0
        ds.b    2048
uo_top:
