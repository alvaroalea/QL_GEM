# GEM para Sinclair QL + Trump Card + ratón QIMI

[![English](https://img.shields.io/badge/Language-English-blue)](README.en.md)
[![Español](https://img.shields.io/badge/Language-Español-red)](README.md)

Port de GEM (GEMDOS + AES + Desktop, de GEMPORT) a un QL con:

- **Trump Card** (Miracle Systems): RAM de expansión y controladora WD1770.
- **Interfaz de ratón QIMI**.

> **Estado (fase 1 de `GENonQDOS.md`):** la tarjeta QICT ya no existe en el
> código. Sin ella GEMDOS no puede escribir los vectores del 68008 (están en
> la ROM), así que **el sistema GEMDOS actual no arranca** hasta que el
> port a QDOS (fases 2-5) lo sustituya. La última versión que funcionaba con
> la tarjeta está en el historial de git (commit `2453555`).

Proyecto hermano: [`QL_CPM68K`](https://github.com/alvaroalea/QL_CPM68K) (CP/M-68K en la misma máquina; comparten
cargador y BIOS básica, copiados en `src/`).

## Uso

`make` genera dos discos:

- `build/gem_boot.img`: disco QDOS de arranque, con `boot`, `gem_bin`
  (el sistema) y `gem_rd` (la imagen del disco RAM). Con él en FLP1_ el QL
  arranca GEM: el `boot` hace `LBYTES flp1_gem_bin` y `CALL`, como el de
  CP/M, y aparece el Desktop.
- `build/gem_dev.img` y `build/gem_dev2.img`: el sistema de desarrollo en C
  de Digital Research para el 68000 (preprocesador, compilador, ensamblador,
  enlazador, librerías C y de GEM, depurador SID...), del kit GEMPORT. Con el
  disco 1 en B: se compila y se enlaza desde COMMAND.PRG (ver su
  `README.TXT`); se ha comprobado que HELLO.C da un HELLO.APP de los mismos
  8883 bytes que el del kit.
- `build/gem_extra.img`: KERMIT, MINCE y MCONFIG (solo si hay `kit/extra/`:
  ver Licencias).
- `build/gem_sys.img`: disquete FAT con GEM completo, para FLP2_ cuando
  no hay memoria para el disco RAM.

Memoria: el sistema (59K) se reubica en lo alto de la RAM, como CP/M.

| RAM total | Qué pasa |
|---|---|
| menos de ≈436K | vuelta a BASIC con *out of memory* |
| ≈436K-788K | sin disco RAM: GEM.PRG se carga de B: (`gem_sys.img`) o A: |
| ≈789K o más | el cargador lee `gem_rd` con QDOS y monta el disco RAM C: |
| 4MB | probado: disco RAM, TPA de 3448K y búferes grandes del VDI |

**GEM no cabe en 384K.** GEM.PRG ocupa 77K y DESKTOP.APP 90K (40K de BSS);
con sus reservas necesitan unos 200K de TPA. En 384K, restando la pantalla,
el sistema y los búferes, solo quedan 148K. Con poca memoria el relleno por
contorno (`v_contourfill`) no hace nada: su mapa de 16K y su pila solo se
reservan si hay 256K o más de expansión.

Son los binarios de **GEMPORT** (Digital Research, 1985, liberado con GPL; kit para portar GEM a máquinas 68000, liberado por Caldera en 1999 con GPL v2). Se obtuvo de la sección «unofficial» de CP/M de retroarchive.org: <http://www.retroarchive.org/cpm/archive/unofficial/download/gemport.zip>. El `LICENSE.TXT` de `gemport/` es idéntico al del archivo:
el núcleo GEMDOS (`gemport/kernel/*.O`, enlazados con `tools/drilink.py`) y
GEM.PRG (AES), DESKTOP.APP, COMMAND.PRG, DOODLE.APP y HELLO.APP
(`gemport/gem`). Lo propio del QL está en `gemsrc/`:

- `gembios.s`: BIOS de GEMDOS (trap #13, numeración Atari/Lisa): consola,
  teclado con códigos de exploración tipo Atari, disqueteras, reloj de 50 Hz,
  vectores de excepción, interrupción del QIMI. Comparte `con.s`, `kbd.s` y
  `fd.s` con el BIOS de CP/M.
- `gemvdi*.s`: un VDI de GEM nuevo para la pantalla del QL (modo 4, 512×256,
  4 colores): estaciones físicas y virtuales con sus atributos, recorte,
  líneas con estilos y grosor, polígonos y rellenos con las 36 tramas de DRI,
  marcadores, GDPs (barras, círculos, elipses, arcos, sectores, cajas
  redondeadas, texto justificado), texto con efectos (negrita, atenuado,
  subrayado) y alineación, `vro_cpyfm` (16 operaciones lógicas, con
  solapamiento), `vrt_cpyfm`, `vr_trnfm`, relleno por contorno, cursor de ratón
  con `vsc_form`, `vex_butv/motv/curv/timv` y entrada de cadena/locator.
  Fuentes: 6×10 (la de la ROM del QL, con glifos nuevos para los controles de
  ventana; 85×25 caracteres, así caben los diálogos pensados para 80
  columnas) y 6×6 (de GEMPORT) para los rótulos de los iconos.
  Colores como el Atari ST en media resolución: 0 blanco, 1 negro, 2 rojo,
  3 verde.

Unidades GEMDOS:

| GEMDOS | Qué es |
|---|---|
| A: | FLP1_, disquete FAT12 de 720K (formato MS-DOS/Atari) |
| B: | FLP2_, igual |
| C: | disco RAM con los ficheros de GEM (unos 230K, 32K libres), unidad de arranque si hay memoria |

El disco RAM se pierde al apagar: lo que haya que guardar, a A: o B:. `tools/fatimg.py` crea imágenes FAT de 720K para probar.

Ratón: **QIMI** (botones en $1BF9C, movimiento en $1BFBC, reconocimiento en
$1BFBE, interrupción externa del ZX8302). Cada paso del ratón es un píxel.

## Cómo está hecho

- `gemport/`: binarios de GEMPORT (núcleo GEMDOS `kernel/*.O`, GEM.PRG,
  DESKTOP.APP, etc.).
- `tools/drilink.py`: enlazador del formato objeto de DRI en Python.
- `gemsrc/`: BIOS y VDI propios para el QL (ver arriba).
- `src/loader.s`: cargador QDOS (mueve la
  imagen a su sitio y arranca); `con.s`, `kbd.s`, `fd.s`: consola, teclado y
  disquete (WD1770).
- `tools/gembuild.py`: lo une todo. La fuente se extrae de una ROM del QL
  (por defecto Minerva 1.98), que no se incluye.

```
make          # build/gem_bin y los discos (gem_boot, gem_sys, gem_dev...)
make dist     # los discos en dist/
make test     # batería de pruebas en el emulador
```

Requisitos: python3, vasm (`vasmm68k_mot`) y gcc (para el emulador).

Para probarlo en un emulador se puede usar la rama `devel` de sQLux, en <https://github.com/alvaroalea/sQLux>.

## Pruebas

`emu/qlemu` es un banco de pruebas propio (núcleo Musashi 68000), no un
emulador general; emula ROM/RAM del QL, ZX8302, pantalla modo 4, RAM y WD1770
de la Trump Card y el ratón QIMI. `test/run_tests.sh` comprueba:

- GEM (`test/gem01_desktop.txt`, con el ratón QIMI emulado): el Desktop
  arranca, se abre la ventana de C: con doble clic, se lanza COMMAND.PRG, se
  hace DIR de C: y de un disquete FAT en B:, y se vuelve al Desktop.
- Tamaños de memoria: GEM con 384K (vuelta a BASIC), 640K (desde B:) y 4MB
  (disco RAM). La orden `ramtop K` del emulador fija la RAM.

- Juegos (`test/gem11_mines.txt`, `gem12_klondike`, `gem13_freecell`): cada
  uno hace de escritorio y se comparan CRC de la pantalla (el reparto sale del
  reloj de 50 Hz, determinista en el emulador).
- Fondo (`test/gem09_fondo.txt`, `test/gem10_fondo_boot.txt`): `FONDO.APP`
  hace de escritorio, se elige un fondo, Aplicar lo pone (CRC de la pantalla) y
  guarda `WALLPAPR.DAT`; el segundo arranca con el disco guardado y el fondo
  está desde el principio (gem10 depende de gem09).
- Herramientas de C (`test/gem08_devtools.txt`): desde COMMAND.PRG compila y
  ejecuta un programa de consola y compila HELLO.C a un HELLO.APP de 8883
  bytes.
- Fuentes (`test/gem06_fonts.txt`, `test/gem07_fonts_nopool.txt`): el programa
  `test/fonttest.s` sustituye a GEM.PRG, carga las fuentes de `ASSIGN.SYS`,
  y comprueba nombres, anchos proporcionales, efectos (CRC de la pantalla) y
  que con 512K no se carga ninguna. `test/mkfonttest.sh DIR` construye ese
  sistema; `emu/qlemu` tiene `crc`/`expectcrc X1 Y1 X2 Y2 [HEX]`.

Órdenes de depuración: `bpt ADDR`, `dump ADDR LEN`, `gemdos ENTRADA RTE` y
`vdilog gsx_vdi`.

## Fuentes

El VDI trae dos fuentes fijas (6×10 y 6×6, cara 1) y puede cargar más fuentes
de GEM (`.FNT`, formato de GEM/Atari: cabecera de 88 bytes, tabla de
desplazamientos y matriz de bits; orden de bytes del 68000):

- `vst_load_fonts` (119) lee `ASSIGN.SYS` de la raíz de la unidad de
  arranque (de donde se cargó GEM.PRG) y carga las fuentes que nombra;
  devuelve cuántas. `vst_unload_fonts` (120) las descarta todas.
- Formato de `ASSIGN.SYS` (simplificado, no es el de GDOS completo):
  `;` comentario, `path = C:\FUENTES\` (por defecto, la raíz de la unidad de
  arranque), un nombre de fichero por línea (la palabra `font` delante se
  ignora); las líneas que empiezan por un dígito (controladores de GDOS) se
  ignoran.
- Las fuentes van a un **depósito de 64K** que se reserva al arrancar del
  final de la TPA, solo si quedan al menos 200K de TPA (unos 607K de RAM o
  más); con menos RAM no se carga nada y `vst_load_fonts` devuelve 0. Caben
  16 fuentes.
- `vst_font`, `vst_point`, `vst_height` eligen por cara (id) y tamaño;
  `vqt_name`, `vqt_fontinfo`, `vqt_width` y `vqt_extent` dan datos de la
  fuente actual; los anchos son por carácter (fuentes proporcionales);
  negrita, atenuado, cursiva y subrayado funcionan con cualquier fuente.
- Límites: no se admiten fuentes en orden de bytes del 8086; se ignora la
  tabla de desplazamientos horizontales; los caracteres de más de 16 píxeles
  se recortan; no hay rotación de texto (`vst_rotation` no hace nada).
- `tools/mkfnt.py` genera dos fuentes de ejemplo a partir de la 6×6 de
  GEMPORT (`BIG6.FNT`, 12×12, y `PROP.FNT`, proporcional), que `make` pone con
  un `ASSIGN.SYS` en el disco RAM y en `gem_sys.img`.

## Fondo del escritorio

`FONDO.APP` (en `gemsrc/apps/fondo.s`, en los discos GEM y en el disco RAM)
es la versión para GEM de «Fondo del escritorio» de QMac (`qback.c` de
QL_Mac, del mismo autor, GPL3): una trama de 8×8 píxeles con 4 colores que se
edita sobre una cuadrícula (clic o arrastrar), 20 fondos predefinidos con su
lista, paleta, vista previa y Aplicar. Es una ventana GEM de verdad (barra de título, cierre y mover; el AES le manda `WM_REDRAW`, `WM_MOVED`, `WM_CLOSED`), no un diálogo modal. El idioma se elige al construir:
`make QLANG=es` (por defecto `en`).

El AES pinta el fondo con `vr_recfl`, estilo de relleno 4 y color 4 (el gris
del árbol de escritorio de `GEM.RSC`). Cuando hay un fondo puesto, el VDI usa
la trama en ese relleno y solo en ese (`gemsrc/gemvdi_wall.s`). Escapes
privados de este VDI (`v_escape`, subfunción en `contrl[5]`; la trama son 8
palabras en `intin`, una por fila, 2 bits por píxel con el índice de color de
GEM, el primer píxel en los bits 15-14): 1000 pone el fondo, 1001 lo quita,
1002 pregunta si hay, 1003 rellena un rectángulo con la trama de `intin` (vista
previa) y 1004 da la letra de la unidad de arranque.

Sin `WALLPAPR.DAT` el escritorio es el damero de siempre. Los discos de la
distribución llevan un `WALLPAPR.DAT` con **ladrillos verdes**, como si se
hubiera abierto `FONDO.APP`, elegido «Ladrillo verde» y guardado (con el disco
RAM lo que se elige se pierde en cada arranque; `tools/gembuild.py` lo crea y
lo pone en el disco RAM y en `gem_sys.img`; borrarlo devuelve el damero).
`FONDO.APP` arranca con el fondo que haya (escape 1002) y marca el preset si
es uno.

Aplicar guarda la trama en `WALLPAPR.DAT` (16 bytes) en la raíz de la unidad de
arranque, y el VDI la lee al arrancar. Con el disco RAM como unidad de arranque
eso se pierde al apagar: para conservarla hay que ponerla en el disco RAM al
construirlo (`apps/WALLPAPR.DAT` y `--extra-ram`), o arrancar desde un disco FAT.

## Fuentes de DESKTOP.APP, COMMAND.PRG y GEM.PRG

El kit GEMPORT solo trae estos tres programas como binarios. `gemsrc/dri/`
tiene su **desensamblado comentado**, que se ensambla (vasm) al fichero
idéntico, byte a byte, con su tabla de símbolos y su tabla de reubicación:

    make dri-check      # ensambla gemsrc/dri/*.s y compara con gemport/gem/
                        # (también lo hace make test)
    make dri            # los regenera (baja los fuentes C de GEM/3 a kit/gem3src)

- `desktop.s`, `command.s`, `gem.s` (+ `.sym`, la tabla de símbolos original) y
  `gemdefs.inc` (nombres de las llamadas de GEMDOS, BIOS, XBIOS y AES, tipos,
  banderas y estados de objeto, mensajes de ventana).
- El código se halla siguiendo el programa desde cada símbolo (se reconstruye
  el 100 % del texto de DESKTOP y GEM, y todo COMMAND salvo una
  instrucción `andi.b` con el inmediato extendido en signo, que sale como
  palabras). Las direcciones absolutas del programa son etiquetas (`L_xxxx`,
  `B_xxxx` en el bss), no números.
- Los nombres de las funciones salen de la tabla de símbolos (cortados a 8
  caracteres) completados con los fuentes C de **GEM/3** (`gemfull.zip`, Caldera,
  GPL v2: AES y Desktop, versión 3.13 para 8086; 258 funciones del Desktop y 310
  del AES coinciden). Cada función lleva su declaración C, el comentario del
  fuente, el módulo (`DESKFUN.C`...), y los parámetros (`8(a6)` → `; defbut`)
  y locales que se pueden comprobar contra el código. Los de COMMAND salen de
  los símbolos de depuración del compilador. Las llamadas a GEMDOS/BIOS/XBIOS,
  los opcodes de AES y las trampas `trap #2` llevan nombre.
- Los fuentes de GEM/3 son más nuevos y de otro procesador: no se asume que el
  binario sea su compilación; solo se escribe lo que cuadra con el código.
- Las herramientas: `tools/m68kdis.py` (decodificador 68000),
  `tools/prgdis.py` (desensamblador de `.PRG` con símbolos DRI),
  `tools/prgannot.py` y `tools/gemcsrc.py` (comentarios y nombres),
  `tools/prgbuild.py` (reconstruye el `.PRG` y lo compara) y `tools/gemdri.py`.

## Juegos de QMac

`gem_sys.img` lleva `MINES.APP` (Buscaminas), `KLONDIKE.APP` y `FREECELL.APP`,
los tres de QMac (`src/apps/` de QL_Mac, mismo autor, GPL3), sin tocar apenas
el fuente (`gemsrc/qmgem/`; se quitaron los acentos de los textos: la fuente
del sistema no los tiene). En vez de reescribirlos, `gemsrc/qmgem/qm_gem.c`
implementa sobre el AES y el VDI la parte de la API de QMac que usan: ventana
(`wind_*`), barra de menús (Desk con «Acerca de» y el menú del juego, con sus
atajos ^N ^Q ^Z), colores de QMac, texto, mapas de bits (`vrt_cpyfm`), etiquetas,
botones y casillas, eventos con `evnt_multi`, alertas y una caja de texto
(`form_do`). El reloj de 1/50 s es la función 12 de la BIOS (privada).

Se construyen con el compilador C de QMac (`c68`, xtc68: `qcc` debe estar en el
PATH; si no está, `make` se salta los juegos): `tools/mkgame.py` (sobre `tools/mkgem.py`) compila a
ensamblador, `tools/c68asm.py` lo pasa a sintaxis de vasm (`rtl.s` de libgem: arranque,
aritmética de 32 bits, trampas del AES/VDI y funciones de cadena), lo ensambla a
tres direcciones para sacar las reubicaciones y escribe un programa GEMDOS. Idioma
con `make QLANG=es` (por defecto `en`).

### Bloc de notas (`NOTEPAD.APP`)

El Bloc de notas de QMac (`qedit.c`) hecho como programa GEM de verdad
(`gemsrc/qmgem/notepad.c`, sobre la misma capa `qm_gem.c`, ampliada): ventana
del AES con **barras de desplazamiento** (flechas, deslizadores), esquina de
tamaño y casilla de pantalla completa; menús **Archivo** (Nuevo, Abrir,
Guardar, Guardar como, Salir) y **Editar** (Cortar, Copiar, Pegar, Seleccionar
todo, Buscar, Buscar siguiente) con atajos ^N ^O ^S ^Q ^X ^C ^V ^A ^F ^G;
selección con ratón y con Mayúsculas+cursores; portapapeles por la carpeta de
recortes del AES (`scrp_read`, `SCRAP.TXT`); aviso de cambios sin guardar
(`form_alert`); documento de hasta 60 KB en un búfer con hueco, con CRLF o LF
(se conserva el del fichero). El Desktop lo asocia a **`*.TXT`** (`#G 0F 28
NOTEPAD.APP@ *.TXT@` en `DESKTOP.INF`, con su icono y el de documento de
texto): un doble clic en un `.TXT` lo abre con el fichero (el nombre llega en la
línea de órdenes, que el arranque del programa pasa a `main`). Está en el disco
RAM y en `gem_sys.img`. El selector de ficheros es el del AES (`fsel_input`, el «ITEM SELECTOR»). Ojo:
GEMDOS presta a un programa toda la memoria y el AES hace `Malloc` para ese
diálogo, así que si el programa no la devuelve `fsel_input` vuelve sin mostrar
nada; el arranque de los programas (`rtl.s` de libgem) hace `Mshrink` a su
tamaño (los de DRI lo hacen en su `APSTART`). No hay fuentes proporcionales, ni
ajuste de línea, ni imprimir.

### Los juegos como programas GEM

Etiquetas, botones y casilla de los juegos son **objetos del AES** (un árbol
sobre el contenido de la ventana: `G_BOXTEXT` y `G_BUTTON`, dibujados con
`objc_draw`; el botón se resalta con `objc_change` mientras se pulsa y solo
actúa si se suelta dentro). El repintado sigue la lista de rectángulos del
gestor de ventanas (`WF_FIRSTXYWH`), Return y Esc pulsan el botón por defecto y
el de cancelar, y el ratón se lee con `graf_mkstate` cada 20 ms (con
`evnt_button` se pierden los clics que llegan mientras el programa dibuja).
Este AES no tiene `form_button`.

### Iconos, menús y repintado de los juegos

Los cuatro programas tienen icono en el Desktop (`tools/mkicons.py` genera
`DESKLO.ICN`; el arte sale de los iconos de QMac, en `gemsrc/icons/`). El
Desktop tiene un número fijo de iconos (48) y un fichero de tamaño fijo, así
que el arte va sobre los mapas de bits de cuatro iconos de programa que aquí
no se usan (los de OUTPUT.APP y PAINT.APP y dos de «Instalar aplicación»), y
`DESKTOP.INF` los asigna por número. Los «Acerca de» dicen «para GEM». La
lista de fondos de `FONDO.APP` lleva una barra de desplazamiento como la de una
ventana (flechas con los caracteres de la fuente, pista punteada y deslizador
que se arrastra; en GEM la barra de las ventanas es un elemento de la ventana
del AES y no hay un objeto equivalente para diálogos, así que se construye con
objetos). Los juegos repintan solo lo que cambia: las áreas pendientes son una
lista de rectángulos que se unen si se tocan (mover una carta de una columna a
otra repinta esas dos, no las intermedias) y cada primitiva de dibujo fuera del
área se descarta antes de llamar al VDI.

## Pendiente / riesgos en hardware real

- **No se ha probado en un QL real.**
- Probado en `qlemu` y arrancado en sQLux con Trump Card y
  QIMI emulados; falta probar a mano el ratón en sQLux y en hardware real. No
  hay accesorios de escritorio (DESK*.ACC) ni GDOS (solo la carga de fuentes,
  ver más abajo).
- Las fuentes `.FNT` se han probado solo con las de `tools/mkfnt.py`, no con
  fuentes GDOS reales.

## Licencias

**Los discos no son libremente redistribuibles tal cual:**
`gem_boot.img` (y `build/gem_bin`) llevan la fuente 6×10 sacada de la ROM del
QL, que no es de este proyecto. Los discos de desarrollo y `gem_sys.img` son
del kit GEMPORT (GPL v2, `tools/getkit.py` los extrae a `gemport/dev` y
`gemport/apps`). `gem_extra.img` lleva KERMIT (Columbia University: "contact
Columbia University for information about redistribution restrictions") y
MINCE (Mark of the Unicorn): no están en el repositorio (`kit/` está en
`.gitignore`) y esos dos ficheros no deben redistribuirse sin comprobarlo.


GEMDOS, el AES, el Desktop y las tramas y la fuente 6×6 del VDI son de GEMPORT, liberado por Caldera con GPL v2 (ver `gemport/LICENSE.TXT`). Musashi tiene licencia MIT (`emu/musashi/readme.txt`). La tabla de teclado sigue la de Minerva (GPL).
