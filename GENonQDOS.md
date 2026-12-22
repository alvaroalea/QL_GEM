# GEM sobre QDOS (sin tarjeta QICT y sin GEMDOS): análisis y plan

Estado: **solo plan, nada implementado**. Versión 2 (2026-12-20), reescrita
tras revisar `~/src/QL_Mac` y `~/src/QL_MINIX` y tras las decisiones del
usuario. Sustituye al análisis anterior (que mantenía GEMDOS y proponía
entrar por `MT.TRAPV` en modo supervisor: ver la sección 2 para saber por qué
se descarta).

Etiquetas: **[repo]** = comprobado leyendo este repositorio; **[Minix]** /
**[QMac]** = comprobado en esos proyectos (están verificados en sQLux, Minix
también en JS y Minerva 1.98); **[verificar]** = hay que confirmarlo en la
Fase 0. Tallas: S = horas, M = días, L = semanas.

---------------------------------------------------------------------------

## 0. Decisiones tomadas (requisitos)

1. **GEMDOS desaparece (opción C2).** No hay núcleo DRI (`gemport/kernel/*.O`)
   ni BIOS por TRAP #13 ni XBIOS: queda una capa propia mínima de servicios
   del sistema ("QOS") escrita para QDOS.
2. **Nombres.** Unidades de 4 caracteres (`FLP1`, `WIN1`, `RAM8`, `MDV2`...)
   y `_` como único separador: unidad, directorios y extensión
   (`FLP1_JUEGOS_PONG_PRG`). Sin `A:`, sin `\`, sin `.`.
3. **Todo el disco por llamadas a QDOS** (trap #2/#3). Fuera `fd.s`, el
   WD1770 y las imágenes FAT/RAM disk de GEM (`ram1_` hace de disco RAM).
4. **Teclado y reloj por QDOS.** Acceso directo al hardware solo a la
   **pantalla** (`$20000`, modo 4) y al **ratón** (QIMI).
5. **Monotarea:** los programas se ejecutan **dentro del mismo trabajo** de
   GEM (un `Pexec` es una llamada anidada).
6. **Sin compatibilidad** con Atari ST ni con binarios de terceros. Si hace
   falta se desensamblan y se reconstruyen los binarios propios.
7. **Sin tarjeta QICT**: desaparece del todo (también del cargador, de
   `qlemu` y de los README), sin modo de reserva.
8. **ROM:** cualquiera del QL; mínimo **JS y Minerva**; a ser posible **sin
   TK2** (ni Toolkit II ni otras extensiones).
9. **Arranque como trabajo QDOS desde el principio:** `EXEC_W flp1_gem`
   (ejecuta y espera). Sin etapa intermedia con `CALL`.
10. **Pantalla:** no se guarda; al salir se pierde (se limpia y se restaura
    el modo).
11. **Memoria mínima: 640K** (128K internos + 512K de expansión).
12. **Ratón:** QIMSI primero, QIMI como segunda opción; el resto
    (Thor, mICE, Q68...) más adelante; ratón emulado con el teclado como
    último recurso.
13. **Unidades:** lista fija en un fichero `.INF`, sin sondeo.
14. **Teclado:** tabla reconfigurable en fichero, empezando por `en` y `es`.
15. **Nombres:** ancho máximo de QDOS (36 caracteres tras la unidad) desde la
    fase de rutas.
16. **Herramientas de desarrollo:** toolchain del anfitrión ahora;
    toolchain nativo más adelante.
17. **Código nuevo:** ensamblador (vasm); si hace falta C, el de xtc68 (`qcc`).
18. **Fuente:** libre y distribuida con el sistema: **misc-fixed 6x10**
    (X11, dominio público; ver sección 3.2).

---------------------------------------------------------------------------

## 1. Qué enseñan QL_MINIX y QL_Mac

> **Aviso (2026-12-20):** todo lo de las secciones 1 y 3 que viene de QL_MINIX o
> QL_Mac se tomaba como hipótesis. La sección 11 recoge lo que se ha
> comprobado de verdad en la fase 0 y corrige lo que no coincidía.

### QL_MINIX (un sistema operativo entero dentro de un trabajo de QDOS)
- **Los vectores no se tocan** [Minix]: "QL vectors are in ROM". Se arranca
  como trabajo normal (`EXEC flp1_qlboot`; el cargador reubica la imagen en
  el montón común y salta a ella).
- **Interrupciones:** el tic de 50 Hz sale de la lista de sondeo de QDOS
  (`MT.LPOLL`, `trap #1` d0=28, bloque `{siguiente, rutina}` que debe seguir
  en memoria) [Minix]; QL_Mac añade las interrupciones **externas** (`ql_xint_on`,
  ganchos `ql_hk_tick/ql_hk_ext` con pila propia) [QMac].
- **Entrada propia al "núcleo":** `MT.TRAPV` (`trap #1`, d0=7) da `TRAP #5..#15`
  por trabajo; el manejador corre en supervisor **sobre la pila de supervisor
  de QDOS** y termina con `rte` (verificado en Minerva 1.98 y JS) [Minix].
  Las excepciones (error de dirección, ilegal, división, CHK, TRAPV,
  privilegio, traza) también pasan por esa tabla; las de bus no se atrapan.
- **Restricción que lo condiciona todo** [Minix]: las trampas e interrupciones
  de QDOS calculan la base de las variables del sistema como
  `SP & $FFFF8000`; por eso **el código en modo supervisor no puede usar una
  pila privada** y el resto del sistema (las tareas de Minix) corre en
  **modo usuario**, con pila propia, dentro del trabajo.
- **E/S:** disco = fichero de QDOS (`IO.FSTRG/IO.SSTRG` + `FS.POSAB`);
  directorios = abrir la unidad y leer entradas de 64 bytes (`/dev/qdos`);
  reloj = `MT.RCLCK/MT.SCLCK`; serie por `ser1/ser2`.
- **Teclado:** `IO.FBYTE` sobre el canal de consola "solo entregaba la
  primera tecla" y `KEYROW` por IPC es lentísimo; Minix apunta `SV_KEYQ`
  (`$2804C` con base `$28000`) a una cola propia de 64 bytes que QDOS rellena
  [Minix]. (QL_Mac, en cambio, usa `IO.FBYTE` con éxito: ver abajo. Hay que
  decidir en la Fase 0.)
- **Trampas de compilación y de la 68008** [Minix]: accesos de palabra/long a
  direcciones impares matan el trabajo ("la máquina parece colgada"); gcc
  funde stores de bytes en un long desalineado (`-fno-store-merging`); no
  usar `move sr,dn` ni instrucciones privilegiadas en modo usuario.
- **Herramientas de prueba:** sQLux headless por MCP (`ql/tools/qtest.py`,
  `runminix.py`), con `flp1` = un directorio del anfitrión (`sqlux.ini`),
  y variantes `js.ini` para la ROM original.

### QL_Mac (un entorno gráfico de ventanas como programa de QDOS)
- **Una sola capa de plataforma** (`src/qmac/plat_ql.c`, ~500 líneas): pantalla
  directa en `$20000`; modo 4 con `MT.DMODE` guardando el modo original;
  canal de consola a pantalla completa (`SD.WDEF 512x256`, `SD.CLEAR`,
  cursor fuera) para que nadie más pinte; teclado con `IO.FBYTE` + modificadores
  con `KEYROW` (`MT.IPCOM`, fila 7: SHIFT/CTRL/ALT; solo se leen cuando hay
  tecla o botón porque cada lectura del IPC cuesta); reloj `MT.RCLCK/MT.SCLCK`;
  memoria `MT.FREE`; espera `MT.SUSJB`; salida limpia con `MT.FRJOB` sobre sí
  mismo; ratón a través de drivers (`src/drivers/m_qimi.c`, QIMSI, Thor, mICE)
  con ratón emulado por teclado como último recurso.
- **Lecciones que sirven tal cual:** sin `malloc` en la ruta rápida; Minerva
  cuelga los programas c68 sin TK2 si no se enlaza `qm_envsetup.o` (no nos
  afecta: GEM no usa el runtime de c68); QDOS usa `_` como separador de
  carpetas (`win1_a_b`) y sQLux no crea ficheros nuevos dentro de carpetas;
  los **directorios** se leen con `opendir/readdir` de la unidad y la detección
  de subdirectorios está **sin verificar en QL real**; varias llamadas
  (`MT.JINF`, `MT.SUSJB`, `MT.FREE`, `MT.DMODE`) siguen sin verificar en QL
  real; la lectura de la lista de unidades dentro de un RPC colgaba un QL real
  con `flp1_` (hacerla siempre en el trabajo que llama).

### Consecuencia para GEM
Hay dos formas de entrar en el sistema desde un programa sin vectores:
**(T)** `TRAP #5..` por `MT.TRAPV` (Minix) o **(J)** llamada normal `jsr`
a una tabla de entradas (QMac: `qm_table` + stubs generados). **Se elige J**
porque (T) obliga a ejecutar el AES/VDI en supervisor sobre la pila de QDOS
(unos cientos de bytes de margen [verificar]; el AES, el VDI con rellenos de
polígonos y los diálogos necesitan pilas profundas) y porque (J) solo
necesita QDOS de usuario: funciona en **cualquier ROM** (no depende de
`MT.TRAPV`, que Minix solo ha verificado en JS y Minerva 1.98).
`MT.TRAPV` se queda como mejora opcional para atrapar excepciones (fase 9).

---------------------------------------------------------------------------

## 2. Qué es hoy GEM en este repositorio (resumen técnico) [repo]

- `src/loader.s` toma la máquina: supervisor, `$40000` hacia arriba, paginar
  la tarjeta (`$3FE`), reubicar, stub en pantalla, salto a `gem_start`.
- `gemsrc/gembios.s` (819 líneas): `vec_init` (vectores 2..254), `gint2`
  (50 Hz + QIMI), `bios_trap13`, `xbios_trap14` (stub), disco (`fd.s`,
  WD1770), consola (`con.s`), teclado por IPC (`kbd.s`). Arranca con
  `_osinit` (GEMDOS, `RWA.O`) y `Pexec` de `C:\GEM.PRG`.
- GEMDOS = `gemport/kernel/{RWA,SUP,MEM,FS,CON,TIME,LMUL}.O` enlazados con
  `tools/drilink.py` (FAT12 de DRI, memoria, Pexec, relojes).
- VDI **propio** (`gemvdi*.s`, ~3 500 líneas): no depende de GEMDOS; solo
  usa la pantalla, tablas de fuentes y los vectores del ratón.
- Binarios DRI con fuente desensamblada y reensamblable byte a byte
  (`gemsrc/dri/{gem,desktop,command}.s`, `make dri-check`): GEM.PRG (AES,
  21 157 líneas), DESKTOP.APP (17 886), COMMAND.PRG (5 466).

Medidas hechas para este plan sobre esas fuentes [repo]:
- GEM.PRG y DESKTOP.APP llaman a GEMDOS por **una sola rutina `_gemdos`**
  (`gem.s:104`, `desktop.s` ~211: `trap #1`, número de función + argumentos
  en la pila) detrás de los envoltorios `_dos_*` de C. Usan **28 funciones**
  cada uno: Pexec, Mshrink, Malloc, Mfree, Fsfirst, Fsnext, Fsetdta, Fopen,
  Fcreate, Fclose, Fread, Fwrite, Fseek, Fdelete, Frename, Fattrib, Fdatime,
  Dgetdrv, Dsetdrv, Dgetpath, Dsetpath, Dcreate, Ddelete, Dfree, Cconout,
  Crawio, Cprnout, Pterm0 (+ Super y Pterm solo el AES, + `Setexc` de BIOS
  una vez). **No usan** XBIOS ni nada de Line-A.
- COMMAND.PRG usa Super ×6, Setexc ×4, Bconin/Bconout y Mshrink.
- El AES engancha el vector de TRAP #2 con `Setexc` (`gem.s:2736-2760`) y
  tiene su despachador cooperativo en ensamblador: `_dsptch`, `_cli/_sti/
  _hcli/_hsti` (`ori.w #$700,sr`, `gem.s:2538-2580`), `_gotopgm` (usa
  `usp` + `rte`, `gem.s:2583`), `_savesta/_back` y el manejador de TRAP #2
  (`L_2102`, `gem.s:2965`). Es **el único punto delicado** del AES.

---------------------------------------------------------------------------

## 3. Arquitectura objetivo

```
SuperBASIC ── EXEC/CALL ──> [ cargador QDOS ]  (trabajo "GEM")
                              │ reserva memoria (MT.ALCHP), reubica la imagen
                              ▼
   modo usuario, un solo trabajo, una pila por proceso AES
   ┌───────────────────────────────────────────────────────────────┐
   │ DESKTOP.APP / apps GEM    (programas PRG, reubicados al cargar) │
   │      │  jsr tabla de entradas (sin trap)                        │
   │ AES (GEM.PRG recompilado)  ── dispatcher en modo usuario        │
   │ VDI (gemvdi*.s, ya propio)                                      │
   │ QOS: ficheros, memoria, Pexec, hora, teclado, ratón, pantalla   │
   └──────────────┬───────────────────────────┬─────────────────────┘
        trap #1/#2/#3 de QDOS (modo usuario)   acceso directo
        ficheros, reloj, teclado, MT.*          $20000 y QIMI
```

### 3.1 Cómo entran los programas en el sistema (J)
- Una **tabla de entradas** en la imagen: `qos_call` (el antiguo
  `_gemdos`), `aes_call`, `vdi_call`. El cargador de programas deja su
  dirección en la *basepage* (campo reservado) y el arranque del programa la
  guarda; el envoltorio `_gemdos` de cada binario pasa de `trap #1` a
  `jsr` a esa dirección (un solo sitio por programa; `___BDOS`/`trap #2`
  igual, `gem.s:127`, `desktop.s:73` y `13975`).
- `aes_call`/`vdi_call` **cambian a la pila del sistema** (la pila de usuario
  de una app puede ser pequeña): guardar `sp` del llamante, `lea sys_stack,sp`,
  llamar, restaurar. Es lo que hacía implícitamente el cambio a supervisor.
- **Despachador del AES en modo usuario:** `_dsptch/_disp/_gotopgm/_savesta/
  _back` pasan de "guardar marco de excepción y `rte`" a **cambio de contexto
  de coroutine** (guardar d0-a6 y `sp` del proceso actual, cargar los del
  siguiente, `rts`). `usp`, `rte`, `ori/andi #,sr` y `stop` desaparecen. Es
  asm acotado (~100 líneas) pero exige leer el AES con cuidado (fase 5).
- **Secciones críticas** (`_cli/_sti/_hcli/_hsti`): como no hay interrupciones
  del AES que llamen código del AES, pasan a un **contador de bloqueo** que
  respeta la rutina que se ejecute entre medias (ver 3.3). Nada de tocar SR
  (además `move sr` es privilegiado en 68010+/68020: Super Gold Card).

### 3.2 Pantalla, ratón, teclado, reloj
| Servicio | Cómo | Origen |
|---|---|---|
| Pantalla | `MT.DMODE` a modo 4 guardando el original; canal `SD.WDEF 512x256` + `SD.CLEAR` + cursor fuera para que SuperBASIC no pinte; el VDI sigue escribiendo en `$20000`; **al salir no se guarda el contenido** (se pierde): `SD.CLEAR`, cursor de nuevo y se restaura el modo; **comprobado: no basta para repintar las ventanas de SuperBASIC** (quedan en negro; el `boot` debe ejecutar `MODE 8` o `CLS` tras el `EXEC_W`) | QMac `plat_init/plat_exit` |
| Ratón | **QIMSI primero** (PS/2: `$FEDD/$FEDE/$FEDF`, paquetes), **QIMI segundo** (`$1BF9C` botones, `$1BFBC` movimiento, `$1BFBE` ack); **sin autodetección** (decisión del usuario: el ratón no se puede detectar de forma fiable): el fichero `flp1_GEM_MOUSE` dice `QIMSI`, `QIMI` o `KEYS`, y sin fichero va el teclado; la QIMSI se **sondea** (paquetes PS/2 de 4 bytes, sin interrupción); la QIMI exige una rutina enlazada con `MT.LXINT` que acumule pasos y confirme con `$1BFBE`, **que debe quedar residente al salir** (sección 11, punto 9); los botones de la QIMI se leen por sondeo; el cursor se dibuja en primer plano (ver 3.3). Sin ratón (`KEYS`): Ctrl+cursores mueven el puntero 8 píxeles (con Mays, 2) y Ctrl+Return hace clic y Ctrl+D doble clic; la tecla Ctrl debe seguir pulsada cuando el sondeo toma la tecla (se lee con `KEYROW`). Otros ratones, más adelante | QMac `m_qimsi.c`, `m_qimi.c`, `qm_asm.s` |
| Teclado | `IO.FBYTE` en el canal de consola propio (comprobado; la cola `SV_KEYQ` de Minix no hace falta) + `KEYROW` fila 7 por `MT.IPCOM` para SHIFT/CTRL/ALT, solo si hay tecla/botón. **Tabla reconfigurable** (fichero, p. ej. `GEM_KEY`, se carga al arrancar; primero `en` y `es`) carácter QL → (código AES, ASCII): cursores, F1-F5, ESC, ENTER, TAB, DEL, borrar atrás, ñ y acentos. Sin eventos de "tecla soltada" | QMac `plat_poll` |
| Reloj / fecha | `MT.RCLCK` (segundos desde 1961 → fecha/hora DOS 1980 para `Fdatime`/cabeceras), `MT.SCLCK` | QMac, Minix `/dev/rtc` |
| Tic de 50 Hz | `MT.LPOLL` incrementa un contador; el AES lo consume | Minix |
| Espera inactiva | cuando el AES no tiene nada que hacer, `MT.SUSJB` 1 cuadro (y cae a espera activa si falla) | QMac `plat_sleep` |
| Fuente 6x10 | **misc-fixed 6x10** de X11 (`6x10.bdf` del paquete ucs-fonts de Markus Kuhn; cabecera del fichero: «Public domain terminal emulator font. Share and enjoy.», comprobada). Celda exacta de 6x10 como la de la ROM, con Latin-1; se convierte con `tools/mkfnt.py`/un script nuevo. Los glifos de los controles de ventana se siguen añadiendo aparte. `gem_boot.img` ya no contiene la ROM | nuevo |

### 3.3 El "bombeo" de eventos (sin AES en interrupciones)
Las rutinas de `MT.LPOLL` y de interrupción externa corren en supervisor
sobre la pila de QDOS: **solo pueden ser cortas** (incrementar, leer los
registros del QIMI, poner una bandera). Todo lo demás se hace en primer plano
en `qpump`, llamado desde las entradas `aes_call`/`vdi_call` y desde el bucle
de espera del AES:
1. tic: por cada tic nuevo, llamar al antiguo `tikcod` del AES (cuenta atrás
   de `evnt_timer`, `forkq`...) respetando el contador de bloqueo;
2. ratón: aplicar los pasos acumulados, mover/dibujar el cursor (el VDI ya
   tiene `vex_motv/butv`), emitir cambios de botón;
3. teclado: sacar teclas y emitirlas a la cola del AES.
Límite aceptado en la primera versión: si un programa dibuja sin llamar al
AES/VDI durante mucho tiempo, el cursor no se mueve (en ST se movía por
interrupción). Mejora posterior: dibujar el cursor desde el sondeo de 50 Hz con
un cerrojo `in_vdi`.

### 3.4 Memoria y programas (monotarea)
- Al arrancar se piden a QDOS (`MT.ALCHP` o el espacio de datos del trabajo,
  `MT.FREE` para dimensionar dejando un margen a SuperBASIC) la imagen del
  sistema y un único **montón de GEM** del que salen los programas y los
  `Malloc` de las aplicaciones. Se devuelve todo al salir.
- `Malloc/Mfree/Mshrink`: asignador propio (primer hueco libre, ~200 líneas),
  con la misma semántica que usan hoy AES y Desktop (Mshrink al arrancar
  para devolver la memoria sobrante, como `rtl.s` de libgem).
- `Pexec` (modos "cargar y ejecutar" y "cargar sin ejecutar", los que usan
  el AES/Desktop): leer el `.PRG` (cabecera `$601A`, segmentos, tabla de
  reubicación de DRI en el formato de long-words), reservar TPA, rellenar la
  basepage, reubicar y **llamarlo como subrutina** (con una pila de
  programa); `Pterm` = `longjmp` al `Pexec` que lo llamó, liberando su TPA.
  No hay `Ptermres` ni procesos concurrentes (el AES multiplexa las
  aplicaciones de escritorio con su despachador, como hoy).
- Arranque: cargador → inicializa QOS y VDI → ejecuta AES (ahora enlazado en
  la imagen o cargado como un PRG más) → el AES lanza el Desktop.
- Salida: Quit del Desktop → AES termina → se **desenlaza todo** (`MT.RPOLL`,
  `MT.RXINT`), se limpia la pantalla y se restaura el modo (el contenido
  se pierde), se libera la memoria y el trabajo termina con `MT.FRJOB` sobre
  sí mismo (BASIC sigue tras el `EXEC_W`). Regla de oro: **nada enlazado queda apuntando a
  memoria liberada**.

### 3.5 Cómo se lanza
- **`EXEC_W flp1_gem`** desde el fichero `boot` (o a mano): GEM es un
  **trabajo QDOS** desde el primer día, ejecutable tipo 1 con cabecera y
  espacio de datos (lo escribe `tools/mkqldisk.py`; para sQLux, un directorio
  del anfitrión). `EXEC_W` hace que BASIC espere a que termine. Se prefiere a
  `CALL`: el trabajo tiene sus propios canales, QDOS libera la memoria del
  trabajo si algo falla y se sale con `MT.FRJOB` sobre sí mismo (como QMac y
  Minix). **Opciones: por fichero de configuración, no por la línea de
  órdenes**: el argumento `;"..."` de `EXEC_W` llega a Minerva pero **no a JS**
  (comprobado, sección 11). `EXEC_W` existe y espera en JS y Minerva sin TK2.
- El **montón de GEM** sale del espacio de datos del trabajo (dimensionado con
  la cabecera) o de `MT.ALCHP`; en ambos casos se devuelve al salir.
- Ya no hay arranque en un trabajo de BASIC ni `RESPR`.

---------------------------------------------------------------------------

## 4. Modelo de nombres (decisión de diseño que hay que fijar ya)

Formato canónico en todo GEM: `UUUU_[DIR_]*NOMBRE[_EXT]`, hasta 41 caracteres
(límite de QDOS: 4 de unidad + `_` + 36).

- **Unidad:** 4 caracteres + `_` (`FLP1_`, `WIN2_`, `RAM1_`, `MDV1_`, `DEV1_`).
  La lista de unidades visibles sale de `DESKTOP.INF` (`#M`); no se sondea a
  ciegas (`MDV` giraría el motor y el listado en un hilo ajeno colgó un QL
  real [QMac]). Unidad actual y directorio actual los guarda QOS.
- **Directorios:** componentes terminados en `_` que existan **como entrada de
  tipo directorio** (tipo 255 en la entrada de 64 bytes, comprobado en sQLux;
  abrir como directorio un nombre que no existe NO falla: lista la raíz) en la unidad (unidades con subdirectorios nivel 2, p. ej.
  WIN/QXL.WIN o SMSQ; en FLP/MDV planos no hay) [verificar el tipo en JS y
  Minerva sin TK2].
- **Extensión:** lo que sigue al **último `_`** del último componente (para
  mostrar y ordenar). Sin ese `_`, no hay extensión. `MI_JUEGO_PRG` →
  nombre `MI_JUEGO`, extensión `PRG`.
- **Comodines** (Fsfirst, selector de ficheros): `*` y `?` sobre el nombre
  relativo al directorio, `_` es un carácter más: `FLP1_*_PRG`, `FLP1_*`.
- **Mayúsculas/minúsculas:** QDOS no distingue; se conserva el caso del medio
  y las comparaciones son sin caso.
- **Atributos, etiqueta de volumen:** no existen (siempre "normal"); `Dfree`
  con `FS.MDINF` (comprobado, también con el controlador real de la Trump Card); `Frename` con `FS.RENAME` (existe en JS y Minerva; **el nuevo nombre va SIN el
  dispositivo**, con él no hace nada y devuelve 0); `Dcreate` solo en
  unidades con subdirectorios (si no, error).
- **Cuidado con QDOS:** `_` es también la separación del dispositivo; un nombre
  de directorio sin `_` final no es un directorio.

**Etapas:** (a) primero, el AES/Desktop siguen con su cadena `X:\DIR\FILE.EXT`
internamente y **QOS traduce** `A:`..`P:` ↔ unidades configuradas (permite
poner en marcha el disco sin tocar las rutinas de rutas de 40 000 líneas);
(b) después, **reescribir en el AES y el Desktop** el tratamiento de rutas,
etiquetas de unidad, iconos de unidad, títulos de ventana, campos de nombre
(hoy 8+3+punto) para el modelo de esta sección, ensanchando los campos a 36
caracteres. Es el cambio con más riesgo de todo el proyecto y está acotado por
la auditoría de la fase 6.

---------------------------------------------------------------------------

## 5. Servicios de QOS (el sustituto de GEMDOS)

Interfaz: la misma convención de pila que ya usan los envoltorios `_dos_*`
(función + argumentos en la pila, resultado en `d0`, negativo = error). No
hay que mantener los números de GEMDOS: se puede renumerar. Son las **28
funciones** de la sección 2; lista y equivalente en QDOS:

| Función | QDOS |
|---|---|
| Fopen / Fcreate / Fclose | `IO.OPEN` (viejo / nuevo / sobrescribir) / `IO.CLOSE` |
| Fread / Fwrite | `IO.FSTRG` / `IO.SSTRG` (reintento con tiempo `-1`) |
| Fseek | `FS.POSAB`; tamaño con `FS.HEADR` |
| Fdelete | `IO.DELET` |
| Frename | `FS.RENAME` (o copia + `IO.DELET`) |
| Fsetdta / Fsfirst / Fsnext | abrir la unidad/directorio como directorio (`IO.OPEN` modo 4) y leer entradas de 64 bytes con `IO.FSTRG`; filtro de comodines y de directorio actual **en QOS**; la DTA mantiene un descriptor del directorio abierto y la posición |
| Fdatime | fecha de actualización de la cabecera, 1961 → DOS |
| Fattrib | siempre 0 / éxito |
| Dgetdrv / Dsetdrv / Dgetpath / Dsetpath | tabla de unidades + directorio actual en QOS |
| Dcreate / Ddelete | `MAKE_DIR`-equivalente de la unidad si lo ofrece [verificar] / `IO.DELET` |
| Dfree | `FS.MDINF` (sectores libres y buenos) |
| Malloc / Mfree / Mshrink | asignador propio |
| Pexec / Pterm0 / Pterm | cargador `.PRG` + `longjmp` |
| Cconout / Crawio / Cprnout | desaparecen (los usa la consola de texto/depuración); si hace falta, un volcado a un canal QDOS |
| Super | sin sentido en modo usuario: devolver éxito |
| Setexc (BIOS) | desaparece; el AES ya no engancha TRAP #2 |

Todas las llamadas a QDOS son las ya empleadas por Minix y QMac (`ql_trap1/2/3`
de `qm_asm.s`), salvo `FS.MDINF`, `FS.RENAME` y la creación de directorios.
Cuidado con `ERR.NC` (no completado) en entrada/salida con tiempo 0: usar
tiempo `-1`. Cada Fopen reserva un canal QDOS y hay que cerrarlos todos al
terminar (`Pterm` cierra los del programa).

COMMAND.PRG (shell de texto de GEMDOS) **desaparece**: depende de Super,
Setexc y Bconin/Bconout. El "shell de órdenes" es SuperBASIC al salir de GEM.
Las herramientas de desarrollo de DRI (`gem_dev*.img`: cp68, c068, as68,
lo68...) hacen `trap #1` en su propio código (sin fuentes desensambladas): se
**retiran de la primera versión**; el desarrollo de aplicaciones pasa al
toolchain del anfitrión (vasm, xtc68/`qcc` como ya hace `tools/mkgame.py`,
o gcc 16 m68k). Un toolchain **nativo** (compilar a bordo sobre QOS) queda
para más adelante, una vez estable QOS. Los juegos de `gemsrc/qmgem` solo necesitan cambiar los
arranque de `rtl.s`.

---------------------------------------------------------------------------

## 6. Cambios en los binarios DRI (auditoría previa)

Hacer **antes** de tocar nada, con `grep` sobre `gemsrc/dri/*.s` y anotar los
resultados aquí:

1. `trap #1`, `trap #2`, `trap #13`, `trap #14` (sitios exactos; ya vistos:
   `_gemdos`, `___BDOS`, los de `Setexc` y los de COMMAND).
2. Instrucciones **privilegiadas o dependientes del modelo de CPU:**
   `move ...,sr`, `ori/andi/eori #,sr`, `move sr,<ea>` (privilegiada en
   68010+), `move usp`, `rte`, `stop`, `reset`, `rtr`, y la rama
   `is68010`/`MC68010` (cabeceras de marco 68010: `gem.s:2587-2593`).
3. Accesos a **direcciones absolutas bajas** (`$0.l`..`$FFF.l`) y a
   **hardware**: variables del sistema de Atari (`$4xx`), vectores
   (`$88.l`), `$0.l` leído por `_gotopgm`.
4. **Rutas y unidades:** todo lo que construye o analiza `X:\ruta\NOMBRE.EXT`
   (selector de ficheros `fs_*`, `shel_find/shel_envrn`, `sh_path`, ventanas
   y "Abrir" del Desktop, `DESKTOP.INF` `#M/#F/#T`, iconos de unidad, etiquetas
   de disco), anchos de campos de nombre (DTA de 14 bytes, FNODE de 13).
5. Operaciones de enteros largos que `LMUL.O` aporta al kernel (`lmul`): si
   AES/Desktop las usan, llevarlas a la imagen.
6. Qué apps de GEMPORT quedan útiles: DESKTOP.APP, `RCS.PRG` (con los mismos
   cambios de rutas), `DATE/TIME/SIZE68`; DOODLE/HELLO como ejemplo.

Para los cambios grandes (rutas/unidades) la **alternativa a parchear el
desensamblado** es recompilar esas partes del Desktop/AES desde las fuentes C
del GEM/3 8086 (`make dri` las baja a `kit/gem3src`): están completas pero
difieren del binario 68000, así que solo conviene si el parche en ensamblador
resulta inabordable. Recomendación: **parchear el desensamblado** (reproducible
con `make dri-check` ampliado: cada parche se aplica con un script y se
verifica el resto byte a byte).

---------------------------------------------------------------------------

## 7. Plan por fases

Cada fase termina con una prueba automática en sQLux (sección 8) y un
commit. La tarjeta QICT se **elimina del código al principio** (fase 1) en
lugar de al final, para que nada vuelva a depender de ella.

**Fase 0 — Verificaciones en JS y Minerva sin TK2 (S). HECHA el 2026-12-20: resultados en la sección 11 y programas en `phase0/`.** Con sQLux y `qtest.py`
de Minix. Un programa de prueba por punto; anotar los resultados en este
fichero:
1. Teclado: `IO.FBYTE` en un canal propio de consola vs cola `SV_KEYQ` vs
   `KEYROW`: ¿entrega todas las teclas? ¿latencia? (Minix y QMac discrepan.)
2. `MT.LPOLL`, `MT.LXINT` (interrupción externa), `MT.RPOLL/RXINT`:
   enlazar, correr, desenlazar y volver a BASIC sin colgar, 100 veces.
3. `MT.DMODE`, `SD.WDEF` a pantalla completa y restauración del modo; ¿queda
   SuperBASIC usable (canales y ventanas) al volver sin guardar la pantalla?
   Y `EXEC_W`: ¿existe en JS y Minerva sin TK2?
4. Listado de unidad como directorio (`IO.OPEN` modo 4 + `IO.FSTRG`) en
   `flp1_`, `win1_`, `ram1_` con y sin subdirectorios; tipo "directorio" de
   las entradas; fecha; longitud máxima de nombres.
5. `FS.MDINF`, `FS.RENAME`, creación de directorio: ¿existen en JS?
6. `MT.ALCHP/RECHP`, `MT.FREE`: tamaño máximo reservable en 128K+Trump
   (768K), 640K y 4MB; presupuesto de memoria real.
7. (Fuente: ya decidida, libre; nada que verificar.) Comprobar que el
   `6x10.bdf` convertido deja 85x25 caracteres y que cubre Latin-1.
   algún manejador) y qué ocurre si un trabajo de usuario toca una dirección
   impar o ejecuta una instrucción privilegiada (¿lo mata QDOS?).

**Fase 1 — Fuera la tarjeta (S). HECHA el 2026-12-20** (ver nota al final de la fase). Borrar del cargador la detección y
paginación de la tarjeta (`OSCARD_TOGGLE`, `vec_is_ram`, `vsave`), del BIOS
`vec_init`, de `emu/qlemu.c` (la emulación de la tarjeta) y de los README;
cambia el título del proyecto. Criterio: el repo ya no contiene `QICT`/`$3FE`
excepto en el historial.

*Resultado de la fase 1:* quitado de `src/loader.s` (paso de paginación,
`vec_is_ram`, `vsave`), `src/hw.inc`, `gemsrc/gembios.s` (`vec_init` y el caso
del vector 255), `emu/qlemu.c` (tarjeta y órdenes `nocard/latch/card/expectcard`),
`tools/gembuild.py`, `test/sqlux_gem.ini` y los README. Sigue compilando
(`make`), pero **el sistema GEMDOS antiguo ya no arranca** (sin vectores
escribibles) y `test/run_tests.sh` falla en todo salvo `gem04_nomem`: es
esperado hasta la fase 5. `GENonQDOS.md` y `docs/correcciones/` conservan las
menciones históricas a QICT, y `phase0/` también.

**Fase 2 — Esqueleto de trabajo QDOS (M). HECHA el 2026-12-20** (ver nota al final). Nuevo `src/qboot.s` (cabecera de
ejecutable QDOS + cargador): `EXEC_W`, memoria del trabajo/`MT.ALCHP`, imagen
reubicada con `tools/reloc.py` (ya existe), modo usuario, sin parar el
hardware, sin stub en pantalla. Salida limpia a BASIC con `MT.FRJOB`. Criterio: arranca, pinta una trama en
pantalla, espera una tecla (por QDOS) y vuelve a BASIC; 100 ciclos sin fugas
de memoria (`MT.FREE` igual antes y después).

*Resultado de la fase 2:* `src/qboot.s` (ejecutable QDOS en vasm, sin vectores ni
traps propios, todo en modo usuario), `src/qdos.inc` (llamadas; los nombres usan
`_` porque vasm no admite `.` en ellos), `src/qtest.s` (imagen de prueba que
pinta una trama, con una tabla de punteros que obliga a reubicar) y
`tools/qbuild.py` (la imagen a tres direcciones -> `reloc.py`, y `build/q/`).
`test/phase2.py` pasa en **JS y Minerva 1.98**: 100 `EXEC_W` seguidos dejan un
único valor de `MT.FREE` y una tecla del anfitrión devuelve a BASIC. Límites:
la imagen es de prueba (aún no es GEM); la prueba de fugas no se ha validado
provocando una fuga adrede; el `MODE 8: CLS` lo hace el `boot` de BASIC;
sin probar en hardware real.

**Fase 3 — Plataforma: pantalla, tic, ratón, teclado, reloj (M). HECHA el 2026-12-20** (ver nota al final). `qpump`
y los ganchos de la sección 3.3, tabla de teclas reconfigurable (`en`, `es`),
detección QIMSI → QIMI → teclado, `MT.DMODE`, limpieza de pantalla al salir. Prueba: el VDI actual dibuja un escritorio sintético
desde un programa de prueba; el cursor sigue al ratón QIMI (`mouse_move` de
sQLux), clic y tecla llegan, el reloj avanza.

*Resultado de la fase 3:* `src/qplat.s` (capa de plataforma: tic con `MT.LPOLL`,
ratón QIMSI sondeado / QIMI con rutina residente, teclado `IO.FBYTE` + `KEYROW`
con tabla `GEM_KEY`, reloj `MT.RCLCK` -> fecha DOS, `qpump`, `q_idle`),
`src/qsys3.s` (imagen: plataforma + el VDI actual + programa de prueba
`src/q3test.s`), `tools/mkkeys.py` (tablas `en` y `es`, `GEM_KEY_EN/ES`) y
`tools/qbuild.py` (construye todo en `build/q/`). `test/phase3.py` pasa en **JS
y Minerva 1.98** (sQLux): el VDI dibuja el escritorio sintético; con QIMI y con
QIMSI el cursor llega a +40,+20, el clic se cuenta, las teclas llegan por la
tabla (la tabla de `GEM_KEY` se lee: 'a' -> 'X' en la prueba), la fecha coincide
con la del anfitrión, el tic va a ~50 Hz, y tras salir con la QIMI SuperBASIC
sigue vivo con el ratón en movimiento (la rutina queda residente).

Cambios en el código del VDI (`gemsrc/`): se quitaron las secciones críticas
con `sr` (privilegiadas) de `gemvdi_mouse.s`; los `stop` de `v_locator/choice/
string` llaman a `q_idle`; `vq_key_s` usa `KEYROW`; las llamadas a GEMDOS de
`gemvdi_font.s` (`gd_open/read/close`) son ahora un fallo fijo hasta la fase 4;
las escapes de consola de texto de `v_escape` ya no hacen nada (la consola del
BIOS antiguo no existe).

Lo aprendido (ver `docs/correcciones/hallazgos-nuevos.md`):
- **La RAM interna de 128K es lenta** (comparte el bus con la pantalla): el
  VDI dibujaba ~20 veces más despacio que desde la RAM de expansión. `qboot`
  pide bloques con `MT.ALCHP` hasta que uno cae por encima de `$40000` y
  devuelve los de abajo.
- **Los traps de QDOS estropean más registros de los que se creía** (`d0-d3`,
  `a0-a3`): el estado debe vivir en `d4-d7/a4-a6` o en memoria.
- **Un nombre de fichero en dirección impar hace que `IO.OPEN` se quede
  colgado** (sQLux): hay que alinear siempre las cadenas de nombre. (Matiza lo
  de la fase 0: la lectura de palabra impar *no* da error, pero esto sí cuelga.)
- **Detección del ratón sin tocar `$1BFBE`**: sQLux devuelve `$FEDF` con el bit
  4 puesto con una QIMSI y `$1BF9C = $FF` con una QIMI (todo 0 sin ratón). Esa
  heurística viene del emulador; **en un QL real no está verificada**. *(Fase 8: se retiró la autodetección; ver `flp1_GEM_MOUSE`.)*

Límites: sin hardware real; no se ha comprobado que un segundo arranque con la
QIMI reutilice la rutina residente en vez de enlazar otra; el último recurso
(cursores del teclado) no está hecho (fase 8); la fuente sigue siendo la de la
ROM (la 6x10 libre se convierte más adelante); los eventos solo llegan a una
cola y a las variables del VDI: el AES aún no los consume (fase 5).

**Fase 4 — QOS memoria y ficheros (L). HECHA el 2026-12-20** (ver nota al final). Asignador, Fopen..Fsnext por QDOS,
nombres (sección 4, etapa a: traducción de unidades), `Dfree`, fechas.
Pruebas de unidad en ensamblador del anfitrión contra directorios de sQLux:
crear, escribir, leer, listar con comodines, renombrar, borrar, seek.

*Resultado de la fase 4:* `src/qos.s` (+ `src/qos.inc`, `src/qutil.s` con la
conversión de fechas compartida con la plataforma), probado por `src/q4test.s`
y `test/phase4.py`: **87 comprobaciones PASS en JS y en Minerva 1.98**, y el
trabajo vuelve a BASIC.
- Convención: la de GEMDOS (`move.w #fn,-(sp)`, argumentos en la pila, `jsr
  qos_call`, resultado en `d0`, negativo = error GEMDOS; se conservan `d3-d7/a3-a6`).
  Funciones: `Dsetdrv $0E`, `Dgetdrv $19`, `Fsetdta $1A`, `Super $20`,
  `Dfree $36`, `Dcreate/Ddelete $39/$3A` (`Dcreate`: `IO.OPEN` nuevo + `FS.HEADS`
  con el tipo 255 en la cabecera; `Ddelete`: `IO.DELET`), `Dsetpath $3B`, `Fcreate $3C`, `Fopen $3D`, `Fclose $3E`,
  `Fread $3F`, `Fwrite $40`, `Fdelete $41`, `Fseek $42`, `Fattrib $43` (solo
  comprueba que existe), `Dgetpath $47`, `Malloc/Mfree/Mshrink $48-$4A`,
  `Fsfirst/Fsnext $4E/$4F`, `Frename $56`, `Fdatime $57` (leer; escribir se ignora).
  `Pexec/Pterm` devuelven -32 hasta la fase 5.
- Memoria: el montón de QOS **no usa `MT.ALCHP`**, sino el final del espacio de
  datos del propio trabajo: `qboot` reserva `HEAP_LEN` bytes más (`HEAP_K`, 256K
  por defecto, en `tools/qbuild.py`) y se los pasa a la imagen en `a1/d1`.
  Es memoria de expansión (rápida) y no hay que devolverla. Primer hueco,
  cabeceras de 8 bytes, unión de vecinos, `Malloc(-1)` = mayor bloque, `Mfree`
  de algo inválido o doble = -40.
- Nombres (etapa a): `X:\DIR\NOMBRE.EXT` -> `UUUU_DIR_NOMBRE_EXT`, `.`/`..`
  resueltos, ruta relativa = unidad y directorio actuales (se guardan por
  unidad). La tabla de unidades `A..P` viene por defecto (A=FLP1, B=FLP2,
  C=RAM1, D=WIN1) o de la variable de SuperBASIC `D$` (`D$="A=FLP1,G=RAM1"`;
  `qboot` la lee de las variables de BASIC, no hay ningún fichero: **`EXEC prog;"texto"`
  no entrega el texto en la pila en sQLux**, y en otros proyectos ya se decía que
  cuelga sin TK2). Si `D$` no existe quedan los valores por defecto.
  `Dsetpath` comprueba que el directorio existe (entrada de tipo 255 en el
  listado de su padre).
- Búsquedas: `Fsfirst/Fsnext` leen el directorio con `IO.OPEN` modo 4 y filtran
  por el prefijo del directorio (sQLux lista `games_pong_prg`); `*`, `?`, `*.*`;
  nombre y extensión se parten por el **último** `_`; los directorios solo con
  el atributo $10; los nombres que no caben en 8+3 no se ven (límite de la
  etapa a). Tamaño = longitud de la entrada - 64 (la entrada del directorio
  incluye la cabecera); fecha de la entrada (+52).
- Ficheros: leer y escribir en bloques de 16K; `Fopen` de solo lectura abre
  compartido (modo 1) y para escribir exclusivo (modo 0); `Fcreate` = borrar +
  `IO.OPEN` nuevo (pisa); `Fseek` con `FS.POSAB`/`FS.POSRE`/`FS.HEADR`;
  `Frename` con `FS.RENAME` y el nombre nuevo sin unidad. 16 ficheros abiertos
  a la vez (el 17º da -35).

Lo aprendido (ver `docs/correcciones/hallazgos-nuevos.md`):
- **`MT.ALCHP` de más de ~64K se queda colgado en JS (sQLux)** con el hueco bajo
  de la RAM interna casi agotado: el montón sale del espacio de datos del trabajo.
- **Modos de `IO.OPEN`:** 0 = viejo exclusivo, 1 = viejo compartido (solo lectura
  para `FS.RENAME`: da -20), 2 = nuevo, 4 = directorio. `FS.RENAME` exige el 0.
- **`FS.HEADR` devuelve la longitud *de datos*** (sin los 64 bytes), mientras que
  en el listado del directorio la longitud los incluye.
- **`IO.SSTRG`/`IO.FSTRG`** necesitan `d1 = 0` a la entrada y devuelven en `d1.w`.
- **Muchas escrituras diminutas seguidas a un fichero** (una por línea del log)
  dejaban el trabajo colgado de forma intermitente (cambiaba con el tamaño del
  código); con una sola escritura al final no ha vuelto a pasar. En el
  emulador; sin verificar si es de sQLux o de QDOS.
- **El nombre de un directorio distingue mayúsculas en el anfitrión de sQLux**
  (`FLP1_GAMES_` lista la raíz si el directorio es `games`): en discos QDOS reales
  no es así; las pruebas usan minúsculas para el directorio.
- **`bss_end` debe exportarse** (`IMG_END equ bss_end`): sin eso el bloque de
  la imagen salía corto y las variables pisaban el montón de QDOS (cuelgues
  que cambiaban con cualquier retoque del código). `tools/qbuild.py` ya lo exige.

Límites: sin hardware real; nombres que no caben en 8+3 invisibles hasta la
fase 6; no se crean directorios; `Fattrib`/`Fdatime` de escritura sin efecto;
`Dfree` supone sectores de 512 y 1 sector por cluster.

**Fase 5 — AES y VDI en modo usuario (L). HECHA el 2026-12-21** (ver nota al final de la fase). Retirar `RWA/SUP/MEM/FS/CON/TIME`
del enlace (`tools/gembuild.py`); parchear en `gem.s`: `_gemdos`/`___BDOS`
→ `jsr` a la tabla, `Setexc`, `_cli/_sti/_hcli/_hsti`, despachador y
`_gotopgm` como coroutines, cambio de pila en las entradas. Mismo trabajo en
`desktop.s` (y el arranque de apps). `Pexec`/`Pterm` y el cargador `.PRG`.
Criterio: arranca GEM.PRG, el AES inicia y muestra el Desktop con el fondo,
sin rutas nuevas todavía (`C:`..).

*Nota de la fase 5 (HECHA el 2026-12-21).* `test/phase5.py` arranca `qgem5` con
EXEC_W: GEM.PRG (el AES) y DESKTOP.APP, parcheados en tiempo de build, pintan el
Desktop (fondo, menú, iconos FLP1/FLP2/RAM DISK/papelera) y responden al ratón
(el menú Desk se despliega, un doble clic selecciona un icono). PASS en JS y
Minerva 1.98. Regresión: fase 3 (17 PASS) y fase 4 (101 PASS, o 103 con
`Q4PARAM=1` en el build) sin fallos en ambas ROM. Cómo está hecho:
- `tools/qpatch.py` parchea `gem.s`/`desktop.s` sin tocar los originales
  (`make dri-check` sigue vigente): `trap #1` y `trap #2` pasan a `jsr` a través
  de la tabla del sistema en `basepage+$30` (`qsys_tab`, `src/qglue.s`);
  `_cli/_sti` manejan una palabra `_lock`; el despachador, `_savesta`,
  `_switcht`, `_psetup` y `_gotopgm` son corrutinas (`rte` → `rts`); se quitan
  el test de 68010, `Super` y `Setexc`.
- `src/qpexec.s`: `Pexec` modos 0 y 3, `Pterm`, cargador `.PRG` con reubicación
  DRI, TPA = mayor bloque libre, dueño de cada bloque = su basepage.
- VDI y AES comparten el trabajo QDOS; `sys_trap2` ($73) cambia a una pila propia
  de 8K y bombea la plataforma (`qpump`), salvo dentro de una sección crítica
  del AES o con reentrada.
- Excepciones del propio trabajo: `MT.TRAPV` con ranuras 0-6 (`q5_exh`), el
  trabajo queda aparcado en `q5_dead` y deja el marco en `q5_exf` (adelanto de
  la fase 9).
Lecciones: (1) el VDI de `qplat` no debe llamar a los hooks del AES antes de
abrir la estación de trabajo (`user_tim` a cero); (2) el `trap #2` de `_gsx2` llevaba un comentario tras el operando y el parche no lo encontraba: quedaba un `trap #2` real, que en la ROM no apunta a nada nuestro; además, un código de `qglue.s` en dirección impar daba un error de dirección en `sys_trap2` (se arregló con `even`); (3) sin hooks de excepción, la ROM reintenta la
instrucción para siempre y parece un cuelgue; (4) `qboot` perdía la última
palabra de la imagen si su longitud no era múltiplo de 4.
Límites: sin fuentes `.FNT`, `ASSIGN.SYS` ni `WALLPAPR.DAT` en la prueba; `Crawio`,
`Cconout` y `Cprnout` son `qf_none`; no se ha probado lanzar una aplicación
desde el Desktop (`_dos_exec`), ni cerrar GEM; el AES gira en `_schedule` con la
CPU al máximo; la pila del kernel de cada proceso AES es de ~1,8 KB; queda un
anillo de depuración de 16 llamadas (`q5_ring`) en `qglue.s`. Rutas todavía
`A:\`.

**Fase 6 — Rutas y unidades de verdad (L). HECHA el 2026-12-21, con los límites de abajo** (ver el estado al final de la fase). Auditoría de la sección 6 y
cambios (4b): nombres de 4 caracteres y `_`, anchos de campo a 36, iconos de
unidad por nombre, títulos, `DESKTOP.INF`, selector de ficheros, extensiones.
Cambia el formato de las asociaciones (`#G` por extensión). Criterio: el Desktop
lista `FLP1_` y `RAM1_`, abre un `.TXT` en NOTEPAD, copia y borra ficheros,
crea carpetas en `WIN1_`.

*Estado de la fase 6 (2026-12-21).*
**6.1 HECHO — etapa (a) comprobada de punta a punta.** `test/phase6.py` (JS y Minerva:
PASS) maneja el Desktop de `qgem5` con ratón y teclado y lee las llamadas GEMDOS
que hace del anillo de trazas de QOS (`qos_trb`, `QOS_TRACE` en `qsys5.s`): el
doble clic en FLP1 abre la ventana `A:\` y la lista termina bien (`Fsfirst`=0,
`Fsnext`... `-49`), y *File > New Folder* + `new` + Return hace `Dcreate("A:\NEW")`=0 y
la ventana pasa de 10 a 11 entradas. Esto destapó un fallo de QOS: la ventana salía
con «0 items» porque `Fsfirst` con otra DTA abría el directorio mientras la búsqueda
anterior seguía abierta (QDOS contesta `ERR.IU`); ahora `Fsfirst` cierra las otras
búsquedas y reintenta (`qos_closesrch`). Pendiente de comprobar: copiar, borrar y
lanzar un programa desde el Desktop (`_dos_exec`).
**Auditoría de la etapa (b)** (sobre `desktop.s`/`gem.s`, medida el 2026-12-21):
- Sintaxis de rutas: 11 sitios con `'\'` y 9 con `':'` en `gem.s`; 14 y 3 en
  `desktop.s`; letra de unidad (`+'A'`, `-'A'`): 5 en `gem.s`, ~8 en `desktop.s`;
  punto de extensión: 13 y 15. Todo esto se parchea con `qpatch.py`.
- El ancho de los nombres es lo caro. `FNODE` (36 bytes: `next` 0, `junk` 4, `attr` 5,
  `time` 6, `date` 8, `size` 10, `name[14]` 14, `obid` 28, `pa` 30) vive en la tabla
  `_G` (400 nodos, `fn_init` con `muls #$24`), seguida de otras tablas de `_G` con
  desplazamientos *inmediatos* (`$3d88`, `$4f88`, `$798a`...): no se puede ensanchar
  sin tocar todos. Camino viable: nodos de 58 bytes (`name[38]`) y menos nodos (248
  en el mismo hueco de 14400 bytes), cambiando `fn_init`, los `$1c`/`$1e` de `obid`/`pa`
  de los usos de `FNODE` (los usos de `f_name` en las fuentes GEM/3 son ~20), la DTA
  (el nombre va en el byte 30, 14 bytes) y `movs 0x17` de `pn_active`. Además
  `fmt_str`/`unfmt_str` convierten `NOMBRE.EXT` a campos fijos `________.___` de las
  plantillas del RSC (nuevo directorio, información, renombrar...): hay que editar
  `DESKTOP.RSC` y `GEM.RSC` (selector de ficheros) además del código.
- La extensión con `_`: cambiar los 28 sitios de `'.'` a «último `_`».
- Unidades de 4 caracteres: la unidad es un número 0-15 en las estructuras del
  Desktop (iconos, `PNODE`, `dos_sdrv`); propuesta: conservar el número como clave y
  mostrar/aceptar `FLP1_` solo en las cadenas de ruta (título de ventana, selector).
**Resultado (2026-12-21).** Desviación consciente del plan 4b: *dentro* del AES y el
Desktop se mantiene la sintaxis `X:\DIR\NOMBRE_EXT` (la letra A..P es la clave
interna) y QOS la traduce a `UUUU_DIR_NOMBRE_EXT`; solo se muestra `FLP1_` donde ve
el usuario (título de ventana: `_win_sname` pregunta a QOS por la unidad de la
letra, `qsys_tab+16`). Hecho y comprobado en sQLux (JS y Minerva):
- Nombres QDOS verbatim de hasta 36 caracteres: `FNODE` de 76 bytes (nombre en
  `+0x24`, 38 bytes), 256 nodos por directorio, DTA de 72 bytes en Desktop y AES,
  fila de la vista de texto de 68 columnas (`THIS_IS_A_LONG_NAME_FILE_TXT` se
  ve entero). El bss de `GEM.PRG`/`DESKTOP.APP` crece (`qpatch.py`) y el heap por
  defecto de `qgem5` baja a 360K (con 400K no cabe en 640K).
- Extensión = lo que sigue al último `_` (`_scasb`, `_fpd_parse`, `_fpd_bldspec`,
  `_wildcmp` reescrita: `*`, `?`, listas con comas, `.`≡`_`, `*.*`≡todo).
- `DESKTOP_QL.INF` (unidades `FLP1`, `FLP2`, `RAM1`, `WIN1`; asociaciones `*_APP`,
  `*_PRG`, `NOTEPAD_APP` para `*_TXT`). `NOTEPAD.APP` se construye para QDOS
  (`mkgame.py`: el arranque de libgem llama por la tabla del sistema, sin traps; función
  QOS `$FF` = contador de 50 Hz). Doble clic en un `.TXT` lo abre en NOTEPAD
  (comprobado con captura: el título muestra el nombre largo y el texto).
- `test/phase6.py` 4/4 PASS (JS y Min), `test/phase5.py` PASS (JS y Min).
**Límites que quedan:** los diálogos del RSC (nueva carpeta, información,
renombrar, campo del selector de ficheros) siguen con campos 8+3: no hay
herramienta de edición de RSC, y escribir un nombre de 36 caracteres en el campo
del selector podría desbordar su buffer; el selector y las etiquetas de unidad
muestran `A:`; copiar/borrar y lanzar un programa (`_dos_exec`) desde el Desktop
no se han probado a mano; nada de esto en hardware real.
**Orden previsto (histórico):** 6.2 nombres largos con la sintaxis actual (`A:\DIR\NOMBRE.EXT`,
hasta 36 caracteres, DTA y `FNODE` ensanchados; QOS deja de ocultar nombres);
6.3 extensión con `_`; 6.4 unidades `FLP1_`; 6.5 `DESKTOP.INF`, asociaciones por
extensión y apertura de un `.TXT`; 6.6 copiar/borrar/crear en `WIN1_`.

**Fase 7 — Aplicaciones y discos (M). HECHA el 2026-12-21, con los límites de abajo.**
Aplicaciones, bibliotecas y discos nuevos (imagen QDOS de 720K con `boot`, `qgem5`,
`GEM_PRG`, `GEM_RSC`, `DESKTOP_APP`, `DESKTOP_INF`, fuentes `*_FNT`, `ASSIGN_SYS`,
`WALLPAPR_DAT`; y el directorio para sQLux).

*Qué es QOS (aclaración de diseño, 2026-12-21).* Quitar GEMDOS quitó el **núcleo** (trap #1,
BIOS, discos, hardware), no la **interfaz**: QOS (`src/qos.s`) es la API de GEMDOS (mismos números
de función, mismo convenio de pila) hecha sobre QDOS. Por eso el código C de DRI y los programas
del kit con fuente se portan recompilando, sin tocar las llamadas `Fopen`, `Fread`, `Pexec`…;
solo cambian los nombres de fichero (`FLP1_`, `_`, 36 caracteres).

*Estado de la fase 7.* `make ql` (= `tools/qbuild.py` + `tools/qdisk.py`) genera
`build/q/gemql/` y `build/q/gemql.img`:
- **libgem** (`gemsrc/libgem`): la biblioteca de C de GEM, **la misma para el compilador
  cruzado y para el nativo** (C K&R y ensamblador 68000; con fuentes). Sustituye a los
  `AESBIND.A`, `VDIBIND.A`, `LIBE.A`/`LIBF.A`, `CLIB`, `GEMDOSIF.O`, `APSTART.O` y `GEMBIND` de DRI,
  que solo existían como objeto:
  - AES (`aes_*.c`): el `GEMBIND.C` del kit del Desktop 2.3 (GPL, Caldera) troceado por grupos;
    `graf_growbox`/`graf_shrinkbox`, que el Desktop trae comentadas, reactivadas (DOODLE las usa).
  - VDI (`vdi_*.c`): escrito en C a partir del desensamblado de `VDIBIND.A` (`tools/aobjdis.py`).
    Convenio verificado: los arrays `contrl/intin/ptsin/intout/ptsout` son **de la aplicación**
    (los define el programa; `vdi_vars.c` solo se enlaza si no), `vdi()` apunta `pblock` a ellos
    sin copiar. Incluye `mul_div`, `smul_div`, `umul_div`, `vec_len` (y versiones en mayúsculas).
  - `dosbind.c` (`dos_*` sobre `gemdos()`), `clib.c` (cadenas y copias), `gemdos.s`
    (convenio `DOS_ERR`/`DOS_AX`), `apstart.s` (`drawaddr` de los objetos de usuario), `rtl.s`
    (arranque con `Mshrink`, tabla del sistema, aritmética de 32 bits).
  - **Coma flotante** (lo que eran `LIBE.A`/`LIBF.A`): `fp.c` (IEEE simple y doble por software,
    algoritmos de `softdf.c` de QL_MINIX, redondeo al par, sin denormales), `fpglue.s` (los
    `.Ydfadd`, `.Xdfcmp`… que genera c68 — los argumentos los saca la rutina — sobre las
    funciones de C) y `m_*.c` (`<math.h>`: `sin cos tan asin acos atan atan2 sinh cosh tanh exp log
    log10 pow sqrt fabs floor ceil fmod ldexp frexp modf`, de `math.c` de QL_MINIX, una función
    por módulo para enlazar solo las que se usan). Comprobado contra la FPU del anfitrión:
    `test/prg/fptest.c`, `test/phase7.py js fp` (+ − × ÷ exactos en 36 pares, comparaciones,
    float, conversiones, funciones de `<math.h>` a 1e-13).
- **`tools/mkgem.py`**: `mkgem.py -o X.APP X.c` compila con `qcc -Qint=16` (c68 por defecto
  tiene `int` de 32 bits; con `-Qint=16` es de 16, como `WORD` de `portab.h` de DRI; lo
  verificado), enlaza solo los módulos de libgem que hacen falta (poda por símbolos) y escribe
  el `.PRG`/`.APP` con tabla de reubicación. **La pila y las variables no van en el fichero**: están
  en el campo bss de la cabecera (DOODLE.APP 36302 → 26824 bytes, HELLO 19 KB → 10 KB, NOTEPAD
  49 KB → 30 KB). `--bss N`, `--stack N`, `--map` (tabla de símbolos).
- **HELLO y DOODLE se compilan desde `HELLO.C` y `DOODLE.C`** (`gemsrc/apps`, de los discos de
  desarrollo de `gemport/dev`, con `doodle.h` generado por `tools/def2h.py` desde el `.DEF`),
  no desde el binario. Se descartó el desensamblado de estos dos (`gemsrc/dri/hello.*`,
  `doodle.*` eliminados).
- **Los juegos y NOTEPAD** (`gemsrc/qmgem`) se compilan con `mkgame.py` (envoltorio de
  `mkgem.py`), con el `int` de 16 bits y **sobre libgem**: `qm_gem.c` (la API `qm_*` de QL_Mac)
  llama a los enlaces de libgem (`gem_if`, `appl_init`, `vdi_op`, `vdi`) y usa sus arrays
  (`int_in`, `contrl`…), y el arranque y la aritmética son los de `rtl.s`. `qm_rt.s` (arranque
  y aritmética duplicados, con el camino de traps del Atari), `qm_glue.s` y el selector de
  ficheros propio (código muerto: `qm_fsel` usa el del AES) se eliminaron; `qm_libc.c` trae
  `sprintf` (los `int` ocupan 2 bytes en la lista de argumentos), `memset/memcpy/strlen` y las
  llamadas de fichero sobre `gemdos()`. Auditoría de 16 bits: NOTEPAD usa `pos_t` (= long) para
  posiciones del texto (hasta 60000) y cuentas con `long` en los cálculos de barras; el
  resto no pasa de 32767.
- **Redibujado** (`qm_gem.c`, `cards.c`, `qsol.c`, `qfree.c`, `notepad.c`): el puntero se oculta
  mientras se dibuja (`graf_mouse` off/on en `qm_draw_begin/end`; antes quedaban restos del
  cursor sobre las cartas); `qm_win_background` evita rellenar de blanco antes del tapete verde;
  `qm_visible`/`qm_clip` omiten lo que no se ve. Las cartas son mapas de bits en memoria
  (36×46, plano negro + plano rojo) que se generan por software la primera vez y se dibujan con
  uno o dos `vrt_cpyfm` (`qm_mono`) en lugar de ~9 llamadas (borrar, marco, texto, iconos);
  una columna solapada solo vuelca las filas que se ven. Al mover cartas solo se invalida desde
  la primera carta de la columna que cambia (`card_col_inv`), no la columna entera. El J/Q/K
  ya no llevan el símbolo pequeño extra junto al grande. NOTEPAD invalida solo la línea que
  cambia al teclear, no actualiza título ni barras si no han cambiado. Medido con
  `profile_*` de sQLux: la ventana de FreeCell tardaba 4,3 s en redibujarse entera; con el volcado de
  `gemvdi_blit.s` rehecho (direcciones de línea incrementales, copia sin desplazar, bucles cortos para los grupos centrales según el modo) tarda 2,6 s pero un movimiento de cartas solo
  repinta 2-3 cartas. Comprobado (JS): tras 14 clics aleatorios el resultado incremental es
  idéntico píxel a píxel al de un redibujado completo (tecla `R` en los juegos de cartas).
- **FONDO** (el editor del fondo, `gemsrc/apps/fondo.s`, `QDOS=1`).
- **RCS, DATE, TIME y SIZE68**: no hay fuente de C. No se parchea el binario: se *desensambla*
  a un fuente que reensambla byte a byte al original (`tools/prgdis.py`, `tools/gemdri.py
  gen|check`, `gemsrc/dri/`), con nombres de función de su tabla de símbolos y notas escritas
  a mano (`NAME.notes`); `tools/qpatch.py` aplica el parche QDOS al fuente (los `trap #1`/`#2`
  pasan por la tabla del sistema leída de la basepage `+$30`; en RCS la extensión usa `_`) y
  `prgbuild.py` lo recompila. `check` da los 7 programas de DRI desensamblados idénticos a los
  de GEMPORT. (DATE y TIME vienen rellenos con ceros hasta 640 bytes, registros de CP/M.)
- Consola TOS en QOS para los programas de consola: `Cconout`, `Cconws`, `Cconin`…,
  `Fwrite`/`Fread` sobre los handles 0, 1, 2, -1 abren una ventana QDOS `CON_512x256a0x0`;
  al terminar se muestra «[Press a key]». Reloj: `Tgetdate`/`Tsetdate`/`Tgettime`/`Tsettime`.
- Corregidos al portar: `read_file` del VDI (suponía que `d1`/`a1` sobrevivían a `qos_call`;
  cargaba una sola fuente) y `_gemdos` de libgem (no conservaba `a2`, que c68 usa como
  variable de registro: `DOODLE` perdía el puntero del buffer de deshacer y pintaba el fondo
  verde en vez de la ventana blanca; se vio con la tabla de símbolos de `mkgem.py --map`).
- Herramientas de ingeniería inversa: `tools/aobjdis.py` (lista y desensambla módulos de las
  bibliotecas `.A` de DRI: cabecera de 28 bytes tras la marca `FF 65`, objeto Alcyon con
  reubicación por palabra), `tools/def2h.py` (`.DEF` del RCS a cabecera de C).

`test/phase7.py` (JS y Minerva): arranque desde el directorio y desde la imagen; las 6
fuentes (`test/fonttest.s`, CRC de pantalla); el reloj (`test/prg/clock7.s`); DATE, TIME y
SIZE68 en la consola (`test/prg/execsz.s`); cada aplicación como shell (NOTEPAD, MINES,
KLONDIKE, FREECELL, HELLO, DOODLE, RCS, FONDO; con capturas revisadas); y `fp` (coma flotante
de libgem contra la FPU del anfitrión). A mano, en JS: doble clic en `KLONDIKE_APP`
lo lanza desde el Desktop.
**Límites:** no se ha comprobado que al salir de un juego se vuelva al Desktop; RCS solo
se ha visto arrancar y DOODLE no se ha probado dibujando ni cargando/guardando; DATE/TIME
no se han lanzado desde el Desktop; las etiquetas de la vista de iconos con nombres de 36
caracteres se pisan; la compilación **nativa** (c68 en el QL) aún no se ha hecho: libgem
está escrita para ello (fuentes en C y ensamblador de vasm; el convenio de llamada de c68 es
el mismo), pero falta portar `mkgem.py` y la cadena de ensamblado; `gem_boot/gem_sys/gem_dev*.img` y `emu/` se retiraron en la fase 8. Un detalle de c68 (no de libgem): en una expresión
como `(i < n) + 2*(d1 > d2) + 4*(f1 > f2)` tras una llamada con argumentos pendientes emite el
`lea` que los saca antes de recuperar el temporal y el resultado sale mal; se vio en el
test y se evita sacando la expresión a una función.

**Fase 8 — Pruebas completas y matriz de ROM (M).** JS, Minerva 1.98, sin TK2,
memoria 640K/768K/4MB, ciclos de arranque y salida, estrés de `Pexec`
(100 lanzamientos), entrada de teclado larga, ratón sin QIMI (teclado).

*Resultado de la fase 8 (2026-12-21):* `test/phase8.py [js|min] [matrix|cycles|pexec|keys|nomouse]`, **9/9 PASS en JS y en Minerva 1.98** (sin TK2); regresión fases 3, 5, 6 y 7 en verde.
- `matrix`: Desktop en 640K, 768K y 4M. `cycles`: 100 arranques/salidas del sistema completo (`qgem5_t` registra `MT.FREE`; `QUITAPP.APP` hace `shel_write(0,1,1,..)` + `appl_exit`): `MT.FREE` idéntico, vuelve a BASIC cada vez (~3 s por ciclo). `pexec`: 100 `Pexec(0)` de `HELLO5.PRG` (`PEXEC8.PRG`), todos devuelven 7 y `Malloc(-1)` no cambia. `keys`: 285 teclas seguidas en NOTEPAD (la cola de 16 descarta las que no caben, no se cuelga).
- **Ratón sin autodetección** (decisión del usuario): `flp1_GEM_MOUSE` = `QIMSI`/`QIMI`/`KEYS`; sin fichero, teclado. Teclado: Ctrl+cursores (8 px, con Mays 2), Ctrl+Return clic, Ctrl+D doble clic (clics en cola, un paso por tic). Ctrl+Mays/Alt/Espacio+Return no llegan en Minerva. La tecla debe seguir pulsada cuando el sondeo la toma (`KEYROW`): las pruebas usan `hold_ms=400`.
- Salir del AES: el shell debe pedir `shel_write(0, isgr, iscr=1, ..)` (con `iscr=0` ejecuta el programa en el acto); el Desktop de DRI no tiene Quit.
- **Retirados (decisión del usuario):** `emu/` (qlemu y Musashi), `dist/*.img`, las pruebas del emulador (`test/gem*.txt`, `run_tests.sh`, `mkfonttest.sh`, `sqlux_gem.ini`) y las herramientas de los discos FAT (`tools/gembuild.py`, `gemdisks.py`, `fatimg.py`, `ppm2png.py`; `sysfont` pasó a `tools/common.py`). El `Makefile` queda con `ql`, `test` (fases 2-8 en js y min + `dri-check`), `dri`, `dri-check` y `clean`; los README se reescribieron para el port a QDOS.

**Fase 9 — Opcionales (M).** Atrapar excepciones del propio trabajo con
`MT.TRAPV` (solo ranuras 0-6; la tabla es por trabajo, así que no hace falta
encadenar con la ROM): una aplicación que se cuelga o ejecuta algo ilegal
vuelve al Desktop. Cursor en el sondeo de 50 Hz. Arranque con `EXEC` y
opciones. Otros ratones (Thor, mICE, Q68: `src/drivers` de QMac; QIMSI y QIMI ya van en la fase 3). Hardware
real.

*Resultado de la fase 9 (2026-12-21)* — `test/phase9.py [js|min] [crash1|crash2|crash3|win|winsub]`:
- **Unidad de sistema P: y `GEM_DRV`** (petición del usuario: el arranque no debe ser `flp1_` fijo, ni GEM
  tener que estar en A:). P: (índice 15, la última de las 16 letras) es el prefijo de arranque y es lo único que dice
  el `boot`: `D$="WIN2_GEM"` + `EXEC_W win2_gem_qgem5`; GEM.PRG se ejecuta como `P:\GEM.PRG`, la unidad actual al
  empezar es P: (así `GEM.RSC`, `ASSIGN.SYS`, `WALLPAPR.DAT`, `DESKTOP.INF` se encuentran por nombre relativo; `name_gem` = 'P')
  y `GEM_MOUSE`/`GEM_KEY` se leen de `P:` (`q_cfgname`). El resto de unidades las da el fichero de texto `P:\GEM_DRV`
  (`A=FLP1 B=FLP2 ...`, letras A-O, separadores coma/blanco/fin de línea; `qos_readdrv`); sin fichero: A=FLP1,
  B=FLP2, C=WIN1, M=RAM1. **Sin autodetección** (decisión del usuario). `qos_drv` es de 16 bytes por letra (prefijo QDOS
  terminado en NUL, hasta 15 caracteres: `FLP1`, `WIN2_GEM`; un `_` final se ignora); `xlate`, `Dsetdrv/Dgetdrv`,
  `Dsetpath` (`qos_pfl`: la ruta actual es relativa al prefijo), `Dgetpath` y `Dfree` lo usan. `Fsfirst`/`Frename` no
  cambian: trabajan con el nombre completo. El título de las ventanas muestra los 4 primeros caracteres del prefijo.
  **Iconos:** las unidades salen de las líneas `#M x y tipo FF letra etiqueta` de `DESKTOP_INF` (x, y en celdas de
  icono; `NUM_ANODES` = 64 compartidos con las aplicaciones): con 15 unidades el Desktop las pinta en 4x4 sin problema.
  P: no tiene `#M`, así que el mismo `DESKTOP_INF` vale para disquete y disco duro. Muchas particiones o varias unidades
  de una Trump caben (A-O = 15); `qdisk.py --drives` escribe `GEM_DRV` y las `#M`. Una unidad que no exista da error al abrirla.
- **Imágenes** (`tools/qdisk.py [--boot PREFIJO] [--win MB] [--name N]`, `make ql`): `build/q/gemql.img`
  (disquete QDOS 720K, `flp1_`), `build/q/gemql_win.win` (disco duro QLWA de 8 MB, P: = `win1_`, creado con `qxltool`; la
  fecha de datos de `qgem5` sale de su cola `XTcc`). `--boot win2_gem_` mete los ficheros en el directorio `gem` de la imagen y reescribe el `boot`. El `.win` se prueba en sQLux
  con `DEVICE = win1,imagen.win,qdos-fs` (¡sin el `qdos-fs` es un directorio!) y un `boot` de disquete con `LRUN win1_boot`
  (la ROM de JS no arranca sola desde `win1`). Arranque comprobado: `win1_` y `win2_gem_`, JS y Minerva.
- **Excepciones con `MT.TRAPV`** (`qglue.s`): la tabla de las ranuras 0-6 ya existía (fase 5: aparcaba el trabajo);
  ahora un fallo de una aplicación lanzada por `Pexec(0)` (nivel `qos_depth` >= 2; GEM.PRG es 1) pone el estado
  de usuario y salta a `q5_rec`, que sobre una pila propia (`q5_estk`) hace `appl_exit` si la aplicación había hecho `appl_init`
  (`q5_track` vigila los códigos 10 y 19 del AES en `sys_trap2`) y `Pterm(0)` (`qos_pexit`): el `Pexec` del AES vuelve y el
  Desktop sigue. Un fallo dentro del propio AES (nivel 1 o cerrojo del AES tomado) o un segundo fallo en 300 llamadas
  aparca el trabajo como antes. `test/prg/crash9.c` (CRASH1/2/3.APP: división por cero, error de dirección,
  instrucción ilegal): la barra de menús vuelve y el menú Options abre.
  **Trampas:** (1) `appl_exit` *vuelve* a la aplicación (después hace `Pterm`); (2) un `Pterm(-1)` hace que el AES muestre su
  aviso «not enough memory…» y ese aviso **no se cierra** (ni con clic ni con Return), y un `form_alert` propio desde la pila de
  emergencia tampoco (`Q5_ALERT`, desactivado): por eso la recuperación es silenciosa y devuelve 0; (3) `or.b #$20` para pasar
  a minúsculas rompe el `_` (`$5F` -> `$7F`).
- **Comprobado a mano** (límite de la fase 7 resuelto): doble clic en NOTEPAD desde el Desktop, *File > Quit* y se vuelve al Desktop.
- **Ratón:** sin `GEM_MOUSE` (o con `KEYS`) es el teclado; las imágenes traen `QIMSI` dentro (cambio pedido por el usuario).
  Ratón por teclado: Ctrl+cursores mueven, **F1** clic, **F2** doble clic, **F3** mantiene/suelta el botón (arrastrar), sin Ctrl;
  **Ctrl+Return y Ctrl+D se eliminaron** (Return con Ctrl no llega en algunos emuladores). F1-F5 solo estaban en la tabla de teclas
  como F1-F5 de Atari y ni el Desktop ni las aplicaciones las usan. Programa BASIC `config` (lo genera `qdisk.py`
  con la unidad de arranque escrita dentro, porque LRUN borra `D$`): menú 1 QIMSI, 2 QIMI, 3 KEYS, X; borra y reescribe
  `GEM_MOUSE` (`WHEN ERRor` para el `DELETE`); probado en JS y Minerva (2, 3 y X).
  **Sin comprobar:** F1-F3 de punta a punta: en una prueba con KEYS, F2 (y Ctrl+D, antes de quitarlo) solo seleccionaron el icono (no abrieron la ventana); `test/phase8.py nomouse` ahora usa F2.
- **Fallo corregido (pantalla negra):** *Desk > Desktop info…* y clic fuera del diálogo dejaba la pantalla negra. El AES pita
  con `Cconout(7)` (`_chrout` en `fm_do`) y QOS lo trataba como texto: abría la ventana de consola `CON_512x256a0x0` a pantalla
  completa y la borraba (el AES seguía vivo debajo). Ahora `Cconout(7)` no hace nada (no hay sonido; un pitido real por el IPC
  queda como mejora). Hallado con una marca temporal en `scr_clear` (quién llamaba al borrado). Comprobado en JS y Minerva.
- **Cuadro «Desktop info»:** `tools/mkdeskrsc.py` parte de `gemport/gem/DESKTOP.RSC` (árbol 4, `ADDINFO`) y lo regenera al
  montar las imágenes (`qdisk.py`): título «GEM Desktop 1.1.0 for Sinclair QL, December 21,2026», línea «A.Alea & claude-code» bajo
  Jim Bourne (el objeto 9, que estaba vacío), caja ensanchada de 48 a 56 columnas y OK a la derecha. El original no se toca.
- **RCS y teclado (informe del usuario):** (1) el selector de ficheros del RCS mostraba `A:\\\*.RSC`: el RCS (versión DOS) escribe
  `Dgetpath` tras `A:\` y espera «DIR» sin la barra inicial (el AES la quita en `dos_gdir`); `qpatch.py` hace lo mismo en `_dos_gdi`.
  (El «C: vacío» del informe era un disco no insertado en A:, no un fallo.) (2) Borrar no funcionaba: `key_poll` quitaba los
  bits de modificador del cursor antes de buscar en la tabla, así que Ctrl+izq ($C2, borrar) y Ctrl+der ($CA, suprimir) nunca
  llegaban; ahora se respetan (salvo con el ratón por teclado, donde Ctrl+cursor mueve el puntero). (3) Los cursores no movían el
  punto de inserción: el AES lee las teclas con `v_string` en modo de 8 bits y espera ^S ^D ^E ^X para izq/der/arriba/abajo; el VDI
  devolvía `scan<<8` y la máscara los perdía; `v_string` los traduce. (4) Doble clic en un `*_RSC` abría el RCS vacío (su `main` no
  lee la cola de órdenes; por eso *Options-Info* mostraba ceros): `qpatch.py` añade `_q_cmdopen`, que abre el nombre de la cola como
  hace File > Open (pregunta por el `.DEF` que falta, igual que el menú). Comprobado en JS. **No reproducido:** el cuelgue de
  NOTEPAD (arranca bien desde disquete con QIMI y desde `.win` con QIMSI, y el ratón responde); falta saber ROM y pasos.
- **NOTEPAD: cuelgue, teclas, selector (informe del usuario, dependía de ROM y memoria):** dos fallos del AES con nombres QDOS.
  (1) `p_nameit` copiaba el nombre del programa con `strscn(..., '.')` sin límite: `NOTEPAD_APP` (sin «.», hasta 36 caracteres)
  desbordaba los 8 bytes de `p_name` sobre `p_cda` y los campos siguientes del PD, y el proceso dejaba de recibir eventos (ni teclas
  ni ratón; el selector de ficheros no respondía). Según la ROM y la RAM, el puntero `p_cda` corrupto (`'APPf'` = $41505066) caía en
  memoria inexistente o no, de ahí los distintos síntomas (bucle de abrir/cerrar, cuelgue con rayas, o solo teclas muertas).
  `qpatch.py` copia 8 caracteres como máximo y se para en «.», «_» o el final. Localizado con el perfilador del emulador (el AES
  giraba en `chkkbd`/`gsx_ncode`: nadie despertaba) y volcando el PD en memoria. (2) El `wildcmp` parcheado («.» del patrón = «_» de los
  nombres) solo estaba en el Desktop: el selector de ficheros del AES usaba el de DRI y `*.TXT`/`*.RSC` no casaban nunca (lista vacía
  con ficheros presentes). Ahora está en los dos. Comprobado en JS (640K, QIMI y QIMSI, imagen de disquete) y Minerva (640K y 896K):
  NOTEPAD abre, el selector lista `abc_TXT` y `note_TXT`, se abre un fichero y se puede escribir.
- **PENDIENTE (a petición del usuario, otro día):** repetir la batería completa de pruebas tras el cambio a P:/`GEM_DRV`
  (`make test`: fases 2-9 en JS y Minerva; `test/phase6.py` ya busca `P:\\GEM.PRG`; fase 4/`q4test` usan A:). Solo se comprobó a mano:
  arranque desde disquete (`D$` ausente y `D$="FLP1"`), desde `win1_` y con 15 unidades en `GEM_DRV` (captura).
- **No hecho:** cursor en el sondeo de 50 Hz (el cursor se mueve en la entrada de cada llamada del VDI/AES, el AES gira todo
  el tiempo y va bien); arranque con `EXEC` y opciones (la ROM no entrega el texto: se queda `D$`); ratones Thor, mICE y Q68; hardware
  real (no hay QL a mano); aviso al usuario cuando una aplicación falla (ver trampa 2); `Crawio/Cconout` siguen sin función.

Resumen de tallas: 0 S · 1 S · 2 M · 3 M · 4 L · 5 L · 6 L · 7 M · 8 M · 9 M.
Lo que da el primer resultado visible es llegar a la fase 5 (Desktop
funcionando sin tarjeta, GEMDOS ni disco directo) con rutas todavía tipo
`A:\`.

---------------------------------------------------------------------------

## 8. Pruebas

- **Plataforma de pruebas: sQLux** headless por MCP (los mismos `qtest.py` y
  ficheros `.ini` de Minix; `flp1` = directorio del anfitrión, `js.ini` para
  JS, `sqlux.ini` para Minerva). `emu/qlemu` **dejó de servir** (retirado en la fase 8): emulaba la
  tarjeta, el WD1770 y no disponía de ficheros de QDOS en el anfitrión.
- Los CRC de pantalla de las pruebas antiguas (`gem01`...) se retiraron con ellas; las pruebas de las
  fases 5-8 comprueban pantalla encendida, CRC de la prueba de fuentes y capturas revisadas a ojo.
- Pruebas nuevas: salir a BASIC y ejecutar `DIR`/`PRINT` (QDOS vivo);
  fugas (`MT.FREE` tras N ciclos); teclado largo; ficheros (crear/listar/
  renombrar/borrar en `flp1`, `ram1`); `Pexec` anidado y `Pterm`; nombres con
  `_` ambiguos y comodines; nombres de 36 caracteres.
- Herramientas existentes que se reutilizan: `tools/reloc.py`,
  `tools/mkqldisk.py`, `tools/gemdri.py` (`make dri-check`), `vasm`.

---------------------------------------------------------------------------

## 9. Riesgos y qué se pierde

- **El despachador del AES** (fase 5) es el cambio más delicado: hoy depende
  de marcos de excepción y de `usp`. Mitigación: coroutines simples y
  prueba temprana con dos aplicaciones de escritorio (accesorios de ejemplo
  o NOTEPAD + Desktop).
- **Rutas y campos de nombre** (fase 6): toca mucho código del Desktop;
  puede haber desbordes de campos de 13 bytes si algo se pasa por alto. La
  etapa (a) con traducción en QOS reduce el riesgo del arranque.
- **Pila de QDOS:** al no ejecutar nada propio en supervisor se evita el
  problema de Minix, pero las rutinas de sondeo/interrupción deben ser
  cortas y sin llamadas.
- **QDOS sin extensiones:** la lectura de directorios, `FS.MDINF`, `FS.RENAME`
  y la creación de carpetas varían entre ROM/driver; algunos comportamientos
  ("sQLux no crea ficheros nuevos dentro de carpetas") solo aparecerán en
  pruebas (QMac los ha ido documentando).
- **Memoria:** sin núcleo ni disco RAM propio el consumo baja, pero QDOS y
  SuperBASIC restan; el mínimo **fijado es 640K** (128K internos + 512K): comprobar en fase 0 que cabe con holgura (el requisito actual es ≈436K sin QDOS).
- **Se pierde:** FAT12/Atari como medio nativo (solo con `dos1_` de terceros),
  COMMAND.PRG y el entorno de desarrollo a bordo (fuera de la primera
  versión), la captura de excepciones por GEM (hasta la fase 9), el cursor
  por interrupción y los eventos de tecla soltada. El hardware real sigue sin
  probarse (como QMac y Minix: lo verificado es sQLux).

---------------------------------------------------------------------------

## 10. Decisiones

Todas las decisiones están tomadas (resumen completo en la sección 0).
Registro (2026-12-20):

| Tema | Decisión |
|---|---|
| Rutas | traducción `A:`..`P:` ↔ unidades QDOS en QOS como hito intermedio; reescritura completa en la fase 6 |
| Fuente | libre y distribuida: misc-fixed 6x10 (dominio público) |
| Lanzamiento | `EXEC_W flp1_gem` desde el principio, trabajo QDOS |
| Herramientas de desarrollo | toolchain del anfitrión ahora (vasm, xtc68); toolchain nativo más adelante |
| Ancho de nombres | máximo de QDOS (36 tras la unidad) |
| Memoria mínima | 640K |
| Teclado | tabla reconfigurable, `en` y `es` primero |
| Unidades | lista fija en un `.INF` |
| Pantalla al salir | no se guarda |
| Ratón | QIMSI, luego QIMI; el resto más tarde |
| Lenguaje | ensamblador vasm; si hace falta C, xtc68 |

Las verificaciones de la fase 0 están hechas (sección 11).

---------------------------------------------------------------------------

## 11. Resultados de la fase 0 (2026-12-20)

**Qué es y qué no es esta verificación.** Todo se ha ejecutado en **sQLux**
(2.0.0-rc4, `~/src/sQLux-mcp/build/sqlux`) con las ROM **JS** y **Minerva
1.98**, RAM 640K y 768K, sin ninguna extensión salvo cuando se indica. Se
comprobó que **no hay TK2**: `TK2_EXT` y `OPEN_OVER` dan error en los `boot`
de JS y Minerva (la ROM de la Trump Card `tc219.rom` sí lleva TK2 dentro, ver
punto 5). **Nada se ha probado en un QL real** ni en JM/AH/MG. Los programas
están en `phase0/` (`phase0/README.md`; ejecutar con `phase0/qrun.py`);
están escritos en C con qdos-gcc 16 porque son pruebas, no código del
proyecto. Los números de llamada se han sacado del código de `libc.a` de la
cadena (desensamblado), no de otro proyecto, y los efectos de cada llamada se
han comprobado ejecutándolas.

### Confirmado
1. **`EXEC_W` existe y espera** en JS y Minerva: BASIC siguió después de que
   el trabajo terminara (marca de tiempo posterior). El runtime de qdos-gcc
   deja una ventana con "Press a key to exit" y no termina: los programas
   deben acabar con `MT.FRJOB` sobre sí mismos. Argumentos: `EXEC_W
   f;'uno dos "tres cuatro"'` llega a Minerva (argc=4) y **no a JS
   (argc=1)**: la configuración va en fichero.
2. **Teclado.** `IO.FBYTE` (trap #3, d0=1, timeout 0, `ERR.NC`=-1 si no hay
   tecla) entrega **todas** las teclas, tanto en un canal propio
   (`con_512x256a0x0`) como en el de entrada estándar, en JS y Minerva (14
   de 14). Códigos: ASCII; cursores `C0` izq, `C8` der, `D0` arriba, `D8`
   abajo; los 3 bits bajos de un cursor son Alt=1, Ctrl=2, Shift=4 (p. ej.
   Ctrl+izq = `C2`, Alt+arriba = `D1`); Return=`0A`; F1=`E8`. `KEYROW(7)`
   (MT.IPCOM, trap #1 d0=17) da Shift=bit0, Ctrl=bit1, Alt=bit2. **No se
   reprodujo** lo de Minix ("IO.FBYTE solo entrega la primera tecla"); puede
   deberse a cómo lo usaba ese kernel. El coste real de `KEYROW` en hardware
   no se puede medir en sQLux.
3. **Sondeo `MT.LPOLL`** (d0=28 trap #1; `MT.RPOLL`=29): 1001-1002 llamadas
   en 20 s (50 Hz) en JS y Minerva; 100 ciclos enlazar/desenlazar sin
   problemas; tras desenlazar no hay más llamadas. **`MT.LXINT`**=26,
   `MT.RXINT`=27.
4. **Pantalla.** `MT.DMODE` (d0=16 trap #1, d1=modo, d2=tv, -1 = leer)
   devolvió 8 al inicio, aceptó 0 (modo 4) y volvió a 8. Una ventana de
   512x256 (`SD.WDEF`=13, `SD.CLEAR`=32; cursor `SD.ECUR`=14, `SD.DCUR`=15) y
   escritura directa en `$20000` funcionan. **Al restaurar el modo las
   ventanas de SuperBASIC no se repintan** (JS y Minerva, capturas
   idénticas): SuperBASIC sigue funcionando (imprime en su canal) pero la
   pantalla queda negra donde estaba la ventana de GEM.
5. **Directorios.** `IO.OPEN` modo 4 + `IO.FSTRG` (d0=3) de 64 bytes:
   longitud en +0 (long), acceso +4, **tipo +5 (0 datos, 1 ejecutable, 255
   directorio)**, longitud del nombre en +14 (word), nombre desde +16 (36
   bytes), fecha de actualización en +52 (segundos desde 1961; 2081788860 =
   2026). Fin = `ERR.EF` (-10).
   - En el directorio de sQLux (host, `qdos-like`): `flp1_` lista solo la
     raíz y `games` como tipo 255; `flp1_games_` lista **con el prefijo**
     (`games_pong_prg`, `games_sub`). **Abrir como directorio un nombre que
     no existe (`flp1_nonexist_`) no da error: lista la raíz.** Una unidad
     sin montar da `ERR.NF` (-7).
   - En el controlador **real** de la Trump Card (ROM `tc219.rom` sobre una
     imagen QDOS de `tools/mkqldisk.py`, JS y Minerva; esta ROM lleva TK2):
     **directorio plano**; un nombre con `_` (`sub_e7c`) es un fichero más;
     nombres de 34 caracteres se crean; **41 caracteres dan `ERR.BN` (-12)**.
     La unidad se llama `flp1_` (no `mdv1_`).
6. **`FS.MDINF`** (d0=69, trap #3; devuelve libres/buenos en d1.w y d1 alto):
   en la Trump Card real dio 1374 libres de 1440, igual que `DIR`.
   **`FS.RENAME`** (d0=74, trap #3 sobre el canal abierto del fichero antiguo,
   a1 = nombre nuevo como cadena QL): **en el controlador real el nuevo
   nombre debe ir sin el dispositivo**; con `flp1_e7b` devuelve 0 y no hace
   nada (el host de sQLux admitía las dos formas). `IO.DELET`=4 (trap #2) y
   `FS.POSAB`=66, `FS.HEADR`=71 (devuelve 64 bytes), `FS.FLUSH`=65,
   `FS.LOAD`=72, `FS.SAVE`=73 funcionan. Crear un fichero con `_` en un
   "directorio" que no existe en sQLux crea un fichero plano (en QMac se
   decía que fallaba: no es así con esta versión).
7. **Memoria.** `MT.FREE` (d0=6 trap #1) = **425 984 bytes (416K) con 640K**
   (JS y Minerva, con SuperBASIC y un trabajo), 537K con 768K y la Trump Card
   real. `MT.ALCHP` (d0=24)/`MT.RECHP` (d0=25) funcionan; un bloque pedido
   con propietario = trabajo 0 **sigue ahí cuando el trabajo termina**.
8. **Modo usuario.** `move sr,d0` funciona en usuario (modelo 68008 de sQLux;
   privilegiada en 68010+). `ori #0,sr`, `stop` y `rte` dejan el trabajo
   muerto y **`EXEC_W` no vuelve** (BASIC se queda esperando). Una lectura de
   palabra en dirección impar **no falla** en sQLux (el 68008 no genera error
   de dirección; las notas de QMac/Minix decían lo contrario): mantener la
   alineación igualmente por portabilidad (68000 de 16 bits, Q68, 68020).
9. **Ratón.**
   - **QIMSI** (sQLux `MOUSE = QIMSI`): sondeando `$FEDF` (bit 0 = hay
     byte), `$FEDD` (byte), `$FEDE` (confirmar) se leen paquetes de 4 bytes
     IntelliMouse; movimiento y botones correctos.
   - **QIMI** (`MOUSE = QIMI`): botones en `$1BF9C` (0 = pulsado, bit 5
     izquierdo, bit 4 derecho), pasos en `$1BFBC`, confirmación en `$1BFBE`.
     **Sin un manejador enlazado, el primer movimiento deja la máquina
     colgada** (tormenta de la interrupción externa). Con `MT.LXINT`: 36
     interrupciones, x=-10, y=9, justo la suma de lo enviado. **Los botones
     no generan interrupción: se sondean.**
   - **Hallazgo importante:** la QIMI **no se puede deshabilitar** después del
     primer acceso a `$1BFBE`. Al desenlazar el manejador y salir, el primer
     movimiento del ratón **colgó SuperBASIC** (comprobado: los ficheros de
     un bucle de BASIC dejaron de crearse). Con un manejador de 8 bytes
     (`tst.b $1BFBE; rts`) en un bloque de `MT.ALCHP` con propietario 0,
     **enlazado y dejado residente al salir**, BASIC siguió vivo con el
     ratón en movimiento. Consecuencia para el diseño: **si se usa la QIMI,
     GEM deja residente ese manejador al salir** (unos 32 bytes que no se
     liberan; un segundo arranque debe detectarlo y no enlazar otro).
10. **Fuente 6x10.** `6x10.bdf` (ucs-fonts de M. Kuhn): `FONTBOUNDINGBOX 6 10
    0 -2`, avance 6, 1597 glifos, **cubre todo el Latin-1 imprimible**;
    cabecera: «Public domain terminal emulator font. Share and enjoy.».
11. **Cadena de herramientas** (por si se vuelve a usar qdos-gcc 16): el
    índice de `libc.a` está incompleto y hay que forzar símbolos con
    `-Wl,-u,...` (`.GXLMUL .GXULDIV .GXULREM __MT_IPCOM __FS_FLUSH __FS_POS
    __IO_SBYTE __MT_ALCHP __MT_RECHP __MT_ALLOC`); regenerar el índice con
    `ranlib` en una copia hace que `ld` falle con otros programas; el
    ensamblador en línea de qdos-gcc (`jas`) no admite etiquetas locales
    numéricas ni `bra.s`/`beq.s` hacia adelante en algunos casos. Ninguno
    afecta a vasm.

### No verificado (y por qué)
- Nada en **hardware real**; tampoco JM, AH ni otras ROM del QL.
- **Subdirectorios de nivel 2 con un controlador real** (WIN/QXL.WIN): solo se
  vio el emulador de sQLux (directorio del anfitrión). Con la Trump Card real
  el directorio es plano.
- **`MT.TRAPV`** (excepciones): no se ha probado; solo era opcional.
- El **margen de la pila de supervisor** de QDOS: no se ha medido; el diseño
  (todo en modo usuario) no lo necesita salvo en las rutinas de interrupción,
  que son cortas.
- La **velocidad real** de `KEYROW`, del acceso a disquete y del ratón.
- **`FS.MDINF`, `FS.RENAME`** y los demás con otros controladores (microdrive,
  RAM disk de ROM, WIN real).

### Cambios al diseño que se desprenden
1. La QIMI deja un **manejador residente**; el arranque debe detectar uno ya
   instalado (p. ej. por una firma en el bloque) para no apilar uno por cada
   ejecución. La QIMSI no lo necesita.
2. **Opciones por fichero** (no por línea de órdenes), porque JS no las pasa.
3. QOS debe **detectar los directorios por el tipo 255** de la entrada, no por
   si se puede abrir, y **quitar el dispositivo** del nombre nuevo al
   renombrar. Para nombres planos con `_` en discos QDOS de nivel 1 no hay
   subdirectorios: todo está en la raíz (la regla de extensión por el último
   `_` sigue valiendo).
4. El `boot` de SuperBASIC debe incluir `MODE 8` (o el modo que se use) y
   `CLS` tras el `EXEC_W` para repintar sus ventanas.
5. Memoria: 416K libres de partida con 640K es margen de sobra para GEM
   (el sistema actual pide ≈436K de RAM **total** incluyendo el sistema, sin
   QDOS), pero hay que **medirlo con la imagen real** en la fase 2.
6. Mantener los tests en sQLux con las dos ROM y con la Trump Card real
   (`phase0/trump_*.ini`) para ejercitar el controlador de disquete de QDOS.
