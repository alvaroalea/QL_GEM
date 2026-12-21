/*	vdi_math.c - libgem: the arithmetic of the VDI library of DRI (VDIBIND.A:
	muldiv.o, smuldiv.o, umuldiv.o, veclen.o). In 16 bit words the original
	took a 32 bit product; here it is done in LONG, and gives the same results
	where the original did not overflow.	*/
#include "portab.h"
#include "machine.h"

/*	(m1 * m2) / d1 rounded to the nearest, for signed or unsigned words (the
	original of each is a different function)	*/

	WORD
mul_div(m1, m2, d1)
	WORD		m1, m2, d1;
{
	LONG		q;

	q = ((LONG) m1 * 2 * m2) / d1;
	q = (q < 0) ? q - 1 : q + 1;
	return( (WORD) (q / 2) );
}


	WORD
smul_div(m1, m2, d1)
	WORD		m1, m2, d1;
{
	LONG		p, q, r, d, s;

	s = 1;
	p = (LONG) m1 * m2;
	if (p < 0)
	{
	  s = -s;
	  p = -p;
	}
	d = d1;
	if (d < 0)
	{
	  s = -s;
	  d = -d;
	}
	q = p / d;
	r = p - q * d;
	if (r * 2 >= d)
	  q++;
	return( (WORD) (q * s) );
}


	UWORD
umul_div(m1, m2, d1)
	UWORD		m1, m2, d1;
{
	ULONG		q;

	q = ((ULONG) m1 * 2 * m2) / d1;
	return( (UWORD) ((q + 1) / 2) );
}


/*	the integer square root of dx * dx + dy * dy (the integer part)	*/

	WORD
vec_len(dx, dy)
	WORD		dx, dy;
{
	ULONG		n, lo, hi, mid;

	n = (LONG) dx * dx + (LONG) dy * dy;
	if (n == 0)
	  return( 0 );
	lo = 0;
	hi = 46341;			/* 46341 * 46341 > 2 ** 31 */
	while ( hi - lo > 1 )
	{
	  mid = (lo + hi) / 2;
	  if ( mid * mid <= n )
	    lo = mid;
	  else
	    hi = mid;
	}
	return( (WORD) lo );
}


/*	the names in capitals are the same functions (VDIBIND.A has both)	*/

	WORD
MUL_DIV(m1, m2, d1)
	WORD		m1, m2, d1;
{
	return( mul_div(m1, m2, d1) );
}


	WORD
SMUL_DIV(m1, m2, d1)
	WORD		m1, m2, d1;
{
	return( smul_div(m1, m2, d1) );
}


	UWORD
UMUL_DIV(m1, m2, d1)
	UWORD		m1, m2, d1;
{
	return( umul_div(m1, m2, d1) );
}
