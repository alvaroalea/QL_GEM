# GEM para Sinclair QL, sobre QDOS

[![English](https://img.shields.io/badge/Language-English-blue)](README.en.md)
[![Español](https://img.shields.io/badge/Language-Español-red)](README.md)

Port de GEM (AES + Desktop de GEMPORT, y un VDI propio) al **QL tal cual**:
GEM se ejecuta como un programa más de QDOS, **sin GEMDOS, sin tarjeta
Trump Card/QICT y sin disco RAM**. Los discos, el teclado y el reloj son los
de QDOS (`FLP1_`, `WIN1_`, `RAM1_`...); GEM solo toca directamente la pantalla
y el ratón. El diseño, las fases y las decisiones están en `GENonQDOS.md`.

Requisitos de la máquina: un QL con 640K de RAM como mínimo (128K internos +
512K), Minerva o JS, **sin TK2**, y opcionalmente un ratón QIMSI o QIMI.

Proyecto hermano: [`QL_CPM68K`](https://github.com/alvaroalea/QL_CPM68K).

## Uso

    make ql        # build/q/gemql/ (los ficheros, FLP1_ para sQLux),
                   # build/q/gemql.img (disquete QDOS de 720K) y
                   # build/q/gemql_win.win (disco duro QLWA de 8 MB, arranque win1_)

Con el disco en `FLP1_`, el `boot` ejecuta `EXEC_W flp1_qgem5`, aparece el
Desktop y, al salir, vuelve SuperBASIC. Con el `.win` (en `WIN1_`) se arranca
con `LRUN win1_boot`.

**Unidad de sistema P:** GEM (`qgem5`, `GEM_PRG`, los `.RSC`, las fuentes, `GEM_DRV`,
`GEM_MOUSE`, `GEM_KEY`...) se lee siempre de la unidad **P:**, que apunta a donde se
arrancó. Es lo único que dice la variable de SuperBASIC del `boot`: `D$="WIN2_GEM"` +
`EXEC_W win2_gem_qgem5` (`FLP1`, `WIN1`, `WIN2_GEM`...: un prefijo QDOS de hasta 15
caracteres). El resto de unidades salen del fichero de texto **`P:\GEM_DRV`**
(`A=FLP1 B=FLP2 C=WIN1 M=RAM1 E=WIN2_JUEGOS ...`, letras A-O; no hay autodetección:
solo existen las que se escriben; sin fichero valen A=FLP1, B=FLP2, C=WIN1, M=RAM1).
El Desktop pinta cada unidad con la línea `#M` de `DESKTOP_INF` (hasta 4x4 iconos,
comprobado con 15); P: no lleva icono. Así el mismo `DESKTOP_INF` sirve arrancando de
disquete o de disco duro. `tools/qdisk.py --boot win2_gem_ --win 8 --name X
[--drives A=FLP1,B=FLP2,C=WIN1,...]` genera el disco para otra ruta (`boot`,
`GEM_DRV`, `DESKTOP_INF` y nombres dentro de la imagen). Una aplicación que falla
(división por cero, error de dirección, instrucción ilegal) la atrapa `MT.TRAPV`: se da de
baja en el AES y se vuelve al Desktop.

- **Memoria:** 640K mínimo, comprobado con 640K, 768K y 4M.
- **Unidades:** dentro de GEM las rutas son `A:\DIR\NOMBRE.EXT`; QOS las traduce
  a QDOS (`FLP1_DIR_NOMBRE_EXT`). Cada letra es un prefijo QDOS de hasta 15 caracteres
  (`WIN2_GEM` = subdirectorio `gem` de `WIN2_`). Nombres de hasta 36 caracteres; la
  extensión es lo que sigue al último `_`.
- **Ratón:** no se puede detectar. El fichero **`P:\GEM_MOUSE`** dice cuál:
  `QIMSI`, `QIMI`, `THOR`, `ICE` o `KEYS`. Sin fichero (o con `KEYS`) se usa el teclado, y las imágenes
  traen `QIMSI`. Con el teclado: Ctrl+cursores mueven el puntero (8 píxeles, con
  Mayúsculas 2), **F1** clic, **F2** doble clic, **F3** mantiene el botón (otra vez F3 lo
  suelta: arrastrar). El
  programa BASIC **`config`** (`LRUN flp1_config`, o `win1_config`) muestra el menú
  (1 QIMSI, 2 QIMI, 3 KEYS, 4 THOR, 5 ICE, X salir sin cambios) y reescribe `GEM_MOUSE`.
  `THOR` es el ratón del CST Thor (PIA en `$FE040`, interrupción externa; RAMTOP < 1016 K). `ICE` es el
  mICE de Eidersoft (bus en `$FFFE`, sin interrupciones: se muestrea en ráfagas y el reposo de
  GEM no duerme; con la ROM del mICE hay que salir antes del escritorio ICE con QUIT).
- **Teclado:** la tabla `GEM_KEY` (`GEM_KEY_EN`/`GEM_KEY_ES`) se puede editar.
- **Programas:** el Desktop lanza `.APP`/`.PRG` de GEMDOS (formato `$601A`) con
  `Pexec`; `HELLO`, `DOODLE`, `RCS`, `FONDO`, `NOTEPAD`, `MINES`, `KLONDIKE`,
  `FREECELL`, `DATE`, `TIME` y `SIZE68` van en el disco. Los de consola abren una
  ventana QDOS. Para compilar los propios: `tools/mkgem.py -o X.APP X.c`
  (`libgem`, `-Qint=16`).

## Cómo está hecho

- `gemport/`: binarios de GEMPORT (GEM.PRG, DESKTOP.APP, etc.), que se parchean
  desde su desensamblado (`gemsrc/dri/`, `tools/qpatch.py`) para que llamen a
  QOS por una tabla del sistema en vez de por `trap`.
- `src/`: cargador `qboot` (trabajo QDOS + imagen reubicada), plataforma
  (`qplat.s`: ratón, teclado, reloj, pantalla), QOS (`qos.s`: lo que daba
  GEMDOS: memoria, ficheros, `Pexec`, consola), y las imágenes `qsys*.s`.
- `gemsrc/`: el VDI para la pantalla del QL (modo 4, 512×256, 4 colores) y las
  aplicaciones; `gemsrc/libgem/`: biblioteca C de GEM (AES, VDI, coma flotante).
- `tools/qbuild.py`, `tools/qdisk.py`: construyen el sistema y el disco.

El VDI (`gemvdi*.s`): estaciones físicas y virtuales, recorte, líneas con
estilos y grosor, polígonos y rellenos con las 36 tramas de DRI, marcadores,
GDPs, texto con efectos y alineación, `vro_cpyfm`, `vrt_cpyfm`, `vr_trnfm`,
relleno por contorno, cursor de ratón con `vsc_form`, `vex_*` y entrada de
cadena/locator. Fuentes: 6×10 (85×25 caracteres) y 6×6 (de GEMPORT). Colores
como el Atari ST en media resolución: 0 blanco, 1 negro, 2 rojo, 3 verde.

## Pruebas

Se ejecutan en sQLux sin pantalla (`~/src/sQLux-mcp`), con Minerva 1.98 y JS,
tras `make ql`:

    make test            # dri-check + test/phase2..8.py en js y min
    python3 test/phase8.py js nomouse     # una sola

- `phase2`-`phase4`: cargador, plataforma y QOS (87 comprobaciones de ficheros).
- `phase5`-`phase7`: Desktop, rutas, discos, fuentes, reloj, coma flotante y cada
  aplicación como escritorio.
- `phase8`: matriz de memoria (640K/768K/4M), 100 ciclos de arranque y salida
  sin fugas de `MT.FREE`, 100 `Pexec`, 285 teclas seguidas y ratón por teclado.

## Fuentes

El VDI trae dos fuentes fijas (6×10 y 6×6, cara 1) y puede cargar más fuentes
de GEM (`.FNT`, formato de GEM/Atari: cabecera de 88 bytes, tabla de
desplazamientos y matriz de bits; orden de bytes del 68000):

- `vst_load_fonts` (119) lee `ASSIGN_SYS` de la raíz de la unidad de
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
  GEMPORT (`BIG6.FNT`, 12×12, y `PROP.FNT`, proporcional), que `make ql` pone en el disco con
  un `ASSIGN_SYS`.

## Fondo del escritorio

`FONDO.APP` (en `gemsrc/apps/fondo.s`, en el disco de GEM)
es la versión para GEM de «Fondo del escritorio» de QMac (`qback.c` de
QL_Mac, del mismo autor, GPL3): una trama de 8×8 píxeles con 4 colores que se
edita sobre una cuadrícula (clic o arrastrar), 20 fondos predefinidos con su
lista, paleta, vista previa y Aplicar. Es una ventana GEM de verdad (barra de título, cierre y mover; el AES le manda `WM_REDRAW`, `WM_MOVED`, `WM_CLOSED`), no un diálogo modal. El idioma se elige al construir:
`QLANG=es make ql` (por defecto `en`).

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
hubiera abierto `FONDO.APP`, elegido «Ladrillo verde» y guardado (`tools/qdisk.py` lo crea
y lo pone en el disco; borrarlo devuelve el damero).
`FONDO.APP` arranca con el fondo que haya (escape 1002) y marca el preset si
es uno.

Aplicar guarda la trama en `WALLPAPR_DAT` (16 bytes) en la unidad de arranque (`FLP1_`), y el VDI la lee al arrancar.

## Fuentes de DESKTOP.APP, COMMAND.PRG y GEM.PRG

El kit GEMPORT solo trae estos tres programas como binarios. `gemsrc/dri/`
tiene su **desensamblado comentado**, que se ensambla (vasm) al fichero
idéntico, byte a byte, con su tabla de símbolos y su tabla de reubicación:

    make dri-check      # ensambla gemsrc/dri/*.s y compara con gemport/gem/
                        # (también lo hace `make test`)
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

El disco lleva `MINES.APP` (Buscaminas), `KLONDIKE.APP` y `FREECELL.APP`,
los tres de QMac (`src/apps/` de QL_Mac, mismo autor, GPL3), sin tocar apenas
el fuente (`gemsrc/qmgem/`; se quitaron los acentos de los textos: la fuente
del sistema no los tiene). En vez de reescribirlos, `gemsrc/qmgem/qm_gem.c`
implementa sobre el AES y el VDI la parte de la API de QMac que usan: ventana
(`wind_*`), barra de menús (Desk con «Acerca de» y el menú del juego, con sus
atajos ^N ^Q ^Z), colores de QMac, texto, mapas de bits (`vrt_cpyfm`), etiquetas,
botones y casillas, eventos con `evnt_multi`, alertas y una caja de texto
(`form_do`). El reloj de 1/50 s es la función 12 de la BIOS (privada).

Se construyen con el compilador C de QMac (`c68`, xtc68: `qcc` debe estar en el
PATH): `tools/mkgame.py` (sobre `tools/mkgem.py`) compila a
ensamblador, `tools/c68asm.py` lo pasa a sintaxis de vasm (`rtl.s` de libgem: arranque,
aritmética de 32 bits, trampas del AES/VDI y funciones de cadena), lo ensambla a
tres direcciones para sacar las reubicaciones y escribe un programa GEMDOS. Idioma
con `QLANG=es make ql` (por defecto `en`).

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
línea de órdenes, que el arranque del programa pasa a `main`). El selector de ficheros es el del AES (`fsel_input`, el «ITEM SELECTOR»). Ojo:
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

- **No se ha probado en un QL real**; todo lo verificado es sQLux (JS y
  Minerva 1.98).
- No hay accesorios de escritorio (`DESK*.ACC`) ni GDOS (solo la carga de
  fuentes). Las fuentes `.FNT` se han probado solo con las de `tools/mkfnt.py`.
- Un programa que se cuelga o ejecuta algo ilegal no vuelve al Desktop (fase 9
  de `GENonQDOS.md`).
- **Mejora futura: sacar los parches de `tools/qpatch.py`.** Hoy el AES y el
  Desktop del QL salen de `gemsrc/dri/*.s` (idéntico al binario de Atari, para
  `make dri-check`) más reemplazos de texto en `qpatch.py`. Lo deseable es
  trabajar directamente con fuentes `.s` propias del port (con los cambios ya
  dentro, incluidas las correcciones de fallos del binario original, como el
  recorte de `fs_sset`) y dejar el binario de Atari solo como referencia.

## Licencias

**El disco no es libremente redistribuible tal cual:** lleva la fuente 6×10
sacada de la ROM del QL, que no es de este proyecto (se extrae al construir;
la ROM no se incluye). Los programas de ejemplo vienen del kit GEMPORT
(GPL v2, `tools/getkit.py` los extrae a `gemport/dev` y `gemport/apps`).
`kit/extra/` (KERMIT, MINCE, MCONFIG) no se usa ni está en el repositorio.

GEM, el AES, el Desktop y las tramas y la fuente 6×6 del VDI son de GEMPORT,
liberado por Caldera con GPL v2 (ver `gemport/LICENSE.TXT`). La tabla de
teclado sigue la de Minerva (GPL).
