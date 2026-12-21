#!/usr/bin/env python3
"""
gemdri.py - the commented sources of the Digital Research binaries of GEMPORT
            (DESKTOP.APP, COMMAND.PRG, GEM.PRG) in gemsrc/dri/

  gemdri.py check    assembles gemsrc/dri/*.s (tools/prgbuild.py) and compares
                     the result byte by byte with gemport/gem/ (default)
  gemdri.py gen      writes gemsrc/dri/ again from the binaries (tools/prgdis.py)
                     with names and comments of the GEM/3 C sources: needs
                     `tools/getkit.py --gemsrc` first

The three programs come only as binaries in the GEMPORT kit. The sources here
are a disassembly: they assemble (vasm) to the identical files, with the symbol
table and the relocation table. Names, comments and constants come from the
symbol tables, from the strings of the programs, from the C sources of GEM/3
(Caldera, GPL v2) and from the documentation of GEMDOS/AES/VDI.
"""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DRI = os.path.join(ROOT, 'gemsrc', 'dri')
BIN = os.path.join(ROOT, 'gemport', 'gem')
CSRC = os.path.join(ROOT, 'kit', 'gem3src')

APPS = os.path.join(ROOT, 'gemport', 'apps')
PROGRAMS = [          # name, file, C sources (tools/gemcsrc.py), directory of the file
    ('desktop', 'DESKTOP.APP', 'desktop', BIN),
    ('command', 'COMMAND.PRG', '', BIN),
    ('gem', 'GEM.PRG', 'aes', BIN),
    # the example programs of the kit: sources for GEM on QDOS (tools/qpatch.py)
    ('date', 'DATE.PRG', '', APPS),
    ('time', 'TIME.PRG', '', APPS),
    ('size68', 'SIZE68.PRG', '', APPS),
    ('rcs', 'RCS.PRG', '', APPS),
]

DESCR = {
    'desktop': '''\
DESKTOP.APP - the GEM Desktop, the application that GEM starts first.

Shows the drives and folders in windows and the files as icons; opens, copies,
deletes and formats; shows information on files, folders and disks;
installs applications and documents; sets the preferences (DESKTOP.INF);
starts the programs (through the shell manager of the AES). Its menus and
dialogs are in DESKTOP.RSC.

It is a GEM application: everything goes through AES (trap #2, d0 = $c8) and
VDI (trap #2, d0 = $73) and through GEMDOS (trap #1).

Layout (the banners "=== NAME.C ===" show the modules in the order in which
they are in the binary; the 8086 link order is DESKTOP.INP of the GEM/3 sources):
  - the C startup: Mshrink, the AES entry (_crystal), the GEMDOS entry
  - the C runtime of Digital Research (lmul, ldiv)
  - the modules DESKTOP, DESKSUPP, DESKRSRC, DESKAPP, DESKACT, DESKFUN,
    DESKDIR, DESKINF, DESKINS, DESKWIN, DESKOBJ, DESKFPD, DESKPRO, DESKIF,
    DESKGRAF, DESKGSX
  - the bindings: GEMBIND (AES), GSX2/DESKGSX (VDI), GEMDOS
  - the library routines (OPTIMIZE, LONGASM, RTLASM: strings, block moves)
  - the data (strings, tables of the menus and of the icons)
  - the bss (the global variables of the desktop, G is the big one)

The names of the functions come from the symbol table (cut to 8 characters)
completed with the C sources of the GEM/3 Desktop (DESKTOP/ of gemfull.zip).
The 68000 version of GEMPORT is an older Desktop than the C sources that
Caldera released (v3.13, for the 8086): the functions that exist in both have
the same logic, but a function can be called differently or have other
locals; what could not be checked against the code is not written.''',
    'command': '''\
COMMAND.PRG - the command interpreter of GEMDOS ("Command v0.38 8/16/85 LTG").

The CLI of the GEMPORT kit: it reads lines (or a .BAT file) and runs
internal commands (CAT/TYPE, CD, CHMOD, CLS, COPY, DIR/LS, ERR, EXIT, INIT,
MD, MOVE, PAUSE, PRGERR, NOWRAP, PATH, REM/ECHO, REN, RD, RM/DEL/ERA, ...; the
help text of every one is among the strings of the data segment) or loads a
.PRG/.APP/.BAT from the current path. It is the program from which the C
tools of the development disks are run. It talks to GEMDOS (trap #1) and to
the BIOS (trap #13).

There are no sources of COMMAND in the kit (only the object COMMAND.O of OEM/4
and this binary). The symbol table has the debug symbols of the C compiler:
the names of the functions (`~~name`) and of their parameters and locals
(`~name`, with the offset from a6), which are used in the comments.''',
    'gem': '''\
GEM.PRG - the AES (Application Environment Services) of GEM.

The kernel of the GUI: loads GEM.RSC, opens the screen through the VDI
(GSX), starts the Desktop and then it is a cooperative
multitasking kernel for the applications and desk accessories: the
dispatcher with its processes (PD, UDA), the event manager (keyboard, mouse,
timer, messages), the window manager (rectangle lists, gadgets, sliders), the
menu manager, the object manager (objc_draw, objc_find, objc_edit), the form
manager (form_do, form_alert), the resource manager (rsrc_load, rsrc_gaddr),
the file selector, the shell manager (shel_*, the launch of programs), the
graphics manager (rubber boxes, drag boxes) and the scrap.

It is entered by trap #2 (d0 = $c8) with the AES parameter block, and it
calls the VDI by the same trap (d0 = $73).

Layout: the C startup and the interrupt glue, the modules of AES/ of the GEM/3
sources (GEMCTRL, GEMDISP, GEMDOS, GEMEVLIB, GEMFLAG, ... GEMWRECT; the banners
"=== NAME.C ===" show the order in which they are in the binary), the library
routines, the data (tables of the AES calls, default strings) and the bss.

The names of the functions come from the symbol table (cut to 8
characters) completed with the C sources of the GEM/3 AES (AES/ of
gemfull.zip). The 68000 version of GEMPORT is older than those sources
(v3.13, 8086): what could not be checked against the code is not written.''',
}

DESCR.update({
    'date': '''\
DATE.PRG - sets and prints the date (an example program of the GEMPORT kit).

A tiny console program of Digital Research (640 bytes: the file is padded to
the 128 byte records of CP/M). It has no C startup: the entry is main(), which
gets the basepage. If the command line has more than 6 characters it reads
"mm-dd-yy" (three numbers; the character after each number is skipped) and sets the date with
GEMDOS Tsetdate ($2B), then prints the date with Tgetdate ($2A) as "m/d/yy" with
the digits written one by one with Cconout ($02). A wrong date ("Invalid date") ends
with Pterm(1). The system calls are made with bdos(function, argument), the CP/M
way, which is a trap #1.

GEM on QDOS: the trap becomes a call through the system table; QOS implements
Tgetdate/Tsetdate with the QDOS clock and Cconout with a QDOS console window
(tools/qpatch.py, src/qos.s).''',
    'time': '''\
TIME.PRG - sets and prints the time (an example program of the GEMPORT kit).

The same program as DATE.PRG for the time of day: "hh mm ss" sets it with Tsettime
($2D) (the time word is hours << 11 | minutes << 5 | (seconds + 1) / 2) and the
program prints "h:m:s" with Tgettime ($2C). A wrong time ends with "Invalid
time" and Pterm(1). Same startup and same bdos() as DATE.PRG.''',
    'size68': '''\
SIZE68.PRG - prints the sizes of the segments of 68000 programs (CP/M-68K
utility: "size68 file_name_list").

For every file of the list it opens it, reads the header (magic $601A: "Contiguous", $601B: "Non-contiguous", another one:
"Not a program file.") and prints the length of the text, data, bss and symbol table
(decimal and hexadecimal), the start of the segments, and whether the file has
relocation information. The text of the messages is among the strings of the data segment.

It is linked with the C runtime of CP/M-68K and GEMDOS of DRI ("GEMDOS C-RTL Ver. 1.00, (c) 1985"),
with stdio (a table of 16 FILEs of 14 bytes; "CON:" and "LST:" are the console and the
printer), so the symbol table has almost no names: the routines are named by address
(L_xxxx) and only those read for the port are commented. Output and input go through GEMDOS
Fwrite/Fread to the handle of each FILE (1 for the console).

GEM on QDOS: the traps become calls through the system table, and QOS gives the
console handles (0, 1, 2, -1) a QDOS window (src/qos.s).''',
    'rcs': '''\
RCS.PRG - the Resource Construction Set of GEM (resource: RCS.RSC).

The editor of resource files (.RSC): shows the trees, objects, free strings and
free images of a resource in windows, builds them with a box of parts (menu, dialog, alert...),
edits strings, icons, bit images, colours and flags of the objects, and
reads / writes the .RSC and also the .DEF (names) and .H (C definitions) files (the c_*,
wr_*, write_h functions).

The program is the biggest of the kit: the editing of the trees (add, cut, paste, sort,
snap...), the object library (obj_*, rc_*, gsx_*), the bindings of the AES and the VDI, the
library and the DOS library. The names of the functions come from the symbol table.

GEM on QDOS: the traps become calls through the system table; the extension of the
files (.RSC, .DEF, .H) is what follows the last "_" (tools/qpatch.py: r_to_xf, rsc_tit).''',
})


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    sys.stdout.write(r.stdout)
    if r.returncode:
        sys.stderr.write(r.stderr)
        raise SystemExit('failed: ' + ' '.join(cmd))


def check():
    bad = 0
    with tempfile.TemporaryDirectory() as tmp:
        for name, fname, _, bdir in PROGRAMS:
            r = subprocess.run([sys.executable, os.path.join(HERE, 'prgbuild.py'),
                                os.path.join(DRI, name + '.s'),
                                os.path.join(tmp, fname),
                                '--check', os.path.join(bdir, fname), '--tmp', tmp],
                               capture_output=True, text=True)
            line = (r.stdout + r.stderr).strip().split('\n')[-1]
            print(line.replace(tmp + '/', ''))
            bad |= r.returncode
    sys.exit(1 if bad else 0)


def gen():
    if not os.path.isdir(os.path.join(CSRC, 'GEM')):
        raise SystemExit('run tools/getkit.py --gemsrc first (the GEM/3 sources)')
    os.makedirs(DRI, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        only = sys.argv[2:]          # gemdri.py gen NAME...: only those
        for name, fname, kind, bdir in PROGRAMS:
            if only and name not in only:
                continue
            d = os.path.join(tmp, name + '.txt')
            open(d, 'w').write(DESCR[name] + '\n')
            cmd = [sys.executable, os.path.join(HERE, 'prgdis.py'),
                   os.path.join(bdir, fname), os.path.join(DRI, name + '.s'),
                   '--tmp', tmp, '--descr', d, '--csrc', CSRC,
                   '--notes', os.path.join(DRI, name + '.notes')]
            if kind:
                cmd += ['--kind', kind]
            run(cmd)


if __name__ == '__main__':
    mode = sys.argv[1] if len(sys.argv) > 1 else 'check'
    {'check': check, 'gen': gen}[mode]()
