# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/nginx.sh: no editar a mano
# nginx: leer la configuración, armar archivos y aplicarlos. Los sitios de HEKATON viven en
# /etc/nginx/hekaton/<namespace>/. Todo cambio pasa por ng_tx: copia, prueba y recarga, y si
# algo falla deja todo como estaba. Leer no pide permisos; escribir va con root o sudo.

declare -p NG_BIN >/dev/null 2>&1 || NG_BIN='' NG_DIR='' NG_CONF='' NG_VER='' NG_PID=''
NG_VAR=/var/lib/hekaton/nginx              # historial, compartido por quienes administran el servidor
NG_ACME=/var/www/hekaton-acme              # donde Let's Encrypt busca su archivo de prueba
NG_RE_DOM='^(\*\.)?([a-z0-9_]([a-z0-9_-]*[a-z0-9_])?\.)*[a-z0-9]([a-z0-9-]*[a-z0-9])?$'
NG_RE_DIR='^(\[[0-9A-Fa-f:]+\]|[A-Za-z0-9._-]+):[0-9]{1,5}$|^unix:/[^][:space:];{}"'\'']+$'

ng_bin() { # en Debian está en /usr/sbin, que no suele estar en el PATH de un usuario común
  [[ $NG_BIN ]] && return 0
  local b; for b in "$(command -v nginx)" /usr/sbin/nginx /usr/local/sbin/nginx /usr/local/nginx/sbin/nginx; do [[ $b && -x $b ]] && { NG_BIN=$b; return 0; }; done; return 1
}
ng_find() { # versión y carpetas, según cómo fue compilado
  ng_bin || return 1; [[ $NG_DIR ]] && return 0
  local v; v=$("$NG_BIN" -V 2>&1); NG_VER=$(grep -oE 'nginx/[0-9.]+' <<<"$v" | head -1); NG_VER=${NG_VER#*/}
  NG_CONF=$(grep -oE -- '--conf-path=[^ ]+' <<<"$v"); NG_CONF=${NG_CONF#*=}; NG_CONF=${NG_CONF:-/etc/nginx/nginx.conf}; NG_DIR=${NG_CONF%/*}
  NG_PID=$(grep -oE -- '--pid-path=[^ ]+' <<<"$v"); NG_PID=${NG_PID#*=}; NG_PID=${NG_PID:-/run/nginx.pid}
}
ng_ver_min() { [[ $(printf '%s\n' "$1" "$NG_VER" | sort -V | head -1) == "$1" ]]; }
ng_on() { local p; p=$(ng_j -r '.h.pid // ""'); p=${p:-$NG_PID}; [[ -s $p ]] && [[ -d /proc/$(tr -dc 0-9 <"$p") ]]; }
ng_awk() { LC_ALL=C awk "$@"; }
ng_j() { mjq "$@" "$TMP/ng.json"; }
ng_sum() { grep -v '^# hekaton {' "$1" | sha256sum | cut -c1-16; }
ng_hash() { local s; s=$(sha256sum <"$1") && REPLY=${s%% *}; }

# ── índice ──────────────────────────────────────────────────────────────────
ng_expand() { # patrón: FL += archivos que carga nginx, en su orden
  local LC_ALL=C IFS='' p=$1 f -; set +f; shopt -s nullglob
  [[ $p == /* ]] || p="$NG_DIR/$p"
  for f in $p; do [[ -d $f ]] || FL+=("$f"); done; shopt -u nullglob
}
# Corre dentro de spin. Deja el índice en $TMP/ng.json y escribe cuántos archivos no pudo leer.
ng_scan() {
  ng_find || { echo 'nginx was not found on this machine' >&2; return 1; }
  [[ -r $NG_CONF ]] || { echo "Cannot read $NG_CONF" >&2; return 1; }
  local f r c l p i n=0 inc='' w="$TMP/ng.$BASHPID"; local -a FL=() TODO=() OFF=() OK=() HE=(); local -A VISTO=() REAL=()
  # los sitios, en el orden en que los carga nginx; un archivo puede traer otros adentro
  ng_awk -f "$DIR/lib/nginx.awk" "$NG_CONF" >"$w.conf" || return 1
  while IFS=$US read -r r f c l p; do [[ $r == I && $c == http ]] && { ng_expand "$p"; inc+="$p$US"; }; done <"$w.conf"
  TODO=("${FL[@]}")
  while ((${#TODO[@]} && n++ < 5)); do
    OK=(); for f in "${TODO[@]}"; do [[ -r $f && ! ${VISTO[$f]-} ]] && OK+=("$f"); done; FL=()
    ((${#OK[@]})) || break
    for f in "${OK[@]}"; do VISTO[$f]=1; REAL[$(realpath "$f")]=1; done
    ng_awk -f "$DIR/lib/nginx.awk" "${OK[@]}" >"$w.$n"
    while IFS=$US read -r r f c l p; do [[ $r == I && $c == top ]] && ng_expand "$p"; done <"$w.$n"
    TODO=("${FL[@]}")
  done
  # apagados: los de HEKATON, y los de sites-available sin enlace
  FL=(); ng_expand 'hekaton/*/*.apagado'; ng_expand 'conf.d/*.apagado'; [[ $inc == *sites-enabled* ]] && ng_expand 'sites-available/*'
  for f in "${FL[@]}"; do
    [[ -r $f && ! ${REAL[$(realpath "$f")]-} && ! -e $NG_DIR/sites-enabled/${f##*/} ]] && grep -q 'server_name' "$f" 2>/dev/null && OFF+=("$f")
  done
  ((${#OFF[@]})) && ng_awk -f "$DIR/lib/nginx.awk" "${OFF[@]}" | grep -vE "^[UDE]$US" >"$w.off"
  # el propio nginx.conf puede traer bloques server: cuentan antes que los incluidos
  cat "$w.conf" "$w".[0-9]* "$w.off" 2>/dev/null >"$w.todo"
  while IFS=$US read -r r f l; do
    [[ $r == M && $l =~ \"sum\":\"([0-9a-f]+)\" && ${BASH_REMATCH[1]} == "$(ng_sum "$f")" ]] && HE+=("$f")
  done < <(grep "^M$US" "$w.todo")
  mjq -Rnc --arg b "$NG_DIR/hekaton" --arg inc "$inc" --args 'include "nginx"; ($ARGS.positional | index("::")) as $i
    | [inputs] | indice($b; $ARGS.positional[:$i]; $ARGS.positional[$i + 1:]) | .inc = ($inc | split("\u001f") | map(select(. != "")))' "${OFF[@]}" :: "${HE[@]}" <"$w.todo" >"$w.json" && mv "$w.json" "$TMP/ng.json"; r=$?
  rm -f "$w".*
  ng_unread; return $r
}
ng_unread() { # cuántos archivos cargados no puede leer esta persona
  local f n=0; local -a FL=(); while IFS= read -r f; do ng_expand "$f"; done < <(ng_j -r '.inc[]')
  for f in "${FL[@]}"; do [[ -r $f ]] || ((++n)); done; echo "$n"
}
# dónde va el archivo que trae los sitios de HEKATON: el último que se carga, para no
# cambiar qué sitio atiende los dominios desconocidos
ng_hook() {
  local p; while IFS= read -r p; do case $p in *sites-enabled/\*|*sites-enabled/\*.conf) REPLY="$NG_DIR/sites-enabled/zz-hekaton.conf"; return 0 ;; esac; done < <(ng_j -r '.inc[]')
  while IFS= read -r p; do [[ $p == *'/*.conf' ]] && { p=${p%/*}; [[ $p == /* ]] || p="$NG_DIR/$p"; REPLY="$p/zz-hekaton.conf"; return 0; }; done < <(ng_j -r '.inc[]')
  return 1
}
ng_hook_txt() {
  printf '# '; printf 'HEKATON: loads the sites in %s/hekaton. Named zz so it loads last.\n' "$NG_DIR"
  # shellcheck disable=SC2016
  printf 'map $http_upgrade $hekaton_upgrade {\n    default upgrade;\n    %s      close;\n}\n' "''"
  printf 'include %s/hekaton/*/*.conf;\n' "$NG_DIR"
}

# ── con permisos ────────────────────────────────────────────────────────────
ng_sudo() { # deja sudo listo para usar sin preguntar
  ((EUID == 0)) && return 0
  command -v sudo >/dev/null || { toast err 'Administrator rights are needed: run HEKATON as root'; return 1; }
  sudo -n true 2>/dev/null && return 0
  PAUSE=0 outside 'ADMINISTRATOR RIGHTS' sudo -v && return 0
  toast err 'nginx cannot be changed without administrator rights'; return 1
}
ng_priv() { # mensaje función args...: la corre como root, con la ruedita. rc de la función
  local m=$1 f=$2; shift 2
  ng_sudo || return 100
  if ((EUID == 0)); then spin "$m" "$f" "$@"; return; fi
  { declare -p US NG_VAR; declare -f "$f"; printf '%s "$@"\n' "$f"; } >"$TMP/ng.root.sh"
  if sudo -n true 2>/dev/null; then spin "$m" sudo -n bash "$TMP/ng.root.sh" "$@"
  else PAUSE=0 outside "$m" sudo bash "$TMP/ng.root.sh" "$@" 2>"$TMP/err"; fi   # sudo que pide la clave siempre
}
# Aplica un plan y lo deshace entero si nginx no lo acepta. Corre como root, en otro bash:
# no puede usar nada de afuera. Filas del plan (separadas por US):
#   dir ruta | poner ruta origen modo huella | quitar ruta huella | enlace ruta destino
#   rmdir ruta | nota clave ruta texto | origen clave enlace destino real
# huella: sha256 que tenía al leerlo, - si no existía, vacío para no mirar.
# rc: 3 nginx no lo acepta · 4 no pudo recargar · 5 ya estaba roto · 6 cambió mientras tanto
ng_tx() { # plan programa archivo_pid persona
  local plan=$1 bin=$2 pid=$3 quien=$4 bak rota=0 rc=0 i n op a b c d t d0 h anda=0
  local -a P=() HAY=() NUEVA=()
  trap '' HUP INT TERM; umask 022
  bak=$(mktemp -d) || return 1
  guardar() { local i; for i in "${!P[@]}"; do [[ ${P[i]} == "$1" ]] && return; done
    i=${#P[@]}; P+=("$1"); HAY+=(0); [[ -e $1 || -L $1 ]] && { HAY[i]=1; cp -a "$1" "$bak/$i"; cp -pL "$1" "$bak/$i.txt" 2>/dev/null; }; return 0; }   # .txt: el contenido, aunque sea un enlace
  volver() { local i; for ((i = ${#P[@]} - 1; i >= 0; i--)); do rm -f "${P[i]}"; ((HAY[i])) && { mkdir -p "${P[i]%/*}"; cp -a "$bak/$i" "${P[i]}"; }; done
    for ((i = ${#NUEVA[@]} - 1; i >= 0; i--)); do rmdir "${NUEVA[i]}" 2>/dev/null; done; }
  igual() { [[ ! $2 ]] && return 0; [[ $2 == - ]] && { [[ ! -e $1 ]]; return; }; t=$(sha256sum <"$1" 2>/dev/null); [[ ${t%% *} == "$2" ]]; }
  "$bin" -t -q >/dev/null 2>"$bak/antes" || rota=1
  while IFS=$US read -r op a b c d; do
    case $op in
      dir) [[ -d $a ]] || { [[ -d ${a%/*} ]] || { mkdir -p "${a%/*}" && NUEVA+=("${a%/*}"); }; mkdir "$a" && NUEVA+=("$a") || rc=1; } ;;
      poner) igual "$a" "$d" || rc=6; ((rc)) || { guardar "$a"; t="${a%/*}/.hekaton.$$"; { cat "$b" >"$t" && chmod "${c:-644}" "$t" && { [[ ! -e $a ]] || chown --reference="$a" "$t"; } && mv -f "$t" "$a"; } || { rm -f "$t"; rc=1; }; } ;;
      quitar) igual "$a" "$b" || rc=6; ((rc)) || { guardar "$a"; rm -f "$a" || rc=1; } ;;
      enlace) guardar "$a"; ln -sfn "$b" "$a" || rc=1 ;;
      rmdir) rmdir "$a" || rc=1 ;;
    esac
    ((rc)) && break
  done <"$plan"
  if ((!rc)); then
    if ! "$bin" -t -q >/dev/null 2>"$bak/prueba"; then ((rota)) && rc=5 || rc=3; grep -E '\[(emerg|alert|crit|error)\]' "$bak/prueba" >&2 || cat "$bak/prueba" >&2
    elif [[ -s $pid && -d /proc/$(tr -dc 0-9 <"$pid") ]]; then
      anda=1
      if [[ -d /run/systemd/system ]] && systemctl is-active -q nginx; then systemctl reload nginx >&2 || rc=4; else "$bin" -s reload >&2 || rc=4; fi
    fi
  fi
  if ((rc)); then volver; ((rc == 4)) && "$bin" -s reload 2>/dev/null; rm -rf "$bak"; return $rc; fi
  # historial: lo que había la primera vez, y cómo quedó
  while IFS=$US read -r op a b c d; do case $op in
    nota) d0="$NG_VAR/$a"; mkdir -p "$d0"; n=$(tail -n 1 "$d0/registro" 2>/dev/null | cut -d"$US" -f1); n=${n:-0}
      # lo que había, si es la primera vez o si alguien lo cambió por fuera de HEKATON
      for ((t = n; t > 0; t--)); do [[ -e $d0/$t.conf ]] && break; done
      for i in "${!P[@]}"; do [[ ${P[i]} == "$b" && -f $bak/$i.txt ]] && ! cmp -s "$bak/$i.txt" "$d0/$t.conf" && { cp -p "$bak/$i.txt" "$d0/$((++n)).conf"; printf '%s\n' "$n$US$(stat -c %Y "$bak/$i.txt")$US$US$b$US" >>"$d0/registro"; }; done
      ((++n)); [[ -f $b ]] && cp -p "$b" "$d0/$n.conf"
      printf '%s\n' "$n$US$(date +%s)$US$quien$US$b$US$c" >>"$d0/registro" ;;
    origen) d0="$NG_VAR/$a"; mkdir -p "$d0"; printf '%s\n' "$b$US$c$US$d" >"$d0/origen" ;;
  esac; done <"$plan"
  rm -rf "$bak"; ((anda)) && echo anda || echo parado
}
ng_le() { # nombre carpeta programa dominios...: pide el certificado
  local n=$1 w=$2 r="$3 -s reload" d; local -a D=(); shift 3; umask 022
  [[ -d /run/systemd/system ]] && r='systemctl reload nginx'   # certbot exige que sea un solo comando
  command -v certbot >/dev/null || { echo 'certbot is missing: install it with  sudo apt install certbot' >&2; return 9; }
  for d; do D+=(-d "$d"); done; mkdir -p "$w"
  certbot certonly --webroot -w "$w" --cert-name "$n" --non-interactive --agree-tos --register-unsafely-without-email --keep-until-expiring --renew-with-new-domains \
    --deploy-hook "$r" "${D[@]}" </dev/null >&2
}
ng_le_hay() { # certificado dominios...: rc 0 sirve para todos · 1 no existe · 2 no los cubre o vence pronto
  local c=$1 d; shift; [[ -s $c ]] || return 1; command -v openssl >/dev/null || return 0
  openssl x509 -in "$c" -noout -checkend 86400 >/dev/null 2>&1 || return 2
  for d; do openssl x509 -in "$c" -noout -checkhost "$d" 2>/dev/null | grep -q 'does match' || return 2; done
}
ng_ctl() { # arrancar | recargar, programa
  if [[ -d /run/systemd/system ]] && systemctl cat nginx >/dev/null 2>&1; then [[ $1 == a ]] && systemctl start nginx || systemctl reload nginx
  elif [[ $1 == a ]]; then "$2"; else "$2" -t -q && "$2" -s reload; fi
}
ng_probar() { "$1" -t; }

# ── plan ────────────────────────────────────────────────────────────────────
plan() { local IFS=$US; printf '%s\n' "$*" >>"$TMP/ng.plan"; }
plan_new() { : >"$TMP/ng.plan"; PN=0; }
plan_poner() { # ruta archivo [huella]: guarda una copia, así el plan no depende de temporales que cambian
  local m=644; [[ -e $1 ]] && m=$(stat -Lc %a "$1"); cp "$2" "$TMP/ng.p$((++PN))"; plan poner "$1" "$TMP/ng.p$PN" "$m" "${3-}"
}
ng_base() { # carpeta del namespace y el archivo que los carga
  ng_hook || { toast err "$NG_CONF includes neither sites-enabled nor conf.d: add  include conf.d/*.conf;  inside http"; return 1; }
  local h=$REPLY; ng_hook_txt >"$TMP/ng.hook"; cmp -s <(tail -n +2 "$TMP/ng.hook") <(tail -n +2 "$h" 2>/dev/null) || plan_poner "$h" "$TMP/ng.hook"
  plan dir "$NG_DIR/hekaton/$1"
}
ng_key() { # archivo: REPLY = carpeta de su historial
  local f=${1%.apagado}; case $f in "$NG_DIR/hekaton/"*) REPLY=${f##*/}; REPLY=${REPLY%.conf}; [[ $REPLY == _destinos ]] && { f=${f%/*}; REPLY="_destinos-${f##*/}"; } ;; *) f=${f#"$NG_DIR"/}; f=${f#sites-enabled/}; f=${f#sites-available/}; REPLY="fuera-${f//\//-}" ;; esac; return 0
}
ng_run() { # mensaje: ejecuta el plan. rc de ng_tx, con el aviso ya puesto
  local rc e; e=$(ng_j -r '.h.pid // ""'); ng_priv "$1" ng_tx "$TMP/ng.plan" "$NG_BIN" "${e:-$NG_PID}" "${SUDO_USER:-$(id -un)}"; rc=$?
  ((rc == 100)) && return 100
  NG_PARADO=0; [[ $(tail -1 "$TMP/out") == parado ]] && NG_PARADO=1
  ((rc)) && { NG_ERR=$(sanitize <"$TMP/err" | grep -v '^ *$' | sed -E 's/^nginx: //; s/^[0-9/]+ [0-9:]+ //; s/\[emerg\] ([0-9]+#[0-9]+: )?//' | head -6); [[ $NG_ERR ]] || NG_ERR='failed without details'
    case $rc in 5) e='The configuration already had an error before this change.' ;; 6) e='The file changed while you were editing it.'; NG_ERR='Go back to the list, press r to read it again and redo the change.' ;; 3) e='nginx rejects the change.' ;; *) e='It could not be applied.' ;; esac; NG_QUE=$e; }
  return $rc
}

# ── contenido ───────────────────────────────────────────────────────────────
ng_tapar() { # claves escritas en el archivo, y la ficha interna
  sed -E '/^[-+ ]?# hekaton \{/d; s/^([-+ ]?[ \t]*(proxy_set_header|fastcgi_param|set|add_header)[ \t]+[^ \t]*(auth|token|secret|passw|key|clave)[^ \t]*[ \t]+)[^$;]+;/\1••••••;/I; s#(://[^/@ :]+:)[^/@ ]+@#\1••••••@#g'
}
ng_env() { # namespace sitio hay_certificado esquemas: lo que el texto necesita saber de este servidor
  local h2=''
  if ng_ver_min 1.25.1; then h2=on; elif ng_j -e '[.carga[].es[] | select(.p == "443")] | length == 0 or any(.[]; .h2)' >/dev/null; then h2=listen; fi
  # con [::] solo si ya se usa: ser el primero ahí cambiaría lo que ven los otros dominios por IPv6
  ng_j -c --arg ns "$1" --arg s "$2" --argjson c "$3" --argjson q "$4" --arg h "$h2" --arg a "$NG_ACME" --argjson v6 "$([[ -e /proc/net/if_inet6 ]] && echo true || echo false)" \
    'def v6($p): [.carga[].es[] | select(.p == $p)] as $l | $v6 and ($l == [] or any($l[]; .dir | startswith("[::]"))); {ns: $ns, sitio: $s, cert: $c, esq: $q, h2: $h, acme: $a, v6_80: v6("80"), v6_443: v6("443")}'
}
ng_firmar() { # ficha archivo título: agrega el encabezado con la ficha y su huella
  { printf '# %s\n# ' "$3"; printf 'Made with HEKATON. You can edit it by hand: if it changes, HEKATON treats it as text and will not overwrite it.\n\n'; cat "$2"; } >"$2.n"
  { head -n 2 "$2.n"; printf '# hekaton %s\n' "$(jq -c --arg s "$(ng_sum "$2.n")" '.sum = $s' "$1")"; tail -n +3 "$2.n"; } >"$2"; rm -f "$2.n"
}
ng_texto() { # ficha namespace sitio hay_certificado destino_json salida
  local e; e=$(ng_env "$2" "$3" "$4" "$(jq -c 'map({key: .n, value: .e}) | from_entries' "$5")") || return 1
  mjq -r --argjson e "$e" 'include "nginx"; texto($e)' "$1" >"$6" && ng_firmar "$1" "$6" "$(jq -r '.doms[0]' "$1") · namespace $2"
}
ng_dest() { # namespace: sus destinos en json [{n, d, e, c}]
  local f="$NG_DIR/hekaton/$1/_destinos.conf"
  ng_j -c --arg f "$f" --arg p "$1_" '(.fichas[$f].destinos // []) as $q | [.ups[] | select(.f == $f and (.n | startswith($p))) | .n[($p | length):] as $n | {n: $n, d: .d, e: ([$q[] | select(.n == $n) | .e][0] // "http"), c: ([$q[] | select(.n == $n) | .c][0] // "")}] | unique_by(.n)'
}
ng_dest_mano() { local f="$NG_DIR/hekaton/$1/_destinos.conf"; [[ -e $f ]] && ! { grep -q '^# hekaton {' "$f" && [[ $(grep -oE '"sum":"[0-9a-f]+' "$f") == '"sum":"'"$(ng_sum "$f")" ]]; }; }
ng_dest_plan() { # namespace json: agrega al plan el archivo de destinos
  local f="$NG_DIR/hekaton/$1/_destinos.conf"
  mjq -r --arg ns "$1" 'include "nginx"; destinos_texto($ns)' "$2" >"$TMP/ng.dt"; jq -c '{v: 1, destinos: .}' "$2" >"$TMP/ng.df"
  ng_firmar "$TMP/ng.df" "$TMP/ng.dt" "Targets of namespace $1"; cmp -s "$TMP/ng.dt" "$f" && return; plan_poner "$f" "$TMP/ng.dt"
}

# ── estado ──────────────────────────────────────────────────────────────────
# corre de fondo. Filas: T dirección 1|0 · C dominio días ok|no
ng_poll() { # con_certificados
  local t="$TMP/ng.st.$BASHPID"
  # shellcheck disable=SC2016
  { ng_j -r '[.sitios[] | select(.off | not) | .rutas[].d // empty | select(. != "")] + [.ups[].d] | unique[]' | xargs -r -P 16 -n 1 bash -c 'd=$1; case $d in unix:*) [[ -S ${d#unix:} ]] ;; *) h=${d%:*}; h=${h#[}; h=${h%]}; timeout 2 bash -c ": </dev/tcp/$h/${d##*:}" ;; esac 2>/dev/null && echo "T $d 1" || echo "T $d 0"' _
    if (($1)) && command -v openssl >/dev/null; then
      # shellcheck disable=SC2016
      ng_j -r '.sitios[] | select((.off | not) and .ssl) | .dir443 as $a | .doms[] | select(test("^[~.]") | not) | "\(sub("^\\*"; "prueba"))\u001f\($a | sub("^(\\*|\\[::\\]):"; "127.0.0.1:"))"' | tr '\037' ' ' | xargs -r -P 8 -L 1 bash -c 'x=$(timeout 5 openssl s_client -connect "$2" -servername "$1" </dev/null 2>/dev/null | openssl x509 -noout -enddate -checkhost "$1" 2>/dev/null); e=$(sed -n "s/notAfter=//p" <<<"$x"); [[ $e ]] || exit 0
        grep -q "does match" <<<"$x" && m=ok || m=no; echo "C $1 $(( ($(date -d "$e" +%s) - $(date +%s)) / 86400 )) $m"' _
    elif [[ -f $TMP/ng.st ]]; then grep '^C ' "$TMP/ng.st"; fi; } >"$t"; mv "$t" "$TMP/ng.st"
}
ng_pide() { # dominio https: código que contesta nginx acá mismo
  local p=80 e=http; (($2)) && p=443 e=https
  curl -sk -o /dev/null -w '%{http_code}' --noproxy '*' --max-time 8 --resolve "$1:$p:127.0.0.1" "$e://$1/" 2>/dev/null
}
