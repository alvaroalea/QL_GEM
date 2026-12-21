; gemdos.s - libgem: gemdos(), the call of the GEMDOS of the C library of DRI
; (a module of the library: only linked by the programs that call it, see mkgem.py).
; q_tab (the system table) and gemdos_call are in rtl.s.

; long gemdos(function, args...): the call of the C library of DRI. DOS_ERR = 0, and
; DOS_AX = the function; if the result is negative DOS_ERR = 1 and DOS_AX = the error
; (GEMDOS errors below -32 are turned into the numbers of MS-DOS: ~error - 30)
_gemdos:
        move.l  (sp)+,gd_ret
        move.l  a2,gd_a2                ; c68 keeps a2 (QOS, like the GEMDOS, changes it)
        clr.w   _DOS_ERR
        move.w  (sp),_DOS_AX
        bsr     gemdos_call
        tst.l   d0
        bge.s   .ok
        move.w  #1,_DOS_ERR
        move.w  d0,_DOS_AX
        cmp.w   #$ffe0,d0
        bgt.s   .ok
        not.w   _DOS_AX
        subi.w  #$1e,_DOS_AX
.ok     movea.l gd_a2,a2
        move.l  gd_ret,-(sp)
        rts

        even
_DOS_ERR: dc.w  0
_DOS_AX:  dc.w  0
gd_ret: dc.l    0
gd_a2:  dc.l    0
