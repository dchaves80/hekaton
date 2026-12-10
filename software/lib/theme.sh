# shellcheck shell=bash
# HEKATON - paleta NODLAN y logo

ESC=$'\e'; X="${ESC}[0m"; B="${ESC}[1m"
US=$'\x1f'            # separador de campos (nunca aparece en la salida de docker)

TRUECOLOR=0
case "${COLORTERM:-}:${TERM:-}" in
  truecolor:*|24bit:*|*kitty*|*ghostty*|*alacritty*|*:foot*|*direct*) TRUECOLOR=1 ;;
esac

# rgb VAR r g b [48=fondo]
rgb() {
  local k=${5:-38}
  if ((TRUECOLOR)); then printf -v "$1" '\e[%d;2;%d;%d;%dm' "$k" "$2" "$3" "$4"
  else printf -v "$1" '\e[%d;5;%dm' "$k" \
    $((16 + 36*(($2*5+127)/255) + 6*(($3*5+127)/255) + (($4*5+127)/255)))
  fi
}

rgb RED   255   0  64      # rojo NODLAN
rgb RED2  150   0  42      # rojo apagado (marcos)
rgb RED3   90  12  34      # rojo casi extinguido (decoración)
rgb CYA     0 240 255      # cian de selección
rgb CYA2    0 140 160
rgb YEL   252 238  10      # amarillo arasaka
rgb MAG   255  42 157
rgb TXT   232 214 220
rgb DIM   140 104 116
rgb ARMC 200   0  52      # brazos del titán en reposo
rgb WHT   255 255 255
rgb BGSEL  52   0  18 48
rgb BGBOX  14   1   6 48

# Degradados del logo, una entrada por fila
LOGO_A=(); LOGO_B=()
for _i in 0 1 2 3 4 5; do
  rgb _c 255 $((_i*8)) $((40 + _i*24)); LOGO_A+=("$_c")
  rgb _c $((_i*14)) $((240 - _i*26)) 255; LOGO_B+=("$_c")
done
unset _i _c

LOGO_HEKA=(
'██╗  ██╗███████╗██╗  ██╗ █████╗ '
'██║  ██║██╔════╝██║ ██╔╝██╔══██╗'
'███████║█████╗  █████╔╝ ███████║'
'██╔══██║██╔══╝  ██╔═██╗ ██╔══██║'
'██║  ██║███████╗██║  ██╗██║  ██║'
'╚═╝  ╚═╝╚══════╝╚═╝  ╚═╝╚═╝  ╚═╝')
LOGO_TON=(
'████████╗ ██████╗ ███╗   ██╗'
'╚══██╔══╝██╔═══██╗████╗  ██║'
'   ██║   ██║   ██║██╔██╗ ██║'
'   ██║   ██║   ██║██║╚██╗██║'
'   ██║   ╚██████╔╝██║ ╚████║'
'   ╚═╝    ╚═════╝ ╚═╝  ╚═══╝')

SPIN_FRAMES=('█░░░░░' '██░░░░' '███░░░' '░███░░' '░░███░' '░░░███' '░░░░██' '░░░░░█')
SPARK=(▁ ▂ ▃ ▄ ▅ ▆ ▇ █)
