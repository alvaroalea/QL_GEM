/*	vdi_ctrl.c - libgem: control functions

	Written from the VDI binding of DRI (VDIBIND.A of the GEM development
	kit, read with tools/aobjdis.py): the same function codes, the same counts
	and the same arrays.
*/
#include "portab.h"
#include "machine.h"
#include "vdibind.h"

	WORD
v_opnwk(work_in, handle, work_out)
	WORD		*work_in, *handle, *work_out;
{
	iioff = work_in;
	iooff = work_out;
	pooff = work_out + 45;
	vdi_op(0, 1, 0, 11, 0);
	*handle = contrl[6];
	vdi_reset();
}


	WORD
v_opnvwk(work_in, handle, work_out)
	WORD		*work_in, *handle, *work_out;
{
	iioff = work_in;
	iooff = work_out;
	pooff = work_out + 45;
	vdi_op(*handle, 100, 0, 11, 0);
	*handle = contrl[6];
	vdi_reset();
}


	WORD
v_clswk(handle)
	WORD		handle;
{
	vdi_op(handle, 2, 0, 0, 0);
}


	WORD
v_clsvwk(handle)
	WORD		handle;
{
	vdi_op(handle, 101, 0, 0, 0);
}


	WORD
v_clrwk(handle)
	WORD		handle;
{
	vdi_op(handle, 3, 0, 0, 0);
}


	WORD
v_updwk(handle)
	WORD		handle;
{
	vdi_op(handle, 4, 0, 0, 0);
}


	WORD
vst_load_fonts(handle, select)
	WORD		handle, select;
{
	vdi_op(handle, 119, 0, 0, 0);
	return( intout[0] );
}


	WORD
vst_unload_fonts(handle, select)
	WORD		handle, select;
{
	vdi_op(handle, 120, 0, 0, 0);
}


	WORD
vs_clip(handle, clip_flag, xy)
	WORD		handle, clip_flag;
	WORD		*xy;
{
	pioff = xy;
	intin[0] = clip_flag;
	vdi_op(handle, 129, 2, 1, 0);
	vdi_reset();
}


	WORD
vq_extnd(handle, owflag, work_out)
	WORD		handle, owflag;
	WORD		*work_out;
{
	iooff = work_out;
	pooff = work_out + 45;
	intin[0] = owflag;
	vdi_op(handle, 102, 0, 1, 0);
	vdi_reset();
}


	WORD
vs_color(handle, index, rgb)
	WORD		handle, index;
	WORD		*rgb;
{
	WORD		i;

	intin[0] = index;
	for (i = 1; i < 4; i++)
	  intin[i] = *rgb++;
	vdi_op(handle, 14, 0, 4, 0);
}


	WORD
v_meta_extents(handle, min_x, min_y, max_x, max_y)
	WORD		handle, min_x, min_y, max_x, max_y;
{
	ptsin[0] = min_x;
	ptsin[1] = min_y;
	ptsin[2] = max_x;
	ptsin[3] = max_y;
	vdi_op(handle, 5, 2, 0, 98);
}


	WORD
v_write_meta(handle, num_ints, ints, num_pts, pts)
	WORD		handle, num_ints;
	WORD		*ints;
	WORD		num_pts;
	WORD		*pts;
{
	iioff = ints;
	pioff = pts;
	vdi_op(handle, 5, num_pts, num_ints, 99);
	vdi_reset();
}


	WORD
vm_filename(handle, filename)
	WORD		handle;
	BYTE		*filename;
{
	vdi_op(handle, 5, 0, vdi_str(0, filename), 100);
}
