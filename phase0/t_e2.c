/* E2: teclado. modo en flp1_e2cfg: a = canal de consola propio, b = stdin */
#include <qdos.h>
#include <stdio.h>
#include <stdlib.h>
int main(void){
    char mode='a'; FILE *c=fopen("flp1_e2cfg","r"); if(c){mode=fgetc(c);fclose(c);}
    FILE *f=fopen("flp1_e2log","w");
    chanid_t ch;
    QLRECT_t r={512,256,0,0};
    if(mode=='a'){ ch=io_open("con_512x256a0x0",0); }
    else ch=fgetchid(stdin);
    fprintf(f,"mode %c chan %lx\n",mode,(long)ch);
    long t0=mt_rclck(); int n=0; char b;
    while(mt_rclck()<t0+14){
        int e=io_fbyte(ch,0,&b);
        if(e==0){ fprintf(f,"%ld %02x\n",mt_rclck()-t0,(unsigned char)b); n++; }
        else if(e!=ERR_NC) fprintf(f,"err %d\n",e);
    }
    fprintf(f,"total %d\n",n);
    fclose(f);
    mt_frjob(mt_inf(0,0),0); return 0;
}
