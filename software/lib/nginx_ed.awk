# Cambia un pedazo de un archivo sin tocar el resto. Las columnas son bytes: va con LC_ALL=C.
# op: r reemplaza de l1,c1 a l2,c2 · q lo quita · i agrega después de l2,c2
#     b agrega antes de l1,c1 · c agrega antes de la llave que cierra, en l2,c2
# El texto va en la variable de entorno NP_PONE, ya con su sangría.
{ l[NR] = $0 }
function sangria(s) { match(s, /^[ \t]*/); return substr(s, 1, RLENGTH) }
function vacio(s) { return s ~ /^[ \t\r]*$/ }
END {
  t = ENVIRON["NP_PONE"]; a = l1; b = l2; s = ""; nada = 0
  antes = substr(l[l1], 1, c1 - 1); resto = substr(l[l2], c2 + 1); suelto = (resto ~ /^[ \t\r]*(#.*)?$/)
  if (op == "r") s = antes t resto
  else if (op == "q") {
    if (vacio(antes) && suelto) { nada = 1; if (b < NR && vacio(l[b + 1]) && (a == 1 || vacio(l[a - 1]))) b++ }
    else { sub(/[ \t]+$/, "", antes); s = antes resto }
  } else if (op == "i") { a = b; s = suelto ? l[b] "\n" t : substr(l[b], 1, c2) "\n" t "\n" sangria(l[b]) substr(resto, length(sangria(resto)) + 1) }
  else if (op == "b") { b = a; s = vacio(antes) ? t "\n" l[a] : antes "\n" t "\n" sangria(l[a]) substr(l[a], c1) }
  else if (op == "c") { a = b; antes = substr(l[b], 1, c2 - 1); if (vacio(antes)) s = t "\n" l[b]; else { sub(/[ \t]+$/, "", antes); s = antes "\n" t "\n" sangria(l[b]) substr(l[b], c2) } }
  for (i = 1; i < a; i++) print l[i]
  if (!nada) print s
  for (i = b + 1; i <= NR; i++) print l[i]
}
