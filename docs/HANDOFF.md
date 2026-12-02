# HANDOFF — registro entre agentes

Cada agente especialista adiciona, ao terminar, uma seção no FINAL deste arquivo:

```
## [Nº] Agente <área> — <data>
### Entregue
### APIs / arquivos principais
### Como testar
### Pendências / avisos para os próximos agentes
```

Ordem planejada dos agentes (um por vez):
1. Core / Arquitetura (projeto, autoloads, entrada, salvamento, roteamento de cenas, ferramentas de teste)
2. Dados do Mundo do Futebol (países, ligas, times genéricos, competições, elencos, atributos, características, simulação)
3. Modelador 3D (jogadores, cabelos, rostos, chuteiras, uniformes, bola, gols, campos, estádios, torcida, várzea)
4. Animador (animações procedurais de jogo, goleiro, dribles, comemorações, cutscenes)
5. Gameplay & IA (motor da partida, regras, árbitro, IA tática, controle humano, dribles)
6. Câmera & Conforto (primeira pessoa, goleiro, anti-enjoo, outros modos, cinemáticas)
7. UI/UX (menus, configurações gráficas, HUD mobile, HUD controle)
8. Carreira de Jogador (filme da infância, base, contrato, apresentação, treinos, evolução, técnico, seleção)
9. Carreira de Técnico (metas, contratos, transferências, demissão)
10. Áudio (sons sintetizados: apito, chute, torcida, cânticos, menus)
11. QA / Otimização / Build (testes de ponta a ponta, desempenho mobile, builds de teste)

---

## [1] Agente Core / Arquitetura — 2026-12-02
### Entregue
- `project.godot`: nome, renderer Mobile (`rendering_method` e `.mobile`), ETC2/ASTC, 1280x720 com stretch
  `canvas_items`/`expand`, `sensor_landscape`, emular toque pelo mouse + mouse pelo toque, física 60 Hz,
  os 7 autoloads do contrato + `DevTools`, InputMap completo (teclado + mouse + controle Xbox). Main scene = boot.
  `icon.svg` (escudo dourado, estrela e bola).
- Autoloads completos: `Settings`, `GameState`, `SaveSystem`, `SceneRouter`, `InputHub`, `AudioManager` (esqueleto
  funcional com sons sintetizados), `GameData` (versão mínima — ver avisos), `DevTools`.
- `scripts/core/`: `RngUtil`, `Consts`, `JsonUtil`, `MaterialCache` (todos `class_name`, estáticos).
- `scripts/audio/sfx_synth.gd` (`SfxSynth`): geradores de AudioStreamWAV (clique, dois tons, apito, chute, torcida em loop).
- Cenas: `scenes/boot/boot.tscn` (splash desenhado em código: `LogoEmblem` + `PitchBackdrop` em `scripts/boot/`),
  `scenes/menus/main_menu.tscn` (menu PROVISÓRIO funcional, `scripts/ui/main_menu.gd`),
  `scenes/match/match.tscn` (PLACEHOLDER seguro, `scripts/match/match.gd`).
- Ferramentas: `tools/check.sh`, `tools/screenshot.sh`, `tools/gen_input_map.gd`. Testes: `tests/parse_all.gd`,
  `tests/smoke_test.tscn/.gd`, `tests/smoke_logger.gd`, `tests/test_core.gd` (81 asserções), `tests/smoke_payloads.json`.
- `data/` mínimo de exemplo (2 países, 1 liga cada, 4 times cada). `.gitignore`, `README.md`.

### APIs / arquivos principais
- **Settings** (`user://settings.cfg`): `get_value/set_value/save/load_from_disk/apply_graphics/reset_to_defaults`,
  sinal `changed(section,key)`, `graphics_applied`. Seções como Dictionary: `Settings.camera.fov`,
  **`Settings.match_settings`** (seção "match"). `set_value("graphics","preset","baixo")` aplica o preset
  (baixo/medio/alto/ultra); mudar uma chave gráfica avulsa => `preset = "personalizado"`.
  `apply_graphics()` aplica de verdade: `scaling_3d_scale`, `msaa_3d`, FXAA, `mesh_lod_threshold` (lod_bias),
  atlas de sombra direcional (1024/2048), `Engine.max_fps`, vsync. Padrão: "medio" no celular, "alto" no desktop.
  `Settings.configure_light(sol)` — TODA DirectionalLight3D deve passar por aqui (liga/desliga sombra, splits,
  distância; entra no grupo "sun" e é reconfigurada quando o preset muda). `Settings.configure_environment(env)` —
  glow/ajuste de cor conforme `post_fx`, desliga SSAO/SSR/SDFGI. Chaves extras: `controls/deadzone`, `controls/charge_time`.
  `Settings.is_mobile`.
- **GameState**: `mode`, `pending_match`, `last_match_result`, `career`, `return_scene`, `session` (dados livres, não salvos);
  `build_match_config(home_id, away_id, overrides)` (MatchConfig completo com defaults do Settings; elencos vazios
  => o motor/Dados devem gerar), `GameState.empty_match_result()` (estático, todas as chaves do MatchResult),
  `finish_match(result)` (completa chaves, calcula vencedor, emite `match_finished`), `notify_career_changed(autosave)`,
  `is_career()`, `to_dict()/from_dict()`. Constantes `MAIN_MENU`, `MATCH_SCENE`.
- **SaveSystem**: `save_career(slot)`, `load_career(slot)`, `list_slots()` (slots 1..5 com `summary`), `delete_slot`,
  `autosave()` (slot atual, ou slot 0 de emergência), `first_free_slot()`, `read_slot()`, `current_slot`.
  Autosave automático após `GameState.match_finished` em modo carreira. `SAVE_VERSION = 2` com migração v1→v2
  (`_migrate`); para nova versão adicione um passo no `match` de `_migrate`. Coloque em `career["summary"]` um texto
  curto para a lista de slots.
- **SceneRouter** (CanvasLayer 128): `goto(path, payload)`, `payload`, `scene_exists(path)`, `goto_main_menu()`,
  `reload_current()`, `quit_game()`, sinais `transition_started/scene_changed/transition_failed`. Fade preto +
  tela "CARREGANDO" com barra (ResourceLoader threaded) e dicas. Cena inexistente => aviso, não quebra.
- **InputHub**: exatamente a API da seção 2 (`move`, `look` em radianos/frame, `is_pressed/just_pressed/just_released/
  charge/hold_time`, `skill_gesture`, `active_scheme`, `set_virtual_move/press_virtual/release_virtual/add_virtual_look/
  set_skill_gesture/release_all_virtual`). Extras: `set_mouse_look(bool)`, `vibrate(fraco, forte, s)`,
  `gameplay_enabled` (false zera tudo — use em pausa/cutscene), sinais `scheme_changed`, `skill_gesture_changed`,
  `action_pressed/released`. `just_pressed` funciona em `_process` E em `_physics_process` (estados separados);
  toques virtuais rapidíssimos (press+release no mesmo frame) não se perdem. Leia a força do chute com
  `charge("shoot")` no frame do `just_released("shoot")`. Drible: teclas 1–0 no teclado; no controle segure RB e
  aponte o RS (8 direções). Esquema forçado via `Settings controls/scheme` ("auto" = detecção pelo último dispositivo;
  eventos emulados toque<->mouse são ignorados na detecção).
- **AudioManager**: barramentos Master/Music/SFX/Crowd/Commentary (criados em código), volumes ligados ao Settings,
  `play_sfx(nome, posição := Vector3.INF, volume_db, pitch)`, `play_ui(nome)`, `play_commentary`, `play_music/stop_music`,
  `set_crowd_intensity(0..1)`, `register_sound(nome, stream, volume_db, bus)`, `has_sound`, `sound_names()`,
  `prepare_quit()`. Sons já registrados: `ui_click, ui_confirm, ui_back, whistle_short, whistle_long, whistle_end, kick, crowd_loop`.
- **MaterialCache** (`scripts/core/material_cache.gd`): `color(c, rough, metal)`, `unshaded(c, dupla_face)`, `emissive(c, energia)`,
  `transparent(c, sem_luz, dupla_face)`, `vertex_color()`, `textured(tex, tint)`, `from_params({...})`, `make_unique(mat)`,
  `count()`, `clear()`. **Os materiais são compartilhados — não modifique; use make_unique se precisar.** Prefira
  `vertex_color()` + cores por vértice (SurfaceTool.set_color) para modelos com várias cores (1 material só).
- **RngUtil**: `make(seed_texto)`, `derive(seed, sub)`, `hash32/hash_seed` (FNV-1a estável), `pick`, `weighted_pick`,
  `shuffled`, `chance`, `normal_int`, `short_id`. **Consts**: medidas do campo (seção 4), bola, posições, atributos,
  dribles, modos de câmera, dificuldades, formações (`formation_slots("4-3-3")` → [{role, pos: Vector2(x,z)}] para quem
  ataca +X; +Z = direita de quem olha +X; `mirror_x()` para o outro time), helpers `in_penalty_area`, `penalty_spot`.
  **JsonUtil**: `load_file`, `parse`, `save_file` (atômico), `to_json_safe`, `normalize_numbers` (floats inteiros → int),
  `get_at(dados, "a/b/0")`, `color("#hex")`, `deep_copy`.
- **GameData** (mínimo): `countries()`, `get_country/get_league/get_team/get_competition/get_trait(id)`,
  `leagues_in_country(id)` (ordenado por tier), `teams_in_league(id)` (ordem de `leagues.json/teams`, ou por `league_id`),
  `teams_in_country`, `all_teams/all_leagues/competitions/get_traits`, `team_colors(id)` → Colors, `reload()`, `is_loaded()`.
  Lê `data/countries.json, leagues.json, teams.json, competitions.json, traits.json` (os ausentes ficam vazios).
- **DevTools** (autoload extra, inativo sem argumentos): `--shot`, `--shot-delay`, `--shot-frames`, `--shot-interval`,
  `--shot-payload=<json>` (chaves `mode, pending_match, career, return_scene, session` vão para o GameState;
  `settings: {secao:{chave:valor}}` aplica no Settings; o JSON todo vira `SceneRouter.payload`), `--quit-after-secs`.
  `DevTools.args` guarda quaisquer outros `--chave=valor`. `DevTools.apply_payload(dict)`.

### Como testar
- `tools/check.sh` (~10 s hoje): (a) import, (b) `tests/parse_all.gd` carrega todo .gd/.tscn/.tres,
  (c) `tests/smoke_test.tscn` roda como cena principal (autoloads ativos): testes unitários `tests/test_core.gd` +
  QUALQUER `tests/test_*.gd` que tenha `func run(host: Node) -> Array[String]` (pode usar `await`; retorne a lista de
  falhas), depois instancia CADA `.tscn` de `scenes/` por 40 frames (≥0,4 s) e conta erros por cena com um `Logger`;
  por fim testa uma transição real do SceneRouter. (d) grep de `SCRIPT ERROR|Parse Error|ERROR:` (ignora ALSA/áudio).
  `SMOKE_ONLY=res://scenes/match tools/check.sh` restringe o smoke. Logs: `.godot/check_logs/`.
  - Durante o smoke a navegação do SceneRouter fica bloqueada, saves vão para `user://test_tmp/`.
  - Cena que precisa de dados: adicione em `tests/smoke_payloads.json` → `{"res://scenes/x.tscn": {"mode": "...", "career": {...}}}`.
  - Erros de runtime nas cenas (ex.: índice fora do array) REPROVAM o check — corrija, não esconda.
- `tools/screenshot.sh <res://cena.tscn> <saida.png> [seg=2] [LxA=1280x720] [--shot-frames=N] [--shot-payload='{...}']`.
  Ex.: `tools/screenshot.sh res://scenes/match/match.tscn /tmp/m.png 3 "" '--shot-payload={"settings":{"graphics":{"preset":"baixo"}}}'`
  (use `""` na resolução para manter a padrão e passar args extras). Depois OLHE o PNG com Read.
- InputMap: edite a tabela em `tools/gen_input_map.gd` e rode `/opt/godot47 --headless --path . -s res://tools/gen_input_map.gd`.

### Pendências / avisos para os próximos agentes
- **Dados**: `GameData` e `data/*.json` são MÍNIMOS (2 países BRA/ARG, ligas `BRA_1`/`ARG_1`, 4 times cada, ids tipo
  `BRA_RNC`). Substitua/expanda à vontade mantendo a API pública acima (pode reescrever o arquivo). Os testes do core
  só exigem ≥2 países, uma liga com ≥2 times e `get_team` funcionando.
- **Gameplay**: `scripts/match/match.gd` é placeholder — substitua tudo mantendo o nó raiz `Match`, os sinais do
  contrato e a saída via `GameState.finish_match(result)` + `SceneRouter.goto(GameState.return_scene)`. Se
  `pending_match` vier vazio (smoke test/atalho do menu), monte um com `GameState.build_match_config(...)`.
  Durante a partida chame `InputHub.set_mouse_look(true)` (e false na pausa/saída).
- **UI**: o menu principal é provisório; ele consulta as rotas `scenes/menus/player_creation.tscn`,
  `scenes/menus/manager_setup.tscn`, `scenes/menus/quick_match.tscn`, `scenes/training/training_menu.tscn`,
  `scenes/menus/settings_menu.tscn` (tabela `ROUTES` em `scripts/ui/main_menu.gd`) e mostra "Em desenvolvimento" se não
  existirem. Sem a tela de partida rápida, o botão abre a partida direto com os 2 primeiros times. `LogoEmblem` e
  `PitchBackdrop` (scripts/boot) podem ser reaproveitados. Botões do mouse também são ações (esq.=chute, dir.=passe):
  na partida, ignore ações de jogo enquanto um menu/pausa estiver aberto (`InputHub.gameplay_enabled = false`).
- **Áudio**: substitua/registre sons com `AudioManager.register_sound` (mesmos nomes sobrescrevem). Base de síntese em `SfxSynth`.
- **Saída do jogo**: use `SceneRouter.quit_game()` (para o áudio antes; `get_tree().quit()` direto vaza playbacks).
  O fechamento da janela já passa por ele (`auto_accept_quit = false`).
- **Sombras**: o filtro soft LOW de sombra direcional deixou o gramado todo escuro no renderer Mobile/lavapipe;
  o preset usa HARD (nível 1) e SOFT_VERY_LOW (nível 2). Mantenha toda DirectionalLight3D via `Settings.configure_light`.
- **Ambiente de captura**: o container não tinha driver Vulkan; instalei `mesa-vulkan-drivers` (lavapipe). Sem ele o
  Godot cai para OpenGL 3 (as capturas funcionam, só a aparência difere um pouco). Se faltar:
  `apt-get install -y mesa-vulkan-drivers`.
- `ProjectSettings.save()` (editor ou gen_input_map) remove valores iguais ao padrão; o gen_input_map reinsere os que
  queremos explícitos (rendering_method.mobile, física 60 Hz, emulate_mouse_from_touch, vsync).
