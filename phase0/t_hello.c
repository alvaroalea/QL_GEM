#include <qdos.h>
#include <stdio.h>
int main(void){
    FILE *f=fopen("flp1_log","w");
    if(f){fprintf(f,"hello from job %ld\n",(long)mt_inf(0,0)); fclose(f);}
    return 0;
}
