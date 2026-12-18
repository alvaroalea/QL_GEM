#!/usr/bin/env python3
"""
getkit.py - GEMPORT kit (Digital Research, GPL v2 by Caldera): downloads
            kit/gemport.zip if it is not there and extracts the files for the
            disks, flat (the disks have no directories):

  gemport/dev/    development: DRI's 68000 C tools (ISV/4), runtime library
                  and headers (ISV/3), GEM bindings and examples (ISV/1)
  gemport/apps/   programs for the GEM disks (RCS, DATE, TIME, SIZE68)
  kit/extra/      KERMIT and MINCE, NOT part of the repository: Kermit says
                  "contact Columbia University for information about
                  redistribution restrictions" and MINCE is Mark of the
                  Unicorn's; only used for the third disk, if you have them

  kit/gem3src/    with --gemsrc: the C and 8086 sources of the AES and of the
                  Desktop of GEM/3 (gemfull.zip, GPL v2, Caldera 1999). Only
                  needed to regenerate the commented disassemblies of
                  gemsrc/dri/ (tools/gemdri.py gen); the check does not
                  need them

usage: getkit.py [--extra] [--gemsrc]     (--extra: also kit/extra/)
"""
import os
import sys
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KIT = os.path.join(ROOT, 'kit')
URL = 'http://www.retroarchive.org/cpm/archive/unofficial/download/gemport.zip'
GEMFULL_URL = 'http://www.retroarchive.org/cpm/archive/unofficial/download/gemfull.zip'
GEM3 = 'GEM/MRS/GEM3X/'

TOOLS = ['AR68.PRG', 'AS68.PRG', 'AS68INIT', 'AS68SYMB.DAT', 'C068.PRG',
         'C168.PRG', 'CLINK.BAT', 'CP68.PRG', 'DUMP.PRG', 'FIND.PRG',
         'LINK68.PRG', 'LO68.PRG', 'NM68.PRG', 'RELMOD.PRG', 'RELOC.PRG',
         'SENDC68.PRG', 'SID.PRG', 'TREE.PRG']
RUNTIME = ['CLIB', 'CRYSLIB.S', 'LIBE.A', 'LIBF.A', 'S.O', 'ASSERT.H', 'CRYSBIND.H',
           'CRYSLIB.H', 'CTYPE.H', 'ERRNO.H', 'OPTION.H', 'OSATTR.H',
           'OSFIX.H', 'OSIF.H', 'OSIFERR.H', 'SETJMP.H', 'SGTTY.H',
           'SIGNAL.H', 'STDIO.H', 'TADDR.H', 'TIME.H']
GEMDEV = ['AESBIND.A', 'VDIBIND.A', 'APSTART.O', 'LARGE.O', 'OPTIMIZE.O',
          'TCRTL.O', 'GEMDOSIF.O', 'GEMBIND.H', 'OBDEFS.H', 'MACHINE.H',
          'PORTAB.H', 'RSRCLIB.H', 'TREEADDR.H', 'DESKACC.H', 'HELLO.C',
          'HELLO.INP', 'DOODLE.C', 'DOODLE.INP', 'DOODLE.DEF']
# (ISV/1 and ISV/3 both have a PORTAB.H, different: ISV/1's is kept)
APPS = [('ISV/1', 'RCS.PRG'), ('ISV/1', 'RCS.RSC'), ('OEM/1', 'DATE.PRG'),
        ('OEM/1', 'TIME.PRG'), ('ISV/2', 'SIZE68.PRG')]
EXTRA = [('ISV/2', 'KERMIT.PRG'), ('OEM/3', 'MINCE.PRG'),
         ('OEM/3', 'MNCE.SWP'), ('OEM/3', 'MCONFIG.PRG')]


def put(z, member, out):
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, 'wb') as f:
        f.write(z.read(member))


def gemsrc():
    zpath = os.path.join(KIT, 'gemfull.zip')
    if not os.path.exists(zpath):
        os.makedirs(KIT, exist_ok=True)
        print('downloading', GEMFULL_URL)
        urllib.request.urlretrieve(GEMFULL_URL, zpath)
    z = zipfile.ZipFile(zpath)
    n = 0
    for name in z.namelist():
        if name.startswith((GEM3 + 'AES/', GEM3 + 'DESKTOP/')) and not name.endswith('/'):
            put(z, name, os.path.join(KIT, 'gem3src', name))
            n += 1
    print('kit/gem3src: %d files' % n)


def main():
    if '--gemsrc' in sys.argv:
        gemsrc()
        if len(sys.argv) == 2:
            return
    zpath = os.path.join(KIT, 'gemport.zip')
    if not os.path.exists(zpath):
        os.makedirs(KIT, exist_ok=True)
        print('downloading', URL)
        urllib.request.urlretrieve(URL, zpath)
    z = zipfile.ZipFile(zpath)
    for d, names in (('ISV/4', TOOLS), ('ISV/3', RUNTIME), ('ISV/1', GEMDEV)):
        for n in names:
            put(z, '%s/%s' % (d, n), os.path.join(ROOT, 'gemport', 'dev', n))
    for d, n in APPS:
        put(z, '%s/%s' % (d, n), os.path.join(ROOT, 'gemport', 'apps', n))
    if '--extra' in sys.argv:
        for d, n in EXTRA:
            put(z, '%s/%s' % (d, n), os.path.join(KIT, 'extra', n))


main()
