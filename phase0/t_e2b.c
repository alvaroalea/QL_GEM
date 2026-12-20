/* E2b: KEYROW por IPC: lee la fila 7 (shift/ctrl/alt) y mide cuantas lecturas caben por segundo */
#include <qdos.h>
#include <basic.h>
#include <stdio.h>
int main(void){
    FILE *f=fopen("flp1_e2blog","w");
    long t0=mt_rclck(), calls=0, tn; int last=-1, v;
    while((tn=mt_rclck())<t0+10){
        v=keyrow(7); calls++;
        if(v!=last){ fprintf(f,"%ld row7=%02x\n",tn-t0,v); last=v; }
    }
    fprintf(f,"calls in 10s: %ld\n",calls);
    fclose(f);
    mt_frjob(mt_inf(0,0),0); return 0;
}
