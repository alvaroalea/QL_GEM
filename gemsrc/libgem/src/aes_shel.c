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

					/* Shell Manager		*/
	WORD
shel_read(pcmd, ptail)
	LONG		pcmd, ptail;
{
	SH_PCMD = pcmd;
	SH_PTAIL = ptail;
	return( gem_if( SHEL_READ ) );
}


	WORD
shel_write(doex, isgr, iscr, pcmd, ptail)
	WORD		doex, isgr, iscr;
	LONG		pcmd, ptail;
{
	SH_DOEX = doex;
	SH_ISGR = isgr;
	SH_ISCR = iscr;
	SH_PCMD = pcmd;
	SH_PTAIL = ptail;
	return( gem_if( SHEL_WRITE ) );
}


	WORD
shel_get(pbuffer, len)
	LONG		pbuffer;
	WORD		len;
{
	SH_PBUFFER = pbuffer;
	SH_LEN = len;
	return( gem_if( SHEL_GET ) );
}


	WORD
shel_put(pdata, len)
	LONG		pdata;
	WORD		len;
{
	SH_PDATA = pdata;
	SH_LEN = len;
	return( gem_if( SHEL_PUT ) );
}



	WORD
shel_find(ppath)
	LONG		ppath;
{
	SH_PATH = ppath;
	return( gem_if( SHEL_FIND ) );
}


	WORD
shel_envrn(ppath, psrch)
	LONG		ppath;
	LONG		psrch;
{
	SH_PATH = ppath;
	SH_SRCH = psrch;
	return( gem_if( SHEL_ENVRN ) );
}


	WORD
shel_rdef(lpcmd, lpdir)
	LONG		lpcmd;
	LONG		lpdir;
{
	SH_LPCMD = lpcmd;
	SH_LPDIR = lpdir;
	return( gem_if( SHEL_RDEF ) );
}


	WORD
shel_wdef(lpcmd, lpdir)
	LONG		lpcmd;
	LONG		lpdir;
{
	SH_LPCMD = lpcmd;
	SH_LPDIR = lpdir;
	return( gem_if( SHEL_WDEF ) );
}
