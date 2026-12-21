/* cards.h -- naipes de QMac (FreeCell y Klondike): dibujo de cartas con qm.h.
 * carta c = 0..51: rango c % 13 (0 = As ... 12 = K), palo c / 13 (0 picas, 1 corazones, 2 diamantes, 3 treboles). */
#ifndef CARDS_H
#define CARDS_H

#define CARD_W 36
#define CARD_H 46

#define CARD_RANK(c) ((c) % 13)
#define CARD_SUIT(c) ((c) / 13)
#define CARD_RED(c)  (CARD_SUIT(c) == 1 || CARD_SUIT(c) == 2)

void card_init(void);                      /* prepara los iconos grandes (llamar una vez) */
void card_draw(int x, int y, int c);       /* cara de la carta; el dibujo recorta a la zona pendiente de la ventana */
void card_back(int x, int y);              /* dorso */
void card_slot(int x, int y, int suit);    /* hueco vacio (suit >= 0: icono tenue del palo) */
/* A column of cards that overlap (tableau). The game fills a CardCol with the position of each card
 * (layout), and these functions redraw only what changed and only the part of each card that is seen. */
#define CARD_MAXC 24
typedef struct { int n, up; int y[CARD_MAXC]; } CardCol;      /* n cards; the first up are face down; y of each one */

void card_col_draw(int x, const CardCol *l, const int *cards, int slot_y);   /* the column (or its empty slot) */
void card_col_inv(QWin *w, int x, const CardCol *old, const CardCol *cur, int slot_y);   /* invalidates what differs */
void card_draw_part(int x, int y, int c, int vh);          /* only the top vh rows of the face of the card */
void card_back_part(int x, int y, int vh);
int  card_shuffle_ms(int *deck, long game);   /* reparto numerado de FreeCell (algoritmo del de Microsoft); deck[0..51] = cartas */

#endif
