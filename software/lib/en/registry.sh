# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/registry.sh: no editar a mano
# Credenciales y acceso HTTP a Docker Hub y a registrys remotos (API v2).

CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/hekaton"
CONF="$CONF_DIR/config.json"       # nombres, URLs y usuarios; nunca contraseñas
SECRETS="$CONF_DIR/secrets.json"   # solo si no hay llavero y el usuario lo acepta
HUB_URL='https://hub.docker.com'
HUB_REG='https://registry-1.docker.io'
declare -p SESSION_PW >/dev/null 2>&1 || declare -A SESSION_PW=()   # al cambiar de idioma se relee este archivo: no perderlas
declare -A CHK=()                  # resultado de la última verificación, por URL

# Integraciones que todavía no existen: se muestran bloqueadas. Al construir una,
# se saca de acá y pasa a tener su pantalla. Formato: tecla|nombre|qué va a hacer
PROXIMAS=()

conf_init() {
  [[ -s $CONF ]] && jq -e . "$CONF" >/dev/null 2>&1 && return
  [[ -s $CONF ]] && mv "$CONF" "$CONF.roto"
  (umask 077; mkdir -p "$CONF_DIR"; printf '{"hub_user":"","registries":[]}\n' >"$CONF")
}
conf_edit() { # conf_edit filtro_jq [args de jq...]
  local f=$1; shift
  (umask 077; jq "$@" "$f" "$CONF" >"$CONF.new") && mv "$CONF.new" "$CONF"
}
# Deja R_NAME R_URL R_USER con los registrys; el 0 es siempre Docker Hub
reg_load() {
  R_NAME=('Docker Hub') R_URL=("$HUB_URL") R_USER=("$(jq -r '.hub_user // ""' "$CONF")")
  local n u w
  while IFS=$US read -r n u w; do R_NAME+=("$n"); R_URL+=("$u"); R_USER+=("$w"); done \
    < <(jq -r '.registries[] | [.name, .url, .user // ""] | join("\u001f")' "$CONF")
}

# ── contraseñas: llavero > archivo 0600 > solo esta sesión ─────────────────
# La contraseña viaja siempre por stdin, nunca como argumento de un proceso.
keyring() { command -v secret-tool >/dev/null && [[ ${DBUS_SESSION_BUS_ADDRESS:-} && ! ${HEKATON_NO_KEYRING:-} ]]; }

# gnome-keyring a veces contesta "guardado" y después devuelve vacío: se relee
# la clave y se reintenta antes de darla por buena.
keyring_store() { # url usuario contraseña
  local i; local -a at=(service hekaton registry "$1" user "$2")
  for i in 1 2 3 4; do
    printf '%s' "$3" | timeout 60 secret-tool store --label="HEKATON $2 @ $1" "${at[@]}" 2>/dev/null || return 1
    [[ $(timeout 60 secret-tool lookup "${at[@]}" 2>/dev/null) == "$3" ]] && return 0
    timeout 60 secret-tool clear "${at[@]}" 2>/dev/null; sleep 0.2
  done
  return 1
}
cred_get() { # url usuario -> REPLY
  REPLY=''
  [[ $2 ]] || return 1
  if [[ ${SESSION_PW[$1$US$2]-} ]]; then REPLY=${SESSION_PW[$1$US$2]}; return 0; fi
  keyring && REPLY=$(timeout 60 secret-tool lookup service hekaton registry "$1" user "$2" 2>/dev/null)
  [[ ! $REPLY && -f $SECRETS ]] && REPLY=$(jq -r --arg k "$1 $2" '.[$k] // ""' "$SECRETS" 2>/dev/null)
  [[ $REPLY ]] && SESSION_PW[$1$US$2]=$REPLY
  [[ $REPLY ]]
}
cred_set() { # url usuario contraseña -> REPLY = dónde quedó
  SESSION_PW[$1$US$2]=$3
  if keyring && keyring_store "$1" "$2" "$3"; then REPLY='system keyring'; return; fi
  if confirm 'NO KEYRING' 'Could not use the system keyring.' \
      'Save the password in a file only you can read?' "$SECRETS" '' \
      'With NO, it only lasts until you close HEKATON.'; then
    (umask 077; [[ -s $SECRETS ]] || printf '{}' >"$SECRETS"
     printf '%s' "$3" | jq -Rs --arg k "$1 $2" --slurpfile o "$SECRETS" '. as $p | $o[0] + {($k): $p}' >"$SECRETS.new" &&
       mv "$SECRETS.new" "$SECRETS")
    REPLY='0600 file'
  else REPLY='this session only'; fi
}
cred_where() { # url usuario -> REPLY = dónde está guardada la clave, sin mostrarla
  if [[ ! $2 ]]; then REPLY='—'
  elif keyring && [[ $(timeout 60 secret-tool lookup service hekaton registry "$1" user "$2" 2>/dev/null) ]]; then REPLY='keyring'
  elif [[ -f $SECRETS ]] && jq -e --arg k "$1 $2" 'has($k)' "$SECRETS" >/dev/null 2>&1; then REPLY='0600 file'
  elif [[ ${SESSION_PW[$1$US$2]-} ]]; then REPLY='this session'
  else REPLY='missing'; fi
}
cred_del() { # url usuario
  [[ $2 ]] || return 0
  unset "SESSION_PW[$1$US$2]"; rm -f "$TMP/hub.jwt"
  keyring && timeout 60 secret-tool clear service hekaton registry "$1" user "$2" 2>/dev/null
  if [[ -f $SECRETS ]]; then
    (umask 077; jq --arg k "$1 $2" 'del(.[$k])' "$SECRETS" >"$SECRETS.new") && mv "$SECRETS.new" "$SECRETS"
  fi
  return 0
}

# ── HTTP ────────────────────────────────────────────────────────────────────
# Estas funciones corren dentro de spin: datos por stdout, error por stderr.
cq() { # comillas para el archivo de configuración de curl
  local s=${1//[$'\r\n']/} bs='\' q='"'
  s=${s//"$bs"/"$bs$bs"}; s=${s//"$q"/"$bs$q"}; REPLY="\"$s\""
}
# http url [usuario contraseña] [cabecera...]: cuerpo en $BODY, cabeceras en $HEAD,
# código en HTTP. Los archivos son propios de cada tarea: una cancelada no pisa a la siguiente.
job_files() { BODY="$TMP/body.$BASHPID" HEAD="$TMP/head.$BASHPID" CERR="$TMP/curl.$BASHPID"; }
http() {
  job_files
  local url=$1 u=$2 p=$3 cfg h; shift 3
  cq "$url"; cfg="url = $REPLY"$'\n'
  [[ $u ]] && { cq "$u:$p"; cfg+="user = $REPLY"$'\n'; }
  for h; do cq "$h"; cfg+="header = $REPLY"$'\n'; done
  HTTP=$(curl -sS --connect-timeout 8 --max-time 30 --proto '=http,https' -L --max-redirs 3 \
    -K - -D "$HEAD" -o "$BODY" -w '%{http_code}' <<<"$cfg" 2>"$CERR") && return 0
  sed 's/^curl: ([0-9]*) //' "$CERR" >&2; return 1
}
http_fail() {
  case $HTTP in
    401) echo '401: wrong user or password, or you need to sign in' ;;
    403) echo '403: not allowed to see this' ;;
    404) echo '404: it does not exist (or is private)' ;;
    429) echo '429: too many requests; wait a while or add your account' ;;
    *) echo "the server answered $HTTP" ;;
  esac >&2
  return 1
}
auth_param() { [[ $2 =~ $1=\"([^\"]*)\" ]] && REPLY=${BASH_REMATCH[1]} || REPLY=''; }

# reg_get base usuario contraseña ruta [cabecera...]: resuelve Basic o Bearer
reg_get() {
  local base=$1 u=$2 p=$3 path=$4 w realm svc scope q tok; shift 4
  http "$base$path" '' '' "$@" || return 1
  if [[ $HTTP == 401 ]]; then
    w=$(grep -i '^www-authenticate:' "$HEAD" | tail -1 | tr -d '\r')
    if [[ ${w,,} == *bearer* ]]; then
      auth_param realm "$w"; realm=$REPLY; auth_param service "$w"; svc=$REPLY; auth_param scope "$w"; scope=$REPLY
      if [[ $path == /v2/ ]]; then
        [[ $u ]] || return 0   # sin cuenta: ya sabemos que hay un registry y que pide token
        scope=''               # ghcr.io manda acá un permiso de ejemplo que siempre rechaza
      fi
      # no mandar credenciales en claro si el registry mismo es https
      [[ $realm == https://* || ($realm == http://* && $base == http://*) ]] || { echo 'the registry asks for a token at an insecure address' >&2; return 1; }
      q=$(jq -rn --arg s "$svc" --arg c "$scope" '"service=\($s|@uri)" + (if $c == "" then "" else "&scope=\($c|@uri)" end)')
      [[ $realm == *\?* ]] && q="&$q" || q="?$q"
      http "$realm$q" "$u" "$p" || return 1
      [[ $HTTP == 200 ]] || { http_fail; return 1; }
      tok=$(jq -r '.token // .access_token // ""' "$BODY" 2>/dev/null)
      [[ $tok ]] || { echo 'the registry did not return a valid token' >&2; return 1; }
      http "$base$path" '' '' "Authorization: Bearer $tok" "$@" || return 1
    elif [[ $u ]]; then http "$base$path" "$u" "$p" "$@" || return 1; fi
  fi
  [[ $HTTP == 200 ]] || { http_fail; return 1; }
}

# Recorre la paginación por cabecera Link. Uso: reg_pages base u p ruta filtro_jq
reg_pages() {
  local base=$1 u=$2 p=$3 path=$4 f=$5 i next
  for ((i = 0; i < 25; i++)); do
    reg_get "$base" "$u" "$p" "$path" || return 1
    jq -r "$f" "$BODY" 2>/dev/null || { echo 'unexpected response: is it a Docker registry?' >&2; return 1; }
    next=$(grep -i '^link:' "$HEAD" | tail -1 | tr -d '\r' | sed -nE 's/.*<([^>]+)>; *rel="?next"?.*/\1/p')
    case $next in "$base"/*) path=${next#"$base"} ;; /*) path=$next ;; *) return 0 ;; esac
  done
}
reg_ping()    { reg_get "$1" "$2" "$3" /v2/; }
reg_catalog() { reg_pages "$1" "$2" "$3" '/v2/_catalog?n=200' '.repositories[]?' | sort -u; return "${PIPESTATUS[0]}"; }
reg_tags()    { reg_pages "$1" "$2" "$3" "/v2/$4/tags/list?n=500" '.tags[]?' | sort -Vr; return "${PIPESTATUS[0]}"; }

M_ACCEPT='Accept: application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json'
reg_manifest() { # ficha legible de base u p repo tag
  reg_get "$1" "$2" "$3" "/v2/$4/manifests/$5" "$M_ACCEPT" || return 1
  echo "## $4:$5"; echo
  grep -i '^docker-content-digest:' "$HEAD" | tail -1 | tr -d '\r' | sed -E 's/^[^:]*: */digest       /'
  jq -r '
    def mb: (. / 1e4 | round / 100 | tostring) + " MB";
    "type         \(.mediaType // "?")", "",
    (if .manifests then "## Platforms", "",
       (.manifests[] | select((.platform.os // "") != "unknown") |
        "\(.platform.os // "?")/\(.platform.architecture // "?")\(if .platform.variant then "/" + .platform.variant else "" end)   \(.digest)")
     elif .layers then "## Layers (\(.layers | length), \([.layers[].size] | add // 0 | mb) compressed)", "",
       (.layers[] | "\(.size | mb)   \(.digest)")
     else . end)' "$BODY"
}

# ── Docker Hub ──────────────────────────────────────────────────────────────
JQ_CLEAN='def c: tostring | gsub("[^ -~ -˿]"; "") ;'
hub_login() { # usuario contraseña: deja el token en $TMP/hub.jwt
  job_files
  local cfg
  printf '%s' "$2" | jq -Rsc --arg u "$1" '{identifier: $u, secret: .}' >"$TMP/login.json"
  HTTP=$(curl -sS --connect-timeout 8 --max-time 30 -H 'Content-Type: application/json' \
    --data-binary "@$TMP/login.json" -o "$BODY" -w '%{http_code}' "$HUB_URL/v2/auth/token" 2>"$CERR")
  local rc=$?; rm -f "$TMP/login.json"
  ((rc)) && { sed 's/^curl: ([0-9]*) //' "$CERR" >&2; return 1; }
  [[ $HTTP == 200 ]] || { [[ $HTTP == 400 ]] && HTTP=401; http_fail; return 1; }
  jq -er .access_token "$BODY" >"$TMP/hub.jwt" 2>/dev/null || { rm -f "$TMP/hub.jwt"; echo 'Docker Hub did not return a token' >&2; return 1; }
}
hub_get() { # usuario contraseña ruta
  local -a h=()
  if [[ $1 && $2 ]]; then
    [[ -s $TMP/hub.jwt && $(($(date +%s) - $(stat -c %Y "$TMP/hub.jwt"))) -lt 480 ]] || hub_login "$1" "$2" || return 1
    h=("Authorization: Bearer $(<"$TMP/hub.jwt")")
  fi
  http "$HUB_URL$3" '' '' "${h[@]}" || return 1
  [[ $HTTP == 200 ]] || { http_fail; return 1; }
}
hub_search() {
  hub_get "$1" "$2" "/v2/search/repositories/?page_size=100&query=$(jq -rn --arg q "$3" '$q|@uri')" || return 1
  jq -r "$JQ_CLEAN"' .results[]? | [.repo_name, .star_count, .pull_count, (if .is_official then "official" else "" end), .short_description // ""] | map(c) | join("\u001f")' "$BODY"
}
hub_mine() { # u p namespace
  local i
  for ((i = 1; i <= 10; i++)); do
    hub_get "$1" "$2" "/v2/namespaces/$(jq -rn --arg q "$3" '$q|@uri')/repositories?page_size=100&page=$i" || return 1
    jq -r "$JQ_CLEAN"' .results[]? | ["\(.namespace)/\(.name)", .star_count, .pull_count, (if .is_private then "private" else "" end), .description // ""] | map(c) | join("\u001f")' "$BODY"
    jq -e .next "$BODY" >/dev/null 2>&1 || break
  done
}
hub_all() { # u p: repos de la cuenta y de sus organizaciones
  local o orgs=''
  hub_mine "$1" "$2" "$1" || return 1
  # un token puede no tener permiso para ver organizaciones: no es un error
  hub_get "$1" "$2" '/v2/user/orgs/?page_size=100' 2>/dev/null && orgs=$(jq -r '.results[]?.orgname // empty' "$BODY" 2>/dev/null)
  for o in $orgs; do [[ $o == "$1" ]] || hub_mine "$1" "$2" "$o" || return 1; done
}
hub_tags() { # u p repo: tag, bytes, fecha, plataformas
  local i r=$3; [[ $r == */* ]] || r="library/$r"
  for ((i = 1; i <= 3; i++)); do
    hub_get "$1" "$2" "/v2/repositories/$r/tags?page_size=100&ordering=last_updated&page=$i" || return 1
    jq -r "$JQ_CLEAN"' .results[]? | [.name, .full_size // 0, (.last_updated // "")[0:10], ([.images[]?.architecture | select(. != "unknown")] | unique | join(" "))] | map(c) | join("\u001f")' "$BODY"
    jq -e .next "$BODY" >/dev/null 2>&1 || break
  done
}

# ── puente con el comando docker ────────────────────────────────────────────
host_of() { REPLY=${1#*://}; REPLY=${REPLY%%/*}; }
ref_host() { # registry al que apunta una referencia ('' = Docker Hub)
  local f=${1%%/*}
  [[ $1 == */* && ($f == *.* || $f == *:* || $f == localhost) && $f != docker.io && $f != index.docker.io ]] && REPLY=$f || REPLY=''
}
valid_ref() { [[ $1 =~ ^[a-zA-Z0-9][a-zA-Z0-9._:/-]*(@sha256:[a-f0-9]{64})?$ ]]; }

# docker_as ref comando...: corre docker con las credenciales guardadas para ese
# registry, en una configuración temporal. No toca ~/.docker/config.json.
docker_as() {
  local ref=$1 i host key='' user='' pw='' src dir rc f; shift
  local -a R_NAME R_URL R_USER; reg_load; ref_host "$ref"; host=$REPLY
  if [[ -z $host ]]; then key='https://index.docker.io/v1/' user=${R_USER[0]}; cred_get "$HUB_URL" "$user" && pw=$REPLY
  else for ((i = 1; i < ${#R_URL[@]}; i++)); do host_of "${R_URL[i]}"
      [[ $REPLY == "$host" && ${R_USER[i]} ]] && { key=$host user=${R_USER[i]}; cred_get "${R_URL[i]}" "$user" && pw=$REPLY; break; }
    done
    if [[ ! $pw ]]; then
      local -a G_NAME G_URL G_USR G_KND; gt_load
      for i in "${!G_URL[@]}"; do gt_reg_of "${G_URL[i]}" "${G_KND[i]}"; [[ $REPLY == "$host" && ${G_USR[i]} ]] && { key=$host user=${G_USR[i]}; cred_get "gitea+${G_URL[i]}" "$user" && pw=$REPLY; break; }; done
    fi; fi
  [[ $pw ]] || { docker "$@"; return; }
  src=${DOCKER_CONFIG:-$HOME/.docker}; dir=$(mktemp -d "$TMP/cfg.XXXX")
  for f in contexts cli-plugins; do [[ -e $src/$f ]] && ln -s "$(realpath "$src/$f")" "$dir/$f"; done
  f=$src/config.json; [[ -s $f ]] || { f=$dir/vacio; echo '{}' >"$f"; }
  printf '%s:%s' "$user" "$pw" | jq -Rs --arg k "$key" --slurpfile o "$f" \
    '@base64 as $a | $o[0] | del(.credsStore) | .credHelpers = ((.credHelpers // {}) | del(.[$k])) | .auths[$k] = {auth: $a}' >"$dir/config.json"
  DOCKER_CONFIG=$dir docker "$@"; rc=$?
  rm -rf "$dir"
  return $rc
}
