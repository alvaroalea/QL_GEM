/* E4: modo de pantalla: leer, pasar a modo 4, ventana completa, pintar directo, restaurar */
#include <qdos.h>
#include <stdio.h>
int main(void){
    FILE *f=fopen("flp1_e4log","w");
    short m=-1,tv=-1, m0;
    chanid_t ch;
    volatile unsigned short *s=(unsigned short*)0x20000;
    int i;
    mt_dmode(&m,&tv); m0=m; fprintf(f,"modo inicial %d tv %d\n",m,tv);
    m=0; tv=-1; mt_dmode(&m,&tv);
    m=-1; tv=-1; mt_dmode(&m,&tv); fprintf(f,"tras pedir 0: %d\n",m);
    ch=io_open("con_512x256a0x0",0);
    fprintf(f,"canal %lx\n",(long)ch);
    sd_clear(ch,-1);
    for(i=0;i<128*128;i++) s[i]=0xFFFF;      /* mitad superior en blanco directo */
    { long t0=mt_rclck(); while(mt_rclck()<t0+2); }
    sd_clear(ch,-1);
    io_close(ch);
    m=m0; tv=-1; mt_dmode(&m,&tv);
    m=-1; tv=-1; mt_dmode(&m,&tv); fprintf(f,"restaurado %d\n",m);
    fclose(f);
    mt_frjob(mt_inf(0,0),0); return 0;
}
