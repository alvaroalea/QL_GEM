# Fase 0: verificaciones de QDOS en sQLux (JS y Minerva 1.98, sin TK2)

Banco de pruebas para `../GENonQDOS.md`. Nada de aqui se ejecuta en un QL real.

- `qrun.py INI [--wait S] [--keys ...] [--shot f.png]`: arranca sQLux sin pantalla por su
  puente MCP (`~/src/sQLux-mcp`), nunca toca el emulador de la sesion.
- `js.ini` / `min.ini`: ROM JS / Minerva 1.98, 640K, `flp1` = directorio `disk/` (qdos-like).
  `trump_js.ini` / `trump_min.ini`: Trump Card real (`tc219.rom`, lleva TK2 dentro) con una
  imagen QDOS `disk_trump.img` (la crea `../tools/mkqldisk.py`).
- `build.sh NOMBRE`: compila `t_NOMBRE.c` con qdos-gcc 16 a `disk/NOMBRE` (el indice de
  `libc.a` esta incompleto: se fuerzan simbolos con `-u`).
- El fichero `disk/boot` (BASIC) lanza la prueba con `EXEC_W flp1_NOMBRE`; los resultados se
  escriben en `disk/*log`. `setup.sh` crea los ficheros de prueba de E5-E7.

| Prueba | Que comprueba |
|---|---|
| t_e1 | EXEC_W existe y espera |
| t_e2, t_e2b | teclado: IO.FBYTE (canal propio / stdin) y KEYROW |
| t_e3 | MT.LPOLL/RPOLL: ritmo y 100 ciclos |
| t_e4 | MT.DMODE, ventana completa, restauracion |
| t_e5, t_e7 | directorios, MDINF, rename, nombres (host dir y Trump Card real) |
| t_e6 | MDINF/RENAME/MT.ALCHP/MT.FREE (host dir) |
| t_e8 | argumentos de EXEC, instrucciones privilegiadas |
| t_e9, t_e10, t_e11 | raton QIMI/QIMSI, MT.LXINT, manejador residente |
| t_e12 | deteccion del raton sin efectos secundarios (`$FEDF`, `$1BF9C`) con QIMI, QIMSI y sin raton |
