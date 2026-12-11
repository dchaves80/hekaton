#!/bin/sh
# Instala o actualiza HEKATON.
#
#   curl -sfL https://raw.githubusercontent.com/dchaves80/hekaton/main/instalador/instalar.sh | sh -
#
# Opciones, como variables antes de sh:
#   HEKATON_VERSION=2.0.0   una versión publicada, o una rama (por defecto: main)
#   HEKATON_USUARIO=1       solo para tu usuario, en ~/.local, sin sudo
#   HEKATON_SIN_PAQUETES=1  no instalar bash, jq, curl ni git si faltan
#   HEKATON_TARBALL=ruta    usar un .tar.gz local o de otra dirección
set -eu

REPO=https://github.com/dchaves80/hekaton
info() { printf '\033[36m[hekaton]\033[0m %s\n' "$*"; }
ojo()  { printf '\033[33m[hekaton]\033[0m %s\n' "$*" >&2; }
fin()  { printf '\033[31m[hekaton]\033[0m %s\n' "$*" >&2; exit 1; }
hay()  { command -v "$1" >/dev/null 2>&1; }

bash5() { hay bash && bash -c '((BASH_VERSINFO[0] >= 5))' 2>/dev/null; }
faltantes() {
  f=''
  bash5 || f="$f bash"
  for c in jq curl git tar; do hay "$c" || f="$f $c"; done
  echo "$f"
}

# SUDO queda vacío si ya somos root
elegir_destino() {
  SUDO='' MODO=sistema
  if [ "${HEKATON_USUARIO:-}" ]; then MODO=usuario
  elif [ "$(id -u)" -ne 0 ]; then
    if hay sudo; then SUDO=sudo; else ojo 'no hay sudo: instalo solo para tu usuario'; MODO=usuario; fi
  fi
  if [ "$MODO" = sistema ]; then DIR=/opt/hekaton BIN=/usr/local/bin
  else DIR=$HOME/.local/share/hekaton BIN=$HOME/.local/bin; fi
  # la marca .instalado dice que la carpeta es nuestra y se puede reemplazar
  if [ -e "$DIR" ] && [ ! -e "$DIR/.instalado" ]; then fin "$DIR ya existe y no lo creó este instalador: no lo toco"; fi
  if [ "$SUDO" ]; then
    info 'hace falta sudo para instalar para todos los usuarios'
    sudo -v || fin 'sin sudo no puedo seguir. Solo para tu usuario: curl ... | HEKATON_USUARIO=1 sh -'
  fi
}

paquetes() {
  f=$(faltantes); [ "$f" ] || return 0
  if [ -z "${HEKATON_SIN_PAQUETES:-}" ] && [ "$MODO" = sistema ]; then
    info "instalo lo que falta:$f"
    # shellcheck disable=SC2086
    if hay apt-get; then
      { $SUDO apt-get update -q && $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y -q $f; } </dev/null || :
    elif hay dnf; then $SUDO dnf install -y $f </dev/null || :
    elif hay pacman; then $SUDO pacman -S --needed --noconfirm $f </dev/null || :
    elif hay zypper; then $SUDO zypper --non-interactive install $f </dev/null || :
    fi
    f=$(faltantes)
  fi
  if [ "$f" ]; then fin "falta instalar:$f (bash tiene que ser 5 o más nuevo)"; fi
}

bajar() {
  ref=${HEKATON_VERSION:-main}
  case $ref in [0-9]*) ref=v$ref ;; esac
  mkdir "$TMP/src"
  if [ -f "${HEKATON_TARBALL:-}" ]; then cp "$HEKATON_TARBALL" "$TMP/h.tgz"
  else
    info "descargo $ref"
    curl -fsSL --retry 2 -o "$TMP/h.tgz" "${HEKATON_TARBALL:-$REPO/archive/$ref.tar.gz}" || fin "no pude descargar $ref"
  fi
  tar -xzf "$TMP/h.tgz" -C "$TMP/src" --strip-components=1 || fin 'la descarga vino dañada'
  V=$(bash "$TMP/src/software/hekaton" --version 2>/dev/null) || fin 'la descarga no trae un HEKATON que funcione'
}

enlazar() { # destino nombre
  if { [ -e "$BIN/$2" ] || [ -L "$BIN/$2" ]; } && [ "$(readlink "$BIN/$2")" != "$1" ]; then
    ojo "$BIN/$2 ya existe y es otra cosa: no lo toco"; return 0
  fi
  $SUDO ln -sfn "$1" "$BIN/$2"
}

copiar() {
  n=$DIR.nuevo v=$DIR.viejo
  $SUDO rm -rf "$n" "$v"
  $SUDO mkdir -p "$n" "$BIN"
  $SUDO cp -R "$TMP/src/software/." "$n/"
  $SUDO cp "$TMP/src/instalador/desinstalar.sh" "$n/desinstalar.sh"
  echo "$V" | $SUDO tee "$n/.instalado" >/dev/null
  if [ "$MODO" = sistema ]; then $SUDO chown -R 0:0 "$n"; fi
  $SUDO chmod -R u=rwX,go=rX "$n"
  $SUDO chmod 755 "$n/hekaton" "$n/desinstalar.sh"
  # se arma al lado y se cambia al final: si algo falla antes, queda lo anterior
  if [ -e "$DIR" ]; then $SUDO mv "$DIR" "$v"; fi
  $SUDO mv "$n" "$DIR"
  $SUDO rm -rf "$v"
  enlazar "$DIR/hekaton" hekaton
  enlazar "$DIR/hekaton" hk
  enlazar "$DIR/desinstalar.sh" hekaton-uninstall.sh
}

main() {
  [ "$(uname -s)" = Linux ] || fin 'por ahora solo funciona en Linux'
  umask 022
  elegir_destino
  paquetes
  TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT; trap 'exit 130' INT TERM HUP
  bajar
  copiar
  info "listo: $V en $DIR"
  hay docker || hay kubectl || hay k3s || hay nginx || [ -x /usr/sbin/nginx ] || ojo 'falta Docker, y HEKATON lo necesita para abrir: https://docs.docker.com/engine/install/'
  case ":$PATH:" in *":$BIN:"*) ;; *) ojo "$BIN no está en tu PATH: agregalo para usar los comandos" ;; esac
  otro=$(command -v hekaton || :)
  if [ "$otro" ] && [ "$(readlink -f "$otro")" != "$(readlink -f "$BIN/hekaton")" ]; then ojo "hay otro hekaton antes en tu PATH: $otro"; fi
  info 'abrir: hekaton (o hk) · desinstalar: hekaton-uninstall.sh'
}

# todo está en funciones: si la descarga se corta, no se ejecuta un script a medias
main "$@"
