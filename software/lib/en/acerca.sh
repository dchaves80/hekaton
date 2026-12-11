# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/acerca.sh: no editar a mano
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
  [[ $v ]] || v='installed'
  REPLY=$v
}
ac_line() { # programa para_qué [1 = obligatorio]
  local m='✓' v
  if ac_ver "$1"; then v=$REPLY; elif [[ ${3:-} ]]; then m='✗' v='missing'; else m='·' v='not found'; fi
  fit "$1" 12; m+=" $REPLY"; fit "$v" 12; echo "  $m $REPLY $2"
}
acerca() {
  local k=kubectl; command -v kubectl >/dev/null || ! command -v k3s >/dev/null || k=k3s
  local d=1; { command -v kubectl || command -v k3s || ng_bin; } >/dev/null && d=''   # alcanza con uno
  local e conf="${XDG_CONFIG_HOME:-$HOME/.config}/hekaton" b=bat; command -v bat >/dev/null || ! command -v batcat >/dev/null || b=batcat
  echo "## HEKATON $VERSION"; echo
  echo 'Console to manage containers, images, registries,'
  echo 'nginx, GitHub and Gitea servers from your arrow keys.'; echo
  echo "  project        $REPO_URL"
  echo "  program        $DIR"
  echo "  configuration  $conf"; echo
  echo '## Required'; echo
  ac_line bash 'it has to be 5 or newer' 1
  ac_line docker 'containers, images and deployments' "$d"
  ac_line jq 'reading replies from Docker, GitHub and Gitea' 1
  ac_line curl 'talking to registries, GitHub and Gitea' 1
  ac_line flock 'one deployment at a time (part of util-linux)' 1
  echo; echo '## Optional'; echo
  ac_line "$k" 'viewing a K3s or Kubernetes cluster'
  ac_line nginx 'managing this server’s domains and proxies'
  ac_line certbot 'free certificates for nginx that renew on their own'
  ac_line git 'cloning and syncing repositories'
  ac_line gh 'signing in to GitHub through the browser'
  ac_line "$b" 'viewing files with colors'
  ac_line openssl 'showing certificates and when they expire'
  ac_line secret-tool 'keeping passwords in the system keyring'
  e=$(docker version --format '{{.Server.Version}}' 2>/dev/null); echo
  echo '## Docker engine'; echo
  if [[ $e ]]; then echo "  ✓ $e"; else echo '  ✗ not connected'; fi
}
