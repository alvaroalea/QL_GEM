# GEM para Sinclair QL + Trump Card + tarjeta OS de QICT + ratón QIMI

[![English](https://img.shields.io/badge/Language-English-blue)](README.en.md)
[![Español](https://img.shields.io/badge/Language-Español-red)](README.md)

Port de GEM (GEMDOS + AES + Desktop, de GEMPORT) a un QL con:

- **Trump Card** (Miracle Systems): RAM de expansión y controladora WD1770.
- **Tarjeta "OS MODULE ISS.C" de QICT (1984)**, la de este proyecto KiCad:
  1 KB de RAM que se superpone a $000-$3FF (vectores del 68008) al escribir
  en $3FE. GEMDOS necesita escribir los vectores de excepción.
- **Interfaz de ratón QIMI**.

Proyecto hermano: [`QL_CPM68K`](https://github.com/alvaroalea/QL_CPM68K) (CP/M-68K en la misma máquina; comparten
cargador y BIOS básica, copiados en `src/`).

## Uso

`make` genera dos discos:

- `build/gem_boot.img`: disco QDOS de arranque, con `boot`, `gem_bin`
  (el sistema) y `gem_rd` (la imagen del disco RAM). Con él en FLP1_ el QL
  arranca GEM: el `boot` hace `LBYTES flp1_gem_bin` y `CALL`, como el de
  CP/M, y aparece el Desktop.
- `build/gem_sys.img`: disquete FAT con GEM completo, para FLP2_ cuando
  no hay memoria para el disco RAM.

Memoria: el sistema (59K) se reubica en lo alto de la RAM, como CP/M.

| RAM total | Qué pasa |
|---|---|
| menos de ≈436K | vuelta a BASIC con *out of memory* |
| ≈436K-792K | sin disco RAM: GEM.PRG se carga de B: (`gem_sys.img`) o A: |
| ≈793K o más | el cargador lee `gem_rd` con QDOS y monta el disco RAM C: |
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
| C: | disco RAM con los ficheros de GEM (unos 290K, 64K libres), unidad de arranque si hay memoria |

El disco RAM se pierde al apagar: lo que haya que guardar, a A: o B:. `tools/fatimg.py` crea imágenes FAT de 720K para probar.

Ratón: **QIMI** (botones en $1BF9C, movimiento en $1BFBC, reconocimiento en
$1BFBE, interrupción externa del ZX8302). Cada paso del ratón es un píxel.

## Cómo está hecho

- `gemport/`: binarios de GEMPORT (núcleo GEMDOS `kernel/*.O`, GEM.PRG,
  DESKTOP.APP, etc.).
- `tools/drilink.py`: enlazador del formato objeto de DRI en Python.
- `gemsrc/`: BIOS y VDI propios para el QL (ver arriba).
- `src/loader.s`: cargador QDOS (detecta y pagina la tarjeta OS, mueve la
  imagen a su sitio y arranca); `con.s`, `kbd.s`, `fd.s`: consola, teclado y
  disquete (WD1770).
- `tools/gembuild.py`: lo une todo. La fuente se extrae de una ROM del QL
  (por defecto Minerva 1.98), que no se incluye.

```
make          # build/gem_bin, build/gem_boot.img, build/gem_sys.img
make test     # batería de pruebas en el emulador
```

Requisitos: python3, vasm (`vasmm68k_mot`) y gcc (para el emulador).

Para probarlo en un emulador se puede usar la rama `devel` de sQLux, en <https://github.com/alvaroalea/sQLux>.

## Pruebas

`emu/qlemu` es un banco de pruebas propio (núcleo Musashi 68000), no un
emulador general; emula ROM/RAM del QL, ZX8302, pantalla modo 4, RAM y WD1770
de la Trump Card, la tarjeta OS y el ratón QIMI. `test/run_tests.sh` comprueba:

- GEM (`test/gem01_desktop.txt`, con el ratón QIMI emulado): el Desktop
  arranca, se abre la ventana de C: con doble clic, se lanza COMMAND.PRG, se
  hace DIR de C: y de un disquete FAT en B:, y se vuelve al Desktop.
- Tamaños de memoria: GEM con 384K (vuelta a BASIC), 640K (desde B:) y 4MB
  (disco RAM). La orden `ramtop K` del emulador fija la RAM.

Órdenes de depuración: `bpt ADDR`, `dump ADDR LEN`, `gemdos ENTRADA RTE` y
`vdilog gsx_vdi`.

## Pendiente / riesgos en hardware real

- **No se ha probado en un QL real.**
- Probado en `qlemu` y arrancado en sQLux con Trump Card, tarjeta QICT y
  QIMI emulados; falta probar a mano el ratón en sQLux y en hardware real. No
  hay accesorios de escritorio (DESK*.ACC) ni GDOS; las fuentes no se pueden
  cargar (`vst_load_fonts` devuelve 0).

## Licencias

GEMDOS, el AES, el Desktop y las tramas y la fuente 6×6 del VDI son de GEMPORT, liberado por Caldera con GPL v2 (ver `gemport/LICENSE.TXT`). Musashi tiene licencia MIT (`emu/musashi/readme.txt`). La tabla de teclado sigue la de Minerva (GPL).
