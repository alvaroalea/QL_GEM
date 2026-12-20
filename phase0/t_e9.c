/* E9: raton directo desde modo usuario. cfg flp1_e9cfg: q = QIMI, s = QIMSI */
#include <qdos.h>
#include <stdio.h>
#define R(a) (*(volatile unsigned char*)(a))
int main(void){
    char m='q'; FILE *c=fopen("flp1_e9cfg","r"), *f; long t0, n=0; int lb=-1, lm=-1;
    int x=0,y=0,btn=0,pk=0; unsigned char b[8]; int bi=0, v, st;
    if(c){m=fgetc(c);fclose(c);}
    f=fopen("flp1_e9log","w"); setvbuf(f,0,_IONBF,0); fprintf(f,"modo %c\n",m);
    t0=mt_rclck();
    while(mt_rclck()<t0+9){
        if(m=='q'){
            v=R(0x1BF9C); st=R(0x1BFBC);
            if(v!=lb){ fprintf(f,"botones=%02x\n",v); lb=v; }
            if(st&0x24){ /* paso X (bit2) o Y (bit5) */
                if(st&4)  x += (st&0x10)?1:-1;
                if(st&0x20) y += (st&1)?-1:1;
                n++; (void)R(0x1BFBE);            /* ack */
            }
        } else {
            st=R(0xFEDF);
            if(st&1){ b[bi++]=R(0xFEDD); (void)R(0xFEDE);
                if(bi==4){ int dx=b[1],dy=b[2]; if(b[0]&0x10)dx-=256; if(b[0]&0x20)dy-=256; x+=dx; y+=dy; btn=b[0]&7;
                    fprintf(f,"paquete %02x %02x %02x %02x\n",b[0],b[1],b[2],b[3]); bi=0; n++; } }
        }
    }
    fprintf(f,"pasos/paquetes=%ld x=%d y=%d\n",n,x,y); fclose(f);
    mt_frjob(mt_inf(0,0),0); return 0;
}
