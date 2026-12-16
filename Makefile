# GEM (GEMDOS + AES + Desktop) for the Sinclair QL + Trump Card + QICT OS card
#   make        build build/gem_boot.img (QDOS boot disk) and build/gem_sys.img
#   make test   run the emulator test suite (test/run_tests.sh)
QLROM ?= $(HOME)/kicad/QL_Ordago/ref/Minerva_1.98a1.bin

all:
	python3 tools/gembuild.py --rom $(QLROM)

test: all
	QLROM=$(QLROM) sh test/run_tests.sh

clean:
	rm -rf build test/*.img test/*.log
	$(MAKE) -C emu clean
