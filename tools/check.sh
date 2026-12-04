#!/usr/bin/env bash
# Validação completa do projeto (rodar antes de cada commit):
#   (a) importa recursos   (b) parse de todos os .gd/.tscn/.tres   (c) smoke test com autoloads
#   (d) varre a saída procurando erros. Sai com código != 0 se algo falhar.
# Uso: tools/check.sh            (do diretório do projeto ou de qualquer lugar)
#      SMOKE_ONLY=res://scenes/match tools/check.sh   (smoke só das cenas com esse prefixo)
#      GODOT=/caminho/godot tools/check.sh
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/opt/godot47}"
LOG_DIR="${ROOT}/.godot/check_logs"
mkdir -p "$LOG_DIR"
FAIL=0
START=$(date +%s)

# Padrões de erro e ruído conhecido do ambiente (áudio sem placa de som, etc.)
ERR_PATTERN='SCRIPT ERROR|Parse Error|^ERROR:|^ *ERROR:|USER ERROR|SMOKE_FAIL|PARSE_FAIL'
IGNORE_PATTERN='ALSA|alsa|PulseAudio|pulseaudio|AudioDriver|audio driver|Dummy audio'

scan_log() { # $1 = nome da etapa, $2 = arquivo de log
  local hits
  hits=$(grep -E "$ERR_PATTERN" "$2" | grep -vE "$IGNORE_PATTERN" || true)
  if [ -n "$hits" ]; then
    echo "  !! erros encontrados em '$1':"
    # mostra cada erro com 2 linhas de contexto (local/backtrace)
    grep -nE -A2 "$ERR_PATTERN" "$2" | grep -vE "$IGNORE_PATTERN" | head -60 | sed 's/^/     /'
    FAIL=1
  fi
}

step() { echo; echo "== $1"; }

step "(a) Importando recursos"
# modelos do dono SEM esqueleto (ex.: Meshy AI): auto-rig offline em assets/jogadores_dono/processados/ (Agente 3F).
# Só reprocessa o que mudou (hash do arquivo + jogador_N.json + código); sem as libs Python, usa o que já está no git.
if [ -d "$ROOT/assets/jogadores_dono" ]; then
  if python3 -c "import numpy, scipy, trimesh, pymeshlab, xatlas, igl, numba, PIL" >/dev/null 2>&1; then
    python3 "$ROOT/tools/modelos_dono/processar.py" > "$LOG_DIR/processar.log" 2>&1 || { echo "  !! processar.py falhou"; FAIL=1; }
    grep -E "^PROCESSAR|ERRO" "$LOG_DIR/processar.log" | sed 's/^/  /'
  else
    echo "  (tools/modelos_dono: libs Python ausentes — usando assets/jogadores_dono/processados/ do git)"
  fi
fi
# modelos do dono (assets/jogadores_dono): ajusta os .import (ETC2/ASTC, sem animações do arquivo) antes de importar
if ls "$ROOT"/assets/jogadores_dono/jogador_*.import "$ROOT"/assets/jogadores_dono/processados/jogador_*.import >/dev/null 2>&1; then
  timeout 120 "$GODOT" --headless --path "$ROOT" -s res://tools/preparar_modelos_dono.gd > "$LOG_DIR/preparar.log" 2>&1
  grep -E "^PREPARAR" "$LOG_DIR/preparar.log" | sed 's/^/  /'
fi
timeout 300 "$GODOT" --headless --path "$ROOT" --import > "$LOG_DIR/import.log" 2>&1
rc=$?
if [ $rc -ne 0 ]; then echo "  !! import saiu com código $rc"; FAIL=1; fi
scan_log "import" "$LOG_DIR/import.log"
echo "  ok ($(wc -l < "$LOG_DIR/import.log") linhas de log)"

step "(b) Parse de todos os scripts e cenas"
timeout 180 "$GODOT" --headless --path "$ROOT" -s res://tests/parse_all.gd > "$LOG_DIR/parse.log" 2>&1
rc=$?
grep -E "PARSE_RESULT" "$LOG_DIR/parse.log" | sed 's/^/  /'
if [ $rc -ne 0 ] || ! grep -q "PARSE_RESULT: OK" "$LOG_DIR/parse.log"; then echo "  !! parse falhou (código $rc)"; FAIL=1; fi
scan_log "parse" "$LOG_DIR/parse.log"

step "(c) Smoke test (testes unitários + todas as cenas de scenes/)"
EXTRA=()
if [ -n "${SMOKE_ONLY:-}" ]; then EXTRA=(-- "--smoke-only=${SMOKE_ONLY}"); fi
timeout 600 "$GODOT" --headless --path "$ROOT" res://tests/smoke_test.tscn "${EXTRA[@]}" > "$LOG_DIR/smoke.log" 2>&1
rc=$?
grep -E "^  |^==|SMOKE_RESULT" "$LOG_DIR/smoke.log" | sed 's/^/  /'
if [ $rc -ne 0 ] || ! grep -q "SMOKE_RESULT: OK" "$LOG_DIR/smoke.log"; then echo "  !! smoke falhou (código $rc)"; FAIL=1; fi
scan_log "smoke" "$LOG_DIR/smoke.log"
if grep -q "leaked at exit" "$LOG_DIR/smoke.log"; then
  echo "  (aviso) objetos vazados ao sair — rode com --verbose para detalhes (não reprova o check)"
fi

END=$(date +%s)
echo
if [ $FAIL -eq 0 ]; then
  echo "CHECK OK ($((END-START)) s) — logs em .godot/check_logs/"
  exit 0
else
  echo "CHECK FALHOU ($((END-START)) s) — veja .godot/check_logs/*.log"
  exit 1
fi
