/* qm_libc.c -- the few libc functions the games use, and their GEMDOS (QOS) calls.
 * Compiled with the 16 bit int of libgem (the same as everything else): in a variable
 * argument list an int takes 2 bytes, a long and a pointer 4 (a char and a short are passed as ints). */
#include "qm.h"

extern long gemdos();

int sprintf(char *buf, const char *fmt, ...)
{
    char *ap = (char *)&fmt + sizeof fmt;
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
            if (lng) { v = *(long *)ap; ap += sizeof(long); }
            else { v = *(int *)ap; ap += sizeof(int); }
            neg = 0;
            if (v < 0) { neg = 1; v = -v; }
            n = 0;
            do { tmp[n++] = (char)('0' + (int)(v % 10)); v /= 10; } while (v);
            if (neg) tmp[n++] = '-';
            while (n < width) tmp[n++] = zero ? '0' : ' ';
            while (n) *o++ = tmp[--n];
        } else if (*fmt == 's') {
            s = *(const char **)ap; ap += sizeof(char *);
            while (*s) *o++ = *s++;
        } else if (*fmt == 'c') {
            *o++ = (char)*(int *)ap; ap += sizeof(int);
        } else if (*fmt == '%') {
            *o++ = '%';
        } else if (*fmt == 0) {
            break;
        }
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

void *memset(void *p, int c, unsigned long n)
{
    char *q = (char *)p;

    while (n--) *q++ = (char)c;
    return p;
}

void *memcpy(void *d, const void *s, unsigned long n)
{
    char *q = (char *)d;
    const char *r = (const char *)s;

    while (n--) *q++ = *r++;
    return d;
}

unsigned long strlen(const char *s)
{
    const char *p = s;

    while (*p) p++;
    return (unsigned long)(p - s);
}

/* GEMDOS (QOS) */
long qg_fopen(const char *name, int mode)         { return gemdos(0x3D, name, mode); }
long qg_fcreate(const char *name, int attr)       { return gemdos(0x3C, name, attr); }
long qg_fread(int h, long n, void *buf)           { return gemdos(0x3F, h, n, buf); }
long qg_fwrite(int h, long n, const void *buf)    { return gemdos(0x40, h, n, buf); }
void qg_fclose(int h)                             { gemdos(0x3E, h); }
long qg_fseek(long off, int h, int mode)          { return gemdos(0x42, off, h, mode); }
int  qg_dgetdrv(void)                             { return (int)gemdos(0x19); }
