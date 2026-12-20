#include <qdos.h>
#include <stdio.h>
int main(void){
    long t0=mt_rclck(), t;
    while((t=mt_rclck())<t0+3) ;
    FILE *f=fopen("flp1_e1log","w");
    fprintf(f,"job %ld start %ld end %ld\n",(long)mt_inf(0,0),t0,t); fclose(f);
    mt_frjob(mt_inf(0,0),0); return 0;
}
