#!/usr/bin/env bash
# Capturas da PARTIDA pelo tempo de SIMULAÇÃO (independe do tempo de carregamento) — Agente 5.
# Uso: tools/match_capture.sh <prefixo_saida> <segundos_sim> <N> <intervalo_sim> [args extras...]
#   args extras: --scenario=corner|penalty|free_kick|throw_in|goal_kick|offside|goal|cross|shot|save|shootout|handball
#                --skip-entrance  (pula a entrada dos times — capturas de cenário)
#                --cam=tv|dinamica|terceira_pessoa|primeira_pessoa|atras_do_jogador|aerea  --bot  --perf
#                '--shot-payload={"pending_match":{...},"settings":{...}}'
# Saída: <prefixo>_000.png, _001.png ... (1280x720). Ex.:
#   tools/match_capture.sh /tmp/c 6 4 0.4 --scenario=corner --cam=tv
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/opt/godot47}"
OUT="$1"; AT="$2"; N="$3"; DT="$4"; shift 4
case "$OUT" in /*) ;; *) OUT="$(pwd)/$OUT";; esac
mkdir -p "$(dirname "$OUT")"
LIMIT=$(awk -v a="$AT" -v n="$N" -v d="$DT" 'BEGIN{printf "%d", a + n * d + 120}')
LOG="$(mktemp)"
timeout "$LIMIT" xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --path "$ROOT" --resolution 1280x720 \
  --audio-driver Dummy res://scenes/match/match.tscn -- "--match-shot=$OUT" "--at=$AT" "--n=$N" "--dt=$DT" "$@" > "$LOG" 2>&1
grep -E "SCRIPT ERROR|^ERROR|PERF" "$LOG" | grep -vE "ALSA|PulseAudio" | tail -8
ls "${OUT}"_*.png >/dev/null 2>&1 && { rm -f "$LOG"; exit 0; }
echo "match_capture: nenhuma imagem (log: $LOG)"; exit 1
