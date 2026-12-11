# Límites

- Por ahora funciona solo en Linux.
- Los despliegues solo andan con el Docker de esta máquina, no con contextos remotos.
- nginx: solo el instalado en esta máquina, no en contenedores (ver [nginx](nginx.md)).
- ghcr.io y otros registrys públicos no dejan listar el catálogo: se entra con `g`.
- Docker Hub lista las 300 versiones más nuevas; las demás se piden con `v`.
- Un registry sin https que no sea localhost hay que declararlo en `insecure-registries`
  de Docker para poder bajar o subir.

[← Índice](../README.md)
