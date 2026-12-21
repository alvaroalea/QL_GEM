; =============================================================================
; qsys4.s - phase 4 image: QOS + its test program (position dependent, built
; at three addresses by tools/qbuild.py)
; =============================================================================
        include "qdos.inc"

T_LBSZ          equ     6144
        org     IMG_BASE

entry:  bra     q4_main
        include "qutil.s"
        include "qos.s"
        include "q4test.s"
code_end:

bss_start       equ     (code_end+3)&-4
        rsset   bss_start
        include "qos.inc"
t_log           rs.l    1
t_hp            rs.l    1
t_cmd           rs.l    1
t_hl            rs.l    1
t_largest       rs.l    1
t_a             rs.l    1
t_b             rs.l    1
t_c             rs.l    1
t_d             rs.l    1
t_e             rs.l    1
t_map           rs.l    1
t_h             rs.w    1
t_n             rs.w    1
t_nfail         rs.w    1
t_i             rs.w    1
t_j             rs.w    1
                rs.w    1
t_hs            rs.w    32
t_lp             rs.l    1
t_hexbuf        rs.b    12
t_dta           rs.b    48
t_buf           rs.b    128
t_lbuf          rs.b    T_LBSZ
bss_end         rs.b    0
IMG_END         equ     bss_end
