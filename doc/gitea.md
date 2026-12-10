# Gitea

`t` en la portada. Con un solo servidor entra directo; con varios, deja elegir.

| Pantalla | Teclas |
|----------|--------|
| Repos | `enter` abrir · `c` clonar · `o` cambiar dueño · `n` nuevo repo · `p` paquetes · `w` web |
| Un repo | archivos, README, buscar archivo, commits, ramas, etiquetas, releases, issues, PRs, Actions y wiki · `c` clonar · `b` rama · `i` nuevo issue |
| Con copia local | `g` pull · `G` push · `s` estado · `e` shell en la carpeta |
| Archivos | `enter` ver · `v` con colores · `e` editar y hacer commit · `n` nuevo · `s` descargar · `d` borrar · `h` historial |
| Issues y PRs | `n` nuevo · `c` comentar · `x` cerrar o reabrir · `t` abiertos/cerrados/todos · `v` cambios · `m` fusionar |
| Ramas | `enter` usarla · `n` crear · `p` abrir PR · `d` borrar |
| Releases | `enter` notas · `s` descargar adjunto · `n` nuevo |

- **Token:** se crea en Gitea, en Configuración, Aplicaciones. Permisos: `repository` e `issue`
  (lectura y escritura), `package` para imágenes y paquetes, `user` para crear repos.
- **Clonar por https** deja el repo con un ayudante que lee el token del llavero: git anda solo
  por fuera y el token no queda escrito en el repo. Solo se le entrega a ese servidor.
- **Editar** usa `$VISUAL` o `$EDITOR`. Si otra persona cambió el archivo mientras tanto, no lo
  pisa. Lo que no se pudo publicar queda en `~/.config/hekaton/borradores/`.
- Las direcciones se arman con el servidor configurado, aunque Gitea anuncie otro dominio.
- No incluye borrar repositorios, ajustes del repo, administración ni logs de Actions.

[← Índice](../README.md)
