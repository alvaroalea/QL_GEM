/*	vdi_vars.c - libgem: the arrays of the VDI for the programs that do not
	define them (the programs of the kit of DRI do: see vdi_core.c)	*/
#include "portab.h"
#include "machine.h"
#include "vdibind.h"

GLOBAL WORD	contrl[12];
GLOBAL WORD	intin[C_IN];
GLOBAL WORD	ptsin[P_IN];
GLOBAL WORD	intout[C_IN];
GLOBAL WORD	ptsout[C_IN];
