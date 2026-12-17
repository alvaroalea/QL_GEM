GEM FOR THE SINCLAIR QL - C DEVELOPMENT DISK 1
==============================================
Digital Research's C compiler, assembler and linker for the 68000, with the
C runtime and the GEM bindings (GEMPORT kit, GPL v2, see LICENSE.TXT of the
GEM disk). Disk 2 has the rest of the tools and DOODLE's source.

Put this disk in B: and run COMMAND.PRG (Desktop: C: window, COMMAND.PRG).
The intermediate files go to B:, the result to C: (RAM disk, it is lost
when you switch off: copy what you want to keep to a disk).

  B:

A console program (TEST.C):

  cp68 test.c test.i
  c068 test.i test.1 test.2 test.3 -f
  c168 test.1 test.2 test.s
  as68 -l -u -s b: test.s
  lo68 -r -u_nofloat -o c:test.rel s.o test.o clib
  relmod c:test.rel c:test.prg
  c:test

A GEM program (HELLO.C: same first four lines with hello instead of test):

  as68 -l -u -s b: cryslib.s                         (only once)
  lo68 -r -o c:hello.rel cryslib.o apstart.o hello.o aesbind.a vdibind.a large.o gemdosif.o
  relmod c:hello.rel c:hello.app

(the result is the same 8883 bytes as HELLO.APP). The C: drive has only
64K free: delete the .REL when it is done. printf of floats needs LIBF.A
instead of -u_nofloat.
