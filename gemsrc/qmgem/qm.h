/* qm.h -- the part of QMac's API (QL_Mac/src/sdk/qm.h) that the games use,
 * on top of GEM's AES and VDI (qm_gem.c). C68 with -Qint=16 (libgem): int = 2 bytes, long = 4.
 * Differences from QMac: windows are GEM windows; the menus are GEM's; the
 * controls (label, button, check box) are drawn by qm_gem.c; the colours are
 * QMac's (0 black 1 red 2 green 3 white). */
#ifndef QM_H
#define QM_H

#include "qm_i18n.h"

typedef unsigned char  u8;
typedef signed char    s8;
typedef unsigned short u16;
typedef short          s16;
typedef unsigned long  u32;
typedef long           s32;

#ifndef NULL
#define NULL ((void *)0)
#endif

typedef struct QWin QWin;
typedef struct { s16 x, y, w, h; } QRect;

enum { QE_NONE = 0, QE_MOUSEDOWN, QE_KEY, QE_MENU, QE_UPDATE, QE_CLOSE,
       QE_ACTIVATE, QE_RESIZE, QE_QUIT, QE_CONTROL, QE_SCROLL };

typedef struct {
    s16 type;
    s16 x, y;           /* mouse, local to the content of win */
    s16 key, mods;
    s16 menu, item;
    QWin *win;
    QRect rect;
} QEvent;

#define QM_MENU_HELP 99
#define QW_CLOSE 1
#define QW_GROW  2      /* sizer, fuller and scroll bars (QE_RESIZE, QE_SCROLL) */
#define QI_ENABLED  0
#define QI_DISABLED 1
#define QI_CHECKED  2
#define QM_BLACK 0
#define QM_RED   1
#define QM_GREEN 2
#define QM_WHITE 3
#define QM_MOD_SHIFT 1
#define QM_K_UP    0x102
#define QM_K_DOWN  0x103
#define QC_DISABLED 1
#define QC_DEFAULT  2
#define QC_CANCEL   4
#define QC_CHECKED  8
#define QC_RIGHT    16
#define QC_CENTER   32
#define QC_BOX      64

int   qm_init(const char *name);
void  qm_quit(void);
long  qm_ticks(void);                           /* 1/50 s */
int   qm_event(QEvent *e, int wait_ticks);      /* 1 if there is an event; -1: no limit */
int   qm_connect(int argc, char **argv);        /* (there is no QMDesk here) */
void  qm_menus(const char *spec);
void  qm_item_set(int menu, int item, int flags);
void  qm_help(const char *spec);
QWin *qm_win_new(const char *title, int x, int y, int w, int h, int flags);
void  qm_win_title(QWin *w, const char *title);
void  qm_win_invalidate(QWin *w, int x, int y, int cw, int ch);   /* cw <= 0: all */
void  qm_draw_begin(QWin *w, int update);
void  qm_draw_end(void);
void  qm_win_background(QWin *w, int color);  /* the colour an update starts with (default white) */
int   qm_visible(int x, int y, int w, int h); /* does it touch the area being redrawn? */
void  qm_clip(int x, int y, int w, int h);    /* narrow the clip to this part of the update */
void  qm_clip_reset(void);
void  qm_color(int fg, int bg);
void  qm_fill(int x, int y, int w, int h, const u8 *pat8);
void  qm_erase(int x, int y, int w, int h);
void  qm_frame(int x, int y, int w, int h);
void  qm_line(int x0, int y0, int x1, int y1);
void  qm_text(int x, int y, const char *s);
void  qm_invert(int x, int y, int w, int h);
void  qm_bits(int x, int y, int w, int h, const u8 *rows, int stride, int off, int fg, int bg);
void  qm_mono(int x, int y, int w, int h, const u8 *rows, int stride, int fg, int bg);   /* bitmap in memory (even address and stride), bg -1: transparent */
int   qm_yesno(const char *msg);
void  qm_info(const char *msg);
int   qm_prompt(const char *msg, char *buf, int max);
void  qm_about(const char *text);
int   qm_label(QWin *w, int id, int x, int y, int cw, int ch, const char *text, int flags);
int   qm_button(QWin *w, int id, int x, int y, int cw, int ch, const char *text, int flags);
int   qm_checkbox(QWin *w, int id, int x, int y, int cw, int ch, const char *text, int flags);
void  qm_ctl_text(QWin *w, int id, const char *text);
int   qm_ctl_flags(QWin *w, int id, int set, int clear);

/* GEM additions (QW_GROW windows, dialogs, mouse) */
int   qm_alert(const char *msg, const char *buttons);            /* "A|B|C": 1..3 */
int   qm_fsel(char *path, char *name, const char *title, int save);   /* file selector: 1 = OK */
void  qm_scroll(int vertical, int pos, int size);                /* slider: 1..1000 each */
int   qm_mouse(int *x, int *y);                                  /* left button down; position in the window */
void  qm_win_size(QWin *w, int *cw, int *ch);                    /* size of the content */

/* QE_SCROLL: item 0 vertical, 1 horizontal; key = action of WM_ARROWED (0 page up/left,
 * 1 page down/right, 2 line up/left, 3 line down/right; horizontal 4..7 the same) or
 * -1 for the slider, then x = position 1..1000. QE_RESIZE: rect.w/h = the new content.
 * QE_KEY: item = the scan code, mods bit 0 shift, 1 control, 2 alt. */

/* GEMDOS (QOS, qm_libc.c) */
long  qg_fopen(const char *name, int mode);
long  qg_fcreate(const char *name, int attr);
long  qg_fread(int h, long n, void *buf);
long  qg_fwrite(int h, long n, const void *buf);
void  qg_fclose(int h);
long  qg_fseek(long off, int h, int mode);
int   qg_dgetdrv(void);
int   qm_scrap(char *dir);                       /* the clipboard folder (with the final \) */
extern char bigbuf[];                            /* zeroed memory after the program (notepad) */

/* libc bits the games use (qm_libc.c) */
int   sprintf(char *buf, const char *fmt, ...);
long  atol(const char *s);
void *memset(void *p, int c, unsigned long n);
void *memcpy(void *d, const void *s, unsigned long n);
unsigned long strlen(const char *s);
int   str_len_(const char *s);
int   fputs(const char *s, void *f);
#define stderr ((void *)0)

#endif
