# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/nginx_ui.sh: no editar a mano
# Pantallas de nginx: namespaces, dominios, destinos, formulario de un dominio e historial.

NG_POLL=0 NG_T=-99 NG_TC=-99 NG_PARADO=0 NG_ERR='' NG_QUE=''
# $st: estado de los destinos y certificados, lo deja ng_poll
JQN='($st | split("\n") | map(split(" "))) as $w | ([$w[] | select(.[0] == "T") | {key: .[1], value: .[2]}] | from_entries) as $T
  | ([$w[] | select(.[0] == "C") | {key: .[1], value: {d: (.[2] | tonumber), ok: (.[3] == "ok")}}] | from_entries) as $C | .fichas as $fi | def us: "\u001f"; def f: map(if . == null then "" else tostring end) | join(us);
  def dest: [.rutas[] | .d // empty | select(. != "")] | unique; def caidos: dest | map(select($T[.] == "0")); def cert: [.doms[] | $C[sub("^\\*"; "prueba")] // empty];
  def dias: cert | map(.d) | min;
  def pend: .hecho and ($fi[.f].https == "le") and (.ssl | not);
  def estado: if .off then "off" elif (dest | length > 0) and (caidos | length) == (dest | length) then "target down" elif caidos != [] then "\(caidos | length) of \(dest | length) down"
    elif pend then "no certificate" elif .ssl and (cert | any(.d < 0)) then "cert. expired" elif .ssl and (cert | any(.ok | not)) then "cert. mismatch" elif .ssl and (cert != []) and dias < 15 then "expires soon"
    elif any(dest[]; $T[.] == null) then "···" else "running" end;
  def grave: estado as $e | if $e == "off" or $e == "running" or $e == "···" then 0 elif $e == "expires soon" then 1 else 2 end;
  def https: if .ssl | not then "no" elif cert == [] then "yes" elif dias < 0 then "expired" else "\(dias) days" end;
  def propia($s): .t == "return" and ([.v | scan("https?://([^/$]+)") | .[0]][0] as $h | $h != null and ($s.doms | index($h)) != null);
  def ir: . as $s | [.rutas[] | select(propia($s) | not)] | (if . == [] then $s.rutas else . end) | map(.r + (if .t == "proxy" then " ▸ " + (.v | sub("^https?://"; "") | if $s.ns != "" and startswith($s.ns + "_") then .[($s.ns | length) + 1:] else . end | sub("/$"; "")) elif .t == "return" then " ↪ " + (.v | split(" ") | if (.[1] // "") | test("^(https?:|/|\\$)") then .[1] | sub("\\$(request_uri|uri)$"; "") else .[0] end) elif .t == "dir" then " ▤ " + .v else " ▸ " + .v end)) | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end) | join("  ");
  '
ng_st() { [[ -f $TMP/ng.st ]] || : >"$TMP/ng.st"; }
ng_d_ns() { # namespaces: los de HEKATON, los que están sin asignar y todos juntos
  local d; local -a N=(); ng_st; for d in "$NG_DIR"/hekaton/*/; do [[ -d $d ]] && { d=${d%/}; N+=("${d##*/}"); }; done
  # shellcheck disable=SC2016
  ng_j -r --rawfile st "$TMP/ng.st" --arg nn "${N[*]}" "$JQN"'.ups as $u | .sitios as $s
    | def fila($id; $n; $l; $d): ([$l[] | grave] | max // 0) as $g | ([$l[] | select(grave > 0)] | length) as $m
        | [$id, $n, ($l | length), $d, (if $l == [] then "empty" elif $m == 0 then "all good" else "\($m) to check" end), ([$l[] | select(grave > 0) | "\(.doms[0] // "_"): \(estado)"][:3] | join(" · "))] | f;
    (($nn | split(" ") | map(select(. != "")))[] as $n | fila($n; $n; [$s[] | select(.ns == $n)]; [$u[] | select(.n | startswith($n + "_"))] | length)),
    (if any($s[]; .ns == "") then fila("-"; "unassigned"; [$s[] | select(.ns == "")]; "") else empty end), fila("*"; "all"; $s; "")'
}
ng_d_sitios() { # namespace, - sin asignar, * todos
  ng_st
  # shellcheck disable=SC2016
  ng_j -r --rawfile st "$TMP/ng.st" --arg ns "$1" --arg dir "$NG_DIR/" "$JQN"'.sitios[] | select($ns == "*" or .ns == ($ns | if . == "-" then "" else . end))
    | [.id, ((.doms[0] // "any") + (if .doms | length > 1 then " +\(.doms | length - 1)" else "" end)), (if $ns == "*" then if .ns == "" then "—" else .ns end else empty end), ir, https, estado, (if .hecho then "form" else "by parts" end), (.f | ltrimstr($dir) | ltrimstr("hekaton/") | ltrimstr("sites-enabled/")), (.doms | join(" "))] | f'   # el último no se ve: es para que el filtro encuentre todos los nombres
}
ng_d_dest() { # namespace
  ng_st
  # shellcheck disable=SC2016
  ng_dest "$1" | jq -r --rawfile st "$TMP/ng.st" --slurpfile j "$TMP/ng.json" --arg ns "$1" '([$st | split("\n")[] | split(" ") | select(.[0] == "T") | {key: .[1], value: .[2]}] | from_entries) as $T
    | .[] | . as $x | [$j[0].sitios[] | select(any(.rutas[]; .v // "" | test("^https?://" + $ns + "_" + $x.n + "(/|$)")))] as $u
    | [.n, .n, (if .e == "https" then "https://" else "" end) + .d, .c, ({"1": "up", "0": "down"}[$T[.d] // ""] // "···"), ([$u[].doms[0]] | if . == [] then "nobody" else join(", ") end)] | map(tostring) | join("\u001f")'
}
ng_color() {
  local v; for v in "${@:2:7}"; do case $v in
    'target down'|*' down'|'no certificate'|'cert. expired'|'cert. mismatch'|'down') RC=$RED; return ;;
    'expires soon'|*' to check') RC=$YEL; return ;; 'off'|'empty') RC=$DIM; return ;; esac; done; return 0
}
ng_load() { spin 'Reading the nginx configuration…' ng_scan || { err_text; toast err "$REPLY"; return 1; }; NG_T=-99 NG_TC=-99; NG_MUDOS=$(tail -1 "$TMP/out"); }
ng_tick() { # rc 0 si hay estado nuevo para mostrar
  local c=0
  if ((NG_POLL)); then kill -0 "$NG_POLL" 2>/dev/null && return 1; wait "$NG_POLL" 2>/dev/null; NG_POLL=0 NG_T=$SECONDS; return 0; fi
  ((SECONDS - NG_T >= 8)) && { ((SECONDS - NG_TC >= 90)) && c=1 NG_TC=$SECONDS; ng_poll $c </dev/null >/dev/null 2>&1 & NG_POLL=$!; }
  return 1
}
ng_fill() { "$@" >"$TMP/ng.rows" 2>/dev/null && tbl_fill "$TMP/ng.rows"; }
ng_s() { ng_j -r --arg id "$1" ".sitios[] | select(.id == \$id) | $2"; }   # dato de un sitio
ng_nombre() { REPLY=$(ng_s "$1" '.doms[0] // "any"'); }

# ── avisos comunes ──────────────────────────────────────────────────────────
ng_mal() { # opciones...: cuenta por qué no se aplicó. REPLY = opción
  local -a POPUP_TXT; mapfile -t POPUP_TXT < <(printf '%s\n\n%s\n\n' "$NG_QUE" "$NG_ERR" | fold -s -w $((COLS > 90 ? 78 : COLS - 12)))
  POPUP_TXT+=('Everything is back as it was.' ''); popup_txt 'NOT APPLIED' "$@"
}
ng_bien() { if ((NG_PARADO)); then toast info "$1 · nginx is stopped: it takes effect when it starts"; else toast ok "$1"; fi; }
ng_hacer() { # mensaje listo: corre el plan y vuelve a leer todo
  ng_run "$1"; case $? in 0) ng_load; ng_bien "$2"; return 0 ;; 100) return 1 ;; esac
  ng_mal 'v|Back'; return 1
}
ng_d_diff() { # viejo nuevo
  local a="$TMP/ng.da" b="$TMP/ng.db"; { [[ -s $1 ]] && ng_tapar <"$1"; } >"$a"; ng_tapar <"$2" >"$b"
  if cmp -s "$1" "$2"; then echo 'Nothing changes.'; elif cmp -s "$a" "$b"; then echo 'Only a secret, which is not shown, or the internal record changes.'
  elif [[ -s $a ]]; then diff -U 3 "$a" "$b" | tail -n +3; else sed 's/^/+/' "$b"; fi; return 0
}
ng_revisar() { local -a PKEYS=('x|apply'); PMODE=diff pager "REVIEW ▸ $1" 0 ng_d_diff "$2" "$3"; [[ $? == 10 ]]; }
ng_d_ver() { ng_tapar <"$1"; }
ng_d_trozo() { local l; ng_s "$1" '.bl[] | "\(.l1) \(.l2)"' | while read -r a b; do sed -n "${a},${b}p" "$2"; echo; done | ng_tapar; }
ng_pick_ns() { # título [con salida]: REPLY = namespace, - para dejarlo sin asignar
  local d; local -a O=() N=()
  for d in "$NG_DIR"/hekaton/*/; do [[ -d $d ]] && { d=${d%/}; N+=("${d##*/}"); O+=("${#N[@]}|${d##*/}"); }; done
  O+=('n|A new namespace'); [[ ${2:-} ]] && O+=('s|Unassigned: take it out of the namespaces')
  popup "$1" "${O[@]}" || return 1
  case $REPLY in n) ng_ask_ns ;; s) REPLY=- ;; *) REPLY=${N[REPLY - 1]} ;; esac
}
ng_ask_ns() {
  ask 'NEW NAMESPACE' name '' 'the project: lowercase letters, numbers and hyphens' || return 1
  [[ $REPLY =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]] || { toast err 'Only lowercase letters, numbers and hyphens'; return 1; }
}

# ── portada de nginx ────────────────────────────────────────────────────────
screen_nginx() {
  eval "$list_vars"
  local NOMARK=1 ROWC=ng_color a id on=0 t0=-99 EMPTY='nothing configured yet · create a namespace with n' NG_MUDOS=0; local -a HK SPEC=('NAMESPACE|20' 'DOMAINS|8r' 'TARGETS|8r' 'STATUS|15' 'WHAT’S UP|*')
  ng_bin || { toast info 'nginx was not found on this machine · install it with  sudo apt install nginx'; return; }
  ng_find; ng_load || return; ng_fill ng_d_ns
  while :; do
    ng_tick && ng_fill ng_d_ns
    ((SECONDS - t0 >= 3)) && { ng_on && on=1 || on=0; t0=$SECONDS; }
    HK=('↑↓|move' 'enter|open' 'n|new namespace' 'd|delete' 't|test the configuration' 'l|logs' 'c|nginx.conf' 'h|histories' "$( ((on)) && echo 'R|reload' || echo 'R|start')" 'r|reread' 'q|back')
    PRE=(); ((NG_MUDOS)) && PRE=("  $YEL⚠ $(pl "$NG_MUDOS" 'file' 'files'; echo "$REPLY") cannot be read: run HEKATON with sudo" '')
    tbl_show NGINX "$( ((on)) && echo '◉ running' || echo '○ stopped') · $NG_VER "
    read_key 1; list_key && continue; a=$KEY; list_id; id=$REPLY
    case $a in
      ENTER|RIGHT) [[ $id ]] && screen_ng_sitios "$id" ;;
      n) ng_ask_ns || continue; id=$REPLY; [[ -d $NG_DIR/hekaton/$id ]] && { toast info 'That namespace already exists'; continue; }
        plan_new; ng_base "$id" && ng_hacer 'Creating the namespace…' "Namespace $id created · press n to add a domain" && screen_ng_sitios "$id" ;;
      d|DEL) ng_ns_borrar "$id" ;;
      t) ng_sudo || continue; if ng_priv 'Testing the configuration…' ng_probar "$NG_BIN"; then toast ok 'The configuration is fine'; else mapfile -t PRE <"$TMP/err"; cp "$TMP/err" "$TMP/ng.prueba"; pager 'CONFIGURATION TEST' 0 cat "$TMP/ng.prueba"; fi ;;
      l) ng_logs "$(ng_j -r '.h.access_log // "/var/log/nginx/access.log"')" "$(ng_j -r '.h.error_log // "/var/log/nginx/error.log"')" NGINX ;;
      c) local -a PKEYS=('e|edit'); PMODE=code pager "$NG_CONF" 0 ng_d_ver "$NG_CONF"; a=$?; PKEYS=(); ((a == 10)) && ng_editar "$NG_CONF" ;;
      h) screen_ng_hist ;;
      R) ng_priv "$( ((on)) && echo 'Reloading…' || echo 'Starting…')" ng_ctl "$( ((on)) && echo r || echo a)" "$NG_BIN" && toast ok 'Done' || { [[ $? == 100 ]] || { err_text; toast err "$REPLY"; }; }; t0=-99 ;;
      r) ng_load ;;
      q|ESC|LEFT) break ;;
      *) continue ;;
    esac
    ng_fill ng_d_ns
  done
  ((NG_POLL)) && { kill "$NG_POLL" 2>/dev/null; wait "$NG_POLL" 2>/dev/null; NG_POLL=0; }; return 0
}
ng_ns_borrar() {
  [[ $1 && $1 != [*-] ]] || return
  [[ $(ng_j -r --arg n "$1" '[.sitios[] | select(.ns == $n)] | length') == 0 ]] || { toast err 'It still has domains: move them elsewhere or delete them first'; return; }
  local f="$NG_DIR/hekaton/$1/_destinos.conf" u
  u=$(ng_j -r --arg n "$1" '[.sitios[] | select(any(.rutas[]; .v // "" | test("^https?://" + $n + "_"))) | .doms[0]] | join(", ")'); [[ $u ]] && { toast err "Its targets are used by $u"; return; }
  confirm "DELETE ▸ $1" 'The namespace and its targets are deleted.' 'It has no domains, so no site changes.' || return
  plan_new; [[ -e $f ]] && { plan quitar "$f" ''; plan nota "_destinos-$1" "$f" 'deleted'; }; plan rmdir "$NG_DIR/hekaton/$1"; ng_hacer 'Deleting…' 'Namespace deleted'
}
ng_logs() { # pedidos errores título
  local f; popup "LOGS ▸ $3" 'a|Requests' 'e|Errors' || return; [[ $REPLY == a ]] && f=$1 || f=$2
  case $f in off|/dev/null) toast info 'This site does not keep that log'; return ;; syslog:*|stderr|/dev/std*) toast info "It is sent to $f"; return ;; esac
  [[ $f == /* ]] || f="$NG_DIR/$f"
  [[ -r $f ]] || ng_sudo || return
  pager "LOGS ▸ $3" 1 ng_tail "$f"
}
ng_tail() { if [[ -r $1 ]]; then tail -n 1000 "$1"; elif ((EUID)); then sudo -n tail -n 1000 "$1"; else tail -n 1000 "$1"; fi; }

# ── dominios ────────────────────────────────────────────────────────────────
screen_ng_sitios() { # namespace, - o *
  eval "$list_vars"
  local ns=$1 NOMARK=1 ROWC=ng_color a id t f u EMPTY='no domains yet · create one with n'; local -a HK SPEC O
  case $ns in -) t='unassigned' EMPTY='nothing left unassigned' ;; '*') t='all' ;; *) t=$ns ;; esac
  SPEC=('DOMAIN|*'); [[ $ns == '*' ]] && SPEC+=('NAMESPACE|14'); SPEC+=('GOES TO|46' 'HTTPS|8' 'STATUS|17' 'EDITED|10|120' 'FILE|30|150'); [[ $ns == '*' ]] && { SPEC=("${SPEC[@]/|46/|34}"); SPEC=("${SPEC[@]/|150/|172}"); }   # con todos juntos, lugar para el dominio
  ((COLS < 110)) && SPEC=("${SPEC[@]/%|46/|24}") && SPEC=("${SPEC[@]/%|34/|18|90}")
  HK=('↑↓|move' 'enter|actions'); [[ $ns == [*-] ]] || HK+=('n|new domain' 'D|targets')
  HK+=('a|assign to a namespace' 's|on/off' 'v|view the file' 'e|edit' 'l|logs' 'h|history' 'd|delete' '/|filter' 'r|reread' 'q|back')
  ID=() ROW=(); ng_fill ng_d_sitios "$ns"
  while :; do
    ng_tick && ng_fill ng_d_sitios "$ns"
    tbl_show "NGINX ▸ $t" "$(pl ${#ID[@]} 'site' 'sites'; echo "$REPLY") "
    read_key 1; list_key && continue; a=$KEY; list_id; id=$REPLY
    if [[ $a == @(ENTER|RIGHT) && $id ]]; then
      O=('e|Edit' "a|$([[ $(ng_s "$id" .ns) ]] && echo 'Move to another namespace' || echo 'Assign to a namespace')" "s|$([[ $(ng_s "$id" .off) == true ]] && echo 'Turn on' || echo 'Turn off')" 'v|View the file')
      [[ $(ng_s "$id" .hecho) == true ]] && O+=('i|Edit all its parts' 't|Edit as text') || O+=('t|Edit as text' 'f|Switch to the short form')
      ng_nombre "$id"; popup "$REPLY" "${O[@]}" 'p|Try it now' 'l|Logs' 'h|History: back and forward' 'd|Delete' && a=$REPLY || continue
    fi
    case $a in
      n) [[ $ns == [*-] ]] && { toast info 'New domains are created inside a namespace'; continue; }; ng_nuevo "$ns" ;;
      D) [[ $ns == [*-] ]] && continue; screen_ng_dest "$ns" ;;
      r) ng_load ;; q|ESC|LEFT) return ;;
      *) [[ $id ]] || continue; f=$(ng_s "$id" .f); ng_nombre "$id"; u=$REPLY
        case $a in
          e) if [[ $(ng_s "$id" .hecho) == true ]]; then ng_abrir "$id"; else screen_ng_partes "$id"; fi ;;
          i) if [[ $(ng_s "$id" .hecho) == true ]]; then confirm 'ALL THE PARTS' 'It shows everything in the file, not just what is in the form.' 'If you change something here, it is edited here from then on.' || continue; fi; screen_ng_partes "$id" ;;
          t) if [[ $(ng_s "$id" .hecho) == true ]]; then confirm 'EDIT AS TEXT' 'If you change it by hand, it stops opening with the short form.' 'You can go back later with «switch to the short form».' || continue; fi; ng_editar "$f" ;;
          f) ng_a_formulario "$id" ;; a) ng_mover "$id" ;; s) ng_prender "$id" ;; d|DEL) ng_borrar "$id" ;;
          p) ng_probar_sitio "$id" ;;
          v) local -a PKEYS=('e|edit as text' 'o|the whole file'); [[ $(ng_s "$id" .unico) == true ]] && PKEYS=('e|edit as text')
            PMODE=code pager "$u ▸ ${f#"$NG_DIR"/}" 0 ng_d_trozo "$id" "$f"; a="$?$REPLY"; PKEYS=(); case $a in 10e) ng_editar "$f" ;; 10o) PMODE=code pager "$f" 0 ng_d_ver "$f" ;; esac ;;
          l) ng_logs "$(ng_s "$id" '.al // ""' | grep . || ng_j -r '.h.access_log // "/var/log/nginx/access.log"')" "$(ng_s "$id" '.el // ""' | grep . || ng_j -r '.h.error_log // "/var/log/nginx/error.log"')" "$u" ;;
          h) ng_key "$f"; screen_ng_rev "$REPLY" ;;
          *) continue ;;
        esac ;;
    esac
    ng_fill ng_d_sitios "$ns"
  done
}
ng_probar_sitio() { # pide la página a este nginx y cuenta qué contestó
  local d s c; d=$(ng_s "$1" '[.doms[] | select(test("^[*~.]") | not)][0] // ""'); s=$(ng_s "$1" 'if .ssl then 1 else 0 end')
  [[ $d ]] || { toast info 'It has no name that can be tried'; return; }
  spin "Trying $d…" ng_pide "$d" "$s"; c=$(<"$TMP/out"); ng_codigo "$d" "$c"
}
ng_codigo() { # texto código
  case $2 in 000|'') toast err "$1: no answer" ;; 502|503|504) toast err "$1: nginx works, but the target does not answer ($2)" ;; 5*) toast err "$1: the application answered with an error ($2)" ;; *) toast ok "$1: answers ($2)" ;; esac
}
ng_dep() { # archivo: REPLY = quiénes usan algo definido en él
  local n f o=''; local -a FS; mapfile -t FS < <(ng_j -r --arg f "$1" '[.sitios[] | select(.off | not) | .f] | unique[] | select(. != $f)'); ((${#FS[@]})) || { REPLY=''; return 1; }
  while IFS= read -r n; do n=${n//$/\\$}; f=$(grep -lE "(^|[^A-Za-z0-9_])$n([^A-Za-z0-9_]|\$)" "${FS[@]}" 2>/dev/null | sed 's#.*/##' | paste -sd' '); [[ $f ]] && o+="$f "; done < <(ng_j -r --arg f "$1" '.defs[] | select(.f == $f) | .n')
  REPLY=$(tr ' ' '\n' <<<"$o" | grep . | sort -u | paste -sd' '); [[ $REPLY ]]
}
ng_prender() {
  local id=$1 f b n k real; f=$(ng_s "$id" .f); ng_nombre "$id"; n=$REPLY; ng_key "$f"; k=$REPLY; local -a Q=("$(ng_s "$id" '.doms | join(" ") | if . == "" then "It answers domains that belong to no other site." else . end')")
  plan_new
  if [[ $(ng_s "$id" .off) == true ]]; then
    ng_repe "$(ng_s "$id" '.doms | join(" ")')" "$f" || return
    case $f in *.apagado) b=${f%.apagado}; plan_poner "$b" "$f" -; plan quitar "$f" '' ;; *) b="$NG_DIR/sites-enabled/${f##*/}"; plan enlace "$b" "$f" ;; esac
    plan nota "$k" "$b" 'turned on'; confirm "TURN ON ▸ $n" "${Q[@]}" 'It starts taking requests now.' && ng_hacer 'Turning on…' "$n turned on"; return
  fi
  [[ $(ng_s "$id" .unico) == true ]] || { toast err 'It shares its file with other domains: press a to split it into a namespace, then it can be turned off alone'; return; }
  case $f in
    "$NG_DIR/hekaton/"*|"$NG_DIR/conf.d/"*) plan_poner "$f.apagado" "$f"; plan quitar "$f" ''; plan nota "$k" "$f.apagado" 'off' ;;
    "$NG_DIR/sites-enabled/"*) real="$NG_DIR/sites-available/${f##*/}"
      if [[ -L $f ]]; then plan quitar "$f" ''; elif [[ -e $real ]]; then toast err "sites-available has a different ${f##*/}: assign it to a namespace to be able to turn it off"; return
      else plan_poner "$real" "$f" -; plan quitar "$f" ''; fi; plan nota "$k" "$real" 'off' ;;
    *) toast err 'It is inside nginx.conf: change it by editing that file'; return ;;
  esac
  ng_dep "$f" && Q+=('' "⚠ It defines something used by: $REPLY")
  confirm "TURN OFF ▸ $n" "${Q[@]}" '' 'It stops taking requests. Its configuration is kept.' && ng_hacer 'Turning off…' "$n turned off"
}
ng_borrar() {
  local id=$1 f n k r; f=$(ng_s "$id" .f); ng_nombre "$id"; n=$REPLY; ng_key "$f"; k=$REPLY; local -a Q=("$(ng_s "$id" '.doms | join(" ") | if . == "" then "It answers domains that belong to no other site." else . end')")
  [[ $(ng_s "$id" .unico) == true && $f != "$NG_CONF" ]] || { toast err 'It shares its file with other domains: split it first, assigning it to a namespace with a'; return; }
  ng_dep "$f" && Q+=('' "⚠ It defines something used by: $REPLY")
  confirm "DELETE ▸ $n" "${Q[@]}" '' 'Its nginx configuration is deleted.' 'It stays in the history: it can be recovered.' 'The application and the certificate are left alone.' || return
  plan_new; plan quitar "$f" ''; [[ -L $f ]] && { r=$(realpath "$f"); [[ $r == "$NG_DIR/sites-available/"* ]] && plan quitar "$r" ''; }
  plan nota "$k" "$f" 'deleted'; ng_hacer 'Deleting…' "$n deleted"
}
# editar un archivo cualquiera como texto: no se aplica nada que nginx no acepte
ng_editar() { # archivo
  local f=$1 r h k t="$TMP/ng.editar.conf"; [[ -L $f ]] && r=$(realpath "$f") || r=$f
  [[ -r $r ]] || { toast err 'Your user cannot read this file: run HEKATON with sudo'; return; }
  ng_hash "$r"; h=$REPLY; ng_key "$f"; k=$REPLY; cp "$r" "$t"; chmod 600 "$t"
  while :; do
    edit_file "$t" "${f#"$NG_DIR"/}" || return
    cmp -s "$t" "$r" && { toast info 'No changes'; return; }
    if ng_revisar "${f##*/}" "$r" "$t"; then
      plan_new; plan_poner "$r" "$t" "$h"; plan nota "$k" "$r" 'edited by hand'
      ng_run 'Applying…'; case $? in 0) ng_load; ng_bien 'Applied'; return ;; 100) ng_borrador "$t" "$f"; return ;; esac
      ng_mal 'e|Keep editing' 'b|Leave it: what you wrote is kept as a draft' && [[ $REPLY == e ]] && continue
      ng_borrador "$t" "$f"; return
    fi
    popup 'NOT APPLIED' 'e|Keep editing' 'b|Leave: what you wrote is kept as a draft' 'x|Discard what you wrote' || continue
    case $REPLY in b) ng_borrador "$t" "$f"; return ;; x) return ;; esac
  done
}
ng_borrador() { local n=${2##*/}; n=${n%.apagado}; draft_save "$1" "${n%.conf}.conf"; toast info "Not applied. Saved in $REPLY"; }

# ── asignar, mover y separar ────────────────────────────────────────────────
ng_repe() { # dominios archivo_propio: rc 1 si otro sitio prendido ya los atiende
  local x; x=$(ng_j -r --arg d "$1" --arg f "$2" --arg dir "$NG_DIR/" '($d | split(" ") | map(select(. != ""))) as $d | [.sitios[] | select((.off | not) and .f != $f) | . as $s | .doms[] | select(. as $n | $d | index($n) != null) | "\(.) (\($s.f | ltrimstr($dir)))"] | unique | join(", ")')
  [[ ! $x ]] || { toast err "Another file already serves it: $x"; return 1; }
}
ng_resto() { # sitio archivo quedan sacan: parte el archivo; los comentarios pegados arriba van con su bloque
  ng_s "$1" '.bl[] | "\(.l1) \(.l2)"' | awk -v q="$3" -v s="$4" 'FNR == NR { a[++n] = $1; b[n] = $2; next } { l[FNR] = $0; t = FNR }
    END { for (i = 1; i <= n; i++) { j = a[i]; while (j > 1 && l[j - 1] ~ /^[ \t]*#/ && l[j - 1] !~ /^# hekaton \{/) j--; for (k = j; k <= b[i]; k++) m[k] = i }
      for (k = 1; k <= t; k++) if (k in m) { if (m[k] != u && u) print "" > s; u = m[k]; print l[k] > s } else print l[k] > q }' - "$2"
}
ng_mover() {
  local id=$1 f n k ns de real arch dst org e l t="$TMP/ng.mv" u; f=$(ng_s "$id" .f); de=$(ng_s "$id" .ns); ng_nombre "$id"; n=$REPLY
  [[ $(ng_s "$id" .off) == false ]] || { toast info 'It is off: turn it on, then assign it'; return; }
  [[ $f != "$NG_CONF" ]] || [[ $(ng_s "$id" 'all(.bl[]; .ok)') == true ]] || { toast err 'It is mixed inside nginx.conf: it has to be split by hand'; return; }
  ng_pick_ns "ASSIGN ▸ ${n:0:40}" "$de" || return; ns=$REPLY; [[ $ns == "${de:--}" ]] && { toast info 'It is already there'; return; }
  ng_key "$f"; k=$REPLY; arch=${f##*/}; arch=${arch%.conf}; local -a Q=()
  plan_new
  if [[ $ns == - ]]; then ng_salir_ns; return; fi
  ng_base "$ns" || return
  if [[ $(ng_s "$id" .unico) != true || $f == "$NG_CONF" ]]; then   # se lleva solo sus bloques
    [[ $(ng_s "$id" 'all(.bl[]; .ok)') == true ]] || { toast err 'Its blocks share a line with something else: split it by hand with e'; return; }
    arch=$n; [[ $n == 'any' ]] && arch=otros; arch=${arch//[^A-Za-z0-9._-]/_}; rm -f "$t".*; : >"$t.q"; ng_resto "$id" "$f" "$t.q" "$t.s"
    real=$(realpath "$f"); ng_hash "$real"; plan_poner "$real" "$t.q" "$REPLY"; ng_key "$f"; plan nota "$REPLY" "$real" "$n was split out"
    Q+=("It leaves ${f#"$NG_DIR"/}, which keeps the rest." 'Its text does not change.')
  else
    cp "$f" "$t.s"; real=$(realpath "$f")
    if [[ $de && $(ng_s "$id" .hecho) == true ]]; then ng_mover_ficha || return
    else Q+=('The file is moved. Its text does not change.'); fi
    plan quitar "$f" ''
    if [[ ! $de ]]; then
      l=''; [[ -L $f ]] && { l=$(readlink "$f"); e=$(find "$NG_DIR/sites-enabled" -maxdepth 1 -type l -exec realpath {} + 2>/dev/null | grep -cFx "$real")
        [[ $real == "$NG_DIR/sites-available/"* && $e == 1 ]] && plan quitar "$real" '' || real=''; }
      org="$f$US$l$US$real"; Q+=('' 'If a script of yours writes to the old place, it stops having effect:' "  ${real:-$f}")
    fi
  fi
  dst="$NG_DIR/hekaton/$ns/$arch.conf"; [[ -e $dst || -e $dst.apagado ]] && { toast err "$ns already has a file called $arch.conf"; return; }
  plan_poner "$dst" "$t.s" -; [[ -e $f ]] && chmod --reference="$f" "$t.s" 2>/dev/null
  ng_key "$dst"; k=$REPLY; plan nota "$k" "$dst" "assigned to $ns"; [[ ${org:-} ]] && { IFS=$US read -r e l real <<<"$org"; plan origen "$k" "$e" "$l" "$real"; }
  [[ $(ng_s "$id" '.doms | length') -gt 1 ]] && Q=("$(ng_s "$id" '.doms | join(" ")')" '' "${Q[@]}")
  # qué sitio contesta los dominios desconocidos depende del orden: avisar si cambia
  while IFS=$US read -r e l u; do [[ $e ]] && Q+=('' "⚠ On $e, unknown domains were served by $l" "  and will now be served by $u."); done < <(ng_j -r --arg f "$f" --arg h "$dst" --arg b "$NG_DIR/hekaton" --argjson bl "$([[ $(ng_s "$id" .unico) == true ]] && echo '[]' || ng_bloques "$id")" 'include "nginx"; cambia_defecto($f; $bl; $h; $b)' | head -2)
  for e in "${!Q[@]}"; do Q[e]=${Q[e]:0:COLS-12}; done
  confirm "ASSIGN ▸ ${n:0:30} ▸ $ns" "${Q[@]}" || return
  ng_hacer 'Assigning…' "$n is now in $ns"
}
ng_bloques() { # números de bloque del sitio dentro de su archivo
  ng_j -c --arg id "$1" '(.sitios[] | select(.id == $id)) as $s | [.carga[] | select(.f == $s.f) | select(.doms as $d | ($d == [] and $s.doms == []) or any($d[]; . as $x | $s.doms | index($x) != null)) | .n]'
}
ng_mover_ficha() { # un sitio de formulario se lleva los destinos que usa
  local x; ng_dest "$de" >"$t.a"; ng_dest "$ns" >"$t.b"; ng_dest_mano "$ns" && { toast err "The targets of $ns were edited by hand"; return 1; }
  ng_j -c --arg f "$f" '.fichas[$f] | del(.sum)' >"$t.f"
  x=$(jq -r --slurpfile a "$t.a" --slurpfile b "$t.b" '[.rutas[] | select(.t == "dest") | .v] | unique | map(. as $n | ([$a[0][] | select(.n == $n)][0]) as $x | ([$b[0][] | select(.n == $n)][0]) as $y | select($x != null and $y != null and ($x.d != $y.d or $x.e != $y.e)) | $n) | join(", ")' "$t.f")
  [[ ! $x ]] || { toast err "$ns already has another target called $x"; return 1; }
  jq -c --slurpfile a "$t.a" --slurpfile b "$t.b" '[.rutas[] | select(.t == "dest") | .v] as $u | $b[0] + [$a[0][] | select(.n as $n | ($u | index($n) != null) and ($b[0] | any(.n == $n) | not))]' "$t.f" >"$t.d"
  ng_dest_plan "$ns" "$t.d"; ng_texto "$t.f" "$ns" "$arch" "$(ng_s "$id" .ssl)" "$t.d" "$t.s" || { toast err 'The file could not be built'; return 1; }
  Q+=('It takes a copy of the targets it uses.')
}
ng_salir_ns() { # vuelve adonde estaba antes de asignarlo, o a la carpeta común
  local o="$NG_VAR/$k/origen" e='' l='' r=''; [[ -r $o ]] && IFS=$US read -r e l r <"$o"
  if [[ ! $e ]]; then ng_hook || return; [[ $REPLY == *sites-enabled* ]] && e="$NG_DIR/sites-enabled/$arch" r="$NG_DIR/sites-available/$arch" l=$r || e="${REPLY%/*}/$arch.conf" r=$e; fi
  [[ $l ]] && { [[ $r ]] || r=$(cd "${e%/*}" && realpath -m "$l"); } || r=$e
  [[ -e $e || -e $r ]] && { toast err "Its place is taken: ${r#"$NG_DIR"/}"; return; }
  confirm "UNASSIGN ▸ ${n:0:40}" "It goes back to ${e#"$NG_DIR"/}" 'It keeps working the same.' || return
  plan_poner "$r" "$f" -; [[ $l ]] && plan enlace "$e" "$l"; plan quitar "$f" ''; plan nota "$k" "$r" 'left unassigned'; ng_hacer 'Moving…' "$n is now unassigned"
}

# ── destinos ────────────────────────────────────────────────────────────────
ng_conts() { # contenedor, puerto de adentro, dirección a la que llega nginx (vacía si no publica)
  docker ps -q | xargs -r docker inspect | jq -r '.[] | .Name[1:] as $n | .HostConfig.NetworkMode as $m | (.NetworkSettings.Ports // {}) as $p
    | if $m == "host" then [$n, "", "host"] elif $p == {} then [$n, "", ""] else $p | to_entries[] | select(.key | endswith("/tcp")) | [$n, (.key | split("/")[0]), ([.value[]? | select(.HostIp | contains(":") | not) | (if .HostIp == "0.0.0.0" or .HostIp == "" then "127.0.0.1" else .HostIp end) + ":" + .HostPort][0] // "")] end | join("\u001f")' | sort
}
ng_pick_dir() { # título: deja PD_C contenedor, PD_D dirección, vacía si hay que escribirla
  local o n p d id; local -a O=() A=(); PD_C='' PD_D=''
  while :; do
    O=(); command -v docker >/dev/null && O+=('c|A Docker container'); O+=('u|An address another site already uses' 'd|Type the address')
    popup "$1" "${O[@]}" || return 1; o=$REPLY; O=() A=()
    case $o in
      d) return 0 ;;
      c) spin 'Looking at the containers…' ng_conts || { err_text; toast err "$REPLY"; continue; }
        while IFS=$US read -r n p d; do [[ $n ]] || continue; A+=("$n$US$d"); case $d in host) d='uses the host network' ;; '') d='no published port' ;; *) d="$d → $p" ;; esac; fit "$n" 26; O+=("${#A[@]}|$REPLY $d"); done <"$TMP/out"
        ((${#O[@]})) || { toast info 'There are no running containers'; continue; }
        popup 'CONTAINER' "${O[@]}" || continue; IFS=$US read -r PD_C PD_D <<<"${A[REPLY - 1]}"
        if [[ ! $PD_D ]]; then
          confirm 'NO PUBLISHED PORT' "$PD_C publishes no port, and nginx runs outside Docker:" 'it cannot reach it that way.' '' 'Open its configuration to publish one?' 'Better with 127.0.0.1, so only nginx gets in.' || continue
          id=$(docker inspect --type container --format '{{.Id}}' "$PD_C" 2>/dev/null); ct_config "$id"; continue
        fi; [[ $PD_D == host ]] && PD_D='127.0.0.1:'; return 0 ;;
      u) while read -r d n; do A+=("$d"); fit "$d" 24; O+=("${#A[@]}|$REPLY $n"); done < <(ng_j -r '[.sitios[] | . as $s | .rutas[] | select((.d // "") != "") | {d, n: ($s.doms[0] // "_")}] | group_by(.d)[] | "\(.[0].d) \([.[].n] | unique | .[:3] | join(", "))"')
        ((${#O[@]})) || { toast info 'No site has targets yet'; continue; }
        popup 'ADDRESS' "${O[@]}" || continue; PD_D=${A[REPLY - 1]}; return 0 ;;
    esac
  done
}
ng_dest_nuevo() { # archivo con los destinos: suma uno. REPLY = su nombre
  local PD_C PD_D
  while ng_pick_dir 'NEW TARGET ▸ WHICH ONE?'; do ng_dest_form "$1" "$PD_C" "$PD_D" "$PD_C" http && return 0; done; return 1
}
ng_dest_form() { # archivo nombre dirección contenedor protocolo [nombre_fijo]: REPLY = nombre
  local D=$1 fijo=${6:-} n d; n=$(tr 'A-Z_.' 'a-z--' <<<"$2" | tr -cd 'a-z0-9-')
  local -a F_LABEL=('name' 'address' 'protocol') F_VAL=("$n" "$3" "$5") F_TYPE=(text text 'http,https') F_HINT=('how you will see it in the list: web, api…' 'host:port, for example 127.0.0.1:3000' '←→ changes it · what the application speaks; nearly always http')
  while form 'TARGET' 'ACCEPT'; do
    n=${F_VAL[0]// /}; n=${n,,}; d=${F_VAL[1]// /}; d=${d#http://}; [[ $d == https://* ]] && { d=${d#https://}; F_VAL[2]=https; }; d=${d%/}; [[ $d =~ ^[0-9]{1,5}$ ]] && d="127.0.0.1:$d"
    [[ ! $fijo || $n == "$fijo" ]] || { toast err 'It is in use: the name cannot be changed'; n=$fijo; F_VAL[0]=$n; continue; }
    if [[ ! $n =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]; then confirm 'INVALID NAME' 'Only lowercase letters, numbers and hyphens.' 'Fix it?' || return 1; continue; fi
    if [[ ! $d =~ $NG_RE_DIR ]]; then confirm 'INVALID ADDRESS' 'Write it as host:port, for example 127.0.0.1:3000' 'Fix it?' || return 1; continue; fi
    if [[ $n != "$2" || ! $fijo ]] && jq -e --arg n "$n" --arg v "${7:-}" 'any(.[]; .n == $n and .n != $v)' "$D" >/dev/null; then confirm 'NAME TAKEN' "There is already a target called $n." 'Choose another?' || return 1; continue; fi
    jq -c --arg n "$n" --arg d "$d" --arg e "${F_VAL[2]}" --arg c "$4" --arg v "${fijo:-${7:-}}" '[.[] | select(.n != $n and .n != $v)] + [{n: $n, d: $d, e: $e, c: $c}] | sort_by(.n)' "$D" >"$D.n" && mv "$D.n" "$D"; REPLY=$n; return 0
  done; return 1
}
screen_ng_dest() { # namespace
  eval "$list_vars"
  local ns=$1 NOMARK=1 ROWC=ng_color a id u x D="$TMP/ng.dest.json" f="$NG_DIR/hekaton/$1/_destinos.conf" EMPTY='no targets yet · create one with n'; local -a SPEC=('NAME|20' 'ADDRESS|28' 'CONTAINER|22|90' 'STATUS|10' 'USED BY|*') HK=('↑↓|move' 'enter|change' 'n|new' 'd|delete' 'v|view the file' 'r|reread' 'q|back')
  ID=() ROW=(); ng_fill ng_d_dest "$ns"
  while :; do
    ng_tick && ng_fill ng_d_dest "$ns"
    tbl_show "NGINX ▸ $ns ▸ TARGETS" "${#ID[@]} "; read_key 1; list_key && continue; a=$KEY; list_id; id=$REPLY
    case $a in
      q|ESC|LEFT) return ;; r) ng_load ;;
      v) [[ -e $f ]] && PMODE=code pager "$f" 0 ng_d_ver "$f"; continue ;;
      n|d|DEL|ENTER|e) [[ $a == n || $id ]] || continue
        ng_dest_mano "$ns" && { confirm 'TARGETS EDITED BY HAND' 'Someone changed this file by hand.' 'Open it as text?' && ng_editar "$f"; ng_fill ng_d_dest "$ns"; continue; }
        ng_dest "$ns" >"$D"; u=$(ng_d_dest "$ns" | awk -F"$US" -v n="$id" '$1 == n { print $6 }'); x=$(jq -r --arg n "$id" '.[] | select(.n == $n) | "\(.d)\u001f\(.c)\u001f\(.e)"' "$D")
        plan_new; ng_base "$ns" || continue
        case $a in
          n) ng_dest_nuevo "$D" || continue; a="Target $REPLY created" ;;
          d|DEL) [[ $u == 'nobody' ]] || { toast err "Used by $u"; continue; }
            confirm "DELETE ▸ $id" 'No domain uses it.' 'The application is left alone.' || continue
            jq -c --arg n "$id" 'map(select(.n != $n))' "$D" >"$D.n" && mv "$D.n" "$D"; a='Target deleted' ;;
          *) local d c e; IFS=$US read -r d c e <<<"$x"
            if [[ $u == 'nobody' ]]; then ng_dest_form "$D" "$id" "$d" "$c" "$e" '' "$id" || continue; else ng_dest_form "$D" "$id" "$d" "$c" "$e" "$id" || continue; fi
            [[ $(jq -r --arg n "$REPLY" '.[] | select(.n == $n) | .e' "$D") == "$e" || $u == 'nobody' ]] || ng_rehacer "$ns" "$id" "$D" || continue
            [[ $u == 'nobody' ]] || confirm "CHANGE ▸ $id" 'It changes for everyone using it:' "  ${u:0:COLS-16}" || continue
            a='Target changed' ;;
        esac
        ng_dest_plan "$ns" "$D"; plan nota "_destinos-$ns" "$f" "$a"; ng_hacer 'Applying…' "$a" ;;
      *) continue ;;
    esac
    ng_fill ng_d_dest "$ns"
  done
}
ng_rehacer() { # namespace destino destinos_json: al cambiar el protocolo cambia el texto de quienes lo usan
  local i f s n=0 ssl
  while IFS=$US read -r i f ssl; do
    [[ $(ng_s "$i" .hecho) == true ]] || { toast err "Used by ${f##*/}, which is written by hand: change the protocol there"; return 1; }
    ng_j -c --arg f "$f" '.fichas[$f] | del(.sum)' >"$TMP/ng.re.f"; s=${f##*/}; s=${s%.apagado}; ng_texto "$TMP/ng.re.f" "$1" "${s%.conf}" "$ssl" "$3" "$TMP/ng.re.t" || return 1
    plan_poner "$f" "$TMP/ng.re.t"; ((++n))
  done < <(ng_j -r --arg v "^https?://$1_$2(/|\$)" '.sitios[] | select(any(.rutas[]; .v // "" | test($v))) | "\(.id)\u001f\(.f)\u001f\(.ssl)"'); return 0
}

# ── formulario de un dominio ────────────────────────────────────────────────
ng_ed() { local f=$1; shift; jq -c "$@" "$f" "$MAN" >"$MAN.new" 2>"$TMP/err" && mv "$MAN.new" "$MAN" || { err_text; toast err "$REPLY"; return 1; }; }
ng_get() { jq -r "$@" "$MAN"; }
ng_f_rows() {
  local id c n v m t x s p q e
  mjq -rn --slurpfile a "$MAN" --slurpfile b "$ORI" 'include "nginx"; ([$b[0] | select(.doms) | filas | {key: .[0], value: "\(.[2])\(.[3])"}] | from_entries) as $o | $a[0] | filas | . + [if $o[.[0]] == "\(.[2])\(.[3])" then " " else "●" end] | linea' |
    while IFS=$US read -r id c n v m; do
      case $c in
        dom) t='domain'; [[ $n ]] && n='main' ;;
        loc) IFS=$'\x1e' read -r t v x s p q e <<<"$v"
          case $t in dest) v="▸ $v  $DIM$(jq -r --arg n "$v" '.[] | select(.n == $n) | (if .e == "https" then "https://" else "" end) + .d' "$DES")" ;; url) v="▸ $v" ;; dir) v="▤ $v" ;; redir) v="↪ $v" ;; raw) v='custom text' ;; esac; v=${v//$DIM/}
          [[ $x ]] && v+=' · without passing the path'; [[ $s && $t == @(dest|url) ]] && v+=' · no websockets'; [[ $p ]] && v+=' · single page application'; [[ $q ]] && v+=' · keeps the path'; ((e)) && { pl "$e" 'extra line' 'extra lines'; v+=" · $REPLY"; }; t='path' ;;
        https) t='https'; case $v in no) v='no' ;; le) v="Let's Encrypt" ;; file) v=$(ng_get .crt) ;; esac ;;
        redir) t='visits without https'; [[ $v == true ]] && v='go to https' || v='allowed' ;;
        canon) t='other names'; [[ $v == true ]] && v='go to the main one' || v='show the same' ;;
        max) t='maximum upload'; v=${v:-'1m (nginx default)'} ;;
        esp) t='maximum wait'; v=${v:-'60s (nginx default)'} ;;
        log) t='own log'; [[ $v == true ]] && v='yes' || v='no, it goes to the general one' ;;
        ext) t='extra lines'; ((v)) && v="$v" || v='none' ;;
      esac
      printf '%s\n' "$id$US$m $t$US$n$US$v"
    done
}
ng_doms_ok() { # texto: REPLY = dominios limpios
  local d o=''; for d in $(tr ',\t' '  ' <<<"${1,,}"); do d=${d#http://}; d=${d#https://}; d=${d%%/*}; d=${d%.}; [[ $d =~ $NG_RE_DOM && ${#d} -lt 254 ]] || { toast err "Not a valid domain: $d"; return 1; }; o+="$d "; done
  REPLY=${o% }; [[ $REPLY ]]
}
ng_a_donde() { # REPLY = {t, v, ...} de la ruta, en json
  local n d e s; local -a O=() N=()
  while IFS=$US read -r n d; do N+=("$n"); fit "$n" 20; O+=("${#N[@]}|$REPLY $d"); done < <(jq -r '.[] | "\(.n)\u001f\(.d)"' "$DES")
  O+=('n|A new target: container or address' 'c|A folder with files' 'r|Redirect to another address' 't|Write the nginx lines')
  popup 'WHERE DOES IT GO?' "${O[@]}" || return 1
  case $REPLY in
    n) ng_dest_nuevo "$DES" || return 1; REPLY=$(jq -nc --arg v "$REPLY" '{t: "dest", v: $v, x: false, ws: true}') ;;
    c) REPLY='{"t":"dir","v":"","spa":false}' ;; r) REPLY='{"t":"redir","v":"","sigue":true,"cod":301}' ;; t) REPLY='{"t":"raw"}' ;;
    *) REPLY=$(jq -nc --arg v "${N[REPLY - 1]}" '{t: "dest", v: $v, x: false, ws: true}') ;;
  esac
}
ng_si() { [[ $(ng_get --argjson i "$1" ".rutas[\$i].$2 // false") == true ]] && REPLY='yes' || REPLY='no'; }
ng_ruta_form() { # índice [1 = recién creada]: ruta y opciones, según a dónde va
  local i=$1 t r v; t=$(ng_get --argjson i "$i" '.rutas[$i].t')
  local -a F_LABEL=('path') F_VAL=("$(ng_get --argjson i "$i" '.rutas[$i].r')") F_TYPE=(text) F_HINT=('/ is the whole site · /api/ only what starts like that · = /health only that exact one')
  case $t in
    dest|url) ng_si "$i" x; F_LABEL+=('pass the path' 'websockets'); [[ $REPLY == 'yes' ]] && F_VAL+=('no') || F_VAL+=('yes'); ng_si "$i" ws; F_VAL+=("$REPLY"); F_TYPE+=('yes,no' 'yes,no')
      F_HINT+=('yes: it gets /api/users · no: it gets /users' '←→ changes it · best left on yes') ;;
    dir) ng_si "$i" spa; F_LABEL+=('folder' 'single page'); F_VAL+=("$(ng_get --argjson i "$i" '.rutas[$i].v')" "$REPLY"); F_TYPE+=(text 'yes,no'); F_HINT+=('full folder on the server: /var/www/site' 'yes for React, Vue and the like: anything missing opens index.html · only on path /') ;;
    redir) ng_si "$i" sigue; F_LABEL+=('to' 'keep the path' 'type'); F_VAL+=("$(ng_get --argjson i "$i" '.rutas[$i].v')" "$REPLY" "$([[ $(ng_get --argjson i "$i" '.rutas[$i].cod') == 302 ]] && echo 'temporary' || echo 'permanent')"); F_TYPE+=(text 'yes,no' 'permanent,temporary')
      F_HINT+=('https://other.site.com' 'yes: /hello goes to https://other.site.com/hello' 'permanent: browsers remember it') ;;
  esac
  while form "PATH" 'ACCEPT'; do
    trim "${F_VAL[0]}"; r=$REPLY; [[ $r =~ ^(=|~\*?|^~)\ *(.*)$ ]] && r="${BASH_REMATCH[1]} ${BASH_REMATCH[2]}"
    [[ $r =~ ^((=|\^~)\ )?/[^][:space:]\;{}\"\'#]*$ || $r =~ ^~\*?\ [^[:space:]\;{}\"\']+$ ]] || { confirm 'INVALID PATH' 'It starts with / and has no spaces, ; { } or quotes.' 'Fix it?' || return 1; continue; }
    ng_get -e --argjson i "$i" --arg r "$r" '[.rutas | to_entries[] | select(.key != $i and .value.r == $r)] | length > 0' >/dev/null && { confirm 'PATH TAKEN' "There is already a path $r." 'Fix it?' || return 1; continue; }
    v=''; [[ $t == @(dir|redir) ]] && { trim "${F_VAL[1]}"; v=$REPLY; }
    case $t in
      dir) [[ $v =~ ^/[^[:space:]\;{}\"\'\$]*$ ]] || { confirm 'INVALID FOLDER' 'It is a full folder, like /var/www/site, without spaces.' 'Fix it?' || return 1; continue; }
        [[ -e $v ]] || confirm 'THAT FOLDER DOES NOT EXIST' "$v" 'Use it anyway?' || continue
        ng_ed '.rutas[$i] |= (.r = $r | .v = $v | .spa = ($s and $r == "/"))' --argjson i "$i" --arg r "$r" --arg v "$v" --argjson s "$([[ ${F_VAL[2]} == 'yes' ]] && echo true || echo false)" ;;
      redir) [[ $v =~ ^https?://[^[:space:]\;{}\"\'\\]+$ ]] || { confirm 'INVALID ADDRESS' 'It has to start with http:// or https://' 'Fix it?' || return 1; continue; }
        ng_ed '.rutas[$i] |= (.r = $r | .v = (if $s then $v | sub("/+$"; "") else $v end) | .sigue = $s | .cod = $c)' --argjson i "$i" --arg r "$r" --arg v "$v" --argjson s "$([[ ${F_VAL[2]} == 'yes' ]] && echo true || echo false)" --argjson c "$([[ ${F_VAL[3]} == 'temporary' ]] && echo 302 || echo 301)" ;;
      raw) ng_ed '.rutas[$i].r = $r' --argjson i "$i" --arg r "$r" ;;
      *) v=false; [[ ${F_VAL[1]} == 'no' && $r == /?* ]] && { v=true; [[ $r == */ ]] || r+=/; }   # sin la barra quedaría //usuarios
        ng_ed '.rutas[$i] |= (.r = $r | .x = $x | .ws = $w)' --argjson i "$i" --arg r "$r" --argjson x "$v" --argjson w "$([[ ${F_VAL[2]} == 'yes' ]] && echo true || echo false)" ;;
    esac; return
  done; return 1
}
ng_extra() { # camino jq de las líneas extra, y qué poner de ejemplo
  local t="$TMP/ng.extra.conf"; ng_get "$1 // \"\"" >"$t"; edit_file "$t" "$2" || return
  ng_ed "$1 = (\$x | sub(\"\\\\s+\$\"; \"\"))" --rawfile x "$t"
}
ng_https() {
  local n k; local -a O=() C=()
  popup 'HTTPS' "l|Let's Encrypt: free and renews itself" 'c|A certificate another site already uses' 'a|My files: certificate and key' 'n|No https for now' || return 1
  case $REPLY in
    n) ng_ed '.https = "no"' ;;
    l) ng_get '.doms[]' | grep -q '^\*' && { toast err 'Wildcards (*) cannot be requested here: get it with certbot over DNS and choose its files'; return 1; }
      n=$(ng_get '.doms[0]'); k="/etc/letsencrypt/live/$n/fullchain.pem"
      [[ $(ng_get .crt) == /etc/letsencrypt/live/* ]] && k=$(ng_get .crt); ng_j -e --arg c "$k" --arg s "${sid:-}" 'any(.sitios[]; .crt == $c and .id != $s)' >/dev/null && k="/etc/letsencrypt/live/$n-hekaton/fullchain.pem"
      ng_ed '.https = "le" | .crt = $c | .key = ($c | sub("fullchain.pem$"; "privkey.pem"))' --arg c "$k" ;;
    c) while IFS=$US read -r k n; do C+=("$k"); O+=("${#C[@]}|$n"); done < <(ng_j -r '[.sitios[] | select(.crt != "" and .key != "")] | group_by(.crt)[] | "\(.[0].crt)\t\(.[0].key)\u001f\([.[].doms[0]] | unique | .[:3] | join(", "))"')
      ((${#C[@]})) || { toast info 'No site has a certificate yet'; return 1; }
      popup 'USE THE CERTIFICATE OF' "${O[@]}" || return 1; IFS=$'\t' read -r k n <<<"${C[REPLY - 1]}"; ng_ed '.https = "file" | .crt = $c | .key = $k' --arg c "$k" --arg k "$n" ;;
    a) local -a F_LABEL=('certificate' 'key') F_VAL=("$(ng_get .crt)" "$(ng_get .key)") F_TYPE=(text text) F_HINT=('.crt or .pem file, with the full chain: /etc/ssl/site.crt' '.key file: /etc/ssl/private/site.key')
      form 'MY FILES' 'ACCEPT' || return 1; k=${F_VAL[0]// /} n=${F_VAL[1]// /}
      [[ $k =~ ^/[^\;{}\"\'\$]+$ && $n =~ ^/[^\;{}\"\'\$]+$ ]] || { toast err 'Both are needed, with the full path'; return 1; }
      ng_ed '.https = "file" | .crt = $c | .key = $k' --arg c "$k" --arg k "$n" ;;
  esac
}
ng_nuevo() { # namespace
  local ns=$1 MAN="$TMP/ng.man.json" DES="$TMP/ng.des.json" d r sid=''
  ng_dest_mano "$ns" && { toast err 'The targets of this namespace were edited by hand: create the domain as text'; return; }
  ask 'NEW DOMAIN' 'domain' '' 'app.example.com · several separated by spaces: example.com www.example.com' || return
  ng_doms_ok "$REPLY" || return; d=$REPLY; ng_repe "$d" '' || return
  ng_dest "$ns" >"$DES"; ng_a_donde || return; r=$REPLY
  jq -nc --arg d "$d" --argjson r "$r" '{v: 1, doms: ($d | split(" ") | reduce .[] as $x ([]; if index($x) then . else . + [$x] end)), https: "no", crt: "", key: "", redir: true, canon: false, max: "", esp: "", log: true, extra: "", rutas: [{r: "/"} + $r]}' >"$MAN"
  case $(jq -r .t <<<"$r") in dir|redir) ng_ruta_form 0 || return ;; raw) ng_extra '.rutas[0].extra' 'lines of location /' || return ;; esac
  ng_https || { [[ $(ng_get .https) == no ]] || return; }
  screen_ng_site "$ns" ''
}
ng_abrir() { # sitio de formulario
  local id=$1 f ns MAN="$TMP/ng.man.json" DES="$TMP/ng.des.json"; f=$(ng_s "$id" .f); ns=$(ng_s "$id" .ns)
  ng_j -c --arg f "$f" '.fichas[$f] | del(.sum)' >"$MAN"; ng_dest "$ns" >"$DES"; screen_ng_site "$ns" "$id"
}
ng_a_formulario() { # lee el archivo escrito a mano y lo abre como formulario
  local id=$1 f ns x MAN="$TMP/ng.man.json" DES="$TMP/ng.des.json"; f=$(ng_s "$id" .f); ns=$(ng_s "$id" .ns)
  [[ $(ng_s "$id" .hecho) == true ]] && { ng_abrir "$id"; return; }
  [[ $ns ]] || { toast info 'Assign it to a namespace first, with a'; return; }
  [[ $(ng_s "$id" .unico) == true ]] || { toast err 'The file has several sites: split them first'; return; }
  ng_dest_mano "$ns" && { toast err 'The targets of this namespace were edited by hand'; return; }
  ng_dest "$ns" >"$DES"; x=$({ command -v docker >/dev/null && timeout 8 docker ps -q >/dev/null 2>&1 && ng_conts; } 2>/dev/null | jq -Rnc --slurpfile d "$DES" 'reduce (inputs | split("\u001f") | select(.[2] != "" and .[2] != "host")) as $c ({}; .[$c[2]] = ($c[0] | ascii_downcase | gsub("[^a-z0-9]"; "-"))) | reduce $d[0][] as $x (.; .[$x.d] = $x.n)')
  ng_awk -v volcado=1 -f "$DIR/lib/nginx.awk" "$f" | mjq -Rnc --slurpfile j "$TMP/ng.json" --argjson n "${x:-null}" 'include "nginx"; [inputs] | convertir($j[0]; $n // {})' >"$TMP/ng.conv" 2>"$TMP/err" || { err_text; toast err "It could not be understood: $REPLY"; return; }
  if ! jq -e .ficha "$TMP/ng.conv" >/dev/null; then
    x=$(jq -r '"\(.no) \(.q)"' "$TMP/ng.conv"); case $x in
      otros*) x="it defines «${x#* }» for the whole nginx" ;; varios*) x='it has more than one main block' ;; puerto*) x="it listens on ${x#* }, and the form only handles 80 and 443" ;; name*) x='it has no ordinary domain name' ;; bloque*) x="it uses a «${x#* }» block" ;; esac
    toast info "Better left as text: $x"; return
  fi
  jq -c .ficha "$TMP/ng.conv" >"$MAN"; jq -c --slurpfile c "$TMP/ng.conv" '. as $a | $a + [$c[0].destinos[] | select(.n as $n | $a | any(.n == $n) | not) | . + {c: ""}] | sort_by(.n)' "$DES" >"$DES.n" && mv "$DES.n" "$DES"
  screen_ng_site "$ns" "$id" 1
}
screen_ng_site() { # namespace sitio [1 = viene de un archivo a mano]. Usa MAN y DES
  eval "$list_vars"
  local ns=$1 sid=$2 conv=${3:-} NOMARK=1 ROWC=dp_color ORI="$TMP/ng.ori.json" f='' huella=- sitio a id i v n ch; local -a SPEC=('WHAT|19' 'PATH OR NAME|24' 'VALUE|*') HK
  if [[ $sid ]]; then f=$(ng_s "$sid" .f); ng_hash "$f"; huella=$REPLY; fi
  if [[ $sid && ! $conv ]]; then cp "$MAN" "$ORI"; else echo '{}' >"$ORI"; fi
  HK=('↑↓|move' 'enter|change' 'n|add path or domain' 'd|remove' 'v|preview' 'x|review and apply' 'q|back')
  ng_fill ng_f_rows
  while :; do
    cmp -s "$MAN" "$ORI" && ch='' || ch='● not applied'
    tbl_show "NGINX ▸ $ns ▸ $(ng_get '.doms[0]')" "$ch "; read_key 5; list_key && continue; a=$KEY; list_id; id=$REPLY; i=${id#*:}
    case $a in
      ENTER|e|RIGHT) case $id in
          dom:*) ask 'DOMAIN' 'domain' "$(ng_get --argjson i "$i" '.doms[$i]')" 'app.example.com' || continue; ng_doms_ok "$REPLY" || continue; [[ $REPLY != *' '* ]] || { toast err 'Just one: add the others with n'; continue; }
            ng_ed '.doms[$i] = $d | .doms |= reduce .[] as $x ([]; if index($x) then . else . + [$x] end)' --argjson i "$i" --arg d "$REPLY" ;;
          loc:*) v=$(ng_get --argjson i "$i" '.rutas[$i].r'); popup "PATH ${v:0:40}" 'r|Change the path and its options' 'o|Change where it goes' 'l|Extra nginx lines' 'd|Remove' || continue
            case $REPLY in r) ng_ruta_form "$i" ;; l) ng_extra ".rutas[$i].extra" "lines of location $v" ;; d) a=d ;;
              o) cp "$DES" "$DES.o"; ng_a_donde || continue; n=$REPLY; cp "$MAN" "$MAN.o"; ng_ed '.rutas[$i] = ({r: .rutas[$i].r, extra: (if $n.t == "raw" then "" else .rutas[$i].extra // "" end)} + $n)' --argjson i "$i" --argjson n "$n"
                case $(jq -r .t <<<"$n") in dir|redir) ng_ruta_form "$i" || { mv "$MAN.o" "$MAN"; mv "$DES.o" "$DES"; } ;; raw) ng_extra ".rutas[$i].extra" "lines of location $v" ;; esac ;; esac ;;
          https) ng_https ;; redir|canon|log) ng_ed ".$id |= not" ;;
          max) local -a F_LABEL=('maximum upload') F_VAL=("$(ng_get .max)") F_TYPE=(text) F_HINT=('the largest file that can be uploaded: 50m, 2g · 0 no limit · empty: 1m'); form 'MAXIMUM UPLOAD' 'ACCEPT' || continue
            v=${F_VAL[0]// /}; v=${v,,}; v=${v%b}; [[ $v =~ ^([0-9]+[kmg]?)?$ ]] || { toast err 'Write it as 50m or 2g'; continue; }; ng_ed '.max = $v' --arg v "$v" ;;
          esp) local -a F_LABEL=('maximum wait') F_VAL=("$(ng_get .esp)") F_TYPE=(text) F_HINT=('how long to wait for the application: 120s, 10m · empty: 60s'); form 'MAXIMUM WAIT' 'ACCEPT' || continue
            v=${F_VAL[0]// /}; v=${v,,}; [[ $v =~ ^[0-9]+$ ]] && v+=s; [[ $v =~ ^([0-9]+[smh])?$ ]] || { toast err 'Write it as 120s or 10m'; continue; }; ng_ed '.esp = $v' --arg v "$v" ;;
          ext) ng_extra .extra 'extra lines of the domain' ;;
        esac ;;
      n) popup 'ADD' 'r|A path' 'd|Another domain' || continue
        if [[ $REPLY == d ]]; then ask 'ANOTHER DOMAIN' 'domain' '' 'www.example.com' || continue; ng_doms_ok "$REPLY" || continue; ng_ed '.doms |= (. + ($d | split(" ")) | reduce .[] as $x ([]; if index($x) then . else . + [$x] end))' --arg d "$REPLY"
        else cp "$DES" "$DES.o"; ng_a_donde || continue; cp "$MAN" "$MAN.o"; n=$REPLY; ng_ed '.rutas += [{r: (if any(.rutas[]; .r == "/") then "/path/" else "/" end)} + $n]' --argjson n "$n"; i=$(ng_get '.rutas | length - 1'); ng_ruta_form "$i" || { mv "$MAN.o" "$MAN"; mv "$DES.o" "$DES"; continue; }
          [[ $(jq -r .t <<<"$n") == raw ]] && ng_extra ".rutas[$i].extra" 'lines of the path'; fi ;;
      d|DEL) ;;
      v) ng_sitio_texto true || continue; PMODE=code pager "$(ng_get '.doms[0]')" 0 ng_d_ver "$TMP/ng.sal"; continue ;;
      x) ng_aplicar && return ;;
      q|ESC|LEFT) [[ $ch ]] && { confirm 'LEAVE WITHOUT APPLYING' 'The changes you made will be lost.' || continue; }; return ;;
      *) continue ;;
    esac
    [[ $a == @(d|DEL) ]] && case $id in
      dom:*) (($(ng_get '.doms | length') > 1)) && ng_ed 'del(.doms[$i])' --argjson i "$i" || toast info 'At least one domain has to stay' ;;
      loc:*) ng_ed 'del(.rutas[$i])' --argjson i "$i" ;; ext) ng_ed '.extra = ""' ;; max|esp) ng_ed ".$id = \"\"" ;; https) ng_ed '.https = "no"' ;; *) toast info 'This line cannot be removed' ;; esac
    ng_fill ng_f_rows
  done
}
ng_sitio_texto() { # hay_certificado: deja el archivo en $TMP/ng.sal
  if [[ $f ]]; then sitio=${f##*/}; sitio=${sitio%.apagado}; sitio=${sitio%.conf}; else sitio=$(ng_get '.doms[0]'); sitio=${sitio/#\*/comodin}; fi
  ng_texto "$MAN" "$ns" "$sitio" "$1" "$DES" "$TMP/ng.sal" 2>"$TMP/err" || { err_text; toast err "$REPLY"; return 1; }
}
ng_aplicar() { # rc 0 si quedó aplicado. Usa las variables de screen_ng_site
  local dst d c hay=true pedir=0 rc nota old="$TMP/ng.old" p; local -a DD
  (($(ng_get '.rutas | length'))) || { toast err 'It has no paths: add one with n'; return 1; }
  ng_repe "$(ng_get '.doms | join(" ")')" "$f" || return 1
  ng_sitio_texto true || return 1; dst=${f:-$NG_DIR/hekaton/$ns/$sitio.conf}; [[ ! $f && ( -e $dst || -e $dst.apagado ) ]] && { toast err "There is already a file ${dst##*/} in $ns: turn it on or delete it"; return 1; }
  : >"$old"; [[ $f ]] && cat "$f" >"$old"
  if cmp -s "$TMP/ng.sal" "$old"; then toast info 'There are no changes to apply'; return 1; fi
  ng_revisar "$(ng_get '.doms[0]')" "$old" "$TMP/ng.sal" || return 1
  mapfile -t DD < <(ng_get '.doms[]'); c=$(ng_get .crt)
  if [[ $(ng_get .https) == le ]]; then
    ng_priv 'Checking the certificate…' ng_le_hay "$c" "${DD[@]}"; rc=$?
    case $rc in 0) ;; 100) return 1 ;; 1) hay=false pedir=1 ;; *) pedir=1 ;; esac
    ((pedir)) && { ng_le_pregunta "$hay" "${DD[@]}" || return 1; [[ $REPLY == p ]] || pedir=0; }
  fi
  if [[ $conv ]]; then nota='turned into a form'; elif [[ $f ]]; then nota='changed'; else nota='created'; fi
  ng_sitio_texto "$hay" && ng_grabar "$nota" || return 1
  if ((pedir)); then
    local cn=${c%/*}; ng_priv "Requesting the certificate from Let's Encrypt…" ng_le "${cn##*/}" "$NG_ACME" "$NG_BIN" "${DD[@]}"; rc=$?
    ((rc)) && { ng_le_mal "$([[ $hay == false ]] && echo 'The domain is working without https. Once fixed, open it and press x to retry.')"; return 0; }
    ng_load || return 0
    [[ $hay == false ]] && { f=$dst; ng_hash "$f"; huella=$REPLY; ng_sitio_texto true && ng_grabar 'with certificate' || return 0; }
  fi
  ng_load; ((NG_PARADO)) && { ng_bien 'Saved'; return 0; }
  d=${DD[0]/#\*/prueba}; [[ $(ng_get .https) == no ]] && p=0 || p=1; spin "Trying $d…" ng_pide "$d" "$p"; ng_codigo "$d" "$(<"$TMP/out")"; return 0
}
ng_le_pregunta() { # hay_certificado dominios...: REPLY = p pedirlo, d seguir sin pedirlo
  local hay=$1 d; shift
  local -a Q=("$*" '' "$([[ $hay == true ]] && echo 'Its certificate does not cover all its domains, or has expired.' || echo 'It has no certificate yet.')" "It can be requested from Let's Encrypt, accepting its terms of use." '' 'For that the domain has to point to this server' 'and port 80 has to be open to the internet.')
  for d; do getent ahosts "$d" >/dev/null 2>&1 || Q+=("⚠ $d does not point anywhere yet"); done
  local -a POPUP_TXT=("${Q[@]:0:ROWS - 12}" ''); popup_txt 'CERTIFICATE' 'p|Apply and request it now' "d|$([[ $hay == true ]] && echo 'Apply and keep the current one' || echo 'Apply without https for now')"
}
ng_le_mal() { # cómo quedó el dominio: muestra por qué certbot no pudo
  cp "$TMP/err" "$TMP/ng.certbot"; ng_load
  { echo '## The certificate could not be obtained'; echo; [[ $1 ]] && { echo "$1"; echo; }; sanitize <"$TMP/ng.certbot" | tail -n 25; } >"$TMP/ng.msj"
  PMODE=text pager 'CERTIFICATE' 0 cat "$TMP/ng.msj"
}
ng_grabar() { # nota: aplica $TMP/ng.sal en dst
  plan_new; ng_base "$ns" || return 1
  [[ $f ]] && cmp -s "$f" "$TMP/ng.sal" && return 0   # ya está así: solo faltaba el certificado
  ng_dest "$ns" >"$TMP/ng.da"; [[ $(jq -cS . "$TMP/ng.da") == "$(jq -cS . "$DES")" ]] || ng_dest_plan "$ns" "$DES"
  plan_poner "$dst" "$TMP/ng.sal" "$huella"; ng_key "$dst"; plan nota "$REPLY" "$dst" "$1"
  ng_run 'Applying…'; case $? in 0) return 0 ;; 100) return 1 ;; esac
  ng_mal 'v|Go back and fix it'; return 1
}

# ── historial ───────────────────────────────────────────────────────────────
ng_d_rev() { # clave: de la más nueva a la más vieja
  local n t q p m u=1; tac "$NG_VAR/$1/registro" | while IFS=$US read -r n t q p m; do
    [[ -e $NG_VAR/$1/$n.conf ]] && m=${m:-'as it was'}; printf '%s%s%s%s%(%d/%m/%y %H:%M)T%s%s%s%s%s%s\n' "$n" "$US" "$n$( ((u)) && echo ' ◀')" "$US" "$t" "$US" "$q" "$US" "$m" "$US" "${p#"$NG_DIR"/}"; u=0; done
}
ng_d_revdiff() { local v="$NG_VAR/$1/$2.conf" w="$NG_VAR/$1/$3.conf"; [[ -e $v ]] || v=/dev/null; ng_d_diff "$v" "$w"; }
screen_ng_rev() { # clave
  eval "$list_vars"
  local k=$1 NOMARK=1 a r p h EMPTY='no changes made from HEKATON'; local -a SPEC=('N|5' 'DATE|14' 'WHO|14|80' 'WHAT|26' 'FILE|*') HK=('↑↓|move' 'enter|actions' 'x|go back to this one' 'c|what changed' 'v|view' 'q|back')
  [[ -e $NG_VAR/$k/registro ]] || { toast info 'No history yet: it builds up from the changes you make in HEKATON'; return; }
  ng_fill ng_d_rev "$k"
  while :; do
    tbl_show "HISTORY ▸ ${k#fuera-}" "${#ID[@]} "; read_key 5; list_key && continue; a=$KEY; list_id; r=$REPLY
    [[ $a == ENTER ]] && { popup "VERSION $r" 'x|Go back to this version' 'c|What changed since the previous one' 'v|View the file' && a=$REPLY || continue; }
    case $a in q|ESC|LEFT) return ;; x|c|v) ;; *) continue ;; esac
    h="$NG_VAR/$k/$r.conf"; [[ -e $h ]] || { toast info 'It was deleted or moved in that step: there is no saved file'; continue; }
    [[ -r $h ]] || { toast err 'Your user cannot read it: run HEKATON with sudo'; continue; }
    case $a in
      v) PMODE=code pager "VERSION $r" 0 ng_d_ver "$h" ;;
      c) for ((a = r - 1; a > 0; a--)); do [[ -e $NG_VAR/$k/$a.conf ]] && break; done; PMODE=diff pager "CHANGES ▸ VERSION $r" 0 ng_d_revdiff "$k" "$a" "$r" ;;
      x) ng_volver "$k" "$h" "$r"; ng_fill ng_d_rev "$k" ;;
    esac
  done
}
ng_volver() { # clave archivo_guardado número: lo pone donde está hoy, o donde estaba si se borró
  local p x old="$TMP/ng.old" D; p=$(tail -n 1 "$NG_VAR/$1/registro" | cut -d"$US" -f4); p=${p%.apagado}; [[ -L $p ]] && p=$(realpath "$p")
  : >"$old"; [[ -e $p ]] && cat "$p" >"$old"; cmp -s "$old" "$2" && { toast info 'It is the one in use'; return; }
  if [[ $1 != _destinos-* ]]; then D=$(ng_awk -f "$DIR/lib/nginx.awk" "$2" | awk -F"$US" '$1 == "S" { print $7 }' | tr '\n' ' '); [[ $p == "$NG_CONF" ]] || ng_repe "$D" "$p" || return; fi
  ng_revisar "BACK TO $3" "$old" "$2" || return
  plan_new; if [[ $p == "$NG_DIR/hekaton/"* ]]; then x=${p#"$NG_DIR/hekaton/"}; ng_base "${x%%/*}" || return; fi
  [[ -e $p.apagado ]] && plan quitar "$p.apagado" ''
  x="$NG_DIR/sites-available/${p##*/}"
  if [[ $p == "$NG_DIR/sites-enabled/"* && ! -e $p && -d ${x%/*} && ! -e $x ]]; then plan_poner "$x" "$2" -; plan enlace "$p" "$x"; else plan_poner "$p" "$2"; fi   # en Debian va con enlace
  plan nota "$1" "$p" "back to $3"; ng_hacer 'Going back…' "In use: version $3"
}
ng_d_hist() {
  local d n t q p m; for d in "$NG_VAR"/*/; do d=${d%/}; [[ -s $d/registro ]] || continue; IFS=$US read -r n t q p m < <(tail -n 1 "$d/registro")
    printf '%s%s%s%s%s%s%(%d/%m/%y %H:%M)T%s%s%s%s\n' "${d##*/}" "$US" "$(sed 's/^fuera-//' <<<"${d##*/}")" "$US" "$n" "$US" "$t" "$US" "$m" "$US" "${p#"$NG_DIR"/}"; done
}
screen_ng_hist() {
  eval "$list_vars"
  local NOMARK=1 id EMPTY='no histories yet · they build up from the changes you make in HEKATON'; local -a SPEC=('FILE|*' 'CHANGES|8r' 'LAST|14' 'WHAT|26' 'PLACE|40|110') HK=('↑↓|move' 'enter|open' '/|filter' 'q|back')
  ng_fill ng_d_hist
  while :; do
    tbl_show 'NGINX ▸ HISTORIES' "${#ID[@]} "; read_key 5; list_key && continue; list_id; id=$REPLY
    case $KEY in ENTER|RIGHT) [[ $id ]] && { screen_ng_rev "$id"; ng_fill ng_d_hist; } ;; q|ESC|LEFT) return ;; esac
  done
}
