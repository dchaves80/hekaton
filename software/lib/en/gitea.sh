# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/gitea.sh: no editar a mano
# Servidores de repositorios: cuentas, llamadas HTTP y git con credenciales, más
# la API de Gitea. Lo que en GitHub es distinto está en github.sh.
# Las pantallas dejan el servidor actual en G_KIND, G_BASE, G_API, G_USER y G_TOK.

G_KIND=gitea G_BASE='' G_API='' G_USER='' G_TOK=''
G_ACCEPT='' G_MAX=120     # cabecera Accept y segundos máximos del próximo pedido

# Deja G_NAME G_URL G_USR con los servidores configurados
gt_load() {
  local n u w k; G_NAME=() G_URL=() G_USR=() G_KND=()   # .gitea guarda los dos tipos; sin kind es Gitea
  while IFS=$US read -r n u w k; do G_NAME+=("$n"); G_URL+=("$u"); G_USR+=("$w"); G_KND+=("$k"); done \
    < <(jq -r '.gitea[]? | [.name, .url, .user // "", .kind // "gitea"] | join("\u001f")' "$CONF")
}
# La clave lleva prefijo: el mismo servidor puede ser también registry de Docker
gt_key() { REPLY="gitea+$1"; }
gt_use() { # índice
  local -a G_NAME G_URL G_USR G_KND; gt_load
  G_BASE=${G_URL[$1]} G_USER=${G_USR[$1]} G_TOK='' G_LABEL=${G_NAME[$1]} G_KIND=${G_KND[$1]}
  gt_api_of "$G_BASE" "$G_KIND"; G_API=$REPLY
  gt_key "$G_BASE"; cred_get "$REPLY" "$G_USER" && G_TOK=$REPLY
  return 0
}

gt_api_of() { # url tipo: REPLY = raíz de la API
  if [[ $2 != github ]]; then REPLY="$1/api/v1"; return; fi
  host_of "$1"
  case $REPLY in github.com) REPLY=https://api.github.com ;; *.ghe.com) REPLY="https://api.$REPLY" ;; *) REPLY="$1/api/v3" ;; esac
}
gt_reg_of() { # url tipo: REPLY = servidor de imágenes de Docker que le corresponde
  host_of "$1"; [[ $2 == github ]] || return 0
  [[ $REPLY == github.com ]] && REPLY=ghcr.io || REPLY="containers.$REPLY"
}

# ── HTTP ────────────────────────────────────────────────────────────────────
gt_http() { # método ruta [archivo json]
  local cfg; local -a red=(); job_files
  cq "$G_API$2"; cfg="url = $REPLY"$'\n'"request = \"$1\""$'\n'
  [[ $G_TOK ]] && { cq "Authorization: token $G_TOK"; cfg+="header = $REPLY"$'\n'; }
  [[ $G_KIND == github ]] && cfg+='header = "X-GitHub-Api-Version: 2022-11-28"'$'\n'
  [[ $G_ACCEPT ]] && { cq "$G_ACCEPT"; cfg+="header = $REPLY"$'\n'; }
  if [[ ${3:-} ]]; then cq "@$3"; cfg+="data-binary = $REPLY"$'\n''header = "Content-Type: application/json"'$'\n'; fi
  [[ $1 == GET ]] && red=(-L --max-redirs 3)
  [[ $G_BASE == https://* ]] && red+=(--proto-redir '=https')
  HTTP=$(curl -sS --connect-timeout 8 --max-time "$G_MAX" --proto '=http,https' "${red[@]}" \
    -K - -D "$HEAD" -o "$BODY" -w '%{http_code}' <<<"$cfg" 2>"$CERR") && { [[ -e $BODY ]] || : >"$BODY"; return 0; }
  sed 's/^curl: ([0-9]*) //' "$CERR" >&2; return 1
}
gt_fail() {
  local m t; m=$(jq -r '[.message // empty, (.errors[]? | if type == "string" then . else .message // "\(.field // "") \(.code // "")" end)] | join(" · ")' "$BODY" 2>/dev/null | head -c 300 | tr '\n' ' ')
  if [[ $G_KIND == github && $HTTP == @(403|429) && ${m,,} == *'rate limit'* ]]; then
    t=$(grep -i '^x-ratelimit-reset:' "$HEAD" | tail -1 | tr -dc 0-9); [[ $t ]] && printf -v t '%(%H:%M)T' "$t"
    echo "GitHub: request quota used up${t:+, back at $t}$([[ $G_TOK ]] || echo ' · with an account you get 5000 per hour')" >&2; return 1
  fi
  if [[ $HTTP == 403 ]] && grep -qi '^x-github-sso:' "$HEAD"; then echo 'that organization requires SSO authorization for your token: do it on GitHub, in the token list' >&2; return 1; fi
  [[ ${m,,} == *'repository is empty'* ]] && { echo 'the repository is empty: no commits yet' >&2; return 1; }
  [[ $HTTP == @(409|422) && $m == *'does not match'* ]] && { echo 'someone else changed this file while you were editing: reload and apply your changes again' >&2; return 1; }
  case $HTTP in
    401) echo '401: the token is invalid or has expired' ;;
    403) if [[ $m =~ 'at least '([a-z:_]+)' scope' ]]; then echo "your token is missing the ${BASH_REMATCH[1]} permission"; elif [[ $m =~ required=\[([^]]*)\] ]]; then echo "your token is missing the ${BASH_REMATCH[1]} permission (chosen when you create it in Gitea)"; elif [[ $m == *'not accessible by'* ]]; then echo 'your token is not allowed to do this: change it on GitHub, in the token settings'; else echo "403: not allowed. $m"; fi ;;
    404) echo '404: it does not exist, or your token cannot see it' ;;
    *) echo "$HTTP: ${m:-the server gave no details}" ;;
  esac >&2
  return 1
}
gt_req() { gt_http "$@" || return 1; [[ $HTTP == 2?? ]] || { gt_fail; return 1; }; }
gt_get() { gt_req GET "$1"; }

uri() { REPLY=$(jq -rn --arg p "$1" '$p | split("/") | map(@uri) | join("/")'); }

JQG='def c: if . == null then "" else tostring | gsub("[^ -~ -˿‐-‧←-↓▸◆]"; "") end;
def f: map(c) | join("\u001f");
def ts: capture("^(?<a>[0-9-]+T[0-9:]+)([.][0-9]+)?(?<z>Z|[+-][0-9:]+)$") |
  ((.a + "Z") | fromdateiso8601) - (if .z == "Z" then 0 else (((.z[1:3] | tonumber) * 3600 + (.z[4:6] | tonumber) * 60) * (if .z[0:1] == "-" then -1 else 1 end)) end);
def ago: if (. // "") == "" or (. | startswith("0001")) then "" else ((now - ts) as $s |
  if $s < 3600 then "\($s / 60 | floor)min" elif $s < 86400 then "\($s / 3600 | floor)h" elif $s < 2592000 then "\($s / 86400 | floor)d"
  elif $s < 31536000 then "\($s / 2592000 | floor)mo" else "\($s / 31536000 | floor)y" end) end;
def nota: gsub("<!--[\\s\\S]*?-->"; "") | gsub("^\\s+"; "");
def dia: (. // "")[0:16] | sub("T"; " ");
def kb: if . == null then "" elif . < 1000 then "\(.) B" elif . < 1e6 then "\(. / 100 | floor / 10) KB" else "\(. / 1e5 | floor / 10) MB" end;'

# gt_pages ruta filtro [máx páginas]: junta todas las páginas
gt_pages() {
  local p=$1 f=$2 max=${3:-20} i n seen=0 total sep='?' size='limit=50'; [[ $p == *\?* ]] && sep='&'
  [[ $G_KIND == github ]] && size='per_page=100'
  rm -f "$TMP/cut"
  for ((i = 1; i <= max; i++)); do
    gt_get "$p${sep}$size&page=$i" || return 1
    jq -r "$JQG $f" "$BODY" || { echo 'unexpected response from the server' >&2; return 1; }
    if [[ $G_KIND == github ]]; then grep -i '^link:' "$HEAD" | grep -q 'rel="next"' || break; continue; fi
    n=$(jq 'if type == "array" then length else (.data // .workflow_runs // .entries // [] | length) end' "$BODY")
    total=$(grep -i '^x-total-count:' "$HEAD" | tail -1 | tr -dc 0-9); seen=$((seen + n))
    ((n == 0)) && break
    if [[ $total ]]; then ((seen >= total)) && break; else ((n < 50)) && break; fi
  done
  ((i > max)) && : >"$TMP/cut"   # quedaron páginas sin traer
  return 0
}
# gt_json salida args-de-jq...: arma el cuerpo de un pedido
gt_json() { local o=$1; shift; jq -n "$@" >"$TMP/$o.json"; }
gt_send() { # mensaje método ruta [json]: con espera animada; deja la respuesta en $TMP/resp.json
  local m=$1; shift
  if spin "$m" gt_send_job "$@"; then return 0; fi
  err_text; toast err "$REPLY"; return 1
}
gt_send_job() { gt_req "$@" && cp "$BODY" "$TMP/resp.json"; }

# ── datos para las tablas ───────────────────────────────────────────────────
gt_d_repos() { gt_pages /repos/search?sort=updated\&order=desc '.data[] | [.full_name, .full_name,
  (if .archived then "archived" elif .private then "private" elif .fork then "fork" else "public" end),
  .open_issues_count, .open_pr_counter, (.updated_at | ago), (.language // ""), (.description // "" | c | sub("^ +"; ""))] | f' 40; }
gt_d_repo() { # repo: ficha en $TMP/repo.json y lenguajes en $TMP/lang.json
  gt_get "/repos/$1" || return 1; cp "$BODY" "$TMP/repo.json"
  gt_get "/repos/$1/languages" 2>/dev/null && cp "$BODY" "$TMP/lang.json" || echo '{}' >"$TMP/lang.json"
}
gt_d_files() { # repo ref ruta
  local p r; uri "$3"; p=$REPLY; uri "$2"; r=${REPLY//\//%2F}
  gt_get "/repos/$1/contents${p:+/$p}?ref=$r" || return 1
  jq -r "$JQG"' (if type == "array" then . else [.] end) | sort_by((if .type == "dir" then 0 else 1 end), (.name | ascii_downcase)) | .[] |
    ["\(.type)|\(.sha)|\(.size // 0)|\(.path)", (if .type == "dir" then "▸ \(.name)/" elif .type == "submodule" then "◆ \(.name)" elif .type == "symlink" then "→ \(.name)" else "  \(.name)" end),
     (if .type == "file" then (.size | kb) else "" end), (.last_committer_date | ago)] | f' "$BODY"
}
gt_d_tree() { # repo ref: todos los archivos, de una
  local i r n seen=0; uri "$2"; r=${REPLY//\//%2F}
  for ((i = 1; i <= 30; i++)); do
    gt_get "/repos/$1/git/trees/$r?recursive=true&per_page=1000&page=$i" || return 1
    jq -r "$JQG"' .tree[]? | select(.type == "blob") | ["file|\(.sha)|\(.size // 0)|\(.path)", .path, (.size | kb)] | f' "$BODY"
    n=$(jq '.tree | length' "$BODY"); seen=$((seen + n)); ((n == 0 || seen >= $(jq '.total_count // 0' "$BODY"))) && break
  done
  return 0
}
gt_d_commits() { # repo ref ruta páginas
  local q; uri "$2"; q="sha=${REPLY//\//%2F}&stat=false&verification=false&files=false"
  [[ $3 ]] && { uri "$3"; q+="&path=${REPLY//\//%2F}"; }
  gt_pages "/repos/$1/commits?$q" '.[] | [.sha, .sha[0:8], (.commit.message | split("\n")[0]), (.author.login // .commit.author.name), (.commit.author.date | ago)] | f' "$4"
}
gt_d_branches() { gt_pages "/repos/$1/branches" '.[] | [.name, .name, (if .protected then "protected" else "" end), .commit.id[0:8], (.commit.message | split("\n")[0]), (.commit.timestamp | ago)] | f'; }
gt_d_tags() { gt_pages "/repos/$1/tags" '.[] | [.name, .name, .commit.sha[0:8], (.message | split("\n")[0]), (.commit.created | ago)] | f'; }
gt_d_releases() { gt_pages "/repos/$1/releases" '.[] | [.id, .tag_name, .name, (if .draft then "draft" elif .prerelease then "pre" else "stable" end), (.assets | length), (.published_at | ago)] | f'; }
gt_d_issues() { # repo issues|pulls estado
  gt_pages "/repos/$1/issues?type=$2&state=$3" '.[] | [.number, "#\(.number)", (if .pull_request.merged then "merged" elif .state == "open" then "open" else "closed" end), .title, ([.labels[]?.name] | join(" ")), .user.login, .comments, (.updated_at | ago)] | f' 10
}
gt_d_runs() { gt_pages "/repos/$1/actions/tasks" '.workflow_runs[]? | [.id, "#\(.run_number)", .status, .display_title, .name, .head_branch, .event, (.created_at | ago)] | f' 4; }
gt_d_wiki() { gt_pages "/repos/$1/wiki/pages" '.[] | [.sub_url, .title, .last_commit.author.name, (.last_commit.author.date | ago)] | f'; }
gt_d_packages() { # dueño
  uri "$1"; gt_pages "/packages/$REPLY" '.[] | ["\(.type)|\(.name)|\(.version)", .name, .version, .type, .creator.login, (.created_at | ago)] | f'
}

# ── textos para el visor ────────────────────────────────────────────────────
gt_v_file() { # repo ref ruta
  local p r; uri "$3"; p=$REPLY; uri "$2"; r=${REPLY//\//%2F}
  gt_get "/repos/$1/media/$p?ref=$r" || return 1
  gt_print_body
}
gt_print_body() { # el archivo bajado, si es texto
  [[ -s $BODY ]] || return 0
  LC_ALL=C grep -qI . "$BODY" || { human "$(stat -c %s "$BODY")"; echo "binary file ($REPLY): press s to download it"; return 0; }
  cat "$BODY"
}
gt_v_readme() { # repo ref
  local n; uri "$2"; gt_get "/repos/$1/contents?ref=${REPLY//\//%2F}" || return 1
  n=$(jq -r '[.[] | select(.type == "file" and (.name | test("^readme([.](md|txt|rst|org))?$"; "i"))) | .name][0] // ""' "$BODY")
  [[ $n ]] && gt_v_file "$1" "$2" "$n" || echo 'this repository has no README'
}
gt_v_commit() { # repo sha
  gt_get "/repos/$1/git/commits/$2?stat=true&verification=false&files=false" || return 1
  jq -r "$JQG"' "commit \(.sha)", "author  \(.commit.author.name)  \(.commit.author.date | dia)", "\(.stats.total // 0) lines: \(.stats.additions // 0) added, \(.stats.deletions // 0) removed", "", (.commit.message | split("\n")[] | "    " + .), ""' "$BODY"
  gt_get "/repos/$1/git/commits/$2.diff" && cat "$BODY"
}
gt_v_pulldiff() { gt_get "/repos/$1/pulls/$2.diff" && cat "$BODY"; }
gt_v_issue() { # repo número
  gt_get "/repos/$1/issues/$2" || return 1
  jq -r "$JQG"' "## #\(.number) \(.title | c)", "· \(if .pull_request.merged then "merged" elif .state == "open" then "open" else "closed" end) · \(.user.login) · \(.created_at | dia)",
    (if (.labels // []) != [] then "· labels: \([.labels[].name] | join(", "))" else empty end), (if (.assignees // []) != [] then "· assigned to: \([.assignees[].login] | join(", "))" else empty end),
    (if .milestone then "· milestone: \(.milestone.title)" else empty end), "", ((.body // "" | nota) | if . == "" then "(no description)" else . end), ""' "$BODY"
  if jq -e .pull_request "$BODY" >/dev/null; then
    gt_get "/repos/$1/pulls/$2" && jq -r '"## Changes", "· from \(.head.label) to \(.base.label)", "· \(.changed_files // 0) files, +\(.additions // 0) -\(.deletions // 0)", "· \(if .merged then "already merged" elif .mergeable then "can be merged without conflicts" else "has conflicts or is still being checked" end)", ""' "$BODY"
  fi
  gt_pages "/repos/$1/issues/$2/comments" '.[] | "## \(.user.login) · \(.created_at | dia)", "", .body, ""' 4
}
gt_v_release() { # repo id
  gt_get "/repos/$1/releases/$2" || return 1
  jq -r "$JQG"' "## \(.name | c) (\(.tag_name))", "· \(.author.login) · \(.published_at | dia) · on \(.target_commitish)", "", (if (.body // "") == "" then "(no notes)" else .body end), "",
    (if (.assets // []) != [] then "## Files", "", (.assets[] | "\(.name)   \(.size | kb)   \(.download_count) downloads") else empty end)' "$BODY"
}
gt_v_wiki() { gt_get "/repos/$1/wiki/page/$2" && jq -r '.content_base64 | @base64d' "$BODY"; }

# ── descargas ───────────────────────────────────────────────────────────────
gt_dl_file() { uri "$3"; local p=$REPLY; uri "$2"; gt_get "/repos/$1/media/$p?ref=${REPLY//\//%2F}" && cp "$BODY" "$4"; }
gt_dl_web() { # ruta-web destino: adjuntos de releases, siempre del servidor configurado
  local cfg; cq "$G_BASE$1"; cfg="url = $REPLY"$'\n'; [[ $G_TOK ]] && { cq "Authorization: token $G_TOK"; cfg+="header = $REPLY"$'\n'; }
  curl -fsS -L --max-redirs 3 --proto '=http,https' --connect-timeout 8 --max-time 1800 -K - -o "$2.parcial" <<<"$cfg" && mv "$2.parcial" "$2" || { rm -f "$2.parcial"; return 1; }
}

gt_dl_asset() { # índice destino, sobre $TMP/resp.json
  # el servidor puede anunciar otro dominio: se usa solo la ruta, contra el configurado
  local u; u=$(jq -r --argjson i "$1" '.assets[$i].browser_download_url' "$TMP/resp.json"); u=${u#*://}; gt_dl_web "/${u#*/}" "$2"
}

# ── cambios ─────────────────────────────────────────────────────────────────
gt_op_branch() { jq -n --arg n "$1" --arg o "$2" '{new_branch_name: $n, old_ref_name: $o}' >"$TMP/req.json"; gt_req POST "/repos/$GR/branches" "$TMP/req.json"; }
gt_op_branch_rm() { uri "$1"; gt_req DELETE "/repos/$GR/branches/$REPLY"; }
gt_op_commit() { # ruta sha rama rama_nueva mensaje (contenido en $TMP/b64)
  jq -n --rawfile c "$TMP/b64" --arg m "$5" --arg b "$3" --arg n "$4" --arg s "$2" \
    '{content: $c, message: $m, branch: $b} + (if $n != $b and $n != "" then {new_branch: $n} else {} end) + (if $s != "" then {sha: $s} else {} end)' >"$TMP/req.json"
  uri "$1"; gt_send_job "$([[ $2 ]] && echo PUT || echo POST)" "/repos/$GR/contents/$REPLY" "$TMP/req.json"
}
gt_op_merge() { jq -n --arg d "$2" '{Do: $d}' >"$TMP/req.json"; gt_req POST "/repos/$GR/pulls/$1/merge" "$TMP/req.json"; }
gt_op() { # mensaje operación args...: con espera animada y aviso si falla
  local m=$1; shift; spin "$m" fx "$@" && return 0
  err_text; toast err "$REPLY"; return 1
}

# ── git ─────────────────────────────────────────────────────────────────────
# El token viaja por variable de entorno y solo se le entrega a G_BASE: si el repo
# apunta a otro servidor (submódulos, redirecciones), ese no lo recibe.
gt_git() {
  # shellcheck disable=SC2016
  HEK_U=$G_USER HEK_T=$G_TOK GIT_TERMINAL_PROMPT=0 git -c credential.helper= ${G_TOK:+-c "credential.$G_BASE.helper=!f() { test \"\$1\" = get && echo \"username=\$HEK_U\" && echo \"password=\$HEK_T\"; }; f"} "$@"
}
# Deja el clon listo para usar git por fuera: lee el token del llavero cada vez.
gt_git_setup() { # carpeta
  gt_key "$G_BASE"; cred_where "$REPLY" "$G_USER"; [[ $REPLY == keyring && $G_USER =~ ^[A-Za-z0-9._-]+$ ]] || return 1
  git -C "$1" config "credential.$G_BASE.helper" ''
  git -C "$1" config --add "credential.$G_BASE.helper" "!f() { test \"\$1\" = get && echo username=$G_USER && echo \"password=\$(secret-tool lookup service hekaton registry 'gitea+$G_BASE' user $G_USER)\"; }; f"
}
clone_path() { REPLY=$(jq -r --arg k "$G_BASE $1" '.clones[$k] // ""' "$CONF"); [[ $REPLY && -d $REPLY/.git ]]; }
clone_note() { conf_edit '.clones[$k] = $p | .clone_dir = $d' --arg k "$G_BASE $1" --arg p "$2" --arg d "$(dirname "$2")"; }
