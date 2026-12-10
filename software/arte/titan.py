#!/usr/bin/env python3
"""Dibuja al hecatónquiro de la portada y escribe lib/titan.sh.

Cada celda es un carácter braille (2x4 puntos). Las celdas llevan el número de su
zona (cuerpo, visor, núcleo, cada brazo, cada mundo) y la terminal le pone color.
Uso: python3 arte/titan.py   (necesita pillow y numpy; el programa no)
"""
import math
import pathlib
import numpy as np
from PIL import Image, ImageDraw

SS = 8  # sobremuestreo
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 + 1 / 32
# zonas: 0 brazos del fondo · 1-3 cuerpo · 4 visor · 5 núcleo · 6+4k..9+4k brazo k por tramos · 30+k mundo k
GHOST, BODY, VISOR, CORE, ARM, ORB = 0, 1, 4, 5, 6, 30


class Lienzo:
    def __init__(s, w, h):
        s.w, s.h = w, h
        s.v = np.zeros((h, w)); s.z = np.zeros((h, w), int)

    def mask(s, f):
        im = Image.new('L', (s.w * SS, s.h * SS)); f(ImageDraw.Draw(im))
        return np.asarray(im, float).reshape(s.h, SS, s.w, SS).mean((1, 3)) / 255

    def put(s, f, val, zona, umbral=.42):
        m = s.mask(f) > umbral
        val = val if isinstance(val, np.ndarray) else np.full((s.h, s.w), val)
        s.v[m] = val[m]
        if zona is not None:
            s.z[m] = (zona if isinstance(zona, np.ndarray) else np.full((s.h, s.w), zona))[m]


def sc(p): return [(x * SS, y * SS) for x, y in p]


def poly(p, o=0):
    def f(d):
        d.polygon(sc(p), fill=255)
        if o: d.line(sc(p + p[:2]), fill=255, width=int(o * 2 * SS), joint='curve')
    return f


def line(p, w):
    def f(d):
        d.line(sc(p), fill=255, width=max(1, int(w * SS)), joint='curve')
        for x, y in p:
            r = w / 2; d.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], fill=255)
    return f


def disc(x, y, r, ry=None):
    ry = ry or r
    return lambda d: d.ellipse([(x - r) * SS, (y - ry) * SS, (x + r) * SS, (y + ry) * SS], fill=255)


def icono(L, k, x, y, r, z):
    """un dibujo por mundo, en coordenadas de -1 a 1"""
    P = lambda *q: [(x + a * r, y + b * r) for a, b in q]
    t = max(1.05, r * .13)
    on = lambda f, v=1.: L.put(f, v, z)
    if k == 0:    # contenedores: la ballena con su carga
        on(poly(P((-.72, .02), (.42, .02), (.6, -.3), (.8, -.3), (.62, .1), (.42, .46), (-.4, .46), (-.66, .3))))
        on(disc(x - .45 * r, y + .18 * r, t * .55), 0)
        for a, b in ((-.5, -.2), (-.18, -.2), (.14, -.2), (-.18, -.52)):
            on(poly(P((a - .11, b - .11), (a + .11, b - .11), (a + .11, b + .11), (a - .11, b + .11))))
    elif k == 1:  # imágenes: capas apiladas
        on(poly(P((0, -.68), (.66, -.34), (0, 0), (-.66, -.34))))
        for c in (.02, .34): on(line(P((-.6, c - .04), (0, c + .28), (.6, c - .04)), t * 1.15))
    elif k == 2:  # docker hub: el globo
        for e in (.66, .27):
            on(lambda d, e=e: d.ellipse([(x - e * r) * SS, (y - .66 * r) * SS, (x + e * r) * SS, (y + .66 * r) * SS], outline=255, width=int(t * SS)))
        on(line(P((-.64, 0), (.64, 0)), t))
    elif k == 3:  # registrys: rack de servidores
        for c in (-.44, 0, .44):
            on(poly(P((-.6, c - .16), (.6, c - .16), (.6, c + .16), (-.6, c + .16))))
            on(disc(x + .38 * r, y + c * r, t * .5), 0)
    elif k == 4:  # gitea: la taza de té
        on(poly(P((-.62, -.12), (.34, -.12), (.26, .4), (.08, .56), (-.36, .56), (-.54, .4))))
        on(line(P((.36, .0), (.64, .04), (.6, .3), (.28, .34)), t))
        for a in (-.36, -.02): on(line(P((a, -.34), (a + .12, -.5), (a, -.68)), t * .9))
    else:         # github: el gato
        on(disc(x, y + .12 * r, .68 * r, .5 * r))
        for m in (-1, 1): on(poly(P((m * .66, .1), (m * .6, -.64), (m * .12, -.3))))
        for m in (-1, 1): on(disc(x + m * .32 * r, y + .12 * r, t * .8, t * 1.05), 0)


def titan(cols, filas, g):
    w, h = cols * 2, filas * 4; L = Lienzo(w, h); cx = w / 2
    yy, xx = np.mgrid[0:h, 0:w]
    S = g['s']; Y = g['y']  # escala del cuerpo y altura de los hombros
    X = lambda m, a: cx + m * a * S
    T = lambda b: Y + b * S
    # 94 brazos en abanico: 47 por lado, en tres capas
    for m in (-1, 1):
        for i in range(47):
            a = math.radians(-82 + 150 * i / 46); rr = (1, .84, .68)[i % 3]
            ex, ey = cx + m * math.cos(a) * g['rx'] * rr, T(6) + math.sin(a) * g['ry'] * rr
            mx, my = (cx * 1.2 + ex) / 2.2, (T(6) * 1.2 + ey) / 2.2 - 2 * S
            b = g['fondo']  # el brazo asoma recién lejos del cuerpo; cerca se juntarían todos
            L.put(line([(mx + (ex - mx) * b, my + (ey - my) * b), (ex, ey)], .75), 1., GHOST, .36)
            L.put(disc(ex, ey, 1.15), 1., GHOST)
    # cabezas del fondo
    for m in (-1, 1):
        for a, b, r in ((21, -13, 5.4), (12, -20, 6)):
            L.put(disc(X(m, a), T(b), (r + 1.4) * S), 0, GHOST); L.put(disc(X(m, a), T(b), r * S, r * 1.2 * S), .42, GHOST)
            L.put(line([(X(m, a - 2.6), T(b)), (X(m, a + 2.6), T(b))], 1.1), 1., GHOST)
    # brazos principales
    for k, (hom, codo, mano, orbe) in enumerate(g['brazos'] + g['brazos']):
        m = -1 if k < 3 else 1
        p = [(X(m, hom[0]), T(hom[1])), (cx + m * codo[0], codo[1]), (cx + m * mano[0], mano[1])]
        L.put(line(p, g['ga'] + 2.6), 0, None)
        o = np.array(p[0]); largo = math.dist(p[0], p[2])
        seg = np.clip((np.hypot(xx - o[0], yy - o[1]) / largo * 4).astype(int), 0, 3) + ARM + 4 * k
        L.put(line(p, g['ga']), .55, seg); L.put(line([(a, b - g['ga'] * .28) for a, b in p], g['ga'] * .45), 1., seg)
        L.put(disc(*p[1], g['ga'] * .78), 1., seg); L.put(disc(*p[1], g['ga'] * .3), 0, None)
        ox, oy = cx + m * orbe[0], orbe[1]; R = g['ro']
        L.put(disc(ox, oy, R + 1.6), 0, None)
        L.put(disc(ox, oy, R), 1., ORB + k); L.put(disc(ox, oy, R - 1.15), 0, ORB + k)
        icono(L, k, ox, oy, R, ORB + k)
        # dedos que sostienen el mundo
        a0 = math.atan2(p[2][1] - oy, p[2][0] - ox)
        for da in (-.75, -.25, .25, .75):
            q = [(ox + math.cos(a0 + da) * (R + e), oy + math.sin(a0 + da) * (R + e)) for e in (.6, 3.2)]
            L.put(line([p[2], q[1], q[0]], 1.3), 1., ARM + 4 * k + 3)
    # cuerpo: más claro arriba, se apaga hacia la cintura
    tercio = BODY + np.clip(((yy - T(-30)) / (T(50) - T(-30)) * 3).astype(int), 0, 2)
    luz = np.clip(.86 - np.abs(xx - cx + 5 * S) / (46 * S) - (yy - T(0)) / (95 * S), .16, .8)
    Q = lambda *q: [(X(1, a), T(b)) for a, b in q] + [(X(-1, a), T(b)) for a, b in reversed(q)]
    torso = Q((7, -5), (20, -3), (25, 5), (21, 20), (14, 33), (13, 60))
    L.put(poly(torso, 2.2), 0, None); L.put(poly(torso), 1., tercio)
    L.put(poly(Q((6, -4), (19, -2), (23.4, 5), (19.6, 19), (12.6, 32), (11.6, 60))), luz, tercio)
    for m in (-1, 1):  # hombreras, pectorales y abdomen
        L.put(poly([(X(m, 13), T(-6)), (X(m, 26), T(-5)), (X(m, 31), T(4)), (X(m, 26), T(10)), (X(m, 18), T(3))], 1.2), 0, None)
        L.put(poly([(X(m, 13), T(-6)), (X(m, 26), T(-5)), (X(m, 31), T(4)), (X(m, 26), T(10)), (X(m, 18), T(3))]), .95, tercio)
        L.put(line([(X(m, 16), T(-2.4)), (X(m, 25), T(-1.6)), (X(m, 28), T(4))], 1.), 0, None)
        L.put(line([(X(m, 19), T(19)), (X(m, 7), T(20)), (X(m, 4), T(14))], 1.2), 0, None)
        L.put(line([(X(m, 4), T(26)), (X(m, 11), T(25))], 1.1), 0, None); L.put(line([(X(m, 4), T(33)), (X(m, 10), T(32))], 1.1), 0, None)
    L.put(line([(cx, T(22)), (cx, T(60))], 1.), 0, None)
    L.put(disc(cx, T(11), 7 * S), 0, None); L.put(disc(cx, T(11), 5.6 * S), 1., CORE); L.put(disc(cx, T(11), 3.9 * S), 0, CORE); L.put(disc(cx, T(11), 2.4 * S), 1., CORE)
    # cabeza: casco con cresta y visor
    L.put(poly(Q((5, -10), (5, 0))), .5, tercio)
    casco = Q((0, -33), (7, -30), (10.5, -22), (9.5, -12), (4.5, -6))
    L.put(poly(casco, 2.2), 0, None); L.put(poly(casco), 1., tercio)
    L.put(poly(Q((0, -31), (6, -28.5), (9, -22), (8, -12.6), (4, -7.6))), np.clip(luz + .02, 0, .75), tercio)
    for m in (-1, 1): L.put(poly([(X(m, 8), T(-25)), (X(m, 17), T(-39)), (X(m, 11.4), T(-20))], 1.), 0, None); L.put(poly([(X(m, 8), T(-25)), (X(m, 17), T(-39)), (X(m, 11.4), T(-20))]), 1., tercio)
    L.put(line([(cx, T(-34)), (cx, T(-25))], 1.4), 0, None)
    vis = Q((0, -20.5), (9, -22.5), (8.6, -17), (3, -15.2))
    L.put(poly(vis, 1.3), 0, None); L.put(poly(vis), 1., VISOR)
    for b in (-11.6, -9): L.put(line([(X(-1, 2.6), T(b)), (X(1, 2.6), T(b))], .9), 0, None)
    return L


def celdas(L):
    on = L.v > np.tile(BAYER, (L.h // 4 + 1, L.w // 4 + 1))[:L.h, :L.w]
    bits = np.array([[1, 8], [2, 16], [4, 32], [64, 128]]); out = []
    for r in range(0, L.h, 4):
        fila, ult = '', None
        for c in range(0, L.w, 2):
            o = on[r:r + 4, c:c + 2]
            if not o.any(): fila += ' '; continue
            z = int(np.bincount(L.z[r:r + 4, c:c + 2][o]).argmax())
            if z != ult: fila += '${P[%d]}' % z; ult = z
            fila += chr(0x2800 + int(bits[o].sum()))
        out.append(fila)
    return out


GRANDE = dict(s=1.0, y=47, rx=57, ry=47, ga=5, ro=10.5, fondo=0, brazos=[
    ((25, -1), (39, 39), (43, 25), (46, 12)), ((26, 5), (38, 60), (44, 58), (49, 46)), ((21, 14), (31, 76), (42, 86), (49, 80))])
CHICO = dict(s=.62, y=24, rx=44, ry=25, ga=3, ro=7.6, fondo=.45, brazos=[
    ((25, -1), (25, 17), (28, 13), (37, 8.5)), ((26, 5), (23, 31), (28, 30), (37, 26)), ((21, 14), (19, 41), (27, 45), (37, 43.5))])

if __name__ == '__main__':
    sal = ['# shellcheck shell=bash', '# Generado por arte/titan.py: no editar a mano. P = color de cada zona.', '']
    for n, c, f, g in (('grande', 60, 26, GRANDE), ('chico', 46, 13, CHICO)):
        sal += [f'titan_{n}() {{ WH_W={c} WH=('] + [f'"{x}"' for x in celdas(titan(c, f, g))] + [') ; }', '']
    (pathlib.Path(__file__).resolve().parent.parent / 'lib' / 'titan.sh').write_text('\n'.join(sal), encoding='utf8')
