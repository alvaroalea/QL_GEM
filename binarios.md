# Binarios sin código fuente

Programas y objetos que el port usa (o reparte en los discos) de los que solo
tenemos el binario y **nos falta el código fuente**. Todos vienen del kit
GEMPORT de Digital Research (GPL v2, Caldera 1999; `kit/gemport.zip`, que
`tools/getkit.py` extrae a `gemport/`), salvo lo que se indica en «Extras».

Lo que se escribe en este proyecto (`gemsrc/`: BIOS, VDI, FONDO.APP, juegos,
runtime C de QMac) **sí** tiene fuente y no está aquí.

**Actualización:** `DESKTOP.APP`, `COMMAND.PRG` y `GEM.PRG` ya tienen un
fuente reensamblable (`gemsrc/dri/`, ver el `README`): es un desensamblado
comentado que se ensambla al binario idéntico (`make dri-check`), con los
nombres y comentarios de los fuentes C de GEM/3 (`gemfull.zip`, que sí trae
el AES y el Desktop en C y en ensamblador 8086, versión 3.13, no la de este
binario). No son los fuentes originales del binario de 68000 (siguen faltando),
pero el fuente de GEM/3 es la mejor referencia que hay y está enlazado desde
los comentarios. Las secciones 1 y 4 de abajo, para esos tres programas, se
leen con esto en mente.

Qué hace cada programa es lo que se deduce de su nombre, del propio kit y de
los `README` de los discos; donde es una suposición lo dice.

## Qué fuente SÍ hay en el kit (para no buscarlo dos veces)

El `gemport.zip` trae fuente de: el VDI de referencia (`OEM/2`, `OEM/3`: C y
ensamblador, no lo usamos: el VDI del QL es propio), el BIOS de ejemplo
(`OEM/4`: `BIOSA.S`, `CONIO.C`...), los enlaces de C (`ISV/3/GSXBIND.C`
= VDIBIND, `CRYSIF.C` = AESBIND, `GEMDOSIF.C`, `APSTART.S`, `CRYSLIB.S`),
`HELLO.C`, `DOODLE.C`, `RSCREATE.C`, `KERMIT.C` y sus `KIO*.C`.
**No** trae fuente del AES, del Desktop, del núcleo GEMDOS ni de las
herramientas de C. (El AES y el Desktop en C sí están en otro archivo del
mismo origen, `gemfull.zip`, pero para 8086 y de una versión más nueva.)

## 1. Núcleo del sistema (lo más importante)

Sin estos no hay GEM; el port los usa tal cual y no los puede modificar ni
depurar a nivel de fuente.

| Binario | Qué hace |
|---|---|
| `gemport/gem/GEM.PRG` (71 KB) | **El AES**: gestor de ventanas, menús, eventos (`evnt_*`), formularios, alertas, objetos (`objc_*`), recursos (`rsrc_*`), el desktop como ventana 0. Llama al VDI para dibujar. |
| `gemport/gem/DESKTOP.APP` (61 KB) | **El Desktop de GEM**: ventanas de unidad y carpetas, iconos, copiar/borrar/formatear, lanzar programas, `DESKTOP.INF`. Su recurso es `DESKTOP.RSC`. |
| `gemport/gem/COMMAND.PRG` (23 KB) | **Intérprete de comandos** de GEMDOS (estilo MS-DOS): `dir`, `copy`, ejecutar programas, `.BAT`. Es desde donde se compila en el disco de desarrollo. |
| `gemport/kernel/FS.O` (43 KB) | GEMDOS: sistema de ficheros FAT (Fopen, Fread, Fsfirst, directorios...). |
| `gemport/kernel/MEM.O` (11 KB) | GEMDOS: gestión de memoria (`Malloc`, `Mshrink`, TPA). |
| `gemport/kernel/CON.O` (8 KB) | GEMDOS: consola y entrada/salida de caracteres (`Cconin`, `Cconws`...). |
| `gemport/kernel/SUP.O` (11 KB) | GEMDOS: supervisor, trampa `#1`, carga y ejecución de programas (`Pexec`, `Pterm`), relocación. |
| `gemport/kernel/RWA.O` (2 KB) | GEMDOS: acceso de bajo nivel a bloques/dispositivos (lee/escribe sectores a través del BIOS). |
| `gemport/kernel/TIME.O` (1 KB) | GEMDOS: fecha y hora (`Tgetdate`, `Tsettime`...). |
| `gemport/kernel/LMUL.O` (0,4 KB) | Multiplicación de 32 bits (rutina auxiliar del núcleo). |

(El kit trae además `OEM/1/GEMVDI.PRG` — el GDOS, que carga fuentes y
controladores —, `META.SYS` — controlador de metarchivo — y `GEMDOSFI/HI.SYS`
— el núcleo ya enlazado para el Lisa —; no los usamos, no tenemos su fuente.)

Interés para el port: con el fuente de `FS.O`/`MEM.O`/`SUP.O` se podría
arreglar sin ingeniería inversa los límites de memoria (GEM no cabe en 384K)
y la gestión de discos; con el del AES, añadir accesorios de escritorio
(`DESK*.ACC`) o cambiar el aspecto.

## 2. Compilador, ensamblador y enlazador (disco de desarrollo)

Las herramientas de C de DRI para 68000, que se ejecutan *dentro* de GEM en
el QL (`COMMAND.PRG`).

| Binario | Qué hace |
|---|---|
| `CP68.PRG` | Preprocesador de C (`#include`, `#define`). |
| `C068.PRG` | Primera pasada del compilador de C: análisis y árbol intermedio. |
| `C168.PRG` | Segunda pasada: genera ensamblador 68000 (`.s`). |
| `AS68.PRG` (+ `AS68INIT`, `AS68SYMB.DAT`) | Ensamblador 68000. `AS68INIT` y `AS68SYMB.DAT` son sus datos de arranque (tabla de símbolos/instrucciones). |
| `LO68.PRG` | Enlazador a ficheros `.REL` (usado con `-r`). |
| `LINK68.PRG` | Enlazador completo (`CLINK.BAT` lo usa). |
| `RELMOD.PRG` | Convierte la salida de `lo68` (`.REL`) en un `.PRG`/`.APP` ejecutable por GEMDOS. |
| `AR68.PRG` | Gestor de bibliotecas (`.A`). |
| `NM68.PRG` | Muestra la tabla de símbolos de un fichero objeto o ejecutable. |
| `SID.PRG` | Depurador simbólico (desensamblar, puntos de parada, paso a paso). |
| `DUMP.PRG` | Vuelca un fichero en hexadecimal/ASCII. |
| `RELOC.PRG`, `SENDC68.PRG` | Utilidades para relocalizar y enviar un programa a una máquina destino (el kit las deja a «los manuales DRI»; la descripción exacta es suposición). |
| `FIND.PRG`, `TREE.PRG` | Utilidades de ficheros: buscar texto/ficheros y listar el árbol de directorios (`TREE.PRG` pesa 640 bytes; igual: sin confirmar). |
| `SIZE68.PRG` (`gemport/apps`) | Muestra el tamaño de los segmentos (código, datos, BSS) de un programa 68000. |

Cualquiera de estas necesita un sustituto libre o su fuente si se quiere
compilar desde un sistema moderno (hoy las herramientas de `tools/` en
Python, `c68asm.py` y `drilink.py`, imitan solo lo imprescindible).

## 3. Bibliotecas y objetos de enlace

| Binario | Qué hace | ¿Fuente? |
|---|---|---|
| `CLIB` (84 KB) | Biblioteca estándar de C de DRI (`printf`, `strlen`, `malloc`, E/S de ficheros sobre GEMDOS...). | **No.** |
| `LIBF.A`, `LIBE.A` | Aritmética de coma flotante (`LIBF`: con `printf` de reales; `LIBE`: la otra variante). | **No.** |
| `S.O` | Arranque de programas de consola (`crt0`). | No (hay `CRYSLIB.S`/`APSTART.S` para GEM, no este). |
| `TCRTL.O`, `LARGE.O`, `OPTIMIZE.O` | Rutinas auxiliares del compilador: multiplicación/división, modelo de memoria grande, optimizaciones. | **No.** |
| `AESBIND.A`, `VDIBIND.A`, `APSTART.O`, `GEMDOSIF.O` | Los enlaces C ↔ AES/VDI/GEMDOS que usan los programas GEM. | Sí en el kit (`CRYSIF.C`, `GSXBIND.C`, `APSTART.S`, `GEMDOSIF.C`): bastaría recompilarlos; sin hacer. |

## 4. Aplicaciones del kit

| Binario | Qué hace | ¿Fuente? |
|---|---|---|
| `gemport/apps/RCS.PRG` + `RCS.RSC` (77 KB + 22 KB) | **Resource Construction Set**: editor visual de recursos GEM (menús, diálogos, iconos, árboles de objetos) que genera los `.RSC`. | **No** (el kit solo trae `RSCREATE.C`, un generador de ejemplo). |
| `gemport/apps/DATE.PRG`, `TIME.PRG` (640 B c/u) | Poner la fecha y la hora desde la línea de órdenes. | **No** (programas mínimos; reescribirlos sería trivial). |
| `gemport/gem/DOODLE.APP` | Programa de dibujo de ejemplo. | **Sí** (`DOODLE.C`). |
| `gemport/gem/HELLO.APP` | «Hello world» GEM. | **Sí** (`HELLO.C`). |
| `OEM/1/FORMAT.PRG`, `I68.PRG`, `DOSCLONE.PRG` | Formateo de disco, inicialización y copia de disco del kit; no usados. | **No.** |

## 5. Extras (no están en el repositorio)

`kit/extra/`. Ya no se construye ningún disco con ellos (`gem_extra.img` se
retiró en la fase 8). No redistribuibles sin comprobarlo (ver «Licencias» en el
`README`) y nunca probados en este sistema.

| Binario | Qué hace | ¿Fuente? |
|---|---|---|
| `KERMIT.PRG` | Transferencia de ficheros por línea serie con el protocolo Kermit (Columbia University). | **Sí en el kit** (`ISV/2/KERMIT.C`, `KIO*.C`), pero con restricciones de licencia. |
| `MINCE.PRG` + `MNCE.SWP` | Editor de texto tipo Emacs de Mark of the Unicorn (`MNCE.SWP` es su fichero de intercambio). | **No** y es propietario. |
| `MCONFIG.PRG` | Configurador de MINCE (teclas y terminal). | **No.** |

## Prioridad si se pudiera conseguir fuente

1. **`GEM.PRG` (AES)** y **`DESKTOP.APP`**: son el sistema; todo lo demás
   depende de ellos.
2. **Núcleo GEMDOS** (`FS/MEM/SUP/CON/RWA/TIME.O`): memoria y discos propios
   del QL.
3. **`COMMAND.PRG`**: se puede reemplazar por un intérprete propio.
4. **`CLIB`/`LIBF.A`/`S.O`**: permitiría un entorno de C completo sin
   binarios de DRI.
5. El resto (compilador, ensamblador, RCS) solo hace falta si queremos
   desarrollar para GEM **desde el propio QL**; desde fuera ya basta con
   `c68asm.py`, `drilink.py` y los fuentes en `gemsrc/`.
