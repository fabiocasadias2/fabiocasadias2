# RUMO AO ESTRELATO — Documento de Arquitetura (contrato entre agentes)

Jogo de futebol 3D para **Godot 4.7** (renderer **Mobile**), lançado primeiro para **celulares**
(Android), também jogável com **controle** e teclado. Câmera padrão em **primeira pessoa**.
Orçamento: **≤ 2 GB de RAM** no aparelho, objetivo de 60 FPS em celular intermediário (mínimo 30).

Este documento é o CONTRATO. Todo agente especialista deve lê-lo inteiro antes de trabalhar,
respeitar as APIs descritas, e registrar no final de `docs/HANDOFF.md` o que fez, as APIs que
expôs e o que ficou pendente. Se precisar mudar um contrato, atualize ESTE arquivo também.

---------------------------------------------------------------------------------------------------
## 0. Regras de trabalho (para todos os agentes)

1. **Um agente por vez.** Cada agente é dono da sua área; não reescreva a área de outro agente —
   só faça ajustes mínimos de integração e registre-os no HANDOFF.
2. **Nada incompleto.** Não deixe `TODO`, `pass` vazio ou função stub na sua área. Se algo depende
   de um agente futuro, crie uma implementação simples e funcional e documente o ponto de extensão.
3. **Tudo é gerado por código / procedural** (modelos low-poly via `SurfaceTool`/`ArrayMesh`/
   primitivas, animações procedurais, sons sintetizados). Não há acesso ao Mixamo (requer login);
   não baixe assets de terceiros. Isso mantém o APK pequeno e sem problemas de licença.
4. **Idioma:** textos visíveis ao jogador em **português do Brasil**. Identificadores de código em inglês.
   Comentários podem ser em português.
5. **GDScript tipado** (`var x: int`, `func f(a: float) -> void`). Sem warnings tratados como erro.
   Use `class_name` para classes reutilizáveis.
6. **Validação obrigatória antes de terminar:**
   - `tools/check.sh` precisa passar (import + parse de todos os scripts + smoke test sem erros).
   - Para trabalho visual, gere capturas com `tools/screenshot.sh <cena> <saida.png> [segundos]`
     e OLHE as imagens (ferramenta Read) para conferir a qualidade.
7. **Git:** faça commits na branch atual com mensagens descritivas em português
   (`git add -A && git commit -m "..."`). NÃO faça push (o coordenador faz).
8. Binário do Godot: `/opt/godot47` (Godot 4.7 stable). Rodar headless: `/opt/godot47 --headless --path .`

---------------------------------------------------------------------------------------------------
## 1. Estrutura de pastas

```
project.godot
icon.svg
data/                       # JSON de dados do mundo do futebol (países, ligas, times, competições, nomes)
scenes/
  boot/boot.tscn            # cena inicial (splash + carrega Settings) -> menu principal
  menus/                    # menu principal, configurações, seleção, criação de jogador, etc.
  match/match.tscn          # partida (rápida, carreira, espectador)
  career/                   # hub da carreira de jogador, hub da carreira de técnico
  cutscenes/                # filme da infância, apresentação no clube
  training/                 # minijogos de treino (falta, pênalti, passe, drible, finalização, goleiro)
  stadiums/                 # (opcional) cenas wrapper dos estádios
scripts/
  autoload/                 # singletons (ver seção 2)
  core/                     # utilitários, constantes, RNG determinístico
  data/                     # geração de elencos, atributos, características, calendário, simulação
  models/                   # geração procedural de modelos 3D (jogador, bola, estádio, campo, torcida)
  anim/                     # animação procedural dos jogadores
  match/                    # motor da partida: bola, jogador, regras, árbitro, IA
  ai/                       # IA tática
  camera/                   # câmeras e modo anti-enjoo
  ui/                       # menus e HUDs (mobile e controle)
  career/                   # lógica das carreiras
  audio/                    # síntese de sons
tests/                      # smoke tests rodados por tools/check.sh
tools/                      # scripts de validação/build
docs/                       # ARQUITETURA.md, HANDOFF.md
builds/                     # builds de teste (APK etc.) — gerados pelo agente de build
```

---------------------------------------------------------------------------------------------------
## 2. Autoloads (singletons) — nomes FIXOS

| Nome           | Arquivo                                   | Responsável |
|----------------|-------------------------------------------|-------------|
| `Settings`     | scripts/autoload/settings.gd              | Core        |
| `GameData`     | scripts/autoload/game_data.gd             | Dados       |
| `GameState`    | scripts/autoload/game_state.gd            | Core        |
| `SaveSystem`   | scripts/autoload/save_system.gd           | Core        |
| `SceneRouter`  | scripts/autoload/scene_router.gd          | Core        |
| `InputHub`     | scripts/autoload/input_hub.gd             | Core (HUD mobile alimenta) |
| `AudioManager` | scripts/autoload/audio_manager.gd         | Core cria esqueleto, Áudio completa |
| `DevTools`     | scripts/autoload/dev_tools.gd             | Core (capturas/testes; inativo sem argumentos) |

### Settings (persistido em `user://settings.cfg`)
Sinal `changed(section: String, key: String)`. API: `get_value(section, key)`, `set_value(section, key, value)`, `save()`, `apply_graphics()`,
`configure_light(dir_light)`, `configure_environment(env)`. Cada seção também é um Dictionary público
(`Settings.camera.fov`); **a seção `match` fica em `Settings.match_settings`** (`match` é palavra reservada do GDScript).
Seções/chaves mínimas:
- `graphics`: `preset` ("baixo","medio","alto","ultra","personalizado"), `render_scale` (0.5–1.0),
  `shadows` (0–2), `msaa` (0/2/4), `fxaa` bool, `crowd_density` (0.0–1.0), `grass_detail` (0–2),
  `fps_limit` (30/60/0), `vsync` bool, `show_fps` bool, `lod_bias`, `post_fx` bool.
- `camera`: `mode` ("primeira_pessoa","terceira_pessoa","tv","atras_do_jogador","aerea","dinamica"),
  `fov` (60–110), `anti_nausea` bool, `head_bob` (0–1), `sensitivity` (0.1–3), `invert_y` bool,
  `vignette_on_sprint` bool, `horizon_lock` bool, `smoothing` (0–1), `height_offset`, `distance`;
  acrescentadas pelo Agente 6: `sensitivity_x`/`sensitivity_y` (0.1–3), `ball_assist`/`gk_assist` (0–1), `vignette` (0–1),
  `center_dot` bool, `max_turn_speed` (°/s), `transition_time` (s); modos extras `treinador` e `espectador`
  (tabela completa no HANDOFF [6]).
- `controls`: `scheme` ("auto","toque","controle","teclado"), `hud_opacity`, `hud_scale`,
  `joystick_side` ("esquerda","direita"), `vibration` bool, `auto_switch` bool, `assisted_pass` bool, `assisted_shot` bool,
  `deadzone` (0.2), `charge_time` (s para carga total do chute/passe, 1.0).
- `audio`: `master`, `music`, `sfx`, `crowd`, `commentary` (0–1).
- `match`: `half_minutes` (1–45, padrão 5), `extra_time` bool, `extra_half_minutes` (padrão 2.5 — a
  prorrogação dura metade do tempo regulamentar: ex. partida 10 min (5+5) → prorrogação 5 min (2.5+2.5)),
  `penalties` bool, `difficulty` ("amador","semi","profissional","classe_mundial","lenda"),
  `weather`, `time_of_day`.
- `game`: `language` "pt_BR", `subtitles` bool.

### GameState
- `mode`: "none" | "quick_match" | "career_player" | "career_manager" | "training"
- `pending_match: MatchConfig` (ver seção 4) — preenchido antes de abrir `scenes/match/match.tscn`.
- `last_match_result: Dictionary` (ver seção 4) — preenchido pela partida ao terminar.
- `career: Dictionary` — dados da carreira atual (serializável em JSON; sem objetos Godot).
- `return_scene: String` — para onde voltar depois da partida/treino/cutscene.
- Sinais: `match_finished(result)`, `career_updated`.

### SaveSystem
`save_career(slot: int)`, `load_career(slot: int) -> bool`, `list_slots() -> Array[Dictionary]`,
`delete_slot(slot)`. Arquivos `user://saves/slot_N.json`. Autosave após cada partida/semana.

### SceneRouter
`goto(path: String, payload := {})` com fade preto e tela de carregamento (ResourceLoader threaded).
`payload` acessível via `SceneRouter.payload`. `scene_exists(path)`, `quit_game()` (use em vez de `get_tree().quit()`).
**Nunca** troque de cena com `get_tree().change_scene_*` direto (o smoke test bloqueia a navegação pelo SceneRouter).

### InputHub (entrada unificada — TODA a jogabilidade lê daqui, nunca direto de Input)
Propriedades lidas a cada frame:
- `move: Vector2` (eixo analógico, -1..1, x=direita, y=frente)
- `look: Vector2` (delta de câmera por frame em **radianos**, já com sensibilidade/inverter-Y; x>0 = direita, y>0 = cima)
- `set_mouse_look(bool)` — a partida pede captura do mouse (só acontece no esquema teclado).
- Ações (bool "pressionado agora" via `is_pressed(a)`, "acabou de apertar" `just_pressed(a)`,
  "soltou" `just_released(a)`, força de carga `charge(a) -> float 0..1`):
  `sprint`, `pass`, `through_pass`, `lob_pass` (cruzamento), `shoot`, `skill` (drible),
  `switch_player`, `tackle`, `slide_tackle`, `pressure`, `jockey`, `call_pass` (pedir bola),
  `celebrate`, `pause`, `camera_toggle`, `gk_dive` (goleiro), `gk_rush`.
- `skill_gesture: String` — drible escolhido no HUD/controle ("pedalada","elastico","chapeu",
  "caneta","roleta","corte","arrancada","lambreta","finta_corpo","puxada").
- `active_scheme: String` ("toque","controle","teclado") — muda automaticamente pelo último dispositivo usado.
- Os HUDs de toque chamam `InputHub.set_virtual_move(v)`, `InputHub.press_virtual(a)`, `InputHub.release_virtual(a)`, `InputHub.add_virtual_look(delta)`.
- O Core define o InputMap (teclado + controle) em `project.godot`:
  teclado WASD/setas, Shift sprint, Espaço passe, F chute, E passe em profundidade, Q cruzamento,
  R drible, Tab troca jogador, C carrinho, X desarme, Esc pausa, V câmera, mouse = olhar.
  Controle (layout Xbox): LS mover, RS câmera/drible, RT sprint, A passe, B chute, Y profundidade,
  X cruzamento, LB troca/pedir bola, RB drible, B desarme sem bola, X carrinho sem bola, Start pausa, Back câmera.

---------------------------------------------------------------------------------------------------
## 3. Dados do mundo (agente de Dados)

Arquivos em `data/` (JSON, UTF-8). Times são **genéricos inspirados** nos reais (nomes/cores
parecidos, nunca marcas registradas). Ex.: "Rubro-Negro Carioca", "Alviverde Paulista".

- `data/countries.json`: `[ {id, name, adjective, confederation, continent, flag_colors:[hex...], name_pool, name_pools:[{pool,weight}], national_team_rating, has_league} ]`
  Mínimo: Brasil, Argentina, Uruguai, Colômbia, Chile, México, EUA, Inglaterra, Espanha, Itália,
  Alemanha, França, Portugal, Holanda, Bélgica, Japão, Coreia do Sul, Arábia Saudita, Marrocos, Nigéria
  (+ outros só como seleções para a Copa do Mundo).
- `data/leagues.json`: `[ {id, country_id, name, tier, teams:[team_id], format:{type:"round_robin", legs:2},
   promotion, relegation, points:{win:3,draw:1}} ]`. Ligas com formatos parecidos com os reais:
   Brasil Série A (20 times, pontos corridos) e Série B; Inglaterra 1ª e 2ª divisão (20/24); Espanha, Itália (20),
   Alemanha (18), França (18), Portugal (18), Holanda (18), Argentina (28 ou adaptado), EUA (conferências → simplificar
   com playoffs), México (Apertura/Clausura com liguilla), Arábia, Japão etc.
- `data/teams.json`: `[ {id, name, short (3 letras), country_id, league_id, colors:{primary, secondary, accent},
   kit_pattern ("liso","listras_verticais","listras_horizontais","faixa_diagonal","meio_a_meio","aros"),
   rating (40–90), prestige (1–5), stadium:{name, capacity, type}, budget, youth_rating} ]`
- `data/competitions.json`: copas nacionais (mata-mata), estaduais (Brasil), continentais de clubes
  (Libertadores-like "Copa Libertadores das Américas" genérica → use nomes genéricos tipo
  "Copa Continental Sul-Americana", "Liga dos Campeões Europeia" → "Taça dos Campeões da Europa",
  "Copa Sul-Americana" → "Copa Sul-Americana de Clubes" etc.), Mundial de Clubes, e de seleções
  (Copa do Mundo a cada 4 anos com fase de grupos+mata-mata, Copa América/Eurocopa, Eliminatórias, amistosos).
  Cada uma com `format` (grupos, mata-mata, ida/volta, final única), `slots` (quem classifica) e `calendar_window`.
- Elencos **gerados deterministicamente** (seed = hash do team_id + ano) pelo `scripts/data/squad_generator.gd`
  ao iniciar carreira e guardados no save. Jogador gerado:
  ```
  PlayerData (Dictionary serializável):
  { id, first_name, last_name, display_name, nationality, birth_year, age, position (sigla), alt_positions:[],
    preferred_foot ("D"/"E"), weak_foot (1-5), skill_moves (1-5), height_cm, weight_kg,
    attributes:{...ver abaixo...}, traits:[...], overall, potential, value, wage, contract_until,
    morale (0-100), form (0-100), fitness (0-100), appearance:{...ver seção 5...}, team_id, number }
  ```
- Posições (siglas): GOL, LD, ZAG, LE, ALD, ALE, VOL, MC, MEI, MD, ME, PD, PE, SA, CA.
- Atributos (0–99): `velocidade, aceleracao, agilidade, equilibrio, forca, folego, impulsao, reacao,
  controle_bola, drible, passe_curto, passe_longo, cruzamento, visao, finalizacao, forca_chute,
  chute_longe, curva, cobranca_falta, penalti, cabeceio, marcacao, desarme, carrinho, interceptacao,
  posicionamento, compostura, agressividade, gol_reflexo, gol_mergulho, gol_manejo, gol_posicionamento, gol_reposicao`.
- Overall por posição via pesos em `scripts/data/ratings.gd` (`static func overall(attrs, pos) -> int`).
- **Características (traits)** em `data/traits.json`: `{id, name, description, modifiers:{atributo_ou_efeito: valor}}`.
  Mínimo: Equilibrado, Ágil, Veloz, Forte, Resistente, Finalizador, Artilheiro de Área, Chute de Longe,
  Armador, Maestro, Driblador, Habilidoso, Cabeceador, Cobrador de Falta, Especialista em Pênaltis,
  Muralha, Carrinho Preciso, Líder, Frio (compostura), Paredão (GOL), Goleiro Líbero (GOL), Reflexo Felino (GOL),
  Garçom, Incansável, Polivalente. Os efeitos são lidos pelo motor da partida (`scripts/data/traits.gd`:
  `static func modifier(player: Dictionary, key: String) -> float` retorna multiplicador, padrão 1.0).
- `scripts/data/match_simulator.gd`: `static func simulate(home_ctx, away_ctx, rng, options := {}) -> Dictionary` (MatchResult; contexto via `CompetitionRunner.team_context`) (placar,
  artilheiros, notas) para partidas que o jogador não joga (resto da rodada, carreira técnico "simular").
- `scripts/data/calendar.gd`: gera temporada (datas/semanas, rodadas de liga, copas, datas FIFA de seleção).
- `scripts/data/competition_runner.gd`: tabela de classificação, chaveamento, sorteios, desempates,
  acesso/rebaixamento, classificação continental. Estado do mundo (`world`) e APIs completas: ver HANDOFF, seção [2].
- Copa do Mundo: 32 seleções (8 grupos de 4), anos múltiplos de 4 + 2 (2026, 2030...). Ids de aparência: `scripts/data/appearance_ids.gd`.

---------------------------------------------------------------------------------------------------
## 4. Partida — contratos

### Campo (unidades = metros, Y para cima)
- Campo 105 × 68. Centro na origem. Eixo **X = comprimento** (gols em x = −52.5 e +52.5),
  eixo **Z = largura** (laterais em z = ±34). Gol: 7.32 de largura, 2.44 de altura.
- Área grande: 16.5 de profundidade × 40.32 de largura. Pequena: 5.5 × 18.32. Marca do pênalti a 11 m.
- Time da casa ataca para +X no 1º tempo e troca no 2º (e na prorrogação).

### MatchConfig (`GameState.pending_match`, Dictionary)
```
{ home_team_id, away_team_id,
  home_squad:[PlayerData...], away_squad:[PlayerData...],   # 11 titulares + reservas (ordem = escalação)
  home_formation:"4-3-3", away_formation:"4-4-2",
  user_side: "home"|"away"|"none",            # "none" = só assistir
  control_mode: "single_player"|"team"|"spectate",  # carreira jogador = single_player
  user_player_id: String or "",               # jogador controlado (carreira)
  user_on_bench: bool,                         # assistindo do banco até o técnico colocar
  half_minutes: float, extra_time: bool, extra_half_minutes: float, penalties: bool,
  competition_id, competition_name, stage_name, stadium:{name, type, capacity}, weather, time_of_day,
  difficulty, is_training: bool, is_youth: bool }
```

### MatchResult (`GameState.last_match_result`)
```
{ home_goals, away_goals, home_pens, away_pens, winner_team_id, events:[{minute, type, team, player_id, extra}],
  ratings:{player_id: nota 0-10}, stats:{possession_home, shots_home, shots_away, ...},
  user_player:{minutes, goals, assists, shots, passes, passes_completed, tackles, saves, rating, cards},
  abandoned: bool }
```
Tipos de evento: goal, own_goal, assist, yellow, red, foul, penalty_awarded, penalty_scored, penalty_missed,
corner, free_kick, offside, sub, injury, save, half_time, full_time.

### Cena `scenes/match/match.tscn`
Nó raiz `Match` (script `scripts/match/match.gd`) cria em `_ready()`:
- `Stadium` (do Modelador: `StadiumBuilder.build(config.stadium, settings)`), campo, gols com rede, torcida.
- `Ball` (`scripts/match/ball.gd`, física própria determinística: gravidade, quique, atrito com grama, efeito/Magnus, colisão com traves/rede).
- 22 `Footballer` (`scripts/match/footballer.gd`, CharacterBody3D) contendo um `PlayerAvatar` (Modelador) e um `PlayerAnimator` (Animador).
- `Referee` (+ 2 assistentes opcionais), `MatchRules` (máquina de estados), `TeamAI` × 2, `CameraRig` (Câmera), `MatchHUD` (UI).
- Sinais em `Match`: `goal_scored(team_side, scorer_id)`, `state_changed(state)`, `whistle(kind)`,
  `foul_committed(info)`, `card_shown(player_id, color)`, `possession_changed(side)`, `clock_updated(minute_display, half)`.
- Estados de `MatchRules`: PRE_MATCH, KICKOFF, PLAYING, GOAL_CELEBRATION, THROW_IN, CORNER, GOAL_KICK,
  FREE_KICK, PENALTY, OFFSIDE, HALF_TIME, FULL_TIME, EXTRA_TIME_BREAK, PENALTY_SHOOTOUT, FINISHED.
- Regras: faltas (com vantagem), cartões amarelo/vermelho (2 amarelos = vermelho), pênalti na área,
  escanteio, tiro de meta, lateral, impedimento, substituições (5), acréscimos, prorrogação e pênaltis
  conforme config, regra de recuo para o goleiro (mão), barreira a 9,15 m.
- Tempo: o relógio do jogo vai de 0 a 90 (ou 120) "minutos de jogo" escalado pela duração real escolhida
  (`half_minutes` reais = 45 min de jogo).

### Footballer — API usada por IA, controle humano e câmera
`var data: Dictionary` (PlayerData), `var side: String`, `var role: String` (sigla da posição), `var is_user: bool`,
`func get_head_transform() -> Transform3D` (para câmera em 1ª pessoa), `func set_move_intent(dir: Vector3, sprint: bool)`,
`func request_action(action: String, params := {}) -> bool` ("pass","through_pass","lob","cross","shoot","chip","tackle","slide",
"shoulder","header","skill:<nome>","gk_dive","gk_catch","gk_punch","gk_throw","gk_kick","throw_in","protect","celebrate:<nome>"),
`var has_ball: bool`, `var holding_ball: bool` (goleiro), `var stamina: float`, sinais `action_started(name)`, `ball_contact(kind)`.
Extras: `pid`, `display_name`, `number`, `is_goalkeeper`, `on_pitch`, `sent_off`, `injured`, `yellow_cards`, `pos`, `vel_h`,
`facing`, `avatar` (PlayerAvatar ou null), `anim` (PlayerAnimator ou null), `brain` (PlayerBrain), `team` (TeamAI).

### Implementação (Agente 5 — detalhes em HANDOFF [5])
- Raiz `Match` = `class_name MatchEngine` (scripts/match/match.gd). Simulação em passo fixo de 60 Hz (`sim_step`), independente
  do visual: `visuals = false` (testes) roda sem malhas; `fast_steps = N` acelera. Ball = física própria (scripts/match/ball.gd);
  KickSolver (scripts/match/kick_solver.gd) calcula lançamentos; MatchRules (scripts/match/match_rules.gd); TeamAI/PlayerBrain
  (scripts/ai/); HumanController (scripts/match/human_controller.gd, só InputHub); MatchStats; MatchOfficials; BenchArea;
  MatchReplay; MatchHUD (provisório); CameraRig (scripts/camera/camera_rig.gd, PROVISÓRIO — interface do contrato da seção 7).
- MatchConfig — chaves EXTRAS aceitas: `home_tactics`/`away_tactics` (TacticsData, ver abaixo), `user_role` (posição do jogador
  do usuário quando `user_player_id` vazio, ex. "GOL"), `user_sub_minute` (minuto em que o técnico IA coloca o usuário que está no
  banco; padrão aleatório 55–78 com chance `user_sub_chance` 0.8), `max_subs` (5), `replays` (true), `skip_entrance` (false),
  `gk_slowmo` ("auto"|"off"), `gk_indicator` (bool|"auto" — auto = amador/semi/profissional), `seed`, `year` (elenco gerado),
  `agg_home_before`/`agg_away_before` (mata-mata: empate no agregado → prorrogação/pênaltis), `debug_scenario` (testes/capturas).
  Elencos vazios/incompletos → `SquadGenerator.generate_squad` + `CompetitionRunner.pick_lineup`. Estádio "varzea" vira
  "estadio_pequeno" (o motor usa o campo oficial 105×68).
- MatchResult — chaves EXTRAS: `player_stats {pid: {...estatísticas, minutes, rating, side, name, position}}`, `minutes`,
  `lineups {home:[pid], away:[pid]}` (todos que entraram), `decided_by` ("regular"|"extra_time"|"penalties"); `stats` traz
  `<chave>_home/_away` para goals, shots, shots_on_target, passes, passes_completed, tackles, interceptions, fouls, corners,
  offsides, saves, yellow, red, goal_kicks, throw_ins, subs + `possession_home/away`.
- Sinais EXTRAS em `Match`: `event_added(event)`, `notification(text)`, `substitution_made(side, out_id, in_id)`,
  `user_player_changed(fb)`, `match_ended(result)`, `restart_prepared(kind, side, taker)`, `shot_taken(info)`,
  `replay_started`, `replay_finished`.
- TacticsData lida por `TeamAI.apply_tactics(t)` (a qualquer momento): `formation`, `positions` (11 × Vector2/[x,z]/{x,z} no
  frame de quem ataca +X), `pressure`, `defensive_line`, `width`, `tempo` ("baixa|media|alta", "estreita|normal|larga",
  "lento|normal|rapido" ou 0..1), `style` ("posse"|"equilibrado"|"contra_ataque" ou −1..1), `mentality` ("defender_resultado"|
  "defensiva"|"equilibrada"|"ofensiva"|"buscar_vitoria" ou −1..1), `offside_trap`, `instructions {pid: {stay_back, get_forward,
  stay_wide, cut_inside, press_more, mark: pid, shoot_more, cross_more, dribble_more}}`, `captain`, `penalty_taker`,
  `free_kick_taker`, `corner_taker`.

---------------------------------------------------------------------------------------------------
## 5. Modelos 3D (agente Modelador) — contrato

`scripts/models/player_avatar.gd` → `class_name PlayerAvatar extends Node3D`
- `func build(appearance: Dictionary, kit: Dictionary, lod: int = 0) -> void` — personagem gerado 100 % em código
  (Agente 3D, `scripts/models/chargen/`: corpo por gaiola anatômica subdividida, cabeça SDF, cabelos com mechas,
  uniforme e chuteiras em geometria) e cacheado em `assets/characters/` (`body_lod*.res`, `body_kit_lod{1,2}.res`,
  `hair/<estilo>_lod*.res`, `outfit/<peça>_lod*.res`); regerar com `tools/build_characters.gd` (HANDOFF [3D]).
  `appearance.age` (anos, opcional) define a idade. Extensões opcionais: `kit.collar` ("redonda"|"v"|"polo") e
  `appearance.seed` (identidade do rosto).
- `func set_age(years: float)` — **sem efeito visual** desde o [3E] (decisão do dono: não há envelhecimento nem
  personalização). Guarda `avatar.age` como dado; o corpo é sempre o adulto de 1,80 m (exceção: kit `outfit:"child"`
  com idade < 15 mantém o perfil de criança). `set_lod(l)`, `set_kit(kit)`.
- **Modelos do dono** (`ModelosDono`, `scripts/models/modelos_dono.gd`; guia em `assets/jogadores_dono/LEIA-ME.md`):
  todo jogador/árbitro usa um de 5 modelos, `model_id = 1 + hash(id) % 5` (`ModelosDono.model_for_player`); o modelo
  escolhido pelo usuário (`appearance.model_id`) é EXCLUSIVO dele no time dele (`ModelosDono.team_model`,
  `MatchEngine.model_id_for(side, d)`). `ModelosDono.build(id, kit, lod)` → PlayerAvatar: se existir
  `assets/jogadores_dono/jogador_N.glb|gltf|fbx`, ele é adaptado UMA vez (`OwnerModelAdapter`, cache por id) para este
  mesmo rig de 19 ossos (repouso "assado" na pose A, base identidade — o Animador não muda nada) e
  `avatar.owner_model: OwnerModelData` fica preenchido; senão (ou em erro, com aviso no log) usa o placeholder
  procedural. Cores do uniforme por material/máscara em `owner_kit.gdshader` (instance uniforms).
- **Rig = `Skeleton3D` (`avatar.skeleton`) com ossos de NOMES FIXOS** (mudança de contrato: não são mais Node3D):
  `Hips` → `Spine` → `Chest` → `Neck` → `Head`; `Chest` → `ShoulderL/R` → `UpperArmL/R` → `ForearmL/R` → `HandL/R`;
  `Hips` → `ThighL/R` → `ShinL/R` → `FootL/R`. Repouso em pose "A" (braços ~25° abaixo da horizontal), base de
  repouso IDENTIDADE em todos os ossos (eixos do personagem: +X direita, +Y cima, −Z frente). O Animador usa
  `set_bone_rotation(nome, Quaternion)` (rotação local relativa ao repouso), `get_bone_rotation`, `reset_pose()`,
  `set_hips_offset(Vector3)`, `get_bone_rest(nome)`, `get_bone_index(nome)`, `get_bone_global_transform(nome)`,
  `get_pivot(nome)` (BoneAttachment3D para prender objetos) e `get_head_transform()` (câmera 1ª pessoa).
  Pés no Y=0; altura = `height_cm` (topo do crânio; sem height_cm: 1,68 m aos 15 → 1,80 m aos 18).
- `appearance`: `{ skin_tone (0–9), hair_style (id), hair_color (hex), face (id), eye_color, brows (id),
  beard (id ou "nenhuma"), nose (id), boots (id), boots_color (hex), body_build ("magro","atletico","forte"),
  height_cm, accessories:[ "faixa","munhequeira","caneleira_alta","luvas_goleiro","tatuagem_braco"], age? }`
  — ids EXATOS de `scripts/data/appearance_ids.gd`.
- Catálogos em `scripts/models/catalog.gd` (`class_name AvatarCatalog`): reexporta os ids de `AppearanceIds` com nomes
  PT-BR (16 cortes, 12 rostos, 9 barbas, 5 sobrancelhas, 6 narizes, 12 chuteiras, tons de pele, cores),
  `list(categoria)`, `display_name`, `normalized(app)`, `default_kit()`, `kit_from_team(team, num, nome, goleiro, fora)`,
  `goalkeeper_kit(kit)` e `make_preview(app, kit, {focus})` → SubViewport para o criador de jogador.
- Kits: `{primary, secondary, accent, pattern, number, name, is_goalkeeper, captain}` (+ opcionais `shorts`, `socks`,
  `sleeve:"long"`, `outfit:"football"|"suit"|"casual"|"referee"|"child"`, `barefoot`, `dirt`) — camisa com padrão
  (liso/listras/faixa/meio a meio/aros) em shader, número e nome nas costas (Label3D), braçadeira de capitão, goleiro
  com manga longa e luvas.
- Outros builders: `BallBuilder`, `GoalBuilder` (traves + rede com ondulação, `shake_net`), `PitchBuilder` (gramado
  com listras e linhas exatas da seção 4 em shader, bandeirinhas; "varzea" de terra com traves de madeira; "ct_treino"),
  `StadiumBuilder.build(stadium_cfg, quality)` ("arena_moderna", "estadio_classico", "estadio_pequeno", "varzea",
  "ct_treino"; céu/sol por `time_of_day`), `CrowdBuilder` (MultiMesh, `crowd.set_excitement(0..1)`),
  `CharacterFactory` (árbitro, técnico de terno, olheiro, criança ~1,30 m, torcedor) — todos usam o mesmo rig.
- Orçamentos medidos (ver HANDOFF [3D]; docs/ORCAMENTO.md prevalece): jogador completo LOD0 ~59 mil triângulos
  (corpo 25 mil + uniforme/chuteiras ~28 mil + cabelo 3–6 mil — só perto da câmera), LOD1 ~7,7 mil (≤ 8,5 mil),
  LOD2 ~2 mil (≤ 2,6 mil); malhas compartilhadas por todos (variação por blend shapes + instance uniforms, sem
  texturas). Use LOD0 só perto da câmera (< 12 m), LOD1 até ~35 m, LOD2 além.
  Estádio ≤ 150 mil triângulos sem a torcida (medido < 10 mil), torcida 2 triângulos/pessoa.

---------------------------------------------------------------------------------------------------
## 6. Animação (agente Animador) — contrato
`scripts/anim/player_animator.gd` → `class_name PlayerAnimator extends Node` (um por PlayerAvatar; detalhes em HANDOFF [4])
- `func setup(avatar: PlayerAvatar) -> void` — depende SÓ do contrato do rig (Skeleton3D com os 19 ossos de nome fixo,
  base de repouso identidade, pose A); ossos resolvidos por nome, reage a `avatar.rebuilt` (troca de LOD/modelo).
- `func set_locomotion(velocity_local: Vector3, sprinting: bool, has_ball: bool) -> void` — velocidade no espaço LOCAL do
  avatar (m/s, −Z = frente), todo frame. Parado/respiração, andar, trote, corrida, sprint, de costas, lateral (passo cruzado),
  conduzindo bola (sinal `dribble_touch(foot)`), inclinação em curva, frenagem. `jockey = true` = postura de marcação.
- `func play(action: String, params := {}) -> float` (duração em s). Ações: pass, long_pass, through_pass, cross, shoot,
  shoot_power, chip, volley, bicycle, header, header_jump, chest_control, first_touch, tackle, slide_tackle, shoulder_charge,
  fall, get_up, get_up_back, throw_in; gk_ready, gk_dive_left/right/high/low, gk_catch, gk_hold_ball, gk_punch, gk_throw,
  gk_kick, gk_set, gk_save_low, gk_step_side, gk_get_up; celebrate_<nome> (14: corrida_bracos_abertos, joelhada, dancinha,
  aviaozinho, mao_no_ouvido, beijo_no_escudo, salto_soco, cambalhota, silencio, coracao, ajoelhado_rezando, robo,
  apontar_ceu, punho_cerrado); dribles pedalada, elastico, chapeu, caneta, roleta, corte, arrancada, lambreta, finta_corpo,
  puxada; ref_whistle, ref_card, ref_advantage, ref_corner, ref_penalty, ref_free_kick; bench_sit, bench_celebrate,
  bench_lament, applaud; coach_point, coach_gesture, handshake, hold_shirt; kid_kick, kid_celebrate, scout_contract.
  Aceita "skill:<drible>", "celebrate:<nome>" (com acentos) e aliases em PT.
  `params`: foot ("D"/"E"), side, contact_time (s até o 1º toque — a preparação é acelerada/freada para bater nesse
  instante), speed, power 0..1, direction (Vector3 local), ball_local (IK do pé), height (goleiro), loops, color (cartão).
  Devolve em params: `duration`, `contact_times`.
- Sinais: `contact()` e `contact_at(index, bone)` (cada toque na bola), `finished(action)`, `action_started(action)`,
  `dribble_touch(foot)`.
- Outros: `look_at_target(world_pos)`/`clear_look()`, `stop(blend)`, `is_playing()`, `current_action()`,
  `expected_ball_position(clip)`, `extract_root_motion` + `consume_root_motion()` (deslocamento de mergulho/carrinho para o
  motor mover o corpo), `set_update_rate(hz)`, `set_detail(0..2)`, `set_detail_for_distance(m)`, `manual_update` + `advance(dt)`.
- Dados das animações em `scripts/anim/anim_library.gd` (`AnimLibrary`) + `clips_*.gd`; objetos de mão em `anim_props.gd`.
- Custo medido: 23 personagens ≈ 1,5 ms/frame de CPU (headless), ≈ 0,9 ms com LOD misto; sem alocação por frame.

---------------------------------------------------------------------------------------------------
## 7. Câmera (agente Câmera) — contrato
`scripts/camera/camera_rig.gd` → `class_name CameraRig extends Node3D`
- Modos: primeira_pessoa (cabeça do jogador controlado; para goleiro também), terceira_pessoa, atras_do_jogador,
  tv (transmissão lateral), aerea, dinamica, e `cinematic` (replays/cutscenes, sequências de keyframes).
- **Modo anti-enjoo**: estabilização de horizonte, sem head-bob (ou reduzido), FOV maior, vinheta dinâmica ao correr/
  virar, ponto fixo central (retícula/nariz virtual), suavização de rotação, limite de velocidade angular, transição suave
  ao trocar de jogador, opção de "olhar assistido para a bola".
- `func set_target(f: Footballer)`, `func set_mode(m: String)`, `func shake(intensity)`, `func play_cinematic(path_points, duration)`.
- Lê `Settings.camera.*` e reage ao sinal `Settings.changed`.
- Implementado (Agente 6): + modos `treinador`, `espectador` (diretor automático) e automáticos `banco` (user_on_bench),
  `goleiro_1p`, `entrada`, `comemoracao`, `replay`; `play_track(CinematicTrack)` + sinal `cinematic_finished(nome, pulou)`,
  `stop_cinematic()`, `effective_mode()`, `available_modes()`, `cycle_mode()`, `camera_position()`, `control_basis()`.
  Cinemáticas fora da partida: `CinematicPlayer` + `CinematicLibrary` (entrada/escalação, comemoração, replay, troféu,
  contratação, jogador↔técnico, intro do menino). Limites sem raycast em `CameraBounds`; vinheta/faixas/fade/legenda em
  `CameraOverlay` (CanvasLayer 1, abaixo do HUD). Exemplo de uso: `scenes/dev/cinematic_showcase.tscn`.

## 8. UI (agente UI)
- Tema único (`UITheme` em `scripts/ui/ui_theme.gd`, congelado em `assets/ui/tema.tres` por `tools/build_ui_theme.gd`):
  azul-marinho/roxo com destaques vermelho e lilás, inspirado nas telas de `referencias/telas/` (sem marcas). Detalhes,
  componentes e rotas: HANDOFF [7].
- Menus: Boot/splash, Menu principal (Carreira Jogador, Carreira Técnico, Partida Rápida, Treino, Configurações, Sair),
  Partida rápida (escolher país → liga → time, duração, prorrogação, pênaltis, dificuldade, câmera, estádio, clima),
  Configurações (Gráficos com presets + avançado, Câmera, Controles, Áudio, Jogo), Pausa (continuar, câmera, config,
  substituições/tática, sair), Resultado da partida, Carregando.
- HUD mobile (`scripts/ui/hud_touch.gd`): joystick virtual flutuante, botões grandes e confortáveis (passe, chute,
  profundidade, cruzamento, sprint, drible com seletor radial, troca/pedir bola), área de arrastar para câmera,
  tamanho/opacidade configuráveis, respeita safe area (notch).
- HUD controle (`scripts/ui/hud_gamepad.gd`): dicas de botões, placar, relógio, radar/minimapa, barra de força do chute,
  barra de fôlego, indicador de jogador controlado e de passe.
- Ambos compartilham placar, relógio, radar, notificações (gol, cartão, substituição), e trocam automaticamente
  conforme `InputHub.active_scheme`.

## 9. Carreira de Jogador (agente Carreira Jogador)
- Criação: nome, nacionalidade (país), posição, pé preferido, aparência (catálogos do Modelador com preview 3D giratório),
  característica inicial.
- **Filme de abertura** (`scenes/cutscenes/intro_childhood.tscn`): criança jogando num campo de terra com amigos,
  gol, olheiro aparece, conversa (legendas), convite para clube local do país escolhido. Pulável.
- Base: dos 15 aos 17 anos obrigatoriamente no time de base (sub-15/sub-17/sub-20), partidas da base, treinos.
  Aos 17/18 → contrato profissional → **cutscene de apresentação** (`scenes/cutscenes/presentation.tscn`): jogador e técnico
  na sala de imprensa/gramado segurando a camisa, fotos (flashes).
- Semana: treinos (minijogos com nota 0–10: falta, pênalti, finalização, passe, drible, goleiro), descanso, partida.
- Evolução equilibrada: XP por notas de treino e partidas → pontos para distribuir em atributos com custo crescente
  e teto pelo potencial/idade; características desbloqueáveis.
- **Mensagens do técnico** após partidas/treinos (bom/ruim) com 2–3 respostas que ganham/perdem confiança.
  Confiança define titular/reserva/não relacionado. Reserva: **assistir a partida do banco** (modo espectador
  acelerável) até o técnico te colocar; opção de simular.
- Convocação para a seleção do país quando overall/forma altos; Copa do Mundo, Copa América/Euro.
- Propostas de transferência, renovação, empréstimo, salário, valor de mercado, troféus, estatísticas, aposentadoria.

## 10. Carreira de Técnico (agente Carreira Técnico)
- Escolher clube (ou começar em clube pequeno), metas da diretoria (posição na liga, copa, finanças, base),
  confiança da diretoria/torcida, **demissão** se mal, propostas de outros clubes.
- Elenco: escalação, formação, tática, capitão/cobradores; renovar contratos, vender, comprar, emprestar,
  janelas de transferência, orçamento salarial, olheiros, base (promover juniores).
- Jogar partida (controlando o time todo) ou simular; ver resultados da rodada; tabela; calendário.

## 11. Orçamentos de desempenho (mobile)
- Renderer Mobile, texturas ETC2/ASTC com mipmaps; 1024² no geral, 2048² nos personagens quando melhora a qualidade
  (docs/ORCAMENTO.md — o jogador usa 2 texturas 2048² compartilhadas por todos), materiais com poucos shaders
  (reutilizar `StandardMaterial3D` via cache por cor), MultiMesh para torcida/grama/assentos.
- Sombras: só DirectionalLight, distância curta, 1 split no preset baixo/médio; sem SSAO/SSR/SDFGI/volumetric no mobile.
- Física: CharacterBody3D com colisão simples (cápsula); bola com física própria.
- IA atualiza decisões a 10 Hz (escalonado por jogador), movimento a cada frame.
- Meta RAM ≤ 2 GB (alvo real < 700 MB).
