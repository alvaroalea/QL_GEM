/* qm_i18n.h - idiomas por preprocesador (sin herramientas externas).
 *
 * Los textos de un programa estan en dos o mas cabeceras, una por idioma:
 *     miapp_es.h:   #define S_ABRIR  "Abrir..."
 *     miapp_en.h:   #define S_ABRIR  "Open..."
 * y el fuente las usa por su nombre y elige el idioma con el que se compila:
 *     #include QM_TEXTS(miapp)          -> "miapp_es.h" o "miapp_en.h"
 *     qm_button(w, 1, 0, 0, 70, 20, S_ABRIR, 0);
 * El idioma es -DQM_LANG=_en en la linea del compilador (make QLANG=en); sin el, _es.
 * Todo se resuelve al compilar: sin tablas ni busquedas, mismo tamano y velocidad.
 * Reglas: los formatos (%d, %s) conservan el orden de los argumentos en todos los idiomas, igual que los
 * saltos de linea y los separadores | de las listas y los atajos ^X de los menus. Ver docs/IDIOMAS.md. */
#ifndef QM_I18N_H
#define QM_I18N_H
#ifndef QM_LANG
#define QM_LANG _es
#endif
#define QM_STR_(x) #x
#define QM_STR(x) QM_STR_(x)
#define QM_CAT_(a, b) a##b
#define QM_CAT(a, b) QM_CAT_(a, b)
#define QM_TEXTS(name) QM_STR(QM_CAT(name, QM_LANG).h)
#endif
