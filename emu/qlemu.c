/*
 * qlemu.c - test harness for CP/M-68K on the Sinclair QL
 *
 * Emulates just enough of: 68008 (Musashi 68000 core, address errors on),
 * QL ROM + RAM, ZX8302 (frame interrupt, 65536 Hz bit, IPC link with a
 * keyboard), ZX8301 screen (OCR of the text, PPM dump), Trump Card RAM and
 * WD1770 + drive latch with raw 720K disk images, and the QICT OS card
 * (1K RAM on $000-$3FF switched by any write cycle to $3FE).
 *
 * usage: qlemu ROM LOADER SCRIPT
 * script commands (one per line, # comments):
 *   disk N FILE [ro]   attach raw 737280 byte image to drive N (0..3)
 *   nocard             no OS card fitted
 *   latch              OS card modified to latch (set, not toggle)
 *   start ADDR         load LOADER at ADDR and CALL it in user mode
 *   run MS             run MS milliseconds of emulated time
 *   wait TEXT MS       run until TEXT is on the screen (fail after MS)
 *   type TEXT          queue keys (\n = ENTER, \e = ESC, ^X = CTRL+X)
 *   screen             print the screen text
 *   ppm FILE           dump the screen
 *   save N FILE        write a disk image back
 *   expect TEXT        fail if TEXT is not on the screen
 *   trace              print the last executed PCs
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include "m68k.h"

#define CLK 7500000ULL
#define FRAME (CLK / 50)
#define MS(x) ((uint64_t)(x) * (CLK / 1000))

static uint8_t snapbuf[0x8000];
#define MEMSZ 0x1000000                 /* 16MB of address space */
static uint8_t mem[MEMSZ];
static uint8_t rom[0xC000];
static uint8_t tcrom[0x8000];
static int have_tcrom;
static uint8_t card[0x400];
static int card_present = 1, card_latch = 0, card_on = 0;
static uint64_t base_cycles;
static int failed = 0;
static uint8_t font[97 * 9];

static uint64_t now(void) { return base_cycles + m68k_cycles_run(); }

/* ------------------------------------------------------------ 8302 */
static uint8_t pc_pending;
static uint64_t next_frame = FRAME;

static void update_irq(void)
{
    m68k_set_irq((pc_pending & 0x1F) ? 2 : 0);
}

/* IPC */
static int ipc_reply[1024], ipc_rlen, ipc_rpos, ipc_bit7;
static uint32_t ipc_acc;
static int ipc_nbits, ipc_cmd = -1, ipc_need;
static struct { int key, mods; } kq[4096];
static int kq_head, kq_tail;
static uint64_t kq_next;

static void ipc_put(int v, int bits)
{
    for (int i = bits - 1; i >= 0; i--)
        ipc_reply[ipc_rlen++] = (v >> i) & 1;
}

static int ipc_params(int c)
{
    switch (c) {
    case 9: case 12: case 13: return 4;
    case 10: return 64;
    case 15: return 8;
    default: return 0;
    }
}

static int key_ready(void) { return kq_head != kq_tail && now() >= kq_next; }

static int ipclog;
static void ipc_exec(void)
{
    ipc_rlen = ipc_rpos = 0;
    if (ipclog) printf("IPC cmd %d par %X\n", ipc_cmd, ipc_acc);
    switch (ipc_cmd) {
    case 1:
        ipc_put(key_ready() ? 1 : 0, 8);
        break;
    case 8:
        if (key_ready()) {
            ipc_put(1, 4);
            ipc_put(kq[kq_head].mods, 4);
            ipc_put(kq[kq_head].key, 8);
            kq_head = (kq_head + 1) % 4096;
            kq_next = now() + MS(45);
        } else
            ipc_put(0, 4);
        break;
    case 6: case 7: case 9:
        ipc_put(0, 8);
        break;
    case 15:
        ipc_put(ipc_acc & 0xFF, 8);         /* test: echo the byte */
        break;
    case 14:
        ipc_put(0x1234, 16);
        break;
    }
    ipc_cmd = -1;
    ipc_acc = 0;
    ipc_nbits = 0;
}

static void ipc_write(uint8_t v)
{
    int bit = (v >> 1) & 1;
    if ((v & 0x0D) != 0x0C)     /* only %000011x0 are link bits (boot writes 1) */
        return;
    if (ipc_rpos < ipc_rlen) {
        ipc_bit7 = ipc_reply[ipc_rpos++];
        return;
    }
    ipc_bit7 = 0;
    ipc_acc = (ipc_acc << 1) | bit;
    ipc_nbits++;
    if (ipc_cmd < 0) {
        if (ipc_nbits == 4) {
            ipc_cmd = ipc_acc & 15;
            ipc_acc = 0;
            ipc_nbits = 0;
            ipc_need = ipc_params(ipc_cmd);
            if (!ipc_need)
                ipc_exec();
        }
    } else if (ipc_nbits == ipc_need)
        ipc_exec();
}

/* --------------------------------------------------------- WD1770 */
#define DSKSZ 737280
static int fdclog;
static uint8_t *disk[4];
static int disk_ro[4], cyl[4];
static uint8_t ctl;             /* drive latch */
static struct {
    uint8_t cmd, track, sector, data, status;
    int type, busy, drq, pos, len, write, lost;
    uint64_t t_done, t_drq;
    uint8_t buf[8192];
} fdc;

static int sel_drive(void)
{
    switch (ctl & 0x33) {
    case 0x02: return 0;
    case 0x01: return 1;
    case 0x10: return 2;
    case 0x20: return 3;
    }
    return -1;
}

static int side(void) { return (ctl >> 3) & 1; }

static long sec_off(int d, int s)
{
    if (s < 1 || s > 9 || cyl[d] > 79)
        return -1;
    return ((long)(cyl[d] * 2 + side()) * 9 + s - 1) * 512;
}

static void fdc_finish_write(void)
{
    int d = sel_drive();
    if ((fdc.cmd & 0xF0) == 0xF0) {         /* write track: parse it */
        for (int i = 0; i + 10 < fdc.pos; i++) {
            if (fdc.buf[i] == 0xF5 && fdc.buf[i + 1] == 0xF5 &&
                fdc.buf[i + 2] == 0xF5 && fdc.buf[i + 3] == 0xFE) {
                int c = fdc.buf[i + 4], h = fdc.buf[i + 5], s = fdc.buf[i + 6];
                for (int j = i + 8; j + 520 < fdc.pos; j++)
                    if (fdc.buf[j] == 0xF5 && fdc.buf[j + 1] == 0xF5 &&
                        fdc.buf[j + 2] == 0xF5 && fdc.buf[j + 3] == 0xFB) {
                        if (c == cyl[d] && h == side() && s >= 1 && s <= 9)
                            memcpy(disk[d] + ((c * 2 + h) * 9 + s - 1) * 512L,
                                   fdc.buf + j + 4, 512);
                        else {
                            printf("FDC: bad id in format c%d h%d s%d\n", c, h, s);
                            failed = 1;
                        }
                        break;
                    }
            }
        }
    } else {
        long o = sec_off(d, fdc.sector);
        memcpy(disk[d] + o, fdc.buf, 512);
    }
}

static void fdc_update(void)
{
    uint64_t t = now();
    if (fdc.busy && fdc.type == 2 && fdc.len) {
        if (fdc.drq && t > fdc.t_drq + 3000) {
            fdc.lost = 1;           /* host too slow (very lenient) */
        }
        if (!fdc.drq && t >= fdc.t_drq) {
            if (fdc.pos < fdc.len)
                fdc.drq = 1;
            else {
                if (fdc.write)
                    fdc_finish_write();
                fdc.busy = 0;
                fdc.len = 0;
                fdc.status = fdc.lost ? 0x04 : 0;
                if (fdclog) printf("FDC %6.3fs done pos %d lost %d\n", (double)t / CLK, fdc.pos, fdc.lost);
            }
        }
    }
    if (fdc.busy && !fdc.len && t >= fdc.t_done) {
        fdc.busy = 0;
    }
}

static uint8_t fdc_status(void)
{
    fdc_update();
    uint8_t s = fdc.status & ~3;
    if (fdc.busy) s |= 1;
    if (fdc.type == 1) {
        int d = sel_drive();
        s &= ~0xE6;
        s |= 0xA0;  /* motor on, spun up */
        if (d >= 0 && disk[d] && cyl[d] == 0) s |= 4;
        if (d >= 0 && disk[d] && (now() % MS(200)) < MS(4)) s |= 2;
    } else if (fdc.drq)
        s |= 2;
    return s;
}

static void fdc_command(uint8_t c)
{
    int d = sel_drive();
    uint64_t t = now();
    if (fdclog)
        printf("FDC %6.3fs cmd %02X drv %d ctl %02X trk %d sec %d data %d cyl %d\n",
               (double)t / CLK, c, d, ctl, fdc.track, fdc.sector, fdc.data,
               d >= 0 ? cyl[d] : -1);
    if ((c & 0xF0) == 0xD0) {
        fdc.busy = 0; fdc.drq = 0; fdc.len = 0; fdc.type = 1; fdc.status = 0;
        return;
    }
    if (fdc.busy) return;
    fdc.cmd = c;
    fdc.status = 0; fdc.drq = 0; fdc.pos = 0; fdc.len = 0; fdc.lost = 0;
    if (!(c & 0x80)) {                       /* type I */
        fdc.type = 1;
        fdc.busy = 1;
        fdc.t_done = t + MS(5);
        if (d < 0 || !disk[d]) { fdc.t_done = t + MS(500); fdc.status = 0x10; return; }
        if ((c & 0xF0) == 0x00) { cyl[d] = 0; fdc.track = 0; }
        else if ((c & 0xF0) == 0x10) {
            fdc.t_done = t + MS(3) * (abs(fdc.data - cyl[d]) + 1);
            cyl[d] = fdc.data; fdc.track = fdc.data;
            if (cyl[d] > 81) cyl[d] = 81;
        }
        return;
    }
    fdc.type = 2;
    fdc.busy = 1;
    if ((c & 0xE0) == 0x80 || (c & 0xE0) == 0xA0) {   /* read / write */
        long o = (d >= 0 && disk[d]) ? sec_off(d, fdc.sector) : -1;
        if (o < 0 || fdc.track != cyl[d]) {
            fdc.t_done = t + MS(800);
            fdc.status = 0x10;              /* record not found */
            return;
        }
        if ((c & 0xE0) == 0xA0 && disk_ro[d]) {
            fdc.busy = 0;
            fdc.status = 0x40;
            return;
        }
        fdc.write = (c & 0xE0) == 0xA0;
        if (!fdc.write) memcpy(fdc.buf, disk[d] + o, 512);
        fdc.len = 512;
        fdc.t_drq = t + MS(2);
        return;
    }
    if ((c & 0xF0) == 0xF0) {                /* write track */
        if (d < 0 || !disk[d] || disk_ro[d]) {
            fdc.busy = 0; fdc.status = 0x40; return;
        }
        fdc.write = 1;
        fdc.len = 6250;
        fdc.t_drq = t + 100;
        return;
    }
    fdc.t_done = t + MS(10);                 /* read address etc: ignore */
    fdc.status = 0x10;
}

static uint8_t fdc_read(uint32_t a)
{
    switch (a & 3) {
    case 0: return fdc_status();
    case 1: return fdc.track;
    case 2: return fdc.sector;
    default:
        fdc_update();
        if (fdc.drq && !fdc.write) {
            fdc.data = fdc.buf[fdc.pos++];
            fdc.drq = 0;
            fdc.t_drq = now() + 40;
        }
        return fdc.data;
    }
}

static void fdc_write(uint32_t a, uint8_t v)
{
    switch (a & 3) {
    case 0: fdc_command(v); break;
    case 1: fdc.track = v; break;
    case 2: fdc.sector = v; break;
    default:
        fdc_update();
        fdc.data = v;
        if (fdc.drq && fdc.write) {
            fdc.buf[fdc.pos++] = v;
            fdc.drq = 0;
            fdc.t_drq = now() + 40;
        }
    }
}

/* ------------------------------------------------------------ QIMI */
/* $1BF9C buttons (bit 4 right, bit 5 left, 0 = pressed), $1BFBC movement
 * (bit 2 x moved, bit 4 x direction 1=right, bit 5 y moved, bit 0 y
 * direction 1=up), $1BFBE read/write re-enables the interrupt (EXTINT). */
static int qimi_dx, qimi_dy, qimi_ready = 1, qimi_left, qimi_right;
static uint8_t qimi_move;

static void qimi_step(void)
{
    if (!qimi_ready || (!qimi_dx && !qimi_dy))
        return;
    qimi_move = 0;
    if (qimi_dx) {
        qimi_move |= 0x04 | (qimi_dx > 0 ? 0x10 : 0);
        qimi_dx += qimi_dx > 0 ? -1 : 1;
    } else {
        qimi_move |= 0x20 | (qimi_dy > 0 ? 0x01 : 0);
        qimi_dy += qimi_dy > 0 ? -1 : 1;
    }
    qimi_ready = 0;
    pc_pending |= 0x10;
    update_irq();
}

/* ------------------------------------------------------------ bus */
static uint8_t io_read(uint32_t a)
{
    if (a == 0x1BF9C)
        return 0xCF | (qimi_right ? 0 : 0x10) | (qimi_left ? 0 : 0x20);
    if (a == 0x1BFBC)
        return qimi_move;
    if (a == 0x1BFBE) {
        qimi_ready = 1;
        return 0;
    }
    if (a >= 0x1C000 && a < 0x1E000) return fdc_read(a);
    if (a >= 0x1E000) return 0xFF;
    switch (a & 0x63) {
    case 0x20: return (ipc_bit7 ? 0x80 : 0) | 0x08;
    case 0x21: {
        uint8_t b = pc_pending & 0x1F;
        if ((now() * 65536 / CLK) & 1) b |= 0x20;
        return b | 0x40;
    }
    default: return 0;
    }
}

static void io_write(uint32_t a, uint8_t v)
{
    if (a == 0x1BFBE) { qimi_ready = 1; return; }
    if (a >= 0x1C000 && a < 0x1E000) { fdc_write(a, v); return; }
    if (a >= 0x1E000) { ctl = v; return; }
    switch (a & 0x63) {
    case 0x03: ipc_write(v); break;
    case 0x21: pc_pending &= ~(v & 0x1F); update_irq(); break;
    default: break;
    }
}

/* RAM is $20000..ramtop; above it nothing (reads $FF) or a ROM. Up to 1MB
 * the bus is the 68008's 20 bits (addresses repeat every 1MB); above, 24. */
static uint32_t ramtop = 0x100000;
static uint32_t amask = 0xFFFFF;
static unsigned rd8(uint32_t a)
{
    a &= amask;
    if (a >= ramtop) return 0xFF;
    if (a < 0x400 && card_on) return card[a];
    if (a < 0xC000) return rom[a];
    if (a >= 0x10000 && a < 0x18000 && have_tcrom) return tcrom[a - 0x10000];
    if (a < 0x18000) return 0;
    if (a < 0x20000) return io_read(a);
    return mem[a];
}

static void wr8(uint32_t a, unsigned v)
{
    a &= amask;
    if (a < 0x400) {
        int was = card_on;      /* the flip-flop clocks at the end of the cycle */
        if (card_present && a == 0x3FE)
            card_on = card_latch ? 1 : !card_on;
        if (was) card[a] = v;
        return;
    }
    if (a < 0x18000) return;
    if (a < 0x20000) { io_write(a, v); return; }
    if (a >= ramtop) return;
    mem[a] = v;
}

unsigned int m68k_read_memory_8(unsigned int a) { return rd8(a); }
unsigned int m68k_read_memory_16(unsigned int a) { return rd8(a) << 8 | rd8(a + 1); }
unsigned int m68k_read_memory_32(unsigned int a)
{
    return m68k_read_memory_16(a) << 16 | m68k_read_memory_16(a + 2);
}
void m68k_write_memory_8(unsigned int a, unsigned int v) { wr8(a, v); }
void m68k_write_memory_16(unsigned int a, unsigned int v) { wr8(a, v >> 8); wr8(a + 1, v); }
void m68k_write_memory_32(unsigned int a, unsigned int v)
{
    m68k_write_memory_16(a, v >> 16);
    m68k_write_memory_16(a + 2, v);
}
unsigned int m68k_read_disassembler_8(unsigned int a) { return rd8(a); }
unsigned int m68k_read_disassembler_16(unsigned int a) { return m68k_read_memory_16(a); }
unsigned int m68k_read_disassembler_32(unsigned int a) { return m68k_read_memory_32(a); }

static unsigned pchist[256];
static int pcpos;
static unsigned halt_pc = 0xFFFFFFFF;
static int halted;
static int last_ret = 12345;

static unsigned bps[16];
static int nbps, bphits, bptrace;
static void trace(void);
static unsigned gdlog_pc = 1, gdret_pc = 1, vdilog_pc = 1;
static int aeslog_on, aestrace_n;
static void aes_log(void)
{
    unsigned pb = m68k_get_reg(NULL, M68K_REG_D1);
    unsigned c = m68k_read_memory_32(pb), g = m68k_read_memory_32(pb + 4), ii = m68k_read_memory_32(pb + 8);
    unsigned ad = m68k_read_memory_32(pb + 16);
    int op = m68k_read_memory_16(c);
    printf("AES %d (%d,%d,%d,%d) in:", op, m68k_read_memory_16(c + 2), m68k_read_memory_16(c + 4),
           m68k_read_memory_16(c + 6), m68k_read_memory_16(c + 8));
    for (int i = 0; i < m68k_read_memory_16(c + 2) && i < 8; i++) printf(" %d", (short)m68k_read_memory_16(ii + 2 * i));
    for (int k = 0; k < m68k_read_memory_16(c + 6) && k < 2; k++) {
        unsigned a = m68k_read_memory_32(ad + 4 * k);
        printf(" ad%d=%06X", k, a);
        if (op == 90 || op == 52) { printf("["); for (int j = 0; j < 40 && rd8(a + j); j++) putchar(rd8(a + j)); printf("]"); }
    }
    printf("\n");
    if (op == 90) aestrace_n = 40000;
}
static void vdi_log(void)
{
    unsigned pb = m68k_get_reg(NULL, M68K_REG_D1);
    unsigned c = m68k_read_memory_32(pb), ii = m68k_read_memory_32(pb + 4);
    unsigned pi = m68k_read_memory_32(pb + 8);
    int op = m68k_read_memory_16(c), np = m68k_read_memory_16(c + 2);
    int ni = m68k_read_memory_16(c + 6), sub = m68k_read_memory_16(c + 10);
    printf("VDI[pb=%06X c=%06X a7=%06X] %3d h%d sub%d pts%d:", pb, c, m68k_get_reg(NULL, M68K_REG_A7), op, m68k_read_memory_16(c + 12), sub, np);
    for (int i = 0; i < np * 2 && i < 8; i++) printf(" %d", (short)m68k_read_memory_16(pi + 2 * i));
    if (op == 109 || op == 121 || op == 110)
        for (int k = 0; k < 2; k++) {
            unsigned m = m68k_read_memory_32(c + 14 + 4 * k);
            printf(" [%s %06X w%d h%d wd%d st%d pl%d]", k ? "dst" : "src",
                   m68k_read_memory_32(m), m68k_read_memory_16(m + 4),
                   m68k_read_memory_16(m + 6), m68k_read_memory_16(m + 8),
                   m68k_read_memory_16(m + 10), m68k_read_memory_16(m + 12));
        }
    printf(" int%d:", ni);
    for (int i = 0; i < ni && i < 6; i++) printf(" %d", (short)m68k_read_memory_16(ii + 2 * i));
    printf("\n");
}
static void gemdos_log(void)
{
    unsigned sr = m68k_get_reg(NULL, M68K_REG_SR);
    unsigned sp = m68k_get_reg(NULL, M68K_REG_A7);
    unsigned a = (rd8(sp) & 0x20) ? sp + 6 : m68k_get_reg(NULL, M68K_REG_USP);
    unsigned fn = rd8(a) << 8 | rd8(a + 1);
    (void)sr;
    printf("GEMDOS %02X", fn);
    if (fn == 0x3D || fn == 0x4E || fn == 0x3C || fn == 0x4B || fn == 0x3B ||
        fn == 0x41 || fn == 0x39 || fn == 0x3A) {
        unsigned p = m68k_read_memory_32(a + (fn == 0x4B ? 4 : 2));
        printf(" \"");
        for (int i = 0; i < 64 && rd8(p + i); i++) putchar(rd8(p + i));
        printf("\"");
    } else
        printf(" %04X %08X", rd8(a + 2) << 8 | rd8(a + 3),
               m68k_read_memory_32(a + 2));
    printf("\n");
}
void emu_instr_hook(unsigned int pc)
{
    if (pc == gdlog_pc) gemdos_log();
    if (pc == vdilog_pc) vdi_log();
    if (aestrace_n > 0) { char b[100]; m68k_disassemble(b, pc, M68K_CPU_TYPE_68000); printf("T %06X %s\n", pc, b); aestrace_n--; }
    if (aeslog_on && m68k_read_memory_16(pc) == 0x4E42 && (m68k_get_reg(NULL, M68K_REG_D0) & 0xFFFF) == 0xC8) aes_log();
    if (pc == gdret_pc) printf("  -> %08X\n", m68k_get_reg(NULL, M68K_REG_D0));
    pchist[pcpos++ & 255] = pc;
    for (int i = 0; i < nbps; i++)
        if (pc == bps[i] && bphits < 40) {
            bphits++;
            if (bptrace) { printf("BP %06X\n", pc); trace(); continue; }
            unsigned a0 = m68k_get_reg(NULL, M68K_REG_A0);
            printf("BP %06X d0=%08X d5=%08X d6=%08X a0=%06X a4=%06X feof=%08X  ent:", pc,
                   m68k_get_reg(NULL, M68K_REG_D0), m68k_get_reg(NULL, M68K_REG_D5),
                   m68k_get_reg(NULL, M68K_REG_D6), a0, m68k_get_reg(NULL, M68K_REG_A4),
                   m68k_read_memory_32(a0 + 0x24));
            for (int k = 0x60; k < 0x80; k++) printf("%02X", rd8(a0 + k));
            printf("\n");
        }
    if (pc == halt_pc) { halted = 1; m68k_end_timeslice(); }
}

/* ------------------------------------------------------------ screen */
static int pix(int x, int y)
{
    return (mem[0x20000 + y * 128 + (x / 8) * 2] >> (7 - x % 8)) & 1;
}

static void screen_text(char *out)
{
    char *p = out;
    for (int r = 0; r < 25; r++) {
        for (int c = 0; c < 80; c++) {
            int pat[10], ch = '?';
            for (int y = 0; y < 10; y++) {
                int v = 0;
                for (int x = 0; x < 6; x++)
                    v = v << 1 | pix(c * 6 + x, r * 10 + y);
                pat[y] = v;
            }
            for (int inv = 0; inv < 2 && ch == '?'; inv++)
                for (int k = 1; k < 97; k++) {
                    int ok = (pat[0] ^ (inv ? 63 : 0)) == 0;
                    for (int y = 0; ok && y < 9; y++)
                        ok = (pat[y + 1] ^ (inv ? 63 : 0)) == (font[k * 9 + y] >> 2);
                    if (ok) { ch = 0x1F + k; break; }
                }
            *p++ = ch;
        }
        while (p > out && p[-1] == ' ') p--;
        *p++ = '\n';
    }
    *p = 0;
}

static void print_screen(void)
{
    static char t[25 * 82 + 1];
    screen_text(t);
    printf("+--------------------------------------------------------------------------------+\n");
    for (char *l = t; *l;) {
        char *e = strchr(l, '\n');
        printf("|%-80.*s|\n", (int)(e - l), l);
        l = e + 1;
    }
    printf("+--------------------------------------------------------------------------------+\n");
}

static void dump_ppm(const char *f)
{
    FILE *o = fopen(f, "wb");
    fprintf(o, "P6 512 256 255\n");
    for (int y = 0; y < 256; y++)
        for (int x = 0; x < 512; x++) {
            int g = (mem[0x20000 + y * 128 + (x / 8) * 2] >> (7 - x % 8)) & 1;
            int r = (mem[0x20000 + y * 128 + (x / 8) * 2 + 1] >> (7 - x % 8)) & 1;
            fputc(r * 255, o); fputc(g * 255, o); fputc(r & g ? 255 : 0, o);
        }
    fclose(o);
}

/* ------------------------------------------------------------ keys */
static const uint8_t keytab[64] = {
    0,0,0,0x78,0x76,0x2f,0x6e,0x2c, 0x38,0x32,0x36,0x71,0x65,0x30,0x74,0x75,
    0x39,0x77,0x69,0xfd,0x72,0x2d,0x79,0x6f, 0x6c,0x33,0x68,0x31,0x61,0x70,0x64,0x6a,
    0x5b,0x9c,0x6b,0x73,0x66,0x3d,0x67,0x3b, 0x5d,0x7a,0x2e,0x63,0x62,0x60,0x6d,0x27,
    0xfe,0x98,0x9a,0x80,0x99,0x5c,0xfc,0x9b, 0xbd,0xba,0x35,0xbb,0xbc,0xbe,0x34,0x37 };
static const char shifted[] = "\"()*+<_>?)!@#$%^&*(::<+";   /* $27..$3D */

static void push_key(int key, int mods)
{
    kq[kq_tail].key = key; kq[kq_tail].mods = mods;
    kq_tail = (kq_tail + 1) % 4096;
}

static void type_char(int ch, int ctrl)
{
    if (ch == '\n') { push_key(48, 0); return; }
    if (ch == 27) { push_key(51, 0); return; }
    if (ch == ' ') { push_key(54, ctrl ? 2 : 0); return; }
    for (int k = 3; k < 64; k++)
        if (keytab[k] == (unsigned)ch || (ch >= 'A' && ch <= 'Z' && keytab[k] == ch + 32)) {
            push_key(k, (ch >= 'A' && ch <= 'Z' ? 4 : 0) | (ctrl ? 2 : 0));
            return;
        }
    for (int i = 0; shifted[i]; i++)
        if (shifted[i] == ch)
            for (int k = 3; k < 64; k++)
                if (keytab[k] == 0x27 + i) { push_key(k, 4); return; }
    if (ch == '~') { push_key(45, 4); return; }
    if (ch == '{' || ch == '|' || ch == '}')
        for (int k = 3; k < 64; k++)
            if (keytab[k] == ch - 32) { push_key(k, 4); return; }
    printf("cannot type %02x\n", ch);
}

/* ------------------------------------------------------------ run */
static void run_cycles(uint64_t n)
{
    uint64_t end = now() + n;
    while (now() < end && !halted) {
        uint64_t slice = end - now();
        if (slice > 2000) slice = 2000;
        qimi_step();
        if (now() >= next_frame) {
            next_frame += FRAME;
            pc_pending |= 0x08;
            update_irq();
        }
        int done = m68k_execute((int)slice);
        base_cycles += done;
    }
}

static void trace(void)
{
    char buf[128];
    for (int i = 0; i < 48; i++) {
        unsigned pc = pchist[(pcpos - 48 + i) & 255];
        m68k_disassemble(buf, pc, M68K_CPU_TYPE_68000);
        printf("  %06X  %s\n", pc, buf);
    }
    printf("  D0-7:");
    for (int r = M68K_REG_D0; r <= M68K_REG_D7; r++) printf(" %08X", m68k_get_reg(NULL, r));
    printf("\n  A0-7:");
    for (int r = M68K_REG_A0; r <= M68K_REG_A7; r++) printf(" %08X", m68k_get_reg(NULL, r));
    printf("\n  SR %04X PC %06X\n", m68k_get_reg(NULL, M68K_REG_SR), m68k_get_reg(NULL, M68K_REG_PC));
}

static void unescape(char *s)
{
    char *o = s;
    for (; *s; s++) {
        if (*s == '\\' && s[1] == 'n') { *o++ = '\n'; s++; }
        else if (*s == '\\' && s[1] == 'e') { *o++ = 27; s++; }
        else if (*s == '\\' && s[1] == 's') { *o++ = ' '; s++; }
        else *o++ = *s;
    }
    *o = 0;
}

int main(int argc, char **argv)
{
    if (argc < 4) { fprintf(stderr, "usage: qlemu ROM LOADER SCRIPT\n"); return 2; }
    FILE *f = fopen(argv[1], "rb");
    if (!f || fread(rom, 1, sizeof rom, f) < 0xC000) { perror(argv[1]); return 2; }
    fclose(f);
    {
        /* font: same search as tools/build.py */
        static const uint8_t A[9] = {0x38,0x44,0x44,0x7C,0x44,0x44,0x44,0,0};
        for (int i = 0; i < 0xC000 - 900; i++)
            if (rom[i] == 0x1F && rom[i + 1] == 0x60 &&
                !memcmp(rom + i + 2 + (0x41 - 0x1F) * 9, A, 9)) {
                memcpy(font, rom + i + 2, sizeof font);
                break;
            }
    }
    m68k_init();
    m68k_set_cpu_type(M68K_CPU_TYPE_68000);
    m68k_pulse_reset();
    srand(1);
    for (int i = 0; i < 0x400; i++) card[i] = rand();   /* power-up junk */

    FILE *s = fopen(argv[3], "r");
    char line[1024];
    while (s && fgets(line, sizeof line, s) && !failed) {
        char cmd[32], a1[512] = "", a2[512] = "";
        line[strcspn(line, "\r\n")] = 0;
        if (!line[0] || line[0] == '#') continue;
        sscanf(line, "%31s", cmd);
        char *rest = line + strlen(cmd);
        while (*rest == ' ') rest++;
        printf("> %s\n", line);
        if (!strcmp(cmd, "disk")) {
            int n;
            char ro[8] = "";
            sscanf(rest, "%d %511s %7s", &n, a1, ro);
            disk[n] = calloc(1, DSKSZ);
            FILE *d = fopen(a1, "rb");
            if (d) { if (fread(disk[n], 1, DSKSZ, d) != DSKSZ) printf("short image\n"); fclose(d); }
            disk_ro[n] = !strcmp(ro, "ro");
        } else if (!strcmp(cmd, "nocard")) card_present = 0;
        else if (!strcmp(cmd, "tcrom")) {
            FILE *t = fopen(rest, "rb");
            have_tcrom = t && fread(tcrom, 1, sizeof tcrom, t) > 0;
            if (t) fclose(t);
        } else if (!strcmp(cmd, "reset")) {
            m68k_pulse_reset();     /* boot the QL ROM */
        } else if (!strcmp(cmd, "key")) {
            int k, m = 0;
            sscanf(rest, "%d %d", &k, &m);
            push_key(k, m);
        }
        else if (!strcmp(cmd, "latch")) card_latch = 1;
        else if (!strcmp(cmd, "fdclog")) fdclog = atoi(rest);
        else if (!strcmp(cmd, "bp")) bps[nbps++] = strtoul(rest, 0, 0);
        else if (!strcmp(cmd, "gemdos")) {  /* gemdos TRAP1_ENTRY RTE_ADDR */
            char *e;
            gdlog_pc = strtoul(rest, &e, 0);
            gdret_pc = strtoul(e, 0, 0);
        }
        else if (!strcmp(cmd, "gemcheck")) {   /* back in GEM: no text left */
            char t[25 * 81 + 1];
            screen_text(t);
            if (strstr(t, "Command") || strstr(t, "BIOS")) {
                printf("FAIL: still on the console\n%s\n", t);
                failed = 1;
            }
        }
        else if (!strcmp(cmd, "ramtop")) {     /* ramtop K (128 .. 16384) */
            ramtop = strtoul(rest, 0, 0) * 1024;
            amask = ramtop > 0x100000 ? 0xFFFFFF : 0xFFFFF;
        }
        else if (!strcmp(cmd, "snap"))      /* keep a copy of the screen */
            memcpy(snapbuf, mem + 0x20000, 0x8000);
        else if (!strcmp(cmd, "expectsame") || !strcmp(cmd, "expectchanged")) {
            /* X1 Y1 X2 Y2 as at snap (or not) */
            int x1, y1, x2, y2, bad = 0;
            sscanf(rest, "%d %d %d %d", &x1, &y1, &x2, &y2);
            for (int y = y1; y <= y2; y++)
                for (int x = x1; x <= x2; x++) {
                    int o = y * 128 + (x / 8) * 2, b = 0x80 >> (x % 8);
                    if ((mem[0x20000 + o] ^ snapbuf[o]) & b ||
                        (mem[0x20001 + o] ^ snapbuf[o + 1]) & b) bad++;
                }
            if (!strcmp(cmd, "expectsame") ? bad != 0 : bad < 100) {
                printf("EXPECT FAILED: %d pixels changed\n", bad);
                failed = 1;
            }
        }
        else if (!strcmp(cmd, "crc") || !strcmp(cmd, "expectcrc")) {
            /* crc X1 Y1 X2 Y2 [HEX]: CRC-32 of the pixels (both planes) of a
               screen area; expectcrc fails if it is not HEX */
            int x1, y1, x2, y2;
            unsigned want = 0, crc = 0xFFFFFFFF;
            sscanf(rest, "%d %d %d %d %x", &x1, &y1, &x2, &y2, &want);
            for (int y = y1; y <= y2; y++)
                for (int x = x1; x <= x2; x++) {
                    int o = y * 128 + (x / 8) * 2, b = 0x80 >> (x % 8);
                    int v = (!!(mem[0x20000 + o] & b)) | (!!(mem[0x20001 + o] & b)) << 1;
                    crc ^= v;
                    for (int k = 0; k < 8; k++) crc = crc >> 1 ^ (0xEDB88320 & -(crc & 1));
                }
            crc = ~crc;
            printf("crc %08X\n", crc);
            if (!strcmp(cmd, "expectcrc") && crc != want) {
                printf("EXPECT FAILED: crc %08X, wanted %08X\n", crc, want);
                failed = 1;
            }
        }
        else if (!strcmp(cmd, "vdilog")) vdilog_pc = strtoul(rest, 0, 0);
        else if (!strcmp(cmd, "aeslog")) aeslog_on = atoi(rest);
        else if (!strcmp(cmd, "bpt")) { bptrace = 1; bps[nbps++] = strtoul(rest, 0, 0); }
        else if (!strcmp(cmd, "dump")) {    /* dump ADDR LEN */
            char *e;
            unsigned a = strtoul(rest, &e, 0), n = strtoul(e, 0, 0);
            for (unsigned i = 0; i < n; i++) {
                if (i % 16 == 0) printf("%s%06X:", i ? "\n" : "", a + i);
                printf(" %02X", rd8(a + i));
            }
            printf("\n");
        }
        else if (!strcmp(cmd, "mouse")) {   /* mouse DX DY (QIMI steps, y up) */
            int dx, dy;
            sscanf(rest, "%d %d", &dx, &dy);
            qimi_dx += dx;
            qimi_dy += dy;
        } else if (!strcmp(cmd, "button")) { /* button L|R 0|1 */
            char b;
            int v;
            sscanf(rest, " %c %d", &b, &v);
            if (b == 'L' || b == 'l') qimi_left = v; else qimi_right = v;
        }
        else if (!strcmp(cmd, "ipclog")) ipclog = atoi(rest);
        else if (!strcmp(cmd, "start")) {
            unsigned addr = strtoul(rest, 0, 0);
            FILE *l = fopen(argv[2], "rb");
            size_t n = fread(mem + addr, 1, ramtop - addr, l);
            fgetc(l);
            printf("loader %zu bytes at %06X\n", n, addr);
            if (!feof(l)) { printf("loader does not fit in the RAM\n"); failed = 1; }
            fclose(l);
            /* like SuperBASIC CALL: user mode, return address on the stack */
            mem[0x3F800] = 0x60; mem[0x3F801] = 0xFE;           /* bra * */
            halt_pc = 0x3F800;
            m68k_set_reg(M68K_REG_SR, 0x2700);
            m68k_set_reg(M68K_REG_ISP, 0x3FF00);
            m68k_set_reg(M68K_REG_SR, 0x0000);
            m68k_set_reg(M68K_REG_A7, 0x3F000 - 4);
            m68k_write_memory_32(0x3F000 - 4, 0x3F800);
            m68k_set_reg(M68K_REG_PC, addr);
        } else if (!strcmp(cmd, "run")) {
            run_cycles(MS(atoi(rest)));
        } else if (!strcmp(cmd, "wait")) {
            /* TEXT may contain spaces: last word is the timeout */
            char *sp = strrchr(rest, ' ');
            int ms = atoi(sp + 1);
            *sp = 0;
            unescape(rest);
            static char t[25 * 82 + 1];
            uint64_t end = now() + MS(ms);
            for (;;) {
                screen_text(t);
                if (strstr(t, rest)) break;
                if (now() >= end || halted) {
                    printf("TIMEOUT waiting for \"%s\"\n", rest);
                    print_screen();
                    trace();
                    failed = 1;
                    break;
                }
                run_cycles(MS(20));
            }
        } else if (!strcmp(cmd, "expect")) {
            static char t[25 * 82 + 1];
            unescape(rest);
            screen_text(t);
            if (!strstr(t, rest)) { printf("EXPECT FAILED: \"%s\"\n", rest); print_screen(); failed = 1; }
        } else if (!strcmp(cmd, "type")) {
            int buf[1024], n = 0;
            for (char *p = rest; *p; p++) {
                if (*p == '\\' && p[1] == 'n') { buf[n++] = '\n'; p++; }
                else if (*p == '\\' && p[1] == 'e') { buf[n++] = 27; p++; }
                else if (*p == '\\' && p[1] == 's') { buf[n++] = ' '; p++; }
                else if (*p == '^' && p[1]) { buf[n++] = 0x100 | (p[1] | 0x20); p++; }
                else buf[n++] = (unsigned char)*p;
            }
            for (int i = 0; i < n; i++)
                if (buf[i] & 0x100) type_char(buf[i] & 0xFF, 1);
                else type_char(buf[i], 0);
        } else if (!strcmp(cmd, "screen")) print_screen();
        else if (!strcmp(cmd, "ppm")) dump_ppm(rest);
        else if (!strcmp(cmd, "save")) {
            int n;
            sscanf(rest, "%d %511s", &n, a1);
            FILE *d = fopen(a1, "wb");
            fwrite(disk[n], 1, DSKSZ, d);
            fclose(d);
        } else if (!strcmp(cmd, "trace")) trace();
        else if (!strcmp(cmd, "card")) printf("OS card paged: %d\n", card_on);
        else if (!strcmp(cmd, "expectcard")) {
            if (card_on != atoi(rest)) { printf("EXPECT FAILED: OS card paged %d\n", card_on); failed = 1; }
        } else if (!strcmp(cmd, "expectret")) {
            if (last_ret != atoi(rest)) { printf("EXPECT FAILED: loader returned %d\n", last_ret); failed = 1; }
        }
        else { printf("unknown command %s\n", cmd); failed = 1; }
        if (halted && strcmp(cmd, "trace")) {
            last_ret = (int)m68k_get_reg(NULL, M68K_REG_D0);
            printf("loader returned to BASIC: D0=%d\n", last_ret);
            halted = 0;
            halt_pc = 0xFFFFFFFF;
        }
        (void)a2;
    }
    printf(failed ? "RESULT: FAIL\n" : "RESULT: OK\n");
    return failed;
}
