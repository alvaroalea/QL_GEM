/* qmines.c -- buscaminas de QMac: demostracion de los controles comunes (etiqueta, boton, casilla)
 * junto con dibujo propio (el tablero). Solo usa qm.h.
 * Clic = descubrir; casilla "Bandera" activada (o Mayusculas+clic) = poner/quitar bandera.
 * En QL:  qmines [-qm:<tabla>]      En PC de pruebas: se llama a qmines_run() */
#include "qm.h"
#include QM_TEXTS(games)

#define NX 9
#define NY 9
#define MINES 10
#define CELL 16
#define BX 8                       /* tablero: esquina superior izquierda en la ventana */
#define BY 34
#define WIN_W (BX * 2 + NX * CELL)
#define WIN_H (BY + NY * CELL + 30)

enum { ID_MINES = 1, ID_TIME, ID_NEW, ID_FLAG };
enum { ST_PLAY, ST_WON, ST_LOST };

#define ABOUT_TEXT S_BUSCAMINAS_JUEGO_PARA_QMAC_C_2026
static const char about_items[] = S_ACERCA_DE_BUSCAMINAS;
static const char menus[] = S_JUEGO_NUEVO_N_SALIR_Q;

static QWin *win;
static u8    mine[NY][NX], shown[NY][NX], flag[NY][NX], num[NY][NX];
static int   state, started, flags_left, covered;
static long  t0, seed;
static int   secs;

int qmines_covered(void) { return covered; }
int qmines_flags_left(void) { return flags_left; }
int qmines_state(void) { return state; }

static int rnd(int n)
{
    seed = seed * 1103515245L + 12345L;
    return (int)(((u32)seed >> 16) % (u32)n);
}

static void put_counters(void)
{
    char s[12];

    sprintf(s, "%03d", flags_left < 0 ? 0 : flags_left);
    qm_ctl_text(win, ID_MINES, s);
    sprintf(s, "%03d", secs > 999 ? 999 : secs);
    qm_ctl_text(win, ID_TIME, s);
}

static void new_game(void)
{
    memset(mine, 0, sizeof mine); memset(shown, 0, sizeof shown);
    memset(flag, 0, sizeof flag); memset(num, 0, sizeof num);
    state = ST_PLAY; started = 0; flags_left = MINES; covered = NX * NY; secs = 0;
    put_counters();
    qm_win_invalidate(win, 0, 0, 0, 0);
}

static void place(int sx, int sy)                        /* la primera casilla nunca es mina */
{
    int n = 0, x, y, i, j;

    while (n < MINES) {
        x = rnd(NX); y = rnd(NY);
        if (mine[y][x] || (x == sx && y == sy)) continue;
        mine[y][x] = 1; n++;
    }
    for (y = 0; y < NY; y++)
        for (x = 0; x < NX; x++)
            for (j = -1; j <= 1; j++)
                for (i = -1; i <= 1; i++)
                    if (x + i >= 0 && x + i < NX && y + j >= 0 && y + j < NY) num[y][x] += mine[y + j][x + i];
}

static void cell_inval(int x, int y);

static void reveal(int x, int y)                         /* inundacion con pila explicita (sin recursion) */
{
    static u8 stack[NX * NY * 4][2];
    int sp = 0, i, j;

    stack[sp][0] = (u8)x; stack[sp][1] = (u8)y; sp++;
    while (sp > 0) {
        sp--;
        x = stack[sp][0]; y = stack[sp][1];
        if (shown[y][x] || flag[y][x]) continue;
        shown[y][x] = 1; covered--;
        cell_inval(x, y);
        if (num[y][x] == 0 && !mine[y][x])
            for (j = -1; j <= 1; j++)
                for (i = -1; i <= 1; i++)
                    if (x + i >= 0 && x + i < NX && y + j >= 0 && y + j < NY && !shown[y + j][x + i] && sp < NX * NY * 4) {
                        stack[sp][0] = (u8)(x + i); stack[sp][1] = (u8)(y + j); sp++;
                    }
    }
}

static void cell_draw(int x, int y)
{
    int px = BX + x * CELL, py = BY + y * CELL;
    char s[2];
    static const u8 gray[8] = { 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55 };

    qm_color(QM_BLACK, QM_WHITE);
    if (!shown[y][x] && !(state == ST_LOST && mine[y][x])) {
        qm_fill(px, py, CELL, CELL, gray);
        qm_frame(px, py, CELL, CELL);
        if (flag[y][x]) {                                /* banderin */
            qm_color(QM_RED, QM_WHITE);
            qm_fill(px + 5, py + 3, 6, 4, NULL);
            qm_color(QM_BLACK, QM_WHITE);
            qm_line(px + 5, py + 3, px + 5, py + 12);
            qm_fill(px + 3, py + 12, 9, 1, NULL);
        }
        return;
    }
    qm_erase(px, py, CELL, CELL);
    qm_frame(px, py, CELL, CELL);
    if (mine[y][x]) {
        qm_color(QM_RED, QM_WHITE);
        qm_fill(px + 4, py + 4, 8, 8, NULL);
        qm_color(QM_BLACK, QM_WHITE);
        qm_line(px + 2, py + 8, px + 13, py + 8); qm_line(px + 8, py + 2, px + 8, py + 13);
    } else if (num[y][x]) {
        s[0] = (char)('0' + num[y][x]); s[1] = 0;
        qm_color(num[y][x] == 1 ? QM_GREEN : num[y][x] == 2 ? QM_RED : QM_BLACK, QM_WHITE);
        qm_text(px + 5, py + 3, s);
    }
}

static void draw(void)
{
    int cw, ch, x, y;

    (void)cw; (void)ch;
    qm_draw_begin(win, 1);                              /* cada celda se pinta entera; el fondo ya viene en blanco */
    qm_color(QM_BLACK, QM_WHITE);
    for (y = 0; y < NY; y++)
        for (x = 0; x < NX; x++) cell_draw(x, y);
    qm_draw_end();
}

static void cell_inval(int x, int y)
{
    qm_win_invalidate(win, BX + x * CELL, BY + y * CELL, CELL, CELL);
}

static void end_game(int st)
{
    state = st;
    qm_win_invalidate(win, BX, BY, NX * CELL, NY * CELL);
    qm_ctl_flags(win, ID_FLAG, QC_DISABLED, 0);
    if (st == ST_WON) qm_info(S_HAS_GANADO_TODAS_LAS_MINAS_ESTAN);
    else qm_info(S_BUM_HAS_PISADO_UNA_MINA);
}

static void click(int mx, int my, int mods)
{
    int x = (mx - BX) / CELL, y = (my - BY) / CELL, fl;

    if (state != ST_PLAY || mx < BX || my < BY || x >= NX || y >= NY) return;
    fl = (qm_ctl_flags(win, ID_FLAG, 0, 0) & QC_CHECKED) || (mods & QM_MOD_SHIFT);
    if (fl) {
        if (shown[y][x]) return;
        flag[y][x] ^= 1;
        flags_left += flag[y][x] ? -1 : 1;
        put_counters();
        cell_inval(x, y);
        return;
    }
    if (flag[y][x] || shown[y][x]) return;
    if (!started) { started = 1; t0 = qm_ticks(); seed += qm_ticks(); place(x, y); }
    if (mine[y][x]) { shown[y][x] = 1; cell_inval(x, y); end_game(ST_LOST); return; }
    reveal(x, y);
    if (covered == MINES) end_game(ST_WON);
}

int qmines_run(void)
{
    QEvent e;
    int done = 0, s;

    if (qm_init(S_BUSCAMINAS) < 0) return 1;
    qm_menus(menus);
    qm_help(about_items);
    seed = 12345L;
    win = qm_win_new(S_BUSCAMINAS, 120, 40, WIN_W + 3, WIN_H + 17, QW_CLOSE);
    if (!win) return 2;
    qm_label(win, ID_MINES, BX, 8, 36, 18, "010", QC_BOX | QC_CENTER);
    qm_button(win, ID_NEW, (WIN_W - 60) / 2, 4, 60, 26, S_NUEVO, QC_DEFAULT);
    qm_label(win, ID_TIME, WIN_W - BX - 36, 8, 36, 18, "000", QC_BOX | QC_CENTER);
    qm_checkbox(win, ID_FLAG, BX, BY + NY * CELL + 8, 0, 14, S_BANDERA, 0);
    new_game();
    while (!done) {
        if (!qm_event(&e, 25)) {
            if (started && state == ST_PLAY) {
                s = (int)((qm_ticks() - t0) / 50L);
                if (s != secs) { secs = s; put_counters(); }
            }
            continue;
        }
        switch (e.type) {
        case QE_UPDATE:    draw(); break;
        case QE_MOUSEDOWN: click(e.x, e.y, e.mods); break;
        case QE_CONTROL:
            if (e.item == ID_NEW) { qm_ctl_flags(win, ID_FLAG, 0, QC_DISABLED); new_game(); }
            break;
        case QE_CLOSE:
        case QE_QUIT:      done = 1; break;
        case QE_MENU: if (e.menu == QM_MENU_HELP) { qm_about(ABOUT_TEXT); break; }
            if (e.menu == 1 && e.item == 1) { qm_ctl_flags(win, ID_FLAG, 0, QC_DISABLED); new_game(); }
            else if (e.menu == 1 && e.item == 3) done = 1;
            break;
        default: break;
        }
    }
    qm_quit();
    return 0;
}

#ifndef QMINES_NOMAIN
extern int qm_connect(int argc, char **argv);

int main(int argc, char **argv)
{
    if (qm_connect(argc, argv) < 0) {
        fputs(S_QMDESK_NO_ESTA_CARGADO, stderr);
        return 1;
    }
    return qmines_run();
}
#endif
