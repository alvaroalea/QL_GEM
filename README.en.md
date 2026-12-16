# GEM for the Sinclair QL + Trump Card + QICT OS card + QIMI mouse

[![English](https://img.shields.io/badge/Language-English-blue)](README.en.md)
[![Español](https://img.shields.io/badge/Language-Español-red)](README.md)

A port of GEM (GEMDOS + AES + Desktop, from GEMPORT) to a QL with:

- **Trump Card** (Miracle Systems): expansion RAM and WD1770 controller.
- **QICT "OS MODULE ISS.C" card (1984)**, the one in this KiCad project:
  1 KB of RAM overlaid on $000-$3FF (the 68008 vectors) when writing to
  $3FE. GEMDOS needs to write the exception vectors.
- **QIMI mouse interface**.

Sister project: [`QL_CPM68K`](https://github.com/alvaroalea/QL_CPM68K) (CP/M-68K on the same machine; they share the
loader and basic BIOS, copied into `src/`).

## Usage

`make` builds two disks:

- `build/gem_boot.img`: QDOS boot disk with `boot`, `gem_bin` (the system)
  and `gem_rd` (the RAM disk image). With it in FLP1_ the QL boots GEM: `boot`
  does `LBYTES flp1_gem_bin` and `CALL`, like the CP/M one, and the Desktop
  appears.
- `build/gem_sys.img`: FAT floppy with the complete GEM, for FLP2_ when
  there is not enough memory for the RAM disk.

Memory: the system (59K) is relocated to the top of RAM, like CP/M.

| Total RAM | What happens |
|---|---|
| under ≈436K | back to BASIC with *out of memory* |
| ≈436K-792K | no RAM disk: GEM.PRG is loaded from B: (`gem_sys.img`) or A: |
| ≈793K or more | the loader reads `gem_rd` with QDOS and mounts RAM disk C: |
| 4MB | tested: RAM disk, 3448K TPA and large VDI buffers |

**GEM does not fit in 384K.** GEM.PRG takes 77K and DESKTOP.APP 90K (40K of
BSS); with their reserves they need about 200K of TPA. In 384K, after
subtracting the screen, the system and the buffers, only 148K remain. With
little memory the contour fill (`v_contourfill`) does nothing: its 16K map and
its stack are only reserved if there is 256K or more of expansion.

These are the **GEMPORT** binaries (Digital Research, 1985, released under
the GPL; the kit for porting GEM to 68000 machines, released by Caldera in 1999 under GPL v2). It was obtained from the CP/M "unofficial" section of retroarchive.org: <http://www.retroarchive.org/cpm/archive/unofficial/download/gemport.zip>. The `LICENSE.TXT` in `gemport/` is identical to the one in the archive: the GEMDOS kernel (`gemport/kernel/*.O`, linked with
`tools/drilink.py`) and GEM.PRG (AES), DESKTOP.APP, COMMAND.PRG, DOODLE.APP
and HELLO.APP (`gemport/gem`). The QL-specific parts are in `gemsrc/`:

- `gembios.s`: GEMDOS BIOS (trap #13, Atari/Lisa numbering): console,
  keyboard with Atari-style scan codes, floppy drives, 50 Hz clock, exception
  vectors, QIMI interrupt. Shares `con.s`, `kbd.s` and `fd.s` with the CP/M
  BIOS.
- `gemvdi*.s`: a new GEM VDI for the QL screen (mode 4, 512×256, 4 colours):
  physical and virtual workstations with their attributes, clipping, lines
  with styles and width, polygons and fills with the 36 DRI patterns, markers,
  GDPs (bars, circles, ellipses, arcs, pie slices, rounded boxes, justified
  text), text with effects (bold, light, underline) and alignment,
  `vro_cpyfm` (16 logical operations, with overlap), `vrt_cpyfm`, `vr_trnfm`,
  contour fill, mouse cursor with `vsc_form`, `vex_butv/motv/curv/timv` and
  string/locator input. Fonts: 6×10 (the QL ROM one, with new glyphs for the
  window controls; 85×25 characters, so dialogs designed for 80 columns fit)
  and 6×6 (from GEMPORT) for icon labels. Colours as on the Atari ST in
  medium resolution: 0 white, 1 black, 2 red, 3 green.

GEMDOS drives:

| GEMDOS | What it is |
|---|---|
| A: | FLP1_, 720K FAT12 floppy (MS-DOS/Atari format) |
| B: | FLP2_, same |
| C: | RAM disk with the GEM files (about 290K, 64K free), boot drive if there is memory |

The RAM disk is lost at power-off: anything to keep goes to A: or B:.
`tools/fatimg.py` creates 720K FAT images for testing.

Mouse: **QIMI** (buttons at $1BF9C, movement at $1BFBC, acknowledge at
$1BFBE, external interrupt of the ZX8302). Each mouse step is one pixel.

## How it is built

- `gemport/`: GEMPORT binaries (GEMDOS kernel `kernel/*.O`, GEM.PRG,
  DESKTOP.APP, etc.).
- `tools/drilink.py`: DRI object format linker in Python.
- `gemsrc/`: own BIOS and VDI for the QL (see above).
- `src/loader.s`: QDOS loader (detects and pages in the OS card, moves the
  image into place and starts it); `con.s`, `kbd.s`, `fd.s`: console,
  keyboard and floppy (WD1770).
- `tools/gembuild.py`: puts it all together. The font is extracted from a QL
  ROM (Minerva 1.98 by default), which is not included.

```
make          # build/gem_bin, build/gem_boot.img, build/gem_sys.img
make test     # test suite in the emulator
```

Requirements: python3, vasm (`vasmm68k_mot`) and gcc (for the emulator).

To try it in an emulator you can use the `devel` branch of sQLux, at <https://github.com/alvaroalea/sQLux>.

## Tests

`emu/qlemu` is a purpose-built test bench (Musashi 68000 core), not a general
emulator; it emulates the QL ROM/RAM, ZX8302, mode 4 screen, the Trump Card
RAM and WD1770, the OS card and the QIMI mouse. `test/run_tests.sh` checks:

- GEM (`test/gem01_desktop.txt`, with the emulated QIMI mouse): the Desktop
  starts, the C: window opens with a double click, COMMAND.PRG is launched,
  DIR of C: and of a FAT floppy in B: is run, and it returns to the Desktop.
- Memory sizes: GEM with 384K (back to BASIC), 640K (from B:) and 4MB (RAM
  disk). The emulator's `ramtop K` command sets the RAM.

Debug commands: `bpt ADDR`, `dump ADDR LEN`, `gemdos ENTRY RTE` and
`vdilog gsx_vdi`.

## Pending / risks on real hardware

- **Not tested on a real QL.**
- Tested in `qlemu` and booted in sQLux with Trump Card, QICT card and QIMI
  emulated; the mouse still needs to be tried by hand in sQLux and on real
  hardware. There are no desk accessories (DESK*.ACC) and no GDOS; fonts
  cannot be loaded (`vst_load_fonts` returns 0).

## Licences

GEMDOS, the AES, the Desktop and the VDI patterns and 6×6 font are from
GEMPORT, released by Caldera under GPL v2 (see `gemport/LICENSE.TXT`).
Musashi is MIT licensed (`emu/musashi/readme.txt`). The keyboard table
follows Minerva's (GPL).
