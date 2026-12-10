# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/gitea_ui.sh: no editar a mano
# Pantallas de repositorios, para Gitea y GitHub. El repositorio abierto vive en GR (dueño/nombre) y la rama en REF.

web() { # ruta: abre el navegador
  if [[ $G_KIND == github ]]; then set -- "${1/\/src\/branch\//\/blob\/}"; [[ $1 =~ ^(.*)/pulls/([0-9]+)$ ]] && set -- "${BASH_REMATCH[1]}/pull/${BASH_REMATCH[2]}"; fi
  command -v xdg-open >/dev/null || { toast info "$G_BASE/$1"; return; }
  setsid -f xdg-open "$G_BASE/$1" >/dev/null 2>&1; toast ok "Opened in the browser"
}
gt_color() { # identidad columnas...: el estado es la segunda o la tercera, y se compara entero
  local v; for v in "${3:-}" "${4:-}"; do
    case $v in private|merged) RC=$MAG ;; archived|closed|draft) RC=$DIM ;; failure) RC=$RED ;; running|waiting) RC=$YEL ;; *) continue ;; esac; return
  done
}
gt_color_file() { [[ $1 == dir\|* ]] && RC=$CYA; }
ref_uri() { uri "$1"; REPLY=${REPLY//\//%2F}; }
# escribe un texto en el editor: REPLY = archivo; rc 1 si no se pudo abrir
gt_write() { local f="$TMP/${1:-texto}.md"; printf '%s' "${3:-}" >"$f"; edit_file "$f" "$2" || return 1; REPLY=$f; }

# ── servidores ──────────────────────────────────────────────────────────────
gt_ping() { gt_get '/repos/search?limit=1' && jq -e 'has("data")' "$BODY" >/dev/null || { [[ $HTTP == 2?? ]] && echo 'it answered, but it does not look like a Gitea server' >&2; return 1; }; }
gt_whoami() { gt_get /user 2>/dev/null && jq -r .login "$BODY"; }
gt_check() { # url usuario token tipo
  local G_BASE=$1 G_USER=$2 G_TOK=$3 G_KIND=$4 G_API rc; gt_api_of "$1" "$4"; G_API=$REPLY
  SPIN_CANCEL=1 spin "Connecting to $1…" fx gt_ping; rc=$?
  ((rc == 130)) || printf -v "CHK[gitea+$1]" '%s %(%H:%M)T' "$( ((rc)) && echo '✗ rejected' || echo '✓ verified')"
  return $rc
}
gt_hint_tok() {
  if [[ $1 == github ]]; then echo 'github.com/settings/tokens · classic, with repo, workflow and write:packages'
  else echo 'in Gitea: Settings, Applications, Generate token · repository, issue, package and user permissions'; fi
}
gt_account() { # índice: cambia usuario y token; rc 1 si no cambió nada
  local u t url old kind; local -a G_NAME G_URL G_USR G_KND; gt_load; url=${G_URL[$1]} old=${G_USR[$1]} kind=${G_KND[$1]}
  local -a F_LABEL=(user token) F_VAL=("$old" '') F_TYPE=(text secret) F_HINT=('your user on that server · empty = remove the account' "$(gt_hint_tok "$kind")")
  form "ACCOUNT ▸ ${G_NAME[$1]}" SAVE || return 1
  u=${F_VAL[0]// /} t=${F_VAL[1]// /}
  if [[ ! $u ]]; then [[ $old ]] && cred_del "gitea+$url" "$old"; conf_edit '.gitea[$i].user = ""' --argjson i "$1"; toast ok 'Account removed'; return; fi
  [[ ! $t && $u == "$old" ]] && { toast info 'No changes'; return 1; }
  [[ $t ]] || { toast err 'The token is missing'; return 1; }
  warn_http "$url" "$u" || return 1
  if ! gt_check "$url" "$u" "$t" "$kind"; then err_text; confirm 'COULD NOT SIGN IN' "${REPLY:0:COLS-12}" '' 'Save the account anyway?' || return 1; fi
  [[ $old && $old != "$u" ]] && cred_del "gitea+$url" "$old"
  cred_set "gitea+$url" "$u" "$t"; t=$REPLY
  conf_edit '.gitea[$i].user = $u' --argjson i "$1" --arg u "$u"; toast ok "Account saved in: $t"
}
gt_add() { # gitea|github (para GitHub Enterprise)
  local kind=$1 n url; local -a F_LABEL=(name address user token) F_VAL=('' '' '' '') F_TYPE=(text text text secret)
  local -a F_HINT=('whatever you want to call it' "$([[ $kind == github ]] && echo 'github.mycompany.com · company.ghe.com' || echo 'git.mydomain.com · localhost:3000')" 'optional · leave it empty and I ask the server' "$(gt_hint_tok "$kind")")
  while form "NEW ${kind^^} SERVER" 'CONNECT'; do
    n=${F_VAL[0]} url=${F_VAL[1]// /}
    url_guess "$url"; url=$REPLY
    url=${url%/}; url=${url%/api/v[13]}
    [[ $url =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._/-]+)?$ ]] || { confirm 'INVALID ADDRESS' 'Enter the server address: git.mydomain.com' '' 'Fix it?' && continue; return 1; }
    [[ $n ]] || { host_of "$url"; n=$REPLY; }
    gt_register "$n" "$url" "${F_VAL[2]// /}" "${F_VAL[3]// /}" "$kind"; case $? in 0) return 0 ;; 2) continue ;; *) return 1 ;; esac
  done
  return 1
}
# gt_register nombre url usuario token tipo: verifica y guarda. rc 2 = corregir datos
gt_register() {
  local n=$1 url=$2 u=$3 t=$4 kind=$5 x; local -a G_NAME G_URL G_USR G_KND
  gt_load; for x in "${G_URL[@]}"; do [[ $x == "$url" ]] && { toast err 'That server is already listed: change its account in CREDENTIALS'; return 1; }; done
  warn_http "$url" "$t" || return 2
  if [[ $t && ! $u ]]; then
    local G_BASE=$url G_TOK=$t G_KIND=$kind G_API; gt_api_of "$url" "$kind"; G_API=$REPLY
    spin 'Asking who the token belongs to…' gt_whoami && u=$(head -1 "$TMP/out")
    if [[ ! $u || $u == null ]]; then
      u=''; confirm 'USER MISSING' 'The server did not say who that token belongs to.' '' 'Type the user by hand?' || return 1
      [[ $kind == gitea || $url != https://github.com ]] && return 2
      ask 'USER' user '' 'your GitHub user' || return 1; u=$REPLY
    fi
  fi
  if ! gt_check "$url" "$u" "$t" "$kind"; then err_text; confirm 'NO CONNECTION' "${REPLY:0:COLS-12}" '' 'Save it anyway?' || return 2; fi
  [[ $t ]] || u=''
  conf_edit '.gitea = (.gitea // []) + [{name: $n, url: $l, user: $u, kind: $k}]' --arg n "$n" --arg l "$url" --arg u "$u" --arg k "$kind"
  if [[ $t ]]; then cred_set "gitea+$url" "$u" "$t"; toast ok "$n added · token in: $REPLY"; else toast ok "$n added, as anonymous"; fi
  return 0
}
screen_forge() { # gitea|github: con un solo servidor entra derecho; con varios deja elegir
  local kind=$1 i; local -a G_NAME G_URL G_USR G_KND O IX
  while :; do
    gt_load; IX=(); for i in "${!G_KND[@]}"; do [[ ${G_KND[i]} == "$kind" ]] && IX+=("$i"); done
    case ${#IX[@]} in
      0) if [[ $kind == github ]]; then gh_add; else gt_add "$kind"; fi || return; continue ;;
      1) i=${IX[0]} ;;
      *) O=(); for i in "${!IX[@]}"; do O+=("$((i + 1))|${G_NAME[IX[i]]}  ${G_USR[IX[i]]:+(${G_USR[IX[i]]})}"); done; popup "${kind^^} SERVER" "${O[@]}" || return; i=${IX[REPLY - 1]} ;;
    esac
    local G_KIND G_BASE G_API G_USER G_TOK G_LABEL; gt_use "$i"; gt_repos
    ((${#IX[@]} == 1)) && return
  done
}

# ── repositorios ────────────────────────────────────────────────────────────
gt_repos() {
  eval "$list_vars"
  local NOMARK=1 ROWC=gt_color OWN='' EMPTY='no repositories to show' a i q=''; local -a SPEC HK O ALL=() AID=()
  SPEC=('REPOSITORY|*' 'TYPE|9' 'ISSUES|6r' 'PRS|4r' 'TOUCHED|7r' 'LANGUAGE|11|90' 'DESCRIPTION|*|110')
  [[ $G_KIND == github ]] && SPEC[3]='FAVS|6r'
  HK=('↑↓|move' 'enter|open' 'c|clone'); [[ $G_KIND == github ]] && HK+=('b|search GitHub' 'm|my repos')
  HK+=('o|switch owner' 'n|new repo' 'p|packages' 'w|view on the web' 'r|reload' '/|filter' 'q|back')
  a=r; [[ $G_KIND == github && ! $G_TOK ]] && a=b EMPTY='no account · press b to search public repos'
  while :; do
    tbl_show "${G_LABEL^^}${q:+ ▸ «$q»}${OWN:+ ▸ $OWN}" "${G_USER:-anonymous} · ${#ID[@]} repos "
    if [[ ! $a ]]; then read_key 1; list_key && continue; a=$KEY; fi
    list_id; i=$REPLY
    [[ $G_KIND != github && $a == [bm] ]] && a=''
    case $a in
      b) ask 'SEARCH GITHUB' search "$q" 'plain words · language:bash · user:someone · stars:>100' && { q=$REPLY OWN='' CUR=0 a=r; continue; } ;;
      m) q='' OWN='' CUR=0 a=r; continue ;;
      r|o)
        if [[ $a == r ]]; then
          if [[ $q ]]; then set -- gh_d_search "$q"; else set -- fx gt_d_repos; fi
          tbl_load "Fetching repositories from $G_LABEL…" "$@" || { a=''; ((${#ALL[@]})) || EMPTY='could not read the list · r retries'; continue; }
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
  local -a F_LABEL=(name description visibility 'with README') F_VAL=('' '' private yes) F_TYPE=(text text 'private,public' 'yes,no')
  local -a F_HINT=('letters, numbers, _ . -' 'optional' '←→ change' '←→ change · yes leaves it ready to clone; no creates it empty')
  form 'NEW REPOSITORY' CREATE || return 1
  gt_json req --arg n "${F_VAL[0]// /-}" --arg d "${F_VAL[1]}" --argjson p "$([[ ${F_VAL[2]} == private ]] && echo true || echo false)" --argjson i "$([[ ${F_VAL[3]} == yes ]] && echo true || echo false)" \
    '{name: $n, description: $d, private: $p, auto_init: $i}'
  gt_send 'Creating repository…' POST /user/repos "$TMP/req.json" && toast ok "Created: $(jq -r .full_name "$TMP/resp.json")"
}

# ── un repositorio ──────────────────────────────────────────────────────────
gt_repo() { # dueño/nombre
  eval "$list_vars"
  local GR=$1 REF='' NOMARK=1 a i l lang path EMPTY='' d; local -a SPEC HK LG_N
  SPEC=('SECTION|18' 'DETAIL|*')
  a=r
  while :; do
    if [[ $a == r ]]; then
      top "${GR}" ''; hints 'esc|cancel'; bottom
      SPIN_CANCEL=1 spin "Opening $GR…" fx gt_d_repo "$GR"; case $? in 0) ;; 130) return ;; *) err_text; toast err "$REPLY"; return ;; esac
      mapfile -t LG_N < <(jq -r "$JQG"' [.default_branch, (.description // ""), (if .private then "private" else "public" end) + (if .archived then " · archived" else "" end) + (if .fork then " · fork of \(.parent.full_name // "?")" else "" end),
        "\(.stars_count) stars · \(.forks_count) forks · \((.size // 0) * 1000 | kb) · last touched \(.updated_at | ago)", .open_issues_count, .open_pr_counter, .release_counter, (.permissions.push // false), .empty, (.ssh_url // "")] | .[] | c' "$TMP/repo.json")
      [[ $REF ]] || REF=${LG_N[0]}
      # barra de lenguajes: un color por cada uno de los cinco primeros
      lang=$(jq -r 'to_entries | (map(.value) | add // 0) as $t | if $t == 0 then empty else sort_by(-.value) | .[:5][] | "\(.value * 1000 / $t | round) \(.key)" end' "$TMP/lang.json")
      i=0 l='' d=''; local -a LC=("$RED" "$CYA" "$YEL" "$MAG" "$CYA2")
      while read -r n k; do [[ $k ]] || continue; printf -v bar_ '%*s' $((n * 30 / 1000 + (n * 30 % 1000 > 0))) ''; l+="${LC[i]}${bar_// /█}"; d+=" ${LC[i]}■ $TXT$k $DIM$((n / 10)).$((n % 10))%"; ((++i)); done <<<"$lang"
      ID=(files readme tree commits branches tags releases issues pulls actions wiki)
    fi
    clone_path "$GR" && path=$REPLY || path=''
    PRE=("  $TXT${LG_N[1]:0:COLS-4}" "  $RED${LG_N[2]} $DIM· ${LG_N[3]}" "  $RED● $TXT$REF $DIM${path:+· local copy in ${path/#$HOME/\~}}")
    [[ $l ]] && PRE+=("  $l$X$d")
    PRE+=('')
    ROW=("files${US}FILES${US}browse the $REF branch" "readme${US}README${US}read the introduction" "tree${US}FIND FILE${US}every file in one list, filter with /" "commits${US}COMMITS${US}$REF history, with its changes"
      "branches${US}BRANCHES${US}view, switch, create and delete" "tags${US}TAGS${US}marked versions" "releases${US}RELEASES${US}$([[ ${LG_N[6]} == '?' ]] && echo "published versions" || echo "published: ${LG_N[6]}")" "issues${US}ISSUES${US}open: ${LG_N[4]}" "pulls${US}PULL REQUESTS${US}$([[ ${LG_N[5]} == '?' ]] && echo "see the list" || echo "open: ${LG_N[5]}")"
      "actions${US}ACTIONS${US}runs" "wiki${US}WIKI${US}pages")
    SRCH=("${ROW[@]}"); list_id; list_sync "$REPLY"
    if [[ $path ]]; then HK=('↑↓|move' 'enter|open' 'g|update copy (pull)' 'G|push commits' 's|status' 'e|shell in the copy'); else HK=('↑↓|move' 'enter|open' 'c|clone'); fi
    HK+=('b|switch branch' 'i|new issue' 'w|view on the web' 'r|reload' 'q|back')
    tbl_show "$GR" "$([[ ${LG_N[7]} == true ]] && echo 'read and write' || echo 'read only') "
    read_key 1; list_key && { a=''; continue; }; a=$KEY
    if [[ ${LG_N[8]} == true && $a == ENTER ]]; then list_id; [[ $REPLY == @(files|readme|tree|commits|branches|tags) ]] && { toast info 'The repository is empty: no commits yet'; continue; }; fi
    case $a in
      ENTER|RIGHT) list_id; case $REPLY in
        files) gt_files ;; readme) PMODE=text pager "README ▸ $GR" 0 fx gt_v_readme "$GR" "$REF" ;; tree) gt_files tree ;;
        commits) gt_commits '' ;; branches) gt_branches ;; tags) gt_tags ;; releases) gt_releases ;;
        issues) gt_issues issues ;; pulls) gt_issues pulls ;; actions) gt_runs ;; wiki) gt_wiki ;; esac ;;
      c) gt_clone "$GR" "${LG_N[9]}" ;;
      g) [[ $path ]] && { tls_pre "$G_BASE" && outside "UPDATE ▸ $GR" gt_git -C "$path" pull --ff-only && toast ok 'Copy updated' || toast err 'Could not update: check the status with s'; } ;;
      G) [[ $path ]] && gt_push "$path" ;;
      s) [[ $path ]] && PMODE=text pager "STATUS ▸ ${path/#$HOME/\~}" 0 gt_status "$path" ;;
      e) [[ $path ]] && PAUSE=0 outside "SHELL ▸ $path   (exit to come back)" env -C "$path" "${SHELL:-bash}" ;;
      b) gt_branches ;; i) gt_new_issue ;; w) web "$GR" ;;
      q|ESC|LEFT) return ;;
    esac
  done
}
gt_status() {
  echo '## Status'; echo; git -C "$1" status -sb; echo; echo '## Latest commits'; echo; git -C "$1" log --oneline --decorate -n 15
  echo; echo '## Not pushed'; echo; git -C "$1" log --oneline '@{u}..' 2>/dev/null || echo 'the branch does not track a remote one'
}
gt_push() { # carpeta
  local b n; b=$(git -C "$1" symbolic-ref --short HEAD 2>/dev/null) || { toast err 'The copy is not on a branch'; return; }
  n=$(git -C "$1" rev-list --count '@{u}..' 2>/dev/null || echo 'all')
  [[ $n == 0 ]] && { toast info 'There are no commits to push'; return; }
  confirm 'PUSH COMMITS' "$n commits from branch $b" "  ▸ $G_LABEL · $GR" || return
  tls_pre "$G_BASE" || return
  if outside "PUSH ▸ $GR" gt_git -C "$1" push -u origin "$b"; then toast ok 'Pushed'; a=r; else toast err 'Could not push'; fi
}
gt_clone() { # dueño/nombre [url ssh]
  local full=$1 ssh=$2 base dest url rem; local -a args
  base=$(jq -r '.clone_dir // ""' "$CONF"); [[ -d $base ]] || { base=$HOME; [[ -d $HOME/Work ]] && base=$HOME/Work; }
  [[ $ssh ]] || { spin "Reading $full…" fx gt_d_repo "$full" && ssh=$(jq -r '.ssh_url // ""' "$TMP/repo.json") || { err_text; toast err "$REPLY"; return 1; }; }
  local -a F_LABEL=(folder protocol branch history) F_VAL=("${base/#$HOME/\~}/${full##*/}" https '' full) F_TYPE=(text 'https,ssh' text 'full,latest only')
  local -a F_HINT=('where to put it' '←→ change · https uses your token; ssh uses your keys' 'optional · empty = the main branch' '←→ change · latest only downloads much less on heavy repos')
  form "CLONE ▸ $full" CLONE || return 1
  dest=${F_VAL[0]}; [[ $dest == '~'* ]] && dest=$HOME${dest:1}; [[ $dest == /* ]] || dest=$HOME/$dest; dest=${dest%/}
  if [[ -e $dest ]] && [[ ! -d $dest || $(ls -A "$dest" 2>/dev/null) ]]; then
    rem=$(git -C "$dest" remote get-url origin 2>/dev/null)
    if [[ -d $dest/.git && ${rem,,} =~ [/:]"${full,,}"(\.git)?$ ]]; then
      confirm 'ALREADY CLONED' "${dest/#$HOME/\~}" '' 'It is a copy of this same repository.' 'Use it from here, without touching anything?' && { clone_note "$full" "$dest"; toast ok 'Copy linked'; }
    else toast err "The folder already exists and holds something else: ${dest/#$HOME/\~}"; fi
    return 1
  fi
  if [[ ${F_VAL[1]} == ssh ]]; then url=$ssh; [[ $url =~ ^(ssh://)?[A-Za-z0-9._-]+@[A-Za-z0-9] ]] || { toast err 'The server does not offer SSH'; return 1; }; else url="$G_BASE/$full.git"; fi
  args=(clone); [[ ${F_VAL[2]// /} ]] && args+=(--branch "${F_VAL[2]// /}"); [[ ${F_VAL[3]} == full ]] || args+=(--depth 1)
  [[ ${F_VAL[1]} == ssh ]] || tls_pre "$G_BASE" || return 1
  mkdir -p "$(dirname "$dest")"
  if outside "CLONE ▸ $full" gt_git "${args[@]}" -- "$url" "$dest"; then
    clone_note "$full" "$dest"
    if [[ ${F_VAL[1]} == https ]] && gt_git_setup "$dest"; then toast ok "Cloned into ${dest/#$HOME/\~} · git already uses the keyring token"; else toast ok "Cloned into ${dest/#$HOME/\~}"; fi
  else toast err 'Could not clone'; return 1; fi
}

# ── archivos ────────────────────────────────────────────────────────────────
gt_files() { # [tree]: carpeta por carpeta, o todo el árbol junto
  eval "$list_vars"
  local dir='' tree=${1:-} NOMARK=1 ROWC=gt_color_file a ty sha sz p rc back='' EMPTY='empty folder'; local -a SPEC HK
  if [[ $tree ]]; then SPEC=('FILE|*' 'SIZE|10r'); elif [[ $G_KIND == github ]]; then SPEC=('NAME|*' 'SIZE|10r'); else SPEC=('NAME|*' 'SIZE|10r' 'TOUCHED|8r'); fi
  HK=('↑↓|move' 'enter|open' '←|up' 'v|view with colors' 'h|history' 'e|edit' 'n|new file' 's|download' 'd|delete' 'w|web' '/|filter' 'q|back')
  a=r
  while :; do
    if [[ $a == r ]]; then
      FILTER='' CUR=0 TOP=0 ID=() ROW=() SRCH=(); list_sync
      if [[ $tree ]]; then tbl_load 'Reading the whole tree…' fx gt_d_tree "$GR" "$REF"; else tbl_load "Opening /$dir…" fx gt_d_files "$GR" "$REF" "$dir"; fi
      rc=$?; ((rc)) && return
      [[ $back ]] && for p in "${!ID[@]}"; do [[ ${ID[p]} == dir\|*"|$back" ]] && CUR=$p; done; back=''
      ((${#ID[@]})) && [[ $tree == tree ]] && { toast info 'press / and type part of the name'; tree=si; }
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
    [[ $ty == file ]] || { toast info 'That only works on a file'; continue; }
    if [[ $a == @(ENTER|RIGHT|v|e) ]] && ((sz > 3000000)); then human "$sz"; toast info "It is $REPLY: better download it with s"; continue; fi
    case $a in
      ENTER|RIGHT)
        local -a PKEYS=('e|edit' 's|download' 'h|history'); case $p in *.md|*.markdown) PMODE=text ;; *.diff|*.patch) PMODE=diff ;; *) PMODE=code ;; esac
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
  local n=${1##*/}; [[ $n == . || $n == .. || ! $n ]] && n=file
  mkdir -p "$TMP/arch"; spin "Downloading $n…" fx gt_dl_file "$GR" "$REF" "$1" "$TMP/arch/$n" || { err_text; toast err "$REPLY"; return 1; }
  REPLY="$TMP/arch/$n"
}
gt_bat() {
  local b; b=$(command -v bat || command -v batcat) || { toast info 'This needs the bat program'; return; }
  gt_tmp "$1" && PAUSE=0 outside "$1   (q to come back)" "$b" --paging=always --style=numbers,changes -- "$REPLY"
}
gt_dest() { # nombre título: pide dónde guardar. REPLY = ruta
  local d; d=$(jq -r '.down_dir // ""' "$CONF"); [[ -d $d ]] || { d=$(xdg-user-dir DOWNLOAD 2>/dev/null); [[ -d $d ]] || d=$HOME; }
  ask "$2" 'save to' "${d/#$HOME/\~}/$1" 'folder and file name' || return 1
  d=$REPLY; [[ $d == '~'* ]] && d=$HOME${d:1}; [[ $d == /* ]] || d=$HOME/$d
  [[ -d $d ]] && d=${d%/}/$1
  [[ -e $d ]] && { confirm 'ALREADY EXISTS' "${d/#$HOME/\~}" '' 'Replace it?' || return 1; }
  mkdir -p "$(dirname "$d")"; conf_edit '.down_dir = $d' --arg d "$(dirname "$d")"; REPLY=$d
}
gt_save() {
  gt_dest "${1##*/}" DOWNLOAD || return; local d=$REPLY
  if spin "Downloading ${1##*/}…" fx gt_dl_file "$GR" "$REF" "$1" "$d"; then toast ok "Saved to ${d/#$HOME/\~}"; else err_text; toast err "$REPLY"; fi
}
# gt_edit ruta sha: edita y hace el commit. Con sha vacío crea un archivo en esa carpeta.
gt_edit() {
  local p=$1 sha=$2 f m verb=Update
  if [[ $sha ]]; then gt_tmp "$p" || return 1; f=$REPLY
    [[ -s $f ]] && ! LC_ALL=C grep -qI . "$f" && { toast err 'It is a binary file: it cannot be edited here'; return 1; }
  else
    ask 'NEW FILE' path "${p:+$p/}" 'folders included · docs/guide.md' || return 1
    p=${REPLY#/} verb=Add f="$TMP/arch/${REPLY##*/}"; [[ ${p##*/} ]] || return 1; mkdir -p "$TMP/arch"; : >"$f"
  fi
  cp "$f" "$TMP/antes"; edit_file "$f" "$p" || return 1
  cmp -s "$f" "$TMP/antes" && { toast info 'No changes'; return 1; }
  while :; do
    local -a F_LABEL=('message' 'branch') F_VAL=("${m:-$verb $p}" "$REF") F_TYPE=(text text) F_HINT=('what you changed' 'if you type one that does not exist, it is created from this one')
    form "COMMIT ▸ $p" 'COMMIT' && break
    draft_save "$f" "${p##*/}"; toast info "Not committed. Your version is in ${REPLY/#$HOME/\~}"; return 1
  done
  base64 -w0 "$f" >"$TMP/b64"
  if gt_op 'Committing…' gt_op_commit "$p" "$sha" "$REF" "${F_VAL[1]// /}" "${F_VAL[0]}"; then
    toast ok "Commit $(jq -r '.commit.sha[0:8]' "$TMP/resp.json") on ${F_VAL[1]// /}"; return 0; fi
  m=$TOAST; draft_save "$f" "${p##*/}"; toast err "$m · your version is in ${REPLY/#$HOME/\~}"; return 1
}
gt_rm() {
  confirm 'DELETE FILE' "$1" "on branch $REF of $GR" '' 'It stays in the history: it can be recovered.' || return 1
  gt_json req --arg m "Delete $1" --arg b "$REF" --arg s "$2" '{message: $m, branch: $b, sha: $s}'
  uri "$1"; gt_send 'Deleting…' DELETE "/repos/$GR/contents/$REPLY" "$TMP/req.json" && toast ok 'Deleted, with its commit'
}

# ── commits, ramas y etiquetas ──────────────────────────────────────────────
gt_commits() { # ruta ('' = toda la rama)
  eval "$list_vars"
  local path=$1 pages=1 NOMARK=1 a=r EMPTY='no commits'; local -a SPEC=('COMMIT|9' 'MESSAGE|*' 'AUTHOR|18|80' 'AGE|7r') HK=('↑↓|move' 'enter|view changes' 'm|load more' 'w|web' '/|filter' 'q|back')
  while :; do
    [[ $a == r ]] && { tbl_load 'Reading commits…' fx gt_d_commits "$GR" "$REF" "$path" "$pages" || return; }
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
  local NOMARK=1 a=r EMPTY='no branches' b; local -a SPEC=('BRANCH|*' '|10' 'COMMIT|9|90' 'LAST CHANGE|*|80' 'AGE|7r') HK=('↑↓|move' 'enter|use this branch' 'c|commits' 'n|create branch' 'p|open pull request' 'd|delete' 'w|web' '/|filter' 'q|back')
  [[ $G_KIND == github ]] && SPEC=('BRANCH|*' '|10' 'COMMIT|9')
  while :; do
    [[ $a == r ]] && { tbl_load 'Reading branches…' fx gt_d_branches "$GR" || return; }
    tbl_show "${GR##*/} ▸ BRANCHES" "● $REF · ${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY; list_id; b=$REPLY
    case $a in
      ENTER|RIGHT) [[ $b ]] && { REF=$b; toast ok "Now viewing branch $b"; return; } ;;
      c) [[ $b ]] && { local REF_=$REF; REF=$b; gt_commits ''; REF=$REF_; } ;;
      n) ask 'NEW BRANCH' name '' "from ${b:-$REF}" || continue
        gt_op 'Creating branch…' gt_op_branch "${REPLY// /-}" "${b:-$REF}" && { toast ok 'Branch created'; a=r; } ;;
      p) [[ $b ]] && gt_new_pull "$b" ;;
      d|DEL) [[ $b ]] || continue
        confirm 'DELETE BRANCH' "$b" "in $GR, for everyone" '' 'Commits that only exist on this branch are lost.' || continue
        gt_op 'Deleting branch…' gt_op_branch_rm "$b" && { toast ok 'Branch deleted'; [[ $REF == "$b" ]] && REF=$(jq -r .default_branch "$TMP/repo.json"); a=r; } ;;
      w) [[ $b ]] && { uri "$b"; web "$GR/$([[ $G_KIND == github ]] && echo tree || echo src/branch)/$REPLY"; } ;;
      q|ESC|LEFT) return ;;
    esac
  done
}
gt_tags() {
  eval "$list_vars"
  local NOMARK=1 a=r EMPTY='no tags'; local -a SPEC=('TAG|*' 'COMMIT|9' 'MESSAGE|*|80' 'AGE|7r') HK=('↑↓|move' 'enter|view files' 'c|commits' '/|filter' 'q|back')
  [[ $G_KIND == github ]] && SPEC=('TAG|*' 'COMMIT|9')
  while :; do
    [[ $a == r ]] && { tbl_load 'Reading tags…' fx gt_d_tags "$GR" || return; }
    tbl_show "${GR##*/} ▸ TAGS" "${#ID[@]} "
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
  local kind=$1 st=open NOMARK=1 ROWC=gt_color a=r n rc name EMPTY='nothing here · t switches between open, closed and all'; local -a SPEC HK
  SPEC=('NO.|6' 'STATE|9' 'TITLE|*' 'LABELS|18|110' 'AUTHOR|14|90' 'COM|4r' 'TOUCHED|7r')
  [[ $kind == pulls ]] && name='PULL REQUESTS' || name=ISSUES
  HK=('↑↓|move' 'enter|open' 'n|new' 'c|comment' 'x|close/reopen' 't|open/closed/all'); [[ $kind == pulls ]] && HK+=('v|view changes' 'm|merge'); HK+=('w|web' '/|filter' 'r|reload' 'q|back')
  while :; do
    [[ $a == r ]] && { tbl_load "Reading ${name,,}…" fx gt_d_issues "$GR" "$kind" "$st" || return; [[ -e $TMP/cut ]] && toast info 'There are more: these are the most recently active'; }
    tbl_show "${GR##*/} ▸ $name" "$(case $st in open) echo open ;; closed) echo closed ;; *) echo all ;; esac) · ${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY; list_id; n=$REPLY
    case $a in
      q|ESC|LEFT) return ;;
      t) case $st in open) st=closed ;; closed) st=all ;; *) st=open ;; esac; CUR=0 a=r; continue ;;
      n) if [[ $kind == pulls ]]; then gt_new_pull "$REF"; else gt_new_issue; fi && a=r; continue ;;
    esac
    [[ $n ]] || continue
    if [[ $a == @(ENTER|RIGHT) ]]; then
      local -a PKEYS=('c|comment' 'x|close/reopen'); [[ $kind == pulls ]] && PKEYS+=('v|view changes' 'm|merge')
      PMODE=text pager "${GR##*/} ▸ #$n" 0 fx gt_v_issue "$GR" "$n"; rc=$?; PKEYS=(); ((rc == 10)) && a=$REPLY || continue
    fi
    case $a in
      c) gt_comment "$n" && a=r ;; x) gt_toggle "$n" && a=r ;; w) web "$GR/$kind/$n" ;;
      v) [[ $kind == pulls ]] && PMODE=diff pager "CHANGES ▸ #$n" 0 fx gt_v_pulldiff "$GR" "$n" ;;
      m) [[ $kind == pulls ]] && gt_merge "$n" && a=r ;;
    esac
  done
}
gt_comment() {
  gt_write comentario "comment on #$1" || return 1; local f=$REPLY m
  [[ $(tr -d '[:space:]' <"$f") ]] || { toast info 'Empty comment: nothing was posted'; return 1; }
  gt_json req --rawfile b "$f" '{body: $b}'
  gt_send 'Posting…' POST "/repos/$GR/issues/$1/comments" "$TMP/req.json" && { toast ok "Comment posted on #$1"; return 0; }
  m=$TOAST; draft_save "$f" "comment-$1.md"; toast err "$m · saved in ${REPLY/#$HOME/\~}"; return 1
}
gt_toggle() {
  local st; spin "Reading #$1…" gt_get_copy "/repos/$GR/issues/$1" || { err_text; toast err "$REPLY"; return 1; }
  jq -e '.pull_request | (.merged // .merged_at) // false' "$TMP/resp.json" >/dev/null && { toast info 'Already merged'; return 1; }
  st=$(jq -r .state "$TMP/resp.json"); [[ $st == open ]] && st=closed || st=open
  confirm "$([[ $st == closed ]] && echo CLOSE || echo REOPEN) #$1" "$(jq -r "$JQG .title | c" "$TMP/resp.json" | cut -c1-70)" || return 1
  gt_json req --arg s "$st" '{state: $s}'; gt_send 'Saving…' PATCH "/repos/$GR/issues/$1" "$TMP/req.json" && toast ok "#$1 $([[ $st == closed ]] && echo closed || echo reopened)"
}
gt_get_copy() { gt_get "$1" && cp "$BODY" "$TMP/resp.json"; }
gt_new_issue() {
  local f="$TMP/issue.md" m; : >"$f"
  local -a F_LABEL=(title description) F_VAL=('' 'in the editor') F_TYPE=(text 'in the editor,no description') F_HINT=('what it is about' '←→ change')
  form "NEW ISSUE ▸ $GR" CONTINUE || return 1
  [[ ${F_VAL[0]// /} ]] || { toast err 'The title is missing'; return 1; }
  [[ ${F_VAL[1]} == 'in the editor' ]] && { gt_write issue "${F_VAL[0]}" || return 1; }
  confirm 'POST ISSUE' "${F_VAL[0]:0:70}" "  ▸ $G_LABEL · $GR" || { draft_save "$f" issue.md; toast info "Not posted. Saved in ${REPLY/#$HOME/\~}"; return 1; }
  gt_json req --arg t "${F_VAL[0]}" --rawfile b "$f" '{title: $t, body: $b}'
  gt_send 'Posting…' POST "/repos/$GR/issues" "$TMP/req.json" && { toast ok "Issue #$(jq -r .number "$TMP/resp.json") created"; return 0; }
  m=$TOAST; draft_save "$f" issue.md; toast err "$m · saved in ${REPLY/#$HOME/\~}"; return 1
}
gt_new_pull() { # rama de origen
  local f="$TMP/pull.md" m base; : >"$f"; base=$(jq -r .default_branch "$TMP/repo.json")
  local -a F_LABEL=(title from into description) F_VAL=('' "$1" "$base" 'in the editor') F_TYPE=(text text text 'in the editor,no description') F_HINT=('what it proposes' 'branch with the changes' 'branch that receives them' '←→ change')
  form "NEW PULL REQUEST ▸ $GR" CONTINUE || return 1
  [[ ${F_VAL[0]// /} ]] || { toast err 'The title is missing'; return 1; }
  [[ ${F_VAL[1]} != "${F_VAL[2]}" ]] || { toast err 'Both branches are the same'; return 1; }
  [[ ${F_VAL[3]} == 'in the editor' ]] && { gt_write pull "${F_VAL[0]}" || return 1; }
  confirm 'OPEN PULL REQUEST' "${F_VAL[0]:0:70}" "  ${F_VAL[1]} ▸ ${F_VAL[2]}" || { draft_save "$f" pull.md; toast info "Not opened. Saved in ${REPLY/#$HOME/\~}"; return 1; }
  gt_json req --arg t "${F_VAL[0]}" --arg h "${F_VAL[1]}" --arg b "${F_VAL[2]}" --rawfile d "$f" '{title: $t, head: $h, base: $b, body: $d}'
  gt_send 'Opening…' POST "/repos/$GR/pulls" "$TMP/req.json" && { toast ok "Pull request #$(jq -r .number "$TMP/resp.json") open"; return 0; }
  m=$TOAST; draft_save "$f" pull.md; toast err "$m · saved in ${REPLY/#$HOME/\~}"; return 1
}
gt_merge() {
  popup "MERGE #$1" 'm|With a merge commit' 's|Squash into one commit' 'r|Rebase, no merge commit' || return 1
  local how; case $REPLY in m) how=merge ;; s) how=squash ;; r) how=rebase ;; esac
  confirm "MERGE #$1" "Applies the changes to $GR ($how)." 'It cannot be undone from here.' || return 1
  gt_op 'Merging…' gt_op_merge "$1" "$how" && toast ok "#$1 merged"
}

# ── releases, actions, wiki y paquetes ──────────────────────────────────────
gt_releases() {
  eval "$list_vars"
  local NOMARK=1 ROWC=gt_color a=r id rc u EMPTY='no releases'; local -a O SPEC=('VERSION|18' 'NAME|*' 'TYPE|9' 'FILES|8r' 'AGE|7r') HK=('↑↓|move' 'enter|notes' 's|download file' 'n|new' 'w|web' '/|filter' 'q|back')
  while :; do
    [[ $a == r ]] && { tbl_load 'Reading releases…' fx gt_d_releases "$GR" || return; }
    tbl_show "${GR##*/} ▸ RELEASES" "${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY; list_id; id=$REPLY
    case $a in
      q|ESC|LEFT) return ;; w) web "$GR/releases"; continue ;;
      n) gt_new_release && a=r; continue ;;
    esac
    [[ $id ]] || continue
    if [[ $a == @(ENTER|RIGHT) ]]; then local -a PKEYS=('s|download file'); PMODE=text pager "RELEASE ▸ $GR" 0 fx gt_v_release "$GR" "$id"; rc=$?; PKEYS=(); ((rc == 10)) && a=s || continue; fi
    [[ $a == s ]] || continue
    spin 'Reading files…' gt_get_copy "/repos/$GR/releases/$id" || { err_text; toast err "$REPLY"; continue; }
    mapfile -t O < <(jq -r "$JQG"' (.assets // []) | to_entries[] | "\(.key + 1)|\(.value.name | c)  \(.value.size | kb)"' "$TMP/resp.json")
    ((${#O[@]})) || { toast info 'This release has no attached files'; continue; }
    popup 'DOWNLOAD' "${O[@]}" || continue
    u=$((REPLY - 1)); id=$(jq -r --argjson i "$u" '.assets[$i].name | split("/") | last' "$TMP/resp.json")
    gt_dest "$id" 'DOWNLOAD ATTACHMENT' || continue; id=$REPLY
    if SPIN_CANCEL=1 spin 'Downloading…' fx gt_dl_asset "$u" "$id"; then toast ok "Saved to ${id/#$HOME/\~}"; else err_text; toast err "$REPLY"; fi
  done
}
gt_new_release() {
  local f="$TMP/notas.md"; : >"$f"
  local -a F_LABEL=(version name 'on branch' type notes) F_VAL=('v' '' "$REF" stable 'in the editor') F_TYPE=(text text text 'stable,pre,draft' 'in the editor,no notes') F_HINT=('the tag · v1.2.0' 'optional' 'where the tag comes from if it does not exist' '←→ change' '←→ change')
  form "NEW RELEASE ▸ $GR" CONTINUE || return 1
  [[ ${F_VAL[4]} == 'in the editor' ]] && { gt_write notes "${F_VAL[0]}" || return 1; }
  confirm 'PUBLISH RELEASE' "${F_VAL[0]} on $GR (${F_VAL[3]})" || { draft_save "$f" notas.md; toast info "Not posted. Saved in ${REPLY/#$HOME/\~}"; return 1; }
  gt_json req --arg t "${F_VAL[0]// /}" --arg n "${F_VAL[1]:-${F_VAL[0]}}" --arg c "${F_VAL[2]}" --arg k "${F_VAL[3]}" --rawfile b "$f" '{tag_name: $t, name: $n, target_commitish: $c, body: $b, draft: ($k == "draft"), prerelease: ($k == "pre")}'
  gt_send 'Posting…' POST "/repos/$GR/releases" "$TMP/req.json" && { toast ok 'Release published'; return 0; }
  local m=$TOAST; draft_save "$f" notas.md; toast err "$m · saved in ${REPLY/#$HOME/\~}"; return 1
}
gt_runs() {
  eval "$list_vars"
  local NOMARK=1 ROWC=gt_color a=r id i n rc EMPTY='no Actions runs'; local -a O JI; local -a SPEC=('NO.|6' 'STATE|9' 'TITLE|*' 'WORKFLOW|20|90' 'BRANCH|16|80' 'EVENT|12|110' 'AGE|7r') HK
  if [[ $G_KIND == github ]]; then HK=('↑↓|move' 'enter|steps' 'l|view log' 'R|run again' 'x|cancel'); else HK=('↑↓|move' 'enter|view on the web'); fi
  HK+=('w|web' 'r|reload' '/|filter' 'q|back')
  while :; do
    [[ $a == r ]] && { tbl_load 'Reading runs…' fx gt_d_runs "$GR" || return; }
    tbl_show "${GR##*/} ▸ ACTIONS" "${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY
    list_id; id=$REPLY
    case $a in q|ESC|LEFT) return ;; w) web "$GR/actions$([[ $G_KIND == github && $id ]] && echo "/runs/$id")"; continue ;; esac
    [[ $id ]] || continue
    if [[ $G_KIND != github ]]; then [[ $a == @(ENTER|RIGHT) ]] && web "$GR/actions"; continue; fi
    if [[ $a == @(ENTER|RIGHT) ]]; then local -a PKEYS=('l|view log'); PMODE=text pager "RUN ▸ $id" 0 gh_v_run "$GR" "$id"; rc=$?; PKEYS=(); ((rc == 10)) && a=l || continue; fi
    case $a in
      l) spin 'Reading jobs…' gh_d_jobs "$GR" "$id" || { err_text; toast err "$REPLY"; continue; }
        JI=() O=(); while IFS=$US read -r i n; do JI+=("$i"); O+=("${#JI[@]}|$n"); done <"$TMP/out"
        ((${#O[@]})) || { toast info 'It has no jobs yet'; continue; }
        if ((${#O[@]} > 1)); then popup 'WHICH JOB?' "${O[@]}" || continue; i=$((REPLY - 1)); else i=0; fi
        pager "LOG ▸ ${O[i]#*|}" 0 gh_v_joblog "$GR" "${JI[i]}" ;;
      R) confirm 'RUN AGAIN' "Runs $id of $GR again" || continue
        gt_send 'Requesting…' POST "/repos/$GR/actions/runs/$id/rerun" && { toast ok 'Requested: it will show up in a few seconds'; a=r; } ;;
      x) confirm 'CANCEL RUN' "Run $id of $GR" || continue
        gt_send 'Cancelling…' POST "/repos/$GR/actions/runs/$id/cancel" && { toast ok 'Cancellation requested'; a=r; } ;;
    esac
  done
}
gt_wiki() {
  [[ $G_KIND == github ]] && { web "$GR/wiki"; return; }   # GitHub no da la wiki por su API
  eval "$list_vars"
  local NOMARK=1 a=r EMPTY='the wiki has no pages'; local -a SPEC=('PAGE|*' 'AUTHOR|20|70' 'AGE|7r') HK=('↑↓|move' 'enter|read' 'w|web' '/|filter' 'q|back')
  while :; do
    [[ $a == r ]] && { tbl_load 'Reading the wiki…' fx gt_d_wiki "$GR" || return; }
    tbl_show "${GR##*/} ▸ WIKI" "${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY; list_id
    case $a in ENTER|RIGHT) [[ $REPLY ]] && PMODE=text pager "WIKI ▸ $REPLY" 0 fx gt_v_wiki "$GR" "$REPLY" ;; w) web "$GR/wiki" ;; q|ESC|LEFT) return ;; esac
  done
}
gt_packages() { # dueño
  eval "$list_vars"
  [[ ${1:-} ]] || return
  local own=$1 NOMARK=1 a=r ty n v ref EMPTY='no packages'; local -a O SPEC=('PACKAGE|*' 'VERSION|24' 'TYPE|10' 'AUTHOR|16|90' 'AGE|7r') HK=('↑↓|move' 'p|pull Docker image' 'x|pull and run' 'w|web' '/|filter' 'q|back')
  while :; do
    [[ $a == r ]] && { tbl_load "Reading packages of $own…" fx gt_d_packages "$own" || return; }
    tbl_show "PACKAGES ▸ $own" "${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY; list_id; IFS='|' read -r ty n v <<<"$REPLY"
    case $a in
      p|x|ENTER) [[ $n ]] || continue; [[ $ty == container ]] || { toast info "It is a $ty package: only Docker ones (container) can be pulled from here"; continue; }
        if [[ $v == '?' ]]; then
          spin 'Reading versions…' gh_d_pkgtags "$own" "$n" || { err_text; toast err "$REPLY"; continue; }
          O=(); while read -r v; do [[ $v =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]] && O+=("$((${#O[@]} + 1))|$v"); done <"$TMP/out"
          ((${#O[@]})) || { toast info 'It has no tagged versions'; continue; }
          popup "${n:0:40}" "${O[@]:0:60}" || continue; v=${O[REPLY - 1]#*|}
        fi
        gt_reg_of "$G_BASE" "$G_KIND"; ref="$REPLY/${own,,}/$n"; [[ $v == sha256:* ]] && ref+="@$v" || ref+=":$v"
        img_pull "$ref" && [[ $a == x ]] && img_run "$ref" ;;
      w) if [[ $G_KIND == github ]]; then web "$own?tab=packages"; else web "$own/-/packages"; fi ;; q|ESC|LEFT) return ;;
    esac
  done
}
