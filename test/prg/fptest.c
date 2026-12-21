/* fptest.c - test of the floating point of libgem (fp.c, fp.s, m_*.c), compiled by c68 (int = 16 bits).
 * Writes the results to the file FPTEST_OUT (the host compares them with its own FPU: test/phase7.py).
 * Each result is 8 bytes (double) or 4 bytes + 4 of padding (float, long, int). */
#include <math.h>
#include <portab.h>
#include <osif.h>

double dv[6] = { 1.5, -2.25, 3.0e10, 1.0e-5, 7.0, 0.1 };
float fv[3] = { 1.5, -2.25, 0.1 };
long lv[3] = { 123456789L, -5L, 3000000000L };
int iv = 12345;
double out[25], ar[144];
long lo[10];

/* (in a function of its own: in this expression c68 emits the pop of the arguments of a previous call (pow) before popping a
 * temporary it pushed above them, and the result is wrong; it is not the floating point of libgem) */
cmps()
{
	return (iv < 20000) + 2 * (dv[0] > dv[1]) + 4 * (fv[0] > fv[1]);
}

main()
{
	int i, j, n;
	double a, b, c;
	float f, g;
	long h, hf;
	unsigned long u;

	n = 0;
	for (i = 0; i < 6; i++)
		for (j = 0; j < 6; j++) {
			a = dv[i]; b = dv[j];
			ar[n++] = a + b; ar[n++] = a - b; ar[n++] = a * b; ar[n++] = a / b;
		}
	h = 0;
	for (i = 0; i < 6; i++)
		for (j = 0; j < 6; j++)
			h = h * 3 + (dv[i] < dv[j]) + 2 * (dv[i] == dv[j]);   /* comparison */
	lo[0] = h;                                     /* (the host computes the same) */
	f = fv[0]; g = fv[1];
	lo[1] = *(long *) &f;
	f = fv[0] + fv[1]; lo[2] = *(long *) &f;
	f = fv[0] * fv[2]; lo[3] = *(long *) &f;
	f = fv[0] / fv[2]; lo[4] = *(long *) &f;
	a = dv[0]; a += dv[1]; a *= 2.0; a -= 1.0; a /= 3.0; out[0] = a; out[1] = a++; out[2] = a;
	a = lv[0]; out[3] = a; a = iv; out[4] = a; a = lv[1]; out[5] = a;
	a = -2.75; lo[5] = (long) a; a = 1.0e9 + 0.5; lo[6] = (long) a;
	u = 3000000000L; a = u; out[6] = a;
	a = fv[2]; out[7] = a; f = dv[5]; lo[7] = *(long *) &f;
	out[8] = sqrt(2.0); out[9] = sin(1.0); out[10] = cos(1.0); out[11] = exp(1.0); out[12] = log(10.0);
	out[13] = pow(2.0, 0.5); out[14] = atan(1.0); out[15] = floor(-2.5); out[16] = fabs(-3.0);
	out[17] = tan(0.5); out[18] = atan2(1.0, 2.0); out[19] = sinh(1.0); out[20] = fmod(10.5, 3.0);
	out[21] = log10(1000.0); out[22] = asin(0.5); out[23] = ldexp(1.0, 10); out[24] = pow(10.0, 3.0);
	lo[8] = cmps();
	{
		long fd;
		fd = dos_create("A:\\FPTEST.OUT", 0);
		if (fd >= 0) {
			dos_write((int) fd, (UWORD) 200, out);
			dos_write((int) fd, (UWORD) 40, lo);
			dos_write((int) fd, (UWORD) 1152, ar);
			dos_close((int) fd);
		}
	}
}
