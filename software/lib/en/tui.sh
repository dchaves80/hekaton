# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/tui.sh: no editar a mano
# Motor de interfaz: terminal, teclado, cuadros, listas, menús, formularios, visor.
# Bash tiene alcance dinámico: cada pantalla declara sus variables con `local`
# (CUR, TOP, V, ID...) y estas funciones trabajan sobre las de quien las llama.

PKEYS=() PRE=() ROWC=''
ROWS=24 COLS=80 TUI=0 RESIZED=1 KEY='' REPLY='' TICKN=0
L=() PREV=() HINTS=()
TOAST='' TOAST_C='' TOAST_T=0
printf -v SPACES '%*s' 600 ''
printf -v RULE '%*s' 600 ''; SLASH=${RULE// /╱}; HEAVY=${RULE// /━}; RULE=${RULE// /─}

# ── terminal ────────────────────────────────────────────────────────────────
tui_on()  { stty -echo -icanon 2>/dev/null; printf '\e[?1049h\e[?25l\e[?7l\e[2J'; TUI=1 PREV=() RESIZED=1; }
tui_off() { ((TUI)) || return 0; printf '\e[0m\e[?7h\e[?25h\e[?1049l'; stty "$STTY0" 2>/dev/null; TUI=0; }

tui_size() {
  ((RESIZED)) || return 0
  RESIZED=0
  read -r ROWS COLS < <(stty size 2>/dev/null) || true
  ((ROWS > 0 && COLS > 0)) || { ROWS=24; COLS=80; }
  PREV=(); printf '\e[2J'
}

# ── teclado ─────────────────────────────────────────────────────────────────
# read_key [segundos]: deja en KEY un nombre (UP, ENTER, ESC...) o el carácter.
read_key() {
  local c rc seq=''
  IFS= read -rsn1 -t "${1:-1}" c; rc=$?
  if ((rc > 128)); then KEY=TICK; ((++TICKN)); return; fi
  if ((rc != 0)); then ((RESIZED)) && { KEY=TICK; return; }; exit 0; fi  # la terminal se cerró
  case $c in
    '') KEY=ENTER ;;
    $'\t') KEY=TAB ;;
    $'\x7f'|$'\b') KEY=BACKSPACE ;;
    $'\x15') KEY=CTRL_U ;;
    $'\e')
      IFS= read -rsn1 -t 0.04 c || { KEY=ESC; return; }
      if [[ $c != '[' && $c != O ]]; then KEY=NONE; return; fi
      while IFS= read -rsn1 -t 0.04 c; do seq+=$c; [[ $c == [A-Za-z~] ]] && break; done
      case $seq in
        A) KEY=UP ;; B) KEY=DOWN ;; C) KEY=RIGHT ;; D) KEY=LEFT ;;
        H|1~|7~) KEY=HOME ;; F|4~|8~) KEY=END ;;
        5~) KEY=PGUP ;; 6~) KEY=PGDN ;; 3~) KEY=DEL ;; Z) KEY=BACKTAB ;;
        *) KEY=NONE ;;
      esac ;;
    [[:cntrl:]]) KEY=NONE ;;
    *) KEY=$c ;;
  esac
}

# ── texto ───────────────────────────────────────────────────────────────────
# fit texto ancho: REPLY = texto recortado o rellenado a ese ancho exacto
fit() {
  local s=$1 w=$2
  ((w > 0)) || { REPLY=''; return; }
  if ((${#s} > w)); then REPLY="${s:0:w-1}…"; else REPLY="$s${SPACES:0:w-${#s}}"; fi
}
fitr() { # igual, alineado a la derecha
  local s=$1 w=$2
  if ((${#s} > w)); then REPLY="${s:0:w-1}…"; else REPLY="${SPACES:0:w-${#s}}$s"; fi
}
human() { # bytes -> "12.3 MB"
  local n=${1:-0} u=0 d=0; local -a U=(B KB MB GB TB)
  [[ $n =~ ^[0-9]+$ ]] || { REPLY='-'; return; }
  while ((n >= 1000 && u < 4)); do d=$(((n % 1000) / 100)); n=$((n / 1000)); ((++u)); done
  ((u)) && REPLY="$n.$d ${U[u]}" || REPLY="$n B"
}
pl() { REPLY="$1 $([[ $1 == 1 ]] && echo "$2" || echo "$3")"; }   # 1 versión, 2 versiones
kilo() { # 13703469204 -> "13.7B"
  local n=${1:-0} u=0 d=0; local -a U=('' K M B)
  [[ $n =~ ^[0-9]+$ ]] || { REPLY=0; return; }
  while ((n >= 1000 && u < 3)); do d=$(((n % 1000) / 100)); n=$((n / 1000)); ((++u)); done
  ((u)) && REPLY="$n.$d${U[u]}" || REPLY=$n
}
bar() { # bar porcentaje ancho
  local p=${1%%.*} w=$2 n i; REPLY=''
  [[ $p =~ ^[0-9]+$ ]] || p=0
  ((p > 100)) && p=100
  n=$(((p * w + 99) / 100))
  for ((i = 0; i < w; i++)); do ((i < n)) && REPLY+=█ || REPLY+=░; done
}
# limpia texto de afuera: sin secuencias de escape ni caracteres de control
sanitize() {
  LC_ALL=C sed -E 's/\x1b\[[0-9;?]*[ -\/]*[@-~]//g; s/\x1b\][^\x07\x1b]*(\x07|\x1b\\)?//g; s/\xc2[\x80-\x9f]//g; s/\r+$//; s/.*\r//; s/\t/    /g' |
    LC_ALL=C tr -d '\000-\010\013-\037\177'
}

# ── cuadro ──────────────────────────────────────────────────────────────────
put() { L+=("$1$X"); }
flush() { # escribe solo las líneas que cambiaron
  local i out=$'\e[?2026h'
  for ((i = 0; i < ROWS; i++)); do
    if [[ ! -v PREV[i] || "${L[i]-}" != "${PREV[i]}" ]]; then
      out+="${ESC}[$((i + 1));1H${ESC}[0m${ESC}[2K${L[i]-}"
      PREV[i]=${L[i]-}
    fi
  done
  printf '%s\e[?2026l' "$out"
}

toast() { TOAST=$2 TOAST_T=$((SECONDS + 8)); case $1 in
  ok) TOAST_C="$CYA✓ " ;; err) TOAST_C="$RED✗ " TOAST_T=$((SECONDS + 20)) ;; *) TOAST_C="$YEL» " ;; esac; }

# top TITULO DERECHA
top() {
  tui_size; L=()
  local t=$1 r=$2 left n
  left=" ▟▛ HEKATON ▸ $t"
  n=$((COLS - ${#left} - ${#r} - 1)); ((n < 1)) && { r=''; n=1; }
  put " $RED▟▛ $B${RED}HEKA${CYA}TON$X $RED2▸ $B$TXT$t$X${SPACES:0:n}$DIM$r"
  n=$((${#t} + 15)); ((n > COLS - 12)) && n=$((COLS - 12))
  put "$RED${HEAVY:0:n}╸$RED3╱╱╱╱╱╱$RED2${RULE:0:COLS-n-8}╴"
}

# hints "tecla|acción"...: arma las líneas de ayuda en HINTS
hints() {
  local h k t line=' ' w=1; HINTS=()
  for h; do
    k=${h%%|*} t=${h#*|}
    if ((w + ${#k} + ${#t} + 4 > COLS)); then HINTS+=("$line"); line=' ' w=1; fi
    line+="$RED2[$CYA$k$RED2]$DIM$t  "; w=$((w + ${#k} + ${#t} + 4))
  done
  HINTS+=("$line")
}
# filas libres entre lo ya dibujado y el pie
body_rows() { REPLY=$((ROWS - ${#L[@]} - 2 - ${#HINTS[@]})); }

bottom() {
  local n=$((ROWS - 2 - ${#HINTS[@]})) h s
  while ((${#L[@]} < n)); do L+=(''); done
  L=("${L[@]:0:n}")
  put "$RED2${RULE:0:COLS-9}$RED3╱╱╱╱╱╱$RED2╴"
  if ((${FILTERING:-0})); then put " $YEL/ $TXT${FILTER}$YEL█ $DIM enter accept · esc clear"
  elif [[ $TOAST ]] && ((SECONDS < TOAST_T)); then s=${TOAST//$'\n'/ }; put " $TOAST_C$TXT${s:0:COLS-5}"
  elif [[ ${FILTER:-} ]]; then pl ${#V[@]} match matches; put " $YEL/ $TXT$FILTER $DIM($REPLY, esc clears)"
  else h=''; ((${TLS_OFF:-0})) && h="$YEL⚠ certificates not verified · "; put " $RED3▪ $h$DIM${IDLE:-}"; fi
  for h in "${HINTS[@]}"; do put "$h"; done
  flush
}

# ── procesos con espera animada ─────────────────────────────────────────────
# spin MENSAJE comando...: corre en segundo plano. Salida en $TMP/out y $TMP/err.
# Con SPIN_CANCEL=1, ESC abandona la espera (rc 130). Lo que se teclea mientras
# tanto se descarta, para que no dispare atajos al terminar; con SPIN_KEEP=1
# queda en espera y se procesa completo después.
# Si una consulta falla por el certificado del servidor, pregunta y reintenta (ver certs.sh).
spin() {
  local rc n=0
  while :; do
    rm -f "$TMP/tls"; _spin "$@"; rc=$?
    ((rc && rc != 130 && n++ < 3)) && [[ -s $TMP/tls ]] || return $rc
    cert_ask "$(<"$TMP/tls")" || return 1
  done
}
_spin() {
  local msg=$1 pid rc i=0 k; shift
  "$@" >"$TMP/out" 2>"$TMP/err" </dev/null &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    printf '\e[?2026h\e[%d;1H\e[0m\e[2K %s%s %s%s%s\e[0m\e[?2026l' $((ROWS - ${#HINTS[@]})) \
      "$RED" "${SPIN_FRAMES[i++ % 8]}" "$TXT" "${msg:0:COLS-30}" "${SPIN_CANCEL:+$DIM  esc cancela}"
    if ((${SPIN_KEEP:-0})); then sleep 0.08; continue; fi
    k=''
    if IFS= read -rsn1 -t 0.08 k && [[ $k == $'\e' && ${SPIN_CANCEL:-} ]]; then
      while IFS= read -rsn1 -t 0.02 _; do :; done
      kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
      PREV=(); toast info 'Cancelled'; return 130
    fi
  done
  wait "$pid"; rc=$?
  PREV=()
  ((${SPIN_KEEP:-0})) || while IFS= read -rsn1 -t 0.01 _; do :; done
  return $rc
}
err_text() { REPLY=$(sanitize <"$TMP/err" | grep -v '^ *$' | tail -n "${1:-1}"); [[ $REPLY ]] || REPLY='failed without details'; }

# outside TITULO comando...: sale de la interfaz y le da la terminal al comando.
# Con PAUSE=0 solo espera una tecla si el comando falló.
outside() {
  local title=$1 rc; shift
  tui_off
  printf '\n %s▟▛ %sHEKA%sTON %s▸ %s%s\n %s%s%s\n\n' "$RED" "$B$RED" "$CYA" "$RED2" "$TXT" "$title$X" "$RED2" "${HEAVY:0:56}" "$X"
  trap ':' INT
  "$@"; rc=$?
  trap 'exit 130' INT
  if ((${PAUSE:-1})) || ((rc != 0 && rc != 130)); then
    if ((rc)); then printf '\n %s✗ finished with code %d%s' "$RED" "$rc" "$X"
    else printf '\n %s✓ done%s' "$CYA" "$X"; fi
    printf ' %s· press any key to come back%s' "$DIM" "$X"
    stty -echo -icanon; IFS= read -rsn1 _
    while IFS= read -rsn1 -t 0.03 _; do :; done
    printf '\n'
  fi
  tui_on
  return $rc
}

# ── ventanas emergentes ─────────────────────────────────────────────────────
BX=0 BY=0 BW=0 BH=0
box() { # box ancho alto título
  local w=$1 h=$2 t=$3 i out
  ((w > COLS - 2)) && w=$((COLS - 2)); ((h > ROWS)) && h=$ROWS
  ((${#t} > w - 12)) && t="${t:0:w-13}…"
  BW=$w BH=$h BX=$(((COLS - w) / 2 + 1)) BY=$(((ROWS - h) / 2 + 1))
  out="${ESC}[$BY;${BX}H$BGBOX$RED┏━━┫ $B$CYA$t$X$BGBOX$RED ┣${HEAVY:0:w-${#t}-8}╲"
  for ((i = 1; i < h - 1; i++)); do
    out+="${ESC}[$((BY + i));${BX}H$BGBOX$RED┃${SPACES:0:w-2}┃"
  done
  out+="${ESC}[$((BY + h - 1));${BX}H$BGBOX$RED╲${HEAVY:0:w-2}┛$X"
  OV=$out
}
# ov fila texto_coloreado: escribe dentro de la caja
ov() { OV+="${ESC}[$((BY + $1));$((BX + 2))H$BGBOX$2$X"; }
ov_flush() { printf '\e[?2026h%s\e[?2026l' "$OV"; PREV=(); }
# si la ventana cambió de tamaño, limpia lo que quedó debajo
ov_resize() { ((RESIZED)) && { tui_size; return 0; }; return 1; }

# Al cerrar una ventana se repone el cuadro que había debajo.
over()    { local rc r; "$@"; rc=$?; r=$REPLY; PREV=(); flush; REPLY=$r; return $rc; }
popup()   { local -a PT=(); over _popup "$@"; }
popup_txt() { local -a PT=("${POPUP_TXT[@]}"); over _popup "$@"; }   # con las líneas de POPUP_TXT arriba
confirm() { over _confirm "$@"; }
form()    { over _form "$@"; }

# popup TITULO "tecla|etiqueta"...: REPLY = tecla elegida; rc 1 si se cancela
_popup() {
  local title=$1 cur=0 i n w=0 o k t top=0 vis np OV=''; shift
  local -a O=("$@"); n=${#O[@]}
  for o in "${O[@]}"; do t=${o#*|}; ((${#t} > w)) && w=${#t}; done
  w=$((w + 12)); for o in "${PT[@]}"; do ((${#o} + 6 > w)) && w=$((${#o} + 6)); done; ((w < ${#title} + 14)) && w=$((${#title} + 14)); ((w < 34)) && w=34
  while :; do
    ov_resize
    np=${#PT[@]}; ((np > ROWS - 6)) && np=$((ROWS - 6)); vis=$((n < ROWS - 4 - np ? n : ROWS - 4 - np))
    ((cur < top)) && top=$cur; ((cur >= top + vis)) && top=$((cur - vis + 1))
    box "$w" $((vis + np + 4)) "$title"; for ((i = 0; i < np; i++)); do fit "${PT[i]}" $((BW - 4)); ov $((i + 2)) "$TXT$REPLY"; done
    for ((i = 0; i < vis; i++)); do
      o=${O[top + i]} k=${o%%|*} t=${o#*|}
      fit "$t" $((BW - 9))
      if ((top + i == cur)); then ov $((i + np + 2)) "$BGSEL$CYA▌$B$k$X$BGSEL$CYA  $REPLY "
      else ov $((i + np + 2)) " $RED$k  $TXT$REPLY "; fi
    done
    ov_flush; read_key 1
    case $KEY in
      UP|BACKTAB) ((cur = (cur + n - 1) % n)) ;;
      DOWN|TAB) ((cur = (cur + 1) % n)) ;;
      HOME) cur=0 ;; END) cur=$((n - 1)) ;;
      ENTER|RIGHT) REPLY=${O[cur]%%|*}; return 0 ;;
      ESC|LEFT) return 1 ;;
      ?) for o in "${O[@]}"; do [[ ${o%%|*} == "$KEY" ]] && { REPLY=$KEY; return 0; }; done
         [[ $KEY == q ]] && return 1 ;;
    esac
  done
}

# confirm TITULO línea...: arranca siempre parado en NO
_confirm() {
  local title=$1 yes=0 w=0 i l OV=''; shift
  for l; do ((${#l} > w)) && w=${#l}; done
  w=$((w + 6)); ((w < ${#title} + 14)) && w=$((${#title} + 14)); ((w < 44)) && w=44
  while :; do
    ov_resize
    box "$w" $(($# + 6)) "$title"
    i=2; for l; do fit "$l" $((BW - 4)); ov $i "$TXT$REPLY"; ((++i)); done
    if ((yes)); then ov $((i + 1)) "    $BGSEL$B$CYA ▌ YES ▐ $X$BGBOX     $DIM  NO   "
    else ov $((i + 1)) "    $DIM  YES   $BGBOX     $BGSEL$B$CYA ▌ NO ▐ "; fi
    ov_flush; read_key 1
    case $KEY in
      LEFT|RIGHT|TAB|UP|DOWN) ((yes ^= 1)) ;;
      s|S|y|Y) return 0 ;;
      n|N|ESC|q) return 1 ;;
      ENTER) ((yes)); return ;;
    esac
  done
}

# form TITULO BOTON: usa F_LABEL F_VAL F_TYPE (text|secret|opciones a,b,c) F_HINT
_form() {
  local title=$1 btn=$2 n=${#F_LABEL[@]} cur=0 pos i v lw=0 w fw s off hint OV='' t
  local -a ch
  for ((i = 0; i < n; i++)); do ((${#F_LABEL[i]} > lw)) && lw=${#F_LABEL[i]}; done
  pos=${#F_VAL[0]}
  while :; do
    ov_resize
    w=$((COLS - 6 < 84 ? COLS - 6 : 84))
    box "$w" $((n + 7)) "$title"
    fw=$((BW - lw - 9))
    for ((i = 0; i < n; i++)); do
      v=${F_VAL[i]}; t=${F_TYPE[i]}
      [[ $t == secret ]] && { printf -v s '%*s' ${#v} ''; v=${s// /•}; }
      fit "${F_LABEL[i]}" "$lw"; s=$REPLY
      if [[ $t == *,* ]]; then
        if ((i == cur)); then fit "◀ $v ▶" "$fw"; else fit "$v" "$fw"; fi
        ((i == cur)) && ov $((i + 2)) "$CYA▌$B$s$X$BGBOX $BGSEL$YEL $REPLY" || ov $((i + 2)) " $RED$s $TXT $REPLY"
      elif ((i == cur)); then
        off=$((pos >= fw ? pos - fw + 1 : 0))
        v="${v:off} "; v=${v:0:fw}
        local p=$((pos - off)); fit "${v:p+1}" $((fw - p - 1))
        ov $((i + 2)) "$CYA▌$B$s$X$BGBOX $BGSEL$TXT ${v:0:p}$ESC[7m${v:p:1}$ESC[27m$REPLY"
      else
        ((${#v})) && { fit "$v" "$fw"; ov $((i + 2)) " $RED$s $TXT $REPLY"; } || { fit '·' "$fw"; ov $((i + 2)) " $RED$s $RED3 $REPLY"; }
      fi
    done
    ((cur < n)) && hint=${F_HINT[cur]} || hint='enter confirms · esc cancels'
    fit "$hint" $((BW - 4)); ov $((n + 3)) "$DIM$REPLY"
    if ((cur == n)); then ov $((n + 4)) "$BGSEL$B$CYA ▌ $btn ▐ "; else ov $((n + 4)) "$DIM   $btn   "; fi
    ov_flush; read_key 1
    case $KEY in
      ESC) return 1 ;;
      UP|BACKTAB) cur=$(((cur + n) % (n + 1))); ((cur < n)) && pos=${#F_VAL[cur]}; continue ;;
      DOWN|TAB) cur=$(((cur + 1) % (n + 1))); ((cur < n)) && pos=${#F_VAL[cur]}; continue ;;
      ENTER) ((cur == n || n == 1)) && return 0; ((++cur)); ((cur < n)) && pos=${#F_VAL[cur]}; continue ;;
    esac
    ((cur == n)) && continue
    v=${F_VAL[cur]}
    if [[ ${F_TYPE[cur]} == *,* ]]; then
      IFS=, read -ra ch <<<"${F_TYPE[cur]}"
      for ((i = 0; i < ${#ch[@]}; i++)); do [[ ${ch[i]} == "$v" ]] && break; done
      case $KEY in
        RIGHT|' ') F_VAL[cur]=${ch[(i + 1) % ${#ch[@]}]} ;;
        LEFT) F_VAL[cur]=${ch[(i + ${#ch[@]} - 1) % ${#ch[@]}]} ;;
      esac
      continue
    fi
    case $KEY in
      LEFT) ((pos > 0)) && ((--pos)) ;;
      RIGHT) ((pos < ${#v})) && ((++pos)) ;;
      HOME) pos=0 ;; END) pos=${#v} ;;
      CTRL_U) F_VAL[cur]='' pos=0 ;;
      BACKSPACE) ((pos > 0)) && { F_VAL[cur]="${v:0:pos-1}${v:pos}"; ((--pos)); } ;;
      DEL) F_VAL[cur]="${v:0:pos}${v:pos+1}" ;;
      ?) F_VAL[cur]="${v:0:pos}$KEY${v:pos}"; ((++pos)) ;;
    esac
  done
}

# ask TITULO ETIQUETA VALOR AYUDA: un solo campo; REPLY = lo escrito
ask() {
  local -a F_LABEL=("$2") F_VAL=("$3") F_TYPE=(text) F_HINT=("$4")
  form "$1" ACCEPT || return 1
  REPLY=${F_VAL[0]}; REPLY=${REPLY#"${REPLY%%[![:space:]]*}"}; REPLY=${REPLY%"${REPLY##*[![:space:]]}"}
  [[ $REPLY ]]
}

# ── listas ──────────────────────────────────────────────────────────────────
# Variables de la pantalla: ID[] identidad, SRCH[] texto donde filtra,
# V[] índices visibles, CUR/TOP cursor, FILTER/FILTERING, MARK[] marcados.
list_sync() { # list_sync [id a conservar]
  local i keep=${1:-} f=${FILTER,,}; V=()
  for ((i = 0; i < ${#ID[@]}; i++)); do
    [[ -z $f || ${SRCH[i],,} == *"$f"* ]] || continue
    [[ $keep && ${ID[i]} == "$keep" ]] && CUR=${#V[@]}
    V+=("$i")
  done
  ((CUR >= ${#V[@]})) && CUR=$((${#V[@]} - 1)); ((CUR < 0)) && CUR=0
  return 0
}
list_cur() { [[ ${V[CUR]-} && ${ID[${V[CUR]}]-} ]] && { REPLY=${V[CUR]}; return 0; }; REPLY=""; return 1; }
list_id() { ((${#V[@]})) && REPLY=${ID[${V[CUR]-0}]-} || REPLY=""; }

# list_draw filas función: función(índice, ancho) deja REPLY (texto plano ya
# alineado) y RC (color). El cursor y las marcas los pone esta rutina.
list_draw() {
  local h=$1 fn=$2 i r idx n=${#V[@]} bar_h bar_y sb RC m
  ((h < 1)) && h=1; LIST_H=$h
  ((CUR < TOP)) && TOP=$CUR; ((CUR >= TOP + h)) && TOP=$((CUR - h + 1))
  ((TOP > n - h)) && TOP=$((n - h)); ((TOP < 0)) && TOP=0
  if ((n == 0)); then put ''; put "   $DIM$([[ $FILTER ]] && echo "nothing matches «$FILTER» · esc clears the filter" || echo "${EMPTY:-nothing here…}")"; h=$((h - 2))
    for ((r = 0; r < h; r++)); do put ''; done; return; fi
  bar_h=$((n > h ? (h * h / n > 0 ? h * h / n : 1) : 0))
  bar_y=$((n > h ? TOP * (h - bar_h) / (n - h) : 0))
  for ((r = 0; r < h; r++)); do
    i=$((TOP + r)); sb=' '
    ((bar_h)) && { ((r >= bar_y && r < bar_y + bar_h)) && sb="$RED┃" || sb="$RED3│"; }
    if ((i >= n)); then put ''; continue; fi
    idx=${V[i]}; RC=$TXT; $fn "$idx" $((COLS - 5))
    [[ ${MARK[${ID[idx]}]-} ]] && m="$YEL◆" || m=' '
    if ((i == CUR)); then put "$BGSEL$CYA▌$m$B$CYA $REPLY$X$sb"
    else put " $m$RC $REPLY$sb"; fi
  done
}
# list_key: navegación y filtro comunes. rc 0 si la tecla ya se usó.
list_key() {
  local n=${#V[@]} k=''
  if ((FILTERING)); then
    case $KEY in
      ENTER) FILTERING=0; return 0 ;;
      ESC) FILTERING=0 FILTER=''; list_id; list_sync "$REPLY"; return 0 ;;
      BACKSPACE) FILTER=${FILTER%?}; list_sync; return 0 ;;
      ?) FILTER+=$KEY; CUR=0; list_sync; return 0 ;;
    esac
  fi
  case $KEY in
    UP|k) ((CUR > 0)) && ((--CUR)) ;;
    DOWN|j) ((CUR < n - 1)) && ((++CUR)) ;;
    PGUP) CUR=$((CUR > LIST_H ? CUR - LIST_H : 0)) ;;
    PGDN) CUR=$((CUR + LIST_H < n ? CUR + LIST_H : (n ? n - 1 : 0))) ;;
    HOME) CUR=0 ;; END) CUR=$((n ? n - 1 : 0)) ;;
    /) FILTERING=1 ;;
    ' ') ((${NOMARK:-0})) && return 1
         ((n)) && { list_id; k=$REPLY; if [[ ${MARK[$k]-} ]]; then unset "MARK[$k]"; else MARK[$k]=1; fi
           ((CUR < n - 1)) && ((++CUR)); } ;;
    ESC) if ((${#MARK[@]})); then MARK=(); elif [[ $FILTER ]]; then FILTER=''; list_id; list_sync "$REPLY"; else return 1; fi ;;
    *) return 1 ;;
  esac
  return 0
}

# ── tablas ──────────────────────────────────────────────────────────────────
# SPEC=('TÍTULO|ancho|columnas_mínimas'...): ancho es un número, un número con r
# (a la derecha) o * (lo que sobre). ROW[] guarda las filas con campos separados
# por US; el primero es la identidad y no se muestra. ROWC = función que da color.
tbl_layout() {
  local s w min n=0 used=0 i; TW=()
  for s in "${SPEC[@]}"; do
    IFS='|' read -r _ w min <<<"$s"
    if ((${min:-0} > COLS)); then TW+=(0); elif [[ $w == '*' ]]; then TW+=(-1); ((++n)); else TW+=("${w%r}"); ((used += ${w%r} + 1)); fi
  done
  ((n)) && for i in "${!TW[@]}"; do ((TW[i] < 0)) && TW[i]=$(((COLS - 4 - used) / n - 1)); ((TW[i] < 0)) && TW[i]=4; done
  return 0
}
tbl_cells() { # campos...: REPLY = fila alineada según SPEC
  local o='' i=0 x
  for x; do
    ((i < ${#TW[@]})) || break
    if ((TW[i])); then [[ ${SPEC[i]} == *'|'*r || ${SPEC[i]} == *'|'*r'|'* ]] && fitr "$x" "${TW[i]}" || fit "$x" "${TW[i]}"; o+="$REPLY "; fi
    ((++i))
  done
  REPLY=$o
}
tbl_row() { local -a f; IFS=$US read -ra f <<<"${ROW[$1]}"; [[ ${ROWC:-} ]] && $ROWC "${f[@]}"; tbl_cells "${f[@]:1}"; fit "${REPLY% }" "$2"; }
tbl_load() { # mensaje comando...: rc 0 si cargó
  local rc; SPIN_CANCEL=1 spin "$@"; rc=$?
  ((rc == 130)) && return 130
  ((rc)) && { err_text; toast err "$REPLY"; return 1; }
  tbl_fill "$TMP/out"
}
tbl_fill() { # archivo: filas nuevas, con el cursor donde estaba
  local l keep; list_id; keep=$REPLY; ID=() ROW=() SRCH=()
  while IFS= read -r l; do [[ $l ]] || continue; ID+=("${l%%"$US"*}"); ROW+=("$l"); SRCH+=("${l//$US/ }"); done <"$1"
  list_sync "$keep"
}
tbl_show() { # título derecha (usa HK para la ayuda y PRE[] para líneas de arriba)
  local -a H=(); local s l
  top "$1" "$2"; hints "${HK[@]}"
  for l in "${PRE[@]}"; do put "$l"; done
  tbl_layout; for s in "${SPEC[@]}"; do H+=("${s%%|*}"); done
  tbl_cells "${H[@]}"; put "   $RED2$REPLY"
  body_rows; list_draw "$REPLY" tbl_row; bottom
}

# wrap_lines ancho: acomoda A[] cortando en los espacios (no toca tablas ni código)
wrap_lines() {
  local l h code=0 w=$1; local -a O=()
  for l in "${A[@]}"; do
    [[ $l == '```'* ]] && ((code ^= 1))
    if ((!code)) && [[ $l != '|'* && $l != '    '* ]]; then
      while ((${#l} > w)); do
        h=${l:0:w}; [[ $h == *' '* ]] && h=${h% *}
        [[ ${h// /} ]] || h=${l:0:w}
        O+=("$h"); l=${l:${#h}}; l=${l# }
      done
    fi
    O+=("$l")
  done
  A=("${O[@]}")
}

# ── visor de texto ──────────────────────────────────────────────────────────
# pager TITULO SEGUIR(0|1) comando...: con SEGUIR recarga cada segundo.
# PMODE: log (errores y avisos en color), code (números de línea), diff, text.
# PKEYS=('tecla|acción'): al tocarla, sale con rc 10 y la tecla en REPLY.
pager() {
  local title=$1 follow=$2 can=$2 top=0 x=0 FILTER='' FILTERING=0 h i n l c t0=-9 stick=1 st reload=1 dirty=1 mode=${PMODE:-log} k w num
  shift 2
  local -a P=() V=() A=() NUM=() H
  while :; do
    if ((reload || (follow && SECONDS > t0))); then
      if ((reload)); then
        ((${#A[@]})) || { top "$title" ''; hints 'esc|cancel'; bottom; }
        SPIN_CANCEL=1 spin 'Reading…' "$@"; [[ $? == 130 ]] && return
        mapfile -t A < <(cat "$TMP/out" "$TMP/err" | sanitize)
      else mapfile -t A < <("$@" 2>&1 </dev/null | sanitize); fi
      [[ $mode == text ]] && wrap_lines $((COLS - 2))
      t0=$SECONDS reload=0 dirty=1
    fi
    if ((dirty)); then
      if [[ $FILTER ]]; then P=() NUM=(); for i in "${!A[@]}"; do [[ ${A[i],,} == *"${FILTER,,}"* ]] && { P+=("${A[i]}"); NUM+=("$i"); }; done
      else P=("${A[@]}") NUM=(); fi
      V=("${P[@]}") n=${#P[@]} dirty=0 w=${#A[@]}; w=${#w}
    fi
    ((can)) && { ((follow)) && st='◉ LIVE' || st='○ paused'; } || st=''
    pl $n line lines; top "$title" "$st  $REPLY "
    H=("${PKEYS[@]}" '↑↓|move' '←→|sideways' '/|filter'); ((can)) && H+=('f|follow'); H+=('r|reload' 'q|back')
    hints "${H[@]}"; body_rows; h=$REPLY
    ((follow && stick)) && top=$((n - h)); ((top > n - h)) && top=$((n - h)); ((top < 0)) && top=0
    for ((i = top; i < top + h && i < n; i++)); do
      l=${P[i]} c=$TXT num=''
      case $mode in
        diff) case $l in 'diff '*|'+++'*|'---'*|'index '*) c=$B$YEL ;; '@@'*) c=$MAG ;; +*) c=$CYA ;; -*) c=$RED ;; *) c=$DIM ;; esac; l=${l:x:COLS-2} ;;
        code) fitr "$((${NUM[i]:-$i} + 1))" "$w"; num="$RED3$REPLY $RED2│ "
          [[ $l == '#'* || $l == *([[:space:]])@('//'|'#'|'--'|'/*'|'*')* ]] && c=$DIM; l=${l:x:COLS-5-w} ;;
        text) case $l in '## '*) c=$B$CYA l="▞▞ ${l#\#\# }" ;; '#'*) c=$B$MAG ;; '> '*) c=$DIM ;; '· '*) c=$DIM ;; esac; l=${l:x:COLS-2} ;;
        *) if [[ $l =~ ^(\ *)(\"[^\"]+\"):(.*)$ ]]; then
            l=${l:x:COLS-2}
            ((x == 0)) && [[ $l =~ ^(\ *)(\"[^\"]+\"):(.*)$ ]] && l="${BASH_REMATCH[1]}$CYA${BASH_REMATCH[2]}$RED2:$TXT${BASH_REMATCH[3]}"
          else
            case ${l,,} in *error*|*fatal*|*panic*) c=$RED ;; *warn*) c=$YEL ;; '## '*) c=$B$CYA l="▞▞ ${l#\#\# }" ;; esac
            l=${l:x:COLS-2}
          fi ;;
      esac
      put " $num$c$l"
    done
    ((n)) || put "   $DIM(empty)"
    bottom; read_key 1
    if ((FILTERING)); then case $KEY in
      ENTER) FILTERING=0; continue ;; ESC) FILTERING=0 FILTER='' dirty=1; continue ;;
      BACKSPACE) FILTER=${FILTER%?} dirty=1; continue ;; ?) FILTER+=$KEY top=0 dirty=1; continue ;; esac; fi
    for k in "${PKEYS[@]}"; do [[ ${k%%|*} == "$KEY" ]] && { REPLY=$KEY; return 10; }; done
    case $KEY in
      UP|k) ((top > 0)) && ((--top)); stick=0 ;;
      DOWN|j) ((++top)); ((top >= n - h)) && stick=1 ;;
      PGUP) top=$((top - h)) stick=0 ;; PGDN|' ') top=$((top + h)); ((top >= n - h)) && stick=1 ;;
      HOME) top=0 stick=0 ;; END) top=$n stick=1 ;;
      LEFT) x=$((x > 10 ? x - 10 : 0)) ;; RIGHT) x=$((x + 10)) ;;
      /) FILTERING=1 ;; r) reload=1 ;;
      f) ((can)) && { ((follow ^= 1)); stick=1; } ;;
      ESC) if [[ $FILTER ]]; then FILTER='' dirty=1; else return 0; fi ;;
      q) return 0 ;;
    esac
  done
}

# ── textos largos: se escriben en el editor de la persona ───────────────────
editor() { local e; for e in "${VISUAL:-}" "${EDITOR:-}" nvim vim nano vi; do [[ $e ]] && command -v "${e%% *}" >/dev/null && { REPLY=$e; return; }; done; REPLY=''; return 1; }
# edit_file archivo título: abre el editor; rc 0 si terminó bien
edit_file() {
  editor || { toast err 'No editor found: set the EDITOR variable'; return 1; }
  # shellcheck disable=SC2086
  PAUSE=0 outside "EDIT ▸ $2" $REPLY "$1"
}
# draft_save archivo nombre: si algo falla, lo escrito no se pierde. REPLY = ruta
draft_save() {
  local d="$CONF_DIR/borradores"; mkdir -p "$d"
  printf -v REPLY '%s/%(%Y%m%d-%H%M%S)T-%s' "$d" -1 "${2//[^A-Za-z0-9._-]/_}"; cp "$1" "$REPLY"
}
