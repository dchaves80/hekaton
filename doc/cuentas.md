# Cuentas y contraseñas

- Son opcionales: sin cuenta se navega como anónimo.
- La contraseña va al llavero del sistema. Si no hay, pregunta si guardarla en
  `~/.config/hekaton/secrets.json` (permisos 0600) o usarla solo en esa sesión.
- `~/.config/hekaton/config.json` guarda nombres, direcciones y usuarios, nunca claves.
- Para bajar o subir usa una configuración temporal de Docker: no toca `~/.docker/config.json`.
- Con verificación en dos pasos, Docker Hub exige un token de acceso en vez de la contraseña.

## Servidores inseguros: certificados que el sistema no reconoce

Vale para cualquier servicio: registrys, Docker Hub, Gitea, GitHub, las descargas y `git`. Si un
servidor usa un certificado autofirmado, de una autoridad interna, vencido o hecho para otro nombre,
Hekaton lo muestra y pregunta antes de mandar ninguna clave:

| Opción | Qué hace |
|---|---|
| Aceptar solo este certificado | Vale para esa dirección y ese certificado. Si el servidor presenta otro, corta y vuelve a preguntar |
| No verificar nunca ese servidor | Entra siempre, sea cual sea el certificado que muestre |
| No verificar ningún servidor | Lo mismo para todos, hasta que lo cambies. Abajo queda el aviso `⚠ sin verificar certificados` |

Sin verificar, cualquiera en el medio de la red puede hacerse pasar por el servidor y quedarse con la
clave. Aceptar el certificado es igual de cómodo y evita eso.

- `v` en la portada muestra lo que elegiste, y desde ahí se deshace. También prende y apaga la
  verificación de todos.
- `hekaton --inseguro` no verifica nada solo por esa vez, sin guardar el cambio.
- En **Registrys**, `t` vuelve a revisar el certificado.
- Quitar un servidor de la lista olvida su excepción, salvo que otro use la misma dirección.

Para ver el certificado hace falta el programa `openssl`; sin él se puede igual elegir no verificar.

### Docker

Docker verifica por su cuenta y no tiene una opción para ignorarlo en cada descarga. Antes de bajar o
subir, Hekaton ofrece agregar el certificado en `/etc/docker/certs.d/servidor:puerto/ca.crt` (con sudo
si hace falta). Con `localhost` no es necesario. Si el certificado venció o no es para ese nombre,
Docker lo rechaza igual: hay que sumar la dirección a `insecure-registries` en
`/etc/docker/daemon.json` y correr `sudo systemctl reload docker`. Quitar el registry de Hekaton no
saca el certificado de la carpeta de Docker.

### git

La excepción vale para lo que se hace desde Hekaton. Para usar `git` por fuera en una copia:

    git config http.https://git.midominio.com/.sslVerify false

Para comparar la huella con la del servidor, quien lo administra puede correr:

    openssl x509 -in certificado.crt -noout -fingerprint -sha256

[← Índice](../README.md)
