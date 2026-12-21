/* quitapp.c - test program (phase 8): as DESKTOP_APP it starts the AES session, waits 0.4 s,
 * asks the AES to end (shel_write doex=0) and ends (appl_exit): a whole boot/exit cycle of GEM (loader, platform, VDI, AES, fonts, RSC). */
#include <portab.h>
#include <machine.h>
#include <obdefs.h>
#include <gembind.h>

main()
{
	appl_init();
	evnt_timer(400, 0);
	shel_write(0, 1, 1, "", "");		/* doex = 0: the AES does not start the shell again, it ends */
	appl_exit();
}
