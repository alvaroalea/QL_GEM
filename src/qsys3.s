; =============================================================================
; qsys3.s - phase 3 image: platform layer + the project's VDI + test program.
; Position dependent (built at three addresses, see tools/qbuild.py).
; =============================================================================
        include "qdos.inc"

SCREEN          equ     $20000
COLS            equ     85
ROWS            equ     25

        org     IMG_BASE

entry:  bra     q3_main
        include "qplat.s"
        include "q3test.s"
        include "qutil.s"
        include "gemvdi.s"
font:   incbin  "font.bin"              ; ROM font (until the 6x10 of the plan)
        even
q_ktab_hdr:
        incbin  "GEM_KEY_EN"            ; built-in key table (en): GKY1 + 256 words
        even
q_ktab  equ     q_ktab_hdr+4
name_gem:       dc.b    'A',0           ; (drive letter of the old paths: until QOS)
        even
code_end:

bss_start       equ     (code_end+3)&-4
        rsset   bss_start
q_tick          rs.l    1
q_seen          rs.l    1
q_ticks20       rs.l    1
q_chan          rs.l    1
q_plink         rs.l    2
q_dummy         rs.l    2
q_qvars         rs.l    1
q_icx           rs.b    1               ; mICE: phase X, phase Y, direction X, direction Y, last raw phase bits, moving
                rs.b    5
q_icq           rs.w    1               ;   quiet samples that end a burst
q_icm           rs.w    1               ;   samples at most in a burst
q_icmv          equ     q_icx+5
                rs.b    2
q_icpx          rs.l    1               ;   steps taken by q_idle's sampling, not delivered yet
q_icpy          rs.l    1
q_kdx           rs.l    1
q_kdy           rs.l    1
q_kt0           rs.l    1
q_kmask         rs.l    1
q_kbtn          rs.l    1
q_kpend         rs.l    1
q_khold         rs.b    1               ; F3: the keyboard mouse holds the button
                rs.b    1
q_mouse         rs.b    1
q_pk            rs.b    1
q_pbtn          rs.b    1
q_flag          rs.b    1
q_pb            rs.b    4
q_btn           rs.w    1
q_btnnew        rs.w    1
q_nclick        rs.w    1
q_ntk           rs.w    1
kb_head         rs.w    1
kb_tail         rs.w    1
q_kbsh          rs.b    1
q_lastsh        rs.b    1
q3_done         rs.b    1
                rs.b    1
q_nkeys         rs.w    1
q_ndraw         rs.w    1
q_firstkey      rs.w    1
q_lastkey       rs.w    1
q_kbuf          rs.w    16
q_kbuf2         rs.b    516
q_pname         rs.b    64
qos_drv         rs.b    256             ; (phase 3 has no QOS: no drive P, flp1)
t_contrl        rs.w    16
t_intin         rs.w    128
t_ptsin         rs.w    64
t_intout        rs.w    64
t_ptsout        rs.w    64
t_pb            rs.l    5
rbuf            rs.b    4*64
rbuf_old        rs.b    4*64
; (the VDI's own variables and buffers; gembuild's "BIOS" variables it
; expects are here too)
ff_done_p       rs.l    1               ; big VDI buffers: none (0) for now
ff_stack_p      rs.l    1
ff_stack_end_p  rs.l    1
trn_p           rs.l    1
trn_max         rs.l    1
        include "gemvdi.inc"
        include "gemvdibuf.inc"
bss_end         rs.b    0
IMG_END         equ     bss_end
