/* E5: leer directorios por QDOS (IO.OPEN modo 4 + IO.FSTRG de 64 bytes) */
#include <qdos.h>
#include <stdio.h>
#include <string.h>
static FILE *f;
static void dump(const char *dev){
    unsigned char e[64]; chanid_t ch; int n=0, r;
    ch=io_open(dev,4);
    fprintf(f,"--- %s canal %lx\n",dev,(long)ch);
    if(ch<0) return;
    for(;;){
        r=io_fstrg(ch,-1,e,64);
        if(r<0 && r!=ERR_NC && r!=ERR_EF) { fprintf(f,"err %d\n",r); break; }
        if(r==ERR_EF || (r>=0&&r<64)) { fprintf(f,"fin (r=%d)\n",r); break; }
        { long len=(e[0]<<24)|(e[1]<<16)|(e[2]<<8)|e[3]; int nl=(e[14]<<8)|e[15];
          long up=(e[0x34]<<24)|(e[0x35]<<16)|(e[0x36]<<8)|e[0x37];
          char nm[40]; if(nl>36)nl=36; memcpy(nm,e+16,nl); nm[nl]=0;
          fprintf(f,"len=%ld acc=%d type=%d namelen=%d name='%s' upd=%ld\n",len,e[4],e[5],nl,nm,up); }
        if(++n>40) break;
    }
    io_close(ch);
}
int main(void){
    short x=0;
    f=fopen("flp1_e5log","w");
    dump("flp1_"); dump("flp1_games_"); dump("flp1_games_sub_"); dump("ram1_"); dump("flp2_"); dump("flp1_nonexist_");
    fclose(f);
    mt_frjob(mt_inf(0,0),0); return 0;
}
