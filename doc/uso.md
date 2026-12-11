# Uso

    hekaton                 abrir (o `hk`, que es lo mismo)
    hekaton --sin-efectos   sin animaciones: conviene si la conexión es lenta
    hekaton --inseguro      sin verificar certificados, solo por esta vez
    hekaton --lang en       en inglés, solo por esta vez
    hekaton --about         versión, carpetas y dependencias, con lo que falta
    hekaton --version

## Idioma

Español e inglés. `l` en la portada cambia al instante y queda guardado. Sin elección guardada
usa el idioma del sistema.

## Servidores inseguros

`v` en la portada muestra y cambia en qué servidores no se verifica el certificado (ver [Cuentas](cuentas.md)).

## Acerca de

`b` en la portada, o `hekaton --about`, muestra la versión, dónde está instalado, dónde guarda tu
configuración y qué dependencias están o faltan. Es lo primero que conviene mirar si algo no anda.

## Teclas

En todas las listas: `↑↓` mover, `RePág/AvPág/Inicio/Fin`, `enter` menú de acciones,
`/` filtrar, `espacio` marcar varios (contenedores e imágenes), `esc` o `q` volver.

| Pantalla     | Teclas |
|--------------|--------|
| Contenedores | `s` encender/apagar · `r` reiniciar · `p` pausar · `l` logs en vivo · `c` configuración · `h` historial · `H` todos los historiales · `e` shell · `i` inspeccionar · `t` procesos · `n` renombrar · `d` borrar · `a` solo activos |
| Imágenes     | `x` ejecutar · `p` descargar · `u` subir · `t` etiquetar · `i` inspeccionar · `y` capas · `d` borrar · `o` ordenar · `z` limpiar sin nombre · `r` recargar |
| Configuración e historial | ver [Despliegues](despliegues.md) |
| Docker Hub   | `b` buscar · `c` cuenta · `enter` versiones |
| Mis repos    | los de tu cuenta y tus organizaciones, privados primero · `v` solo privados / todos · `o` cambiar dueño · `m` recargar · `enter` versiones |
| Versiones    | `p` descargar · `x` descargar y ejecutar · `i` ficha · `v` escribir versión |
| nginx        | `n` namespace o dominio nuevo · `D` destinos · `a` asignar · `s` prender/apagar · `e` editar en un formulario · `h` historial; ver [nginx](nginx.md) |
| K3s          | solo para mirar, ver [K3s](k3s.md) |
| Credenciales | `enter` configurar · `t` probar · `d` olvidar clave · `a` agregar registry, GitHub o Gitea · `x` quitar de la lista |
| Registrys    | `a` agregar · `c` cuenta · `t` certificado · `d` quitar · `enter` explorar (`g` abre un repositorio por nombre) |

Apagar, reiniciar, borrar, subir, publicar y toda acción sobre varios a la vez piden
confirmación, parada en NO.

[← Índice](../README.md)
