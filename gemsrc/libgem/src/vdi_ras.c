/*	vdi_ras.c - libgem: raster functions

	Written from the VDI binding of DRI (VDIBIND.A of the GEM development
	kit, read with tools/aobjdis.py): the same function codes, the same counts
	and the same arrays.
*/
#include "portab.h"
#include "machine.h"
#include "vdibind.h"

	WORD
vro_cpyfm(handle, wr_mode, xy, srcMFDB, desMFDB)
	WORD		handle, wr_mode;
	WORD		*xy;
	LONG		srcMFDB, desMFDB;
{
	intin[0] = wr_mode;
	i_ptr(srcMFDB);
	i_ptr2(desMFDB);
	pioff = xy;
	vdi_op(handle, 109, 4, 1, 0);
	vdi_reset();
}


	WORD
vrt_cpyfm(handle, wr_mode, xy, srcMFDB, desMFDB, index)
	WORD		handle, wr_mode;
	WORD		*xy;
	LONG		srcMFDB, desMFDB;
	WORD		*index;
{
	intin[0] = wr_mode;
	intin[1] = index[0];
	intin[2] = index[1];
	i_ptr(srcMFDB);
	i_ptr2(desMFDB);
	pioff = xy;
	vdi_op(handle, 121, 4, 3, 0);
	vdi_reset();
}


	WORD
vr_trnfm(handle, srcMFDB, desMFDB)
	WORD		handle;
	LONG		srcMFDB, desMFDB;
{
	i_ptr(srcMFDB);
	i_ptr2(desMFDB);
	vdi_op(handle, 110, 0, 0, 0);
}


	WORD
v_get_pixel(handle, x, y, pel, index)
	WORD		handle, x, y;
	WORD		*pel, *index;
{
	ptsin[0] = x;
	ptsin[1] = y;
	vdi_op(handle, 105, 1, 0, 0);
	*pel = intout[0];
	*index = intout[1];
}


	WORD
vex_timv(handle, tim_addr, old_addr, scale)
	WORD		handle;
	LONG		tim_addr, *old_addr;
	WORD		*scale;
{
	i_ptr(tim_addr);
	vdi_op(handle, 118, 0, 0, 0);
	m_lptr2(old_addr);
	*scale = intout[0];
}


	WORD
vex_butv(handle, usercode, savecode)
	WORD		handle;
	LONG		usercode, *savecode;
{
	i_ptr(usercode);
	vdi_op(handle, 125, 0, 0, 0);
	m_lptr2(savecode);
}


	WORD
vex_motv(handle, usercode, savecode)
	WORD		handle;
	LONG		usercode, *savecode;
{
	i_ptr(usercode);
	vdi_op(handle, 126, 0, 0, 0);
	m_lptr2(savecode);
}


	WORD
vex_curv(handle, usercode, savecode)
	WORD		handle;
	LONG		usercode, *savecode;
{
	i_ptr(usercode);
	vdi_op(handle, 127, 0, 0, 0);
	m_lptr2(savecode);
}


	WORD
vsc_form(handle, cur_form)
	WORD		handle;
	WORD		*cur_form;
{
	iioff = cur_form;
	vdi_op(handle, 111, 0, 37, 0);
	vdi_reset();
}


	WORD
v_show_c(handle, reset)
	WORD		handle, reset;
{
	intin[0] = reset;
	vdi_op(handle, 122, 0, 1, 0);
}


	WORD
v_hide_c(handle)
	WORD		handle;
{
	vdi_op(handle, 123, 0, 0, 0);
}
