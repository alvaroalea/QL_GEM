; bss.inc - BIOS variables in fast RAM (after the code), cleared at cold start
dma             rs.l    1
cur_tb          rs.l    1
age_ctr         rs.l    1
ql_lastctx      rs.l    1
drv_last        rs.l    NDRIVES         ; tick of the last access per drive
sel_drv         rs.w    1
sel_trk         rs.w    1
sel_sec         rs.w    1
cur_sec         rs.w    1
motor_timer     rs.w    1
cur_x           rs.w    1
cur_y           rs.w    1
esc_state       rs.w    1
esc_row         rs.w    1
kb_head         rs.w    1
kb_tail         rs.w    1
kb_last         rs.w    1
kb_rep          rs.w    1
ql_lastf        rs.w    1
ql_lastb        rs.w    1
ql_lastg        rs.w    1
ql_nextblk      rs.w    1
ql_nextent      rs.w    1
ql_ndir         rs.w    1
                rs.w    1
drv_type        rs.b    NDRIVES
headpos         rs.b    NDRIVES
fd_lastctl      rs.b    1
fd_lastdrv      rs.b    1
fd_busy         rs.b    1
need_settle     rs.b    1
inverse         rs.b    1
cur_vis         rs.b    1
caps            rs.b    1
kb_scan         rs.b    1
kb_mods         rs.b    1               ; last SHIFT/CTRL/ALT (4/2/1)
kb_gem          rs.b    1               ; GEM key codes
                rs.b    1
                rs.b    1
kbuf            rs.w    KBUFSZ          ; scan << 8 | character
dphs            rs.b    NDRIVES*26
dirbuf          rs.b    128
ql_hdr          rs.b    64
ql_name         rs.b    12
ql_dpbs         rs.b    NQLDRV*16
; GSX-68K
bdos_trap2      rs.l    1
g_contrl        rs.l    1
g_intin         rs.l    1
g_ptsin         rs.l    1
g_intout        rs.l    1
g_ptsout        rs.l    1
g_patp          rs.l    1
g_npts          rs.w    1
g_wmode         rs.w    1
g_ltype         rs.w    1
g_lcol          rs.w    1
g_lpat          rs.w    1
g_mtype         rs.w    1
g_mcol          rs.w    1
g_mscale        rs.w    1
g_tcol          rs.w    1
g_tscale        rs.w    1
g_fint          rs.w    1
g_fstyle        rs.w    1
g_fcol          rs.w    1
g_locx          rs.w    1
g_locy          rs.w    1
g_inmode        rs.w    4               ; locator valuator choice string
g_rgb           rs.w    12              ; requested colours
g_pal           rs.b    4               ; index -> QL colour (2 green, 1 red)
g_c             rs.b    1               ; current QL colour
g_open          rs.b    1
g_gcur          rs.b    1               ; graphic cursor shown
g_rc            rs.b    1               ; raster coordinates (GEM)
