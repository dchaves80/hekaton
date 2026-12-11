#!/bin/bash
# Entorno de prueba de nginx: un Debian liviano y un Let's Encrypt de mentira.
#   pruebas/nginx.sh arriba | abajo
set -e; cd "$(dirname "$0")"
abajo() { docker rm -f hkprueba hkpebble >/dev/null 2>&1 || true; docker network rm hkprueba >/dev/null 2>&1 || true; }
case ${1:-} in
  arriba)
    abajo; docker build -q -t hkprueba -f nginx.Dockerfile . >/dev/null; docker network create hkprueba >/dev/null
    docker create --name hkpebble --network hkprueba --network-alias pebble -e PEBBLE_VA_NOSLEEP=1 -e PEBBLE_WFE_NONCEREJECT=0 ghcr.io/letsencrypt/pebble:latest -config /c.json >/dev/null
    chmod 644 letsencrypt.json; docker cp -q letsencrypt.json hkpebble:/c.json; docker start hkpebble >/dev/null
    docker run -d --name hkprueba --hostname prueba --network hkprueba --network-alias uno.test --network-alias www.uno.test --network-alias dos.test \
      -e HEKATON_NO_KEYRING=1 -v "$PWD/../software:/hk:ro" hkprueba sleep infinity >/dev/null
    docker exec -i hkprueba bash <<'F'
printf 'server = https://pebble:14000/dir\nno-verify-ssl = true\n' >/etc/letsencrypt/cli.ini
mkdir -p /var/www/app; echo 'soy uno' >/var/www/app/index.html; rm /etc/nginx/sites-enabled/default
cat >/etc/nginx/sites-available/uno <<'G'
# Mi sitio, hecho a mano
server {
	listen 80;
	listen [::]:80;
	server_name uno.test www.uno.test;
	root /var/www/app;   # la carpeta

	location / {
		try_files $uri /index.html;
	}
}
G
ln -s ../sites-available/uno /etc/nginx/sites-enabled/uno; nginx
F
    echo 'Listo. Para usarlo a mano:  docker exec -it hkprueba bash /hk/hekaton' ;;
  abajo) abajo; docker rmi hkprueba ghcr.io/letsencrypt/pebble:latest >/dev/null 2>&1 || true ;;
  *) echo 'uso: pruebas/nginx.sh arriba | abajo' >&2; exit 2 ;;
esac
