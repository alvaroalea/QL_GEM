/* E8: argumentos del EXEC y comportamiento ante instrucciones privilegiadas / direccion impar.
   modo en flp1_e8cfg: 0 = solo argv, 1 = move sr,d0, 2 = ori #0,sr, 3 = palabra en direccion impar, 4 = stop, 5 = rte */
#include <qdos.h>
#include <stdio.h>
int main(int argc,char**argv){
    char m='0'; FILE *c=fopen("flp1_e8cfg","r"); FILE *f; int i; volatile unsigned short *p; unsigned short v;
    if(c){m=fgetc(c);fclose(c);}
    f=fopen("flp1_e8log","w");
    fprintf(f,"argc=%d",argc); for(i=0;i<argc;i++) fprintf(f," [%s]",argv[i]); fprintf(f,"\nmodo %c\n",m); fflush(f); fclose(f);
    f=fopen("flp1_e8log","a");
    switch(m){
    case '1': { unsigned short s; __asm__ volatile("move.w sr,d0\n move.w d0,%0":"=m"(s)::"d0"); fprintf(f,"move sr,d0 ok sr=%04x\n",s); } break;
    case '2': __asm__ volatile("ori.w #0,sr":::"cc"); fprintf(f,"ori #0,sr sobrevivio\n"); break;
    case '3': p=(volatile unsigned short*)((char*)&v+1); v=*(volatile unsigned short*)(0x30001); fprintf(f,"lectura impar ok\n"); break;
    case '4': __asm__ volatile("stop #0"); fprintf(f,"stop sobrevivio\n"); break;
    case '5': __asm__ volatile("rte"); fprintf(f,"rte sobrevivio\n"); break;
    }
    fprintf(f,"fin\n"); fclose(f);
    mt_frjob(mt_inf(0,0),0); return 0;
}
