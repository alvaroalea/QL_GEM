/* E7: batería sobre un dispositivo: directorio, MDINF, crear/renombrar/borrar, nombres largos.
   Prefijo del dispositivo en dev1_e7cfg (p. ej. mdv1_). Log en dev1_e7log */
#include <qdos.h>
#include <stdio.h>
#include <string.h>
static FILE *f; static char P[16];
static char nm[64];
static char *N(const char *s){ strcpy(nm,P); strcat(nm,s); return nm; }
static void dump(const char *sub){
    unsigned char e[64]; chanid_t ch; int n=0, r; char full[64]; strcpy(full,P); strcat(full,sub);
    ch=io_open(full,4);
    fprintf(f,"--- dir '%s' canal %lx\n",full,(long)ch);
    if(ch<0) return;
    for(;;){
        r=io_fstrg(ch,-1,e,64);
        if(r<64 && r!=-10 && r>=0){ fprintf(f,"corto %d\n",r); break; }
        if(r<0){ fprintf(f,"fin r=%d\n",r); break; }
        { long len=((long)e[0]<<24)|(e[1]<<16)|(e[2]<<8)|e[3]; int nl=(e[14]<<8)|e[15]; char b[40];
          long up=((long)e[0x34]<<24)|(e[0x35]<<16)|(e[0x36]<<8)|e[0x37];
          if(nl>36)nl=36; memcpy(b,e+16,nl); b[nl]=0;
          fprintf(f,"len=%ld acc=%d type=%d '%s' upd=%ld\n",len,e[4],e[5],b,up); }
        if(++n>40) break;
    }
    io_close(ch);
}
int main(void){
    chanid_t ch; int r; short fr=-1,gd=-1; char mn[48]; FILE *c=fopen("dev1_e7cfg","r");
    if(!c){ mt_frjob(mt_inf(0,0),0); return 1; }
    fgets(P,15,c); fclose(c); P[strcspn(P,"\r\n")]=0;
    f=fopen("dev1_e7log","w");
    fprintf(f,"prefijo '%s'\n",P);
    dump("");
    ch=io_open(N(""),4); memset(mn,0,48);
    r=fs_mdinf(ch,-1,mn,&fr,&gd); fprintf(f,"mdinf r=%d medio='%.10s' libres=%d buenos=%d\n",r,mn+2,fr,gd); io_close(ch);
    ch=io_open(N("e7a"),2); fprintf(f,"crear e7a: %lx\n",(long)ch);
    if(ch>=0){ r=io_sstrg(ch,-1,"0123456789",10); fprintf(f,"sstrg %d\n",r); io_close(ch); }
    r=fs_rename(N("e7a"),N("e7b")); fprintf(f,"rename a->b (nombre completo) r=%d\n",r);
    ch=io_open(N("e7b"),1); fprintf(f,"  abrir e7b tras rename completo: %lx\n",(long)ch); if(ch>=0) io_close(ch);
    r=fs_rename(N("e7a"),"e7b"); fprintf(f,"rename a->b (sin dispositivo) r=%d\n",r);
    ch=io_open(N("e7b"),1); fprintf(f,"abrir e7b: %lx\n",(long)ch); if(ch>=0) io_close(ch);
    ch=io_open(N("e7a"),1); fprintf(f,"abrir e7a (debe fallar): %lx\n",(long)ch); if(ch>=0) io_close(ch);
    ch=io_open(N("sub_e7c"),2); fprintf(f,"crear sub_e7c (sin dir): %lx\n",(long)ch); if(ch>=0) io_close(ch);
    ch=io_open(N("This_Name_Is_Exactly_36_Characters"),2); fprintf(f,"crear 34-35 chars: %lx\n",(long)ch); if(ch>=0) io_close(ch);
    ch=io_open(N("This_Name_Is_Longer_Than_Thirty_Six_Chars"),2); fprintf(f,"crear 41 chars: %lx\n",(long)ch); if(ch>=0) io_close(ch);
    dump("");
    r=io_delete(N("e7b")); fprintf(f,"delete e7b r=%d\n",r);
    r=io_delete(N("sub_e7c")); fprintf(f,"delete sub_e7c r=%d\n",r);
    r=io_delete(N("This_Name_Is_Exactly_36_Characters")); fprintf(f,"delete 34-35 r=%d\n",r);
    r=io_delete(N("This_Name_Is_Longer_Than_Thirty_Six_Chars")); fprintf(f,"delete 41 r=%d\n",r);
    r=io_delete(N("This_Name_Is_Longer_Than_Thirty_Six_Chars")); fprintf(f,"delete 41 again r=%d\n",r);
    fprintf(f,"mt_free=%ld\n",mt_free());
    fclose(f);
    mt_frjob(mt_inf(0,0),0); return 0;
}
