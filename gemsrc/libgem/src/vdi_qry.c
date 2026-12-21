/*	vdi_qry.c - libgem: inquire functions

	Written from the VDI binding of DRI (VDIBIND.A of the GEM development
	kit, read with tools/aobjdis.py): the same function codes, the same counts
	and the same arrays.
*/
#include "portab.h"
#include "machine.h"
#include "vdibind.h"

	WORD
vq_color(handle, index, set_flag, rgb)
	WORD		handle, index, set_flag;
	WORD		*rgb;
{
	intin[0] = index;
	intin[1] = set_flag;
	vdi_op(handle, 26, 0, 2, 0);
	rgb[0] = intout[1];
	rgb[1] = intout[2];
	rgb[2] = intout[3];
}


	WORD
vql_attributes(handle, attributes)
	WORD		handle;
	WORD		*attributes;
{
	iooff = attributes;
	vdi_op(handle, 35, 0, 0, 0);
	vdi_reset();
	attributes[3] = ptsout[0];
}


	WORD
vqm_attributes(handle, attributes)
	WORD		handle;
	WORD		*attributes;
{
	iooff = attributes;
	vdi_op(handle, 36, 0, 0, 0);
	vdi_reset();
	attributes[3] = ptsout[1];
}


	WORD
vqf_attributes(handle, attributes)
	WORD		handle;
	WORD		*attributes;
{
	iooff = attributes;
	vdi_op(handle, 37, 0, 0, 0);
	vdi_reset();
}


	WORD
vqt_attributes(handle, attributes)
	WORD		handle;
	WORD		*attributes;
{
	iooff = attributes;
	pooff = attributes + 6;
	vdi_op(handle, 38, 0, 0, 0);
	vdi_reset();
}


	WORD
vqt_extent(handle, string, extent)
	WORD		handle;
	BYTE		*string;
	WORD		*extent;
{
	WORD		n;

	n = vdi_str(0, string);
	pooff = extent;
	vdi_op(handle, 116, 0, n, 0);
	vdi_reset();
}


	WORD
vqt_width(handle, character, cell_width, left_delta, right_delta)
	WORD		handle;
	BYTE		character;
	WORD		*cell_width, *left_delta, *right_delta;
{
	intin[0] = character;
	vdi_op(handle, 117, 0, 1, 0);
	*cell_width = ptsout[0];
	*left_delta = ptsout[2];
	*right_delta = ptsout[4];
	return( intout[0] );
}


	WORD
vqt_name(handle, element_num, name)
	WORD		handle, element_num;
	BYTE		*name;
{
	WORD		i;

	intin[0] = element_num;
	vdi_op(handle, 130, 0, 1, 0);
	for (i = 0; i < 32; i++)
	  name[i] = intout[i + 1];
	return( intout[0] );
}


	WORD
vqt_fontinfo(handle, minADE, maxADE, distances, maxwidth, effects)
	WORD		handle;
	WORD		*minADE, *maxADE, *distances, *maxwidth, *effects;
{
	vdi_op(handle, 131, 0, 0, 0);
	*minADE = intout[0];
	*maxADE = intout[1];
	*maxwidth = ptsout[0];
	distances[0] = ptsout[1];
	distances[1] = ptsout[3];
	distances[2] = ptsout[5];
	distances[3] = ptsout[7];
	distances[4] = ptsout[9];
	effects[0] = ptsout[2];
	effects[1] = ptsout[4];
	effects[2] = ptsout[6];
}


	WORD
vq_mouse(handle, status, px, py)
	WORD		handle;
	WORD		*status, *px, *py;
{
	vdi_op(handle, 124, 0, 0, 0);
	*status = intout[0];
	*px = ptsout[0];
	*py = ptsout[1];
}


	WORD
vq_key_s(handle, status)
	WORD		handle;
	WORD		*status;
{
	vdi_op(handle, 128, 0, 0, 0);
	*status = intout[0];
}


	WORD
vqin_mode(handle, dev_type, mode)
	WORD		handle, dev_type;
	WORD		*mode;
{
	intin[0] = dev_type;
	vdi_op(handle, 115, 0, 1, 0);
	*mode = intout[0];
}


	WORD
vq_cellarray(handle, xy, row_length, num_rows, el_used, rows_used, status, colors)
	WORD		handle;
	WORD		*xy;
	WORD		row_length, num_rows;
	WORD		*el_used, *rows_used, *status;
	WORD		*colors;
{
	pioff = xy;
	iooff = colors;
	contrl[7] = row_length;
	contrl[8] = num_rows;
	vdi_op(handle, 27, 2, 0, 0);
	*el_used = contrl[9];
	*rows_used = contrl[10];
	*status = contrl[11];
	vdi_reset();
}
