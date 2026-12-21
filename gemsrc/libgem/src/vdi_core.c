/*	vdi_core.c - libgem: the arrays and the call of the VDI

	The arrays (contrl, intin, ptsin, intout, ptsout) belong to the program in
	the library of DRI (hello.c and doodle.c define them): vdi_vars.c has them
	for the programs that do not, and the linker (tools/mkgem.py) only takes it then.

	The VDI is called with the address of a block of 5 pointers (contrl,
	intin, ptsin, intout, ptsout) in d1 and the function code $73 in d0
	(trap #2 in GEM; here a call through the system table, see rtl.s).
*/
#include "portab.h"
#include "machine.h"
#include "vdibind.h"

GLOBAL VDIPB	vdipb = { contrl, intin, ptsin, intout, ptsout };

EXTERN WORD	gsx_trap();		/* in rtl.s */

	WORD
vdi()
{
	return( gsx_trap(&vdipb) );
}


/*	contrl[0] = op, [1] = number of points in, [3] = number of words in,
	[5] = sub-function, [6] = workstation handle; then the call	*/

	WORD
vdi_op(handle, op, np, ni, sub)
	WORD		handle, op, np, ni, sub;
{
	contrl[0] = op;
	contrl[1] = np;
	contrl[3] = ni;
	contrl[5] = sub;
	contrl[6] = handle;
	return( vdi() );
}


/*	the characters of a string, one per word, from intin[first]; the
	number of words used (the NUL is not counted)	*/

	WORD
vdi_str(first, str)
	WORD		first;
	BYTE		*str;
{
	WORD		*p;

	p = &intin[first];
	while ( *str )
	  *p++ = *str++;
	return( p - &intin[first] );
}


	WORD
vdi_reset()
{
	iioff = intin;
	pioff = ptsin;
	iooff = intout;
	pooff = ptsout;
}


	VOID
i_ptr(p)
	LONG		p;
{
	*((LONG *) &contrl[7]) = p;
}


	VOID
i_ptr2(p)
	LONG		p;
{
	*((LONG *) &contrl[9]) = p;
}


	VOID
m_lptr2(p)
	LONG		*p;
{
	*p = *((LONG *) &contrl[9]);
}
