/*	vdi_esc.c - libgem: escape functions (alpha cursor, printer)

	Written from the VDI binding of DRI (VDIBIND.A of the GEM development
	kit, read with tools/aobjdis.py): the same function codes, the same counts
	and the same arrays.
*/
#include "portab.h"
#include "machine.h"
#include "vdibind.h"

	WORD
vq_chcells(handle, rows, columns)
	WORD		handle;
	WORD		*rows, *columns;
{
	vdi_op(handle, 5, 0, 0, 1);
	*rows = intout[0];
	*columns = intout[1];
}


	WORD
v_exit_cur(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 2);
}


	WORD
v_enter_cur(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 3);
}


	WORD
v_curup(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 4);
}


	WORD
v_curdown(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 5);
}


	WORD
v_curright(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 6);
}


	WORD
v_curleft(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 7);
}


	WORD
v_curhome(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 8);
}


	WORD
v_eeos(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 9);
}


	WORD
v_eeol(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 10);
}


	WORD
vs_curaddress(handle, row, column)
	WORD		handle, row, column;
{
	intin[0] = row;
	intin[1] = column;
	vdi_op(handle, 5, 0, 2, 11);
}


	WORD
v_curtext(handle, string)
	WORD		handle;
	BYTE		*string;
{
	vdi_op(handle, 5, 0, vdi_str(0, string), 12);
}


	WORD
v_rvon(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 13);
}


	WORD
v_rvoff(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 14);
}


	WORD
vq_curaddress(handle, row, column)
	WORD		handle;
	WORD		*row, *column;
{
	vdi_op(handle, 5, 0, 0, 15);
	*row = intout[0];
	*column = intout[1];
}


	WORD
vq_tabstatus(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 16);
	return( intout[0] );
}


	WORD
v_hardcopy(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 17);
}


	WORD
v_dspcur(handle, x, y)
	WORD		handle, x, y;
{
	ptsin[0] = x;
	ptsin[1] = y;
	vdi_op(handle, 5, 1, 0, 18);
}


	WORD
v_rmcur(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 19);
}


	WORD
v_form_adv(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 20);
}


	WORD
v_output_window(handle, xy)
	WORD		handle;
	WORD		*xy;
{
	pioff = xy;
	vdi_op(handle, 5, 2, 0, 21);
	vdi_reset();
}


	WORD
v_clear_disp_list(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 22);
}


	WORD
vs_palette(handle, palette)
	WORD		handle, palette;
{
	intin[0] = palette;
	vdi_op(handle, 5, 0, 1, 60);
	return( intout[0] );
}


	WORD
vqp_error(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 96);
	return( intout[0] );
}


	WORD
vqp_films(handle, names)
	WORD		handle;
	BYTE		*names;
{
	WORD		i;

	vdi_op(handle, 5, 0, 0, 91);
	for (i = 0; i < contrl[4]; i++)
	  names[i] = intout[i];
}


	WORD
vqp_state(handle, port, filmnum, lightness, interlace, planes, indexes)
	WORD		handle;
	WORD		*port, *filmnum, *lightness, *interlace, *planes;
	WORD		*indexes;
{
	WORD		i;

	vdi_op(handle, 5, 0, 0, 92);
	*port = intout[0];
	*filmnum = intout[1];
	*lightness = intout[2];
	*interlace = intout[3];
	*planes = intout[4];
	for (i = 5; i < contrl[4]; i++)
	  *indexes++ = intout[i];
}


	WORD
vsp_state(handle, port, filmnum, lightness, interlace, planes, indexes)
	WORD		handle, port, filmnum, lightness, interlace, planes;
	WORD		*indexes;
{
	WORD		i;

	intin[0] = port;
	intin[1] = filmnum;
	intin[2] = lightness;
	intin[3] = interlace;
	intin[4] = planes;
	for (i = 5; i < 20; i++)
	  intin[i] = *indexes++;
	vdi_op(handle, 5, 0, 20, 93);
}


	WORD
vsp_save(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 94);
}


	WORD
vsp_message(handle)
	WORD		handle;
{
	vdi_op(handle, 5, 0, 0, 95);
}
