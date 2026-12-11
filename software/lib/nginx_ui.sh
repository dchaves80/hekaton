# shellcheck shell=bash
# Pantallas de nginx: namespaces, dominios, destinos, formulario de un dominio e historial.

NG_POLL=0 NG_T=-99 NG_TC=-99 NG_PARADO=0 NG_ERR='' NG_QUE=''
# $st: estado de los destinos y certificados, lo deja ng_poll
JQN='($st | split("\n") | map(split(" "))) as $w | ([$w[] | select(.[0] == "T") | {key: .[1], value: .[2]}] | from_entries) as $T
  | ([$w[] | select(.[0] == "C") | {key: .[1], value: {d: (.[2] | tonumber), ok: (.[3] == "ok")}}] | from_entries) as $C | .fichas as $fi | def us: "\u001f"; def f: map(if . == null then "" else tostring end) | join(us);
  def dest: [.rutas[] | .d // empty | select(. != "")] | unique; def caidos: dest | map(select($T[.] == "0")); def cert: [.doms[] | $C[sub("^\\*"; "prueba")] // empty];
  def dias: cert | map(.d) | min;
  def pend: .hecho and ($fi[.f].https == "le") and (.ssl | not);
  def estado: if .off then "apagado" elif (dest | length > 0) and (caidos | length) == (dest | length) then "destino caído" elif caidos != [] then "\(caidos | length) de \(dest | length) caídos"
    elif pend then "falta certificado" elif .ssl and (cert | any(.d < 0)) then "cert. vencido" elif .ssl and (cert | any(.ok | not)) then "cert. de otro" elif .ssl and (cert != []) and dias < 15 then "vence pronto"
    elif any(dest[]; $T[.] == null) then "···" else "anda" end;
  def grave: estado as $e | if $e == "apagado" or $e == "anda" or $e == "···" then 0 elif $e == "vence pronto" then 1 else 2 end;
  def https: if .ssl | not then "no" elif cert == [] then "sí" elif dias < 0 then "vencido" else "\(dias) días" end;
  def propia($s): .t == "return" and ([.v | scan("https?://([^/$]+)") | .[0]][0] as $h | $h != null and ($s.doms | index($h)) != null);
  def ir: . as $s | [.rutas[] | select(propia($s) | not)] | (if . == [] then $s.rutas else . end) | map(.r + (if .t == "proxy" then " ▸ " + (.v | sub("^https?://"; "") | if $s.ns != "" and startswith($s.ns + "_") then .[($s.ns | length) + 1:] else . end | sub("/$"; "")) elif .t == "return" then " ↪ " + (.v | split(" ") | if (.[1] // "") | test("^(https?:|/|\\$)") then .[1] | sub("\\$(request_uri|uri)$"; "") else .[0] end) elif .t == "dir" then " ▤ " + .v else " ▸ " + .v end)) | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end) | join("  ");
  '
ng_st() { [[ -f $TMP/ng.st ]] || : >"$TMP/ng.st"; }
ng_d_ns() { # namespaces: los de HEKATON, los que están sin asignar y todos juntos
  local d; local -a N=(); ng_st; for d in "$NG_DIR"/hekaton/*/; do [[ -d $d ]] && { d=${d%/}; N+=("${d##*/}"); }; done
  # shellcheck disable=SC2016
  ng_j -r --rawfile st "$TMP/ng.st" --arg nn "${N[*]}" "$JQN"'.ups as $u | .sitios as $s
    | def fila($id; $n; $l; $d): ([$l[] | grave] | max // 0) as $g | ([$l[] | select(grave > 0)] | length) as $m
        | [$id, $n, ($l | length), $d, (if $l == [] then "vacío" elif $m == 0 then "todo bien" else "\($m) para mirar" end), ([$l[] | select(grave > 0) | "\(.doms[0] // "_"): \(estado)"][:3] | join(" · "))] | f;
    (($nn | split(" ") | map(select(. != "")))[] as $n | fila($n; $n; [$s[] | select(.ns == $n)]; [$u[] | select(.n | startswith($n + "_"))] | length)),
    (if any($s[]; .ns == "") then fila("-"; "sin asignar"; [$s[] | select(.ns == "")]; "") else empty end), fila("*"; "todos"; $s; "")'
}
ng_d_sitios() { # namespace, - sin asignar, * todos
  ng_st
  # shellcheck disable=SC2016
  ng_j -r --rawfile st "$TMP/ng.st" --arg ns "$1" --arg dir "$NG_DIR/" "$JQN"'.sitios[] | select($ns == "*" or .ns == ($ns | if . == "-" then "" else . end))
    | [.id, ((.doms[0] // "cualquiera") + (if .doms | length > 1 then " +\(.doms | length - 1)" else "" end)), (if $ns == "*" then if .ns == "" then "—" else .ns end else empty end), ir, https, estado, (if .hecho then "formulario" else "por partes" end), (.f | ltrimstr($dir) | ltrimstr("hekaton/") | ltrimstr("sites-enabled/")), (.doms | join(" "))] | f'   # el último no se ve: es para que el filtro encuentre todos los nombres
}
ng_d_dest() { # namespace
  ng_st
  # shellcheck disable=SC2016
  ng_dest "$1" | jq -r --rawfile st "$TMP/ng.st" --slurpfile j "$TMP/ng.json" --arg ns "$1" '([$st | split("\n")[] | split(" ") | select(.[0] == "T") | {key: .[1], value: .[2]}] | from_entries) as $T
    | .[] | . as $x | [$j[0].sitios[] | select(any(.rutas[]; .v // "" | test("^https?://" + $ns + "_" + $x.n + "(/|$)")))] as $u
    | [.n, .n, (if .e == "https" then "https://" else "" end) + .d, .c, ({"1": "responde", "0": "caído"}[$T[.d] // ""] // "···"), ([$u[].doms[0]] | if . == [] then "nadie" else join(", ") end)] | map(tostring) | join("\u001f")'
}
ng_color() {
  local v; for v in "${@:2:7}"; do case $v in
    'destino caído'|*' caídos'|'falta certificado'|'cert. vencido'|'cert. de otro'|'caído') RC=$RED; return ;;
    'vence pronto'|*' para mirar') RC=$YEL; return ;; 'apagado'|'vacío') RC=$DIM; return ;; esac; done; return 0
}
ng_load() { spin 'Leyendo la configuración de nginx…' ng_scan || { err_text; toast err "$REPLY"; return 1; }; NG_T=-99 NG_TC=-99; NG_MUDOS=$(tail -1 "$TMP/out"); }
ng_tick() { # rc 0 si hay estado nuevo para mostrar
  local c=0
  if ((NG_POLL)); then kill -0 "$NG_POLL" 2>/dev/null && return 1; wait "$NG_POLL" 2>/dev/null; NG_POLL=0 NG_T=$SECONDS; return 0; fi
  ((SECONDS - NG_T >= 8)) && { ((SECONDS - NG_TC >= 90)) && c=1 NG_TC=$SECONDS; ng_poll $c </dev/null >/dev/null 2>&1 & NG_POLL=$!; }
  return 1
}
ng_fill() { "$@" >"$TMP/ng.rows" 2>/dev/null && tbl_fill "$TMP/ng.rows"; }
ng_s() { ng_j -r --arg id "$1" ".sitios[] | select(.id == \$id) | $2"; }   # dato de un sitio
ng_nombre() { REPLY=$(ng_s "$1" '.doms[0] // "cualquiera"'); }

# ── avisos comunes ──────────────────────────────────────────────────────────
ng_mal() { # opciones...: cuenta por qué no se aplicó. REPLY = opción
  local -a POPUP_TXT; mapfile -t POPUP_TXT < <(printf '%s\n\n%s\n\n' "$NG_QUE" "$NG_ERR" | fold -s -w $((COLS > 90 ? 78 : COLS - 12)))
  POPUP_TXT+=('Todo quedó como estaba antes.' ''); popup_txt 'NO SE APLICÓ' "$@"
}
ng_bien() { if ((NG_PARADO)); then toast info "$1 · nginx está detenido: se usa cuando arranque"; else toast ok "$1"; fi; }
ng_hacer() { # mensaje listo: corre el plan y vuelve a leer todo
  ng_run "$1"; case $? in 0) ng_load; ng_bien "$2"; return 0 ;; 100) return 1 ;; esac
  ng_mal 'v|Volver'; return 1
}
ng_d_diff() { # viejo nuevo
  local a="$TMP/ng.da" b="$TMP/ng.db"; { [[ -s $1 ]] && ng_tapar <"$1"; } >"$a"; ng_tapar <"$2" >"$b"
  if cmp -s "$1" "$2"; then echo 'No cambia nada.'; elif cmp -s "$a" "$b"; then echo 'Solo cambia una clave, que no se muestra, o la ficha interna.'
  elif [[ -s $a ]]; then diff -U 3 "$a" "$b" | tail -n +3; else sed 's/^/+/' "$b"; fi; return 0
}
ng_revisar() { local -a PKEYS=('x|aplicar'); PMODE=diff pager "REVISAR ▸ $1" 0 ng_d_diff "$2" "$3"; [[ $? == 10 ]]; }
ng_d_ver() { ng_tapar <"$1"; }
ng_d_trozo() { local l; ng_s "$1" '.bl[] | "\(.l1) \(.l2)"' | while read -r a b; do sed -n "${a},${b}p" "$2"; echo; done | ng_tapar; }
ng_pick_ns() { # título [con salida]: REPLY = namespace, - para dejarlo sin asignar
  local d; local -a O=() N=()
  for d in "$NG_DIR"/hekaton/*/; do [[ -d $d ]] && { d=${d%/}; N+=("${d##*/}"); O+=("${#N[@]}|${d##*/}"); }; done
  O+=('n|Un namespace nuevo'); [[ ${2:-} ]] && O+=('s|Sin asignar: sacarlo de los namespaces')
  popup "$1" "${O[@]}" || return 1
  case $REPLY in n) ng_ask_ns ;; s) REPLY=- ;; *) REPLY=${N[REPLY - 1]} ;; esac
}
ng_ask_ns() {
  ask 'NAMESPACE NUEVO' nombre '' 'el proyecto: letras minúsculas, números y guiones' || return 1
  [[ $REPLY =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]] || { toast err 'Solo letras minúsculas, números y guiones'; return 1; }
}

# ── portada de nginx ────────────────────────────────────────────────────────
screen_nginx() {
  eval "$list_vars"
  local NOMARK=1 ROWC=ng_color a id on=0 t0=-99 EMPTY='no hay nada configurado · creá un namespace con n' NG_MUDOS=0; local -a HK SPEC=('NAMESPACE|20' 'DOMINIOS|8r' 'DESTINOS|8r' 'ESTADO|15' 'QUÉ PASA|*')
  ng_bin || { toast info 'No encontré nginx en esta máquina · se instala con  sudo apt install nginx'; return; }
  ng_find; ng_load || return; ng_fill ng_d_ns
  while :; do
    ng_tick && ng_fill ng_d_ns
    ((SECONDS - t0 >= 3)) && { ng_on && on=1 || on=0; t0=$SECONDS; }
    HK=('↑↓|mover' 'enter|abrir' 'n|nuevo namespace' 'd|borrar' 't|probar la configuración' 'l|logs' 'c|nginx.conf' 'h|historiales' "$( ((on)) && echo 'R|recargar' || echo 'R|arrancar')" 'r|releer' 'q|volver')
    PRE=(); ((NG_MUDOS)) && PRE=("  $YEL⚠ $(pl "$NG_MUDOS" 'archivo' 'archivos'; echo "$REPLY") sin permiso de lectura: abrí HEKATON con sudo" '')
    tbl_show NGINX "$( ((on)) && echo '◉ andando' || echo '○ detenido') · $NG_VER "
    read_key 1; list_key && continue; a=$KEY; list_id; id=$REPLY
    case $a in
      ENTER|RIGHT) [[ $id ]] && screen_ng_sitios "$id" ;;
      n) ng_ask_ns || continue; id=$REPLY; [[ -d $NG_DIR/hekaton/$id ]] && { toast info 'Ese namespace ya existe'; continue; }
        plan_new; ng_base "$id" && ng_hacer 'Creando el namespace…' "Namespace $id creado · con n le sumás un dominio" && screen_ng_sitios "$id" ;;
      d|DEL) ng_ns_borrar "$id" ;;
      t) ng_sudo || continue; if ng_priv 'Probando la configuración…' ng_probar "$NG_BIN"; then toast ok 'La configuración está bien'; else mapfile -t PRE <"$TMP/err"; cp "$TMP/err" "$TMP/ng.prueba"; pager 'PRUEBA DE LA CONFIGURACIÓN' 0 cat "$TMP/ng.prueba"; fi ;;
      l) ng_logs "$(ng_j -r '.h.access_log // "/var/log/nginx/access.log"')" "$(ng_j -r '.h.error_log // "/var/log/nginx/error.log"')" NGINX ;;
      c) local -a PKEYS=('e|editar'); PMODE=code pager "$NG_CONF" 0 ng_d_ver "$NG_CONF"; a=$?; PKEYS=(); ((a == 10)) && ng_editar "$NG_CONF" ;;
      h) screen_ng_hist ;;
      R) ng_priv "$( ((on)) && echo 'Recargando…' || echo 'Arrancando…')" ng_ctl "$( ((on)) && echo r || echo a)" "$NG_BIN" && toast ok 'Listo' || { [[ $? == 100 ]] || { err_text; toast err "$REPLY"; }; }; t0=-99 ;;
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
  [[ $(ng_j -r --arg n "$1" '[.sitios[] | select(.ns == $n)] | length') == 0 ]] || { toast err 'Todavía tiene dominios: movelos a otro o borralos antes'; return; }
  local f="$NG_DIR/hekaton/$1/_destinos.conf" u
  u=$(ng_j -r --arg n "$1" '[.sitios[] | select(any(.rutas[]; .v // "" | test("^https?://" + $n + "_"))) | .doms[0]] | join(", ")'); [[ $u ]] && { toast err "Sus destinos los usa $u"; return; }
  confirm "BORRAR ▸ $1" 'Se borra el namespace y sus destinos.' 'No tiene dominios, así que ningún sitio cambia.' || return
  plan_new; [[ -e $f ]] && { plan quitar "$f" ''; plan nota "_destinos-$1" "$f" 'borrado'; }; plan rmdir "$NG_DIR/hekaton/$1"; ng_hacer 'Borrando…' 'Namespace borrado'
}
ng_logs() { # pedidos errores título
  local f; popup "LOGS ▸ $3" 'a|Pedidos' 'e|Errores' || return; [[ $REPLY == a ]] && f=$1 || f=$2
  case $f in off|/dev/null) toast info 'Este sitio no guarda ese registro'; return ;; syslog:*|stderr|/dev/std*) toast info "Lo manda a $f"; return ;; esac
  [[ $f == /* ]] || f="$NG_DIR/$f"
  [[ -r $f ]] || ng_sudo || return
  pager "LOGS ▸ $3" 1 ng_tail "$f"
}
ng_tail() { if [[ -r $1 ]]; then tail -n 1000 "$1"; elif ((EUID)); then sudo -n tail -n 1000 "$1"; else tail -n 1000 "$1"; fi; }

# ── dominios ────────────────────────────────────────────────────────────────
screen_ng_sitios() { # namespace, - o *
  eval "$list_vars"
  local ns=$1 NOMARK=1 ROWC=ng_color a id t f u EMPTY='todavía no hay dominios · creá uno con n'; local -a HK SPEC O
  case $ns in -) t='sin asignar' EMPTY='no queda nada sin asignar' ;; '*') t='todos' ;; *) t=$ns ;; esac
  SPEC=('DOMINIO|*'); [[ $ns == '*' ]] && SPEC+=('NAMESPACE|14'); SPEC+=('A DÓNDE VA|46' 'HTTPS|8' 'ESTADO|17' 'SE EDITA|10|120' 'ARCHIVO|30|150'); [[ $ns == '*' ]] && { SPEC=("${SPEC[@]/|46/|34}"); SPEC=("${SPEC[@]/|150/|172}"); }   # con todos juntos, lugar para el dominio
  ((COLS < 110)) && SPEC=("${SPEC[@]/%|46/|24}") && SPEC=("${SPEC[@]/%|34/|18|90}")
  HK=('↑↓|mover' 'enter|acciones'); [[ $ns == [*-] ]] || HK+=('n|nuevo dominio' 'D|destinos')
  HK+=('a|asignar a un namespace' 's|prender/apagar' 'v|ver el archivo' 'e|editar' 'l|logs' 'h|historial' 'd|borrar' '/|filtrar' 'r|releer' 'q|volver')
  ID=() ROW=(); ng_fill ng_d_sitios "$ns"
  while :; do
    ng_tick && ng_fill ng_d_sitios "$ns"
    tbl_show "NGINX ▸ $t" "$(pl ${#ID[@]} 'sitio' 'sitios'; echo "$REPLY") "
    read_key 1; list_key && continue; a=$KEY; list_id; id=$REPLY
    if [[ $a == @(ENTER|RIGHT) && $id ]]; then
      O=('e|Editar' "a|$([[ $(ng_s "$id" .ns) ]] && echo 'Mover a otro namespace' || echo 'Asignar a un namespace')" "s|$([[ $(ng_s "$id" .off) == true ]] && echo 'Prender' || echo 'Apagar')" 'v|Ver el archivo')
      [[ $(ng_s "$id" .hecho) == true ]] && O+=('i|Editar todas sus partes' 't|Editar como texto') || O+=('t|Editar como texto' 'f|Pasar al formulario corto')
      ng_nombre "$id"; popup "$REPLY" "${O[@]}" 'p|Probarlo ahora' 'l|Logs' 'h|Historial: atrás y adelante' 'd|Borrar' && a=$REPLY || continue
    fi
    case $a in
      n) [[ $ns == [*-] ]] && { toast info 'Los dominios nuevos se crean adentro de un namespace'; continue; }; ng_nuevo "$ns" ;;
      D) [[ $ns == [*-] ]] && continue; screen_ng_dest "$ns" ;;
      r) ng_load ;; q|ESC|LEFT) return ;;
      *) [[ $id ]] || continue; f=$(ng_s "$id" .f); ng_nombre "$id"; u=$REPLY
        case $a in
          e) if [[ $(ng_s "$id" .hecho) == true ]]; then ng_abrir "$id"; else screen_ng_partes "$id"; fi ;;
          i) if [[ $(ng_s "$id" .hecho) == true ]]; then confirm 'TODAS LAS PARTES' 'Muestra todo lo que tiene el archivo, no solo lo del formulario.' 'Si cambiás algo por acá, después se sigue editando por acá.' || continue; fi; screen_ng_partes "$id" ;;
          t) if [[ $(ng_s "$id" .hecho) == true ]]; then confirm 'EDITAR COMO TEXTO' 'Si lo cambiás a mano, deja de abrirse con el formulario corto.' 'Después se puede volver con «pasar al formulario corto».' || continue; fi; ng_editar "$f" ;;
          f) ng_a_formulario "$id" ;; a) ng_mover "$id" ;; s) ng_prender "$id" ;; d|DEL) ng_borrar "$id" ;;
          p) ng_probar_sitio "$id" ;;
          v) local -a PKEYS=('e|editar como texto' 'o|el archivo completo'); [[ $(ng_s "$id" .unico) == true ]] && PKEYS=('e|editar como texto')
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
  [[ $d ]] || { toast info 'No tiene un nombre que se pueda probar'; return; }
  spin "Probando $d…" ng_pide "$d" "$s"; c=$(<"$TMP/out"); ng_codigo "$d" "$c"
}
ng_codigo() { # texto código
  case $2 in 000|'') toast err "$1: no contestó" ;; 502|503|504) toast err "$1: nginx anda, pero el destino no contesta ($2)" ;; 5*) toast err "$1: la aplicación contestó con error ($2)" ;; *) toast ok "$1: contesta ($2)" ;; esac
}
ng_dep() { # archivo: REPLY = quiénes usan algo definido en él
  local n f o=''; local -a FS; mapfile -t FS < <(ng_j -r --arg f "$1" '[.sitios[] | select(.off | not) | .f] | unique[] | select(. != $f)'); ((${#FS[@]})) || { REPLY=''; return 1; }
  while IFS= read -r n; do n=${n//$/\\$}; f=$(grep -lE "(^|[^A-Za-z0-9_])$n([^A-Za-z0-9_]|\$)" "${FS[@]}" 2>/dev/null | sed 's#.*/##' | paste -sd' '); [[ $f ]] && o+="$f "; done < <(ng_j -r --arg f "$1" '.defs[] | select(.f == $f) | .n')
  REPLY=$(tr ' ' '\n' <<<"$o" | grep . | sort -u | paste -sd' '); [[ $REPLY ]]
}
ng_prender() {
  local id=$1 f b n k real; f=$(ng_s "$id" .f); ng_nombre "$id"; n=$REPLY; ng_key "$f"; k=$REPLY; local -a Q=("$(ng_s "$id" '.doms | join(" ") | if . == "" then "Atiende los dominios que no son de otro sitio." else . end')")
  plan_new
  if [[ $(ng_s "$id" .off) == true ]]; then
    ng_repe "$(ng_s "$id" '.doms | join(" ")')" "$f" || return
    case $f in *.apagado) b=${f%.apagado}; plan_poner "$b" "$f" -; plan quitar "$f" '' ;; *) b="$NG_DIR/sites-enabled/${f##*/}"; plan enlace "$b" "$f" ;; esac
    plan nota "$k" "$b" 'prendido'; confirm "PRENDER ▸ $n" "${Q[@]}" 'Empieza a atender pedidos ahora.' && ng_hacer 'Prendiendo…' "$n prendido"; return
  fi
  [[ $(ng_s "$id" .unico) == true ]] || { toast err 'Comparte archivo con otros dominios: con a lo separás a un namespace y ahí se apaga solo'; return; }
  case $f in
    "$NG_DIR/hekaton/"*|"$NG_DIR/conf.d/"*) plan_poner "$f.apagado" "$f"; plan quitar "$f" ''; plan nota "$k" "$f.apagado" 'apagado' ;;
    "$NG_DIR/sites-enabled/"*) real="$NG_DIR/sites-available/${f##*/}"
      if [[ -L $f ]]; then plan quitar "$f" ''; elif [[ -e $real ]]; then toast err "En sites-available hay otro ${f##*/} distinto: asignalo a un namespace para poder apagarlo"; return
      else plan_poner "$real" "$f" -; plan quitar "$f" ''; fi; plan nota "$k" "$real" 'apagado' ;;
    *) toast err 'Está adentro de nginx.conf: se cambia editándolo'; return ;;
  esac
  ng_dep "$f" && Q+=('' "⚠ Define algo que usan: $REPLY")
  confirm "APAGAR ▸ $n" "${Q[@]}" '' 'Deja de atender pedidos. Su configuración se conserva.' && ng_hacer 'Apagando…' "$n apagado"
}
ng_borrar() {
  local id=$1 f n k r; f=$(ng_s "$id" .f); ng_nombre "$id"; n=$REPLY; ng_key "$f"; k=$REPLY; local -a Q=("$(ng_s "$id" '.doms | join(" ") | if . == "" then "Atiende los dominios que no son de otro sitio." else . end')")
  [[ $(ng_s "$id" .unico) == true && $f != "$NG_CONF" ]] || { toast err 'Comparte archivo con otros dominios: primero separalo, asignándolo a un namespace con a'; return; }
  ng_dep "$f" && Q+=('' "⚠ Define algo que usan: $REPLY")
  confirm "BORRAR ▸ $n" "${Q[@]}" '' 'Se borra su configuración de nginx.' 'Queda en el historial: se puede recuperar.' 'La aplicación y el certificado no se tocan.' || return
  plan_new; plan quitar "$f" ''; [[ -L $f ]] && { r=$(realpath "$f"); [[ $r == "$NG_DIR/sites-available/"* ]] && plan quitar "$r" ''; }
  plan nota "$k" "$f" 'borrado'; ng_hacer 'Borrando…' "$n borrado"
}
# editar un archivo cualquiera como texto: no se aplica nada que nginx no acepte
ng_editar() { # archivo
  local f=$1 r h k t="$TMP/ng.editar.conf"; [[ -L $f ]] && r=$(realpath "$f") || r=$f
  [[ -r $r ]] || { toast err 'Tu usuario no puede leer este archivo: abrí HEKATON con sudo'; return; }
  ng_hash "$r"; h=$REPLY; ng_key "$f"; k=$REPLY; cp "$r" "$t"; chmod 600 "$t"
  while :; do
    edit_file "$t" "${f#"$NG_DIR"/}" || return
    cmp -s "$t" "$r" && { toast info 'Sin cambios'; return; }
    if ng_revisar "${f##*/}" "$r" "$t"; then
      plan_new; plan_poner "$r" "$t" "$h"; plan nota "$k" "$r" 'editado a mano'
      ng_run 'Aplicando…'; case $? in 0) ng_load; ng_bien 'Aplicado'; return ;; 100) ng_borrador "$t" "$f"; return ;; esac
      ng_mal 'e|Seguir editando' 'b|Dejarlo: lo escrito queda como borrador' && [[ $REPLY == e ]] && continue
      ng_borrador "$t" "$f"; return
    fi
    popup 'SIN APLICAR' 'e|Seguir editando' 'b|Salir: lo escrito queda como borrador' 'x|Descartar lo escrito' || continue
    case $REPLY in b) ng_borrador "$t" "$f"; return ;; x) return ;; esac
  done
}
ng_borrador() { local n=${2##*/}; n=${n%.apagado}; draft_save "$1" "${n%.conf}.conf"; toast info "Sin aplicar. Quedó en $REPLY"; }

# ── asignar, mover y separar ────────────────────────────────────────────────
ng_repe() { # dominios archivo_propio: rc 1 si otro sitio prendido ya los atiende
  local x; x=$(ng_j -r --arg d "$1" --arg f "$2" --arg dir "$NG_DIR/" '($d | split(" ") | map(select(. != ""))) as $d | [.sitios[] | select((.off | not) and .f != $f) | . as $s | .doms[] | select(. as $n | $d | index($n) != null) | "\(.) (\($s.f | ltrimstr($dir)))"] | unique | join(", ")')
  [[ ! $x ]] || { toast err "Ya lo atiende otro archivo: $x"; return 1; }
}
ng_resto() { # sitio archivo quedan sacan: parte el archivo; los comentarios pegados arriba van con su bloque
  ng_s "$1" '.bl[] | "\(.l1) \(.l2)"' | awk -v q="$3" -v s="$4" 'FNR == NR { a[++n] = $1; b[n] = $2; next } { l[FNR] = $0; t = FNR }
    END { for (i = 1; i <= n; i++) { j = a[i]; while (j > 1 && l[j - 1] ~ /^[ \t]*#/ && l[j - 1] !~ /^# hekaton \{/) j--; for (k = j; k <= b[i]; k++) m[k] = i }
      for (k = 1; k <= t; k++) if (k in m) { if (m[k] != u && u) print "" > s; u = m[k]; print l[k] > s } else print l[k] > q }' - "$2"
}
ng_mover() {
  local id=$1 f n k ns de real arch dst org e l t="$TMP/ng.mv" u; f=$(ng_s "$id" .f); de=$(ng_s "$id" .ns); ng_nombre "$id"; n=$REPLY
  [[ $(ng_s "$id" .off) == false ]] || { toast info 'Está apagado: prendelo y después asignalo'; return; }
  [[ $f != "$NG_CONF" ]] || [[ $(ng_s "$id" 'all(.bl[]; .ok)') == true ]] || { toast err 'Está mezclado adentro de nginx.conf: hay que separarlo a mano'; return; }
  ng_pick_ns "ASIGNAR ▸ ${n:0:40}" "$de" || return; ns=$REPLY; [[ $ns == "${de:--}" ]] && { toast info 'Ya está ahí'; return; }
  ng_key "$f"; k=$REPLY; arch=${f##*/}; arch=${arch%.conf}; local -a Q=()
  plan_new
  if [[ $ns == - ]]; then ng_salir_ns; return; fi
  ng_base "$ns" || return
  if [[ $(ng_s "$id" .unico) != true || $f == "$NG_CONF" ]]; then   # se lleva solo sus bloques
    [[ $(ng_s "$id" 'all(.bl[]; .ok)') == true ]] || { toast err 'Sus bloques comparten renglón con otra cosa: separalo a mano con e'; return; }
    arch=$n; [[ $n == 'cualquiera' ]] && arch=otros; arch=${arch//[^A-Za-z0-9._-]/_}; rm -f "$t".*; : >"$t.q"; ng_resto "$id" "$f" "$t.q" "$t.s"
    real=$(realpath "$f"); ng_hash "$real"; plan_poner "$real" "$t.q" "$REPLY"; ng_key "$f"; plan nota "$REPLY" "$real" "se separó $n"
    Q+=("Sale de ${f#"$NG_DIR"/}, que se queda con el resto." 'Su texto no cambia.')
  else
    cp "$f" "$t.s"; real=$(realpath "$f")
    if [[ $de && $(ng_s "$id" .hecho) == true ]]; then ng_mover_ficha || return
    else Q+=('Se mueve el archivo. Su texto no cambia.'); fi
    plan quitar "$f" ''
    if [[ ! $de ]]; then
      l=''; [[ -L $f ]] && { l=$(readlink "$f"); e=$(find "$NG_DIR/sites-enabled" -maxdepth 1 -type l -exec realpath {} + 2>/dev/null | grep -cFx "$real")
        [[ $real == "$NG_DIR/sites-available/"* && $e == 1 ]] && plan quitar "$real" '' || real=''; }
      org="$f$US$l$US$real"; Q+=('' 'Si algún script tuyo escribe en el lugar de antes, deja de tener efecto:' "  ${real:-$f}")
    fi
  fi
  dst="$NG_DIR/hekaton/$ns/$arch.conf"; [[ -e $dst || -e $dst.apagado ]] && { toast err "En $ns ya hay un archivo llamado $arch.conf"; return; }
  plan_poner "$dst" "$t.s" -; [[ -e $f ]] && chmod --reference="$f" "$t.s" 2>/dev/null
  ng_key "$dst"; k=$REPLY; plan nota "$k" "$dst" "asignado a $ns"; [[ ${org:-} ]] && { IFS=$US read -r e l real <<<"$org"; plan origen "$k" "$e" "$l" "$real"; }
  [[ $(ng_s "$id" '.doms | length') -gt 1 ]] && Q=("$(ng_s "$id" '.doms | join(" ")')" '' "${Q[@]}")
  # qué sitio contesta los dominios desconocidos depende del orden: avisar si cambia
  while IFS=$US read -r e l u; do [[ $e ]] && Q+=('' "⚠ En $e, los dominios desconocidos los atendía $l" "  y ahora los va a atender $u."); done < <(ng_j -r --arg f "$f" --arg h "$dst" --arg b "$NG_DIR/hekaton" --argjson bl "$([[ $(ng_s "$id" .unico) == true ]] && echo '[]' || ng_bloques "$id")" 'include "nginx"; cambia_defecto($f; $bl; $h; $b)' | head -2)
  for e in "${!Q[@]}"; do Q[e]=${Q[e]:0:COLS-12}; done
  confirm "ASIGNAR ▸ ${n:0:30} ▸ $ns" "${Q[@]}" || return
  ng_hacer 'Asignando…' "$n ahora está en $ns"
}
ng_bloques() { # números de bloque del sitio dentro de su archivo
  ng_j -c --arg id "$1" '(.sitios[] | select(.id == $id)) as $s | [.carga[] | select(.f == $s.f) | select(.doms as $d | ($d == [] and $s.doms == []) or any($d[]; . as $x | $s.doms | index($x) != null)) | .n]'
}
ng_mover_ficha() { # un sitio de formulario se lleva los destinos que usa
  local x; ng_dest "$de" >"$t.a"; ng_dest "$ns" >"$t.b"; ng_dest_mano "$ns" && { toast err "Los destinos de $ns están editados a mano"; return 1; }
  ng_j -c --arg f "$f" '.fichas[$f] | del(.sum)' >"$t.f"
  x=$(jq -r --slurpfile a "$t.a" --slurpfile b "$t.b" '[.rutas[] | select(.t == "dest") | .v] | unique | map(. as $n | ([$a[0][] | select(.n == $n)][0]) as $x | ([$b[0][] | select(.n == $n)][0]) as $y | select($x != null and $y != null and ($x.d != $y.d or $x.e != $y.e)) | $n) | join(", ")' "$t.f")
  [[ ! $x ]] || { toast err "En $ns ya hay otro destino llamado $x"; return 1; }
  jq -c --slurpfile a "$t.a" --slurpfile b "$t.b" '[.rutas[] | select(.t == "dest") | .v] as $u | $b[0] + [$a[0][] | select(.n as $n | ($u | index($n) != null) and ($b[0] | any(.n == $n) | not))]' "$t.f" >"$t.d"
  ng_dest_plan "$ns" "$t.d"; ng_texto "$t.f" "$ns" "$arch" "$(ng_s "$id" .ssl)" "$t.d" "$t.s" || { toast err 'No se pudo armar el archivo'; return 1; }
  Q+=('Se lleva copia de los destinos que usa.')
}
ng_salir_ns() { # vuelve adonde estaba antes de asignarlo, o a la carpeta común
  local o="$NG_VAR/$k/origen" e='' l='' r=''; [[ -r $o ]] && IFS=$US read -r e l r <"$o"
  if [[ ! $e ]]; then ng_hook || return; [[ $REPLY == *sites-enabled* ]] && e="$NG_DIR/sites-enabled/$arch" r="$NG_DIR/sites-available/$arch" l=$r || e="${REPLY%/*}/$arch.conf" r=$e; fi
  [[ $l ]] && { [[ $r ]] || r=$(cd "${e%/*}" && realpath -m "$l"); } || r=$e
  [[ -e $e || -e $r ]] && { toast err "Su lugar está ocupado: ${r#"$NG_DIR"/}"; return; }
  confirm "SIN ASIGNAR ▸ ${n:0:40}" "Vuelve a ${e#"$NG_DIR"/}" 'Sigue funcionando igual.' || return
  plan_poner "$r" "$f" -; [[ $l ]] && plan enlace "$e" "$l"; plan quitar "$f" ''; plan nota "$k" "$r" 'quedó sin asignar'; ng_hacer 'Moviendo…' "$n quedó sin asignar"
}

# ── destinos ────────────────────────────────────────────────────────────────
ng_conts() { # contenedor, puerto de adentro, dirección a la que llega nginx (vacía si no publica)
  docker ps -q | xargs -r docker inspect | jq -r '.[] | .Name[1:] as $n | .HostConfig.NetworkMode as $m | (.NetworkSettings.Ports // {}) as $p
    | if $m == "host" then [$n, "", "host"] elif $p == {} then [$n, "", ""] else $p | to_entries[] | select(.key | endswith("/tcp")) | [$n, (.key | split("/")[0]), ([.value[]? | select(.HostIp | contains(":") | not) | (if .HostIp == "0.0.0.0" or .HostIp == "" then "127.0.0.1" else .HostIp end) + ":" + .HostPort][0] // "")] end | join("\u001f")' | sort
}
ng_pick_dir() { # título: deja PD_C contenedor, PD_D dirección, vacía si hay que escribirla
  local o n p d id; local -a O=() A=(); PD_C='' PD_D=''
  while :; do
    O=(); command -v docker >/dev/null && O+=('c|Un contenedor de Docker'); O+=('u|Una dirección que ya usa otro sitio' 'd|Escribir la dirección')
    popup "$1" "${O[@]}" || return 1; o=$REPLY; O=() A=()
    case $o in
      d) return 0 ;;
      c) spin 'Mirando los contenedores…' ng_conts || { err_text; toast err "$REPLY"; continue; }
        while IFS=$US read -r n p d; do [[ $n ]] || continue; A+=("$n$US$d"); case $d in host) d='usa la red del equipo' ;; '') d='sin puerto publicado' ;; *) d="$d → $p" ;; esac; fit "$n" 26; O+=("${#A[@]}|$REPLY $d"); done <"$TMP/out"
        ((${#O[@]})) || { toast info 'No hay contenedores en marcha'; continue; }
        popup 'CONTENEDOR' "${O[@]}" || continue; IFS=$US read -r PD_C PD_D <<<"${A[REPLY - 1]}"
        if [[ ! $PD_D ]]; then
          confirm 'SIN PUERTO PUBLICADO' "$PD_C no publica ningún puerto, y nginx corre fuera de Docker:" 'así no puede llegar a él.' '' '¿Abrir su configuración para publicarlo?' 'Conviene con 127.0.0.1, para que solo entre nginx.' || continue
          id=$(docker inspect --type container --format '{{.Id}}' "$PD_C" 2>/dev/null); ct_config "$id"; continue
        fi; [[ $PD_D == host ]] && PD_D='127.0.0.1:'; return 0 ;;
      u) while read -r d n; do A+=("$d"); fit "$d" 24; O+=("${#A[@]}|$REPLY $n"); done < <(ng_j -r '[.sitios[] | . as $s | .rutas[] | select((.d // "") != "") | {d, n: ($s.doms[0] // "_")}] | group_by(.d)[] | "\(.[0].d) \([.[].n] | unique | .[:3] | join(", "))"')
        ((${#O[@]})) || { toast info 'Ningún sitio tiene destinos todavía'; continue; }
        popup 'DIRECCIÓN' "${O[@]}" || continue; PD_D=${A[REPLY - 1]}; return 0 ;;
    esac
  done
}
ng_dest_nuevo() { # archivo con los destinos: suma uno. REPLY = su nombre
  local PD_C PD_D
  while ng_pick_dir 'DESTINO NUEVO ▸ ¿CUÁL?'; do ng_dest_form "$1" "$PD_C" "$PD_D" "$PD_C" http && return 0; done; return 1
}
ng_dest_form() { # archivo nombre dirección contenedor protocolo [nombre_fijo]: REPLY = nombre
  local D=$1 fijo=${6:-} n d; n=$(tr 'A-Z_.' 'a-z--' <<<"$2" | tr -cd 'a-z0-9-')
  local -a F_LABEL=('nombre' 'dirección' 'protocolo') F_VAL=("$n" "$3" "$5") F_TYPE=(text text 'http,https') F_HINT=('cómo lo vas a ver en la lista: web, api…' 'equipo:puerto, por ejemplo 127.0.0.1:3000' '←→ cambia · cómo habla la aplicación; casi siempre http')
  while form 'DESTINO' 'ACEPTAR'; do
    n=${F_VAL[0]// /}; n=${n,,}; d=${F_VAL[1]// /}; d=${d#http://}; [[ $d == https://* ]] && { d=${d#https://}; F_VAL[2]=https; }; d=${d%/}; [[ $d =~ ^[0-9]{1,5}$ ]] && d="127.0.0.1:$d"
    [[ ! $fijo || $n == "$fijo" ]] || { toast err 'Está en uso: el nombre no se puede cambiar'; n=$fijo; F_VAL[0]=$n; continue; }
    if [[ ! $n =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]; then confirm 'NOMBRE INVÁLIDO' 'Solo letras minúsculas, números y guiones.' '¿Corregirlo?' || return 1; continue; fi
    if [[ ! $d =~ $NG_RE_DIR ]]; then confirm 'DIRECCIÓN INVÁLIDA' 'Se escribe equipo:puerto, por ejemplo 127.0.0.1:3000' '¿Corregirla?' || return 1; continue; fi
    if [[ $n != "$2" || ! $fijo ]] && jq -e --arg n "$n" --arg v "${7:-}" 'any(.[]; .n == $n and .n != $v)' "$D" >/dev/null; then confirm 'NOMBRE REPETIDO' "Ya hay un destino llamado $n." '¿Elegir otro?' || return 1; continue; fi
    jq -c --arg n "$n" --arg d "$d" --arg e "${F_VAL[2]}" --arg c "$4" --arg v "${fijo:-${7:-}}" '[.[] | select(.n != $n and .n != $v)] + [{n: $n, d: $d, e: $e, c: $c}] | sort_by(.n)' "$D" >"$D.n" && mv "$D.n" "$D"; REPLY=$n; return 0
  done; return 1
}
screen_ng_dest() { # namespace
  eval "$list_vars"
  local ns=$1 NOMARK=1 ROWC=ng_color a id u x D="$TMP/ng.dest.json" f="$NG_DIR/hekaton/$1/_destinos.conf" EMPTY='todavía no hay destinos · creá uno con n'; local -a SPEC=('NOMBRE|20' 'DIRECCIÓN|28' 'CONTENEDOR|22|90' 'ESTADO|10' 'LO USAN|*') HK=('↑↓|mover' 'enter|cambiar' 'n|nuevo' 'd|borrar' 'v|ver el archivo' 'r|releer' 'q|volver')
  ID=() ROW=(); ng_fill ng_d_dest "$ns"
  while :; do
    ng_tick && ng_fill ng_d_dest "$ns"
    tbl_show "NGINX ▸ $ns ▸ DESTINOS" "${#ID[@]} "; read_key 1; list_key && continue; a=$KEY; list_id; id=$REPLY
    case $a in
      q|ESC|LEFT) return ;; r) ng_load ;;
      v) [[ -e $f ]] && PMODE=code pager "$f" 0 ng_d_ver "$f"; continue ;;
      n|d|DEL|ENTER|e) [[ $a == n || $id ]] || continue
        ng_dest_mano "$ns" && { confirm 'DESTINOS EDITADOS A MANO' 'Alguien cambió este archivo a mano.' '¿Abrirlo como texto?' && ng_editar "$f"; ng_fill ng_d_dest "$ns"; continue; }
        ng_dest "$ns" >"$D"; u=$(ng_d_dest "$ns" | awk -F"$US" -v n="$id" '$1 == n { print $6 }'); x=$(jq -r --arg n "$id" '.[] | select(.n == $n) | "\(.d)\u001f\(.c)\u001f\(.e)"' "$D")
        plan_new; ng_base "$ns" || continue
        case $a in
          n) ng_dest_nuevo "$D" || continue; a="Destino $REPLY creado" ;;
          d|DEL) [[ $u == 'nadie' ]] || { toast err "Lo usa $u"; continue; }
            confirm "BORRAR ▸ $id" 'Ningún dominio lo usa.' 'La aplicación no se toca.' || continue
            jq -c --arg n "$id" 'map(select(.n != $n))' "$D" >"$D.n" && mv "$D.n" "$D"; a='Destino borrado' ;;
          *) local d c e; IFS=$US read -r d c e <<<"$x"
            if [[ $u == 'nadie' ]]; then ng_dest_form "$D" "$id" "$d" "$c" "$e" '' "$id" || continue; else ng_dest_form "$D" "$id" "$d" "$c" "$e" "$id" || continue; fi
            [[ $(jq -r --arg n "$REPLY" '.[] | select(.n == $n) | .e' "$D") == "$e" || $u == 'nadie' ]] || ng_rehacer "$ns" "$id" "$D" || continue
            [[ $u == 'nadie' ]] || confirm "CAMBIAR ▸ $id" 'Cambia para todos los que lo usan:' "  ${u:0:COLS-16}" || continue
            a='Destino cambiado' ;;
        esac
        ng_dest_plan "$ns" "$D"; plan nota "_destinos-$ns" "$f" "$a"; ng_hacer 'Aplicando…' "$a" ;;
      *) continue ;;
    esac
    ng_fill ng_d_dest "$ns"
  done
}
ng_rehacer() { # namespace destino destinos_json: al cambiar el protocolo cambia el texto de quienes lo usan
  local i f s n=0 ssl
  while IFS=$US read -r i f ssl; do
    [[ $(ng_s "$i" .hecho) == true ]] || { toast err "Lo usa ${f##*/}, que está escrito a mano: cambiá ahí el protocolo"; return 1; }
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
        dom) t='dominio'; [[ $n ]] && n='principal' ;;
        loc) IFS=$'\x1e' read -r t v x s p q e <<<"$v"
          case $t in dest) v="▸ $v  $DIM$(jq -r --arg n "$v" '.[] | select(.n == $n) | (if .e == "https" then "https://" else "" end) + .d' "$DES")" ;; url) v="▸ $v" ;; dir) v="▤ $v" ;; redir) v="↪ $v" ;; raw) v='texto propio' ;; esac; v=${v//$DIM/}
          [[ $x ]] && v+=' · sin pasarle la ruta'; [[ $s && $t == @(dest|url) ]] && v+=' · sin websockets'; [[ $p ]] && v+=' · aplicación de una sola página'; [[ $q ]] && v+=' · conserva la ruta'; ((e)) && { pl "$e" 'línea extra' 'líneas extra'; v+=" · $REPLY"; }; t='ruta' ;;
        https) t='https'; case $v in no) v='no' ;; le) v="Let's Encrypt" ;; file) v=$(ng_get .crt) ;; esac ;;
        redir) t='entrar sin https'; [[ $v == true ]] && v='pasa a https' || v='se permite' ;;
        canon) t='otros nombres'; [[ $v == true ]] && v='mandan al principal' || v='muestran lo mismo' ;;
        max) t='subida máxima'; v=${v:-'1m (lo que trae nginx)'} ;;
        esp) t='espera máxima'; v=${v:-'60s (lo que trae nginx)'} ;;
        log) t='registro propio'; [[ $v == true ]] && v='sí' || v='no, va al general' ;;
        ext) t='líneas extra'; ((v)) && v="$v" || v='ninguna' ;;
      esac
      printf '%s\n' "$id$US$m $t$US$n$US$v"
    done
}
ng_doms_ok() { # texto: REPLY = dominios limpios
  local d o=''; for d in $(tr ',\t' '  ' <<<"${1,,}"); do d=${d#http://}; d=${d#https://}; d=${d%%/*}; d=${d%.}; [[ $d =~ $NG_RE_DOM && ${#d} -lt 254 ]] || { toast err "No es un dominio válido: $d"; return 1; }; o+="$d "; done
  REPLY=${o% }; [[ $REPLY ]]
}
ng_a_donde() { # REPLY = {t, v, ...} de la ruta, en json
  local n d e s; local -a O=() N=()
  while IFS=$US read -r n d; do N+=("$n"); fit "$n" 20; O+=("${#N[@]}|$REPLY $d"); done < <(jq -r '.[] | "\(.n)\u001f\(.d)"' "$DES")
  O+=('n|Un destino nuevo: contenedor o dirección' 'c|Una carpeta con archivos' 'r|Redirigir a otra dirección' 't|Escribir las líneas de nginx')
  popup '¿A DÓNDE VA?' "${O[@]}" || return 1
  case $REPLY in
    n) ng_dest_nuevo "$DES" || return 1; REPLY=$(jq -nc --arg v "$REPLY" '{t: "dest", v: $v, x: false, ws: true}') ;;
    c) REPLY='{"t":"dir","v":"","spa":false}' ;; r) REPLY='{"t":"redir","v":"","sigue":true,"cod":301}' ;; t) REPLY='{"t":"raw"}' ;;
    *) REPLY=$(jq -nc --arg v "${N[REPLY - 1]}" '{t: "dest", v: $v, x: false, ws: true}') ;;
  esac
}
ng_si() { [[ $(ng_get --argjson i "$1" ".rutas[\$i].$2 // false") == true ]] && REPLY='sí' || REPLY='no'; }
ng_ruta_form() { # índice [1 = recién creada]: ruta y opciones, según a dónde va
  local i=$1 t r v; t=$(ng_get --argjson i "$i" '.rutas[$i].t')
  local -a F_LABEL=('ruta') F_VAL=("$(ng_get --argjson i "$i" '.rutas[$i].r')") F_TYPE=(text) F_HINT=('/ es todo el sitio · /api/ solo lo que empieza así · = /salud solo esa exacta')
  case $t in
    dest|url) ng_si "$i" x; F_LABEL+=('pasarle la ruta' 'websockets'); [[ $REPLY == 'sí' ]] && F_VAL+=('no') || F_VAL+=('sí'); ng_si "$i" ws; F_VAL+=("$REPLY"); F_TYPE+=('sí,no' 'sí,no')
      F_HINT+=('sí: recibe /api/usuarios · no: recibe /usuarios' '←→ cambia · conviene dejarlo en sí') ;;
    dir) ng_si "$i" spa; F_LABEL+=('carpeta' 'una sola página'); F_VAL+=("$(ng_get --argjson i "$i" '.rutas[$i].v')" "$REPLY"); F_TYPE+=(text 'sí,no'); F_HINT+=('carpeta completa del servidor: /var/www/sitio' 'sí para React, Vue y parecidos: lo que no existe abre index.html · solo en la ruta /') ;;
    redir) ng_si "$i" sigue; F_LABEL+=('hacia' 'conservar la ruta' 'tipo'); F_VAL+=("$(ng_get --argjson i "$i" '.rutas[$i].v')" "$REPLY" "$([[ $(ng_get --argjson i "$i" '.rutas[$i].cod') == 302 ]] && echo 'temporal' || echo 'permanente')"); F_TYPE+=(text 'sí,no' 'permanente,temporal')
      F_HINT+=('https://otro.sitio.com' 'sí: /hola va a https://otro.sitio.com/hola' 'permanente: los navegadores lo recuerdan') ;;
  esac
  while form "RUTA" 'ACEPTAR'; do
    trim "${F_VAL[0]}"; r=$REPLY; [[ $r =~ ^(=|~\*?|^~)\ *(.*)$ ]] && r="${BASH_REMATCH[1]} ${BASH_REMATCH[2]}"
    [[ $r =~ ^((=|\^~)\ )?/[^][:space:]\;{}\"\'#]*$ || $r =~ ^~\*?\ [^[:space:]\;{}\"\']+$ ]] || { confirm 'RUTA INVÁLIDA' 'Empieza con / y no lleva espacios ni ; { } comillas.' '¿Corregirla?' || return 1; continue; }
    ng_get -e --argjson i "$i" --arg r "$r" '[.rutas | to_entries[] | select(.key != $i and .value.r == $r)] | length > 0' >/dev/null && { confirm 'RUTA REPETIDA' "Ya hay una ruta $r." '¿Corregirla?' || return 1; continue; }
    v=''; [[ $t == @(dir|redir) ]] && { trim "${F_VAL[1]}"; v=$REPLY; }
    case $t in
      dir) [[ $v =~ ^/[^[:space:]\;{}\"\'\$]*$ ]] || { confirm 'CARPETA INVÁLIDA' 'Es una carpeta completa, como /var/www/sitio, sin espacios.' '¿Corregirla?' || return 1; continue; }
        [[ -e $v ]] || confirm 'ESA CARPETA NO EXISTE' "$v" '¿Usarla igual?' || continue
        ng_ed '.rutas[$i] |= (.r = $r | .v = $v | .spa = ($s and $r == "/"))' --argjson i "$i" --arg r "$r" --arg v "$v" --argjson s "$([[ ${F_VAL[2]} == 'sí' ]] && echo true || echo false)" ;;
      redir) [[ $v =~ ^https?://[^[:space:]\;{}\"\'\\]+$ ]] || { confirm 'DIRECCIÓN INVÁLIDA' 'Tiene que empezar con http:// o https://' '¿Corregirla?' || return 1; continue; }
        ng_ed '.rutas[$i] |= (.r = $r | .v = (if $s then $v | sub("/+$"; "") else $v end) | .sigue = $s | .cod = $c)' --argjson i "$i" --arg r "$r" --arg v "$v" --argjson s "$([[ ${F_VAL[2]} == 'sí' ]] && echo true || echo false)" --argjson c "$([[ ${F_VAL[3]} == 'temporal' ]] && echo 302 || echo 301)" ;;
      raw) ng_ed '.rutas[$i].r = $r' --argjson i "$i" --arg r "$r" ;;
      *) v=false; [[ ${F_VAL[1]} == 'no' && $r == /?* ]] && { v=true; [[ $r == */ ]] || r+=/; }   # sin la barra quedaría //usuarios
        ng_ed '.rutas[$i] |= (.r = $r | .x = $x | .ws = $w)' --argjson i "$i" --arg r "$r" --argjson x "$v" --argjson w "$([[ ${F_VAL[2]} == 'sí' ]] && echo true || echo false)" ;;
    esac; return
  done; return 1
}
ng_extra() { # camino jq de las líneas extra, y qué poner de ejemplo
  local t="$TMP/ng.extra.conf"; ng_get "$1 // \"\"" >"$t"; edit_file "$t" "$2" || return
  ng_ed "$1 = (\$x | sub(\"\\\\s+\$\"; \"\"))" --rawfile x "$t"
}
ng_https() {
  local n k; local -a O=() C=()
  popup 'HTTPS' "l|Let's Encrypt: gratis y se renueva solo" 'c|Un certificado que ya usa otro sitio' 'a|Mis archivos: certificado y clave' 'n|Sin https por ahora' || return 1
  case $REPLY in
    n) ng_ed '.https = "no"' ;;
    l) ng_get '.doms[]' | grep -q '^\*' && { toast err 'Con comodín (*) no se puede pedir desde acá: pedilo con certbot por DNS y elegí sus archivos'; return 1; }
      n=$(ng_get '.doms[0]'); k="/etc/letsencrypt/live/$n/fullchain.pem"
      [[ $(ng_get .crt) == /etc/letsencrypt/live/* ]] && k=$(ng_get .crt); ng_j -e --arg c "$k" --arg s "${sid:-}" 'any(.sitios[]; .crt == $c and .id != $s)' >/dev/null && k="/etc/letsencrypt/live/$n-hekaton/fullchain.pem"
      ng_ed '.https = "le" | .crt = $c | .key = ($c | sub("fullchain.pem$"; "privkey.pem"))' --arg c "$k" ;;
    c) while IFS=$US read -r k n; do C+=("$k"); O+=("${#C[@]}|$n"); done < <(ng_j -r '[.sitios[] | select(.crt != "" and .key != "")] | group_by(.crt)[] | "\(.[0].crt)\t\(.[0].key)\u001f\([.[].doms[0]] | unique | .[:3] | join(", "))"')
      ((${#C[@]})) || { toast info 'Ningún sitio tiene certificado todavía'; return 1; }
      popup 'USAR EL CERTIFICADO DE' "${O[@]}" || return 1; IFS=$'\t' read -r k n <<<"${C[REPLY - 1]}"; ng_ed '.https = "file" | .crt = $c | .key = $k' --arg c "$k" --arg k "$n" ;;
    a) local -a F_LABEL=('certificado' 'clave') F_VAL=("$(ng_get .crt)" "$(ng_get .key)") F_TYPE=(text text) F_HINT=('archivo .crt o .pem, con la cadena completa: /etc/ssl/sitio.crt' 'archivo .key: /etc/ssl/private/sitio.key')
      form 'MIS ARCHIVOS' 'ACEPTAR' || return 1; k=${F_VAL[0]// /} n=${F_VAL[1]// /}
      [[ $k =~ ^/[^\;{}\"\'\$]+$ && $n =~ ^/[^\;{}\"\'\$]+$ ]] || { toast err 'Van los dos, con la ruta completa'; return 1; }
      ng_ed '.https = "file" | .crt = $c | .key = $k' --arg c "$k" --arg k "$n" ;;
  esac
}
ng_nuevo() { # namespace
  local ns=$1 MAN="$TMP/ng.man.json" DES="$TMP/ng.des.json" d r sid=''
  ng_dest_mano "$ns" && { toast err 'Los destinos de este namespace están editados a mano: creá el dominio como texto'; return; }
  ask 'DOMINIO NUEVO' 'dominio' '' 'app.ejemplo.com · varios separados por espacio: ejemplo.com www.ejemplo.com' || return
  ng_doms_ok "$REPLY" || return; d=$REPLY; ng_repe "$d" '' || return
  ng_dest "$ns" >"$DES"; ng_a_donde || return; r=$REPLY
  jq -nc --arg d "$d" --argjson r "$r" '{v: 1, doms: ($d | split(" ") | reduce .[] as $x ([]; if index($x) then . else . + [$x] end)), https: "no", crt: "", key: "", redir: true, canon: false, max: "", esp: "", log: true, extra: "", rutas: [{r: "/"} + $r]}' >"$MAN"
  case $(jq -r .t <<<"$r") in dir|redir) ng_ruta_form 0 || return ;; raw) ng_extra '.rutas[0].extra' 'líneas de location /' || return ;; esac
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
  [[ $ns ]] || { toast info 'Primero asignalo a un namespace, con a'; return; }
  [[ $(ng_s "$id" .unico) == true ]] || { toast err 'El archivo tiene varios sitios: separalos antes'; return; }
  ng_dest_mano "$ns" && { toast err 'Los destinos de este namespace están editados a mano'; return; }
  ng_dest "$ns" >"$DES"; x=$({ command -v docker >/dev/null && timeout 8 docker ps -q >/dev/null 2>&1 && ng_conts; } 2>/dev/null | jq -Rnc --slurpfile d "$DES" 'reduce (inputs | split("\u001f") | select(.[2] != "" and .[2] != "host")) as $c ({}; .[$c[2]] = ($c[0] | ascii_downcase | gsub("[^a-z0-9]"; "-"))) | reduce $d[0][] as $x (.; .[$x.d] = $x.n)')
  ng_awk -v volcado=1 -f "$DIR/lib/nginx.awk" "$f" | mjq -Rnc --slurpfile j "$TMP/ng.json" --argjson n "${x:-null}" 'include "nginx"; [inputs] | convertir($j[0]; $n // {})' >"$TMP/ng.conv" 2>"$TMP/err" || { err_text; toast err "No se pudo interpretar: $REPLY"; return; }
  if ! jq -e .ficha "$TMP/ng.conv" >/dev/null; then
    x=$(jq -r '"\(.no) \(.q)"' "$TMP/ng.conv"); case $x in
      otros*) x="define «${x#* }» para todo nginx" ;; varios*) x='tiene más de un bloque principal' ;; puerto*) x="atiende en ${x#* }, y el formulario solo maneja 80 y 443" ;; nombre*) x='no tiene un nombre de dominio común' ;; bloque*) x="usa un bloque «${x#* }»" ;; esac
    toast info "Conviene dejarlo como texto: $x"; return
  fi
  jq -c .ficha "$TMP/ng.conv" >"$MAN"; jq -c --slurpfile c "$TMP/ng.conv" '. as $a | $a + [$c[0].destinos[] | select(.n as $n | $a | any(.n == $n) | not) | . + {c: ""}] | sort_by(.n)' "$DES" >"$DES.n" && mv "$DES.n" "$DES"
  screen_ng_site "$ns" "$id" 1
}
screen_ng_site() { # namespace sitio [1 = viene de un archivo a mano]. Usa MAN y DES
  eval "$list_vars"
  local ns=$1 sid=$2 conv=${3:-} NOMARK=1 ROWC=dp_color ORI="$TMP/ng.ori.json" f='' huella=- sitio a id i v n ch; local -a SPEC=('QUÉ|19' 'RUTA O NOMBRE|24' 'VALOR|*') HK
  if [[ $sid ]]; then f=$(ng_s "$sid" .f); ng_hash "$f"; huella=$REPLY; fi
  if [[ $sid && ! $conv ]]; then cp "$MAN" "$ORI"; else echo '{}' >"$ORI"; fi
  HK=('↑↓|mover' 'enter|cambiar' 'n|agregar ruta o dominio' 'd|quitar' 'v|ver cómo queda' 'x|revisar y aplicar' 'q|volver')
  ng_fill ng_f_rows
  while :; do
    cmp -s "$MAN" "$ORI" && ch='' || ch='● sin aplicar'
    tbl_show "NGINX ▸ $ns ▸ $(ng_get '.doms[0]')" "$ch "; read_key 5; list_key && continue; a=$KEY; list_id; id=$REPLY; i=${id#*:}
    case $a in
      ENTER|e|RIGHT) case $id in
          dom:*) ask 'DOMINIO' 'dominio' "$(ng_get --argjson i "$i" '.doms[$i]')" 'app.ejemplo.com' || continue; ng_doms_ok "$REPLY" || continue; [[ $REPLY != *' '* ]] || { toast err 'Uno solo: los otros se agregan con n'; continue; }
            ng_ed '.doms[$i] = $d | .doms |= reduce .[] as $x ([]; if index($x) then . else . + [$x] end)' --argjson i "$i" --arg d "$REPLY" ;;
          loc:*) v=$(ng_get --argjson i "$i" '.rutas[$i].r'); popup "RUTA ${v:0:40}" 'r|Cambiar la ruta y sus opciones' 'o|Cambiar a dónde va' 'l|Líneas extra de nginx' 'd|Quitar' || continue
            case $REPLY in r) ng_ruta_form "$i" ;; l) ng_extra ".rutas[$i].extra" "líneas de location $v" ;; d) a=d ;;
              o) cp "$DES" "$DES.o"; ng_a_donde || continue; n=$REPLY; cp "$MAN" "$MAN.o"; ng_ed '.rutas[$i] = ({r: .rutas[$i].r, extra: (if $n.t == "raw" then "" else .rutas[$i].extra // "" end)} + $n)' --argjson i "$i" --argjson n "$n"
                case $(jq -r .t <<<"$n") in dir|redir) ng_ruta_form "$i" || { mv "$MAN.o" "$MAN"; mv "$DES.o" "$DES"; } ;; raw) ng_extra ".rutas[$i].extra" "líneas de location $v" ;; esac ;; esac ;;
          https) ng_https ;; redir|canon|log) ng_ed ".$id |= not" ;;
          max) local -a F_LABEL=('subida máxima') F_VAL=("$(ng_get .max)") F_TYPE=(text) F_HINT=('el archivo más grande que se puede subir: 50m, 2g · 0 sin límite · vacío: 1m'); form 'SUBIDA MÁXIMA' 'ACEPTAR' || continue
            v=${F_VAL[0]// /}; v=${v,,}; v=${v%b}; [[ $v =~ ^([0-9]+[kmg]?)?$ ]] || { toast err 'Se escribe como 50m o 2g'; continue; }; ng_ed '.max = $v' --arg v "$v" ;;
          esp) local -a F_LABEL=('espera máxima') F_VAL=("$(ng_get .esp)") F_TYPE=(text) F_HINT=('cuánto esperar a la aplicación: 120s, 10m · vacío: 60s'); form 'ESPERA MÁXIMA' 'ACEPTAR' || continue
            v=${F_VAL[0]// /}; v=${v,,}; [[ $v =~ ^[0-9]+$ ]] && v+=s; [[ $v =~ ^([0-9]+[smh])?$ ]] || { toast err 'Se escribe como 120s o 10m'; continue; }; ng_ed '.esp = $v' --arg v "$v" ;;
          ext) ng_extra .extra 'líneas extra del dominio' ;;
        esac ;;
      n) popup 'AGREGAR' 'r|Una ruta' 'd|Otro dominio' || continue
        if [[ $REPLY == d ]]; then ask 'OTRO DOMINIO' 'dominio' '' 'www.ejemplo.com' || continue; ng_doms_ok "$REPLY" || continue; ng_ed '.doms |= (. + ($d | split(" ")) | reduce .[] as $x ([]; if index($x) then . else . + [$x] end))' --arg d "$REPLY"
        else cp "$DES" "$DES.o"; ng_a_donde || continue; cp "$MAN" "$MAN.o"; n=$REPLY; ng_ed '.rutas += [{r: (if any(.rutas[]; .r == "/") then "/ruta/" else "/" end)} + $n]' --argjson n "$n"; i=$(ng_get '.rutas | length - 1'); ng_ruta_form "$i" || { mv "$MAN.o" "$MAN"; mv "$DES.o" "$DES"; continue; }
          [[ $(jq -r .t <<<"$n") == raw ]] && ng_extra ".rutas[$i].extra" 'líneas de la ruta'; fi ;;
      d|DEL) ;;
      v) ng_sitio_texto true || continue; PMODE=code pager "$(ng_get '.doms[0]')" 0 ng_d_ver "$TMP/ng.sal"; continue ;;
      x) ng_aplicar && return ;;
      q|ESC|LEFT) [[ $ch ]] && { confirm 'SALIR SIN APLICAR' 'Los cambios que hiciste se pierden.' || continue; }; return ;;
      *) continue ;;
    esac
    [[ $a == @(d|DEL) ]] && case $id in
      dom:*) (($(ng_get '.doms | length') > 1)) && ng_ed 'del(.doms[$i])' --argjson i "$i" || toast info 'Tiene que quedar al menos un dominio' ;;
      loc:*) ng_ed 'del(.rutas[$i])' --argjson i "$i" ;; ext) ng_ed '.extra = ""' ;; max|esp) ng_ed ".$id = \"\"" ;; https) ng_ed '.https = "no"' ;; *) toast info 'Esta línea no se puede quitar' ;; esac
    ng_fill ng_f_rows
  done
}
ng_sitio_texto() { # hay_certificado: deja el archivo en $TMP/ng.sal
  if [[ $f ]]; then sitio=${f##*/}; sitio=${sitio%.apagado}; sitio=${sitio%.conf}; else sitio=$(ng_get '.doms[0]'); sitio=${sitio/#\*/comodin}; fi
  ng_texto "$MAN" "$ns" "$sitio" "$1" "$DES" "$TMP/ng.sal" 2>"$TMP/err" || { err_text; toast err "$REPLY"; return 1; }
}
ng_aplicar() { # rc 0 si quedó aplicado. Usa las variables de screen_ng_site
  local dst d c hay=true pedir=0 rc nota old="$TMP/ng.old" p; local -a DD
  (($(ng_get '.rutas | length'))) || { toast err 'No tiene ninguna ruta: agregá una con n'; return 1; }
  ng_repe "$(ng_get '.doms | join(" ")')" "$f" || return 1
  ng_sitio_texto true || return 1; dst=${f:-$NG_DIR/hekaton/$ns/$sitio.conf}; [[ ! $f && ( -e $dst || -e $dst.apagado ) ]] && { toast err "Ya hay un archivo ${dst##*/} en $ns: prendelo o borralo"; return 1; }
  : >"$old"; [[ $f ]] && cat "$f" >"$old"
  if cmp -s "$TMP/ng.sal" "$old"; then toast info 'No hay cambios para aplicar'; return 1; fi
  ng_revisar "$(ng_get '.doms[0]')" "$old" "$TMP/ng.sal" || return 1
  mapfile -t DD < <(ng_get '.doms[]'); c=$(ng_get .crt)
  if [[ $(ng_get .https) == le ]]; then
    ng_priv 'Mirando el certificado…' ng_le_hay "$c" "${DD[@]}"; rc=$?
    case $rc in 0) ;; 100) return 1 ;; 1) hay=false pedir=1 ;; *) pedir=1 ;; esac
    ((pedir)) && { ng_le_pregunta "$hay" "${DD[@]}" || return 1; [[ $REPLY == p ]] || pedir=0; }
  fi
  if [[ $conv ]]; then nota='pasado a formulario'; elif [[ $f ]]; then nota='cambiado'; else nota='creado'; fi
  ng_sitio_texto "$hay" && ng_grabar "$nota" || return 1
  if ((pedir)); then
    local cn=${c%/*}; ng_priv "Pidiendo el certificado a Let's Encrypt…" ng_le "${cn##*/}" "$NG_ACME" "$NG_BIN" "${DD[@]}"; rc=$?
    ((rc)) && { ng_le_mal "$([[ $hay == false ]] && echo 'El dominio quedó andando sin https. Cuando esté arreglado, abrilo y tocá x para reintentar.')"; return 0; }
    ng_load || return 0
    [[ $hay == false ]] && { f=$dst; ng_hash "$f"; huella=$REPLY; ng_sitio_texto true && ng_grabar 'con certificado' || return 0; }
  fi
  ng_load; ((NG_PARADO)) && { ng_bien 'Guardado'; return 0; }
  d=${DD[0]/#\*/prueba}; [[ $(ng_get .https) == no ]] && p=0 || p=1; spin "Probando $d…" ng_pide "$d" "$p"; ng_codigo "$d" "$(<"$TMP/out")"; return 0
}
ng_le_pregunta() { # hay_certificado dominios...: REPLY = p pedirlo, d seguir sin pedirlo
  local hay=$1 d; shift
  local -a Q=("$*" '' "$([[ $hay == true ]] && echo 'El certificado que tiene no cubre todos sus dominios, o está vencido.' || echo 'Todavía no tiene certificado.')" "Se le puede pedir a Let's Encrypt, aceptando sus condiciones de uso." '' 'Para eso el dominio tiene que apuntar a este servidor' 'y el puerto 80 tiene que estar abierto a internet.')
  for d; do getent ahosts "$d" >/dev/null 2>&1 || Q+=("⚠ $d todavía no apunta a ningún lado"); done
  local -a POPUP_TXT=("${Q[@]:0:ROWS - 12}" ''); popup_txt 'CERTIFICADO' 'p|Aplicar y pedirlo ahora' "d|$([[ $hay == true ]] && echo 'Aplicar y seguir con el que tiene' || echo 'Aplicar sin https por ahora')"
}
ng_le_mal() { # cómo quedó el dominio: muestra por qué certbot no pudo
  cp "$TMP/err" "$TMP/ng.certbot"; ng_load
  { echo '## No se pudo obtener el certificado'; echo; [[ $1 ]] && { echo "$1"; echo; }; sanitize <"$TMP/ng.certbot" | tail -n 25; } >"$TMP/ng.msj"
  PMODE=text pager 'CERTIFICADO' 0 cat "$TMP/ng.msj"
}
ng_grabar() { # nota: aplica $TMP/ng.sal en dst
  plan_new; ng_base "$ns" || return 1
  [[ $f ]] && cmp -s "$f" "$TMP/ng.sal" && return 0   # ya está así: solo faltaba el certificado
  ng_dest "$ns" >"$TMP/ng.da"; [[ $(jq -cS . "$TMP/ng.da") == "$(jq -cS . "$DES")" ]] || ng_dest_plan "$ns" "$DES"
  plan_poner "$dst" "$TMP/ng.sal" "$huella"; ng_key "$dst"; plan nota "$REPLY" "$dst" "$1"
  ng_run 'Aplicando…'; case $? in 0) return 0 ;; 100) return 1 ;; esac
  ng_mal 'v|Volver a corregirlo'; return 1
}

# ── historial ───────────────────────────────────────────────────────────────
ng_d_rev() { # clave: de la más nueva a la más vieja
  local n t q p m u=1; tac "$NG_VAR/$1/registro" | while IFS=$US read -r n t q p m; do
    [[ -e $NG_VAR/$1/$n.conf ]] && m=${m:-'como estaba'}; printf '%s%s%s%s%(%d/%m/%y %H:%M)T%s%s%s%s%s%s\n' "$n" "$US" "$n$( ((u)) && echo ' ◀')" "$US" "$t" "$US" "$q" "$US" "$m" "$US" "${p#"$NG_DIR"/}"; u=0; done
}
ng_d_revdiff() { local v="$NG_VAR/$1/$2.conf" w="$NG_VAR/$1/$3.conf"; [[ -e $v ]] || v=/dev/null; ng_d_diff "$v" "$w"; }
screen_ng_rev() { # clave
  eval "$list_vars"
  local k=$1 NOMARK=1 a r p h EMPTY='sin cambios hechos desde HEKATON'; local -a SPEC=('N|5' 'FECHA|14' 'QUIÉN|14|80' 'QUÉ|26' 'ARCHIVO|*') HK=('↑↓|mover' 'enter|acciones' 'x|volver a esta' 'c|qué cambió' 'v|ver' 'q|volver')
  [[ -e $NG_VAR/$k/registro ]] || { toast info 'Todavía no hay historial: se arma con los cambios que hagas desde HEKATON'; return; }
  ng_fill ng_d_rev "$k"
  while :; do
    tbl_show "HISTORIAL ▸ ${k#fuera-}" "${#ID[@]} "; read_key 5; list_key && continue; a=$KEY; list_id; r=$REPLY
    [[ $a == ENTER ]] && { popup "VERSIÓN $r" 'x|Volver a esta versión' 'c|Qué cambió respecto de la anterior' 'v|Ver el archivo' && a=$REPLY || continue; }
    case $a in q|ESC|LEFT) return ;; x|c|v) ;; *) continue ;; esac
    h="$NG_VAR/$k/$r.conf"; [[ -e $h ]] || { toast info 'En ese paso se borró o se movió: no hay un archivo guardado'; continue; }
    [[ -r $h ]] || { toast err 'Tu usuario no puede leerlo: abrí HEKATON con sudo'; continue; }
    case $a in
      v) PMODE=code pager "VERSIÓN $r" 0 ng_d_ver "$h" ;;
      c) for ((a = r - 1; a > 0; a--)); do [[ -e $NG_VAR/$k/$a.conf ]] && break; done; PMODE=diff pager "CAMBIOS ▸ VERSIÓN $r" 0 ng_d_revdiff "$k" "$a" "$r" ;;
      x) ng_volver "$k" "$h" "$r"; ng_fill ng_d_rev "$k" ;;
    esac
  done
}
ng_volver() { # clave archivo_guardado número: lo pone donde está hoy, o donde estaba si se borró
  local p x old="$TMP/ng.old" D; p=$(tail -n 1 "$NG_VAR/$1/registro" | cut -d"$US" -f4); p=${p%.apagado}; [[ -L $p ]] && p=$(realpath "$p")
  : >"$old"; [[ -e $p ]] && cat "$p" >"$old"; cmp -s "$old" "$2" && { toast info 'Es la que está en uso'; return; }
  if [[ $1 != _destinos-* ]]; then D=$(ng_awk -f "$DIR/lib/nginx.awk" "$2" | awk -F"$US" '$1 == "S" { print $7 }' | tr '\n' ' '); [[ $p == "$NG_CONF" ]] || ng_repe "$D" "$p" || return; fi
  ng_revisar "VOLVER A LA $3" "$old" "$2" || return
  plan_new; if [[ $p == "$NG_DIR/hekaton/"* ]]; then x=${p#"$NG_DIR/hekaton/"}; ng_base "${x%%/*}" || return; fi
  [[ -e $p.apagado ]] && plan quitar "$p.apagado" ''
  x="$NG_DIR/sites-available/${p##*/}"
  if [[ $p == "$NG_DIR/sites-enabled/"* && ! -e $p && -d ${x%/*} && ! -e $x ]]; then plan_poner "$x" "$2" -; plan enlace "$p" "$x"; else plan_poner "$p" "$2"; fi   # en Debian va con enlace
  plan nota "$1" "$p" "vuelta a la $3"; ng_hacer 'Volviendo…' "En uso: versión $3"
}
ng_d_hist() {
  local d n t q p m; for d in "$NG_VAR"/*/; do d=${d%/}; [[ -s $d/registro ]] || continue; IFS=$US read -r n t q p m < <(tail -n 1 "$d/registro")
    printf '%s%s%s%s%s%s%(%d/%m/%y %H:%M)T%s%s%s%s\n' "${d##*/}" "$US" "$(sed 's/^fuera-//' <<<"${d##*/}")" "$US" "$n" "$US" "$t" "$US" "$m" "$US" "${p#"$NG_DIR"/}"; done
}
screen_ng_hist() {
  eval "$list_vars"
  local NOMARK=1 id EMPTY='todavía no hay historiales · se arman con los cambios que hagas desde HEKATON'; local -a SPEC=('ARCHIVO|*' 'CAMBIOS|8r' 'ÚLTIMO|14' 'QUÉ|26' 'LUGAR|40|110') HK=('↑↓|mover' 'enter|abrir' '/|filtrar' 'q|volver')
  ng_fill ng_d_hist
  while :; do
    tbl_show 'NGINX ▸ HISTORIALES' "${#ID[@]} "; read_key 5; list_key && continue; list_id; id=$REPLY
    case $KEY in ENTER|RIGHT) [[ $id ]] && { screen_ng_rev "$id"; ng_fill ng_d_hist; } ;; q|ESC|LEFT) return ;; esac
  done
}
