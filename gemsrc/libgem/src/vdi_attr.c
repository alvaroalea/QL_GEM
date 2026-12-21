/*	vdi_attr.c - libgem: attribute functions

	Written from the VDI binding of DRI (VDIBIND.A of the GEM development
	kit, read with tools/aobjdis.py): the same function codes, the same counts
	and the same arrays.
*/
#include "portab.h"
#include "machine.h"
#include "vdibind.h"

	WORD
vswr_mode(handle, mode)
	WORD		handle, mode;
{
	intin[0] = mode;
	vdi_op(handle, 32, 0, 1, 0);
	return( intout[0] );
}


	WORD
vsl_type(handle, style)
	WORD		handle, style;
{
	intin[0] = style;
	vdi_op(handle, 15, 0, 1, 0);
	return( intout[0] );
}


	WORD
vsl_udsty(handle, pattern)
	WORD		handle, pattern;
{
	intin[0] = pattern;
	vdi_op(handle, 113, 0, 1, 0);
}


	WORD
vsl_width(handle, width)
	WORD		handle, width;
{
	ptsin[0] = width;
	ptsin[1] = 0;
	vdi_op(handle, 16, 1, 0, 0);
	return( ptsout[0] );
}


	WORD
vsl_color(handle, color_index)
	WORD		handle, color_index;
{
	intin[0] = color_index;
	vdi_op(handle, 17, 0, 1, 0);
	return( intout[0] );
}


	WORD
vsl_ends(handle, beg_style, end_style)
	WORD		handle, beg_style, end_style;
{
	intin[0] = beg_style;
	intin[1] = end_style;
	vdi_op(handle, 108, 0, 2, 0);
}


	WORD
vsm_type(handle, symbol)
	WORD		handle, symbol;
{
	intin[0] = symbol;
	vdi_op(handle, 18, 0, 1, 0);
	return( intout[0] );
}


	WORD
vsm_height(handle, height)
	WORD		handle, height;
{
	ptsin[0] = 0;
	ptsin[1] = height;
	vdi_op(handle, 19, 1, 0, 0);
	return( ptsout[1] );
}


	WORD
vsm_color(handle, color_index)
	WORD		handle, color_index;
{
	intin[0] = color_index;
	vdi_op(handle, 20, 0, 1, 0);
	return( intout[0] );
}


	WORD
vst_height(handle, height, char_width, char_height, cell_width, cell_height)
	WORD		handle, height;
	WORD		*char_width, *char_height, *cell_width, *cell_height;
{
	ptsin[0] = 0;
	ptsin[1] = height;
	vdi_op(handle, 12, 1, 0, 0);
	*char_width = ptsout[0];
	*char_height = ptsout[1];
	*cell_width = ptsout[2];
	*cell_height = ptsout[3];
}


	WORD
vst_point(handle, point, char_width, char_height, cell_width, cell_height)
	WORD		handle, point;
	WORD		*char_width, *char_height, *cell_width, *cell_height;
{
	intin[0] = point;
	vdi_op(handle, 107, 0, 1, 0);
	*char_width = ptsout[0];
	*char_height = ptsout[1];
	*cell_width = ptsout[2];
	*cell_height = ptsout[3];
	return( intout[0] );
}


	WORD
vst_rotation(handle, angle)
	WORD		handle, angle;
{
	intin[0] = angle;
	vdi_op(handle, 13, 0, 1, 0);
	return( intout[0] );
}


	WORD
vst_font(handle, font)
	WORD		handle, font;
{
	intin[0] = font;
	vdi_op(handle, 21, 0, 1, 0);
	return( intout[0] );
}


	WORD
vst_color(handle, color_index)
	WORD		handle, color_index;
{
	intin[0] = color_index;
	vdi_op(handle, 22, 0, 1, 0);
	return( intout[0] );
}


	WORD
vst_effects(handle, effect)
	WORD		handle, effect;
{
	intin[0] = effect;
	vdi_op(handle, 106, 0, 1, 0);
	return( intout[0] );
}


	WORD
vst_alignment(handle, hor_in, vert_in, hor_out, vert_out)
	WORD		handle, hor_in, vert_in;
	WORD		*hor_out, *vert_out;
{
	intin[0] = hor_in;
	intin[1] = vert_in;
	vdi_op(handle, 39, 0, 2, 0);
	*hor_out = intout[0];
	*vert_out = intout[1];
}


	WORD
vsf_interior(handle, style)
	WORD		handle, style;
{
	intin[0] = style;
	vdi_op(handle, 23, 0, 1, 0);
	return( intout[0] );
}


	WORD
vsf_style(handle, style_index)
	WORD		handle, style_index;
{
	intin[0] = style_index;
	vdi_op(handle, 24, 0, 1, 0);
	return( intout[0] );
}


	WORD
vsf_color(handle, color_index)
	WORD		handle, color_index;
{
	intin[0] = color_index;
	vdi_op(handle, 25, 0, 1, 0);
	return( intout[0] );
}


	WORD
vsf_perimeter(handle, per_vis)
	WORD		handle, per_vis;
{
	intin[0] = per_vis;
	vdi_op(handle, 104, 0, 1, 0);
	return( intout[0] );
}


	WORD
vsf_udpat(handle, fill_pat, planes)
	WORD		handle;
	WORD		*fill_pat;
	WORD		planes;
{
	iioff = fill_pat;
	vdi_op(handle, 112, 0, planes * 16, 0);
	vdi_reset();
}
