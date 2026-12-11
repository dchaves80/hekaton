# Historial de versiones

Todas son del 2026-12-10, el día en que Hekaton se publicó.

## 2.6.0

- **Formulario por partes**: `e` abre cualquier dominio de nginx, también los escritos a mano, y deja cambiar,
  agregar, quitar y deshacer de a una parte. El resto del archivo queda igual.
- Cambiar un dominio lo hace en todos los bloques del sitio y en las redirecciones de `certbot`.
- El filtro de dominios busca en todos los nombres, no solo en el principal.

## 2.5.0

- **nginx**: dominios, proxys reversos, carpetas, redirecciones y certificados, organizados por namespace.
- Todo cambio se prueba y se deshace entero si nginx no lo acepta. Historial por archivo, con los borrados.

## 2.4.1

- El titán de la portada se mueve. Con `--sin-efectos` queda quieto.

## 2.4.0

- **K3s**, solo para mirar: pods, logs, servicios, nodos, eventos y volúmenes. Sirve para cualquier Kubernetes.
- Hekaton abre también en máquinas sin Docker.

## 2.3.0

- Servidores con certificados no reconocidos: se muestra el certificado y se elige si aceptarlo.
- `--inseguro` no verifica solo por esa vez.

## 2.2.0

- Corregido: el historial de despliegues salía vacío con jq 1.6 (Ubuntu 20.04, Debian 12).
- Pantalla Acerca de y opción `--about`.

## 2.1.0

- **Despliegues**: cada contenedor guarda su configuración completa, se cambia desde la pantalla y se puede
  volver atrás y adelante.

## 2.0.0

- Primera versión publicada: Docker, registrys, Gitea y GitHub, en español e inglés.
