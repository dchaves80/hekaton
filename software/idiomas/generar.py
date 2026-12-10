#!/usr/bin/env python3
"""Arma lib/en/ a partir de lib/ y de idiomas/en.txt.

El código fuente está en español. Esto separa cada archivo en código y textos, y
cambia solo los textos. Falla si aparece un texto que no está en el diccionario ni en
iguales.txt (los que no se traducen: rutas, filtros, nombres propios).

  python3 idiomas/generar.py            genera lib/en/
  python3 idiomas/generar.py --faltan   lista los textos sin traducir
"""
import pathlib
import re
import sys

RAIZ = pathlib.Path(__file__).resolve().parent.parent
LETRAS = re.compile(r'[^\W\d_]{2,}')


class Lector:
    """Recorre bash y llama a f(tipo, texto) con cada trozo; lo que f devuelve es la salida.
    tipos: codigo, palabra (sin comillas), texto (entre comillas)"""

    def __init__(s, src, f): s.t, s.i, s.f, s.out = src, 0, f, []

    def emit(s, tipo, x):
        if x: s.out.append(s.f(tipo, x))

    def codigo(s, cierre=None):
        t, n, prof, casos, pal = s.t, len(s.t), 0, 0, ''
        while s.i < n:
            c = t[s.i]
            if c.isalpha() or (pal and (c.isalnum() or c in '-_.')): pal += c; s.i += 1; continue
            if pal:
                casos += (pal == 'case') - (pal == 'esac'); s.emit('palabra', pal); pal = ''
            if cierre and c == cierre and prof == 0 and not casos: return
            if c == '#' and (s.i == 0 or t[s.i - 1] in ' \t\n;'):
                j = t.find('\n', s.i); j = n if j < 0 else j
                s.emit('codigo', t[s.i:j]); s.i = j
            elif c == '\\': s.emit('codigo', t[s.i:s.i + 2]); s.i += 2
            elif t.startswith("$'", s.i):
                j = s.i + 2
                while t[j] != "'": j += 2 if t[j] == '\\' else 1
                s.emit('codigo', t[s.i:j + 1]); s.i = j + 1
            elif c == "'":
                j = t.index("'", s.i + 1); s.emit('codigo', "'"); s.simple(t[s.i + 1:j]); s.emit('codigo', "'"); s.i = j + 1
            elif c == '"': s.doble()
            elif t.startswith('${', s.i): j = s.llave(s.i); s.emit('codigo', t[s.i:j]); s.i = j
            elif c == '$' and re.match(r'\$\w+', t[s.i:]): m = re.match(r'\$\w+', t[s.i:])[0]; s.emit('codigo', m); s.i += len(m)
            else:
                if c == '(': prof += 1
                elif c == ')' and prof: prof -= 1
                s.emit('codigo', c); s.i += 1
        s.emit('palabra', pal)

    def llave(s, j):  # fin de ${...}
        p = 0
        while True:
            c = s.t[j]
            if c == '\\': j += 2; continue
            p += (c == '{') - (c == '}'); j += 1
            if p == 0 and c == '}': return j

    def doble(s):
        t = s.t; s.emit('codigo', '"'); s.i += 1; b = ''
        while t[s.i] != '"':
            if t[s.i] == '\\': b += t[s.i:s.i + 2]; s.i += 2
            elif t.startswith('$(', s.i):
                s.emit('texto', b); b = ''; s.emit('codigo', '$('); s.i += 2; s.codigo(')'); s.emit('codigo', ')'); s.i += 1
            elif t.startswith('${', s.i): j = s.llave(s.i); b += t[s.i:j]; s.i = j
            else: b += t[s.i]; s.i += 1
        s.emit('texto', b); s.emit('codigo', '"'); s.i += 1

    def simple(s, x):  # con comillas dobles adentro es un programa de jq o awk: se miran sus textos
        if '"' not in x: s.emit('texto', x); return
        s.jq(x, 0, None)

    def jq(s, x, i, cierre):
        p, b = 0, ''
        while i < len(x):
            c = x[i]
            if cierre and c == cierre and p == 0: s.emit('codigo', b); return i
            if c == '"':
                s.emit('codigo', b + '"'); b = ''; i += 1; q = ''
                while i < len(x) and x[i] != '"':
                    if x.startswith('\\(', i):
                        s.emit('texto', q); q = ''; s.emit('codigo', '\\('); i = s.jq(x, i + 2, ')'); s.emit('codigo', ')'); i += 1
                    elif x[i] == '\\': q += x[i:i + 2]; i += 2
                    else: q += x[i]; i += 1
                s.emit('texto', q)
                if i < len(x): s.emit('codigo', '"')
                i += 1; continue
            p += (c == '(') - (c == ')'); b += c; i += 1
        s.emit('codigo', b); return i


def pasar(src, f):
    l = Lector(src, f); l.codigo(); return ''.join(l.out)


def diccionario():
    textos, palabras = {}, {}
    for l in (RAIZ / 'idiomas/en.txt').read_text(encoding='utf8').split('\n'):
        if ' => ' not in l or l.startswith('# '): continue
        k, v = l.split(' => ')
        for q in '\'"`\\':  # romperían las comillas del código
            if v.count(q) != k.count(q): sys.exit(f'comilla o barra de más en: {l}\nusá ’ “ ”')
        if k.startswith('palabra: '): palabras[k[9:]] = v
        else: textos[k.strip()] = v.strip()
    return textos, palabras


def main():
    textos, palabras = diccionario(); faltan, usados = {}, set()
    f = RAIZ / 'idiomas/iguales.txt'; iguales = set(f.read_text(encoding='utf8').split('\n')) if f.exists() else set()
    (RAIZ / 'lib/en').mkdir(exist_ok=True)
    for p in sorted((RAIZ / 'lib').glob('*.sh')):
        if p.name in ('titan.sh', 'theme.sh'): continue
        src = p.read_text(encoding='utf8')
        assert pasar(src, lambda _, x: x) == src, p
        for w in palabras:  # una palabra del diccionario no puede ser también una variable
            if re.search(rf'\$\{{?{w}\b|(?:^|[ ;(]){w}=', src, re.M): sys.exit(f'{p.name}: {w} es una variable')

        def uno(x):
            k = x.strip()
            if k in textos: usados.add(k); return x.replace(k, textos[k], 1) if k else x
            if LETRAS.search(re.sub(r'\$\{[^}]*\}|\$\w+|\\.', ' ', k)) and k not in iguales: faltan.setdefault(k, p.name)
            return x

        def f(tipo, x):
            if tipo == 'palabra' and x in palabras: usados.add('palabra: ' + x); return palabras[x]
            if tipo == 'texto': return '\n'.join(map(uno, x.split('\n')))
            if x.startswith('${') and x in textos: usados.add(x); return textos[x]
            m = re.fullmatch(r'(\$\{[^:]*:-)([^}$]+)\}', x)  # ${VAR:-texto}
            return m[1] + uno(m[2]) + '}' if m else x
        out = pasar(src, f).replace('\n', f'\n# GENERADO por idiomas/generar.py desde lib/{p.name}: no editar a mano\n', 1)
        (RAIZ / 'lib/en' / p.name).write_text(out, encoding='utf8')
    if '--faltan' in sys.argv: print('\n'.join(faltan)); return
    for k in (set(textos) | {'palabra: ' + x for x in palabras}) - usados: print('ya no se usa:', k)
    if faltan: sys.exit('sin traducir:\n' + '\n'.join(f'  {v}: {k}' for k, v in faltan.items()))
    print('lib/en al día')


if __name__ == '__main__': main()
