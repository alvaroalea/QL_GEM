# GEM for the Sinclair QL, on top of QDOS

[![English](https://img.shields.io/badge/Language-English-blue)](README.en.md)
[![Español](https://img.shields.io/badge/Language-Español-red)](README.md)

A port of GEM (the AES and Desktop from GEMPORT, plus a VDI of its own) to
the **stock QL**: GEM runs as one more QDOS program, **with no GEMDOS, no
Trump Card/QICT card and no RAM disk**. Disks, keyboard and clock are
QDOS's (`FLP1_`, `WIN1_`, `RAM1_`...); GEM only touches the screen and the
mouse directly. The design, phases and decisions are in `GENonQDOS.md` (in
Spanish).

Machine: a QL with at least 640K of RAM (128K internal + 512K), Minerva or
JS, **no TK2**, and optionally a QIMSI or QIMI mouse.

Sister project: [`QL_CPM68K`](https://github.com/alvaroalea/QL_CPM68K).

## Usage

    make ql        # build/q/gemql/ (the files, FLP1_ for sQLux),
                   # build/q/gemql.img (720K QDOS floppy) and
                   # build/q/gemql_win.win (8 MB QLWA hard disk, boot win1_)

With the disk in `FLP1_`, `boot` runs `EXEC_W flp1_qgem5`, the Desktop
appears and, on exit, SuperBASIC comes back. With the `.win` (as `WIN1_`) start
with `LRUN win1_boot`.

**System drive P:** GEM (`qgem5`, `GEM_PRG`, the `.RSC`, fonts, `GEM_DRV`, `GEM_MOUSE`,
`GEM_KEY`...) is always read from drive **P:**, which points to where it was booted. That is all
the SuperBASIC variable of `boot` says: `D$="WIN2_GEM"` + `EXEC_W win2_gem_qgem5` (`FLP1`,
`WIN1`, `WIN2_GEM`...: a QDOS prefix of up to 15 characters). The other drives come from the
text file **`P:\GEM_DRV`** (`A=FLP1 B=FLP2 C=WIN1 M=RAM1 E=WIN2_GAMES ...`, letters A-O; no
detection: only the drives written there exist; without the file A=FLP1, B=FLP2, C=WIN1,
M=RAM1). The Desktop draws each drive from its `#M` line of `DESKTOP_INF` (up to 4x4 icons,
tested with 15); P: has no icon. So the same `DESKTOP_INF` works booting from floppy or hard
disk. `tools/qdisk.py --boot win2_gem_ --win 8 --name X [--drives A=FLP1,B=FLP2,C=WIN1,...]`
makes the disk for another path (`boot`, `GEM_DRV`, `DESKTOP_INF` and names inside the image).
An application that fails (divide by zero, address error, illegal instruction) is caught by
`MT.TRAPV`: it is removed from the AES and the Desktop goes on.

- **Memory:** 640K minimum; tested with 640K, 768K and 4M.
- **Drives:** inside GEM paths are `A:\DIR\NAME.EXT`; QOS translates them to
  QDOS (`FLP1_DIR_NAME_EXT`). Each letter is a QDOS prefix of up to 15 characters
  (`WIN2_GEM` = the `gem` subdirectory of `WIN2_`). Names up to 36 characters; the
  extension is what follows the last `_`.
- **Mouse:** it cannot be detected. The file **`P:\GEM_MOUSE`** says which
  one: `QIMSI`, `QIMI`, `THOR`, `ICE` or `KEYS`. With no file (or `KEYS`) the keyboard is used, and the
  images ship `QIMSI`. With the keyboard: Ctrl+cursors move the pointer (8 pixels, 2 with
  Shift), **F1** clicks, **F2** double clicks, **F3** holds the button (F3 again lets it go:
  drag). The BASIC program
  **`config`** (`LRUN flp1_config`, or `win1_config`) shows the menu (1 QIMSI, 2 QIMI,
  3 KEYS, 4 THOR, 5 ICE, X exit without changes) and rewrites `GEM_MOUSE`.
  `THOR` is the CST Thor mouse (PIA at `$FE040`, external interrupt; RAMTOP < 1016 K). `ICE` is the
  Eidersoft mICE (bus at `$FFFE`, no interrupts: sampled in bursts, and GEM's idle loop does not
  sleep; with the mICE ROM, leave the ICE desktop with QUIT first).
- **Keyboard:** the `GEM_KEY` table (`GEM_KEY_EN`/`GEM_KEY_ES`) can be edited.
- **Programs:** the Desktop starts GEMDOS-format `.APP`/`.PRG` files (`$601A`)
  with `Pexec`; `HELLO`, `DOODLE`, `RCS`, `FONDO`, `NOTEPAD`, `MINES`,
  `KLONDIKE`, `FREECELL`, `DATE`, `TIME` and `SIZE68` are on the disk. Console
  programs open a QDOS window. To build your own: `tools/mkgem.py -o X.APP
  X.c` (`libgem`, `-Qint=16`).

## How it is built

- `gemport/`: GEMPORT binaries (GEM.PRG, DESKTOP.APP...), patched from their
  disassembly (`gemsrc/dri/`, `tools/qpatch.py`) so that they call QOS through
  a system table instead of `trap`.
- `src/`: the `qboot` loader (QDOS job + relocated image), the platform layer
  (`qplat.s`: mouse, keyboard, clock, screen), QOS (`qos.s`: what GEMDOS gave:
  memory, files, `Pexec`, console) and the `qsys*.s` images.
- `gemsrc/`: the VDI for the QL screen (mode 4, 512×256, 4 colours) and the
  applications; `gemsrc/libgem/`: the GEM C library (AES, VDI, floating point).
- `tools/qbuild.py`, `tools/qdisk.py` build the system and the disk.

The VDI (`gemvdi*.s`): physical and virtual workstations, clipping, lines with
styles and width, polygons and fills with DRI's 36 patterns, markers, GDPs,
text with effects and alignment, `vro_cpyfm`, `vrt_cpyfm`, `vr_trnfm`, contour
fill, mouse cursor with `vsc_form`, `vex_*` and string/locator input. Fonts:
6×10 (85×25 characters) and 6×6 (from GEMPORT). Colours as on the Atari ST
medium resolution: 0 white, 1 black, 2 red, 3 green.

## Tests

They run in headless sQLux (`~/src/sQLux-mcp`), with Minerva 1.98 and JS,
after `make ql`:

    make test            # dri-check + test/phase2..8.py on js and min
    python3 test/phase8.py js nomouse     # just one

- `phase2`-`phase4`: loader, platform layer and QOS (87 file checks).
- `phase5`-`phase7`: Desktop, paths, disks, fonts, clock, floating point and
  each application as the desktop.
- `phase8`: memory matrix (640K/768K/4M), 100 boot/exit cycles with no
  `MT.FREE` leak, 100 `Pexec`, 285 keys in a row and the keyboard mouse.

## Fonts

The VDI has two built-in fonts (6×10 and 6×6, face 1) and can load more GEM
fonts (`.FNT`, the GEM/Atari format: 88-byte header, offset table and bitmap
form; 68000 byte order):

- `vst_load_fonts` (119) reads `ASSIGN_SYS` from the root of the boot drive
  (where GEM.PRG was loaded from) and loads the fonts it names; it returns how
  many. `vst_unload_fonts` (120) drops them all.
- `ASSIGN.SYS` format (simplified, not the full GDOS one): `;` comment,
  `path = C:\FONTS\` (default: root of the boot drive), one file name per line
  (a leading word `font` is ignored); lines starting with a digit (GDOS
  device drivers) are ignored.
- The fonts go to a **64K pool** (`FONT_POOL`, see `gemvdi_font.s`); 16 fonts fit. With 640K the 6 fonts of the disk
  load (`test/phase7.py`).
- `vst_font`, `vst_point`, `vst_height` choose by face (id) and size;
  `vqt_name`, `vqt_fontinfo`, `vqt_width` and `vqt_extent` report on the
  current font; widths are per character (proportional fonts); bold, light,
  italic and underline work with any font.
- Limits: fonts in 8086 byte order are rejected; the horizontal offset table
  is ignored; characters wider than 16 pixels are clipped; there is no text
  rotation (`vst_rotation` does nothing).
- `tools/mkfnt.py` makes two sample fonts from the GEMPORT 6×6 one
  (`BIG6.FNT`, 12×12, and `PROP.FNT`, proportional), which `make ql` puts on the disk with an
  `ASSIGN_SYS`.

## Desktop pattern

`FONDO.APP` (`gemsrc/apps/fondo.s`, on the GEM disk) is
the GEM version of QMac's "Desktop Pattern" (`qback.c` of QL_Mac, same author,
GPL3): an 8×8 pixel, 4 colour pattern edited on a grid (click or drag), 20
preset patterns in a list, a palette, a preview and Apply. It is a real GEM window (title bar, closer, mover; it handles `WM_REDRAW`, `WM_MOVED`, `WM_CLOSED`), not a modal dialog. The language is
chosen at build time: `QLANG=es make ql` (default `en`).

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
opened, "Green bricks" chosen and saved (`tools/qdisk.py` makes it and puts it
on the disk; deleting it brings back the checkerboard). `FONDO.APP` starts on
the wallpaper there is (escape 1002) and marks the preset if it is one.

Apply saves the tile in `WALLPAPR_DAT` (16 bytes) on the boot drive (`FLP1_`), and the VDI reads it at start.

## Sources of DESKTOP.APP, COMMAND.PRG and GEM.PRG

The GEMPORT kit only has these three programs as binaries. `gemsrc/dri/` has
their **commented disassembly**, which assembles (vasm) to the identical file,
byte by byte, with its symbol table and relocation table:

    make dri-check      # assemble gemsrc/dri/*.s and compare with gemport/gem/
                        # (`make test` does it too)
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

The disk has `MINES.APP` (Minesweeper), `KLONDIKE.APP` and `FREECELL.APP`,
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
`QLANG=es make ql` (default `en`).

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
The file selector is the AES's (`fsel_input`, the "ITEM SELECTOR"). Note:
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

- **Not tested on a real QL**; everything verified is sQLux (JS and Minerva
  1.98).
- There are no desk accessories (`DESK*.ACC`) and no GDOS (only font loading).
  `.FNT` fonts have only been tried with the ones from `tools/mkfnt.py`.
- A program that hangs or executes something illegal does not return to the
  Desktop (phase 9 of `GENonQDOS.md`).
- **Future improvement: get the patches out of `tools/qpatch.py`.** Today the
  QL AES and Desktop come from `gemsrc/dri/*.s` (identical to the Atari binary,
  for `make dri-check`) plus text replacements in `qpatch.py`. The goal is to
  work directly on the port's own `.s` sources (with the changes already in,
  including fixes to bugs of the original binary, such as the `fs_sset`
  clamp) and keep the Atari binary only as a reference.

## Licences

**The disk is not freely redistributable as it is:** it carries the 6×10 font
taken from the QL ROM, which is not this project's (it is extracted when
building; the ROM is not included). The sample programs come from the GEMPORT
kit (GPL v2; `tools/getkit.py` extracts them to `gemport/dev` and
`gemport/apps`). `kit/extra/` (KERMIT, MINCE, MCONFIG) is not used and is not
in the repository.

GEM, the AES, the Desktop and the VDI patterns and 6×6 font are from GEMPORT,
released by Caldera under GPL v2 (see `gemport/LICENSE.TXT`). The keyboard
table follows Minerva's (GPL).
