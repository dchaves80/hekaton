# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/docker.sh: no editar a mano
# Contenedores e imágenes locales.

# Resumen para la portada, corre en segundo plano y escribe en $TMP/home
home_poll() {
  local v c i d
  if v=$(docker version --format '{{.Server.Version}}' 2>/dev/null); then
    c=$(docker ps -a --format "{{.State}}" 2>/dev/null)
    printf 'x %s\nv %s\nr %d\np %d\ns %d\n' "$(docker context show 2>/dev/null)" "$v" "$(grep -c '^running' <<<"$c")" "$(grep -c '^paused' <<<"$c")" "$(grep -vcE '^(running|paused|)$' <<<"$c")" >"$TMP/home.new"
    cp "$TMP/home.new" "$TMP/home.c"; mv "$TMP/home.c" "$TMP/home"   # adelanta los contenedores: contar imágenes tarda
    i=$(docker image ls -q --no-trunc 2>/dev/null | sort -u | grep -c .)
    d=$(docker image ls -q -f dangling=true 2>/dev/null | grep -c .)
    printf 'i %d\nd %d\n' "$i" "$d" >>"$TMP/home.new"
  else echo 'v -' >"$TMP/home.new"; fi
  mv "$TMP/home.new" "$TMP/home"
}
stats_poll() {
  docker stats --no-stream --no-trunc --format "{{.ID}}$US{{.CPUPerc}}$US{{.MemUsage}}$US{{.MemPerc}}$US{{.NetIO}}$US{{.PIDs}}" >"$TMP/stats.new" 2>/dev/null &&
    mv "$TMP/stats.new" "$TMP/stats"
}

# ── contenedores ────────────────────────────────────────────────────────────
ct_load() { # [1 = conservar cursor]
  local keep='' id n s st im p pass out
  list_id; keep=$REPLY
  if ! out=$(docker ps -a --no-trunc --format "{{.ID}}$US{{.Names}}$US{{.State}}$US{{.Status}}$US{{.Image}}$US{{.Ports}}" 2>"$TMP/err"); then
    err_text; toast err "Docker is not responding: $REPLY"; ID=() SRCH=(); list_sync; return 1; fi
  ID=() SRCH=() NAME=() STATE=() STATUS=() IMAGE=() PORTS=() N_ON=0
  for pass in 1 2; do
    while IFS=$US read -r id n s st im p; do
      [[ $id ]] || continue
      [[ $s == running || $s == paused || $s == restarting ]] && ((pass == 2)) && continue
      [[ $s == running || $s == paused || $s == restarting ]] || ((pass == 2)) || continue
      ((pass == 1)) && ((++N_ON))
      ((ONLY_ON && pass == 2)) && continue
      ID+=("$id"); NAME+=("$n"); STATE+=("$s"); STATUS+=("$st"); IMAGE+=("$im"); PORTS+=("$p"); SRCH+=("$n $im $s $p")
    done <<<"$out"
  done
  N_ALL=$(grep -c . <<<"$out"); list_sync "$keep"
}
ct_stats() { # toma la última muestra y pide otra
  local id cpu mem mp net pids v
  if [[ -f $TMP/stats ]]; then
    while IFS=$US read -r id cpu mem mp net pids; do
      CPU[$id]=$cpu MEM[$id]=$mem MEMP[$id]=$mp NET[$id]=$net PIDS[$id]=$pids
      v=${cpu%\%}; v=${v/-/0}; [[ $v == *.* ]] || v+=.00
      v=$((10#${v%%.*} * 10 + 10#${v:${#v}-2:1}))   # décimas de %
      HIST[$id]="${HIST[$id]-} $v"; set -- ${HIST[$id]}; (($# > 30)) && { shift $(($# - 30)); HIST[$id]="$*"; }
    done <"$TMP/stats"
    rm -f "$TMP/stats"
  fi
  kill -0 "${STATS_PID:-0}" 2>/dev/null && [[ ${STATS_PID:-0} != 0 ]] && return
  stats_poll & STATS_PID=$!
}
ct_row() {
  local i=$1 w=$2 id=${ID[$1]} ic cpu='' mem='' im st nw sw=23
  ((w < 70)) && sw=13   # terminal angosta: menos estado, más nombre
  case ${STATE[i]} in
    running) ic='◉' RC=$TXT; cpu=${CPU[$id]-···} mem=${MEM[$id]-···}; mem=${mem%% /*}
      [[ ${STATUS[i]} == *unhealthy* ]] && { ic='▲' RC=$YEL; } ;;
    paused) ic='‖' RC=$YEL ;; restarting) ic='≈' RC=$YEL ;;
    *) ic='○' RC=$DIM ;;
  esac
  st=${STATUS[i]}; st=${st/Up /up }; st=${st/Less than a second/now}; st=${st/Exited /exited }; st=${st/ ago/}; st=${st/About an/1}; st=${st/About a/1}
  st=${st/ hours/h}; st=${st/ minutes/min}; st=${st/ seconds/s}; st=${st/ days/d}; st=${st/ weeks/w}; st=${st/ months/mo}
  st=${st/ second/s}; st=${st/ minute/min}; st=${st/ hour/h}
  nw=$((w - sw - 23)); ((w >= 100)) && nw=$(((w - 48) / 2))
  fit "${NAME[i]}" "$nw"; im="$ic $REPLY "
  ((w >= 100)) && { fit "${IMAGE[i]}" $((w - nw - 48)); im+="$REPLY "; }
  fit "$st" $sw; im+="$REPLY "
  fitr "$cpu" 8; im+=$REPLY; fitr "$mem" 11; fit "$im$REPLY" "$w"
}
ct_detail() { # panel inferior del contenedor elegido
  local i id w=$((COLS - 4)) v s='' max=1 l
  list_cur || { put ''; put ''; put ''; put ''; return; }
  i=$REPLY id=${ID[i]}
  l=" ${NAME[i]} "; l=${l:0:w-10}
  put "$RED2╺━┫$CYA$l$RED2┣${HEAVY:0:COLS-${#l}-9}╲"
  l="${IMAGE[i]}"; put "  ${RED}image   $TXT${l:0:w-40}  ${RED}id $DIM${id:0:12}"
  l=${PORTS[i]:-no published ports}; put "  ${RED}ports   $TXT${l:0:w-9}"
  if [[ ${STATE[i]} == running && ${CPU[$id]-} ]]; then
    for v in ${HIST[$id]}; do ((v > max)) && max=$v; done; ((max < 50)) && max=50
    for v in ${HIST[$id]}; do s+=${SPARK[v * 7 / max]}; done
    bar "${MEMP[$id]}" 10
    l="  ${RED}cpu $CYA$s $TXT${CPU[$id]}  ${RED}mem $MAG$REPLY $TXT${MEM[$id]}"
    ((COLS >= 120)) && l+="  ${RED}net $TXT${NET[$id]}  ${RED}processes $TXT${PIDS[$id]}"
    put "$l"
  else put "  ${RED}status  $DIM${STATUS[i]}"; fi
}
ct_targets() { # T = marcados, o el del cursor
  T=(); local i
  for i in "${!ID[@]}"; do [[ ${MARK[${ID[i]}]-} ]] && T+=("$i"); done
  ((${#T[@]})) || { list_cur && T=("$REPLY"); }
  ((${#T[@]}))
}
ct_names() { local i; REPLY=''; for i in "${T[@]}"; do REPLY+="${REPLY:+, }${NAME[i]}"; done; }

# ct_do verbo gerundio hecho: aplica docker <verbo> a los elegidos
ct_do() {
  local v=$1 g=$2 d=$3 i ok=0 bad=''; local -a T
  ct_targets || return
  ct_names
  if ((${#T[@]} > 1)); then confirm "${v^^} × ${#T[@]}" "This will apply to ${#T[@]} containers:" "${REPLY:0:COLS-12}" || return
  elif [[ $v == stop || $v == restart ]]; then confirm "$([[ $v == stop ]] && echo STOP || echo RESTART)" "${REPLY:0:COLS-12}" || return; fi
  for i in "${T[@]}"; do
    if spin "$g ${NAME[i]}…" docker "$v" "${ID[i]}"; then ((++ok)); else err_text; bad="${NAME[i]}: $REPLY"; fi
  done
  MARK=(); ct_load
  if [[ $bad ]]; then toast err "$bad"; elif ((ok == 1)); then toast ok "${NAME_1:-$REPLY} $d"; else toast ok "$ok containers $d"; fi
}
ct_toggle() {
  list_cur || return; local NAME_1=${NAME[REPLY]}
  case ${STATE[REPLY]} in
    running|restarting) ct_do stop 'Stopping' 'stopped' ;;
    paused) ct_do unpause 'Resuming' 'resumed' ;;
    *) ct_do start 'Starting' 'started' ;;
  esac
}
ct_one() { list_cur || return; local NAME_1=${NAME[REPLY]}; ct_do "$@"; }
ct_rm() {
  local i on=0 bad='' ok=0 n; local -a T lines; ct_targets || return; n=${#T[@]}
  for i in "${T[@]}"; do [[ ${STATE[i]} =~ ^(running|paused|restarting)$ ]] && ((++on)); done
  ct_names; lines=("${REPLY:0:COLS-12}" '')
  ((on)) && lines+=("⚠ $on running: stopped immediately.")
  lines+=('Anything written inside the container is lost.' 'Volumes are left alone.')
  confirm "DELETE × $n" "${lines[@]}" || return
  for i in "${T[@]}"; do
    if spin "Deleting ${NAME[i]}…" docker rm -f "${ID[i]}"; then ((++ok)); else err_text; bad="${NAME[i]}: $REPLY"; fi
  done
  MARK=(); ct_load
  if [[ $bad ]]; then toast err "$bad"; else toast ok "$ok deleted"; fi
}
ct_shell() {
  list_cur || return; local i=$REPLY
  [[ ${STATE[i]} == running ]] || { toast err "${NAME[i]} is not running: start it with s"; return; }
  PAUSE=0 outside "SHELL ▸ ${NAME[i]}   (exit to come back)" docker exec -it "${ID[i]}" \
    sh -c 'command -v bash >/dev/null 2>&1 && exec bash || exec sh'
}
ct_rename() {
  list_cur || return; local i=$REPLY
  ask 'RENAME' 'name' "${NAME[i]}" 'letters, numbers, _ . -' || return
  if spin 'Renaming…' docker rename "${ID[i]}" "$REPLY"; then ct_load; toast ok 'Renamed'; else err_text; toast err "$REPLY"; fi
}

# ── imágenes ────────────────────────────────────────────────────────────────
img_fetch() { # corre en spin: filas ordenadas según $1
  local used
  used=$(docker ps -aq | xargs -r docker inspect -f '{{.Image}}' 2>/dev/null | sort -u | tr '\n' ' ')
  docker image ls --no-trunc --format "{{.ID}}$US{{.Repository}}$US{{.Tag}}$US{{.Size}}$US{{.CreatedSince}}" >"$TMP/img" || return 1
  awk -F"$US" -v OFS="$US" -v used="$used" '
    { n = $4 + 0; m = 1; if ($4 ~ /kB/) m = 1e3; else if ($4 ~ /MB/) m = 1e6; else if ($4 ~ /GB/) m = 1e9; else if ($4 ~ /TB/) m = 1e12
      print sprintf("%d", n * m), $1, $2, $3, $4, $5, (index(used, $1) ? 1 : 0) }' "$TMP/img" |
    case $1 in
      size) sort -s -t"$US" -k1,1nr ;;
      name) sort -s -t"$US" -k3,3 -k4,4 ;;
      *) cat ;;
    esac
}
img_load() {
  local keep id r t s a u b; list_id; keep=$REPLY
  SPIN_KEEP=1 spin 'Scanning images…' img_fetch "$SORT" || { err_text; toast err "Docker is not responding: $REPLY"; ID=() SRCH=(); list_sync; return 1; }
  ID=() SRCH=() IID=() SIZE=() AGE=() USED=() N_DANG=0
  while IFS=$US read -r b id r t s a u; do
    if [[ $r == '<none>' || $t == '<none>' ]]; then ID+=("$id"); ((++N_DANG)); else ID+=("$r:$t"); fi
    IID+=("$id"); SIZE+=("$s"); AGE+=("$a"); USED+=("$u"); SRCH+=("$r:$t ${id#sha256:}")
  done <"$TMP/out"
  list_sync "$keep"
}
img_row() {
  local i=$1 w=$2 n=${ID[$1]} o a
  [[ $n == sha256:* ]] && { n="‹untagged› ${n:7:12}"; RC=$DIM; }
  a=${AGE[i]}; a=${a/ ago/}; a=${a/About an/1}; a=${a/About a/1}; a=${a/ hours/ h}; a=${a/ days/ days}; a=${a/ weeks/ weeks}; a=${a/ months/ months}; a=${a/ years/ years}
  ((USED[i])) && o='◉ in use ' || o='         '
  fit "$n" $((w - 46)); o="$REPLY $o"; fit "${IID[i]:7:12}" 13; o+=$REPLY
  fitr "${SIZE[i]}" 9; o+="$REPLY  "; fit "$a" 11; fit "$o$REPLY" "$w"
}
img_rm() {
  local i n bad='' ok=0 l=''; local -a T; ct_targets || return; n=${#T[@]}
  for i in "${T[@]}"; do l+="${l:+, }${ID[i]}"; done
  confirm "DELETE × $n" "${l:0:COLS-12}" '' 'If the image has other tags, only this one is removed.' 'Docker won’t delete images used by a container.' || return
  for i in "${T[@]}"; do
    if spin "Deleting ${ID[i]}…  ($((ok + 1))/$n)" docker rmi "${ID[i]}"; then ((++ok)); else err_text; bad=$REPLY; fi
  done
  MARK=(); img_load
  if [[ $bad ]]; then toast err "$ok of $n deleted. $bad"; else toast ok "$ok deleted"; fi
}
img_prune() {
  ((N_DANG)) || { toast info 'There are no untagged images'; return; }
  confirm 'CLEAN UP' "Deletes the $N_DANG untagged images that no" 'container uses. Named images are left alone.' || return
  if spin 'Cleaning up…' docker image prune -f; then REPLY=$(tail -1 "$TMP/out"); local m=$REPLY; img_load; toast ok "${m/Total reclaimed space/Espacio recuperado}"
  else err_text; toast err "$REPLY"; fi
}
# split_words "texto": separa por espacios respetando comillas -> W
split_words() {
  W=(); [[ ${1// /} ]] || return 0
  local o; o=$(printf '%s' "$1" | xargs printf '%s\n' 2>/dev/null) || return 1
  mapfile -t W <<<"$o"
}
img_run() { # imagen
  local img=$1 x; local -a cmd W
  local -a F_LABEL=('name' 'ports' 'variables' 'volumes' 'network' 'command' 'mode' 'restart' 'when done')
  local -a F_VAL=('' '' '' '' '' '' 'background' 'no' 'keep')
  local -a F_TYPE=(text text text text text text 'background,interactive' 'no,unless-stopped,always,on-failure' 'keep,delete')
  local -a F_HINT=('optional · leave it empty and Docker makes one up' 'host:container, separated by spaces · 8080:80 127.0.0.1:5432:5432'
    'KEY=value, separated by spaces · use quotes if the value has spaces' 'path:target or name:target · ~/data:/data' 'optional · name of a Docker network'
    'optional · replaces the image’s command' '←→ change · interactive opens the container’s terminal' '←→ change · what Docker does if the container dies' '←→ change · delete removes it when it finishes')
  while form "RUN ▸ $img" 'RUN'; do
    cmd=(run); [[ ${F_VAL[6]} == interactive ]] && cmd+=(-it) || cmd+=(-d)
    [[ ${F_VAL[0]} ]] && cmd+=(--name "${F_VAL[0]// /}")
    if [[ ${F_VAL[8]} == delete ]]; then
      [[ ${F_VAL[7]} != no ]] && { confirm 'NOT ALLOWED' '“Delete when done” does not work with auto restart.' 'Change one of the two.'; continue; }
      cmd+=(--rm)
    elif [[ ${F_VAL[7]} != no ]]; then cmd+=(--restart "${F_VAL[7]}"); fi
    split_words "${F_VAL[1]}" || { toast err 'Unclosed quotes in ports'; return; }; for x in "${W[@]}"; do cmd+=(-p "$x"); done
    split_words "${F_VAL[2]}" || { toast err 'Unclosed quotes in variables'; return; }; for x in "${W[@]}"; do cmd+=(-e "$x"); done
    split_words "${F_VAL[3]}" || { toast err 'Unclosed quotes in volumes'; return; }; for x in "${W[@]}"; do [[ $x == '~'/* ]] && x=$HOME${x:1}; cmd+=(-v "$x"); done
    [[ ${F_VAL[4]} ]] && cmd+=(--network "${F_VAL[4]// /}")
    split_words "${F_VAL[5]}" || { toast err 'Unclosed quotes in the command'; return; }
    cmd+=("$img" "${W[@]}")
    if [[ ${F_VAL[6]} == interactive ]]; then PAUSE=0 outside "docker ${cmd[*]}" docker "${cmd[@]}"; return; fi
    if spin "Launching $img…" docker "${cmd[@]}"; then REPLY=$(tail -1 "$TMP/out"); toast ok "Running: ${F_VAL[0]:-${REPLY:0:12}}"; return
    else
      grep -v -e '^ *$' -e "See 'docker" -e 'docker run --help' "$TMP/err" >"$TMP/err2"; mv "$TMP/err2" "$TMP/err"; err_text; x=$REPLY
      # si llegó a crearse antes de fallar, Docker lo deja en la lista
      confirm 'IT DID NOT START' "${x:0:COLS-12}" '' 'Fix the details and try again?' || { toast err "$x"; return; }
    fi
  done
}
img_tag() {
  list_cur || return; local i=$REPLY
  ask 'TAG' 'new tag' "${ID[i]/#sha256:*/}" 'name:version · adds another name to the same image' || return
  if spin 'Tagging…' docker tag "${IID[i]}" "$REPLY"; then img_load; toast ok 'Tag added'; else err_text; toast err "$REPLY"; fi
}
img_pull() { # referencia
  valid_ref "$1" || { toast err "Invalid image name: $1"; return 1; }
  local -a R_NAME R_URL R_USER; reg_load; ref_host "$1"; [[ $REPLY ]] && { docker_trust "https://$REPLY" || return 1; }
  if outside "PULL ▸ $1" docker_as "$1" pull "$1"; then toast ok "Pulled: $1"; else toast err "Could not pull $1"; return 1; fi
}
img_push() {
  list_cur || return; local i=$REPLY ref name; local -a R_NAME R_URL R_USER O; reg_load
  name=${ID[i]}; [[ $name == sha256:* ]] && { toast err 'Give it a tag first with t'; return; }
  # destinos: Docker Hub, registrys y servidores Gitea, cada uno con su usuario
  local -a G_NAME G_URL G_USR G_KND DH=('') DU=("${R_USER[0]}"); gt_load; O=("0|Docker Hub${R_USER[0]:+  (${R_USER[0]})}")
  for ((ref = 1; ref < ${#R_URL[@]}; ref++)); do host_of "${R_URL[ref]}"; DH+=("$REPLY"); DU+=(''); O+=("${#O[@]}|${R_NAME[ref]}${R_USER[ref]:+  (${R_USER[ref]})}"); done
  for ref in "${!G_URL[@]}"; do gt_reg_of "${G_URL[ref]}" "${G_KND[ref]}"; DH+=("$REPLY"); DU+=("${G_USR[ref]}"); O+=("${#O[@]}|${G_NAME[ref]}  · ${G_KND[ref]}${G_USR[ref]:+ (${G_USR[ref]})}"); done
  popup 'PUSH WHERE?' "${O[@]}" || return; ref=$REPLY
  ref_host "$name"; [[ $REPLY ]] && name=${name#*/}
  [[ ${DU[ref]} ]] && name="${DU[ref],,}/${name##*/}"
  [[ ${DH[ref]} ]] && name="${DH[ref]}/$name"
  ask 'PUSH' 'target' "$name" 'full name it will have in the registry' || return
  ref=$REPLY; valid_ref "$ref" || { toast err 'Invalid name'; return; }
  confirm 'PUSH IMAGE' "${ID[i]}" "  ▸ $ref" '' 'If the repository is public, anyone can see it.' || return
  [[ $ref == "${ID[i]}" ]] || spin 'Tagging…' docker tag "${IID[i]}" "$ref" || { err_text; toast err "$REPLY"; return; }
  reg_load; ref_host "$ref"; [[ $REPLY ]] && { docker_trust "https://$REPLY" || return; }
  if outside "PUSH ▸ $ref" docker_as "$ref" push "$ref"; then toast ok "Pushed: $ref"; else toast err 'Could not push (check the account in REGISTRIES)'; fi
}
