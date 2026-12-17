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
int  card_shuffle_ms(int *deck, long game);   /* reparto numerado de FreeCell (algoritmo del de Microsoft); deck[0..51] = cartas */

#endif
