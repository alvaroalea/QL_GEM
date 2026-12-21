/* fp.c - libgem: floating point of the programs (the LIBF.A / LIBE.A of the C of DRI)
 *
 * IEEE soft-float (single and double) for the plain 68000: + - * /, comparisons and conversions,
 * with the names fp_xxx. The code that c68 generates calls .Ydfadd, .Xdfcmp ... (fpglue.s: they
 * are the glue between that convention and these C functions). The algorithms are the ones of
 * softdf.c of QL_MINIX (tested there against the FPU of the host, see tools/fptest.c here):
 * round to nearest even, denormals flushed to zero, NaN and infinity only in the obvious cases.
 * It is written with pieces of 32 bits (no long long). */
/* softdf.c - IEEE double soft-float helpers (+ - * /, compare, int conversions) for the plain 68000.
 * The libgcc shipped with m68k-linux-gnu is built for the 68020/68881 and cannot run on a QL (see lgcc.s),
 * and it has no 68000 soft-float either.  This is a small replacement: round-to-nearest-even,
 * denormals are flushed to zero, NaN/Inf are only handled in the obvious cases.
 * Written with 32-bit pieces only (no long long), so it needs nothing from libgcc but __mulsi3.
 * Test on a host with: cc -DSOFTDF_TEST -m32 softdf.c   (compares against the host's FPU). */
typedef unsigned long u32;
typedef long s32;


typedef struct { u32 h, l; } P;		/* 64-bit unsigned value: h = bits 63..32, l = bits 31..0 */
typedef union { double d; struct { u32 hi, lo; } w; } D;	/* big endian on the 68000 */
#define HI(x) (x).w.hi
#define LO(x) (x).w.lo

static P pmk(u32 h, u32 l) { P r; r.h = h; r.l = l; return r; }
static P pshl(P a, int n)
{
	if (n <= 0) return a;
	if (n >= 32) { a.h = a.l << (n - 32); a.l = 0; }
	else { a.h = (a.h << n) | (a.l >> (32 - n)); a.l <<= n; }
	return a;
}
static P pshr(P a, int n)
{
	if (n <= 0) return a;
	if (n >= 32) { a.l = a.h >> (n - 32); a.h = 0; }
	else { a.l = (a.l >> n) | (a.h << (32 - n)); a.h >>= n; }
	return a;
}
/* shift right keeping a sticky bit (bit 0 set if any 1 was shifted out) */
static P pshrs(P a, int n)
{
	P lost;
	if (n <= 0) return a;
	if (n >= 64) return pmk(0, (a.h | a.l) != 0);
	lost = pshl(a, 64 - n);
	a = pshr(a, n);
	if (lost.h | lost.l) a.l |= 1;
	return a;
}
static P padd(P a, P b) { P r; r.l = a.l + b.l; r.h = a.h + b.h + (r.l < a.l); return r; }
static P psub(P a, P b) { P r; r.l = a.l - b.l; r.h = a.h - b.h - (a.l < b.l); return r; }
static int pcmp(P a, P b)
{
	if (a.h != b.h) return a.h < b.h ? -1 : 1;
	if (a.l != b.l) return a.l < b.l ? -1 : 1;
	return 0;
}
static int pzero(P a) { return (a.h | a.l) == 0; }

#define NANHI 0x7ff80000UL

static void unpack(D x, int *s, int *e, P *m)
{
	*s = (int) (HI(x) >> 31);
	*e = (int) ((HI(x) >> 20) & 0x7ff);
	m->h = HI(x) & 0xfffffUL;
	m->l = LO(x);
	if (*e) m->h |= 0x100000UL; else *e = 0;
}
static D mkd(int s, int e, P m)	/* m has the implicit bit (bit 52) set, or is ignored when e == 0 */
{
	D r;
	HI(r) = ((u32) s << 31) | ((u32) e << 20) | (m.h & 0xfffffUL);
	LO(r) = m.l;
	return r;
}
static D mkzero(int s) { D r; HI(r) = (u32) s << 31; LO(r) = 0; return r; }
static D mkinf(int s) { D r; HI(r) = ((u32) s << 31) | 0x7ff00000UL; LO(r) = 0; return r; }
static D mknan(void) { D r; HI(r) = NANHI; LO(r) = 0; return r; }
static int isnan_(D x) { return ((HI(x) >> 20) & 0x7ff) == 0x7ff && ((HI(x) & 0xfffffUL) | LO(x)); }
static int isinf_(D x) { return ((HI(x) >> 20) & 0x7ff) == 0x7ff && !((HI(x) & 0xfffffUL) | LO(x)); }
static int iszero_(D x) { return ((HI(x) >> 20) & 0x7ff) == 0; }	/* denormals count as zero */

/* m = value * 8 with the leading bit at bit 55; e = biased exponent of the leading bit */
static D rpack(int s, int e, P m)
{
	u32 grs = m.l & 7;
	m = pshr(m, 3);
	if (grs > 4 || (grs == 4 && (m.l & 1))) {
		m = padd(m, pmk(0, 1));
		if (m.h & 0x200000UL) { m = pshr(m, 1); e++; }
	}
	if (e >= 2047) return mkinf(s);
	if (e <= 0) return mkzero(s);
	return mkd(s, e, m);
}

double fp_dfadd(double xa, double xb)
{
	D a, b, r;
	int sa, sb, ea, eb, d, e, s;
	P ma, mb, m;

	a.d = xa; b.d = xb;
	if (isnan_(a)) return a.d;
	if (isnan_(b)) return b.d;
	if (isinf_(a)) { if (isinf_(b) && (HI(a) ^ HI(b)) >> 31) return mknan().d; return a.d; }
	if (isinf_(b)) return b.d;
	unpack(a, &sa, &ea, &ma); unpack(b, &sb, &eb, &mb);
	if (ea == 0) { if (eb == 0) return mkzero(sa & sb).d; return b.d; }
	if (eb == 0) return a.d;
	if (ea < eb || (ea == eb && pcmp(ma, mb) < 0)) {
		int t; P tm;
		t = sa; sa = sb; sb = t; t = ea; ea = eb; eb = t; tm = ma; ma = mb; mb = tm;
	}
	ma = pshl(ma, 3); mb = pshl(mb, 3);
	d = ea - eb;
	if (d) mb = pshrs(mb, d);
	e = ea; s = sa;
	if (sa == sb) {
		m = padd(ma, mb);
		if (m.h & 0x1000000UL) { m = pshrs(m, 1); e++; }
	} else {
		m = psub(ma, mb);
		if (pzero(m)) return mkzero(0).d;
		while (!(m.h & 0x800000UL)) { m = pshl(m, 1); e--; }
	}
	return rpack(s, e, m).d;
}

double fp_dfsub(double a, double b)
{
	D y;
	y.d = b;
	HI(y) ^= 0x80000000UL;
	return fp_dfadd(a, y.d);
}

double fp_dfneg(double a) { D y; y.d = a; HI(y) ^= 0x80000000UL; return y.d; }

double fp_dfmul(double xa, double xb)
{
	D a, b;
	int sa, sb, ea, eb, s, e, i, j, k, top;
	P ma, mb, m;
	u32 x[4], y[4], r[8], carry, cur, w0, w1, w2, w3, lost;

	a.d = xa; b.d = xb;
	if (isnan_(a)) return a.d;
	if (isnan_(b)) return b.d;
	s = (int) ((HI(a) ^ HI(b)) >> 31);
	if (isinf_(a) || isinf_(b)) {
		if (iszero_(a) || iszero_(b)) return mknan().d;
		return mkinf(s).d;
	}
	if (iszero_(a) || iszero_(b)) return mkzero(s).d;
	unpack(a, &sa, &ea, &ma); unpack(b, &sb, &eb, &mb);
	x[0] = ma.l & 0xffffUL; x[1] = ma.l >> 16; x[2] = ma.h & 0xffffUL; x[3] = ma.h >> 16;
	y[0] = mb.l & 0xffffUL; y[1] = mb.l >> 16; y[2] = mb.h & 0xffffUL; y[3] = mb.h >> 16;
	for (i = 0; i < 8; i++) r[i] = 0;
	for (i = 0; i < 4; i++) {
		carry = 0;
		for (j = 0; j < 4; j++) {
			cur = r[i + j] + x[i] * y[j] + carry;
			r[i + j] = cur & 0xffffUL;
			carry = cur >> 16;
		}
		r[i + 4] = carry;
	}
	w0 = r[0] | (r[1] << 16); w1 = r[2] | (r[3] << 16); w2 = r[4] | (r[5] << 16); w3 = r[6] | (r[7] << 16);
	top = (w3 >> 9) & 1;		/* bit 105 set? */
	k = top ? 18 : 17;		/* shift right by 32 + k = 50 or 49 -> 56-bit value */
	lost = w0 | (w1 & ((1UL << k) - 1));
	m.l = (w1 >> k) | (w2 << (32 - k));
	m.h = (w2 >> k) | (w3 << (32 - k));
	if (lost) m.l |= 1;
	e = ea + eb - 1023 + top;
	return rpack(s, e, m).d;
}

double fp_dfdiv(double xa, double xb)
{
	D a, b;
	int sa, sb, ea, eb, s, e, i;
	P ma, mb, q, r;

	a.d = xa; b.d = xb;
	if (isnan_(a)) return a.d;
	if (isnan_(b)) return b.d;
	s = (int) ((HI(a) ^ HI(b)) >> 31);
	if (isinf_(a)) { if (isinf_(b)) return mknan().d; return mkinf(s).d; }
	if (isinf_(b)) return mkzero(s).d;
	if (iszero_(b)) { if (iszero_(a)) return mknan().d; return mkinf(s).d; }
	if (iszero_(a)) return mkzero(s).d;
	unpack(a, &sa, &ea, &ma); unpack(b, &sb, &eb, &mb);
	e = ea - eb + 1023;
	if (pcmp(ma, mb) < 0) { ma = pshl(ma, 1); e--; }
	r = ma; q = pmk(0, 0);
	for (i = 0; i < 56; i++) {
		q = pshl(q, 1);
		if (pcmp(r, mb) >= 0) { r = psub(r, mb); q.l |= 1; }
		r = pshl(r, 1);
	}
	if (!pzero(r)) q.l |= 1;
	return rpack(s, e, q).d;
}

/* compare: -1, 0, 1, or 2 when unordered */
static int dcmp(double xa, double xb)
{
	D a, b;
	int sa, sb;
	a.d = xa; b.d = xb;
	if (isnan_(a) || isnan_(b)) return 2;
	if (iszero_(a) && iszero_(b)) return 0;
	sa = (int) (HI(a) >> 31); sb = (int) (HI(b) >> 31);
	if (sa != sb) return sa ? -1 : 1;
	if (HI(a) == HI(b) && LO(a) == LO(b)) return 0;
	if (HI(a) != HI(b)) return ((HI(a) < HI(b)) ^ sa) ? -1 : 1;
	return ((LO(a) < LO(b)) ^ sa) ? -1 : 1;
}
#if 0
#endif

static D fromu(u32 u, int s)
{
	int n;
	P m;
	if (u == 0) return mkzero(0);
	for (n = 31; !((u >> n) & 1); n--) ;
	m = pshl(pmk(0, u), 52 - n);
	return mkd(s, 1023 + n, m);
}
double fp_dfltodf(s32 i)
{
	if (i < 0) return fromu(0UL - (u32) i, 1).d;
	return fromu((u32) i, 0).d;
}
double fp_dfutodf(u32 u) { return fromu(u, 0).d; }

s32 fp_dftol(double x)
{
	D a;
	int s, e;
	P m;
	u32 v;
	a.d = x;
	if (isnan_(a)) return 0;
	unpack(a, &s, &e, &m);
	e -= 1023;
	if (e < 0) return 0;
	if (e >= 31) return s ? (s32) 0x80000000UL : (s32) 0x7fffffffUL;
	v = pshr(m, 52 - e).l;
	return s ? -(s32) v : (s32) v;
}
u32 fp_dftoul(double x)
{
	D a;
	int s, e;
	P m;
	a.d = x;
	if (isnan_(a)) return 0;
	unpack(a, &s, &e, &m);
	e -= 1023;
	if (s || e < 0) return 0;
	if (e >= 32) return 0xffffffffUL;
	return pshr(m, 52 - e).l;
}

double fp_sftodf(float f)
{
	union { float f; u32 w; } u;
	u32 w, frac;
	int s, e;
	P m;
	u.f = f; w = u.w;
	s = (int) (w >> 31); e = (int) ((w >> 23) & 0xff); frac = w & 0x7fffffUL;
	if (e == 0) return mkzero(s).d;
	if (e == 255) return (frac ? mknan() : mkinf(s)).d;
	m = pmk(frac >> 3, frac << 29);
	m.h |= 0x100000UL;
	return mkd(s, e - 127 + 1023, m).d;
}
float fp_dftosf(double x)
{
	D a;
	union { float f; u32 w; } u;
	int s, e;
	P m;
	u32 mant, g;
	a.d = x;
	if (isnan_(a)) { u.w = 0x7fc00000UL; return u.f; }
	if (isinf_(a)) { u.w = ((HI(a) >> 31) << 31) | 0x7f800000UL; return u.f; }
	unpack(a, &s, &e, &m);
	if (e == 0) { u.w = (u32) s << 31; return u.f; }
	e = e - 1023 + 127;
	mant = pshr(m, 29).l;		/* 24 bits with the implicit one */
	g = m.l & 0x1fffffffUL;		/* the 29 dropped bits */
	if (g > 0x10000000UL || (g == 0x10000000UL && (mant & 1))) {
		mant++;
		if (mant & 0x1000000UL) { mant >>= 1; e++; }
	}
	if (e >= 255) u.w = ((u32) s << 31) | 0x7f800000UL;
	else if (e <= 0) u.w = (u32) s << 31;
	else u.w = ((u32) s << 31) | ((u32) e << 23) | (mant & 0x7fffffUL);
	return u.f;
}

/* single precision: do it in double and round once (exact for + - * / since 53 >= 2*24+2) */
#define X(a) fp_sftodf(a)
float fp_sfadd(float a, float b) { return fp_dftosf(fp_dfadd(X(a), X(b))); }
float fp_sfsub(float a, float b) { return fp_dftosf(fp_dfsub(X(a), X(b))); }
float fp_sfmul(float a, float b) { return fp_dftosf(fp_dfmul(X(a), X(b))); }
float fp_sfdiv(float a, float b) { return fp_dftosf(fp_dfdiv(X(a), X(b))); }
float fp_sfneg(float a) { union { float f; u32 w; } u; u.f = a; u.w ^= 0x80000000UL; return u.f; }
float fp_sfltosf(s32 i) { return fp_dftosf(fp_dfltodf(i)); }
float fp_sfutosf(u32 i) { return fp_dftosf(fp_dfutodf(i)); }
s32 fp_sftol(float a) { return fp_dftol(X(a)); }
u32 fp_sftoul(float a) { return fp_dftoul(X(a)); }
#if 0
int __eqsf2(float a, float b) { return __eqdf2(X(a), X(b)); }
int __nesf2(float a, float b) { return __nedf2(X(a), X(b)); }
int __ltsf2(float a, float b) { return __ltdf2(X(a), X(b)); }
int __lesf2(float a, float b) { return __ledf2(X(a), X(b)); }
int __gtsf2(float a, float b) { return __gtdf2(X(a), X(b)); }
int __gesf2(float a, float b) { return __gedf2(X(a), X(b)); }
int __unordsf2(float a, float b) { return __unorddf2(X(a), X(b)); }
#endif

#if 1
/* (the double comparisons keep their gcc names: gcc compiled library code, math.c etc., calls them) */
/* c68 passes the operands of a comparison by reference; c68fp.s turns the result into condition codes.
 * Result: <0, 0, >0 for a<b, a==b, a>b (unordered counts as greater). */
long fp_dfcmp(double *a, double *b) { int c = dcmp(*a, *b); return c == 2 ? 1 : c; }
long fp_sfcmp(float *a, float *b) { double x = X(*a), y = X(*b); return fp_dfcmp(&x, &y); }
/* post increment / decrement: by reference, returns the old value */
double fp_dfinc(double *p) { double o = *p; *p = fp_dfadd(o, fp_dfltodf(1)); return o; }
double fp_dfdec(double *p) { double o = *p; *p = fp_dfsub(o, fp_dfltodf(1)); return o; }
float fp_sfinc(float *p) { float o = *p; *p = fp_sfadd(o, fp_sfltosf(1)); return o; }
float fp_sfdec(float *p) { float o = *p; *p = fp_sfsub(o, fp_sfltosf(1)); return o; }
/* op= : address first, then the value; result is the new value */
double fp_asdfadd(double *p, double v) { return *p = fp_dfadd(*p, v); }
double fp_asdfsub(double *p, double v) { return *p = fp_dfsub(*p, v); }
double fp_asdfmul(double *p, double v) { return *p = fp_dfmul(*p, v); }
double fp_asdfdiv(double *p, double v) { return *p = fp_dfdiv(*p, v); }
float fp_assfadd(float *p, float v) { return *p = fp_sfadd(*p, v); }
float fp_assfsub(float *p, float v) { return *p = fp_sfsub(*p, v); }
float fp_assfmul(float *p, float v) { return *p = fp_sfmul(*p, v); }
float fp_assfdiv(float *p, float v) { return *p = fp_sfdiv(*p, v); }
#endif

