# GEM (AES + Desktop) on QDOS for the Sinclair QL: no GEMDOS, no QICT card.
# See GENonQDOS.md
#   make ql         build build/q/gemql/ (the files, as flp1 for sQLux) and
#                   build/q/gemql.img (QDOS 720K floppy) and
#                   build/q/gemql_win.win (hard disk image, boot win1_)
#   make test       the phase tests (sQLux, JS and Minerva 1.98): test/phase2..9.py
#   make dri-check  assemble gemsrc/dri/ (commented sources of the DRI programs)
#                   and compare with gemport/gem/
#   make dri        write gemsrc/dri/ again from the binaries (downloads the GEM/3
#                   sources to kit/gem3src)
QLROM ?= $(HOME)/kicad/QL_Ordago/ref/Minerva_1.98a1.bin

ql:
	python3 tools/qbuild.py
	python3 tools/qdisk.py
	python3 tools/qdisk.py --boot win1_ --win 8 --name gemql_win

dri-check:
	python3 tools/gemdri.py check

dri:
	python3 tools/getkit.py --gemsrc
	python3 tools/gemdri.py gen

test: ql dri-check
	for p in 2 3 4 5 6 7 8 9; do for r in js min; do python3 test/phase$$p.py $$r || exit 1; done; done

clean:
	rm -rf build
