/*	vdi_out.c - libgem: output functions (lines, markers, text, fill, GDP)

	Written from the VDI binding of DRI (VDIBIND.A of the GEM development
	kit, read with tools/aobjdis.py): the same function codes, the same counts
	and the same arrays.
*/
#include "portab.h"
#include "machine.h"
#include "vdibind.h"

	WORD
v_pline(handle, count, xy)
	WORD		handle, count;
	WORD		*xy;
{
	pioff = xy;
	vdi_op(handle, 6, count, 0, 0);
	vdi_reset();
}


	WORD
v_pmarker(handle, count, xy)
	WORD		handle, count;
	WORD		*xy;
{
	pioff = xy;
	vdi_op(handle, 7, count, 0, 0);
	vdi_reset();
}


	WORD
v_gtext(handle, x, y, string)
	WORD		handle, x, y;
	BYTE		*string;
{
	ptsin[0] = x;
	ptsin[1] = y;
	vdi_op(handle, 8, 1, vdi_str(0, string), 0);
}


	WORD
v_fillarea(handle, count, xy)
	WORD		handle, count;
	WORD		*xy;
{
	pioff = xy;
	vdi_op(handle, 9, count, 0, 0);
	vdi_reset();
}


	WORD
v_cellarray(handle, xy, row_length, el_per_row, num_rows, wr_mode, colors)
	WORD		handle;
	WORD		*xy;
	WORD		row_length, el_per_row, num_rows, wr_mode;
	WORD		*colors;
{
	iioff = colors;
	pioff = xy;
	contrl[7] = row_length;
	contrl[8] = el_per_row;
	contrl[9] = num_rows;
	contrl[10] = wr_mode;
	vdi_op(handle, 10, 2, row_length * num_rows, 0);
	vdi_reset();
}


	WORD
v_contourfill(handle, x, y, index)
	WORD		handle, x, y, index;
{
	intin[0] = index;
	ptsin[0] = x;
	ptsin[1] = y;
	vdi_op(handle, 103, 1, 1, 0);
}


	WORD
vr_recfl(handle, xy)
	WORD		handle;
	WORD		*xy;
{
	pioff = xy;
	vdi_op(handle, 114, 2, 0, 0);
	vdi_reset();
}


	WORD
v_bar(handle, xy)
	WORD		handle;
	WORD		*xy;
{
	pioff = xy;
	vdi_op(handle, 11, 2, 0, 1);
	vdi_reset();
}


	WORD
v_arc(handle, xc, yc, rad, sang, eang)
	WORD		handle, xc, yc, rad, sang, eang;
{
	WORD		i;

	ptsin[0] = xc;
	ptsin[1] = yc;
	for (i = 2; i < 6; i++)
	  ptsin[i] = 0;
	ptsin[6] = rad;
	ptsin[7] = 0;
	intin[0] = sang;
	intin[1] = eang;
	vdi_op(handle, 11, 4, 2, 2);
}


	WORD
v_pieslice(handle, xc, yc, rad, sang, eang)
	WORD		handle, xc, yc, rad, sang, eang;
{
	WORD		i;

	ptsin[0] = xc;
	ptsin[1] = yc;
	for (i = 2; i < 6; i++)
	  ptsin[i] = 0;
	ptsin[6] = rad;
	ptsin[7] = 0;
	intin[0] = sang;
	intin[1] = eang;
	vdi_op(handle, 11, 4, 2, 3);
}


	WORD
v_circle(handle, xc, yc, rad)
	WORD		handle, xc, yc, rad;
{
	ptsin[0] = xc;
	ptsin[1] = yc;
	ptsin[2] = 0;
	ptsin[3] = 0;
	ptsin[4] = rad;
	ptsin[5] = 0;
	vdi_op(handle, 11, 3, 0, 4);
}


	WORD
v_ellipse(handle, xc, yc, xrad, yrad)
	WORD		handle, xc, yc, xrad, yrad;
{
	ptsin[0] = xc;
	ptsin[1] = yc;
	ptsin[2] = xrad;
	ptsin[3] = yrad;
	vdi_op(handle, 11, 2, 0, 5);
}


	WORD
v_ellarc(handle, xc, yc, xrad, yrad, sang, eang)
	WORD		handle, xc, yc, xrad, yrad, sang, eang;
{
	ptsin[0] = xc;
	ptsin[1] = yc;
	ptsin[2] = xrad;
	ptsin[3] = yrad;
	intin[0] = sang;
	intin[1] = eang;
	vdi_op(handle, 11, 2, 2, 6);
}


	WORD
v_ellpie(handle, xc, yc, xrad, yrad, sang, eang)
	WORD		handle, xc, yc, xrad, yrad, sang, eang;
{
	ptsin[0] = xc;
	ptsin[1] = yc;
	ptsin[2] = xrad;
	ptsin[3] = yrad;
	intin[0] = sang;
	intin[1] = eang;
	vdi_op(handle, 11, 2, 2, 7);
}


	WORD
v_rbox(handle, xy)
	WORD		handle;
	WORD		*xy;
{
	pioff = xy;
	vdi_op(handle, 11, 2, 0, 8);
	vdi_reset();
}


	WORD
v_rfbox(handle, xy)
	WORD		handle;
	WORD		*xy;
{
	pioff = xy;
	vdi_op(handle, 11, 2, 0, 9);
	vdi_reset();
}


	WORD
v_justified(handle, x, y, string, length, word_space, char_space)
	WORD		handle, x, y;
	BYTE		*string;
	WORD		length, word_space, char_space;
{
	ptsin[0] = x;
	ptsin[1] = y;
	ptsin[2] = length;
	ptsin[3] = 0;
	intin[0] = word_space;
	intin[1] = char_space;
	vdi_op(handle, 11, 2, 2 + vdi_str(2, string), 10);
}


	WORD
v_bit_image(handle, filename, aspect, scaling, num_pts, xy)
	WORD		handle;
	BYTE		*filename;
	WORD		aspect, scaling, num_pts;
	WORD		*xy;
{
	WORD		i;

	for (i = 0; i < 4; i++)
	  ptsin[i] = xy[i];
	intin[0] = aspect;
	intin[1] = scaling;
	vdi_op(handle, 5, num_pts, 2 + vdi_str(2, filename), 23);
}
