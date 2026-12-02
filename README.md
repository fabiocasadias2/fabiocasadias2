# Rumo ao Estrelato

Jogo de futebol 3D feito em **Godot 4.7** (renderer **Mobile**), pensado primeiro para
**celulares Android** e também jogável com **controle** e **teclado/mouse**.

- **Carreira de Jogador**: do campinho de terra na infância, passando pela base, até o estrelato
  (treinos, confiança do técnico, seleção, Copa do Mundo, transferências).
- **Carreira de Técnico**: metas da diretoria, elenco, tática, mercado e demissões.
- **Partida Rápida** e **Treinos** (falta, pênalti, finalização, passe, drible, goleiro).
- Câmera padrão em **primeira pessoa**, com modo **anti-enjoo**, e outros modos (TV, terceira pessoa...).
- Tudo é **gerado por código** (modelos low-poly, animações procedurais, sons sintetizados) —
  APK pequeno e sem assets de terceiros. Times são **genéricos inspirados** nos reais.

## Como abrir

1. Instale o **Godot 4.7** (versão padrão, não a .NET).
2. No Project Manager, **Importar** → selecione `project.godot` desta pasta.
3. Rode com **F5** (cena inicial: `scenes/boot/boot.tscn`).

Linha de comando:

```bash
/opt/godot47 --path .                    # roda o jogo
/opt/godot47 --path . res://scenes/match/match.tscn   # roda uma cena específica
```

## Controles padrão

| Ação | Teclado/mouse | Controle (Xbox) |
|------|---------------|-----------------|
| Mover | WASD / setas | LS |
| Câmera | mouse (capturado na partida) | RS |
| Correr | Shift | RT |
| Passe | Espaço / botão direito | A |
| Chute (segure p/ força) | F / botão esquerdo | B |
| Passe em profundidade | E | Y |
| Cruzamento / lançamento | Q | X |
| Drible (escolha com 1–0) | R | RB (+ RS escolhe o drible) |
| Trocar jogador / pedir bola | Tab / T | LB |
| Desarme / carrinho | X / C | B / X (sem bola) |
| Pressionar / conter | Z / Ctrl | A / LT |
| Pausa / câmera | Esc / V | Start / Back |

No celular, o HUD de toque (joystick virtual + botões) alimenta o mesmo `InputHub`.

## Estrutura

```
project.godot, icon.svg
data/            JSON do mundo do futebol (países, ligas, times...)
scenes/          boot/, menus/, match/, career/, cutscenes/, training/, stadiums/
scripts/
  autoload/      Settings, GameData, GameState, SaveSystem, SceneRouter, InputHub, AudioManager, DevTools
  core/          RngUtil, Consts, JsonUtil, MaterialCache
  boot/          splash e desenhos do logo
  ...            data/, models/, anim/, match/, ai/, camera/, ui/, career/, audio/
tests/           parse_all.gd, smoke_test.tscn, test_*.gd
tools/           check.sh, screenshot.sh, gen_input_map.gd
docs/            ARQUITETURA.md (contrato entre módulos), HANDOFF.md (registro de entregas)
```

Leia `docs/ARQUITETURA.md` antes de mexer no código.

## Testes e validação

```bash
tools/check.sh
```
Importa os recursos, faz parse de todos os scripts/cenas, roda os testes unitários
(`tests/test_*.gd`) e instancia cada cena de `scenes/` por alguns frames. Sai com erro se aparecer
qualquer `SCRIPT ERROR`/`ERROR:`. Logs em `.godot/check_logs/`.

Capturas de tela (renderização real sob xvfb):
```bash
tools/screenshot.sh res://scenes/menus/main_menu.tscn /tmp/menu.png 2
tools/screenshot.sh res://scenes/match/match.tscn /tmp/partida.png 3 1920x1080 --shot-frames=3
```

Para alterar o mapeamento de teclas padrão, edite `tools/gen_input_map.gd` e rode:
```bash
/opt/godot47 --headless --path . -s res://tools/gen_input_map.gd
```
