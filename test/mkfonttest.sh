#!/bin/sh
# builds the test system whose GEM.PRG is test/fonttest.s (into DIR)
# usage: test/mkfonttest.sh DIR
set -e
cd "$(dirname "$0")/.."
D=$1
mkdir -p "$D"
vasmm68k_mot -quiet -Fbin -m68000 -o "$D/fonttest.bin" test/fonttest.s
python3 tools/mkprg.py "$D/fonttest.bin" "$D/FONTTEST.PRG"
python3 tools/gembuild.py --rom "${QLROM:-$HOME/kicad/QL_Ordago/ref/Minerva_1.98a1.bin}" \
    --build "$D" --no-extra --ram-fonts --gemprg "$D/FONTTEST.PRG" >/dev/null
