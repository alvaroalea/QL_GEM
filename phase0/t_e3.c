/* E3: MT.LPOLL / MT.RPOLL: ritmo del sondeo, 100 ciclos de enlazar/desenlazar */
#include <qdos.h>
#include <stdio.h>
volatile long ticks;
__asm__("	.text\n	.globl _poll_rtn\n_poll_rtn: addq.l #1,_ticks\n	rts\n");
extern void poll_rtn(void);
static QL_LINK_t lk;
int main(void){
    FILE *f=fopen("flp1_e3log","w");
    int i; long t0, a, b;
    lk.l_next=0; lk.l_rtn=poll_rtn;
    mt_lpoll(&lk);
    a=ticks; t0=mt_rclck(); while(mt_rclck()==t0); t0=mt_rclck(); a=ticks; while(mt_rclck()<t0+20); b=ticks;
    fprintf(f,"ticks en 20 s (desde un cambio de segundo): %ld\n",b-a);
    mt_rpoll(&lk);
    a=ticks; t0=mt_rclck(); while(mt_rclck()<t0+1); b=ticks;
    fprintf(f,"tras desenlazar, ticks en 1 s: %ld (esperado 0)\n",b-a);
    for(i=0;i<100;i++){
        lk.l_next=0; mt_lpoll(&lk);
        a=ticks; mt_susjb(-1,3,0);    /* 3 cuadros */
        mt_rpoll(&lk);
        b=ticks; if(b==a) fprintf(f,"ciclo %d: sin ticks\n",i);
    }
    fprintf(f,"100 ciclos ok, ticks=%ld\n",ticks);
    fclose(f);
    mt_frjob(mt_inf(0,0),0); return 0;
}
