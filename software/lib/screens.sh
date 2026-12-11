# shellcheck shell=bash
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
    put ''; n=$(((f + 1) * (LG_W - 24) / 9)); put "${SPACES:0:pad}${DIM}conectando a la red  $CYA${HEAVY:0:n}$RED3${RULE:0:LG_W-24-n}"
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
      rm -f "$TMP/home"; DOCKER_V=$ver; IDLE="docker $ver · contexto ${ctx:-?}"
      [[ $ver == - ]] && { on=0 pa=0 off=0 img=0; IDLE='DOCKER SIN SEÑAL · probá: sudo systemctl start docker'; command -v docker >/dev/null || IDLE='sin Docker en esta máquina'; }
    fi
    ((fresh)) && { reg_load; fresh=0 nm=0 nc=0; gt_load; for l in "${R_USER[@]}" "${G_USR[@]}"; do [[ $l ]] && ((++nc)); done
      for k in gitea github; do
        n=0 a=''; for i in "${!G_KND[@]}"; do [[ ${G_KND[i]} == "$k" ]] && { ((++n)); a=${G_NAME[i]}; [[ $k == github ]] && a=${G_USR[i]:-sin cuenta}; }; done
        case $n in 0) a='sin configurar' ;; 1) ;; *) a="$n servidores" ;; esac; [[ $k == gitea ]] && gtl=$a || ghl=$a
      done; }
    if ((!nm)); then   # el menú se rearma solo si cambió algún dato, no en cada cuadro
    M=("c|CONTENEDORES|$on activos de $((on + pa + off))" "i|IMÁGENES|$img locales" 'h|DOCKER HUB|buscar y descargar' "m|MIS REPOS|${R_USER[0]:-sin cuenta}"
       "r|REGISTRYS|$(pl $((${#R_NAME[@]} - 1)) remoto remotos; echo "$REPLY")"
       "t|GITEA|${gtl:0:18}" "g|GITHUB|${ghl:0:18}" "3|K3S|$(k_bin && echo 'solo lectura' || echo 'no instalado')" "n|NGINX|$(ng_bin && echo 'dominios y proxys' || echo 'no instalado')" "a|CREDENCIALES|$(pl $nc guardada guardadas; echo "$REPLY")" 's|SISTEMA|disco y motor' "b|ACERCA DE|versión $VERSION")
    for l in "${PROXIMAS[@]}"; do IFS='|' read -r k a b <<<"$l"; M+=("$k|$a|próximamente"); done
    M+=('q|DESCONECTAR|'); nm=${#M[@]}
    [[ ! $ver ]] && M[0]='c|CONTENEDORES|···' M[1]='i|IMÁGENES|···'
    fi
    tui_size; L=(); hints '↑↓|mover' 'enter|entrar' 'letra|atajo directo' 'l|English' 'v|certificados' 'q|salir'
    g=0; ((FX && RANDOM % 28 == 0)) && g=1; logo $g
    ((FX)) && t=$((${EPOCHREALTIME//[!0-9]/} / 200000))   # el cuadro sale del reloj: las teclas no lo apuran
    pad=$(((COLS - LG_W) / 2)); ((pad < 0)) && pad=0
    # airy: un renglón libre entre opciones. El titán va al costado o debajo, según entre.
    airy=$((ROWS >= 34)) side=0 below=0 tam=''
    if ((COLS >= 106 && ROWS >= 40)); then side=1 tam=grande; elif ((COLS >= 92 && ROWS >= 26)); then side=1 tam=chico
    elif ((COLS >= 46 && ROWS >= 38)); then below=1 tam=chico; ((ROWS < 48)) && airy=0; fi
    WH=() dim=''; [[ $ver == - ]] && dim=01; [[ ${R_USER[0]} ]] || dim+=2; ((${#R_NAME[@]} > 1)) || dim+=3; [[ $gtl == 'sin configurar' ]] && dim+=4; [[ $ghl == 'sin configurar' ]] && dim+=5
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
        elif [[ $b == *próximamente ]]; then l=" $RED3$k ░ $a $b    "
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
      3) screen_k8s ;; n) screen_nginx ;; v) screen_certs ;; t) screen_forge gitea ;; g) screen_forge github ;; a) screen_creds ;; l) conf_edit '.lang = $l' --arg l "$([[ $IDIOMA == es ]] && echo en || echo es)"; OTRO_IDIOMA=1; return ;; s) pager 'SISTEMA · medir el disco puede tardar' 0 sys_info ;; b) PMODE=text pager 'ACERCA DE' 0 acerca ;; q) return ;;
      ?) for i in "${!PROXIMAS[@]}"; do [[ ${PROXIMAS[i]%%|*} == "$KEY" ]] && locked "$i"; done ;;
    esac
    [[ $KEY == TICK || $KEY == NONE ]] || last=-99 fresh=1
  done
}
sys_info() {
  echo '## Espacio en disco'; echo; docker system df; echo
  echo '## Motor'; echo
  docker info --format 'versión       {{.ServerVersion}}
sistema       {{.OperatingSystem}} ({{.Architecture}})
kernel        {{.KernelVersion}}
datos en      {{.DockerRootDir}}
almacenamiento {{.Driver}}
cpu / memoria {{.NCPU}} núcleos / {{.MemTotal}} bytes
contenedores  {{.Containers}} ({{.ContainersRunning}} activos)'
}

# ── contenedores ────────────────────────────────────────────────────────────
screen_containers() {
  eval "$list_vars"
  local ONLY_ON=0 N_ON=0 N_ALL=0 STATS_PID=0 last=-99 EMPTY='no hay contenedores · lanzá uno desde IMÁGENES con x'
  local -a NAME=() STATE=() STATUS=() IMAGE=() PORTS=(); local -A CPU=() MEM=() MEMP=() NET=() PIDS=() HIST=()
  local det a w nw sw
  while :; do
    if ((SECONDS - last >= 2)); then ct_load; ct_stats; last=$SECONDS; fi
    top CONTENEDORES "◉ $N_ON activos  ○ $((N_ALL - N_ON)) apagados "
    hints '↑↓|mover' 'enter|acciones' 's|encender/apagar' 'r|reiniciar' 'l|logs' 'e|shell' 'c|configuración' 'h|historial' 'H|historiales' 'i|inspeccionar' 'd|borrar' \
      'espacio|marcar' 'a|'"$( ((ONLY_ON)) && echo 'ver todos' || echo 'solo activos')" '/|filtrar' 'q|volver'
    w=$((COLS - 5)) sw=23; ((w < 70)) && sw=13; nw=$((w - sw - 23)); ((w >= 100)) && nw=$(((w - 48) / 2))
    fit NOMBRE "$nw"; a="    $REPLY "; ((w >= 100)) && { fit IMAGEN $((w - nw - 48)); a+="$REPLY "; }
    fit ESTADO $sw; a+="$REPLY "; fitr CPU 8; a+=$REPLY; fitr MEM 11; put " $RED2$a$REPLY"
    det=$((ROWS >= 22 ? 4 : 0)); body_rows; list_draw $((REPLY - det)) ct_row; ((det)) && ct_detail
    bottom; read_key 1; list_key && continue
    a=$KEY
    if [[ $a == ENTER ]] && list_cur; then
      popup "${NAME[REPLY]}" "s|$([[ ${STATE[REPLY]} == running ]] && echo Apagar || echo Encender)" 'r|Reiniciar' 'p|Pausar / reanudar' 'c|Configuración: puertos, variables, volúmenes, red…' 'h|Historial de despliegues: atrás y adelante' 'l|Ver logs en vivo' \
        'e|Abrir una shell adentro' 'i|Inspeccionar' 't|Procesos' 'n|Cambiar nombre' 'd|Borrar' && a=$REPLY || continue
    fi
    list_cur || [[ $a == [qaH] || $a == ESC || $a == LEFT ]] || continue
    case $a in
      s) ct_toggle ;; r) ct_one restart 'Reiniciando' 'reiniciado' ;;
      p) [[ ${STATE[REPLY]} == paused ]] && ct_one unpause 'Reanudando' 'reanudado' || ct_one pause 'Pausando' 'en pausa' ;;
      l) pager "LOGS ▸ ${NAME[REPLY]}" 1 docker logs --tail 1000 "${ID[REPLY]}" ;;
      i) pager "INSPECCIÓN ▸ ${NAME[REPLY]}" 0 ct_inspect "${ID[REPLY]}" ;;
      t) pager "PROCESOS ▸ ${NAME[REPLY]}" 1 docker top "${ID[REPLY]}" ;;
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
  local SORT=fecha N_DANG=0 a img EMPTY='no hay imágenes · descargá una con p o desde DOCKER HUB'
  local -a IID=() SIZE=() AGE=() USED=()
  top IMÁGENES ''; hints 'q|volver'; put ''; bottom; img_load
  while :; do
    top IMÁGENES "${#ID[@]} etiquetas · $N_DANG sin nombre · orden: $SORT "
    hints '↑↓|mover' 'enter|acciones' 'x|ejecutar' 'p|descargar' 'u|subir' 't|etiquetar' 'i|inspeccionar' 'd|borrar' 'espacio|marcar' 'o|ordenar' 'z|limpiar sin nombre' '/|filtrar' 'r|recargar' 'q|volver'
    fit IMAGEN $((COLS - 51)); a="$REPLY          "; fit ID 13; a+=$REPLY; fitr TAMAÑO 9; put "   $RED2$a$REPLY  CREADA"
    body_rows; list_draw "$REPLY" img_row
    bottom; read_key 1; list_key && continue
    a=$KEY; list_cur && img=${ID[REPLY]}
    if [[ $a == ENTER ]] && list_cur; then
      popup "${img:0:50}" 'x|Ejecutar un contenedor' 'm|Contenedor nuevo con configuración completa' 'u|Subir a un registry' 't|Agregar etiqueta' 'i|Inspeccionar' 'y|Historial de capas' 'd|Borrar' && a=$REPLY || continue
    fi
    list_cur || [[ $a == [qpr] || $a == ESC || $a == LEFT ]] || continue
    case $a in
      x) img_run "$img" ;; m) img_deploy "$img" ;;
      p) ask 'DESCARGAR' imagen '' 'nginx:alpine · ghcr.io/usuario/app:1.0 · mi.registry:5000/app' && img_pull "$REPLY" && img_load ;;
      u) img_push; img_load ;;
      t) img_tag ;; d|DEL) img_rm ;; z) img_prune ;; r) img_load && toast ok 'Actualizado' ;;
      i) pager "INSPECCIÓN ▸ $img" 0 ct_inspect "$img" ;;
      y) pager "CAPAS ▸ $img" 0 docker history --format '{{.Size}}	{{.CreatedSince}}	{{.CreatedBy}}' --no-trunc "$img" ;;
      o) case $SORT in fecha) SORT=tamaño ;; tamaño) SORT=nombre ;; *) SORT=fecha ;; esac; CUR=0 TOP=0 ID=(); img_load ;;
      q|ESC|LEFT) return ;;
    esac
  done
}

# ── Docker Hub ──────────────────────────────────────────────────────────────
hub_row() {
  local i=$1 w=$2 nw=$(($2 < 100 ? 30 : 40)) o
  fit "${ID[i]}" "$nw"; o=$REPLY; fit "${KIND[i]}" 8; o+=" $REPLY"
  kilo "${STARS[i]}"; fitr "♥ $REPLY" 9; o+=$REPLY; kilo "${PULLS[i]}"; fitr "↓ $REPLY" 10; o+="$REPLY  "
  [[ ${KIND[i]} == privado ]] && RC=$MAG
  fit "${DESC[i]}" $((w - nw - 30)); REPLY=$o$REPLY
}
hub_load() { # función args...
  local n s p k d
  SPIN_CANCEL=1 spin 'Rastreando Docker Hub…' "$@"; case $? in 0) ;; 130) return 1 ;; *) err_text; toast err "$REPLY"; return 1 ;; esac
  ID=() SRCH=() STARS=() PULLS=() KIND=() DESC=() CUR=0 TOP=0 FILTER=''
  while IFS=$US read -r n s p k d; do ID+=("$n"); STARS+=("$s"); PULLS+=("$p"); KIND+=("$k"); DESC+=("$d"); SRCH+=("$n $d"); done <"$TMP/out"
  list_sync
}
# corre en spin: mine_list solo_privados dueño [usuario clave]. Con usuario baja la
# lista de nuevo; sin él filtra la que ya tiene. Privados primero, después por nombre.
mine_list() {
  if [[ ${3:-} ]]; then hub_all "$3" "$4" >"$TMP/mine.new" || return 1; mv "$TMP/mine.new" "$TMP/mine"; fi
  awk -F"$US" -v OFS="$US" -v solo="$1" -v own="$2" '{ p = ($4 == "privado"); if (!p) $4 = "público"; split($1, d, "/")
    if ((p || !solo) && (own == "" || d[1] == own)) print (p ? 0 : 1), $0 }' "$TMP/mine" |
    LC_ALL=C sort -t"$US" -k1,1n -k2,2 | cut -d"$US" -f2-
}
screen_hub() { # [mios]: abre directo en los repos de la cuenta
  eval "$list_vars"
  local MINE=0 SOLO=0 OWN='' i NOMARK=1 Q='' WHAT='' a hu hp EMPTY='tocá b para buscar en Docker Hub'
  local -a STARS=() PULLS=() KIND=() DESC=() R_NAME R_URL R_USER O n=()
  reg_load; hu=${R_USER[0]}; cred_get "$HUB_URL" "$hu"; hp=$REPLY; [[ $hp ]] || hu=''
  a=b; [[ ${1:-} == mios ]] && a=m
  while :; do
    top "DOCKER HUB${WHAT:+ ▸ $WHAT}" "$([[ $hu ]] && echo "◉ $hu" || echo '○ anónimo') "
    hints '↑↓|mover' 'enter|versiones' 'b|buscar' 'm|mis repos' 'v|solo privados / todos' 'o|cambiar dueño' 'c|cuenta' '/|filtrar' 'q|volver'
    fit IMAGEN $((COLS - 5 < 100 ? 30 : 40)); put "   $RED2$REPLY TIPO       FAVS  DESCARGAS DESCRIPCIÓN"
    body_rows; list_draw "$REPLY" hub_row; bottom
    if [[ ! $a ]]; then read_key 1; list_key && continue; a=$KEY; fi
    case $a in
      b) if ask 'BUSCAR EN DOCKER HUB' 'imagen' "$Q" 'nginx · postgres · usuario/app'; then Q=$REPLY; MINE=0; hub_load hub_search "$hu" "$hp" "$Q" && WHAT="«$Q»" EMPTY='sin resultados · b para buscar otra cosa'; fi ;;
      m|v|o)
        if [[ ! $hu ]]; then EMPTY='para ver tus repos, también los privados, cargá tu cuenta con c'; toast info 'Todavía no hay una cuenta de Docker Hub cargada'
        else
          if ((!MINE)) || [[ $a == m ]]; then SOLO=0 OWN=''; n=("$hu" "$hp"); else n=(); fi
          case $a in
            v) SOLO=$((!SOLO)) ;;
            o) ((${#n[@]})) || { mapfile -t O < <(cut -d/ -f1 "$TMP/mine" | awk '!v[$0]++')   # todos > cada dueño > todos
                 for i in "${!O[@]}"; do [[ ${O[i]} == "$OWN" ]] && break; done
                 [[ $OWN ]] && OWN=${O[i + 1]-} || OWN=${O[0]-}; } ;;
          esac
          if hub_load mine_list "$SOLO" "$OWN" "${n[@]}"; then
            MINE=1 EMPTY='no hay repos para mostrar'; i=$(grep -c "${US}privado${US}" "$TMP/out")
            WHAT="MIS REPOS${OWN:+ ▸ $OWN} · ${#ID[@]}"; ((SOLO)) && WHAT+=' (solo privados)' || WHAT+=" ($i privados)"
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
  local ri=$1 repo=$2 HUB=0 NOMARK=1 u p base pre t s d ar a rr EMPTY='sin versiones publicadas'
  local -a TSIZE=() TDATE=() TARCH=() R_NAME R_URL R_USER; reg_load
  u=${R_USER[ri]} base=${R_URL[ri]}; cred_get "$base" "$u"; p=$REPLY; [[ $p ]] || u=''
  top "VERSIONES ▸ $repo" ''; hints 'esc|cancelar'; bottom
  if ((ri == 0)); then HUB=1 pre='' base=$HUB_REG rr=$repo; [[ $rr == */* ]] || rr="library/$rr"; SPIN_CANCEL=1 spin "Leyendo versiones de $repo…" hub_tags "$u" "$p" "$repo"
  else host_of "$base"; pre="$REPLY/" rr=$repo; SPIN_CANCEL=1 spin "Leyendo versiones de $repo…" reg_tags "$base" "$u" "$p" "$repo"; fi
  case $? in 0) ;; 130) return ;; *) err_text; toast err "$REPLY"; return 1 ;; esac
  while IFS=$US read -r t s d ar; do [[ $t =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]] || continue; ID+=("$t"); SRCH+=("$t $ar"); TSIZE+=("$s"); TDATE+=("$d"); TARCH+=("$ar"); done <"$TMP/out"
  list_sync
  while :; do
    top "VERSIONES ▸ $pre$repo" "$( ((HUB && ${#ID[@]} >= 300)) && echo 'las 300 más nuevas' || { pl ${#ID[@]} versión versiones; echo "$REPLY"; }) "
    hints '↑↓|mover' 'enter|acciones' 'p|descargar' 'x|descargar y ejecutar' 'i|ficha' 'v|escribir versión' '/|filtrar' 'q|volver'
    if ((HUB)); then fit VERSIÓN 34; put "   $RED2$REPLY     TAMAÑO   FECHA       PLATAFORMAS"; else put "   ${RED2}VERSIÓN"; fi
    body_rows; list_draw "$REPLY" tag_row; bottom; read_key 1; list_key && continue
    a=$KEY
    if [[ $a == ENTER ]] && list_cur; then popup "$repo:${ID[REPLY]}" 'p|Descargar' 'x|Descargar y ejecutar' 'i|Ver ficha del manifiesto' && a=$REPLY || continue; fi
    [[ $a == [q] || $a == ESC || $a == LEFT ]] && return
    if [[ $a == v ]]; then ask 'DESCARGAR UNA VERSIÓN' "$repo:" '' 'la etiqueta exacta · 1.27-alpine' && img_pull "$pre$repo:$REPLY"; continue; fi
    list_cur || continue; t=${ID[REPLY]}
    case $a in
      p) img_pull "$pre$repo:$t" ;;
      x) img_pull "$pre$repo:$t" && img_run "$pre$repo:$t" ;;
      i) pager "FICHA ▸ $repo:$t" 0 reg_manifest "$base" "$u" "$p" "$rr" "$t" ;;
    esac
  done
}

# ── registrys ───────────────────────────────────────────────────────────────
reg_row() {
  local i=$1 w=$2 o
  fit "${R_NAME[i]}" 24; o=$REPLY; fit "${R_URL[i]}" $((w - 54)); o+=" $REPLY"
  if [[ ${R_USER[i]} ]]; then fit "◉ ${R_USER[i]}" 28; else fit '○ anónimo' 28; fi
  REPLY="$o $REPLY"
}
# comprueba la cuenta contra el servidor antes de guardarla
reg_check() { # url usuario contraseña; anota el resultado en CHK
  _reg_check "$@"; local rc=$?
  ((rc == 130)) && return 130
  [[ $2 ]] && printf -v "CHK[$1]" '%s %(%H:%M)T' "$( ((rc)) && echo '✗ rechazada' || echo '✓ verificada')"
  return $rc
}
_reg_check() {
  if [[ $1 == "$HUB_URL" ]]; then [[ $2 ]] || return 0; rm -f "$TMP/hub.jwt"; SPIN_CANCEL=1 spin 'Verificando la cuenta…' hub_login "$2" "$3"
  else SPIN_CANCEL=1 spin "Conectando con $1…" reg_ping "$1" "$2" "$3"; fi
}
warn_http() { # url usuario: avisa si la contraseña viajaría sin cifrar
  [[ $2 && $1 == http://* && ! $1 =~ ^http://(localhost|127\.[0-9.]+)(:|$) ]] || return 0
  confirm 'SIN CIFRADO' "$1 no usa https:" 'la contraseña viaja a la vista en la red.' '' '¿Seguir igual?'
}
reg_account() { # índice: cuenta de un registry ya cargado
  local i=$1 u p url old; local -a R_NAME R_URL R_USER; reg_load; url=${R_URL[i]} old=${R_USER[i]}
  local -a F_LABEL=(usuario 'contraseña') F_VAL=("$old" '') F_TYPE=(text secret)
  local -a F_HINT=('tu nombre de usuario, no el email · vacío = quitar la cuenta' 'mejor un token de acceso que tu contraseña; con verificación en dos pasos es obligatorio')
  form "CUENTA ▸ ${R_NAME[i]}" GUARDAR || return 1
  u=${F_VAL[0]// /} p=${F_VAL[1]}
  if [[ ! $u ]]; then
    [[ $old ]] && cred_del "$url" "$old"
    reg_set_user "$i" ''; toast ok 'Cuenta quitada'; return
  fi
  if [[ ! $p && $u == "$old" ]]; then cred_where "$url" "$u"; [[ $REPLY != falta ]] && { toast info 'Sin cambios: queda la clave que ya estaba'; return 1; }; fi
  [[ $p ]] || { toast err 'Falta la contraseña o el token'; return 1; }
  warn_http "$url" "$u" || return 1
  if ! reg_check "$url" "$u" "$p"; then err_text; confirm 'NO ENTRÓ' "${REPLY:0:COLS-12}" '' '¿Guardar la cuenta de todos modos?' || return 1; fi
  [[ $old && $old != "$u" ]] && cred_del "$url" "$old"
  cred_set "$url" "$u" "$p"; reg_set_user "$i" "$u"; toast ok "Cuenta guardada en: $REPLY"
}
reg_set_user() {
  if (($1 == 0)); then conf_edit '.hub_user = $u' --arg u "$2"
  else conf_edit '.registries[$i].user = $u' --argjson i $(($1 - 1)) --arg u "$2"; fi
}
reg_add() {
  local n url u p; local -a R_NAME R_URL R_USER
  local -a F_LABEL=(nombre dirección usuario 'contraseña') F_VAL=('' '' '' '') F_TYPE=(text text text secret)
  local -a F_HINT=('como quieras llamarlo' 'registry.midominio.com · ghcr.io · localhost:5000' 'opcional · vacío entra como anónimo' 'opcional · contraseña o token de acceso')
  while form 'NUEVO REGISTRY' 'CONECTAR'; do
    n=${F_VAL[0]} url=${F_VAL[1]// /} u=${F_VAL[2]// /} p=${F_VAL[3]}
    url_guess "$url"; url=$REPLY
    url=${url%/}; url=${url%/v2}
    [[ $url =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || { confirm 'DIRECCIÓN INVÁLIDA' 'Va solo el servidor y, si hace falta, el puerto:' 'registry.midominio.com:5000' '' '¿Corregir?' && continue; return; }
    [[ $n ]] || { host_of "$url"; n=$REPLY; }
    reg_load; for p in "${R_URL[@]}"; do [[ $p == "$url" ]] && { toast err 'Ese registry ya está en la lista'; return; }; done; p=${F_VAL[3]}
    [[ $u && ! $p ]] && { confirm 'FALTA LA CONTRASEÑA' 'Pusiste usuario pero no contraseña.' '¿Completarla?' && continue; u=''; }
    warn_http "$url" "$u" || continue
    if ! reg_check "$url" "$u" "$p"; then err_text; confirm 'SIN CONEXIÓN' "${REPLY:0:COLS-12}" '' '¿Guardarlo de todos modos?' || continue; fi
    conf_edit '.registries += [{name: $n, url: $l, user: $u}]' --arg n "$n" --arg l "$url" --arg u "$u"
    if [[ $u ]]; then cred_set "$url" "$u" "$p"; toast ok "$n agregado · contraseña en: $REPLY"; else toast ok "$n agregado"; fi
    docker_trust "$url"; return
  done
}
screen_registries() {
  eval "$list_vars"
  local NOMARK=1 a i; local -a R_NAME R_URL R_USER
  while :; do
    reg_load; ID=("${R_URL[@]}") SRCH=(); for i in "${!R_NAME[@]}"; do SRCH+=("${R_NAME[i]} ${R_URL[i]}"); done; list_id; list_sync "$REPLY"
    pl $((${#ID[@]} - 1)) remoto remotos; top REGISTRYS "$REPLY "
    hints '↑↓|mover' 'enter|explorar' 'a|agregar' 'c|cuenta' 't|certificado' 'd|quitar' '/|filtrar' 'q|volver'
    fit NOMBRE 24; a=$REPLY; fit DIRECCIÓN $((COLS - 59)); put "   $RED2$a $REPLY CUENTA"
    body_rows; list_draw "$REPLY" reg_row; bottom; read_key 1; list_key && continue
    a=$KEY; [[ $a == q || $a == ESC || $a == LEFT ]] && return
    [[ $a == a ]] && { reg_add; continue; }
    list_cur || continue; i=$REPLY
    case $a in
      ENTER|RIGHT) ((i)) && screen_catalog "$i" || screen_hub "${R_USER[0]:+mios}" ;;
      c) reg_account "$i" ;; t) reg_cert "${R_URL[i]}" ;;
      d|DEL) if ((i == 0)); then toast info 'Docker Hub viene fijo; con c podés quitar la cuenta'; continue; fi
        confirm 'QUITAR REGISTRY' "${R_NAME[i]} · ${R_URL[i]}" '' 'Se quita de esta lista junto con su contraseña guardada.' 'En el servidor no cambia nada.' || continue
        cred_del "${R_URL[i]}" "${R_USER[i]}"; conf_edit 'del(.registries[$i])' --argjson i $((i - 1)); pin_prune "${R_URL[i]}"; toast ok "${R_NAME[i]} quitado" ;;
    esac
  done
}
cat_row() { fit "${ID[$1]}" "$2"; }
screen_catalog() { # índice
  eval "$list_vars"
  local ri=$1 NOMARK=1 u p base a r EMPTY='el registry no muestra su catálogo · con g abrís un repositorio por nombre'
  local -a R_NAME R_URL R_USER; reg_load; base=${R_URL[ri]} u=${R_USER[ri]}; cred_get "$base" "$u"; p=$REPLY; [[ $p ]] || u=''
  a=r
  while :; do
    top "${R_NAME[ri]}" "$([[ $u ]] && echo "◉ $u" || echo '○ anónimo') · $(pl ${#ID[@]} repositorio repositorios; echo "$REPLY") "
    hints '↑↓|mover' 'enter|versiones' 'g|ir a un repositorio' '/|filtrar' 'r|recargar' 'q|volver'
    put "   ${RED2}REPOSITORIO"; body_rows; list_draw "$REPLY" cat_row; bottom
    if [[ ! $a ]]; then read_key 1; list_key && continue; a=$KEY; fi
    case $a in
      r) ID=() SRCH=()
        if SPIN_CANCEL=1 spin "Explorando ${R_NAME[ri]}…" reg_catalog "$base" "$u" "$p"; then
          while read -r r; do [[ $r =~ ^[a-z0-9][a-z0-9._/-]*$ ]] && { ID+=("$r"); SRCH+=("$r"); }; done <"$TMP/out"
          ((${#ID[@]})) || toast info 'Catálogo vacío'
        else [[ $? == 130 ]] || { err_text; toast err "Catálogo no disponible: $REPLY"; }; fi; list_sync ;;
      g) ask 'IR A UN REPOSITORIO' repositorio "${u:+$u/}" 'equipo/aplicacion, sin el servidor ni la versión' && { r=${REPLY,,}; [[ $r =~ ^[a-z0-9][a-z0-9._/-]*$ ]] && screen_tags "$ri" "$r" || toast err 'Nombre inválido'; } ;;
      ENTER|RIGHT) list_cur && screen_tags "$ri" "${ID[REPLY]}" ;;
      q|ESC|LEFT) return ;;
    esac
    a=''
  done
}

# ── credenciales ────────────────────────────────────────────────────────────
locked() { # índice en PROXIMAS
  local k n d; IFS='|' read -r k n d <<<"${PROXIMAS[$1]}"
  toast info "$n está bloqueado · próxima feature: $d"
}
# Cada fila de credenciales: CT tipo (reg|gitea|lock), CI índice, CN nombre, CU usuario, CK llave
cred_row() {
  local i=$1 w=$2 o
  if [[ ${CT[i]} == lock ]]; then RC=$RED3; fit "░ ${CN[i]}" 24; o=$REPLY; fit 'BLOQUEADO · próxima feature' $((w - 25)); REPLY="$o $REPLY"; return; fi
  if [[ ! ${CU[i]} ]]; then RC=$DIM; o='○'; else o='◉'; fi
  fit "$o ${CN[i]}" 24; o=$REPLY; fit "${CU[i]:-sin cuenta}" $((w - 67)); o+=" $REPLY"
  fit "$([[ ${CT[i]} == gitea ]] && echo "${G_KND[CI[i]]}" || echo docker)" 7; o+=" $REPLY"
  fit "${WHERE[i]}" 13; o+=" $REPLY"; fit "${CHK[${CK[i]}]:-$([[ ${CU[i]} ]] && echo 'sin probar')}" 19; REPLY="$o $REPLY"
  [[ ${WHERE[i]} == falta || ${CHK[${CK[i]}]-} == ✗* ]] && RC=$YEL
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
    pl $N_CU cuenta cuentas; top CREDENCIALES "$REPLY · $( keyring && echo 'llavero disponible' || echo 'sin llavero') "
    hints '↑↓|mover' 'enter|configurar' 't|probar' 'd|olvidar clave' 'a|agregar' 'x|quitar de la lista' '/|filtrar' 'q|volver'
    fit SERVICIO 22; a=$REPLY; fit CUENTA $((COLS - 72)); put "     $RED2$a $REPLY TIPO    CLAVE EN      ESTADO"
    body_rows; list_draw "$REPLY" cred_row; bottom; read_key 1; list_key && continue
    a=$KEY; [[ $a == q || $a == ESC || $a == LEFT ]] && return
    if [[ $a == a ]]; then
      popup 'AGREGAR' 'r|Registry de Docker' 'g|GitHub' 't|Servidor Gitea' || continue
      case $REPLY in r) reg_add ;; g) gh_add ;; *) gt_add gitea ;; esac; cred_load; continue; fi
    list_cur || continue; i=$REPLY n=${CI[i]}
    if [[ ${CT[i]} == lock ]]; then [[ $a == @(ENTER|RIGHT|t|d|c|x) ]] && locked "$n"; continue; fi
    case $a in
      ENTER|RIGHT|c) if [[ ${CT[i]} == reg ]]; then reg_account "$n"; else gt_account "$n"; fi; cred_load ;;
      t) [[ ${CU[i]} ]] || { toast info "${CN[i]} no tiene cuenta: cargala con enter"; continue; }
        cred_get "${CK[i]}" "${CU[i]}" || { toast err 'No encuentro la clave guardada: cargala de nuevo con enter'; continue; }
        if [[ ${CT[i]} == reg ]]; then reg_check "${CK[i]}" "${CU[i]}" "$REPLY"; else gt_check "${G_URL[n]}" "${CU[i]}" "$REPLY" "${G_KND[n]}"; fi; ok=$?
        if ((ok == 0)); then toast ok "${CN[i]}: la cuenta funciona"; elif ((ok != 130)); then err_text; toast err "${CN[i]}: $REPLY"; fi ;;
      d|DEL) [[ ${CU[i]} ]] || { toast info 'No hay nada guardado acá'; continue; }
        confirm 'OLVIDAR CREDENCIAL' "${CN[i]} · ${CU[i]}" '' 'Borra la clave de esta computadora.' 'El token sigue activo en el servidor: si ya no' 'lo usás, revocalo también desde su web.' || continue
        cred_forget; cred_load; toast ok 'Credencial olvidada' ;;
      x) [[ ${CT[i]} == reg && $n == 0 ]] && { toast info 'Docker Hub viene fijo; con d podés olvidar la clave'; continue; }
        confirm 'QUITAR DE LA LISTA' "${CN[i]}" '' 'También borra su clave de esta computadora.' 'En el servidor no cambia nada.' || continue
        cred_forget
        if [[ ${CT[i]} == reg ]]; then conf_edit 'del(.registries[$i])' --argjson i $((n - 1)); pin_prune "${CK[i]}"; else conf_edit 'del(.gitea[$i])' --argjson i "$n"; pin_prune "${G_URL[n]}"; fi
        cred_load; toast ok 'Quitado' ;;
    esac
  done
}
cred_forget() { # la fila i de screen_creds
  cred_del "${CK[i]}" "${CU[i]}"; unset "CHK[${CK[i]}]"
  if [[ ${CT[i]} == reg ]]; then reg_set_user "$n" ''; else conf_edit '.gitea[$i].user = ""' --argjson i "$n"; fi
}
