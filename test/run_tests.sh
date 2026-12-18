#!/bin/sh
# Builds the test disk and runs every GEM test script in the emulator.
# usage: test/run_tests.sh   (after tools/gembuild.py)
set -e
cd "$(dirname "$0")/.."
ROM=${QLROM:-$HOME/kicad/QL_Ordago/ref/Minerva_1.98a1.bin}
TCROM=${TCROM:-$HOME/kicad/QL_Ordago/ref/trumpcard_versions/tc219_src/tc219_bin}
make -s -C emu
# the commented sources of the DRI binaries must assemble to the same files
python3 tools/gemdri.py check
# the system as it is without apps/ (the tests count on the files of C:)
REF=build/ref
python3 tools/gembuild.py --rom "$ROM" --build "$REF" --no-extra >/dev/null
python3 tools/fatimg.py new test/fat.img README.md=README.TXT \
    gemport/gem/HELLO.APP=HELLO.APP >/dev/null
# system whose GEM.PRG is test/fonttest.s (scripts that mention FTDIR)
FT=build/fonttest
sh test/mkfonttest.sh "$FT"
# system whose GEM.PRG is COMMAND.PRG (scripts that mention CMDDIR) and the
# disks of the distribution
CMD=build/cmdtest
python3 tools/gembuild.py --rom "$ROM" --build "$CMD" --no-extra \
    --gemprg gemport/gem/COMMAND.PRG >/dev/null
python3 tools/gemdisks.py "$REF" >/dev/null
# system whose desktop is FONDO.APP (scripts that mention SHDIR)
SH=build/fondotest
python3 tools/gembuild.py --rom "$ROM" --build "$SH" --no-extra --shell fondo \
    --lang en >/dev/null
# systems whose desktop is one of the games (MINESDIR, KLONDIKEDIR, FREECELLDIR)
for g in mines klondike freecell notepad; do
    python3 tools/gembuild.py --rom "$ROM" --build "build/game_$g" --no-extra \
        --shell $g --lang en >/dev/null
done
fail=0
for t in test/gem*.txt; do
    sed "s|TCROM|$TCROM|; s|FTDIR|$FT|g; s|CMDDIR|$CMD|g; s|SHDIR|$SH|g; s|MINESDIR|build/game_mines|g; s|KLONDIKEDIR|build/game_klondike|g; s|FREECELLDIR|build/game_freecell|g; s|NOTEPADDIR|build/game_notepad|g; s|build/gem_|$REF/gem_|g" "$t" > test/.script
    bin=$REF/gem_bin
    grep -q FTDIR "$t" && bin=$FT/gem_bin
    grep -q CMDDIR "$t" && bin=$CMD/gem_bin
    grep -q SHDIR "$t" && bin=$SH/gem_bin
    for g in mines klondike freecell notepad; do
        G=$(echo $g | tr a-z A-Z)
        grep -q "${G}DIR" "$t" && bin=build/game_$g/gem_bin
    done
    if ./emu/qlemu "$ROM" "$bin" test/.script > "${t%.txt}.log" 2>&1 \
       && grep -q 'RESULT: OK' "${t%.txt}.log"; then
        echo "PASS $t"
    else
        echo "FAIL $t (see ${t%.txt}.log)"; fail=1
    fi
done
rm -f test/.script
exit $fail
