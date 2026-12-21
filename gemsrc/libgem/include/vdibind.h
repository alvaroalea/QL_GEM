/*	vdibind.h - the VDI binding of libgem

	The functions of the VDI (v_*, vs_*, vq_*, vr_*, vro_*, vrt_*, vex_*)
	are in src/vdi_*.c. Like the binding of DRI (VDIBIND.A of the GEM
	development kit) they fill the arrays contrl, intin, ptsin and call vdi();
	the arrays that the VDI reads or writes are four pointers (iioff, pioff,
	iooff, pooff) that a function points to the arrays of its caller to avoid
	copying them, and puts back when it ends.
*/
#ifndef VDIBIND_H
#define VDIBIND_H

typedef struct vdipbstr			/* the parameter block of the VDI */
{
	WORD	*pb_contrl;
	WORD	*pb_intin;
	WORD	*pb_ptsin;
	WORD	*pb_intout;
	WORD	*pb_ptsout;
} VDIPB;

#define C_IN	128
#define P_IN	256

EXTERN WORD	contrl[12];
EXTERN WORD	intin[C_IN];
EXTERN WORD	ptsin[P_IN];
EXTERN WORD	intout[C_IN];
EXTERN WORD	ptsout[C_IN];
EXTERN VDIPB	vdipb;

#define iioff	vdipb.pb_intin
#define pioff	vdipb.pb_ptsin
#define iooff	vdipb.pb_intout
#define pooff	vdipb.pb_ptsout

EXTERN WORD	vdi();			/* trap to the VDI with vdipb */
EXTERN WORD	vdi_op();		/* fill contrl and call vdi() */
EXTERN WORD	vdi_str();		/* copy a string to intin */
EXTERN WORD	vdi_reset();		/* the pointers back to the arrays */
EXTERN VOID	i_ptr();		/* a pointer to contrl[7..8] */
EXTERN VOID	i_ptr2();		/* a pointer to contrl[9..10] */
EXTERN VOID	m_lptr2();		/* contrl[9..10] to a long */

#endif
