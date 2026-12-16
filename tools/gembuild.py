#!/usr/bin/env python3
"""
gembuild.py - build GEM (GEMDOS + AES + Desktop) for the Sinclair QL
              (Trump Card + QICT OS card + QIMI mouse)

  1. RAM disk C: (FAT12) with the GEM files (tools/fatimg.py)
  2. link the GEMDOS kernel objects of the GEMPORT kit (gemport/kernel)
     with drilink.py, right after the RAM disk
  3. assemble the BIOS + VDI (gemsrc/gembios.s) after the kernel
  4. QDOS loader (src/loader.s) with the image inside, SuperBASIC boot
     and a 720K QL disk build/gem_boot.img holding both

Memory: $28000-$3FFFF BIOS buffers (QL RAM), $40000-IMG TPA,
        IMG: RAM disk | GEMDOS kernel | BIOS+VDI | variables .. $FFFFF
"""
import argparse
import reloc
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, 'src')
GSRC = os.path.join(ROOT, 'gemsrc')
BUILD = os.path.join(ROOT, 'build')
KOBJ = os.path.join(ROOT, 'gemport', 'kernel')
GFILES = os.path.join(ROOT, 'gemport', 'gem')
BASES = (0x41000, 0x53000, 0x65000)    # build addresses (relocation table)
EXP_RAM = 0x40000
MIN_TPA = 200 * 1024    # GEM.PRG (77K) + DESKTOP.APP (90K) + their buffers
DISK_TPA = 256 * 1024   # the RAM disk only if this is left for programs
RD_SECTORS = [0]
BUFBASE = 0x28000
TPA_START = 0x40000
KERNEL = ['RWA.O', 'SUP.O', 'MEM.O', 'FS.O', 'CON.O', 'TIME.O', 'LMUL.O']
RAMFILES = ['GEM.PRG', 'GEM.RSC', 'DESKTOP.APP', 'DESKTOP.RSC',
            'COMMAND.PRG', 'DOODLE.APP', 'DOODLE.RSC',
            'HELLO.APP']

sys.path.insert(0, HERE)
from common import run, write_inc, font_from_rom  # noqa: E402
import common  # noqa: E402


def vasm(src, out, defs, listing=None):
    return common.vasm(src, out, defs, listing, incs=[BUILD, GSRC])


# GEM window gadget glyphs (6 x 10, bits 7..2), characters 1-8
GADGETS = {
    1: '..#... .###.. #####. ..#... ..#... ..#... ..#...',
    2: '..#... ..#... ..#... ..#... #####. .###.. ..#...',
    3: '...... ...#.. ...##. ###### ...##. ...#..',
    4: '...... ..#... .##... ###### .##... ..#...',
    5: '#....# .#..#. ..##.. ..##.. .#..#. #....#',
    6: '###... #.#... ####.. ..#.#. ..#.#. ..###.',
    7: '..#... .###.. #####. ###### #####. .###.. ..#...',
    8: '.....# ....## #..##. ##.#.. .###.. ..#...',
}


def sysfont(rom, out):
    """6 x 10 system font: QL ROM characters $1F-$7F (5 x 9, bits 6..2) with
    one blank line on top; GEM gadgets as characters 1-8"""
    f = bytearray(256 * 10)
    for i in range(97):
        c = 0x1F + i
        f[c * 10 + 1:c * 10 + 10] = rom[i * 9:i * 9 + 9]
    for c, rows in GADGETS.items():
        rows = rows.split()
        top = 1 + (7 - len(rows)) // 2
        for r, bits in enumerate(rows):
            f[c * 10 + top + r] = int(bits.replace('.', '0').replace('#', '1')
                                      + '00', 2)
    open(out, 'wb').write(f)


def build_gem(base):
    """GEMDOS kernel at base, BIOS+VDI after it -> image, kernel and BIOS
    symbols"""
    kmap = os.path.join(BUILD, 'kernel.map')
    kbin = os.path.join(BUILD, 'kernel.bin')
    blst = os.path.join(BUILD, 'gembios.lst')
    bbin = os.path.join(BUILD, 'gembios.bin')
    k = drilink(base, {'_GSX_ENT': 0, '_bufl': 0}, kbin, kmap)
    bbase = (k['_end'] + 0xFF) & ~0xFF
    write_inc(os.path.join(BUILD, 'gemsyms.inc'),
              {'BIOS_BASE': bbase, '_osinit': k['_osinit'],
               'RAMDISK_SECTORS': RD_SECTORS[0], 'BUFBASE': BUFBASE})
    b = vasm(os.path.join(GSRC, 'gembios.s'), bbin, {}, blst)
    b['BIOS_BASE'] = bbase
    k = drilink(base, {'_GSX_ENT': b['gsx_vdi'], '_bufl': b['_bufl']},
                kbin, kmap)
    kern = open(kbin, 'rb').read()
    bios = open(bbin, 'rb').read()
    image = kern + bytes(bbase - base - len(kern)) + bios
    image += bytes(-len(image) & 3)
    return image, k, b


def drilink(base, defs, out, mapf):
    cmd = [sys.executable, os.path.join(HERE, 'drilink.py'), '-b', hex(base),
           '-u', '_osinit', '-o', out, '-m', mapf]
    for k, v in defs.items():
        cmd += ['-D', '%s=%#x' % (k, v)]
    run(cmd + [os.path.join(KOBJ, f) for f in KERNEL])
    syms = {}
    for l in open(mapf):
        p = l.split()
        if len(p) == 2 and not l.startswith('#'):
            syms[p[0]] = int(p[1], 16)
    return syms


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--rom', default=os.path.expanduser(
        '~/kicad/QL_Ordago/ref/Minerva_1.98a1.bin'))
    ap.add_argument('--free', type=int, default=64,
                    help='free kilobytes on the RAM disk')
    a = ap.parse_args()
    os.makedirs(BUILD, exist_ok=True)
    rf = font_from_rom(a.rom)
    open(os.path.join(BUILD, 'font.bin'), 'wb').write(rf)
    sysfont(rf, os.path.join(BUILD, 'sysfont.bin'))

    # 1. RAM disk
    ram = os.path.join(BUILD, 'ramdisk.img')
    files = [os.path.join(GFILES, f) + '=' + f for f in RAMFILES]
    files.append(os.path.join(GSRC, 'DESKTOP.INF') + '=DESKTOP.INF')
    # 256 lines = "low resolution" for the Desktop: same 32x32 icons
    files.append(os.path.join(GFILES, 'DESKHI.ICN') + '=DESKLO.ICN')
    run([sys.executable, os.path.join(HERE, 'fatimg.py'), 'new', ram,
         '--free', str(a.free)] + files)
    ramdisk = open(ram, 'rb').read()
    RD_SECTORS[0] = len(ramdisk) // 512

    # FAT floppy with GEM, to boot without the RAM disk (little RAM)
    sysimg = os.path.join(BUILD, 'gem_sys.img')
    inf = open(os.path.join(GSRC, 'DESKTOP.INF'), 'rb').read().split(b'\r\n')
    inf_ab = os.path.join(BUILD, 'DESKTOP_AB.INF')     # without C:
    open(inf_ab, 'wb').write(b'\r\n'.join(
        l for l in inf if not l.startswith(b'#M 00 02')))
    files = [os.path.join(GFILES, f) + '=' + f for f in RAMFILES]
    files.append(inf_ab + '=DESKTOP.INF')
    files.append(os.path.join(GFILES, 'DESKHI.ICN') + '=DESKLO.ICN')
    run([sys.executable, os.path.join(HERE, 'fatimg.py'), 'new', sysimg]
        + files)

    # 2./3. GEMDOS kernel + BIOS/VDI at three addresses -> relocation table
    builds = []
    for base in BASES:
        image, k, b = build_gem(base)
        builds.append((base, image))
        if base == BASES[0]:
            first = image, k, b
    offs = reloc.find(builds)
    image, k, b = first
    base = BASES[0]
    open(os.path.join(BUILD, 'gem.sys'), 'wb').write(image)
    open(os.path.join(BUILD, 'reloc.bin'), 'wb').write(reloc.table(offs))
    if b['BUF_END'] > EXP_RAM:
        raise SystemExit('buffers do not fit in the internal RAM')
    span = b['SYS_END'] - base
    print('system: %d bytes + variables = %d bytes, %d relocations'
          % (len(image), span, len(offs)))
    print('RAM disk: %d sectors' % (len(ramdisk) // 512))
    print('BUF   %06X-%06X, TPA from %06X with little RAM'
          % (BUFBASE, b['BUF_END'], b['TPA_LOW']))
    need = max(EXP_RAM, b['TPA_LOW'] + MIN_TPA) + span + 0x400
    needd = b['TPA_LOW'] + DISK_TPA + len(ramdisk) + span + 0x1400
    print('needs RAM up to %06X (%dK), %06X (%dK) for the RAM disk'
          % (need, need >> 10, needd, needd >> 10))

    # 4. loader, boot, disk
    defs = {'IMG_BASE': base, 'IMG_LEN': len(image), 'CLR_END': b['SYS_END'],
            'IMG_ENTRY': b['BIOS_BASE'], 'IMG_GEM': 1,
            'TPA_LOW': b['TPA_LOW'], 'MIN_TPA': MIN_TPA,
            'DISK_LEN': (len(ramdisk) + 3) & ~3, 'DISK_TPA': DISK_TPA}
    ldr = os.path.join(BUILD, 'gem_bin')
    cmd_defs = dict(defs)
    vasm(os.path.join(SRC, 'loader.s'), ldr, cmd_defs,
         os.path.join(BUILD, 'loader.lst'))
    n = os.path.getsize(ldr)
    print('loader gem_bin: %d bytes' % n)
    boot = os.path.join(BUILD, 'boot')
    with open(boot, 'w', newline='\n') as f:
        f.write('100 REMark GEM for QL + Trump Card + QICT OS card + QIMI\n')
        f.write('110 a=RESPR(%d)\n' % ((n + 1023) & ~1023))
        f.write('120 LBYTES flp1_gem_bin,a\n')
        f.write('130 CALL a\n')
        f.write('140 PRINT "GEM: QICT OS card not found"\n')
    run([sys.executable, os.path.join(HERE, 'mkqldisk.py'),
         os.path.join(BUILD, 'gem_boot.img'), 'GEM',
         boot + '=boot', ldr + '=gem_bin', ram + '=gem_rd'])
    print('disks   build/gem_boot.img (QDOS, boot), '
          'build/gem_sys.img (FAT, GEM without the RAM disk)')


if __name__ == '__main__':
    main()
