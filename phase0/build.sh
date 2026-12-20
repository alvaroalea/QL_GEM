#!/bin/sh
# uso: build.sh prueba   (compila t_<prueba>.c -> disk/<prueba>, ejecutable QDOS con XTcc)
# El indice de libc.a de la cadena no resuelve algunos simbolos: se fuerzan con -u
# (ranlib sobre una copia hace que ld se caiga con otros programas).
cd "$(dirname "$0")"
export PATH=$HOME/qdos-gcc16/bin:$PATH
U=""
for s in .GXLMUL .GXULDIV .GXULREM __MT_IPCOM __FS_FLUSH __FS_POS __IO_SBYTE __MT_ALCHP __MT_RECHP __MT_ALLOC; do U="$U -Wl,-u,$s"; done
qdos-gcc -O1 -o disk/$1 t_$1.c $U
