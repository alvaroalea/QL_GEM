# GEM (GEMDOS + AES + Desktop) for the Sinclair QL + Trump Card + QICT OS card
#   make        build build/gem_boot.img (QDOS boot disk), gem_sys.img (GEM),
#               gem_dev.img and gem_dev2.img (C development), gem_extra.img
#   make dist   copy the disks to dist/
#   make test   run the emulator test suite (test/run_tests.sh)
QLROM ?= $(HOME)/kicad/QL_Ordago/ref/Minerva_1.98a1.bin
QLANG ?= en                     # language of FONDO.APP: en or es

all:
	python3 tools/getkit.py
	python3 tools/gembuild.py --rom $(QLROM) --lang $(QLANG)
	python3 tools/gemdisks.py build

# the disks to hand out (see dist/README.TXT)
dist: all
	mkdir -p dist
	cp build/gem_boot.img build/gem_sys.img build/gem_dev.img build/gem_dev2.img dist/
	-cp build/gem_extra.img dist/

test: all
	QLROM=$(QLROM) sh test/run_tests.sh

clean:
	rm -rf build test/*.img test/*.log
	$(MAKE) -C emu clean
