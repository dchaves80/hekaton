# K3s

Para mirar un clúster de K3s, o cualquier otro Kubernetes, desde la consola. **Es solo lectura**: no hay
ninguna tecla que cambie algo, y Hekaton rechaza todo comando de `kubectl` que no sea leer.

Se entra con `3` en la portada. Hace falta `kubectl` o `k3s` en la máquina; Docker no es necesario.

## Acceso

Usa el primero que encuentre:

1. La variable `KUBECONFIG`.
2. `~/.kube/config`.
3. `/etc/rancher/k3s/k3s.yaml`, el que deja K3s. Suele ser solo de root: Hekaton ofrece leerlo con sudo.
   La copia queda en la carpeta temporal de la sesión, con permisos 0600, y se borra al salir.

Si hay varios clústeres configurados, `x` cambia de uno a otro solo dentro de Hekaton: el que usa
`kubectl` por fuera queda igual.

## Secciones

| Sección | Qué muestra | Teclas |
|---|---|---|
| Pods | estado, motivo, reinicios, cpu y memoria; **los que tienen problemas, primero** | `enter` ficha · `l` logs · `y` yaml |
| Cargas | deployments, statefulsets (`sts`), daemonsets (`ds`), crons y jobs | `enter` sus pods · `d` detalle · `y` yaml |
| Servicios | servicios e ingress, con dirección y puertos | `enter` detalle · `p` sus pods · `y` yaml |
| Nodos | estado, rol, cpu, memoria y versión | `enter` sus pods · `d` detalle · `y` yaml |
| Eventos | los últimos 500 | `enter` leer · `a` solo avisos |
| Volúmenes | pedidos de disco (PVC) | `enter` detalle · `y` yaml |
| Configuración | configmaps y secretos | `enter` detalle · `y` yaml |

`o` elige un espacio (namespace) o todos. Las listas se actualizan solas cada 5 segundos.

## Estados de un pod

| Hekaton | En Kubernetes | Qué suele ser |
|---|---|---|
| se cae | CrashLoopBackOff | el programa arranca y se corta: mirá los logs |
| sin imagen | ImagePullBackOff, ErrImagePull | nombre, versión o acceso al registry |
| no entra | Unschedulable | ningún nodo tiene lugar o cumple lo que pide |
| sin memoria | OOMKilled | pasó su tope de memoria |
| mal config. | CreateContainerConfigError | falta un secreto, un configmap o una clave |
| no está listo | Running, sin estar Ready | no responde a su control de salud |

La ficha (`enter`) explica por qué no anda, con el mensaje del clúster y lo último que pasó. En los logs
de un pod que se reinició se puede elegir ver los de antes del reinicio, que es donde está el error.

## Secretos

Se ven el nombre, el tipo y las claves que tienen, nunca los valores: Hekaton no los pide. Las variables
escritas directo en un pod o en un configmap sí se ven en su yaml, como con `kubectl`.

## Qué no hace

- No cambia nada: ni reiniciar, ni escalar, ni borrar, ni entrar a un pod.
- No muestra recursos propios de otros programas (CRD), como los IngressRoute de Traefik.
- Cpu y memoria dependen de metrics-server. K3s lo trae; sin él, esas columnas quedan vacías.

[← Índice](../README.md)
