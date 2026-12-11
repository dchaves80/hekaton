# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/screens.sh: no editar a mano
# Pantallas.

list_vars='local CUR=0 TOP=0 FILTER="" FILTERING=0 LIST_H=1; local ROWC=""; local -a V=() ID=() SRCH=() ROW=() TW=() PRE=() PKEYS=(); local -A MARK=()'

# ── portada ─────────────────────────────────────────────────────────────────
logo() { # filas del logo en LG; con GLITCH=1 desfasa y tiñe alguna
  local i g=-1 d a c1 c2 pad; LG=()
  ((${1:-0})) && { g=$((RANDOM % 6)); d=$((RANDOM % 4 + 1)); }
  if ((COLS < 64)); then
    LG=("$RED▞▞▞ $B${RED}H E K A $B${CYA}T O N$X $RED▞▞▞"); LG_W=21; return; fi
  for i in 0 1 2 3 4 5; do
    c1=${LOGO_A[i]} c2=${LOGO_B[i]} a="${LOGO_HEKA[i]}" pad=''
    if ((i == g)); then pad=${SPACES:0:d}; c1=$CYA c2=$RED; a=${a:d}; a=${a//█/▓}; fi
    LG+=("$pad$B$c1$a $c2${LOGO_TON[i]}")
  done; LG_W=61
}
# WH: el hecatónquiro, con un mundo en cada mano. Se mueve solo, sin relación con el menú;
# los mundos sin configurar van apagados. Debajo, un cubo por contenedor.
titan() { # tamaño cuadro activos pausados apagados mundos_sin_señal
  local k s l='' c=0 n q=$(($2 % TITAN_N))
  local -a P=([0]=$RED3 [1]=$RED [2]=$RED [3]=$RED2 [4]=$CYA [5]=$YEL)
  for k in 0 1 2 3 4 5; do
    for s in 0 1 2 3; do P[6 + 4 * k + s]=$ARMC; done
    [[ $6 == *$k* ]] && P[30 + k]=$RED2 || P[30 + k]=$MAG
  done
  (($2 % 47 == 46)) && P[4]=$RED2                    # pestañea
  ((q % 10 < 2)) && P[5]=$WHT                       # late
  "titan_$1_$q"
  n=$(($3 + $4 + $5)); ((n > WH_W / 2 - 2)) && n=$((WH_W / 2 - 2))
  for ((c = 0; c < n; c++)); do if ((c < $3)); then l+="$CYA■ "; elif ((c < $3 + $4)); then l+="$YEL■ "; else l+="$RED2□ "; fi; done
  s=$(((WH_W - 2 * n) / 2)); WH+=("${SPACES:0:s}$l${SPACES:0:WH_W - s - 2 * n}")
}
boot_fx() {
  ((FX)) || return
  local f i pad n; local -a LG
  for ((f = 0; f < 9; f++)); do
    tui_size; L=(); logo 1; n=$((ROWS / 2 - 4)); for ((i = 0; i < n; i++)); do put ''; done
    pad=$(((COLS - LG_W) / 2)); ((pad < 0)) && pad=0
    for i in "${!LG[@]}"; do
      ((f < 6 && RANDOM % 8 > f)) && { put "${SPACES:0:pad + RANDOM % 5}$RED3${SLASH:0:RANDOM % LG_W}"; continue; }
      put "${SPACES:0:pad}${LG[i]}"
    done
    put ''; n=$(((f + 1) * (LG_W - 24) / 9)); put "${SPACES:0:pad}${DIM}connecting to grid  $CYA${HEAVY:0:n}$RED3${RULE:0:LG_W-24-n}"
    flush
    if IFS= read -rsn1 -t 0.06 _; then while IFS= read -rsn1 -t 0.01 _; do :; done; return; fi
  done
}
screen_home() {
  local cur=0 t=0 i k a b l ver='' on=0 pa=0 off=0 img='···' dang=0 ctx='' pid=0 last=-99 pad d g side row n nc=0 nm=0 gtl='' ghl='' fresh=1 airy below nr wo mo tam WH_W=0 dim
  local -a LG WH M R_NAME R_URL R_USER G_NAME G_URL G_USR G_KND
  while :; do
    if ((SECONDS - last >= 5)) && ! { ((pid)) && kill -0 "$pid" 2>/dev/null; }; then home_poll & pid=$!; last=$SECONDS; fi
    if [[ -f $TMP/home ]]; then
      nm=0 ver=-; while read -r k a; do case $k in v) ver=$a ;; r) on=$a ;; p) pa=$a ;; s) off=$a ;; i) img=$a ;; d) dang=$a ;; x) ctx=$a ;; esac; done <"$TMP/home"
      rm -f "$TMP/home"; DOCKER_V=$ver; IDLE="docker $ver · context ${ctx:-?}"
      [[ $ver == - ]] && { on=0 pa=0 off=0 img=0; IDLE='NO DOCKER SIGNAL · try: sudo systemctl start docker'; command -v docker >/dev/null || IDLE='no Docker on this machine'; }
    fi
    ((fresh)) && { reg_load; fresh=0 nm=0 nc=0; gt_load; for l in "${R_USER[@]}" "${G_USR[@]}"; do [[ $l ]] && ((++nc)); done
      for k in gitea github; do
        n=0 a=''; for i in "${!G_KND[@]}"; do [[ ${G_KND[i]} == "$k" ]] && { ((++n)); a=${G_NAME[i]}; [[ $k == github ]] && a=${G_USR[i]:-no account}; }; done
        case $n in 0) a='not set up' ;; 1) ;; *) a="$n servers" ;; esac; [[ $k == gitea ]] && gtl=$a || ghl=$a
      done; }
    if ((!nm)); then   # el menú se rearma solo si cambió algún dato, no en cada cuadro
    M=("c|CONTAINERS|$on running of $((on + pa + off))" "i|IMAGES|$img local" 'h|DOCKER HUB|search and pull' "m|MY REPOS|${R_USER[0]:-no account}"
       "r|REGISTRIES|$(pl $((${#R_NAME[@]} - 1)) remote remote; echo "$REPLY")"
       "t|GITEA|${gtl:0:18}" "g|GITHUB|${ghl:0:18}" "3|K3S|$(k_bin && echo 'read only' || echo 'not installed')" "n|NGINX|$(ng_bin && echo 'domains & proxies' || echo 'not installed')" "a|CREDENTIALS|$(pl $nc saved saved; echo "$REPLY")" 's|SYSTEM|disk and engine' "b|ABOUT|version $VERSION")
    for l in "${PROXIMAS[@]}"; do IFS='|' read -r k a b <<<"$l"; M+=("$k|$a|coming soon"); done
    M+=('q|DISCONNECT|'); nm=${#M[@]}
    [[ ! $ver ]] && M[0]='c|CONTAINERS|···' M[1]='i|IMAGES|···'
    fi
    tui_size; L=(); hints '↑↓|move' 'enter|open' 'letter|shortcut' 'l|Español' 'v|certificates' 'q|quit'
    g=0; ((FX && RANDOM % 28 == 0)) && g=1; logo $g
    ((FX)) && t=$((${EPOCHREALTIME//[!0-9]/} / 200000))   # el cuadro sale del reloj: las teclas no lo apuran
    pad=$(((COLS - LG_W) / 2)); ((pad < 0)) && pad=0
    # airy: un renglón libre entre opciones. El titán va al costado o debajo, según entre.
    airy=$((ROWS >= 34)) side=0 below=0 tam=''
    if ((COLS >= 106 && ROWS >= 40)); then side=1 tam=grande; elif ((COLS >= 92 && ROWS >= 26)); then side=1 tam=chico
    elif ((COLS >= 46 && ROWS >= 38)); then below=1 tam=chico; ((ROWS < 48)) && airy=0; fi
    WH=() dim=''; [[ $ver == - ]] && dim=01; [[ ${R_USER[0]} ]] || dim+=2; ((${#R_NAME[@]} > 1)) || dim+=3; [[ $gtl == 'not set up' ]] && dim+=4; [[ $ghl == 'not set up' ]] && dim+=5
    [[ $tam ]] && titan "$tam" "$t" "$on" "$pa" "$off" "x$dim"
    n=$((airy ? 2 * nm - 1 : nm)) nr=$((airy ? 2 * nm - 1 : nm)); ((side && nr < ${#WH[@]})) && nr=${#WH[@]}
    mo=$(((nr - n) / 2)) wo=$(((nr - ${#WH[@]}) / 2))
    n=$(((ROWS - 4 - ${#LG[@]} - nr - 2 - (below ? ${#WH[@]} + 1 : 0)) / 2))
    for ((i = 0; i < n; i++)); do put ''; done
    for l in "${LG[@]}"; do put "${SPACES:0:pad}$l"; done
    printf -v d '╱╱ MANAGE EVERYTHING ╱╱ %(%H:%M:%S)T ╱╱' -1
    ((ROWS > 16)) && put "${SPACES:0:(COLS > ${#d} ? (COLS - ${#d}) / 2 : 0)}$RED2$d"; ((ROWS > 24)) && put ''
    pad=$((side ? (COLS - 46 - WH_W) / 2 : (COLS - 42) / 2)); ((pad < 0)) && pad=0
    for ((row = 0; row < nr; row++)); do
      l="${SPACES:0:42}"
      i=$((row - mo)); ((airy && i >= 0)) && i=$((i % 2 ? -1 : i / 2))
      if ((i >= 0 && i < nm)); then
        IFS='|' read -r k a b <<<"${M[i]}"; fit "$a" 14; a=$REPLY; fitr "$b" 18; b=$REPLY
        if ((i == cur)); then l="$BGSEL$CYA▌$B$k$X$BGSEL$CYA ▸ $B$a$X$BGSEL$CYA $b ▞$X  "
        elif [[ $b == *soon ]]; then l=" $RED3$k ░ $a $b    "
        else l=" $RED$k $RED2▪ $TXT$a $DIM$b    "; fi
      fi
      ((side && row >= wo && row < wo + ${#WH[@]})) && l+="$X    ${WH[row - wo]}"
      put "${SPACES:0:pad}$l"
    done
    if ((below)); then put ''; pad=$(((COLS - WH_W) / 2)); ((pad < 0)) && pad=0; for l in "${WH[@]}"; do put "${SPACES:0:pad}$l"; done; fi
    FILTER='' bottom
    ((FX && ${#WH[@]})) && read_key 0.2 || read_key 1
    case $KEY in
      UP|k|BACKTAB) cur=$(((cur + nm - 1) % nm)); continue ;; DOWN|j|TAB) cur=$(((cur + 1) % nm)); continue ;;
      HOME) cur=0 ;; END) cur=$((nm - 1)) ;;
      ENTER|RIGHT) KEY=${M[cur]%%|*} ;;
    esac
    for i in "${!M[@]}"; do [[ ${M[i]%%|*} == "$KEY" ]] && cur=$i; done
    case $KEY in
      c) screen_containers ;; i) screen_images ;; h) screen_hub ;; m) screen_hub mios ;; r) screen_registries ;;
      3) screen_k8s ;; n) screen_nginx ;; v) screen_certs ;; t) screen_forge gitea ;; g) screen_forge github ;; a) screen_creds ;; l) conf_edit '.lang = $l' --arg l "$([[ $IDIOMA == es ]] && echo en || echo es)"; OTRO_IDIOMA=1; return ;; s) pager 'SYSTEM · measuring the disk may take a while' 0 sys_info ;; b) PMODE=text pager 'ABOUT' 0 acerca ;; q) return ;;
      ?) for i in "${!PROXIMAS[@]}"; do [[ ${PROXIMAS[i]%%|*} == "$KEY" ]] && locked "$i"; done ;;
    esac
    [[ $KEY == TICK || $KEY == NONE ]] || last=-99 fresh=1
  done
}
sys_info() {
  echo '## Disk usage'; echo; docker system df; echo
  echo '## Engine'; echo
  docker info --format 'version       {{.ServerVersion}}
system        {{.OperatingSystem}} ({{.Architecture}})
kernel        {{.KernelVersion}}
data in       {{.DockerRootDir}}
storage       {{.Driver}}
cpu / memory  {{.NCPU}} cores / {{.MemTotal}} bytes
containers    {{.Containers}} ({{.ContainersRunning}} running)'
}

# ── contenedores ────────────────────────────────────────────────────────────
screen_containers() {
  eval "$list_vars"
  local ONLY_ON=0 N_ON=0 N_ALL=0 STATS_PID=0 last=-99 EMPTY='no containers · launch one from IMAGES with x'
  local -a NAME=() STATE=() STATUS=() IMAGE=() PORTS=(); local -A CPU=() MEM=() MEMP=() NET=() PIDS=() HIST=()
  local det a w nw sw
  while :; do
    if ((SECONDS - last >= 2)); then ct_load; ct_stats; last=$SECONDS; fi
    top CONTAINERS "◉ $N_ON running  ○ $((N_ALL - N_ON)) stopped "
    hints '↑↓|move' 'enter|actions' 's|start/stop' 'r|restart' 'l|logs' 'e|shell' 'c|configuration' 'h|history' 'H|histories' 'i|inspect' 'd|delete' \
      'space|mark' 'a|'"$( ((ONLY_ON)) && echo 'show all' || echo 'running only')" '/|filter' 'q|back'
    w=$((COLS - 5)) sw=23; ((w < 70)) && sw=13; nw=$((w - sw - 23)); ((w >= 100)) && nw=$(((w - 48) / 2))
    fit NAME "$nw"; a="    $REPLY "; ((w >= 100)) && { fit IMAGE $((w - nw - 48)); a+="$REPLY "; }
    fit STATUS $sw; a+="$REPLY "; fitr CPU 8; a+=$REPLY; fitr MEM 11; put " $RED2$a$REPLY"
    det=$((ROWS >= 22 ? 4 : 0)); body_rows; list_draw $((REPLY - det)) ct_row; ((det)) && ct_detail
    bottom; read_key 1; list_key && continue
    a=$KEY
    if [[ $a == ENTER ]] && list_cur; then
      popup "${NAME[REPLY]}" "s|$([[ ${STATE[REPLY]} == running ]] && echo Stop || echo Start)" 'r|Restart' 'p|Pause / resume' 'c|Configuration: ports, variables, volumes, network…' 'h|Deployment history: back and forward' 'l|Follow live logs' \
        'e|Open a shell inside' 'i|Inspect' 't|Processes' 'n|Rename' 'd|Delete' && a=$REPLY || continue
    fi
    list_cur || [[ $a == [qaH] || $a == ESC || $a == LEFT ]] || continue
    case $a in
      s) ct_toggle ;; r) ct_one restart 'Restarting' 'restarted' ;;
      p) [[ ${STATE[REPLY]} == paused ]] && ct_one unpause 'Resuming' 'resumed' || ct_one pause 'Pausing' 'paused' ;;
      l) pager "LOGS ▸ ${NAME[REPLY]}" 1 docker logs --tail 1000 "${ID[REPLY]}" ;;
      i) pager "INSPECT ▸ ${NAME[REPLY]}" 0 ct_inspect "${ID[REPLY]}" ;;
      t) pager "PROCESSES ▸ ${NAME[REPLY]}" 1 docker top "${ID[REPLY]}" ;;
      e) ct_shell ;; n) ct_rename ;; d|DEL) ct_rm ;;
      c) ct_config "${ID[REPLY]}"; last=-99 ;; h) ct_history "${ID[REPLY]}"; last=-99 ;; H) screen_histories; last=-99 ;;
      a) ((ONLY_ON ^= 1)); last=-99 ;;
      q|ESC|LEFT) break ;;
    esac
  done
  ((STATS_PID)) && kill "$STATS_PID" 2>/dev/null; rm -f "$TMP/stats"
}
ct_inspect() { docker inspect "$1" | jq '.[0]'; }

# ── imágenes ────────────────────────────────────────────────────────────────
screen_images() {
  eval "$list_vars"
  local SORT=date N_DANG=0 a img EMPTY='no images · pull one with p or from DOCKER HUB'
  local -a IID=() SIZE=() AGE=() USED=()
  top IMAGES ''; hints 'q|back'; put ''; bottom; img_load
  while :; do
    top IMAGES "${#ID[@]} tags · $N_DANG unnamed · sort: $SORT "
    hints '↑↓|move' 'enter|actions' 'x|run' 'p|pull' 'u|push' 't|tag' 'i|inspect' 'd|delete' 'space|mark' 'o|sort' 'z|clean up unnamed' '/|filter' 'r|reload' 'q|back'
    fit IMAGE $((COLS - 51)); a="$REPLY          "; fit ID 13; a+=$REPLY; fitr SIZE 9; put "   $RED2$a$REPLY  CREATED"
    body_rows; list_draw "$REPLY" img_row
    bottom; read_key 1; list_key && continue
    a=$KEY; list_cur && img=${ID[REPLY]}
    if [[ $a == ENTER ]] && list_cur; then
      popup "${img:0:50}" 'x|Run a container' 'm|New container with full configuration' 'u|Push to a registry' 't|Add tag' 'i|Inspect' 'y|Layer history' 'd|Delete' && a=$REPLY || continue
    fi
    list_cur || [[ $a == [qpr] || $a == ESC || $a == LEFT ]] || continue
    case $a in
      x) img_run "$img" ;; m) img_deploy "$img" ;;
      p) ask 'DOWNLOAD' image '' 'nginx:alpine · ghcr.io/user/app:1.0 · my.registry:5000/app' && img_pull "$REPLY" && img_load ;;
      u) img_push; img_load ;;
      t) img_tag ;; d|DEL) img_rm ;; z) img_prune ;; r) img_load && toast ok 'Updated' ;;
      i) pager "INSPECT ▸ $img" 0 ct_inspect "$img" ;;
      y) pager "LAYERS ▸ $img" 0 docker history --format '{{.Size}}	{{.CreatedSince}}	{{.CreatedBy}}' --no-trunc "$img" ;;
      o) case $SORT in date) SORT=size ;; size) SORT=name ;; *) SORT=date ;; esac; CUR=0 TOP=0 ID=(); img_load ;;
      q|ESC|LEFT) return ;;
    esac
  done
}

# ── Docker Hub ──────────────────────────────────────────────────────────────
hub_row() {
  local i=$1 w=$2 nw=$(($2 < 100 ? 30 : 40)) o
  fit "${ID[i]}" "$nw"; o=$REPLY; fit "${KIND[i]}" 8; o+=" $REPLY"
  kilo "${STARS[i]}"; fitr "♥ $REPLY" 9; o+=$REPLY; kilo "${PULLS[i]}"; fitr "↓ $REPLY" 10; o+="$REPLY  "
  [[ ${KIND[i]} == private ]] && RC=$MAG
  fit "${DESC[i]}" $((w - nw - 30)); REPLY=$o$REPLY
}
hub_load() { # función args...
  local n s p k d
  SPIN_CANCEL=1 spin 'Scanning Docker Hub…' "$@"; case $? in 0) ;; 130) return 1 ;; *) err_text; toast err "$REPLY"; return 1 ;; esac
  ID=() SRCH=() STARS=() PULLS=() KIND=() DESC=() CUR=0 TOP=0 FILTER=''
  while IFS=$US read -r n s p k d; do ID+=("$n"); STARS+=("$s"); PULLS+=("$p"); KIND+=("$k"); DESC+=("$d"); SRCH+=("$n $d"); done <"$TMP/out"
  list_sync
}
# corre en spin: mine_list solo_privados dueño [usuario clave]. Con usuario baja la
# lista de nuevo; sin él filtra la que ya tiene. Privados primero, después por nombre.
mine_list() {
  if [[ ${3:-} ]]; then hub_all "$3" "$4" >"$TMP/mine.new" || return 1; mv "$TMP/mine.new" "$TMP/mine"; fi
  awk -F"$US" -v OFS="$US" -v solo="$1" -v own="$2" '{ p = ($4 == "private"); if (!p) $4 = "public"; split($1, d, "/")
    if ((p || !solo) && (own == "" || d[1] == own)) print (p ? 0 : 1), $0 }' "$TMP/mine" |
    LC_ALL=C sort -t"$US" -k1,1n -k2,2 | cut -d"$US" -f2-
}
screen_hub() { # [mios]: abre directo en los repos de la cuenta
  eval "$list_vars"
  local MINE=0 SOLO=0 OWN='' i NOMARK=1 Q='' WHAT='' a hu hp EMPTY='press b to search Docker Hub'
  local -a STARS=() PULLS=() KIND=() DESC=() R_NAME R_URL R_USER O n=()
  reg_load; hu=${R_USER[0]}; cred_get "$HUB_URL" "$hu"; hp=$REPLY; [[ $hp ]] || hu=''
  a=b; [[ ${1:-} == mios ]] && a=m
  while :; do
    top "DOCKER HUB${WHAT:+ ▸ $WHAT}" "$([[ $hu ]] && echo "◉ $hu" || echo '○ anonymous') "
    hints '↑↓|move' 'enter|versions' 'b|search' 'm|my repos' 'v|private only / all' 'o|switch owner' 'c|account' '/|filter' 'q|back'
    fit IMAGE $((COLS - 5 < 100 ? 30 : 40)); put "   $RED2$REPLY TYPE       FAVS  DOWNLOADS DESCRIPTION"
    body_rows; list_draw "$REPLY" hub_row; bottom
    if [[ ! $a ]]; then read_key 1; list_key && continue; a=$KEY; fi
    case $a in
      b) if ask 'SEARCH DOCKER HUB' 'image' "$Q" 'nginx · postgres · user/app'; then Q=$REPLY; MINE=0; hub_load hub_search "$hu" "$hp" "$Q" && WHAT="«$Q»" EMPTY='no results · b to search for something else'; fi ;;
      m|v|o)
        if [[ ! $hu ]]; then EMPTY='to see your repos, private ones too, add your account with c'; toast info 'There is no Docker Hub account yet'
        else
          if ((!MINE)) || [[ $a == m ]]; then SOLO=0 OWN=''; n=("$hu" "$hp"); else n=(); fi
          case $a in
            v) SOLO=$((!SOLO)) ;;
            o) ((${#n[@]})) || { mapfile -t O < <(cut -d/ -f1 "$TMP/mine" | awk '!v[$0]++')   # todos > cada dueño > todos
                 for i in "${!O[@]}"; do [[ ${O[i]} == "$OWN" ]] && break; done
                 [[ $OWN ]] && OWN=${O[i + 1]-} || OWN=${O[0]-}; } ;;
          esac
          if hub_load mine_list "$SOLO" "$OWN" "${n[@]}"; then
            MINE=1 EMPTY='no repos to show'; i=$(grep -c "${US}private${US}" "$TMP/out")
            WHAT="MY REPOS${OWN:+ ▸ $OWN} · ${#ID[@]}"; ((SOLO)) && WHAT+=' (private only)' || WHAT+=" ($i private)"
          fi
        fi ;;
      c) reg_account 0; reg_load; hu=${R_USER[0]}; cred_get "$HUB_URL" "$hu"; hp=$REPLY; [[ $hp ]] || hu=''
         [[ $hu ]] && { a=m; continue; } ;;
      ENTER|RIGHT) list_cur && screen_tags 0 "${ID[REPLY]}" ;;
      q|ESC|LEFT) return ;;
    esac
    a=''
  done
}

# ── versiones de una imagen (Hub o registry) ────────────────────────────────
tag_row() {
  local i=$1 w=$2 o
  if ((HUB)); then human "${TSIZE[i]}"; fitr "$REPLY" 10; o=$REPLY; fit "${TDATE[i]}" 12; o+="   $REPLY"
    fit "${ID[i]}" 34; o="$REPLY $o"; fit "${TARCH[i]}" $((w - 60)); REPLY=$o$REPLY
  else fit "${ID[i]}" "$w"; fi
}
screen_tags() { # índice_registry repositorio
  eval "$list_vars"
  local ri=$1 repo=$2 HUB=0 NOMARK=1 u p base pre t s d ar a rr EMPTY='no published versions'
  local -a TSIZE=() TDATE=() TARCH=() R_NAME R_URL R_USER; reg_load
  u=${R_USER[ri]} base=${R_URL[ri]}; cred_get "$base" "$u"; p=$REPLY; [[ $p ]] || u=''
  top "VERSIONS ▸ $repo" ''; hints 'esc|cancel'; bottom
  if ((ri == 0)); then HUB=1 pre='' base=$HUB_REG rr=$repo; [[ $rr == */* ]] || rr="library/$rr"; SPIN_CANCEL=1 spin "Reading versions of $repo…" hub_tags "$u" "$p" "$repo"
  else host_of "$base"; pre="$REPLY/" rr=$repo; SPIN_CANCEL=1 spin "Reading versions of $repo…" reg_tags "$base" "$u" "$p" "$repo"; fi
  case $? in 0) ;; 130) return ;; *) err_text; toast err "$REPLY"; return 1 ;; esac
  while IFS=$US read -r t s d ar; do [[ $t =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]] || continue; ID+=("$t"); SRCH+=("$t $ar"); TSIZE+=("$s"); TDATE+=("$d"); TARCH+=("$ar"); done <"$TMP/out"
  list_sync
  while :; do
    top "VERSIONS ▸ $pre$repo" "$( ((HUB && ${#ID[@]} >= 300)) && echo 'the 300 newest' || { pl ${#ID[@]} version versions; echo "$REPLY"; }) "
    hints '↑↓|move' 'enter|actions' 'p|pull' 'x|pull and run' 'i|details' 'v|type a version' '/|filter' 'q|back'
    if ((HUB)); then fit VERSION 34; put "   $RED2$REPLY       SIZE   DATE        PLATFORMS"; else put "   ${RED2}VERSION"; fi
    body_rows; list_draw "$REPLY" tag_row; bottom; read_key 1; list_key && continue
    a=$KEY
    if [[ $a == ENTER ]] && list_cur; then popup "$repo:${ID[REPLY]}" 'p|Pull' 'x|Pull and run' 'i|View manifest details' && a=$REPLY || continue; fi
    [[ $a == [q] || $a == ESC || $a == LEFT ]] && return
    if [[ $a == v ]]; then ask 'PULL A VERSION' "$repo:" '' 'the exact tag · 1.27-alpine' && img_pull "$pre$repo:$REPLY"; continue; fi
    list_cur || continue; t=${ID[REPLY]}
    case $a in
      p) img_pull "$pre$repo:$t" ;;
      x) img_pull "$pre$repo:$t" && img_run "$pre$repo:$t" ;;
      i) pager "DETAILS ▸ $repo:$t" 0 reg_manifest "$base" "$u" "$p" "$rr" "$t" ;;
    esac
  done
}

# ── registrys ───────────────────────────────────────────────────────────────
reg_row() {
  local i=$1 w=$2 o
  fit "${R_NAME[i]}" 24; o=$REPLY; fit "${R_URL[i]}" $((w - 54)); o+=" $REPLY"
  if [[ ${R_USER[i]} ]]; then fit "◉ ${R_USER[i]}" 28; else fit '○ anonymous' 28; fi
  REPLY="$o $REPLY"
}
# comprueba la cuenta contra el servidor antes de guardarla
reg_check() { # url usuario contraseña; anota el resultado en CHK
  _reg_check "$@"; local rc=$?
  ((rc == 130)) && return 130
  [[ $2 ]] && printf -v "CHK[$1]" '%s %(%H:%M)T' "$( ((rc)) && echo '✗ rejected' || echo '✓ verified')"
  return $rc
}
_reg_check() {
  if [[ $1 == "$HUB_URL" ]]; then [[ $2 ]] || return 0; rm -f "$TMP/hub.jwt"; SPIN_CANCEL=1 spin 'Checking the account…' hub_login "$2" "$3"
  else SPIN_CANCEL=1 spin "Connecting to $1…" reg_ping "$1" "$2" "$3"; fi
}
warn_http() { # url usuario: avisa si la contraseña viajaría sin cifrar
  [[ $2 && $1 == http://* && ! $1 =~ ^http://(localhost|127\.[0-9.]+)(:|$) ]] || return 0
  confirm 'NOT ENCRYPTED' "$1 does not use https:" 'the password travels in plain sight over the network.' '' 'Continue anyway?'
}
reg_account() { # índice: cuenta de un registry ya cargado
  local i=$1 u p url old; local -a R_NAME R_URL R_USER; reg_load; url=${R_URL[i]} old=${R_USER[i]}
  local -a F_LABEL=(user 'password') F_VAL=("$old" '') F_TYPE=(text secret)
  local -a F_HINT=('your user name, not your email · empty = remove the account' 'an access token beats your password; with two-step verification it is required')
  form "ACCOUNT ▸ ${R_NAME[i]}" SAVE || return 1
  u=${F_VAL[0]// /} p=${F_VAL[1]}
  if [[ ! $u ]]; then
    [[ $old ]] && cred_del "$url" "$old"
    reg_set_user "$i" ''; toast ok 'Account removed'; return
  fi
  if [[ ! $p && $u == "$old" ]]; then cred_where "$url" "$u"; [[ $REPLY != missing ]] && { toast info 'No changes: the existing key stays'; return 1; }; fi
  [[ $p ]] || { toast err 'The password or token is missing'; return 1; }
  warn_http "$url" "$u" || return 1
  if ! reg_check "$url" "$u" "$p"; then err_text; confirm 'COULD NOT SIGN IN' "${REPLY:0:COLS-12}" '' 'Save the account anyway?' || return 1; fi
  [[ $old && $old != "$u" ]] && cred_del "$url" "$old"
  cred_set "$url" "$u" "$p"; reg_set_user "$i" "$u"; toast ok "Account saved in: $REPLY"
}
reg_set_user() {
  if (($1 == 0)); then conf_edit '.hub_user = $u' --arg u "$2"
  else conf_edit '.registries[$i].user = $u' --argjson i $(($1 - 1)) --arg u "$2"; fi
}
reg_add() {
  local n url u p; local -a R_NAME R_URL R_USER
  local -a F_LABEL=(name address user 'password') F_VAL=('' '' '' '') F_TYPE=(text text text secret)
  local -a F_HINT=('whatever you want to call it' 'registry.mydomain.com · ghcr.io · localhost:5000' 'optional · empty signs in as anonymous' 'optional · password or access token')
  while form 'NEW REGISTRY' 'CONNECT'; do
    n=${F_VAL[0]} url=${F_VAL[1]// /} u=${F_VAL[2]// /} p=${F_VAL[3]}
    url_guess "$url"; url=$REPLY
    url=${url%/}; url=${url%/v2}
    [[ $url =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || { confirm 'INVALID ADDRESS' 'Just the server and, if needed, the port:' 'registry.mydomain.com:5000' '' 'Fix it?' && continue; return; }
    [[ $n ]] || { host_of "$url"; n=$REPLY; }
    reg_load; for p in "${R_URL[@]}"; do [[ $p == "$url" ]] && { toast err 'That registry is already listed'; return; }; done; p=${F_VAL[3]}
    [[ $u && ! $p ]] && { confirm 'PASSWORD MISSING' 'You entered a user but no password.' 'Fill it in?' && continue; u=''; }
    warn_http "$url" "$u" || continue
    if ! reg_check "$url" "$u" "$p"; then err_text; confirm 'NO CONNECTION' "${REPLY:0:COLS-12}" '' 'Save it anyway?' || continue; fi
    conf_edit '.registries += [{name: $n, url: $l, user: $u}]' --arg n "$n" --arg l "$url" --arg u "$u"
    if [[ $u ]]; then cred_set "$url" "$u" "$p"; toast ok "$n added · password in: $REPLY"; else toast ok "$n added"; fi
    docker_trust "$url"; return
  done
}
screen_registries() {
  eval "$list_vars"
  local NOMARK=1 a i; local -a R_NAME R_URL R_USER
  while :; do
    reg_load; ID=("${R_URL[@]}") SRCH=(); for i in "${!R_NAME[@]}"; do SRCH+=("${R_NAME[i]} ${R_URL[i]}"); done; list_id; list_sync "$REPLY"
    pl $((${#ID[@]} - 1)) remote remote; top REGISTRIES "$REPLY "
    hints '↑↓|move' 'enter|browse' 'a|add' 'c|account' 't|certificate' 'd|remove' '/|filter' 'q|back'
    fit NAME 24; a=$REPLY; fit ADDRESS $((COLS - 59)); put "   $RED2$a $REPLY ACCOUNT"
    body_rows; list_draw "$REPLY" reg_row; bottom; read_key 1; list_key && continue
    a=$KEY; [[ $a == q || $a == ESC || $a == LEFT ]] && return
    [[ $a == a ]] && { reg_add; continue; }
    list_cur || continue; i=$REPLY
    case $a in
      ENTER|RIGHT) ((i)) && screen_catalog "$i" || screen_hub "${R_USER[0]:+mios}" ;;
      c) reg_account "$i" ;; t) reg_cert "${R_URL[i]}" ;;
      d|DEL) if ((i == 0)); then toast info 'Docker Hub is built in; press c to remove the account'; continue; fi
        confirm 'REMOVE REGISTRY' "${R_NAME[i]} · ${R_URL[i]}" '' 'It is removed from this list along with its saved password.' 'Nothing changes on the server.' || continue
        cred_del "${R_URL[i]}" "${R_USER[i]}"; conf_edit 'del(.registries[$i])' --argjson i $((i - 1)); pin_prune "${R_URL[i]}"; toast ok "${R_NAME[i]} removed" ;;
    esac
  done
}
cat_row() { fit "${ID[$1]}" "$2"; }
screen_catalog() { # índice
  eval "$list_vars"
  local ri=$1 NOMARK=1 u p base a r EMPTY='the registry does not show its catalog · press g to open a repository by name'
  local -a R_NAME R_URL R_USER; reg_load; base=${R_URL[ri]} u=${R_USER[ri]}; cred_get "$base" "$u"; p=$REPLY; [[ $p ]] || u=''
  a=r
  while :; do
    top "${R_NAME[ri]}" "$([[ $u ]] && echo "◉ $u" || echo '○ anonymous') · $(pl ${#ID[@]} repository repositories; echo "$REPLY") "
    hints '↑↓|move' 'enter|versions' 'g|go to a repository' '/|filter' 'r|reload' 'q|back'
    put "   ${RED2}REPOSITORY"; body_rows; list_draw "$REPLY" cat_row; bottom
    if [[ ! $a ]]; then read_key 1; list_key && continue; a=$KEY; fi
    case $a in
      r) ID=() SRCH=()
        if SPIN_CANCEL=1 spin "Browsing ${R_NAME[ri]}…" reg_catalog "$base" "$u" "$p"; then
          while read -r r; do [[ $r =~ ^[a-z0-9][a-z0-9._/-]*$ ]] && { ID+=("$r"); SRCH+=("$r"); }; done <"$TMP/out"
          ((${#ID[@]})) || toast info 'Empty catalog'
        else [[ $? == 130 ]] || { err_text; toast err "Catalog not available: $REPLY"; }; fi; list_sync ;;
      g) ask 'GO TO A REPOSITORY' repository "${u:+$u/}" 'team/application, without the server or the version' && { r=${REPLY,,}; [[ $r =~ ^[a-z0-9][a-z0-9._/-]*$ ]] && screen_tags "$ri" "$r" || toast err 'Invalid name'; } ;;
      ENTER|RIGHT) list_cur && screen_tags "$ri" "${ID[REPLY]}" ;;
      q|ESC|LEFT) return ;;
    esac
    a=''
  done
}

# ── credenciales ────────────────────────────────────────────────────────────
locked() { # índice en PROXIMAS
  local k n d; IFS='|' read -r k n d <<<"${PROXIMAS[$1]}"
  toast info "$n is locked · next feature: $d"
}
# Cada fila de credenciales: CT tipo (reg|gitea|lock), CI índice, CN nombre, CU usuario, CK llave
cred_row() {
  local i=$1 w=$2 o
  if [[ ${CT[i]} == lock ]]; then RC=$RED3; fit "░ ${CN[i]}" 24; o=$REPLY; fit 'LOCKED · next feature' $((w - 25)); REPLY="$o $REPLY"; return; fi
  if [[ ! ${CU[i]} ]]; then RC=$DIM; o='○'; else o='◉'; fi
  fit "$o ${CN[i]}" 24; o=$REPLY; fit "${CU[i]:-no account}" $((w - 67)); o+=" $REPLY"
  fit "$([[ ${CT[i]} == gitea ]] && echo "${G_KND[CI[i]]}" || echo docker)" 7; o+=" $REPLY"
  fit "${WHERE[i]}" 13; o+=" $REPLY"; fit "${CHK[${CK[i]}]:-$([[ ${CU[i]} ]] && echo 'not tested')}" 19; REPLY="$o $REPLY"
  [[ ${WHERE[i]} == missing || ${CHK[${CK[i]}]-} == ✗* ]] && RC=$YEL
}
cred_load() {
  local i keep; list_id; keep=$REPLY; reg_load; gt_load; ID=() SRCH=() CT=() CI=() CN=() CU=() CK=() WHERE=() N_CU=0
  for i in "${!R_URL[@]}"; do CT+=(reg); CI+=("$i"); CN+=("${R_NAME[i]}"); CU+=("${R_USER[i]}"); CK+=("${R_URL[i]}"); done
  for i in "${!G_URL[@]}"; do CT+=(gitea); CI+=("$i"); CN+=("${G_NAME[i]}"); CU+=("${G_USR[i]}"); CK+=("gitea+${G_URL[i]}"); done
  for i in "${!CK[@]}"; do cred_where "${CK[i]}" "${CU[i]}"; WHERE+=("$REPLY"); [[ ${CU[i]} ]] && ((++N_CU)); done
  for i in "${!PROXIMAS[@]}"; do CT+=(lock); CI+=("$i"); REPLY=${PROXIMAS[i]#*|}; CN+=("${REPLY%%|*}"); CU+=(''); CK+=("proxima$i"); WHERE+=(''); done
  ID=("${CK[@]}") SRCH=("${CN[@]}"); list_sync "$keep"
}
screen_creds() {
  eval "$list_vars"
  local NOMARK=1 a i n N_CU=0 ok=0; local -a R_NAME R_URL R_USER G_NAME G_URL G_USR G_KND WHERE CT CI CN CU CK
  cred_load
  while :; do
    pl $N_CU account accounts; top CREDENTIALS "$REPLY · $( keyring && echo 'keyring available' || echo 'no keyring') "
    hints '↑↓|move' 'enter|set up' 't|test' 'd|forget key' 'a|add' 'x|remove from list' '/|filter' 'q|back'
    fit SERVICE 22; a=$REPLY; fit ACCOUNT $((COLS - 72)); put "     $RED2$a $REPLY TYPE    KEY IN        STATUS"
    body_rows; list_draw "$REPLY" cred_row; bottom; read_key 1; list_key && continue
    a=$KEY; [[ $a == q || $a == ESC || $a == LEFT ]] && return
    if [[ $a == a ]]; then
      popup 'ADD' 'r|Docker registry' 'g|GitHub' 't|Gitea server' || continue
      case $REPLY in r) reg_add ;; g) gh_add ;; *) gt_add gitea ;; esac; cred_load; continue; fi
    list_cur || continue; i=$REPLY n=${CI[i]}
    if [[ ${CT[i]} == lock ]]; then [[ $a == @(ENTER|RIGHT|t|d|c|x) ]] && locked "$n"; continue; fi
    case $a in
      ENTER|RIGHT|c) if [[ ${CT[i]} == reg ]]; then reg_account "$n"; else gt_account "$n"; fi; cred_load ;;
      t) [[ ${CU[i]} ]] || { toast info "${CN[i]} has no account: add it with enter"; continue; }
        cred_get "${CK[i]}" "${CU[i]}" || { toast err 'Cannot find the saved key: add it again with enter'; continue; }
        if [[ ${CT[i]} == reg ]]; then reg_check "${CK[i]}" "${CU[i]}" "$REPLY"; else gt_check "${G_URL[n]}" "${CU[i]}" "$REPLY" "${G_KND[n]}"; fi; ok=$?
        if ((ok == 0)); then toast ok "${CN[i]}: the account works"; elif ((ok != 130)); then err_text; toast err "${CN[i]}: $REPLY"; fi ;;
      d|DEL) [[ ${CU[i]} ]] || { toast info 'Nothing is saved here'; continue; }
        confirm 'FORGET CREDENTIAL' "${CN[i]} · ${CU[i]}" '' 'Deletes the key from this computer.' 'The token stays active on the server: if you no' 'longer use it, revoke it on their website too.' || continue
        cred_forget; cred_load; toast ok 'Credential forgotten' ;;
      x) [[ ${CT[i]} == reg && $n == 0 ]] && { toast info 'Docker Hub is built in; press d to forget the key'; continue; }
        confirm 'REMOVE FROM LIST' "${CN[i]}" '' 'It also deletes its key from this computer.' 'Nothing changes on the server.' || continue
        cred_forget
        if [[ ${CT[i]} == reg ]]; then conf_edit 'del(.registries[$i])' --argjson i $((n - 1)); pin_prune "${CK[i]}"; else conf_edit 'del(.gitea[$i])' --argjson i "$n"; pin_prune "${G_URL[n]}"; fi
        cred_load; toast ok 'Removed' ;;
    esac
  done
}
cred_forget() { # la fila i de screen_creds
  cred_del "${CK[i]}" "${CU[i]}"; unset "CHK[${CK[i]}]"
  if [[ ${CT[i]} == reg ]]; then reg_set_user "$n" ''; else conf_edit '.gitea[$i].user = ""' --argjson i "$n"; fi
}
