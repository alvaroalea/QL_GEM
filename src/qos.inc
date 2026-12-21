; qos.inc - variables of QOS (included in the bss of the image)
QOS_NHAND       equ     16              ; open files (handles 6..21)
QOS_NDTA        equ     4               ; searches (Fsfirst) kept open
QOS_DTASZ       equ     128             ; pattern from +12, prefix text from +54
qos_heap        rs.l    1               ; the GEM heap (MT.ALCHP block)
qos_heap_len    rs.l    1
qos_dta         rs.l    1               ; current DTA (Fsetdta)
qos_curdrv      rs.w    1
qos_rsvd        rs.w    1
qos_hand        rs.l    QOS_NHAND       ; QDOS channel of each handle (0: free)
qos_dtab        rs.b    QOS_NDTA*QOS_DTASZ
qos_drv         rs.b    16*16           ; QDOS prefix of each drive letter, "FLP1" or "WIN2_GEM" (NUL ended; 0: none)
qos_path        rs.b    16*64           ; current directory of each drive "A_B_"
qos_nm1         rs.b    64              ; QDOS name: word length + text
qos_pfl         rs.w    1               ; length of the prefix of the drive of qos_nm1 (with its "_")
qos_nm2         rs.b    64
qos_tmp         rs.b    160
qos_ebuf        rs.b    64              ; one directory entry
qos_defdta      rs.b    72              ; (a DTA: names of up to 37 characters)
qos_cfg         rs.b    512
qos_curtab      rs.l    1               ; (Fsfirst: entry of qos_dtab in use)
qos_lerr        rs.l    1
qos_cur_pd      rs.l    1               ; basepage of the running program (0: none)
qos_depth       rs.w    1               ; nesting of Pexec(0) (GEM.PRG is 1)
qos_pctx        rs.l    1               ; frame of the innermost Pexec(0)
qos_systab      rs.l    1               ; the system table the basepages point to
qos_noenv       rs.l    1
qos_conch       rs.l    1               ; the console channel of the TOS programs (0: not open yet)
qos_concol      rs.w    1               ; column of the console (for the TABs)
