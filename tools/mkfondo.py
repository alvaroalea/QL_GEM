#!/usr/bin/env python3
"""
mkfondo.py - object tree, texts and preset patterns of FONDO.APP
             (gemsrc/apps/fondo.s), as an include file

The program is the GEM version of QMac's "Fondo del escritorio" (qback.c of
QL_Mac, same author): an 8x8 pixel, 4 colour pattern editor with 20 preset
patterns and a preview.

usage: mkfondo.py [es|en] OUT.inc
"""
import sys

TEXTS = {
    'es': dict(title='Fondo del escritorio', trama='Trama 8x8',
               fondos='Fondos predefinidos', color='Color', vista='Vista',
               aplicar='Aplicar', cerrar='Cerrar',
               names=['(Ninguno)', 'Gris 25%', 'Gris 50%', 'Gris 75%',
                      'Ladrillos', 'Rombos', 'Tablero', 'Rejilla', 'Puntos',
                      'Diagonal', 'Diagonal doble', 'Lineas', 'Rayas',
                      'Cesta', 'Cruces', 'Cesped', 'Rojo y verde',
                      'Ladrillo verde', 'Tartan', 'Negro']),
    'en': dict(title='Desktop Pattern', trama='8x8 pattern',
               fondos='Preset patterns', color='Color', vista='Preview',
               aplicar='Apply', cerrar='Close',
               names=['(None)', 'Gray 25%', 'Gray 50%', 'Gray 75%', 'Bricks',
                      'Diamonds', 'Checkerboard', 'Grid', 'Dots', 'Diagonal',
                      'Double diagonal', 'Lines', 'Stripes', 'Basket',
                      'Crosses', 'Grass', 'Red and green', 'Green bricks',
                      'Tartan', 'Black']),
}

# '0' black '1' red '2' green '3' white (QMac's order)
PRESETS = [
    ["33333333"] * 8,
    ["30303030", "33333333", "03030303", "33333333", "30303030", "33333333",
     "03030303", "33333333"],
    ["03030303", "30303030"] * 4,
    ["03030303", "00000000", "30303030", "00000000", "03030303", "00000000",
     "30303030", "00000000"],
    ["11131111"] * 3 + ["33333333"] + ["11111311"] * 3 + ["33333333"],
    ["33300333", "33033033", "30333303", "03333330", "03333330", "30333303",
     "33033033", "33300333"],
    ["00003333"] * 4 + ["33330000"] * 4,
    ["00000000"] + ["03333333"] * 7,
    ["03333333", "33333333", "33333333", "33333333", "33330333", "33333333",
     "33333333", "33333333"],
    ["03333333", "30333333", "33033333", "33303333", "33330333", "33333033",
     "33333303", "33333330"],
    ["03330333", "30333033", "33033303", "33303330"] * 2,
    ["00000000", "33333333", "33333333", "33333333"] * 2,
    ["03030303"] * 8,
    ["00330033", "00330033", "33003300", "33003300"] * 2,
    ["33033033", "33033033", "00000000", "33033033", "33033033", "33033033",
     "00000000", "33033033"],
    ["22222222", "22022222", "22222222", "22222022", "22222222", "20222222",
     "22222222", "22222202"],
    ["12121212", "21212121"] * 4,
    ["22232222"] * 3 + ["33333333"] + ["22222322"] * 3 + ["33333333"],
    ["11111111", "10201020", "11111111", "20202020", "11111111", "10201020",
     "11111111", "02020202"],
    ["00000000"] * 8,
]
GEM = {'0': 1, '1': 2, '2': 3, '3': 0}     # QMac colour -> GEM colour index

G_BOX, G_STRING, G_BUTTON, G_BOXCHAR = 20, 28, 26, 27
OUTLINED, SELECTED = 0x10, 0x01
DW, DH = 316, 206


def main():
    lang, out = sys.argv[1], sys.argv[2]
    t = TEXTS[lang]
    objs = []          # [type, flags, state, spec, x, y, w, h]  (spec: int or str)

    def add(typ, spec, x, y, w, h, state=0):
        objs.append([typ, 0, state, spec, x, y, w, h])
        return len(objs) - 1

    add(G_BOX, 0x00021100, 0, 0, DW, DH)                            # 0 root
    for r in range(8):                                              # 1..64
        for c in range(8):
            add(G_BOX, 0x00011170, 10 + c * 14, 22 + r * 14, 15, 15)
    for i, c in enumerate((1, 2, 3, 0)):                            # 65..68
        add(G_BOX, 0x00011170 + c, 10 + i * 28, 156, 24, 22)
    add(G_BOX, 0x00011100, 140, 22, 160, 93)                        # 69
    for i in range(7):                                              # 70..76
        add(G_STRING, 'name', 141, 23 + i * 13, 150, 13)
    # the scroll bar like the one of a window: arrows (the gadget characters
    # 1 and 2 of the system font), a dotted track and a white slider
    add(G_BOXCHAR, 0x01011100, 301, 22, 13, 13)                     # 77 up
    add(G_BOXCHAR, 0x02011100, 301, 102, 13, 13)                    # 78 down
    add(G_BOX, 0x00011141, 301, 35, 13, 67)                         # 79 track
    add(G_BOX, 0x00011100, 301, 35, 13, 67 * 7 // len(PRESETS))     # 80 slider
    add(G_BOX, 0x00011100, 243, 133, 58, 42)                        # 81
    add(G_BUTTON, 'aplicar', 100, 182, 90, 20)                      # 82
    add(G_BUTTON, 'cerrar', 200, 182, 90, 20)                       # 83
    add(G_STRING, 'trama', 10, 6, 100, 10)                          # 84
    add(G_STRING, 'fondos', 140, 6, 150, 10)                        # 85
    add(G_STRING, 'color', 10, 140, 60, 10)                         # 86
    add(G_STRING, 'vista', 244, 120, 60, 10)                        # 87
    n = len(objs)
    strs = {'aplicar': t['aplicar'],
            'cerrar': t['cerrar'], 'trama': t['trama'],
            'fondos': t['fondos'], 'color': t['color'], 'vista': t['vista'],
            'empty': ''}
    L = ['; generated by tools/mkfondo.py (%s) - do not edit' % lang,
         'NOBJ            equ     %d' % n,
         'DLG_W           equ     %d' % DW, 'DLG_H           equ     %d' % DH,
         'tree:']
    for i, (typ, fl, st, spec, x, y, w, h) in enumerate(objs):
        nxt = i + 1 if 0 < i < n - 1 else (-1 if i == 0 else 0)
        head, tail = (1, n - 1) if i == 0 else (-1, -1)
        if i == n - 1:
            fl |= 0x20                                          # LASTOB
        if isinstance(spec, str):
            sp = 'str_%s-app_base' % ('empty' if spec == 'name' else spec)
        else:
            sp = '$%08X' % spec
        L.append('        dc.w    %d,%d,%d,%d,$%04X,$%04X' % (
            nxt, head, tail, typ, fl, st))
        L.append('        dc.l    %s' % sp)
        L.append('        dc.w    %d,%d,%d,%d' % (x, y, w, h))
    for k, v in strs.items():
        L.append('str_%s: dc.b "%s",0' % (k, v))
    L.append('str_title: dc.b "%s",0' % t['title'])
    L.append('        even')
    for i, nm in enumerate(t['names']):
        L.append('nm%d: dc.b "%s",0' % (i, nm))
    L.append('        even')
    L.append('NPRE            equ     %d' % len(PRESETS))
    L.append('name_offs:')
    for i in range(len(PRESETS)):
        L.append('        dc.l    nm%d-app_base' % i)
    L.append('presets:                       ; 8 words each, 2 bits per pixel')
    for p in PRESETS:
        words = []
        for row in p:
            v = 0
            for ch in row:
                v = v << 2 | GEM[ch]
            words.append('$%04X' % v)
        L.append('        dc.w    ' + ','.join(words))
    open(out, 'w').write('\n'.join(L) + '\n')


main()
