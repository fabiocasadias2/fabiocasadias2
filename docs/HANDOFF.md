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

## [2] Agente Dados do Mundo do Futebol — 2026-12-02
### Entregue
- `data/countries.json` — 55 países: os 20 do contrato com liga (`has_league: true`) + 35 só seleções. Campos:
  `id, name, adjective, confederation (CONMEBOL/CONCACAF/UEFA/AFC/CAF), continent, flag_colors[3], name_pool,
  name_pools[{pool, weight}] (mistura étnica realista: ex. França fr/af_fr/ar_magreb), national_team_rating, skin (opcional, pesos 0–9)`.
- `data/names/*.json` — 22 pools de nomes/sobrenomes (pt_br, pt_pt, es_es, es_rio, es_latam, en, it, de, fr, nl, ja, ko,
  ar_golfo, ar_magreb, ng, af_fr, af_sul, balcas, nordico, eslavo, tr, fa) com apelidos brasileiros (display_name).
- `data/leagues.json` (22 ligas) + `data/teams.json` (439 times, todos genéricos evocativos, estádios sem nomes de
  pessoas/marcas). Formatos: BRA_1/BRA_2 20+20 (4 sobem/4 descem), ENG_1 20 + ENG_2 24 (3 descem; 2 diretos + playoff
  3º–6º), ESP/ITA 20, GER/FRA/POR/NED 18, BEL 16 + playoff do título (pontos pela metade), ARG 28 em 2 zonas + mata-mata,
  MEX 18 Apertura/Clausura + liguilla (8, ida/volta), USA 28 em 2 conferências + playoffs, JPN 18, KOR 12 (3 turnos),
  KSA 18, MAR 16, NGA 18, URU 16, COL 20 (Apertura/Clausura + finais), CHI 16. Times sem liga: clubes só de estaduais.
  Cada time: `id, name, short, country_id, league_id, city, state (BR), colors{primary,secondary,accent}, kit_pattern,
  rating, prestige, stadium{name,capacity,type}, budget, youth_rating, rival_ids` (clássicos simétricos).
- `data/competitions.json` (51): copas nacionais (Copa do Brasil, FA-like, Copa da Liga etc.), estaduais SP/RJ/MG/RS +
  Copa do Nordeste, supercopas (final única ou final four), Copa Continental da América do Sul (grupos 8×4 + mata-mata
  ida/volta + final única), Copa Sul-Americana de Clubes (grupos + playoffs com 3ºs da principal), Taça dos Campeões da
  Europa (fase de liga suíça 36 times/8 rodadas, playoffs 9º–24º, mata-mata), Taça Europa de Clubes, Supercopa Europeia,
  CONCACAF, Ásia, África, Mundial de Clubes, Eliminatórias (UEFA grupos, CONMEBOL turno/returno, CONCACAF/AFC/CAF) +
  repescagem, **Copa do Mundo com 32 seleções** (8 grupos de 4 + mata-mata; escolhido 32 em vez de 48 porque o mundo tem
  55 seleções — 48 esvaziaria as eliminatórias), Copa América e Eurocopa (anos múltiplos de 4), amistosos nas datas FIFA.
  Cada uma com `stages` (format), `participants` (slots: league/champion/runner_up/qualifier/winners_of/positions...),
  `calendar_window`, `years` (periodicidade).
- `data/traits.json` — 33 características (as 25 do contrato + extras), PT-BR, `modifiers`, `positions`, `starter`,
  `unlockable`, `requirements`.
- Fonte dos JSON: `tools/data_gen/*.py` (`python3 tools/data_gen/gen_world_data.py` regera tudo, determinístico).
- Scripts `scripts/data/` (todos `class_name`, estáticos, determinísticos via RngUtil):
  `Ratings`, `Traits`, `AppearanceIds`, `SquadGenerator`, `SeasonCalendar`, `StageEngine` (Berger, tabela, desempates,
  chaves, sorteio por potes), `CompetitionRunner`, `MatchSimulator`, `Progression`. `GameData` reescrito (API do Core mantida).
- `tests/test_data.gd` (~2670 asserções): JSON/ids/referências, contagens por liga, determinismo, Berger, desempates,
  calendário, simulador calibrado, temporada inteira do mundo (~9 mil jogos), campeões, mata-mata sem empate,
  acesso/rebaixamento, Copa 2026, save/load.

### APIs / arquivos principais
- **GameData** (autoload): tudo do Core + `top_league(cid)`, `teams_in_state(uf)`, `confederations()`,
  `countries_in_confederation(conf)`, `countries_with_leagues()`, `name_pool(id)`, `national_team(cid)` →
  `{id,name,confederation,flag_colors,rating,squad[,coach]}`, `competitions_for_team(team_id)`, `world`,
  `new_world(seed, ano, options)`, `set_world(w)`, `clear_world()`, `has_world()`, sinais `data_loaded`, `world_changed`.
- **CompetitionRunner** (estado = `world`, Dictionary serializável):
  - `create_world(seed, start_year, {start_week, leagues})` (~3,5 s; ~11 mil jogadores; pré-simula a temporada europeia
    em andamento desde julho do ano anterior; começa na semana 0 = janeiro de start_year).
  - Consultas: `current_year/current_week/date_label`, `team_squad(w,tid)`, `get_player`, `team_context(w,id)` (para o
    simulador), `pick_lineup(players, formação)`, `youth_squad`, `team_scouts`, `manager_of`, `national_squad(w,cid)`,
    `is_called_up(w,pid)`, `standings(w, comp, group, stage)`, `top_scorers(w, comp, n)`, `competition_info`,
    `competitions_for_team`, `history(w, def_id)`, `edition_id(w, def_id)`, `player_season_stats(p, ano)`.
  - Calendário do time: `team_fixtures(w, tid, n)`, `next_fixture(w, tid)` → `{ref, date_label, comp_name,
    round_name, stage_name, home, away, home_name, away_name, played, home_goals, ...}`, `fixtures_in_week`, `fixture_info(w, ref)`, `team_results`.
  - Jogo do usuário: `match_config(w, ref, overrides)` → MatchConfig completo (elencos escalados, estádio do mandante,
    nome da competição/fase, prorrogação/pênaltis se decisivo); depois da partida 3D `record_result(w, ref,
    GameState.last_match_result)` (false se já jogado). Jogo decisivo empatado sem pênaltis → disputa decidida aqui.
  - Tempo: `advance_week(w, {track_teams})` simula tudo o que falta na semana e avança → `{played, results, news}`;
    `simulate_weeks(w, n)`, `simulate_until(w, abs_week)`. A virada anual (`yearly_update`) roda sozinha no fim da semana
    27: envelhecimento, evolução/declínio (Progression), aposentadorias, contratos, reposição com jovens da base,
    força dos times; acesso/rebaixamento e vagas continentais são aplicados quando a edição seguinte é criada.
  - Elenco: `add_player(w, p, tid)` (jogador do usuário), `transfer_player`, `remove_player`, `set_user(w, tid, pid)`
    (jogador do usuário não evolui pela IA e é sempre considerado na convocação; `world.nations[cid].force/exclude`).
  - Save: `save_world(w, path)` / `load_world(path)` — binário var_to_bytes + zstd (~2,3 MB, ~1 s). Recomendado guardar em
    `user://saves/world_<slot>.bin` e no JSON do slot só `career`. Se preferir JSON, use `GameData.set_world(dict)` (normaliza números).
- **Formato do world** (chaves principais): `version, seed, start_year, base_year, abs_week, teams{tid:{squad,lineup,bench,
  formation,rating,manager_id,youth,trophies}}, players{pid: PlayerData + stats{ano:{apps,goals,assists,minutes,...}}},
  managers, scouts, nations{cid:{rating,squad,coach_id,force,exclude}}, league_teams{lid:[tids]}, comps{"BRA_1@2027":
  edição com stages/fixtures/scorers}, week_index{abs_week:[refs]}, history{def_id:[{year, season, champion, runner_up,
  final_order, promoted, relegated, titles}]}, injured, user{team_id, player_id}, news[]`. Ref de jogo = `"<edição>|<índice>"`.
- **SeasonCalendar**: semanas absolutas (52/ano, semana 0 = 1ª segunda de janeiro); calendário "anual" (América do Sul,
  EUA, Japão, Coreia) e "europeu" (ago→mai). Datas FIFA semanas 11/23/36/41/46; Copa do Mundo anos %4==2 semanas 23–28;
  Euro/Copa América anos %4==0. `date_label`, `is_world_cup_year`, `season_label`, `runs_in_year`.
- **MatchSimulator.simulate(home_ctx, away_ctx, rng, options)** → MatchResult do contrato + `minutes, lineups,
  injuries, decided_by, shootout`. options: `neutral, knockout, agg_home_before/agg_away_before, user_player_id,
  events ("all"|"key")`. Calibragem medida (5 grandes ligas): 2,68 gols/jogo, mandante 45%, empate 26%.
- **Progression** (carreira de jogador): `training_xp(nota, player, tipo)`, `match_xp(player, min, nota, gols, assist,
  comp_kind, clean_sheet)`, `add_xp`, `attribute_cost` (cresce com o valor), `attribute_cap` (potencial/idade),
  `can_upgrade` → `{ok, cost, reason}`, `upgrade(player, attr)`, `recommended_upgrades`, `auto_spend`, `refresh_derived`
  (overall/valor/salário), `new_trait_unlocks`, `unlock_trait`, `age_decline`, `retirement_chance`, `yearly_update`.
  `TRAINING_FOCUS` mapeia minijogo → atributos. Ritmo: ~10–14 mil XP/temporada ⇒ +2 a +4 de overall/ano jovem.
- **Traits**: `modifier(player, efeito) -> float` (1.0 neutro), `effects_for(player)`, `can_unlock`, `unlock_progress`,
  `unlockable_now`, `add_trait`, `for_position(pos, starters_only)`, `max_traits`. Efeitos em `Traits.EFFECTS`
  (shot_accuracy, dribble_speed, pass_accuracy, stamina_drain (<1 melhor), balance_contact, gk_reach, header_power,
  free_kick_curve, penalty_composure, sprint_speed, agility_turn, ...). O motor da partida deve multiplicar por eles.
- **Ratings**: `overall(attrs, pos)`, `overall_at(player, pos)`, `best_positions`, `market_value`, `wage`,
  `potential_for`, `format_money` ("€ 12,5 mi"), `position_group`, `team_strength`.
- **SquadGenerator**: `generate_squad(team, ano, seed)` (23–28, números únicos, aparência coerente com o país),
  `generate_player(rng, spec)`, `generate_youth(team, ano, n)` (15–19 anos), `generate_national_fillers`, `call_up`,
  `generate_manager`, `generate_scout`, `make_name`, `make_appearance`.

### Ids de aparência para o Modelador (`scripts/data/appearance_ids.gd`, `AppearanceIds`) — implementar EXATAMENTE
- Cortes (16): careca, raspado, militar, moicano, topete, black_power, dreads, trancas_nago, rabo_cavalo, coque_samurai,
  cacheado_curto, liso_longo, franja, undercut, descolorido, ondulado_medio.
- Rostos (12): oval, redondo, quadrado, fino, anguloso, largo, triangular, longo, coracao, maxilar_forte, jovial, marcante.
- Barbas (9): nenhuma, rala, cavanhaque, bigode, barba_curta, barba_cheia, barba_lenhador, costeletas, contorno.
- Sobrancelhas: fina, media, grossa, arqueada, reta. Narizes: pequeno, medio, largo, aquilino, arrebitado, achatado.
- Chuteiras (12, com cor sugerida): classica_preta, velocidade_neon, controle_branca, precisao_azul, forca_vermelha,
  dourada, laranja_fogo, verde_limao, rosa_choque, prata, roxa_galaxia, bicolor_retro.
- `skin_tone` 0–9 (`SKIN_TONES` hex), `HAIR_COLORS`/`EYE_COLORS` (id + hex; `appearance.hair_color` vem em hex e
  `hair_color_id` com o id), `body_build` magro/atletico/forte, acessórios faixa, munhequeira, caneleira_alta,
  luvas_goleiro, tatuagem_braco. `AppearanceIds.default_appearance()` e `is_valid(app)`.
  O `AvatarCatalog` do Modelador pode reexportar essas listas (ex.: `AvatarCatalog.HAIR_STYLES = AppearanceIds.HAIR_STYLES`).

### Como a Carreira usa
1. Novo jogo: `GameData.new_world(seed, 2027)`; criar o jogador com `SquadGenerator.generate_player` (ou da UI) e
   `CompetitionRunner.add_player(world, p, tid)` + `set_user(world, tid, p.id)`.
2. Semana: `next_fixture(world, tid)`; se o usuário joga → `GameState.pending_match = match_config(world, ref)`; ao voltar,
   `record_result(world, ref, GameState.last_match_result)`; aplicar XP com `Progression.match_xp/training_xp/add_xp`;
   depois `advance_week(world, {track_teams:[tid]})` (simula o resto). Base: `youth_squad(world, tid)`.
3. Seleção: `is_called_up(world, pid)` / `national_squad`; jogos da seleção aparecem em `team_fixtures(world, "BRA")`.
4. Salvar: `save_world(world, "user://saves/world_%d.bin" % slot)`.

### Como testar
- `tools/check.sh` (≈25 s; o teste de dados cria o mundo e simula 1 temporada: ~3,5 s + ~8 s headless).

### Pendências / avisos
- Ligas sem segunda divisão (fora BRA/ENG) não têm rebaixamento (tamanho fixo).
- `create_world` leva ~3,5 s no desktop: na UI, mostre a tela de carregamento (pode rodar em Thread — só usa dados
  estáticos e Dictionaries; não toque no world até terminar).
- O simulador lê `Traits.modifier` para artilheiros/assistências/goleiros; o motor 3D deve ler os mesmos efeitos.

## [3] Agente Modelador 3D — 2026-12-02
> **Substituído em grande parte pelo [3B]** (modelo do jogador refeito a partir só do meshy_a, semi-realista). APIs do
> PlayerAvatar/catálogo/CharacterFactory/cenário continuam válidas; o pipeline e os orçamentos atuais estão no [3B].
### Entregue
- **Modelos do dono processados** (`tools/model_pipeline/`, Python: numpy, trimesh, fast-simplification, pymeshlab, scipy,
  rtree, networkx, PIL). Renderizando os .glb descobri: **`meshy_a_37906a.glb` = 15 anos** (menino estilizado, cabeça
  grande, pose A) e **`meshy_b_a36ac5.glb` = 18 anos** (rapaz realista, pé direito sobre a bola, braços ao lado do corpo).
  `build_player.py` faz: girar para frente −Z e normalizar (1,68 m / 1,80 m, pés em Y=0) → decimar para malha de trabalho
  → pesos de skinning (19 ossos, proximidade de segmento + restrição de vizinhos + suavização, máx. 4 influências) →
  **ajuste jovem→adulto** (mapeamento de proporção por osso + pose do arquivo do adulto, projeção iterativa na superfície
  do adulto, pose desfeita pela inversa da matriz LBS; perna direita — que está sobre a bola — trocada pelo espelho da
  esquerda; corpo simetrizado) → **cabeça**: a do adulto (rosto realista), sem o cabelo esculpido (couro cabeludo virou
  elipsoide + relaxamento), suavizada, inclinada 6° (o arquivo tem o queixo levantado) e costurada ao pescoço do corpo;
  a forma jovem da cabeça é o mesmo rosto com proporções do modelo jovem (crânio maior, mandíbula menor) →
  LODs com decimação ponderada (rosto/mãos com mais detalhe) → transferência baricêntrica da forma adulta, campos de
  região, UV, coordenadas do rosto, AO → 16 blend shapes. `build_godot_meshes.gd` grava os `.res`.
  Regerar: `python3 tools/model_pipeline/build_player.py && /opt/godot47 --headless --path . -s res://tools/model_pipeline/build_godot_meshes.gd`
  (~1 min). Os .glb continuam só em `referencias/` (com .gdignore); o cache do pipeline fica em `tools/model_pipeline/_cache/` (ignorado).
- `assets/models/player/body_lod{0,1,2}.res` — ArrayMesh com skin (BONES/WEIGHTS), blend shapes `age_adult, bulk, slim,
  jaw_wide, face_long, face_narrow, chin_point, cheeks_full, cheekbones, brow_ridge, nose_big, nose_wide, nose_hook,
  nose_up, nose_flat, ears_big`, `COLOR=(gola, cintura, AO, cabeça)`, `CUSTOM0=(t do braço, t da perna, couro cabeludo,
  frente do rosto)`, `UV=(x,y) de repouso`, `UV2=coordenadas do rosto (m)`; metadado `rig` com juntas jovem/adulto,
  elipsoides do crânio e alturas.
- `scripts/models/`: `PlayerAvatar`, `AvatarCatalog`, `HairBuilder` (16 cortes), `BootStuds`, `MeshUtil`, `BallBuilder`,
  `GoalBuilder`, `PitchBuilder`, `StadiumBuilder`, `CrowdBuilder`, `CharacterFactory`, `AvatarPreviewRoot`;
  shaders `shaders/body|hair|net|pitch|crowd|stands|ads.gdshader`.
- `scenes/dev/model_showcase.tscn` (+ `scripts/dev/model_showcase.gd`): vistas `referencias, idades, cabelos, rostos,
  barbas, chuteiras, uniformes, outros, rig, rosto, arena_moderna, estadio_classico, estadio_pequeno, varzea, ct_treino,
  noite, torcida, bola_gol` (`tools/screenshot.sh res://scenes/dev/model_showcase.tscn /tmp/x.png 4 "" --view=cabelos`;
  na janela, ←/→ trocam). Capturas finais em `docs/capturas/modelos/*.jpg`.
- `tests/test_models.gd` (~500 asserções): todos os ids do catálogo implementados, combinações de catálogo × 3 LODs,
  nomes/hierarquia dos ossos, pivôs, idade/alturas/blend shapes, LOD, personagens, preview, bola/gol/campos,
  5 estádios × 2 qualidades (orçamentos).

### APIs / arquivos principais
- **PlayerAvatar** (`build(appearance, kit, lod)`): `appearance` do contrato (+ `age` opcional). `set_age(anos)`,
  `set_kit(kit)`, `set_lod(0..2)`, `get_height()`, `triangle_count()`, `estimated_memory_bytes()`,
  `PlayerAvatar.shared_memory_bytes()`. Kit: `{primary, secondary, accent, pattern, number, name, is_goalkeeper,
  captain}` + opcionais `shorts, socks, gloves, sleeve:"long", outfit ("football","suit","casual","referee","child"),
  barefoot, dirt (0..1 sujeira), headband_color, captain_color, shoes_color`.
- **Como animar o rig (Animador)**: `avatar.skeleton` é um `Skeleton3D` com os 19 ossos do contrato
  (`PlayerAvatar.BONES`, pais em `PARENTS`). Todos os ossos têm **base de repouso identidade**: o espaço local de cada
  osso tem os eixos do personagem (+X direita do personagem, +Y cima, −Z frente). Anime só ROTAÇÕES locais:
  `avatar.set_bone_rotation("ThighR", Quaternion(Vector3.RIGHT, 0.9))` levanta a coxa para a frente (rotação + em X leva
  −Y para −Z); joelho dobrando = rotação NEGATIVA em X no `Shin*`; braço: `UpperArmL` em repouso aponta para baixo-fora
  (pose A, ~25° do corpo): rotação em Z (`Vector3.BACK`) abre/fecha, em X leva à frente/trás; cabeça/tronco: Y = virar.
  `reset_pose()` volta ao repouso; `set_hips_offset(v)` move a raiz (agachar/pular). As posições de repouso mudam com a
  idade (`set_age`) — por isso use só rotações (e o offset da raiz), nunca posições absolutas. Para prender objetos
  (bola na mão do goleiro, apito do árbitro) use `get_pivot("HandR")` (BoneAttachment3D). Câmera 1ª pessoa:
  `get_head_transform()` (entre os olhos). `debug_pose()` mostra uma pose de teste.
- **Envelhecimento** (`set_age`): t = (idade−15)/3 → blend shape `age_adult` (0 aos 15, 1 aos 18) + juntas/bind poses do
  Skin interpoladas (o esqueleto cresce junto); 18–25: `bulk` (massa) +0,4, rosto mais anguloso (`cheekbones`, `jaw_wide`);
  `body_build` magro/atletico/forte soma `slim`/`bulk`; 29+: rugas (shader); 32+: grisalho (cabelo, barba, sobrancelha);
  33–40: entradas no cabelo (malha do cabelo com linha mais alta + pintura do couro), intensidade por "gene" estável
  derivado da aparência; < 15 (criança): o jovem mais magro, altura pelo `height_cm`. Altura final = `height_cm`
  (topo do crânio); sem `height_cm`: 1,68 m aos 15 → 1,80 m aos 18.
- **Tingimento**: um `ShaderMaterial` compartilhado por todos os jogadores (cores por **instance uniform**, sem
  duplicar material): pele 0–9, olhos, sobrancelhas (5), boca, barba (8 tipos pintados), cabelo raspado/base pintado no
  couro, camisa (liso, listras verticais/horizontais, faixa diagonal, meio a meio, aros, + terno/casual/árbitro),
  gola/punhos, calção, meião (alto com `caneleira_alta`), chuteira (cor + padrão do modelo), luvas, munhequeira,
  tatuagem. Cabelos = malhas separadas presas ao osso Head (shader próprio, cor por instância).
- **AvatarCatalog**: listas/nomes PT-BR, `FACE_SHAPES`/`NOSE_SHAPES` (pesos de blend shape), `BOOT_STYLES` (cor, detalhe,
  padrão, travas), `KIT_PATTERNS`, `kit_from_team(team, número, nome, goleiro, fora)`, `goalkeeper_kit`,
  `make_preview(app, kit, {focus:"body"|"head"|"boots", size, rotate, age})` → SubViewport (coloque num
  SubViewportContainer) e `update_preview(vp, app, kit)`.
- **CharacterFactory**: `referee(lod)`, `coach(app, tie_hex)`, `scout(app)`, `child(app, shirt_hex, lod, barefoot)`
  (~1,30 m, descalça e suja para a várzea), `fan(cores, seed)`.
- **Cenário**: `StadiumBuilder.build({type, name, capacity, time_of_day, weather, home_colors, away_colors,
  crowd_density}, quality)` → nós `Environment`, `Sun`, `Pitch` (com `GoalHome` em x=−52,5 e `GoalAway` em x=+52,5),
  `Stands`, `Roof`, `Floodlights`, `Scoreboard` (`StadiumBuilder.set_scoreboard_text(stadium, "CASA 1 x 0 VIS")`),
  `Benches` (lado −Z), `AdBoards`, `Tunnel` (lado −Z, x=0), `Crowd` (`CrowdBuilder.Crowd`: `set_excitement(v, hold)`,
  decai sozinho em ~6 s; `set_clap(v)`). Arquibancadas também têm "torcida pintada" (shader) para parecerem cheias.
  `StadiumBuilder.make_environment(tod)` / `make_sun(tod)` para outras cenas (passam por `Settings.configure_*`).
  `PitchBuilder.build({kind:"grama"|"varzea"|"ct_treino", size, goals, flags})`; `GoalBuilder.build({style:"padrao"|
  "madeira"|"treino"})` + `GoalBuilder.shake_net(gol, ponto_local, força)`; `BallBuilder.build(lod, {primary, secondary})`
  (raio 0,11 m).

### Orçamentos medidos (tests/test_models.gd)
- Corpo: LOD0 5.200 tri (2.555 vértices), LOD1 1.800, LOD2 560. Avatar completo (corpo + cabelo + travas + braçadeira),
  pior caso: **7.504 / 2.578 / 872** triângulos. Malhas do corpo compartilhadas (3 LODs, 16 blend shapes) ≈ 1,8 MB;
  por instância ≈ 0,13 MB (buffer de skinning/blend shape) — 22 jogadores + árbitros ≈ 3 MB.
- Estádio (sem torcida, qualidade alta): arena 9,5 mil, clássico 4,9 mil, pequeno 3,1 mil, várzea 2,6 mil, CT 4,5 mil tri.
  Torcida: 2 tri/pessoa, teto 5 mil/10 mil/18 mil pessoas (qualidade 0/1/2) × `Settings.graphics.crowd_density`
  × lotação (≤ 36 mil tri).

### Como testar
- `tools/check.sh` (roda `tests/test_models.gd` e abre a vitrine no smoke). Capturas: ver vitrine acima.

### Pendências / avisos para os próximos agentes
- **Animador**: o rig está pronto e validado com `debug_pose()` (ver `docs/capturas/modelos/rig.jpg`). Pesos são
  automáticos — ombro/axila deformam razoavelmente até ~90° de abertura; evite torções > 90° no antebraço.
- **Gameplay**: para 22 jogadores use LOD0 só perto da câmera (ex.: < 12 m), LOD1 até ~35 m e LOD2 além
  (`avatar.set_lod`, troque com histerese — reconstrói o nó, não a cada frame). O número/nome nas costas é Label3D
  (some no LOD2). `Footballer` deve chamar `avatar.set_age(data.age)` (ou passar `age` dentro de `appearance`).
- **Câmera**: `get_head_transform()` para a 1ª pessoa (esconda o corpo/cabelo do próprio jogador se a câmera clipar).
- **UI (criador de jogador)**: use `AvatarCatalog.make_preview` e os nomes de `AvatarCatalog.list(...)`.
- Limitações conhecidas: rosto é pintado em shader (olhos/sobrancelhas/boca/barba), sem animação facial; cabelos são
  cascas low-poly (sem física); a cabeça jovem deriva do rosto do adulto (o rosto esculpido do modelo jovem era muito
  estilizado/raivoso e não ficava bom sem textura).

## [4] Agente Animador — 2026-12-02
### Entregue
- `scripts/anim/player_animator.gd` (`PlayerAnimator`): animação procedural em 3 camadas, sem alocação por frame.
  1. **Locomoção paramétrica**: tabelas por velocidade (cadência, fração de apoio, altura do passo, queda do quadril,
     inclinação, balanço/cotovelo dos braços, rotação da pelve). Os pés seguem uma **trajetória plantada** no chão
     resolvida por **IK analítica de 2 ossos** (joelho sempre à frente); comprimento do apoio = v × apoio × ciclo, então o
     pé de apoio não desliza (medido: pior caso 7–8 % da velocidade, incluindo toque/saída). Calcanhar sobe girando na
     base dos dedos; quadril abaixa sozinho quando um pé sairia do alcance. Funciona em qualquer direção (de costas,
     lateral com passo cruzado pela frente), inclinação nas curvas (giro do corpo + da velocidade), frenagem/arrancada
     (tronco para trás/frente pela aceleração), respiração e troca de peso parado, condução (passos curtos, cabeça baixa,
     pé preferido estica e emite `dribble_touch`), `jockey`.
  2. **Ações**: 75 clips (keyframes por osso em Euler graus → Quaternion, interpolação cúbica com easing por chave),
     corpo inteiro ou só membros superiores (mesclados com a locomoção), mistura de entrada/saída e crossfade
     entre ações, espelhamento automático para o pé esquerdo, **ajuste ao chão** (o ponto mais baixo do corpo é preso
     ao chão: ajoelhar, deitar, sentar sem chutar alturas), "ar" por chave (pulos), root motion, objetos na mão
     (cartão, apito, contrato, camisa, bola só na vitrine), **IK de contato** (params.ball_local → o pé é puxado até a
     bola na janela do contato), força (power), direção (gira tronco/quadril).
  3. **Olhar**: cabeça/pescoço (e peito acima de ~57°) para um ponto do mundo, suavizado.
- `scripts/anim/anim_library.gd` (`AnimLibrary`: formato, compilação, espelho, aliases, poses base) + dados em
  `clips_player.gd`, `clips_keeper.gd`, `clips_skills.gd`, `clips_celebrations.gd`, `clips_npc.gd`; `anim_props.gd`.
- `scenes/dev/anim_showcase.tscn` (+ `scripts/dev/anim_showcase.gd`): grade por categoria (`--cat=jogador|goleiro|drible|
  comemoracao|arbitro|banco|tecnico|outros|locomocao`, ←/→), uma animação em laço (`--anim=nome`, nomes de locomoção:
  idle, walk, trot, run, sprint, backpedal, strafe, dribble, dribble_sprint, jockey, curve, brake), **tira de quadros**
  (`--strip=nome --frames=8 --view=side|front|34 [--from --to --spacing --root]`).
- `tests/test_anim.gd` (1.110 asserções): todas as ações existem (ida e espelho), duração > 0, nº de `contact` = nº de
  contatos do clip, `finished` 1×, `contact_time` respeitado (±1 frame), sem NaN/quaternion não normalizado,
  limites articulares (joelho só dobra para trás, cotovelo só para frente, pescoço/punho/tornozelo < 95°) em todas as
  ações e na locomoção, deslize do pé, IK aproxima o pé da bola, aliases/acentos, olhar, LOD, NPCs, custo.
- Capturas: `docs/capturas/animacoes/*.jpg` (corrida, sprint, andar, de costas, lateral, condução, chute, chute forte,
  bicicleta, lateral, queda, levantar, carrinho, mergulho e salto do goleiro, 4 dribles, 4 comemorações, cartão do
  árbitro, e `tempo_real_chute.jpg` feita com `--shot-frames`).

### Como o motor usa
```gdscript
anim = PlayerAnimator.new(); footballer.add_child(anim); anim.setup(avatar)
anim.set_preferred_foot(data.preferred_foot)            # "D"/"E"
anim.extract_root_motion = true                        # o CharacterBody se move com consume_root_motion()
# todo frame:
anim.set_locomotion(avatar.global_basis.inverse() * velocity, sprinting, has_ball)
anim.set_detail_for_distance(dist_camera)              # ou set_update_rate(hz)
anim.look_at_target(ball.global_position)
velocity += anim.consume_root_motion() / delta          # (ou aplique como deslocamento)
# chute sincronizado com a bola:
var p := {"foot": "D", "power": carga, "direction": alvo_local, "contact_time": t_ate_bola, "ball_local": bola_local}
anim.play("shoot", p)                                  # p.duration, p.contact_times voltam preenchidos
anim.contact.connect(_aplicar_impulso_na_bola)          # emitido exatamente no toque (multi-toque: contact_at(i, osso))
```
- **Sincronização do contato**: cada clip com bola tem `contacts` (s, tempo do clip). Se `params.contact_time` vier, a fase
  até o 1º contato é reescalada (0,35×–3×) para o toque acontecer nesse instante; o resto segue `params.speed`. O motor
  pode também consultar `PlayerAnimator.action_contacts(nome)` / `action_duration(nome)` sem tocar, e
  `expected_ball_position(AnimLibrary.get_clip(nome, pe))` (onde a bola deve estar no toque, espaço local).
- **Dribles**: todos com 1–2 contatos (`contact_at(i, "FootR"/"FootL")`) e deslocamento em root motion; o motor move a
  bola em cada contato (ex.: elástico = fora em 0,28 s, dentro em 0,46 s; roleta gira 360°).
- **Goleiro**: `gk_dive_left/right/low` terminam deitados (pose mantida, `finished` emitido) — chame `gk_get_up` (ou
  qualquer ação; correr > 1,3 m/s solta sozinho). `params.height` (−1..1) sobe/abaixa braços e voo. `gk_hold_ball` (só
  braços) para andar com a bola. `fall` termina de bruços → `get_up`; `bicycle` termina de costas → `get_up_back`.
- **Comemorações "upper"** (corrida_bracos_abertos, aviaozinho, mao_no_ouvido, beijo_no_escudo, silencio, coracao,
  apontar_ceu): continue chamando `set_locomotion` (correndo/andando); as demais são corpo inteiro. Laços (gk_ready,
  dancinha, robo, aviaozinho, bench_sit, applaud, coach_gesture...) repetem até `stop()` ou `params.loops`.
- **Árbitro/técnico/olheiro/criança**: mesmos personagens do `CharacterFactory`; `ref_card` com `{"color": "vermelho"}`;
  `hold_shirt` (camisa presa ao peito, `{"color": "#hex do time"}`; `{"prop": false}` esconde o objeto).

### Custos medidos (tests/test_anim.gd, headless, CPU do animador)
- 22 jogadores + árbitro com locomoção variada e ações: **≈ 1,4–1,8 ms/frame** com tudo completo; **≈ 0,8–1,0 ms** com
  LOD misto (detalhe 1 = 30 Hz sem IK de contato; detalhe 2 = 12 Hz, sem olhar/inclinação). Contatos/fim continuam
  exatos mesmo pulando frames (eventos avançam todo frame; só a pose é recalculada na taxa do LOD, escalonada por
  instância). O skinning é do motor (GPU).

### Pendências / avisos
- **Modelo refeito depois**: o animador depende só do contrato do rig (nomes dos 19 ossos, base identidade, pose A,
  `+X dir/+Y cima/−Z frente`), de `avatar.skeleton`, do sinal `avatar.rebuilt` e de `get_pivot` (objetos). Os ossos são
  achados por NOME e a escala é lida do esqueleto; alturas, comprimentos de perna e o chão vêm dos repousos do
  Skeleton3D a cada mudança — não há posições absolutas nos clips. Se as proporções mudarem muito, revise só as poses
  de mãos à frente do corpo (coração, aplauso, segurar camisa/bola), que foram resolvidas numericamente para o rig atual.
- Escreve direto em `skeleton.set_bone_pose_rotation/position` (equivalente a `set_bone_rotation`/`set_hips_offset` do
  PlayerAvatar, sem a alocação de `joints()` por frame). Nenhuma mudança foi feita no PlayerAvatar.
- Sem animação facial/dedos (o rig não tem). Passo lateral rápido cruza as pernas pela frente (passo cruzado).
- Torcida: via shader do CrowdBuilder (não usa este animador).

## [3B] Agente Artista 3D de Personagens — 2026-12-02
> **Substituído pelo [3D]**: o pipeline do meshy_a (`tools/model_pipeline/`, `assets/models/player/`, hair cards,
> `body.gdshader`) foi removido; os personagens agora são gerados em código (`scripts/models/chargen/`).
### Entregue
- **Jogador semi-realista feito SÓ a partir do `meshy_a_37906a.glb`** (decisão do dono; meshy_b fora). Corpo fiel ao
  original (camisa com gola V, escudo, punhos, calção com frisos, meião com faixas, chuteira com cadarço e travas)
  sem as facetas "low poly art"; cabeça careca semi-realista; texturas criadas por bake + procedurais; cabelos em
  hair cards; idades e variações por blend shapes do MESMO modelo. Corrigidos: aspecto de boneco (cores lisas por
  vértice), rosto pintado, cabelo-capacete, **mancha de pele nos ombros atrás do pescoço** (gola agora é por pixel e
  o trapézio junto ao pescoço é sempre camisa) e uso do rosto do outro modelo.
- Comparação original × jogo: `docs/capturas/modelos/referencias.jpg`. Melhores capturas: `frente.jpg`, `rosto.jpg`,
  `menu.jpg` (pose de menu, luz de estúdio), `idades.jpg` (15/18/25/35), `cabelos.jpg` (16), `rostos.jpg` (12),
  `uniformes.jpg` (padrões + goleiro), `chuteiras.jpg`, `rig.jpg` (debug_pose + corrida/chute/carrinho/ajoelhado do
  PlayerAnimator), `lods.jpg`, `outros.jpg` (torcedores, criança descalça, técnico, árbitro), `jogo.jpg` e
  `jogo_perto.jpg` (estádio, 22 + árbitro correndo).

### Pipeline (tools/model_pipeline/, Python: numpy, scipy, trimesh+embree, pymeshlab, fast-simplification, xatlas,
scikit-image, numba, PIL)
1. `hipoly.py` — normaliza o meshy_a (frente −Z, pés em Y=0, 1,68 m) → **corpo**: gaiola decimada + Loop (sem facetas)
   + detalhe fino reprojetado; **cabeça**: careca por preenchimento biarmônico, cabeça 10 % menor com pivô no pescoço
   (`head_mc.npz`). `face.py` esculpe a cabeça em **SDF** (0,6 mm): crânio proporcional (topo −2 cm, laterais
   comprimidas — o original tem crânio de 20 cm), arco das sobrancelhas, globos oculares lisos com pálpebras com
   espessura e sulco, nariz (ponta, asas, narinas), lábios com tubérculo, filtro, queixo; marching cubes → costura no
   pescoço → `_cache/hipoly.npz` (1,46 M tri).
2. `lowpoly.py` — 200 k (fast-simplification; o quádrico do pymeshlab quebra no high-poly) → **LOD0 16 k** com
   decimação ponderada (rosto/olhos/boca/orelhas/mãos mais densos); UV **xatlas 2048²** com a cabeça (e o rosto)
   ampliados → mais texels no rosto. `build_player.py`: LOD1 5 k / LOD2 1,5 k por decimação **com textura** (mesmas
   costuras/UV → mesmas texturas nos 3 LODs).
3. `rig.py` — 19 ossos do contrato (mesmos nomes, base de repouso identidade, pose A), pesos por proximidade de
   segmento + vizinhos na hierarquia + suavização (máx. 4 influências), por LOD.
4. `bake.py` — rasterização em UV (numba) → raios ao longo da normal da low-poly até o high-poly (embree):
   **normal map tangent-space** (verde = +Y, com o MESMO frame tangente exportado em ARRAY_TANGENT), **AO** (20 raios,
   0,22 m), **cavidade** (1,2 cm), olhos (esclera/íris com fibras/pupila) e lábios (máscara) a partir da posição no
   high-poly, linha dos cílios; dilatação das ilhas (mipmaps limpos). Saída `assets/models/player/body_nrm.png` e
   `body_mask.png` (R = AO·cílios, G = cavidade, B = lábios, A = olho: 0 pele, 0,3 esclera, 0,47–0,77 íris, 1 pupila).
5. `build_player.py` — campos por vértice (t do braço/perna, couro cabeludo, frente do rosto, posição de repouso em
   CUSTOM1 xyz, coordenadas do rosto em UV2 = (x, y − linha dos olhos)), ajuste final de proporção do rosto
   (`base_adjust`, depois do bake), **blend shapes** (18): `age_adult`, `mature`, `aged`, `bulk`, `slim`, `jaw_wide`,
   `face_long`, `face_narrow`, `chin_point`, `cheeks_full`, `cheekbones`, `brow_ridge`, `nose_big`, `nose_wide`,
   `nose_hook`, `nose_up`, `nose_flat`, `ears_big` (as 12 faces e 6 narizes do catálogo combinam esses pesos);
   juntas jovem/adulta e elipsoide do crânio no metadado `rig`.
6. `textures.py` — detalhes repetíveis 256² (`detail_skin_n.png` poros, `detail_cloth_n.png` malha de camisa) e o
   atlas de mechas `hair_cards.png` (1024×512, 16 colunas: lisas, onduladas/cacheadas, crespas, dread, trança).
7. `hair.py` — 16 cortes (ids de `AppearanceIds`) gerados **sobre o couro cabeludo real do LOD0**: casca base escura
   e fina (borda irregular por alpha, sem "capacete"; volume só no black power/cacheado) + cards ao longo de fios guia
   (campo de direção do penteado, gravidade, cachos, sem atravessar a cabeça; rabo de cavalo/coque com raiz num
   ponto; tranças nagô em faixas). Atributos: UV (mecha, v raiz→ponta), UV2.x = limiar de entradas, TANGENT = direção
   do fio. LOD0 até ~6,4 mil tri, LOD1 ~2 mil, LOD2 só a casca (≤ 615).
8. `build_godot_meshes.gd` — grava `body_lod{0,1,2}.res` (com TANGENT, CUSTOM0 RGBA, CUSTOM1 RGB, blend shapes) e
   `hair/<id>_lod<k>.res`.
- **Regenerar** (≈ 3 min com o cache; do zero ≈ 15 min — o cache `_cache/` é ignorado pelo git):
  `cd tools/model_pipeline && python3 build_player.py && python3 textures.py && python3 hair.py && cd ../.. &&
  /opt/godot47 --headless --path . -s res://tools/model_pipeline/build_godot_meshes.gd && /opt/godot47 --headless --path . --import`
  (`python3 face.py` sozinho regera só a cabeça esculpida; apague `_cache/head_sdf1.npy` se mudar `reshape_skull`,
  e `_cache/hipoly.npz`/`hipoly_250k.npz`/`lod0_geom.npz`/`lod0_uv.npz` para refazer o high/low-poly.)
- Conferência em alta (Python): `raster.py` (rasterizador numba) — usado para comparar com o original renderizado.

### Shaders / runtime
- `scripts/models/shaders/body.gdshader` — UM material para todos; 4 texturas compartilhadas (normal 2048, máscara
  2048, poros 256, trama 256, ETC2/ASTC + mipmaps via `.import`), tudo o mais por **instance uniforms** (16, o
  máximo): pele 0–9 (albedo × 0,84 — a paleta é "cor percebida"), variação de tom, rubor (bochechas/nariz/orelhas/
  mãos/joelhos), lábios, olhos (cor da íris por instância), sobrancelhas (5 tipos, com fios), barbas (8 tipos),
  cabelo raspado/base pintado, entradas, rugas do veterano como perturbação de normal (testa, pés de galinha,
  nasolabial), camisa (liso, listras verticais/horizontais, faixa diagonal, meio a meio, aros; terno, casual,
  árbitro, infância), gola/punhos por pixel, calção com frisos, meião (alto com `caneleira_alta`), chuteira (cor,
  pintura, **cor do solado/travas** em `boot_params.yzw`), tênis/sapato/**descalço**, luvas e manga longa do goleiro,
  munhequeira, tatuagem, sujeira. Iluminação: `light()` com **wrap lighting** + terminador avermelhado na pele (SSS
  barato), GGX, RIM leve — sem SSS de verdade.
- `scripts/models/shaders/hair.gdshader` — alpha scissor, dupla face com normal para fora, sombra de raiz (AO por
  card), brilho anisotrópico ao longo do fio (TANGENT), backlight, grisalho por fio, pontas descoloridas, e
  `recede` (instance uniform) que recolhe os cards/casca da testa acima do limiar de cada card (entradas do
  veterano sem trocar de malha).
- `HairBuilder.build(id, lod, recede)` agora CARREGA as malhas geradas (cache compartilhado); `scalp_paint`, `tips`,
  `headband` (procedural) iguais. `PlayerAvatar`: cabelo no espaço do osso Head, escala com a idade
  (`rig.head_scale_adult`); travas são parte da malha (o `BootStuds` não é mais usado pelo avatar); `SLEEVE_T = 0,36`,
  `SHORTS_T = 0,29` (casam com as bainhas esculpidas). API inalterada: `build`, `set_age`, `set_kit`, `set_lod`, rig
  (19 ossos, `avatar.skeleton`, `rebuilt`, `get_pivot`, `set_bone_rotation`...), `make_preview`, `CharacterFactory`
  (árbitro, técnico, olheiro, criança descalça ~1,30 m, torcedor).
- Idade (`set_age`): 15 base (corpo mais magro até ~18: `slim` 0,55 → 0); 15→18 `age_adult` (proporção cabeça/corpo,
  pescoço, ombros, pernas; juntas e bind poses interpoladas; altura 1,68 → 1,80 m); 18–27 `mature` + massa; 32–45
  `aged`, bochechas, rugas (shader), grisalho; 33–40 entradas por "gene" estável.

### Orçamentos / desempenho medidos
- Corpo: LOD0 16.042 tri (13.486 vértices com costuras de UV), LOD1 5.000, LOD2 1.500. Avatar completo, pior caso
  (tests/test_models.gd): **22.349 / 6.973 / 2.167**. Draw calls: 2 por jogador (corpo + cabelo) + extras opcionais.
- Memória: malhas do corpo (3 LODs × 18 blend shapes) ≈ 11,2 MB compartilhados; por instância ≈ 0,64 MB (buffers de
  skin/blend na GPU); texturas compartilhadas 2 × 2048² + 3 pequenas (VRAM comprimida ≈ 6 MB com mipmaps).
  Armazenamento dos assets do jogador ≈ 12 MB.
- `scenes/dev/perf_players.tscn` (estádio arena, 22 jogadores + árbitro correndo com PlayerAnimator, LOD por
  distância 12/35 m), xvfb + lavapipe (CPU, só serve para comparação relativa): **novo 89–91 ms/frame** (58 draw
  calls, ~96 mil tri) × **versão antiga 72–76 ms/frame** (58 draw calls, ~51 mil tri) — ~25 % mais caro no
  rasterizador por software, mesmo número de draw calls. Em GPU de celular o custo extra é sobretudo de fragmento
  (2 texturas + detalhe); se faltar FPS no preset baixo: forçar LOD1 em todos fora do close, `detail_strength = 0`.
- Animador (tests/test_anim.gd, inalterado e passando): 1,35 ms/frame completo, 0,84 ms com LOD misto.

### Como testar
- `tools/check.sh` (test_models 518 ok, test_anim 1110 ok, smoke inclui `player_lookdev.tscn`).
- Lookdev: `tools/screenshot.sh res://scenes/dev/player_lookdev.tscn /tmp/x.png 4 1600x900 --view=<frente|rosto|
  idades|cabelos --row=0/1|rostos --row=0/1|uniformes|chuteiras|menu|poses|lods> [--hair=id --skin=0..9 --age=N
  --lod=0..2 --anim=nome --t=s]`. Jogo: `tools/screenshot.sh res://scenes/dev/perf_players.tscn /tmp/j.png 8
  1600x900 [--close] [--lod=0]` (imprime `PERF:` no log).

### Pendências / avisos
- **Animador**: o contrato do rig não mudou e os testes de animação passam sem ajustes; as proporções mudaram pouco
  (mesmo meshy_a). As poses de mãos à frente do corpo (coração, aplauso, segurar camisa/bola) não precisaram de
  ajuste nos testes — vale conferir visualmente com o rosto/cabelo novos.
- Rosto: semi-realista mas ainda "limpo" demais de perto (sem microdetalhe de pele pintado); próximos passos
  possíveis: mapa de cor de pele pintado (sardas/manchas), mais densidade de malha nos lábios, orelhas menos planas,
  cílios em cards.
- Cabelos: cards gerados por regra (sem física); os longos (liso_longo/ondulado_medio) podem tocar a gola em poses
  extremas; LOD2 mostra só a casca.
- O 2º UV (UV2) agora são coordenadas do rosto em metros relativas à linha dos olhos (y − 1,456), não mais "rosto do
  adulto". CUSTOM1 = posição de repouso xyz (padrões do uniforme).


## [5] Agente Gameplay & IA — 2026-12-02
### Entregue
- **Motor de partida completo** substituindo o placeholder (`scenes/match/match.tscn` + `scripts/match/match.gd`, nó raiz `Match`,
  `class_name MatchEngine`). Simulação em **passo fixo de 60 Hz** totalmente separada do visual (testes rodam sem malhas e
  acelerados); o visual só usa a API pública de PlayerAvatar/PlayerAnimator/CharacterFactory/builders.
- **Montagem**: `StadiumBuilder` (tipo do MatchConfig, dia/noite, clima; "varzea" → "estadio_pequeno"), gols com rede
  (`GoalBuilder.shake_net` em gols/chutes na rede), torcida (`set_excitement` em gols/chances/defesas/trave), placar do estádio,
  bola (`BallBuilder` + sombra), 22 `Footballer` (kits do catálogo; goleiros com kit próprio sem conflito entre si; uniforme
  reserva do visitante quando as cores colidem; `set_age`; LOD 0/1/2 por distância com histerese de 2 m + detalhe do animador),
  árbitro + 2 assistentes (`scripts/match/officials.gd`), bancos com até 7 reservas sentados (estáticos fora das reações) e
  técnicos de terno na área técnica (`scripts/match/bench_area.gd`: comemorar, lamentar, apontar, gesticular, aplaudir troca).
- **Bola** (`scripts/match/ball.gd`): gravidade, arrasto quadrático, Magnus, quique com restituição/atrito/efeito, rolamento
  (resistência constante + proporcional), subpassos anti-túnel, traves/travessão (cilindros), rede (caixa amortecida por dentro e
  por fora), condução presa ao pé com toques (sincronizados com `dribble_touch` do animador), bola na mão do goleiro, previsão de
  trajetória (`predict`, `predicted_at`, `cross_plane_x`, `landing_point`), `ground_speed_for/ground_range`, `goal_side` (gol só
  com a bola INTEIRA além da linha). `scripts/match/kick_solver.gd`: passe rasteiro com velocidade de chegada, lançamento por
  tempo de voo (compensa arrasto/efeito), chute.
- **Footballer** (`scripts/match/footballer.gd`): contrato da seção 4 + movimento por atributos (velocidade/aceleração/agilidade/
  equilíbrio × `Traits.modifier`), fôlego (sprint drena, recupera andando, teto cai com os minutos), virada limitada pela
  velocidade, condução mais lenta, proteção, disputa física (separação pela força, ombro a ombro), pé preferido/pé fraco
  (precisão), contato com a bola agendado pelos tempos do clip (`contact_time` passado ao animador = mesmo instante da física),
  erros de passe/chute por atributo × pressão × pé fraco × dificuldade, 10 dribles com toques que movem a bola e enganam o marcador
  (chance por drible × reação/marcação; falha acima das estrelas), cabeceio com salto, desarme, carrinho, goleiro (mergulho
  baixo/alto/esquerda/direita/encaixe, soco, saída nos pés, reposição com mão/pé), comemorações (14).
- **IA** (`scripts/ai/team_ai.gd` + `player_brain.gd`): time a 10 Hz + cérebros escalonados (1/6 por passo); bloco que sobe/desce
  com a bola e com a posse, largura, linha defensiva, pressão (1–2 pressionadores, contenção/desarme/carrinho/ombro), marcação
  (lado do gol, instrução `mark`), cobertura, perseguição da bola pelo menor tempo de interceptação (previsão), apoio criando
  linha de passe (foge do bloqueador, não fica impedido), infiltração nas costas da defesa, tabela, decisão com bola por
  pontuação (chute por xG/ângulo/bloqueadores, passe por segurança de linha × liberdade × progresso × estilo, profundidade,
  lançamento, cruzamento, condução, drible, afastar, proteger, ritmo de posse), cruzamentos/cabeceios/1ª intenção na área,
  contra-ataque, mentalidade pelo placar nos minutos finais, técnico IA (substituições por cansaço/lesão; coloca o usuário que
  está no banco). Goleiro IA: ângulo, saída, cruzamentos (agarra/soca), defesas com tempo de reação por reflexo/dificuldade,
  reposição curta (mão) ou longa (pé), pênalti (adivinha o canto). **Dificuldade** (`Settings.match.difficulty`/config):
  amador 0,55 … lenda 1,06 → precisão, reação, desarme/interceptação do time adversário.
- **Regras** (`scripts/match/match_rules.gd`): estados do contrato; relógio escalado (half_minutes reais = 45'), acréscimos,
  intervalo com troca de lado, saída, lateral, escanteio, tiro de meta, faltas com lei da vantagem, gravidade → amarelo/vermelho,
  2 amarelos = vermelho e **expulsão real** (time com 10), pênalti, barreira a 9,15 m (2–5 jogadores pela distância), impedimento
  (foto no passe, apitado no toque do impedido, bandeira do assistente), recuo ao goleiro (não pega com a mão), lesões leves,
  substituições (até 5, aplicadas em paradas), prorrogação e disputa de pênaltis (5 + alternadas, decidida antecipadamente),
  agregado de mata-mata. Reinícios "com corte" (escanteio, pênalti, tiro de meta, falta perto da área) reposicionam direto; os
  demais os jogadores caminham. Humano que não cobra em 12 s → IA cobra (nunca trava).
- **Controle humano** (`scripts/match/human_controller.gd`, só InputHub): ver lista no cabeçalho do arquivo. Mapeamento:
  passe/profundidade/cruzamento/chute disparam ao SOLTAR (força = `charge`); chute colocado = segurar `jockey`; cavadinha =
  segurar `skill`; drible = `skill` + `InputHub.skill_gesture` (lado pelo analógico); sem bola: `pressure` (ou passe) pressiona,
  `tackle` (ou chute) desarma, `slide_tackle` (ou cruzamento) carrinho, `jockey` marca; `switch_player` + auto_switch;
  `call_pass` pede a bola (single_player); bola alta perto + passe/chute = cabeceio; comemoração: cada botão escolhe uma (ver
  `CELEBRATION_BUTTONS`). Goleiro humano: analógico posiciona, `gk_dive` + direção mergulha (sem direção = encaixe), `gk_rush`
  sai, passe = reposição com a mão, chute/cruzamento = com o pé; câmera lenta curta no chute adversário e indicador (anel
  amarelo) da trajetória prevista conforme dificuldade. Cobranças: falta direta/pênalti com mira no gol (analógico), curva (RS
  ou profundidade/cruzamento), força (barra do chute); goleiro no pênalti pode escolher o lado antes do chute.
  Modos: `team` (troca automática para o condutor/receptor/mais perto), `single_player` (só o seu jogador; parado no controle por
  1,2 s ele segue o posicionamento tático), `spectate` (1x/2x/4x e pular para o fim), `user_on_bench` (assiste; quando o técnico
  coloca o jogador, controle e câmera passam para ele e a velocidade volta a 1x).
- **Eventos/estatísticas/notas** (`scripts/match/match_stats.gd`): eventos com minuto (goal, own_goal, assist, yellow, red, foul,
  penalty_awarded/scored/missed, corner, free_kick, offside, sub, injury, save, half_time, full_time), posse, finalizações, no alvo,
  passes/completos, desarmes, interceptações, faltas, escanteios, impedimentos, defesas, laterais, tiros de meta, notas 0–10 por
  desempenho real ponderadas pelos minutos; `user_player`; minutos de quem entrou/saiu. `GameState.finish_match(result)` no fim;
  "Continuar" → `SceneRouter.goto(GameState.return_scene)`; "Abandonar" → `abandoned = true`.
- **Apresentação**: entrada dos times pelo túnel e alinhamento (pula com Passe), comemoração (artilheiro corre para a bandeirinha
  e comemora; companheiros vão abraçar; torcida e técnicos reagem), **replay** do gol (buffer circular 20 Hz × 10 s em arrays
  empacotados, câmera de replay), fim de jogo com painel de resultado.
- **Provisórios para os próximos agentes**: `scripts/camera/camera_rig.gd` (`CameraRig`: tv, terceira_pessoa, atras_do_jogador,
  primeira_pessoa com olhar assistido, aerea, dinamica, goleiro, comemoracao, replay, cinematic; `set_target/set_mode/shake/
  play_cinematic/camera_position/control_basis/cycle_mode`), `scripts/match/match_hud.gd` (placar, relógio, notificações, barra
  de força, fôlego, mira/curva, espectador, pausa com câmera/substituições/abandonar, resultado, toque mínimo),
  `scenes/menus/quick_match.tscn` + `scripts/ui/quick_match_menu.gd` (partida rápida: 2 times quaisquer país→liga→time,
  duração, prorrogação, pênaltis, dificuldade, controle, estádio, horário, câmera).
- Ferramentas: `scripts/match/match_bot.gd` (`MatchBot`, "humano" automático só por entradas virtuais do InputHub; `--bot`),
  `tools/match_capture.sh` (capturas pelo TEMPO DE SIMULAÇÃO, independente do carregamento), cenários `--scenario=` /
  `config.debug_scenario` (corner, penalty, free_kick, throw_in, goal_kick, offside, goal, cross, shot, save, shootout),
  `--cam=<modo>`, `--cam-target=gk_home|gk_away`, `--perf`; `tests/dev/match_sim_runner.tscn` (partidas IA×IA aceleradas com
  resumo: `-- --n=3 --half=1.5 [--bot --mode=team] [--verbose] [--scenario=x --trace-gk|--trace-restart]`),
  `tests/dev/run_one_test.tscn` (roda só um `tests/test_*.gd`: `-- --test=res://tests/test_match.gd`).
- Capturas: `docs/capturas/partida/*.jpg` (saída de bola, visão geral, disputa de bola, ataque em 3ª pessoa, 1ª pessoa, falta com
  barreira, escanteio/cruzamento, pênalti com mergulho, defesa do goleiro, goleiro humano com indicador, comemoração).

### APIs para os próximos agentes
- **Câmera (Agente 6)**: substitua `scripts/camera/camera_rig.gd` mantendo `class_name CameraRig` e os métodos usados pelo motor:
  `setup(engine)`, `set_target(f)`, `set_mode(m)`, `cycle_mode()`, `camera_position()` (LOD), `control_basis()` (o controle
  humano é relativo a ela), `shake(i)`, `play_cinematic(points, dur)`. Consulte `engine.celebration_focus()` (comemoração),
  `engine.replay.playing` (replay), `engine.human.active` (jogador controlado), `engine.ball.predict/cross_plane_x`,
  sinais `user_player_changed`, `goal_scored`, `shot_taken`, `restart_prepared`, `replay_started/finished`. Em 1ª pessoa o
  rig provisório esconde o avatar do alvo.
- **UI (Agente 7)**: o HUD provisório (`MatchHUD`) pode ser substituído/escondido; dados: `engine.home_goals/away_goals`,
  `engine.rules.minute_display()`, `engine.rules.state`, `engine.rules.period`, `engine.rules.shootout_score(side)`,
  `engine.human.active` (`stamina`, `display_name`), `engine.human.aiming/curve`, `InputHub.charge(a)` (barra de força),
  `engine.stats` (`team[side][chave]`, `possession_pct(side)`, `players`), `engine.team_name/team_short(side)`,
  `engine.teams[side].bench/active_players()/subs_used/max_subs`, `engine.request_substitution(side, out_id, in_id) -> bool`,
  `engine.set_sim_speed(1|2|4)`, `engine.skip_to_end()`, `engine.exit_match(abandoned)`, `engine.camera_rig.cycle_mode()`;
  sinais do contrato + `event_added`, `notification`, `substitution_made`, `match_ended`. Pausa: `get_tree().paused` +
  `InputHub.gameplay_enabled = false` (como `MatchHUD.set_paused`). O HUD de toque definitivo deve chamar `InputHub.*_virtual`.
- **Carreira de Jogador (8)**: MatchConfig com `control_mode: "single_player"`, `user_player_id`, `user_on_bench` (+
  `user_sub_minute` se a Carreira quiser decidir o minuto; padrão aleatório), `return_scene`; ler `last_match_result.user_player`,
  `player_stats[pid]`, `ratings`. Goleiro do usuário: o motor detecta pelo `role` (GOL) e usa o controle de goleiro.
- **Carreira de Técnico (9A/9C)**: `home_tactics/away_tactics` no MatchConfig e `engine.teams[side].apply_tactics(t)` durante a
  partida (formação, posições por slot, pressão, linha, largura, ritmo, estilo, mentalidade, armadilha, instruções individuais,
  cobradores, capitão); `control_mode: "team"` (técnico jogando) ou `"spectate"` (assistir, 1x/2x/4x/pular);
  `engine.request_substitution`; `engine.benches.react(side, kind)` (goal_for, goal_against, chance, foul, card, sub,
  half_time) para o técnico na beira do campo; minutos/entradas/saídas em `player_stats`/`lineups`/eventos `sub`.

### Como testar
- `tools/check.sh` (inclui `tests/test_match.gd`, ~210 asserções, ~55 s; check completo ~90 s): física da bola (quique, rolamento = fórmula, passe
  chega com a velocidade pedida, gol só com a bola inteira além da linha, traves, rede, Magnus, previsão, KickSolver), 3 partidas
  IA×IA aceleradas (terminam, placar plausível, MatchResult completo, notas 0–10, eventos de gol = placar), regras forçadas
  (lateral, escanteio, tiro de meta, impedimento, falta → amarelo, 2º amarelo → expulsão com 10 em campo, pênalti, substituição
  na parada com minutos), prorrogação + pênaltis decidindo o empate, usuário entrando do banco (controle passa para ele) e
  partida com o bot humano no modo time.
- Jogar: menu → Partida Rápida (provisória) → Jogar. Teclado: WASD, Shift corre, Espaço passe, E profundidade, Q cruzamento,
  F chute (segure para carregar), R drible (1–0 escolhem), Tab troca, X desarme, C carrinho, Z pressiona, Ctrl marca/protege,
  T pede bola, G comemoração, V câmera, Esc pausa.
- Capturas: `tools/match_capture.sh /tmp/c 6 4 0.4 --scenario=corner --cam=tv '--shot-payload={"pending_match":{...}}'`.

### Desempenho (medido neste container — CPU compartilhada, números com ruído de ±30 %)
- Simulação sem visual (22 IA + bola + regras): **0,42–0,57 ms por passo de 60 Hz** (`test_match`), sem alocação por passo no
  caminho quente (arrays/estruturas reaproveitados; linha de impedimento em cache de 10 Hz; previsão da bola 1×/passo).
- Partida completa headless (com animadores, bancos, árbitros, HUD): simulação 0,7–1,0 ms/quadro; scripts+física 4,5–7 ms/quadro
  (a maior parte é animação/esqueletos de ~45 personagens; os 14 reservas sentados ficam parados fora das reações).
- xvfb + lavapipe (render por software, só comparação relativa): ~100 ms/quadro, 95–109 draw calls, ~105–131 mil tri — no
  mesmo patamar da cena de referência do 3B (`perf_players` 89–91 ms) com estádio + torcida + 22 jogadores + 3 árbitros +
  técnicos + reservas. Em GPU de celular a meta continua: LOD0 só perto, preset "baixo" força sombra 0/torcida 0,3.

### Pendências / avisos
- Câmera e HUD são PROVISÓRIOS (Agentes 6/7). A câmera de goleiro fica atrás da rede (rede na frente) — o Agente 6 deve fazer a
  1ª pessoa do goleiro de verdade. A captura `disputa_de_bola.jpg` mostra o HUD de toque provisório.
- Balanço: ~3 gols por partida de 2×5 min; poucos escanteios/laterais (a IA erra pouco para fora) — ajuste fino possível em
  `PlayerBrain` (scores) e nos sigmas de erro do `Footballer._do_kick`. Cartões calibrados por `MatchRules._card_for`.
- Mão na bola não é marcada; sem VAR; impedimento sem "posição passiva" (o toque do impedido é que decide).
- O replay reproduz posições/orientação/locomoção (não repete as ações/clips); bola reproduzida por posição.
- `user_on_bench` em `single_player`: o técnico IA também pode tirar o usuário por cansaço; então o modo vira espectador.
- `debug_scenario`, `--bot`, `--perf`, `--nohud`, `--nobench`, `--cam*` são ferramentas de desenvolvimento (inativas sem argumento).

---

## [6] Agente Câmera & Conforto — 2026-12-03
### Entregue
- **`CameraRig` definitivo** (`scripts/camera/camera_rig.gd`, mesmo `class_name` e mesmos métodos do provisório do Agente 5 —
  nada foi removido). Modos escolhidos pelo usuário: `primeira_pessoa` (PADRÃO), `terceira_pessoa` (órbita livre pelo `look`),
  `atras_do_jogador` (3ª pessoa baixa automática), `tv` (transmissão lateral), `dinamica`, `aerea` (alta/tática, campo sempre
  "reto"), `treinador` (área técnica, à altura dos olhos, ao lado do técnico) e `espectador` (diretor automático que troca de
  plano: TV, aberta, atrás do gol, bandeirinha de escanteio, grua, close no condutor, conforme o lance e o estado das regras).
  Automáticos: `banco` (`user_on_bench`: câmera nos olhos do reserva sentado até o técnico colocá-lo), `goleiro_1p`,
  `entrada`, `comemoracao`, `replay`, `cinematic`. Troca em tempo real (V / Back / pausa) com blend suave.
- **1ª pessoa (jogador de linha e goleiro)**: câmera no osso da cabeça (offset do olho em cache), corpo do próprio jogador
  numa camada fora do `cull_mask` (a SOMBRA continua; nada do interior da malha aparece), near 0,05; olhar livre pelo
  `InputHub.look`; assistência suave para a bola (volta depois de ~0,6 s sem mexer no olhar), olha para a direção da corrida
  com a bola, para o ponto mirado nas cobranças com mira e para frente com a bola parada nos pés (sem encarar o chão);
  balanço de cabeça configurável (filtro vertical da cabeça); troca de jogador com blend em arco (sem corte seco).
  **Goleiro**: assistência própria e mais forte (`gk_assist`), mira no ponto em que a bola cruza a linha quando há chute,
  FOV abre um pouco no chute, câmera NUNCA atrás da linha/da rede (`CameraBounds.constrain_keeper`), marcador 2D na borda da
  tela quando o anel de trajetória do `HumanController` sai do quadro.
- **Anti-enjoo** (`anti_nausea`, ligado por padrão): sem balanço de cabeça, FOV +8°, horizonte travado (sem rolagem),
  suavização, **limite de velocidade angular** (`max_turn_speed`, °/s), vinheta dinâmica em giros rápidos/acelerações/sprint,
  ponto fixo central opcional (`center_dot`), transições mais longas na troca de jogador.
- **Limites sem raycast** (`scripts/camera/camera_bounds.gd`): envelope analítico do estádio (gramado, placas, bancos,
  arquibancadas, gols/redes). Toda câmera de jogo e as cinemáticas da partida passam por ele.
- **Cinemáticas reutilizáveis**: `CinematicTrack` (planos com movimento/órbita/trilho, alvo fixo ou preso a um nó, FOV,
  rolagem, faixas de cinema, fade, legenda, blend; amostragem sem alocação), `CinematicPlayer` (toca numa Camera3D qualquer;
  pular por toque/clique/Passe; sinal `finished(skipped)`), `CinematicLibrary` (entrada + escalações, escalação avulsa,
  comemoração, replay de gol em 3 ângulos, troféu, contratação, jogador ↔ técnico, intro do menino no campo de terra,
  conversão do formato antigo `play_cinematic(points, dur)`), `CameraOverlay` (vinheta + letterbox + fade num único
  ColorRect com shader, invisível quando tudo está em zero; legenda; selo REPLAY; ponto central; marcador do goleiro).
- Na partida o rig toca sozinho: entrada dos times (o motor espera a cinemática: `engine.entrance_min_time`), comemoração do
  gol e replay (pula com Passe). O motor grava o replay só até ~1,2 s depois do gol.
- **Vitrine**: `scenes/dev/cinematic_showcase.tscn` (monta cenários simples e toca as cinemáticas da Carreira; teclas 1–5;
  `--cine=trofeu|contratacao|jogador_tecnico|intro_menino|escalacao`, `--cine-shot=<prefixo> --cine-n=N` captura pelo relógio
  da cinemática). Serve de EXEMPLO de uso para a Carreira.
- Ajustes fora da pasta da câmera (só acréscimos): `InputHub` aplica `sensitivity_x/y`; `Consts.CAMERA_MODES` ganhou
  `treinador` e `espectador`; `match.gd`: `--cam` respeitado junto com `--cam-target`, `--bench-view` (captura da visão do
  banco); `ball.gd`: sombra da bola redonda e suave (o quadrado aparecia de perto na 1ª pessoa); `stadium_builder.gd`: o banco
  de reservas estava de costas para o campo (parede e encostos entre os reservas e o gramado) — agora a parede fica atrás.

### Opções (Settings `camera/*`, persistidas em `user://settings.cfg`; o rig reage a `Settings.changed`)
| chave | padrão | faixa / efeito |
|---|---|---|
| `mode` | `"primeira_pessoa"` | um de `CameraRig.USER_MODES` |
| `fov` | 80 | 50–110 (1ª pessoa; 3ª usa fov−8) |
| `sensitivity` | 1.0 | 0.1–3 (InputHub, geral) |
| `sensitivity_x`, `sensitivity_y` | 1.0 | 0.1–3, multiplicam `sensitivity` por eixo |
| `invert_y` | false | inverte o eixo Y do olhar |
| `head_bob` | 0.3 | 0–1 (ignorado com anti-enjoo) |
| `ball_assist` | 0.5 | 0–1 assistência de olhar para a bola (linha) |
| `gk_assist` | 0.8 | 0–1 assistência do goleiro |
| `anti_nausea` | true | liga o pacote anti-enjoo |
| `smoothing` | 0.5 | 0–1 suavização da rotação |
| `max_turn_speed` | 200 | 45–1080 °/s, limite de giro com anti-enjoo |
| `horizon_lock` | true | sem rolagem nas curvas |
| `vignette`, `vignette_on_sprint` | 0.6, true | intensidade da vinheta dinâmica / vinheta no sprint |
| `center_dot` | false | ponto fixo no centro (1ª pessoa) |
| `transition_time` | 0.6 | 0–2 s, troca de modo/jogador |
| `distance`, `height_offset` | 6.0, 0.0 | 3ª pessoa: 2,5–14 m / −1,5–6 m |
Presets gráficos: no `baixo` a vinheta de sprint (cosmética, tela cheia) é desligada — a do
anti-enjoo continua — e o plano distante cai de 900 para 450 m. A UI (Agente 7) deve expor essas chaves na tela Câmera.

### API (o que outros agentes chamam)
```gdscript
# Partida (engine.camera_rig)
camera_rig.set_mode("tv")                 # ou cycle_mode(); available_modes(); CameraRig.mode_display_name(m)
camera_rig.set_target(footballer)         # normalmente o motor chama via HumanController.set_active
camera_rig.play_track(CinematicLibrary.lineup(jogadores, "TITULARES", "4-3-3"))   # cinemática dentro da partida
await camera_rig.cinematic_finished       # (nome, pulou) — o controle volta sozinho com blend
camera_rig.stop_cinematic(); camera_rig.is_cinematic_playing(); camera_rig.effective_mode(); camera_rig.snap()
camera_rig.shake(0.5); camera_rig.play_cinematic([Vector3(...), {pos=..., look=..., fov=...}], 4.0)   # formato antigo
camera_rig.auto_cinematics = false        # desliga entrada/comemoração/replay automáticos

# Fora da partida (Carreira de Jogador / Técnico): a cena monta o cenário; a câmera só toca os planos
var cp := CinematicPlayer.new(); add_child(cp); cp.setup($Camera3D)          # cria faixas/fade/legenda
cp.play(CinematicLibrary.signing(jogador, presidente, Vector3(0, 0, 1), "Caio Ferreira", "Azulão FC"))
await cp.finished                                                             # (skipped)
# Outras: trophy(capitao, taca, centro, frente, "CAMPEÃO!", "Liga 2027"), player_to_coach(jogador, tecnico, nome_j, nome_t),
#         kid_intro(menino, bola, centro, frente, "Onde tudo começou..."), lineup(fila, titulo, sub), celebration(autor, ponto)
# Planos próprios: var tr := CinematicTrack.new("x"); tr.shot(3.0).move(a, b).look_at_node(n, Vector3(0, 1.5, 0)).fov(45).bars()
```
- **Carreira de Jogador (8)**: intro do menino → `kid_intro` (cenário `varzea`, entardecer, veja `_stage_kid` na vitrine);
  apresentação no clube → `signing`; conhecer o técnico → `player_to_coach`; título → `trophy`. Partida com o usuário no banco:
  `user_on_bench` no MatchConfig — a câmera vai sozinha para o banco e volta para o jogador quando ele entra.
- **Carreira de Técnico (9)**: `control_mode: "spectate"` + `Settings camera/mode = "treinador"` (visão da área técnica) ou
  `"espectador"` (diretor automático); contratação → `signing(jogador, tecnico, ...)`; título → `trophy`.

### Como testar
- `tools/check.sh` (inclui `tests/test_camera.gd`, ~125 asserções): limites (geometria, rede), trilhas (duração, blend,
  órbita, fade), biblioteca inteira, CinematicPlayer termina/pula, persistência de TODAS as chaves `camera/*` (salva, recarrega
  do disco), todos os modos numa partida real (em uso, fora da geometria, mostram o jogador, `cycle_mode`), 1ª pessoa (corpo
  escondido, olho na cabeça), anti-enjoo (velocidade angular ≤ limite, sem anti-enjoo gira mais rápido, vinheta, horizonte,
  FOV maior), troca de jogador sem corte seco, goleiro nunca atrás da rede + assistência centra a bola, `play_cinematic`
  termina e devolve o modo, espectador, banco, treinador, entrada termina sozinha e libera o motor.
- Rodar só os testes de câmera: `godot --headless --path . res://tests/dev/run_one_test.tscn -- --test=res://tests/test_camera.gd`.
- Capturas: `tools/match_capture.sh /tmp/c 40 3 1.5 --cam=<modo> --bot` (modos), `--bench-view`, `--scenario=save --cam=primeira_pessoa
  '--shot-payload={"pending_match":{"control_mode":"single_player","user_role":"GOL"}}'` (goleiro humano em 1ª pessoa),
  `tools/screenshot.sh res://scenes/dev/cinematic_showcase.tscn /tmp/t.png 120 "" --cine=trofeu --cine-shot=/tmp/t --cine-n=5`.
- Capturas em `docs/capturas/camera/` (ver lista na pasta).

### Pendências / avisos
- A tela de Configurações → Câmera ainda não existe (Agente 7): as chaves acima já funcionam e persistem.
- O replay do gol reproduz só posições (limitação do `MatchReplay`); em cenários de depuração (`--scenario=`) o início do
  replay mostra o teleporte do cenário.
- O rig não usa raycasts: estádios com geometria muito diferente do contrato (105×68, placas a +3/+4 m, arquibancada a
  +5,5 m) precisam ajustar `CameraBounds`.
- Em 1ª pessoa, outros jogadores muito próximos podem ocupar a tela (sem fade de oclusão de personagens).
- O plano "segurando a camisa" da contratação usa o adereço genérico do Animador (bloco liso na cor do clube).

## [3D] Agente 3D — Modelador de Personagens (refação completa) — 2026-12-03
### Entregue
- **Jogadores refeitos do zero, gerados 100 % em GDScript** (ArrayMesh + Skeleton3D + Skin). Nada vem de
  `assets/models/player/*`, do meshy nem do `hair_builder` antigo, que foram **removidos** junto com
  `tools/model_pipeline/`, `boot_studs.gd` e `shaders/body.gdshader`. `referencias/` só serviu de referência visual.
- **Corpo**: malha orgânica contínua (gaiola anatômica subdividida por Catmull-Clark: tronco, clavícula, deltoide,
  glúteo, joelho, tornozelo, mãos com 5 dedos no LOD0), 25 mil triângulos no LOD0.
- **Cabeça**: campo SDF (crânio, mandíbula, maçãs, nariz sólido com septo, asas, lábios, filtro, queixo, orelhas)
  amostrado por raios a partir de um centro, mais globos oculares separados (íris, pupila, córnea), pálpebras e
  pescoço costurado ao corpo. **Identidade** por blend shapes: os 12 rostos e 6 narizes do catálogo são combinações de
  ~20 formas (largura da cabeça, mandíbula, queixo, maçãs, nariz, lábios, olhos…), mais variação determinística por
  `appearance.seed` (o padrão é o hash da aparência), de modo que dois jogadores com o mesmo "rosto" não são clones.
  As 9 barbas são geometria com espessura (forma de blend) mais sombra de barba por fazer no shader. Sobrancelhas,
  cor dos olhos e lábios ficam no `skin.gdshader`.
- **Cabelos**: 15 estilos de geometria com mechas reais crescidas sobre o crânio (afro, cacheado, comprido, coque,
  crespo, curto, dreads, medio, moicano, ondulado, rabo, raspado, topete, trancas, undercut), com 3–6 mil triângulos
  no LOD0. Os 16 ids do catálogo mapeiam por `CgHair.STYLE_MAP`, e a careca não tem malha. As mechas acompanham o
  crânio (`follow`) e a franja é cortada acima das sobrancelhas. O shader tem brilho anisotrópico, AO por mecha,
  entradas por limiar (UV2.x) e grisalho.
- **Uniforme em geometria**:
  - camisa com gola redonda, V ou polo (`kit.collar`; o padrão é determinístico pelas cores do time), manga curta ou
    longa (goleiro), barra e costuras;
  - calção com cós e friso, meião normal ou alto, calça e sapato para técnico/terno.
  
  A pele coberta encolhe 4 mm no vertex shader (sem atravessar o tecido). No LOD1 e no LOD2, o corpo `body_kit`
  já vem sem a pele que o uniforme de futebol sempre cobre.
- **Chuteiras** (par 10–20 mil triângulos no LOD0): bico, biqueira, solado com recorte, travas redondas, lâminas,
  mistas ou society (cravinhos), língua, cadarços com laço, costuras e painéis. Há também tênis e sapato. O tipo vem
  de `AvatarCatalog.boot_style(id).studs`, e a cor e o desenho de `boots`/`boots_color`.
- **Rig mantido**: os mesmos 19 ossos com nomes fixos, repouso identidade, pose A, ≤ 4 influências por vértice
  (pesos normalizados, testados em todos os LODs). As 75 ações do Animador funcionam sem mudança, e a câmera em
  1ª pessoa continua escondendo a cabeça (test_camera passa).
- **Idades 15/18/adulto/veterano**:
  - forma `young`: mais baixo (1,68 m), cabeça proporcionalmente maior, ombros e peito estreitos, rosto mais cheio;
  - 18+: adulto;
  - 33+: papada, pálpebras, maçãs, barba por fazer, grisalho e entradas.
- **API pública intacta** (PlayerAvatar e CharacterFactory). Só houve adições: `kit.collar` e `appearance.seed`.
  `set_kit` refaz as malhas quando a combinação de peças muda.

### Arquitetura (scripts/models/chargen/)
- `cg_poly.gd`: utilitários (subdivisão, normais, smin/SDF).
- `cg_body.gd`: gaiola, pesos e densidades `DENS_HIGH/MID/LOW`.
- `cg_head.gd`: SDF da cabeça, grade de raios, olhos e orelhas.
- `cg_hair.gd`: estilos e crescimento das mechas.
- `cg_outfit.gd`: peças do uniforme e campos de cobertura.
- `cg_boot.gd`: calçados.
- `cg_build.gd`: monta o personagem (legado e caminho de teste).
- `cg_assets.gd`: cache em disco (`assets/characters/`), merge das peças, `body_kit`, `_shape_arrays`.
- **Blend shapes em `BLEND_SHAPE_MODE_NORMALIZED`, com posições e normais ABSOLUTAS.** Isto foi crítico: no modo
  RELATIVE o Godot *soma* a normal da forma à normal base, e pesos negativos de rosto viravam as normais das pernas
  (meião sumia, o rosto ficava manchado). Toda forma nova deve passar por `CgAssets._shape_arrays(pp, pos0, idx, nbase)`.
  O teste `_test_shape_normals` protege isso.
- **Materiais**: `skin.gdshader` (pele, lábios, sobrancelhas, olhos, barba por fazer, rugas e cobertura),
  `outfit.gdshader` (padrões da camisa, número, sujeira) e `hair.gdshader`. Não há texturas: toda variação vem de
  instance uniforms e da cor dos vértices, e as malhas são compartilhadas por todos os jogadores.
- **Por jogador**: corpo + 1 malha de roupa (peças e chuteiras mescladas) + cabelo, ou seja 3 draw calls, mais
  braçadeira, faixa e Label3D quando houver.
- **Regerar o cache** depois de mudar qualquer gerador (os `.res` estão versionados, 20 MB):
  `/opt/godot47 --headless --path . -s res://tools/build_characters.gd [-- body|hair|outfit|boots]` (~5–8 min).
- **Novo estilo de cabelo**: crie uma função em `CgHair` (use `_cap`, `_tufts` e `grow` com `follow`), registre-a
  em `STYLES` e em `STYLE_MAP`, rode `build_characters -- hair` e confira com
  `player_lookdev --view=cabelos`.
- **Nova gola ou chuteira**: acrescente em `CgOutfit` ou em `CgBoot.KINDS`, rode `-- outfit`/`-- boots` e confira
  com `--view=pecas --pecas=...` e `--view=calcados [--sola=1]`.

### Números
- Triângulos do jogador de futebol completo:

  | LOD | Total | Corpo | Uniforme + chuteiras | Cabelo |
  |---|---|---|---|---|
  | 0 | ~59 mil | 25 mil | ~28 mil | 3–6 mil |
  | 1 | ~7,7 mil (teto testado 8,5 mil) | 3,0 mil (`body_kit`) | 3,6 mil | 1,1 mil |
  | 2 | ~2,0 mil (teto 2,6 mil) | — | — | — |

- Desempenho medido com `perf_players` (estádio + 23 avatares animados; lavapipe/CPU sob xvfb, 1280×720, então vale
  o valor relativo):

  | Cenário | Antes ([3B]) | Agora | Diferença |
  |---|---|---|---|
  | Câmera de TV, ms/frame | 78,3–78,75 | **68,8–69,2** | −12 % |
  | Câmera de TV, draw calls | 55–58 | 76–80 | mais 1 malha de roupa por jogador perto |
  | Câmera de TV, triângulos | — | ~105–110 mil | — |
  | Câmera perto (`--close`), ms/frame | 117,7 | **87,9** | −25 % |
  | Câmera perto (`--close`), triângulos | — | 259 mil | — |

  Com `--lod=0` forçado em todos: 2,08 M triângulos, ~134 ms (cenário só de estresse).

### Como testar
- `tools/check.sh`: inclui `tests/test_character.gd` (257 verificações) com:
  - triângulos por LOD e peça;
  - 19 ossos, repouso identidade, bind poses e Skin compartilhado;
  - pesos normalizados com ≤ 4 influências;
  - rostos distintos e determinísticos, e o `seed` muda o rosto;
  - normais das formas (modo NORMALIZED);
  - idades: altura, proporção da cabeça, massa, barba por fazer, grisalho e entradas.

  `tests/test_models.gd` foi atualizado com os novos tetos.
- Lookdev: `tools/screenshot.sh res://scenes/dev/player_lookdev.tscn /tmp/x.png 4 1600x900 --view=<v>`, com `v` =
  frente, rosto, rostos, cabelos, chuteiras, calcados (`--sola=1`), pecas (`--pecas=shirt_v_curta,shorts`), idades,
  poses (`--anims=a,b`),
  uniformes ou lods. Outros args: `--acc=faixa,munhequeira`, `--hidebody`, `--noshapes`.
- Capturas em `docs/capturas/jogadores_v2/`:
  - rostos de frente e em 3/4: `rosto_frente_34*.png`, `rostos_variedade_1/2.png`;
  - cabelos: `cabelos_1/2.png`;
  - chuteiras de lado e pela sola: `chuteiras_lado.png`, `chuteiras_sola.png`;
  - corpo de frente, 3/4, perfil e costas: `corpo_frente_34_perfil_costas.png`;
  - idades: `idades_15_18_26_38.png`;
  - poses: `poses_corrida_chute_cabeceio_comemoracao.png`;
  - uniformes e LODs: `uniformes.png`, `lods.png`;
  - partida: `partida_22_000.png` (câmera de TV, 22 jogadores) e `partida_entrada_000.png` (entrada dos times, LOD1
    de perto).

### Pendências / autocrítica honesta (para o próximo agente e o dono)
- **Rosto**: melhorou muito em relação ao "boneco", mas ainda não é realista.
  - O terço inferior (mandíbula e boca) está pesado, e a região da boca ainda fica um pouco "inchada".
  - O tom de pele 0 (mais claro) estoura no lookdev.
  - A barba `cheia` tem uma borda horizontal dura no pescoço.
  - O pescoço tem artefatos de sombreamento na emenda com a cabeça.
  - A diferença entre 15 e 18 anos é sutil (altura e proporção da cabeça; o rosto quase não muda).
- **Cabelos**: moicano e crespo ainda ficam espetados demais, e os cabelos longos atravessam um pouco a gola em
  poses extremas.
- **Chuteiras**: ainda um pouco volumosas e altas no tornozelo, comparadas às de referência.
- **Orçamento**:
  - o LOD1 tem ~7,7 mil triângulos, acima do "~5 mil" pedido (só o corpo tem ~3 mil, e as roupas e chuteiras em
    geometria custam o resto);
  - o LOD0 (~59 mil) passa da faixa de 15–20 mil que o ORCAMENTO trata como guia, porque as metas por peça do pedido
    (corpo 15–25 mil, par de chuteiras 10–20 mil, cabelo 3–6 mil) somam mais que isso. É aceitável só porque o LOD0
    é usado apenas perto da câmera (< 12 m). Num aparelho fraco, considere LOD0 só em menus e cutscenes.
  - Os draw calls subiram de ~55 para ~78 na câmera de TV.
- Sem animação facial (o rig continua com 19 ossos). As expressões poderiam usar as blend shapes existentes no futuro.

### [3D] Rodada de polimento — 2026-12-03 (cabelo e chuteira únicos, modelo-alvo)
**Decisão do dono:** existe **um só corte de cabelo** (`curto`, "Curto texturizado") e **uma só chuteira**
(`CgBoot.BOOT_KIND`, baixa e afilada). A variação agora é **só de cor** (cabelo: cor e tom, incluindo o grisalho do
veterano; chuteira: cores e painéis).
- Os ids antigos continuam válidos e são mapeados para o modelo único, então saves antigos não quebram:
  - cabelo: `AppearanceIds.LEGACY_HAIR_STYLES` → `hair_style_id()` e `CgHair.STYLE_MAP`;
  - chuteira: o `studs` saiu do catálogo e todo tipo de chuteira vira `BOOT_KIND`.
- Os geradores, os `.res` e as telas de lookdev dos outros estilos foram removidos, e os testes foram ajustados.
- **Rosto**:
  - mandíbula em U, mais fina (gônio e ramo menores), com volume do orbicular e do bucinador; isso acabou com o
    "focinho/bico";
  - lábios finos e achatados, filtro e sulco nasolabial suaves;
  - pescoço mais estreito, com esternocleidomastoideo sutil e sem mancha sob o queixo;
  - dobra da pálpebra superior;
  - normais da pele vindas do **gradiente do SDF** (`CgBuild.head_normals`), o que acabou com as estrias e as bandas;
  - a faixa horizontal na altura dos olhos (um `step` no shader) foi corrigida;
  - densidade de linhas da malha suave (`row_pitches` por nós);
  - corrigido o sinal das normais nos blend shapes (`_shape_arrays`);
  - jovem (15 anos): rosto mais redondo, menos mandíbula e ombros mais estreitos.
- **Pele**: o tom 0 não estoura mais (compressão de luminância), poros sem aliasing (fade por `fwidth`), especular
  mais suave e sobrancelhas mais grossas e escuras.
- **Cabelo**:
  - casca escura, mais fitas com fibras em alpha scissor e brilho Kajiya-Kay;
  - franja curta, laterais curtas e topo com volume;
  - linha de implantação irregular pintada no couro;
  - triângulos: LOD0 4068, LOD1 1024, LOD2 304.
- **Chuteira**: perfil mais baixo, colarinho baixo e bico afilado. A pele do pé não atravessa mais o calçado.
- **Uniforme (alvo)**: gola V com debrum, 3 listras finas no ombro, calção mais longo e manga um pouco mais solta.
- **Lookdev** (`scripts/dev/player_lookdev.gd`):
  - novas vistas `close` (3 cabeças), `macro` (`--yaw --fov --dy`) e `alvo` (pose do modelo-alvo,
    `--th --ax --az --fx --fy`);
  - flags `--wire`, `--dbgnormal`, `--unshaded`, `--nohair` e `--noshadow`.
- **Bake rápido para iterar**: `CG_FAST=1 godot --headless -s res://tools/build_characters.gd -- body0` faz só o LOD0
  do corpo, com menos formas (~17 s, contra ~100 s do bake completo).
- **Capturas** atualizadas em `docs/capturas/jogadores_v2/`, mais a nova `comparacao_alvo.png` (referência × jogo,
  lado a lado).

**Autocrítica (o que ainda falta):**
- **Rosto**: ainda não é fotorrealista.
  - A boca tende a um meio sorriso.
  - O terço médio ainda é um pouco longo.
  - Os olhos ficam abertos demais.
  - As maçãs aparecem pouco sob luz frontal.
- **Comparação com o alvo**:
  - a camisa fica "inflada" no tronco;
  - com os braços para trás, a manga é engolida pelo tronco (é a pele/skinning da camisa: os braços não aparecem
    como na referência);
  - os quadris e coxas estão pesados;
  - o pescoço parece longo, e a cabeça um pouco pequena em relação à referência;
  - o cabelo ainda tem pouco volume no topo comparado ao alvo.
- **Cabelo**: a casca ainda brilha um pouco sob luz rasante, e há fitas soltas na borda lateral.
- **Chuteira**: falta mais definição da sola e dos cravos em close.

## [5B] Agente Gameplay — ajuste fino (bola fora, mão na bola, replay com ações, carreira) — 2026-12-03

### Entregue
- **Mais bola fora de jogo, com causa realista**:
  - **Erros de execução** (`footballer.gd`):
    - passes, lançamentos, cruzamentos, chutões, chutes e cabeceios erram mais conforme o atributo, a pressão e o
      cansaço (`fatigue_factor()`: até +60 % de erro com fôlego baixo);
    - o erro de chute cresce com a distância, e há um piso de erro absoluto (exceto pênalti e falta);
    - existe a "furada" (`_maybe_mishit`).
  - **Defesa** (`match.gd`):
    - desvios, bloqueios de chute e de cruzamento com o corpo (70 % dos bloqueios vão para a linha de fundo);
    - cortes perto do próprio gol que viram escanteio (`_concede_corner`, sempre por fora das traves);
    - desarme e cutucada que mandam a bola para fora perto das linhas;
    - domínio ruim sob pressão espirra para fora perto da lateral.
  - **IA** (`player_brain.gd`):
    - chutão de alívio para a lateral sob pressão (`touch_score`);
    - concessão de escanteio perto da própria linha;
    - cabeceio defensivo de raspão;
    - "escoltar" a bola que vai sair (`fb.shepherd`): não tocar a bola do adversário que já está saindo;
    - pontas abertos (`team_ai.gd`: posições largas em posse, de 27 a 31,5 m);
    - cruzamentos mais frequentes;
    - zona de chute e chute de primeira ajustadas.
  - **Goleiro**:
    - espalma para escanteio de 50 a 85 % das vezes;
    - soco quando a área está cheia;
    - segura menos as bolas fortes (`catch_lim`);
    - raio de defesa maior (laboratório: `tests/dev/gk_save_lab.tscn`).
  - **Faltas**: probabilidade por agressividade e por bote por trás; o jogador cai menos dentro da própria área e
    pendurado com amarelo. Vermelho direto só em lance muito grave.
- **Mão na bola**:
  - **Geometria**: ombro→cotovelo→mão pelos ossos UpperArm/Forearm/Hand do esqueleto (`Footballer.update_arms()`).
    Sem avatar (headless), é aproximada pela pose da ação (`_pose_spread()`: braços abertos no pulo de cabeceio, no
    carrinho, na disputa de ombro e na marcação).
  - **Intenção**: abertura (`arm_spread`) acima de 0,5. Bola à queima-roupa só conta com o braço muito aberto.
    Sem intenção, a bola só desvia e o jogo segue.
  - **Penalidade** (`MatchRules.on_handball`): dentro da própria área é pênalti, fora dela é tiro livre.
  - **Cartão**:
    - vermelho se impediu um chute no alvo;
    - amarelo se parou um ataque promissor (chute, cruzamento, enfiada ou lançamento) ou com o braço muito aberto.
  - **Registro**: estatísticas `handballs` (time e jogador), evento `handball` e `free_kick`/`penalty_awarded` com
    `{"handball": true}`, notificação, sinal `foul_committed` com `handball: true` e reação do banco. O goleiro
    dentro da própria área pode usar as mãos. `engine.handball_enabled` liga e desliga a regra.
- **Replay com ações** (`match_replay.gd`):
  - **Gravação**: cada clip disparado por jogador (`Footballer._play`/`play_anim`) é gravado com carimbo de tempo:
    chute, passe, drible, carrinho, mergulho, cabeceio, comemoração, domínio de peito ou de primeira, levantar.
    - Os dados guardados são o clip, o pé, a velocidade, o contact_time, a força, a altura, os laços, a direção e o
      ball_local.
    - Ficam em buffers circulares empacotados (256 eventos).
  - **Reprodução**: os animadores passam para `manual_update` e avançam em câmera lenta (`advance(delta*0.6)`).
    - Quando o tempo cruza o evento, o clip toca de novo com os mesmos parâmetros, num Dictionary reaproveitado.
    - A locomoção é reconstruída pela velocidade real gravada.
  - **Alocação**: nenhuma por quadro.
  - **API**: `step_playback(delta)` para testes e `actions_recorded`/`actions_replayed`/`last_replayed` para
    diagnóstico.
- **Carreira, proteção do `user_player`** (`control_mode == "single_player"` com `user_player_id`):
  - **Quando o técnico IA pode tirar**: só por lesão, por desempenho muito ruim (nota parcial abaixo de 4,6 depois
    dos 60') ou por cansaço extremo (fôlego abaixo de 12 % depois dos 70'). Ver `MatchEngine.is_protected_user` e
    `user_sub_reason`.
  - **Aviso**: `warn_user_sub(reason)` notifica, emite `user_sub_warning` e fixa um aviso laranja no HUD até a
    troca.
  - **Na troca**: sinal `user_substituted(reason)`. O HUD mostra o painel "Você foi substituído (motivo)" com
    "Assistir do banco" ou "Simular até o fim", que chama `choose_after_sub("watch"|"simulate")`.
  - **Assistir do banco**: câmera espectador com 1x/2x/4x.
  - **Simular até o fim**: `skip_to_end()`.
- **Bugs corrigidos no caminho**:
  - **Laço infinito de lateral**: o alvo de fallback ficava fora do campo, perto da bandeirinha, e a bola presa na
    mão ficava fora da linha. Agora as bolas de mão saem de `from` e o alvo é limitado ao campo.
  - **Intervalo repetido**: a detecção de bola fora depois de `_end_period` sobrescrevia HALF_TIME. Agora há guarda
    de estado no PLAYING.
  - **Excessos**: pênaltis (1,25 por jogo) e lesões (2,75 por jogo) caíram.
- **Ferramentas**:
  - `tests/dev/match_sim_runner.gd`: opções `--first`, `--seed0` e `--causes` (causa de cada bola fora),
    médias por partida e `handballs`.
  - `tests/dev/gk_save_lab.tscn`: laboratório de defesas do goleiro.
  - Cenário de captura `--scenario=handball`.
  - `--skip-entrance` (pula a entrada dos times nas capturas de cenário).

### Medição (IA×IA, 10 partidas de 2×5 min, `match_sim_runner -- --n=10 --half=5 --steps=60`, médias por partida)
| | Antes (4 partidas) | Depois, rodada 1 (seeds 0–9) | Depois, código final | Meta |
|---|---|---|---|---|
| Laterais | ~3 | 36,9 | 40,5 | 30–45 |
| Escanteios | ~0,5 | 5,4 | 5,5 | 8–12 |
| Faltas | 32 | 17,0 | 17,6 | 15–25 |
| Finalizações | 28 (64 % no alvo) | 20,2 (9,4 no alvo) | 18,5 (8,8 no alvo) | 20–28 |
| Gols | ~10 | 3,1 | 3,3 | — |
| Amarelos / vermelhos | 3,8 / 1 | 3,1 / 0,1 | 3,1 / 0,2 | — |
| Tiros de meta | ~3 | 8,8 | 7,7 | — |
| Mãos na bola | 0 | 0,2 | 0,2 | — |

**Causas da bola fora** (`--causes`, total da rodada final):
- lateral por chutão: 249;
- lateral por desvio: 98;
- tiro de meta por chute: 50;
- furadas: cerca de 150;
- escanteio por desvio: 30;
- escanteio por cabeceio: 10;
- escanteio por espalmada: 9.

**Leitura:**
- Laterais e faltas estão dentro da meta.
- As finalizações ficam no limite inferior: 18,5 a 20 por jogo, conforme a rodada.
- Os escanteios ficaram abaixo da meta, entre 5 e 7,5 por jogo. Tentativas de subir os escanteios, com mais cortes
  e espalmadas, inflavam os gols de escanteio ou os laterais. O próximo passo seria mais cruzamentos bloqueados na
  linha de fundo e chutes desviados.

### Testes (tests/test_match.gd)
- **Bola fora**: as 3 partidas IA×IA curtas precisam ter pelo menos 12 laterais e pelo menos 4 escanteios mais
  tiros de meta.
- **Mão na bola forçada** (`arm_spread_override = 1.0` mais a bola no braço):
  - fora da área: tiro livre com amarelo, estatística de time e de jogador, evento `handball` e `free_kick` com
    `handball`;
  - na área: pênalti com cartão;
  - com o braço junto ao corpo: não marca.
- **Replay com ações**: ações gravadas, reproduzidas, o replay termina sozinho, não mexe no estado da simulação e os
  buffers continuam pré-alocados.
- **Proteção do usuário**:
  - fôlego de 20 % não é motivo de troca, e 5 % depois dos 70' é;
  - um colega cansado é trocado e o usuário fica em campo;
  - lesão gera aviso e troca, o controle sai e "simular até o fim" termina a partida.

### Capturas (docs/capturas/partida/)
- `mao_na_bola.jpg`: zagueiro sobe de braço aberto no cruzamento.
- `mao_na_bola_penalti.jpg`: pênalti marcado com amarelo.
- `replay_chute.jpg` e `replay_mergulho.jpg`: o replay reproduz o clip de chute e o mergulho do goleiro.
- `escanteio_area.jpg`: área cheia no escanteio.
- Comando: `tools/match_capture.sh /tmp/c 2.93 4 0.05 --scenario=handball --cam=atras_do_jogador --cam-target=gk_away
  --skip-entrance '--shot-payload={"pending_match":{"user_side":"none"}}'`. Para o replay use `--scenario=goal` com
  `--at` entre 9 e 13.

### Pendências / avisos
- **Escanteios** abaixo da meta (ver acima).
- **Gols e finalizações dependem da duração**: os números acima são de partidas de 2×5 min reais (relógio de 90').
  Durações menores reduzem as contagens proporcionalmente.
- **Painel pós-substituição**: falta captura do painel, que só aparece na carreira com o usuário substituído.
- **Replay e substituições**: o replay grava o índice do jogador em `all_players`. Se houver substituição dentro da
  janela de 10 s, os eventos antigos podem cair no jogador errado. É raro, porque o replay só roda após gols.
- **Mão na bola no esqueleto real**: a abertura é medida pelos ossos. O limiar de 0,5 foi calibrado na aproximação
  da pose; vale reavaliar com mais partidas visuais.

## [7] Agente UI/UX — 2026-12-03
### Entregue
- **Tema único** `UITheme` (`scripts/ui/ui_theme.gd`): fundo azul-marinho/roxo (`NAVY`, `NAVY_2`, `PURPLE`, `BLUE_2`),
  destaques `RED` (ação principal/foco) e `LILAC`/`LILAC_2` (linhas de opção claras, estilo tela_3). Congelado em
  `assets/ui/tema.tres` — regenerar depois de mudar o script:
  `/opt/godot47 --headless --path . res://tests/dev/run_one_test.tscn -- --test=res://tools/build_ui_theme.gd`.
  Variações: `PrimaryButton`, `DarkButton`, `GhostButton`, `TabButton`, `RowArrow`, `ChipButton`, `CardPanel`,
  `GlassPanel`, `TitleLabel`, `HeaderLabel`, `InkLabel`, `SmallLabel`. Ícones vetoriais próprios (`UIIcon`/`UIKit.icon_texture`).
- **Escala/área segura**: viewport lógico 1280x720 + `canvas_items/expand` (20:9 vira ≈1600x720 lógico); `UIScreen`
  aplica `UIKit.safe_margins` (notch) e alvos de toque ≥ 56 px. Layouts que mudam com a largura: grade de opções da Partida
  rápida (2 colunas ≥ 1500 px lógicos), título do splash.
- **Controle**: foco sempre visível (moldura vermelha `focus_box`), A confirma, B volta (`UIScreen.on_back`), LB/RB trocam
  de aba (`UIKit.tab_step`). `tests/test_ui.gd` verifica que o foco alcança todos os focáveis de cada tela.
- **Telas**: splash (`scripts/boot/boot.gd`, tela_1: palco 3D noturno + bloco azul + "RUMO AO ESTRELATO"); menu principal
  (`scripts/ui/main_menu.gd`, tela_2); Partida rápida refeita (`quick_match_menu.gd`); Configurações (`settings_menu.gd` +
  `SettingsPanel`, 7 abas, tela_3); ESCOLHA SEU JOGADOR (`player_select.gd`); HUD da partida (touch + controle); pausa,
  substituições, configurações na partida, resultado (`match_result.gd`); editor do HUD de toque (`hud_editor.gd`).
- **Personalização visual removida** da UI do jogador (decisão do dono): não há editor de aparência em menus; a escolha é só
  entre os 5 modelos. `player_lookdev`/`model_showcase` continuam como ferramentas de dev.
- **Traduções**: textos em português passam por `tr()`/`UIKit.tr_ui`; `assets/i18n/ui.csv` (pt_BR/en, ≈95 chaves),
  registrado em `project.godot` (`[internationalization]`, fallback pt_BR). O idioma vem de `Settings.game.language` e é
  aplicado em `Settings._ready()` (sem isso o Godot usava o idioma do sistema).

### Componentes (scripts/ui/, scripts/ui/components/, scripts/ui/hud/) — vitrine em `scenes/dev/ui_showcase.tscn`
- Base: `UIScreen` (fundo, título fantasma, `body`, `make_bottom_bar`, `make_banner`, `preferred_focus`, `on_back`),
  `UIKit` (label/button/icon_button/hbox/vbox/panel/tr_ui/safe_margins/tab_step/color), `UITabs.setup(titles)/select/step`
  + `tab_changed`, `UISettingRow.selector/slider/toggle/action` + `set_items/set_value/step` e `value_changed`,
  `UIDialog.confirm/message/custom` (+ `closed(index)`, `open_count()`), `UIToast.show_toast(from, text, kind)`,
  `UISpinner`, `UIBackground` (estilos menu/splash_overlay…), `MenuStage3D` (palco 3D: `setup`, `add_player`, `aim_camera`).
- `UIMenuCard.create(title, icon, accent, sub, badge)` — cartão grande do menu; `TeamCrest.set_team(id, away)` — escudo
  genérico desenhado; `FlagChip.set_country(code)`.
- `PlayerCard.setup(d)` (+ `pressed`, `set_selected`); `RadarChart.set_values(labels, values, compare, max)`;
  `StatsGrid.setup(items, cols, highlights)`; `MatchStatsView.setup(result, cfg, user_pid)`;
  `SortableTable.setup(columns, rows)` (+ `sort_by`, `row_activated`); `TacticalBoard.setup(players, formation)`
  (`FORMATIONS`, `apply_formation`, `move_token`, `get_positions`, navegável por controle);
  `CalendarMonth.set_events/set_month/step_month` (+ `day_selected`); `NegotiationDialog.open(parent, offer)` (UIDialog com
  meta "offer"; `money()`).
- HUD: `HUDScoreboard`, `HUDRadar`, `HUDGamepad` (dicas com glifos lidos do InputMap), `HUDTouch` (6 botões contextuais
  ataque/defesa/goleiro, analógico flutuante, área de câmera, gesto de habilidade por arrasto em 8 setores, pausa no topo;
  `layout_dict()`/`load_settings()`/`reset()`).

### MatchHUD (mesma API de antes + extras)
`setup(engine)`, `show_result(r)`, `set_paused(p)`, `show_after_sub()` (inalterados) e novos `show_coach_message(text,
from, replies) -> UIDialog`, `show_banner(text, color, secs)`, `is_paused()`. Troca sozinho entre HUD de toque e dicas de
controle por `InputHub.active_scheme`. Dev: `--hud-demo=pause|subs|settings|result|coach|after_sub` (+ `--hud-demo-at=s`).

### Rotas do SceneRouter
| Cena | Payload |
|---|---|
| `res://scenes/menus/main_menu.tscn` | `toast` (texto exibido ao abrir) |
| `res://scenes/menus/settings_menu.tscn` | `tab` (id: match/controls/camera/graphics/audio/language/other), `return` |
| `res://scenes/menus/quick_match.tscn` | `tab` (0 times, 1 partida) |
| `res://scenes/menus/player_select.tscn` | `next`, `back` — **ponto de entrada da Carreira de Jogador** |
| `res://scenes/menus/match_result.tscn` | `result`, `config`, `next`, `demo` |
| `res://scenes/menus/hud_editor.tscn` | `return`, `tab` |
| `res://scenes/dev/ui_showcase.tscn` | `tab` (0..5), `open` (negotiation/message/toasts) |

**Escolha de jogador**: o menu abre `player_select.tscn` com `{"next": "res://scenes/career/player_creation.tscn",
"back": MAIN_MENU}`. Ao confirmar, `save_choice(id)` grava `appearance.model_id` (1..5) em
`GameState.session.new_player.appearance` e, se existir, em `GameState.career.player.appearance`; depois vai para `next`
com `{"model_id": id}` (se a cena não existir, volta ao menu com aviso). `ModelosDono` (`scripts/models/modelos_dono.gd`)
tem os 5 placeholders e o PONTO DE TROCA para os `.glb` do dono.

### Settings e partida (só acréscimos)
- `controls/radar` (bool), `controls/button_hints` (bool), `controls/touch_layout` (`{"slots": {S0..S5: [x,y]},
  "stick": [x,y]}`, frações da tela), além dos já existentes `hud_opacity`, `hud_scale`, `joystick_side`, `scheme`.
- Config da partida: `home_kit`/`away_kit` = "auto" | "principal" | "reserva" (`MatchEngine.kit_for`). A Partida rápida
  lembra as escolhas em `GameState.session.quick_match`.

### Como as Etapas 8 (Carreira de Jogador) e 9B (Carreira de Treinador) usam a UI
- Toda tela nova: `extends UIScreen`, monta em `_build()` dentro de `body`, define `ghost_title` e `preferred_focus()`;
  rodapé com `make_bottom_bar()`; textos via `UIKit.tr_ui` + chave no `ui.csv`.
- Carreira de Jogador: entrar por `player_select.tscn`; `PlayerCard`/`RadarChart` para atributos, `CalendarMonth` para
  agenda, `MatchStatsView` para pós-jogo, `NegotiationDialog` para contrato, `UIDialog.message` para mensagens do técnico
  (na partida: `MatchHUD.show_coach_message`).
- Carreira de Treinador: `SortableTable` (elenco/mercado), `TacticalBoard` (escalação/tática), `CalendarMonth`,
  `NegotiationDialog`, `StatsGrid`. O cartão "Carreira de treinador" do menu vai para `res://scenes/menus/manager_setup.tscn`
  (mostra aviso enquanto não existir).

### Como testar
- `tools/check.sh` (inclui `tests/test_ui.gd`: telas abrem, foco por controle alcança tudo, Configurações aplicam e
  persistem, HUD de toque → ações do InputHub, escolha de jogador grava `model_id`, `build_config` da Partida rápida,
  tabela/calendário/prancheta/radar).
- Só a UI: `/opt/godot47 --headless --path . res://tests/dev/run_one_test.tscn -- --test=res://tests/test_ui.gd`.
- Capturas: `docs/capturas/ui/` (26 telas × 2400x1080 e 1280x720), geradas com `tools/screenshot.sh` e `--shot-payload`.

### Pendências / avisos
- Os 5 modelos são placeholders do gerador procedural até chegarem os `.glb` do dono (ver `ModelosDono`).
- Tradução inglesa cobre os textos principais; textos novos sem chave aparecem em português.
- Glifos de controle são genéricos (A/B/X/Y); não há detecção de marca do controle.
- Nas capturas headless (lavapipe) o tempo do jogo corre mais devagar: por isso títulos/cartões não usam fade de alfa.
- Telas de Carreira (player_creation, manager_setup) não existem ainda: os cartões do menu levam a avisos.

## [3E] Agente 3E — Integração dos modelos do dono — 2026-12-03
### Entregue
- **Pasta do dono** `assets/jogadores_dono/` com `LEIA-ME.md` (guia em português simples): nomes `jogador_1..5.glb`
  (GLB preferido, glTF/FBX aceitos), 1 unidade = 1 m, ~1,80 m, origem entre os pés, frente ±Z (detectada pelos
  ossos), pose T ou A, convenções de esqueleto, nomes de material (Camisa, Camisa_Detalhe, Calcao, Meiao, Chuteira,
  Luvas; o resto fica intacto) ou um material "Uniforme" + `jogador_N_mascara.png` (R camisa, G calção, B meião,
  A chuteira), texturas ≤ 2048, tabela de erros e o `jogador_N.json` opcional (nome, apelido, altura_m/escala,
  rotacao_y, deslocamento, numero_offset, ossos, materiais, offsets_ossos, mascara, textura_max, usar_cor_de_vertice).
- **Importador/adaptador** (`scripts/models/owner/`):
  - `OwnerBoneMap` mapeia os 19 ossos do contrato por nome (Mixamo com `:`/`_`, Rigify DEF/ORG, metarig Blender,
    Unreal, Unity/VRM, Biped, o próprio contrato) e, para o que faltar, por hierarquia/posições (quadril = 2 cadeias
    descendo + 1 subindo; peito = 1º osso da coluna com 3 filhos; mão = osso com dedos). Ossos extras seguem o pai;
    osso que deforma vence; pescoço/clavícula/peito ausentes são sintetizados.
  - `OwnerModelAdapter.adapt()`: normaliza orientação (cima = quadril→cabeça; direita = coxas + braços) e escala
    (fora de 1,3–2,3 m → 1,80 m, com aviso), alinha cada segmento à pose A do contrato (`PlayerAvatar.joints`) e
    **assa o repouso**: skinning LBS da malha nessa pose, pesos dos ossos extras somados no ancestral mapeado (top 4)
    e esqueleto novo com base identidade. Resultado: as 75 ações do Animador rodam sem nenhuma conversão por frame.
  - LOD1/LOD2 por `ImporterMesh.generate_lods` compactados em ArrayMesh próprios (alvo ~6 mil / ~2 mil tri).
  - Cores do uniforme em `owner_kit.gdshader` (instance uniforms: shirt/shirt2/shorts/socks/boots/gloves, padrão
    listras/faixa/aros pelo CUSTOM0 = posição de repouso, sujeira); malhas e materiais compartilhados por todos.
  - `ModelosDono` (`build`, `owner_data`, `using_owner`, `has_owner_file`, `clear_cache`, `search_dir`): cache por id;
    arquivo ausente ou com erro → **placeholder procedural + `push_warning`**. `PlayerAvatar.build_owner(data, kit, lod)`
    e `avatar.owner_model`; o restante da API (bones, set_lod, set_kit, get_head_transform, número/nome nas costas)
    é igual.
  - Árbitro (`CharacterFactory.referee`) usa um modelo do dono quando o arquivo existe.
- **Importação para Android**: `tools/preparar_modelos_dono.gd` ajusta os `.import` da pasta (cena: sem animações do
  arquivo, LODs, tangentes, texturas embutidas extraídas; texturas `jogador_*`: VRAM ETC2/ASTC + mipmaps, size_limit
  2048 ou `textura_max`, normal map pelo nome). `tools/check.sh` roda isso antes do `--import` quando há modelos.
- **`tools/check_modelos_dono.sh [--dir res://…] [--saida pasta] [--sem-capturas]`**: prepara, importa, gera
  `relatorio.md` (ossos achados/faltando + tabela de mapeamento, altura/escala/orientação, correções, triângulos por
  LOD, superfícies→uniforme, texturas com compressão, RAM e tamanho no build) e capturas (xvfb-run + lavapipe) via
  `scenes/dev/modelos_dono_preview.tscn`: repouso, corrida, chute, passe, cabeceio, mergulho do goleiro e 2
  comemorações, com o placeholder do contrato atrás para comparar; `jogador_N_costas.png` com listras e número.
- **Fixtures** (gerados sem download, `tools/gerar_fixtures_modelos_dono.gd`): `tests/fixtures/modelos_dono/`
  `jogador_1.glb` (Mixamo `mixamorig:`, pose T, olhando +Z, metros, eixos Y-ao-longo-do-osso, dedos/Spine1/2,
  8 materiais nomeados, 52 mil tri) + `.json`; `jogador_2.glb` (Unreal com twist, cm, braços a 45°, olhando +X,
  eixos X, 1 material "Uniforme" + máscara); `jogador_4.glb` (sem esqueleto → fallback).
  Capturas e relatório em `docs/capturas/modelos_dono/fixtures/` (1: 52252/7516/3850 tri, adaptação ~115 ms;
  2: ×0,01 → 1,80 m, 7654/7654/1840 tri; RAM estimada 8,9 / 6,5 MB com 23 jogadores; build 1,2 / 0,4 MB).
  `docs/capturas/modelos_dono/relatorio.md` = pasta oficial (hoje vazia: 5 sem arquivo).
- **Sem envelhecimento visual**: `set_age` mantém a API e só guarda `avatar.age`; o corpo é sempre o adulto 1,80 m
  (exceto kit `outfit:"child"` < 15 anos, para o menino das cinemáticas). Testes de idade em test_character/test_models
  agora verificam que nada muda. A UI já não tinha personalização (só a escolha entre os 5 modelos, [7]).
- **Atribuição de modelo**: `model_id = 1 + hash(id) % 5` para todos; o modelo do usuário (`appearance.model_id`,
  ou `config.user_model_id`) é exclusivo dele no time dele (`ModelosDono.team_model`, `MatchEngine.model_id_for`,
  usado no spawn dos 22 e no banco); adversários podem repetir. `Footballer.build_visual(kit, lod, model_id)`.
- **Testes** `tests/test_modelos_dono.gd` (588 checagens): mapeamento Mixamo/Rigify/Blender/Unreal/Unity/VRM/Biped/
  contrato/hierarquia; fixtures (altura, pés em 0, frente −Z, segmentos na pose A < 2°, cm→m, texturas VRAM);
  **retarget**: posição final (normalizada pela altura) de cabeça, mãos, antebraços, pés, canelas e peito igual à do
  placeholder em 8 ações (corrida, chute, passe, cabeceio, mergulho, 2 comemorações, carrinho) < 4,5 % da altura, e
  skinning na CPU confirmando que a malha acompanha o osso; cores por instância, `set_kit`, slots por nome, malha e
  material compartilhados, máscara; LOD decrescente e `set_lod`; fallback (sem arquivo, sem esqueleto); exclusividade
  (helpers e motor da partida). `tools/check.sh`: CHECK OK.
### Pendências / notas
- Quando os `.glb` reais chegarem: copiar para `assets/jogadores_dono/`, rodar `tools/check_modelos_dono.sh` e olhar
  as capturas; ajustes finos vão no `jogador_N.json`.
- Exportação: excluir `tests/*` e `docs/*` do APK no `export_presets.cfg` (ainda não existe no repositório) — os
  fixtures somam ~2 MB.
- Na captura a pele do fixture 1 sai clara (cor de vértice linear do gerador de teste); modelos com textura não têm isso.
- O retarget alinha direções dos segmentos (não torção do osso); torção do antebraço/mão vem do modelo como está.
- FBX não foi testado com arquivo real (o importador do Godot 4.7 usa ufbx; o resto do pipeline é o mesmo).

---

## [8] Agente Carreira de Jogador — 2026-12-03

### Entregue
Modo **CARREIRA DE JOGADOR** completo, ligado ao cartão do menu principal (`main_menu.gd` → `career_slots.tscn`).
Fonte única de dados: o mundo continua em `GameData.world` (CompetitionRunner); a carreira fica em
`GameState.career` (dicionário com `mode:"player"`, `version`, `player_id`, `phase` base|pro|retired, contrato,
confiança do técnico, mensagens, temporadas, troféus, prêmios, seleção, ofertas, opções, log).

Fluxo:
1. **Slots** (`career_slots`) → novo / continuar / apagar (SaveSystem, 3 slots).
2. **Criação** (`player_creation`): nome, sobrenome, apelido, nacionalidade, posição (inclui GOL), pé, número,
   estilo de jogo (arquétipo com efeitos reais em atributos/Traits e no custo do upgrade). Sem escolha visual:
   aparência só `model_id` 1..5 (MODELOS_DO_DONO). O mundo é criado numa thread; clube formador do país do jogador.
3. **Filme da infância** (`intro_film`, Node3D): menino na várzea + olheiro (diálogo com legendas), pulável.
4. **Base 15–17** (CareerYouth): Sub-15/Sub-17/Sub-20 com liga própria simulada; proposta profissional aos 17–18
   (CareerMarket.check_pro_offers) → **contrato** (tela_5) → **apresentação** (`presentation`: camisa no gramado do
   clube + aperto de mão com o técnico no CT, diálogo). Modo `trophy` da mesma cena para títulos.
5. **HUB** (`career_hub`, tela_2): jogador 3D, próximo/último jogo, ação principal (Treino / Dia de jogo /
   Avançar semana), cartões Calendário, Upgrade, Mensagens, Contratos, Estatísticas, Seleção; confiança do técnico,
   Simular semana, salvar, opções.
6. **Semana**: 1 treino (minijogo 3D `training_drill` ou simulado, nota S/A/B/C/D → XP, chance +1 atributo,
   confiança) → jogos da semana (jogar 3D ou simular; titular/banco/fora pela confiança; `user_on_bench` +
   `user_sub_minute`) → `finish_week` (CompetitionRunner avança, propostas, seleção, aniversário, fim de ano,
   troféus/prêmios, autosave).
7. **Upgrade** (`career_upgrade`, tela_6): radar, 6 cartões (custo XP / atual / máximo pelo potencial, FOCO do
   arquétipo), AUTO, RESETAR, MELHORAR.
8. **Mensagens do técnico** (`career_messages`): respostas mudam confiança/moral. Na partida 3D a extensão
   `match_coach_link.gd` usa `show_coach_message` no intervalo/gols/substituição; as respostas voltam via
   `GameState.session["coach_replies"]`.
9. **Calendário** (`career_calendar`, tela_4): CalendarMonth do Agente 7 com jogos/treinos/janelas.
10. **Contratos** (`career_contracts`, tela_5): renovação, empréstimo, transferência, contraproposta, pedido de
    transferência, agente (5% do salário, propostas melhores), retorno de empréstimo, fim de contrato/agente livre.
11. **Seleção** (`career_national`): Sub-17/Sub-20 (CareerNational, datas FIFA) e principal (convocação do world).
12. **Estatísticas** (`career_stats`, tela_7): visão geral, temporada, histórico por ano/clube, prêmios e troféus,
    **Aposentadoria** (opcional a partir de 33; forçada aos 40 ou overall muito baixo).
13. **Opções** (`career_options`): duração da partida 2–90 min (10 min = 5+5; prorrogação = metade de um tempo),
    dificuldade, começar no banco, autosave, salvar, sair.
Idade só nos dados (sem envelhecimento visual). Save v3: o mundo vai em `user://world_N.bin`
(CompetitionRunner.save_world), migração v2→v3 e `PlayerCareer.migrate` para carreiras antigas.

### APIs / arquivos principais
- `scripts/career/player/player_career.gd` — **PlayerCareer** (estático): `ROUTES`, `create(spec, options, world_options)`,
  `start_with_world(spec, world, options)`, `player(c)`, `player_name(c)`, `is_active(c)`, `next_fixture(c)`,
  `pending_fixtures(c)`, `status_for(c, fx)`, `simulate_fixture(c, fx)`, `prepare_match(c, fx)` (MatchConfig com
  `control_mode single_player`, `user_on_bench`, `user_sub_minute`, `half_minutes`, `extra_half_minutes`, `extensions`),
  `resolve_returned_match(c)`, `apply_result(...)`, `train(c, drill, score01)`, `simulate_training(c)`, `finish_week(c)`,
  `auto_week(c)`, `agenda(c)`, `totals(c)`, `can_retire(c)`, `retire(c)`, `save(slot)`, `load_slot(slot)`, `migrate(c)`.
- Lógica: `player_archetypes.gd` (PlayerArchetypes), `career_coach.gd` (CareerCoach: confiança, escalação,
  mensagens), `training_grades.gd` (TrainingGrades), `career_upgrade.gd` (CareerUpgrade), `career_youth.gd`
  (CareerYouth), `career_national.gd` (CareerNational), `career_market.gd` (CareerMarket).
- UI: `career_screen.gd` (CareerScreen base: faixa do jogador, chips, `user_kit`, `user_model`, `demo_career`),
  `career_cine.gd` (CareerCine base das cinemáticas: estádio, pessoas, `play_dialog`, pular) e uma cena por tela
  em `scenes/career/player/`.
- Motor: `scripts/match/match.gd` ganhou `_load_extensions()` (scripts em `config.extensions` recebem `setup(engine)`).
- `scripts/autoload/save_system.gd`: SAVE_VERSION 3, `world_path(slot)`.

### Como testar
- `tests/test_player_career.gd` (95 verificações: criação, arquétipos, base, profissional, treino, upgrade,
  mensagens, banco, mercado, seleção, temporada completa, prêmios, aposentadoria, save/load/migração).
- `tools/check.sh` passa (CHECK OK).
- Capturas 2400x1080 em `docs/capturas/carreira_jogador/` (01 criação … 12 convocação, 10b aperto de mão).
  Payload de desenvolvimento `{"demo":"youth"|"pro"|"veteran"}` monta uma carreira de exemplo em qualquer tela
  (inclusive cinemáticas e `training_drill` com `{"drill":"finalizacao","auto":true}`).

### Onde o 9A (Carreira de Técnico) reaproveita
- `CareerScreen`/`CareerCine` (bases de tela e cinemática), `career_calendar` (agenda + CalendarMonth),
  `career_contracts` (cartões de proposta tela_5), `CareerCoach.add_message/answer` (caixa de mensagens — trocar o
  remetente por diretoria), `PlayerCareer.agenda`, `apply_world_lineup`, `league_awards`, o save v3 com mundo em
  arquivo separado e o mecanismo `config.extensions` do motor para ligar UI de carreira dentro da partida.
- A carreira de técnico deve usar `mode:"coach"` em `GameState.career` (PlayerCareer.is_active só aceita "player").

### Pendências / avisos
- A camisa segurada na apresentação é um bloco simples (pose `hold_shirt` do Agente 6/4); um modelo de camisa
  dobrada melhoraria o plano.
- Seleção principal depende da convocação do world (CompetitionRunner); jogos da seleção principal são simulados
  pelo world, só os de base têm fixture próprio jogável.
- Minijogos de treino são 3D simples (finalização, passe, drible, velocidade, cabeceio, reflexos, defesa); vale
  um polimento de animação/áudio (Agente 10).
- Balanceamento de XP/propostas/prêmios foi feito por simulação de temporadas no teste; revisar com QA (Agente 11).

---

## [9A] Agente Sistemas do Modo Treinador — 2026-12-03

**Escopo:** núcleo de regras da Carreira de Técnico, sem telas completas. Os 14 módulos ficam em `scripts/career/manager/`.
A fachada é `ManagerCareer`; a 9B (telas) e a 9C (partida 3D) só precisam dela. Os módulos internos podem ser lidos
para exibição.

### Fonte única e onde cada dado mora
- **`GameData.world`** guarda clubes, jogadores, escalação (`teams[t].lineup/bench`, com `manual = true` no clube do
  técnico), a tática ativa (`teams[t].tactics`), a familiaridade (`teams[t].familiarity`), o bônus do técnico
  (`teams[t].manager_bonus/card_factor`) e as finanças de todos os clubes (`teams[t].finance`).
- Também no world: livres (`world.free_agents`), emprestados (`world.loans`), `world.market_stats`, a personalidade
  (`players[p].personality`) e a marca do usuário (`world.user = {team_id, player_id:"", manager:true}`).
- **`GameState.career`** (kind `"manager"`, mode `"career_manager"`) guarda só o estado do técnico: `manager` (XP,
  nível, habilidades, reputação, troféus), `contract`, `board`, `events`, `news`, `press`, `training`, `market`
  (negociações), `youth` (olheiros/promessas), `season`, `seasons`, `job_offers` e `tactic_presets`.
- O world nunca é copiado. Um jogador só muda de clube por `TransferMarket.execute`, que valida tudo antes e depois
  chama `CompetitionRunner.transfer_player`. Assim nenhum jogador fica em dois clubes.

### API da fachada (`ManagerCareer`), todas `static`, com `c = GameState.career`
| Grupo | Funções |
|---|---|
| criação | `clubs_for_setup(país, prestígio_máx)`, `create(spec, opções, world_opts)`, `start_with_world(spec, world)`. O spec é `{name, nationality, age, club_id, seed, start_year}`. |
| estado | `is_active`, `employed`, `club_id`, `club_name`, `manager_name`, `dashboard(c)` (painel do hub), `inbox(c)` (pendências `{kind, ref, title, text, actions}`), `refresh_summary` |
| tática | `tactics(c)`, `set_tactics(c, t)` (trocar a formação tira 40 % da familiaridade), `save_preset/load_preset`, `TacticsData.apply_quick(t, "segurar_resultado"\|"equilibrar"\|"buscar_vitoria")` |
| elenco | `squad(c)` (linhas com status, moral, condição e contrato), `set_lineup(c, xi, banco)` (validado), `auto_lineup(c)`, `set_captain(c, pid)` |
| jogos | `week_fixtures(c)`, `next_fixture(c)`, `simulate_fixture(c, fx)`, `prepare_match(c, fx, "team"\|"spectate")` → MatchConfig com `home_tactics/away_tactics`, `resolve_returned_match(c)`, `apply_match_result(c, info, res)` |
| treino/base | `set_training(c, foco, intensidade)`, `train_now(c)`, `promote_youth(c, pid)`, `sign_prospect(c, id)`, `YouthAcademy.assign_scout(...)` |
| mercado | `make_offer(c, pid, taxa, salário, anos, "compra"\|"emprestimo"\|"livre", semanas_empr, opção)`, `respond_offer(c, deal, "accept"\|"reject"\|"counter", taxa)`, `TransferMarket.accept_counter/improve`, `renew_player`, `release_player`, `TransferMarket.search(world, c, filtros)` |
| diretoria/carreira | `accept_renewal(c)`, `accept_job(c, tid)`, `resign(c)`, `learn_skill(c, id)`, `press_answer(c, coletiva, q, a)` |
| semana | `finish_week(c)` → `{week, results, events, news, sacked, ai_market, finance, training}`; `auto_week(c, assistente)` faz `finish_week` com decisões automáticas (usado em testes e pelo botão "simular semana") |
| save | `save(slot)`, `load_slot(slot)`, `migrate_world(w)`, `migrate(c)` |

**Ordem do laço semanal (`finish_week`):**
1. Escalação válida.
2. Treino, se ainda não feito.
3. Jogos pendentes do técnico: simulados, ou os já jogados no 3D.
4. `CompetitionRunner.advance_week`, que cuida do resto do mundo e da virada anual.
5. Finanças, elenco (crises) e base.
6. Mercado: empréstimos, IA e propostas.
7. Elenco mínimo, inclusive dos clubes da IA.
8. Troféus e fim de temporada.
9. Diretoria: reunião, ultimato, demissão, renovação e vagas.
10. Imprensa, depois notícias.

### Eventos (`CareerEvents`)
- Todo fato é gravado uma vez, no momento em que acontece, em `c.events.list` (são mantidos 700).
- Formato: `{id, week, year, date, type, teams, players, data}`.
- Consulta: `CareerEvents.query(c, {type, team, player, since_id, since_week, limit})`, do mais novo para o mais antigo.
- Tipos: `match`, `injury`, `red_card`, `transfer`, `loan_return`, `option_exercised`, `release`, `contract_expired`,
  `contract_renewed`, `transfer_interest`, `offer_received`, `offer_rejected`, `transfer_request`, `player_unhappy`,
  `squad_conflict`, `position_dispute`, `youth_promoted`, `prospect_found`, `prospect_signed`, `trophy`, `season_end`,
  `board_goals`, `board_warning`, `board_meeting`, `manager_sacked`, `manager_hired`, `manager_contract`, `job_offer`,
  `press`, `level_up`, `promoted`, `relegated`, `bad_run`, `league_leader`, `budget`, `retired`, `world_news`.
- O `data` de cada tipo está no cabeçalho de `career_events.gd`.
- **Notícias** (`News`) e **coletivas** (`Press`) são geradas só a partir desses fatos. Cada notícia guarda o
  `event_id`. `News.verify(c, world)` confere placares, destinos de transferência, rescisões e promoções contra o world.

### Fórmulas principais (o detalhe está no cabeçalho de cada módulo)
- **Simulação:**
  - λ ∝ exp(0,046·(ataque − defesa)).
  - A tática (`TacticsData.sim_modifiers`) mexe em ataque, defesa, meio, posse e cartões:
    - mentalidade: ataque +3,2·m e defesa −2,6·m;
    - pressão: meio e defesa +(p − 0,5)·4.
  - A linha defensiva e o estilo também entram. Familiaridade (0–100) vale ±2 e o Estrategista +0,6 por nível.
  - Quem joga fora de posição usa `Ratings.overall_at`.
  - Moral e condição contam para todos os times: `(moral − 70)·0,05 + min(condição − 92, 0)·0,15`.
- **Moral pós-jogo:** (±4 pelo resultado + (nota − 6,5)·2) × sensibilidade da personalidade × Motivador. Clássico ×1,5.
- **Condição pós-jogo:** −22·min/90·(1,25 − fôlego/200) × desgaste da tática.
- **Treino:**
  - O XP de `Progression.training_xp` é multiplicado pela intensidade (0,6 / 1 / 1,35), pelo profissionalismo, pelo
    Formador e pela estrutura, e é gasto na hora nos atributos do foco.
  - Lesão: 0,2 / 0,6 / 1,4 % por semana. Familiaridade: +12 no treino tático.
- **Mercado:**
  - O vendedor aceita a partir de 97 % do pedido, e com 80 % ou mais devolve uma contraproposta.
  - Pedido = valor × fator de contrato × titular 1,25 × (pediu para sair 0,8) × (vendedor no vermelho 0,85).
  - O jogador decide pela vontade de mudar (ambição, lealdade, prestígio, papel esperado, reputação do técnico) e pelo
    salário pedido.
  - Uma mudança por janela por jogador. A janela fica aberta nas semanas 0–7 e 26–35. Livres podem ser contratados
    fora da janela.
- **Finanças:**
  - Invariante: `balance == initial + carry + Σledger`. Taxa: o que um clube paga, o outro recebe.
  - Despesas semanais: folha + técnico + staff + base.
  - Receitas: TV, patrocínio e bilheteria (capacidade × ocupação pelo humor da torcida).
  - Prêmios por posição e por títulos.
- **Diretoria:**
  - Confiança após o jogo: += (pontos − pontos esperados)·2,2.
  - Reunião a cada 4 semanas. Abaixo de 30, ultimato. Abaixo de 15 com ultimato, demissão.
  - No fim da temporada: meta principal falhou e confiança abaixo de 45, demissão. Rebaixado, demissão.
  - Um clube aceita o técnico se a reputação for ≥ 18 + 12·(prestígio − 1).
- **Personalidade:**
  - Cinco traços de 1 a 20, determinísticos por id + nome, gerados por `SquadGenerator.make_personality` sem consumir
    o RNG da geração. Os worlds gerados ficam idênticos aos de antes.
  - Saves antigos são migrados com a mesma função e dão o mesmo resultado.

### Integrações feitas em sistemas existentes (aditivas)
- **`MatchSimulator`:** contexto opcional `tactics/familiarity/manager_bonus/card_factor`. Moral e condição contam para
  todos. A posse passou a ficar entre 25 e 75.
- **`CompetitionRunner`:**
  - `repair_manual_lineup`: a escalação manual do técnico é respeitada e só tem os indisponíveis trocados.
  - `team_context` repassa a tática.
  - O `yearly_update` não renova contratos nem repõe o elenco do clube do técnico (isso é decisão dele), e não renova
    contratos de livres.
  - `fixture_info` ganhou `ko_slots/stage_type`.
  - `record_result` aceita `minutes` int do resultado 3D. Isso corrige um crash latente em `_apply_stats`.
- **`SaveSystem`:** `SAVE_VERSION` 4. O v3 → v4 chama `ManagerCareer.migrate_world` e `ManagerCareer.migrate`.
- **`GameState.is_manager_career()`.**
- **`SquadGenerator.make_personality`.**
- **`scenes/menus/manager_setup.tscn`** (`scripts/career/manager/ui/manager_setup.gd`): criação mínima com nome,
  nacionalidade, país do clube, prestígio máximo e clube. Gera o world numa thread, salva no 1º slot livre e abre
  `ManagerCareer.ROUTES.hub`. Sem o hub, volta ao menu com um aviso. O cartão "CARREIRA DE TREINADOR" do menu já
  apontava para essa rota.

### Como a 9B usa
- **Hub:**
  - `dashboard(c)` traz data, próximo jogo, tabela, confiança, metas, finanças, reputação/XP, contagem da inbox e as
    últimas notícias.
  - `inbox(c)` traz as ações com seus `actions`.
  - O botão "Avançar" chama `finish_week(c)`.
- **Telas:**
  - Elenco: `squad(c)`.
  - Tática: `tactics`, `set_tactics` e `TacticsData.FORMATIONS/ROLES/slot_positions`. Para o campinho, usar o `TacticalBoard` da 7
    com `TacticsData.slot_positions`.
  - Treino: `TrainingPlan.FOCI/INTENSITY`.
  - Mercado: `TransferMarket.search`, `make_offer`, `inbox`. O `NegotiationDialog` da 7 mostra deal/counter.
  - Finanças: `ClubFinance.summary`. Base: `YouthAcademy.players/prospects/scouts`.
  - Diretoria: `Board.state(c)`. Imprensa: `Press.pending(c)` + `press_answer`. Notícias: `News.latest(c, n)`.
  - Habilidades: `ManagerProgression.skill_rows(c)` + `learn_skill`.
- **Regras para as telas:**
  - Nunca editar o world direto: sempre pelas funções acima, que validam e geram os fatos.
  - Salvar com `ManagerCareer.save(slot)` (de preferência no fim de cada `finish_week`).

### Como a 9C usa
- `var fx := ManagerCareer.next_fixture(c)`, depois `var cfg := ManagerCareer.prepare_match(c, fx, "spectate"|"team")`.
- Na sequência: `GameState.pending_match = cfg` e entrar na cena da partida.
- O cfg traz `home_tactics/away_tactics` no formato do `TeamAI.apply_tactics`, com as escalações reais do world.
- O adversário recebe uma tática coerente com o técnico da IA (`TacticsData.for_ai_manager`).
- Mudanças rápidas durante o jogo: `TacticsData.apply_quick` + `TacticsData.to_match` aplicados ao TeamAI do usuário.
- Na volta: `ManagerCareer.resolve_returned_match(c)` registra o resultado. Uma partida abandonada é simulada. Depois
  vêm todas as consequências (moral, diretoria, XP, fatos). Em seguida, `finish_week(c)`.

### Testes e medições
- `tests/test_manager.gd` roda no smoke e tem 84 verificações. Usa o world reduzido BRA_1 + BRA_2 e cobre:
  - personalidade em todos, determinística, com migração;
  - criação e MatchConfig com táticas;
  - tática alterando a simulação: buscar vitória marca e sofre mais; fora de posição e cansaço pioram o time;
  - treino subindo atributos, condição e familiaridade;
  - mercado: proposta baixa recusada, compra com taxa conservada, segunda mudança na janela bloqueada sem efeito,
    sem orçamento, rescisão, livre, renovação, empréstimo e devolução;
  - **3 temporadas** como técnico com checagem semanal: sem duplicados, elencos válidos (18–32, ≥ 2 goleiros),
    finanças consistentes e notícias coerentes;
  - IA com 58+ transferências reais (44+ entre clubes da IA registradas como fato), além de livres e empréstimos;
  - regra de demissão;
  - save/load no meio da temporada, continuando depois;
  - save **v3 antigo** sem personalidade nem chaves novas, migrado e rodando;
  - demissão por ultimato e novo emprego depois.
- **World reduzido** (BRA_1 + BRA_2, desktop headless):
  - semana média de 56 ms (pior 331 ms, na virada anual) e temporada de cerca de 3 s;
  - criação em 0,25 s, save em 0,19 s e load em 0,14 s;
  - um jogo simulado em cerca de 0,55 ms.
- **World completo** (439 times, 11 180 jogadores), medido com `tests/dev/bench_manager.gd`:
  - criação em 3,6 s;
  - semana média de 230 ms (mediana 210, p90 314, pior 951 na virada anual);
  - temporada de cerca de 12 s;
  - save de 0,48 s.
- Num celular médio (3–5× mais lento), a estimativa é de 0,7–1,2 s por semana e 40–60 s por temporada inteira
  simulada. Isso é aceitável para "simular semana", mas o fim de semana deve ter um spinner ou rodar numa thread.

### Pendências e observações
- As telas do hub/tática/mercado/etc. ficam com a 9B, e a integração da partida 3D com a 9C. (Feito na 9B: ver [9B].) A rota
  `scenes/career/manager/manager_hub.tscn` ainda não existe.
- Os clubes da IA só ganham tática nos jogos contra o técnico. A simulação em massa continua sem tática para manter a
  calibração das ligas.
- O ledger detalhado só existe para o clube do técnico. Os clubes da IA têm saldo e totais da temporada.
- A virada anual (semana 27) é o pico de tempo e é candidata a rodar numa thread.
- `world_news` traz as manchetes resumidas do `CompetitionRunner`, que são fatos do mundo e não do técnico.

## [3F] Agente 3F — Integração de personagem (auto-rig de modelos sem esqueleto) — 2026-12-04
### Entregue
- **jogador_1 = `assets/jogadores_dono/export_Meshy_AI_2026-12-03_94242a.glb`** (Meshy AI: 352 038 tri, 175 989
  vértices, só POSITION/NORMAL, sem esqueleto/UV/material). O original fica **intacto** na pasta como fonte
  (`.import` com `importer="skip"`: o Godot não importa nem empacota). `jogador_1.json` liga o arquivo ao número
  (`"arquivo"`).
- **Pipeline offline reprodutível** `tools/modelos_dono/` (Python; `processar.py` é a entrada):
  - `malha.py`: carrega, **normaliza** (frente achada pelos pés: o Meshy olha para +Z → 180°; 1,903 m → 1,80 m;
    pés em y = 0; x centrado nas pernas, z no quadril), decimação quádrica ponderada (pymeshlab) e decimação que
    respeita as costuras de UV.
  - `esqueleto.py`: **19 juntas do contrato** por cortes da malha (pescoço = fatia mais estreita; tornozelo/punho =
    seção mais fina; joelho/cotovelo por proporção; axila; clavícula na direção do contrato). Coluna/pescoço seguem
    os offsets de z do contrato para o adaptador não "endireitar" a postura (correções 0–6°, braços 69° T→A).
  - `pesos.py`: **difusão de calor** (Pinocchio) com visibilidade por raio (embree): ≤ 4 influências, < 1 % zerado,
    soma 1; transferência baricêntrica para os LODs.
  - `regioes.py`: **pele, cabelo, camisa, calção, meião, chuteira, solado** por perfis de vinco/raio, degrau da
    silhueta por setor (`borda_degrau`: bainhas, mangas, topo do meião relativo ao corte mínimo do setor) e corte
    mínimo (max-flow) na gola, cabelo, meião e chuteira; `_sem_espinhos` limpa as bordas.
  - `bake.py`: UV (xatlas), tangentes, **normal map tangent-space e AO** assados da malha de 352k no LOD0, albedo
    por região × AO (degradê do cabelo raspado), **máscara RGBA** (R camisa, G calção, B meião, A chuteira) e ORM.
    Rótulo pelo ponto mais próximo; normal/AO por raio; texels vazios preenchidos pelo vizinho válido.
  - `glb.py`: grava o GLB com os **nomes de osso do contrato** (o adaptador 3E reconhece como convenção
    "contrato"), skin, material "Uniforme" (metallic 0) e nós `jogador_N`, `jogador_N_LOD1`, `jogador_N_LOD2`.
  - Cache por hash (arquivo + JSON + código): `tools/check.sh` roda o processador antes do import e só refaz o que
    mudou (~38 s por modelo). Sem as libs Python, usa o que está no git.
- **Importador (só acréscimos)**: `ModelosDono.owner_file` prefere `processados/jogador_N.glb`; a máscara é procurada
  ao lado do modelo; JSON de ajustes do original (escala/rotação/ossos) não é reaplicado no processado;
  `OwnerModelData.lods_premade` e `auto_rig_source`. `OwnerModelAdapter`: nós `_LOD1/_LOD2` viram os LODs prontos
  (`premade_lod_level`, `_use_premade_lods`) e, com eles, o LOD0 **não** recebe LODs automáticos do Godot.
  `preparar_modelos_dono.gd` também configura `processados/` (ETC2/ASTC + mipmaps; máscara **sem mipmaps e sem
  fix_alpha_border**).
- **Resultado** (`processados/jogador_1_info.json`): LOD **30 000 / 7 000 / 2 000** tri (18 862 / 5 853 / 2 149
  vértices), altura 1,81 m, bordas: chuteira 0,107 m, meião 0,52, calção 0,63, camisa 0,919, mangas 0,18 m do
  ombro, pescoço 1,596. Adaptação no jogo ~130 ms (uma vez).
- **Custo** (relatório `docs/capturas/modelos_dono/relatorio.md`): malhas 1,9 MB + texturas 15,1 MB (albedo e normal
  2048 com mipmaps, máscara 2048 sem mipmaps, ORM 512; compartilhadas) + 0,28 MB por jogador → **23,3 MB** com 23
  jogadores; **13,3 MB** no build Android. `perf_players` (lavapipe, CPU — só vale a comparação), 22 jogadores +
  árbitro: placeholder 69–70 ms/quadro, 70–80 draw calls → jogador_1 **66 ms**, 38 draw calls (1 superfície);
  câmera perto: 103–107 → **83–84 ms**. VRAM de texturas +12 MB (43,6 → 55,7 MB). `--modelo=N` nova opção.
- **Capturas** `docs/capturas/modelos_dono/jogador_1/`: `tres.png` (frente/perfil/costas), `rosto.png`,
  `comparar.png` (original cinza × no jogo em T e em A), `poses.png` + `poses_perto_1/2.png` (corrida, chute, passe,
  cabeceio, mergulho, 2 comemorações), `lods.png`, `uniformes.png`, `escolha_seu_jogador.png`,
  `partida_transmissao.png` e `partida_perto.png` (22 jogadores do modelo com uniformes de 2 times + goleiros).
  Mais `docs/capturas/modelos_dono/jogador_1.png`/`_costas.png` do `check_modelos_dono.sh`.
  Cena de conferência: `scenes/dev/jogador_dono_lookdev.tscn` (`--view=tres|frente|perfil|costas|34|rosto|lods|
  uniformes|comparar|poses`, `--anims=`, `--kit=`, depuração `--sem-normal --sem-albedo --slot=N --wire`).
- **Testes** (`tests/test_modelos_dono.gd::_test_auto_rig`): original sem skin, processado usado, convenção contrato e
  19 ossos, altura, LODs prontos nas faixas, LOD0 sem LODs do Godot, pesos somando 1 em todos os LODs, 6 regiões
  com > 1000 vértices em ordem de altura, máscara com os 4 canais, malha acompanha mão/pé/cabeça em 3 ações, set_lod.

### Como processar os próximos modelos
1. Copie o arquivo do Meshy (qualquer nome) para `assets/jogadores_dono/` e crie `jogador_N.json` com
   `{"arquivo": "<nome>.glb", "nome": "...", "apelido": "..."}`.
2. `tools/check_modelos_dono.sh` (processa, importa, gera relatório e fotos). Olhe `jogador_N.png`/`_costas.png`; para
   o detalhe use `tools/screenshot.sh res://scenes/dev/jogador_dono_lookdev.tscn /tmp/x.png 6 1600x900 --modelo=N
   --view=comparar` (e `rosto`, `poses`).
3. Se uma borda de peça ou junta sair errada, ajuste `regioes`/`juntas` no JSON (LEIA-ME seção 9) e rode de novo.
4. Commite `jogador_N.json`, o original (+ `.import` skip) e `processados/` (o build usa só o processado).

### Limitações conhecidas
- Cores vêm das **peças detectadas**, não de textura (o Meshy veio sem cor). Escudo, número e costuras aparecem pelo
  normal map (relevo), não pintados. Pele/cabelo usam um tom fixo (`bake.CORES`).
- A gola tem um friso claro (é o relevo da ribana pegando luz) e a borda fica levemente serrilhada no LOD0.
- Pose do arquivo em T: ombro/axila usam LBS puro; em poses extremas (braços cruzados no peito) o volume do ombro
  infla um pouco e os antebraços podem atravessar o peito (é a animação feita para o placeholder, mais magro).
- Detecção pensada para jogador de futebol de uniforme (camisa de manga curta, calção, meião alto, chuteira). Manga
  comprida, calça ou cabelo longo pedem ajustes no JSON.
- O teste "gols acontecem" (test_match, partidas IA×IA) é estocástico e falhou 1 vez em 3 execuções aqui; não tem
  relação com os modelos.


### Rodada 2 (pedido do dono: "está sem rosto")
- **Rosto procedural** (`tools/modelos_dono/rosto.py`, só quando o arquivo não tem textura): mapa de profundidade do
  rosto → nariz, olhos (órbitas) e linha da boca; **globos oculares de verdade** (esferas de 12 mm nas órbitas,
  2 × 1280 tri na original e 2 × 320 no LOD0, peso 100 % no Head); albedo pintado com esclera, íris com fibras
  (`"cor_olhos": [r, g, b]` no JSON), pupila, limbo, sombra da pálpebra, reflexo, cílios, dobra da pálpebra,
  sobrancelhas com fios, lábios com cor e linha da boca, bochechas/nariz/orelhas rosados e barba rala (`"barba"`).
  Rugosidade baixa nos olhos e nos lábios (ORM agora 1024). A cabeça ocupa 2,2× mais área no atlas.
- **Cabelo**: fios e mechas no albedo, mais fosco; degradê do raspado em pontinhos e sem a linha dura da têmpora;
  casca do topete (lados) vira cabelo pelo teste do raio para dentro.
- **Corrida/3ª pessoa**: modelos auto-rigados recebem `aducao_bracos` = 9° (braços mais junto do corpo que a pose A
  do contrato; ajustável no JSON) e os dedos da pose T são curvados 38° (`"curvar_dedos"`), mão relaxada.
- **Gola/bainhas**: decimação 4× mais densa a até 8 mm das bordas entre peças e rótulo do bake só de faces externas
  (a pele do pescoço escondida por baixo da gola não "vaza" mais) → gola redonda, sem o entalhe.
- **Meshy COM textura**: `malha.carregar` lê UV + baseColor; o bake usa a cor do arquivo em pele/cabelo/olhos e a
  luminância (cinza) no uniforme, e pula o rosto procedural e os globos.
- Capturas novas: `rosto_v2.png`, `corrida_costas_lado_frente.png`, `partida_3a_pessoa.png` (perf_players
  `--modelo=1 --terceira`), `comparar.png`/`tres.png`/`rosto.png`/`poses.png` atualizados. Processamento ~65 s.
- Pendências: uma "aba" do topete na têmpora esquerda continua com cor de pele; o friso da gola ainda pega um pouco
  de brilho do normal map; o rosto é pintado (sem textura real do Meshy) — com a textura do Meshy o resultado deve
  ser mais fiel.

### Sugestões
- Exportar do Meshy **com textura** e projetar a cor dela no albedo (mantendo a máscara para o tint do time).
- Máscara em 1024 economiza 3 MB de VRAM por modelo se o orçamento apertar (a borda fica mais "pixelada").
- Rig de dedos (hoje a mão é um osso só) e osso de torção do antebraço para punhos mais limpos.

## [9B] Agente 9B — Telas do Modo Treinador — 2026-12-04
### Entregue
- 13 telas 2D em `scenes/career/manager/manager_<nome>.tscn` (script em `scripts/ui/manager/manager_<nome>.gd`). Todas
  usam só o tema e os componentes centrais (UIScreen, UIKit, UITheme, UITabs, UISettingRow, SortableTable,
  TacticalBoard, CalendarMonth, PlayerCard/RadarChart, StatsGrid, NegotiationDialog, UIDialog, UIToast, UIMenuCard,
  UISpinner). Não há estilo solto por tela.
- Todos os dados passam pela fachada `ManagerCareer`. As telas não editam o world direto.
- Base comum:
  - `ManagerScreen` (`scripts/ui/manager/manager_screen.gd`) estende UIScreen. Lê `GameState.career` e monta o layout
    padrão: faixa de título, faixa do clube, conteúdo e barra inferior com voltar.
  - B/Esc volta ao hub. A tática pergunta antes se há alterações sem salvar.
  - Sem carreira (ou sem clube, quando a tela exige clube) mostra um aviso com um botão. As cenas abrem vazias no
    smoke test.
  - `ManagerUI` (`manager_ui.gd`) reúne os utilitários:
    - conversão prancheta ↔ frame do TacticsData;
    - widgets: chip, seção, medidor, linha de jogo e linha de lista;
    - `lineup_swap`, a função pura de troca de escalação;
    - `demo_career("start"|"season")` para capturas e desenvolvimento.
  - Payload `{"demo": "season"}` em qualquer tela cria uma carreira de exemplo: BRA_PXE, world reduzido, 8 semanas
    jogadas.

| Rota (`ManagerCareer.ROUTES`) | Tela | Conteúdo |
|---|---|---|
| `hub` | Hub (tela_2) | Próximo jogo, liga/caixa/diretoria/torcida, pendências da inbox (cada tipo abre a tela certa), ação da semana ("Dia de jogo" → pré-jogo; senão "Avançar semana"), 12 cartões com selos (Elenco, Tática, Mercado, Treinos, Finanças, Diretoria, Notícias, Calendário, Competições, Base, Perfil, Opções), salvar, "Simular semana". |
| `squad` | Elenco | Tabela ordenável e filtrável: escalação/banco, nº, nome, posição, idade, OVR, moral, condição, forma, jogos, gols e contrato. O cartão do jogador traz radar, medidores, personalidade, temporada e contrato. Ações: escalar no slot, banco, capitão, treino individual, renovar (contraproposta reabre) e rescindir. Payload `{"player": id}`. |
| `tactics` | Central tática | TacticalBoard arrastável, gravado em `positions`. Aba Estilo: formação (6), mentalidade, posse × contra-ataque, pressão, linha, largura, ritmo e impedimento. Aba Jogadores: troca, função e instruções individuais. Aba Bola parada: cobradores e capitão. Aba Presets: salvar e carregar. Salva com `set_tactics`; trocas de jogador vão direto para `set_lineup`. |
| `market` | Mercado (tela_5) | Janela aberta ou fechada, orçamento, folha × limite. Aba Buscar com 4 filtros e tabela. Aba Observação (shortlist). Aba Propostas: enviadas e recebidas, aceitar, contrapropor, recusar e contraproposta via NegotiationDialog. Aba Meu elenco: renovações, insatisfeitos e emprestados. Compra, empréstimo com opção e livres. Payload `{"tab": n}`. |
| `training` | Treinos | Foco (10) e intensidade, gravados na hora. Previsão: atributos, XP, recuperação, risco de lesão, lesões esperadas, familiaridade e moral. Também treinos individuais, último relatório e "Treinar agora". |
| `finance` | Finanças | StatsGrid; gráficos de caixa e de receitas × despesas; extrato ordenável. |
| `board` | Diretoria | Ultimato, confiança, torcida, liga × esperado, metas, contrato (aceitar renovação ou pedir demissão) e reuniões. Sem clube vira a **tela de demissão**, com a campanha e as propostas de emprego. |
| `news` | Notícias e imprensa | Notícias filtradas por tipo, com detalhe. Na aba Imprensa ficam as coletivas pendentes e, depois de responder, as consequências (`Press.TONES`) e o histórico. |
| `calendar` | Calendário (tela_4) | CalendarMonth com jogos (escudo, placar), treinos e janelas, mais o painel de próximos compromissos e últimos resultados. O dia do jogo leva ao pré-jogo. |
| `competitions` | Competições | Seletor de competição e grupo. Abas Classificação, Artilharia, Jogos do clube e Histórico. |
| `profile` | Perfil do técnico | Reputação, nível/XP, títulos, histórico por clube e temporadas. Também especialidades (`learn_skill`), propostas de emprego (`accept_job`) e opções da carreira (`set_option`). |
| `youth` | Base | Jogadores da base (promover), promessas dos olheiros (contratar) e país observado por olheiro. |
| `prematch` | Pré-jogo | Prancheta com o XI e a lista titulares/banco (nota na posição, condição). Adversário, postura rápida (`TacticsData.QUICK`, sem custo de familiaridade), presets, atalhos para Elenco/Tática e os botões **Jogar em 3D / Assistir / Simular**. Payload `{"ref": fixture_ref}`. |

- **Avançar semana:**
  - `finish_week` roda numa `Thread` com UISpinner sobre a tela. Ele não emite sinais nem toca a árvore, então é seguro.
  - No fim vêm o autosave (opção da carreira), o resumo da semana (resultados, treino, receitas × despesas,
    manchetes) e, se o técnico foi demitido, a diretoria em modo demissão.
  - O hub, ao abrir, chama `resolve_returned_match`.
- **Navegação:**
  - Tudo é tocável e funciona no controle: LB/RB trocam de aba e B/Esc volta.
  - O teste confirma, em todas as telas e em todas as abas, que o foco alcança todos os botões.
  - Layout conferido em 2400x1080 (20:9) e 1280x720 (16:9).

### Acréscimos na fachada e em componentes (aditivos, testados)
- **`ManagerCareer`, seção "consultas e atalhos das telas (9B)":** são só leitura ou repasse para funções já validadas.
  - Finanças, diretoria e eventos: `finance`, `board`, `events`.
  - Notícias, imprensa e perfil: `news`, `press_pending`, `press_history`, `skills`, `profile`.
  - Mercado:
    - busca e janela: `market_search`, `window_open`, `weeks_to_window`;
    - preços: `asking_price`, `wage_demand`;
    - shortlist: `shortlist`, `is_shortlisted`, `shortlist_toggle`;
    - negociações: `deals`, `accept_counter`, `improve_offer`, `cancel_deal`, `exercise_option`.
  - Jogador e escalação: `player_detail` (radar), `rating_at`, `lineup`.
  - Treino: `training`, `set_individual_training`, `training_preview`.
  - Base: `youth`, `assign_scout`.
  - Competições: `competitions`, `standings`, `my_group`, `top_scorers`, `comp_history`, `comp_fixtures`.
  - Calendário: `agenda`.
  - Opções: `set_option`, que só aceita as chaves de `default_options`.
  - `ROUTES` ganhou as 12 rotas novas.
  - Nenhuma regra de negócio mudou.
- **`NegotiationDialog`:** chaves opcionais `fee`, `option_fee`, `wage_unit`, `no_wage`, `no_years`, `buttons` e
  `title`. O uso antigo continua igual.
- **`UIIcon`:** ícones `money` e `news`.
- **`SortableTable`:** ao reordenar, as linhas antigas saem da árvore na hora. Antes, o foco caía no fim da lista.

### O que a 9C precisa (partida 3D do técnico)
- **Ponto de entrada:** pré-jogo, botões "Jogar em 3D" e "Assistir"
  (`manager_prematch.gd::start_match(mode)`):
  1. `ManagerCareer.prepare_match(c, fx, "team"|"spectate")` monta o MatchConfig com `control_mode`,
     `manager_career = true`, as táticas `to_match` dos dois lados, `half_minutes` e `difficulty` das opções da
     carreira. Também grava `GameState.pending_match`, `GameState.session["manager_fixture"]` e
     `GameState.return_scene = ROUTES.hub`.
  2. `SceneRouter.goto(ManagerCareer.ROUTES.match)` abre `res://scenes/match/match.tscn`.
- **Na volta:** o fim da partida precisa ir para `GameState.return_scene`, que é o hub, com
  `GameState.last_match_result` preenchido (ou `abandoned`). O hub chama `resolve_returned_match` ao abrir e mostra o
  resultado. Uma partida abandonada é simulada.
- **Falta na 9C:**
  - mudanças táticas durante a partida (`TacticsData.apply_quick` + `to_match` no TeamAI do usuário) e substituições;
  - o modo "team": quem o usuário controla;
  - confirmar que a cena da partida e o `match_result` respeitam `return_scene` no modo técnico.
- **"Simular"** já funciona sem a 9C, via `simulate_fixture`: mostra o relatório e volta ao hub.

### Testes e capturas
- **`tests/test_manager_ui.gd`** roda no smoke em cerca de 8 s. Usa uma carreira real criada pela fachada (world
  reduzido) e saves temporários, e restaura o estado no fim. Cobre:
  - as 13 telas abrindo, com o foco do controle alcançando todos os botões em todas as abas;
  - troca de jogador e tática persistindo no world e chegando ao `TacticsData.to_match`, inclusive com a tela
    reaberta, e o preset;
  - compra concluída **pela tela do mercado**: elenco +1, saldo, orçamento de transferências e folha atualizados, e o
    jogador aparecendo no Elenco;
  - plano de treino gravado, mais a previsão (intensa > leve em risco);
  - avanço de 2 semanas pelo hub (1 em thread com spinner, 1 síncrona) atualizando calendário, notícias, extrato e o
    resumo;
  - "hoje" do calendário;
  - especialidade aprendida pela tela e `set_option`;
  - pré-jogo: postura, Jogar em 3D e Assistir montando `pending_match`/sessão/`return_scene`, e Simular registrando o
    jogo;
  - telas sem carreira.
- `tools/check.sh` dá CHECK OK.
- **Capturas** (2400x1080, carreira demo) em `docs/capturas/treinador/`: uma por tela, mais `news_imprensa`,
  `market_elenco` e `profile_especialidades`. O 1280x720 foi conferido em todas as telas, mas não está salvo.

### Pendências e observações
- Falta captura da tela de demissão e do NegotiationDialog aberto (precisam de estado e interação). O teste cobre a
  lógica.
- Mercado em 16:9: os rótulos dos filtros somem por falta de largura (os valores, como "Todos os setores", se
  explicam sozinhos), e a tabela mostra cerca de 3 linhas antes de rolar.
- Na demo de março, a liga nacional ainda não começou (só o estadual). Por isso a diretoria mostra "o campeonato ainda
  não começou", e a linha da liga não aparece no hub.
- Os números à direita dos medidores de treino são a escala da barra, não unidades. O texto do medidor traz o valor
  real.
