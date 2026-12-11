# Instalación

## Instalar o actualizar

    curl -sfL https://raw.githubusercontent.com/dchaves80/hekaton/main/instalador/instalar.sh | sh -

Repetir el mismo comando actualiza. El script pide sudo cuando lo necesita y hace esto:

1. Instala `bash`, `jq`, `curl`, `git` o `tar` si faltan (con apt, dnf, pacman o zypper).
2. Copia el programa a `/opt/hekaton`.
3. Crea en `/usr/local/bin` los comandos `hekaton`, `hk` y `hekaton-uninstall.sh`.

Docker no lo instala: si falta, avisa. Si no hay sudo, instala solo para tu usuario.

### Opciones

Van como variables antes de `sh`, por ejemplo `curl ... | HEKATON_USUARIO=1 sh -`.

| Variable | Qué hace |
|----------|----------|
| `HEKATON_VERSION=2.0.0` | instala una versión publicada, o una rama; por defecto `main` |
| `HEKATON_USUARIO=1` | solo para tu usuario, sin sudo: `~/.local/share/hekaton` y `~/.local/bin` |
| `HEKATON_SIN_PAQUETES=1` | no instala paquetes: si falta algo, avisa y termina |
| `HEKATON_TARBALL=ruta` | usa un `.tar.gz` local o de otra dirección |

## Desinstalar

    curl -sfL https://raw.githubusercontent.com/dchaves80/hekaton/main/instalador/desinstalar.sh | sh -

Sin internet, `hekaton-uninstall.sh` hace lo mismo. Deja tus cuentas y tu configuración.
Los sitios de nginx siguen funcionando: son archivos comunes en `/etc/nginx/hekaton`.

Para borrar también las cuentas, las claves del llavero, los borradores y los historiales de
despliegues de tu usuario:

    curl -sfL https://raw.githubusercontent.com/dchaves80/hekaton/main/instalador/desinstalar.sh | sh -s - --purgar

Los repositorios que clonaste no se borran, pero los que leen el token del llavero van a pedir
la contraseña después de `--purgar`.

## Requisitos

- Linux, bash 5 o más nuevo, Docker (o `kubectl`, `k3s` o `nginx`, para usarlo solo con eso), `jq` 1.6 o más nuevo, `curl` y `flock` (de util-linux). `git` para clonar.
- Opcionales: `bat` (archivos con colores), `gh` (entrar a GitHub por el navegador),
  `openssl` (ver certificados y sus vencimientos), `certbot` (certificados para nginx) y
  `secret-tool` de libsecret (llavero).

[← Índice](../README.md)
