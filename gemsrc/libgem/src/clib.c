/*	clib.c - libgem: the strings and the block copies of the libraries of
	DRI (OPTIMIZE.C of the GEM Desktop, CLIB). Only what GEM programs use.	*/
#include "portab.h"
#include "machine.h"

	BYTE
*strcpy(dst, src)
	REG BYTE	*dst, *src;
{
	BYTE		*d;

	d = dst;
	while ( (*dst++ = *src++) )
	  ;
	return( d );
}


	BYTE
*strcat(dst, src)
	REG BYTE	*dst, *src;
{
	BYTE		*d;

	d = dst;
	while ( *dst )
	  dst++;
	while ( (*dst++ = *src++) )
	  ;
	return( d );
}


	WORD
strlen(p)
	REG BYTE	*p;
{
	REG BYTE	*q;

	q = p;
	while ( *q )
	  q++;
	return( q - p );
}


	WORD
strcmp(a, b)
	REG BYTE	*a, *b;
{
	while ( *a && *a == *b )
	{
	  a++;
	  b++;
	}
	return( (UBYTE) *a - (UBYTE) *b );
}


	BYTE
*strncpy(dst, src, n)
	REG BYTE	*dst, *src;
	REG WORD	n;
{
	BYTE		*d;

	d = dst;
	while ( n > 0 && *src )
	{
	  *dst++ = *src++;
	  n--;
	}
	while ( n-- > 0 )
	  *dst++ = 0;
	return( d );
}


	BYTE
*strchr(s, c)
	REG BYTE	*s;
	REG WORD	c;
{
	do
	{
	  if ( *s == (BYTE) c )
	    return( s );
	} while ( *s++ );
	return( 0 );
}


	BYTE
*strrchr(s, c)
	REG BYTE	*s;
	REG WORD	c;
{
	BYTE		*r;

	r = 0;
	do
	{
	  if ( *s == (BYTE) c )
	    r = s;
	} while ( *s++ );
	return( r );
}


/*	LBCOPY(dst, src, n): n bytes, also if they overlap	*/

	BYTE
LBCOPY(dst, src, n)
	REG BYTE	*dst, *src;
	REG UWORD	n;
{
	if ( dst <= src )
	  while ( n-- )
	    *dst++ = *src++;
	else
	{
	  dst += n;
	  src += n;
	  while ( n-- )
	    *--dst = *--src;
	}
}


/*	LWCOPY(dst, src, n): n words	*/

	WORD
LWCOPY(dst, src, n)
	REG WORD	*dst, *src;
	REG UWORD	n;
{
	if ( dst <= src )
	  while ( n-- )
	    *dst++ = *src++;
	else
	{
	  dst += n;
	  src += n;
	  while ( n-- )
	    *--dst = *--src;
	}
}


/*	LSTCPY(dst, src): a string	*/

	WORD
LSTCPY(dst, src)
	REG BYTE	*dst, *src;
{
	while ( (*dst++ = *src++) )
	  ;
}


/*	LBWMOV(dst, src): the bytes of a string to words, up to the NUL	*/

	WORD
LBWMOV(dst, src)
	REG WORD	*dst;
	REG BYTE	*src;
{
	while ( (*dst++ = (UBYTE) *src++) )
	  ;
}
