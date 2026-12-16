# qlemu - test harness (Musashi 68000 core, see musashi/readme.txt)
CC ?= gcc
CFLAGS = -O2 -Wall -Wno-unused-function -Wno-unused-variable -Wno-format-overflow -Imusashi
MUSASHI = musashi/m68kcpu.c musashi/m68kdasm.c musashi/m68kops.c musashi/softfloat/softfloat.c

qlemu: qlemu.c $(MUSASHI) musashi/m68kops.h
	$(CC) $(CFLAGS) -o $@ qlemu.c $(MUSASHI) -lm

musashi/m68kops.c musashi/m68kops.h: musashi/m68kmake.c musashi/m68k_in.c
	$(CC) -o musashi/m68kmake musashi/m68kmake.c
	cd musashi && ./m68kmake

clean:
	rm -f qlemu musashi/m68kmake musashi/m68kops.c musashi/m68kops.h
