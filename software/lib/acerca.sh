# shellcheck shell=bash
# Acerca de: versión, carpetas y dependencias. Lo usan la portada y hekaton --about.

REPO_URL='https://github.com/dchaves80/hekaton'

ac_ver() { # programa: REPLY = su versión, o vacío si no está
  local v=''; REPLY=''
  command -v "$1" >/dev/null || [[ $1 == nginx ]] || return 1
  case $1 in
    bash) v=${BASH_VERSION%%(*} ;;
    nginx) ng_find && v=$NG_VER || return 1 ;;
    docker) v=$(docker version --format '{{.Client.Version}}' 2>/dev/null) ;;
    kubectl) v=$(kubectl version --client -o json 2>/dev/null | jq -r '.clientVersion.gitVersion // empty' 2>/dev/null) ;;
    secret-tool) ;;   # no tiene cómo preguntarle la versión
    *) v=$("$1" --version 2>/dev/null </dev/null | grep -oE '[0-9]+([.][0-9]+)+' | head -1) ;;
  esac
  [[ $v ]] || v='instalado'
  REPLY=$v
}
ac_line() { # programa para_qué [1 = obligatorio]
  local m='✓' v
  if ac_ver "$1"; then v=$REPLY; elif [[ ${3:-} ]]; then m='✗' v='falta'; else m='·' v='no está'; fi
  fit "$1" 12; m+=" $REPLY"; fit "$v" 12; echo "  $m $REPLY $2"
}
acerca() {
  local k=kubectl; command -v kubectl >/dev/null || ! command -v k3s >/dev/null || k=k3s
  local d=1; { command -v kubectl || command -v k3s || ng_bin; } >/dev/null && d=''   # alcanza con uno
  local e conf="${XDG_CONFIG_HOME:-$HOME/.config}/hekaton" b=bat; command -v bat >/dev/null || ! command -v batcat >/dev/null || b=batcat
  echo "## HEKATON $VERSION"; echo
  echo 'Consola para manejar con flechitas contenedores, imágenes, registrys,'
  echo 'nginx, GitHub y servidores Gitea.'; echo
  echo "  proyecto       $REPO_URL"
  echo "  programa       $DIR"
  echo "  configuración  $conf"; echo
  echo '## Necesarias'; echo
  ac_line bash 'tiene que ser 5 o más nuevo' 1
  ac_line docker 'contenedores, imágenes y despliegues' "$d"
  ac_line jq 'leer las respuestas de Docker, GitHub y Gitea' 1
  ac_line curl 'hablar con registrys, GitHub y Gitea' 1
  ac_line flock 'un solo despliegue a la vez (de util-linux)' 1
  echo; echo '## Opcionales'; echo
  ac_line "$k" 'ver un clúster de K3s o Kubernetes'
  ac_line nginx 'administrar dominios y proxys de este servidor'
  ac_line certbot 'certificados gratis para nginx, que se renuevan solos'
  ac_line git 'clonar y sincronizar repositorios'
  ac_line gh 'entrar a GitHub por el navegador'
  ac_line "$b" 'ver archivos con colores'
  ac_line openssl 'mostrar certificados y sus vencimientos'
  ac_line secret-tool 'guardar las claves en el llavero del sistema'
  e=$(docker version --format '{{.Server.Version}}' 2>/dev/null); echo
  echo '## Motor de Docker'; echo
  if [[ $e ]]; then echo "  ✓ $e"; else echo '  ✗ sin conexión'; fi
}
