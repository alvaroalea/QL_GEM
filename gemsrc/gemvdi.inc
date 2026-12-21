; gemvdi.inc - GEM VDI variables (in the BIOS bss, cleared at start)
v_contrl        rs.l    1               ; (these five in this order)
v_intin         rs.l    1
v_ptsin         rs.l    1
v_intout        rs.l    1
v_ptsout        rs.l    1
v_ws            rs.l    1
pmode           rs.l    1
patp            rs.l    1
bopr            rs.l    1
user_but        rs.l    1
user_mot        rs.l    1
user_cur        rs.l    1
user_tim        rs.l    1
clx1            rs.w    1               ; (these four in this order)
cly1            rs.w    1
clx2            rs.w    1
cly2            rs.w    1
fgw             rs.w    1
bgw             rs.w    1
lpat            rs.w    1
vdi_nunk        rs.w    1
vdi_unk         rs.w    16              ; last unknown opcodes (debugging)
vrgb            rs.w    16*3
gcurx           rs.w    1
gcury           rs.w    1
newx            rs.w    1
newy            rs.w    1
hide_cnt        rs.w    1
mbut            rs.w    1
m_hx            rs.w    1
m_hy            rs.w    1
m_fgw           rs.w    1
m_bgw           rs.w    1
m_shift         rs.w    1
sav_n           rs.w    1
m_form          rs.w    32
sav_buf         rs.w    48*3
bsx             rs.w    1               ; (these six in this order)
bsy             rs.w    1
bw              rs.w    1
bh              rs.w    1
bdx             rs.w    1
bdy             rs.w    1
bcsy            rs.w    1
bcdy            rs.w    1
bng             rs.w    1
bsb             rs.w    1
bpl             rs.w    1               ; blit: plane of the destination
bcnt            rs.w    1               ; blit: lines left
bssz            rs.l    1               ; blit: bytes between source lines (signed)
bdsz            rs.l    1               ; and between destination lines
bsoff           rs.l    1               ; offset of the first source group
bdoff           rs.l    1               ; and of the first destination group
bop             rs.w    1
ff_pen          rs.w    1
fsrc            rs.b    F_SIZE
fdst            rs.b    F_SIZE
wstab           rs.b    NWS*WS_SIZE
vpen            rs.b    16
draw_flag       rs.b    1
m_drawn         rs.b    1
m_auto          rs.b    1
blm             rs.b    1
brm             rs.b    1
bmono           rs.b    1
bfg             rs.b    1
bbg             rs.b    1
ff_mode         rs.b    1
                rs.b    1
font_n          rs.w    1               ; entries of fonttab in use
font_nload      rs.w    1               ; .FNT fonts loaded
font_tried      rs.w    1               ; ASSIGN.SYS already read
vc_sh           rs.w    1               ; vdi_char: bit shift, form stride,
vc_str          rs.w    1               ; glyph width mask
vc_mask         rs.l    1
wall_on        rs.w    1               ; wallpaper set (gemvdi_wall.s)
wall_rows       rs.w    8
wall_tmp        rs.w    8
wall_file       rs.b    16
font_pool_p     rs.l    1               ; memory for the loaded fonts
font_pool_len   rs.l    1               ; (0: none)
font_pool_use   rs.l    1
skew_tab        rs.b    64              ; italic: x offset of each cell row
fnt_prefix      rs.b    64              ; ASSIGN.SYS path=
fnt_tok         rs.b    48
fnt_path        rs.b    96
fonttab         rs.b    NFONT*FT_SIZE
