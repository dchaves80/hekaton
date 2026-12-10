# Cuentas y contraseñas

- Son opcionales: sin cuenta se navega como anónimo.
- La contraseña va al llavero del sistema. Si no hay, pregunta si guardarla en
  `~/.config/hekaton/secrets.json` (permisos 0600) o usarla solo en esa sesión.
- `~/.config/hekaton/config.json` guarda nombres, direcciones y usuarios, nunca claves.
- Para bajar o subir usa una configuración temporal de Docker: no toca `~/.docker/config.json`.
- Con verificación en dos pasos, Docker Hub exige un token de acceso en vez de la contraseña.

[← Índice](../README.md)
