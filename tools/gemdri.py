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

PROGRAMS = [          # name, file, C sources (tools/gemcsrc.py)
    ('desktop', 'DESKTOP.APP', 'desktop'),
    ('command', 'COMMAND.PRG', ''),
    ('gem', 'GEM.PRG', 'aes'),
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


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    sys.stdout.write(r.stdout)
    if r.returncode:
        sys.stderr.write(r.stderr)
        raise SystemExit('failed: ' + ' '.join(cmd))


def check():
    bad = 0
    with tempfile.TemporaryDirectory() as tmp:
        for name, fname, _ in PROGRAMS:
            r = subprocess.run([sys.executable, os.path.join(HERE, 'prgbuild.py'),
                                os.path.join(DRI, name + '.s'),
                                os.path.join(tmp, fname),
                                '--check', os.path.join(BIN, fname), '--tmp', tmp],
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
        for name, fname, kind in PROGRAMS:
            d = os.path.join(tmp, name + '.txt')
            open(d, 'w').write(DESCR[name] + '\n')
            cmd = [sys.executable, os.path.join(HERE, 'prgdis.py'),
                   os.path.join(BIN, fname), os.path.join(DRI, name + '.s'),
                   '--tmp', tmp, '--descr', d, '--csrc', CSRC]
            if kind:
                cmd += ['--kind', kind]
            run(cmd)


if __name__ == '__main__':
    mode = sys.argv[1] if len(sys.argv) > 1 else 'check'
    {'check': check, 'gen': gen}[mode]()
