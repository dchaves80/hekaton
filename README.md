# HEKATON

Consola cyberpunk para manejar con flechitas contenedores, imágenes, Docker Hub, registrys
remotos, GitHub y servidores Gitea, administrar los dominios y proxys de nginx, y mirar clústeres de
K3s. Bash puro, en español e inglés.

*Hekaton* es "cien" en griego, por los hecatónquiros: los gigantes de cien brazos.

## Instalar

```bash
curl -sfL https://raw.githubusercontent.com/dchaves80/hekaton/main/instalador/instalar.sh | sh -
```

Después se abre con `hekaton` o `hk`. El mismo comando actualiza.

## Desinstalar

```bash
curl -sfL https://raw.githubusercontent.com/dchaves80/hekaton/main/instalador/desinstalar.sh | sh -
```

## Documentación

| Documento | Contenido |
|-----------|-----------|
| [Instalación](doc/instalacion.md) | qué hace el instalador, opciones, requisitos y desinstalación |
| [Uso](doc/uso.md) | opciones, idioma y teclas de cada pantalla |
| [Despliegues](doc/despliegues.md) | puertos, variables, volúmenes y redes; historial, volver atrás y adelante |
| [nginx](doc/nginx.md) | dominios, proxys reversos, certificados e historial, por proyecto |
| [K3s](doc/k3s.md) | mirar un clúster: pods, logs, servicios, nodos y eventos, sin cambiar nada |
| [Cuentas y contraseñas](doc/cuentas.md) | dónde se guarda cada cosa |
| [Gitea](doc/gitea.md) | repos, archivos, issues, PRs, ramas y releases |
| [GitHub](doc/github.md) | cómo conectarse y qué cambia respecto de Gitea |
| [Límites](doc/limites.md) | lo que no hace, o no puede hacer |
| [Desarrollo](doc/desarrollo.md) | estructura, traducción y versiones |
| [nginx por dentro](doc/nginx-por-dentro.md) | cómo lee, cambia y aplica la configuración |
| [Pruebas](doc/pruebas.md) | entorno de prueba y qué revisar antes de publicar |
| [Historial](CHANGELOG.md) | qué trajo cada versión |
