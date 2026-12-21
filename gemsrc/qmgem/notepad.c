/* notepad.c -- the Notepad of GEM: a text editor in a window with the AES
 * scroll bars, a sizer and a full box, menus (File, Edit), the file selector,
 * alerts, the clipboard (the scrap folder) and a text file given on the
 * command line (the Desktop passes the document when a .TXT is opened).
 * Made after QMac's Notepad (qedit.c of QL_Mac) on qm_gem.c. Text in a gap
 * buffer; the 6x10 system font; 60 KB at most. C68 with the 16 bit int of libgem: the
 * positions in the text (up to 60000) are longs (pos_t). */
#include "qm.h"
#include QM_TEXTS(notepad)

#define TXTMAX 60000L
typedef long pos_t;                      /* a position in the text */
#define MAXL   4000
#define LH     10
#define CW     6

static char *tb;                         /* the gap buffer: text, gap, text */
static pos_t gs, ge, len;                /* gap start, gap end; text length */
static pos_t *ls;                        /* start of each line */
static int  nl, maxw;               /* start of each line; lines; widest line (columns) */
static pos_t cur, anc;                   /* cursor and anchor of the selection */
static int  topl, leftc, cols, rows, wantcol = -1;
static int  modified, crlf = 1, caret_on = 1;
static char path[128], fname[40], mask[128];
static QWin *win;
static char find_buf[30];
static pos_t find_pos;

static const char about_items[] = S_NP_ABOUT_ITEM;
static const char menus[] = S_NP_MENUS;

/* ---- the buffer */
static int at(pos_t p) { return (unsigned char)(p < gs ? tb[p] : tb[p + (ge - gs)]); }

static void gap_to(pos_t p)
{
    pos_t n;

    if (p < gs) {
        n = gs - p;
        while (n--) tb[--ge] = tb[--gs];
    } else if (p > gs) {
        n = p - gs;
        while (n--) tb[gs++] = tb[ge++];
    }
}

static pos_t line_end(int i) { return (i + 1 < nl) ? ls[i + 1] - 1 : len; }

static void scan(void)
{
    pos_t p;
    int col = 0, c;

    nl = 1; ls[0] = 0; maxw = 0;
    for (p = 0; p < len && nl < MAXL; p++) {
        c = at(p);
        if (c == '\n') { ls[nl++] = p + 1; if (col > maxw) maxw = col; col = 0; }
        else if (c == '\t') col = (col | 7) + 1;
        else col++;
    }
    if (col > maxw) maxw = col;
}

static int line_of(pos_t pos)
{
    int a = 0, b = nl - 1, m;

    while (a < b) {
        m = (a + b + 1) / 2;
        if (ls[m] <= pos) a = m; else b = m - 1;
    }
    return a;
}

static int col_of(int line, pos_t pos)           /* display column of position pos in the line */
{
    pos_t p;
    int col = 0, c;

    for (p = ls[line]; p < pos && p < len; p++) {
        c = at(p);
        col = (c == '\t') ? (col | 7) + 1 : col + 1;
    }
    return col;
}

static pos_t pos_at(int line, int col)           /* the position in the line nearest to a display column */
{
    pos_t p = ls[line], e = line_end(line);
    int c, k = 0, nx;

    while (p < e) {
        c = at(p);
        nx = (c == '\t') ? (k | 7) + 1 : k + 1;
        if (col < (k + nx + 1) / 2) break;       /* in the first half of the character */
        k = nx; p++;
    }
    return p;
}

/* ---- redrawing */
static void inv_lines(int a, int b)              /* lines a..b */
{
    int t;

    if (a > b) { t = a; a = b; b = t; }
    a -= topl; b -= topl;
    if (b < 0 || a >= rows + 1) return;
    if (a < 0) a = 0;
    if (b > rows) b = rows;
    {
        int cw, ch;
        qm_win_size(win, &cw, &ch);
        qm_win_invalidate(win, 0, a * LH, cw, (b - a + 1) * LH);
    }
}

static void inv_all(void) { qm_win_invalidate(win, 0, 0, 0, 0); }

static void sliders(void)
{
    int pos, size;

    static int lv[4] = { -1, -1, -1, -1 };         /* the last values: the AES redraws the bar for each one */

    size = nl <= rows ? 1000 : (int)((long)rows * 1000 / nl);
    pos = nl <= rows ? 1 : (int)(1 + (long)topl * 999 / (nl - rows));
    if (pos != lv[0] || size != lv[1]) { lv[0] = pos; lv[1] = size; qm_scroll(1, pos, size); }
    size = maxw <= cols ? 1000 : (int)((long)cols * 1000 / maxw);
    pos = maxw <= cols ? 1 : (int)(1 + (long)leftc * 999 / (maxw - cols));
    if (pos != lv[2] || size != lv[3]) { lv[2] = pos; lv[3] = size; qm_scroll(0, pos, size); }
}

static void set_title(void)
{
    static char last[60];                        /* the AES redraws the title bar each time */
    char t[60];
    int i;

    sprintf(t, " %s%s ", fname[0] ? fname : S_NP_UNTITLED, modified ? " *" : "");
    for (i = 0; t[i] && t[i] == last[i]; i++) ;
    if (!t[i] && !last[i]) return;
    for (i = 0; i < 59 && t[i]; i++) last[i] = t[i];
    last[i] = 0;
    qm_win_title(win, t);
}

static void geometry(void)
{
    int cw, ch;

    qm_win_size(win, &cw, &ch);
    rows = ch / LH; cols = cw / CW;
    if (rows < 1) rows = 1;
    if (cols < 1) cols = 1;
}

static void clamp_view(void)
{
    if (topl > nl - rows) topl = nl - rows;
    if (topl < 0) topl = 0;
    if (leftc > maxw - cols + 1) leftc = maxw - cols + 1;
    if (leftc < 0) leftc = 0;
}

static void reveal(void)                         /* scroll so that the cursor can be seen */
{
    int l = line_of(cur), c = col_of(l, cur), oldt = topl, oldl = leftc;

    if (l < topl) topl = l;
    if (l >= topl + rows) topl = l - rows + 1;
    if (c < leftc) leftc = c;
    if (c >= leftc + cols - 1) leftc = c - cols + 2;
    clamp_view();
    if (topl != oldt || leftc != oldl) { inv_all(); sliders(); }
}

static void draw_line(int i, int y)
{
    char s[100];
    pos_t p = ls[i], e = line_end(i), a, b, sa, sb;
    long x1, x2;
    int col = 0, n = 0, c, nx;

    while (p < e && col < leftc + cols) {
        c = at(p++);
        if (c == '\t') {
            nx = (col | 7) + 1;
            while (col < nx) { if (col >= leftc && n < 98) s[n++] = ' '; col++; }
        } else {
            if (col >= leftc && n < 98) s[n++] = (char)((c >= 32 && c < 127) ? c : '?');
            col++;
        }
    }
    s[n] = 0;
    qm_color(QM_BLACK, QM_WHITE);
    if (n) qm_text(0, y, s);
    sa = cur < anc ? cur : anc; sb = cur < anc ? anc : cur;
    if (sa != sb && sb > ls[i] && sa <= e) {     /* the selection on this line */
        a = sa > ls[i] ? sa : ls[i];
        b = sb < e ? sb : e;
        x1 = (long)(col_of(i, a) - leftc) * CW;
        x2 = (long)(col_of(i, b) - leftc) * CW + (sb > e ? CW : 0);
        if (x1 < 0) x1 = 0;
        if (x2 > 600) x2 = 600;
        if (x2 > x1) qm_invert((int)x1, y, (int)(x2 - x1), LH);
    }
}

static void caret_xor(void)
{
    int l, y;
    long x;

    if (cur != anc) return;
    l = line_of(cur);
    if (l < topl || l >= topl + rows) return;
    x = (long)(col_of(l, cur) - leftc) * CW; y = (l - topl) * LH;
    if (x < 0 || x > 600) return;
    qm_invert((int)x, y, 2, LH);
}

static void draw(void)
{
    int r, i;

    qm_draw_begin(win, 1);
    for (r = 0; r <= rows; r++) {
        i = topl + r;
        if (i < nl) draw_line(i, r * LH);
    }
    if (caret_on) caret_xor();
    qm_draw_end();
}

static void blink(void)                          /* the caret blinks */
{
    qm_draw_begin(win, 2);
    qm_invert(0, 0, 0, 0);
    caret_xor();
    qm_draw_end();
    caret_on = !caret_on;
}

/* ---- editing */
static void after_text_change(void)
{
    scan();
    clamp_view();
    set_title();
    sliders();
}

static void del_range(pos_t a, pos_t b)
{
    int one, l;

    if (a > b) { pos_t t = a; a = b; b = t; }
    if (a == b) return;
    one = line_of(a) == line_of(b);                  /* nothing is joined: only that line changes */
    l = line_of(a);
    gap_to(a);
    ge += b - a;
    len -= b - a;
    cur = anc = a;
    modified = 1;
    after_text_change();
    wantcol = -1;
    if (one) inv_lines(l, l); else inv_all();
}

static int ins_text(const char *s, int n)
{
    int i, l, nl0, plain = 1;

    if (cur != anc) del_range(cur, anc);
    if (len + n >= TXTMAX - 1) { qm_info(S_NP_FULL); return 0; }
    for (i = 0; i < n; i++) if (s[i] == '\n') plain = 0;
    l = line_of(cur); nl0 = nl;
    gap_to(cur);
    for (i = 0; i < n; i++) tb[gs++] = s[i];
    len += n;
    cur += n; anc = cur;
    modified = 1;
    after_text_change();
    wantcol = -1;
    if (plain && nl == nl0) inv_lines(l, l); else inv_all();      /* a line of text: only that line */
    return 1;
}

static void sel_all(void) { anc = 0; cur = len; wantcol = -1; inv_all(); }

static void move_to(pos_t pos, int extend, int keep)
{
    int l0 = line_of(cur), l1;

    if (pos < 0) pos = 0;
    if (pos > len) pos = len;
    cur = pos;
    if (!extend) anc = pos;
    if (!keep) wantcol = -1;
    l1 = line_of(cur);
    inv_lines(l0, l1);
    if (extend || cur != anc) inv_all();
    reveal();
    inv_lines(l1, l1);
}

static void vmove(int d, int extend)
{
    int l = line_of(cur), nlx = l + d;

    if (nlx < 0) { move_to(0, extend, 0); return; }
    if (nlx >= nl) { move_to(len, extend, 0); return; }
    if (wantcol < 0) wantcol = col_of(l, cur);
    move_to(pos_at(nlx, wantcol), extend, 1);
}

/* ---- the clipboard (SCRAP.TXT in the scrap folder) */
static int scrap_path(char *p)
{
    qm_scrap(p);
    sprintf(p + str_len_(p), "SCRAP.TXT");
    return 1;
}

static void do_copy(void)
{
    char p[140], chunk[256];
    long h;
    pos_t a = cur < anc ? cur : anc, b = cur < anc ? anc : cur;
    int n, i;

    if (a == b) return;
    scrap_path(p);
    h = qg_fcreate(p, 0);
    if (h < 0) { qm_info(S_NP_CLIP_ERR); return; }
    while (a < b) {
        n = 0;
        while (a < b && n < 250) { chunk[n++] = (char)at(a++); }
        qg_fwrite((int)h, n, chunk);
    }
    (void)i;
    qg_fclose((int)h);
}

static void do_paste(void)
{
    char p[140], chunk[256];
    long h, n;
    pos_t pos;

    scrap_path(p);
    h = qg_fopen(p, 0);
    if (h < 0) return;
    pos = cur;
    if (cur != anc) del_range(cur, anc);
    gap_to(cur);
    while ((n = qg_fread((int)h, 250, chunk)) > 0) {
        int i;
        for (i = 0; i < n; i++) {
            if (chunk[i] == '\r') continue;
            if (len >= TXTMAX - 2) break;
            tb[gs++] = chunk[i]; len++; cur++;
        }
    }
    anc = cur;
    qg_fclose((int)h);
    modified = 1;
    after_text_change();
    inv_all();
    reveal();
    (void)pos;
}

/* ---- files */
static void new_doc(void)
{
    gs = 0; ge = TXTMAX; len = 0; cur = anc = 0; topl = leftc = 0; crlf = 1;
    path[0] = 0; fname[0] = 0; modified = 0; wantcol = -1;
    after_text_change();
    inv_all();
}

static void set_name(const char *p)
{
    int i, k = 0;

    for (i = 0; p[i] && i < 127; i++) { path[i] = p[i]; if (p[i] == '\\' || p[i] == ':') k = i + 1; }
    path[i] = 0;
    for (i = 0; path[k + i] && i < 38; i++) fname[i] = path[k + i];
    fname[i] = 0;
}

static int load_file(const char *p)
{
    long h, size, n, i, c;
    int any = 0;
    char *buf;

    h = qg_fopen(p, 0);
    if (h < 0) { qm_info(S_NP_CANT_OPEN); return 0; }
    size = qg_fseek(0L, (int)h, 2);
    qg_fseek(0L, (int)h, 0);
    if (size >= TXTMAX - 2) {
        char m[100];
        sprintf(m, S_NP_TOO_BIG, (int)(TXTMAX / 1000));
        qg_fclose((int)h);
        qm_info(m);
        return 0;
    }
    buf = tb;                                    /* read into the start of the buffer */
    n = qg_fread((int)h, size, buf);
    qg_fclose((int)h);
    if (n < 0) n = 0;
    for (i = 0, c = 0; i < n; i++) {             /* CRLF -> LF */
        if (buf[i] == '\r' && i + 1 < n && buf[i + 1] == '\n') { any = 1; continue; }
        buf[c++] = buf[i];
    }
    n = c;
    gs = n; ge = TXTMAX; len = n; cur = anc = 0; topl = leftc = 0;
    crlf = any || n == 0;
    set_name(p);
    modified = 0; wantcol = -1;
    after_text_change();
    inv_all();
    return 1;
}

static int save_file(const char *p)
{
    long h;
    char chunk[400];
    pos_t a = 0;
    int n, c;

    h = qg_fcreate(p, 0);
    if (h < 0) { qm_info(S_NP_CANT_SAVE); return 0; }
    while (a < len) {
        n = 0;
        while (a < len && n < 396) {
            c = at(a++);
            if (c == '\n' && crlf) chunk[n++] = '\r';
            chunk[n++] = (char)c;
        }
        if (qg_fwrite((int)h, n, chunk) != n) { qg_fclose((int)h); qm_info(S_NP_CANT_SAVE); return 0; }
    }
    qg_fclose((int)h);
    set_name(p);
    modified = 0;
    set_title();
    return 1;
}

static int choose(char *out, int save)           /* file selector -> the full path */
{
    char name[32];
    int i, k = 0;

    if (!mask[0]) {
        mask[0] = (char)('A' + qg_dgetdrv()); mask[1] = ':'; mask[2] = '\\'; mask[3] = '*'; mask[4] = '.';
        mask[5] = 'T'; mask[6] = 'X'; mask[7] = 'T'; mask[8] = 0;
    }
    name[0] = 0;
    if (!qm_fsel(mask, name, 0, save) || !name[0]) return 0;
    for (i = 0; mask[i]; i++) if (mask[i] == '\\' || mask[i] == ':') k = i + 1;
    for (i = 0; i < k; i++) out[i] = mask[i];
    for (i = 0; name[i] && k + i < 126; i++) out[k + i] = name[i];
    out[k + i] = 0;
    return 1;
}

static int save_as(void)
{
    char p[130];

    if (!choose(p, 1)) return 0;
    return save_file(p);
}

static int save(void) { return path[0] ? save_file(path) : save_as(); }

static int ask_save(void)                        /* 1 = go on, 0 = cancel */
{
    char m[100];
    int r;

    if (!modified) return 1;
    sprintf(m, S_NP_SAVE_CHANGES, fname[0] ? fname : S_NP_UNTITLED);
    r = qm_alert(m, S_NP_SAVE_BUTTONS);
    if (r == 1) return save();
    return r == 2;
}

/* ---- find */
static int find_from(pos_t from)
{
    int n = str_len_(find_buf), i;
    pos_t p;

    if (!n) return 0;
    for (p = from; p + n <= len; p++) {
        for (i = 0; i < n && at(p + i) == (unsigned char)find_buf[i]; i++) ;
        if (i == n) { anc = p; cur = p + n; find_pos = cur; reveal(); inv_all(); return 1; }
    }
    return 0;
}

static void find_dialog(void)
{
    char b[30];

    b[0] = 0;
    if (!qm_prompt(S_NP_FIND, b, 28) || !b[0]) return;
    {
        int i;
        for (i = 0; b[i] && i < 28; i++) find_buf[i] = b[i];
        find_buf[i] = 0;
    }
    if (!find_from(cur) && !find_from(0)) qm_info(S_NP_NOT_FOUND);
}

static void find_next(void)
{
    if (!find_buf[0]) { find_dialog(); return; }
    if (!find_from(cur) && !find_from(0)) qm_info(S_NP_NOT_FOUND);
}

/* ---- keys and mouse */
static void key(int k, int scan, int mods)
{
    int shift = mods & 1, ctrl = mods & 2, l, c;
    char ch;

    if (scan == 0x48) { vmove(-1, shift); return; }
    if (scan == 0x50) { vmove(1, shift); return; }
    if (scan == 0x4B) {
        if (ctrl) { l = line_of(cur); move_to(ls[l], shift, 0); }
        else if (cur != anc && !shift) move_to(cur < anc ? cur : anc, 0, 0);
        else move_to(cur - 1, shift, 0);
        return;
    }
    if (scan == 0x4D) {
        if (ctrl) { l = line_of(cur); move_to(line_end(l), shift, 0); }
        else if (cur != anc && !shift) move_to(cur > anc ? cur : anc, 0, 0);
        else move_to(cur + 1, shift, 0);
        return;
    }
    if (scan == 0x47) { l = line_of(cur); move_to(ls[l], shift, 0); return; }          /* Home */
    if (k == 8) {                                /* backspace */
        if (cur != anc) del_range(cur, anc); else if (cur > 0) del_range(cur - 1, cur);
        reveal();
        return;
    }
    if (k == 127) {                              /* delete */
        if (cur != anc) del_range(cur, anc); else if (cur < len) del_range(cur, cur + 1);
        reveal();
        return;
    }
    if (k == 13) { ch = '\n'; ins_text(&ch, 1); reveal(); return; }
    if (k == 9)  { ch = '\t'; ins_text(&ch, 1); reveal(); return; }
    c = k;
    if (c >= 32 && c < 127) { ch = (char)c; ins_text(&ch, 1); reveal(); }
}

static void click(int mx, int my, int mods)
{
    int l, ox, oy;
    pos_t pos;
    QEvent e;

    l = topl + my / LH;
    if (l >= nl) l = nl - 1;
    pos = pos_at(l, leftc + mx / CW);
    move_to(pos, mods & 1, 0);
    while (qm_mouse(&ox, &oy)) {                 /* drag: select */
        l = topl + oy / LH;
        if (l < 0) l = 0;
        if (l >= nl) l = nl - 1;
        pos = pos_at(l, leftc + ox / CW);
        if (oy < 0 && topl > 0) { topl--; inv_all(); sliders(); }
        else if (oy >= rows * LH && topl + rows < nl) { topl++; inv_all(); sliders(); }
        if (pos != cur) move_to(pos, 1, 0);
        while (qm_event(&e, 0)) if (e.type == QE_UPDATE) draw();
    }
}

static void scroll_event(QEvent *e)
{
    int vert = e->item == 0, k = e->key, a;

    if (vert) {
        if (k == -1) topl = nl <= rows ? 0 : (int)((long)(e->x - 1) * (nl - rows) / 999);
        else if (k == 0) topl -= rows - 1;
        else if (k == 1) topl += rows - 1;
        else if (k == 2) topl--;
        else if (k == 3) topl++;
    } else {
        a = k;
        if (k == -1) leftc = maxw <= cols ? 0 : (int)((long)(e->x - 1) * (maxw - cols) / 999);
        else if (a == 4) leftc -= cols - 1;
        else if (a == 5) leftc += cols - 1;
        else if (a == 6) leftc--;
        else if (a == 7) leftc++;
    }
    clamp_view();
    inv_all();
    sliders();
}

int main(int argc, char **argv)
{
    QEvent e;
    int done = 0;
    unsigned char *cl;
    char arg[130];
    int i, n;

    (void)argc;
    tb = bigbuf;
    ls = (pos_t *)(bigbuf + TXTMAX);
    if (qm_init(S_NP_TITLE) < 0) return 1;
    qm_menus(menus);
    qm_help(about_items);
    win = qm_win_new(S_NP_TITLE, 40, 16, 400, 216, QW_GROW);
    if (!win) return 2;
    new_doc();
    geometry();
    sliders();
    cl = (unsigned char *)argv + 0x80;           /* the command line: a length byte, then the text */
    n = cl[0] & 0x7F;
    for (i = 0; i < n && i < 128; i++) arg[i] = (char)cl[1 + i];
    arg[i] = 0;
    for (i = 0; arg[i] == ' '; i++) ;
    if (arg[i]) load_file(arg + i);
    set_title();
    while (!done) {
        if (!qm_event(&e, 25)) { blink(); continue; }
        switch (e.type) {
        case QE_UPDATE:    draw(); break;
        case QE_MOUSEDOWN: click(e.x, e.y, e.mods); break;
        case QE_KEY:       key(e.key, e.item, e.mods); break;
        case QE_RESIZE:    geometry(); clamp_view(); reveal(); sliders(); break;
        case QE_SCROLL:    scroll_event(&e); break;
        case QE_CLOSE:
        case QE_QUIT:      if (ask_save()) done = 1; break;
        case QE_MENU:
            if (e.menu == QM_MENU_HELP) { qm_about(S_NP_ABOUT); break; }
            if (e.menu == 1) {
                if (e.item == 1 && ask_save()) new_doc();
                else if (e.item == 2 && ask_save()) { char p[130]; if (choose(p, 0)) load_file(p); }
                else if (e.item == 3) save();
                else if (e.item == 4) save_as();
                else if (e.item == 6 && ask_save()) done = 1;
            } else if (e.menu == 2) {
                if (e.item == 1) { do_copy(); if (cur != anc) del_range(cur, anc); }
                else if (e.item == 2) do_copy();
                else if (e.item == 3) do_paste();
                else if (e.item == 5) sel_all();
                else if (e.item == 7) find_dialog();
                else if (e.item == 8) find_next();
            }
            break;
        default: break;
        }
    }
    qm_quit();
    return 0;
}
