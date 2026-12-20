/* E11: dejar residente un manejador minimo del QIMI (bloque del heap comun propiedad del job 0) y salir */
#include <qdos.h>
#include <stdio.h>
#include <string.h>
int main(void){
    FILE *f=fopen("flp1_e11log","w"); long got; unsigned char *p;
    static const unsigned char code[]={0x4A,0x39,0x00,0x01,0xBF,0xBE,0x4E,0x75};  /* tst.b $1BFBE ; rts */
    setvbuf(f,0,_IONBF,0);
    p=(unsigned char*)mt_alchp(16,&got,0);
    fprintf(f,"alchp=%p got=%ld\n",(void*)p,got);
    memset(p,0,16); memcpy(p+8,code,8);
    *(long*)(p+0)=0; *(long*)(p+4)=(long)(p+8);
    mt_lxint((QL_LINK_t*)p);
    (void)*(volatile unsigned char*)0x1BFBE;     /* habilita el QIMI */
    fprintf(f,"enlazado y saliendo\n");
    mt_frjob(mt_inf(0,0),0); return 0;
}
