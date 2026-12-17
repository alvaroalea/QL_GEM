/* qm_libc.c -- the few libc functions the games use */
#include "qm.h"

/* arguments of the variable argument list: 4 bytes each (c68: int, long and
 * pointers; shorts and chars are passed as ints) */
int sprintf(char *buf, const char *fmt, ...)
{
    char *ap = (char *)&fmt + 4;
    char *o = buf;
    char tmp[16];
    long v;
    int n, zero, width, neg, lng;
    const char *s;

    for (; *fmt; fmt++) {
        if (*fmt != '%') { *o++ = *fmt; continue; }
        fmt++;
        zero = 0; width = 0; lng = 0;
        if (*fmt == '0') { zero = 1; fmt++; }
        while (*fmt >= '0' && *fmt <= '9') { width = width * 10 + (*fmt - '0'); fmt++; }
        if (*fmt == 'l') { lng = 1; fmt++; }
        if (*fmt == 'd') {
            v = *(long *)ap; ap += 4;
            neg = 0;
            if (v < 0) { neg = 1; v = -v; }
            n = 0;
            do { tmp[n++] = (char)('0' + (int)(v % 10)); v /= 10; } while (v);
            if (neg) tmp[n++] = '-';
            while (n < width) tmp[n++] = zero ? '0' : ' ';
            while (n) *o++ = tmp[--n];
        } else if (*fmt == 's') {
            s = *(const char **)ap; ap += 4;
            while (*s) *o++ = *s++;
        } else if (*fmt == 'c') {
            *o++ = (char)*(long *)ap; ap += 4;
        } else if (*fmt == '%') {
            *o++ = '%';
        } else if (*fmt == 0) {
            break;
        }
        (void)lng;
    }
    *o = 0;
    return (int)(o - buf);
}

long atol(const char *s)
{
    long v = 0;
    int neg = 0;

    while (*s == ' ') s++;
    if (*s == '-') { neg = 1; s++; }
    while (*s >= '0' && *s <= '9') v = v * 10 + (*s++ - '0');
    return neg ? -v : v;
}

int fputs(const char *s, void *f)
{
    (void)s; (void)f;
    return 0;
}

int str_len_(const char *s)
{
    int n = 0;

    while (s[n]) n++;
    return n;
}
