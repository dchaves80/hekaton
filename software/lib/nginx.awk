# Lee archivos de configuración de nginx y escribe una fila por cosa encontrada, con los
# campos separados por US (\037). Compatible con mawk y gawk.
#   S archivo n l1 l2 limpio nombres escuchas crt key return root access error   bloque server
#   L archivo n ruta tipo valor                                                  location
#   U archivo nombre dirección      upstream          D archivo tipo nombre      map, zonas, formatos
#   I archivo contexto línea patrón include           H archivo tipo ruta        logs generales
#   M archivo json                  ficha de HEKATON  E archivo línea            llaves sin cerrar
# Con -v volcado=1 escribe en cambio cada directiva: X línea profundidad id padre abre texto args...
# (abre: 1 un bloque, 2 un bloque de lua, que no se mira por dentro). Con -v pos=1 suma dónde está:
#   P id línea1 columna1 línea2 columna2 línea_llave columna_llave      columnas en bytes
BEGIN { S = "\037"; arch = "" }
function ini() { if (arch != "" && (d || q != "" || na)) if (!volcado || pos) print "E" S arch S fin; arch = FILENAME; d = 0; na = 0; tok = ""; hay = 0; q = ""; sv = 0; ids = 0; crudo = ""; lua = 0 }
function corta() { if (hay) { a[++na] = tok; tok = ""; hay = 0 } }
function junta(i, s) { s = a[i]; for (i++; i <= na; i++) s = s " " a[i]; return s }
function vuelca(abre, i, s) { s = "X" S l0 S d S (++ids) S (d ? idp[d] : 0) S abre S crudo; for (i = 1; i <= na; i++) s = s S a[i]; gsub(/\n/, "\036", s); print s }
function lugar(id, l, c, lb, cb) { if (pos) print "P" S id S l S c S FNR S i S lb S cb }
function zona(i) { for (i = 2; i <= na; i++) if (match(a[i], /zone=[^:]+/)) return substr(a[i], RSTART + 5, RLENGTH - 5); return "" }
function limpia(i) { while (na) delete a[na--]; crudo = "" }
function accion(t, v) { if (p[t] > pl) { pl = p[t]; lt = t; lv = v } }
function directiva(c, x) {
  if (!na) { crudo = ""; return }
  if (volcado) { vuelca(0); lugar(ids, l0, c0); limpia(); return }
  x = a[1]; c = d ? ctx[d] : "top"
  if (x == "include") print "I" S arch S c S l0 S junta(2)
  else if (c == "top" && x == "pid") print "H" S arch S "pid" S a[2]
  else if (c == "upstream") { if (x == "server") print "U" S arch S ups S a[2] }
  else if (c == "top" || c == "http") {
    if (x == "access_log" || x == "error_log") print "H" S arch S x S a[2]
    else if (x == "log_format") print "D" S arch S "formato" S a[2]
    else if (x ~ /_zone$|_cache_path$/ && zona() != "") print "D" S arch S "zona" S zona()
  } else if (c == "server") {
    if (x == "server_name") { if (na > 1) sn = sn (sn == "" ? "" : " ") junta(2) }
    else if (x == "listen") li = li (li == "" ? "" : ";") junta(2)
    else if (x == "ssl_certificate") crt = a[2]
    else if (x == "ssl_certificate_key") key = a[2]
    else if (x == "return") { if (ret == "") ret = junta(2) }
    else if (x == "root") rt = a[2]
    else if (x == "access_log") al = a[2]
    else if (x == "error_log") el = a[2]
  } else if (c == "location") {
    if (x == "proxy_pass") accion("proxy", a[2])
    else if (x ~ /^(fastcgi|uwsgi|scgi|grpc)_pass$/) accion("app", a[2])
    else if (x == "return") accion("return", junta(2))
    else if (x == "alias" || x == "root") accion("dir", a[2])
    else if (x == "try_files") accion("files", rt)
  } else if (c == "if" && x == "return" && ctx[d - 1] == "server" && a[2] ~ /^3/) ret = junta(2)
  limpia()
}
function abre(x) {
  x = na ? a[1] : ""
  if (volcado) vuelca(x ~ /_by_lua_block$/ ? 2 : 1)
  if (x ~ /_by_lua_block$/) { lua = 1; ll = l0; lc = c0; ol[0] = FNR; oc[0] = i; limpia(); return }
  if (volcado) { d++; idp[d] = ids; pl0[d] = l0; pc0[d] = c0; ol[d] = FNR; oc[d] = i; limpia(); return }
  if ((x == "map" || x == "geo" || x == "split_clients") && na > 1) print "D" S arch S "variable" S a[na]
  if (x == "upstream") { ups = a[2]; print "D" S arch S "upstream" S ups }
  if (x == "server") { sv++; s1 = l0; sok = (linea ~ /^[ \t]*server[ \t]*\{/ || linea ~ /^[ \t]*server[ \t\r]*(#.*)?$/ || l0 != FNR); sn = li = crt = key = ret = rt = al = el = "" }
  if (x == "location") { lp[d + 1] = junta(2); pl = 0; lt = lv = "" }
  ctx[++d] = x; limpia()
}
function cierra(resto) {
  if (volcado && d) { lugar(idp[d], pl0[d], pc0[d], ol[d], oc[d]); d--; limpia(); return }
  if (!d) { print "E" S arch S FNR; return }
  if (ctx[d] == "location") { if (pl) print "L" S arch S sv S lp[d] S lt S lv; pl = 0 }
  if (ctx[d] == "server") print "S" S arch S sv S s1 S FNR S (sok && resto ~ /^[ \t\r]*(#.*)?$/ ? 1 : 0) S sn S li S crt S key S ret S rt S al S el
  d--; limpia()
}
BEGIN { p["files"] = 1; p["dir"] = 2; p["return"] = 3; p["app"] = 4; p["proxy"] = 5 }
FNR == 1 { ini() }
{
  fin = FNR; linea = $0; n = length(linea)
  if (!d && substr(linea, 1, 11) == "# hekaton {" && !volcado) print "M" S arch S substr(linea, 11)
  for (i = 1; i <= n + 1; i++) {
    c = i > n ? "\n" : substr(linea, i, 1)
    if (lua) { lua += (c == "{") - (c == "}"); if (!lua && volcado) lugar(ids, ll, lc, ol[0], oc[0]); continue }
    if (q != "") {
      crudo = crudo c
      if (c == "\\" && i <= n) { i++; tok = tok c substr(linea, i, 1); crudo = crudo substr(linea, i, 1) } else if (c == q) q = ""; else tok = tok c
      continue
    }
    if (c == " " || c == "\t" || c == "\r" || c == "\n") { corta(); if (na && crudo !~ / $/) crudo = crudo " "; continue }
    if (!hay) {
      if (c == "#") { if (na && crudo !~ / $/) crudo = crudo " "; break }
      if (!na) { l0 = FNR; c0 = i }
      if (c == "\"" || c == "\047") { q = c; hay = 1; crudo = crudo c; continue }
      if (c == "}") { corta(); cierra(substr(linea, i + 1)); continue }
    }
    if (c == ";") { corta(); directiva(); continue }
    if (c == "{" && tok !~ /\$$/) { corta(); abre(); continue }
    if (c == "\\" && i <= n) { i++; tok = tok c substr(linea, i, 1); crudo = crudo c substr(linea, i, 1); hay = 1; continue }
    tok = tok c; crudo = crudo c; hay = 1
  }
}
END { ini() }
