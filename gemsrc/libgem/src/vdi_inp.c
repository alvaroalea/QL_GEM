/*	vdi_inp.c - libgem: input functions

	Written from the VDI binding of DRI (VDIBIND.A of the GEM development
	kit, read with tools/aobjdis.py): the same function codes, the same counts
	and the same arrays.
*/
#include "portab.h"
#include "machine.h"
#include "vdibind.h"

	WORD
vsin_mode(handle, dev_type, mode)
	WORD		handle, dev_type, mode;
{
	intin[0] = dev_type;
	intin[1] = mode;
	vdi_op(handle, 33, 0, 2, 0);
}


	WORD
vrq_locator(handle, initx, inity, xout, yout, term)
	WORD		handle, initx, inity;
	WORD		*xout, *yout, *term;
{
	ptsin[0] = initx;
	ptsin[1] = inity;
	vdi_op(handle, 28, 1, 0, 0);
	*xout = ptsout[0];
	*yout = ptsout[1];
	*term = intout[0];
}


	WORD
vsm_locator(handle, initx, inity, xout, yout, term)
	WORD		handle, initx, inity;
	WORD		*xout, *yout, *term;
{
	ptsin[0] = initx;
	ptsin[1] = inity;
	vdi_op(handle, 28, 1, 0, 0);
	*xout = ptsout[0];
	*yout = ptsout[1];
	*term = intout[0];
	return( (contrl[4] << 1) | contrl[2] );
}


	WORD
vrq_valuator(handle, val_in, val_out, term)
	WORD		handle, val_in;
	WORD		*val_out, *term;
{
	intin[0] = val_in;
	vdi_op(handle, 29, 0, 1, 0);
	*val_out = intout[0];
	*term = intout[1];
}


	WORD
vsm_valuator(handle, val_in, val_out, term, status)
	WORD		handle, val_in;
	WORD		*val_out, *term, *status;
{
	intin[0] = val_in;
	vdi_op(handle, 29, 0, 1, 0);
	*val_out = intout[0];
	*term = intout[1];
	*status = contrl[4];
}


	WORD
vrq_choice(handle, in_choice, out_choice)
	WORD		handle, in_choice;
	WORD		*out_choice;
{
	intin[0] = in_choice;
	vdi_op(handle, 30, 0, 1, 0);
	*out_choice = intout[0];
}


	WORD
vsm_choice(handle, choice)
	WORD		handle;
	WORD		*choice;
{
	vdi_op(handle, 30, 0, 0, 0);
	*choice = intout[0];
	return( contrl[4] );
}


	WORD
vrq_string(handle, length, echo_mode, echo_xy, string)
	WORD		handle, length, echo_mode;
	WORD		*echo_xy;
	BYTE		*string;
{
	WORD		i;

	intin[0] = length;
	intin[1] = echo_mode;
	pioff = echo_xy;
	vdi_op(handle, 31, echo_mode, 2, 0);
	for (i = 0; i < contrl[4]; i++)
	  *string++ = intout[i];
	*string = 0;
	vdi_reset();
}


	WORD
vsm_string(handle, length, echo_mode, echo_xy, string)
	WORD		handle, length, echo_mode;
	WORD		*echo_xy;
	BYTE		*string;
{
	WORD		i;

	intin[0] = length;
	intin[1] = echo_mode;
	pioff = echo_xy;
	vdi_op(handle, 31, echo_mode, 2, 0);
	for (i = 0; i < contrl[4]; i++)
	  *string++ = intout[i];
	*string = 0;
	vdi_reset();
	return( contrl[4] );
}
