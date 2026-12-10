# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/despliegues.sh: no editar a mano
# Historial de despliegues: cada contenedor tiene revisiones numeradas con su
# manifiesto completo. Desplegar crea un contenedor nuevo, espera a que ande y recién
# ahí jubila al anterior, que queda detenido. Si falla, vuelve solo al anterior.
#
#   ~/.config/hekaton/despliegues/<id del motor de docker>/<contenedor>/
#     0001.json   {rev, fecha, estado, base, nota, contenedor, imagen_id, digest, error, manifiesto}
#     actual      número de la revisión en uso
# estado: ok | bad (no levantó) | new (no se terminó de desplegar)

mjq() { jq -L "$DIR/lib" "$@"; }   # con manifiesto.jq a mano: 'include "manifiesto"; ...'
DP_OK=8                            # segundos en pie para darlo por bueno, si no tiene healthcheck

# ── API de Docker ───────────────────────────────────────────────────────────
# El comando docker no sabe crear un contenedor desde un manifiesto completo: se usa su API.
dp_sock() { # REPLY = ruta del socket
  REPLY=${DOCKER_HOST:-}
  [[ $REPLY ]] || REPLY=$(docker context inspect --format '{{.Endpoints.docker.Host}}' 2>/dev/null)
  [[ $REPLY == unix://* ]] || { echo "deployments only work with the Docker on this machine, and you are connected to $REPLY" >&2; return 1; }
  REPLY=${REPLY#unix://}
}
dp_api() { # ruta archivo_json: deja la respuesta en stdout
  local s code r; dp_sock || return 1; s=$REPLY; r=$(mktemp "$W/api.XXXX")
  code=$(curl -sS --max-time 120 --unix-socket "$s" -X POST -H 'Content-Type: application/json' --data-binary "@$2" -o "$r" -w '%{http_code}' "http://docker$1") || return 1
  if [[ $code == 2?? ]]; then cat "$r"; else jq -r '.message // "Docker error"' "$r" >&2; return 1; fi
}

# ── archivos del historial ──────────────────────────────────────────────────
dp_root() { # REPLY = carpeta de este motor de Docker
  local id; id=$(docker info --format '{{.ID}}' 2>/dev/null); [[ $id ]] || { echo 'Docker is not responding' >&2; return 1; }
  REPLY="$CONF_DIR/despliegues/${id//[^A-Za-z0-9-]/_}"; (umask 077; mkdir -p "$REPLY")
}
dp_file() { printf -v REPLY '%s/%04d.json' "$1" "$((10#$2))"; }               # carpeta rev
dp_get() { dp_file "$1" "$2"; jq -r "$3 // \"\"" "$REPLY"; }                  # carpeta rev filtro
dp_set() { local f=$3; dp_file "$1" "$2"; shift 3; (umask 077; jq -c "$@" "$f" "$REPLY" >"$REPLY.new") && mv "$REPLY.new" "$REPLY"; }
dp_cur() { REPLY=$(cat "$1/actual" 2>/dev/null); [[ $REPLY ]]; }
dp_point() { echo "$2" >"$1/actual.new" && mv "$1/actual.new" "$1/actual"; }
dp_add() { # carpeta archivo estado base nota: guarda una revisión; REPLY = su número
  local n f; n=$(find "$1" -name '[0-9]*.json' -printf '%f\n' | sort -n | tail -1); n=$((10#0${n%.json} + 1)); dp_file "$1" $n; f=$REPLY
  (umask 077; jq -c --argjson r $n --arg e "$3" --arg b "$4" --arg n "$5" \
    '{rev: $r, fecha: (now | floor), estado: $e, base: ($b | tonumber? // null), nota: $n, contenedor, imagen_id, digest, error: "", manifiesto}' "$2" >"$f.new") && mv "$f.new" "$f" && REPLY=$n
}
dp_capture() { # contenedor: {contenedor, imagen_id, digest, manifiesto} de cómo está ahora
  docker inspect "$1" >"$W/c.json" || return 1
  docker image inspect "$(jq -r '.[0].Image' "$W/c.json")" >"$W/i.json" 2>/dev/null || echo '[null]' >"$W/i.json"
  mjq -cn --slurpfile c "$W/c.json" --slurpfile i "$W/i.json" 'include "manifiesto"; {c: $c[0][0], i: $i[0][0]}
    | {contenedor: .c.Id, imagen_id: .c.Image, digest: (.i.RepoDigests[0]? // ""), sin_imagen: (.i == null), manifiesto: manifiesto}'
}
# dp_open contenedor: busca su historial, o lo empieza. Anota lo que se cambió por fuera.
dp_open() {
  local W id name d='' f base cur root rc; W=$(mktemp -d "$TMP/dp.XXXX") || return 1
  dp_root || return 1; root=$REPLY
  IFS=$US read -r id name < <(docker inspect --format "{{.Id}}$US{{.Name}}" "$1") || return 1; name=${name#/}
  dp_capture "$id" >"$W/now.json" || return 1
  if jq -e '.manifiesto.Labels["com.docker.swarm.service.name"]' "$W/now.json" >/dev/null; then echo 'it is managed by Docker Swarm: change the service instead' >&2; return 1; fi
  f=$(grep -lF "\"contenedor\":\"$id\"" "$root"/*/*.json 2>/dev/null | head -1)
  if [[ $f ]]; then
    d=${f%/*}; base=${d##*/}; dp_cur "$d"; cur=$REPLY
    if [[ $cur && $(dp_get "$d" "$cur" .contenedor) == "$id" ]]; then
      # le cambiaron el nombre por fuera: el historial lo sigue
      if [[ $name != "$base" && ! -e $root/$name && $name != "$base".r+([0-9]) ]]; then mv "$d" "$root/$name"; d=$root/$name; fi
      dp_file "$d" "$cur"
      if ! mjq -en --slurpfile a "$REPLY" --slurpfile b "$W/now.json" '$b[0].sin_imagen or ($a[0].manifiesto | del(.Image)) == ($b[0].manifiesto | del(.Image))' >/dev/null; then
        jq -c --slurpfile a "$REPLY" '.manifiesto.Image = $a[0].manifiesto.Image' "$W/now.json" >"$W/n2.json"
        # la revisión nueva es la dueña del contenedor; la vieja se podrá recrear desde su manifiesto
        dp_add "$d" "$W/n2.json" ok "$cur" 'changed outside Hekaton' && { f=$REPLY; dp_set "$d" "$cur" '.contenedor = ""'; dp_point "$d" "$f"; }
      fi
    fi
  else
    d=$root/$name; cur=''; (umask 077; mkdir -p "$d"); dp_cur "$d" && cur=$REPLY
    dp_add "$d" "$W/now.json" ok "$cur" "$([[ $cur ]] && echo 'replaced outside Hekaton' || echo 'initial state')" && dp_point "$d" "$REPLY"
  fi
  rc=$?; rm -rf "$W"; echo "$d"; return $rc
}

# ── despliegue ──────────────────────────────────────────────────────────────
paso() { printf '%s\n' "$1|$2" >>"$STEPS"; }   # estado|texto: . en curso, + bien, - mal, ! aviso
dp_why() { REPLY=$(sanitize <"$W/err" | grep -v '^ *$' | tail -1); REPLY=${REPLY#Error response from daemon: }; [[ $REPLY ]] || REPLY='no details'; }
dp_run() { "$@" >"$W/out" 2>"$W/err"; }
dp_is() { docker inspect --type container --format "$2" "$1" 2>/dev/null; }

# deja en REPLY con qué imagen crear la revisión: la misma de entonces aunque la etiqueta haya cambiado
dp_image() { # carpeta rev
  local ref id dig now; ref=$(dp_get "$1" "$2" .manifiesto.Image) id=$(dp_get "$1" "$2" .imagen_id) dig=$(dp_get "$1" "$2" .digest)
  now=$(docker image inspect --format '{{.Id}}' "$ref" 2>/dev/null)
  if [[ ! $id ]]; then
    [[ $now ]] || { paso . "downloading $ref"; dp_run docker_as "$ref" pull -q "$ref" || { dp_why; echo "$REPLY" >&2; return 1; }; }
    REPLY=$ref; return 0
  fi
  if [[ $now == "$id" ]]; then REPLY=$ref; return 0; fi
  if docker image inspect "$id" >/dev/null 2>&1; then REPLY=$id; return 0; fi
  [[ $dig ]] || { echo "this revision’s image is no longer on this machine ($ref)" >&2; return 1; }
  paso . "downloading the original image of $ref"
  dp_run docker_as "$dig" pull -q "$dig" || { dp_why; echo "$REPLY" >&2; return 1; }
  REPLY=$dig
}
# deja en REPLY el contenedor de la revisión: el que ya existe, o uno nuevo sin arrancar
dp_ensure() { # carpeta rev nombre
  local id img x i; id=$(dp_get "$1" "$2" .contenedor)
  if [[ $id ]] && x=$(dp_is "$id" '{{.Id}}') && [[ $x ]]; then REPLY=$id; return 0; fi
  dp_image "$1" "$2" || return 1; img=$REPLY
  dp_file "$1" "$2"
  mjq -c --arg i "$img" 'include "manifiesto"; .manifiesto | cuerpo($i)' "$REPLY" >"$W/body.json" || return 1
  for i in 1 2 3 4 5; do   # un contenedor con --rm tarda un momento en soltar su nombre
    dp_api "/containers/create?name=$3" "$W/body.json" >"$W/new.json" 2>"$W/err" && break
    grep -q 'already in use by' "$W/err" && ((i < 5)) && { sleep 1; continue; }
    dp_why; echo "$REPLY" >&2; return 1
  done
  id=$(jq -r .Id "$W/new.json"); dp_file "$1" "$2"
  while IFS= read -r x; do
    jq -c --arg c "$id" '{Container: $c, EndpointConfig: .value}' <<<"$x" >"$W/net.json"; x=$(jq -r '.key | @uri' <<<"$x")
    dp_api "/networks/$x/connect" "$W/net.json" >/dev/null 2>"$W/err" || { dp_why; docker rm "$id" >/dev/null 2>&1; echo "$REPLY" >&2; return 1; }
  done < <(mjq -c 'include "manifiesto"; .manifiesto | redes_extra' "$REPLY")
  x=$(dp_is "$id" '{{.Image}}')
  dp_set "$1" "$2" '.contenedor = $c | .imagen_id = $i | .digest = (if $d != "" then $d else .digest end)' --arg c "$id" --arg i "$x" \
    --arg d "$(docker image inspect --format '{{range .RepoDigests}}{{.}} {{end}}' "$x" 2>/dev/null | cut -d' ' -f1)" || return 1
  REPLY=$id
}
dp_restart() { # carpeta rev contenedor: repone la política de reinicio de su manifiesto
  local p; p=$(dp_get "$1" "$2" '.manifiesto.HostConfig.RestartPolicy | if . == null then "no" else .Name + (if (.MaximumRetryCount // 0) > 0 then ":\(.MaximumRetryCount)" else "" end) end')
  docker update --restart="${p:-no}" "$3" >/dev/null 2>&1
}
# espera a que ande: healthcheck si tiene, o DP_OK segundos seguidos en marcha
dp_healthy() { # contenedor; si falla, REPLY dice por qué
  local id=$1 st code h at at0 max t0=$SECONDS
  max=$(docker inspect "$id" | jq '.[0].Config.Healthcheck // {} | if (.Test // ["NONE"])[0] == "NONE" then 0 else
    ((.StartPeriod // 0) + ((.Interval // 0 | if . == 0 then 30e9 else . end) + (.Timeout // 0 | if . == 0 then 30e9 else . end)) * (.Retries // 0 | if . == 0 then 3 else . end)) / 1e9 + 10 | ceil | if . > 300 then 300 else . end end')
  at0=$(dp_is "$id" '{{.State.StartedAt}}')
  ((${max:-0})) && paso . "waiting for its healthcheck (up to ${max}s)" || paso . "checking it stays up for ${DP_OK}s"
  while :; do
    IFS=$US read -r st code at h < <(dp_is "$id" "{{.State.Status}}$US{{.State.ExitCode}}$US{{.State.StartedAt}}$US{{if .State.Health}}{{.State.Health.Status}}{{end}}") 
    [[ $st ]] || { REPLY='it crashed on start and Docker deleted it (--rm)'; return 1; }
    if [[ $st == exited && $code == 0 && ${DP_JOB:-} ]]; then return 0; fi   # es una tarea que termina sola
    [[ $st == running ]] || { REPLY="it crashed on start (code $code)"; return 1; }
    [[ $at == "$at0" ]] || { REPLY="it keeps restarting: it crashed on start"; return 1; }
    if ((${max:-0})); then
      case $h in healthy) return 0 ;; unhealthy) REPLY='its healthcheck is failing'; return 1 ;; esac
      ((SECONDS - t0 < max)) || { REPLY="its healthcheck did not pass within ${max}s"; return 1; }
    else ((SECONDS - t0 >= DP_OK)) && return 0; fi
    sleep 1
  done
}

# dp_deploy carpeta rev: corre en segundo plano y no se corta a la mitad aunque se cierre
# la terminal. Va contando en $STEPS. rc 0 si la revisión quedó en uso.
dp_deploy() {
  trap '' INT TERM HUP
  local D=$1 N=$2 W base=${1##*/} old='' oldrev='' oldst='' oname='' new nname why='' par=1 fd s x DP_JOB=''
  W=$(mktemp -d "$D/.tmp.XXXX") || return 1
  exec {fd}>"$D/.lock"; flock -n "$fd" || { paso - 'another deployment of this container is already running'; rm -rf "$W"; return 1; }
  dp_deploy_; s=$?
  rm -rf "$W"; exec {fd}>&-; return $s
}
dp_fail() { paso - "$1"; dp_set "$D" "$N" '.error = $e | if .estado == "new" then .estado = "bad" else . end' --arg e "$1"; }
dp_deploy_() {
  old=$(dp_is "$base" '{{.Id}}')
  if [[ $old ]]; then
    oldst=$(dp_is "$old" '{{.State.Status}}')
    x=$(grep -lF "\"contenedor\":\"$old\"" "$D"/[0-9]*.json | head -1); oldrev=${x##*/}; oldrev=$((10#0${oldrev%.json}))
    ((oldrev)) || { dp_fail "there is another container called $base that is not in this history"; return 1; }
    [[ $oldst == exited || $oldst == created ]] && [[ $(dp_is "$old" '{{.State.ExitCode}}') == 0 ]] && DP_JOB=1
  fi
  nname="$base.r$N" oname="$base.r$oldrev"
  if [[ $oldrev == "$N" ]]; then old='' oldrev=''; fi   # es la misma: solo hay que levantarla

  # 1. preparar todo antes de tocar el que está andando
  paso . "preparing revision $N"
  if ! dp_ensure "$D" "$N" "$nname" 2>"$W/why"; then dp_fail "could not create it: $(tail -1 "$W/why")"; return 1; fi
  new=$REPLY
  if [[ $old ]]; then
    x=$(dp_is "$oname" '{{.Id}}'); [[ ! $x ]] || { dp_fail "the name $oname is taken by another container"; return 1; }
    dp_file "$D" "$oldrev"; x=$REPLY; dp_file "$D" "$N"
    why=$(mjq -rn --slurpfile a "$x" --slurpfile b "$REPLY" 'include "manifiesto"; [choques($a[0].manifiesto; $b[0].manifiesto)[0]] | join(" ")')
    [[ $why || $oldst != running ]] && par=0
  fi
  if ! x=$(dp_taken "$D" "$N" "$old" "$new"); then dp_fail "$x"; return 1; fi
  paso + "revision $N ready"

  # 2. cambiar de uno a otro
  if [[ $old ]] && ((par)); then
    paso . 'starting the new one next to the old one'
    dp_restart "$D" "$N" "$new"
    if ! dp_run docker start "$new"; then dp_why; x="it did not start: $REPLY"; dp_undo "$x"; return 1; fi
    dp_healthy "$new" || { dp_undo "$REPLY"; return 1; }
    paso + 'the new one works'
    if ! dp_run docker rename "$old" "$oname" || ! dp_run docker rename "$new" "$base"; then dp_why; dp_undo "could not rename it: $REPLY"; return 1; fi
    dp_retire
  else
    if [[ $old ]]; then
      if ! dp_run docker rename "$old" "$oname" || ! dp_run docker rename "$new" "$base"; then dp_why; dp_undo "could not rename it: $REPLY"; return 1; fi
      dp_retire || { dp_undo 'could not stop the old one'; return 1; }
    elif [[ $(dp_is "$new" '{{.Name}}') != "/$base" ]]; then
      dp_run docker rename "$new" "$base" || { dp_why; dp_fail "could not rename it: $REPLY"; return 1; }
    fi
    paso . 'starting the new one'
    dp_restart "$D" "$N" "$new"
    if ! dp_run docker start "$new"; then dp_why; x="it did not start: $REPLY"; dp_undo "$x"; return 1; fi
    dp_healthy "$new" || { dp_undo "$REPLY"; return 1; }
    paso + 'the new one works'
  fi
  dp_set "$D" "$N" '.estado = "ok" | .error = ""'; dp_point "$D" "$N"
  paso + "$base is now on revision $N"
  # lo que Docker completó al crearlo se guarda ahora, para no confundirlo después con un cambio de afuera
  if dp_capture "$new" >"$W/now.json" 2>/dev/null; then dp_set "$D" "$N" '.manifiesto = ($m[0].manifiesto | .Image = $i)' --slurpfile m "$W/now.json" --arg i "$(dp_get "$D" "$N" .manifiesto.Image)"; fi
  return 0
}
# detiene el anterior y le saca el reinicio automático: si no, volvería solo al reiniciar el equipo
dp_retire() {
  [[ $old ]] || return 0
  docker update --restart=no "$old" >/dev/null 2>&1
  if [[ $oldst == @(running|paused|restarting) ]]; then
    paso . "stopping the old one (revision $oldrev)"
    dp_run docker stop "$old" || { dp_why; paso ! "could not stop the old one: $REPLY"; return 1; }
    paso + "the old one was kept, stopped, as $oname"
  fi
}
dp_undo() { # motivo: deja todo como estaba
  local name; { docker logs --tail 30 "$new" 2>&1 | sanitize; } >"$D/fallo.log" 2>/dev/null
  dp_fail "$1"
  docker update --restart=no "$new" >/dev/null 2>&1; docker stop "$new" >/dev/null 2>&1
  name=$(dp_is "$new" '{{.Name}}'); [[ $old && $name == "/$base" ]] && docker rename "$new" "$nname" >/dev/null 2>&1
  [[ $old ]] || { dp_restart "$D" "$N" "$new"; return 0; }
  paso . "going back to revision $oldrev"
  if [[ ! $(dp_is "$old" '{{.Id}}') ]]; then   # tenía --rm: se borró al detenerse
    dp_ensure "$D" "$oldrev" "$base" 2>"$W/why" || { paso - "could not recreate the old one: $(tail -1 "$W/why")"; return 1; }; old=$REPLY
  fi
  name=$(dp_is "$old" '{{.Name}}'); [[ $name == "/$base" ]] || docker rename "$old" "$base" >/dev/null 2>&1
  dp_restart "$D" "$oldrev" "$old"
  if [[ $oldst == @(running|paused|restarting) ]]; then
    if ! dp_run docker start "$old"; then dp_why; paso - "⚠ the old one did not start again, check it by hand ($base): $REPLY"; return 1; fi
    dp_healthy "$old" || { paso - "⚠ the old one did not come up either, check it by hand ($base): $REPLY"; return 1; }
    [[ $oldst == paused ]] && docker pause "$old" >/dev/null 2>&1
  fi
  paso + "$base is still on revision $oldrev, as before"
}
# ¿otro contenedor en marcha tiene alguno de estos puertos? Mejor saberlo antes de cortar nada
dp_taken() { # carpeta rev viejo nuevo
  local p h; dp_file "$1" "$2"
  p=$(mjq -r 'include "manifiesto"; .manifiesto | publicados | join(" ")' "$REPLY"); [[ $p ]] || return 0
  h=$(docker ps -q --no-trunc | grep -vxF -e "${3:-x}" -e "${4:-x}" | xargs -r docker inspect | jq -r --arg p "$p" '($p | split(" ")) as $p
    | .[]? | .Name[1:] as $n | (.NetworkSettings.Ports // {}) | to_entries[] | (.key | split("/")[1]) as $t | .value[]? | "\(.HostPort)/\($t)" | select(IN($p[])) | "\(.) \($n)"' | head -1)
  [[ ! $h ]] || { echo "port ${h% *} is already used by ${h#* }"; return 1; }
}
