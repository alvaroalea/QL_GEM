# GEM for the Sinclair QL + Trump Card + QIMI mouse

[![English](https://img.shields.io/badge/Language-English-blue)](README.en.md)
[![Español](https://img.shields.io/badge/Language-Español-red)](README.md)

A port of GEM (GEMDOS + AES + Desktop, from GEMPORT) to a QL with:

- **Trump Card** (Miracle Systems): expansion RAM and WD1770 controller.
- **QIMI mouse interface**.

> **Status (phase 1 of `GENonQDOS.md`):** the QICT card is gone from the
> code. Without it GEMDOS cannot write the 68008 vectors (they are in ROM),
> so **the current GEMDOS system does not boot** until the QDOS port
> (phases 2-5) replaces it. The last version that worked with the card is in
> the git history (commit `2453555`).

Sister project: [`QL_CPM68K`](https://github.com/alvaroalea/QL_CPM68K) (CP/M-68K on the same machine; they share the
loader and basic BIOS, copied into `src/`).

## Usage

`make` builds two disks:

- `build/gem_boot.img`: QDOS boot disk with `boot`, `gem_bin` (the system)
  and `gem_rd` (the RAM disk image). With it in FLP1_ the QL boots GEM: `boot`
  does `LBYTES flp1_gem_bin` and `CALL`, like the CP/M one, and the Desktop
  appears.
- `build/gem_dev.img` and `build/gem_dev2.img`: Digital Research's C
  development system for the 68000 (preprocessor, compiler, assembler,
  linker, C and GEM libraries, SID debugger...), from the GEMPORT kit. With
  disk 1 in B: you compile and link from COMMAND.PRG (see its `README.TXT`);
  HELLO.C has been checked to give a HELLO.APP of the same 8883 bytes as the
  kit's.
- `build/gem_extra.img`: KERMIT, MINCE and MCONFIG (only if `kit/extra/`
  exists: see Licences).
- `build/gem_sys.img`: FAT floppy with the complete GEM, for FLP2_ when
  there is not enough memory for the RAM disk.

Memory: the system (59K) is relocated to the top of RAM, like CP/M.

| Total RAM | What happens |
|---|---|
| under ≈436K | back to BASIC with *out of memory* |
| ≈436K-788K | no RAM disk: GEM.PRG is loaded from B: (`gem_sys.img`) or A: |
| ≈789K or more | the loader reads `gem_rd` with QDOS and mounts RAM disk C: |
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
| C: | RAM disk with the GEM files (about 230K, 32K free), boot drive if there is memory |

The RAM disk is lost at power-off: anything to keep goes to A: or B:.
`tools/fatimg.py` creates 720K FAT images for testing.

Mouse: **QIMI** (buttons at $1BF9C, movement at $1BFBC, acknowledge at
$1BFBE, external interrupt of the ZX8302). Each mouse step is one pixel.

## How it is built

- `gemport/`: GEMPORT binaries (GEMDOS kernel `kernel/*.O`, GEM.PRG,
  DESKTOP.APP, etc.).
- `tools/drilink.py`: DRI object format linker in Python.
- `gemsrc/`: own BIOS and VDI for the QL (see above).
- `src/loader.s`: QDOS loader (moves the
  image into place and starts it); `con.s`, `kbd.s`, `fd.s`: console,
  keyboard and floppy (WD1770).
- `tools/gembuild.py`: puts it all together. The font is extracted from a QL
  ROM (Minerva 1.98 by default), which is not included.

```
make          # build/gem_bin and the disks (gem_boot, gem_sys, gem_dev...)
make dist     # the disks in dist/
make test     # test suite in the emulator
```

Requirements: python3, vasm (`vasmm68k_mot`) and gcc (for the emulator).

To try it in an emulator you can use the `devel` branch of sQLux, at <https://github.com/alvaroalea/sQLux>.

## Tests

`emu/qlemu` is a purpose-built test bench (Musashi 68000 core), not a general
emulator; it emulates the QL ROM/RAM, ZX8302, mode 4 screen, the Trump Card
RAM and WD1770 and the QIMI mouse. `test/run_tests.sh` checks:

- GEM (`test/gem01_desktop.txt`, with the emulated QIMI mouse): the Desktop
  starts, the C: window opens with a double click, COMMAND.PRG is launched,
  DIR of C: and of a FAT floppy in B: is run, and it returns to the Desktop.
- Memory sizes: GEM with 384K (back to BASIC), 640K (from B:) and 4MB (RAM
  disk). The emulator's `ramtop K` command sets the RAM.

- Games (`test/gem11_mines.txt`, `gem12_klondike`, `gem13_freecell`): each
  takes the place of the desktop and screen CRCs are compared (the deal comes
  from the 50 Hz clock, deterministic in the emulator).
- Desktop pattern (`test/gem09_fondo.txt`, `test/gem10_fondo_boot.txt`):
  `FONDO.APP` takes the place of the desktop, a pattern is chosen, Apply sets
  it (screen CRC) and saves `WALLPAPR.DAT`; the second one boots with the
  saved disk and the pattern is there from the start (gem10 depends on gem09).
- C tools (`test/gem08_devtools.txt`): from COMMAND.PRG it compiles and
  runs a console program and compiles HELLO.C to a HELLO.APP of 8883 bytes.
- Fonts (`test/gem06_fonts.txt`, `test/gem07_fonts_nopool.txt`): the program
  `test/fonttest.s` takes the place of GEM.PRG, loads the fonts of
  `ASSIGN.SYS`, and checks names, proportional widths, effects (screen CRC)
  and that with 512K none is loaded. `test/mkfonttest.sh DIR` builds that
  system; `emu/qlemu` has `crc`/`expectcrc X1 Y1 X2 Y2 [HEX]`.

Debug commands: `bpt ADDR`, `dump ADDR LEN`, `gemdos ENTRY RTE` and
`vdilog gsx_vdi`.

## Fonts

The VDI has two built-in fonts (6×10 and 6×6, face 1) and can load more GEM
fonts (`.FNT`, the GEM/Atari format: 88-byte header, offset table and bitmap
form; 68000 byte order):

- `vst_load_fonts` (119) reads `ASSIGN.SYS` from the root of the boot drive
  (where GEM.PRG was loaded from) and loads the fonts it names; it returns how
  many. `vst_unload_fonts` (120) drops them all.
- `ASSIGN.SYS` format (simplified, not the full GDOS one): `;` comment,
  `path = C:\FONTS\` (default: root of the boot drive), one file name per line
  (a leading word `font` is ignored); lines starting with a digit (GDOS
  device drivers) are ignored.
- The fonts go to a **64K pool** taken from the end of the TPA at start, only
  if at least 200K of TPA are left (about 607K of RAM or more); with less RAM
  nothing is loaded and `vst_load_fonts` returns 0. 16 fonts fit.
- `vst_font`, `vst_point`, `vst_height` choose by face (id) and size;
  `vqt_name`, `vqt_fontinfo`, `vqt_width` and `vqt_extent` report on the
  current font; widths are per character (proportional fonts); bold, light,
  italic and underline work with any font.
- Limits: fonts in 8086 byte order are rejected; the horizontal offset table
  is ignored; characters wider than 16 pixels are clipped; there is no text
  rotation (`vst_rotation` does nothing).
- `tools/mkfnt.py` makes two sample fonts from the GEMPORT 6×6 one
  (`BIG6.FNT`, 12×12, and `PROP.FNT`, proportional), which `make` puts with an
  `ASSIGN.SYS` on the RAM disk and on `gem_sys.img`.

## Desktop pattern

`FONDO.APP` (`gemsrc/apps/fondo.s`, on the GEM disks and on the RAM disk) is
the GEM version of QMac's "Desktop Pattern" (`qback.c` of QL_Mac, same author,
GPL3): an 8×8 pixel, 4 colour pattern edited on a grid (click or drag), 20
preset patterns in a list, a palette, a preview and Apply. It is a real GEM window (title bar, closer, mover; it handles `WM_REDRAW`, `WM_MOVED`, `WM_CLOSED`), not a modal dialog. The language is
chosen at build time: `make QLANG=es` (default `en`).

The AES paints the desktop with `vr_recfl`, fill style 4 and colour 4 (the
grey of the desktop tree of `GEM.RSC`). When a wallpaper is set the VDI uses
the tile for that fill, and only for that one (`gemsrc/gemvdi_wall.s`).
Private escapes of this VDI (`v_escape`, sub function in `contrl[5]`; a tile is
8 words in `intin`, one per row, 2 bits per pixel with the GEM colour index,
the first pixel in bits 15-14): 1000 sets the wallpaper, 1001 removes it, 1002
asks if there is one, 1003 fills a rectangle with the tile of `intin`
(preview) and 1004 gives the letter of the boot drive.

Without `WALLPAPR.DAT` the desktop is the usual checkerboard. The distribution's
disks carry a `WALLPAPR.DAT` with **green bricks**, as if `FONDO.APP` had been
opened, "Green bricks" chosen and saved (with the RAM disk what is chosen is lost
at every start; `tools/gembuild.py` makes it and puts it on the RAM disk and on
`gem_sys.img`; deleting it brings back the checkerboard). `FONDO.APP` starts on
the wallpaper there is (escape 1002) and marks the preset if it is one.

Apply saves the tile in `WALLPAPR.DAT` (16 bytes) in the root of the boot
drive, and the VDI reads it at start. With the RAM disk as boot drive that is
lost at power-off: to keep it, put it on the RAM disk when building it
(`apps/WALLPAPR.DAT` and `--extra-ram`), or boot from a FAT disk.

## Sources of DESKTOP.APP, COMMAND.PRG and GEM.PRG

The GEMPORT kit only has these three programs as binaries. `gemsrc/dri/` has
their **commented disassembly**, which assembles (vasm) to the identical file,
byte by byte, with its symbol table and relocation table:

    make dri-check      # assemble gemsrc/dri/*.s and compare with gemport/gem/
                        # (make test does it too)
    make dri            # write them again (downloads the C sources of GEM/3 to
                        # kit/gem3src)

- `desktop.s`, `command.s`, `gem.s` (+ `.sym`, the original symbol table) and
  `gemdefs.inc` (names of the GEMDOS, BIOS, XBIOS and AES calls, object types,
  flags and states, window messages).
- The code is found by following the program from every symbol (100 % of the
  text of DESKTOP and GEM, and all of COMMAND but one `andi.b` instruction
  with a sign-extended immediate, which is written as words). The
  absolute addresses of the program are labels (`L_xxxx`, `B_xxxx` in the bss),
  not numbers.
- The names of the functions come from the symbol table (cut to 8 characters)
  completed with the C sources of **GEM/3** (`gemfull.zip`, Caldera, GPL v2:
  AES and Desktop, version 3.13 for the 8086; 258 functions of the Desktop and
  310 of the AES match). Every function has its C declaration, the comment of
  the source, the module (`DESKFUN.C`...), and the parameters (`8(a6)` →
  `; defbut`) and locals that can be checked against the code. Those of COMMAND
  come from the debug symbols of the compiler. The calls to GEMDOS/BIOS/XBIOS,
  the AES opcodes and the `trap #2` calls have names.
- The GEM/3 sources are newer and for another processor: the binary is not
  assumed to be their compilation; only what agrees with the code is written.
- The tools: `tools/m68kdis.py` (68000 decoder), `tools/prgdis.py`
  (disassembler of `.PRG` files with DRI symbols), `tools/prgannot.py` and
  `tools/gemcsrc.py` (comments and names), `tools/prgbuild.py` (rebuilds the
  `.PRG` and compares it) and `tools/gemdri.py`.

## QMac games

`gem_sys.img` has `MINES.APP` (Minesweeper), `KLONDIKE.APP` and `FREECELL.APP`,
all three from QMac (`src/apps/` of QL_Mac, same author, GPL3), with hardly any
change to the source (`gemsrc/qmgem/`; the accents were taken out of the texts:
the system font has none). Instead of rewriting them, `gemsrc/qmgem/qm_gem.c`
implements on the AES and the VDI the part of QMac's API that they use: window
(`wind_*`), menu bar (Desk with "About" and the game's menu, with its ^N ^Q ^Z
shortcuts), QMac's colours, text, bitmaps (`vrt_cpyfm`), labels, buttons and
check boxes, events with `evnt_multi`, alerts and a text box (`form_do`). The
1/50 s clock is BIOS function 12 (private).

They are built with QMac's C compiler (`c68`, xtc68: `qcc` must be in the PATH;
if it is not, `make` skips the games): `tools/mkgame.py` compiles to assembler,
`tools/c68asm.py` turns that into vasm syntax (`rtl.s` of libgem: start-up, 32 bit
arithmetic, AES/VDI traps and string functions), assembles it at three
addresses to find the relocations and writes a GEMDOS program. Language with
`make QLANG=es` (default `en`).

### Notepad (`NOTEPAD.APP`)

QMac's Notepad (`qedit.c`) as a real GEM program (`gemsrc/qmgem/notepad.c`, on
the same, extended `qm_gem.c` layer): an AES window with **scroll bars**
(arrows, sliders), a sizer and a full box; **File** (New, Open, Save, Save as,
Quit) and **Edit** (Cut, Copy, Paste, Select all, Find, Find next) menus with
the shortcuts ^N ^O ^S ^Q ^X ^C ^V ^A ^F ^G; selection with the mouse and with
Shift+cursors; the clipboard through the AES scrap folder (`scrp_read`,
`SCRAP.TXT`); a warning for unsaved changes (`form_alert`); documents up to 60 KB
in a gap buffer, with CRLF or LF (the file's is kept). The Desktop associates it
with **`*.TXT`** (`#G 0F 28   NOTEPAD.APP@ *.TXT@` in `DESKTOP.INF`, with its icon
and a text document one): a double click on a `.TXT` opens it with the file (the
name comes in the command line, which the program's start-up passes to `main`).
It is on the RAM disk and on `gem_sys.img`. The file selector is the AES's (`fsel_input`, the "ITEM SELECTOR"). Note:
GEMDOS lends a program all the memory and the AES does a `Malloc` for that
dialog, so if the program does not give it back `fsel_input` returns without
showing anything; the start-up of the programs (`rtl.s` of libgem) does an
`Mshrink` to their size (DRI's do it in their `APSTART`). No proportional
fonts, no word wrap, no printing.

### The games as GEM programs

The labels, buttons and check box of the games are **AES objects** (one tree on
the content of the window: `G_BOXTEXT` and `G_BUTTON`, drawn with `objc_draw`;
the button is highlighted with `objc_change` while pressed and acts only if
released inside). Redrawing follows the window manager's rectangle list
(`WF_FIRSTXYWH`), Return and Esc press the default and the cancel button, and
the mouse is read with `graf_mkstate` every 20 ms (with `evnt_button` the clicks
that arrive while the program is drawing are lost). This AES has no
`form_button`.

### Icons, menus and redrawing of the games

The four programs have an icon on the Desktop (`tools/mkicons.py` makes
`DESKLO.ICN`; the art comes from QMac's icons, in `gemsrc/icons/`). The Desktop
has a fixed number of icons (48) and a fixed size file, so the art goes over
the bitmaps of four program icons not used here (OUTPUT.APP's and PAINT.APP's
and two of "Install Application"), and `DESKTOP.INF` assigns them by number.
The "About" boxes say "for GEM". The list of patterns of `FONDO.APP` has a
scroll bar like a window's (arrows with the font's characters, dotted track and
a draggable slider; in GEM a window's scroll bar is part of the AES window and
there is no equivalent object for dialogs, so it is built with objects). The
games redraw only what changes: the pending areas are a list of rectangles that
merge when they touch (moving a card from one column to another redraws those
two, not the ones between) and every drawing primitive outside the area is
dropped before calling the VDI.

## Pending / risks on real hardware

- **Not tested on a real QL.**
- Tested in `qlemu` and booted in sQLux with Trump Card and QIMI
  emulated; the mouse still needs to be tried by hand in sQLux and on real
  hardware. There are no desk accessories (DESK*.ACC) and no GDOS (only the
  font loading, see above).
- `.FNT` fonts have only been tried with the ones from `tools/mkfnt.py`, not
  with real GDOS fonts.

## Licences

**The disks are not freely redistributable as they are:** `gem_boot.img` (and
`build/gem_bin`) carry the 6×10 font taken from the QL ROM, which is not this
project's. The development disks and `gem_sys.img` come from the GEMPORT kit
(GPL v2; `tools/getkit.py` extracts them to `gemport/dev` and `gemport/apps`).
`gem_extra.img` has KERMIT (Columbia University: "contact Columbia University
for information about redistribution restrictions") and MINCE (Mark of the
Unicorn): they are not in the repository (`kit/` is in `.gitignore`) and those
two files should not be redistributed without checking.


GEMDOS, the AES, the Desktop and the VDI patterns and 6×6 font are from
GEMPORT, released by Caldera under GPL v2 (see `gemport/LICENSE.TXT`).
Musashi is MIT licensed (`emu/musashi/readme.txt`). The keyboard table
follows Minerva's (GPL).
