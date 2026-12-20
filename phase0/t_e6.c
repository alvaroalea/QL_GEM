/* E6: FS.MDINF, FS.RENAME, crear/borrar, MT.FREE, MT.ALCHP/RECHP, FS.HEADR/POSAB */
#include <qdos.h>
#include <stdio.h>
#include <string.h>
static FILE *f;
static void qs(unsigned char *d,const char *s){ int n=strlen(s); d[0]=0; d[1]=n; memcpy(d+2,s,n); }
int main(void){
    chanid_t ch; int r; short fr=-1,gd=-1; char name[48];
    unsigned char o[64],n[64]; char *p; long sz;
    f=fopen("flp1_e6log","w");
    fprintf(f,"mt_free=%ld\n",mt_free());
    ch=io_open("flp1_",4);
    r=fs_mdinf(ch,-1,name,&fr,&gd);
    fprintf(f,"mdinf r=%d name='%.10s' libres=%d buenos=%d\n",r,name+2,fr,gd);
    io_close(ch);
    /* crear fichero, escribir, posicionar, leer */
    ch=io_open("flp1_e6tmp_a",2);       /* 2 = nuevo (sobrescribe?) */
    fprintf(f,"crear e6tmp_a: %lx\n",(long)ch);
    if(ch>=0){ r=io_sstrg(ch,-1,"0123456789",10); fprintf(f,"sstrg %d\n",r);
        { unsigned long pos=3; r=fs_posab(ch,-1,&pos); fprintf(f,"posab r=%d pos=%lu\n",r,pos);
          char b[8]; r=io_fstrg(ch,-1,b,4); fprintf(f,"fstrg r=%d '%.4s'\n",r,b); }
        { unsigned char h[64]; r=fs_headr(ch,-1,h,64); fprintf(f,"headr r=%d len=%ld\n",r,(long)((h[0]<<24)|(h[1]<<16)|(h[2]<<8)|h[3])); }
        io_close(ch); }
    /* rename con cadenas C y con cadenas QL */
    r=fs_rename("flp1_e6tmp_a","flp1_e6tmp_b"); fprintf(f,"rename (C) r=%d\n",r);
    qs(o,"flp1_e6tmp_b"); qs(n,"flp1_e6tmp_c");
    r=fs_rename(o,n); fprintf(f,"rename (QLSTR) r=%d\n",r);
    ch=io_open("flp1_e6tmp_c",1); fprintf(f,"abrir c: %lx\n",(long)ch); if(ch>=0) io_close(ch);
    ch=io_open("flp1_e6tmp_b",1); fprintf(f,"abrir b: %lx\n",(long)ch); if(ch>=0) io_close(ch);
    ch=io_open("flp1_e6tmp_a",1); fprintf(f,"abrir a: %lx\n",(long)ch); if(ch>=0) io_close(ch);
    /* crear fichero dentro de subdirectorio existente y en uno inexistente */
    ch=io_open("flp1_games_e6new",2); fprintf(f,"crear en games_: %lx\n",(long)ch); if(ch>=0) io_close(ch);
    ch=io_open("flp1_nodir_e6new",2); fprintf(f,"crear en nodir_: %lx\n",(long)ch); if(ch>=0) io_close(ch);
    /* borrar */
    r=io_delete("flp1_e6tmp_c"); fprintf(f,"delete c r=%d\n",r);
    r=io_delete("flp1_e6tmp_c"); fprintf(f,"delete c otra vez r=%d\n",r);
    r=io_delete("flp1_games_e6new"); fprintf(f,"delete games_e6new r=%d\n",r);
    /* heap comun */
    { long got; p=mt_alchp(100000,&got,-1); fprintf(f,"alchp 100000: %p got=%ld\n",p,got); if(p) mt_rechp(p); }
    fprintf(f,"mt_free al final=%ld\n",mt_free());
    fclose(f);
    mt_frjob(mt_inf(0,0),0); return 0;
}
