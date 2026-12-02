#!/usr/bin/env bash
# Captura de tela de uma cena RENDERIZADA de verdade (Vulkan/lavapipe sob xvfb).
# Uso:
#   tools/screenshot.sh <res://cena.tscn> <saida.png> [segundos=2] [LARGURAxALTURA=1280x720] [args extras...]
# Args extras (repassados ao DevTools depois de `--`):
#   --shot-frames=N --shot-interval=0.5          sequência: saida_000.png, saida_001.png, ...
#   --shot-payload='{"pending_match": {...}}'    dados para a cena (SceneRouter.payload/GameState/Settings)
#   --qualquer-outro=valor                       fica disponível em DevTools.args
# Exemplos:
#   tools/screenshot.sh res://scenes/boot/boot.tscn /tmp/boot.png 1
#   tools/screenshot.sh res://scenes/match/match.tscn /tmp/m.png 3 1920x1080 --shot-frames=3
#   tools/screenshot.sh res://scenes/match/match.tscn /tmp/m.png 2 "" '--shot-payload={"settings":{"graphics":{"preset":"baixo"}}}'
set -u
if [ $# -lt 2 ]; then
  sed -n '2,13p' "$0"; exit 2
fi
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/opt/godot47}"
SCENE="$1"; OUT="$2"; shift 2
DELAY="2"; RES=""
# Posicionais opcionais (segundos e resolução); o que começar com "--" já é argumento extra.
if [ $# -gt 0 ] && [[ "$1" != --* ]]; then DELAY="${1:-2}"; shift; fi
if [ $# -gt 0 ] && [[ "$1" != --* ]]; then RES="$1"; shift; fi
[ -z "$DELAY" ] && DELAY="2"
[ -z "$RES" ] && RES="1280x720"
case "$OUT" in /*) ;; *) OUT="$(pwd)/$OUT";; esac
mkdir -p "$(dirname "$OUT")"
W="${RES%x*}"; H="${RES#*x}"
# Tempo máximo: atraso + margem generosa (import/compilação de shaders na 1ª vez).
LIMIT=$(awk -v d="$DELAY" 'BEGIN{printf "%d", d + 90}')
LOG="$(mktemp)"
timeout "$LIMIT" xvfb-run -a -s "-screen 0 ${W}x${H}x24" \
  "$GODOT" --path "$ROOT" --resolution "${W}x${H}" --audio-driver Dummy "$SCENE" -- \
  "--shot=$OUT" "--shot-delay=$DELAY" "$@" > "$LOG" 2>&1
rc=$?
grep -E "DevTools|SCRIPT ERROR|^ERROR" "$LOG" | grep -vE "ALSA|PulseAudio" | head -20
if [ $rc -ne 0 ]; then echo "screenshot: godot saiu com código $rc (log: $LOG)"; exit $rc; fi
if ls "${OUT%.*}"*.png >/dev/null 2>&1; then
  rm -f "$LOG"; exit 0
fi
echo "screenshot: nenhuma imagem gerada (log: $LOG)"; exit 1
