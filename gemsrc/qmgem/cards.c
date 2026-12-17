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

void card_draw(int x, int y, int c)
{
    int s = CARD_SUIT(c), r = CARD_RANK(c), col = CARD_RED(c) ? QM_RED : QM_BLACK;

    qm_color(QM_BLACK, QM_WHITE);
    qm_erase(x, y, CARD_W, CARD_H);
    qm_frame(x, y, CARD_W, CARD_H);
    qm_color(col, QM_WHITE);
    qm_text(x + 3, y + 3, rank_txt[r]);
    qm_bits(x + CARD_W - 11, y + 3, 8, 8, suit8[s], 1, 0, col, -1);
    if (r >= 10) {
        qm_text(x + CARD_W / 2 - 3, y + 30, rank_txt[r]);
        qm_bits(x + CARD_W / 2 - 8, y + 14, 16, 16, big[s], 2, 0, col, -1);
        qm_bits(x + 3, y + 14, 8, 8, suit8[s], 1, 0, col, -1);
    } else {
        qm_bits(x + CARD_W / 2 - 8, y + 18, 16, 16, big[s], 2, 0, col, -1);
    }
    qm_color(QM_BLACK, QM_WHITE);
}

void card_back(int x, int y)
{
    qm_color(QM_BLACK, QM_WHITE);
    qm_erase(x, y, CARD_W, CARD_H);
    qm_frame(x, y, CARD_W, CARD_H);
    qm_color(QM_GREEN, QM_WHITE);
    qm_fill(x + 3, y + 3, CARD_W - 6, CARD_H - 6, hatch);
    qm_color(QM_BLACK, QM_WHITE);
    qm_frame(x + 2, y + 2, CARD_W - 4, CARD_H - 4);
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
