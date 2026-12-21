/* qfree.c -- FreeCell para QMac. Solo usa qm.h y cards.c.
 * Clic en una carta (o en una secuencia de una columna) = seleccionarla; clic en el destino = moverla; clic otra vez en la carta
 * seleccionada = mandarla a la fundacion o, si no cabe, a una celda libre. Los repartos estan numerados como en el FreeCell de Microsoft.
 * En QL:  qfree [-qm:<tabla>]      En PC de pruebas: se llama a qfree_run() */
#include "qm.h"
#include "cards.h"
#include QM_TEXTS(games)

#define GAP   6
#define TOPY  4
#define TABY  (TOPY + CARD_H + 8)
#define CW_   (8 * CARD_W + 9 * GAP)
#define CH_   218
#define MAXC  24
#define MAXH  700

#define ABOUT_TEXT S_FREECELL_JUEGO_DE_CARTAS_PARA
static const char about_items[] = S_ACERCA_DE_FREECELL;
static const char menus[] = S_JUEGO_NUEVO_N_SELECCIONAR_JUEGO;

enum { L_COL = 0, L_FREE = 8, L_FND = 12 };                  /* ubicaciones: 0..7 columnas, 8..11 celdas, 12..15 fundaciones (por palo) */

static QWin *win;
static int  col[8][MAXC], ncol[8], fc[4], fnd[4];
static int  sel_loc = -1, sel_n, nmoves, won;
static long game_no, seed;
static struct { u8 from, to, n; } hist[MAXH];

int qfree_won(void) { return won; }
int qfree_moves(void) { return nmoves; }

static int colx(int i) { return GAP + i * (CARD_W + GAP); }

static int step_of(int c)
{
    int avail = CH_ - TABY - CARD_H - 2, st = 14;

    if (ncol[c] > 1) {
        st = avail / (ncol[c] - 1);
        if (st > 14) st = 14;
        if (st < 4) st = 4;
    }
    return st;
}

static void set_title(void)
{
    char t[40];

    sprintf(t, S_FREECELL_JUEGO_LD, game_no);
    qm_win_title(win, t);
}

static void new_game(long no)
{
    int deck[52], i;

    game_no = no;
    card_shuffle_ms(deck, no);
    memset(ncol, 0, sizeof ncol);
    for (i = 0; i < 52; i++) { col[i % 8][ncol[i % 8]++] = deck[i]; }
    for (i = 0; i < 4; i++) { fc[i] = -1; fnd[i] = 0; }
    sel_loc = -1; nmoves = 0; won = 0;
    set_title();
    qm_win_invalidate(win, 0, 0, 0, 0);
}

static int loc_top(int loc)
{
    if (loc < L_FREE) return ncol[loc] ? col[loc][ncol[loc] - 1] : -1;
    if (loc < L_FND) return fc[loc - L_FREE];
    return fnd[loc - L_FND] ? (loc - L_FND) * 13 + fnd[loc - L_FND] - 1 : -1;
}

static int seq_ok(int a, int b)                                /* b cuelga de a: rango menor en uno y color distinto */
{
    return CARD_RANK(b) == CARD_RANK(a) - 1 && CARD_RED(a) != CARD_RED(b);
}

static int run_len(int c)                                      /* cuantas cartas del final de la columna forman una secuencia */
{
    int n = 1;

    while (n < ncol[c] && seq_ok(col[c][ncol[c] - n - 1], col[c][ncol[c] - n])) n++;
    return n;
}

static int max_move(int dest_col)
{
    int free_n = 0, empty_c = 0, i, m;

    for (i = 0; i < 4; i++) if (fc[i] < 0) free_n++;
    for (i = 0; i < 8; i++) if (ncol[i] == 0 && i != dest_col) empty_c++;
    m = free_n + 1;
    while (empty_c-- > 0) m *= 2;
    return m;
}

static void layout(int c, CardCol *l)                           /* donde esta cada carta de la columna */
{
    int k, st = step_of(c);

    l->n = ncol[c]; l->up = 0;
    for (k = 0; k < ncol[c]; k++) l->y[k] = TABY + k * st;
}

/* repintado parcial: solo lo que cambia (un hueco de arriba, o una columna entera) */
static void inv_loc(int loc)
{
    if (loc < L_FREE) qm_win_invalidate(win, colx(loc), TABY, CARD_W, CH_ - TABY);
    else if (loc < L_FND) qm_win_invalidate(win, colx(loc - L_FREE), TOPY, CARD_W, CARD_H);
    else qm_win_invalidate(win, colx(4 + loc - L_FND), TOPY, CARD_W, CARD_H);
}

static void inv_sel(void)                                      /* las cartas seleccionadas (donde se ve la marca) */
{
    int st;

    if (sel_loc < 0) return;
    if (sel_loc < L_FREE) {
        st = step_of(sel_loc);
        qm_win_invalidate(win, colx(sel_loc), TABY + (ncol[sel_loc] - sel_n) * st, CARD_W, (sel_n - 1) * st + CARD_H);
    } else inv_loc(sel_loc);
}

static void desel(void) { inv_sel(); sel_loc = -1; }
static void select_cards(int loc, int n) { sel_loc = loc; sel_n = n; inv_sel(); }

static void raw_move(int from, int to, int n)
{
    int i, cards[MAXC], c;

    if (from < L_FREE) { for (i = 0; i < n; i++) cards[i] = col[from][ncol[from] - n + i]; ncol[from] -= n; }
    else if (from < L_FND) { cards[0] = fc[from - L_FREE]; fc[from - L_FREE] = -1; }
    else { fnd[from - L_FND]--; cards[0] = (from - L_FND) * 13 + fnd[from - L_FND]; }
    if (to < L_FREE) { for (i = 0; i < n; i++) col[to][ncol[to]++] = cards[i]; }
    else if (to < L_FND) fc[to - L_FREE] = cards[0];
    else { c = cards[0]; fnd[CARD_SUIT(c)]++; }
}

/* mueve las cartas y marca para repintar solo lo que cambia: de la primera carta de la columna que cambia hasta el final */
static void apply(int from, int to, int n)
{
    CardCol of, ot, nc;

    if (from < L_FREE) layout(from, &of);
    if (to < L_FREE) layout(to, &ot);
    raw_move(from, to, n);
    if (from < L_FREE) { layout(from, &nc); card_col_inv(win, colx(from), &of, &nc, TABY); } else inv_loc(from);
    if (to < L_FREE) { layout(to, &nc); card_col_inv(win, colx(to), &ot, &nc, TABY); } else inv_loc(to);
}

static int legal(int from, int to, int n)
{
    int c, t;

    if (from == to) return 0;
    if (from < L_FREE) c = col[from][ncol[from] - n]; else c = loc_top(from);
    if (c < 0) return 0;
    if (to < L_FREE) {
        t = loc_top(to);
        if (n > max_move(ncol[to] == 0 ? to : -1)) return 0;
        return t < 0 || seq_ok(t, c);
    }
    if (n != 1) return 0;
    if (to < L_FND) return fc[to - L_FREE] < 0;
    return CARD_SUIT(c) == to - L_FND && CARD_RANK(c) == fnd[to - L_FND];
}

static int do_move(int from, int to, int n)
{
    if (!legal(from, to, n)) return 0;
    if (to >= L_FND && from >= L_FND) return 0;
    desel();
    apply(from, to, n);
    if (nmoves < MAXH) { hist[nmoves].from = (u8)from; hist[nmoves].to = (u8)to; hist[nmoves].n = (u8)n; nmoves++; }
    return 1;
}

static void undo(void)
{
    if (nmoves <= 0 || won) return;
    nmoves--;
    desel();
    apply(hist[nmoves].to, hist[nmoves].from, hist[nmoves].n);
}

static void draw(void)
{
    int i, k;
    CardCol l;

    qm_draw_begin(win, 1);                                      /* (el fondo ya es el tapete verde) */
    for (i = 0; i < 4; i++) {
        if (qm_visible(colx(i), TOPY, CARD_W, CARD_H)) {
            if (fc[i] >= 0) card_draw(colx(i), TOPY, fc[i]); else card_slot(colx(i), TOPY, -1);
        }
        k = fnd[i];
        if (qm_visible(colx(4 + i), TOPY, CARD_W, CARD_H)) {
            if (k) card_draw(colx(4 + i), TOPY, i * 13 + k - 1); else card_slot(colx(4 + i), TOPY, i);
        }
    }
    for (i = 0; i < 8; i++) {
        layout(i, &l);
        card_col_draw(colx(i), &l, col[i], TABY);
    }
    if (sel_loc >= 0) {                                         /* la seleccion se marca invirtiendo las cartas */
        if (sel_loc < L_FREE) {
            i = sel_loc; k = ncol[i] - sel_n;
            qm_invert(colx(i), TABY + k * step_of(i), CARD_W, (sel_n - 1) * step_of(i) + CARD_H);
        } else qm_invert(colx(sel_loc - L_FREE), TOPY, CARD_W, CARD_H);
    }
    qm_draw_end();
}

static void finish(void)
{
    won = 1;
    qm_win_invalidate(win, 0, 0, 0, 0);
    if (qm_yesno(S_HAS_GANADO_OTRA_PARTIDA)) new_game((long)(qm_ticks() & 0xFFFF) + 1);
}

static void check_win(void)
{
    if (fnd[0] + fnd[1] + fnd[2] + fnd[3] == 52) finish();
}

static int hit_card(int mx, int my, int *loc, int *idx)         /* 1 si hay una carta bajo el raton; loc/idx se rellenan siempre con la zona */
{
    int c = (mx - GAP / 2) / (CARD_W + GAP), n, st;

    *loc = -1; *idx = 0;
    if (mx < 0 || c < 0 || c > 7) return 0;
    if (my < TABY - 4) {
        if (my < TOPY || my >= TOPY + CARD_H) return 0;
        *loc = c < 4 ? L_FREE + c : L_FND + c - 4;
        return loc_top(*loc) >= 0;
    }
    *loc = c; n = ncol[c];
    if (!n) return 0;
    st = step_of(c);
    *idx = (my - TABY) / st;
    if (*idx > n - 1) *idx = n - 1;
    if (*idx < 0) *idx = 0;
    return my < TABY + (n - 1) * st + CARD_H;
}

static void click(int mx, int my)
{
    int loc, idx, has = hit_card(mx, my, &loc, &idx), n;

    if (won || loc < 0) { desel(); return; }
    if (sel_loc < 0) {
        if (!has || loc >= L_FND) return;
        n = 1;
        if (loc < L_FREE) { n = ncol[loc] - idx; if (n > run_len(loc)) return; }
        select_cards(loc, n);
        return;
    }
    if (loc == sel_loc && has) {                                /* segunda pulsacion sobre la misma carta: fundacion o celda libre */
        int top = loc_top(sel_loc), k, from = sel_loc, ok = 0;
        if (sel_n == 1 || loc >= L_FREE) {
            if (do_move(from, L_FND + CARD_SUIT(top), 1)) ok = 1;
            else if (loc < L_FREE) for (k = 0; k < 4 && !ok; k++) if (fc[k] < 0 && do_move(from, L_FREE + k, 1)) ok = 1;
        }
        if (ok) check_win(); else desel();
        return;
    }
    n = sel_n;
    if (loc >= L_FREE && loc < L_FND) { if (do_move(sel_loc, loc, 1)) return; }
    else if (loc >= L_FND) { if (do_move(sel_loc, loc, 1)) { check_win(); return; } }
    else if (do_move(sel_loc, loc, n)) return;
    desel();                                                    /* movimiento ilegal: se deselecciona (y si se pulso otra carta, se elige esa) */
    if (has && loc < L_FND) {
        n = 1;
        if (loc < L_FREE) { n = ncol[loc] - idx; if (n > run_len(loc)) return; }
        select_cards(loc, n);
    }
}

int qfree_run(void)
{
    QEvent e;
    int done = 0;

    if (qm_init(S_FREECELL) < 0) return 1;
    qm_menus(menus);
    qm_help(about_items);
    card_init();
    win = qm_win_new(S_FREECELL, 60, 16, CW_ + 3, CH_ + 17, QW_CLOSE);
    if (!win) return 2;
    qm_win_background(win, QM_GREEN);
    seed = (long)(qm_ticks() & 0x7FFF) + 1;
    new_game(seed);
    while (!done) {
        if (!qm_event(&e, 25)) continue;
        switch (e.type) {
        case QE_UPDATE:    draw(); break;
        case QE_MOUSEDOWN: click(e.x, e.y); break;
        case QE_CLOSE:
        case QE_QUIT:      done = 1; break;
        case QE_MENU:
            if (e.menu == QM_MENU_HELP) { qm_about(ABOUT_TEXT); break; }
            if (e.item == 1) new_game((long)(qm_ticks() & 0xFFFF) + 1);
            else if (e.item == 2) {
                char b[12];
                sprintf(b, "%ld", game_no);
                if (qm_prompt(S_NUMERO_DE_JUEGO_1_32000, b, 11)) { long g = atol(b); if (g >= 1 && g <= 32000L) new_game(g); }
            } else if (e.item == 3) undo();
            else if (e.item == 5) done = 1;
            break;
        case QE_KEY:
            if (e.key == 'r' || e.key == 'R') qm_win_invalidate(win, 0, 0, 0, 0);       /* redibujar todo */
            break;
        default: break;
        }
    }
    qm_quit();
    return 0;
}

#ifndef QFREE_NOMAIN
extern int qm_connect(int argc, char **argv);

int main(int argc, char **argv)
{
    if (qm_connect(argc, argv) < 0) {
        fputs(S_QMDESK_NO_ESTA_CARGADO, stderr);
        return 1;
    }
    return qfree_run();
}
#endif
