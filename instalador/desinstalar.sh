#!/bin/sh
# Desinstala HEKATON. Deja tus cuentas y tu configuración.
#
#   curl -sfL https://raw.githubusercontent.com/dchaves80/hekaton/main/instalador/desinstalar.sh | sh -
#
# Para borrar también cuentas, claves, borradores e historiales de despliegues de tu usuario:
#   curl -sfL .../desinstalar.sh | sh -s - --purgar
set -eu

info() { printf '\033[36m[hekaton]\033[0m %s\n' "$*"; }
ojo()  { printf '\033[33m[hekaton]\033[0m %s\n' "$*" >&2; }
fin()  { printf '\033[31m[hekaton]\033[0m %s\n' "$*" >&2; exit 1; }
hay()  { command -v "$1" >/dev/null 2>&1; }

quitar() { # carpeta comandos sudo
  [ -e "$1/.instalado" ] || return 0   # sin la marca no es nuestra
  if [ "$3" ]; then hay sudo || fin "hace falta ser root para borrar $1"; info "hace falta sudo para borrar $1"; fi
  for c in hekaton hk hekaton-uninstall.sh; do
    case $(readlink "$2/$c" 2>/dev/null || :) in "$1"/*) $3 rm -f "$2/$c" ;; esac
  done
  $3 rm -rf "$1"
  info "borrado: $1"; HECHO=1
}

purgar() {
  if hay secret-tool && [ "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    if secret-tool clear service hekaton </dev/null 2>/dev/null; then info 'borradas las claves del llavero'
    else ojo 'no borré nada del llavero: no había claves, o está bloqueado'; fi
  fi
  rm -rf "$CONF"; info "borrado: $CONF"
}

main() {
  PURGAR=''
  for a; do case $a in --purgar) PURGAR=1 ;; *) fin "no conozco la opción $a (solo --purgar)" ;; esac; done
  SUDO=sudo HECHO=''; [ "$(id -u)" -ne 0 ] || SUDO=''
  CONF=${XDG_CONFIG_HOME:-$HOME/.config}/hekaton
  quitar /opt/hekaton /usr/local/bin "$SUDO"
  quitar "$HOME/.local/share/hekaton" "$HOME/.local/bin" ''
  [ "$HECHO" ] || info 'no encontré ninguna instalación'
  if [ "$PURGAR" ]; then purgar
  elif [ -d "$CONF" ]; then info "tus cuentas, tu configuración y tus historiales siguen en $CONF (--purgar las borra)"; fi
}

main "$@"
