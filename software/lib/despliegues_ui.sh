# shellcheck shell=bash
# Pantallas de despliegues: configuración de un contenedor, historial y avance.

dp_name() { # código: REPLY = cómo se llama para la persona
  case $1 in
    img) REPLY='imagen' ;; port) REPLY='puerto' ;; vol) REPLY='volumen' ;; net) REPLY='red' ;; env) REPLY='variable' ;; cmd) REPLY='comando' ;; ent) REPLY='entrada' ;;
    rst) REPLY='reinicio' ;; mem) REPLY='memoria' ;; cpu) REPLY='cpu' ;; usr) REPLY='usuario' ;; dir) REPLY='directorio' ;; hst) REPLY='nombre de equipo' ;;
    prv) REPLY='privilegiado' ;; arm) REPLY='borrar al parar' ;; lbl) REPLY='etiqueta' ;; *) REPLY='otro' ;;
  esac
}
dp_value() { # código valor: REPLY = el valor, o qué significa que esté vacío
  REPLY=$2
  case $1 in prv|arm) [[ $2 == 1 ]] && REPLY='sí' || REPLY='no' ;; esac
  [[ $REPLY ]] || case $1 in img|port|vol|net|env|lbl|otr) ;; mem|cpu) REPLY='sin límite' ;; hst) REPLY='automático' ;; *) REPLY='lo que diga la imagen' ;; esac
}
# filas para la tabla: manifiesto y, si hay, el de partida para marcar lo cambiado
dp_rows() {
  local id c n v m -; set -o pipefail
  mjq -rn --slurpfile a "$1" --slurpfile b "${2:-$1}" 'include "manifiesto"; ([cambios($b[0]; $a[0]) | "\(.[1]):\(.[2])"]) as $x
    | $a[0] | filas | . + [(if "\(.[1]):\(.[2])" | IN($x[]) then "●" else " " end)] | linea' |
    while IFS=$US read -r id c n v m; do dp_value "$c" "$v"; v=$REPLY; dp_name "$c"; printf '%s\n' "$id$US$m $REPLY$US$n$US$v"; done
}
dp_diff() { # manifiesto_antes manifiesto_después [corto]
  local s c n a b t
  mjq -rn --slurpfile a "$1" --slurpfile b "$2" 'include "manifiesto"; cambios($a[0]; $b[0]) | linea' |
    while IFS=$US read -r s c n a b; do
      dp_value "$c" "$a"; a=$REPLY; dp_value "$c" "$b"; b=$REPLY; dp_name "$c"; t="$REPLY${n:+ $n}"
      case ${3:-}$s in
        corto~) echo "~ $t: $a → $b" ;; corto+) echo "+ $t${b:+: $b}" ;; corto-) echo "- $t${a:+: $a}" ;;
        '~') echo "- $t: $a"; echo "+ $t: $b" ;; +) echo "+ $t: $b" ;; -) echo "- $t: $a" ;;
      esac
    done
}
dp_sum() { # antes después: REPLY = resumen de una línea para el historial
  local -a A; mapfile -t A < <(dp_diff "$1" "$2" corto); REPLY=${A[0]-}; ((${#A[@]} > 1)) && REPLY+="  (+$((${#A[@]} - 1)))"
}

# ── confirmar y mirar el avance ─────────────────────────────────────────────
dp_confirm() { # título antes después contenedor_actual
  local w=$((COLS - 12)) c d x; local -a A=() Q=()
  if [[ -s $2 ]]; then
    mapfile -t A < <(dp_diff "$2" "$3" corto); Q=("${A[@]:0:7}"); ((${#A[@]} > 7)) && Q+=("… y $((${#A[@]} - 7)) más"); ((${#A[@]})) || Q=('Misma configuración.')
    Q+=('')
  else Q=('Se crea el contenedor con esta configuración y se arranca.'); fi
  if [[ ${4:-} && $(docker inspect --format '{{.State.Status}}' "$4" 2>/dev/null) == running ]]; then
    IFS=$US read -r c d < <(mjq -rn --slurpfile a "$2" --slurpfile b "$3" 'include "manifiesto"; [choques($a[0]; $b[0])][0] // empty | linea')
    case ${c:-} in
      port) Q+=("Usan el mismo puerto ($d): se detiene el actual y arranca el nuevo." 'Hay un corte breve.') ;;
      vol) Q+=('Escriben en el mismo volumen: se detiene el actual y arranca el nuevo.' 'Hay un corte breve.') ;;
      ?*) Q+=('No pueden andar a la vez: se detiene el actual y arranca el nuevo.' 'Hay un corte breve.') ;;
      *) Q+=('Arranca el nuevo al lado y, cuando ande, se detiene el actual.') ;;
    esac
    Q+=('Si el nuevo no levanta, vuelve solo al actual.' 'Lo escrito adentro y fuera de los volúmenes no pasa al nuevo.')
    jq -e '.HostConfig.AutoRemove' "$2" >/dev/null && Q+=('⚠ Es --rm: al detenerse, Docker borra el actual.')
    x=$(docker ps -aq | xargs -r docker inspect | jq -r --arg m "container:$4" '[.[] | select(.HostConfig.NetworkMode == $m) | .Name[1:]] | join(" ")')
    [[ $x ]] && Q+=("⚠ Comparten su red y van a quedar sin conexión: $x")
  fi
  jq -e '(.Labels // {})["com.docker.compose.project"]' "$3" >/dev/null && Q+=('⚠ Es de docker compose: el próximo «up» puede deshacer este cambio.')
  for c in "${!Q[@]}"; do Q[c]=${Q[c]:0:w}; done
  confirm "$1" "${Q[@]}"
}
dp_watch() { # carpeta rev: despliega mostrando el avance. rc del despliegue
  local pid live=1 rc=0 t0=$SECONDS t l i n=0 FILTER='' FILTERING=0 STEPS="$TMP/pasos" name=${1##*/}; local -a A G=()
  : >"$STEPS"; rm -f "$1/fallo.log"; TOAST=''
  dp_deploy "$1" "$2" </dev/null >/dev/null 2>"$TMP/dperr" & pid=$!
  while :; do
    if ((live)); then t=$((SECONDS - t0)); kill -0 "$pid" 2>/dev/null || { wait "$pid"; rc=$?; live=0; ((rc)) && [[ -s $1/fallo.log ]] && mapfile -t G < <(tail -n 12 "$1/fallo.log"); }; fi
    mapfile -t A <"$STEPS"
    top "DESPLEGAR ▸ $name" "revisión $2 · ${t}s "
    if ((live)); then hints 'un momento|no se corta a la mitad, aunque cierres la terminal'; else hints 'enter|volver'; fi
    put ''
    for i in "${!A[@]}"; do
      l=${A[i]#*|}; l=${l:0:COLS-8}
      case ${A[i]%%|*} in
        +) put "  $CYA✓ $TXT$l" ;; -) put "  $RED✗ $TXT$l" ;; !) put "  $YEL▲ $TXT$l" ;;
        *) ((live && i == ${#A[@]} - 1)) && put "  $YEL${SPIN_FRAMES[n++ % 8]} $TXT$l" || put "  $RED3▪ $DIM$l" ;;
      esac
    done
    if ((!live)); then
      put ''
      if ((rc == 0)); then put "  $B${CYA}DESPLEGADO"; else put "  $B${RED}NO SE PUDO DESPLEGAR"; fi
      ((${#G[@]})) && { put ''; put "  ${RED2}últimas líneas del contenedor que falló"; for l in "${G[@]}"; do put "    $DIM${l:0:COLS-6}"; done; }
    fi
    bottom; read_key "$( ((live)) && echo 0.2 || echo 5)"
    ((live)) || [[ $KEY == TICK || $KEY == NONE ]] || return $rc
  done
}

# ── configuración ───────────────────────────────────────────────────────────
ed() { # filtro [args de jq]: aplica un cambio al borrador
  local f=$1; shift
  mjq "$@" "include \"manifiesto\"; $f | arreglar" "$MAN" >"$MAN.new" 2>"$TMP/err" && mv "$MAN.new" "$MAN" || { err_text; toast err "$REPLY"; return 1; }
}
mget() { mjq -r "$@" "$MAN"; }
trim() { REPLY=${1#"${1%%[![:space:]]*}"}; REPLY=${REPLY%"${REPLY##*[![:space:]]}"}; }
dp_port() { # [índice puerto/proto]
  local i=${1:-} k=${2:-} ip='' hp='' a
  local -a F_LABEL=('puerto de afuera' 'puerto del contenedor' 'protocolo' 'solo en la dirección') F_VAL=('' "${k%%/*}" "${k##*/}" '') F_TYPE=(text text 'tcp,udp,sctp' text)
  local -a F_HINT=('el que abrís en esta máquina · vacío: Docker elige uno libre' 'en el que escucha el programa adentro' '←→ cambia' 'opcional · 127.0.0.1 para que no se vea desde otras máquinas')
  [[ $k ]] && { hp=$(mget --arg k "$k" --argjson i "$i" '.HostConfig.PortBindings[$k][$i].HostPort // ""'); ip=$(mget --arg k "$k" --argjson i "$i" '.HostConfig.PortBindings[$k][$i].HostIp // ""'); F_VAL[0]=$hp F_VAL[3]=$ip; } || F_VAL[2]=tcp
  while form 'PUERTO' 'ACEPTAR'; do
    hp=${F_VAL[0]// /} a=${F_VAL[1]// /} ip=${F_VAL[3]// /}
    if [[ ! $a =~ ^[0-9]{1,5}$ ]] || ((10#$a < 1 || 10#$a > 65535)) || { [[ $hp && ! $hp =~ ^[0-9]{1,5}(-[0-9]{1,5})?$ ]]; }; then confirm 'PUERTO INVÁLIDO' 'Los puertos son números del 1 al 65535.' '¿Corregirlo?' || return; continue; fi
    [[ $k ]] && { ed 'del(.HostConfig.PortBindings[$k][$i])' --arg k "$k" --argjson i "$i" || return; }
    ed '.HostConfig.PortBindings[$k] += [{HostIp: $ip, HostPort: $hp}]' --arg k "$a/${F_VAL[2]}" --arg ip "$ip" --arg hp "$hp"; return
  done
}
dp_env() { # [nombre] · con «lbl» como segundo dato, edita una etiqueta
  local k=${1:-} t=${2:-env} v=''
  local -a F_LABEL=('nombre' 'valor') F_VAL=("$k" '') F_TYPE=(text text) F_HINT=('sin espacios ni signo igual' 'tal cual, sin comillas')
  if [[ $k ]]; then
    if [[ $t == env ]]; then v=$(mget --arg k "$k" '[.Env[] | select(split("=")[0] == $k)][0] | .[($k | length) + 1:]'); else v=$(mget --arg k "$k" '.Labels[$k]'); fi
    [[ $v == *$'\n'* ]] && { toast err 'Tiene varias líneas: editalo en el manifiesto con M'; return; }
    F_VAL[1]=$v
  fi
  form "$([[ $t == env ]] && echo 'VARIABLE' || echo 'ETIQUETA')" 'ACEPTAR' || return
  trim "${F_VAL[0]}"; [[ $REPLY && $REPLY != *[[:space:]=]* ]] || { toast err 'El nombre no puede estar vacío ni tener espacios o ='; return; }
  # el valor puede ser una clave: va por un archivo, no como argumento
  if [[ $t == env ]]; then
    # shellcheck disable=SC2016
    ed '($n + "=" + $v) as $x | (.Env // []) as $e | .Env = (if any($e[]; split("=")[0] == $k) then [$e[] | if split("=")[0] == $k then $x elif split("=")[0] == $n then empty else . end] else [$e[] | select(split("=")[0] != $n)] + [$x] end)' \
      --arg k "$k" --arg n "$REPLY" --rawfile v <(printf %s "${F_VAL[1]}")
  else ed 'del(.Labels[$k]) | .Labels[$n] = $v' --arg k "$k" --arg n "$REPLY" --rawfile v <(printf %s "${F_VAL[1]}"); fi
}
dp_vol() { # [b|m índice]
  local t=${1:-} i=${2:-0} s='' d='' ro='' rest='' x
  case $t in
    b) x=$(mget --argjson i "$i" '.HostConfig.Binds[$i]'); IFS=: read -r s d rest <<<"$x"; [[ ,$rest, == *,ro,* ]] && ro=1; rest=$(tr , '\n' <<<"$rest" | grep -vxE 'ro|rw|' | paste -sd,) ;;
    m) s=$(mget --argjson i "$i" '.HostConfig.Mounts[$i].Source // ""'); d=$(mget --argjson i "$i" '.HostConfig.Mounts[$i].Target'); [[ $(mget --argjson i "$i" '.HostConfig.Mounts[$i].ReadOnly') == true ]] && ro=1 ;;
  esac
  local -a F_LABEL=('origen' 'destino' 'permiso') F_VAL=("$s" "$d" "$([[ $ro ]] && echo 'solo lectura' || echo 'lectura y escritura')") F_TYPE=(text text 'lectura y escritura,solo lectura')
  local -a F_HINT=('carpeta de esta máquina (/datos, ~/datos) o nombre de un volumen de Docker' 'carpeta adentro del contenedor, empieza con /' '←→ cambia')
  while form 'VOLUMEN' 'ACEPTAR'; do
    trim "${F_VAL[0]}"; s=$REPLY; trim "${F_VAL[1]}"; d=$REPLY; [[ $s == '~'/* ]] && s=$HOME${s:1}
    if [[ $d != /* || $s$d == *:* || ! ($s == /* || $s =~ ^[A-Za-z0-9][A-Za-z0-9_.-]+$) ]]; then confirm 'VOLUMEN INVÁLIDO' 'El origen es una carpeta completa (/datos) o un nombre de volumen.' 'El destino empieza con /. Ninguno puede llevar dos puntos.' '¿Corregirlo?' || return; continue; fi
    [[ $s == /* && ! -e $s ]] && { confirm 'LA CARPETA NO EXISTE' "$s" '' 'Si seguís, Docker la crea vacía y a nombre de root.' '¿Usarla igual?' || continue; }
    [[ ${F_VAL[2]} == 'solo lectura' ]] && ro=ro || ro=''
    if [[ $t == m ]]; then ed '.HostConfig.Mounts[$i] |= (.Source = $s | .Target = $d | .ReadOnly = ($r == "ro"))' --argjson i "$i" --arg s "$s" --arg d "$d" --arg r "$ro"; return; fi
    x="$s:$d"; rest="${rest:+$rest}${ro:+${rest:+,}ro}"; [[ $rest ]] && x+=":$rest"
    if [[ $t == b ]]; then ed '.HostConfig.Binds[$i] = $x' --argjson i "$i" --arg x "$x"; else ed '.HostConfig.Binds += [$x]' --arg x "$x"; fi; return
  done
}
dp_net() { # [red]
  local n=${1:-} i ks=123456789abcdefghijklmnoprstuvwxyz; local -a O=() N=()
  if [[ ! $n ]]; then
    mapfile -t N < <(docker network ls --format '{{.Name}}' | sort); for i in "${!N[@]}"; do ((i < ${#ks})) && O+=("${ks:i:1}|${N[i]}"); done
    popup '¿A QUÉ RED?' '+|crear una red nueva' "${O[@]}" || return
    if [[ $REPLY == + ]]; then
      ask 'RED NUEVA' 'nombre' '' 'letras, números, _ . -' || return; n=$REPLY
      spin 'Creando la red…' docker network create "$n" || { err_text; toast err "$REPLY"; return; }
    else i=${ks%%"$REPLY"*}; n=${N[${#i}]}; fi
    case $n in
      host|none) ed '.HostConfig.NetworkMode = $n' --arg n "$n"; return ;;
      *) ed '(if .HostConfig.NetworkMode | IN("host", "none") or startswith("container:") then .HostConfig.NetworkMode = $n else . end) | .NetworkingConfig.EndpointsConfig[$n] //= {}' --arg n "$n"; [[ $n == bridge ]] && return ;;
    esac
  fi
  [[ $n == bridge ]] && { toast info 'La red bridge no tiene nada para configurar: con n agregás otra'; return; }
  # shellcheck disable=SC2016
  local -a F_LABEL=('otros nombres' 'ip fija') F_VAL=("$(mget --arg n "$n" '.NetworkingConfig.EndpointsConfig[$n].Aliases // [] | join(" ")')" "$(mget --arg n "$n" '.NetworkingConfig.EndpointsConfig[$n].IPAMConfig.IPv4Address // ""')")
  local -a F_TYPE=(text text) F_HINT=('opcional · con qué otros nombres lo encuentran en esta red, separados por espacio' 'opcional · dentro del rango de la red')
  form "RED ▸ $n" 'ACEPTAR' || return
  ed '.NetworkingConfig.EndpointsConfig[$n] |= (.Aliases = ($a | split(" ") | map(select(. != ""))) | .IPAMConfig.IPv4Address = $ip | (if $ip == "" then del(.IPAMConfig.IPv4Address) else . end) | (if .IPAMConfig == {} then del(.IPAMConfig) else . end) | (if .Aliases == [] then del(.Aliases) else . end))' \
    --arg n "$n" --arg a "${F_VAL[0]}" --arg ip "${F_VAL[1]// /}"
}
dp_words() { # campo título ayuda: comando o entrada, separados en palabras
  local v; local -a W
  [[ $(mget --arg k "$1" '.[$k] // [] | any(.[]; contains("\n"))') == true ]] && { toast err 'Tiene varias líneas: editalo en el manifiesto con M'; return; }
  local -a F_LABEL=("$2") F_VAL=("$(mget --arg k "$1" 'include "manifiesto"; .[$k] | palabras')") F_TYPE=(text) F_HINT=("$3")
  form "${2^^}" 'ACEPTAR' || return
  split_words "${F_VAL[0]}" || { toast err 'Comillas sin cerrar'; return; }
  if ((${#W[@]})); then ed '.[$k] = $w' --arg k "$1" --argjson w "$(printf '%s\n' "${W[@]}" | jq -Rsc 'split("\n")[:-1]')"; else ed 'del(.[$k])' --arg k "$1"; fi
}
dp_text() { # campo título ayuda
  local -a F_LABEL=("$2") F_VAL=("$(mget --arg k "$1" '.[$k] // ""')") F_TYPE=(text) F_HINT=("$3")
  form "${2^^}" 'ACEPTAR' || return; trim "${F_VAL[0]}"
  ed 'if $v == "" then del(.[$k]) else .[$k] = $v end' --arg k "$1" --arg v "$REPLY"
}
dp_edit() { # id de la fila
  local id=$1 a b v n
  case $id in
    img) ask 'IMAGEN' 'imagen' "$(mget .Image)" 'nombre:versión · si no está en el equipo, se descarga' || return
      valid_ref "$REPLY" || { toast err 'Nombre de imagen inválido'; return; }; [[ $REPLY == "$(mget .Image)" ]] || { ed '.Image = $v' --arg v "$REPLY" && FIJA=0; } ;;
    port:*) IFS=: read -r _ a b <<<"$id"; dp_port "$a" "$b" ;;
    env:*) dp_env "${id#env:}" ;; lbl:*) dp_env "${id#lbl:}" lbl ;;
    vol:*) IFS=: read -r _ a b <<<"$id"; dp_vol "$a" "$b" ;;
    net:) toast info 'Es una red especial: con n elegís otra' ;; net:*) dp_net "${id#net:}" ;;
    cmd) dp_words Cmd 'comando' 'vacío: el de la imagen · usá comillas si una parte tiene espacios' ;;
    ent) dp_words Entrypoint 'entrada' 'programa que recibe el comando · vacío: el de la imagen' ;;
    usr) dp_text User 'usuario' 'nombre o número, con grupo si hace falta: 1000:1000 · vacío: el de la imagen' ;;
    dir) dp_text WorkingDir 'directorio' 'carpeta en la que arranca · vacío: la de la imagen' ;;
    hst) dp_text Hostname 'nombre de equipo' 'cómo se ve a sí mismo · vacío: automático' ;;
    rst) popup 'REINICIO' 'n|nunca' 'u|siempre, salvo que lo detengas (unless-stopped)' 'a|siempre (always)' 'f|solo si falla (on-failure)' || return
      case $REPLY in n) v='' ;; u) v=unless-stopped ;; a) v=always ;; f) v=on-failure ;; esac
      ed 'if $v == "" then del(.HostConfig.RestartPolicy) else .HostConfig.RestartPolicy = {Name: $v} | del(.HostConfig.AutoRemove) end' --arg v "$v" ;;
    mem) local -a F_LABEL=('memoria') F_VAL=("$(mjq -r 'include "manifiesto"; .HostConfig.Memory | tamano' "$MAN")") F_TYPE=(text) F_HINT=('512m, 2g… · vacío: sin límite')
      form 'MEMORIA' 'ACEPTAR' || return; v=${F_VAL[0]// /}; v=${v,,}; v=${v%b}
      [[ $v =~ ^([0-9]+)([kmg]?)$|^$ ]] || { toast err 'Se escribe como 512m o 2g'; return; }
      n=0; [[ $v ]] && { n=$((10#${BASH_REMATCH[1]})); case ${BASH_REMATCH[2]} in k) ((n *= 1024)) ;; m) ((n *= 1048576)) ;; g) ((n *= 1073741824)) ;; esac; }
      ((n == 0 || n >= 6291456)) || { toast err 'Docker pide 6m como mínimo'; return; }
      # el límite con swap se calcula sobre la memoria: si cambia una, el otro se recalcula solo
      ed 'del(.HostConfig.MemorySwap, .HostConfig.Memory) | if $n > 0 then .HostConfig.Memory = $n else . end' --argjson n "$n" ;;
    cpu) local -a F_LABEL=('cpu') F_VAL=("$(mget '(.HostConfig.NanoCpus // 0) | if . == 0 then "" else . / 1e9 end')") F_TYPE=(text) F_HINT=('cantidad de núcleos: 0.5, 2… · vacío: sin límite')
      form 'CPU' 'ACEPTAR' || return; v=${F_VAL[0]// /}; v=${v/,/.}; [[ $v =~ ^([0-9]+([.][0-9]+)?)?$ ]] || { toast err 'Se escribe como 0.5 o 2'; return; }
      ed 'del(.HostConfig.NanoCpus) | if $n > 0 then .HostConfig.NanoCpus = ($n * 1e9 | floor) else . end' --argjson n "${v:-0}" ;;
    prv) ed '.HostConfig.Privileged = (.HostConfig.Privileged | not)' ;;
    arm) ed '.HostConfig.AutoRemove = (.HostConfig.AutoRemove | not) | if .HostConfig.AutoRemove then del(.HostConfig.RestartPolicy) else . end' ;;
    otr:*) toast info 'Esto se cambia en el manifiesto completo, con M' ;;
  esac
}
dp_drop() { # id: quita esa fila
  local id=$1 a b
  case $id in
    port:*) IFS=: read -r _ a b <<<"$id"; ed 'del(.HostConfig.PortBindings[$k][$i])' --arg k "$b" --argjson i "$a" ;;
    env:*) ed '.Env |= map(select(split("=")[0] != $k))' --arg k "${id#env:}" ;; lbl:*) ed 'del(.Labels[$k])' --arg k "${id#lbl:}" ;;
    vol:b:*) ed 'del(.HostConfig.Binds[$i])' --argjson i "${id##*:}" ;; vol:m:*) ed 'del(.HostConfig.Mounts[$i])' --argjson i "${id##*:}" ;;
    net:?*) ed 'del(.NetworkingConfig.EndpointsConfig[$k])' --arg k "${id#net:}" ;;
    cmd) ed 'del(.Cmd)' ;; ent) ed 'del(.Entrypoint)' ;; usr) ed 'del(.User)' ;; dir) ed 'del(.WorkingDir)' ;; hst) ed 'del(.Hostname)' ;;
    mem) ed 'del(.HostConfig.Memory, .HostConfig.MemorySwap)' ;; cpu) ed 'del(.HostConfig.NanoCpus)' ;; rst) ed 'del(.HostConfig.RestartPolicy)' ;;
    *) toast info 'Esta línea no se puede quitar' ;;
  esac
}
dp_full() { # el manifiesto entero, en el editor
  jq . "$MAN" >"$TMP/manifiesto.json"; edit_file "$TMP/manifiesto.json" 'manifiesto completo' || return
  if ! jq -e 'type == "object" and (.Image | type == "string") and ((.HostConfig // {}) | type == "object")' "$TMP/manifiesto.json" >/dev/null 2>"$TMP/err"; then
    err_text; draft_save "$TMP/manifiesto.json" manifiesto.json; toast err "No es un manifiesto válido, no lo apliqué. Quedó en $REPLY"; return; fi
  [[ $(jq -r .Image "$TMP/manifiesto.json") == "$(mget .Image)" ]] || FIJA=0
  mjq 'include "manifiesto"; arreglar' "$TMP/manifiesto.json" >"$MAN.new" 2>"$TMP/err" && mv "$MAN.new" "$MAN" || { err_text; toast err "$REPLY"; }
}

# screen_config carpeta rev: parte de esa revisión. Sin carpeta, es un contenedor nuevo: '' nombre imagen
screen_config() {
  eval "$list_vars"
  local D=$1 N=$2 MAN="$TMP/borrador.json" ORIG="$TMP/partida.json" CURF="$TMP/actual.json" FIJA=1 NOMARK=1 a id cur='' cid='' name n HK ch rv=''
  [[ $D ]] && rv="revisión $N"
  local -a SPEC=('QUÉ|19' 'NOMBRE|30' 'VALOR|*')
  if [[ $D ]]; then
    name=${D##*/}; dp_cur "$D"; cur=$REPLY; dp_file "$D" "$N"; jq .manifiesto "$REPLY" >"$ORIG"; : >"$CURF"; [[ ! $cur ]] || { dp_file "$D" "$cur"; jq .manifiesto "$REPLY" >"$CURF"; }; cid=$(docker inspect --type container --format '{{.Id}}' "$name" 2>/dev/null)
  else
    name=$N; FIJA=0; : >"$CURF"; jq -n --arg i "$3" '{Image: $i, HostConfig: {NetworkMode: "bridge"}, NetworkingConfig: {EndpointsConfig: {bridge: {}}}}' >"$ORIG"
  fi
  cp "$ORIG" "$MAN"; ROWC=dp_color
  HK=('↑↓|mover' 'enter|cambiar' 'n|agregar' 'd|quitar' 'p|actualizar la imagen' 'M|manifiesto completo' 'c|ver cambios' 'x|desplegar' '/|filtrar' 'q|volver')
  tbl_load 'Leyendo…' dp_rows "$MAN" "$ORIG"
  while :; do
    cmp -s "$ORIG" "$MAN" && ((FIJA || !${#D})) && ch='' || ch='● con cambios sin desplegar'
    tbl_show "CONFIGURACIÓN ▸ $name" "$ch  $rv "; read_key 5; list_key && continue
    list_id; id=$REPLY a=$KEY
    case $a in
      ENTER|e) [[ $id ]] && dp_edit "$id" ;;
      n) popup 'AGREGAR' 'p|puerto' 'v|variable' 'm|volumen o carpeta' 'r|red' 'e|etiqueta' || continue
        case $REPLY in p) dp_port ;; v) dp_env ;; m) dp_vol ;; r) dp_net ;; e) dp_env '' lbl ;; esac ;;
      d|DEL) [[ $id ]] && dp_drop "$id" ;;
      p) n=$(mget .Image); [[ $n == sha256:* ]] && { toast err 'Esta imagen no tiene nombre para buscarla'; continue; }
        img_pull "$n" && { FIJA=0; toast ok 'Imagen al día: con x se despliega'; } ;;
      M) dp_full ;;
      c) PMODE=diff pager "CAMBIOS ▸ $name" 0 dp_diff "$ORIG" "$MAN"; continue ;;
      x) [[ $D ]] && cmp -s "$CURF" "$MAN" && ((FIJA)) && { toast info 'No hay cambios para desplegar'; continue; }
        dp_confirm "DESPLEGAR ▸ $name" "$CURF" "$MAN" "$cid" || continue
        dp_launch && return 0; [[ $D ]] && return 1; continue ;;
      q|ESC|LEFT) [[ $ch ]] && { confirm 'SALIR SIN DESPLEGAR' 'Los cambios que hiciste se pierden.' || continue; }; return 1 ;;
      *) continue ;;
    esac
    tbl_load 'Leyendo…' dp_rows "$MAN" "$ORIG"
  done
}
dp_color() { [[ $2 == ●* ]] && RC=$YEL; [[ $1 == otr:* ]] && RC=$DIM; return 0; }
dp_launch() { # guarda el borrador como revisión nueva y la despliega
  local nota src; dp_sum "$CURF" "$MAN" 2>/dev/null; nota=$REPLY
  if [[ $D ]]; then dp_file "$D" "$N"; src=$REPLY; ((FIJA)) || nota="imagen actualizada${nota:+ · $nota}"
  else
    dp_root 2>"$TMP/err" || { err_text; toast err "$REPLY"; return 1; }
    src="$REPLY/$name"; (umask 077; mkdir -p "$src"); D=$src; nota='creado con Hekaton'; echo '{}' >"$TMP/vacio.json"; src="$TMP/vacio.json"
  fi
  jq -c --slurpfile m "$MAN" --argjson f "$FIJA" '{contenedor: "", imagen_id: (if $f == 1 then .imagen_id else "" end), digest: (if $f == 1 then .digest else "" end), manifiesto: $m[0]}' "$src" >"$TMP/rev.json" &&
    dp_add "$D" "$TMP/rev.json" new "$cur" "$nota" || { toast err 'No se pudo guardar la revisión'; return 1; }
  dp_watch "$D" "$REPLY"
}

# ── historial ───────────────────────────────────────────────────────────────
dp_hist() { # carpeta: filas, de la más nueva a la más vieja
  local r f e c i n st -; set -o pipefail   # si jq falla, que se vea: antes salía una lista vacía
  docker ps -a --no-trunc --format '{{.ID}} {{.State}}' >"$TMP/estados" || return 1
  dp_cur "$1"
  mjq -rs --arg cur "$REPLY" --rawfile ps "$TMP/estados" 'include "manifiesto"; ($ps | split("\n") | map(split(" ") | select(length > 1) | {key: .[0], value: .[1]}) | from_entries) as $s
    | sort_by(-.rev)[] | [.rev, (if "\(.rev)" == $cur then "\(.rev) ◀" else .rev end), (.fecha | strflocaltime("%d/%m/%y %H:%M")), (if "\(.rev)" == $cur then "cur" else .estado end), ($s[.contenedor] // "-"), .manifiesto.Image, (.nota + (if .error != "" then " ✗ " + .error else "" end))] | linea' "$1"/[0-9]*.json |
    while IFS=$US read -r r n f e st i c; do
      case $e in cur) e='◉ en uso' ;; ok) e='anduvo' ;; bad) e='falló' ;; *) e='sin terminar' ;; esac
      case $st in running) st='en marcha' ;; exited|created) st='detenido' ;; paused) st='en pausa' ;; restarting) st='reiniciando' ;; *) st='no existe' ;; esac
      printf '%s\n' "$r$US$n$US$f$US$e$US$st$US$i$US$c"
    done
}
dp_hcolor() { case $4 in ◉*) RC=$CYA ;; 'falló') RC=$RED ;; 'sin terminar') RC=$YEL ;; esac; }
dp_near() { # carpeta -1|1: REPLY = revisión que anduvo, anterior o siguiente a la actual
  dp_cur "$1" || return 1
  REPLY=$(jq -s --argjson c "$REPLY" --argjson d "$2" '[.[] | select(.estado == "ok") | .rev | select((. - $c) * $d > 0)] | if $d < 0 then max else min end // empty' "$1"/[0-9]*.json); [[ $REPLY ]]
}
dp_goto() { # carpeta rev: pone en uso una revisión guardada
  local c cid; dp_cur "$1"; c=$REPLY; cid=$(docker inspect --type container --format '{{.Id}}' "${1##*/}" 2>/dev/null)
  if [[ $2 == "$c" && $(docker inspect --format '{{.State.Status}}' "${cid:-x}" 2>/dev/null) == running ]]; then toast info "La revisión $2 ya está en uso y en marcha"; return; fi
  : >"$TMP/a.json"; [[ ! $c ]] || { dp_file "$1" "$c"; jq .manifiesto "$REPLY" >"$TMP/a.json"; }; dp_file "$1" "$2"; jq .manifiesto "$REPLY" >"$TMP/b.json"
  dp_confirm "USAR LA REVISIÓN $2" "$TMP/a.json" "$TMP/b.json" "$cid" && dp_watch "$1" "$2"
}
dp_show() { dp_file "$1" "$2"; jq .manifiesto "$REPLY"; }
dp_versus() { # carpeta rev_a rev_b
  local x; dp_file "$1" "$2"; x=$REPLY; dp_file "$1" "$3"; dp_diff <(jq .manifiesto "$x") <(jq .manifiesto "$REPLY") | grep . || echo 'misma configuración'
}
dp_forget() { # carpeta rev
  local c id; dp_cur "$1"; [[ $2 != "$REPLY" ]] || { toast err 'Es la revisión en uso: no se borra'; return; }
  id=$(dp_get "$1" "$2" .contenedor); id=$(docker inspect --type container --format '{{.Id}}' "${id:-x}" 2>/dev/null)
  popup "BORRAR ▸ REVISIÓN $2" ${id:+'c|el contenedor detenido (la revisión queda y se puede recrear)'} 't|todo: la revisión y su contenedor' || return; c=$REPLY
  confirm "BORRAR ▸ REVISIÓN $2" "$([[ $c == c ]] && echo 'Se borra el contenedor guardado de esta revisión.' || echo 'Ya no vas a poder volver a esta revisión.')" 'Lo escrito adentro del contenedor se pierde.' 'Los volúmenes no se tocan.' || return
  [[ ! $id ]] || spin 'Borrando…' docker rm -f "$id" || { err_text; toast err "$REPLY"; return; }
  [[ $c == c ]] || { dp_file "$1" "$2"; rm -f "$REPLY"; }
  toast ok 'Borrado'
}
screen_history() { # carpeta
  eval "$list_vars"
  local D=$1 NOMARK=1 a r c b HK EMPTY='este historial no tiene revisiones'; local -a SPEC=('REV|6' 'FECHA|14|90' 'RESULTADO|12' 'CONTENEDOR|11|80' 'IMAGEN|26|110' 'CAMBIO|*')
  ROWC=dp_hcolor; HK=('↑↓|mover' 'enter|acciones' 'b|atrás' 'f|adelante' 'e|cambiar configuración' 'c|qué cambió' 'v|manifiesto' 'n|nota' 'd|borrar' '/|filtrar' 'q|volver')
  while :; do
    tbl_load 'Leyendo el historial…' dp_hist "$D" || return
    while :; do
      tbl_show "HISTORIAL ▸ ${D##*/}" "$(pl ${#ID[@]} 'revisión' 'revisiones'; echo "$REPLY") "; read_key 5; list_key && continue
      a=$KEY; list_id; r=$REPLY; dp_cur "$D"; c=$REPLY
      if [[ $a == ENTER && $r ]]; then
        popup "REVISIÓN $r" 'x|Usar esta revisión' 'e|Cambiar la configuración a partir de esta' 'c|Qué cambió respecto de la anterior' 'k|Comparar con la que está en uso' 'v|Ver el manifiesto' 'l|Logs de su contenedor' 'n|Escribir una nota' 'd|Borrar' && a=$REPLY || continue
      fi
      case $a in
        b) if dp_near "$D" -1; then dp_goto "$D" "$REPLY"; else toast info 'No hay una revisión anterior que haya andado'; fi ;;
        f) if dp_near "$D" 1; then dp_goto "$D" "$REPLY"; else toast info 'No hay una revisión posterior que haya andado'; fi ;;
        x) [[ $r ]] && dp_goto "$D" "$r" ;;
        e) [[ $r ]] && screen_config "$D" "$r" ;;
        c) b=$(dp_get "$D" "$r" .base); [[ $b ]] && { dp_file "$D" "$b"; [[ -e $REPLY ]]; } || { toast info 'Es la primera: no hay con qué comparar'; continue; }
          PMODE=diff pager "CAMBIOS ▸ DE LA $b A LA $r" 0 dp_versus "$D" "$b" "$r"; continue ;;
        k) [[ $c ]] || { toast info 'Todavía no hay una revisión en uso'; continue; }
          PMODE=diff pager "CAMBIOS ▸ DE LA $c A LA $r" 0 dp_versus "$D" "$c" "$r"; continue ;;
        v) pager "MANIFIESTO ▸ REVISIÓN $r" 0 dp_show "$D" "$r"; continue ;;
        l) b=$(dp_get "$D" "$r" .contenedor); pager "LOGS ▸ REVISIÓN $r" 0 docker logs --tail 1000 "${b:-x}"; continue ;;
        n) ask 'NOTA' 'nota' "$(dp_get "$D" "$r" .nota)" 'para acordarte de qué era esta revisión' || continue; dp_set "$D" "$r" '.nota = $n' --arg n "$REPLY" ;;
        d|DEL) dp_forget "$D" "$r" ;;
        q|ESC|LEFT) return ;;
        *) continue ;;
      esac
      break
    done
  done
}
ct_open_hist() { # contenedor: REPLY = carpeta de su historial
  spin 'Leyendo el contenedor…' dp_open "$1" || { err_text; toast err "$REPLY"; return 1; }
  REPLY=$(tail -1 "$TMP/out")
}
ct_config() { local d; ct_open_hist "$1" || return; d=$REPLY; dp_cur "$d" || REPLY=$(jq -s 'map(.rev) | max' "$d"/[0-9]*.json); screen_config "$d" "$REPLY"; }
ct_history() { ct_open_hist "$1" && screen_history "$REPLY"; }
dp_all() { # filas de todos los historiales
  local d c n s; dp_root || return 1
  for d in "$REPLY"/*/; do d=${d%/}; dp_cur "$d" || REPLY=-; c=$REPLY
    n=$(find "$d" -name '[0-9]*.json' | wc -l); s=$(docker inspect --type container --format '{{.State.Status}}' "${d##*/}" 2>/dev/null)
    ((n)) || continue
    case $s in running) s='en marcha' ;; '') s='no existe' ;; paused) s='en pausa' ;; restarting) s='reiniciando' ;; *) s='detenido' ;; esac
    printf '%s\n' "$d$US${d##*/}$US$s$US$c$US$n$US$([[ $c == - ]] || dp_get "$d" "$c" .manifiesto.Image)"
  done
}
screen_histories() {
  eval "$list_vars"
  local NOMARK=1 HK EMPTY='todavía no hay historiales · se crean al abrir la configuración de un contenedor' d; local -a SPEC=('CONTENEDOR|*' 'ESTADO|12' 'EN USO|7r' 'REVISIONES|11r' 'IMAGEN|40|90')
  HK=('↑↓|mover' 'enter|ver el historial' 'd|borrar el historial' '/|filtrar' 'q|volver')
  while :; do
    tbl_load 'Leyendo los historiales…' dp_all || return
    while :; do
      tbl_show 'HISTORIALES' "${#ID[@]} "; read_key 5; list_key && continue
      list_id; d=$REPLY
      case $KEY in
        ENTER|RIGHT) [[ $d ]] && { screen_history "$d"; break; } ;;
        d|DEL) [[ $d ]] && confirm 'BORRAR HISTORIAL' "${d##*/}" '' 'Se borran sus revisiones guardadas.' 'Los contenedores no se tocan.' && { rm -rf "$d"; toast ok 'Historial borrado'; break; } ;;
        q|ESC|LEFT) return ;;
      esac
    done
  done
}
img_deploy() { # imagen: contenedor nuevo desde la pantalla de configuración
  ask 'CONTENEDOR NUEVO' 'nombre' '' 'letras, números, _ . -' || return
  [[ $REPLY =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]+$ ]] || { toast err 'Nombre inválido'; return; }
  docker inspect --type container "$REPLY" >/dev/null 2>&1 && { toast err "Ya existe un contenedor llamado $REPLY"; return; }
  screen_config '' "$REPLY" "$1"
}
