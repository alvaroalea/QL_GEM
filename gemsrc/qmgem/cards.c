/* cards.c -- naipes de QMac: ver cards.h. Solo usa qm.h. */
#include "qm.h"
#include "cards.h"

static const u8 suit8[4][8] = {
    { 0x18, 0x3C, 0x7E, 0xFF, 0xFF, 0x7E, 0x18, 0x3C },      /* picas */
    { 0x66, 0xFF, 0xFF, 0xFF, 0x7E, 0x3C, 0x18, 0x00 },      /* corazones */
    { 0x18, 0x3C, 0x7E, 0xFF, 0x7E, 0x3C, 0x18, 0x00 },      /* diamantes */
    { 0x3C, 0x3C, 0x18, 0xE7, 0xFF, 0x18, 0x18, 0x3C }       /* treboles */
};
static u8 big[4][32];                                         /* 16x16, 2 bytes por fila */
static const u8 hatch[8] = { 0xCC, 0xCC, 0x33, 0x33, 0xCC, 0xCC, 0x33, 0x33 };
static const char *const rank_txt[13] = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K" };

void card_init(void)
{
    int s, y, x, b;

    for (s = 0; s < 4; s++)
        for (y = 0; y < 8; y++) {
            int hi = 0;
            for (x = 0; x < 8; x++) {
                b = (suit8[s][y] >> (7 - x)) & 1;
                if (b) hi |= 3 << (14 - 2 * x);
            }
            big[s][y * 4]     = big[s][y * 4 + 2] = (u8)(hi >> 8);
            big[s][y * 4 + 1] = big[s][y * 4 + 3] = (u8)(hi & 0xFF);
        }
}

/* ---- the images of the cards
 * A card is drawn with one or two blits from a bitmap in memory (36 x 46, 3 words per row): the black plane
 * (frame, and the symbols of a black card) in replace mode, and for a red card the red plane in transparent mode.
 * Each image is made in software the first time the card is drawn (rank text with a 5x7 font of this file, the
 * suit with suit8). A column of overlapped cards only blits the rows that are seen. */
#define IW    3                                   /* words per row */
#define IMGW  (CARD_H * IW)

static u16 cb[52][IMGW], cr[52][IMGW];             /* black plane, red plane of each face */
static u16 back_b[IMGW], back_g[IMGW];             /* the back: black frames, green hatch */
static u8  built[52], back_built;

static const u8 glyph5[14][7] = {                  /* A 2 3 4 5 6 7 8 9 1 0 J Q K; 5 bits a row */
    { 0x0E, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11 }, { 0x0E, 0x11, 0x01, 0x02, 0x04, 0x08, 0x1F },
    { 0x1E, 0x01, 0x01, 0x0E, 0x01, 0x01, 0x1E }, { 0x02, 0x06, 0x0A, 0x12, 0x1F, 0x02, 0x02 },
    { 0x1F, 0x10, 0x1E, 0x01, 0x01, 0x11, 0x0E }, { 0x06, 0x08, 0x10, 0x1E, 0x11, 0x11, 0x0E },
    { 0x1F, 0x01, 0x02, 0x04, 0x08, 0x08, 0x08 }, { 0x0E, 0x11, 0x11, 0x0E, 0x11, 0x11, 0x0E },
    { 0x0E, 0x11, 0x11, 0x0F, 0x01, 0x02, 0x0C }, { 0x04, 0x0C, 0x04, 0x04, 0x04, 0x04, 0x0E },
    { 0x0E, 0x11, 0x13, 0x15, 0x19, 0x11, 0x0E }, { 0x07, 0x02, 0x02, 0x02, 0x02, 0x12, 0x0C },
    { 0x0E, 0x11, 0x11, 0x11, 0x15, 0x12, 0x0D }, { 0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11 }
};

static void px(u16 *im, int x, int y) { im[y * IW + (x >> 4)] |= (u16)(0x8000U >> (x & 15)); }

static void box(u16 *im, int x0, int y0, int w, int h)      /* 1 pixel outline */
{
    int i;

    for (i = 0; i < w; i++) { px(im, x0 + i, y0); px(im, x0 + i, y0 + h - 1); }
    for (i = 0; i < h; i++) { px(im, x0, y0 + i); px(im, x0 + w - 1, y0 + i); }
}

static void text5(u16 *im, int x, int y, const char *t)
{
    int r, k, g;

    for (; *t; t++, x += 6) {
        g = *t == 'A' ? 0 : *t >= '2' && *t <= '9' ? *t - '1' : *t == '1' ? 9 : *t == '0' ? 10 :
            *t == 'J' ? 11 : *t == 'Q' ? 12 : 13;
        for (r = 0; r < 7; r++)
            for (k = 0; k < 5; k++)
                if ((glyph5[g][r] >> (4 - k)) & 1) px(im, x + k, y + r);
    }
}

static void icon8(u16 *im, int x, int y, int s)
{
    int r, k;

    for (r = 0; r < 8; r++)
        for (k = 0; k < 8; k++)
            if ((suit8[s][r] >> (7 - k)) & 1) px(im, x + k, y + r);
}

static void icon16(u16 *im, int x, int y, int s)            /* the suit at double size */
{
    int r, k;

    for (r = 0; r < 8; r++)
        for (k = 0; k < 8; k++)
            if ((suit8[s][r] >> (7 - k)) & 1) {
                px(im, x + 2 * k, y + 2 * r); px(im, x + 2 * k + 1, y + 2 * r);
                px(im, x + 2 * k, y + 2 * r + 1); px(im, x + 2 * k + 1, y + 2 * r + 1);
            }
}

static void build_face(int c)
{
    int s = CARD_SUIT(c), r = CARD_RANK(c);
    u16 *ink = CARD_RED(c) ? cr[c] : cb[c];

    box(cb[c], 0, 0, CARD_W, CARD_H);
    text5(ink, 3, 4, rank_txt[r]);
    icon8(ink, CARD_W - 11, 3, s);
    if (r >= 10) {
        text5(ink, CARD_W / 2 - 3, 31, rank_txt[r]);
        icon16(ink, CARD_W / 2 - 8, 14, s);
    } else icon16(ink, CARD_W / 2 - 8, 18, s);
    built[c] = 1;
}

static void build_back(void)
{
    int x, y;

    box(back_b, 0, 0, CARD_W, CARD_H);
    box(back_b, 2, 2, CARD_W - 4, CARD_H - 4);
    for (y = 3; y < CARD_H - 3; y++)
        for (x = 3; x < CARD_W - 3; x++)
            if ((hatch[y & 7] >> (7 - (x & 7))) & 1) px(back_g, x, y);
    back_built = 1;
}

/* the first vh rows of the card at (x, y) (vh >= CARD_H: all of it) */
void card_draw_part(int x, int y, int c, int vh)
{
    if (vh > CARD_H) vh = CARD_H;
    if (!built[c]) build_face(c);
    qm_mono(x, y, CARD_W, vh, (const u8 *)cb[c], IW * 2, QM_BLACK, QM_WHITE);
    if (CARD_RED(c)) qm_mono(x, y, CARD_W, vh, (const u8 *)cr[c], IW * 2, QM_RED, -1);
}

void card_draw(int x, int y, int c) { card_draw_part(x, y, c, CARD_H); }

void card_back_part(int x, int y, int vh)
{
    if (vh > CARD_H) vh = CARD_H;
    if (!back_built) build_back();
    qm_mono(x, y, CARD_W, vh, (const u8 *)back_b, IW * 2, QM_BLACK, QM_WHITE);
    qm_mono(x, y, CARD_W, vh, (const u8 *)back_g, IW * 2, QM_GREEN, -1);
}

void card_back(int x, int y) { card_back_part(x, y, CARD_H); }

void card_col_draw(int x, const CardCol *l, const int *cards, int slot_y)
{
    int k, vh;

    if (!l->n) {
        if (qm_visible(x, slot_y, CARD_W, CARD_H)) card_slot(x, slot_y, -1);
        return;
    }
    for (k = 0; k < l->n; k++) {
        vh = k + 1 < l->n ? l->y[k + 1] - l->y[k] : CARD_H;
        if (vh > CARD_H) vh = CARD_H;
        if (!qm_visible(x, l->y[k], CARD_W, vh)) continue;
        if (k < l->up) card_back_part(x, l->y[k], vh); else card_draw_part(x, l->y[k], cards[k], vh);
    }
}

/* what changed between two layouts of the same column: from the first card that is not
 * where it was (or does not show the same side) to the end of the longest of the two */
void card_col_inv(QWin *w, int x, const CardCol *o, const CardCol *c, int slot_y)
{
    int k, m = o->n < c->n ? o->n : c->n, y0, y1;

    for (k = 0; k < m; k++)
        if (o->y[k] != c->y[k] || (k < o->up) != (k < c->up)) break;
    if (k >= o->n && k >= c->n) return;                    /* the same */
    if (k < o->n && k < c->n) y0 = o->y[k] < c->y[k] ? o->y[k] : c->y[k];
    else y0 = k < o->n ? o->y[k] : c->y[k];
    if (k == 0) y0 = slot_y < y0 ? slot_y : y0;
    y1 = 0;
    if (o->n) y1 = o->y[o->n - 1] + CARD_H;
    if (c->n && c->y[c->n - 1] + CARD_H > y1) y1 = c->y[c->n - 1] + CARD_H;
    if (!o->n || !c->n) { if (slot_y + CARD_H > y1) y1 = slot_y + CARD_H; }
    qm_win_invalidate(w, x, y0, CARD_W, y1 - y0);
}

void card_slot(int x, int y, int suit)
{
    qm_color(QM_WHITE, QM_GREEN);                              /* sobre el tapete verde */
    qm_frame(x, y, CARD_W, CARD_H);
    if (suit >= 0) qm_bits(x + CARD_W / 2 - 8, y + CARD_H / 2 - 8, 16, 16, big[suit], 2, 0, QM_WHITE, -1);
    qm_color(QM_BLACK, QM_WHITE);
}

/* reparto de FreeCell numerado (el generador y la mezcla del juego de Microsoft); deck recibe cartas en el orden de reparto */
int card_shuffle_ms(int *deck, long game)
{
    static const int suit_map[4] = { 3, 2, 1, 0 };           /* trebol, diamante, corazon, pica de MS -> palos de aqui */
    int tmp[52], i, j, n = 52;
    u32 seed = (u32)game;

    for (i = 0; i < 52; i++) tmp[i] = i;
    for (i = 0; i < 52; i++) {
        seed = seed * 214013UL + 2531011UL;
        j = (int)(((seed >> 16) & 0x7FFF) % (u32)n);
        deck[i] = tmp[j];
        tmp[j] = tmp[--n];
    }
    for (i = 0; i < 52; i++) deck[i] = (deck[i] / 4) + 13 * suit_map[deck[i] % 4];
    return 0;
}
