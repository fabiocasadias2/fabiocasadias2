#!/usr/bin/env bash
# Verificação dos MODELOS DO DONO (Agente 3E). Para cada assets/jogadores_dono/jogador_N.(glb|gltf|fbx):
#   1. configura a importação para celular (tools/preparar_modelos_dono.gd: texturas ETC2/ASTC + mipmaps, sem
#      animações do arquivo, LODs) e reimporta;
#   2. gera o relatório (ossos achados/faltando e mapeamento, escala/altura, triângulos por LOD, texturas,
#      RAM e tamanho no build) em <saida>/relatorio.md;
#   3. renderiza capturas (xvfb + lavapipe, como tools/screenshot.sh): <saida>/jogador_N.png (repouso, corrida,
#      chute, passe, cabeceio, mergulho de goleiro e 2 comemorações; em cima o placeholder do contrato como
#      referência, embaixo o modelo do dono) e jogador_N_costas.png (número/nome nas costas, uniforme listrado).
# Uso: tools/check_modelos_dono.sh [--dir res://assets/jogadores_dono/] [--saida docs/capturas/modelos_dono]
#                                  [--sem-capturas]
# Teste com os modelos de exemplo: tools/check_modelos_dono.sh --dir res://tests/fixtures/modelos_dono/ \
#                                  --saida docs/capturas/modelos_dono/fixtures
# Sai com código 1 se algum modelo presente falhar (o jogo usaria o placeholder para ele).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/opt/godot47}"
DIR="res://assets/jogadores_dono/"
OUT="docs/capturas/modelos_dono"
SHOTS=1
while [ $# -gt 0 ]; do
  case "$1" in
    --dir) DIR="$2"; shift 2;;
    --saida) OUT="$2"; shift 2;;
    --sem-capturas) SHOTS=0; shift;;
    *) echo "argumento desconhecido: $1"; exit 2;;
  esac
done
case "$OUT" in /*) ;; *) OUT="$ROOT/$OUT";; esac
mkdir -p "$OUT"
LOG="$ROOT/.godot/check_logs"; mkdir -p "$LOG"

echo "== (0) Auto-rig dos modelos sem esqueleto (tools/modelos_dono/processar.py → processados/)"
if [ "$DIR" != "res://assets/jogadores_dono/" ]; then
  echo "  (só na pasta oficial; os fixtures de teste não são processados)"
elif python3 -c "import numpy, scipy, trimesh, pymeshlab, xatlas, igl, numba, PIL" >/dev/null 2>&1; then
  python3 "$ROOT/tools/modelos_dono/processar.py" --dir "$ROOT/${DIR#res://}" 2>&1 | grep -E "^==|OK em|ERRO|^PROCESSAR" | sed 's/^/  /'
else
  echo "  libs Python ausentes (pip install numpy scipy trimesh pymeshlab xatlas libigl numba pillow embreex):"
  echo "  usando o que já está em processados/"
fi

echo "== (1) Configurando a importação ($DIR)"
"$GODOT" --headless --path "$ROOT" -s res://tools/preparar_modelos_dono.gd -- "--dir=$DIR" 2>&1 | grep -E "PREPARAR|configurado"
timeout 600 "$GODOT" --headless --path "$ROOT" --import > "$LOG/modelos_dono_import.log" 2>&1
grep -E "^ERROR|SCRIPT ERROR" "$LOG/modelos_dono_import.log" | head -20

echo "== (2) Relatório"
timeout 300 "$GODOT" --headless --path "$ROOT" -s res://tools/relatorio_modelos_dono.gd -- "--dir=$DIR" \
  "--out=$OUT/relatorio.md" > "$LOG/modelos_dono_relatorio.log" 2>&1
grep -E "^## |ERRO|Ossos faltando|Altura final|Triângulos por LOD|RAM estimada|Tamanho no build|^  - " "$OUT/relatorio.md" | sed 's/^/  /'
SUM=$(grep "RELATORIO:" "$LOG/modelos_dono_relatorio.log")
echo "  $SUM  (completo em $OUT/relatorio.md)"

if [ $SHOTS -eq 1 ]; then
  echo "== (3) Capturas"
  for N in 1 2 3 4 5; do
    PREFIX="${DIR#res://}"
    FOUND=0
    for E in glb gltf fbx; do [ -e "$ROOT/${PREFIX}jogador_$N.$E" ] && FOUND=1; done
    [ -e "$ROOT/${PREFIX}processados/jogador_$N.glb" ] && FOUND=1
    if [ $FOUND -eq 1 ]; then
      "$ROOT/tools/screenshot.sh" res://scenes/dev/modelos_dono_preview.tscn "$OUT/jogador_$N.png" 6 1920x1080 \
        "--modelo=$N" "--dir=$DIR"
      "$ROOT/tools/screenshot.sh" res://scenes/dev/modelos_dono_preview.tscn "$OUT/jogador_${N}_costas.png" 6 1920x1080 \
        "--modelo=$N" "--dir=$DIR" --view=back --kit=listras --so-dono
    fi
  done
fi
if echo "$SUM" | grep -qE " [1-9][0-9]* com erro"; then
  echo "MODELOS DO DONO: há modelo com ERRO (veja o relatório)"; exit 1
fi
echo "MODELOS DO DONO: OK"
