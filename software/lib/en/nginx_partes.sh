# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/nginx_partes.sh: no editar a mano
# Formulario por partes: abre cualquier sitio de nginx, también los escritos a mano, y cambia
# solo el pedazo elegido. El resto del archivo, con sus comentarios, queda igual.
#
# Se trabaja sobre una copia ($W). Cada cambio la vuelve a leer ($NJ, hecho por arbol en
# nginx.jq) y, si el archivo quedó mal armado, se deshace. Recién se aplica con x, por ng_tx.
# Variables de screen_ng_partes que usan las demás: W NJ OJ BN (números de bloque server del
# sitio) FO (bloques abiertos) NU (pasos para deshacer) PEND (certificado para pedir al aplicar).

# directiva|dónde va: s dominio, l ruta, i condición, u grupo, * cualquiera|tipo|valor sugerido
# tipo: t texto, o sí o no, p nombre y valor, v sin valor, + tiene su propia función
NP_CAT=('+dom|s|+|' '+loc|sl|+|' 'proxy_pass|li|+|' '+https|s|+|' '+80|s|+|' '+ws|l|+|' 'return|sli|t|301 https://other.com$request_uri' 'client_max_body_size|sl|t|50m'
  'proxy_read_timeout|sl|t|120s' 'proxy_set_header|sl|p|X-Forwarded-Proto $scheme' 'add_header|sli|p|X-Frame-Options SAMEORIGIN' 'listen|s|t|443 ssl' 'root|sl|t|/var/www/site' 'alias|l|t|/var/www/files/' 'index|sl|t|index.html'
  'try_files|sl|t|$uri $uri/ /index.html' 'expires|sl|t|30d' 'autoindex|sl|o|on' 'error_page|sl|p|404 /404.html' 'auth_basic|sl|t|"Private"' 'auth_basic_user_file|sl|t|/etc/nginx/.htpasswd' 'allow|sl|t|192.168.0.0/24' 'deny|sl|t|all'
  'limit_req|sl|t|zone=name burst=20 nodelay' 'limit_conn|sl|t|name 10' 'limit_rate|sl|t|500k' 'gzip|sl|o|on' 'gzip_types|sl|t|text/css application/javascript application/json' 'proxy_send_timeout|sl|t|120s' 'proxy_connect_timeout|sl|t|10s'
  'proxy_buffering|sl|o|off' 'proxy_request_buffering|sl|o|off' 'proxy_http_version|sl|t|1.1' 'proxy_cache_bypass|sl|t|$http_upgrade' 'proxy_redirect|sl|t|off' 'proxy_hide_header|sl|t|X-Powered-By' 'proxy_ssl_server_name|sl|o|on' 'proxy_ssl_verify|sl|o|off'
  'access_log|sl|t|/var/log/nginx/site.access.log' 'error_log|sl|t|/var/log/nginx/site.error.log' 'server_tokens|sl|o|off' 'default_type|sl|t|text/plain' 'charset|sl|t|utf-8' 'rewrite|sli|t|^/old/(.*)$ /new/$1 permanent' 'set|sli|p|$variable value' 'include|sl|t|snippets/file.conf'
  'fastcgi_pass|l|t|unix:/run/php/php-fpm.sock' 'fastcgi_param|sl|p|SCRIPT_FILENAME $document_root$fastcgi_script_name' 'ssl_protocols|s|t|TLSv1.2 TLSv1.3' 'ssl_ciphers|s|t|HIGH:!aNULL:!MD5' 'ssl_dhparam|s|t|/etc/nginx/dhparam.pem' 'ssl_prefer_server_ciphers|s|o|off' 'http2|s|o|on'
  'server|u|t|127.0.0.1:3001' 'keepalive|u|t|16' 'least_conn|u|v|' 'ip_hash|u|v|' '+grupo|s|+|' '+otra|*|+|')
declare -gA NP_T=() NP_A=()
np_def() { NP_T[$1]=$2 NP_A[$1]=$3; }   # directiva, cómo se llama acá, para qué sirve
np_def +dom 'another domain' 'one more name for this site: www.example.com'
np_def +loc 'path' 'send /api/ or /photos/ somewhere else'
np_def +https 'https' "certificate: Let's Encrypt, another site’s or your files"
np_def +80 'http to https' 'visitors on http go to https'
np_def +ws 'websockets' 'for chats, dashboards and anything that updates live'
np_def +grupo 'server group' 'spread requests across several'
np_def +otra 'other directive' 'type any other nginx directive'
np_def proxy_pass 'sends to' 'the application that answers: container or address'
np_def return 'up' 'redirects or answers without an application: 301 https://… · 404'
np_def client_max_body_size 'maximum upload' 'the largest file that can be uploaded: 50m, 2g · 0 no limit'
np_def proxy_read_timeout 'response wait' 'how long to wait for the application to answer: 120s, 10m'
np_def proxy_set_header 'header to target' 'a value the application receives'
np_def add_header 'header to visitor' 'a value the browser receives: security, cache, CORS'
np_def listen 'port' 'where it listens: 80 · 443 ssl · 127.0.0.1:8080'
np_def root 'folder' 'where the files come from'
np_def alias 'folder for this path' 'replaces the path: ends in / if the path ends in /'
np_def index 'index page' 'which file opens when entering a folder'
np_def try_files 'looks for files' 'what it tries, in order; ending in /index.html it works for React or Vue'
np_def expires 'keep in browser' 'how long before asking again: 30d, 1h, off'
np_def autoindex 'list the folder' 'shows the files if there is no index page'
np_def error_page 'error page' 'what to show on failure: 404 /404.html'
np_def auth_basic 'asks for password' 'the title of the window asking for user and password · off removes it'
np_def auth_basic_user_file 'password file' 'the users who can enter, made with htpasswd'
np_def allow 'allows ip' 'who can enter: an ip, a network or all · followed by a blocks all'
np_def deny 'blocks ip' 'who cannot enter: an ip, a network or all'
np_def limit_req 'request limit' 'slows down whoever asks too much; the zone is defined in nginx.conf'
np_def limit_conn 'connection limit' 'connections at once per zone'
np_def limit_rate 'speed limit' 'per connection: 500k, 2m'
np_def gzip 'compress' 'sends text compressed'
np_def gzip_types 'what to compress' 'file types, besides html'
np_def proxy_send_timeout 'send wait' 'how long to wait while sending the request: 120s'
np_def proxy_connect_timeout 'connection wait' 'how long to wait for the application to pick up: 10s'
np_def proxy_buffering 'buffer the response' 'if no, the response goes out as it arrives'
np_def proxy_request_buffering 'buffer uploads' 'if no, uploads go straight to the application'
np_def proxy_http_version 'http version' 'used to talk to the application: 1.1'
np_def proxy_cache_bypass 'skip the cache' 'when to always ask the application'
np_def proxy_redirect 'fix redirects' 'how to change the ones the application sends: off, default'
np_def proxy_hide_header 'hide header' 'an application value the browser does not receive'
np_def proxy_ssl_server_name 'send the name' 'if the application uses https, tells it which domain is wanted'
np_def proxy_ssl_verify 'verify the target' 'if the application uses https, checks its certificate'
np_def access_log 'request log' 'where they are written · off keeps none'
np_def error_log 'error log' 'where they are written'
np_def server_tokens 'show the version' 'if no, nginx does not say its version'
np_def default_type 'file type' 'used when it is not recognized'
np_def charset 'encoding' 'almost always utf-8'
np_def rewrite 'rewrites the path' 'changes the requested address to another'
np_def set 'variable' 'a value to use in other lines'
np_def include 'includes file' 'adds the lines of another file'
np_def fastcgi_pass 'sends to php' 'where php-fpm listens'
np_def fastcgi_param 'value for php' 'a value php receives'
np_def ssl_certificate 'certificate' 'the full chain'
np_def ssl_certificate_key 'certificate key' 'the key file'
np_def ssl_protocols 'tls versions' 'which ones it accepts: TLSv1.2 TLSv1.3'
np_def ssl_ciphers 'ciphers' 'which ones it accepts'
np_def ssl_dhparam 'dh parameters' 'file for some ciphers'
np_def ssl_prefer_server_ciphers 'server chooses' 'which cipher to use, instead of the browser'
np_def http2 'http/2' 'faster loading with https'
np_def server 'server' 'one more address in the group: 127.0.0.1:3001 · may carry weight=2 or backup'
np_def keepalive 'kept connections' 'how many stay open for reuse'
np_def least_conn 'least busy' 'sends each request to the one with fewest'
np_def ip_hash 'always the same one' 'each visitor always goes to the same server'
np_def location 'path' 'which part of the site'
np_def if 'if' 'only when it is true'
np_def upstream 'server group' 'spreads the requests'
np_def map 'value table' 'a variable that depends on another'

# ── leer y cambiar la copia ─────────────────────────────────────────────────
np_dump() { ng_awk -v volcado=1 -v pos=1 -f "$DIR/lib/nginx.awk" "$1" >"$TMP/np.x" && ! grep -q "^E$US" "$TMP/np.x" && mjq -Rnc 'include "nginx"; [inputs] | arbol' <"$TMP/np.x" >"$2.n" && mv "$2.n" "$2"; }
np_leer() { np_dump "$W" "$NJ" && NP_N=$(jq length "$NJ"); }
np_j() { mjq "$@" "$NJ"; }
np_g() { np_j -r --arg i "$1" ".[] | select(.id == \$i) | $2"; }   # dato de una parte
np_ed() { # op l1 c1 l2 c2 texto cuántas_partes_suma: si el archivo no queda como se espera, lo deja como estaba
  local n=$NP_N; cp "$W" "$W.a"
  NP_PONE=$6 ng_awk -v op="$1" -v l1="$2" -v c1="$3" -v l2="$4" -v c2="$5" -f "$DIR/lib/nginx_ed.awk" "$W.a" >"$W"
  [[ $(tail -c 1 "$W.a") ]] && truncate -s -1 "$W"   # no terminaba en renglón nuevo: queda igual
  np_leer && ((NP_N == n + $7)) && return 0
  mv "$W.a" "$W"; np_leer; toast err 'It cannot be written like that: an unclosed quote, or a stray ; { } or #'; return 1
}
np_poner() { # parte texto: cambia una directiva, o el encabezado de un bloque
  local l1 c1 l2 c2 lb cb b; read -r l1 c1 l2 c2 lb cb b < <(np_g "$1" '"\(.l1) \(.c1) \(.l2) \(.c2) \(.lb) \(.cb) \(.b)"')
  if [[ $b == true ]]; then np_ed r "$l1" "$c1" "$lb" $((cb - 1)) "$2 " 0; else np_ed r "$l1" "$c1" "$l2" "$c2" "$2;" 0; fi
}
np_quitar() { # parte, con todo lo que tenga adentro
  local l1 c1 l2 c2 n; read -r l1 c1 l2 c2 n < <(np_j -r --arg i "$1" 'def baja($x; $i): [$i] + [$x[] | select(.p == $i) | baja($x; .id)[]]; . as $x | .[] | select(.id == $i) | "\(.l1) \(.c1) \(.l2) \(.c2) \(baja($x; $i) | length)"')
  np_ed q "$l1" "$c1" "$l2" "$c2" '' "-$n"
}
np_sangria() { # texto sangría: cada renglón con la sangría del lugar, y tabs si el archivo usa tabs
  local l o='' u='    '; [[ $2 == *$'\t'* ]] || { [[ ! $2 ]] && grep -q $'^\t' "$W"; } && u=$'\t'
  while IFS= read -r l; do [[ $l ]] && o+="$2${l//    /$u}"; o+=$'\n'; done <<<"$1"; REPLY=${o%$'\n'}
}
np_sumar() { # bloque texto directiva cuántas_partes: la pone donde corresponde dentro del bloque
  local op l c l0 h s b=$1 t=$2 k=$3
  # al lado de sus iguales; los permisos antes del primer bloqueo; los bloques al final; el resto antes del primer bloque
  IFS=$'\t' read -r op l c l0 h < <(np_j -r --arg b "$b" --arg k "$k" '(.[] | select(.id == $b)) as $p | [.[] | select(.p == $b)] as $h | ($k | IN("location", "if")) as $nb
    | ([$h[] | select(.k == $k and (.b | not))] | last) as $ig | ([$h[] | select(.k == "deny")][0]) as $de | ([$h[] | select(.b)][0].l1 // 1e9) as $pb | ([$h[] | select((.b | not) and .l1 <= $pb)] | last) as $an
    | ([$h[] | select(.l1 > $p.lb) | .l1][0] // 0) as $ref
    | (if $k == "allow" and $de != null then ["b", $de.l1, $de.c1] elif $nb then ["c", $p.l2, $p.c2] elif $ig != null then ["i", $ig.l2, $ig.c2] elif $an != null then ["i", $an.l2, $an.c2] else ["i", $p.lb, $p.cb] end) + [$p.l1, $ref] | map(tostring) | join("\t")')
  if ((h)); then s=$(sed -n "${h}p" "$W"); s=${s%%[![:space:]]*}
  else s=$(sed -n "${l0}p" "$W"); s=${s%%[![:space:]]*}; if [[ $s == *$'\t'* ]] || { [[ ! $s ]] && grep -q $'^\t' "$W"; }; then s+=$'\t'; else s+='    '; fi; fi
  np_sangria "$t" "$s"; t=$REPLY
  [[ $op == c ]] && ((l > 1)) && [[ $(sed -n "$((l - 1))p" "$W") == *[![:space:]]* ]] && t=$'\n'$t
  np_ed "$op" "$l" "$c" "$l" "$c" "$t" "$4"
}
np_crt() { np_bn; np_j -r --argjson b "$REPLY" '[.[] | select(.n != null and (.n as $n | $b | index($n) != null)) | .id] as $s | [.[] | select(.k == "ssl_certificate" and (.p as $p | $s | index($p) != null)) | .a[0]][0] // ""'; }   # certificado del sitio
np_bloque() { np_j -r --argjson n "$1" '.[] | select(.n == $n) | .id'; }   # número de bloque server: su id
np_bloque_nuevo() { # número texto cuántas_partes: un bloque server más, después de ese
  local l c s i; read -r l c i < <(np_j -r --argjson n "$1" '.[] | select(.n == $n) | "\(.l2) \(.c2) \(.l1)"'); s=$(sed -n "${i}p" "$W"); s=${s%%[![:space:]]*}
  np_sangria "$2" "$s"; np_ed i "$l" "$c" "$l" "$c" $'\n'"$REPLY" "$3" || return 1
  for i in "${!BN[@]}"; do ((BN[i] > $1)) && ((++BN[i])); done; BN+=($(($1 + 1)))
}
np_bn() { local IFS=,; REPLY="[${BN[*]}]"; }
np_paso() { # función args...: un solo paso para deshacer. Si falla, queda todo como estaba
  cp "$W" "$TMP/np.u$NU"; np_bn; NUB[NU]="$REPLY$US$PEND"; ((++NU))
  "$@" && { ! cmp -s "$W" "$TMP/np.u$((NU - 1))" || [[ $PEND != "${NUB[NU - 1]#*"$US"}" ]]; } && return 0
  np_atras; return 1
}
np_atras() { ((NU)) || return 1; local b; ((--NU)); cp "$TMP/np.u$NU" "$W"; IFS=$US read -r b PEND <<<"${NUB[NU]}"; IFS=, read -ra BN <<<"${b//[][]/}"; np_leer; }

# ── dominios ────────────────────────────────────────────────────────────────
np_doms() { np_bn; np_j -r --argjson b "$REPLY" '(map(select(.n != null and (.n as $n | $b | index($n) != null)) | .id)) as $s | [.[] | select(.k == "server_name" and (.p as $p | $s | index($p) != null)) | .a[]] | reduce .[] as $d ([]; if index($d) then . else . + [$d] end) | .[]'; }
np_dom_lista() { # parte nombres...: escribe el server_name
  local i=$1 d o=''; shift; for d; do [[ $d == *[\;\{\}\ ]* ]] && d="\"$d\""; o+=" $d"; done; np_poner "$i" "server_name$o"
}
np_dom_en() { # número de bloque, viejo, nuevo: cambia, agrega (viejo vacío) o quita (nuevo vacío)
  local b i v=$2 w=$3 x t; local -a A N; b=$(np_bloque "$1")
  if [[ ! $v ]]; then
    i=$(np_j -r --arg b "$b" '[.[] | select(.p == $b and .k == "server_name") | .id] | last // ""')
    if [[ $i ]]; then mapfile -t A < <(np_g "$i" '.a[] | select(. != "_" and . != "")'); for x in "${A[@]}"; do [[ $x == "$w" ]] && return 0; done; np_dom_lista "$i" "${A[@]}" "$w" || return 1; else np_sumar "$b" "server_name $w;" server_name 1 || return 1; fi
    # certbot deja un «if ($host = dominio)» por cada uno: el nuevo también lo necesita
    x=$(np_j -r --arg b "$b" '. as $x | [.[] | select(.p == $b and .k == "if" and (.v | test("^\\(\\$host = [^ )]+\\)$")) and (.id as $i | $x | any(.p == $i and .k == "return"))) | "\(.id) \(.v)"] | last // ""')
    [[ $x ]] || return 0
    i=${x%% *} v=${x##*= }; v=${v%)}; read -r x t < <(np_g "$i" '"\(.l1) \(.l2)"'); t=$(sed -n "${x},${t}p" "$W"); b=$(np_g "$i" '"\(.l2) \(.c2)"')
    [[ $t =~ ^[[:space:]]*if ]] || return 0
    np_ed i 0 0 "${b% *}" "${b#* }" "${t//"$v"/$w}" "$(np_j -r --arg i "$i" '[.[] | select(.p == $i)] | length + 1')"; return
  fi
  while IFS= read -r i; do
    mapfile -t A < <(np_g "$i" '.a[]'); N=()
    for x in "${A[@]}"; do if [[ $x == "$v" ]]; then [[ $w ]] && N+=("$w"); else N+=("$x"); fi; done
    if ((${#N[@]})); then np_dom_lista "$i" "${N[@]}" || return 1
    elif (($(np_j -r --arg b "$b" '[.[] | select(.p == $b and .k == "server_name")] | length') > 1)); then np_quitar "$i" || return 1
    else toast info 'At least one domain has to stay in the block'; return 1; fi
  done < <(np_j -r --arg b "$b" --arg v "$v" '[.[] | select(.p == $b and .k == "server_name" and (.a | index($v) != null)) | .id] | reverse[]')
  while i=$(np_j -r --arg b "$b" --arg v "(\$host = $v)" '[.[] | select(.p == $b and .k == "if" and .v == $v) | .id][0] // ""'); [[ $i ]]; do
    if [[ $w ]]; then np_poner "$i" "if (\$host = $w)" || return 1; else np_quitar "$i" || return 1; fi; done
  [[ $w ]] || return 0   # las redirecciones que lo nombraban van al nombre nuevo
  while IFS=$'\t' read -r i x; do np_poner "$i" "return $x" || return 1; done < <(np_j -r --arg b "$b" --arg v "$v" --arg w "$w" '("://" + ($v | gsub("\\."; "\\.")) + "(?<z>[/$:]|$)") as $re | . as $x | .[] | select(.k == "return" and (.p == $b or (.p as $p | $x | any(.id == $p and .p == $b))) and (.v | test($re))) | "\(.id)\t\(.v | sub($re; "://" + $w + .z))"')
}
np_dom_varios() { local n; local -a BQ=("${@:3}"); for n in "${BQ[@]}"; do np_dom_en "$n" "$1" "$2" || return 1; done; }
np_dom() { # bloque viejo nuevo: pregunta en cuáles bloques, si hay más de uno
  local b=$1 v=$2 w=$3 n; local -a BQ=(); n=$(np_g "$b" .n); np_bn
  mapfile -t BQ < <(np_j -r --argjson b "$REPLY" --arg v "$v" '. as $x | .[] | select(.n != null and (.n as $n | $b | index($n) != null)) | .id as $i | select($v == "" or ($x | any(.p == $i and .k == "server_name" and (.a | index($v) != null)))) | .n')
  if ((${#BQ[@]} > 1)); then pl ${#BQ[@]} 'block' 'blocks'
    popup "DOMAIN ▸ ${w:-$v}" "t|In the whole site: $REPLY (http, https…)" 'b|Only in this block' || return; [[ $REPLY == b ]] && BQ=("$n"); fi
  np_paso np_dom_varios "$v" "$w" "${BQ[@]}"
}
np_dom_bien() { # texto: REPLY = nombres. Acepta también expresiones de nginx, que van tal cual
  [[ $1 == [~._]* ]] && { [[ $1 == *[\;\{\}]* ]] && { toast err 'It cannot contain ; { }'; return 1; }; REPLY=$1; return 0; }; ng_doms_ok "$1"
}

# ── rutas, destinos y https ─────────────────────────────────────────────────
np_dir_bien() { # texto: REPLY = equipo:puerto, o el nombre de un grupo
  local d=${1// /}; d=${d#http://}; d=${d#https://}; d=${d%/}; [[ $d =~ ^[0-9]{1,5}$ ]] && d="127.0.0.1:$d"; REPLY=$d
  [[ $d =~ $NG_RE_DIR || $d =~ ^[A-Za-z0-9._-]+$ ]]
}
np_ruta_bien() { # texto: REPLY = ruta
  trim "$1"; local r=$REPLY; [[ $r =~ ^(=|~\*?|^~)\ *(.*)$ ]] && r="${BASH_REMATCH[1]} ${BASH_REMATCH[2]}"; while [[ $r != '~'* && $r == *//* ]]; do r=${r//\/\//\/}; done; REPLY=$r
  [[ $r =~ ^((=|\^~)\ )?/[^][:space:]\;{}\"\'#]*$ || $r =~ ^~\*?\ ([^[:space:]\;{}\"\']+|\"[^\"]+\")$ || $r =~ ^@[a-zA-Z0-9_-]+$ ]]
}
np_destino() { # parte o vacío, bloque: a qué aplicación manda
  local i=$1 b=$2 v='' h='' u='' e=http PD_C PD_D; [[ $i ]] && v=$(np_g "$i" .v)
  if [[ $v =~ ^(https?)://([^/\$]+)(/[^\$]*)?$ ]]; then e=${BASH_REMATCH[1]} h=${BASH_REMATCH[2]} u=${BASH_REMATCH[3]}
  elif [[ $v ]]; then ask 'SENDS TO' 'address' "$v" 'http://host:port · this one uses variables, change it whole' && np_paso np_poner "$i" "proxy_pass $REPLY"; return; fi
  ng_pick_dir 'WHERE DOES IT SEND IT?' || return; PD_D=${PD_D:-$h}
  local -a F_LABEL=('address' 'protocol' 'path on arrival') F_VAL=("$PD_D" "$e" "$u") F_TYPE=(text 'http,https' text) F_HINT=('host:port, for example 127.0.0.1:3000' '←→ changes it · what the application speaks; nearly always http' 'empty: received as is · / : without the part the path already matched')
  while form 'SENDS TO' 'ACCEPT'; do
    [[ ${F_VAL[0]} == https://* ]] && F_VAL[1]=https
    np_dir_bien "${F_VAL[0]}" || { confirm 'INVALID ADDRESS' 'Write it as host:port, for example 127.0.0.1:3000' 'Fix it?' || return; continue; }
    u=${F_VAL[2]// /}; [[ $u && $u != /* ]] && u=/$u; v="proxy_pass ${F_VAL[1]}://$REPLY$u"
    if [[ $i ]]; then np_paso np_poner "$i" "$v"; else np_paso np_sumar "$b" "$v;" proxy_pass 1; fi; return
  done
}
np_ws() { # bloque: las tres líneas que necesitan los websockets
  local i; i=$(np_j -r --arg b "$1" '[.[] | select(.p == $b and .k == "proxy_http_version") | .id][0] // ""')
  if [[ $i ]]; then np_poner "$i" 'proxy_http_version 1.1' || return 1; else np_sumar "$1" 'proxy_http_version 1.1;' proxy_http_version 1 || return 1; fi
  np_cab "$1" Upgrade '$http_upgrade' && np_cab "$1" Connection '"upgrade"'
}
np_cab() { # bloque cabecera valor: la cambia si está, o la agrega
  local i; i=$(np_j -r --arg b "$1" --arg h "${2,,}" '[.[] | select(.p == $b and .k == "proxy_set_header" and (.a[0] | ascii_downcase) == $h) | .id][0] // ""')
  if [[ $i ]]; then np_poner "$i" "proxy_set_header $2 $3"; else np_sumar "$1" "proxy_set_header $2 $3;" proxy_set_header 1; fi
}
np_ruta() { # bloque: una ruta nueva
  local b=$1 t r x PD_C PD_D n=1; popup 'PATH ▸ WHERE DOES IT GO?' 'a|An application: container or address' 'c|A folder with files' 'r|Redirect to another address' 'v|Empty: I will add the parts' || return; t=$REPLY
  [[ $t == a ]] && { ng_pick_dir 'WHERE DOES IT SEND IT?' || return; }
  local -a F_LABEL=('path') F_VAL=('/path/') F_TYPE=(text) F_HINT=('/ is the whole site · /api/ only what starts like that · = /health only that exact one')
  [[ $(np_j -r --arg b "$b" 'any(.[]; .p == $b and .k == "location" and .v == "/")') == true ]] || F_VAL=('/')
  case $t in
    a) F_LABEL+=('address' 'protocol' 'pass the path' 'websockets'); F_VAL+=("$PD_D" http 'yes' 'yes'); F_TYPE+=(text 'http,https' 'yes,no' 'yes,no'); F_HINT+=('host:port, for example 127.0.0.1:3000' '←→ changes it · what the application speaks; nearly always http' 'yes: it gets /api/users · no: it gets /users' '←→ changes it · best left on yes') ;;
    c) F_LABEL+=('folder' 'single page'); F_VAL+=('' 'no'); F_TYPE+=(text 'yes,no'); F_HINT+=('full folder on the server: /var/www/site' 'yes for React, Vue and the like: anything missing opens index.html · only on path /') ;;
    r) F_LABEL+=('to' 'keep the path' 'type'); F_VAL+=('' 'yes' 'permanent'); F_TYPE+=(text 'yes,no' 'permanent,temporary'); F_HINT+=('https://other.site.com' 'yes: /hello goes to https://other.site.com/hello' 'permanent: browsers remember it') ;;
  esac
  while form 'PATH' 'ACCEPT'; do
    np_ruta_bien "${F_VAL[0]}" || { confirm 'INVALID PATH' 'It starts with / and has no spaces, ; { } or quotes.' 'Fix it?' || return; continue; }; r=$REPLY
    [[ $(np_j -r --arg b "$b" --arg r "$r" 'any(.[]; .p == $b and .k == "location" and .v == $r)') == true ]] && { confirm 'PATH TAKEN' "There is already a path $r." 'Fix it?' || return; continue; }
    case $t in
      a) np_dir_bien "${F_VAL[1]}" || { confirm 'INVALID ADDRESS' 'Write it as host:port, for example 127.0.0.1:3000' 'Fix it?' || return; continue; }
        x="${F_VAL[2]}://$REPLY"; [[ ${F_VAL[3]} == 'no' && $r == /?* ]] && { [[ $r == */ ]] || r+=/; x+=/; }
        x=$'    proxy_pass '"$x"$';\n    proxy_http_version 1.1;\n    proxy_set_header Host $host;\n    proxy_set_header X-Real-IP $remote_addr;\n    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;\n    proxy_set_header X-Forwarded-Proto $scheme;\n'; n=7
        [[ ${F_VAL[4]} == 'yes' ]] && { x+=$'    proxy_set_header Upgrade $http_upgrade;\n    proxy_set_header Connection "upgrade";\n'; n=9; } ;;
      c) trim "${F_VAL[1]}"; x=$REPLY; [[ $x =~ ^/[^[:space:]\;{}\"\'\$]*$ ]] || { confirm 'INVALID FOLDER' 'It is a full folder, like /var/www/site, without spaces.' 'Fix it?' || return; continue; }
        [[ -e $x ]] || confirm 'THAT FOLDER DOES NOT EXIST' "$x" 'Use it anyway?' || continue
        if [[ $r == / ]]; then [[ ${F_VAL[2]} == 'yes' ]] && n='/index.html' || n='=404'; x=$'    root '"$x"$';\n    index index.html index.htm;\n    try_files $uri $uri/ '"$n"$';\n'; n=4
        else [[ $r == */ ]] && x="${x%/}/"; x=$'    alias '"$x"$';\n'; n=2; fi ;;
      r) trim "${F_VAL[1]}"; x=$REPLY; [[ $x =~ ^https?://[^[:space:]\;{}\"\'\\]+$ ]] || { confirm 'INVALID ADDRESS' 'It has to start with http:// or https://' 'Fix it?' || return; continue; }
        [[ ${F_VAL[2]} == 'yes' ]] && x="${x%/}\$request_uri"; [[ ${F_VAL[3]} == 'temporary' ]] && x="302 $x" || x="301 $x"; x=$'    return '"$x"$';\n'; n=2 ;;
      v) x='' ;;
    esac
    np_paso np_sumar "$b" "location $r {"$'\n'"$x}" location "$n"; return
  done
}
np_copiar() { # ruta: otra igual, con otro nombre
  local i=$1 b l1 l2 t n; ask 'COPY PATH' 'new path' "$(np_g "$i" .v)" 'the copy carries the same parts' || return; np_ruta_bien "$REPLY" || { toast err 'It starts with / and has no spaces, ; { } or quotes.'; return; }
  n=$REPLY; b=$(np_g "$i" .p); [[ $(np_j -r --arg b "$b" --arg r "$n" 'any(.[]; .p == $b and .k == "location" and .v == $r)') == true ]] && { toast err "There is already a path $n."; return; }
  np_paso np_copia "$i" "$n"
}
np_copia() {
  local l1 c1 l2 c2 n t; read -r l1 c1 l2 c2 n < <(np_j -r --arg i "$1" 'def baja($x; $i): [$i] + [$x[] | select(.p == $i) | baja($x; .id)[]]; . as $x | .[] | select(.id == $i) | "\(.l1) \(.c1) \(.l2) \(.c2) \(baja($x; $i) | length)"')
  t=$(LC_ALL=C ng_awk -v a="$l1" -v c="$c1" -v b="$l2" -v d="$c2" 'NR >= a && NR <= b { s = $0; if (NR == b) s = substr(s, 1, d); if (NR == a) { match(s, /^[ \t]*/); s = substr(s, 1, RLENGTH) substr(s, c) } print s }' "$W")
  np_ed i 0 0 "$l2" "$c2" $'\n'"$t" "$n" && np_poner "$(np_j -r --argjson v "$1" --argjson n "$n" '.[$v + $n - 1].id')" "location $2"
}
np_red80() { # número de bloque [1 = con la ruta de Let's Encrypt]: agrega el bloque que manda de http a https
  local d t='' n=5 b v6=''; b=$(np_bloque "$1"); d=$(np_j -r --arg b "$b" '[.[] | select(.p == $b and .k == "server_name") | .v] | join(" ")')
  [[ $(np_j -r --arg b "$b" 'any(.[]; .p == $b and .k == "listen" and (.v | startswith("[::]")))') == true ]] && { v6=$'    listen [::]:80;\n'; ((++n)); }
  [[ ${2:-} ]] && { t=$'\n    location ^~ /.well-known/acme-challenge/ {\n        root '"$NG_ACME"$';\n    }\n'; ((n += 2)); }
  np_bloque_nuevo "$1" $'server {\n    listen 80;\n'"$v6"$'    server_name '"${d:-_}"$';\n'"$t"$'\n    location / {\n        return 301 https://$host$request_uri;\n    }\n}' "$n"
}
np_ssl() { # número certificado clave redirigir(0/1) [1 = Let's Encrypt]: pone el https en el bloque
  local b i e; b=$(np_bloque "$1")
  np_una "$b" ssl_certificate "$2" && np_una "$b" ssl_certificate_key "$3" || return 1
  if [[ $(np_j -r --arg b "$b" 'any(.[]; .p == $b and .k == "listen" and (.a | index("ssl") != null))') != true ]]; then
    e=$(ng_env x x true '{}' | jq -r '"\(.h2) \(.v6_443)"'); i='443 ssl'; [[ $e == 'listen '* ]] && i+=' http2'
    np_sumar "$b" "listen $i;" listen 1 || return 1; [[ $e == *' true' ]] && { np_sumar "$b" "listen [::]:$i;" listen 1 || return 1; }
    [[ $e == 'on '* ]] && { np_una "$b" http2 on || return 1; }
  fi
  (($4)) || return 0
  while i=$(np_j -r --arg b "$b" '[.[] | select(.p == $b and .k == "listen" and (.a | index("ssl") == null)) | .id] | last // ""'); [[ $i ]]; do np_quitar "$i" || return 1; done
  np_red80 "$1" "${5:-}"
}
np_una() { # bloque directiva valor: de las que van una sola vez
  local i; i=$(np_j -r --arg b "$1" --arg k "$2" '[.[] | select(.p == $b and .k == $k) | .id][0] // ""'); if [[ $i ]]; then np_poner "$i" "$2 $3"; else np_sumar "$1" "$2 $3;" "$2" 1; fi
}
np_https() { # bloque: elige el certificado
  local b=$1 n MAN="$TMP/np.man.json" c k r=0 ya p80; n=$(np_g "$b" .n); ya=$(np_j -r --arg b "$b" '[.[] | select(.p == $b and .k == "ssl_certificate") | .a[0]][0] // ""')
  jq -nc --arg c "$ya" '{doms: $ARGS.positional, https: "no", crt: $c, key: ""}' --args $(np_doms | grep -v '^[~._]') >"$MAN"; [[ $(jq '.doms | length' "$MAN") != 0 ]] || { toast err 'A domain is needed first'; return; }
  ng_https || return; IFS=$US read -r r c k < <(ng_get '"\(.https)\u001f\(.crt)\u001f\(.key)"')
  [[ $r == no ]] && { [[ $ya ]] && toast info 'To remove it, use d on the certificate, its key and port 443'; return; }
  p80=0; if [[ ! $ya && $(np_j -r --arg b "$b" '[.[] | select(.p == $b and .k == "listen")] | length == 0 or any(.[]; .a | index("ssl") == null)') == true ]]; then
    popup 'VISITORS ON HTTP' 'r|Go to https' 's|Keep seeing the site without https' || return; [[ $REPLY == r ]] && p80=1; fi
  if [[ $r == le ]]; then np_paso np_pend "$n $p80 $c"; toast info 'The certificate is requested when applying, with x'; else np_paso np_ssl "$n" "$c" "$k" "$p80"; fi
}
np_pend() { PEND=$1; }
np_acme() { # Let's Encrypt busca un archivo en el sitio: cada bloque que lo pueda servir necesita esta ruta
  local n b; for n in "${BN[@]}"; do b=$(np_bloque "$n")
    [[ $(np_j -r --arg b "$b" 'any(.[]; .p == $b and (.k == "return" or (.k == "location" and (.v | test("acme-challenge")))))') == true ]] && continue
    np_sumar "$b" $'location ^~ /.well-known/acme-challenge/ {\n    root '"$NG_ACME"$';\n}' location 2 || return 1; done
}
np_grupo() { # grupo de servidores, arriba del sitio
  local n d t='' c=1 l x; local -a F_LABEL=('name' 'servers') F_VAL=('' '') F_TYPE=(text text) F_HINT=('to use it later in «sends to»: shop_web' 'separated by spaces: 127.0.0.1:3000 127.0.0.1:3001')
  form 'SERVER GROUP' 'ACCEPT' || return; n=${F_VAL[0]// /}; [[ $n =~ ^[A-Za-z0-9_.-]+$ ]] || { toast err 'The name takes letters, numbers, dashes and dots'; return; }
  ng_j -e --arg n "$n" 'any(.ups[]; .n == $n)' >/dev/null && { toast err "There is already a group called $n"; return; }
  for d in ${F_VAL[1]//,/ }; do np_dir_bien "$d" || { toast err "Invalid address: $d"; return; }; t+="    server $REPLY;"$'\n'; ((++c)); done; ((c > 1)) || { toast err 'At least one server is needed'; return; }
  x=$(np_bloque "$(printf '%s\n' "${BN[@]}" | sort -n | head -1)"); read -r l d < <(np_g "$x" '"\(.l1) \(.c1)"'); x=$(sed -n "${l}p" "$W"); x=${x%%[![:space:]]*}; np_sangria "upstream $n {"$'\n'"$t}" "$x"
  np_paso np_ed b "$l" "$d" "$l" "$d" "$REPLY"$'\n' "$c" && toast ok "Group $n: choose it in «sends to» by typing its name"
}

# ── cambiar, agregar y quitar ───────────────────────────────────────────────
np_nombre() { REPLY=''; [[ $1 ]] && REPLY=${NP_T[$1]-$1}; return 0; }
np_valor() { # directiva valor: pregunta el valor. REPLY = como va en el archivo
  local k=$1 v=$2 t n d; np_nombre "$k"; n=$REPLY; t=${NP_TIPO[$k]-t}
  if [[ $v == *$'\n'* ]]; then printf '%s\n' "$v" >"$TMP/np.valor"; edit_file "$TMP/np.valor" "$k" || return 1; REPLY=$(<"$TMP/np.valor"); [[ $REPLY ]]; return; fi
  if [[ $t == p ]]; then
    d=$(jq -nr --arg k "$k" --arg v "$v" -L "$DIR/lib" 'include "nginx"; {k: $k, v: $v, a: ($v | split(" "))} | en_dos | "\(.n)\u001f\(.v)"')
    local s=text; [[ ${d%%"$US"*} =~ [Aa]uth|[Tt]oken|[Ss]ecret|[Pp]assw|[Kk]ey|[Cc]lave && ${d#*"$US"} != *'$'* ]] && s=secret
    local -a F_LABEL=("$([[ $k == error_page ]] && echo 'codes' || echo 'name')" 'value') F_VAL=("${d%%"$US"*}" "${d#*"$US"}") F_TYPE=(text "$s") F_HINT=("${NP_A[$k]-}" 'with spaces, it goes in quotes')
    form "${n^^}" 'ACCEPT' || return 1; trim "${F_VAL[0]}"; d=$REPLY; trim "${F_VAL[1]}"; [[ $d && $REPLY ]] || { toast err 'Both are needed: name and value'; return 1; }; REPLY="$d $REPLY"; return 0
  fi
  ask "${n^^}" "${k:0:26}" "$v" "${NP_A[$k]-}"
}
np_cambiar() { # fila: según qué sea
  local i=${1%%.*} k b v t; IFS=$US read -r k b < <(np_g "$i" '"\(.k)\u001f\(.p)"'); v=$(np_g "$i" .v)
  case $k in
    server_name) v=$(np_g "$i" ".a[${1#*.}]"); ask 'DOMAIN' 'domain' "$v" 'app.example.com' || return; np_dom_bien "$REPLY" || return; t=$REPLY; [[ $t != "$v" ]] || return; [[ $t != *' '* || $t == '~'* ]] || { toast err 'Just one: add the others with n'; return; }; np_dom "$b" "$v" "$t" ;;
    location) ask 'PATH' 'path' "$v" '/ is the whole site · /api/ only what starts like that · = /health only that exact one' || return; np_ruta_bien "$REPLY" || { toast err 'It starts with / and has no spaces, ; { } or quotes.'; return; }; np_paso np_poner "$i" "location $REPLY" ;;
    proxy_pass) np_destino "$i" "$b" ;;
    ssl_certificate|ssl_certificate_key) popup 'CERTIFICATE' "o|Choose another: Let's Encrypt, another site’s or your files" 'e|Type the file path' || return
      if [[ $REPLY == o ]]; then np_https "$b"; else np_valor "$k" "$v" && np_paso np_poner "$i" "$k $REPLY"; fi ;;
    include) popup 'INCLUDES FILE' 'v|See what is in it' 'c|Change which one' || return
      if [[ $REPLY == v ]]; then t=$(np_g "$i" '.a[0]'); [[ $t == /* ]] || t="$NG_DIR/$t"; PMODE=code pager "$t" 0 np_d_inc "$t"; else np_valor "$k" "$v" && np_paso np_poner "$i" "$k $REPLY"; fi ;;
    *) if [[ $v == on ]]; then np_paso np_poner "$i" "$k off"; elif [[ $v == off && ${NP_TIPO[$k]-} == o ]]; then np_paso np_poner "$i" "$k on"
      elif [[ ! $v ]]; then toast info 'This line takes no value: remove it with d'
      else t=$(np_g "$i" .q); np_valor "$k" "$v" && np_paso np_poner "$i" "$t $REPLY"; fi ;;
  esac
}
np_d_inc() { local -a FL=(); local f; ng_expand "$1"; for f in "${FL[@]}"; do ((${#FL[@]} > 1)) && printf '## %s\n' "$f"; ng_tapar <"$f"; done; ((${#FL[@]})) || echo 'There is no file with that name, or your user cannot read it.'; }
np_d_cat() { # letra del lugar: lo que se puede agregar ahí
  local e k c t v; for e in "${NP_CAT[@]}"; do IFS='|' read -r k c t v <<<"$e"; [[ $c == *"$1"* || $c == '*' ]] || continue
    [[ $k == http2 ]] && ! ng_ver_min 1.25.1 && continue; printf '%s\n' "$k$US${NP_T[$k]-$k}$US${NP_A[$k]-}$US$([[ $k == +* ]] || echo "$k")"; done
}
np_elegir() { # lugar título: REPLY = qué agregar
  eval "$list_vars"; local NOMARK=1 lugar=$1 tit=$2; local -a SPEC=('WHAT|26' 'WHAT FOR|*' 'DIRECTIVE|27|100') HK=('↑↓|move' 'enter|add' '/|search' 'q|back')
  ng_fill np_d_cat "$lugar"
  while :; do tbl_show "ADD ▸ $tit" "${#V[@]} "; read_key 5; list_key && continue
    case $KEY in ENTER|RIGHT) list_id; [[ $REPLY ]] && return 0 ;; q|ESC|LEFT) return 1 ;; esac; done
}
np_agregar() { # bloque, vacío si es suelto en el archivo
  local b=$1 k bk c t v i n; bk=$([[ $b ]] && np_g "$b" .k)
  case $bk in
    map|geo|types|split_clients) local -a F_LABEL=('when it is' 'becomes') F_VAL=('' '') F_TYPE=(text text) F_HINT=('the value, or ~ and an expression · default: all the rest' 'with spaces, it goes in quotes'); form 'VALUE' 'ACCEPT' || return
      [[ ${F_VAL[0]// /} && ${F_VAL[1]// /} ]] || { toast err 'Both are needed: name and value'; return; }; np_paso np_sumar "$b" "${F_VAL[0]} ${F_VAL[1]};" '' 1; return ;;
    server) c=s ;; location) c=l ;; if) c=i ;; upstream) c=u ;; *) c=x ;;
  esac
  np_nombre "${bk:-archivo}"; [[ $bk == server ]] && REPLY=$(np_doms | head -1); [[ $bk == location ]] && REPLY+=" $(np_g "$b" .v)"
  np_elegir $c "$REPLY" || return; k=$REPLY
  case $k in
    +dom) ask 'ANOTHER DOMAIN' 'domain' '' 'www.example.com · several separated by spaces' || return; np_dom_bien "$REPLY" || return; t=$REPLY
      np_bn; [[ $t == '~'* ]] && { np_dom "$b" '' "$t"; return; }; for v in $t; do np_dom "$b" '' "$v" || return; done ;;
    +loc) np_ruta "$b" ;; +https) np_https "$b" ;; +grupo) np_grupo ;; +ws) np_paso np_ws "$b" || toast info 'It already has them' ;;
    +80) np_bn; n=$(np_g "$b" .n)
      [[ $(np_j -r --arg b "$b" 'any(.[]; .p == $b and (.k == "ssl_certificate" or (.k == "listen" and (.a | index("ssl") != null))))') == true ]] || { toast info 'This block has no https yet: add it first'; return; }
      [[ $(np_j -r --argjson s "$REPLY" '. as $x | any(.[] | select(.n != null and (.n as $n | $s | index($n) != null)); .id as $i | $x | any(.p == $i and .k == "listen" and (.a | index("ssl") == null)))') != true ]] || { toast info 'The site already answers http in another block'; return; }
      np_paso np_red80 "$n" ;;
    +otra) local -a F_LABEL=('directive' 'value') F_VAL=('' '') F_TYPE=(text text) F_HINT=('the name, as in the nginx documentation' 'what goes before the ; · blocks are written by editing as text'); form 'OTHER DIRECTIVE' 'ACCEPT' || return
      k=${F_VAL[0]// /}; [[ $k =~ ^[a-z][a-z0-9_]*$ ]] || { toast err 'The name takes lowercase letters, numbers and _'; return; }; trim "${F_VAL[1]%;}"; np_paso np_sumar "$b" "$k${REPLY:+ $REPLY};" "$k" 1 ;;
    proxy_pass) i=$(np_j -r --arg b "$b" '[.[] | select(.p == $b and .k == "proxy_pass") | .id][0] // ""'); np_destino "$i" "$b" ;;
    *) t=${NP_TIPO[$k]}; v=${NP_VAL[$k]}; i=''
      [[ $t == p || $k == @(listen|allow|deny|include|limit_req|limit_conn|access_log|error_log|proxy_hide_header|rewrite|return|server) ]] || i=$(np_j -r --arg b "$b" --arg k "$k" '[.[] | select(.p == $b and .k == $k) | .id][0] // ""')
      [[ $i ]] && { toast info 'It was already there: change the value'; np_cambiar "$i"; return; }
      case $t in
        v) np_paso np_sumar "$b" "$k;" "$k" 1; return ;;
        o) np_nombre "$k"; popup "${REPLY^^}" 's|Yes' 'n|No' || return; [[ $REPLY == s ]] && v=on || v=off ;;
        *) np_valor "$k" "$v" || return; v=$REPLY ;;
      esac; np_paso np_sumar "$b" "$k $v;" "$k" 1 ;;
  esac
}
np_borrar() { # fila
  local i=${1%%.*} k b n; IFS=$US read -r k b n < <(np_g "$i" '"\(.k)\u001f\(.p)\u001f\(.n // "")"')
  if [[ $k == server_name ]]; then np_dom "$b" "$(np_g "$i" ".a[${1#*.}]")" ''; return; fi
  if [[ $n && $k == server ]]; then
    ((${#BN[@]} > 1)) || { toast err 'It is the only block of the site: to delete it all, use d in the domain list'; return; }
    confirm 'REMOVE THE BLOCK' "It stops listening on: $(np_j -r --arg b "$i" '[.[] | select(.p == $b and .k == "listen") | .v] | join("  ")')" 'It can be undone with u.' || return; np_paso np_bloque_fuera "$i" "$n"; return
  fi
  if [[ $(np_g "$i" .b) == true ]]; then np_nombre "$k"; confirm "REMOVE ▸ $REPLY $(np_g "$i" '.v[:40]')" 'It goes away with everything inside.' 'It can be undone with u.' || return; fi
  np_paso np_quitar "$i"
}
np_bloque_fuera() { local x; local -a B2=(); np_quitar "$1" || return 1; for x in "${BN[@]}"; do ((x == $2)) && continue; ((x > $2)) && ((--x)); B2+=("$x"); done; BN=("${B2[@]}"); }

# ── pantalla ────────────────────────────────────────────────────────────────
np_f_rows() {
  local id t k n v c m q; np_bn
  [[ $PEND ]] && [[ ! $FOCO ]] && printf '%s\n' "+$US● https$US$US"'requested from Let’s Encrypt when applying'"$US"
  np_j -r --argjson b "$REPLY" --arg f "$FOCO" --slurpfile o "$OJ" 'include "nginx"; partes($b; $f; $o[0])' | while IFS=$US read -r id t k n v c m; do
    np_nombre "$k"; q=$REPLY; [[ $m ]] && m='● ' || m='  '
    case $t in
      srv) [[ $c ]] && q='▞▞ HTTPS' || q='▞▞ HTTP'; n='listens on' m='' v=${v:-80} k='' ;;
      arc) q='▞▞ FILE' n='also has' m='' ;;
      dom) q='domain'; [[ $n ]] && n='main' ;;
      cab) case $k in if) q='condition' ;; upstream) q='name' ;; map) q='variables' ;; esac ;;
      blk) pl "$c" 'part' 'parts'; [[ $v == lua ]] && v='lua program' || v+="${v:+ · }$REPLY" ;;
      map) q='value' k='' ;;
    esac
    [[ $t == dir ]] && case $v in on) v='yes' ;; off) v='no' ;; esac
    printf '%s\n' "$id$US$m$q$US$n$US$v$US$k"
  done
}
np_color() { case $2 in ●*) RC=$YEL ;; ▞*) RC=$B$CYA ;; esac; [[ $1 == - ]] && RC=$DIM; return 0; }
np_d_ver() { # el sitio como va quedando, sin las claves
  local a b; while read -r a b; do sed -n "${a},${b}p" "$W"; echo; done < <(if [[ $FOCO ]]; then np_g "$FOCO" '"\(.l1) \(.l2)"'; else np_bn; np_j -r --argjson b "$REPLY" '.[] | select(.n != null and (.n as $n | $b | index($n) != null)) | "\(.l1) \(.l2)"'; fi) | ng_tapar
}
screen_ng_partes() { # sitio
  eval "$list_vars"
  local id=$1 f real huella W="$TMP/np.conf" NJ="$TMP/np.json" OJ="$TMP/np.ori.json" NP_N=0 NU=0 PEND='' FOCO='' NOMARK=1 ROWC=np_color off a i k t ch e; local -a BN NUB=() FO=() HK SPEC; local -A NP_TIPO=() NP_VAL=()
  for e in "${NP_CAT[@]}"; do IFS='|' read -r k _ t a <<<"$e"; NP_TIPO[$k]=$t NP_VAL[$k]=$a; done
  f=$(ng_s "$id" .f); off=$(ng_s "$id" .off); real=$(realpath "$f"); mapfile -t BN < <(ng_s "$id" '.bl[].n'); ng_nombre "$id"; local nom=$REPLY
  [[ -r $real ]] || { toast err 'Your user cannot read this file: run HEKATON with sudo'; return; }
  ng_hash "$real"; huella=$REPLY; (umask 077; cat "$real" >"$W"); chmod 600 "$W"
  np_leer || { toast err 'The file has unclosed braces or quotes: edit it as text, with t'; return; }
  cp "$NJ" "$OJ"; local D0; D0=$(np_doms | sort)
  while :; do
    ((COLS < 110)) && SPEC=('WHAT|23' 'NAME|17' 'VALUE|*') || SPEC=('WHAT|26' 'NAME|28' 'VALUE|*' 'DIRECTIVE|26|125')
    ng_fill np_f_rows
    while :; do
      cmp -s "$W" "$real" && [[ ! $PEND ]] && ch='' || ch='● not applied'
      HK=('↑↓|move' "enter|$([[ $FOCO ]] && echo 'change' || echo 'change or open')" 'n|add' 'd|remove' 'c|copy path'); ((NU)) && HK+=('u|undo'); HK+=('v|preview' 'x|review and apply' '/|filter' 'q|back')
      t=$nom; [[ $FOCO ]] && { k=$(np_g "$FOCO" .k); np_nombre "$k"; t+=" ▸ $REPLY $(np_g "$FOCO" '.v[:40]')"; }
      tbl_show "NGINX ▸ $t" "$ch "; read_key 5; list_key || break
    done
    a=$KEY; list_id; id=$REPLY; i=${id%%.*}
    case $a in
      TICK|NONE) continue ;;
      q|ESC|LEFT)
        if [[ $FOCO ]]; then i=$FOCO; FOCO=${FO[-1]}; unset 'FO[-1]'; FILTER=''; ng_fill np_f_rows; list_sync "$i"; continue; fi
        [[ $ch ]] && { confirm 'LEAVE WITHOUT APPLYING' 'The changes you made will be lost.' || continue; }; return ;;
      u) np_atras && { [[ ! $FOCO || $(np_g "$FOCO" .b) == true ]] || FOCO='' FO=(); toast info 'Undone'; } ;;
      v) PMODE=code pager "$nom" 0 np_d_ver ;;
      x) np_aplicar && return ;;
      n) if [[ ! $id || $id == - ]]; then k=''; elif [[ $id == + ]]; then k=$(np_bloque "${BN[0]}"); elif [[ $FOCO ]]; then k=$FOCO; else k=$(np_g "$i" 'if .n then .id else .p end'); fi; [[ $k == 0 ]] && k=''
        if [[ $id && $id != [-+] && $i != "$FOCO" && $(np_g "$i" '.b and (.n | not) and (.lua | not)') == true ]]; then
          np_nombre "$(np_g "$i" .k)"; popup 'ADD ▸ WHERE?' "a|Inside: $REPLY $(np_g "$i" '.v[:40]')" 'f|Outside, next to it' || continue; [[ $REPLY == a ]] && k=$i; fi
        [[ $k ]] || { popup 'IN THE FILE' 'g|A server group' && np_grupo; continue; }
        np_agregar "$k" ;;
      c) [[ $id && $(np_g "$i" .k) == location && $i != "$FOCO" ]] && np_copiar "$i" || toast info 'Move to a path to copy it' ;;
      d|DEL) case $id in ''|-) ;; +) np_paso np_pend '' ;; *) [[ $i == "$FOCO" ]] && { toast info 'To remove it whole, go back with q and press d'; continue; }; np_borrar "$id" ;; esac ;;
      ENTER|RIGHT|e) case $id in ''|-|+) continue ;; esac
        if [[ $i != "$FOCO" && $(np_g "$i" .b) == true ]]; then
          [[ $(np_g "$i" .lua) == true ]] && { toast info 'It is a lua program: change it by editing as text'; continue; }
          [[ $(np_g "$i" '.n // ""') ]] && { np_agregar "$i"; continue; }
          FO+=("$FOCO"); FOCO=$i CUR=0 TOP=0 FILTER=''; ID=(); continue; fi
        np_cambiar "$id" ;;
    esac
  done
}
np_grabar() { # nota
  cmp -s "$W" "$real" && return 0
  plan_new; plan_poner "$real" "$W" "$huella"; ng_key "$f"; plan nota "$REPLY" "$real" "$1"
  ng_run 'Applying…'; case $? in 0) ng_hash "$real"; huella=$REPLY; return 0 ;; 100) return 1 ;; esac
  ng_mal 'v|Go back and fix it'; return 1
}
np_aplicar() { # rc 0 si quedó aplicado. Usa las variables de screen_ng_partes
  local n=0 red=0 c='' hay=true pedir=0 rc k d p=0 x; local -a DD
  cmp -s "$W" "$real" && [[ ! $PEND ]] && { toast info 'There are no changes to apply'; return 1; }
  mapfile -t DD < <(np_doms | grep -v '^[~._]'); [[ $off == true ]] || ng_repe "${DD[*]}" "$f" || return 1
  if [[ $PEND ]]; then read -r n red c <<<"$PEND"; [[ $(np_crt) ]] || hay=false
  elif [[ $(np_doms | sort) != "$D0" ]]; then c=$(np_crt); [[ $c == /etc/letsencrypt/live/* ]] || c=''; fi
  if [[ $c && $off != true ]]; then
    for d in "${DD[@]}"; do [[ $d == \** ]] && { toast info 'With a wildcard (*) the certificate is requested separately, with certbot over DNS'; c=''; break; }; done; fi
  if [[ $c && $off != true ]]; then
    ng_priv 'Checking the certificate…' ng_le_hay "$c" "${DD[@]}"; rc=$?
    case $rc in 0) ;; 100) return 1 ;; *) ng_le_pregunta "$hay" "${DD[@]}" || return 1; [[ $REPLY == p ]] && pedir=1 ;; esac
    if [[ $PEND ]] && ((!rc)); then np_paso np_ssl "$n" "$c" "${c%/*}/privkey.pem" "$red" 1 || return 1; PEND=''; fi   # ya existe y sirve
    ((pedir)) && { np_paso np_acme; :; }
  fi
  if ! cmp -s "$W" "$real"; then ng_revisar "$nom" "$real" "$W" || { ((pedir)) && np_atras; return 1; }; np_grabar 'changed by parts' || return 1; fi
  if ((pedir)); then
    ng_j -e --arg c "$c" --arg f "$f" 'any(.sitios[]; .crt == $c and .f != $f)' >/dev/null && c="/etc/letsencrypt/live/${DD[0]}-hekaton/fullchain.pem"   # lo comparte con otro archivo: uno aparte
    k=${c%/*}; ng_priv "Requesting the certificate from Let's Encrypt…" ng_le "${k##*/}" "$NG_ACME" "$NG_BIN" "${DD[@]}"; rc=$?
    ((rc)) && { ng_le_mal 'The rest of the changes were applied. Once it is fixed, request it again from the form.'; return 0; }
    if [[ $PEND ]]; then np_paso np_ssl "$n" "$c" "$k/privkey.pem" "$red" 1; else np_paso np_cert_todos "$c" "$k/privkey.pem"; fi; np_grabar 'with certificate' || return 0
  fi
  ng_load; [[ $off == true ]] && { toast ok 'Saved: it is off, it gets tested when you turn it on'; return 0; }
  ((NG_PARADO)) && { ng_bien 'Saved'; return 0; }
  d=''; for x in "${DD[@]}"; do [[ $x == \** ]] || { d=$x; break; }; done; [[ $d ]] || { ng_bien 'Applied'; return 0; }
  np_dump "$real" "$NJ"; [[ $(np_crt) ]] && p=1
  spin "Trying $d…" ng_pide "$d" "$p"; ng_codigo "$d" "$(<"$TMP/out")"; return 0
}
np_cert_todos() { # certificado clave: en todos los bloques que ya tenían uno
  local n b; for n in "${BN[@]}"; do b=$(np_bloque "$n"); [[ $(np_j -r --arg b "$b" 'any(.[]; .p == $b and .k == "ssl_certificate")') == true ]] || continue; np_una "$b" ssl_certificate "$1" && np_una "$b" ssl_certificate_key "$2" || return 1; done
}
