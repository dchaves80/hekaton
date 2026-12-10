# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/despliegues_ui.sh: no editar a mano
# Pantallas de despliegues: configuración de un contenedor, historial y avance.

dp_name() { # código: REPLY = cómo se llama para la persona
  case $1 in
    img) REPLY='image' ;; port) REPLY='port' ;; vol) REPLY='volume' ;; net) REPLY='network' ;; env) REPLY='variable' ;; cmd) REPLY='command' ;; ent) REPLY='entrypoint' ;;
    rst) REPLY='restart' ;; mem) REPLY='memory' ;; cpu) REPLY='cpu' ;; usr) REPLY='user' ;; dir) REPLY='directory' ;; hst) REPLY='hostname' ;;
    prv) REPLY='privileged' ;; arm) REPLY='delete on stop' ;; lbl) REPLY='label' ;; *) REPLY='other' ;;
  esac
}
dp_value() { # código valor: REPLY = el valor, o qué significa que esté vacío
  REPLY=$2
  case $1 in prv|arm) [[ $2 == 1 ]] && REPLY='yes' || REPLY='no' ;; esac
  [[ $REPLY ]] || case $1 in img|port|vol|net|env|lbl|otr) ;; mem|cpu) REPLY='no limit' ;; hst) REPLY='automatic' ;; *) REPLY='whatever the image says' ;; esac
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
    mapfile -t A < <(dp_diff "$2" "$3" corto); Q=("${A[@]:0:7}"); ((${#A[@]} > 7)) && Q+=("… y $((${#A[@]} - 7)) more"); ((${#A[@]})) || Q=('Same configuration.')
    Q+=('')
  else Q=('The container is created with this configuration and started.'); fi
  if [[ ${4:-} && $(docker inspect --format '{{.State.Status}}' "$4" 2>/dev/null) == running ]]; then
    IFS=$US read -r c d < <(mjq -rn --slurpfile a "$2" --slurpfile b "$3" 'include "manifiesto"; [choques($a[0]; $b[0])][0] // empty | linea')
    case ${c:-} in
      port) Q+=("They use the same port ($d): the current one stops, then the new one starts." 'There is a short outage.') ;;
      vol) Q+=('They write to the same volume: the current one stops, then the new one starts.' 'There is a short outage.') ;;
      ?*) Q+=('They cannot run together: the current one stops, then the new one starts.' 'There is a short outage.') ;;
      *) Q+=('The new one starts alongside and, once it works, the current one stops.') ;;
    esac
    Q+=('If the new one does not come up, it goes back to the current one by itself.' 'Files written inside it, outside the volumes, are not carried over.')
    jq -e '.HostConfig.AutoRemove' "$2" >/dev/null && Q+=('⚠ It is --rm: Docker deletes the current one when it stops.')
    x=$(docker ps -aq | xargs -r docker inspect | jq -r --arg m "container:$4" '[.[] | select(.HostConfig.NetworkMode == $m) | .Name[1:]] | join(" ")')
    [[ $x ]] && Q+=("⚠ These share its network and will lose their connection: $x")
  fi
  jq -e '(.Labels // {})["com.docker.compose.project"]' "$3" >/dev/null && Q+=('⚠ It belongs to docker compose: the next “up” may undo this change.')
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
    top "DEPLOY ▸ $name" "revision $2 · ${t}s "
    if ((live)); then hints 'one moment|it will not stop halfway, even if you close the terminal'; else hints 'enter|back'; fi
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
      if ((rc == 0)); then put "  $B${CYA}DEPLOYED"; else put "  $B${RED}COULD NOT DEPLOY"; fi
      ((${#G[@]})) && { put ''; put "  ${RED2}last lines of the container that failed"; for l in "${G[@]}"; do put "    $DIM${l:0:COLS-6}"; done; }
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
  local -a F_LABEL=('outside port' 'container port' 'protocol' 'only on address') F_VAL=('' "${k%%/*}" "${k##*/}" '') F_TYPE=(text text 'tcp,udp,sctp' text)
  local -a F_HINT=('the one you open on this machine · empty: Docker picks a free one' 'the one the program listens on inside' '←→ change' 'optional · 127.0.0.1 to hide it from other machines')
  [[ $k ]] && { hp=$(mget --arg k "$k" --argjson i "$i" '.HostConfig.PortBindings[$k][$i].HostPort // ""'); ip=$(mget --arg k "$k" --argjson i "$i" '.HostConfig.PortBindings[$k][$i].HostIp // ""'); F_VAL[0]=$hp F_VAL[3]=$ip; } || F_VAL[2]=tcp
  while form 'PORT' 'ACCEPT'; do
    hp=${F_VAL[0]// /} a=${F_VAL[1]// /} ip=${F_VAL[3]// /}
    if [[ ! $a =~ ^[0-9]{1,5}$ ]] || ((10#$a < 1 || 10#$a > 65535)) || { [[ $hp && ! $hp =~ ^[0-9]{1,5}(-[0-9]{1,5})?$ ]]; }; then confirm 'INVALID PORT' 'Ports are numbers from 1 to 65535.' 'Fix it?' || return; continue; fi
    [[ $k ]] && { ed 'del(.HostConfig.PortBindings[$k][$i])' --arg k "$k" --argjson i "$i" || return; }
    ed '.HostConfig.PortBindings[$k] += [{HostIp: $ip, HostPort: $hp}]' --arg k "$a/${F_VAL[2]}" --arg ip "$ip" --arg hp "$hp"; return
  done
}
dp_env() { # [nombre] · con «lbl» como segundo dato, edita una etiqueta
  local k=${1:-} t=${2:-env} v=''
  local -a F_LABEL=('name' 'value') F_VAL=("$k" '') F_TYPE=(text text) F_HINT=('no spaces or equals sign' 'as is, without quotes')
  if [[ $k ]]; then
    if [[ $t == env ]]; then v=$(mget --arg k "$k" '[.Env[] | select(split("=")[0] == $k)][0] | .[($k | length) + 1:]'); else v=$(mget --arg k "$k" '.Labels[$k]'); fi
    [[ $v == *$'\n'* ]] && { toast err 'It has several lines: edit it in the manifest with M'; return; }
    F_VAL[1]=$v
  fi
  form "$([[ $t == env ]] && echo 'VARIABLE' || echo 'LABEL')" 'ACCEPT' || return
  trim "${F_VAL[0]}"; [[ $REPLY && $REPLY != *[[:space:]=]* ]] || { toast err 'The name cannot be empty or contain spaces or ='; return; }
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
  local -a F_LABEL=('source' 'target' 'access') F_VAL=("$s" "$d" "$([[ $ro ]] && echo 'read only' || echo 'read and write')") F_TYPE=(text text 'read and write,read only')
  local -a F_HINT=('folder on this machine (/data, ~/data) or the name of a Docker volume' 'folder inside the container, starts with /' '←→ change')
  while form 'VOLUME' 'ACCEPT'; do
    trim "${F_VAL[0]}"; s=$REPLY; trim "${F_VAL[1]}"; d=$REPLY; [[ $s == '~'/* ]] && s=$HOME${s:1}
    if [[ $d != /* || $s$d == *:* || ! ($s == /* || $s =~ ^[A-Za-z0-9][A-Za-z0-9_.-]+$) ]]; then confirm 'INVALID VOLUME' 'The source is a full path (/data) or a volume name.' 'The target starts with /. Neither can contain a colon.' 'Fix it?' || return; continue; fi
    [[ $s == /* && ! -e $s ]] && { confirm 'THE FOLDER DOES NOT EXIST' "$s" '' 'If you go on, Docker creates it empty and owned by root.' 'Use it anyway?' || continue; }
    [[ ${F_VAL[2]} == 'read only' ]] && ro=ro || ro=''
    if [[ $t == m ]]; then ed '.HostConfig.Mounts[$i] |= (.Source = $s | .Target = $d | .ReadOnly = ($r == "ro"))' --argjson i "$i" --arg s "$s" --arg d "$d" --arg r "$ro"; return; fi
    x="$s:$d"; rest="${rest:+$rest}${ro:+${rest:+,}ro}"; [[ $rest ]] && x+=":$rest"
    if [[ $t == b ]]; then ed '.HostConfig.Binds[$i] = $x' --argjson i "$i" --arg x "$x"; else ed '.HostConfig.Binds += [$x]' --arg x "$x"; fi; return
  done
}
dp_net() { # [red]
  local n=${1:-} i ks=123456789abcdefghijklmnoprstuvwxyz; local -a O=() N=()
  if [[ ! $n ]]; then
    mapfile -t N < <(docker network ls --format '{{.Name}}' | sort); for i in "${!N[@]}"; do ((i < ${#ks})) && O+=("${ks:i:1}|${N[i]}"); done
    popup 'WHICH NETWORK?' '+|create a new network' "${O[@]}" || return
    if [[ $REPLY == + ]]; then
      ask 'NEW NETWORK' 'name' '' 'letters, numbers, _ . -' || return; n=$REPLY
      spin 'Creating the network…' docker network create "$n" || { err_text; toast err "$REPLY"; return; }
    else i=${ks%%"$REPLY"*}; n=${N[${#i}]}; fi
    case $n in
      host|none) ed '.HostConfig.NetworkMode = $n' --arg n "$n"; return ;;
      *) ed '(if .HostConfig.NetworkMode | IN("host", "none") or startswith("container:") then .HostConfig.NetworkMode = $n else . end) | .NetworkingConfig.EndpointsConfig[$n] //= {}' --arg n "$n"; [[ $n == bridge ]] && return ;;
    esac
  fi
  [[ $n == bridge ]] && { toast info 'The bridge network has nothing to set: press n to add another'; return; }
  # shellcheck disable=SC2016
  local -a F_LABEL=('other names' 'fixed ip') F_VAL=("$(mget --arg n "$n" '.NetworkingConfig.EndpointsConfig[$n].Aliases // [] | join(" ")')" "$(mget --arg n "$n" '.NetworkingConfig.EndpointsConfig[$n].IPAMConfig.IPv4Address // ""')")
  local -a F_TYPE=(text text) F_HINT=('optional · other names it answers to on this network, separated by spaces' 'optional · within the network’s range')
  form "NETWORK ▸ $n" 'ACCEPT' || return
  ed '.NetworkingConfig.EndpointsConfig[$n] |= (.Aliases = ($a | split(" ") | map(select(. != ""))) | .IPAMConfig.IPv4Address = $ip | (if $ip == "" then del(.IPAMConfig.IPv4Address) else . end) | (if .IPAMConfig == {} then del(.IPAMConfig) else . end) | (if .Aliases == [] then del(.Aliases) else . end))' \
    --arg n "$n" --arg a "${F_VAL[0]}" --arg ip "${F_VAL[1]// /}"
}
dp_words() { # campo título ayuda: comando o entrada, separados en palabras
  local v; local -a W
  [[ $(mget --arg k "$1" '.[$k] // [] | any(.[]; contains("\n"))') == true ]] && { toast err 'It has several lines: edit it in the manifest with M'; return; }
  local -a F_LABEL=("$2") F_VAL=("$(mget --arg k "$1" 'include "manifiesto"; .[$k] | palabras')") F_TYPE=(text) F_HINT=("$3")
  form "${2^^}" 'ACCEPT' || return
  split_words "${F_VAL[0]}" || { toast err 'Unclosed quotes'; return; }
  if ((${#W[@]})); then ed '.[$k] = $w' --arg k "$1" --argjson w "$(printf '%s\n' "${W[@]}" | jq -Rsc 'split("\n")[:-1]')"; else ed 'del(.[$k])' --arg k "$1"; fi
}
dp_text() { # campo título ayuda
  local -a F_LABEL=("$2") F_VAL=("$(mget --arg k "$1" '.[$k] // ""')") F_TYPE=(text) F_HINT=("$3")
  form "${2^^}" 'ACCEPT' || return; trim "${F_VAL[0]}"
  ed 'if $v == "" then del(.[$k]) else .[$k] = $v end' --arg k "$1" --arg v "$REPLY"
}
dp_edit() { # id de la fila
  local id=$1 a b v n
  case $id in
    img) ask 'IMAGE' 'image' "$(mget .Image)" 'name:version · downloaded if it is not on this machine' || return
      valid_ref "$REPLY" || { toast err 'Invalid image name'; return; }; [[ $REPLY == "$(mget .Image)" ]] || { ed '.Image = $v' --arg v "$REPLY" && FIJA=0; } ;;
    port:*) IFS=: read -r _ a b <<<"$id"; dp_port "$a" "$b" ;;
    env:*) dp_env "${id#env:}" ;; lbl:*) dp_env "${id#lbl:}" lbl ;;
    vol:*) IFS=: read -r _ a b <<<"$id"; dp_vol "$a" "$b" ;;
    net:) toast info 'It is a special network: press n to pick another' ;; net:*) dp_net "${id#net:}" ;;
    cmd) dp_words Cmd 'command' 'empty: the image’s own · use quotes if a part has spaces' ;;
    ent) dp_words Entrypoint 'entrypoint' 'program that receives the command · empty: the image’s own' ;;
    usr) dp_text User 'user' 'name or number, with a group if needed: 1000:1000 · empty: the image’s own' ;;
    dir) dp_text WorkingDir 'directory' 'folder it starts in · empty: the image’s own' ;;
    hst) dp_text Hostname 'hostname' 'how it sees itself · empty: automatic' ;;
    rst) popup 'RESTART' 'n|never' 'u|always, unless you stop it (unless-stopped)' 'a|always (always)' 'f|only if it fails (on-failure)' || return
      case $REPLY in n) v='' ;; u) v=unless-stopped ;; a) v=always ;; f) v=on-failure ;; esac
      ed 'if $v == "" then del(.HostConfig.RestartPolicy) else .HostConfig.RestartPolicy = {Name: $v} | del(.HostConfig.AutoRemove) end' --arg v "$v" ;;
    mem) local -a F_LABEL=('memory') F_VAL=("$(mjq -r 'include "manifiesto"; .HostConfig.Memory | tamano' "$MAN")") F_TYPE=(text) F_HINT=('512m, 2g… · empty: no limit')
      form 'MEMORY' 'ACCEPT' || return; v=${F_VAL[0]// /}; v=${v,,}; v=${v%b}
      [[ $v =~ ^([0-9]+)([kmg]?)$|^$ ]] || { toast err 'Write it like 512m or 2g'; return; }
      n=0; [[ $v ]] && { n=$((10#${BASH_REMATCH[1]})); case ${BASH_REMATCH[2]} in k) ((n *= 1024)) ;; m) ((n *= 1048576)) ;; g) ((n *= 1073741824)) ;; esac; }
      ((n == 0 || n >= 6291456)) || { toast err 'Docker needs at least 6m'; return; }
      # el límite con swap se calcula sobre la memoria: si cambia una, el otro se recalcula solo
      ed 'del(.HostConfig.MemorySwap, .HostConfig.Memory) | if $n > 0 then .HostConfig.Memory = $n else . end' --argjson n "$n" ;;
    cpu) local -a F_LABEL=('cpu') F_VAL=("$(mget '(.HostConfig.NanoCpus // 0) | if . == 0 then "" else . / 1e9 end')") F_TYPE=(text) F_HINT=('number of cores: 0.5, 2… · empty: no limit')
      form 'CPU' 'ACCEPT' || return; v=${F_VAL[0]// /}; v=${v/,/.}; [[ $v =~ ^([0-9]+([.][0-9]+)?)?$ ]] || { toast err 'Write it like 0.5 or 2'; return; }
      ed 'del(.HostConfig.NanoCpus) | if $n > 0 then .HostConfig.NanoCpus = ($n * 1e9 | floor) else . end' --argjson n "${v:-0}" ;;
    prv) ed '.HostConfig.Privileged = (.HostConfig.Privileged | not)' ;;
    arm) ed '.HostConfig.AutoRemove = (.HostConfig.AutoRemove | not) | if .HostConfig.AutoRemove then del(.HostConfig.RestartPolicy) else . end' ;;
    otr:*) toast info 'Change this in the full manifest, with M' ;;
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
    *) toast info 'This line cannot be removed' ;;
  esac
}
dp_full() { # el manifiesto entero, en el editor
  jq . "$MAN" >"$TMP/manifiesto.json"; edit_file "$TMP/manifiesto.json" 'full manifest' || return
  if ! jq -e 'type == "object" and (.Image | type == "string") and ((.HostConfig // {}) | type == "object")' "$TMP/manifiesto.json" >/dev/null 2>"$TMP/err"; then
    err_text; draft_save "$TMP/manifiesto.json" manifiesto.json; toast err "Not a valid manifest, so it was not applied. Saved in $REPLY"; return; fi
  [[ $(jq -r .Image "$TMP/manifiesto.json") == "$(mget .Image)" ]] || FIJA=0
  mjq 'include "manifiesto"; arreglar' "$TMP/manifiesto.json" >"$MAN.new" 2>"$TMP/err" && mv "$MAN.new" "$MAN" || { err_text; toast err "$REPLY"; }
}

# screen_config carpeta rev: parte de esa revisión. Sin carpeta, es un contenedor nuevo: '' nombre imagen
screen_config() {
  eval "$list_vars"
  local D=$1 N=$2 MAN="$TMP/borrador.json" ORIG="$TMP/partida.json" CURF="$TMP/actual.json" FIJA=1 NOMARK=1 a id cur='' cid='' name n HK ch rv=''
  [[ $D ]] && rv="revision $N"
  local -a SPEC=('WHAT|19' 'NAME|30' 'VALUE|*')
  if [[ $D ]]; then
    name=${D##*/}; dp_cur "$D"; cur=$REPLY; dp_file "$D" "$N"; jq .manifiesto "$REPLY" >"$ORIG"; : >"$CURF"; [[ ! $cur ]] || { dp_file "$D" "$cur"; jq .manifiesto "$REPLY" >"$CURF"; }; cid=$(docker inspect --type container --format '{{.Id}}' "$name" 2>/dev/null)
  else
    name=$N; FIJA=0; : >"$CURF"; jq -n --arg i "$3" '{Image: $i, HostConfig: {NetworkMode: "bridge"}, NetworkingConfig: {EndpointsConfig: {bridge: {}}}}' >"$ORIG"
  fi
  cp "$ORIG" "$MAN"; ROWC=dp_color
  HK=('↑↓|move' 'enter|change' 'n|add' 'd|remove' 'p|update the image' 'M|full manifest' 'c|view changes' 'x|deploy' '/|filter' 'q|back')
  tbl_load 'Reading…' dp_rows "$MAN" "$ORIG"
  while :; do
    cmp -s "$ORIG" "$MAN" && ((FIJA || !${#D})) && ch='' || ch='● undeployed changes'
    tbl_show "CONFIGURATION ▸ $name" "$ch  $rv "; read_key 5; list_key && continue
    list_id; id=$REPLY a=$KEY
    case $a in
      ENTER|e) [[ $id ]] && dp_edit "$id" ;;
      n) popup 'ADD' 'p|port' 'v|variable' 'm|volume or folder' 'r|network' 'e|label' || continue
        case $REPLY in p) dp_port ;; v) dp_env ;; m) dp_vol ;; r) dp_net ;; e) dp_env '' lbl ;; esac ;;
      d|DEL) [[ $id ]] && dp_drop "$id" ;;
      p) n=$(mget .Image); [[ $n == sha256:* ]] && { toast err 'This image has no name to look it up by'; continue; }
        img_pull "$n" && { FIJA=0; toast ok 'Image up to date: press x to deploy it'; } ;;
      M) dp_full ;;
      c) PMODE=diff pager "CHANGES ▸ $name" 0 dp_diff "$ORIG" "$MAN"; continue ;;
      x) [[ $D ]] && cmp -s "$CURF" "$MAN" && ((FIJA)) && { toast info 'There are no changes to deploy'; continue; }
        dp_confirm "DEPLOY ▸ $name" "$CURF" "$MAN" "$cid" || continue
        dp_launch && return 0; [[ $D ]] && return 1; continue ;;
      q|ESC|LEFT) [[ $ch ]] && { confirm 'LEAVE WITHOUT DEPLOYING' 'The changes you made will be lost.' || continue; }; return 1 ;;
      *) continue ;;
    esac
    tbl_load 'Reading…' dp_rows "$MAN" "$ORIG"
  done
}
dp_color() { [[ $2 == ●* ]] && RC=$YEL; [[ $1 == otr:* ]] && RC=$DIM; return 0; }
dp_launch() { # guarda el borrador como revisión nueva y la despliega
  local nota src; dp_sum "$CURF" "$MAN" 2>/dev/null; nota=$REPLY
  if [[ $D ]]; then dp_file "$D" "$N"; src=$REPLY; ((FIJA)) || nota="image updated${nota:+ · $nota}"
  else
    dp_root 2>"$TMP/err" || { err_text; toast err "$REPLY"; return 1; }
    src="$REPLY/$name"; (umask 077; mkdir -p "$src"); D=$src; nota='created with Hekaton'; echo '{}' >"$TMP/vacio.json"; src="$TMP/vacio.json"
  fi
  jq -c --slurpfile m "$MAN" --argjson f "$FIJA" '{contenedor: "", imagen_id: (if $f == 1 then .imagen_id else "" end), digest: (if $f == 1 then .digest else "" end), manifiesto: $m[0]}' "$src" >"$TMP/rev.json" &&
    dp_add "$D" "$TMP/rev.json" new "$cur" "$nota" || { toast err 'Could not save the revision'; return 1; }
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
      case $e in cur) e='◉ in use' ;; ok) e='worked' ;; bad) e='failed' ;; *) e='unfinished' ;; esac
      case $st in running) st='running' ;; exited|created) st='stopped' ;; paused) st='paused' ;; restarting) st='restarting' ;; *) st='gone' ;; esac
      printf '%s\n' "$r$US$n$US$f$US$e$US$st$US$i$US$c"
    done
}
dp_hcolor() { case $4 in ◉*) RC=$CYA ;; 'failed') RC=$RED ;; 'unfinished') RC=$YEL ;; esac; }
dp_near() { # carpeta -1|1: REPLY = revisión que anduvo, anterior o siguiente a la actual
  dp_cur "$1" || return 1
  REPLY=$(jq -s --argjson c "$REPLY" --argjson d "$2" '[.[] | select(.estado == "ok") | .rev | select((. - $c) * $d > 0)] | if $d < 0 then max else min end // empty' "$1"/[0-9]*.json); [[ $REPLY ]]
}
dp_goto() { # carpeta rev: pone en uso una revisión guardada
  local c cid; dp_cur "$1"; c=$REPLY; cid=$(docker inspect --type container --format '{{.Id}}' "${1##*/}" 2>/dev/null)
  if [[ $2 == "$c" && $(docker inspect --format '{{.State.Status}}' "${cid:-x}" 2>/dev/null) == running ]]; then toast info "Revision $2 is already in use and running"; return; fi
  : >"$TMP/a.json"; [[ ! $c ]] || { dp_file "$1" "$c"; jq .manifiesto "$REPLY" >"$TMP/a.json"; }; dp_file "$1" "$2"; jq .manifiesto "$REPLY" >"$TMP/b.json"
  dp_confirm "USE REVISION $2" "$TMP/a.json" "$TMP/b.json" "$cid" && dp_watch "$1" "$2"
}
dp_show() { dp_file "$1" "$2"; jq .manifiesto "$REPLY"; }
dp_versus() { # carpeta rev_a rev_b
  local x; dp_file "$1" "$2"; x=$REPLY; dp_file "$1" "$3"; dp_diff <(jq .manifiesto "$x") <(jq .manifiesto "$REPLY") | grep . || echo 'same configuration'
}
dp_forget() { # carpeta rev
  local c id; dp_cur "$1"; [[ $2 != "$REPLY" ]] || { toast err 'This revision is in use: it cannot be deleted'; return; }
  id=$(dp_get "$1" "$2" .contenedor); id=$(docker inspect --type container --format '{{.Id}}' "${id:-x}" 2>/dev/null)
  popup "DELETE ▸ REVISION $2" ${id:+'c|the stopped container (the revision stays and can be recreated)'} 't|everything: the revision and its container' || return; c=$REPLY
  confirm "DELETE ▸ REVISION $2" "$([[ $c == c ]] && echo 'This revision’s stored container is deleted.' || echo 'You will no longer be able to go back to this revision.')" 'Anything written inside the container is lost.' 'Volumes are left alone.' || return
  [[ ! $id ]] || spin 'Deleting…' docker rm -f "$id" || { err_text; toast err "$REPLY"; return; }
  [[ $c == c ]] || { dp_file "$1" "$2"; rm -f "$REPLY"; }
  toast ok 'Deleted'
}
screen_history() { # carpeta
  eval "$list_vars"
  local D=$1 NOMARK=1 a r c b HK EMPTY='this history has no revisions'; local -a SPEC=('REV|6' 'DATE|14|90' 'RESULT|12' 'CONTAINER|11|80' 'IMAGE|26|110' 'CHANGE|*')
  ROWC=dp_hcolor; HK=('↑↓|move' 'enter|actions' 'b|back one' 'f|forward one' 'e|change configuration' 'c|what changed' 'v|manifest' 'n|note' 'd|delete' '/|filter' 'q|back')
  while :; do
    tbl_load 'Reading the history…' dp_hist "$D" || return
    while :; do
      tbl_show "HISTORY ▸ ${D##*/}" "$(pl ${#ID[@]} 'revision' 'revisions'; echo "$REPLY") "; read_key 5; list_key && continue
      a=$KEY; list_id; r=$REPLY; dp_cur "$D"; c=$REPLY
      if [[ $a == ENTER && $r ]]; then
        popup "REVISION $r" 'x|Use this revision' 'e|Change the configuration starting from this one' 'c|What changed since the previous one' 'k|Compare with the one in use' 'v|View the manifest' 'l|Its container’s logs' 'n|Write a note' 'd|Delete' && a=$REPLY || continue
      fi
      case $a in
        b) if dp_near "$D" -1; then dp_goto "$D" "$REPLY"; else toast info 'There is no earlier revision that worked'; fi ;;
        f) if dp_near "$D" 1; then dp_goto "$D" "$REPLY"; else toast info 'There is no later revision that worked'; fi ;;
        x) [[ $r ]] && dp_goto "$D" "$r" ;;
        e) [[ $r ]] && screen_config "$D" "$r" ;;
        c) b=$(dp_get "$D" "$r" .base); [[ $b ]] && { dp_file "$D" "$b"; [[ -e $REPLY ]]; } || { toast info 'It is the first one: nothing to compare with'; continue; }
          PMODE=diff pager "CHANGES ▸ FROM $b TO $r" 0 dp_versus "$D" "$b" "$r"; continue ;;
        k) [[ $c ]] || { toast info 'No revision is in use yet'; continue; }
          PMODE=diff pager "CHANGES ▸ FROM $c TO $r" 0 dp_versus "$D" "$c" "$r"; continue ;;
        v) pager "MANIFEST ▸ REVISION $r" 0 dp_show "$D" "$r"; continue ;;
        l) b=$(dp_get "$D" "$r" .contenedor); pager "LOGS ▸ REVISION $r" 0 docker logs --tail 1000 "${b:-x}"; continue ;;
        n) ask 'NOTE' 'note' "$(dp_get "$D" "$r" .nota)" 'to remember what this revision was' || continue; dp_set "$D" "$r" '.nota = $n' --arg n "$REPLY" ;;
        d|DEL) dp_forget "$D" "$r" ;;
        q|ESC|LEFT) return ;;
        *) continue ;;
      esac
      break
    done
  done
}
ct_open_hist() { # contenedor: REPLY = carpeta de su historial
  spin 'Reading the container…' dp_open "$1" || { err_text; toast err "$REPLY"; return 1; }
  REPLY=$(tail -1 "$TMP/out")
}
ct_config() { local d; ct_open_hist "$1" || return; d=$REPLY; dp_cur "$d" || REPLY=$(jq -s 'map(.rev) | max' "$d"/[0-9]*.json); screen_config "$d" "$REPLY"; }
ct_history() { ct_open_hist "$1" && screen_history "$REPLY"; }
dp_all() { # filas de todos los historiales
  local d c n s; dp_root || return 1
  for d in "$REPLY"/*/; do d=${d%/}; dp_cur "$d" || REPLY=-; c=$REPLY
    n=$(find "$d" -name '[0-9]*.json' | wc -l); s=$(docker inspect --type container --format '{{.State.Status}}' "${d##*/}" 2>/dev/null)
    ((n)) || continue
    case $s in running) s='running' ;; '') s='gone' ;; paused) s='paused' ;; restarting) s='restarting' ;; *) s='stopped' ;; esac
    printf '%s\n' "$d$US${d##*/}$US$s$US$c$US$n$US$([[ $c == - ]] || dp_get "$d" "$c" .manifiesto.Image)"
  done
}
screen_histories() {
  eval "$list_vars"
  local NOMARK=1 HK EMPTY='no histories yet · they are created when you open a container’s configuration' d; local -a SPEC=('CONTAINER|*' 'STATE|12' 'IN USE|7r' 'REVISIONS|11r' 'IMAGE|40|90')
  HK=('↑↓|move' 'enter|view history' 'd|delete history' '/|filter' 'q|back')
  while :; do
    tbl_load 'Reading the histories…' dp_all || return
    while :; do
      tbl_show 'HISTORIES' "${#ID[@]} "; read_key 5; list_key && continue
      list_id; d=$REPLY
      case $KEY in
        ENTER|RIGHT) [[ $d ]] && { screen_history "$d"; break; } ;;
        d|DEL) [[ $d ]] && confirm 'DELETE HISTORY' "${d##*/}" '' 'Its saved revisions are deleted.' 'Containers are left alone.' && { rm -rf "$d"; toast ok 'History deleted'; break; } ;;
        q|ESC|LEFT) return ;;
      esac
    done
  done
}
img_deploy() { # imagen: contenedor nuevo desde la pantalla de configuración
  ask 'NEW CONTAINER' 'name' '' 'letters, numbers, _ . -' || return
  [[ $REPLY =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]+$ ]] || { toast err 'Invalid name'; return; }
  docker inspect --type container "$REPLY" >/dev/null 2>&1 && { toast err "There is already a container called $REPLY"; return; }
  screen_config '' "$REPLY" "$1"
}
