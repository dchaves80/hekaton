# Maneja Hekaton por teclado dentro de un contenedor, con tmux. Se usa con:  . pruebas/tui.sh
#   A abre · T teclas… · TL texto · P pantalla · B cuadro abierto · M aviso de abajo
# C contenedor · U usuario (ana pide clave de sudo: ana) · LG idioma · X e Y tamaño
C=${C:-hkprueba} U=${U:-root}
T() { local k; for k; do docker exec -u $U $C tmux send-keys -t h "$k"; sleep ${D:-0.5}; done; }
TL() { docker exec -u $U $C tmux send-keys -t h -l "$1"; sleep 0.4; }
P() { docker exec -u $U $C tmux capture-pane -t h -p | sed 's/ *$//' | grep -v '^$' | head -${1:-60}; }
A() { docker exec -u $U $C tmux kill-server 2>/dev/null; docker exec -u $U -w /tmp $C tmux new-session -d -s h -x ${X:-150} -y ${Y:-42} "bash /hk/hekaton --lang ${LG:-es} --sin-efectos 2>/tmp/err.$U; echo FIN; sleep 999"; sleep 2; }
B() { P | grep -E '┃|┫'; }
M() { P | grep -E '^ (✓|✗|»)'; }
