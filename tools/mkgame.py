#!/usr/bin/env python3
"""
mkgame.py - builds one QMac game (or NOTEPAD) as a GEM program (.APP)

  mkgame.py NAME OUT.APP [es|en] [--qdos]

NAME: qmines, qsol, qfree or notepad (gemsrc/qmgem/NAME.c). A wrapper of tools/mkgem.py: the
sources of the game, qm_gem.c (the QMac API over the bindings of libgem) and qm_libc.c, with the
16 bit int and the library of libgem (gemsrc/libgem). --qdos is kept for the scripts: there is only
the QDOS run time.
"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(os.path.dirname(HERE), 'gemsrc', 'qmgem')
GAMES = {'qmines': ['qmines'], 'qsol': ['qsol', 'cards'],
         'qfree': ['qfree', 'cards'], 'notepad': ['notepad']}
BSS = {'notepad': 90000}      # zeroed memory after the program (_bigbuf)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    name, out = args[0], args[1]
    lang = args[2] if len(args) > 2 else 'en'
    srcs = [os.path.join(SRC, p + e) for p, e in [(g, '.c') for g in GAMES[name]] +
            [('qm_gem', '.c'), ('qm_libc', '.c')]]
    subprocess.run([sys.executable, os.path.join(HERE, 'mkgem.py'), '-o', out,
                    '-I', SRC, '-D', 'QM_LANG=_' + lang, '--bss', str(BSS.get(name, 0))] + srcs, check=True)


main()
