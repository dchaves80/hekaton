# nginx

Para administrar el nginx instalado en este servidor: dominios, proxys reversos, carpetas, redirecciones
y certificados. Se entra con `n` en la portada. Docker no es necesario.

Leer no pide permisos. Para cambiar algo hace falta ser root o tener sudo: Hekaton lo pide en ese momento.

## Cómo se organiza

Cada **namespace** es un proyecto, con sus dominios y sus destinos:

    /etc/nginx/hekaton/
      tienda/
        _destinos.conf          a dónde se puede mandar: web, api…
        tienda.ejemplo.com.conf un archivo por dominio
        viejo.ejemplo.com.conf.apagado

Un solo archivo, `zz-hekaton.conf`, los carga a todos. Va en `sites-enabled` o en `conf.d`, y se llama así
para ser el último: de esa forma no cambia qué sitio atiende los dominios desconocidos.

Lo que ya tenías aparece en **sin asignar** y sigue funcionando igual. Con `a` lo asignás a un namespace
cuando quieras, y con `a` también vuelve a donde estaba. Asignar mueve el archivo sin cambiarle el texto.

## Crear un dominio

1. `n` en la portada de nginx crea el namespace.
2. Adentro, `n` crea el dominio y pregunta a dónde va:

| Opción | Para qué |
|---|---|
| Un destino | una aplicación: un contenedor de Docker, o una dirección como `127.0.0.1:3000` |
| Una carpeta | archivos; "una sola página" es para React, Vue y parecidos |
| Redirigir | mandar a otra dirección |
| Líneas de nginx | cualquier otra cosa, escrita a mano |

3. Se elige el https y se revisa con `x`.

nginx corre fuera de Docker: el contenedor tiene que publicar su puerto. Si no lo hace, Hekaton ofrece
abrir su configuración para publicarlo.

## Cambiar un dominio

`e` abre cualquier dominio en un formulario, también los escritos a mano y sin asignarlos antes. Hay dos:

**Por partes**, para los escritos a mano. Muestra todo lo que tiene el dominio, con su nombre en castellano y
la directiva de nginx al lado: nombres, puertos, certificado, rutas, cabeceras, tiempos, límites.

| Tecla | Acción |
|---|---|
| `enter` | cambiar el valor, o abrir una ruta para ver lo que tiene adentro |
| `n` | agregar: otro dominio, una ruta, https, websockets y unas 50 cosas más; con `/` se busca |
| `d` | quitar |
| `c` | copiar una ruta |
| `u` | deshacer, paso a paso |
| `v` | ver cómo queda |
| `x` | revisar y aplicar |

Solo se toca el pedazo que cambiás: el resto del archivo, con sus comentarios, queda igual. Al agregar,
cambiar o quitar un dominio se puede hacer en todos los bloques del sitio a la vez (http y https), y se
actualizan las redirecciones que deja `certbot`. Si el certificado no cubre el dominio nuevo, ofrece pedirlo.

**Corto**, para los creados con Hekaton: rutas, https, subida y espera máximas, websockets y líneas extra.
En el menú del dominio, `Editar todas sus partes` lo abre con el otro formulario, y `Pasar al formulario
corto` hace el camino inverso si el archivo no usa nada fuera de lo común.

`Editar como texto` sigue estando, y hace falta para los bloques raros: lua, o un `if` nuevo.

## Qué pasa al aplicar

1. Se muestran los cambios, con las claves tapadas.
2. Se guarda una copia, se escribe y nginx prueba la configuración.
3. Si la acepta, se recarga sin cortar conexiones. Si no, **todo vuelve a como estaba** y se muestra el error;
   lo escrito se puede seguir editando o queda como borrador.

Si otra persona cambió el archivo mientras lo editabas, no lo pisa. Si nginx está detenido, el cambio se
prueba igual y empieza a regir cuando arranque.

`h` muestra el historial de cada archivo: quién, cuándo, qué cambió, y `x` para volver a una versión. También
recupera los borrados. Queda en `/var/lib/hekaton/nginx`, compartido por quienes administran el servidor.

## Https

| Opción | Qué hace |
|---|---|
| Let's Encrypt | lo pide con `certbot`, gratis; se renueva solo |
| El de otro sitio | usa uno que ya está en el servidor |
| Mis archivos | certificado y clave, con su ruta |

Para Let's Encrypt hacen falta `certbot`, que el dominio apunte a este servidor y el puerto 80 abierto a
internet. Si el pedido falla, el dominio queda andando sin https y se puede reintentar.

La renovación la hace el temporizador de `certbot`, no Hekaton. La columna HTTPS muestra los días que faltan:
si baja de 15, algo no está renovando.

## Estados

| Estado | Qué significa |
|---|---|
| anda | el destino acepta conexiones |
| destino caído · 1 de 3 caídos | nadie escucha en esa dirección |
| falta certificado | pide https, pero todavía no lo tiene |
| cert. vencido · vence pronto | vencido, o con menos de 15 días |
| cert. de otro | el certificado no corresponde a ese dominio |
| apagado | la configuración se conserva, pero no atiende |

`p`, en el menú de un dominio, le pide la página a este nginx y cuenta qué contestó.

## Qué no hace

- No instala nginx ni `certbot`.
- No maneja nginx adentro de un contenedor ni en otro servidor.
- El formulario corto solo usa los puertos 80 y 443. Para los demás está el de partes.
- No pide certificados con comodín (`*.ejemplo.com`): se hacen con `certbot` por DNS y se eligen sus archivos.
- Al borrar un dominio no borra su certificado.

[← Índice](../README.md)
