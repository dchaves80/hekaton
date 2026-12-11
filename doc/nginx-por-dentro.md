# nginx por dentro

Para quien vaya a cambiar el código. Cómo se usa está en [nginx](nginx.md).

## El recorrido

    archivos de /etc/nginx → nginx.awk → filas → nginx.jq → JSON → pantallas
                                                                      ↓
    archivos de /etc/nginx ← ng_tx ← plan ← revisar cambios ← copia editada

## Leer

`nginx.awk` es el único que entiende la sintaxis de nginx. Tiene dos modos:

- **Índice** (el normal): una fila por bloque `server`, ruta, upstream o include. Con eso `ng_scan` arma
  `$TMP/ng.json`, la lista de sitios.
- **Volcado** (`-v volcado=1`): todas las directivas, anidadas. Con `-v pos=1` suma dónde empieza y termina
  cada una. Lo usa el formulario por partes.

Las columnas se cuentan en bytes, por eso awk corre siempre con `LC_ALL=C` (`ng_awk`). Los bloques de lua se
saltean enteros. Un archivo con llaves o comillas sin cerrar sale marcado con una fila `E`, y se edita solo
como texto.

## Escribir

Nada escribe en `/etc/nginx` por su cuenta. Las pantallas arman un plan (`plan_new`, `plan_poner`, `plan`) y
`ng_run` lo ejecuta con `ng_tx`, como root:

1. Guarda una copia de cada archivo que va a tocar.
2. Comprueba que nadie lo haya cambiado desde que se leyó.
3. Escribe, corre `nginx -t` y recarga, si nginx está andando.
4. Si algo falla, restaura todo y devuelve por qué:

| Código | Qué pasó |
|---|---|
| 1 | no se pudo escribir |
| 3 | nginx no acepta el cambio |
| 4 | falló la recarga |
| 5 | la configuración ya estaba rota antes |
| 6 | el archivo cambió mientras se editaba |

Si sale bien, guarda la versión en `/var/lib/hekaton/nginx`. También guarda la que había, si alguien la cambió
por fuera de Hekaton.

## Los dos formularios

**Corto** (`nginx_ui.sh`). El archivo se genera entero desde una ficha JSON, que queda en el primer renglón:
`# hekaton {…}`, junto con una huella del contenido. Si la huella no coincide, alguien lo cambió a mano y se
abre por partes. `convertir`, en `nginx.jq`, hace el camino inverso: de un archivo a su ficha.

**Por partes** (`nginx_partes.sh`). No genera el archivo, lo opera:

1. Trabaja sobre una copia, `$W`, y la lee con `np_leer` a un JSON (`$NJ`) con la posición de cada parte.
2. Cada cambio es un solo reemplazo entre dos posiciones, hecho por `nginx_ed.awk`.
3. `np_ed` vuelve a leer y cuenta las partes. Si no son las esperadas, deshace: así un valor como
   `50m; } server {` no puede romper el archivo.
4. `np_paso` guarda la copia anterior, para `u`.
5. `np_aplicar` muestra la diferencia y la pasa a `ng_tx`.

Los números de las partes cambian en cada lectura: después de un cambio hay que volver a buscarlas.

### Agregar una directiva al catálogo

Una entrada en `NP_CAT`, `directiva|lugares|tipo|ejemplo`, y su nombre y ayuda con `np_def`.

- **Lugares:** `s` server, `l` location, `i` if, `u` upstream, `*` todos.
- **Tipo:** `t` un valor; `o` sí o no; `p` nombre y valor; `li`, `v` sin valor; `+` tiene su propia función.

Las que empiezan con `+` no son directivas sino acciones, y se atienden en `np_agregar`.

## Let's Encrypt

Se pide al aplicar, en dos tiempos, porque nginx no arranca con un certificado que no existe:

1. Aplica el cambio sin https, con la ruta `/.well-known/acme-challenge/`.
2. Pide el certificado con `certbot` (`ng_le`).
3. Aplica de nuevo, ya con https. Si el pedido falló, queda lo del paso 1 y se puede reintentar.

Si el certificado lo comparte otro archivo, pide uno aparte, terminado en `-hekaton`, para no cambiar el ajeno.

[← Índice](../README.md)
