# GEM (GEMDOS + AES + Desktop) for the Sinclair QL + Trump Card
#   make        build build/gem_boot.img (QDOS boot disk), gem_sys.img (GEM),
#               gem_dev.img and gem_dev2.img (C development), gem_extra.img
#   make dist   copy the disks to dist/
#   make test   run the emulator test suite (test/run_tests.sh)
#   make dri-check  assemble gemsrc/dri/ (commented sources of DESKTOP.APP,
#               COMMAND.PRG and GEM.PRG) and compare with gemport/gem/
#   make dri    write gemsrc/dri/ again from the binaries (downloads the GEM/3
#               sources to kit/gem3src)
QLROM ?= $(HOME)/kicad/QL_Ordago/ref/Minerva_1.98a1.bin
QLANG ?= en                     # language of FONDO.APP: en or es

# GEM on QDOS (no QICT card, no GEMDOS): build/q/gemql/ (flp1 for sQLux) and
# build/q/gemql.img (QDOS 720K floppy). See GENonQDOS.md
ql:
	python3 tools/qbuild.py
	python3 tools/qdisk.py

all:
	python3 tools/getkit.py
	python3 tools/gembuild.py --rom $(QLROM) --lang $(QLANG)
	python3 tools/gemdisks.py build

# the disks to hand out (see dist/README.TXT)
dist: all
	mkdir -p dist
	cp build/gem_boot.img build/gem_sys.img build/gem_dev.img build/gem_dev2.img dist/
	-cp build/gem_extra.img dist/

dri-check:
	python3 tools/gemdri.py check

dri:
	python3 tools/getkit.py --gemsrc
	python3 tools/gemdri.py gen

test: all
	QLROM=$(QLROM) sh test/run_tests.sh

clean:
	rm -rf build test/*.img test/*.log
	$(MAKE) -C emu clean
