/* E12: deteccion del raton sin efectos secundarios: lee $FEDF (QIMSI estado), $1BF9C, $1BFBC (QIMI) */
#include <qdos.h>
#include <stdio.h>
#define R(a) (*(volatile unsigned char*)(a))
int main(void){
    FILE *f=fopen("flp1_e12log","w"); int i;
    for(i=0;i<3;i++){ fprintf(f,"FEDF=%02x 1BF9C=%02x 1BFBC=%02x FEDE?no\n",R(0xFEDF),R(0x1BF9C),R(0x1BFBC)); }
    fclose(f); mt_frjob(mt_inf(0,0),0); return 0;
}
