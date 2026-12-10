# shellcheck shell=bash
# Pantallas de repositorios, para Gitea y GitHub. El repositorio abierto vive en GR (dueño/nombre) y la rama en REF.

web() { # ruta: abre el navegador
  if [[ $G_KIND == github ]]; then set -- "${1/\/src\/branch\//\/blob\/}"; [[ $1 =~ ^(.*)/pulls/([0-9]+)$ ]] && set -- "${BASH_REMATCH[1]}/pull/${BASH_REMATCH[2]}"; fi
  command -v xdg-open >/dev/null || { toast info "$G_BASE/$1"; return; }
  setsid -f xdg-open "$G_BASE/$1" >/dev/null 2>&1; toast ok "Abierto en el navegador"
}
gt_color() { # identidad columnas...: el estado es la segunda o la tercera, y se compara entero
  local v; for v in "${3:-}" "${4:-}"; do
    case $v in privado|fusionado) RC=$MAG ;; archivado|cerrado|borrador) RC=$DIM ;; failure) RC=$RED ;; running|waiting) RC=$YEL ;; *) continue ;; esac; return
  done
}
gt_color_file() { [[ $1 == dir\|* ]] && RC=$CYA; }
ref_uri() { uri "$1"; REPLY=${REPLY//\//%2F}; }
# escribe un texto en el editor: REPLY = archivo; rc 1 si no se pudo abrir
gt_write() { local f="$TMP/${1:-texto}.md"; printf '%s' "${3:-}" >"$f"; edit_file "$f" "$2" || return 1; REPLY=$f; }

# ── servidores ──────────────────────────────────────────────────────────────
gt_ping() { gt_get '/repos/search?limit=1' && jq -e 'has("data")' "$BODY" >/dev/null || { [[ $HTTP == 2?? ]] && echo 'respondió, pero no parece un servidor Gitea' >&2; return 1; }; }
gt_whoami() { gt_get /user 2>/dev/null && jq -r .login "$BODY"; }
gt_check() { # url usuario token tipo
  local G_BASE=$1 G_USER=$2 G_TOK=$3 G_KIND=$4 G_API rc; gt_api_of "$1" "$4"; G_API=$REPLY
  SPIN_CANCEL=1 spin "Conectando con $1…" fx gt_ping; rc=$?
  ((rc == 130)) || printf -v "CHK[gitea+$1]" '%s %(%H:%M)T' "$( ((rc)) && echo '✗ rechazada' || echo '✓ verificada')"
  return $rc
}
gt_hint_tok() {
  if [[ $1 == github ]]; then echo 'github.com/settings/tokens · clásico, con permisos repo, workflow y write:packages'
  else echo 'en Gitea: Configuración, Aplicaciones, Generar token · permisos repository, issue, package y user'; fi
}
gt_account() { # índice: cambia usuario y token; rc 1 si no cambió nada
  local u t url old kind; local -a G_NAME G_URL G_USR G_KND; gt_load; url=${G_URL[$1]} old=${G_USR[$1]} kind=${G_KND[$1]}
  local -a F_LABEL=(usuario token) F_VAL=("$old" '') F_TYPE=(text secret) F_HINT=('tu usuario en ese servidor · vacío = quitar la cuenta' "$(gt_hint_tok "$kind")")
  form "CUENTA ▸ ${G_NAME[$1]}" GUARDAR || return 1
  u=${F_VAL[0]// /} t=${F_VAL[1]// /}
  if [[ ! $u ]]; then [[ $old ]] && cred_del "gitea+$url" "$old"; conf_edit '.gitea[$i].user = ""' --argjson i "$1"; toast ok 'Cuenta quitada'; return; fi
  [[ ! $t && $u == "$old" ]] && { toast info 'Sin cambios'; return 1; }
  [[ $t ]] || { toast err 'Falta el token'; return 1; }
  warn_http "$url" "$u" || return 1
  if ! gt_check "$url" "$u" "$t" "$kind"; then err_text; confirm 'NO ENTRÓ' "${REPLY:0:COLS-12}" '' '¿Guardar la cuenta de todos modos?' || return 1; fi
  [[ $old && $old != "$u" ]] && cred_del "gitea+$url" "$old"
  cred_set "gitea+$url" "$u" "$t"; t=$REPLY
  conf_edit '.gitea[$i].user = $u' --argjson i "$1" --arg u "$u"; toast ok "Cuenta guardada en: $t"
}
gt_add() { # gitea|github (para GitHub Enterprise)
  local kind=$1 n url; local -a F_LABEL=(nombre dirección usuario token) F_VAL=('' '' '' '') F_TYPE=(text text text secret)
  local -a F_HINT=('como quieras llamarlo' "$([[ $kind == github ]] && echo 'github.miempresa.com · empresa.ghe.com' || echo 'git.midominio.com · localhost:3000')" 'opcional · si lo dejás vacío se lo pregunto al servidor' "$(gt_hint_tok "$kind")")
  while form "NUEVO SERVIDOR ${kind^^}" 'CONECTAR'; do
    n=${F_VAL[0]} url=${F_VAL[1]// /}
    url_guess "$url"; url=$REPLY
    url=${url%/}; url=${url%/api/v[13]}
    [[ $url =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._/-]+)?$ ]] || { confirm 'DIRECCIÓN INVÁLIDA' 'Va la dirección del servidor: git.midominio.com' '' '¿Corregir?' && continue; return 1; }
    [[ $n ]] || { host_of "$url"; n=$REPLY; }
    gt_register "$n" "$url" "${F_VAL[2]// /}" "${F_VAL[3]// /}" "$kind"; case $? in 0) return 0 ;; 2) continue ;; *) return 1 ;; esac
  done
  return 1
}
# gt_register nombre url usuario token tipo: verifica y guarda. rc 2 = corregir datos
gt_register() {
  local n=$1 url=$2 u=$3 t=$4 kind=$5 x; local -a G_NAME G_URL G_USR G_KND
  gt_load; for x in "${G_URL[@]}"; do [[ $x == "$url" ]] && { toast err 'Ese servidor ya está en la lista: cambiá su cuenta en CREDENCIALES'; return 1; }; done
  warn_http "$url" "$t" || return 2
  if [[ $t && ! $u ]]; then
    local G_BASE=$url G_TOK=$t G_KIND=$kind G_API; gt_api_of "$url" "$kind"; G_API=$REPLY
    spin 'Preguntando de quién es el token…' gt_whoami && u=$(head -1 "$TMP/out")
    if [[ ! $u || $u == null ]]; then
      u=''; confirm 'FALTA EL USUARIO' 'El servidor no me dijo de quién es ese token.' '' '¿Escribir el usuario a mano?' || return 1
      [[ $kind == gitea || $url != https://github.com ]] && return 2
      ask 'USUARIO' usuario '' 'tu usuario de GitHub' || return 1; u=$REPLY
    fi
  fi
  if ! gt_check "$url" "$u" "$t" "$kind"; then err_text; confirm 'SIN CONEXIÓN' "${REPLY:0:COLS-12}" '' '¿Guardarlo de todos modos?' || return 2; fi
  [[ $t ]] || u=''
  conf_edit '.gitea = (.gitea // []) + [{name: $n, url: $l, user: $u, kind: $k}]' --arg n "$n" --arg l "$url" --arg u "$u" --arg k "$kind"
  if [[ $t ]]; then cred_set "gitea+$url" "$u" "$t"; toast ok "$n agregado · token en: $REPLY"; else toast ok "$n agregado, como anónimo"; fi
  return 0
}
screen_forge() { # gitea|github: con un solo servidor entra derecho; con varios deja elegir
  local kind=$1 i; local -a G_NAME G_URL G_USR G_KND O IX
  while :; do
    gt_load; IX=(); for i in "${!G_KND[@]}"; do [[ ${G_KND[i]} == "$kind" ]] && IX+=("$i"); done
    case ${#IX[@]} in
      0) if [[ $kind == github ]]; then gh_add; else gt_add "$kind"; fi || return; continue ;;
      1) i=${IX[0]} ;;
      *) O=(); for i in "${!IX[@]}"; do O+=("$((i + 1))|${G_NAME[IX[i]]}  ${G_USR[IX[i]]:+(${G_USR[IX[i]]})}"); done; popup "SERVIDOR ${kind^^}" "${O[@]}" || return; i=${IX[REPLY - 1]} ;;
    esac
    local G_KIND G_BASE G_API G_USER G_TOK G_LABEL; gt_use "$i"; gt_repos
    ((${#IX[@]} == 1)) && return
  done
}

# ── repositorios ────────────────────────────────────────────────────────────
gt_repos() {
  eval "$list_vars"
  local NOMARK=1 ROWC=gt_color OWN='' EMPTY='no hay repositorios para mostrar' a i q=''; local -a SPEC HK O ALL=() AID=()
  SPEC=('REPOSITORIO|*' 'TIPO|9' 'ISSUES|6r' 'PRS|4r' 'TOCADO|7r' 'LENGUAJE|11|90' 'DESCRIPCIÓN|*|110')
  [[ $G_KIND == github ]] && SPEC[3]='FAVS|6r'
  HK=('↑↓|mover' 'enter|abrir' 'c|clonar'); [[ $G_KIND == github ]] && HK+=('b|buscar en GitHub' 'm|mis repos')
  HK+=('o|cambiar dueño' 'n|nuevo repo' 'p|paquetes' 'w|ver en la web' 'r|recargar' '/|filtrar' 'q|volver')
  a=r; [[ $G_KIND == github && ! $G_TOK ]] && a=b EMPTY='sin cuenta · con b buscás entre los repos públicos'
  while :; do
    tbl_show "${G_LABEL^^}${q:+ ▸ «$q»}${OWN:+ ▸ $OWN}" "${G_USER:-anónimo} · ${#ID[@]} repos "
    if [[ ! $a ]]; then read_key 1; list_key && continue; a=$KEY; fi
    list_id; i=$REPLY
    [[ $G_KIND != github && $a == [bm] ]] && a=''
    case $a in
      b) ask 'BUSCAR EN GITHUB' buscar "$q" 'palabras sueltas · language:bash · user:alguien · stars:>100' && { q=$REPLY OWN='' CUR=0 a=r; continue; } ;;
      m) q='' OWN='' CUR=0 a=r; continue ;;
      r|o)
        if [[ $a == r ]]; then
          if [[ $q ]]; then set -- gh_d_search "$q"; else set -- fx gt_d_repos; fi
          tbl_load "Trayendo repositorios de $G_LABEL…" "$@" || { a=''; ((${#ALL[@]})) || EMPTY='no se pudo leer la lista · r reintenta'; continue; }
          ALL=("${ROW[@]}") AID=("${ID[@]}")
        else
          mapfile -t O < <(printf '%s\n' "${AID[@]%%/*}" | sort -fu)
          for i in "${!O[@]}"; do [[ ${O[i]} == "$OWN" ]] && break; done
          [[ $OWN ]] && OWN=${O[i + 1]-} || OWN=${O[0]-}
        fi
        ID=() ROW=() SRCH=(); for i in "${!AID[@]}"; do [[ ! $OWN || ${AID[i]%%/*} == "$OWN" ]] && { ID+=("${AID[i]}"); ROW+=("${ALL[i]}"); SRCH+=("${ALL[i]//$US/ }"); }; done
        list_sync ;;
      ENTER|RIGHT) [[ $i ]] && gt_repo "$i" ;;
      c) [[ $i ]] && gt_clone "$i" '' ;;
      n) gt_new_repo && { a=r; continue; } ;;
      p) gt_packages "${OWN:-${i%%/*}}" ;;
      w) [[ $i ]] && web "$i" ;;
      q|ESC|LEFT) return ;;
    esac
    a=''
  done
}
gt_new_repo() {
  local -a F_LABEL=(nombre descripción visibilidad 'con README') F_VAL=('' '' privado sí) F_TYPE=(text text 'privado,público' 'sí,no')
  local -a F_HINT=('letras, números, _ . -' 'opcional' '←→ cambia' '←→ cambia · sí lo deja listo para clonar; no lo crea vacío')
  form 'NUEVO REPOSITORIO' CREAR || return 1
  gt_json req --arg n "${F_VAL[0]// /-}" --arg d "${F_VAL[1]}" --argjson p "$([[ ${F_VAL[2]} == privado ]] && echo true || echo false)" --argjson i "$([[ ${F_VAL[3]} == sí ]] && echo true || echo false)" \
    '{name: $n, description: $d, private: $p, auto_init: $i}'
  gt_send 'Creando repositorio…' POST /user/repos "$TMP/req.json" && toast ok "Creado: $(jq -r .full_name "$TMP/resp.json")"
}

# ── un repositorio ──────────────────────────────────────────────────────────
gt_repo() { # dueño/nombre
  eval "$list_vars"
  local GR=$1 REF='' NOMARK=1 a i l lang path EMPTY='' d; local -a SPEC HK LG_N
  SPEC=('SECCIÓN|18' 'DETALLE|*')
  a=r
  while :; do
    if [[ $a == r ]]; then
      top "${GR}" ''; hints 'esc|cancelar'; bottom
      SPIN_CANCEL=1 spin "Abriendo $GR…" fx gt_d_repo "$GR"; case $? in 0) ;; 130) return ;; *) err_text; toast err "$REPLY"; return ;; esac
      mapfile -t LG_N < <(jq -r "$JQG"' [.default_branch, (.description // ""), (if .private then "privado" else "público" end) + (if .archived then " · archivado" else "" end) + (if .fork then " · fork de \(.parent.full_name // "?")" else "" end),
        "\(.stars_count) favoritos · \(.forks_count) forks · \((.size // 0) * 1000 | kb) · tocado hace \(.updated_at | ago)", .open_issues_count, .open_pr_counter, .release_counter, (.permissions.push // false), .empty, (.ssh_url // "")] | .[] | c' "$TMP/repo.json")
      [[ $REF ]] || REF=${LG_N[0]}
      # barra de lenguajes: un color por cada uno de los cinco primeros
      lang=$(jq -r 'to_entries | (map(.value) | add // 0) as $t | if $t == 0 then empty else sort_by(-.value) | .[:5][] | "\(.value * 1000 / $t | round) \(.key)" end' "$TMP/lang.json")
      i=0 l='' d=''; local -a LC=("$RED" "$CYA" "$YEL" "$MAG" "$CYA2")
      while read -r n k; do [[ $k ]] || continue; printf -v bar_ '%*s' $((n * 30 / 1000 + (n * 30 % 1000 > 0))) ''; l+="${LC[i]}${bar_// /█}"; d+=" ${LC[i]}■ $TXT$k $DIM$((n / 10)).$((n % 10))%"; ((++i)); done <<<"$lang"
      ID=(files readme tree commits branches tags releases issues pulls actions wiki)
    fi
    clone_path "$GR" && path=$REPLY || path=''
    PRE=("  $TXT${LG_N[1]:0:COLS-4}" "  $RED${LG_N[2]} $DIM· ${LG_N[3]}" "  $RED● $TXT$REF $DIM${path:+· copia local en ${path/#$HOME/\~}}")
    [[ $l ]] && PRE+=("  $l$X$d")
    PRE+=('')
    ROW=("files${US}ARCHIVOS${US}examinar la rama $REF" "readme${US}README${US}leer la presentación" "tree${US}BUSCAR ARCHIVO${US}todos los archivos en una lista, para filtrar con /" "commits${US}COMMITS${US}historial de $REF, con sus cambios"
      "branches${US}RAMAS${US}ver, cambiar, crear y borrar" "tags${US}ETIQUETAS${US}versiones marcadas" "releases${US}RELEASES${US}$([[ ${LG_N[6]} == '?' ]] && echo "versiones publicadas" || echo "publicados: ${LG_N[6]}")" "issues${US}ISSUES${US}abiertos: ${LG_N[4]}" "pulls${US}PULL REQUESTS${US}$([[ ${LG_N[5]} == '?' ]] && echo "ver la lista" || echo "abiertos: ${LG_N[5]}")"
      "actions${US}ACTIONS${US}ejecuciones" "wiki${US}WIKI${US}páginas")
    SRCH=("${ROW[@]}"); list_id; list_sync "$REPLY"
    if [[ $path ]]; then HK=('↑↓|mover' 'enter|entrar' 'g|actualizar copia (pull)' 'G|subir commits (push)' 's|estado' 'e|shell en la copia'); else HK=('↑↓|mover' 'enter|entrar' 'c|clonar'); fi
    HK+=('b|cambiar rama' 'i|nuevo issue' 'w|ver en la web' 'r|recargar' 'q|volver')
    tbl_show "$GR" "$([[ ${LG_N[7]} == true ]] && echo 'lectura y escritura' || echo 'solo lectura') "
    read_key 1; list_key && { a=''; continue; }; a=$KEY
    if [[ ${LG_N[8]} == true && $a == ENTER ]]; then list_id; [[ $REPLY == @(files|readme|tree|commits|branches|tags) ]] && { toast info 'El repositorio está vacío: todavía no tiene commits'; continue; }; fi
    case $a in
      ENTER|RIGHT) list_id; case $REPLY in
        files) gt_files ;; readme) PMODE=text pager "README ▸ $GR" 0 fx gt_v_readme "$GR" "$REF" ;; tree) gt_files tree ;;
        commits) gt_commits '' ;; branches) gt_branches ;; tags) gt_tags ;; releases) gt_releases ;;
        issues) gt_issues issues ;; pulls) gt_issues pulls ;; actions) gt_runs ;; wiki) gt_wiki ;; esac ;;
      c) gt_clone "$GR" "${LG_N[9]}" ;;
      g) [[ $path ]] && { tls_pre "$G_BASE" && outside "ACTUALIZAR ▸ $GR" gt_git -C "$path" pull --ff-only && toast ok 'Copia actualizada' || toast err 'No se pudo actualizar: mirá el estado con s'; } ;;
      G) [[ $path ]] && gt_push "$path" ;;
      s) [[ $path ]] && PMODE=text pager "ESTADO ▸ ${path/#$HOME/\~}" 0 gt_status "$path" ;;
      e) [[ $path ]] && PAUSE=0 outside "SHELL ▸ $path   (exit para volver)" env -C "$path" "${SHELL:-bash}" ;;
      b) gt_branches ;; i) gt_new_issue ;; w) web "$GR" ;;
      q|ESC|LEFT) return ;;
    esac
  done
}
gt_status() {
  echo '## Estado'; echo; git -C "$1" status -sb; echo; echo '## Últimos commits'; echo; git -C "$1" log --oneline --decorate -n 15
  echo; echo '## Sin subir'; echo; git -C "$1" log --oneline '@{u}..' 2>/dev/null || echo 'la rama no sigue a ninguna remota'
}
gt_push() { # carpeta
  local b n; b=$(git -C "$1" symbolic-ref --short HEAD 2>/dev/null) || { toast err 'La copia no está parada en una rama'; return; }
  n=$(git -C "$1" rev-list --count '@{u}..' 2>/dev/null || echo 'todos los')
  [[ $n == 0 ]] && { toast info 'No hay commits para subir'; return; }
  confirm 'SUBIR COMMITS' "$n commits de la rama $b" "  ▸ $G_LABEL · $GR" || return
  tls_pre "$G_BASE" || return
  if outside "SUBIR ▸ $GR" gt_git -C "$1" push -u origin "$b"; then toast ok 'Subido'; a=r; else toast err 'No se pudo subir'; fi
}
gt_clone() { # dueño/nombre [url ssh]
  local full=$1 ssh=$2 base dest url rem; local -a args
  base=$(jq -r '.clone_dir // ""' "$CONF"); [[ -d $base ]] || { base=$HOME; [[ -d $HOME/Work ]] && base=$HOME/Work; }
  [[ $ssh ]] || { spin "Leyendo $full…" fx gt_d_repo "$full" && ssh=$(jq -r '.ssh_url // ""' "$TMP/repo.json") || { err_text; toast err "$REPLY"; return 1; }; }
  local -a F_LABEL=(carpeta protocolo rama historial) F_VAL=("${base/#$HOME/\~}/${full##*/}" https '' completo) F_TYPE=(text 'https,ssh' text 'completo,solo lo último')
  local -a F_HINT=('dónde dejarlo' '←→ cambia · https usa tu token; ssh usa tus claves' 'opcional · vacío = la rama principal' '←→ cambia · solo lo último baja mucho menos en repos pesados')
  form "CLONAR ▸ $full" CLONAR || return 1
  dest=${F_VAL[0]}; [[ $dest == '~'* ]] && dest=$HOME${dest:1}; [[ $dest == /* ]] || dest=$HOME/$dest; dest=${dest%/}
  if [[ -e $dest ]] && [[ ! -d $dest || $(ls -A "$dest" 2>/dev/null) ]]; then
    rem=$(git -C "$dest" remote get-url origin 2>/dev/null)
    if [[ -d $dest/.git && ${rem,,} =~ [/:]"${full,,}"(\.git)?$ ]]; then
      confirm 'YA ESTÁ CLONADO' "${dest/#$HOME/\~}" '' 'Es una copia de este mismo repositorio.' '¿Usarla desde acá, sin tocar nada?' && { clone_note "$full" "$dest"; toast ok 'Copia enlazada'; }
    else toast err "La carpeta ya existe y tiene otra cosa: ${dest/#$HOME/\~}"; fi
    return 1
  fi
  if [[ ${F_VAL[1]} == ssh ]]; then url=$ssh; [[ $url =~ ^(ssh://)?[A-Za-z0-9._-]+@[A-Za-z0-9] ]] || { toast err 'El servidor no ofrece SSH'; return 1; }; else url="$G_BASE/$full.git"; fi
  args=(clone); [[ ${F_VAL[2]// /} ]] && args+=(--branch "${F_VAL[2]// /}"); [[ ${F_VAL[3]} == completo ]] || args+=(--depth 1)
  [[ ${F_VAL[1]} == ssh ]] || tls_pre "$G_BASE" || return 1
  mkdir -p "$(dirname "$dest")"
  if outside "CLONAR ▸ $full" gt_git "${args[@]}" -- "$url" "$dest"; then
    clone_note "$full" "$dest"
    if [[ ${F_VAL[1]} == https ]] && gt_git_setup "$dest"; then toast ok "Clonado en ${dest/#$HOME/\~} · git ya usa el token del llavero"; else toast ok "Clonado en ${dest/#$HOME/\~}"; fi
  else toast err 'No se pudo clonar'; return 1; fi
}

# ── archivos ────────────────────────────────────────────────────────────────
gt_files() { # [tree]: carpeta por carpeta, o todo el árbol junto
  eval "$list_vars"
  local dir='' tree=${1:-} NOMARK=1 ROWC=gt_color_file a ty sha sz p rc back='' EMPTY='carpeta vacía'; local -a SPEC HK
  if [[ $tree ]]; then SPEC=('ARCHIVO|*' 'TAMAÑO|10r'); elif [[ $G_KIND == github ]]; then SPEC=('NOMBRE|*' 'TAMAÑO|10r'); else SPEC=('NOMBRE|*' 'TAMAÑO|10r' 'TOCADO|8r'); fi
  HK=('↑↓|mover' 'enter|abrir' '←|subir' 'v|ver con colores' 'h|historial' 'e|editar' 'n|nuevo archivo' 's|descargar' 'd|borrar' 'w|web' '/|filtrar' 'q|volver')
  a=r
  while :; do
    if [[ $a == r ]]; then
      FILTER='' CUR=0 TOP=0 ID=() ROW=() SRCH=(); list_sync
      if [[ $tree ]]; then tbl_load 'Leyendo el árbol completo…' fx gt_d_tree "$GR" "$REF"; else tbl_load "Abriendo /$dir…" fx gt_d_files "$GR" "$REF" "$dir"; fi
      rc=$?; ((rc)) && return
      [[ $back ]] && for p in "${!ID[@]}"; do [[ ${ID[p]} == dir\|*"|$back" ]] && CUR=$p; done; back=''
      ((${#ID[@]})) && [[ $tree == tree ]] && { toast info 'tocá / y escribí parte del nombre'; tree=si; }
    fi
    tbl_show "${GR##*/} ▸ /$dir" "● $REF · ${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY
    list_id; IFS='|' read -r ty sha sz p <<<"$REPLY"
    case $a in
      q) return ;;
      ESC|LEFT|BACKSPACE) [[ $dir ]] || return; back=$dir; [[ $dir == */* ]] && dir=${dir%/*} || dir=''; a=r; continue ;;
      n) gt_edit "$dir" '' && a=r; continue ;;
    esac
    [[ $p ]] || continue
    if [[ $a == @(ENTER|RIGHT) && $ty == dir ]]; then dir=$p a=r; continue; fi
    [[ $a == w ]] && { uri "$p"; rc=$REPLY; ref_uri "$REF"; web "$GR/src/branch/$REPLY/$rc"; continue; }
    [[ $a == h ]] && { gt_commits "$p"; continue; }
    [[ $a == @(ENTER|RIGHT|v|e|s|d|DEL) ]] || continue
    [[ $ty == file ]] || { toast info 'Eso se hace sobre un archivo'; continue; }
    if [[ $a == @(ENTER|RIGHT|v|e) ]] && ((sz > 3000000)); then human "$sz"; toast info "Pesa $REPLY: mejor descargalo con s"; continue; fi
    case $a in
      ENTER|RIGHT)
        local -a PKEYS=('e|editar' 's|descargar' 'h|historial'); case $p in *.md|*.markdown) PMODE=text ;; *.diff|*.patch) PMODE=diff ;; *) PMODE=code ;; esac
        pager "${GR##*/} ▸ $p" 0 fx gt_v_file "$GR" "$REF" "$p"; rc=$?; PKEYS=(); unset PMODE
        ((rc == 10)) && case $REPLY in e) gt_edit "$p" "$sha" && a=r ;; s) gt_save "$p" ;; h) gt_commits "$p" ;; esac
        [[ $a == r ]] && { [[ $tree ]] && a='' ; continue; } ;;
      v) gt_bat "$p" ;;
      s) gt_save "$p" ;;
      e) gt_edit "$p" "$sha" && a=r && continue ;;
      d|DEL) gt_rm "$p" "$sha" && a=r && continue ;;
    esac
  done
}
gt_tmp() { # ruta: lo baja a una carpeta temporal con su nombre real. REPLY = archivo
  local n=${1##*/}; [[ $n == . || $n == .. || ! $n ]] && n=archivo
  mkdir -p "$TMP/arch"; spin "Bajando $n…" fx gt_dl_file "$GR" "$REF" "$1" "$TMP/arch/$n" || { err_text; toast err "$REPLY"; return 1; }
  REPLY="$TMP/arch/$n"
}
gt_bat() {
  local b; b=$(command -v bat || command -v batcat) || { toast info 'Para esto hace falta el programa bat'; return; }
  gt_tmp "$1" && PAUSE=0 outside "$1   (q para volver)" "$b" --paging=always --style=numbers,changes -- "$REPLY"
}
gt_dest() { # nombre título: pide dónde guardar. REPLY = ruta
  local d; d=$(jq -r '.down_dir // ""' "$CONF"); [[ -d $d ]] || { d=$(xdg-user-dir DOWNLOAD 2>/dev/null); [[ -d $d ]] || d=$HOME; }
  ask "$2" 'guardar en' "${d/#$HOME/\~}/$1" 'carpeta y nombre del archivo' || return 1
  d=$REPLY; [[ $d == '~'* ]] && d=$HOME${d:1}; [[ $d == /* ]] || d=$HOME/$d
  [[ -d $d ]] && d=${d%/}/$1
  [[ -e $d ]] && { confirm 'YA EXISTE' "${d/#$HOME/\~}" '' '¿Reemplazarlo?' || return 1; }
  mkdir -p "$(dirname "$d")"; conf_edit '.down_dir = $d' --arg d "$(dirname "$d")"; REPLY=$d
}
gt_save() {
  gt_dest "${1##*/}" DESCARGAR || return; local d=$REPLY
  if spin "Bajando ${1##*/}…" fx gt_dl_file "$GR" "$REF" "$1" "$d"; then toast ok "Guardado en ${d/#$HOME/\~}"; else err_text; toast err "$REPLY"; fi
}
# gt_edit ruta sha: edita y hace el commit. Con sha vacío crea un archivo en esa carpeta.
gt_edit() {
  local p=$1 sha=$2 f m verb=Actualiza
  if [[ $sha ]]; then gt_tmp "$p" || return 1; f=$REPLY
    [[ -s $f ]] && ! LC_ALL=C grep -qI . "$f" && { toast err 'Es un archivo binario: no se puede editar acá'; return 1; }
  else
    ask 'NUEVO ARCHIVO' ruta "${p:+$p/}" 'carpetas incluidas · docs/guia.md' || return 1
    p=${REPLY#/} verb=Agrega f="$TMP/arch/${REPLY##*/}"; [[ ${p##*/} ]] || return 1; mkdir -p "$TMP/arch"; : >"$f"
  fi
  cp "$f" "$TMP/antes"; edit_file "$f" "$p" || return 1
  cmp -s "$f" "$TMP/antes" && { toast info 'Sin cambios'; return 1; }
  while :; do
    local -a F_LABEL=('mensaje' 'rama') F_VAL=("${m:-$verb $p}" "$REF") F_TYPE=(text text) F_HINT=('qué cambiaste' 'si escribís una que no existe, se crea a partir de esta')
    form "COMMIT ▸ $p" 'HACER COMMIT' && break
    draft_save "$f" "${p##*/}"; toast info "Sin commit. Tu versión quedó en ${REPLY/#$HOME/\~}"; return 1
  done
  base64 -w0 "$f" >"$TMP/b64"
  if gt_op 'Haciendo commit…' gt_op_commit "$p" "$sha" "$REF" "${F_VAL[1]// /}" "${F_VAL[0]}"; then
    toast ok "Commit $(jq -r '.commit.sha[0:8]' "$TMP/resp.json") en ${F_VAL[1]// /}"; return 0; fi
  m=$TOAST; draft_save "$f" "${p##*/}"; toast err "$m · tu versión quedó en ${REPLY/#$HOME/\~}"; return 1
}
gt_rm() {
  confirm 'BORRAR ARCHIVO' "$1" "en la rama $REF de $GR" '' 'Queda en el historial: se puede recuperar.' || return 1
  gt_json req --arg m "Borra $1" --arg b "$REF" --arg s "$2" '{message: $m, branch: $b, sha: $s}'
  uri "$1"; gt_send 'Borrando…' DELETE "/repos/$GR/contents/$REPLY" "$TMP/req.json" && toast ok 'Borrado, con su commit'
}

# ── commits, ramas y etiquetas ──────────────────────────────────────────────
gt_commits() { # ruta ('' = toda la rama)
  eval "$list_vars"
  local path=$1 pages=1 NOMARK=1 a=r EMPTY='sin commits'; local -a SPEC=('COMMIT|9' 'MENSAJE|*' 'AUTOR|18|80' 'HACE|7r') HK=('↑↓|mover' 'enter|ver cambios' 'm|traer más' 'w|web' '/|filtrar' 'q|volver')
  while :; do
    [[ $a == r ]] && { tbl_load 'Leyendo commits…' fx gt_d_commits "$GR" "$REF" "$path" "$pages" || return; }
    tbl_show "${GR##*/} ▸ COMMITS${path:+ ▸ $path}" "● $REF · ${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY; list_id
    case $a in
      ENTER|RIGHT) [[ $REPLY ]] && PMODE=diff pager "COMMIT ▸ ${REPLY:0:10}" 0 fx gt_v_commit "$GR" "$REPLY" ;;
      m) ((pages += 2)); a=r ;; w) [[ $REPLY ]] && web "$GR/commit/$REPLY" ;;
      q|ESC|LEFT) return ;;
    esac
  done
}
gt_branches() {
  eval "$list_vars"
  local NOMARK=1 a=r EMPTY='sin ramas' b; local -a SPEC=('RAMA|*' '|10' 'COMMIT|9|90' 'ÚLTIMO CAMBIO|*|80' 'HACE|7r') HK=('↑↓|mover' 'enter|usar esta rama' 'c|commits' 'n|crear rama' 'p|abrir pull request' 'd|borrar' 'w|web' '/|filtrar' 'q|volver')
  [[ $G_KIND == github ]] && SPEC=('RAMA|*' '|10' 'COMMIT|9')
  while :; do
    [[ $a == r ]] && { tbl_load 'Leyendo ramas…' fx gt_d_branches "$GR" || return; }
    tbl_show "${GR##*/} ▸ RAMAS" "● $REF · ${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY; list_id; b=$REPLY
    case $a in
      ENTER|RIGHT) [[ $b ]] && { REF=$b; toast ok "Ahora mirás la rama $b"; return; } ;;
      c) [[ $b ]] && { local REF_=$REF; REF=$b; gt_commits ''; REF=$REF_; } ;;
      n) ask 'NUEVA RAMA' nombre '' "sale de ${b:-$REF}" || continue
        gt_op 'Creando rama…' gt_op_branch "${REPLY// /-}" "${b:-$REF}" && { toast ok 'Rama creada'; a=r; } ;;
      p) [[ $b ]] && gt_new_pull "$b" ;;
      d|DEL) [[ $b ]] || continue
        confirm 'BORRAR RAMA' "$b" "en $GR, para todos" '' 'Los commits que solo estén en esta rama se pierden.' || continue
        gt_op 'Borrando rama…' gt_op_branch_rm "$b" && { toast ok 'Rama borrada'; [[ $REF == "$b" ]] && REF=$(jq -r .default_branch "$TMP/repo.json"); a=r; } ;;
      w) [[ $b ]] && { uri "$b"; web "$GR/$([[ $G_KIND == github ]] && echo tree || echo src/branch)/$REPLY"; } ;;
      q|ESC|LEFT) return ;;
    esac
  done
}
gt_tags() {
  eval "$list_vars"
  local NOMARK=1 a=r EMPTY='sin etiquetas'; local -a SPEC=('ETIQUETA|*' 'COMMIT|9' 'MENSAJE|*|80' 'HACE|7r') HK=('↑↓|mover' 'enter|ver archivos' 'c|commits' '/|filtrar' 'q|volver')
  [[ $G_KIND == github ]] && SPEC=('ETIQUETA|*' 'COMMIT|9')
  while :; do
    [[ $a == r ]] && { tbl_load 'Leyendo etiquetas…' fx gt_d_tags "$GR" || return; }
    tbl_show "${GR##*/} ▸ ETIQUETAS" "${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY; list_id
    case $a in
      ENTER|RIGHT) [[ $REPLY ]] && { local REF=$REPLY; gt_files; return; } ;;
      c) [[ $REPLY ]] && { local REF=$REPLY; gt_commits ''; return; } ;;
      q|ESC|LEFT) return ;;
    esac
  done
}

# ── issues y pull requests ──────────────────────────────────────────────────
gt_issues() { # issues|pulls
  eval "$list_vars"
  local kind=$1 st=open NOMARK=1 ROWC=gt_color a=r n rc name EMPTY='nada por acá · t cambia entre abiertos, cerrados y todos'; local -a SPEC HK
  SPEC=('N°|6' 'ESTADO|9' 'TÍTULO|*' 'ETIQUETAS|18|110' 'AUTOR|14|90' 'COM|4r' 'TOCADO|7r')
  [[ $kind == pulls ]] && name='PULL REQUESTS' || name=ISSUES
  HK=('↑↓|mover' 'enter|abrir' 'n|nuevo' 'c|comentar' 'x|cerrar/reabrir' 't|abiertos/cerrados/todos'); [[ $kind == pulls ]] && HK+=('v|ver cambios' 'm|fusionar'); HK+=('w|web' '/|filtrar' 'r|recargar' 'q|volver')
  while :; do
    [[ $a == r ]] && { tbl_load "Leyendo ${name,,}…" fx gt_d_issues "$GR" "$kind" "$st" || return; [[ -e $TMP/cut ]] && toast info 'Hay más: acá están los de movimiento más reciente'; }
    tbl_show "${GR##*/} ▸ $name" "$(case $st in open) echo abiertos ;; closed) echo cerrados ;; *) echo todos ;; esac) · ${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY; list_id; n=$REPLY
    case $a in
      q|ESC|LEFT) return ;;
      t) case $st in open) st=closed ;; closed) st=all ;; *) st=open ;; esac; CUR=0 a=r; continue ;;
      n) if [[ $kind == pulls ]]; then gt_new_pull "$REF"; else gt_new_issue; fi && a=r; continue ;;
    esac
    [[ $n ]] || continue
    if [[ $a == @(ENTER|RIGHT) ]]; then
      local -a PKEYS=('c|comentar' 'x|cerrar/reabrir'); [[ $kind == pulls ]] && PKEYS+=('v|ver cambios' 'm|fusionar')
      PMODE=text pager "${GR##*/} ▸ #$n" 0 fx gt_v_issue "$GR" "$n"; rc=$?; PKEYS=(); ((rc == 10)) && a=$REPLY || continue
    fi
    case $a in
      c) gt_comment "$n" && a=r ;; x) gt_toggle "$n" && a=r ;; w) web "$GR/$kind/$n" ;;
      v) [[ $kind == pulls ]] && PMODE=diff pager "CAMBIOS ▸ #$n" 0 fx gt_v_pulldiff "$GR" "$n" ;;
      m) [[ $kind == pulls ]] && gt_merge "$n" && a=r ;;
    esac
  done
}
gt_comment() {
  gt_write comentario "comentario en #$1" || return 1; local f=$REPLY m
  [[ $(tr -d '[:space:]' <"$f") ]] || { toast info 'Comentario vacío: no se publicó nada'; return 1; }
  gt_json req --rawfile b "$f" '{body: $b}'
  gt_send 'Publicando…' POST "/repos/$GR/issues/$1/comments" "$TMP/req.json" && { toast ok "Comentario publicado en #$1"; return 0; }
  m=$TOAST; draft_save "$f" "comentario-$1.md"; toast err "$m · quedó en ${REPLY/#$HOME/\~}"; return 1
}
gt_toggle() {
  local st; spin "Leyendo #$1…" gt_get_copy "/repos/$GR/issues/$1" || { err_text; toast err "$REPLY"; return 1; }
  jq -e '.pull_request | (.merged // .merged_at) // false' "$TMP/resp.json" >/dev/null && { toast info 'Ya está fusionado'; return 1; }
  st=$(jq -r .state "$TMP/resp.json"); [[ $st == open ]] && st=closed || st=open
  confirm "$([[ $st == closed ]] && echo CERRAR || echo REABRIR) #$1" "$(jq -r "$JQG .title | c" "$TMP/resp.json" | cut -c1-70)" || return 1
  gt_json req --arg s "$st" '{state: $s}'; gt_send 'Guardando…' PATCH "/repos/$GR/issues/$1" "$TMP/req.json" && toast ok "#$1 $([[ $st == closed ]] && echo cerrado || echo reabierto)"
}
gt_get_copy() { gt_get "$1" && cp "$BODY" "$TMP/resp.json"; }
gt_new_issue() {
  local f="$TMP/issue.md" m; : >"$f"
  local -a F_LABEL=(título descripción) F_VAL=('' 'en el editor') F_TYPE=(text 'en el editor,sin descripción') F_HINT=('de qué se trata' '←→ cambia')
  form "NUEVO ISSUE ▸ $GR" SEGUIR || return 1
  [[ ${F_VAL[0]// /} ]] || { toast err 'Falta el título'; return 1; }
  [[ ${F_VAL[1]} == 'en el editor' ]] && { gt_write issue "${F_VAL[0]}" || return 1; }
  confirm 'PUBLICAR ISSUE' "${F_VAL[0]:0:70}" "  ▸ $G_LABEL · $GR" || { draft_save "$f" issue.md; toast info "No se publicó. Quedó en ${REPLY/#$HOME/\~}"; return 1; }
  gt_json req --arg t "${F_VAL[0]}" --rawfile b "$f" '{title: $t, body: $b}'
  gt_send 'Publicando…' POST "/repos/$GR/issues" "$TMP/req.json" && { toast ok "Issue #$(jq -r .number "$TMP/resp.json") creado"; return 0; }
  m=$TOAST; draft_save "$f" issue.md; toast err "$m · quedó en ${REPLY/#$HOME/\~}"; return 1
}
gt_new_pull() { # rama de origen
  local f="$TMP/pull.md" m base; : >"$f"; base=$(jq -r .default_branch "$TMP/repo.json")
  local -a F_LABEL=(título desde hacia descripción) F_VAL=('' "$1" "$base" 'en el editor') F_TYPE=(text text text 'en el editor,sin descripción') F_HINT=('qué propone' 'rama con los cambios' 'rama que los recibe' '←→ cambia')
  form "NUEVO PULL REQUEST ▸ $GR" SEGUIR || return 1
  [[ ${F_VAL[0]// /} ]] || { toast err 'Falta el título'; return 1; }
  [[ ${F_VAL[1]} != "${F_VAL[2]}" ]] || { toast err 'Las dos ramas son la misma'; return 1; }
  [[ ${F_VAL[3]} == 'en el editor' ]] && { gt_write pull "${F_VAL[0]}" || return 1; }
  confirm 'ABRIR PULL REQUEST' "${F_VAL[0]:0:70}" "  ${F_VAL[1]} ▸ ${F_VAL[2]}" || { draft_save "$f" pull.md; toast info "No se abrió. Quedó en ${REPLY/#$HOME/\~}"; return 1; }
  gt_json req --arg t "${F_VAL[0]}" --arg h "${F_VAL[1]}" --arg b "${F_VAL[2]}" --rawfile d "$f" '{title: $t, head: $h, base: $b, body: $d}'
  gt_send 'Abriendo…' POST "/repos/$GR/pulls" "$TMP/req.json" && { toast ok "Pull request #$(jq -r .number "$TMP/resp.json") abierto"; return 0; }
  m=$TOAST; draft_save "$f" pull.md; toast err "$m · quedó en ${REPLY/#$HOME/\~}"; return 1
}
gt_merge() {
  popup "FUSIONAR #$1" 'm|Con commit de fusión' 's|Aplastar todo en un commit' 'r|Rebase, sin commit de fusión' || return 1
  local how; case $REPLY in m) how=merge ;; s) how=squash ;; r) how=rebase ;; esac
  confirm "FUSIONAR #$1" "Aplica los cambios en $GR ($how)." 'Desde acá no se puede deshacer.' || return 1
  gt_op 'Fusionando…' gt_op_merge "$1" "$how" && toast ok "#$1 fusionado"
}

# ── releases, actions, wiki y paquetes ──────────────────────────────────────
gt_releases() {
  eval "$list_vars"
  local NOMARK=1 ROWC=gt_color a=r id rc u EMPTY='sin releases'; local -a O SPEC=('VERSIÓN|18' 'NOMBRE|*' 'TIPO|9' 'ARCHIVOS|8r' 'HACE|7r') HK=('↑↓|mover' 'enter|notas' 's|descargar archivo' 'n|nuevo' 'w|web' '/|filtrar' 'q|volver')
  while :; do
    [[ $a == r ]] && { tbl_load 'Leyendo releases…' fx gt_d_releases "$GR" || return; }
    tbl_show "${GR##*/} ▸ RELEASES" "${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY; list_id; id=$REPLY
    case $a in
      q|ESC|LEFT) return ;; w) web "$GR/releases"; continue ;;
      n) gt_new_release && a=r; continue ;;
    esac
    [[ $id ]] || continue
    if [[ $a == @(ENTER|RIGHT) ]]; then local -a PKEYS=('s|descargar archivo'); PMODE=text pager "RELEASE ▸ $GR" 0 fx gt_v_release "$GR" "$id"; rc=$?; PKEYS=(); ((rc == 10)) && a=s || continue; fi
    [[ $a == s ]] || continue
    spin 'Leyendo archivos…' gt_get_copy "/repos/$GR/releases/$id" || { err_text; toast err "$REPLY"; continue; }
    mapfile -t O < <(jq -r "$JQG"' (.assets // []) | to_entries[] | "\(.key + 1)|\(.value.name | c)  \(.value.size | kb)"' "$TMP/resp.json")
    ((${#O[@]})) || { toast info 'Este release no tiene archivos adjuntos'; continue; }
    popup 'DESCARGAR' "${O[@]}" || continue
    u=$((REPLY - 1)); id=$(jq -r --argjson i "$u" '.assets[$i].name | split("/") | last' "$TMP/resp.json")
    gt_dest "$id" 'DESCARGAR ADJUNTO' || continue; id=$REPLY
    if SPIN_CANCEL=1 spin 'Descargando…' fx gt_dl_asset "$u" "$id"; then toast ok "Guardado en ${id/#$HOME/\~}"; else err_text; toast err "$REPLY"; fi
  done
}
gt_new_release() {
  local f="$TMP/notas.md"; : >"$f"
  local -a F_LABEL=(versión nombre 'sobre la rama' tipo notas) F_VAL=('v' '' "$REF" estable 'en el editor') F_TYPE=(text text text 'estable,previa,borrador' 'en el editor,sin notas') F_HINT=('la etiqueta · v1.2.0' 'opcional' 'de dónde sale la etiqueta si no existe' '←→ cambia' '←→ cambia')
  form "NUEVO RELEASE ▸ $GR" SEGUIR || return 1
  [[ ${F_VAL[4]} == 'en el editor' ]] && { gt_write notas "${F_VAL[0]}" || return 1; }
  confirm 'PUBLICAR RELEASE' "${F_VAL[0]} en $GR (${F_VAL[3]})" || { draft_save "$f" notas.md; toast info "No se publicó. Quedó en ${REPLY/#$HOME/\~}"; return 1; }
  gt_json req --arg t "${F_VAL[0]// /}" --arg n "${F_VAL[1]:-${F_VAL[0]}}" --arg c "${F_VAL[2]}" --arg k "${F_VAL[3]}" --rawfile b "$f" '{tag_name: $t, name: $n, target_commitish: $c, body: $b, draft: ($k == "borrador"), prerelease: ($k == "previa")}'
  gt_send 'Publicando…' POST "/repos/$GR/releases" "$TMP/req.json" && { toast ok 'Release publicado'; return 0; }
  local m=$TOAST; draft_save "$f" notas.md; toast err "$m · quedó en ${REPLY/#$HOME/\~}"; return 1
}
gt_runs() {
  eval "$list_vars"
  local NOMARK=1 ROWC=gt_color a=r id i n rc EMPTY='sin ejecuciones de Actions'; local -a O JI; local -a SPEC=('N°|6' 'ESTADO|9' 'TÍTULO|*' 'TAREA|20|90' 'RAMA|16|80' 'EVENTO|12|110' 'HACE|7r') HK
  if [[ $G_KIND == github ]]; then HK=('↑↓|mover' 'enter|pasos' 'l|ver registro' 'R|ejecutar de nuevo' 'x|cancelar'); else HK=('↑↓|mover' 'enter|ver en la web'); fi
  HK+=('w|web' 'r|recargar' '/|filtrar' 'q|volver')
  while :; do
    [[ $a == r ]] && { tbl_load 'Leyendo ejecuciones…' fx gt_d_runs "$GR" || return; }
    tbl_show "${GR##*/} ▸ ACTIONS" "${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY
    list_id; id=$REPLY
    case $a in q|ESC|LEFT) return ;; w) web "$GR/actions$([[ $G_KIND == github && $id ]] && echo "/runs/$id")"; continue ;; esac
    [[ $id ]] || continue
    if [[ $G_KIND != github ]]; then [[ $a == @(ENTER|RIGHT) ]] && web "$GR/actions"; continue; fi
    if [[ $a == @(ENTER|RIGHT) ]]; then local -a PKEYS=('l|ver registro'); PMODE=text pager "EJECUCIÓN ▸ $id" 0 gh_v_run "$GR" "$id"; rc=$?; PKEYS=(); ((rc == 10)) && a=l || continue; fi
    case $a in
      l) spin 'Leyendo trabajos…' gh_d_jobs "$GR" "$id" || { err_text; toast err "$REPLY"; continue; }
        JI=() O=(); while IFS=$US read -r i n; do JI+=("$i"); O+=("${#JI[@]}|$n"); done <"$TMP/out"
        ((${#O[@]})) || { toast info 'Todavía no tiene trabajos'; continue; }
        if ((${#O[@]} > 1)); then popup '¿QUÉ TRABAJO?' "${O[@]}" || continue; i=$((REPLY - 1)); else i=0; fi
        pager "REGISTRO ▸ ${O[i]#*|}" 0 gh_v_joblog "$GR" "${JI[i]}" ;;
      R) confirm 'EJECUTAR DE NUEVO' "Vuelve a correr la ejecución $id de $GR" || continue
        gt_send 'Pidiendo…' POST "/repos/$GR/actions/runs/$id/rerun" && { toast ok 'Pedido: va a aparecer en unos segundos'; a=r; } ;;
      x) confirm 'CANCELAR EJECUCIÓN' "La ejecución $id de $GR" || continue
        gt_send 'Cancelando…' POST "/repos/$GR/actions/runs/$id/cancel" && { toast ok 'Cancelación pedida'; a=r; } ;;
    esac
  done
}
gt_wiki() {
  [[ $G_KIND == github ]] && { web "$GR/wiki"; return; }   # GitHub no da la wiki por su API
  eval "$list_vars"
  local NOMARK=1 a=r EMPTY='la wiki no tiene páginas'; local -a SPEC=('PÁGINA|*' 'AUTOR|20|70' 'HACE|7r') HK=('↑↓|mover' 'enter|leer' 'w|web' '/|filtrar' 'q|volver')
  while :; do
    [[ $a == r ]] && { tbl_load 'Leyendo la wiki…' fx gt_d_wiki "$GR" || return; }
    tbl_show "${GR##*/} ▸ WIKI" "${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY; list_id
    case $a in ENTER|RIGHT) [[ $REPLY ]] && PMODE=text pager "WIKI ▸ $REPLY" 0 fx gt_v_wiki "$GR" "$REPLY" ;; w) web "$GR/wiki" ;; q|ESC|LEFT) return ;; esac
  done
}
gt_packages() { # dueño
  eval "$list_vars"
  [[ ${1:-} ]] || return
  local own=$1 NOMARK=1 a=r ty n v ref EMPTY='sin paquetes'; local -a O SPEC=('PAQUETE|*' 'VERSIÓN|24' 'TIPO|10' 'AUTOR|16|90' 'HACE|7r') HK=('↑↓|mover' 'p|descargar imagen de Docker' 'x|descargar y ejecutar' 'w|web' '/|filtrar' 'q|volver')
  while :; do
    [[ $a == r ]] && { tbl_load "Leyendo paquetes de $own…" fx gt_d_packages "$own" || return; }
    tbl_show "PAQUETES ▸ $own" "${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY; list_id; IFS='|' read -r ty n v <<<"$REPLY"
    case $a in
      p|x|ENTER) [[ $n ]] || continue; [[ $ty == container ]] || { toast info "Es un paquete $ty: desde acá se bajan los de Docker (container)"; continue; }
        if [[ $v == '?' ]]; then
          spin 'Leyendo versiones…' gh_d_pkgtags "$own" "$n" || { err_text; toast err "$REPLY"; continue; }
          O=(); while read -r v; do [[ $v =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]] && O+=("$((${#O[@]} + 1))|$v"); done <"$TMP/out"
          ((${#O[@]})) || { toast info 'No tiene versiones con etiqueta'; continue; }
          popup "${n:0:40}" "${O[@]:0:60}" || continue; v=${O[REPLY - 1]#*|}
        fi
        gt_reg_of "$G_BASE" "$G_KIND"; ref="$REPLY/${own,,}/$n"; [[ $v == sha256:* ]] && ref+="@$v" || ref+=":$v"
        img_pull "$ref" && [[ $a == x ]] && img_run "$ref" ;;
      w) if [[ $G_KIND == github ]]; then web "$own?tab=packages"; else web "$own/-/packages"; fi ;; q|ESC|LEFT) return ;;
    esac
  done
}
