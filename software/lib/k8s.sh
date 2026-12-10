# shellcheck shell=bash
# K3s y cualquier otro Kubernetes, solo para mirar. Todo pasa por kc, que rechaza lo que
# no sea leer. De los secretos se muestran los nombres: los valores no se piden nunca.

declare -p KC >/dev/null 2>&1 || KC=()     # programa y opciones de acceso, los arma k_find
KCTX=${KCTX:-} KNS=${KNS:-}                # contexto y espacio elegidos; vacío = el actual, todos
K3S_CONF=/etc/rancher/k3s/k3s.yaml

kc() {
  case "$1 ${2:-}" in
    get\ *|logs\ *|describe\ *|top\ *|version\ *|'config get-contexts'|'config current-context') ;;
    *) echo "kubectl $1: no permitido, esta pantalla es solo para mirar" >&2; return 1 ;;
  esac
  "${KC[@]}" ${KCTX:+--context "$KCTX"} --request-timeout=20s "$@"
}
k_bin() { if command -v kubectl >/dev/null; then REPLY=kubectl; elif command -v k3s >/dev/null; then REPLY=k3s; else REPLY=''; return 1; fi; }
# Encuentra el acceso: el de la persona, o el de K3s. El de K3s suele ser solo de root: se
# lee una vez con sudo y queda en la carpeta temporal de esta sesión, que se borra al salir.
k_find() {
  ((${#KC[@]})) && return 0
  k_bin || { popup_info; return 1; }
  [[ $REPLY == k3s ]] && KC=(k3s kubectl) || KC=(kubectl)
  if [[ ${KUBECONFIG:-} || -s $HOME/.kube/config ]]; then [[ ${KUBECONFIG:-} ]] || KC+=(--kubeconfig "$HOME/.kube/config"); return 0; fi
  if [[ -r $K3S_CONF ]]; then KC+=(--kubeconfig "$K3S_CONF"); return 0; fi
  if [[ -e $K3S_CONF ]] || command -v k3s >/dev/null; then
    confirm 'ACCESO A K3S' 'El archivo de acceso de K3s es solo de root:' "  $K3S_CONF" '' 'Se puede leer con sudo. La copia dura hasta que cierres HEKATON.' '¿Leerlo?' || { KC=(); return 1; }
    if PAUSE=0 outside 'ACCESO A K3S' k_sudo && [[ -s $TMP/k3s.yaml ]]; then KC+=(--kubeconfig "$TMP/k3s.yaml"); return 0; fi
    KC=(); toast err 'No se pudo leer el acceso de K3s'; return 1
  fi
  KC=(); toast err 'Falta la configuración de acceso: ~/.kube/config'; return 1
}
k_sudo() { (umask 077; sudo cat "$K3S_CONF" >"$TMP/k3s.yaml"); }
popup_info() { toast info 'No encontré kubectl ni k3s en esta máquina'; }
k_scope() { [[ $KNS ]] && SCOPE=(-n "$KNS") || SCOPE=(-A); }

# ── datos ───────────────────────────────────────────────────────────────────
# Cada fila: identidad tipo/espacio/nombre y columnas. Corren dentro de spin o de fondo.
JQK='
def motivo: . as $p | ([.status.initContainerStatuses[]? | if .state.terminated then select(.state.terminated.exitCode != 0) | "Init:" + (.state.terminated.reason // "Error") elif .state.waiting then select((.state.waiting.reason // "PodInitializing") != "PodInitializing") | "Init:" + .state.waiting.reason else empty end] +
    [.status.containerStatuses[]? | .state.waiting.reason // empty | select(. != "ContainerCreating" and . != "PodInitializing")] +
    [.status.containerStatuses[]? | select(.state.terminated and .state.terminated.exitCode != 0) | .state.terminated.reason // "Error"] +
    [.status.conditions[]? | select(.type == "PodScheduled" and .status == "False") | .reason // "Unschedulable"])[0] as $m
  | if .metadata.deletionTimestamp then "Terminating" elif .status.phase == "Succeeded" then "Completed" else $m // .status.reason // .status.phase // "Unknown" end;
def listos: [.status.containerStatuses[]? | select(.ready)] | length;
def estado: motivo as $m | if $m == "Terminating" then "cerrando" elif $m == "Completed" then "terminó"
  elif $m | test("CrashLoop") then "se cae" elif $m | test("Image|ErrImage") then "sin imagen" elif $m | test("OOM") then "sin memoria"
  elif $m == "Unschedulable" then "no entra" elif $m | test("Evicted") then "expulsado"
  elif $m | test("Config") then "mal config." elif $m | test("Error|Failed|Unknown|NodeLost|BackOff") then "falló"
  elif .status.phase == "Running" then (([.status.containerStatuses[]? | select(.ready or .state.terminated.exitCode == 0)] | length) as $ok | if $ok == (.spec.containers | length) then "anda" elif now - (.status.startTime // .metadata.creationTimestamp | fromdateiso8601) < 60 then "arrancando" else "no está listo" end) else "arrancando" end;
def mal: estado as $e | $e != "anda" and $e != "terminó" and $e != "arrancando" and $e != "cerrando";
def reinicios: [.status.containerStatuses[]?.restartCount] | add // 0;
'
k_d_pods() { # [opciones de kubectl get]: los que tienen problemas, primero
  local top; local -a SCOPE=("$@"); (($#)) || k_scope
  top=$(kc top pods "${SCOPE[@]:0:2}" --no-headers 2>/dev/null)   # sin métricas, las columnas quedan vacías
  kc get pods "${SCOPE[@]}" -o json | jq -r --arg top "$top" --arg ns "$([[ ${SCOPE[0]} == -n ]] && echo "${SCOPE[1]}")" "$JQG$JQK"'
    ($top | split("\n") | map(split(" ") | map(select(. != "")) | select(length > 2) | if $ns != "" then [$ns] + . else . end | {key: "\(.[0])/\(.[1])", value: [.[2], .[3]]}) | from_entries) as $u
    | .items | sort_by([(if mal then 0 else 1 end), .metadata.namespace, .metadata.name])[]
    | "\(.metadata.namespace)/\(.metadata.name)" as $k | motivo as $m
    | ["pod/" + $k, .metadata.name, .metadata.namespace, estado, "\(listos)/\(.spec.containers | length)", (if $m == "Running" then "" else $m end), reinicios, ($u[$k][0] // ""), ($u[$k][1] // ""), (.metadata.creationTimestamp | ago), .spec.nodeName // ""] | f'
  return $((PIPESTATUS[0] | PIPESTATUS[1]))
}
k_d_cargas() {
  local -a SCOPE; k_scope
  kc get deployments,statefulsets,daemonsets,cronjobs,jobs "${SCOPE[@]}" -o json | jq -r "$JQG"'
    def lista: if .kind == "DaemonSet" then [.status.numberReady // 0, .status.desiredNumberScheduled // 0] elif .kind == "Job" then [.status.succeeded // 0, .spec.completions // 1] else [.status.readyReplicas // 0, .spec.replicas // 1] end;
    .items[] | select(.kind != "Job" or ([.metadata.ownerReferences[]? | select(.kind == "CronJob")] | length == 0)) | lista as $l
    | (if .kind == "CronJob" then (if .spec.suspend then "apagado" elif (.status.active // []) != [] then "corriendo" else "programado" end)
       elif .kind == "Job" then (if $l[0] >= $l[1] then "terminó" elif (.status.failed // 0) > 0 and (.status.active // 0) == 0 then "falló" else "corriendo" end)
       elif $l[1] == 0 then "apagado" elif $l[0] >= $l[1] then "anda" elif $l[0] == 0 then "no anda" else "incompleto" end) as $e
    | [(if $e | IN("no anda", "falló") then 0 elif $e == "incompleto" then 1 else 2 end), .metadata.namespace, .metadata.name,
       ([(.kind | ascii_downcase) + "/" + .metadata.namespace + "/" + .metadata.name, .metadata.name, .metadata.namespace, {Deployment: "deploy", StatefulSet: "sts", DaemonSet: "ds", CronJob: "cron", Job: "job"}[.kind], $e,
         (if .kind == "CronJob" then .spec.schedule else "\($l[0])/\($l[1])" end), ([(.spec.template // .spec.jobTemplate.spec.template).spec.containers[].image] | join(", ")), (.metadata.creationTimestamp | ago)] | f)]' | k_sort
}
k_d_servicios() {
  local -a SCOPE; k_scope
  kc get services,ingresses "${SCOPE[@]}" -o json | jq -r "$JQG"'
    def ips: [.status.loadBalancer.ingress[]? | .ip // .hostname];
    .items[] | [1, .metadata.namespace, .metadata.name, ([(.kind | ascii_downcase) + "/" + .metadata.namespace + "/" + .metadata.name, .metadata.name, .metadata.namespace] +
      (if .kind == "Ingress" then ["ingress", ([.spec.rules[]?.host // "*"] | unique | join(", ")), ([.spec.rules[]?.http.paths[]? | "\(.path // "/") ▸ \(.backend.service.name // "")"] | join(", "))]
       else [.spec.type, ((ips | join(", ")) as $i | if $i != "" then $i elif .spec.clusterIP == "None" then "sin IP propia" else .spec.externalName // .spec.clusterIP // "" end),
         ([.spec.ports[]? | "\(.port)" + (if .nodePort then " ▸ nodo \(.nodePort)" else "" end) + (if .protocol != "TCP" then "/\(.protocol)" else "" end)] | join(", "))] end) + [(.metadata.creationTimestamp | ago)] | f)]' | k_sort
}
k_d_nodos() {
  local top; top=$(kc top nodes --no-headers 2>/dev/null)
  kc get nodes -o json | jq -r --arg top "$top" "$JQG"'
    ($top | split("\n") | map(split(" ") | map(select(. != "")) | select(length > 4) | {key: .[0], value: [.[2], .[4]]}) | from_entries) as $u
    | .items[] | [.status.conditions[]? | select((.type == "Ready" and .status != "True") or (.type != "Ready" and .status == "True")) | .type] as $mal
    | [1, "", .metadata.name, (["node//" + .metadata.name, .metadata.name, (if $mal | index("Ready") then "no responde" elif $mal != [] then $mal | join(",") elif .spec.unschedulable then "sin recibir" else "anda" end),
      ([.metadata.labels | keys[] | select(startswith("node-role.kubernetes.io/")) | split("/")[1]] | join(",") | if . == "" then "worker" else . end), ($u[.metadata.name][0] // ""), ($u[.metadata.name][1] // ""),
      ([.status.addresses[]? | select(.type == "InternalIP") | .address][0] // ""), .status.nodeInfo.kubeletVersion, (.metadata.creationTimestamp | ago)] | f)]' | k_sort
}
k_d_eventos() {
  local -a SCOPE; k_scope; ((K_AVISOS)) && SCOPE+=(--field-selector type!=Normal)
  kc get events "${SCOPE[@]}" -o json | jq -r "$JQG"'
    [.items[] | . + {t: (.lastTimestamp // .series.lastObservedTime // .eventTime // .metadata.creationTimestamp)}] | sort_by(.t) | reverse | .[:500][]
    | ["event/\(.metadata.namespace)/\(.metadata.name)", (.t | ago), (if .type == "Normal" then "normal" else "aviso" end), .reason // "", "\(.involvedObject.kind | ascii_downcase)/\(.involvedObject.name)", .metadata.namespace, ((.message // "" | gsub("\\s+"; " ")) + (if (.count // 1) > 1 then " (\(.count) veces)" else "" end))] | f'
  return $((PIPESTATUS[0] | PIPESTATUS[1]))
}
k_d_volumenes() {
  local -a SCOPE; k_scope
  kc get persistentvolumeclaims "${SCOPE[@]}" -o json | jq -r "$JQG"'
    .items[] | [(if .status.phase == "Bound" then 1 else 0 end), .metadata.namespace, .metadata.name, (["persistentvolumeclaim/" + .metadata.namespace + "/" + .metadata.name, .metadata.name, .metadata.namespace,
      ({Bound: "en uso", Pending: "esperando", Lost: "perdido"}[.status.phase] // .status.phase), (.status.capacity.storage // .spec.resources.requests.storage // ""), .spec.storageClassName // "", .spec.volumeName // "", (.metadata.creationTimestamp | ago)] | f)]' | k_sort
}
k_d_config() { # de los secretos, la tabla de kubectl: trae cuántas claves hay y ningún valor
  local -a SCOPE; k_scope
  { kc get configmaps "${SCOPE[@]}" --no-headers || exit 1; echo -; kc get secrets "${SCOPE[@]}" --no-headers || exit 1; } >"$TMP/kcfg.$BASHPID" || { rm -f "$TMP/kcfg.$BASHPID"; return 1; }
  awk -v ns="$KNS" -v s="$US" '$0 == "-" { sec = 1; next } NF < 3 { next } { n = ns; i = 1; if (ns == "") { n = $1; i = 2 }
    if (sec) print "secret/" n "/" $i s $i s n s "secreto" s $(i + 2) s $(i + 1) s $(i + 3); else print "configmap/" n "/" $i s $i s n s "config" s $(i + 1) s "" s $(i + 2) }' "$TMP/kcfg.$BASHPID"
  rm -f "$TMP/kcfg.$BASHPID"
}
# entrada: [orden, espacio, nombre, fila] por línea
k_sort() { jq -rs 'sort_by(.[:3])[] | .[3]'; }
k_d_inicio() { # resumen: clave y valor por línea
  local -a SCOPE; k_scope
  kc get pods,deployments,statefulsets,daemonsets,cronjobs,services,ingresses,persistentvolumeclaims "${SCOPE[@]}" -o json >"$TMP/kini.$BASHPID" || { rm -f "$TMP/kini.$BASHPID"; return 1; }
  jq -r "$JQG$JQK"'(.items | group_by(.kind) | map({key: .[0].kind, value: length}) | from_entries) as $n | "pods \($n.Pod // 0)", "bad \([.items[] | select(.kind == "Pod" and mal)] | length)",
    "wl \([$n.Deployment, $n.StatefulSet, $n.DaemonSet, $n.CronJob] | map(. // 0) | add)", "svc \($n.Service // 0)", "ingress \($n.Ingress // 0)", "pvc \($n.PersistentVolumeClaim // 0)"' "$TMP/kini.$BASHPID"
  rm -f "$TMP/kini.$BASHPID"
  # con permisos acotados los nodos pueden no verse: el resto sirve igual
  kc get nodes -o json 2>/dev/null | jq -r 'select(.items != []) | "nodes \(.items | length)", "ready \([.items[] | select(any(.status.conditions[]?; .type == "Ready" and .status == "True"))] | length)", "version \(.items[0].status.nodeInfo.kubeletVersion // "")"'
  kc top nodes --no-headers 2>/dev/null | awk '{ c += $3; m += $5; n++ } END { if (n) printf "cpu %d\nmem %d\n", c / n, m / n }'
  echo "ctx ${KCTX:-$(kc config current-context 2>/dev/null)}"
}

# ── fichas ──────────────────────────────────────────────────────────────────
k_v_pod() { # espacio nombre
  local j="$TMP/kpod.$BASHPID"; kc get pod -n "$1" "$2" -o json >"$j" || { rm -f "$j"; return 1; }
  jq -r "$JQG$JQK"'
    def l($k): "    " + ($k + "            ")[:12];
    def hace: ago as $a | if $a == "" then "" else "\($a) atrás" end;
    def estado_c: if .state.running then "anda, arrancó \(.state.running.startedAt | hace)" elif .state.waiting then "esperando: \(.state.waiting.reason // "")" elif .state.terminated then "terminó: \(.state.terminated.reason // "") (código \(.state.terminated.exitCode))" else "sin datos" end;
    def cont($st): . as $c | ([$st[]? | select(.name == $c.name)][0]) as $s | "", "\(if $s.ready or $s.state.terminated.exitCode == 0 then "✓" else "✗" end) \(.name)", l("imagen") + "\(.image)", l("estado") + "\($s | estado_c)",
      (if ($s.restartCount // 0) > 0 then l("reinicios") + "\($s.restartCount)" + (if $s.lastState.terminated then ", la última vez \($s.lastState.terminated.reason // "") (código \($s.lastState.terminated.exitCode)) \($s.lastState.terminated.finishedAt | hace)" else "" end) else empty end),
      (if .resources.requests or .resources.limits then l("pide") + "cpu \(.resources.requests.cpu // "—") · memoria \(.resources.requests.memory // "—")", l("tope") + "cpu \(.resources.limits.cpu // "—") · memoria \(.resources.limits.memory // "—")" else empty end),
      (if .ports then l("puertos") + "\([.ports[] | "\(.containerPort)"] | join(", "))" else empty end);
    motivo as $m | "## \(.metadata.name)", "",
    l("estado") + "\(estado)\(if $m != "Running" and $m != "Completed" then " (\($m))" else "" end)", l("espacio") + "\(.metadata.namespace)", l("nodo") + "\(.spec.nodeName // "ninguno todavía")", l("ip") + "\(.status.podIP // "—")",
    l("creado") + "\(.metadata.creationTimestamp | hace)", l("lo maneja") + "\([.metadata.ownerReferences[]? | "\(.kind) \(.name)"] | join(", ") | if . == "" then "nadie, es un pod suelto" else . end)", "",
    (if mal then "## Por qué no anda", "", ($m | if test("CrashLoop") then "El programa arranca y se corta solo. La causa suele estar en los logs: tocá l."
        elif test("Image") then "No se pudo bajar la imagen: revisá el nombre, la versión y el acceso al registry."
        elif test("OOM") then "Usó más memoria que su tope y el sistema lo cortó."
        elif . == "Unschedulable" then "Ningún nodo lo puede recibir: falta memoria o cpu, o no cumple lo que pide."
        elif test("Config") then "Le falta un secreto, un configmap o una clave que pide." 
        elif . == "Running" then "Está corriendo, pero todavía no responde a su control de salud."
        else "Terminó con error. La causa suele estar en los logs: tocá l." end),
      ([.status.initContainerStatuses[]?, .status.containerStatuses[]? | .state.waiting.message // .state.terminated.message // empty] + [.status.conditions[]? | select(.type == "PodScheduled" and .status == "False") | .message // empty] | unique[] | "> " + gsub("\\s+"; " ")), "" else empty end),
    (if .spec.initContainers then "## Preparación", (.status.initContainerStatuses as $s | .spec.initContainers[] | cont($s)), "" else empty end),
    "## Contenedores", (.status.containerStatuses as $s | .spec.containers[] | cont($s)), ""' "$j"
  rm -f "$j"
  echo '## Qué pasó'; echo
  kc get events -n "$1" --field-selector "involvedObject.name=$2,involvedObject.kind=Pod" -o json | jq -r "$JQG"'
    if .items == [] then "· nada en la última hora" else (.items | map(. + {t: (.lastTimestamp // .series.lastObservedTime // .eventTime // .metadata.creationTimestamp)}) | sort_by(.t) | reverse[] | "\(if .type == "Normal" then "  " else "✗ " end)\(.t | ago)  \(.reason): \(.message // "" | gsub("\\s+"; " "))\(if (.count // 1) > 1 then " (\(.count) veces)" else "" end)") end'
}
k_v_describe() { if [[ $2 ]]; then kc describe "$1" -n "$2" "$3"; else kc describe "$1" "$3"; fi; }
k_v_yaml() { if [[ $2 ]]; then kc get "$1" -n "$2" "$3" -o yaml; else kc get "$1" "$3" -o yaml; fi; }
k_d_conts() { # espacio pod: contenedor y cuántas veces se reinició
  kc get pod -n "$1" "$2" -o json | jq -r '([.status.containerStatuses[]?, .status.initContainerStatuses[]? | {key: .name, value: .restartCount}] | from_entries) as $r | (.spec.containers + (.spec.initContainers // []))[] | "\(.name)\u001f\($r[.name] // 0)"'
}
k_logs() { # espacio pod
  local c r i; local -a O=() N=() PV=()
  spin 'Leyendo el pod…' k_d_conts "$1" "$2" || { err_text; toast err "$REPLY"; return; }
  while IFS=$US read -r c r; do
    N+=("$c") PV+=(''); O+=("${#N[@]}|$c"); ((r)) && { N+=("$c") PV+=(--previous); O+=("${#N[@]}|$c, antes de reiniciarse"); }
  done <"$TMP/out"
  ((${#N[@]})) || return
  i=0; ((${#N[@]} > 1)) && { popup '¿LOGS DE QUÉ?' "${O[@]}" || return; i=$((REPLY - 1)); }
  # shellcheck disable=SC2086
  pager "LOGS ▸ $2 ▸ ${O[i]#*|}" $([[ ${PV[i]} ]] && echo 0 || echo 1) kc logs -n "$1" "$2" -c "${N[i]}" --tail 1000 ${PV[i]}
}

# ── pantallas ───────────────────────────────────────────────────────────────
k_color() { # identidad columnas...
  local v; for v in "${@:2:5}"; do
    case $v in
      'se cae'|'sin imagen'|'sin memoria'|'no entra'|'falló'|'no anda'|'no está listo'|'expulsado'|'mal config.'|'no responde'|'perdido'|*Pressure*) RC=$RED; return ;;
      'arrancando'|'incompleto'|'esperando'|'cerrando'|'sin recibir'|'aviso'|'corriendo') RC=$YEL; return ;;
      'terminó'|'apagado'|'programado') RC=$DIM; return ;;
      'secreto'|'ingress') RC=$MAG; return ;;
    esac
  done
}
k_ns() { # elegir espacio
  local i n; local -a O=('t|Todos') N=()
  if spin 'Leyendo espacios…' kc get namespaces -o name; then
    while read -r n; do N+=("${n#*/}"); O+=("${#N[@]}|${n#*/}"); done <"$TMP/out"
    popup 'ESPACIO' "${O[@]}" || return 1
    [[ $REPLY == t ]] && KNS='' || KNS=${N[REPLY - 1]}
  else ask 'ESPACIO' nombre "$KNS" 'no tenés permiso para ver la lista: escribilo · vacío = todos' || return 1; KNS=${REPLY// /}; fi
}
k_ctx() { # elegir clúster: solo para HEKATON, no cambia el de kubectl
  local n; local -a O=() N=()
  spin 'Leyendo clústeres…' kc config get-contexts -o name || { err_text; toast err "$REPLY"; return 1; }
  while read -r n; do [[ $n ]] && { N+=("$n"); O+=("${#N[@]}|$n"); }; done <"$TMP/out"
  ((${#N[@]} > 1)) || { toast info 'Hay un solo clúster configurado'; return 1; }
  popup 'CLÚSTER' "${O[@]}" || return 1; KCTX=${N[REPLY - 1]} KNS=''
}
# k_list tipo título [opciones...]: una tabla que se actualiza sola cada 5 segundos
k_list() {
  eval "$list_vars"
  local NOMARK=1 ROWC=k_color kind=$1 title=$2 a=r id k ns n rc last=0 pid=0 tag="$TMP/k.$BASHPID.$RANDOM" K_AVISOS=0 EMPTY='no hay nada acá'; shift 2
  local -a SPEC HK
  case $kind in
    pods) SPEC=('NOMBRE|*' 'ESPACIO|16|90' 'ESTADO|13' 'LISTO|5' 'MOTIVO|18|124' 'REIN.|5r|70' 'CPU|6r|104' 'MEM|7r|104' 'HACE|7r' 'NODO|16|150'); HK=('enter|ficha' 'l|logs') ;;
    cargas) SPEC=('NOMBRE|*' 'ESPACIO|16|80' 'TIPO|7' 'ESTADO|11' 'LISTO|12' 'IMAGEN|34|124' 'HACE|7r'); HK=('enter|sus pods' 'd|detalle') ;;
    servicios) SPEC=('NOMBRE|*' 'ESPACIO|16|80' 'TIPO|12' 'DIRECCIÓN|22' 'PUERTOS|30|110' 'HACE|7r'); HK=('enter|detalle' 'p|sus pods') ;;
    nodos) SPEC=('NOMBRE|*' 'ESTADO|14' 'ROL|20|90' 'CPU|5r' 'MEM|5r' 'IP|15|80' 'VERSIÓN|16|110' 'HACE|7r'); HK=('enter|sus pods' 'd|detalle') ;;
    eventos) SPEC=('HACE|7r' 'TIPO|6' 'MOTIVO|18|90' 'OBJETO|34' 'ESPACIO|14|130' 'MENSAJE|*'); HK=('enter|leer' 'a|solo avisos') ;;
    volumenes) SPEC=('NOMBRE|*' 'ESPACIO|16|80' 'ESTADO|10' 'TAMAÑO|8r' 'CLASE|16|90' 'VOLUMEN|42|140' 'HACE|7r'); HK=('enter|detalle') ;;
    config) SPEC=('NOMBRE|*' 'ESPACIO|16|80' 'TIPO|8' 'CLAVES|6r' 'CLASE|34|120' 'HACE|7r'); HK=('enter|detalle') ;;
  esac
  [[ $kind == eventos ]] || HK+=('y|yaml'); [[ $kind == nodos ]] || (($#)) || HK+=('o|espacio')
  HK=('↑↓|mover' "${HK[@]}" '/|filtrar' 'r|recargar' 'q|volver')
  while :; do
    if [[ $a == r ]]; then
      ((pid)) && { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; pid=0; rm -f "$tag".*; }
      tbl_load 'Preguntándole al clúster…' "k_d_$kind" "$@"; rc=$?; ((rc && !${#ID[@]})) && break; last=$SECONDS
    elif ((pid)) && ! kill -0 "$pid" 2>/dev/null; then
      if wait "$pid"; then tbl_fill "$tag.out"; else REPLY=$(sanitize <"$tag.err" | tail -1); toast err "Sin actualizar: $REPLY"; fi
      pid=0 last=$SECONDS; rm -f "$tag".*
    elif ((!pid && SECONDS - last >= 5)); then "k_d_$kind" "$@" >"$tag.out" 2>"$tag.err" </dev/null & pid=$!; fi
    tbl_show "K3S ▸ $title" "${KCTX:+$KCTX · }$([[ $kind == nodos ]] || (($#)) || echo "${KNS:-todos los espacios} · ")${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY
    case $a in q|ESC|LEFT) break ;;
      o) [[ $kind != nodos ]] && ((!$#)) && k_ns && a=r && CUR=0; continue ;;
      a) [[ $kind == eventos ]] && { ((K_AVISOS ^= 1)); ((K_AVISOS)) && EMPTY='ningún aviso'; a=r; }; continue ;; esac
    list_id; id=$REPLY; [[ $id ]] || continue; IFS=/ read -r k ns n <<<"$id"
    [[ $a == RIGHT ]] && a=ENTER
    case $kind:$a in
      pods:ENTER) local -a PKEYS=('l|logs' 'y|yaml'); PMODE=text pager "POD ▸ $n" 0 k_v_pod "$ns" "$n"; rc=$?; a=$REPLY; PKEYS=()
        ((rc == 10)) && { [[ $a == l ]] && k_logs "$ns" "$n" || pager "YAML ▸ $n" 0 k_v_yaml "$k" "$ns" "$n"; } ;;
      pods:l) k_logs "$ns" "$n" ;;
      cargas:ENTER|servicios:p) k_pods_de "$k" "$ns" "$n" ;;
      nodos:ENTER) k_list pods "$n ▸ PODS" -A --field-selector "spec.nodeName=$n" ;;
      eventos:ENTER) PMODE=text pager 'EVENTO' 0 k_v_evento "${ROW[${V[CUR]}]}" ;;
      *:y) [[ $kind == eventos ]] && continue
        [[ $k == secret ]] && { toast info 'De los secretos no se muestran los valores'; continue; }
        pager "YAML ▸ $n" 0 k_v_yaml "$k" "$ns" "$n" ;;
      *:d|servicios:ENTER|volumenes:ENTER|config:ENTER) [[ $kind == @(pods|eventos) ]] || pager "DETALLE ▸ $n" 0 k_v_describe "$k" "$ns" "$n" ;;
    esac
    a=''
  done
  ((pid)) && { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; }; rm -f "$tag".*
}
k_v_evento() { local -a f; IFS=$US read -ra f <<<"$1"; printf '## %s\n\n· %s · %s · %s\n\n%s\n' "${f[3]}" "${f[4]}" "${f[5]}" "${f[1]}" "${f[6]}"; }
k_d_selector() { # tipo espacio nombre: selector de sus pods, como lo escribe kubectl
  kc get "$1" -n "$2" "$3" -o json | jq -r 'def m: to_entries | map("\(.key)=\(.value)"); if .kind == "Service" then .spec.selector // {} | m else (.spec.selector.matchLabels // {} | m) + [.spec.selector.matchExpressions[]? | if .operator == "In" then "\(.key) in (\(.values | join(",")))" elif .operator == "NotIn" then "\(.key) notin (\(.values | join(",")))" elif .operator == "Exists" then .key else "!\(.key)" end] end | join(",")'
}
k_pods_de() { # tipo espacio nombre
  [[ $1 == ingress ]] && { toast info 'Un ingress apunta a servicios: mirá los pods desde el servicio'; return; }
  # un cron no tiene selector: sus pods llevan el nombre de cada tarea que lanzó
  if [[ $1 == cronjob ]]; then spin 'Buscando sus pods…' k_d_cron "$2" "$3"; else spin 'Buscando sus pods…' k_d_selector "$@"; fi || { err_text; toast err "$REPLY"; return; }
  local s; s=$(<"$TMP/out"); [[ $s ]] || { toast info "$3 no tiene pods propios"; return; }
  k_list pods "$3 ▸ PODS" -n "$2" -l "$s"
}
k_d_cron() { kc get jobs -n "$1" -o json | jq -r --arg n "$2" '[.items[] | select(any(.metadata.ownerReferences[]?; .kind == "CronJob" and .name == $n)) | .metadata.name] | if . == [] then "" else "job-name in (\(join(",")))" end'; }

screen_k8s() { # el resumen se actualiza de fondo: volver de una lista no hace esperar
  eval "$list_vars"
  local NOMARK=1 a=r k v n last=0 pid=0 tag="$TMP/k.$BASHPID.$RANDOM" ROWC=k_color_ini; local -A D=(); local -a SPEC=('SECCIÓN|18' 'DETALLE|*') HK=('↑↓|mover' 'enter|abrir' 'o|espacio' 'x|cambiar de clúster' 'r|recargar' 'q|volver')
  k_find || return
  while :; do
    if [[ $a == r ]]; then
      ((pid)) && { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; pid=0; }
      if SPIN_CANCEL=1 spin 'Preguntándole al clúster…' k_d_inicio; then k_ini_fill "$TMP/out"
      elif [[ $? != 130 && ! $KNS ]] && grep -qi forbidden "$TMP/err"; then toast info 'Tu usuario no puede ver todo el clúster: elegí un espacio'; k_ns && [[ $KNS ]] && continue; KC=() KCTX=''; return
      else [[ $? == 130 ]] || { err_text; toast err "El clúster no responde: $REPLY"; }; ((${#D[@]})) || { KC=() KCTX=''; return; }; fi
      last=$SECONDS
    elif ((pid)) && ! kill -0 "$pid" 2>/dev/null; then
      if wait "$pid"; then k_ini_fill "$tag.out"; else REPLY=$(sanitize <"$tag.err" | tail -1); toast err "Sin actualizar: $REPLY"; fi; pid=0 last=$SECONDS
    elif ((!pid && SECONDS - last >= 5)); then k_d_inicio >"$tag.out" 2>"$tag.err" </dev/null & pid=$!; fi
    PRE=("  $DIM${D[version]:+${D[version]} · }${D[cpu]:+cpu ${D[cpu]}% · }${D[mem]:+memoria ${D[mem]}% · }espacio: ${KNS:-todos}" '')
    tbl_show "K3S ▸ ${D[ctx]:-clúster}" 'solo lectura '
    read_key 1; a=''; list_key && continue; a=$KEY
    [[ $a == @(ENTER|RIGHT) ]] && { list_id; a=$REPLY; }
    v=$KNS
    case $a in
      p) k_list pods PODS ;; c) k_list cargas 'CARGAS' ;; s) k_list servicios 'SERVICIOS' ;; n) k_list nodos 'NODOS' ;;
      e) k_list eventos 'EVENTOS' ;; v) k_list volumenes 'VOLÚMENES' ;; g) k_list config 'CONFIGURACIÓN' ;;
      o) k_ns ;; x) k_ctx && v='/' ;; r) continue ;; q|ESC|LEFT) break ;; *) a=''; continue ;;
    esac
    a=''; [[ $KNS == "$v" ]] && last=-99 || a=r
  done
  ((pid)) && { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; }; rm -f "$tag".*
}
k_ini_fill() { # archivo: llena D y las filas
  local k v n=$CUR; D=(); while read -r k v; do D[$k]=$v; done <"$1"
  ID=() ROW=() SRCH=(); v="${D[pods]} pods"; ((${D[bad]})) && v+=" · ${D[bad]} con problemas"
  for k in "p|PODS|$v" "c|CARGAS|${D[wl]} entre deployments, statefulsets, daemonsets y crons" "s|SERVICIOS|$(pl "${D[svc]}" 'servicio' 'servicios'; echo "$REPLY") · ${D[ingress]} ingress" \
    "n|NODOS|$([[ ${D[nodes]:-} ]] && echo "${D[ready]} de ${D[nodes]} funcionando" || echo 'sin permiso para verlos')" "e|EVENTOS|lo último que pasó, con los avisos en amarillo" \
    "v|VOLÚMENES|$(pl "${D[pvc]}" 'volumen' 'volúmenes'; echo "$REPLY")" "g|CONFIGURACIÓN|configmaps y secretos, sin mostrar sus valores"; do ID+=("${k%%|*}"); ROW+=("${k//|/$US}"); SRCH+=("$k"); done
  list_sync; CUR=$n
}
k_color_ini() { [[ $1 == p ]] && ((${D[bad]:-0})) && RC=$RED; return 0; }
