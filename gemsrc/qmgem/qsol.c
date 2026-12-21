/* qsol.c -- Klondike (el solitario clasico) para QMac. Solo usa qm.h y cards.c.
 * Clic en el mazo = robar (1 o 3 cartas, menu Juego); clic en una carta = seleccionarla, clic en el destino = moverla; clic otra vez en la
 * carta seleccionada = mandarla a la fundacion; clic en una carta boca abajo que queda al final de la columna = darle la vuelta.
 * Al ganar, las cartas salen botando de las fundaciones y dejan su estela, como en el solitario de Windows.
 * En QL:  qsol [-qm:<tabla>]      En PC de pruebas: se llama a qsol_run() */
#include "qm.h"
#include "cards.h"
#include QM_TEXTS(games)

#define GAP   10
#define TOPY  4
#define TABY  (TOPY + CARD_H + 8)
#define CW_   (7 * CARD_W + 8 * GAP)
#define CH_   218
#define MAXC  20

#define ABOUT_TEXT S_KLONDIKE_SOLITARIO_PARA_QMAC_C
static const char about_items[] = S_ACERCA_DE_KLONDIKE;
static const char menus[] = S_JUEGO_NUEVO_N_ROBAR_DE_1_CARTA;

enum { L_TAB = 0, L_WASTE = 7, L_FND = 8 };

static QWin *win;
static int  tab[7][MAXC], ntab[7], up[7];                    /* up = cartas boca abajo al principio de la columna */
static int  stock[24], nstock, waste[24], nwaste, fnd[4];
static int  draw3, sel_loc = -1, sel_n, won, casc;
static long seed;
static int  cc, cx, cy, cdx, cdy;                            /* cascada: carta actual (0..51 en orden de salida), posicion y velocidad */

int qsol_test_cascade;                                        /* pruebas: arranca ya con la cascada */
int qsol_won(void) { return won; }
int qsol_fnd(void) { return fnd[0] + fnd[1] + fnd[2] + fnd[3]; }
void qsol_set_fnd(int n) { int i; for (i = 0; i < 4; i++) fnd[i] = n; }       /* para las pruebas: lleva todas las fundaciones a n cartas */

static int colx(int i) { return GAP + i * (CARD_W + GAP); }

static int rnd(int n)
{
    seed = seed * 1103515245L + 12345L;
    return (int)(((u32)seed >> 16) % (u32)n);
}

static int step_up(int c)
{
    int avail = CH_ - TABY - CARD_H - 2 - up[c] * 5, nu = ntab[c] - up[c], st = 14;

    if (nu > 1) {
        st = avail / (nu - 1);
        if (st > 14) st = 14;
        if (st < 4) st = 4;
    }
    return st;
}

static int card_y(int c, int k)                              /* y de la carta k de la columna c */
{
    if (k < up[c]) return TABY + k * 5;
    return TABY + up[c] * 5 + (k - up[c]) * step_up(c);
}

static void new_game(void)
{
    int deck[52], i, c, k, n = 0;

    seed += qm_ticks();
    card_shuffle_ms(deck, (long)(seed & 0x7FFF) + 1);
    for (c = 0; c < 7; c++) {
        ntab[c] = c + 1; up[c] = c;
        for (k = 0; k <= c; k++) tab[c][k] = deck[n++];
    }
    nstock = 0;
    while (n < 52) stock[nstock++] = deck[n++];
    nwaste = 0;
    for (i = 0; i < 4; i++) fnd[i] = 0;
    sel_loc = -1; won = 0; casc = 0;
    qm_win_invalidate(win, 0, 0, 0, 0);
}

static int loc_top(int loc)
{
    if (loc < L_WASTE) return ntab[loc] ? tab[loc][ntab[loc] - 1] : -1;
    if (loc == L_WASTE) return nwaste ? waste[nwaste - 1] : -1;
    return fnd[loc - L_FND] ? (loc - L_FND) * 13 + fnd[loc - L_FND] - 1 : -1;
}

static int seq_ok(int a, int b)
{
    return CARD_RANK(b) == CARD_RANK(a) - 1 && CARD_RED(a) != CARD_RED(b);
}

static int legal(int from, int to, int n)
{
    int c, t;

    if (from == to) return 0;
    c = from < L_WASTE ? tab[from][ntab[from] - n] : loc_top(from);
    if (c < 0) return 0;
    if (to < L_WASTE) {
        t = loc_top(to);
        return t < 0 ? CARD_RANK(c) == 12 : seq_ok(t, c);
    }
    if (to == L_WASTE || n != 1) return 0;
    return CARD_SUIT(c) == to - L_FND && CARD_RANK(c) == fnd[to - L_FND];
}

static void layout(int c, CardCol *l)                       /* where the cards of a column are */
{
    int k;

    l->n = ntab[c]; l->up = up[c];
    for (k = 0; k < ntab[c]; k++) l->y[k] = card_y(c, k);
}

static void inv_loc(int loc)                                 /* a place of the top row, or all of a column */
{
    if (loc < L_WASTE) qm_win_invalidate(win, colx(loc), TABY, CARD_W, CH_ - TABY);
    else if (loc == L_WASTE) qm_win_invalidate(win, colx(1), TOPY, CARD_W + 24, CARD_H);
    else qm_win_invalidate(win, colx(3 + loc - L_FND), TOPY, CARD_W, CARD_H);
}

static void inv_sel(void)
{
    int n;

    if (sel_loc < 0) return;
    if (sel_loc < L_WASTE) {
        int k = ntab[sel_loc] - sel_n, y = card_y(sel_loc, k);
        qm_win_invalidate(win, colx(sel_loc), y, CARD_W, card_y(sel_loc, ntab[sel_loc] - 1) - y + CARD_H);
    } else if (sel_loc == L_WASTE) {
        n = draw3 ? (nwaste < 3 ? nwaste : 3) : 1;
        qm_win_invalidate(win, colx(1) + (n - 1) * 12, TOPY, CARD_W, CARD_H);
    } else inv_loc(sel_loc);
}

static void desel(void) { inv_sel(); sel_loc = -1; }
static void select_cards(int loc, int n) { sel_loc = loc; sel_n = n; inv_sel(); }

static void do_move(int from, int to, int n)
{
    int cards[MAXC], i;
    CardCol of, ot, nc;

    desel();
    if (from < L_WASTE) layout(from, &of);
    if (to < L_WASTE) layout(to, &ot);
    if (from < L_WASTE) { for (i = 0; i < n; i++) cards[i] = tab[from][ntab[from] - n + i]; ntab[from] -= n; if (ntab[from] < up[from]) up[from] = ntab[from]; }
    else if (from == L_WASTE) cards[0] = waste[--nwaste];
    else { fnd[from - L_FND]--; cards[0] = (from - L_FND) * 13 + fnd[from - L_FND]; }
    if (to < L_WASTE) { for (i = 0; i < n; i++) tab[to][ntab[to]++] = cards[i]; }
    else fnd[to - L_FND]++;
    if (from < L_WASTE && ntab[from] > 0 && up[from] == ntab[from]) up[from] = ntab[from] - 1;   /* se da la vuelta a la nueva ultima carta */
    if (from < L_WASTE) { layout(from, &nc); card_col_inv(win, colx(from), &of, &nc, TABY); } else inv_loc(from);
    if (to < L_WASTE) { layout(to, &nc); card_col_inv(win, colx(to), &ot, &nc, TABY); } else inv_loc(to);
}

static void draw(void)
{
    int i, k, n;
    CardCol l;

    qm_draw_begin(win, 1);                                       /* (the background is already the green felt) */
    if (casc) { qm_draw_end(); return; }
    if (qm_visible(colx(0), TOPY, CARD_W, CARD_H)) {
        if (nstock) card_back(colx(0), TOPY); else card_slot(colx(0), TOPY, -1);
    }
    if (qm_visible(colx(1), TOPY, CARD_W + 24, CARD_H)) {
        if (!nwaste) card_slot(colx(1), TOPY, -1);
        else {
            n = draw3 ? (nwaste < 3 ? nwaste : 3) : 1;
            for (k = 0; k < n; k++) card_draw_part(colx(1) + k * 12, TOPY, waste[nwaste - n + k], CARD_H);
        }
    }
    for (i = 0; i < 4; i++) {
        if (!qm_visible(colx(3 + i), TOPY, CARD_W, CARD_H)) continue;
        if (fnd[i]) card_draw(colx(3 + i), TOPY, i * 13 + fnd[i] - 1); else card_slot(colx(3 + i), TOPY, i);
    }
    for (i = 0; i < 7; i++) {
        layout(i, &l);
        card_col_draw(colx(i), &l, tab[i], TABY);
    }
    if (sel_loc >= 0) {
        if (sel_loc < L_WASTE) {
            k = ntab[sel_loc] - sel_n;
            qm_invert(colx(sel_loc), card_y(sel_loc, k), CARD_W, card_y(sel_loc, ntab[sel_loc] - 1) - card_y(sel_loc, k) + CARD_H);
        } else if (sel_loc == L_WASTE) {
            n = draw3 ? (nwaste < 3 ? nwaste : 3) : 1;
            qm_invert(colx(1) + (n - 1) * 12, TOPY, CARD_W, CARD_H);
        } else qm_invert(colx(3 + sel_loc - L_FND), TOPY, CARD_W, CARD_H);
    }
    qm_draw_end();
}

/* ---- cascada de la victoria ---- */
static void casc_start(void)
{
    won = 1; casc = 1; cc = 0; cx = -1000;
    qm_win_invalidate(win, 0, 0, 0, 0);
}

static void casc_next(void)
{
    int rank = 12 - cc / 4, suit = cc % 4;

    cx = colx(3 + suit); cy = TOPY;
    cdx = 2 + rnd(4); if (rnd(2)) cdx = -cdx;
    cdy = -rnd(5);
    (void)rank;
}

static int casc_run(int steps)                               /* devuelve 1 cuando ya han salido todas las cartas */
{
    int i;

    qm_draw_begin(win, 2);
    for (i = 0; i < steps; i++) {
        if (cx < -CARD_W - 2 || cx > CW_ + 2) {
            if (cc >= 52) break;
            casc_next();
            cc++;
        }
        cx += cdx; cy += cdy; cdy += 1;
        if (cy > CH_ - CARD_H) {
            cy = CH_ - CARD_H;
            cdy = -(cdy * 7) / 8;
            if (cdy > -2) cdy = -2;
        }
        card_draw(cx, cy, ((cc - 1) % 4) * 13 + (12 - (cc - 1) / 4));
    }
    qm_draw_end();
    return cc >= 52 && (cx < -CARD_W - 2 || cx > CW_ + 2);
}

static void check_win(void)
{
    if (qsol_fnd() == 52) casc_start();
}

static void click(int mx, int my)
{
    int c = (mx - GAP / 2) / (CARD_W + GAP), loc = -1, idx = 0, n, top, f;

    if (mx < 0 || c < 0 || c > 6 || won) { desel(); return; }
    if (my >= TOPY && my < TOPY + CARD_H) {
        if (c == 0) {                                           /* mazo */
            desel();
            if (nstock) {
                n = draw3 ? 3 : 1;
                while (n-- > 0 && nstock) waste[nwaste++] = stock[--nstock];
            } else while (nwaste) stock[nstock++] = waste[--nwaste];
            qm_win_invalidate(win, colx(0), TOPY, CARD_W, CARD_H);
            qm_win_invalidate(win, colx(1), TOPY, CARD_W + 24, CARD_H);
            return;
        }
        if (c == 1 || c == 2) loc = nwaste ? L_WASTE : -1;
        else if (c >= 3) loc = L_FND + c - 3;
    } else if (my >= TABY) {
        loc = c;
        n = ntab[c];
        if (n) {
            for (idx = n - 1; idx > 0; idx--) if (my >= card_y(c, idx)) break;
            if (my >= card_y(c, n - 1) + CARD_H) idx = -1;
        } else idx = -1;
        if (idx >= 0 && idx < up[c]) { desel(); return; }       /* carta boca abajo: se ignora */
    }
    if (sel_loc < 0) {
        if (loc < 0) return;
        if (loc < L_WASTE) { if (idx < 0) return; select_cards(loc, ntab[loc] - idx); }
        else if (loc == L_WASTE) select_cards(loc, 1);
        else if (fnd[loc - L_FND]) select_cards(loc, 1);
        return;
    }
    if (loc == sel_loc && (loc >= L_WASTE || idx == ntab[loc] - sel_n)) {          /* otra pulsacion sobre la seleccion: a la fundacion */
        top = loc_top(sel_loc);
        f = L_FND + CARD_SUIT(top);
        if (sel_n == 1 && sel_loc < L_FND && legal(sel_loc, f, 1)) { do_move(sel_loc, f, 1); check_win(); return; }
        desel();
        return;
    }
    if (loc >= 0 && legal(sel_loc, loc, sel_n)) {
        do_move(sel_loc, loc, sel_n);
        check_win();
        return;
    }
    desel();
    if (loc >= 0 && loc < L_WASTE && idx >= 0) select_cards(loc, ntab[loc] - idx);
    else if (loc == L_WASTE) select_cards(loc, 1);
}

static void menu_state(void)
{
    qm_item_set(1, 2, draw3 ? 0 : QI_CHECKED);
    qm_item_set(1, 3, draw3 ? QI_CHECKED : 0);
}

int qsol_run(void)
{
    QEvent e;
    int done = 0;

    if (qm_init(S_KLONDIKE) < 0) return 1;
    qm_menus(menus);
    qm_help(about_items);
    card_init();
    win = qm_win_new(S_KLONDIKE, 70, 16, CW_ + 3, CH_ + 17, QW_CLOSE);
    if (!win) return 2;
    qm_win_background(win, QM_GREEN);
    seed = 4321L;
    draw3 = 0;
    menu_state();
    new_game();
    if (qsol_test_cascade) { qsol_set_fnd(13); casc_start(); }
    while (!done) {
        if (!qm_event(&e, casc ? 1 : 25)) {
            if (casc && casc_run(8)) {
                casc = 0;
                if (qm_yesno(S_HAS_GANADO_OTRA_PARTIDA)) new_game(); else qm_win_invalidate(win, 0, 0, 0, 0);
            }
            continue;
        }
        switch (e.type) {
        case QE_UPDATE:    draw(); break;
        case QE_MOUSEDOWN:
            if (casc) { casc = 0; new_game(); break; }
            click(e.x, e.y);
            break;
        case QE_KEY:       if (e.key == 'r' || e.key == 'R') qm_win_invalidate(win, 0, 0, 0, 0); break;   /* redibujar todo */
        case QE_CLOSE:
        case QE_QUIT:      done = 1; break;
        case QE_MENU:
            if (e.menu == QM_MENU_HELP) { qm_about(ABOUT_TEXT); break; }
            if (e.item == 1) new_game();
            else if (e.item == 2 || e.item == 3) { draw3 = e.item == 3; menu_state(); }
            else if (e.item == 5) done = 1;
            break;
        default: break;
        }
    }
    qm_quit();
    return 0;
}

#ifndef QSOL_NOMAIN
extern int qm_connect(int argc, char **argv);

int main(int argc, char **argv)
{
    if (qm_connect(argc, argv) < 0) {
        fputs(S_QMDESK_NO_ESTA_CARGADO, stderr);
        return 1;
    }
    return qsol_run();
}
#endif
