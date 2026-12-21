/* qm_gem.c -- QMac's API (the part the games use, qm.h) on GEM's AES and VDI.
 * One application window with its controls, one menu bar (Desk with the
 * "About" items, and the application's menu), the QMac colours (0 black,
 * 1 red, 2 green, 3 white) and window coordinates. Compiled with the 16 bit int
 * of libgem (mkgem.py): the AES and the VDI are called through its bindings
 * (gem_if, appl_init, vdi_op...) and its arrays. */
#include "qm.h"

/* libgem: the arrays of the AES binding and of the VDI binding (the program owns the latter) */
extern short control[], global[], int_in[], int_out[];
extern long  addr_in[], addr_out[];
extern short contrl[], intin[], ptsin[], intout[], ptsout[];
extern short gem_if(), appl_init(), vdi(), vdi_op();
extern long  gemdos();

#define ain   int_in
#define aout  int_out
#define aadr  addr_in
#define vctl  contrl
#define vin   intin
#define vpts  ptsin
#define vout  intout
#define vptso ptsout

static short vh, apid;

static void aes(int op, int ni, int no, int na, int nao)       /* (the counts are in ctrl_cnts of libgem) */
{
    (void)ni; (void)no; (void)na; (void)nao;
    gem_if(op);
}

static void vcall(int op, int np, int ni, int sub) { vdi_op(vh, op, np, ni, sub); }

static long qg_ticks(void) { return gemdos(0xFF); }              /* QOS: the counter of 50 Hz */

static int str_len(const char *s)
{
    int n = 0;

    while (s[n]) n++;
    return n;
}

static void str_copy(char *d, const char *s, int max)
{
    int i;

    for (i = 0; i < max - 1 && s && s[i]; i++) d[i] = s[i];
    d[i] = 0;
}

static int abs_(int a) { return a < 0 ? -a : a; }
static int imin(int a, int b) { return a < b ? a : b; }
static int imax(int a, int b) { return a > b ? a : b; }

/* ---- objects (the menu tree, the prompt) */
typedef struct {
    short next, head, tail;
    unsigned short type, flags, state;
    long spec;
    short x, y, w, h;
} OBJ;

#define G_BOX 20
#define G_IBOX 25
#define G_BOXTEXT 22
#define G_BOXCHAR 27
#define G_BUTTON 26
#define G_STRING 28
#define G_FTEXT 29
#define G_TITLE 32

/* ---- window and controls */
#define MAXCTL 8
typedef struct {
    short id, kind, x, y, w, h, flags;
    char text[24];
} Ctl;

#define MAXPEND 8
struct QWin {
    short handle, ox, oy, cw, ch, bgc;       /* bgc: GEM colour of the background of an update */
    QRect pend[MAXPEND], upd;
    short npend;
    char title[48];
    Ctl c[MAXCTL];
    short nc;
};

static struct QWin win0;
static QWin *curwin;
static short clx, cly, clw, clh;            /* clip, local to the window */
static short bcx, bcy, bcw, bch;            /* the clip of the update (qm_clip narrows it) */
static short fg = 1, bg = 0;               /* GEM colour indexes */
static const short gemcol[4] = { 1, 2, 3, 0 };
static short drawing, nwin;

#define CELLW 6
#define CELLH 10

/* ---- the VDI: drawing primitives in window coordinates */
/* attributes of the virtual workstation, to call the VDI only when they change */
static short c_wr = -1, c_int = -1, c_sty = -1, c_fcol = -1, c_lcol = -1, c_tcol = -1, c_ltype = -1;
static const u8 *c_pat;

static void v_wr(int m) { if (c_wr != m) { c_wr = (short)m; vin[0] = (short)m; vcall(32, 0, 1, 0); } }
static void v_fint(int i) { if (c_int != i) { c_int = (short)i; vin[0] = (short)i; vcall(23, 0, 1, 0); } }
static void v_fcol(int c) { if (c_fcol != c) { c_fcol = (short)c; vin[0] = (short)c; vcall(25, 0, 1, 0); } }
static void v_lcol(int c) { if (c_lcol != c) { c_lcol = (short)c; vin[0] = (short)c; vcall(17, 0, 1, 0); } }
static void v_tcol(int c) { if (c_tcol != c) { c_tcol = (short)c; vin[0] = (short)c; vcall(22, 0, 1, 0); } }

static void set_fill(int color, int interior, int style)
{
    v_wr(1);                                      /* replace */
    v_fint(interior);
    if (interior == 2 || interior == 3) {
        if (c_sty != style) { c_sty = (short)style; vin[0] = (short)style; vcall(24, 0, 1, 0); }
    }
    v_fcol(color);
}

/* does the rectangle (window coordinates) touch the area being drawn? */
static int vis(int x, int y, int w, int h)
{
    return x < clx + clw && x + w > clx && y < cly + clh && y + h > cly;
}

static void bar(int x, int y, int w, int h)
{
    if (w <= 0 || h <= 0 || !vis(x, y, w, h)) return;
    vpts[0] = (short)(curwin->ox + x); vpts[1] = (short)(curwin->oy + y);
    vpts[2] = (short)(curwin->ox + x + w - 1); vpts[3] = (short)(curwin->oy + y + h - 1);
    vcall(114, 2, 0, 0);                            /* vr_recfl */
}

static void set_clip(int x, int y, int w, int h)
{
    vin[0] = 1;
    vpts[0] = (short)(curwin->ox + x); vpts[1] = (short)(curwin->oy + y);
    vpts[2] = (short)(curwin->ox + x + w - 1); vpts[3] = (short)(curwin->oy + y + h - 1);
    vcall(129, 2, 1, 0);
}

void qm_color(int f, int b)
{
    fg = gemcol[f & 3];
    bg = gemcol[b & 3];
}

void qm_erase(int x, int y, int w, int h)
{
    set_fill(bg, 1, 1);
    bar(x, y, w, h);
}

void qm_fill(int x, int y, int w, int h, const u8 *pat)
{
    int i;

    if (!vis(x, y, w, h)) return;
    if (!pat) {
        set_fill(fg, 1, 1);
    } else {
        if (c_pat != pat) {
            for (i = 0; i < 16; i++) vin[i] = (short)((pat[i & 7] << 8) | pat[i & 7]);
            vcall(112, 0, 16, 0);                   /* vsf_udpat: 16x16 pattern */
            c_pat = pat;
        }
        set_fill(fg, 4, 1);
    }
    bar(x, y, w, h);
}

static void pline(int n)
{
    v_lcol(fg);
    if (c_ltype != 1) { c_ltype = 1; vin[0] = 1; vcall(15, 0, 1, 0); }
    v_wr(1);
    vcall(6, n, 0, 0);
}

void qm_frame(int x, int y, int w, int h)
{
    int ox = curwin->ox, oy = curwin->oy;

    if (w < 2 || h < 2 || !vis(x, y, w, h)) return;
    vpts[0] = (short)(ox + x);         vpts[1] = (short)(oy + y);
    vpts[2] = (short)(ox + x + w - 1); vpts[3] = (short)(oy + y);
    vpts[4] = (short)(ox + x + w - 1); vpts[5] = (short)(oy + y + h - 1);
    vpts[6] = (short)(ox + x);         vpts[7] = (short)(oy + y + h - 1);
    vpts[8] = (short)(ox + x);         vpts[9] = (short)(oy + y);
    pline(5);
}

void qm_line(int x0, int y0, int x1, int y1)
{
    if (!vis(imin(x0, x1), imin(y0, y1), abs_(x1 - x0) + 1, abs_(y1 - y0) + 1)) return;
    vpts[0] = (short)(curwin->ox + x0); vpts[1] = (short)(curwin->oy + y0);
    vpts[2] = (short)(curwin->ox + x1); vpts[3] = (short)(curwin->oy + y1);
    pline(2);
}

void qm_text(int x, int y, const char *s)
{
    short tmp[80];
    int n = 0, i;

    while (s[n] && n < 80) { tmp[n] = (short)(unsigned char)s[n]; n++; }
    if (!n || !vis(x, y, n * CELLW, CELLH)) return;
    v_tcol(fg);
    v_wr(2);                                      /* transparent */
    for (i = 0; i < n; i++) vin[i] = tmp[i];
    vpts[0] = (short)(curwin->ox + x); vpts[1] = (short)(curwin->oy + y);
    vcall(8, 1, n, 0);                              /* v_gtext (top of the cell) */
}

void qm_invert(int x, int y, int w, int h)
{
    v_wr(3);                                      /* XOR */
    v_fint(1);
    v_fcol(1);
    bar(x, y, w, h);
    v_wr(1);
}

/* monochrome bitmap: rows of stride bytes, from byte off; ink f, paper b
 * (-1: transparent) */
void qm_bits(int x, int y, int w, int h, const u8 *rows, int stride, int off, int f, int b)
{
    static short form[32];                        /* up to 32 x 16, word aligned */
    short src[10], dst[10];
    int r, k, wb, ww;
    u8 *p;

    wb = (w + 7) >> 3;
    ww = (w + 15) >> 4;
    if (ww > 2 || h > 16 || !vis(x, y, w, h)) return;
    p = (u8 *)form;
    for (r = 0; r < h; r++)
        for (k = 0; k < ww * 2; k++) p[r * ww * 2 + k] = (k < wb) ? rows[off + r * stride + k] : 0;
    ((long *)src)[0] = (long)form;               /* MFDB: address, w, h, words/row, standard, planes */
    src[2] = (short)(ww * 16); src[3] = (short)h; src[4] = (short)ww; src[5] = 1; src[6] = 1;
    src[7] = src[8] = src[9] = 0;
    ((long *)dst)[0] = 0;                         /* the screen */
    dst[2] = 512; dst[3] = 256; dst[4] = 32; dst[5] = 0; dst[6] = 2;
    dst[7] = dst[8] = dst[9] = 0;
    vin[0] = (short)(b < 0 ? 2 : 1);              /* transparent or replace */
    vin[1] = gemcol[f & 3];
    vin[2] = (short)(b < 0 ? 0 : gemcol[b & 3]);
    vpts[0] = 0; vpts[1] = 0; vpts[2] = (short)(w - 1); vpts[3] = (short)(h - 1);
    vpts[4] = (short)(curwin->ox + x); vpts[5] = (short)(curwin->oy + y);
    vpts[6] = (short)(curwin->ox + x + w - 1); vpts[7] = (short)(curwin->oy + y + h - 1);
    ((long *)&vctl[7])[0] = (long)src;
    ((long *)&vctl[9])[0] = (long)dst;
    vctl[0] = 121; vctl[1] = 4; vctl[2] = 0; vctl[3] = 3; vctl[4] = 0; vctl[5] = 0; vctl[6] = vh;
    vdi();
}

/* monochrome bitmap that is already in memory in the format of the VDI (rows of stride bytes, stride even, the
 * data at an even address): drawn without copying it. ink f over paper b (-1: transparent) */
void qm_mono(int x, int y, int w, int h, const u8 *rows, int stride, int f, int b)
{
    short src[10], dst[10];

    if (!vis(x, y, w, h)) return;
    ((long *)src)[0] = (long)rows;               /* MFDB: address, w, h, words/row, standard, planes */
    src[2] = (short)(stride * 8); src[3] = (short)h; src[4] = (short)(stride / 2); src[5] = 1; src[6] = 1;
    src[7] = src[8] = src[9] = 0;
    ((long *)dst)[0] = 0;                         /* the screen */
    dst[2] = 512; dst[3] = 256; dst[4] = 32; dst[5] = 0; dst[6] = 2;
    dst[7] = dst[8] = dst[9] = 0;
    vin[0] = (short)(b < 0 ? 2 : 1);              /* transparent or replace */
    vin[1] = gemcol[f & 3];
    vin[2] = (short)(b < 0 ? 0 : gemcol[b & 3]);
    vpts[0] = 0; vpts[1] = 0; vpts[2] = (short)(w - 1); vpts[3] = (short)(h - 1);
    vpts[4] = (short)(curwin->ox + x); vpts[5] = (short)(curwin->oy + y);
    vpts[6] = (short)(curwin->ox + x + w - 1); vpts[7] = (short)(curwin->oy + y + h - 1);
    ((long *)&vctl[7])[0] = (long)src;
    ((long *)&vctl[9])[0] = (long)dst;
    vctl[0] = 121; vctl[1] = 4; vctl[2] = 0; vctl[3] = 3; vctl[4] = 0; vctl[5] = 0; vctl[6] = vh;
    vdi();
}

/* ---- redraw requests */
/* the areas to redraw are a short list of rectangles that merge when they
 * touch or overlap (a card moved between two columns redraws those two columns,
 * not the ones between them); each one is a QE_UPDATE */
static int rect_touch(const QRect *a, int x, int y, int w, int h)
{
    return a->x <= x + w && x <= a->x + a->w && a->y <= y + h && y <= a->y + a->h;
}

static void rect_merge(QRect *a, int x, int y, int w, int h)
{
    int x2 = imax(a->x + a->w, x + w), y2 = imax(a->y + a->h, y + h);

    a->x = (short)imin(a->x, x); a->y = (short)imin(a->y, y);
    a->w = (short)(x2 - a->x); a->h = (short)(y2 - a->y);
}

static void add_pending(QWin *w, int x, int y, int cw, int ch)
{
    int i, j, best;
    long grow, bg_;
    QRect *a;

    for (;;) {                                    /* merge with the ones it touches */
        for (i = 0; i < w->npend; i++)
            if (rect_touch(&w->pend[i], x, y, cw, ch)) {
                rect_merge(&w->pend[i], x, y, cw, ch);
                x = w->pend[i].x; y = w->pend[i].y; cw = w->pend[i].w; ch = w->pend[i].h;
                for (j = i; j < w->npend - 1; j++) w->pend[j] = w->pend[j + 1];
                w->npend--;
                break;
            }
        if (i >= w->npend) break;
    }
    if (w->npend >= MAXPEND) {                    /* full: into the one that grows least */
        best = 0; bg_ = 0x7FFFFFFL;
        for (i = 0; i < w->npend; i++) {
            a = &w->pend[i];
            grow = (long)(imax(a->x + a->w, x + cw) - imin(a->x, x)) * (imax(a->y + a->h, y + ch) - imin(a->y, y)) - (long)a->w * a->h;
            if (grow < bg_) { bg_ = grow; best = i; }
        }
        rect_merge(&w->pend[best], x, y, cw, ch);
        return;
    }
    a = &w->pend[w->npend++];
    a->x = (short)x; a->y = (short)y; a->w = (short)cw; a->h = (short)ch;
}

void qm_win_invalidate(QWin *w, int x, int y, int cw, int ch)
{
    if (cw <= 0 || ch <= 0) { x = 0; y = 0; cw = w->cw; ch = w->ch; }
    if (x < 0) { cw += x; x = 0; }
    if (y < 0) { ch += y; y = 0; }
    if (x + cw > w->cw) cw = w->cw - x;
    if (y + ch > w->ch) ch = w->ch - y;
    if (cw <= 0 || ch <= 0) return;
    add_pending(w, x, y, cw, ch);
}

static void ctl_draw(Ctl *c);

static void mouse_hide(int on)                  /* graf_mouse(M_OFF / M_ON): nothing is drawn under the pointer */
{
    ain[0] = (short)(on ? 257 : 256); ain[1] = ain[2] = 0;
    addr_in[0] = 0;
    aes(78, 1, 1, 1, 0);
}

void qm_draw_begin(QWin *w, int update)
{
    curwin = w;
    if (update == 1 && w->upd.w > 0 && w->upd.h > 0) {
        clx = w->upd.x; cly = w->upd.y; clw = w->upd.w; clh = w->upd.h;
    } else {
        clx = 0; cly = 0; clw = w->cw; clh = w->ch;
    }
    bcx = clx; bcy = cly; bcw = clw; bch = clh;
    drawing = (short)update;
    mouse_hide(0);
    set_clip(clx, cly, clw, clh);
    if (update == 1) {                            /* the background of the window (white if the program did not say) */
        set_fill(w->bgc, 1, 1);
        bar(clx, cly, clw, clh);
    }
}

void qm_win_background(QWin *w, int color) { w->bgc = gemcol[color & 3]; }

/* does the rectangle touch what is being redrawn? (to skip drawing what is not seen) */
int qm_visible(int x, int y, int w, int h) { return vis(x, y, w, h); }

/* narrow the clip to a rectangle of the update (a card under another one: only the strip that is seen) */
void qm_clip(int x, int y, int w, int h)
{
    int x2 = imin(bcx + bcw, x + w), y2 = imin(bcy + bch, y + h);

    x = imax(bcx, x); y = imax(bcy, y);
    if (x2 <= x || y2 <= y) { clx = -30000; cly = -30000; clw = clh = 0; return; }
    clx = (short)x; cly = (short)y; clw = (short)(x2 - x); clh = (short)(y2 - y);
    set_clip(clx, cly, clw, clh);
}

void qm_clip_reset(void)
{
    clx = bcx; cly = bcy; clw = bcw; clh = bch;
    set_clip(clx, cly, clw, clh);
}

void qm_draw_end(void)
{
    int i;

    clx = bcx; cly = bcy; clw = bcw; clh = bch;
    if (drawing == 1)
        for (i = 0; i < curwin->nc; i++) {
            Ctl *c = &curwin->c[i];
            if (c->x < clx + clw && c->x + c->w > clx && c->y < cly + clh && c->y + c->h > cly) ctl_draw(c);
        }
    vin[0] = 0;
    vpts[0] = 0; vpts[1] = 0; vpts[2] = 511; vpts[3] = 255;
    vcall(129, 2, 1, 0);                          /* no clip */
    curwin->upd.w = 0; curwin->upd.h = 0;
    mouse_hide(1);
}

/* ---- controls */
static Ctl *ctl_find(QWin *w, int id)
{
    int i;

    for (i = 0; i < w->nc; i++) if (w->c[i].id == id) return &w->c[i];
    return 0;
}

/* The controls are AES objects (one tree on the content of the window): a
 * label is a G_BOXTEXT, a button a G_BUTTON (EXIT), a check box a G_BUTTON
 * (SELECTABLE: selected = checked). The AES draws them (objc_draw), follows the
 * mouse and highlights (form_button). */
typedef struct { long ptext, ptmplt, pvalid; short font, r1, just, color, r2, thick, txtlen, tmplen; } TED;
static OBJ ctree[MAXCTL + 1];
static TED cted[MAXCTL];
static char empty_[2];

static void ctl_state(Ctl *c, int i)
{
    OBJ *o = &ctree[i + 1];

    o->state = (unsigned short)(((c->flags & QC_DISABLED) ? 8 : 0) | ((c->kind == 2 && (c->flags & QC_CHECKED)) ? 1 : 0));
}

static void tree_root(QWin *w)
{
    ctree[0].x = w->ox; ctree[0].y = w->oy; ctree[0].w = w->cw; ctree[0].h = w->ch;
}

static int ctl_add(QWin *w, int kind, int id, int x, int y, int cw, int ch, const char *text, int flags)
{
    Ctl *c;
    OBJ *o;
    TED *t;
    int i;

    if (w->nc >= MAXCTL) return -1;
    i = w->nc++;
    c = &w->c[i];
    c->id = (short)id; c->kind = (short)kind; c->x = (short)x; c->y = (short)y;
    c->w = (short)cw; c->h = (short)ch; c->flags = (short)flags;
    str_copy(c->text, text, 24);
    o = &ctree[i + 1];
    o->head = o->tail = -1; o->next = 0; o->state = 0; o->flags = 0;
    o->x = (short)x; o->y = (short)y; o->w = (short)cw; o->h = (short)ch;
    if (kind == 0) {
        t = &cted[i];
        t->ptext = (long)c->text; t->ptmplt = (long)empty_; t->pvalid = (long)empty_;
        t->font = 3; t->r1 = 0; t->r2 = 0; t->color = 0x1100;
        t->just = (short)((flags & QC_CENTER) ? 2 : (flags & QC_RIGHT) ? 1 : 0);
        t->thick = (short)((flags & QC_BOX) ? 1 : 0);
        t->txtlen = 24; t->tmplen = 1;
        o->type = G_BOXTEXT; o->spec = (long)t;
    } else {
        o->type = G_BUTTON; o->spec = (long)c->text;
        o->flags = (unsigned short)(kind == 1 ? 0x05 : 0x01);       /* SELECTABLE, EXIT */
        if (flags & QC_DEFAULT) o->flags |= 0x02;
        if (flags & QC_CANCEL) o->flags |= 0x40;
    }
    ctl_state(c, i);
    ctree[0].type = G_IBOX; ctree[0].spec = 0; ctree[0].head = 1; ctree[0].tail = (short)(i + 1);
    ctree[0].next = -1; ctree[0].state = 0; ctree[0].flags = 0;
    for (cw = 1; cw <= w->nc; cw++) { ctree[cw].next = (short)(cw + 1); ctree[cw].flags &= ~0x20; }
    ctree[w->nc].next = 0; ctree[w->nc].flags |= 0x20;                /* LASTOB */
    return 0;
}

int qm_label(QWin *w, int id, int x, int y, int cw, int ch, const char *text, int flags)
{ return ctl_add(w, 0, id, x, y, cw, ch, text, flags); }
int qm_button(QWin *w, int id, int x, int y, int cw, int ch, const char *text, int flags)
{ return ctl_add(w, 1, id, x, y, cw, ch, text, flags); }
int qm_checkbox(QWin *w, int id, int x, int y, int cw, int ch, const char *text, int flags)
{ return ctl_add(w, 2, id, x, y, cw ? cw : 18 + str_len(text) * CELLW, ch ? ch : 14, text, flags); }

void qm_ctl_text(QWin *w, int id, const char *text)
{
    Ctl *c = ctl_find(w, id);
    char tmp[24];
    int i;

    if (!c) return;
    str_copy(tmp, text, 24);
    for (i = 0; i < 24 && tmp[i] == c->text[i]; i++) if (!tmp[i]) return;    /* unchanged */
    str_copy(c->text, text, 24);
    qm_win_invalidate(w, c->x, c->y, c->w, c->h);
}

int qm_ctl_flags(QWin *w, int id, int set, int clear)
{
    Ctl *c = ctl_find(w, id);

    if (!c) return -1;
    if (set || clear) {
        c->flags = (short)((c->flags | set) & ~clear);
        ctl_state(c, (int)(c - w->c));
        qm_win_invalidate(w, c->x, c->y, c->w, c->h);
    }
    return c->flags;
}

static void ctl_draw(Ctl *c)
{
    tree_root(curwin);
    ain[0] = (short)(c - curwin->c + 1); ain[1] = 0;
    ain[2] = (short)(curwin->ox + clx); ain[3] = (short)(curwin->oy + cly);
    ain[4] = clw; ain[5] = clh;
    aadr[0] = (long)ctree;
    aes(42, 6, 1, 1, 0);                          /* objc_draw */
}

/* ---- the AES: windows */
static void wind_calc(int code, int kind, int x, int y, int w, int h, short *r)
{
    ain[0] = (short)code; ain[1] = (short)kind;
    ain[2] = (short)x; ain[3] = (short)y; ain[4] = (short)w; ain[5] = (short)h;
    aes(108, 6, 5, 0, 0);
    r[0] = aout[1]; r[1] = aout[2]; r[2] = aout[3]; r[3] = aout[4];
}

static void wind_get4(int handle, int field, short *r)
{
    ain[0] = (short)handle; ain[1] = (short)field;
    aes(104, 2, 5, 0, 0);
    r[0] = aout[1]; r[1] = aout[2]; r[2] = aout[3]; r[3] = aout[4];
}

static void wind_set4(int handle, int field, int a, int b, int c, int d)
{
    ain[0] = (short)handle; ain[1] = (short)field;
    ain[2] = (short)a; ain[3] = (short)b; ain[4] = (short)c; ain[5] = (short)d;
    aes(105, 6, 1, 0, 0);
}

void qm_win_title(QWin *w, const char *title)
{
    str_copy(w->title, title, 48);
    wind_set4(w->handle, 2, (int)((long)w->title >> 16), (int)((long)w->title & 0xFFFF), 0, 0);
}

static void menu_setup(void);

QWin *qm_win_new(const char *title, int x, int y, int w, int h, int flags)
{
    short r[4], work[4];
    int kind = 0x0B;                              /* name, closer, mover */
    QWin *win = &win0;

    if (flags & QW_GROW) kind |= 0x04 | 0x20 | 0x40 | 0x80 | 0x100 | 0x200 | 0x400 | 0x800;
    if (nwin) return 0;
    wind_get4(0, 4, work);                        /* the desktop */
    wind_calc(0, kind, x + 2, y + 14, w - 3, h - 17, r);
    if (r[0] + r[2] > 512) r[0] = (short)(512 - r[2]);
    if (r[1] < work[1]) r[1] = work[1];
    if (r[1] + r[3] > 254) r[1] = (short)(254 - r[3]);
    if (r[0] < 0) r[0] = 0;
    ain[0] = (short)kind;
    ain[1] = r[0]; ain[2] = r[1]; ain[3] = r[2]; ain[4] = r[3];
    aes(100, 5, 1, 0, 0);                         /* wind_create */
    win->handle = aout[0];
    if (win->handle < 0) return 0;
    str_copy(win->title, title, 48);
    wind_set4(win->handle, 2, (int)((long)win->title >> 16), (int)((long)win->title & 0xFFFF), 0, 0);
    ain[0] = win->handle;
    ain[1] = r[0]; ain[2] = r[1]; ain[3] = r[2]; ain[4] = r[3];
    aes(101, 5, 1, 0, 0);                         /* wind_open */
    wind_get4(win->handle, 4, work);
    win->ox = work[0]; win->oy = work[1]; win->cw = work[2]; win->ch = work[3];
    win->nc = 0; win->npend = 0; win->upd.w = 0; win->bgc = 0;
    nwin = 1;
    menu_setup();
    qm_win_invalidate(win, 0, 0, 0, 0);
    return win;
}

/* ---- the menus */
static const char *menu_spec, *help_spec;
static OBJ mtree[96];
static char mstr[64][40];
static short mfirst[5], mtitle[5], nmenus, mbuilt, nmo;   /* 0 = Desk, 1.. = the application's */
static struct { char key; short item; } shortcut[16];
static short nshort;

static void add_menu_items(int *n, const char *spec, int skip_title, short *first, int menu_no)
{
    /* the items of the box that starts at object *n (the box itself is mtree[*n]) */
    int b = *n, nl = 0, maxw = 0, i, k, len, ns;
    const char *p = spec;
    char line[40];
    char sc[8];
    int w2[16], hassc[16];

    if (skip_title) { while (*p && *p != '\n') p++; if (*p) p++; }
    /* pass 1: lengths */
    {
        const char *q = p;
        int l;

        while (*q && nl < 15) {
            l = 0; ns = 0;
            while (q[l] && q[l] != '\n') l++;
            if (l == 0) break;                    /* a blank line ends the menu */
            len = l;
            if (len > 2 && q[len - 2] == '^') ns = 1;
            w2[nl] = len - (ns ? 2 : 0) + (q[0] == '(' ? -1 : 0);
            hassc[nl] = ns;
            maxw = imax(maxw, 2 + w2[nl] + (ns ? 5 : 0) + 1);   /* +1: a blank column on the right */
            nl++;
            q += l; if (*q) q++;
        }
    }
    (void)i; (void)k; (void)sc;
    mtree[b].type = G_BOX; mtree[b].flags = 0; mtree[b].state = 0; mtree[b].spec = 0x00FF1100L;
    mtree[b].y = 0; mtree[b].w = (short)maxw; mtree[b].h = (short)nl;
    mtree[b].head = (short)(b + 1); mtree[b].tail = (short)(b + nl);
    *first = (short)(b + 1);
    {
        const char *q = p;
        int l, j;

        for (j = 0; j < nl; j++) {
            OBJ *o = &mtree[b + 1 + j];
            char *s = mstr[nmo];
            int dis = 0;

            l = 0;
            while (q[l] && q[l] != '\n') l++;
            for (k = 0; k < l && k < 38; k++) line[k] = q[k];
            line[k] = 0;
            if (line[0] == '-' && l == 1) {
                for (k = 0; k < maxw; k++) s[k] = '-';
                s[maxw] = 0; dis = 1;
            } else {
                const char *t = line;
                int tl = l;

                if (t[0] == '(') { t++; tl--; dis = 1; }
                if (hassc[j]) { tl -= 2; }
                s[0] = ' '; s[1] = ' ';
                for (k = 0; k < tl; k++) s[2 + k] = t[k];
                for (k = 2 + tl; k < maxw; k++) s[k] = ' ';
                s[maxw] = 0;
                if (hassc[j]) {
                    s[maxw - 3] = '^'; s[maxw - 2] = line[l - 1];
                    if (nshort < 16) { shortcut[nshort].key = line[l - 1]; shortcut[nshort].item = (short)(menu_no * 100 + j + 1); nshort++; }
                }
            }
            nmo++;
            o->type = G_STRING; o->flags = 0; o->state = (unsigned short)(dis ? 8 : 0);
            o->spec = (long)s;
            o->x = 0; o->y = (short)j; o->w = (short)maxw; o->h = 1;
            o->head = o->tail = -1;
            o->next = (short)(b + 2 + j);
            q += l; if (*q) q++;
        }
        mtree[b + nl].next = (short)b;
    }
    *n = b + 1 + nl;
}

static void menu_setup(void)
{
    int n, nt, i, tx, k, l;
    int screen, boxes[5], titlex[5];
    char *ts;
    const char *p, *specs[4];

    if (mbuilt) return;
    mbuilt = 1;
    nmo = 0; nshort = 0;
    /* the application's menus: blocks of lines (title, items) separated by a blank line */
    nmenus = 0;
    for (p = menu_spec; p && *p && nmenus < 3; ) {
        specs[nmenus++] = p;
        for (;;) {                                /* to the blank line */
            while (*p && *p != '\n') p++;
            if (*p) p++;
            if (*p == '\n' || !*p) break;
        }
        if (*p == '\n') p++;
    }
    nt = 1 + nmenus;
    for (i = 0; i < 96; i++) { mtree[i].next = mtree[i].head = mtree[i].tail = -1; mtree[i].type = 0; mtree[i].flags = 0; mtree[i].state = 0; mtree[i].spec = 0; mtree[i].x = mtree[i].y = mtree[i].w = mtree[i].h = 0; }
    /* 0 root, 1 bar, 2 active, 3.. titles, then the screen and the boxes */
    mtree[0].type = G_IBOX; mtree[0].x = 0; mtree[0].y = 0; mtree[0].w = 80; mtree[0].h = 25;
    mtree[0].head = 1;
    mtree[1].type = G_BOX; mtree[1].spec = 0x00001100L; mtree[1].w = 80; mtree[1].h = 0x0201;
    mtree[1].head = mtree[1].tail = 2;
    mtree[2].type = G_IBOX; mtree[2].x = 2; mtree[2].h = 0x0301; mtree[2].next = 1;
    mtree[2].head = 3; mtree[2].tail = (short)(2 + nt);
    tx = 0;
    for (i = 0; i < nt; i++) {
        OBJ *o = &mtree[3 + i];
        ts = mstr[nmo++];
        ts[0] = ' ';
        if (i == 0) { ts[1] = 'D'; ts[2] = 'e'; ts[3] = 's'; ts[4] = 'k'; ts[5] = ' '; ts[6] = 0; }
        else {
            l = 0;
            p = specs[i - 1];
            ts[1] = 0;
            while (p[l] && p[l] != '\n' && l < 20) { ts[1 + l] = p[l]; l++; }
            ts[1 + l] = ' '; ts[2 + l] = 0;
        }
        o->type = G_TITLE; o->spec = (long)ts; o->x = (short)tx; o->y = 0;
        o->w = (short)str_len(ts); o->h = 0x0301;
        o->next = (short)(4 + i); o->head = o->tail = -1;
        titlex[i] = tx;
        mtitle[i] = (short)(3 + i);
        tx += str_len(ts);
    }
    mtree[2 + nt].next = 2;
    mtree[2].w = (short)tx;
    screen = 3 + nt;
    mtree[screen].type = G_IBOX; mtree[screen].x = 0; mtree[screen].y = 0x0301; mtree[screen].w = 80; mtree[screen].h = 24;
    mtree[screen].next = 0; mtree[1].next = (short)screen;
    mtree[screen].head = (short)(screen + 1);
    n = screen + 1;
    for (k = 0; k < nt; k++) {                    /* a box of items for each title */
        boxes[k] = n;
        mtree[n].x = (short)(titlex[k] + 2);
        if (k == 0) add_menu_items(&n, help_spec ? help_spec : "Acerca de...", 0, &mfirst[0], 99);
        else add_menu_items(&n, specs[k - 1], 1, &mfirst[k], k);
        mtree[boxes[k]].next = (short)(k + 1 < nt ? n : screen);
    }
    mtree[screen].tail = (short)boxes[nt - 1];
    mtree[0].tail = (short)screen;
    mtree[n - 1].flags |= 0x20;                   /* LASTOB */
    nmo = (short)n;
    for (i = 0; i < n; i++) {
        ain[0] = (short)i; aadr[0] = (long)mtree;
        aes(114, 1, 1, 1, 0);                     /* rsrc_obfix */
    }
    ain[0] = 1; aadr[0] = (long)mtree;
    aes(30, 1, 1, 1, 0);                          /* menu_bar: show */
}

void qm_menus(const char *spec) { menu_spec = spec; }
void qm_help(const char *spec) { help_spec = spec; }

void qm_item_set(int menu, int item, int flags)
{
    OBJ *o;

    if (!mbuilt || menu < 1 || menu > nmenus) return;
    o = &mtree[mfirst[menu] + item - 1];
    o->state = (unsigned short)((flags & QI_DISABLED ? 8 : 0) | (flags & QI_CHECKED ? 4 : 0));
}

/* ---- the application */
int qm_connect(int argc, char **argv) { (void)argc; (void)argv; return 0; }

int qm_init(const char *name)
{
    int i;

    (void)name;
    apid = appl_init();
    if (apid < 0) return -1;
    aes(77, 0, 5, 0, 0);                          /* graf_handle */
    vh = aout[0];
    for (i = 0; i < 10; i++) vin[i] = 1;
    vin[10] = 2;
    vcall(100, 0, 11, 0);                           /* v_opnvwk */
    vh = vctl[6];
    vin[0] = 0; vin[1] = 5; vcall(39, 0, 2, 0);     /* vst_alignment: left, top */
    vin[0] = 0; vcall(104, 0, 1, 0);                /* vsf_perimeter off */
    vin[0] = 9; vcall(107, 0, 1, 0);                /* vst_point 9: the 6x10 font */
    vin[0] = 0; aes(78, 1, 1, 0, 0);              /* graf_mouse: arrow */
    ain[0] = 0;
    return 0;
}

void qm_quit(void)
{
    if (nwin) {
        ain[0] = win0.handle; aes(102, 1, 1, 0, 0);   /* wind_close */
        ain[0] = win0.handle; aes(103, 1, 1, 0, 0);   /* wind_delete */
    }
    if (mbuilt) { ain[0] = 0; aadr[0] = (long)mtree; aes(30, 1, 1, 1, 0); }
    vcall(101, 0, 0, 0);                            /* v_clsvwk */
    aes(19, 0, 1, 0, 0);                          /* appl_exit */
}

long qm_ticks(void) { return qg_ticks(); }

/* ---- events */
static void make_menu_event(QEvent *e, int title, int item)
{
    int k;

    e->type = QE_MENU;
    k = title - 3;                                /* the title's number: 0 = Desk */
    if (k <= 0) { e->menu = QM_MENU_HELP; e->item = (short)(item - mfirst[0] + 1); }
    else { e->menu = (short)k; e->item = (short)(item - mfirst[k] + 1); }
    ain[0] = (short)title; ain[1] = 1; aadr[0] = (long)mtree;
    aes(33, 2, 1, 1, 0);                          /* menu_tnormal */
}

/* set the state of a control and redraw it (objc_change) */
static void ctl_change(int idx, int state)
{
    Ctl *c = &win0.c[idx - 1];

    tree_root(&win0);
    ain[0] = (short)idx; ain[1] = 0;
    ain[2] = (short)(win0.ox + c->x - 2); ain[3] = (short)(win0.oy + c->y - 2);
    ain[4] = (short)(c->w + 4); ain[5] = (short)(c->h + 4);
    ain[6] = (short)state; ain[7] = 1;
    aadr[0] = (long)ctree;
    aes(47, 8, 1, 1, 0);                          /* objc_change */
}

static int ctl_click(QEvent *e, int mx, int my)
{
    int idx, inside, was, mxa, mya;
    QWin *w = &win0;
    Ctl *c;

    tree_root(w);
    ain[0] = 0; ain[1] = 8; ain[2] = (short)(w->ox + mx); ain[3] = (short)(w->oy + my);
    aadr[0] = (long)ctree;
    aes(43, 4, 1, 1, 0);                          /* objc_find */
    idx = aout[0];
    if (idx < 1 || idx > w->nc) return 0;
    c = &w->c[idx - 1];
    if (c->kind == 0 || (c->flags & QC_DISABLED)) return 0;
    was = ctree[idx].state & 1;                   /* highlight while the button is down */
    ctl_change(idx, ctree[idx].state ^ 1);
    inside = 1;
    for (;;) {
        aes(79, 0, 5, 0, 0);                      /* graf_mkstate */
        mxa = aout[1]; mya = aout[2];
        if (!(aout[3] & 1)) break;
        mx = mxa - w->ox; my = mya - w->oy;
        if (mx >= c->x && my >= c->y && mx < c->x + c->w && my < c->y + c->h) {
            if (!inside) { inside = 1; ctl_change(idx, ctree[idx].state ^ 1); }
        } else if (inside) { inside = 0; ctl_change(idx, ctree[idx].state ^ 1); }
    }
    if (!inside) return 0;                        /* released outside: nothing */
    e->type = QE_CONTROL; e->item = c->id; e->win = w;
    if (c->kind == 2) {                           /* check box: it stays toggled */
        if (ctree[idx].state & 1) c->flags |= QC_CHECKED; else c->flags &= ~QC_CHECKED;
        e->key = (c->flags & QC_CHECKED) ? 1 : 0;
    } else {
        e->key = 1;
        ctl_change(idx, (ctree[idx].state & ~1) | was);
    }
    return 1;
}

static void wait_release(void)
{
    do { aes(79, 0, 5, 0, 0); } while (aout[3] & 1);
}

/* the mouse button is polled (graf_mkstate) every 20 ms between the other events:
 * a press that comes while the program is drawing is not lost (evnt_button only
 * sees the presses that happen while it waits) */
static short btn_prev;

int qm_event(QEvent *e, int wait_ticks)
{
    short msg[8];
    long start;
    int ev, i, ascii, scan, mx, my, kst;
    QWin *w = &win0;

    e->type = QE_NONE; e->x = e->y = e->key = e->mods = e->menu = e->item = 0; e->win = w;
    if (w->npend) {                               /* the first area to redraw */
        e->type = QE_UPDATE; e->rect = w->pend[0]; w->upd = w->pend[0];
        for (i = 0; i < w->npend - 1; i++) w->pend[i] = w->pend[i + 1];
        w->npend--;
        return 1;
    }
    start = qg_ticks();
    for (;;) {
        ain[0] = 0x01 | 0x10 | 0x20;              /* keyboard, messages, timer */
        ain[1] = ain[2] = ain[3] = 0;
        for (i = 4; i < 14; i++) ain[i] = 0;
        ain[14] = 20; ain[15] = 0;
        aadr[0] = (long)msg;
        aes(25, 16, 7, 1, 0);                     /* evnt_multi */
        ev = aout[0];
        kst = aout[4];
        if (ev & 0x10) {                          /* message */
            switch (msg[0]) {
            case 10: make_menu_event(e, msg[3], msg[4]); return 1;
            case 20: {                            /* WM_REDRAW: the parts of the window in view */
                short rr[4];
                int rx, ry, rx2, ry2;

                wind_get4(w->handle, 11, rr);     /* WF_FIRSTXYWH */
                while (rr[2] > 0 && rr[3] > 0) {
                    rx = imax(rr[0], msg[4]); ry = imax(rr[1], msg[5]);
                    rx2 = imin(rr[0] + rr[2], msg[4] + msg[6]); ry2 = imin(rr[1] + rr[3], msg[5] + msg[7]);
                    if (rx2 > rx && ry2 > ry) qm_win_invalidate(w, rx - w->ox, ry - w->oy, rx2 - rx, ry2 - ry);
                    wind_get4(w->handle, 12, rr); /* WF_NEXTXYWH */
                }
                break;
            }
            case 21: wind_set4(w->handle, 10, 0, 0, 0, 0); break;
            case 22: e->type = QE_CLOSE; return 1;
            case 23: {                            /* WM_FULLED: full size / back */
                short full[4], cur[4], prev[4], r[4];

                wind_get4(w->handle, 7, full);
                wind_get4(w->handle, 5, cur);
                if (cur[0] == full[0] && cur[1] == full[1] && cur[2] == full[2] && cur[3] == full[3]) {
                    wind_get4(w->handle, 6, prev);
                    wind_set4(w->handle, 5, prev[0], prev[1], prev[2], prev[3]);
                } else wind_set4(w->handle, 5, full[0], full[1], full[2], full[3]);
                wind_get4(w->handle, 4, r);
                w->ox = r[0]; w->oy = r[1]; w->cw = r[2]; w->ch = r[3];
                qm_win_invalidate(w, 0, 0, 0, 0);
                e->type = QE_RESIZE; e->rect.w = r[2]; e->rect.h = r[3];
                return 1;
            }
            case 27: {                            /* WM_SIZED */
                short r[4];

                wind_set4(w->handle, 5, msg[4], msg[5], imax(msg[6], 130), imax(msg[7], 70));
                wind_get4(w->handle, 4, r);
                w->ox = r[0]; w->oy = r[1]; w->cw = r[2]; w->ch = r[3];
                qm_win_invalidate(w, 0, 0, 0, 0);
                e->type = QE_RESIZE; e->rect.w = r[2]; e->rect.h = r[3];
                return 1;
            }
            case 24:                              /* WM_ARROWED */
                e->type = QE_SCROLL; e->item = (short)(msg[4] >= 4 ? 1 : 0); e->key = msg[4];
                return 1;
            case 25: case 26:                     /* WM_VSLID, WM_HSLID */
                e->type = QE_SCROLL; e->item = (short)(msg[0] == 26); e->key = -1; e->x = msg[4];
                return 1;
            case 28: {                            /* WM_MOVED */
                short r[4];
                wind_set4(w->handle, 5, msg[4], msg[5], msg[6], msg[7]);
                wind_get4(w->handle, 4, r);
                w->ox = r[0]; w->oy = r[1];
                qm_win_invalidate(w, 0, 0, 0, 0);
                break;
            }
            default: break;
            }
        }
        if (ev & 0x01) {                          /* key */
            ascii = aout[5] & 0xFF; scan = (aout[5] >> 8) & 0xFF;
            if (ascii >= 1 && ascii <= 26) {      /* ^letter: a menu shortcut */
                for (i = 0; i < nshort; i++)
                    if (shortcut[i].key == 'A' + ascii - 1) {
                        e->type = QE_MENU; e->menu = (short)(shortcut[i].item / 100); e->item = (short)(shortcut[i].item % 100);
                        return 1;
                    }
            }
            if (ascii == 13 || ascii == 27) {     /* Return / Esc: default / cancel button */
                for (i = 0; i < w->nc; i++)
                    if (w->c[i].kind == 1 && !(w->c[i].flags & QC_DISABLED) &&
                        (w->c[i].flags & (ascii == 13 ? QC_DEFAULT : QC_CANCEL))) {
                        e->type = QE_CONTROL; e->item = w->c[i].id; e->key = 1;
                        return 1;
                    }
            }
            e->type = QE_KEY;
            e->key = (short)(scan == 0x48 ? QM_K_UP : scan == 0x50 ? QM_K_DOWN : ascii);
            e->item = (short)scan;
            e->mods = (short)(((kst & 3) ? 1 : 0) | ((kst & 4) ? 2 : 0) | ((kst & 8) ? 4 : 0));
            return 1;
        }
        if (w->npend) return 0;                   /* redraw first: the caller loops */
        aes(79, 0, 5, 0, 0);                      /* graf_mkstate: a new press? */
        if ((aout[3] & 1) && !btn_prev) {
            btn_prev = 1;
            mx = aout[1] - w->ox; my = aout[2] - w->oy;
            if (mx >= 0 && my >= 0 && mx < w->cw && my < w->ch) {
                if (ctl_click(e, mx, my)) { btn_prev = 0; return 1; }
                e->type = QE_MOUSEDOWN; e->x = (short)mx; e->y = (short)my;
                e->mods = (aout[4] & 3) ? QM_MOD_SHIFT : 0;
                return 1;
            }
        } else if (!(aout[3] & 1)) btn_prev = 0;
        if (wait_ticks >= 0 && qg_ticks() - start >= (long)wait_ticks) return 0;
    }
}

/* ---- dialogs */
static int alert(int icon, const char *msg, const char *buttons)
{
    static char buf[300];
    int n = 0, col = 0, lines = 0, i;
    const char *p = msg;

    buf[n++] = '['; buf[n++] = (char)('0' + icon); buf[n++] = ']'; buf[n++] = '[';
    while (*p && lines < 5 && n < 250) {
        if (*p == '\n') { buf[n++] = '|'; col = 0; lines++; p++; continue; }
        if (col >= 30) {                          /* wrap at the last space */
            i = n;
            while (i > 4 && buf[i - 1] != ' ' && buf[i - 1] != '|') i--;
            if (i > 4 && buf[i - 1] == ' ') { buf[i - 1] = '|'; col = n - i; }
            else { buf[n++] = '|'; col = 0; }
            lines++;
            if (lines >= 5) break;
        }
        if (*p == '[' || *p == ']' || *p == '|') buf[n++] = ' ';
        else buf[n++] = *p;
        col++; p++;
    }
    buf[n++] = ']'; buf[n++] = '[';
    while (*buttons) buf[n++] = *buttons++;
    buf[n++] = ']'; buf[n] = 0;
    ain[0] = 1; aadr[0] = (long)buf;
    aes(52, 1, 1, 1, 0);                          /* form_alert */
    return aout[0];
}

void qm_info(const char *msg) { alert(1, msg, "OK"); }
void qm_about(const char *text) { alert(1, text, "OK"); }
int qm_yesno(const char *msg) { return alert(2, msg, "Si|No") == 1; }

/* a one line text field (form_do) */
int qm_prompt(const char *msg, char *buf, int max)
{
    static OBJ t[5];
    static char ed[32], tmpl[32], valid[32], bt1[8], bt2[10], text[64];
    static struct { long ptext, ptmplt, pvalid; short font, r1, just, color, r2, thick, txtlen, tmplen; } ti;
    int i, ex, n;
    short r[4];

    str_copy(text, msg, 64);
    n = imin(max - 1, 28);
    for (i = 0; i < n; i++) { tmpl[i] = '_'; valid[i] = 'X'; }
    tmpl[n] = 0; valid[n] = 0; ed[0] = 0;
    str_copy(bt1, "OK", 8); str_copy(bt2, "Cancelar", 10);
    ti.ptext = (long)ed; ti.ptmplt = (long)tmpl; ti.pvalid = (long)valid;
    ti.font = 3; ti.r1 = 0; ti.just = 0; ti.color = 0x1180; ti.r2 = 0; ti.thick = 0;
    ti.txtlen = (short)(n + 1); ti.tmplen = (short)(n + 1);
    for (i = 0; i < 5; i++) { t[i].next = (short)(i + 1); t[i].head = t[i].tail = -1; t[i].flags = 0; t[i].state = 0; }
    t[0].type = G_BOX; t[0].spec = 0x00021100L; t[0].x = 0; t[0].y = 0; t[0].w = 260; t[0].h = 72;
    t[0].head = 1; t[0].tail = 4;
    t[1].type = G_STRING; t[1].spec = (long)text; t[1].x = 10; t[1].y = 8; t[1].w = 240; t[1].h = 10;
    t[2].type = G_FTEXT; t[2].spec = (long)&ti; t[2].x = 10; t[2].y = 26; t[2].w = (short)(n * 6 + 4); t[2].h = 12; t[2].flags = 8;   /* EDITABLE */
    t[3].type = G_BUTTON; t[3].spec = (long)bt1; t[3].x = 30; t[3].y = 50; t[3].w = 70; t[3].h = 14; t[3].flags = 7;
    t[4].type = G_BUTTON; t[4].spec = (long)bt2; t[4].x = 130; t[4].y = 50; t[4].w = 80; t[4].h = 14; t[4].flags = 0x25; t[4].next = 0;
    aadr[0] = (long)t;
    aes(54, 0, 5, 1, 0);                          /* form_center */
    r[0] = aout[1]; r[1] = aout[2]; r[2] = aout[3]; r[3] = aout[4];
    ain[0] = 0; ain[1] = ain[2] = ain[3] = ain[4] = 0;
    ain[5] = (short)(r[0] - 3); ain[6] = (short)(r[1] - 3); ain[7] = (short)(r[2] + 6); ain[8] = (short)(r[3] + 6);
    aes(51, 9, 1, 0, 0);                          /* form_dial: start */
    ain[0] = 0; ain[1] = 8; ain[2] = r[0]; ain[3] = r[1]; ain[4] = r[2]; ain[5] = r[3];
    aadr[0] = (long)t;
    aes(42, 6, 1, 1, 0);                          /* objc_draw */
    ain[0] = 2; aadr[0] = (long)t;
    aes(50, 1, 1, 1, 0);                          /* form_do */
    ex = aout[0] & 0x7FFF;
    ain[0] = 3; ain[1] = ain[2] = ain[3] = ain[4] = 0;
    ain[5] = (short)(r[0] - 3); ain[6] = (short)(r[1] - 3); ain[7] = (short)(r[2] + 6); ain[8] = (short)(r[3] + 6);
    aes(51, 9, 1, 0, 0);                          /* form_dial: finish */
    if (ex == 3) { str_copy(buf, ed, max); return 1; }
    return 0;
}

/* ---- GEM additions */
int qm_alert(const char *msg, const char *buttons) { return alert(2, msg, buttons); }

/* The AES file selector (fsel_input): path = folder + mask (updated), name = the
 * chosen file. It needs the AES to be able to Malloc for the program (see start in
 * rtl.s of libgem: the program gives back the memory it does not use). */
int qm_fsel(char *path, char *name, const char *title, int save)
{
    (void)title; (void)save;
    aadr[0] = (long)path; aadr[1] = (long)name;
    aes(90, 0, 2, 2, 0);                          /* fsel_input */
    return aout[1] != 0 && name[0] != 0;
}

void qm_scroll(int vertical, int pos, int size)
{
    wind_set4(win0.handle, vertical ? 9 : 8, pos, 0, 0, 0);        /* WF_VSLIDE / WF_HSLIDE */
    wind_set4(win0.handle, vertical ? 16 : 15, size, 0, 0, 0);     /* WF_VSLSIZE / WF_HSLSIZE */
}

int qm_mouse(int *x, int *y)
{
    aes(79, 0, 5, 0, 0);                          /* graf_mkstate */
    *x = aout[1] - win0.ox; *y = aout[2] - win0.oy;
    return aout[3] & 1;
}

void qm_win_size(QWin *w, int *cw, int *ch) { *cw = w->cw; *ch = w->ch; }

/* the clipboard folder: where scrp_read says, else the root of the current drive */
int qm_scrap(char *dir)
{
    aadr[0] = (long)dir;
    aes(80, 0, 1, 1, 0);                          /* scrp_read */
    if (!dir[0]) {
        dir[0] = (char)('A' + qg_dgetdrv()); dir[1] = ':'; dir[2] = '\\'; dir[3] = 0;
        aadr[0] = (long)dir;
        aes(81, 0, 1, 1, 0);                      /* scrp_write */
    }
    return 1;
}
