# Despliegues

Cada contenedor tiene un historial de revisiones. Una revisión guarda su configuración completa:
imagen, puertos, variables, volúmenes, redes, límites y todo lo demás. Se puede cambiar algo,
desplegarlo, volver atrás y volver adelante.

En **Contenedores**: `c` abre la configuración, `h` el historial y `H` la lista de todos los
historiales, incluso de contenedores que ya no existen. En **Imágenes**, `m` en el menú de acciones
crea un contenedor nuevo desde esta misma pantalla.

## Cambiar la configuración

| Tecla | Acción |
|-------|--------|
| `enter` | cambiar la línea elegida |
| `n` | agregar puerto, variable, volumen, red o etiqueta |
| `d` | quitar |
| `p` | descargar la versión más nueva de la imagen |
| `M` | editar el manifiesto completo (JSON) en tu editor |
| `c` | ver qué cambió |
| `x` | desplegar |

Nada cambia hasta desplegar. Lo modificado queda marcado con `●`.

## Qué pasa al desplegar

1. Se crea el contenedor nuevo, sin arrancarlo. Si la configuración está mal o el puerto lo usa
   otro contenedor, termina acá: el que está en marcha ni se entera.
2. Si los dos pueden convivir, el nuevo arranca al lado del actual. Si comparten un puerto, una IP
   fija o un volumen con escritura, primero se detiene el actual y hay un corte breve. La
   confirmación avisa cuál de los dos casos es.
3. Se espera a que el nuevo ande: que su healthcheck dé bien o, si no tiene, que siga en pie 8
   segundos.
4. Si anda, toma el nombre y el anterior queda **detenido, sin borrar**, como `nombre.r1`. Si no
   anda, se detiene y **vuelve solo el anterior**. Se muestran las últimas líneas de sus logs.

El anterior se detiene en vez de pausarse porque un contenedor pausado sigue ocupando el puerto.
También se le saca el reinicio automático, para que no vuelva solo al reiniciar el equipo; si se
vuelve a esa revisión, se le repone.

## Historial

| Tecla | Acción |
|-------|--------|
| `b` / `f` | ir a la revisión anterior / siguiente que haya andado |
| `enter` | usar esa revisión, compararla, ver sus logs… |
| `e` | cambiar la configuración a partir de esa revisión |
| `c` | qué cambió respecto de la revisión de la que salió |
| `v` | ver el manifiesto |
| `n` | escribir una nota |
| `d` | borrar el contenedor detenido, o la revisión entera |

- Volver a una revisión usa su contenedor detenido. Si lo borraste, se crea de nuevo con la misma
  imagen de entonces, aunque la etiqueta (`latest`) ahora apunte a otra.
- Los cambios hechos por fuera de Hekaton (`docker update`, otra herramienta) se detectan al abrir
  la configuración o el historial, y quedan como una revisión más.

## Para tener en cuenta

- Lo escrito adentro del contenedor, fuera de los volúmenes, no pasa al nuevo. Los volúmenes sin
  nombre sí se conservan.
- **Volver atrás no deshace los datos.** Si una versión nueva de una base cambió el formato de su
  volumen, la revisión vieja puede no entenderlo.
- Las revisiones incluyen las variables tal cual, también las que son contraseñas. Se guardan en
  `~/.config/hekaton/despliegues/`, con permisos para que solo las lea tu usuario.
- En contenedores de Docker Compose funciona, pero el próximo `docker compose up` puede deshacer el
  cambio. Los de Docker Swarm no se pueden cambiar desde acá.
- Solo con el Docker de esta máquina, no con contextos remotos.

[← Índice](../README.md)
