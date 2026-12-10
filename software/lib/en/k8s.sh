# shellcheck shell=bash
# GENERADO por idiomas/generar.py desde lib/k8s.sh: no editar a mano
# K3s y cualquier otro Kubernetes, solo para mirar. Todo pasa por kc, que rechaza lo que
# no sea leer. De los secretos se muestran los nombres: los valores no se piden nunca.

declare -p KC >/dev/null 2>&1 || KC=()     # programa y opciones de acceso, los arma k_find
KCTX=${KCTX:-} KNS=${KNS:-}                # contexto y espacio elegidos; vacío = el actual, todos
K3S_CONF=/etc/rancher/k3s/k3s.yaml

kc() {
  case "$1 ${2:-}" in
    get\ *|logs\ *|describe\ *|top\ *|version\ *|'config get-contexts'|'config current-context') ;;
    *) echo "kubectl $1: not allowed, this screen is view only" >&2; return 1 ;;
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
    confirm 'K3S ACCESS' 'Only root can read the K3s access file:' "  $K3S_CONF" '' 'It can be read with sudo. The copy lasts until you close HEKATON.' 'Read it?' || { KC=(); return 1; }
    if PAUSE=0 outside 'K3S ACCESS' k_sudo && [[ -s $TMP/k3s.yaml ]]; then KC+=(--kubeconfig "$TMP/k3s.yaml"); return 0; fi
    KC=(); toast err 'Could not read the K3s access file'; return 1
  fi
  KC=(); toast err 'The access configuration is missing: ~/.kube/config'; return 1
}
k_sudo() { (umask 077; sudo cat "$K3S_CONF" >"$TMP/k3s.yaml"); }
popup_info() { toast info 'kubectl and k3s were not found on this machine'; }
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
def estado: motivo as $m | if $m == "Terminating" then "closing" elif $m == "Completed" then "finished"
  elif $m | test("CrashLoop") then "crashing" elif $m | test("Image|ErrImage") then "no image" elif $m | test("OOM") then "out of memory"
  elif $m == "Unschedulable" then "no room" elif $m | test("Evicted") then "evicted"
  elif $m | test("Config") then "bad config" elif $m | test("Error|Failed|Unknown|NodeLost|BackOff") then "failed"
  elif .status.phase == "Running" then (([.status.containerStatuses[]? | select(.ready or .state.terminated.exitCode == 0)] | length) as $ok | if $ok == (.spec.containers | length) then "running" elif now - (.status.startTime // .metadata.creationTimestamp | fromdateiso8601) < 60 then "starting" else "not ready" end) else "starting" end;
def mal: estado as $e | $e != "running" and $e != "finished" and $e != "starting" and $e != "closing";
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
    | (if .kind == "CronJob" then (if .spec.suspend then "off" elif (.status.active // []) != [] then "working" else "scheduled" end)
       elif .kind == "Job" then (if $l[0] >= $l[1] then "finished" elif (.status.failed // 0) > 0 and (.status.active // 0) == 0 then "failed" else "working" end)
       elif $l[1] == 0 then "off" elif $l[0] >= $l[1] then "running" elif $l[0] == 0 then "down" else "partial" end) as $e
    | [(if $e | IN("down", "failed") then 0 elif $e == "partial" then 1 else 2 end), .metadata.namespace, .metadata.name,
       ([(.kind | ascii_downcase) + "/" + .metadata.namespace + "/" + .metadata.name, .metadata.name, .metadata.namespace, {Deployment: "deploy", StatefulSet: "sts", DaemonSet: "ds", CronJob: "cron", Job: "job"}[.kind], $e,
         (if .kind == "CronJob" then .spec.schedule else "\($l[0])/\($l[1])" end), ([(.spec.template // .spec.jobTemplate.spec.template).spec.containers[].image] | join(", ")), (.metadata.creationTimestamp | ago)] | f)]' | k_sort
}
k_d_servicios() {
  local -a SCOPE; k_scope
  kc get services,ingresses "${SCOPE[@]}" -o json | jq -r "$JQG"'
    def ips: [.status.loadBalancer.ingress[]? | .ip // .hostname];
    .items[] | [1, .metadata.namespace, .metadata.name, ([(.kind | ascii_downcase) + "/" + .metadata.namespace + "/" + .metadata.name, .metadata.name, .metadata.namespace] +
      (if .kind == "Ingress" then ["ingress", ([.spec.rules[]?.host // "*"] | unique | join(", ")), ([.spec.rules[]?.http.paths[]? | "\(.path // "/") ▸ \(.backend.service.name // "")"] | join(", "))]
       else [.spec.type, ((ips | join(", ")) as $i | if $i != "" then $i elif .spec.clusterIP == "None" then "headless" else .spec.externalName // .spec.clusterIP // "" end),
         ([.spec.ports[]? | "\(.port)" + (if .nodePort then " ▸ node \(.nodePort)" else "" end) + (if .protocol != "TCP" then "/\(.protocol)" else "" end)] | join(", "))] end) + [(.metadata.creationTimestamp | ago)] | f)]' | k_sort
}
k_d_nodos() {
  local top; top=$(kc top nodes --no-headers 2>/dev/null)
  kc get nodes -o json | jq -r --arg top "$top" "$JQG"'
    ($top | split("\n") | map(split(" ") | map(select(. != "")) | select(length > 4) | {key: .[0], value: [.[2], .[4]]}) | from_entries) as $u
    | .items[] | [.status.conditions[]? | select((.type == "Ready" and .status != "True") or (.type != "Ready" and .status == "True")) | .type] as $mal
    | [1, "", .metadata.name, (["node//" + .metadata.name, .metadata.name, (if $mal | index("Ready") then "unreachable" elif $mal != [] then $mal | join(",") elif .spec.unschedulable then "cordoned" else "running" end),
      ([.metadata.labels | keys[] | select(startswith("node-role.kubernetes.io/")) | split("/")[1]] | join(",") | if . == "" then "worker" else . end), ($u[.metadata.name][0] // ""), ($u[.metadata.name][1] // ""),
      ([.status.addresses[]? | select(.type == "InternalIP") | .address][0] // ""), .status.nodeInfo.kubeletVersion, (.metadata.creationTimestamp | ago)] | f)]' | k_sort
}
k_d_eventos() {
  local -a SCOPE; k_scope; ((K_AVISOS)) && SCOPE+=(--field-selector type!=Normal)
  kc get events "${SCOPE[@]}" -o json | jq -r "$JQG"'
    [.items[] | . + {t: (.lastTimestamp // .series.lastObservedTime // .eventTime // .metadata.creationTimestamp)}] | sort_by(.t) | reverse | .[:500][]
    | ["event/\(.metadata.namespace)/\(.metadata.name)", (.t | ago), (if .type == "Normal" then "normal" else "warning" end), .reason // "", "\(.involvedObject.kind | ascii_downcase)/\(.involvedObject.name)", .metadata.namespace, ((.message // "" | gsub("\\s+"; " ")) + (if (.count // 1) > 1 then " (\(.count) times)" else "" end))] | f'
  return $((PIPESTATUS[0] | PIPESTATUS[1]))
}
k_d_volumenes() {
  local -a SCOPE; k_scope
  kc get persistentvolumeclaims "${SCOPE[@]}" -o json | jq -r "$JQG"'
    .items[] | [(if .status.phase == "Bound" then 1 else 0 end), .metadata.namespace, .metadata.name, (["persistentvolumeclaim/" + .metadata.namespace + "/" + .metadata.name, .metadata.name, .metadata.namespace,
      ({Bound: "in use", Pending: "waiting", Lost: "lost"}[.status.phase] // .status.phase), (.status.capacity.storage // .spec.resources.requests.storage // ""), .spec.storageClassName // "", .spec.volumeName // "", (.metadata.creationTimestamp | ago)] | f)]' | k_sort
}
k_d_config() { # de los secretos, la tabla de kubectl: trae cuántas claves hay y ningún valor
  local -a SCOPE; k_scope
  { kc get configmaps "${SCOPE[@]}" --no-headers || exit 1; echo -; kc get secrets "${SCOPE[@]}" --no-headers || exit 1; } >"$TMP/kcfg.$BASHPID" || { rm -f "$TMP/kcfg.$BASHPID"; return 1; }
  awk -v ns="$KNS" -v s="$US" '$0 == "-" { sec = 1; next } NF < 3 { next } { n = ns; i = 1; if (ns == "") { n = $1; i = 2 }
    if (sec) print "secret/" n "/" $i s $i s n s "secret" s $(i + 2) s $(i + 1) s $(i + 3); else print "configmap/" n "/" $i s $i s n s "config" s $(i + 1) s "" s $(i + 2) }' "$TMP/kcfg.$BASHPID"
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
    def hace: ago as $a | if $a == "" then "" else "\($a) ago" end;
    def estado_c: if .state.running then "running, started \(.state.running.startedAt | hace)" elif .state.waiting then "waiting: \(.state.waiting.reason // "")" elif .state.terminated then "finished: \(.state.terminated.reason // "") (code \(.state.terminated.exitCode))" else "no data" end;
    def cont($st): . as $c | ([$st[]? | select(.name == $c.name)][0]) as $s | "", "\(if $s.ready or $s.state.terminated.exitCode == 0 then "✓" else "✗" end) \(.name)", l("image") + "\(.image)", l("status") + "\($s | estado_c)",
      (if ($s.restartCount // 0) > 0 then l("restarts") + "\($s.restartCount)" + (if $s.lastState.terminated then ", last time \($s.lastState.terminated.reason // "") (code \($s.lastState.terminated.exitCode)) \($s.lastState.terminated.finishedAt | hace)" else "" end) else empty end),
      (if .resources.requests or .resources.limits then l("requests") + "cpu \(.resources.requests.cpu // "—") · memory \(.resources.requests.memory // "—")", l("limit") + "cpu \(.resources.limits.cpu // "—") · memory \(.resources.limits.memory // "—")" else empty end),
      (if .ports then l("ports") + "\([.ports[] | "\(.containerPort)"] | join(", "))" else empty end);
    motivo as $m | "## \(.metadata.name)", "",
    l("status") + "\(estado)\(if $m != "Running" and $m != "Completed" then " (\($m))" else "" end)", l("namespace") + "\(.metadata.namespace)", l("node") + "\(.spec.nodeName // "none yet")", l("ip") + "\(.status.podIP // "—")",
    l("created") + "\(.metadata.creationTimestamp | hace)", l("managed by") + "\([.metadata.ownerReferences[]? | "\(.kind) \(.name)"] | join(", ") | if . == "" then "nothing, it is a standalone pod" else . end)", "",
    (if mal then "## Why it is not running", "", ($m | if test("CrashLoop") then "The program starts and then exits. The cause is usually in the logs: press l."
        elif test("Image") then "The image could not be pulled: check the name, the version and the registry access."
        elif test("OOM") then "It used more memory than its limit and the system killed it."
        elif . == "Unschedulable" then "No node can take it: not enough memory or cpu, or its requirements are not met."
        elif test("Config") then "A secret, configmap or key it asks for is missing." 
        elif . == "Running" then "It is running, but does not pass its readiness check yet."
        else "It ended with an error. The cause is usually in the logs: press l." end),
      ([.status.initContainerStatuses[]?, .status.containerStatuses[]? | .state.waiting.message // .state.terminated.message // empty] + [.status.conditions[]? | select(.type == "PodScheduled" and .status == "False") | .message // empty] | unique[] | "> " + gsub("\\s+"; " ")), "" else empty end),
    (if .spec.initContainers then "## Init containers", (.status.initContainerStatuses as $s | .spec.initContainers[] | cont($s)), "" else empty end),
    "## Containers", (.status.containerStatuses as $s | .spec.containers[] | cont($s)), ""' "$j"
  rm -f "$j"
  echo '## What happened'; echo
  kc get events -n "$1" --field-selector "involvedObject.name=$2,involvedObject.kind=Pod" -o json | jq -r "$JQG"'
    if .items == [] then "· nothing in the last hour" else (.items | map(. + {t: (.lastTimestamp // .series.lastObservedTime // .eventTime // .metadata.creationTimestamp)}) | sort_by(.t) | reverse[] | "\(if .type == "Normal" then "  " else "✗ " end)\(.t | ago)  \(.reason): \(.message // "" | gsub("\\s+"; " "))\(if (.count // 1) > 1 then " (\(.count) times)" else "" end)") end'
}
k_v_describe() { if [[ $2 ]]; then kc describe "$1" -n "$2" "$3"; else kc describe "$1" "$3"; fi; }
k_v_yaml() { if [[ $2 ]]; then kc get "$1" -n "$2" "$3" -o yaml; else kc get "$1" "$3" -o yaml; fi; }
k_d_conts() { # espacio pod: contenedor y cuántas veces se reinició
  kc get pod -n "$1" "$2" -o json | jq -r '([.status.containerStatuses[]?, .status.initContainerStatuses[]? | {key: .name, value: .restartCount}] | from_entries) as $r | (.spec.containers + (.spec.initContainers // []))[] | "\(.name)\u001f\($r[.name] // 0)"'
}
k_logs() { # espacio pod
  local c r i; local -a O=() N=() PV=()
  spin 'Reading the pod…' k_d_conts "$1" "$2" || { err_text; toast err "$REPLY"; return; }
  while IFS=$US read -r c r; do
    N+=("$c") PV+=(''); O+=("${#N[@]}|$c"); ((r)) && { N+=("$c") PV+=(--previous); O+=("${#N[@]}|$c, before it restarted"); }
  done <"$TMP/out"
  ((${#N[@]})) || return
  i=0; ((${#N[@]} > 1)) && { popup 'WHICH LOGS?' "${O[@]}" || return; i=$((REPLY - 1)); }
  # shellcheck disable=SC2086
  pager "LOGS ▸ $2 ▸ ${O[i]#*|}" $([[ ${PV[i]} ]] && echo 0 || echo 1) kc logs -n "$1" "$2" -c "${N[i]}" --tail 1000 ${PV[i]}
}

# ── pantallas ───────────────────────────────────────────────────────────────
k_color() { # identidad columnas...
  local v; for v in "${@:2:5}"; do
    case $v in
      'crashing'|'no image'|'out of memory'|'no room'|'failed'|'down'|'not ready'|'evicted'|'bad config'|'unreachable'|'lost'|*Pressure*) RC=$RED; return ;;
      'starting'|'partial'|'waiting'|'closing'|'cordoned'|'warning'|'working') RC=$YEL; return ;;
      'finished'|'off'|'scheduled') RC=$DIM; return ;;
      'secret'|'ingress') RC=$MAG; return ;;
    esac
  done
}
k_ns() { # elegir espacio
  local i n; local -a O=('t|All') N=()
  if spin 'Reading namespaces…' kc get namespaces -o name; then
    while read -r n; do N+=("${n#*/}"); O+=("${#N[@]}|${n#*/}"); done <"$TMP/out"
    popup 'NAMESPACE' "${O[@]}" || return 1
    [[ $REPLY == t ]] && KNS='' || KNS=${N[REPLY - 1]}
  else ask 'NAMESPACE' name "$KNS" 'you are not allowed to list them: type it · empty = all' || return 1; KNS=${REPLY// /}; fi
}
k_ctx() { # elegir clúster: solo para HEKATON, no cambia el de kubectl
  local n; local -a O=() N=()
  spin 'Reading clusters…' kc config get-contexts -o name || { err_text; toast err "$REPLY"; return 1; }
  while read -r n; do [[ $n ]] && { N+=("$n"); O+=("${#N[@]}|$n"); }; done <"$TMP/out"
  ((${#N[@]} > 1)) || { toast info 'Only one cluster is configured'; return 1; }
  popup 'CLUSTER' "${O[@]}" || return 1; KCTX=${N[REPLY - 1]} KNS=''
}
# k_list tipo título [opciones...]: una tabla que se actualiza sola cada 5 segundos
k_list() {
  eval "$list_vars"
  local NOMARK=1 ROWC=k_color kind=$1 title=$2 a=r id k ns n rc last=0 pid=0 tag="$TMP/k.$BASHPID.$RANDOM" K_AVISOS=0 EMPTY='nothing here'; shift 2
  local -a SPEC HK
  case $kind in
    pods) SPEC=('NAME|*' 'NAMESPACE|16|90' 'STATUS|13' 'READY|5' 'REASON|18|124' 'REST.|5r|70' 'CPU|6r|104' 'MEM|7r|104' 'AGE|7r' 'NODE|16|150'); HK=('enter|details' 'l|logs') ;;
    cargas) SPEC=('NAME|*' 'NAMESPACE|16|80' 'TYPE|7' 'STATUS|11' 'READY|12' 'IMAGE|34|124' 'AGE|7r'); HK=('enter|its pods' 'd|details') ;;
    servicios) SPEC=('NAME|*' 'NAMESPACE|16|80' 'TYPE|12' 'ADDRESS|22' 'PORTS|30|110' 'AGE|7r'); HK=('enter|details' 'p|its pods') ;;
    nodos) SPEC=('NAME|*' 'STATUS|14' 'ROLE|20|90' 'CPU|5r' 'MEM|5r' 'IP|15|80' 'VERSION|16|110' 'AGE|7r'); HK=('enter|its pods' 'd|details') ;;
    eventos) SPEC=('AGE|7r' 'TYPE|7' 'REASON|18|90' 'OBJECT|34' 'NAMESPACE|14|130' 'MESSAGE|*'); HK=('enter|read' 'a|warnings only') ;;
    volumenes) SPEC=('NAME|*' 'NAMESPACE|16|80' 'STATUS|10' 'SIZE|8r' 'CLASS|16|90' 'VOLUME|42|140' 'AGE|7r'); HK=('enter|details') ;;
    config) SPEC=('NAME|*' 'NAMESPACE|16|80' 'TYPE|9' 'KEYS|6r' 'CLASS|34|120' 'AGE|7r'); HK=('enter|details') ;;
  esac
  [[ $kind == eventos ]] || HK+=('y|yaml'); [[ $kind == nodos ]] || (($#)) || HK+=('o|namespace')
  HK=('↑↓|move' "${HK[@]}" '/|filter' 'r|reload' 'q|back')
  while :; do
    if [[ $a == r ]]; then
      ((pid)) && { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; pid=0; rm -f "$tag".*; }
      tbl_load 'Asking the cluster…' "k_d_$kind" "$@"; rc=$?; ((rc && !${#ID[@]})) && break; last=$SECONDS
    elif ((pid)) && ! kill -0 "$pid" 2>/dev/null; then
      if wait "$pid"; then tbl_fill "$tag.out"; else REPLY=$(sanitize <"$tag.err" | tail -1); toast err "Not refreshed: $REPLY"; fi
      pid=0 last=$SECONDS; rm -f "$tag".*
    elif ((!pid && SECONDS - last >= 5)); then "k_d_$kind" "$@" >"$tag.out" 2>"$tag.err" </dev/null & pid=$!; fi
    tbl_show "K3S ▸ $title" "${KCTX:+$KCTX · }$([[ $kind == nodos ]] || (($#)) || echo "${KNS:-todos los espacios} · ")${#ID[@]} "
    read_key 1; a=''; list_key && continue; a=$KEY
    case $a in q|ESC|LEFT) break ;;
      o) [[ $kind != nodos ]] && ((!$#)) && k_ns && a=r && CUR=0; continue ;;
      a) [[ $kind == eventos ]] && { ((K_AVISOS ^= 1)); ((K_AVISOS)) && EMPTY='no warnings'; a=r; }; continue ;; esac
    list_id; id=$REPLY; [[ $id ]] || continue; IFS=/ read -r k ns n <<<"$id"
    [[ $a == RIGHT ]] && a=ENTER
    case $kind:$a in
      pods:ENTER) local -a PKEYS=('l|logs' 'y|yaml'); PMODE=text pager "POD ▸ $n" 0 k_v_pod "$ns" "$n"; rc=$?; a=$REPLY; PKEYS=()
        ((rc == 10)) && { [[ $a == l ]] && k_logs "$ns" "$n" || pager "YAML ▸ $n" 0 k_v_yaml "$k" "$ns" "$n"; } ;;
      pods:l) k_logs "$ns" "$n" ;;
      cargas:ENTER|servicios:p) k_pods_de "$k" "$ns" "$n" ;;
      nodos:ENTER) k_list pods "$n ▸ PODS" -A --field-selector "spec.nodeName=$n" ;;
      eventos:ENTER) PMODE=text pager 'EVENT' 0 k_v_evento "${ROW[${V[CUR]}]}" ;;
      *:y) [[ $kind == eventos ]] && continue
        [[ $k == secret ]] && { toast info 'Secret values are never shown'; continue; }
        pager "YAML ▸ $n" 0 k_v_yaml "$k" "$ns" "$n" ;;
      *:d|servicios:ENTER|volumenes:ENTER|config:ENTER) [[ $kind == @(pods|eventos) ]] || pager "DETAILS ▸ $n" 0 k_v_describe "$k" "$ns" "$n" ;;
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
  [[ $1 == ingress ]] && { toast info 'An ingress points to services: see the pods from the service'; return; }
  # un cron no tiene selector: sus pods llevan el nombre de cada tarea que lanzó
  if [[ $1 == cronjob ]]; then spin 'Looking for its pods…' k_d_cron "$2" "$3"; else spin 'Looking for its pods…' k_d_selector "$@"; fi || { err_text; toast err "$REPLY"; return; }
  local s; s=$(<"$TMP/out"); [[ $s ]] || { toast info "$3 has no pods of its own"; return; }
  k_list pods "$3 ▸ PODS" -n "$2" -l "$s"
}
k_d_cron() { kc get jobs -n "$1" -o json | jq -r --arg n "$2" '[.items[] | select(any(.metadata.ownerReferences[]?; .kind == "CronJob" and .name == $n)) | .metadata.name] | if . == [] then "" else "job-name in (\(join(",")))" end'; }

screen_k8s() { # el resumen se actualiza de fondo: volver de una lista no hace esperar
  eval "$list_vars"
  local NOMARK=1 a=r k v n last=0 pid=0 tag="$TMP/k.$BASHPID.$RANDOM" ROWC=k_color_ini; local -A D=(); local -a SPEC=('SECTION|18' 'DETAIL|*') HK=('↑↓|move' 'enter|open' 'o|namespace' 'x|switch cluster' 'r|reload' 'q|back')
  k_find || return
  while :; do
    if [[ $a == r ]]; then
      ((pid)) && { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; pid=0; }
      if SPIN_CANCEL=1 spin 'Asking the cluster…' k_d_inicio; then k_ini_fill "$TMP/out"
      elif [[ $? != 130 && ! $KNS ]] && grep -qi forbidden "$TMP/err"; then toast info 'Your user cannot see the whole cluster: pick a namespace'; k_ns && [[ $KNS ]] && continue; KC=() KCTX=''; return
      else [[ $? == 130 ]] || { err_text; toast err "The cluster does not respond: $REPLY"; }; ((${#D[@]})) || { KC=() KCTX=''; return; }; fi
      last=$SECONDS
    elif ((pid)) && ! kill -0 "$pid" 2>/dev/null; then
      if wait "$pid"; then k_ini_fill "$tag.out"; else REPLY=$(sanitize <"$tag.err" | tail -1); toast err "Not refreshed: $REPLY"; fi; pid=0 last=$SECONDS
    elif ((!pid && SECONDS - last >= 5)); then k_d_inicio >"$tag.out" 2>"$tag.err" </dev/null & pid=$!; fi
    PRE=("  $DIM${D[version]:+${D[version]} · }${D[cpu]:+cpu ${D[cpu]}% · }${D[mem]:+memory ${D[mem]}% · }namespace: ${KNS:-all}" '')
    tbl_show "K3S ▸ ${D[ctx]:-clúster}" 'read only '
    read_key 1; a=''; list_key && continue; a=$KEY
    [[ $a == @(ENTER|RIGHT) ]] && { list_id; a=$REPLY; }
    v=$KNS
    case $a in
      p) k_list pods PODS ;; c) k_list cargas 'WORKLOADS' ;; s) k_list servicios 'SERVICES' ;; n) k_list nodos 'NODES' ;;
      e) k_list eventos 'EVENTS' ;; v) k_list volumenes 'VOLUMES' ;; g) k_list config 'CONFIGURATION' ;;
      o) k_ns ;; x) k_ctx && v='/' ;; r) continue ;; q|ESC|LEFT) break ;; *) a=''; continue ;;
    esac
    a=''; [[ $KNS == "$v" ]] && last=-99 || a=r
  done
  ((pid)) && { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; }; rm -f "$tag".*
}
k_ini_fill() { # archivo: llena D y las filas
  local k v n=$CUR; D=(); while read -r k v; do D[$k]=$v; done <"$1"
  ID=() ROW=() SRCH=(); v="${D[pods]} pods"; ((${D[bad]})) && v+=" · ${D[bad]} with problems"
  for k in "p|PODS|$v" "c|WORKLOADS|${D[wl]} across deployments, statefulsets, daemonsets and crons" "s|SERVICES|$(pl "${D[svc]}" 'service' 'services'; echo "$REPLY") · ${D[ingress]} ingress" \
    "n|NODES|$([[ ${D[nodes]:-} ]] && echo "${D[ready]} of ${D[nodes]} working" || echo 'not allowed to see them')" "e|EVENTS|what happened lately, warnings in yellow" \
    "v|VOLUMES|$(pl "${D[pvc]}" 'volume' 'volumes'; echo "$REPLY")" "g|CONFIGURATION|configmaps and secrets, never showing their values"; do ID+=("${k%%|*}"); ROW+=("${k//|/$US}"); SRCH+=("$k"); done
  list_sync; CUR=$n
}
k_color_ini() { [[ $1 == p ]] && ((${D[bad]:-0})) && RC=$RED; return 0; }
