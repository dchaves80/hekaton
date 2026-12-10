# shellcheck shell=bash
# GitHub: las mismas funciones que gitea.sh, donde su API es distinta. Las
# pantallas son compartidas: llaman con `fx gt_algo` y, si el servidor es GitHub
# y existe gh_algo, se usa esa versión.

fx() { # función args...
  local f=$1; shift
  [[ $G_KIND == github ]] && declare -F "gh_${f#gt_}" >/dev/null && f="gh_${f#gt_}"
  "$f" "$@"
}
GH_RAW='Accept: application/vnd.github.raw+json'
GH_DIFF='Accept: application/vnd.github.diff'

gh_ping() { if [[ $G_TOK ]]; then gt_get /user; else gt_get /rate_limit; fi && jq -e 'has("login") or has("resources")' "$BODY" >/dev/null; }

# ── tablas ──────────────────────────────────────────────────────────────────
GH_REPO='[.full_name, .full_name, (if .archived then "archivado" elif .private then "privado" elif .fork then "fork" else "público" end),
  .open_issues_count, (.stargazers_count | if . >= 1000 then "\(. / 100 | floor / 10)k" else . end), (.pushed_at | ago), (.language // ""), (.description // "" | c | sub("^ +"; ""))] | f'
gh_d_repos() {
  [[ $G_TOK ]] || { echo 'sin cuenta no hay repos propios: con b buscás entre los públicos' >&2; return 1; }
  gt_pages '/user/repos?sort=pushed&affiliation=owner,collaborator,organization_member' ".[] | $GH_REPO" 20
}
gh_d_search() { gt_pages "/search/repositories?q=$(jq -rn --arg q "$1" '$q | @uri')" ".items[] | $GH_REPO" 1; }
gh_d_repo() { # repo: la ficha se guarda con los nombres que usa Gitea
  local prs='null'
  gt_get "/repos/$1" || return 1
  cp "$BODY" "$TMP/gh.json"
  gt_get "/repos/$1/languages" 2>/dev/null && cp "$BODY" "$TMP/lang.json" || echo '{}' >"$TMP/lang.json"
  # issues y PRs vienen sumados: se piden los PRs de a uno y se lee la última página
  if [[ $G_TOK ]] && gt_get "/repos/$1/pulls?state=open&per_page=1" 2>/dev/null; then
    prs=$(grep -i '^link:' "$HEAD" | grep -oE '[?&]page=[0-9]+>; rel="last"' | grep -oE '[0-9]+' | head -1); [[ $prs ]] || prs=$(jq length "$BODY")
  fi
  jq --argjson p "$prs" '. + {stars_count: .stargazers_count, updated_at: .pushed_at, empty: false, release_counter: "?",
    open_pr_counter: ($p // "?"), open_issues_count: (if $p == null then "\(.open_issues_count) con PRs" else .open_issues_count - $p end)}' "$TMP/gh.json" >"$TMP/repo.json"
}
gh_d_tree() { # repo ref: GitHub lo manda en una sola respuesta
  ref_uri "$2"; gt_get "/repos/$1/git/trees/$REPLY?recursive=1" || return 1
  jq -r "$JQG"' .tree[]? | select(.type == "blob") | ["file|\(.sha)|\(.size // 0)|\(.path)", .path, (.size | kb)] | f' "$BODY"
  jq -e .truncated "$BODY" >/dev/null && echo "${US}… el repositorio es enorme y GitHub cortó la lista acá" || return 0
}
gh_d_commits() { # repo ref ruta páginas
  local q; ref_uri "$2"; q="sha=$REPLY"; [[ $3 ]] && { ref_uri "$3"; q+="&path=$REPLY"; }
  gt_pages "/repos/$1/commits?$q" '.[] | [.sha, .sha[0:8], (.commit.message | split("\n")[0]), (.author.login // .commit.author.name), (.commit.author.date | ago)] | f' "$4"
}
gh_d_branches() { gt_pages "/repos/$1/branches" '.[] | [.name, .name, (if .protected then "protegida" else "" end), .commit.sha[0:8]] | f' 5; }
gh_d_tags() { gt_pages "/repos/$1/tags" '.[] | [.name, .name, .commit.sha[0:8]] | f' 5; }
gh_d_releases() { gt_pages "/repos/$1/releases" '.[] | [.id, .tag_name, (.name // ""), (if .draft then "borrador" elif .prerelease then "previa" else "estable" end), (.assets | length), (.published_at | ago)] | f' 3; }
gh_d_issues() { # repo issues|pulls estado
  if [[ $2 == pulls ]]; then
    gt_pages "/repos/$1/pulls?sort=updated&direction=desc&state=$3" '.[] | [.number, "#\(.number)", (if .merged_at then "fusionado" elif .state == "open" then "abierto" else "cerrado" end), .title, ([.labels[]?.name] | join(" ")), .user.login, "", (.updated_at | ago)] | f' 3
  else # /issues también trae los PRs: se separan acá
    gt_pages "/repos/$1/issues?sort=updated&direction=desc&state=$3" '.[] | select(.pull_request | not) | [.number, "#\(.number)", (if .state == "open" then "abierto" else "cerrado" end), .title, ([.labels[]?.name] | join(" ")), .user.login, .comments, (.updated_at | ago)] | f' 5
  fi
}
gh_d_runs() { gt_pages "/repos/$1/actions/runs" '.workflow_runs[]? | [.id, "#\(.run_number)", (.conclusion // .status | {in_progress: "running", queued: "waiting", pending: "waiting", requested: "waiting", action_required: "waiting"}[.] // .), .display_title, .name, .head_branch, .event, (.created_at | ago)] | f' 1; }
gh_pkg_base() { # dueño: REPLY = ruta de sus paquetes; una organización y una persona van por lados distintos
  uri "$1"; local o=$REPLY
  gt_get "/users/$o" || return 1
  [[ $(jq -r .type "$BODY") == Organization ]] && REPLY="/orgs/$o/packages" || REPLY="/users/$o/packages"
}
gh_d_packages() { # dueño: solo imágenes, que es lo que se puede usar desde acá
  gh_pkg_base "$1" || return 1
  gt_pages "$REPLY?package_type=container" '.[] | ["container|\(.name)|?", .name, "\(.version_count // "varias") versiones", .package_type, .owner.login, (.updated_at | ago)] | f' 5
}
gh_d_pkgtags() { # dueño paquete: etiquetas, de la más nueva a la más vieja
  local n; gh_pkg_base "$1" || return 1; n=$(jq -rn --arg n "$2" '$n | @uri')
  gt_pages "$REPLY/container/$n/versions" '.[] | .metadata.container.tags[]?' 2
}

# ── textos ──────────────────────────────────────────────────────────────────
gh_v_file() { # repo ref ruta
  local p; uri "$3"; p=$REPLY; ref_uri "$2"; G_ACCEPT=$GH_RAW gt_get "/repos/$1/contents/$p?ref=$REPLY" || return 1
  gt_print_body
}
gh_v_readme() {
  ref_uri "$2"; G_ACCEPT=$GH_RAW gt_http GET "/repos/$1/readme?ref=$REPLY" || return 1
  [[ $HTTP == 404 ]] && { echo 'este repositorio no tiene README'; return 0; }
  [[ $HTTP == 200 ]] || { gt_fail; return 1; }
  gt_print_body
}
gh_v_commit() { # repo sha
  gt_get "/repos/$1/commits/$2" || return 1
  jq -r "$JQG"' "commit \(.sha)", "autor  \(.commit.author.name)  \(.commit.author.date | dia)", "\(.stats.total // 0) líneas: \(.stats.additions // 0) agregadas, \(.stats.deletions // 0) quitadas", "", (.commit.message | split("\n")[] | "    " + .), ""' "$BODY"
  G_ACCEPT=$GH_DIFF gt_get "/repos/$1/commits/$2" && cat "$BODY"
}
gh_v_pulldiff() { G_ACCEPT=$GH_DIFF gt_get "/repos/$1/pulls/$2" && cat "$BODY"; }
gh_v_issue() { # repo número
  local pr=''
  gt_get "/repos/$1/issues/$2" || return 1
  jq -e .pull_request "$BODY" >/dev/null && pr=1
  jq -r "$JQG"' "## #\(.number) \(.title | c)", "· \(if .pull_request.merged_at then "fusionado" elif .state == "open" then "abierto" else "cerrado" end) · \(.user.login) · \(.created_at | dia)",
    (if (.labels // []) != [] then "· etiquetas: \([.labels[].name] | join(", "))" else empty end), (if (.assignees // []) != [] then "· asignado a: \([.assignees[].login] | join(", "))" else empty end),
    (if .milestone then "· hito: \(.milestone.title)" else empty end), "", ((.body // "" | nota) | if . == "" then "(sin descripción)" else . end), ""' "$BODY"
  if [[ $pr ]]; then
    gt_get "/repos/$1/pulls/$2" && jq -r '"## Cambios", "· de \(.head.label) hacia \(.base.label)", "· \(.changed_files // 0) archivos, +\(.additions // 0) -\(.deletions // 0)",
      "· \(if .merged then "ya fusionado" elif .mergeable == null then "GitHub todavía está revisando si hay conflictos: r recarga" elif .mergeable then "se puede fusionar sin conflictos" else "tiene conflictos" end)", ""' "$BODY"
    gt_pages "/repos/$1/pulls/$2/reviews" '.[] | select((.body // "") != "" or .state != "COMMENTED") | "## revisión de \(.user.login) · \({APPROVED: "aprobado", CHANGES_REQUESTED: "pide cambios", DISMISSED: "descartada"}[.state] // "comentario")", "", (.body // ""), ""' 1
  fi
  gt_pages "/repos/$1/issues/$2/comments" '.[] | "## \(.user.login) · \(.created_at | dia)", "", .body, ""' 3
}
gh_v_run() { # repo id: trabajos y pasos
  gt_get "/repos/$1/actions/runs/$2" || return 1
  jq -r "$JQG"' "## \(.display_title | c)", "· \(.name) #\(.run_number) · \(.conclusion // .status) · \(.event) en \(.head_branch) · \(.created_at | dia)", ""' "$BODY"
  gt_get "/repos/$1/actions/runs/$2/jobs?per_page=100" || return 1
  jq -r 'def m: if . == "success" then "✓" elif . == "failure" then "✗" elif . == "skipped" then "○" else "●" end;
    .jobs[] | "## \((.conclusion // .status) | m) \(.name)", "", (.steps[]? | "   \((.conclusion // .status) | m) \(.name)"), ""' "$BODY"
}
gh_d_jobs() { gt_get "/repos/$1/actions/runs/$2/jobs?per_page=100" && jq -r "$JQG"' .jobs[] | "\(.id)\u001f\(.name | c)  (\(.conclusion // .status))"' "$BODY"; }
# el registro de un trabajo: se le saca la fecha que GitHub pone en cada línea
gh_v_joblog() { gt_get "/repos/$1/actions/jobs/$2/logs" && sed -E 's/^\xEF\xBB\xBF//; s/^[0-9-]{10}T[0-9:.]+Z //; s/^##\[(group|section|command)\]/## /; s/^##\[error\]/error: /; s/^##\[warning\]/warning: /; /^##\[endgroup\]/d' "$BODY"; }

# ── descargas y cambios ─────────────────────────────────────────────────────
gh_dl_file() { local p; uri "$3"; p=$REPLY; ref_uri "$2"; G_ACCEPT=$GH_RAW gt_get "/repos/$1/contents/$p?ref=$REPLY" && cp "$BODY" "$4"; }
gh_dl_asset() { # índice destino, sobre $TMP/resp.json
  # GitHub redirige al archivo en otro dominio: curl no le pasa el token
  G_ACCEPT='Accept: application/octet-stream' G_MAX=1800 gt_get "/repos/$GR/releases/assets/$(jq -r --argjson i "$1" '.assets[$i].id' "$TMP/resp.json")" && mv "$BODY" "$2"
}
gh_op_branch() { # nombre desde
  ref_uri "$2"; gt_get "/repos/$GR/commits/$REPLY" || return 1
  jq --arg n "refs/heads/$1" '{ref: $n, sha: .sha}' "$BODY" >"$TMP/ref.json"
  gt_req POST "/repos/$GR/git/refs" "$TMP/ref.json"
}
gh_op_branch_rm() { uri "$1"; gt_req DELETE "/repos/$GR/git/refs/heads/$REPLY"; }
gh_op_commit() { # ruta sha rama rama_nueva mensaje (contenido en $TMP/b64)
  local b=$3; if [[ $4 && $4 != "$3" ]]; then gh_op_branch "$4" "$3" || return 1; b=$4; fi
  jq -n --rawfile c "$TMP/b64" --arg m "$5" --arg b "$b" --arg s "$2" '{message: $m, content: $c, branch: $b} + (if $s != "" then {sha: $s} else {} end)' >"$TMP/req.json"
  uri "$1"; gt_send_job PUT "/repos/$GR/contents/$REPLY" "$TMP/req.json"
}
gh_op_merge() { jq -n --arg d "$2" '{merge_method: $d}' >"$TMP/req.json"; gt_req PUT "/repos/$GR/pulls/$1/merge" "$TMP/req.json"; }

# ── iniciar sesión ──────────────────────────────────────────────────────────
gh_add() {
  local how tok='' u=''; local -a O=()
  if command -v gh >/dev/null; then
    tok=$(gh auth token --hostname github.com 2>/dev/null)
    [[ $tok ]] && O+=('s|Usar la sesión que ya tenés en gh') || O+=('n|Iniciar sesión en el navegador')
  fi
  O+=('t|Pegar un token' 'p|Sin cuenta: solo repos públicos' 'e|GitHub Enterprise')
  popup 'CONECTAR GITHUB' "${O[@]}" || return 1; how=$REPLY
  case $how in
    e) gt_add github; return ;;
    p) tok='' ;;
    n) # workflow: editar archivos de Actions · write:packages: subir imágenes a ghcr.io
      PAUSE=0 outside 'INICIAR SESIÓN EN GITHUB' gh auth login --hostname github.com --git-protocol https --skip-ssh-key --web --scopes workflow,write:packages || { toast err 'No se completó el inicio de sesión'; return 1; }
      tok=$(gh auth token --hostname github.com 2>/dev/null); [[ $tok ]] || { toast err 'gh no entregó el token'; return 1; } ;;
    t) local -a F_LABEL=(token) F_VAL=('') F_TYPE=(secret) F_HINT=("$(gt_hint_tok github)")
      form 'TOKEN DE GITHUB' CONECTAR || return 1; tok=${F_VAL[0]// /}; [[ $tok ]] || { toast err 'Falta el token'; return 1; } ;;
  esac
  gt_register GitHub https://github.com "$u" "$tok" github
}
