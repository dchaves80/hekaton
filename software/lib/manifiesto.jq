# Manifiestos de despliegue. Un manifiesto es el pedido de la API de Docker para
# crear el contenedor (POST /containers/create), solo con lo que no viene de la imagen.
# Acá no van textos para la persona: salen códigos (port, env...) y los traduce despliegues.sh.

def nada: . == null or . == "" or . == [] or . == {} or . == false or . == 0;
# quita los valores vacíos, que para Docker son lo mismo que no mandarlos, salvo los de $k
def podar($k): with_entries(select(.value != null and ((.value | nada | not) or (.key | IN($k[])))));
def especial: . == "host" or . == "none" or startswith("container:");
def destino: split(":") | if length > 1 then .[1] else .[0] end;

# ── de un contenedor a su manifiesto ────────────────────────────────────────
# entrada: {c: docker inspect del contenedor, i: docker inspect de su imagen o null}
def manifiesto:
  .c as $c | (.i.Config // {}) as $i | $c.Config as $f | $c.HostConfig as $h | $c.Id[0:12] as $corto
  | (($h.NetworkMode // "") | if . == "" or . == "default" then "bridge" else . end) as $modo
  | (if $modo | especial then {} else
      ($c.NetworkSettings.Networks // {}) | with_entries(.key as $n | .value |= (
        {IPAMConfig, Links, DriverOpts, GwPriority, Aliases: (if $n == "bridge" then null else (.Aliases // []) - [$corto] end),
         MacAddress: (if $n == $modo then $f.MacAddress else null end)}
        | .IPAMConfig |= ((. // {}) | podar([])) | podar([]))) end) as $redes
  | (($h.Binds // []) | map(destino)) as $db | (($h.Mounts // []) | map(.Target)) as $dm
  | ([$c.Mounts[]? | select(.Type == "volume" and .Name) | {key: .Destination, value: .Name}] | from_entries) as $vols
  # los volúmenes sin nombre se fijan por su nombre: el contenedor nuevo tiene que ver los mismos datos
  | [$c.Mounts[]? | select(.Type == "volume" and .Name and (.Destination | IN(($db + $dm)[]) | not))
     | "\(.Name):\(.Destination)\(if .RW then "" else ":ro" end)"] as $anon
  | ($f.Entrypoint == $i.Entrypoint and (($f.Cmd | nada | not) or ($i.Cmd | nada))) as $ent_igual
  | {Image: $f.Image}
  + ($f | del(.Image, .OnBuild, .MacAddress, .AttachStdin, .AttachStdout, .AttachStderr, .StdinOnce, .Volumes, .ArgsEscaped)
     | .Env = ((.Env // []) - ($i.Env // []))
     | .Labels = ((.Labels // {}) | with_entries(select(($i.Labels // {})[.key] != .value)))
     | .ExposedPorts = (if $modo | startswith("container:") then {} else (.ExposedPorts // {})
         | with_entries(select((.key | in($i.ExposedPorts // {}) | not) and (.key | in($h.PortBindings // {}) | not))) end)
     | if $ent_igual then del(.Entrypoint) | (if .Cmd == $i.Cmd then del(.Cmd) else . end) else . end
     | reduce ("User", "WorkingDir", "StopSignal", "Healthcheck", "Shell") as $k (.; if .[$k] == $i[$k] then del(.[$k]) else . end)
     | if .Hostname == $corto or ($modo == "host") or ($modo | startswith("container:")) then del(.Hostname) else . end
     | podar([]))
  + {HostConfig: ($h | del(.ContainerIDFile, .ConsoleSize)
     | .NetworkMode = (if ($modo | especial) or ($modo | in($redes)) then $modo else ($redes | keys | .[0] // "none") end)
     | .Binds = ((.Binds // []) + ($anon | sort))
     | .Mounts = ((.Mounts // []) | map(if .Type == "volume" and (.Source // "") == "" and $vols[.Target] then .Source = $vols[.Target] else . end))
     | .Links = ((.Links // []) | map(split(":") | "\(.[0] | ltrimstr("/")):\(.[1] | split("/") | last)"))
     | .PortBindings = ((.PortBindings // {}) | with_entries(select(.value | nada | not)))
     | if (.RestartPolicy.Name // "") | IN("", "no") then del(.RestartPolicy) else . end
     | if .ShmSize == 67108864 then del(.ShmSize) else . end
     # las rutas ocultas normales las pone Docker; una lista vacía sí fue pedida
     | if (.MaskedPaths // []) != [] then del(.MaskedPaths) else . end
     | if (.ReadonlyPaths // []) != [] then del(.ReadonlyPaths) else . end
     | podar(["Init", "MemorySwappiness", "MaskedPaths", "ReadonlyPaths"])),
     NetworkingConfig: {EndpointsConfig: $redes}};

# deja coherente lo que se editó a mano o por pantalla
def arreglar:
  .HostConfig = (.HostConfig // {}) | .NetworkingConfig.EndpointsConfig = (.NetworkingConfig.EndpointsConfig // {})
  | (.HostConfig.NetworkMode // "bridge") as $m
  | if $m | especial then .NetworkingConfig.EndpointsConfig = {}
    elif .NetworkingConfig.EndpointsConfig | has($m) then .
    else .HostConfig.NetworkMode = (.NetworkingConfig.EndpointsConfig | keys | .[0] // "none") end
  | del(.HostConfig.PortBindings[]? | select(nada)) | del(.HostConfig.Binds | select(nada)) | del(.HostConfig.Mounts | select(nada))
  | del(.Env | select(nada)) | del(.Labels | select(nada)) | del(.HostConfig.PortBindings | select(nada));

# cuerpo del pedido de creación: solo la red principal, las demás se conectan después
def cuerpo($imagen):
  .HostConfig.NetworkMode as $m | (.NetworkingConfig.EndpointsConfig[$m] // {}) as $red
  | .Image = $imagen
  | .ExposedPorts = ((.ExposedPorts // {}) + ((.HostConfig.PortBindings // {}) | map_values({})))
  | .NetworkingConfig = (if $red == {} then {} else {EndpointsConfig: {($m): $red}} end);
def redes_extra: .HostConfig.NetworkMode as $m | .NetworkingConfig.EndpointsConfig // {} | to_entries[] | select(.key != $m);

# ── para mostrar y comparar ─────────────────────────────────────────────────
def limpio: tostring | explode | map(if . == 10 then 9166 elif . < 32 or (. >= 127 and . < 160) then empty else . end) | implode;
def palabras: if . == null then "" else map(if . == "" or test("[^A-Za-z0-9_./:=@%+,-]") then @sh else . end) | join(" ") end;
def tamano: if . == null or . == 0 then "" elif . % 1073741824 == 0 then "\(. / 1073741824)g" elif . % 1048576 == 0 then "\(. / 1048576)m" else tostring end;

# filas: [id, código, nombre, valor]
def filas:
  .HostConfig as $h | (.NetworkingConfig.EndpointsConfig // {}) as $r |
  ["img", "img", "", .Image],
  (($h.PortBindings // {}) | to_entries | sort_by(.key | split("/")[0] | tonumber? // 0)[] | .key as $k | .value | to_entries[]
    | ["port:\(.key):\($k)", "port", $k, ((.value.HostIp // "") as $ip | (if $ip == "" then "" elif $ip | test(":") then "[\($ip)]:" else "\($ip):" end) + (.value.HostPort // "" | if . == "" then "*" else . end))]),
  (($h.Binds // []) | to_entries[] | (.value | split(":")) as $b | ["vol:b:\(.key)", "vol", (.value | destino), (if ($b | length) > 1 then $b[0] else "*" end) + (if $b[2] then " (\($b[2]))" else "" end)]),
  (($h.Mounts // []) | to_entries[] | ["vol:m:\(.key)", "vol", .value.Target, "\(.value.Source // .value.Type)\(if .value.ReadOnly then " (ro)" else "" end)"]),
  (($h.Tmpfs // {}) | to_entries[] | ["otr:Tmpfs", "vol", .key, "tmpfs \(.value)"]),
  (if $h.NetworkMode | . != null and especial then ["net:", "net", $h.NetworkMode, ""] else empty end),
  ($r | to_entries[] | ["net:\(.key)", "net", .key, ([(.value.IPAMConfig.IPv4Address // empty), (.value.IPAMConfig.IPv6Address // empty), ((.value.Aliases // []) | join(" ") | select(. != ""))] | join(" · "))]),
  ((.Env // [])[] | ["env:\(split("=")[0])", "env", split("=")[0], (index("=") as $p | if $p then .[$p + 1:] else "" end)]),
  ["cmd", "cmd", "", (.Cmd | palabras)], ["ent", "ent", "", (.Entrypoint | palabras)],
  ["rst", "rst", "", (($h.RestartPolicy.Name // "no") + (if ($h.RestartPolicy.MaximumRetryCount // 0) > 0 then ":\($h.RestartPolicy.MaximumRetryCount)" else "" end))],
  ["mem", "mem", "", ($h.Memory | tamano)], ["cpu", "cpu", "", (($h.NanoCpus // 0) | if . == 0 then "" else . / 1e9 | tostring end)],
  ["usr", "usr", "", .User // ""], ["dir", "dir", "", .WorkingDir // ""], ["hst", "hst", "", .Hostname // ""],
  ["prv", "prv", "", (if $h.Privileged then "1" else "0" end)], ["arm", "arm", "", (if $h.AutoRemove then "1" else "0" end)],
  ((.Labels // {}) | to_entries[] | select(.key | startswith("com.docker.compose.") | not) | ["lbl:\(.key)", "lbl", .key, .value]),
  (del(.Image, .Env, .Cmd, .Entrypoint, .User, .WorkingDir, .Hostname, .Labels, .HostConfig, .NetworkingConfig) | to_entries[] | ["otr:\(.key)", "otr", .key, (.value | tojson)]),
  ($h // {} | del(.PortBindings, .Binds, .Mounts, .Tmpfs, .NetworkMode, .RestartPolicy, .Memory, .NanoCpus, .Privileged, .AutoRemove)
    | (if .LogConfig == {Type: "json-file", Config: {}} then del(.LogConfig) else . end) | (if .Runtime == "runc" then del(.Runtime) else . end)
    | (if .CgroupnsMode == "private" then del(.CgroupnsMode) else . end) | (if .IpcMode == "private" then del(.IpcMode) else . end)
    | (if .MemorySwap == 2 * ($h.Memory // 0) then del(.MemorySwap) else . end)
    | to_entries[] | ["otr:\(.key)", "otr", .key, (.value | if type == "string" then . else tojson end)]);
def plano: reduce filas as $f ({}; "\($f[1])\u001f\($f[2])" as $k | .[$k] = (if has($k) then .[$k] + ", " else "" end) + $f[3]);
# cambios($a; $b): [signo, código, nombre, antes, ahora]
def cambios($a; $b): ($a | plano) as $x | ($b | plano) as $y | (($x + $y) | keys_unsorted[]) as $k | select($x[$k] != $y[$k])
  | [(if $x[$k] == null then "+" elif $y[$k] == null then "-" else "~" end)] + ($k | split("\u001f")) + [$x[$k] // "", $y[$k] // ""];
def linea: map(limpio) | join("\u001f");

# ── ¿pueden convivir el viejo y el nuevo mientras se prueba? ────────────────
# salen los motivos por los que hay que detener primero el viejo: [código, detalle]
def origenes: [((.HostConfig.Binds // [])[] | split(":") | select(length > 1 and ((.[2] // "") | split(",") | index("ro") | not)) | .[0]),
  ((.HostConfig.Mounts // [])[] | select(.Type != "tmpfs" and (.ReadOnly | not)) | .Source // empty)];
def publicados: [(.HostConfig.PortBindings // {}) | to_entries[] | (.key | split("/")[1] // "tcp") as $t | .value[]? | (.HostPort // "") | select(. != "")
  | split("-") | [range(.[0] | tonumber; (last | tonumber) + 1)][] | "\(.)/\($t)"];
def choques($a; $b):
  (($a | publicados) as $p | [($b | publicados)[] | select(IN($p[]))] | unique | select(. != []) | ["port", join(" ")]),
  (($a | origenes) as $p | [($b | origenes)[] | select(IN($p[]))] | unique | select(. != []) | ["vol", join(" ")]),
  ([($a, $b).NetworkingConfig.EndpointsConfig // {} | .[].IPAMConfig | (.IPv4Address, .IPv6Address) | select(. != null)] | group_by(.) | map(select(length > 1)[0]) | select(. != []) | ["ip", join(" ")]),
  (if ($a.HostConfig.NetworkMode == "host") and ($b.HostConfig.NetworkMode == "host") then ["net", "host"] else empty end),
  (if (($a.HostConfig.Devices // []) != []) and (($b.HostConfig.Devices // []) != []) then ["dev", ""] else empty end);
