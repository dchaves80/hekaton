# nginx: índice de sitios, texto de un sitio a partir de su ficha, y ficha a partir de un
# archivo escrito a mano. Solo códigos: los textos que ve la persona los pone la interfaz.
def us: "\u001f";
def vacio: . == null or . == "";
def linea: map(if . == null then "" else tostring end) | join(us);

# ── índice ──────────────────────────────────────────────────────────────────
def escucha: split(" ") as $w | $w[0] as $a
  | (if $a | startswith("unix:") then {dir: $a, p: ""}
     elif $a | test("^[0-9]+$") then {dir: "*:\($a)", p: $a}
     elif $a | test("\\]$") then {dir: "\($a):80", p: "80"}
     elif $a | test(":[0-9]+$") then {dir: ($a | sub("^0\\.0\\.0\\.0:"; "*:")), p: ($a | split(":") | last)}
     else {dir: "\($a):80", p: "80"} end)
  + {ssl: ($w | index("ssl") != null), h2: ($w | index("http2") != null), def: ($w | any(. == "default_server" or . == "default"))};
def a_https: test("^30[1278] https://[^ ]*\\$request_uri$");
def es_www: startswith("www.");
# quién atiende lo que no es de nadie en cada dirección: el default_server, o el primero que carga
def por_defecto: reduce .[] as $s ({}; reduce $s.es[] as $l (.; if (.[$l.dir] | not) or ($l.def and (.[$l.dir].def | not)) then .[$l.dir] = {def: $l.def, n: ($s.doms[0] // "_"), f: $s.f} else . end)) | map_values(.n);
# entrada: filas de nginx.awk en orden de carga. $base: carpeta de los namespaces, $apag: archivos apagados, $hechos: los que siguen tal cual los escribió HEKATON
def indice($base; $apag; $hechos):
  (map(split(us))) as $f
  | (reduce ($f[] | select(.[0] == "U")) as $r ({}; .[$r[2]] = (.[$r[2]] // $r[3]))) as $ups
  | (reduce ($f[] | select(.[0] == "L")) as $r ({}; .["\($r[1])\(us)\($r[2])"] += [{r: $r[3], t: $r[4], v: $r[5]}])) as $loc
  | [$f[] | select(.[0] == "S") | . as $r | ($apag | index($r[1]) != null) as $off
      | {f: $r[1], n: ($r[2] | tonumber), l1: ($r[3] | tonumber), l2: ($r[4] | tonumber), ok: ($r[5] == "1"), doms: ($r[6] | split(" ") | map(select(. != "" and . != "_")) | unique_by(.)), dord: ($r[6] | split(" ") | map(select(. != "" and . != "_"))),
         es: (if $r[7] == "" then ["80"] else $r[7] | split(";") end | map(escucha)), crt: $r[8], key: $r[9], ret: $r[10], root: $r[11], al: $r[12], el: $r[13], off: $off, loc: ($loc["\($r[1])\(us)\($r[2])"] // [])}
      | .ssl = (any(.es[]; .ssl) or .crt != "")
      # un bloque que solo manda a https, o al nombre principal
      | .va = ((.loc | map(select(.r | test("acme-challenge") | not))) as $l | (.ret | test("^30[1278] ")) and ($l | length == 0 or all(.t != "proxy" and .t != "app" and .t != "dir")) or ($l | length == 1 and .[0].t == "return" and (.[0].v | a_https)))] as $s
  | def destino: # URL de proxy_pass: dirección a la que se conecta
      (capture("^(?<e>https?)://(?<h>unix:[^:]+|\\[[^\\]]+\\](:[0-9]+)?|[^/]+)") // null) as $m
      | if $m == null or ($m.h | test("\\$")) then "" else ($ups[$m.h] // $m.h) | if test("^unix:") or test(":[0-9]+$") then . else "\(.):\(if $m.e == "https" then 443 else 80 end)" end end;
    def sitios: # los bloques del mismo archivo que comparten algún nombre son un solo sitio
      group_by(.f)[] | (reduce .[] as $b ([]; . as $g | [range(0; length) | select($g[.] | any(.doms[]; . as $d | $b.doms | index($d) != null))] as $i
          | if $i == [] then . + [{doms: $b.doms, b: [$b]}]
            else [range(0; length) | select(. as $x | $i | index($x) == null) | $g[.]] + [{doms: ([$i[] | $g[.].doms[]] + $b.doms | unique), b: ([$i[] | $g[.].b[]] + [$b])}] end)
        # el www que solo redirige va con su dominio, aunque esté en bloques aparte
        | . as $g | [range(0; length) | . as $i | select($g[$i].doms != [] and all($g[$i].b[]; .va) and all($g[$i].doms[]; es_www) and any($g[]; . as $o | $g[$i].doms | all(.[4:] as $d | $o.doms | index($d) != null)))] as $w
        | ($w | map($g[.])) as $w2 | [range(0; length) | select(. as $x | $w | index($x) == null) | $g[.]]
        | map(. as $o | reduce ($w2[] | select(all(.doms[]; .[4:] as $d | $o.doms | index($d) != null))) as $x ($o; .doms += $x.doms | .b += $x.b))
        | map(.b |= sort_by(.n)) | sort_by(.b[0].n)) as $g | $g[]
      | .b as $b | ($b | map(select(.va | not))) as $m | (($m + $b) | [.[].dord[]] | reduce .[] as $d ([]; if index($d) then . else . + [$d] end)) as $doms
      | ($doms[0] // "") as $d0 | (if ($d0 | es_www) and ($doms | index($d0[4:]) != null) then [$d0[4:]] + ($doms | map(select(. != $d0[4:]))) else $doms end) as $doms
      | ($b[0].f) as $f | ($f | startswith($base + "/")) as $mio
      | {id: "\($f)#\($b[0].n)", f: $f, ns: (if $mio then $f[($base | length) + 1:] | split("/")[0] else "" end), doms: $doms, unico: ($g | length == 1), off: $b[0].off, hecho: ($mio and ($hechos | index($f) != null)),
         bl: ($b | map({n, l1, l2, ok})), ssl: any($b[]; .ssl), crt: ([$b[] | .crt | select(. != "")][0] // ""), key: ([$b[] | .key | select(. != "")][0] // ""), al: ([($m + $b)[] | .al | select(. != "")][0] // ""), el: ([($m + $b)[] | .el | select(. != "")][0] // ""),
         dir443: ([$b[] | .es[] | select(.ssl) | .dir][0] // "*:443"), p80: any($b[].es[]; .p == "80"),
         rutas: ([(if $m == [] then $b else $m end | sort_by(if .ssl then 0 else 1 end))[] | . as $x | (.loc | map(select(.r | test("acme-challenge") | not))) as $l
             | if $l != [] then $l[] | if .t == "files" then .t = "dir" | .v = (if .v == "" then $x.root else .v end) else . end
               elif .ret != "" then {r: "/", t: "return", v: .ret} elif .root != "" then {r: "/", t: "dir", v: .root} else empty end
             | if .t == "proxy" then .d = (.v | destino) else . end] | unique_by([.r, .t, .v]) | sort_by(.r | length))};
  {sitios: ([$s | sitios] | sort_by([(if .off then 1 else 0 end), (.doms[0] // "~")])),
   ups: ([$f[] | select(.[0] == "U") | {f: .[1], n: .[2], d: .[3]}]), defs: [$f[] | select(.[0] == "D" and .[2] != "formato") | {f: .[1], t: .[2], n: .[3]}],
   fichas: (reduce ($f[] | select(.[0] == "M")) as $r ({}; .[$r[1]] = ($r[2:] | join(us) | try fromjson catch null))),
   carga: [$s[] | select(.off | not) | {f, n, doms: .dord, es}], rotos: [$f[] | select(.[0] == "E") | {f: .[1], l: .[2]}],
   h: (reduce ($f[] | select(.[0] == "H")) as $r ({}; .[$r[2]] = (.[$r[2]] // $r[3])))};
# los sitios por defecto que cambian si el archivo $f (o sus bloques $b) pasa a $hacia, que carga último
def cambia_defecto($f; $b; $hacia; $base): .carga as $c
  | ($c | map(select(.f == $f and ($b == [] or (.n as $n | $b | index($n) != null))))) as $x
  | ($c | map(select(. as $s | $x | index($s) == null))) as $o
  | ($o | map(select(.f | startswith($base + "/") | not))) as $fuera
  | ($c | por_defecto) as $a | (($fuera + (($o - $fuera) + ($x | map(.f = $hacia)) | sort_by([.f, .n]))) | por_defecto) as $z
  | $a | to_entries[] | select($z[.key] != null and $z[.key] != .value) | [.key, .value, $z[.key]] | linea;

# ── texto de un sitio ───────────────────────────────────────────────────────
def trae($d): test("(^|\n)[ \t]*" + $d + "[ \t]"; "i");        # las líneas extra ya traen esa directiva
def renglones($n): split("\n") | map(select(test("[^ \t]"))) | map((" " * $n) + sub("^[ \t]+"; "") | sub("[ \t\r]+$"; ""));
def cabeceras: [["Host", "$host"], ["X-Real-IP", "$remote_addr"], ["X-Forwarded-For", "$proxy_add_x_forwarded_for"], ["X-Forwarded-Proto", "$scheme"]];
def proxy($url; $ws): (.extra // "") as $x | (["proxy_pass \($url);", (if $x | trae("proxy_http_version") then empty else "proxy_http_version 1.1;" end),
    (cabeceras[] | select(.[0] as $h | $x | trae("proxy_set_header[ \t]+" + $h) | not) | "proxy_set_header \(.[0]) \(.[1]);"),
    (if $ws then "proxy_set_header Upgrade $http_upgrade;", "proxy_set_header Connection $hekaton_upgrade;" else empty end),
    (if $url | startswith("https://") then "proxy_ssl_server_name on;" else empty end)]);
def barra: sub("/*$"; "/");
# $e: {ns, esq: {destino: http|https}, v6_80, v6_443, h2: "" | "listen" | "on", cert: bool, acme, sitio}
def texto($e): . as $m | (.doms[0]) as $d | ((.extra // "") | test("(^|\n)[ \t]*(include[ \t]+[^;\n]*options-ssl|ssl_protocols[ \t])")) as $tls
  | (.https != "no" and $e.cert) as $s | ($s and .redir) as $r | (.canon and (.doms | length > 1)) as $canon
  | def c80: "    listen 80;", (if $e.v6_80 then "    listen [::]:80;" else empty end);
    def c443: "    listen 443 ssl\(if $e.h2 == "listen" then " http2" else "" end);", (if $e.v6_443 then "    listen [::]:443 ssl\(if $e.h2 == "listen" then " http2" else "" end);" else empty end), (if $e.h2 == "on" then "    http2 on;" else empty end);
    def cert: "", "    ssl_certificate \($m.crt);", "    ssl_certificate_key \($m.key);", (if $tls then empty else "    ssl_protocols TLSv1.2 TLSv1.3;" end);
    def acme: if $m.https == "le" then "", "    location ^~ /.well-known/acme-challenge/ {", "        root \($e.acme);", "    }" else empty end;
    def reg: if $m.log then "", "    access_log /var/log/nginx/\($e.sitio).access.log;", "    error_log /var/log/nginx/\($e.sitio).error.log;" else empty end;
    def ruta: . as $x | "", "    location \(.r) {",
      ((if .t == "dest" then proxy("\($e.esq[.v] // "http")://\($e.ns)_\(.v)\(if .x then "/" else "" end)"; .ws)[]
        elif .t == "url" then proxy(.v; .ws)[]
        elif .t == "dir" then (if .r == "/" then "root \(.v);", "index index.html index.htm;", "try_files $uri $uri/ \(if .spa then "/index.html" else "=404" end);" else (if .r | startswith("=") then "alias \(.v);" else "alias \(.v | barra);" end) end)
        elif .t == "redir" then "return \(.cod // 301) \(.v)\(if .sigue then "$request_uri" else "" end);"
        else empty end) | "        " + .), ((.extra // "") | renglones(8)[]), "    }";
    (if $r then "server {", c80, "    server_name \(.doms | join(" "));", acme, "", "    location / {", "        return 301 https://\(if $canon then $d else "$host" end)$request_uri;", "    }", "}", "" else empty end),
    (if $canon then "server {", (if $r | not then c80 else empty end), (if $s then c443 else empty end), "    server_name \(.doms[1:] | join(" "));", (if $s then cert else empty end), (if $r then empty else acme end), "", "    location / {", "        return 301 \(if $s then "https" else "$scheme" end)://\($d)$request_uri;", "    }", "}", "" else empty end),
    "server {", (if $r | not then c80 else empty end), (if $s then c443 else empty end), "    server_name \(if $canon then $d else .doms | join(" ") end);", (if $s then cert else empty end), reg,
    (if .max != "" or .esp != "" then "", (if .max != "" then "    client_max_body_size \(.max);" else empty end), (if .esp != "" then "    proxy_read_timeout \(.esp);", "    proxy_send_timeout \(.esp);" else empty end) else empty end),
    (if (.extra // "") | test("[^ \t\n]") then "", ((.extra) | renglones(4)[]) else empty end),
    (if $r then empty else acme end), (.rutas[] | ruta), "}";
def destinos_texto($ns): .[] | "upstream \($ns)_\(.n) {", "    server \(.d);", "}", "";

# ── filas del formulario ────────────────────────────────────────────────────
def filas: . as $m | (.doms | to_entries[] | ["dom:\(.key)", "dom", (if .key == 0 then "1" else "" end), .value]),
  (.rutas | to_entries[] | ["loc:\(.key)", "loc", .value.r, (.value | [.t, .v // "", (if .x then "x" else "" end), (if .ws then "" else "s" end), (if .spa then "p" else "" end), (if .sigue then "q" else "" end), ((.extra // "") | split("\n") | map(select(test("[^ \t]"))) | length)] | map(tostring) | join("\u001e"))]),
  ["https", "https", "", .https], (if .https == "no" then empty else ["redir", "redir", "", .redir] end), (if .doms | length > 1 then ["canon", "canon", "", .canon] else empty end),
  ["max", "max", "", .max], ["esp", "esp", "", .esp], ["log", "log", "", .log], ["ext", "ext", "", ((.extra // "") | split("\n") | map(select(test("[^ \t]"))) | length)];

# ── de un archivo a mano a una ficha ────────────────────────────────────────
# entrada: filas X del volcado. $ng: índice, $nom: {dirección: nombre} para los destinos. Sale {ficha, destinos} o {no: motivo, q: detalle}
def convertir($ng; $nom):
  map(gsub("\u001e"; "\n") | split(us) | {l: .[1], id: .[3], p: .[4], b: (.[5] != "0"), c: .[6], k: .[7], a: .[8:]}) as $x
  | def hijos($i): [$x[] | select(.p == $i)];
    def no($m; $q): {no: $m, q: $q};
    def crudas: map((.c | sub("[ \t]+$"; "")) + ";") | join("\n");
    def redirige: . as $h | ([$h[] | select(.k == "return" or (.b and (.k == "if" or .k == "location") and (.c | test("acme-challenge") | not)))]) as $r
      | $r != [] and all($r[]; if .k == "return" then (.a[0] == "404" or (.a[0] | test("^30[1278]$"))) elif .b then (hijos(.id) | length == 1 and .[0].k == "return" and (.[0].a[0] | test("^30[1278]$")) and (.[0].a[1] | test("^https?://.*\\$request_uri$"))) else false end) and any($r[]; .b or (.a[0] | test("^30")));
    def hdr($h): [.[] | select(.k == "proxy_set_header" and (.a[0] | ascii_downcase) == ($h | ascii_downcase)) | .a[1]][0];
    hijos("0") as $top | [$top[] | select(.k != "server")] as $otros | [$top[] | select(.k == "server") | hijos(.id)] as $sv
  | if $otros != [] then no("otros"; $otros[0].k)
    else ([$sv[] | select(redirige)]) as $red | ([$sv[] | select(redirige | not)]) as $pri
    | if $pri | length != 1 then no("varios"; $pri | length)
      else $pri[0] as $s
      | ([$sv[][] | select(.k == "listen") | .a | join(" ") | escucha | select((.p != "80" and .p != "443") or (.dir | test("^(\\*|\\[::\\]):") | not) or .def)]) as $raro
      | ([$s[] | select(.k == "server_name") | .a[]] | map(select(. != "_"))) as $dp | ([$sv[][] | select(.k == "server_name") | .a[]] | map(select(. != "_")) | reduce .[] as $d ($dp; if index($d) then . else . + [$d] end)) as $doms
      | (any($s[]; .k == "listen" and (.a | index("ssl") != null)) or any($s[]; .k == "ssl_certificate")) as $ssl
      | if $raro != [] then no("puerto"; $raro[0].dir)
        elif $doms == [] then no("nombre"; "")
        elif any($doms[]; startswith("~") or startswith(".")) then no("nombre"; $doms | join(" "))
        elif any($s[]; .b and .k != "location") then no("bloque"; [$s[] | select(.b and .k != "location") | .k][0])
        elif any($s[] | select(.b) | hijos(.id)[]; .b) then no("bloque"; [$s[] | select(.b) | hijos(.id)[] | select(.b) | .k][0])
        else
          ([$s[] | select(.b and (.c | test("acme-challenge") | not))]) as $locs | ([$s[] | select(.b | not)]) as $d
          | ([$d[] | select(.k | IN("proxy_set_header", "proxy_http_version"))]) as $her
          | ([$d[] | select(.k == "root") | .a[0]][0] // "") as $root | ([$d[] | select(.k == "try_files") | .a] | .[0] // []) as $tf | ([$d[] | select(.k == "ssl_certificate") | .a[0]][0] // "") as $crt
          | def conv: .a as $r | hijos(.id) as $h0 | (if any($h0[]; .k == "proxy_set_header") then $h0 else $h0 + ($her | map(select(.k == "proxy_set_header"))) end) as $h1 | (if any($h1[]; .k == "proxy_http_version") then $h1 else $h1 + ($her | map(select(.k == "proxy_http_version"))) end) as $h
              | ([$h[] | select(.k == "proxy_pass") | .a[0]][0] // "") as $pp | ($r | join(" ")) as $ruta
              | ([$h[] | select(.k == "try_files") | .a][0] // $tf) as $t | ([$h[] | select(.k == "root") | .a[0]][0] // $root) as $rt
              | if $pp != "" then
                  (($h | hdr("Upgrade")) == "$http_upgrade") as $ws
                  | ([$h[] | select(.k != "proxy_pass" and (.k == "proxy_http_version" and .a[0] == "1.1" | not)
                      and (.k == "proxy_set_header" and ((.a[0] | ascii_downcase) as $n | .a[1] as $v | ($ws and ($n == "upgrade" or ($n == "connection" and ($v | ascii_downcase | . == "upgrade" or startswith("$connection_upgrade") or test("upgrade"))))) or any(cabeceras[]; (.[0] | ascii_downcase) == $n and .[1] == $v)) | not))] | crudas) as $ex
                  | ($pp | capture("^(?<e>https?)://(?<h>[^/]+)(?<u>/.*)?$") // null) as $u
                  | (if $u == null or ($pp | test("\\$")) then null else (($ng.ups | map(select(.n == $u.h) | .d)[0]) // $u.h | if test(":[0-9]+$") then . else "\(.):\(if $u.e == "https" then 443 else 80 end)" end) end) as $dir
                  | (($ruta | startswith("/")) and (($u.u // "") == "/") and ($ruta | endswith("/"))) as $quita
                  | if $dir != null and (($u.u // "") == "" or $u.u == $ruta or $quita) then {r: $ruta, t: "dest", d: $dir, e: $u.e, x: ($quita and $ruta != "/"), ws: $ws, extra: $ex}
                    else {r: $ruta, t: "url", v: $pp, ws: $ws, extra: $ex} end
                elif $ruta == "/" and $rt != "" and (any($h[]; .k == "return") | not) and ($t == [] or ($t | last | IN("=404", "/index.html"))) and ($t | length < 4) then
                  {r: $ruta, t: "dir", v: $rt, spa: ($t != [] and ($t | last) == "/index.html"), extra: ([$h[] | select(.k | IN("root", "try_files", "index") | not)] | crudas)}
                else {r: $ruta, t: "raw", extra: ($h0 | crudas)} end;
          ([$locs[] | conv]) as $r0
          | (if any($r0[]; .r == "/") or $root == "" then $r0 else $r0 + [{r: "/", t: "dir", v: $root, spa: (($tf | last) == "/index.html"), extra: ""}] end) as $r1
          | ([$r1[] | select(.t == "dest") | {d, e}] | unique | map(. + {n: ($nom[.d] // ("p" + (.d | split(":") | last | gsub("[^a-z0-9]"; ""))))}) | reduce .[] as $i ([]; if any(.[]; .n == $i.n) then . + [$i | .n = "\(.n)-\(.e)-\(.d | split(":")[0] | gsub("[^a-z0-9]"; "-"))"] else . + [$i] end)) as $dest
          | any($red[] | map(select(.k == "listen") | .a | join(" ") | escucha)[]; .p == "80") as $r80
          | ([$red[][] | select(.k == "return" and (.a[1] // "" | test("^https?://" + ($dp[0] // "_" | gsub("\\."; "\\.")) + "\\$request_uri$"))) ] | length > 0 and ($doms | length > ($dp | length))) as $canon
          | ([$d[] | select(.k | IN("listen", "server_name", "ssl_certificate", "ssl_certificate_key", "client_max_body_size", "proxy_set_header", "proxy_http_version", "root", "try_files", "http2") | not)
               | select((.k == "index" and $root != "") | not)] | crudas) as $extra
          | {ficha: {v: 1, doms: (if $canon then [$dp[0]] + ($doms - [$dp[0]]) else $doms end), https: (if $ssl | not then "no" elif $crt | startswith("/etc/letsencrypt/live/") then "le" else "file" end), crt: $crt, key: ([$d[] | select(.k == "ssl_certificate_key") | .a[0]][0] // ""),
                 redir: $r80, canon: $canon, max: ([$d[] | select(.k == "client_max_body_size") | .a[0]][0] // "" | ascii_downcase), esp: "", log: false, extra: $extra,
                 rutas: [$r1[] | if .t == "dest" then . as $z | .v = ([$dest[] | select(.d == $z.d and .e == $z.e) | .n][0]) | del(.d, .e) else . end]}, destinos: $dest}
        end end end;

# ── las partes de un archivo, para cambiarlas de a una ──────────────────────
# entrada: filas X y P del volcado con pos=1. q: nombre tal como está escrito, v: el resto, sin tocar
def arbol: map(split(us)) as $f | (reduce ($f[] | select(.[0] == "P")) as $r ({}; .[$r[1]] = ($r[2:] | map(if . == "" then 0 else tonumber end)))) as $p
  | [$f[] | select(.[0] == "X") | map(gsub("\u001e"; "\n")) | . as $r | ($r[6] | capture("^(?<q>\"([^\"\\\\]|\\\\.)*\"|'([^'\\\\]|\\\\.)*'|[^ ]+) *(?<v>(.|\n)*)$") // {q: $r[7], v: ""}) as $c | ($p[$r[3]] // [0, 0, 0, 0, 0, 0]) as $z
      | {id: $r[3], p: $r[4], b: ($r[5] != "0"), lua: ($r[5] == "2"), k: $r[7], q: $c.q, v: ($c.v | sub("[ \t]+$"; "")), a: $r[8:], l1: $z[0], c1: $z[1], l2: $z[2], c2: $z[3], lb: $z[4], cb: $z[5]}]
  | (reduce (to_entries[] | select(.value.b and .value.k == "server")) as $e ({n: 0, x: .}; .n += 1 | .x[$e.key].n = .n)) | .x;
def par: IN("proxy_set_header", "add_header", "set", "fastcgi_param", "uwsgi_param", "proxy_cookie_path", "error_page");
def en_dos: # {n, v}: nombre y valor, para las que llevan los dos. v queda tal como está escrito
  if .k == "error_page" then {n: (.a[:-1] | join(" ")), v: (.a[-1:][0] // "")}
  else (.v | capture("^(?<n>\"[^\"]*\"|'[^']*'|[^ ]+) *(?<v>(.|\n)*)$") // {n: "", v: ""}) end;
def tapa($n): if ($n | test("auth|token|secret|passw|key|clave"; "i")) and (test("\\$") | not) and . != "" then "••••••" else gsub("(?<a>://[^/@ :]+:)[^/@ ]+@"; "\(.a)••••••@") end;
# filas de la pantalla. $bn: qué bloques server son del sitio, $foco: bloque abierto o "", $o: el árbol sin cambios
# salida: id, tipo, directiva, nombre, valor, partes, cambiada
def partes($bn; $foco; $o): . as $x
  | def firma($t): reduce $t[] as $e ({r: {"0": ""}, f: {}}; (.r[$e.p] + "/" + $e.q + " " + $e.v) as $s | .r[$e.id] = $s | .f[$s] = 1);
  firma($o).f as $viejo | firma($x).r as $mia | (reduce $x[] as $e ({}; .[$e.p] += [$e])) as $h
  | def nueva: $viejo[$mia[.id]] == null;
    def cambio: nueva or any(($h[.id] // [])[]; cambio);
    def peso: if .k == "server_name" then 0 elif .k == "listen" then 1 elif .k | test("^ssl_|^http2$") then 2 elif .k | IN("proxy_pass", "fastcgi_pass", "return", "root", "alias", "index", "try_files") then 3 elif .k == "location" then 5 elif .b then 6 else 4 end;
    def resumen: ($h[.id] // []) as $c | ([$c[] | select(.k | IN("proxy_pass", "fastcgi_pass", "uwsgi_pass", "grpc_pass"))][0]) as $pp | ([$c[] | select(.k == "return")][0]) as $re | ([$c[] | select(.k | IN("alias", "root"))][0]) as $di
      | if .lua then "lua" elif $pp then "▸ " + ($pp.v | tapa("")) elif $re then "↪ " + $re.v elif $di then "▤ " + $di.v elif .k == "upstream" then "▸ " + ([$c[] | select(.k == "server") | .a[0]] | join("  ")) else "" end;
    def fila: . as $e | (if .p == "0" then "" else ([$x[] | select(.id == $e.p) | .k][0]) end) as $pk
      | if .k == "server_name" then (.a | to_entries[] | ["\($e.id).\(.key)", "dom", "server_name", (if .key == 0 then "1" else "" end), .value, "", (if ($e | nueva) and (.value as $d | [$o[] | select(.k == "server_name" and .p == $e.p) | .a[]] | index($d) == null) then 1 else "" end)])
        elif .b then [.id, "blk", .k, .v, resumen, ($h[.id] // [] | length), (if cambio then 1 else "" end)]
        elif $pk | IN("map", "geo", "types", "split_clients") then [.id, "map", .k, .q, .v, "", (if nueva then 1 else "" end)]
        elif .k | par then en_dos as $d | [.id, "dir", .k, $d.n, ($d.v | tapa($d.n)), "", (if nueva then 1 else "" end)]
        else [.id, "dir", .k, "", (.v | tapa("")), "", (if nueva then 1 else "" end)] end;
    def hijos: [$h[.id] // [] | to_entries[] | .value + {o: .key}] | sort_by([peso, .o])[] | fila;
  (if $foco != "" then $x[] | select(.id == $foco) | [.id, "cab", .k, "", .v, "", (if nueva then 1 else "" end)], hijos
   else [$x[] | select(.n != null and (.n as $n | $bn | index($n) != null))] as $s
     | def seguro: any($h[.id][]?; .k == "ssl_certificate" or (.k == "listen" and (.a | index("ssl") != null)));   # el bloque con https, primero
       ($s | sort_by([(seguro | not), .n])[] | [.id, "srv", "server", "", ([$h[.id][]? | select(.k == "listen") | .v] | join("  ")), (if seguro then 1 else "" end), ""], hijos),
       (if $s[0].p == "0" then [$x[] | select(.p == "0" and .k != "server")] | if . == [] then empty else ["-", "arc", "", "", "", "", ""], (.[] | fila) end else empty end) end)
  | map(tostring | gsub("[\n\t]"; " ")) | linea;
