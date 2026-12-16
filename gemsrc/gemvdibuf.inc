; gemvdibuf.inc - GEM VDI buffers in the QL internal RAM (the big ones,
; for contour fill and in place transforms, come from the TPA when there is
; a lot of RAM: see mem_init in gembios.s)
TRN_MAX         equ     2048
v_pts           rs.w    MAXPTS*2        ; generated polygons
v_xs            rs.w    MAXPTS          ; scan line crossings
rowbuf          rs.b    96              ; one line of a blit, one plane
trnbuf          rs.b    TRN_MAX         ; vr_trnfm in place (small)
