# shellcheck shell=bash
# Servidores con certificados que el sistema no reconoce, sea cual sea el servicio.
# Cuando una consulta falla por eso, spin muestra el certificado y pregunta. Hay tres salidas:
#   · aceptar solo ese certificado: se fija su clave pública y vale para esa dirección;
#     si el servidor presenta otro, curl corta antes de mandar nada y se vuelve a preguntar
#   · no verificar esa dirección
#   · no verificar ninguna (también con --inseguro, solo por esa vez)
# config.json: .certs = {"https://servidor:puerto": "sha256//..." | "*"} y .sin_verificar = true

declare -A PINS=()                                                   # las carga reg_load
TLS_OFF=${INSEGURO:-0}
declare -p DT_NO >/dev/null 2>&1 || declare -A DT_NO=()              # a Docker no: ya dijo que no en esta sesión

base_of() { [[ $1 =~ ^https?://[^/?#]+ ]] && REPLY=${BASH_REMATCH[0]} || REPLY=''; }
pins_load() {
  local u p; PINS=(); while IFS=$US read -r u p; do [[ $u ]] && PINS[$u]=$p; done < <(jq -r '.certs // {} | to_entries[] | "\(.key)\u001f\(.value)"' "$CONF")
  TLS_OFF=${INSEGURO:-0}; jq -e '.sin_verificar == true' "$CONF" >/dev/null && TLS_OFF=1
}
pin_set() { base_of "$1"; conf_edit '.certs[$u] = $p' --arg u "$REPLY" --arg p "$2"; PINS[$REPLY]=$2; }
pin_drop() { base_of "$1"; [[ $REPLY ]] || return 0; conf_edit 'del(.certs[$u])' --arg u "$REPLY"; unset "PINS[$REPLY]"; }
pin_prune() { # url: al quitar un servidor, salvo que otro de la lista use la misma dirección
  base_of "$1"; jq -e --arg u "$REPLY" 'any(.registries[]?, .gitea[]?; .url == $u or (.url | startswith($u + "/")))' "$CONF" >/dev/null || pin_drop "$1"
}
tls_cfg() { # url: REPLY = líneas para la configuración de curl
  base_of "$1"; local p=${PINS[${REPLY:-x}]-}; REPLY=''
  if ((TLS_OFF)) || [[ $p == '*' ]]; then REPLY=$'insecure\n'
  elif [[ $p ]]; then REPLY=$'insecure\n'"pinnedpubkey = \"$p\""$'\n'; fi
}
# curl con la configuración por stdin. Deja HTTP; si el problema es el certificado, anota de quién
tls_curl() { # url configuración [opciones...]
  local u=$1 c=$2 rc; shift 2; tls_cfg "$u"
  HTTP=$(curl -sS -K - -w '%{http_code} %{url_effective}' "$@" <<<"$c$REPLY" 2>"$CERR"); rc=$?
  u=${HTTP#* } HTTP=${HTTP%% *}
  ((rc == 0)) && return 0
  case $rc in 51|60|90) base_of "$u"; echo "$REPLY" >"$TMP/tls" ;; esac
  sed -n 's/^curl: ([0-9]*) //p' "$CERR" >&2; return 1
}
url_guess() { # dirección sin esquema: https, salvo que en esta misma máquina no responda
  REPLY=$1; [[ $1 == http?(s)://* ]] && return
  if [[ $1 =~ ^(localhost|127\.) ]]; then curl -sk --max-time 5 -o /dev/null "https://${1%%/*}/"; [[ $? == 0 ]] || { REPLY="http://$1"; return; }; fi
  REPLY="https://$1"
}

cert_fetch() { # url: deja el certificado que presenta el servidor en $TMP/cert.pem
  local hp h; local -a sni=(); command -v openssl >/dev/null || { echo 'para revisar el certificado hace falta el programa openssl' >&2; return 1; }
  host_of "$1"; hp=$REPLY; [[ $hp =~ :[0-9]+$ ]] || hp+=:443; h=${hp%:*}
  [[ $h =~ ^[0-9.]+$ ]] || sni=(-servername "$h")
  # si hay un proxy, importa el que ve curl a través de él (curl 7.88 o más nuevo)
  if [[ ${https_proxy:-}${HTTPS_PROXY:-}${all_proxy:-}${ALL_PROXY:-} ]]; then
    curl -sk --max-time 15 -o /dev/null -w '%{certs}' "$1/" 2>/dev/null | openssl x509 >"$TMP/cert.pem" 2>/dev/null && return 0
  fi
  timeout 15 openssl s_client -connect "$hp" "${sni[@]}" </dev/null 2>/dev/null | openssl x509 >"$TMP/cert.pem" 2>/dev/null || { echo "$hp no mostró un certificado" >&2; return 1; }
}
cert_pin() { REPLY="sha256//$(openssl x509 -in "$TMP/cert.pem" -pubkey -noout | openssl pkey -pubin -outform der 2>/dev/null | openssl dgst -sha256 -binary | openssl base64)"; [[ ${#REPLY} == 52 ]]; }
cert_field() { REPLY=$(openssl x509 -in "$TMP/cert.pem" -noout "$1" 2>/dev/null | sanitize | head -1); REPLY=${REPLY#*=}; REPLY=${REPLY# }; }
cert_for() { # servidor: ¿el certificado es para ese nombre? Docker exige que figure en subjectAltName
  local how=-checkhost; [[ $1 =~ ^[0-9.]+$ ]] && how=-checkip
  openssl x509 -in "$TMP/cert.pem" -noout -text | grep -q 'Subject Alternative Name' && openssl x509 -in "$TMP/cert.pem" -noout "$how" "$1" | grep -q 'does match'
}
cert_ask() { # url: muestra el certificado y pregunta qué hacer. rc 0 si hay que reintentar
  local url=$1 pin='' h to by end fp old=${PINS[$1]-} title='CERTIFICADO SIN VERIFICAR'; local -a Q=() O=()
  host_of "$url"; h=$REPLY
  if _spin 'Leyendo el certificado…' cert_fetch "$url" && cert_pin; then
    pin=$REPLY
    [[ $old != "$pin" ]] || { echo "$h redirige a otro servidor que no usa ese certificado" >"$TMP/err"; return 1; }
    cert_field -subject; to=$REPLY; cert_field -issuer; by=$REPLY; cert_field -enddate; end=$REPLY
    fp=$(openssl x509 -in "$TMP/cert.pem" -noout -fingerprint -sha256); fp=${fp#*=}
  fi
  if [[ $old && $pin ]]; then title='⚠ EL CERTIFICADO CAMBIÓ'; Q=("$h ya no usa el certificado que aceptaste." 'Puede ser una renovación, o alguien haciéndose pasar por el servidor.')
  else Q=("$h usa un certificado que esta máquina no reconoce."); fi
  if [[ $pin ]]; then
    Q+=('' "para    ${to:0:COLS-22}" "emisor  ${by:0:COLS-22}" "vence   $end")
    openssl x509 -in "$TMP/cert.pem" -noout -checkend 0 >/dev/null 2>&1 || Q+=('        ⚠ ya venció')
    cert_for "${h%:*}" || Q+=("        ⚠ no es para el nombre ${h%:*}")
    Q+=("huella  ${fp:0:48}" "        ${fp:48}"); O=('a|Aceptar solo este certificado')
  else Q+=('No se pudo leer para mostrarlo.'); fi
  O+=("n|No verificar nunca ${h:0:COLS-40}" 't|No verificar ningún servidor' 'c|Cancelar')
  [[ $title == ⚠* ]] && O=('c|Cancelar' "${O[@]:0:${#O[@]}-1}")
  REPLY=c; POPUP_TXT=("${Q[@]}" ''); popup_txt "$title" "${O[@]}" || REPLY=c
  case $REPLY in
    a) pin_set "$url" "$pin" ;;
    n) pin_set "$url" '*' ;;
    t) tls_todo 1 || { echo 'no aceptaste el certificado: no se mandó ninguna clave' >"$TMP/err"; return 1; } ;;
    *) echo 'no aceptaste el certificado: no se mandó ninguna clave' >"$TMP/err"; return 1 ;;
  esac
}
tls_todo() { # 1 deja de verificar todos los servidores, 0 vuelve a verificar
  if (($1)); then
    confirm 'NO VERIFICAR NINGÚN SERVIDOR' 'Vale para registrys, Docker Hub, GitHub, Gitea y git, hasta que lo cambies.' 'Cualquiera en el medio de la red puede hacerse pasar por ellos y quedarse' 'con tus claves.' '' '¿Dejar de verificar?' || return 1
    conf_edit '.sin_verificar = true'; TLS_OFF=1
  else conf_edit 'del(.sin_verificar)'; INSEGURO=0 TLS_OFF=0; fi
}
screen_certs() { # excepciones guardadas
  local i; local -a U O T
  while :; do
    pins_load; mapfile -t U < <(printf '%s\n' "${!PINS[@]}" | sort); ((${#PINS[@]})) || U=()
    if ((TLS_OFF)); then T=('⚠ No se verifica ningún servidor.'); O=('v|Volver a verificar los servidores')
    else T=('Se verifican todos los servidores, salvo los de esta lista.'); O=('v|No verificar ningún servidor'); fi
    ((${#U[@]})) && T+=('Elegí uno para olvidar la excepción.')
    for i in "${!U[@]}"; do host_of "${U[i]}"; O+=("$((i + 1))|${REPLY:0:COLS-44} · $([[ ${PINS[${U[i]}]} == '*' ]] && echo 'sin verificar' || echo 'certificado aceptado')"); done
    POPUP_TXT=("${T[@]}" ''); popup_txt CERTIFICADOS "${O[@]}" || return 0
    if [[ $REPLY == v ]]; then tls_todo $((TLS_OFF ^ 1)) || continue; ((TLS_OFF)) || toast ok 'Se vuelven a verificar los servidores'; return; fi
    i=$((REPLY - 1)); host_of "${U[i]}"
    confirm 'OLVIDAR EXCEPCIÓN' "$REPLY" '' 'La próxima vez se verifica, y si hace falta te vuelvo a preguntar.' '¿Olvidarla?' && pin_drop "${U[i]}"
  done
}

# git: lo mismo que ya se eligió para el servidor, y solo para él
tls_git() { # url: GIT_TLS = opciones para git
  GIT_TLS=(); base_of "$1"; local p=${PINS[${REPLY:-x}]-}
  if ((TLS_OFF)); then GIT_TLS=(-c http.sslVerify=false)
  elif [[ $p ]]; then GIT_TLS=(-c "http.$REPLY/.sslVerify=false"); [[ $p == '*' ]] || GIT_TLS+=(-c "http.$REPLY/.pinnedPubkey=$p"); fi
}
# antes de salir a la terminal con git: si el certificado va a dar problema, pregunta acá
tls_pre() { [[ $1 != https://* ]] || ((TLS_OFF)) || SPIN_CANCEL=1 spin 'Revisando el certificado…' http "$1/" '' '' || { err_text; toast err "$REPLY"; return 1; }; }

# Docker verifica por su cuenta: para bajar y subir necesita el certificado en su carpeta.
# Con localhost no hace falta, ahí no lo exige.
docker_trust() { # url
  local url=$1 hp h d su=''; [[ ! ${DT_NO[$url]-} ]] || return 0
  if [[ ! ${PINS[$url]-} ]]; then ((TLS_OFF)) || return 0; curl -s --max-time 8 -o /dev/null "$url/v2/"; [[ $? == 60 ]] || return 0; fi
  host_of "$url"; hp=$REPLY h=${hp%:*}; [[ $h == localhost || $h == 127.* ]] && return 0
  dp_sock 2>/dev/null || return 0   # el Docker es de otra máquina
  spin 'Leyendo el certificado…' cert_fetch "$url" && cert_pin && [[ ${PINS[$url]-*} == @("$REPLY"|'*') || $TLS_OFF == 1 ]] || return 0
  d=/etc/docker/certs.d/$hp
  [[ -r $d/ca.crt ]] && tr -d '\n' <"$d/ca.crt" | grep -qF -e "$(tr -d '\n' <"$TMP/cert.pem")" && return 0
  DT_NO[$url]=1
  if ! cert_for "$h" || ! openssl x509 -in "$TMP/cert.pem" -noout -checkend 0 >/dev/null 2>&1; then
    confirm 'DOCKER NO LO VA A ACEPTAR' "El certificado venció o no es para el nombre $h." 'Hekaton puede explorar el registry, pero Docker no va a bajar ni subir' 'imágenes hasta que renueves el certificado o agregues esta dirección a' "insecure-registries, en /etc/docker/daemon.json: $hp" 'y después: sudo systemctl reload docker' '' '¿Seguir?'; return; fi
  ((EUID)) && su=sudo
  confirm 'QUE DOCKER TAMBIÉN LO ACEPTE' 'Para bajar y subir imágenes, Docker necesita este certificado.' 'Se agrega en:' "  $d/ca.crt" ${su:+'Te va a pedir la clave de sudo.'} '' '¿Agregarlo?' || return 0
  # shellcheck disable=SC2016
  if PAUSE=0 outside "CERTIFICADO ▸ $hp" $su sh -c 'umask 022; mkdir -p "$1" && cat "$2" >>"$1/ca.crt"' sh "$d" "$TMP/cert.pem"; then unset "DT_NO[$url]"; toast ok 'Docker ya acepta ese certificado'; else toast err 'No se pudo agregar el certificado para Docker'; fi
  return 0
}
reg_cert() { # url: revisa el certificado de un registry de la lista
  [[ $1 == https://* ]] || { toast info 'Este registry no usa https: no tiene certificado'; return; }
  ((TLS_OFF)) && { screen_certs; return; }
  if [[ ${PINS[$1]-} == '*' ]]; then confirm 'SIN VERIFICAR' 'Elegiste no verificar este servidor.' '' '¿Volver a verificarlo?' || return; pin_drop "$1"; fi
  if SPIN_CANCEL=1 spin 'Revisando el certificado…' http "$1/v2/" '' ''; then
    TOAST=''; unset "DT_NO[$1]"; docker_trust "$1"
    [[ $TOAST ]] || { case ${PINS[$1]-} in '*') toast info 'Sin verificar' ;; '') toast ok 'El certificado es válido' ;; *) toast ok 'Es el certificado que aceptaste' ;; esac; }
  else err_text; toast err "$REPLY"; fi
}
