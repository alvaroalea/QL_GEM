#!/bin/sh
# Builds the test disk and runs every GEM test script in the emulator.
# usage: test/run_tests.sh   (after tools/gembuild.py)
set -e
cd "$(dirname "$0")/.."
ROM=${QLROM:-$HOME/kicad/QL_Ordago/ref/Minerva_1.98a1.bin}
TCROM=${TCROM:-$HOME/kicad/QL_Ordago/ref/trumpcard_versions/tc219_src/tc219_bin}
make -s -C emu
python3 tools/fatimg.py new test/fat.img README.md=README.TXT \
    gemport/gem/HELLO.APP=HELLO.APP >/dev/null
fail=0
for t in test/gem*.txt; do
    sed "s|TCROM|$TCROM|" "$t" > test/.script
    if ./emu/qlemu "$ROM" build/gem_bin test/.script > "${t%.txt}.log" 2>&1 \
       && grep -q 'RESULT: OK' "${t%.txt}.log"; then
        echo "PASS $t"
    else
        echo "FAIL $t (see ${t%.txt}.log)"; fail=1
    fi
done
rm -f test/.script
exit $fail
