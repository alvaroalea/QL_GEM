/*	libgem: the AES bindings of GEM, from the GEMBIND.C of the GEM Desktop 2.3
 *	(Digital Research, kit/gem3src/.../DESKTOP/DISK1OF3/GEMBIND.C; GPL, Caldera 1999).
 *	That file is split here by manager, one module each, so a program only links
 *	the ones it uses. The text of the functions is the original one.
 *	The only changes: the includes, aesvars.h for the shared arrays, and gem()
 *	(the call of the AES) that is in rtl.s: it has no trap, it goes through the
 *	system table of the QDOS port.
 */
#include "portab.h"
#include "machine.h"
#include "taddr.h"
#include "obdefs.h"
#include "gembind.h"
#include "aesvars.h"

					/* Process Manager		*/
	WORD
proc_create(ibegaddr, isize, isswap, isgem, onum)
	LONG		ibegaddr, isize;
	WORD		isswap, isgem;
	WORD		*onum;
{
	WORD	ret;

	PR_IBEGADDR = ibegaddr;
	PR_ISIZE = isize;
	PR_ISSWAP = isswap;
	PR_ISGEM = isgem;
	ret = gem_if(PROC_CREATE);
	*onum = PR_ONUM;
	return(ret);
}

	WORD
proc_run(proc_num, isgraf, isover, pcmd, ptail)
	WORD		proc_num;
	WORD		isgraf, isover;
	LONG		pcmd, ptail;
{
	PR_NUM = proc_num;
	PR_ISGRAF = isgraf;
	PR_ISOVER = isover;
	PR_PCMD = pcmd;
	PR_PTAIL = ptail;
	return( gem_if(PROC_RUN) );
}

	WORD
proc_delete(proc_num)
	WORD		proc_num;
{
	PR_NUM = proc_num;
	return( gem_if(PROC_DELETE) );
}

	WORD
proc_info(num, oisswap, oisgem, obegaddr, ocsize, oendmem, ossize, ointtbl)
	WORD		num;
	WORD		*oisswap;
	WORD		*oisgem;
	LONG		*obegaddr;
	LONG		*ocsize;
	LONG		*oendmem;
	LONG		*ossize;
	LONG		*ointtbl;
{
	WORD		ret;

	PR_NUM = num;
	AOUT_LEN = 5;
	ret = gem_if(PROC_INFO);
	AOUT_LEN = 0;
	*oisswap = PR_OISSWAP;
	*oisgem = PR_OISGEM;
	*obegaddr = PR_OBEGADDR;
	*ocsize = PR_OCSIZE;
	*oendmem = PR_OENDMEM;
	*ossize = PR_OSSIZE;
	*ointtbl = PR_OITBL;
	return(ret);
}

	LONG
proc_malloc(csize, adrcsize)
	LONG		csize;
	LONG		*adrcsize;
{
	PR_IASIZE = csize;
	AOUT_LEN = 2;
	gem_if(PROC_MALLOC);	
	*adrcsize = PR_OCSIZE;
	AOUT_LEN = 0;
	return(PR_OBEGADDR);
}

	WORD
proc_switch(pid)
	WORD		pid;
{
	PR_NUM = pid;
	return(gem_if(PROC_SWITCH));
}


	WORD
proc_shrink(pid)
	WORD		pid;
{
	PR_NUM = pid;
	return(gem_if(PROC_SHRINK));
}
