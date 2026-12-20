#!/bin/sh
# Crea los ficheros de prueba de disk/ (subdirectorios y nombres largos) que usan E5-E7.
cd "$(dirname "$0")"
mkdir -p disk/games/sub
echo a > disk/games/pong_prg
echo b > disk/games/sub/x_txt
printf 'hello' > disk/Notes_Txt
printf 'x' > disk/a_very_long_filename_of_thirty_six_chr
