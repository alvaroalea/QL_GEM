/* crash9.c - test program (phase 9): an AES application that fails. CRASH=1 divides by zero,
 * 2 reads a word at an odd address (address error), 3 runs data (illegal instruction),
 * 4 an infinite loop is not a CPU exception (not tested). Built three times by qbuild.py. */
#include <portab.h>
#include <machine.h>
#include <obdefs.h>
#include <gembind.h>

WORD zero = 0, one = 100;
UWORD ill = 0x4AFC;			/* ILLEGAL */
WORD *odd;

main()
{
	WORD x;

	appl_init();
	evnt_timer(1500, 0);
#if CRASH == 1
	x = one / zero;
#endif
#if CRASH == 2
	odd = (WORD *)((char *)&one + 1);
	x = *odd;
#endif
#if CRASH == 3
	((void (*)())&ill)();
#endif
	appl_exit();
}
