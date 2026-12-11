# Pruebas

No hay pruebas automáticas: se maneja la pantalla por teclado, en un contenedor, y se mira qué quedó.

## nginx y Let's Encrypt

    pruebas/nginx.sh arriba     un Debian 12 con nginx, y Pebble, el Let's Encrypt de prueba
    pruebas/nginx.sh abajo      borra todo

Trae un sitio escrito a mano, `uno.test`. El código se lee directo de `software/`: alcanza con volver a abrir
Hekaton para probar un cambio. Los dominios `uno.test`, `www.uno.test` y `dos.test` pueden pedir certificado.

A mano:

    docker exec -it hkprueba bash /hk/hekaton

Con un guion, que sirve para repetir:

    . pruebas/tui.sh
    A; T n Enter; sleep 1; T e; sleep 1; P      # abre, entra a nginx, edita el sitio y muestra la pantalla
    docker exec hkprueba cat /tmp/err.root      # tiene que estar vacío

Con `U=ana` se prueba como usuario común: pide la clave de sudo, que es `ana`.

Para forzar una renovación, sin la espera al azar de `certbot`:

    docker exec hkprueba certbot renew --force-renewal --no-random-sleep-on-renew

## Qué mirar antes de publicar

- **Ubuntu 20.04**, lo más viejo que se soporta: jq 1.6, bash 5.0 y mawk. Ahí jq no acepta opciones pegadas,
  como `-rsL`.
- **nginx 1.25 o más nuevo**: cambia la forma de prender HTTP/2.
- **En inglés**, con `LG=en`: el traductor cambia los textos entre comillas, y puede romper un código interno
  que se llame igual que un texto.
- **Pantalla de 80x24**, con `X=80 Y=24`.
- **Actualizar** desde la versión anterior con el instalador. Está en [Desarrollo](desarrollo.md).
- Si se usa la configuración de un servidor real, se tapan las claves al copiarla y se borra al terminar.

[← Índice](../README.md)
