# Desarrollo

Es bash puro: no se compila. Para probar los cambios sin instalar:

    ./software/hekaton

## Carpetas

    software/      el programa, tal como se instala
    instalador/    instalar.sh y desinstalar.sh
    doc/           esta documentación

## Archivos de `software/`

hekaton            arranque, opciones y limpieza
    lib/theme.sh       colores y arte ASCII
    lib/tui.sh         motor: teclado, cuadros, listas, menús, formularios, visor
    lib/docker.sh      contenedores e imágenes
    lib/acerca.sh          versión, carpetas y dependencias
    lib/despliegues.sh     revisiones, despliegue y vuelta atrás
    lib/despliegues_ui.sh  configuración, historial y avance
    lib/manifiesto.jq      contenedor → manifiesto, y comparación entre manifiestos
    lib/certs.sh           certificados: excepciones y preguntas, para todos los servicios
    lib/k8s.sh             K3s y Kubernetes, solo lectura: todo pasa por kc
    lib/nginx.awk          lee la configuración de nginx y la pasa a filas
    lib/nginx.jq           índice de sitios, texto de un dominio y conversión a formulario
    lib/nginx.sh           permisos, aplicar con vuelta atrás, certificados y estado
    lib/nginx_ui.sh        pantallas de nginx y formulario corto
    lib/nginx_partes.sh    formulario por partes: cambia solo el pedazo elegido
    lib/nginx_ed.awk       reemplaza, quita o agrega un pedazo de un archivo
    lib/registry.sh    credenciales, Docker Hub y API de registrys
    lib/titan.sh       el gigante de la portada; sus cuadros los genera arte/titan.py (pillow y numpy)
    lib/en/            los mismos módulos en inglés, generados desde idiomas/en.txt
    lib/screens.sh     pantallas de Docker, portada y credenciales
    lib/gitea.sh       API de Gitea y git con credenciales
    lib/github.sh      lo que en GitHub es distinto: funciones gh_* que reemplazan a las gt_*
    lib/gitea_ui.sh    pantallas de repositorios, compartidas

## Textos y traducción

El código se escribe en español, en `software/lib/`. Los textos en inglés están en
`software/idiomas/en.txt`, y con ellos se arma `software/lib/en/`, que no se edita a mano.
Después de cada cambio en `software/lib/` hay que correr:

    python3 software/idiomas/generar.py

Avisa si quedó algún texto sin traducir.

## Probar el instalador

Con un paquete hecho de los cambios ya guardados en git, sin publicar nada:

    git archive --prefix=hekaton/ -o /tmp/hekaton.tar.gz HEAD
    HEKATON_TARBALL=/tmp/hekaton.tar.gz HEKATON_USUARIO=1 sh instalador/instalar.sh

## Publicar una versión

El curl instala lo que haya en `main`. Para que se pueda pedir una versión concreta, se cambia
`VERSION` en `software/hekaton` y se sube una etiqueta con `v` adelante, por ejemplo `v2.0.0`.

[← Índice](../README.md)
