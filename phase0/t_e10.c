/* E10: QIMI por interrupcion externa enlazada con MT.LXINT: el manejador acumula pasos y confirma */
#include <qdos.h>
#include <stdio.h>
volatile long xs, ys, nint; volatile unsigned char btn=0xff;
__asm__("	.text\n	.globl _xint_rtn\n"
"_xint_rtn:\n"
"	move.b	$1BFBC,d0\n"
"	move.b	$1BF9C,d1\n"
"	move.b	d1,_btn\n"
"	addq.l	#1,_nint\n"
"	btst	#2,d0\n	beq	xdone\n"
"	btst	#4,d0\n	beq	xneg\n	addq.l	#1,_xs\n	bra	xdone\n"
"xneg:	subq.l	#1,_xs\n"
"xdone:	btst	#5,d0\n	beq	ydone\n"
"	btst	#0,d0\n	beq	ydown\n	subq.l	#1,_ys\n	bra	ydone\n"
"ydown:	addq.l	#1,_ys\n"
"ydone:	tst.b	$1BFBE\n"
"	rts\n");
extern void xint_rtn(void);
static QL_LINK_t lk;
int main(void){
    FILE *f=fopen("flp1_e10log","w"); long t0; unsigned char lb=0xff;
    setvbuf(f,0,_IONBF,0);
    lk.l_next=0; lk.l_rtn=xint_rtn;
    fprintf(f,"enlazando\n");
    mt_lxint(&lk);
    (void)*(volatile unsigned char*)0x1BFBE;      /* habilita */
    fprintf(f,"enlazado\n");
    t0=mt_rclck();
    while(mt_rclck()<t0+9){ if(btn!=lb){ fprintf(f,"botones=%02x\n",btn); lb=btn; } }
    mt_rxint(&lk);
    fprintf(f,"interrupciones=%ld x=%ld y=%ld\n",nint,xs,ys);
    mt_frjob(mt_inf(0,0),0); return 0;
}
