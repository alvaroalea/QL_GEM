/*	dosbind.c - libgem: the DOS library of DRI on GEMDOS

	The dos_* functions that the GEM programs of DRI (doodle.c, rcs...) call:
	one function of the GEMDOS each, through gemdos() (rtl.s), that leaves in
	DOS_ERR 0 or 1 and in DOS_AX the function or the error. The results are the
	ones of the original (read from the disassembly of RCS and DOODLE): the
	open, create, read, write... return what the GEMDOS returns; alloc returns 0
	with DOS_ERR set if there is no memory; sfirst, snext and mkdir return 1 if
	all went well. On QDOS the GEMDOS is QOS (src/qos.s): the names are QOS names,
	"FLP1_DIR_NAME_EXT" (GENonQDOS.md).
*/
#include "portab.h"
#include "machine.h"

EXTERN LONG	gemdos();

EXTERN UWORD	DOS_ERR;		/* in gemdos.s */
EXTERN UWORD	DOS_AX;

	WORD
dos_open(pname, access)
	BYTE		*pname;
	WORD		access;
{
	LONG		h;

	h = gemdos(0x3d, pname, access);
	if ( DOS_ERR )
	  return( 0 );
	return( (WORD) h );
}


	WORD
dos_create(pname, attr)
	BYTE		*pname;
	WORD		attr;
{
	return( (WORD) gemdos(0x3c, pname, attr) );
}


	WORD
dos_close(handle)
	WORD		handle;
{
	return( (WORD) gemdos(0x3e, handle) );
}


	LONG
dos_read(handle, cnt, pbuffer)
	WORD		handle;
	UWORD		cnt;
	BYTE		*pbuffer;
{
	return( gemdos(0x3f, handle, (LONG) cnt, pbuffer) );
}


	LONG
dos_write(handle, cnt, pbuffer)
	WORD		handle;
	UWORD		cnt;
	BYTE		*pbuffer;
{
	return( gemdos(0x40, handle, (LONG) cnt, pbuffer) );
}


	LONG
dos_lseek(handle, mode, offset)
	WORD		handle, mode;
	LONG		offset;
{
	return( gemdos(0x42, offset, handle, mode) );
}


	WORD
dos_delete(pname)
	BYTE		*pname;
{
	return( (WORD) gemdos(0x41, pname) );
}


	WORD
dos_rename(pold, pnew)
	BYTE		*pold, *pnew;
{
	return( (WORD) gemdos(0x56, 0, pold, pnew) );
}


	LONG
dos_alloc(nbytes)
	LONG		nbytes;
{
	LONG		p;

	p = gemdos(0x48, nbytes);
	if ( p == 0 )
	  DOS_ERR = 1;
	return( p );
}


	WORD
dos_free(maddr)
	LONG		maddr;
{
	return( (WORD) gemdos(0x49, maddr) );
}


	WORD
dos_gdrv()
{
	return( (WORD) gemdos(0x19) );
}


	WORD
dos_sdrv(newdrv)
	WORD		newdrv;
{
	return( (WORD) gemdos(0x0e, newdrv) );
}


/*	the current directory of the drive (1 = A:) without the first "\"	*/

	WORD
dos_gdir(drive, pdrvpath)
	WORD		drive;
	BYTE		*pdrvpath;
{
	WORD		err;
	BYTE		*s, *d;

	err = (WORD) gemdos(0x47, pdrvpath, drive);
	if ( *pdrvpath == '\\' )
	{
	  d = pdrvpath;
	  s = pdrvpath + 1;
	  while ( (*d++ = *s++) )
	    ;
	}
	return( err );
}


	WORD
dos_chdir(pdrvpath)
	BYTE		*pdrvpath;
{
	return( (WORD) gemdos(0x3b, pdrvpath) );
}


	WORD
dos_mkdir(ppath)
	BYTE		*ppath;
{
	gemdos(0x39, ppath);
	return( DOS_ERR ? 0 : 1 );
}


	WORD
dos_rmdir(ppath)
	BYTE		*ppath;
{
	gemdos(0x3a, ppath);
	return( DOS_ERR ? 0 : 1 );
}


	WORD
dos_sdta(ldta)
	LONG		ldta;
{
	return( (WORD) gemdos(0x1a, ldta) );
}


	WORD
dos_sfirst(pspec, attr)
	BYTE		*pspec;
	WORD		attr;
{
	return( gemdos(0x4e, pspec, attr) == 0 ? 1 : 0 );
}


	WORD
dos_snext()
{
	return( gemdos(0x4f) == 0 ? 1 : 0 );
}
