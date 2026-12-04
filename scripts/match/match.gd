class_name MatchEngine
extends Node3D
## Motor da partida (Agente 5) — nó raiz "Match" de scenes/match/match.tscn.
## Monta estádio/bola/22 Footballers/árbitros/bancos/câmera provisória/HUD provisório a partir de
## GameState.pending_match (MatchConfig) e roda a simulação em passo fixo (60 Hz) com:
##   MatchRules (estados/regras), TeamAI × 2 (+ PlayerBrain por jogador), HumanController (InputHub),
##   Ball (física própria), MatchStats (estatísticas/notas), MatchOfficials, BenchArea, MatchReplay.
## Sinais do contrato (seção 4) + extras para Câmera/UI/Carreiras (ver HANDOFF [5]).
## Modos: control_mode "single_player" (carreira: só o seu jogador), "team" (time todo, troca automática),
## "spectate" (só assistir, 1x/2x/4x, pular para o fim; user_on_bench = assiste do banco até entrar).
## Testes/aceleração: `visuals = false` (sem malhas) e `fast_steps = N` (N passos por quadro de física).

signal goal_scored(team_side: String, scorer_id: String)
signal state_changed(state: String)
signal whistle(kind: String)
signal foul_committed(info: Dictionary)
signal card_shown(player_id: String, color: String)
signal possession_changed(side: String)
signal clock_updated(minute_display: String, half: int)
# extras (UI/Câmera/Carreiras)
signal event_added(event: Dictionary)
signal notification(text: String)
signal substitution_made(side: String, out_id: String, in_id: String)
signal user_player_changed(fb: Footballer)
signal match_ended(result: Dictionary)
signal restart_prepared(kind: String, side: String, taker: Footballer)
signal shot_taken(info: Dictionary)
signal replay_started
signal replay_finished
## Agente 5B: o técnico vai tirar o jogador do usuário (motivo legível) / tirou (escolha: assistir ou simular).
signal user_sub_warning(reason: String)
signal user_substituted(reason: String)

const DT := 1.0 / 60.0
const DIFFICULTY_SKILL: Dictionary = {"amador": 0.55, "semi": 0.7, "profissional": 0.84, "classe_mundial": 0.96, "lenda": 1.06}

var config: Dictionary = {}
var visuals: bool = true
var fast_steps: int = 1
var replays_enabled: bool = true
var rng: RandomNumberGenerator
var ball: Ball
var rules: MatchRules
var stats: MatchStats
var teams: Dictionary = {}                 # "home"/"away" -> TeamAI
var all_players: Array[Footballer] = []    # em campo (atualizado em substituições/expulsões)
var officials: MatchOfficials
var benches: BenchArea
var human: HumanController
var camera_rig: CameraRig
var hud: MatchHUD
var replay: MatchReplay
var stadium: Node3D
var crowd: Node = null

var control_mode: String = "team"
var user_side: String = "home"
var user_player_id: String = ""
var user_on_bench: bool = false
var user_sub_minute: float = -1.0
var difficulty: String = "semi"
var possession_side: String = ""
var stamina_scale: float = 1.0
var home_goals: int = 0
var away_goals: int = 0
var home_pens: int = 0
var away_pens: int = 0
var sim_time: float = 0.0
var paused: bool = false
var skipping: bool = false
var sim_speed: float = 1.0
var finished: bool = false
var result: Dictionary = {}
var shot_id: int = 0
var last_shot: Dictionary = {}
var halves_swapped: bool = false
## Diagnóstico de bola fora (Agente 5B): "<reinício>:<último tipo de toque>" -> contagem (tests/dev/match_sim_runner).
var out_causes: Dictionary = {}
var _exit_cache: float = -1.0
var _pending_block: Footballer = null
## Mão na bola ligada (Agente 5B). _hb_key: Footballer -> last_kick_time já avaliado (1 checagem por lance).
var handball_enabled: bool = true
var _hb_key: Dictionary = {}
var _pending_block_d: float = 0.0
var _pending_block_from: Vector3 = Vector3.ZERO
var _exit_cache_t: float = -1.0

var _entrance_t: float = 0.0
## Duração mínima da entrada (s de simulação): o CameraRig estende para caber a cinemática de escalações (Agente 6).
var entrance_min_time: float = 7.0
var _entrance_skip: bool = false
var _celebration: Dictionary = {}
var _pending_pass: Dictionary = {}
var _prev_pass_from: Footballer = null
var _user_call_t: float = -10.0
var _icache: Dictionary = {}               # Footballer -> Vector4(x, z, t, sim_time)
var _clock_acc: float = 0.0
var _last_minute_str: String = ""
var _lod_acc: float = 0.0
var _encounter: Dictionary = {}            # Footballer -> last_kick_time já avaliado
var _shot_slowmo_t: float = -1.0
var _tunnel_spawn: bool = true
var _debug_scenario: String = ""
## Cena de captura "handball" (Agente 5B): defensor que vai pôr a mão no cruzamento (forçado na chegada da bola).
var _debug_hb: Footballer = null
var _debug_hb_spot: Vector3 = Vector3.ZERO
var _debug_hb_jump: bool = false
var _input_step: bool = true
var _perf_on: bool = false
var _perf_t: float = 0.0
var _perf_frames: int = 0
var _perf_acc: float = 0.0
var _perf_worst: float = 0.0
var _perf_sim_us: int = 0
var _perf_sim_acc: int = 0
var _perf_cpu: float = 0.0
# capturas por tempo de SIMULAÇÃO (tools/match_capture.sh): --match-shot=<prefixo> --at=s --n=N --dt=s
var _shot_prefix: String = ""
var _shots_left: int = 0
var _shot_next: float = 0.0
var _shot_dt: float = 0.5
var _shot_index: int = 0


func _ready() -> void:
	name = "Match"
	if has_meta("headless_test"):
		visuals = false
	config = _prepare_config(GameState.pending_match)
	GameState.pending_match = config
	rng = RngUtil.make("match-%s-%s-%s" % [config.get("home_team_id", ""), config.get("away_team_id", ""), str(config.get("seed", Time.get_ticks_usec()))])
	difficulty = str(config.get("difficulty", Settings.match_settings.get("difficulty", "semi")))
	control_mode = str(config.get("control_mode", "team"))
	user_side = str(config.get("user_side", "home"))
	if user_side == "none":
		control_mode = "spectate"
	user_player_id = str(config.get("user_player_id", ""))
	user_on_bench = bool(config.get("user_on_bench", false))
	replays_enabled = bool(config.get("replays", true)) and visuals
	stamina_scale = clampf(5.0 / maxf(float(config.get("half_minutes", 5.0)), 0.2), 0.12, 6.0)
	stats = MatchStats.new()
	_build()
	if user_on_bench and user_player_id != "":
		var chance: float = float(config.get("user_sub_chance", 0.8))
		user_sub_minute = float(config.get("user_sub_minute", rng.randf_range(55.0, 78.0) if rng.randf() < chance else -1.0))
	if visuals:
		InputHub.set_mouse_look(true)
		AudioManager.set_crowd_intensity(0.45)
	rules.start_match()
	if visuals and DevTools and DevTools.args.has("cam") and camera_rig:
		camera_rig.set_mode(str(DevTools.args["cam"]))
	if visuals and DevTools and DevTools.args.has("cam-target") and camera_rig:
		var ct: String = str(DevTools.args["cam-target"])
		if ct.begins_with("gk_"):
			camera_rig.set_target((teams[ct.substr(3)] as TeamAI).goalkeeper())
			if not DevTools.args.has("cam"):
				camera_rig.set_mode("terceira_pessoa")
	# visão do banco (user_on_bench) sem montar a carreira: --bench-view (ferramenta de captura do Agente 6)
	if visuals and DevTools and DevTools.args.has("bench-view") and camera_rig and user_side != "none":
		var bt: TeamAI = teams[user_side]
		if bt.bench.size() > 0:
			user_on_bench = true
			user_player_id = str(bt.bench[0].get("id", ""))
			user_sub_minute = -1.0
			if human:
				human.enabled = false
				human.active = null
			camera_rig.set_target(null)
	if DevTools and DevTools.args.has("bot"):
		var bot := MatchBot.new()
		bot.name = "Bot"
		add_child(bot)
	_perf_on = DevTools != null and DevTools.args.has("perf")
	if DevTools != null and DevTools.args.has("match-shot") and visuals:
		_shot_prefix = str(DevTools.args["match-shot"])
		_shot_next = float(DevTools.args.get("at", 5.0))
		_shots_left = int(DevTools.args.get("n", 1))
		_shot_dt = float(DevTools.args.get("dt", 0.5))
	_debug_scenario = str(config.get("debug_scenario", DevTools.args.get("scenario", "") if DevTools else ""))
	_load_extensions()


## Extensões da partida (config.extensions = caminhos de scripts de Node com `setup(engine)`): ex. a Carreira de
## Jogador liga as mensagens do técnico (scripts/career/player/match_coach_link.gd) sem mexer no motor.
func _load_extensions() -> void:
	for path: Variant in config.get("extensions", []):
		if not ResourceLoader.exists(str(path)):
			continue
		var sc: Variant = load(str(path))
		if not (sc is GDScript):
			continue
		var ext: Variant = (sc as GDScript).new()
		if ext is Node:
			(ext as Node).name = "Ext_" + str(path).get_file().get_basename()
			add_child(ext as Node)
			if (ext as Node).has_method("setup"):
				(ext as Node).call("setup", self)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if visuals:
		InputHub.set_mouse_look(false)
		InputHub.gameplay_enabled = true


# ============================================================================================ config / elencos

func _prepare_config(src: Dictionary) -> Dictionary:
	var cfg: Dictionary = src.duplicate(true)
	if cfg.is_empty() or str(cfg.get("home_team_id", "")) == "":
		var ts: Array[Dictionary] = GameData.all_teams()
		var h: String = str(ts[0]["id"]) if ts.size() > 0 else "casa"
		var a: String = str(ts[1]["id"]) if ts.size() > 1 else "visitante"
		cfg = GameState.build_match_config(h, a, cfg)
	var defaults: Dictionary = GameState.build_match_config(str(cfg["home_team_id"]), str(cfg["away_team_id"]))
	for k: Variant in defaults:
		if not cfg.has(k):
			cfg[k] = defaults[k]
	var year: int = int(cfg.get("year", 2027))
	for side: String in ["home", "away"]:
		var squad: Array = cfg.get(side + "_squad", [])
		var formation: String = str(cfg.get(side + "_formation", "4-4-2"))
		if squad.size() < 11:
			var team: Dictionary = GameData.get_team(str(cfg[side + "_team_id"]))
			if team.is_empty():
				team = {"id": str(cfg[side + "_team_id"]), "name": str(cfg[side + "_team_id"]), "rating": 65, "country_id": "BRA"}
			var gen: Array[Dictionary] = SquadGenerator.generate_squad(team, year, "quick")
			var lb: Array = CompetitionRunner.pick_lineup(gen, formation)
			var by_id: Dictionary = {}
			for p: Dictionary in gen:
				by_id[str(p["id"])] = p
			var ordered: Array = []
			for pid: Variant in lb[0] + lb[1]:
				ordered.append(by_id[pid])
			# completa um elenco parcial
			for p2: Dictionary in squad:
				if not by_id.has(str(p2.get("id", ""))):
					ordered.push_front(p2)
			squad = ordered
		cfg[side + "_squad"] = squad
	var st: Dictionary = (cfg.get("stadium", {}) as Dictionary).duplicate()
	if str(st.get("type", "")) == "varzea" or st.is_empty():
		st["type"] = "estadio_pequeno" if st.is_empty() or str(st.get("type", "")) == "varzea" else st["type"]
	cfg["stadium"] = st
	return cfg


func kit_for(side: String, d: Dictionary, gk: bool) -> Dictionary:
	var team: Dictionary = GameData.get_team(str(config.get(side + "_team_id", "")))
	if team.is_empty():
		team = {"colors": {"primary": "#c8102e" if side == "home" else "#1f5fd1", "secondary": "#ffffff", "accent": "#111111"}}
	var t2: Dictionary = team.duplicate()
	# "<side>_kit" no MatchConfig (Partida Rápida, Agente 7): "principal" | "reserva" | "auto" (padrão = regra de choque)
	var kit_choice: String = str(config.get(side + "_kit", "auto"))
	if kit_choice == "reserva":
		var rc: Dictionary = team.get("away_colors", {})
		t2["colors"] = rc if not rc.is_empty() else {"primary": "#f5f5f5", "secondary": "#222222", "accent": "#222222"}
	elif kit_choice == "principal":
		pass
	elif side == "away" and _kits_clash():
		var ac: Dictionary = team.get("away_colors", {})
		if not ac.is_empty():
			t2["colors"] = ac
		else:
			t2["colors"] = {"primary": "#f5f5f5", "secondary": "#222222", "accent": "#222222"}
	var k: Dictionary = AvatarCatalog.kit_from_team(t2, int(d.get("number", 0)), str(d.get("last_name", d.get("display_name", ""))), gk)
	if gk and side == "away":
		var home_gk: Dictionary = kit_for("home", {}, true)
		if str(home_gk.get("primary", "")) == str(k.get("primary", "")):
			for o: String in ["#ff6a13", "#2bb7e8", "#1b1b1b", "#6b2fbf", "#f2c200", "#1f9e4a"]:
				if o != str(home_gk["primary"]) and Color(o).to_html() != Color(str(t2["colors"].get("primary", "#fff"))).to_html():
					k["primary"] = o
					break
	return k


func _kits_clash() -> bool:
	var h: Dictionary = GameData.get_team(str(config.get("home_team_id", ""))).get("colors", {})
	var a: Dictionary = GameData.get_team(str(config.get("away_team_id", ""))).get("colors", {})
	if h.is_empty() or a.is_empty():
		return false
	var c1 := Color(str(h.get("primary", "#ffffff")))
	var c2 := Color(str(a.get("primary", "#000000")))
	var d: float = absf(c1.r - c2.r) + absf(c1.g - c2.g) + absf(c1.b - c2.b)
	return d < 0.6


func team_name(side: String) -> String:
	var t: Dictionary = GameData.get_team(str(config.get(side + "_team_id", "")))
	return str(t.get("name", str(config.get(side + "_team_id", side)).capitalize()))


func team_short(side: String) -> String:
	var t: Dictionary = GameData.get_team(str(config.get(side + "_team_id", "")))
	return str(t.get("short", team_name(side).substr(0, 3).to_upper()))


# ============================================================================================ montagem

func _build() -> void:
	var quality: int = clampi(int(Settings.graphics.get("shadows", 1)), 0, 2)
	if visuals:
		var st: Dictionary = (config.get("stadium", {}) as Dictionary).duplicate()
		st["time_of_day"] = str(config.get("time_of_day", "tarde"))
		st["weather"] = str(config.get("weather", "limpo"))
		st["crowd_density"] = float(Settings.graphics.get("crowd_density", 0.6))
		var hc: Dictionary = GameData.get_team(str(config.get("home_team_id", ""))).get("colors", {})
		var ac: Dictionary = GameData.get_team(str(config.get("away_team_id", ""))).get("colors", {})
		st["home_colors"] = [str(hc.get("primary", "#c8102e")), str(hc.get("secondary", "#ffffff"))]
		st["away_colors"] = [str(ac.get("primary", "#1f5fd1")), str(ac.get("secondary", "#ffffff"))]
		stadium = StadiumBuilder.build(st, quality)
		add_child(stadium)
		crowd = stadium.get_node_or_null("Crowd")
		StadiumBuilder.set_scoreboard_text(stadium, "%s 0 x 0 %s" % [team_short("home"), team_short("away")])
	ball = Ball.new()
	ball.name = "Ball"
	add_child(ball)
	if visuals:
		ball.build_visual(0)
		ball.net_hit.connect(_on_net_hit)
		ball.hit_frame.connect(_on_frame_hit)
	ball.reset_to(Vector3(0, Ball.R, 0))
	rules = MatchRules.new()
	add_child(rules)
	rules.setup(self, ball)
	rules.state_changed.connect(_on_state_changed)
	var players_root := Node3D.new()
	players_root.name = "Players"
	add_child(players_root)
	for side: String in ["home", "away"]:
		var t := TeamAI.new()
		add_child(t)
		t.setup(side, self, ball, str(config.get(side + "_formation", "4-4-2")))
		teams[side] = t
	teams["home"].opp = teams["away"]
	teams["away"].opp = teams["home"]
	var rh: float = _team_rating("home")
	var ra: float = _team_rating("away")
	for side: String in ["home", "away"]:
		var t: TeamAI = teams[side]
		t.ai_skill = ai_skill_for(side)
		t.max_subs = int(config.get("max_subs", Consts.MAX_SUBS))
		var squad: Array = config[side + "_squad"]
		for i: int in mini(11, squad.size()):
			var d: Dictionary = squad[i]
			var role: String = t.slot_roles[i] if i < t.slot_roles.size() else str(d.get("position", "MC"))
			if i == 0:
				role = "GOL"
			var fb: Footballer = _spawn_footballer(side, d, i, role, players_root)
			t.players.append(fb)
		for i: int in range(11, squad.size()):
			t.bench.append(squad[i])
		var tac: Variant = config.get(side + "_tactics", null)
		if tac is Dictionary and not (tac as Dictionary).is_empty():
			t.apply_tactics(tac)
		else:
			t.apply_tactics(t.default_tactics((rh - ra) if side == "home" else (ra - rh)))
	_refresh_all_players()
	officials = MatchOfficials.new()
	add_child(officials)
	officials.setup(self, visuals)
	human = HumanController.new()
	add_child(human)
	human.setup(self)
	if visuals:
		var has_benches: bool = str((config.get("stadium", {}) as Dictionary).get("type", "")) in ["arena_moderna", "estadio_classico", "estadio_pequeno"]
		if not (DevTools and DevTools.args.has("nobench")):
			benches = BenchArea.new()
			add_child(benches)
			benches.setup(self, has_benches)
		camera_rig = CameraRig.new()
		add_child(camera_rig)
		camera_rig.setup(self)
		replay = MatchReplay.new()
		add_child(replay)
		replay.setup(self)
		if not (DevTools and DevTools.args.has("nohud")):
			hud = MatchHUD.new()
			add_child(hud)
			hud.setup(self)
	human.assign_initial()
	_place_for_entrance()


## Modelo do dono (1..5) de um jogador (docs/MODELOS_DO_DONO.md): 1 + hash(id) % 5 para todos; no time do usuário
## o modelo dele é EXCLUSIVO (o usuário fica com o escolhido e os colegas se distribuem entre os outros 4).
func model_id_for(side: String, d: Dictionary) -> int:
	var pid: String = str(d.get("id", ""))
	if side != user_side:
		return ModelosDono.model_for_player(pid)
	return ModelosDono.team_model(pid, user_player_id, user_model_id())


var _user_model: int = -1


## Modelo do usuário: `config.user_model_id`, senão appearance.model_id do jogador do usuário nos elencos, senão
## o escolhido na tela ESCOLHE O TEU JOGADOR (ModelosDono.user_model_id), senão o hash do id. 0 = sem jogador do
## usuário (partida rápida controlando o time: sem exclusividade).
func user_model_id() -> int:
	if _user_model >= 0:
		return _user_model
	_user_model = 0
	var cm: int = int(config.get("user_model_id", 0))
	if cm >= 1 and cm <= ModelosDono.COUNT:
		_user_model = cm
	elif user_player_id != "":
		for side: String in ["home", "away"]:
			for d: Variant in config.get(side + "_squad", []):
				if d is Dictionary and str((d as Dictionary).get("id", "")) == user_player_id:
					var m: int = int(((d as Dictionary).get("appearance", {}) as Dictionary).get("model_id", 0))
					if m >= 1 and m <= ModelosDono.COUNT:
						_user_model = m
		if _user_model == 0:
			_user_model = ModelosDono.user_model_id()
		if _user_model == 0:
			_user_model = ModelosDono.model_for_player(user_player_id)
	return _user_model


func _team_rating(side: String) -> float:
	var squad: Array = config.get(side + "_squad", [])
	var s: float = 0.0
	var n: int = 0
	for i: int in mini(11, squad.size()):
		s += float((squad[i] as Dictionary).get("overall", 60))
		n += 1
	return s / maxf(n, 1.0)


func _spawn_footballer(side: String, d: Dictionary, slot: int, role: String, parent: Node) -> Footballer:
	var fb := Footballer.new()
	fb.setup(d, side, role, self, ball, rng)
	fb.slot = slot
	fb.team = teams[side]
	fb.brain = PlayerBrain.new(fb, teams[side], self)
	parent.add_child(fb)
	if visuals:
		var kit: Dictionary = kit_for(side, d, role == "GOL")
		var cap: String = str(teams[side].takers.get("captain", ""))
		kit["captain"] = (cap != "" and cap == fb.pid) or (cap == "" and slot == 0 and false)
		fb.build_visual(kit, 1, model_id_for(side, d))
	stats.register(fb, rules.game_minute() if rules else 0.0)
	return fb


func _refresh_all_players() -> void:
	all_players.clear()
	for side: String in ["home", "away"]:
		for p: Footballer in (teams[side] as TeamAI).players:
			if p != null and p.on_pitch:
				all_players.append(p)


# ============================================================================================ laço principal

func _physics_process(_delta: float) -> void:
	if paused or finished and rules.state == "FINISHED":
		return
	var t0: int = Time.get_ticks_usec()
	_physics_step_loop()
	_perf_sim_us += Time.get_ticks_usec() - t0


func _physics_step_loop() -> void:
	var n: int = fast_steps
	if skipping:
		n = 240
	for i: int in n:
		_input_step = i == 0
		sim_step(DT)
		if skipping and (rules.state == "FINISHED" or not skipping):
			break


func sim_step(dt: float) -> void:
	sim_time += dt
	if replay != null and replay.playing:
		rules.step(dt)
		return
	rules.step(dt)
	if rules.state == "FINISHED":
		return
	if _input_step:
		human.sim_step(dt)
		_input_step = false
	_entrance_or_celebration(dt)
	for side: String in ["home", "away"]:
		var t: TeamAI = teams[side]
		t.update(dt)
	for p: Footballer in all_players:
		p.sim_step(dt)
	_separate(dt)
	ball.step(dt)
	if rules.state == "PLAYING" or rules.state == "PENALTY_SHOOTOUT" and rules.restart_executed:
		_ball_interactions()
		_slide_checks()
		if possession_side != "":
			stats.possession_time[possession_side] += dt
	officials.step(dt, ball.pos, rules.state)
	if benches:
		benches.step(dt, ball.pos)
	# grava até ~1,2 s depois do gol (o replay mostra o lance, não a comemoração) — ajuste do Agente 6
	if replay and not replay.playing and (rules.state != "GOAL_CELEBRATION" or float(_celebration.get("t", 0.0)) < 1.2):
		replay.record(dt)
	_clock_acc += dt
	if _clock_acc > 0.25:
		_clock_acc = 0.0
		var md: String = rules.minute_display()
		if md != _last_minute_str:
			_last_minute_str = md
			clock_updated.emit(md, rules.period)
		for side2: String in ["home", "away"]:
			(teams[side2] as TeamAI).coach_think(rules.game_minute())
	if _debug_scenario != "" and rules.state == "PLAYING" and sim_time > 2.0:
		_run_debug_scenario(_debug_scenario)
		_debug_scenario = ""
	if _debug_hb != null:
		_debug_handball_step()
	if _shot_slowmo_t >= 0.0:
		_shot_slowmo_t -= dt
		if _shot_slowmo_t < 0.0:
			Engine.time_scale = sim_speed


func _process(delta: float) -> void:
	if not visuals:
		return
	if _perf_on:
		_perf_measure(delta)
	if _shots_left > 0 and sim_time >= _shot_next:
		var path: String = "%s_%03d.png" % [_shot_prefix, _shot_index]
		DevTools.save_screenshot(path)
		_shot_index += 1
		_shots_left -= 1
		_shot_next = sim_time + _shot_dt
		if _shots_left == 0:
			SceneRouter.quit_game(0)
	_lod_acc += delta
	if _lod_acc > 0.25 and camera_rig:
		_lod_acc = 0.0
		var cp: Vector3 = camera_rig.camera_position()
		for p: Footballer in all_players:
			p.set_lod_for_distance(cp.distance_to(p.pos))
		officials.set_lod_for_camera(cp)


## Empurra jogadores sobrepostos (o mais forte empurra menos).
func _separate(_dt: float) -> void:
	var n: int = all_players.size()
	var min_d: float = 0.78
	for i: int in n:
		var a: Footballer = all_players[i]
		if a.down_t > 0.0:
			continue
		for j: int in range(i + 1, n):
			var b: Footballer = all_players[j]
			if b.down_t > 0.0:
				continue
			var dx: float = b.pos.x - a.pos.x
			var dz: float = b.pos.z - a.pos.z
			var d2: float = dx * dx + dz * dz
			if d2 < min_d * min_d and d2 > 0.000001:
				var d: float = sqrt(d2)
				var push: float = (min_d - d) * 0.5
				var wa: float = clampf(0.5 + (b.a_strength - a.a_strength) * 0.4, 0.15, 0.85)
				var nx: float = dx / d
				var nz: float = dz / d
				a.pos.x -= nx * push * 2.0 * wa
				a.pos.z -= nz * push * 2.0 * wa
				b.pos.x += nx * push * 2.0 * (1.0 - wa)
				b.pos.z += nz * push * 2.0 * (1.0 - wa)


# ============================================================================================ interação bola × jogadores

func _ball_interactions() -> void:
	if ball.holder != null:
		return
	if _pending_block != null:
		var pb: Footballer = _pending_block
		if not is_instance_valid(pb) or not pb.on_pitch or not ball.is_free() or ball.last_kick_kind != "cross":
			_pending_block = null
		elif Vector2(ball.pos.x - _pending_block_from.x, ball.pos.z - _pending_block_from.z).length() >= _pending_block_d - 0.5:
			_pending_block = null
			pb.face_target = ball.pos
			var own_x: float = -Consts.HALF_LENGTH * attack_dir(pb.side)
			if absf(own_x - ball.pos.x) < 30.0 and rng.randf() < 0.75:
				_concede_corner(pb)
			else:
				_deflect(pb, 0.6)
			return
	if ball.carrier != null:
		_gk_smother(ball.carrier as Footballer)
		if ball.carrier != null:
			_auto_poke(ball.carrier as Footballer)
		return
	# goleiros (mãos)
	for side: String in ["home", "away"]:
		var gk: Footballer = (teams[side] as TeamAI).goalkeeper()
		if gk != null and gk.pos.distance_to(ball.pos) < 3.2:
			if _gk_save_check(gk):
				return
	if handball_enabled and _handball_check():
		return
	var best: Footballer = null
	var bd: float = INF
	var by: float = ball.pos.y
	for p: Footballer in all_players:
		if not p.can_play_ball() or p.shepherd:
			continue
		var fp: Vector3 = p.pos + p.facing * 0.25
		var dx: float = ball.pos.x - fp.x
		var dz: float = ball.pos.z - fp.z
		var dh: float = sqrt(dx * dx + dz * dz)
		var reach: float = 0.8 + 0.25 * p.a_reaction
		if p == ball.intended:
			reach += 0.25
		if dh > reach or by > 1.55:
			# bloqueio com o corpo (bola rápida passando pelo jogador); chutes: corpo/perna esticada alcança mais
			var br: float = 0.58 if _is_shot_kind(ball.last_kick_kind) or ball.last_kick_kind == "cross" else 0.42
			if dh < br and by < 1.85 and ball.speed() > 9.0 and ball.last_touch != p and sim_time - ball.last_kick_time > 0.08:
				_block(p)
				return
			continue
		if dh < bd:
			bd = dh
			best = p
	if best != null:
		_try_control(best)


## Defensor com a bola nos pés (o condutor a empurrou para perto dele) pode roubá-la sem dar o bote:
## chance por passo pelos atributos (desarme × drible/controle do condutor, proteção).
func _auto_poke(c: Footballer) -> void:
	for o: Footballer in all_players:
		if o.side == c.side or o.stun_t > 0.0 or o.down_t > 0.0 or o.no_touch_t > 0.0:
			continue
		var gk_hands: bool = o.is_goalkeeper and Consts.in_penalty_area(o.pos, -attack_dir(o.side))
		if o.is_goalkeeper and not gk_hands:
			continue
		if not gk_hands and (not o.can_play_ball() or o.busy()):
			continue
		var fp: Vector3 = o.pos + o.facing * 0.3
		var dx: float = ball.pos.x - fp.x
		var dz: float = ball.pos.z - fp.z
		if dx * dx + dz * dz > (0.42 if not gk_hands else 0.9):
			continue
		var k: float = (teams[o.side] as TeamAI).ai_skill if not is_human(o) else 1.0
		var p: float = 0.05 + 0.11 * o.a_tackle * o.trait_mod("tackle_success") * k \
			- 0.06 * c.a_dribble * c.trait_mod("dribble_control") - (0.05 * c.a_strength if c.protecting else 0.0)
		if gk_hands:
			p = (0.1 + 0.12 * o.gk_reflex * o.trait_mod("gk_rush")) * k - 0.04 * c.a_dribble
		if gk_hands and rng.randf() < clampf(p, 0.04, 0.25):
			ball.carrier = null
			ball.holder = o
			o.hold_t = 0.0
			ball.last_touch = o
			c.stun_t = 0.3
			stats.add_player(o, "saves", 1)
			_touch(o)
			_set_possession(o.side)
			return
		if not gk_hands and rng.randf() < clampf(p, 0.015, 0.18):
			var dir: Vector3 = (o.facing + Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))).normalized()
			var od: Vector3 = _outward_dir(ball.pos, o.side)
			if od != Vector3.ZERO and rng.randf() < 0.55:
				ball.kick(od * rng.randf_range(5.0, 9.0) + Vector3(0, rng.randf_range(0.0, 1.2), 0), Vector3.ZERO, o, "tackle")
			else:
				ball.kick(dir * rng.randf_range(2.5, 5.0), Vector3.ZERO, o, "tackle")
			o.no_touch_t = 0.08
			c.stun_t = 0.25
			stats.add_player(o, "tackles", 1)
			_touch(o)
			return


## Goleiro que mergulha/sai nos pés do atacante pode ficar com a bola.
func _gk_smother(c: Footballer) -> void:
	if c == null:
		return
	var gk: Footballer = opponent_keeper(c.side)
	if gk == null or not (gk.act == Footballer.Act.DIVE or gk.act == Footballer.Act.GK_CATCH):
		return
	if bool(gk.act_params.get("smother", false)) or gk.pos.distance_to(ball.pos) > 2.2:
		return
	gk.update_save_volume()
	if _point_segment_dist(ball.pos, gk.save_a, gk.save_b) > gk.save_r + 0.4:
		return
	gk.act_params["smother"] = true
	var p: float = clampf(0.5 + 0.35 * gk.gk_reflex * gk.trait_mod("gk_rush") - 0.3 * c.a_dribble * c.trait_mod("dribble_control"), 0.15, 0.85)
	if rng.randf() < p:
		c.stun_t = 0.5
		if Consts.in_penalty_area(gk.pos, -attack_dir(gk.side)):
			ball.carrier = null
			ball.holder = gk
			gk.hold_t = 0.0
		else:
			ball.kick(Vector3(-attack_dir(c.side) * 6.0, 1.0, rng.randf_range(-4, 4)), Vector3.ZERO, gk, "tackle")
		ball.last_touch = gk
		_touch(gk)
		_set_possession(gk.side)
		stats.add_player(gk, "saves", 1)


func _try_control(p: Footballer) -> void:
	var rel: Vector3 = ball.vel - p.vel_h
	var rs: float = rel.length()
	var first: float = p.a_control * p.trait_mod("first_touch")
	var limit: float = 9.0 + 15.0 * first
	if ball.pos.y > 0.9:
		limit *= 0.75
	# domínio sob pressão (adversário colado) é pior — Agente 5B
	var opp_close: Footballer = nearest_opponent(p, 1.6)
	if opp_close != null:
		limit *= 0.72 + 0.18 * p.a_composure
	var intended: bool = ball.intended == p
	var lt: Footballer = ball.last_touch as Footballer
	var is_opp_pass: bool = lt != null and lt.side != p.side and sim_time - ball.last_kick_time < 3.0 and ball.speed() > 4.0
	# interceptação: avaliada uma vez por "encontro"
	if is_opp_pass and not intended:
		var key: float = ball.last_kick_time
		if float(_encounter.get(p, -1.0)) == key:
			return
		_encounter[p] = key
		var chance: float = clampf(0.35 + 0.5 * p.a_intercept * p.trait_mod("interception_range") - ball.speed() * 0.012, 0.15, 0.92)
		chance *= 0.7 + 0.4 * (teams[p.side] as TeamAI).ai_skill if not is_human(p) else 1.0
		if rng.randf() > chance:
			return
		# defensor perto do próprio gol cortando cruzamento/passe/chute: muitas vezes manda para escanteio — Agente 5B
		var own_x: float = -Consts.HALF_LENGTH * attack_dir(p.side)
		if absf(own_x - ball.pos.x) < 26.0 and not p.is_goalkeeper:
			var pc: float = {"cross": 0.42, "lob": 0.3, "long": 0.3, "free_kick": 0.35, "through": 0.22, "pass": 0.1,
				"shoot": 0.4, "power": 0.4, "volley": 0.4, "header": 0.25, "header_shot": 0.35}.get(ball.last_kick_kind, 0.08)
			pc *= 1.75 - 0.4 * p.a_composure + count_opponents_near(p, 2.0) * 0.15
			if rng.randf() < pc:
				_concede_corner(p)
				return
		# corte esticado: bola forte só é desviada (sobra, lateral, escanteio) — Agente 5B
		var bs: float = ball.speed()
		if bs > 8.0 and rng.randf() < clampf(0.12 + bs * 0.02 - p.a_control * 0.15 - p.a_intercept * 0.1, 0.05, 0.45):
			_deflect(p, 0.5)
			return
	if rs > limit:
		# domínio ruim: a bola espirra (perto da linha, muitas vezes para fora — Agente 5B)
		var away: Vector3 = (ball.vel * -0.35 + Vector3(rng.randf_range(-3, 3), absf(rng.randf_range(0, 2.5)), rng.randf_range(-3, 3)))
		if absf(ball.pos.z) > 27.0 and rng.randf() < 0.5:
			away = Vector3(rng.randf_range(-2.0, 2.0), rng.randf_range(0.0, 1.5), signf(ball.pos.z) * rng.randf_range(3.0, 6.0))
		ball.kick(away, Vector3.ZERO, p, "deflect")
		p.no_touch_t = 0.35
		_touch(p)
		return
	var opp_had: bool = possession_side != "" and possession_side != p.side
	ball.carrier = p
	ball.intended = null
	ball.last_touch = p
	_touch(p)
	if p.anim and ball.pos.y > 0.9:
		p.play_anim("chest_control", {"contact_time": 0.05})
	elif p.anim and rs > 6.0 and p.lod_level == 0:
		p.play_anim("first_touch", {"contact_time": 0.05})
	if is_opp_pass and opp_had:
		stats.add_player(p, "interceptions", 1)
	_set_possession(p.side)


func _block(p: Footballer) -> void:
	var n: Vector3 = (ball.pos - (p.pos + Vector3(0, 1.0, 0)))
	n.y *= 0.3
	n = n.normalized()
	var vn: float = ball.vel.dot(n)
	var v: Vector3 = ball.vel - n * vn * 1.4
	v *= 0.35
	v += Vector3(rng.randf_range(-2, 2), rng.randf_range(0.5, 3.0), rng.randf_range(-2, 2))
	var was_shot: bool = _is_shot_kind(ball.last_kick_kind)
	# chute/cruzamento travado: muitas vezes a bola segue desviada e sai pela linha de fundo (escanteio) — Agente 5B
	if (was_shot or ball.last_kick_kind == "cross") and rng.randf() < 0.7:
		var sg: float = 1.0 if rng.randf() < 0.5 else -1.0
		v = KickSolver.rotate_y(ball.vel, sg * rng.randf_range(0.3, 0.9)) * rng.randf_range(0.4, 0.7)
		v.y = rng.randf_range(0.5, 4.5)
	ball.kick(v, Vector3.ZERO, p, "deflect")
	p.no_touch_t = 0.2
	if was_shot:
		stats.add_player(p, "blocks", 1)
	_touch(p)


## Desvio (corte esticado) de uma bola forte: sobra para o lado, às vezes para fora perto das linhas (Agente 5B).
func _deflect(p: Footballer, out_chance: float) -> void:
	var bs: float = ball.speed()
	var v: Vector3 = KickSolver.rotate_y(ball.vel, rng.randf_range(-1.3, 1.3)) * rng.randf_range(0.3, 0.65)
	var od: Vector3 = _outward_dir(ball.pos, p.side)
	if od != Vector3.ZERO and rng.randf() < out_chance:
		v = od * bs * rng.randf_range(0.45, 0.7)
	v.y = absf(v.y) + rng.randf_range(0.3, 2.5)
	ball.kick(v, Vector3.ZERO, p, "deflect")
	p.no_touch_t = 0.3
	_touch(p)
	_clear_anim(p)


## Mão na bola (Agente 5B): bola alta/meia-altura batendo no braço/mão de um jogador de linha (o goleiro dentro
## da própria área pode). Contato pelos segmentos ombro→cotovelo→mão (ossos UpperArm/Forearm/Hand do esqueleto ou
## aproximação da pose: Footballer.update_arms). Intenção = braço aberto, longe do corpo (arm_spread), exceto bola
## à queima-roupa com o braço pouco aberto; sem intenção a bola só desvia e o jogo segue.
func _handball_check() -> bool:
	if rules.state != "PLAYING" or not ball.is_free():
		return false
	if ball.pos.y < 0.55 or ball.pos.y > 2.6 or ball.speed() < 3.0:
		return false
	for p: Footballer in all_players:
		if p.down_t > 0.0 or not p.on_pitch:
			continue
		var dx: float = ball.pos.x - p.pos.x
		var dz: float = ball.pos.z - p.pos.z
		if dx * dx + dz * dz > 1.1:
			continue
		if p == ball.last_touch and sim_time - ball.last_kick_time < 0.3:
			continue
		if p.is_goalkeeper and Consts.in_penalty_area(p.pos, -attack_dir(p.side)):
			continue
		if float(_hb_key.get(p, -1.0)) == ball.last_kick_time:
			continue
		p.update_arms()
		var hit: int = -1
		for s: int in 2:
			var d: float = minf(_point_segment_dist(ball.pos, p.arm_pts[s * 3], p.arm_pts[s * 3 + 1]),
				_point_segment_dist(ball.pos, p.arm_pts[s * 3 + 1], p.arm_pts[s * 3 + 2]))
			if d < Ball.R + 0.05:
				hit = s
				break
		if hit < 0:
			continue
		_hb_key[p] = ball.last_kick_time
		return _on_handball(p, hit)
	return false


## Decide a mão na bola: com intenção → falta/pênalti (+ cartão quando impede ataque promissor/gol); sem
## intenção → a bola só desvia. Devolve true se o lance foi parado.
func _on_handball(p: Footballer, s: int) -> bool:
	var spread: float = p.arm_spread[s]
	var lt: Footballer = ball.last_touch as Footballer
	var close: bool = lt != null and lt.pos.distance_to(p.pos) < 2.2 and sim_time - ball.last_kick_time < 0.4
	var deliberate: bool = spread > 0.5 and not (close and spread < 0.75)
	var from_opp: bool = lt != null and lt.side != p.side
	if not deliberate:
		var v: Vector3 = ball.vel * -0.2 + Vector3(rng.randf_range(-2, 2), rng.randf_range(0.3, 1.5), rng.randf_range(-2, 2))
		ball.kick(v, Vector3.ZERO, p, "deflect")
		p.no_touch_t = 0.25
		_touch(p)
		return true
	var color: String = ""
	if from_opp and _is_shot_kind(ball.last_kick_kind) and _predict_on_target(lt.side):
		color = "vermelho"          # impediu um gol com a mão
	elif from_opp and (_is_shot_kind(ball.last_kick_kind) or ball.last_kick_kind in ["cross", "through", "lob"]):
		color = "amarelo"           # parou um ataque promissor
	elif spread > 0.9:
		color = "amarelo"
	rules.on_handball(p, ball.pos, color)
	return true


## Corte para escanteio (Agente 5B): o defensor manda a bola pela própria linha de fundo, sempre por fora das
## traves (nunca contra o próprio gol).
func _concede_corner(p: Footballer) -> void:
	var own_x: float = -Consts.HALF_LENGTH * attack_dir(p.side)
	var gx: float = signf(own_x)
	var zs: float = signf(ball.pos.z) if absf(ball.pos.z) > 0.3 else (1.0 if rng.randf() < 0.5 else -1.0)
	var dx: float = maxf(absf(own_x - ball.pos.x), 0.5)
	var zc: float = zs * maxf(absf(ball.pos.z) + rng.randf_range(2.0, 9.0), Consts.GOAL_WIDTH * 0.5 + rng.randf_range(2.5, 10.0))
	zc = clampf(zc, -Consts.HALF_WIDTH + 1.0, Consts.HALF_WIDTH - 1.0)
	var v: Vector3 = Vector3(gx * dx, 0.0, zc - ball.pos.z).normalized() * rng.randf_range(8.0, 13.0)
	v.y = rng.randf_range(1.5, 6.0)
	ball.kick(v, Vector3.ZERO, p, "deflect")
	p.no_touch_t = 0.35
	_touch(p)
	_clear_anim(p)


## Animação do corte/desvio (cabeceio se a bola vem alta, senão batida curta) — passa pela API do Footballer
## para também ficar gravada no replay.
func _clear_anim(p: Footballer) -> void:
	if ball.pos.y > 1.3:
		p.play_anim("header", {"contact_time": 0.05})
	else:
		p.play_anim("pass", {"contact_time": 0.05, "power": 0.9})


## Direção "para fora" para cortes/desvios perto das linhas (Agente 5B): a lateral mais próxima ou, perto da própria
## linha de fundo (fora da boca do gol), a linha de fundo. ZERO quando a bola está longe das linhas.
func _outward_dir(p: Vector3, def_side: String) -> Vector3:
	var own_x: float = -Consts.HALF_LENGTH * attack_dir(def_side)
	var dz: float = Consts.HALF_WIDTH - absf(p.z)
	var dx: float = absf(own_x - p.x)
	if dx < 20.0 and absf(p.z) > Consts.GOAL_WIDTH * 0.5 + 3.0 and (dx < dz or dx < 8.0):
		return Vector3(signf(own_x), 0, signf(p.z) * 0.6).normalized()
	if dz < 12.0:
		return Vector3(rng.randf_range(-0.5, 0.5), 0, signf(p.z + 0.001)).normalized()
	return Vector3.ZERO


func _gk_save_check(gk: Footballer) -> bool:
	if not gk.can_play_ball() and gk.act != Footballer.Act.DIVE:
		return false
	if gk.down_t > 0.0 and gk.act != Footballer.Act.DIVE:
		return false
	var own_goal_sign: int = -attack_dir(gk.side)
	if not Consts.in_penalty_area(Vector3(gk.pos.x, 0, gk.pos.z), own_goal_sign):
		return false
	gk.update_save_volume()
	var d: float = _point_segment_dist(ball.pos, gk.save_a, gk.save_b)
	if d > gk.save_r + Ball.R:
		return false
	var lt: Footballer = ball.last_touch as Footballer
	var back_pass: bool = lt != null and lt.side == gk.side and lt != gk and ball.last_kick_kind in ["pass", "through", "lob", "long", "clear", "cross", "kickoff"]
	var spd: float = ball.speed()
	var on_target_shot: bool = _is_shot_kind(ball.last_kick_kind) and lt != null and lt.side != gk.side
	var handling: float = gk.gk_handling * gk.trait_mod("gk_handling")
	var catch_lim: float = 9.5 + 12.0 * handling
	var p_catch: float = clampf(1.15 - spd / catch_lim, 0.0, 0.95)
	if gk.act == Footballer.Act.DIVE and gk.act_name in ["gk_dive_left", "gk_dive_right"]:
		p_catch *= 0.45
	if back_pass:
		# recuo com o pé: não pode pegar com a mão — domina com o pé (vira condutor)
		if spd < 14.0 and ball.pos.y < 0.8:
			ball.carrier = gk
			ball.last_touch = gk
			_touch(gk)
			_set_possession(gk.side)
			return true
		p_catch = 0.0
	if ball.pos.y > 2.6 or gk.act_name == "gk_punch":
		p_catch = 0.0
	if (spd < 2.5 or rng.randf() < p_catch) and ball.pos.y < 2.5:
		ball.holder = gk
		ball.intended = null
		ball.last_touch = gk
		gk.hold_t = 0.0
		if gk.act != Footballer.Act.DIVE:
			gk.play_anim("gk_catch", {"contact_time": 0.05})
		_touch(gk)
		_set_possession(gk.side)
		if on_target_shot and spd > 6.0:
			_register_save(gk)
		return true
	# espalma / soco: para o lado (às vezes para escanteio)
	var gsign: float = float(own_goal_sign)
	var out := Vector3(-gsign * rng.randf_range(2.0, 6.0), rng.randf_range(1.0, 4.5), signf(ball.pos.z - gk.pos.z + 0.01) * rng.randf_range(3.0, 7.0))
	# chute forte/no canto: espalma para escanteio (pela linha de fundo) ou por cima do travessão — Agente 5B
	var p_corner: float = clampf(0.5 + (spd - 12.0) * 0.03 + absf(ball.pos.z - gk.pos.z) * 0.08, 0.5, 0.85)
	if rng.randf() < p_corner:
		out = Vector3(gsign * rng.randf_range(1.0, 3.0), rng.randf_range(2.0, 5.0), signf(ball.pos.z + 0.01) * rng.randf_range(5.0, 9.0))
		if ball.pos.y > 1.7 and absf(ball.pos.z) < Consts.GOAL_WIDTH * 0.5:
			out = Vector3(gsign * rng.randf_range(2.0, 3.5), rng.randf_range(5.5, 7.5), signf(ball.pos.z + 0.01) * rng.randf_range(0.5, 2.5))
	out += Vector3(0, 0, ball.vel.z * 0.3)
	ball.kick(out * clampf(spd / 18.0, 0.5, 1.4), Vector3.ZERO, gk, "parry")
	gk.no_touch_t = 0.4
	_touch(gk)
	if on_target_shot and spd > 6.0:
		_register_save(gk)
	return true


func _register_save(gk: Footballer) -> void:
	stats.add_player(gk, "saves", 1)
	add_event("save", gk.side, gk.pid, {})
	if crowd:
		crowd.call("set_excitement", 0.7)
	if benches:
		benches.react(other(gk.side), "chance")
	last_shot.clear()


static func _point_segment_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab: Vector3 = b - a
	var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _touch(p: Footballer) -> void:
	p.last_touch_time = sim_time
	stats.add_player(p, "touches", 1)
	# passe completado?
	if not _pending_pass.is_empty():
		var fo: Object = instance_from_id(int(_pending_pass["from_id"]))
		if fo == null or not is_instance_valid(fo):
			_pending_pass.clear()
			rules.on_touch(p)
			return
		var from: Footballer = fo as Footballer
		if from != p:
			if from.side == p.side:
				stats.add_player(from, "passes_completed", 1)
				_prev_pass_from = from
			else:
				_prev_pass_from = null
			_pending_pass.clear()
	rules.on_touch(p)


func _set_possession(side: String) -> void:
	if side != possession_side:
		possession_side = side
		possession_changed.emit(side)
		if human:
			human.on_possession_changed(side)


func _slide_checks() -> void:
	for p: Footballer in all_players:
		if p.act != Footballer.Act.SLIDE or p.body_t <= 0.0 or bool(p.act_params.get("resolved", false)):
			continue
		var foot: Vector3 = p.pos + p.facing * 0.85
		var bd: float = Vector2(ball.pos.x - foot.x, ball.pos.z - foot.z).length()
		var victim: Footballer = null
		for o: Footballer in all_players:
			if o.side == p.side or o.down_t > 0.0:
				continue
			if Vector2(o.pos.x - foot.x, o.pos.z - foot.z).length() < 0.75:
				victim = o
				break
		if bd < 0.9 and ball.pos.y < 0.6 and (victim == null or rng.randf() < 0.5 + 0.4 * p.a_slide * p.trait_mod("slide_tackle_success")):
			p.act_params["resolved"] = true
			var c: Footballer = ball.carrier as Footballer
			ball.kick(p.facing * rng.randf_range(5.0, 9.0) + Vector3(0, 0.6, 0), Vector3.ZERO, p, "tackle")
			p.no_touch_t = 0.2
			stats.add_player(p, "tackles", 1)
			_touch(p)
			if c != null:
				c.stun_t = 0.5
			if victim != null and rng.randf() < 0.35:
				victim.fall(0.7)
		elif victim != null:
			p.act_params["resolved"] = true
			var behind: bool = victim.facing.dot((victim.pos - p.pos).normalized()) > 0.4
			var sev: float = 0.22 + p.speed_now * 0.025 + (0.32 if behind else 0.0) + p.a_aggression * 0.12 - p.a_slide * 0.2 + rng.randf() * 0.25
			sev *= p.trait_mod("foul_risk")
			_foul(p, victim, clampf(sev, 0.2, 1.2), behind)


# ============================================================================================ ganchos do Footballer

func on_kick(fb: Footballer, kind: String, params: Dictionary) -> void:
	if visuals:
		AudioManager.play_sfx("kick", ball.pos, -2.0 + clampf(ball.speed() / 30.0, 0.0, 1.0) * 4.0)
	_touch(fb)
	_pending_pass.clear()
	var shootout: bool = rules.state == "PENALTY_SHOOTOUT"
	if kind in ["pass", "through", "lob", "cross", "long", "gk_throw", "gk_kick", "throw_in", "header", "corner", "goal_kick", "kickoff"]:
		if not shootout:
			stats.add_player(fb, "passes", 1)
			_pending_pass = {"from_id": fb.get_instance_id(), "t": sim_time}
	if _is_shot_kind(kind) and not shootout:
		shot_id += 1
		var on_t: bool = _predict_on_target(fb.side)
		last_shot = {"side": fb.side, "player": fb, "t": sim_time, "on_target": on_t, "id": shot_id}
		stats.add_player(fb, "shots", 1)
		if on_t:
			stats.add_player(fb, "shots_on_target", 1)
		if _prev_pass_from != null and _prev_pass_from.side == fb.side and _prev_pass_from != fb:
			stats.add_player(_prev_pass_from, "key_passes", 1)
		shot_taken.emit({"side": fb.side, "player_id": fb.pid, "on_target": on_t, "kind": kind})
		if crowd:
			crowd.call("set_excitement", 0.55)
		_maybe_slowmo(fb)
	if kind == "penalty" or (shootout and _is_shot_kind(kind)):
		_keeper_penalty_reaction(fb)
	rules.on_pass_made(fb, kind)
	# cruzamento com marcador colado na frente: pode bater nele (escanteio/sobra) — Agente 5B
	_pending_block = null
	if kind == "cross" and rules.state == "PLAYING":
		var opp: Footballer = nearest_opponent(fb, 3.0)
		if opp != null and not opp.is_goalkeeper:
			var to_o: Vector3 = Vector3(opp.pos.x - ball.pos.x, 0, opp.pos.z - ball.pos.z)
			var bv: Vector3 = Vector3(ball.vel.x, 0, ball.vel.z)
			if to_o.length() > 0.1 and bv.length() > 0.1 and to_o.normalized().dot(bv.normalized()) > 0.25 \
					and rng.randf() < 0.42 + 0.25 * opp.a_mark - 0.15 * fb.a_cross:
				_pending_block = opp
				_pending_block_d = to_o.length()
				_pending_block_from = ball.pos


func _is_shot_kind(k: String) -> bool:
	return k in ["shoot", "power", "chip", "volley", "penalty", "free_kick", "header_shot", "bicycle"]


func _predict_on_target(side: String) -> bool:
	var gx: float = Consts.HALF_LENGTH * attack_dir(side)
	var c: Vector4 = ball.cross_plane_x(gx)
	return c.w >= 0.0 and absf(c.z) < Consts.GOAL_WIDTH * 0.5 + 0.05 and c.y < Consts.GOAL_HEIGHT + 0.05


func on_whiff(fb: Footballer) -> void:
	fb.lock_t = 0.25


## Desarme em pé.
func resolve_tackle(t: Footballer, _slide: bool) -> void:
	var c: Footballer = ball.carrier as Footballer
	var foot: Vector3 = t.pos + t.facing * 0.7
	if c == null or c.side == t.side:
		# bola solta perto: toca nela
		if ball.is_free() and Vector2(ball.pos.x - foot.x, ball.pos.z - foot.z).length() < 1.0 and ball.pos.y < 0.7:
			ball.kick(t.facing * 5.0, Vector3.ZERO, t, "tackle")
			t.no_touch_t = 0.15
			_touch(t)
		return
	var d: float = Vector2(ball.pos.x - foot.x, ball.pos.z - foot.z).length()
	var dbody: float = t.pos.distance_to(c.pos)
	var reach: float = 1.25 + 0.35 * t.a_tackle
	if d > reach and dbody > 1.6:
		stats.add_player(t, "tackles_failed", 1)
		t.lock_t = 0.45
		t.lock_scale = 0.2
		return
	var behind: bool = c.facing.dot((c.pos - t.pos).normalized()) > 0.55
	var pw: float = 0.32 + 0.55 * t.a_tackle * t.trait_mod("tackle_success")
	pw -= 0.28 * c.a_control * c.trait_mod("dribble_control") + 0.12 * c.a_balance * c.trait_mod("balance_contact")
	if c.protecting:
		pw -= 0.15 * c.a_strength
	if d > 0.9:
		pw -= 0.2
	pw *= 0.8 + 0.3 * (teams[t.side] as TeamAI).ai_skill if not is_human(t) else 1.0
	pw = clampf(pw, 0.08, 0.88)
	if rng.randf() < pw:
		var dir: Vector3 = (t.facing + Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))).normalized()
		var od: Vector3 = _outward_dir(ball.pos, t.side)
		if od != Vector3.ZERO and rng.randf() < 0.65:
			# corte para fora perto da linha (lateral/escanteio) — Agente 5B
			ball.kick(od * rng.randf_range(6.0, 10.0) + Vector3(0, rng.randf_range(0.0, 1.5), 0), Vector3.ZERO, t, "tackle")
		else:
			ball.kick(dir * rng.randf_range(3.0, 6.5), Vector3.ZERO, t, "tackle")
		t.no_touch_t = 0.12
		c.stun_t = 0.35
		stats.add_player(t, "tackles", 1)
		_touch(t)
		return
	stats.add_player(t, "tackles_failed", 1)
	var p_foul: float = (0.075 + 0.19 * t.a_aggression + (0.3 if behind else 0.0)) * t.trait_mod("foul_risk")
	# dentro da própria área o defensor é bem mais cuidadoso (pênaltis eram ~3 por partida) — Agente 5B
	if Consts.in_penalty_area(c.pos, -attack_dir(t.side)):
		p_foul *= 0.3
	if t.yellow_cards > 0:
		p_foul *= 0.55
	if rng.randf() < p_foul and dbody < 1.6:
		_foul(t, c, clampf(0.12 + (0.3 if behind else 0.0) + t.a_aggression * 0.2 + rng.randf() * 0.32, 0.1, 1.1), behind)
	else:
		t.lock_t = 0.5
		t.lock_scale = 0.25


func resolve_shoulder(t: Footballer) -> void:
	var c: Footballer = ball.carrier as Footballer
	if c == null or c.side == t.side or t.pos.distance_to(c.pos) > 1.4:
		return
	var win: float = 0.3 + (t.a_strength * t.trait_mod("shoulder_charge") - c.a_balance * c.trait_mod("balance_contact")) * 0.6
	if rng.randf() < clampf(win, 0.1, 0.8):
		c.stun_t = 0.6
		ball.carrier = null
		ball.kick(c.vel_h * 0.8 + t.facing * 1.5, Vector3.ZERO, t, "tackle")
		_touch(t)
		stats.add_player(t, "tackles", 1)
	elif rng.randf() < 0.12 * t.trait_mod("foul_risk"):
		_foul(t, c, 0.3, false)


func _foul(fouler: Footballer, victim: Footballer, severity: float, behind: bool) -> void:
	var last_man: bool = false
	var vt: TeamAI = teams[victim.side]
	var vf: Vector2 = vt.to_frame(victim.pos)
	if (ball.carrier == victim or victim.pos.distance_to(ball.pos) < 2.0) and vf.x > 22.0:
		last_man = defenders_between(fouler.side, victim.pos) <= 1 and absf(vf.y) < 20.0
	stats.add_player(victim, "fouled", 1)
	rules.on_foul({"fouler": fouler, "victim": victim, "severity": severity, "pos": victim.pos, "from_behind": behind,
		"last_man": last_man})


func on_skill_started(fb: Footballer, _skill: String, side_sign: float) -> void:
	for o: Footballer in all_players:
		if o.side == fb.side or o.is_goalkeeper:
			continue
		var rel: Vector3 = o.pos - fb.pos
		if rel.length() > 3.8 or rel.normalized().dot(fb.facing) < 0.0:
			continue
		var p: float = 0.3 + 0.55 * fb.a_dribble * fb.trait_mod("skill_move_success") - 0.4 * o.a_reaction * (0.6 + 0.4 * o.a_mark)
		if rng.randf() < clampf(p, 0.08, 0.85):
			o.stun_t = rng.randf_range(0.45, 0.85)
			# o defensor "compra" a finta para o lado errado
			o.vel_h += fb.facing.cross(Vector3.UP) * (-side_sign) * 1.5


func on_skill_contact(fb: Footballer, _skill: String) -> void:
	stats.add_player(fb, "dribbles", 1)


# ============================================================================================ consultas para IA

func ai_can_act() -> bool:
	return rules.state == "PLAYING"


func other(side: String) -> String:
	return "away" if side == "home" else "home"


## +1 se o time ataca para +X neste período.
func attack_dir(side: String) -> int:
	if rules.state == "PENALTY_SHOOTOUT":
		return 1 if side == rules.restart_side else -1
	var home_dir: int = 1 if rules.period % 2 == 1 or rules.period == 0 else -1
	return home_dir if side == "home" else -home_dir


func side_attacking_goal(gsign: int) -> String:
	return "home" if attack_dir("home") == gsign else "away"


func ai_skill_for(side: String) -> float:
	var base: float = float(DIFFICULTY_SKILL.get(difficulty, 0.78))
	if control_mode == "spectate" or user_side == "none":
		return 0.9
	return 0.88 if side == user_side else base


func accuracy_mult(fb: Footballer) -> float:
	if is_human(fb):
		return 0.85 if bool(Settings.controls.get("assisted_shot", true)) else 1.0
	var s: float = (teams[fb.side] as TeamAI).ai_skill
	return lerpf(1.6, 0.8, clampf((s - 0.55) / 0.52, 0.0, 1.0))


func gk_reaction_time(gk: Footballer) -> float:
	var r: float = gk.gk_reflex * gk.trait_mod("gk_reflex")
	return 0.08 + (1.0 - r) * 0.17 + (1.0 - (teams[gk.side] as TeamAI).ai_skill) * 0.2 + rng.randf() * 0.05


func fatigue_cap(fb: Footballer) -> float:
	var m: float = rules.game_minute()
	return clampf(1.0 - 0.3 * (m / 90.0) * (1.3 - fb.a_stamina), 0.45, 1.0)


func score_mentality_shift(side: String) -> float:
	var m: float = rules.game_minute()
	if m < 60.0:
		return 0.0
	var diff: int = (home_goals - away_goals) * (1 if side == "home" else -1)
	var k: float = clampf((m - 60.0) / 30.0, 0.0, 1.0)
	if diff < 0:
		return 0.5 * k
	if diff > 0:
		return -0.35 * k
	return 0.0


func intercept_time(fb: Footballer) -> float:
	var c: Vector4 = _intercept(fb)
	return c.z


func intercept_point(fb: Footballer) -> Vector3:
	var c: Vector4 = _intercept(fb)
	return Vector3(c.x, 0, c.y)


func _intercept(fb: Footballer) -> Vector4:
	var cached: Variant = _icache.get(fb, null)
	if cached is Vector4 and (cached as Vector4).w > sim_time - 0.05:
		return cached
	var res: Vector4
	if ball.carrier != null or ball.holder != null:
		var cp: Vector3 = ball.pos
		res = Vector4(cp.x, cp.z, fb.pos.distance_to(cp) / maxf(fb.max_speed_cache, 4.0), sim_time)
	else:
		ball.predict()
		var spd: float = maxf(fb.max_speed_cache, 4.0) * 0.92
		var react: float = 0.12 + (1.0 - fb.a_reaction) * 0.15
		res = Vector4(ball.pred_pos[Ball.PRED_STEPS].x, ball.pred_pos[Ball.PRED_STEPS].z, 4.5, sim_time)
		var k: int = 0
		while k <= Ball.PRED_STEPS:
			var bp: Vector3 = ball.pred_pos[k]
			var t: float = k * Ball.PRED_DT
			if bp.y < 1.9:
				var d: float = Vector2(bp.x - fb.pos.x, bp.z - fb.pos.z).length() - 0.6
				if d / spd + react <= t or d < 0.2:
					res = Vector4(bp.x, bp.z, t, sim_time)
					break
			k += 2
	_icache[fb] = res
	return res


## Tempo (s) até a bola solta sair pela lateral ou pela linha de fundo (fora do gol) se ninguém tocar; −1 se ela
## para dentro do campo (Agente 5B). Usa a previsão da bola já calculada no passo (sem alocação).
func ball_exit_time() -> float:
	if _exit_cache_t == sim_time:
		return _exit_cache
	_exit_cache_t = sim_time
	_exit_cache = -1.0
	if not ball.is_free():
		return -1.0
	ball.predict()
	var k: int = 0
	while k <= Ball.PRED_STEPS:
		var bp: Vector3 = ball.pred_pos[k]
		if absf(bp.z) - Ball.R > Consts.HALF_WIDTH or (absf(bp.x) - Ball.R > Consts.HALF_LENGTH and Ball.goal_side(bp) == 0):
			_exit_cache = k * Ball.PRED_DT
			break
		k += 1
	return _exit_cache


func count_opponents_near(fb: Footballer, r: float) -> int:
	var n: int = 0
	var r2: float = r * r
	for o: Footballer in all_players:
		if o.side != fb.side and o.pos.distance_squared_to(fb.pos) < r2:
			n += 1
	return n


func nearest_opponent(fb: Footballer, r: float) -> Footballer:
	var best: Footballer = null
	var bd: float = r * r
	for o: Footballer in all_players:
		if o.side == fb.side:
			continue
		var d: float = o.pos.distance_squared_to(fb.pos)
		if d < bd:
			bd = d
			best = o
	return best


func nearest_opponent_dist(fb: Footballer) -> float:
	var bd: float = INF
	for o: Footballer in all_players:
		if o.side != fb.side:
			bd = minf(bd, o.pos.distance_squared_to(fb.pos))
	return sqrt(bd) if bd < INF else 50.0


func count_blockers(from: Vector3, goal: Vector3) -> int:
	var n: int = 0
	var shooter_side: String = ""
	var c: Footballer = ball.carrier as Footballer
	if c != null:
		shooter_side = c.side
	var seg: Vector3 = Vector3(goal.x - from.x, 0, goal.z - from.z)
	var len2: float = seg.length_squared()
	for o: Footballer in all_players:
		if o.side == shooter_side or o.is_goalkeeper:
			continue
		var rel: Vector3 = Vector3(o.pos.x - from.x, 0, o.pos.z - from.z)
		var t: float = rel.dot(seg) / maxf(len2, 0.01)
		if t <= 0.02 or t >= 1.0:
			continue
		var perp: float = (rel - seg * t).length()
		if perp < 0.9 + t * 2.5:
			n += 1
	return n


func count_teammates_in_box(side: String) -> int:
	var n: int = 0
	var gs: int = attack_dir(side)
	for p: Footballer in all_players:
		if p.side == side and Consts.in_penalty_area(p.pos, gs):
			n += 1
	return n


func space_ahead(fb: Footballer, goal: Vector3) -> float:
	var dir: Vector3 = Vector3(goal.x - fb.pos.x, 0, goal.z - fb.pos.z).normalized()
	var best: float = 20.0
	for o: Footballer in all_players:
		if o.side == fb.side:
			continue
		var rel: Vector3 = Vector3(o.pos.x - fb.pos.x, 0, o.pos.z - fb.pos.z)
		var d: float = rel.length()
		if d > 0.01 and rel.dot(dir) / d > 0.6:
			best = minf(best, d)
	return best


func lane_safety(from: Vector3, to: Vector3, side: String, lob: bool) -> float:
	var seg: Vector3 = Vector3(to.x - from.x, 0, to.z - from.z)
	var L: float = seg.length()
	if L < 0.5:
		return 1.0
	var dir: Vector3 = seg / L
	var pass_speed: float = clampf(8.0 + L * 0.3, 9.0, 20.0)
	var safety: float = 1.0
	for o: Footballer in all_players:
		if o.side == side:
			continue
		var rel: Vector3 = Vector3(o.pos.x - from.x, 0, o.pos.z - from.z)
		var along: float = rel.dot(dir)
		if along < 0.5 or along > L + 1.5:
			continue
		if lob and along < L - 4.0:
			continue
		var perp: float = (rel - dir * along).length()
		var reach: float = 0.9 + 0.7 * o.a_intercept
		var t_ball: float = along / pass_speed
		var t_opp: float = maxf(perp - reach, 0.0) / 6.5 + 0.22
		if t_opp < t_ball + 0.1:
			var risk: float = clampf((t_ball + 0.1 - t_opp) * 2.2, 0.0, 1.0)
			safety *= 1.0 - risk * 0.85
	return safety


func landing_safety(target: Vector3, side: String) -> float:
	var dmin: float = INF
	for o: Footballer in all_players:
		if o.side != side:
			dmin = minf(dmin, o.pos.distance_to(target))
	return clampf((dmin - 1.5) / 7.0, 0.05, 1.0)


func lane_blocker(from: Vector3, to: Vector3, side: String) -> Footballer:
	var seg: Vector3 = Vector3(to.x - from.x, 0, to.z - from.z)
	var L: float = seg.length()
	if L < 1.0:
		return null
	var dir: Vector3 = seg / L
	for o: Footballer in all_players:
		if o.side == side:
			continue
		var rel: Vector3 = Vector3(o.pos.x - from.x, 0, o.pos.z - from.z)
		var along: float = rel.dot(dir)
		if along > 1.0 and along < L - 1.0 and (rel - dir * along).length() < 1.4:
			return o
	return null


func shot_incoming(def_side: String) -> bool:
	if last_shot.is_empty() or not ball.is_free():
		return false
	if str(last_shot["side"]) == def_side:
		return false
	if sim_time - float(last_shot["t"]) > 2.5:
		return false
	var gx: float = -Consts.HALF_LENGTH * attack_dir(def_side)
	return ball.vel.x * signf(gx) > 3.0


func opponent_keeper(side: String) -> Footballer:
	return (teams[other(side)] as TeamAI).goalkeeper()


func keeper_off_line(attacking_side: String) -> float:
	var gk: Footballer = opponent_keeper(attacking_side)
	if gk == null:
		return 20.0
	return absf(gk.pos.x - Consts.HALF_LENGTH * attack_dir(attacking_side))


## Quantos jogadores de `side` (exceto goleiro) estão entre `pos` e o próprio gol.
func defenders_between(side: String, pos: Vector3) -> int:
	var t: TeamAI = teams[side]
	var pf: Vector2 = t.to_frame(pos)
	var n: int = 0
	for p: Footballer in t.active_players():
		if p.is_goalkeeper:
			continue
		var f: Vector2 = t.to_frame(p.pos)
		if f.x < pf.x - 0.5 and absf(f.y - pf.y) < 14.0:
			n += 1
	return n


func most_advanced(side: String) -> Footballer:
	var t: TeamAI = teams[side]
	var best: Footballer = null
	var bx: float = -INF
	for p: Footballer in t.active_players():
		if p.is_goalkeeper:
			continue
		var x: float = t.to_frame(p.pos).x
		if x > bx:
			bx = x
			best = p
	return best


## x do penúltimo defensor do time que defende o gol do lado `gsign` (para o assistente).
func second_last_defender_x(gsign: int) -> float:
	var att: TeamAI = teams[side_attacking_goal(gsign)]
	return att.offside_line_frame() * float(att.attack_dir)


func is_user_coached(side: String) -> bool:
	return control_mode == "team" and side == user_side


func user_bench_player_id(side: String) -> String:
	if not user_on_bench or side != user_side or user_player_id == "":
		return ""
	return user_player_id


func user_bench_role() -> String:
	var d: Dictionary = (teams[user_side] as TeamAI).bench_data(user_player_id)
	return str(d.get("position", "MC"))


## true para o jogador do usuário na carreira (single_player): o técnico IA não o tira por cansaço comum.
func is_protected_user(p: Footballer) -> bool:
	return control_mode == "single_player" and user_player_id != "" and p.pid == user_player_id and p.side == user_side


## Motivo para o técnico IA substituir o jogador do usuário, ou "" (protegido). Lesão; desempenho muito ruim
## (nota parcial < 4,6 depois dos 60'); cansaço extremo (fôlego < 12 % depois dos 70').
func user_sub_reason(p: Footballer, minute: float) -> String:
	if p.injured:
		return "lesão"
	if minute > 60.0:
		var gf: int = home_goals if p.side == "home" else away_goals
		var ga: int = away_goals if p.side == "home" else home_goals
		if stats.rating(p.pid, gf, ga, minute) < 4.6:
			return "desempenho"
	if minute > 70.0 and p.stamina < 0.12:
		return "cansaço extremo"
	return ""


var user_sub_pending_reason: String = ""
## Depois de sair: "" (ainda em campo/não escolheu), "watch" (assiste do banco) ou "simulate" (simula até o fim).
var user_after_sub: String = ""
var user_subbed_off: bool = false


func warn_user_sub(reason: String) -> void:
	user_sub_pending_reason = reason
	notify("O técnico vai te substituir (%s) na próxima parada" % reason)
	user_sub_warning.emit(reason)


## Escolha do usuário depois de substituído: "watch" (continua assistindo do banco, câmera de espectador,
## 1x/2x/4x) ou "simulate" (pula para o fim).
func choose_after_sub(choice: String) -> void:
	user_after_sub = choice
	if choice == "simulate":
		skip_to_end()
	elif camera_rig:
		camera_rig.set_mode("espectador")


func user_requested_ball(side: String) -> bool:
	return side == user_side and sim_time - _user_call_t < 1.2


func request_ball_for_user() -> void:
	_user_call_t = sim_time


func user_footballer() -> Footballer:
	return human.active if human else null


func is_human(fb: Footballer) -> bool:
	return fb != null and human != null and human.active == fb and human.enabled


# ============================================================================================ reinícios

func choose_taker(kind: String, side: String, spot: Vector3) -> Footballer:
	var t: TeamAI = teams[side]
	var act: Array[Footballer] = t.active_players()
	if act.is_empty():
		return null
	if kind == "GOAL_KICK":
		var gk: Footballer = t.goalkeeper()
		if gk != null:
			return gk
	var key: String = {"PENALTY": "penalty_taker", "FREE_KICK": "free_kick_taker", "CORNER": "corner_taker"}.get(kind, "")
	# o jogador do usuário (carreira) bate se for o cobrador designado / o melhor
	if key != "" and t.takers.has(key):
		for p: Footballer in act:
			if p.pid == str(t.takers[key]):
				return p
	var best: Footballer = null
	var bs: float = -INF
	for p: Footballer in act:
		if p.is_goalkeeper and kind != "GOAL_KICK":
			continue
		var s: float = 0.0
		match kind:
			"PENALTY":
				s = p.a_pen * 2.0 + p.a_composure
			"FREE_KICK":
				var dgoal: float = spot.distance_to(Consts.goal_center(attack_dir(side)))
				s = (p.a_fk * 2.0 + p.a_curve) if dgoal < 32.0 else -p.pos.distance_to(spot) * 0.1 + p.a_long
			"CORNER":
				s = p.a_cross * 2.0 + p.a_curve
			"KICKOFF":
				s = -absf(t.to_frame(p.pos).x) + (5.0 if Ratings.position_group(p.role) == "ATT" else 0.0)
			_:
				s = -p.pos.distance_to(spot)
				if kind == "THROW_IN" and Ratings.position_group(p.role) == "DEF":
					s += 3.0
		if s > bs:
			bs = s
			best = p
	return best


func setup_restart(kind: String, side: String, spot: Vector3, taker: Footballer, teleport: bool) -> void:
	for s: String in ["home", "away"]:
		var t: TeamAI = teams[s]
		t.attack_dir = attack_dir(s)
		t.in_possession = s == side
		t._team_think()
	var wall_left: int = 0
	var direct_dist: float = spot.distance_to(Consts.goal_center(attack_dir(side)))
	if kind == "FREE_KICK" and direct_dist < 32.0:
		wall_left = clampi(int(round(8.0 - direct_dist / 5.0)), 2, 5)
	var wall_dir: Vector3 = (Consts.goal_center(attack_dir(side)) - spot)
	wall_dir.y = 0.0
	wall_dir = wall_dir.normalized()
	var corner_spots: Array[Vector2] = [Vector2(46.5, 0.0), Vector2(47.5, -3.5), Vector2(47.5, 3.5), Vector2(42.0, 2.0),
		Vector2(40.0, -6.0), Vector2(35.0, 0.0)]
	var att_i: int = 0
	var wall_i: int = 0
	rules.restart_wall.clear()
	for s2: String in ["home", "away"]:
		var t2: TeamAI = teams[s2]
		var attacking: bool = s2 == side
		for p: Footballer in t2.active_players():
			p.reset_state()
			p.brain.restart_hold = true
			p.brain.mode = PlayerBrain.Mode.SETPIECE
			var si: int = t2.slot_of(p)
			var tgt: Vector3 = t2.slot_target[si] if si >= 0 else p.pos
			var tf: Vector2 = t2.to_frame(tgt)
			match kind:
				"KICKOFF":
					var base: Vector2 = t2.slots[si] if si >= 0 else Vector2(-20, 0)
					tf = Vector2(minf(base.x * 0.85, -1.2), base.y * 0.9) if not p.is_goalkeeper else Vector2(-50.0, 0.0)
					if not attacking and tf.length() < Consts.CENTER_CIRCLE_RADIUS + 0.5:
						tf = tf.normalized() * (Consts.CENTER_CIRCLE_RADIUS + 0.5) if tf.length() > 0.1 else Vector2(-10, 0)
						tf.x = minf(tf.x, -1.0)
				"CORNER", "FREE_KICK":
					var sf: Vector2 = t2.to_frame(spot)
					if attacking and kind == "CORNER" and not p.is_goalkeeper and Ratings.position_group(p.role) != "DEF" or \
							(attacking and kind == "FREE_KICK" and wall_left > 0 and not p.is_goalkeeper and Ratings.position_group(p.role) != "DEF"):
						if att_i < corner_spots.size():
							tf = corner_spots[att_i] + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1.5, 1.5))
							att_i += 1
					elif not attacking and kind == "CORNER" and not p.is_goalkeeper:
						tf.x = minf(tf.x, -36.0 + rng.randf_range(-6, 3))
						tf.y = clampf(tf.y, -14.0, 14.0)
					elif not attacking and wall_left > 0 and not p.is_goalkeeper and wall_i < wall_left and Ratings.position_group(p.role) != "DEF":
						var lateral: Vector3 = wall_dir.cross(Vector3.UP)
						var wp: Vector3 = spot + wall_dir * Consts.WALL_DISTANCE + lateral * ((wall_i - (wall_left - 1) * 0.5) * 0.65 + 0.4)
						tf = t2.to_frame(wp)
						wall_i += 1
						rules.restart_wall.append(p)
					if p.is_goalkeeper and not attacking:
						tf = Vector2(-51.3, clampf(t2.to_frame(spot).y * 0.12, -1.5, 1.5))
					var _unused: Vector2 = sf
				"PENALTY":
					if p.is_goalkeeper and not attacking:
						tf = Vector2(-52.2, 0.0)
					else:
						# em volta da meia-lua e da linha da grande área, misturados
						var k2: int = si * 2 + (0 if attacking else 1)
						var ang: float = (float(k2) / 21.0 - 0.5) * 2.3
						var rr: float = Consts.PENALTY_ARC_RADIUS + 1.0 + float(k2 % 3) * 1.2
						var ps2 := Vector2(41.5 - cos(ang) * rr, sin(ang) * rr * 1.3)
						ps2.x = minf(ps2.x, 34.5 - float(k2 % 2))
						tf = ps2 if attacking else Vector2(-ps2.x, -ps2.y)
				"GOAL_KICK":
					if not attacking:
						tf.x = minf(tf.x, 33.0)
				"THROW_IN", "OFFSIDE":
					pass
			tgt = t2.to_world(tf)
			# adversários a 9,15 m (bola parada)
			if not attacking and kind in ["FREE_KICK", "CORNER", "OFFSIDE", "KICKOFF"] and not p in rules.restart_wall:
				var rel: Vector3 = Vector3(tgt.x - spot.x, 0, tgt.z - spot.z)
				if rel.length() < Consts.WALL_DISTANCE + 0.3:
					tgt = spot + (rel.normalized() if rel.length() > 0.1 else -wall_dir) * (Consts.WALL_DISTANCE + 0.5)
			if p == taker:
				var back: Vector3 = wall_dir if kind != "THROW_IN" else Vector3(0, 0, -signf(spot.z))
				if kind == "CORNER" or kind == "THROW_IN" or kind == "GOAL_KICK":
					back = (Vector3(0, 0, 0) - spot)
					back.y = 0.0
					back = back.normalized()
				tgt = spot - back * (0.9 if kind != "THROW_IN" else 0.2)
				if kind == "THROW_IN":
					tgt = Vector3(spot.x, 0, signf(spot.z) * (Consts.HALF_WIDTH + 0.3))
			tgt.x = clampf(tgt.x, -Consts.HALF_LENGTH - 0.5, Consts.HALF_LENGTH + 0.5)
			tgt.z = clampf(tgt.z, -Consts.HALF_WIDTH - 0.6, Consts.HALF_WIDTH + 0.6)
			p.brain.target = Vector3(tgt.x, 0, tgt.z)
			if teleport:
				var face: Vector3 = (Vector3(spot.x, 0, spot.z) - tgt)
				p.place(tgt, face if face.length() > 0.1 else Vector3(attack_dir(s2), 0, 0))
	if ball.carrier != null or ball.holder != null:
		ball.carrier = null
		ball.holder = null
	ball.reset_to(spot)
	possession_side = side
	possession_changed.emit(side)
	if officials:
		officials.reset_positions(kind == "KICKOFF")
	if kind == "CORNER" and officials:
		officials.gesture("ref_corner")
	elif kind == "FREE_KICK" and officials:
		officials.gesture("ref_free_kick")
	elif kind == "PENALTY" and officials:
		officials.gesture("ref_penalty")
	if kind == "THROW_IN":
		stats.add_team(side, "throw_ins", 1)
	if human:
		human.on_restart(kind, side, taker)
	restart_prepared.emit(kind, side, taker)


func restart_min_wait(kind: String) -> float:
	if fast_steps > 1 or not visuals:
		return 0.6
	return {"KICKOFF": 1.0, "THROW_IN": 1.2, "CORNER": 2.2, "GOAL_KICK": 1.8, "FREE_KICK": 2.5, "PENALTY": 2.5, "OFFSIDE": 1.5}.get(kind, 1.5)


func restart_ai_delay(kind: String) -> float:
	if fast_steps > 1 or not visuals:
		return 0.3
	return {"KICKOFF": 0.6, "THROW_IN": 0.9, "CORNER": 1.2, "GOAL_KICK": 1.0, "FREE_KICK": 1.6, "PENALTY": 1.4, "OFFSIDE": 0.8}.get(kind, 1.0)


func on_restart_ready(kind: String, taker: Footballer) -> void:
	if taker == null:
		return
	taker.place(taker.brain.target, Vector3(ball.pos.x - taker.pos.x, 0, ball.pos.z - taker.pos.z))
	if kind == "THROW_IN":
		ball.holder = taker
		taker.hold_t = 0.0
		taker.play_anim("gk_hold_ball", {})
	if kind in ["KICKOFF", "FREE_KICK", "PENALTY", "OFFSIDE", "CORNER", "GOAL_KICK"]:
		if visuals and kind != "KICKOFF":
			AudioManager.play_sfx("whistle_short")
	if kind == "KICKOFF":
		whistle_signal("kickoff")


func ai_execute_restart(kind: String, t: Footballer) -> void:
	if t == null:
		return
	var team: TeamAI = teams[t.side]
	var goal: Vector3 = team.opp_goal()
	match kind:
		"KICKOFF":
			var mate: Footballer = _nearest_mate(t, 18.0, true)
			var tgt: Vector3 = mate.pos if mate != null else t.pos + team.to_world(Vector2(-8, 3))
			t.request_action("pass", {"target": tgt, "receiver": mate, "arrive": 4.0, "kind": "kickoff"})
		"THROW_IN":
			var m2: Footballer = _best_open_mate(t, 22.0)
			if m2 == null:
				m2 = _nearest_mate(t, 60.0, true)
			var tgt2: Vector3 = m2.pos + m2.vel_h * 0.4 if m2 != null else t.pos + team.to_world(Vector2(8, 0))
			# alvo sempre dentro do campo (perto da bandeirinha o alvo "8 m à frente" ficava fora: laterais em laço)
			tgt2.x = clampf(tgt2.x, -Consts.HALF_LENGTH + 3.0, Consts.HALF_LENGTH - 3.0)
			tgt2.z = clampf(tgt2.z, -Consts.HALF_WIDTH + 3.0, Consts.HALF_WIDTH - 3.0)
			t.request_action("throw_in", {"target": tgt2, "receiver": m2, "power": 0.5, "loft": 0.2})
		"CORNER":
			if rng.randf() < 0.15:
				var m3: Footballer = _nearest_mate(t, 20.0, false)
				if m3 != null:
					t.request_action("pass", {"target": m3.pos, "receiver": m3, "arrive": 4.5})
					return
			t.request_action("cross", {"target": t.brain._cross_target(), "power": 0.75, "loft": 0.5, "kind": "corner",
				"curve": rng.randf_range(-0.6, 0.6)})
		"GOAL_KICK":
			if team.style < 0.0 and rng.randf() < 0.5:
				var m4: Footballer = _best_open_mate(t, 30.0)
				if m4 != null:
					t.request_action("pass", {"target": m4.pos, "receiver": m4, "arrive": 4.5, "kind": "goal_kick"})
					return
			var fwd: Footballer = most_advanced(t.side)
			var tgt3: Vector3 = fwd.pos if fwd != null else team.to_world(Vector2(5, 0))
			t.request_action("lob", {"target": tgt3, "receiver": fwd, "power": 0.9, "loft": 0.6, "kind": "goal_kick"})
		"FREE_KICK", "OFFSIDE":
			var d: float = t.pos.distance_to(goal)
			var f: Vector2 = team.to_frame(ball.pos)
			if kind == "FREE_KICK" and d < 30.0 and absf(f.y) < 22.0:
				var gk: Footballer = opponent_keeper(t.side)
				var zside: float = -signf(gk.pos.z) if gk != null and absf(gk.pos.z) > 0.2 else (1.0 if rng.randf() < 0.5 else -1.0)
				var aim := Vector3(goal.x, rng.randf_range(1.3, 2.1), zside * rng.randf_range(2.2, 3.2))
				var curve: float = -zside * float(team.attack_dir) * rng.randf_range(0.4, 0.9)
				t.request_action("shoot", {"target": aim, "power": 0.72, "curve": curve, "kind": "free_kick"})
			elif f.x > 25.0:
				t.request_action("cross", {"target": t.brain._cross_target(), "power": 0.7, "loft": 0.5})
			else:
				var opt: Dictionary = t.brain._best_pass(team.to_frame(t.pos))
				if not opt.is_empty() and opt.get("to") != null:
					t.brain._execute_pass(opt)
				else:
					t.request_action("lob", {"target": team.to_world(Vector2(f.x + 25.0, 0)), "power": 0.7})
		"PENALTY":
			var z: float = (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(1.6, 3.2)
			var y: float = rng.randf_range(0.2, 1.8)
			if rng.randf() < 0.06:
				z = 0.0
				y = 1.2
			t.request_action("shoot", {"target": Vector3(goal.x, y, z), "power": rng.randf_range(0.6, 0.85), "kind": "penalty"})


func _nearest_mate(t: Footballer, max_d: float, behind_ok: bool) -> Footballer:
	var best: Footballer = null
	var bd: float = max_d
	for p: Footballer in (teams[t.side] as TeamAI).active_players():
		if p == t or p.is_goalkeeper:
			continue
		var d: float = p.pos.distance_to(t.pos)
		if d < bd and (behind_ok or true):
			bd = d
			best = p
	return best


func _best_open_mate(t: Footballer, max_d: float) -> Footballer:
	var best: Footballer = null
	var bs: float = -INF
	for p: Footballer in (teams[t.side] as TeamAI).active_players():
		if p == t:
			continue
		var d: float = p.pos.distance_to(t.pos)
		if d > max_d or d < 4.0:
			continue
		var s: float = nearest_opponent_dist(p) - d * 0.15
		if s > bs:
			bs = s
			best = p
	return best


func release_restart(_kind: String) -> void:
	for p: Footballer in all_players:
		p.brain.restart_hold = false
		p.brain.mode = PlayerBrain.Mode.POSITION
	if human:
		human.on_restart_released()


func _keeper_penalty_reaction(shooter: Footballer) -> void:
	var gk: Footballer = opponent_keeper(shooter.side)
	if gk == null or is_human(gk):
		return
	var c: Vector4 = ball.cross_plane_x(gk.pos.x)
	if c.w < 0.0:
		return
	var guess_right: float = 0.38 + 0.15 * gk.gk_reflex * gk.trait_mod("gk_penalty_save")
	var tgt := Vector3(c.x, c.y, c.z)
	if rng.randf() > guess_right:
		var r: float = rng.randf()
		tgt.z = -tgt.z if r < 0.75 else 0.0
		tgt.y = rng.randf_range(0.3, 1.5)
	gk.request_action("gk_dive", {"target": tgt, "time": maxf(c.w, 0.2)})


# ============================================================================================ eventos

func add_event(type: String, side: String, pid: String, extra: Dictionary) -> void:
	var e: Dictionary = {"minute": int(rules.game_minute()) + (1 if rules.period > 0 else 0), "type": type, "team": side,
		"player_id": pid, "extra": extra}
	e["minute"] = mini(int(e["minute"]), 120 + 15)
	stats.events.append(e)
	event_added.emit(e)


func note_out(restart: String, kind: String) -> void:
	var k: String = restart + ":" + kind
	out_causes[k] = int(out_causes.get(k, 0)) + 1


func notify(text: String) -> void:
	notification.emit(text)


func whistle_signal(kind: String) -> void:
	whistle.emit(kind)
	if not visuals:
		return
	match kind:
		"end", "full_time":
			AudioManager.play_sfx("whistle_end")
		"half_time":
			AudioManager.play_sfx("whistle_long")
		_:
			AudioManager.play_sfx("whistle_short")
	if officials and kind in ["foul", "short", "kickoff"]:
		officials.gesture("ref_whistle")


func referee_gesture(action: String) -> void:
	if officials:
		officials.gesture(action)


func card_signal(fb: Footballer, color: String) -> void:
	card_shown.emit(fb.pid, color)
	notify("Cartão %s: %s" % [color, fb.display_name])
	if officials:
		officials.show_card(fb, color)
	if benches:
		benches.react(fb.side, "card")


func on_foul_committed(info: Dictionary) -> void:
	var fouler: Footballer = info["fouler"]
	var victim: Footballer = info["victim"]
	add_event("foul", fouler.side, fouler.pid, {"victim": victim.pid})
	foul_committed.emit({"fouler_id": fouler.pid, "victim_id": victim.pid, "side": fouler.side,
		"severity": info.get("severity", 0.3), "pos": info.get("pos", Vector3.ZERO)})
	if benches:
		benches.react(victim.side, "foul")


func on_handball_committed(fb: Footballer, at: Vector3) -> void:
	stats.add_player(fb, "handballs", 1)
	stats.add_team(fb.side, "handballs", 1)
	add_event("handball", fb.side, fb.pid, {"pos": [snappedf(at.x, 0.1), snappedf(at.z, 0.1)]})
	notify("Mão na bola: %s" % fb.display_name)
	foul_committed.emit({"fouler_id": fb.pid, "victim_id": "", "side": fb.side, "severity": 0.5, "pos": at, "handball": true})
	if benches:
		benches.react(other(fb.side), "foul")


func on_offside(fb: Footballer, spot: Vector3) -> void:
	stats.add_player(fb, "offsides", 1)
	add_event("offside", fb.side, fb.pid, {})
	notify("Impedimento: %s" % fb.display_name)
	whistle_signal("offside")
	if officials:
		officials.flag_offside(spot)


func on_goal(scoring: String, scorer: Footballer, own: bool) -> void:
	if scoring == "home":
		home_goals += 1
	else:
		away_goals += 1
	stats.add_team(scoring, "goals", 1)
	var scorer_id: String = scorer.pid if scorer != null else ""
	if own and scorer != null:
		stats.add_player(scorer, "own_goals", 1)
		add_event("own_goal", scoring, scorer_id, {})
	else:
		if scorer != null:
			stats.add_player(scorer, "goals", 1)
		# o assistente também vai no extra do gol (CompetitionRunner._apply_stats lê extra.assist) — Etapa 9C
		var gx: Dictionary = {}
		if _prev_pass_from != null and _prev_pass_from.side == scoring and _prev_pass_from != scorer:
			gx["assist"] = _prev_pass_from.pid
		add_event("goal", scoring, scorer_id, gx)
		if _prev_pass_from != null and _prev_pass_from.side == scoring and _prev_pass_from != scorer:
			stats.add_player(_prev_pass_from, "assists", 1)
			add_event("assist", scoring, _prev_pass_from.pid, {"goal_by": scorer_id})
	# goleiro sofreu
	for p: Footballer in (teams[other(scoring)] as TeamAI).active_players():
		stats.add_player(p, "goals_conceded", 1)
	if last_shot.get("player") == scorer and rules.state == "PLAYING":
		pass
	goal_scored.emit(scoring, scorer_id)
	notify("GOL! %s" % (scorer.display_name if scorer != null else team_name(scoring)))
	last_shot.clear()
	_prev_pass_from = null
	if visuals:
		AudioManager.set_crowd_intensity(1.0)
		if crowd:
			crowd.call("set_excitement", 1.0)
		var goal_node: Node3D = _goal_node(int(signf(ball.pos.x)))
		if goal_node:
			GoalBuilder.shake_net(goal_node, goal_node.to_local(ball.pos), 1.2)
		if stadium:
			StadiumBuilder.set_scoreboard_text(stadium, "%s %d x %d %s" % [team_short("home"), home_goals, away_goals, team_short("away")])
	if benches:
		benches.react(scoring, "goal_for")
		benches.react(other(scoring), "goal_against")
	_start_celebration(scoring, scorer if not own else null)


func _goal_node(gsign: int) -> Node3D:
	if stadium == null:
		return null
	var pitch: Node = stadium.get_node_or_null("Pitch")
	if pitch == null:
		return null
	return pitch.get_node_or_null("GoalAway" if gsign > 0 else "GoalHome") as Node3D


func _on_net_hit(gsign: int, world_pos: Vector3, spd: float) -> void:
	var g: Node3D = _goal_node(gsign)
	if g:
		GoalBuilder.shake_net(g, g.to_local(world_pos), clampf(spd / 15.0, 0.3, 1.4))


func _on_frame_hit(_p: Vector3, spd: float) -> void:
	if visuals:
		AudioManager.play_sfx("kick", ball.pos, -6.0, 1.6)
	if crowd and spd > 8.0:
		crowd.call("set_excitement", 0.6)


func on_added_time(minutes: int) -> void:
	notify("Acréscimos: +%d" % minutes)


func on_period_start(p: int) -> void:
	halves_swapped = p % 2 == 0
	for s: String in ["home", "away"]:
		(teams[s] as TeamAI).attack_dir = attack_dir(s)


func on_period_end(p: int) -> void:
	if p == 1 and benches:
		benches.react("home", "half_time")
		benches.react("away", "half_time")
	if p >= 2:
		pass


func is_tied_for_decision() -> bool:
	var h: int = home_goals + int(config.get("agg_home_before", 0))
	var a: int = away_goals + int(config.get("agg_away_before", 0))
	return h == a


func break_duration() -> float:
	return 0.3 if (fast_steps > 1 or not visuals) else 3.5


# ============================================================================================ entrada / comemoração

func _place_for_entrance() -> void:
	var anim_entrance: bool = visuals and fast_steps == 1 and not bool(config.get("skip_entrance", false)) \
		and not (DevTools and DevTools.args.has("skip-entrance"))   # capturas de cenário (Agente 5B)
	_entrance_t = 0.0
	_entrance_skip = not anim_entrance
	for side: String in ["home", "away"]:
		var t: TeamAI = teams[side]
		var k: int = 0
		for p: Footballer in t.active_players():
			var line_x: float = -1.2 if side == "home" else 1.2
			if anim_entrance:
				p.place(Vector3(line_x, 0, -Consts.HALF_WIDTH - 3.0 - k * 1.2), Vector3(0, 0, 1))
			else:
				p.place(Vector3(line_x * 10.0, 0, -10.0 + k * 2.0), Vector3(0, 0, 1))
			p.brain.restart_hold = true
			p.brain.target = Vector3(line_x * (1.0 + k * 0.1), 0, -6.0 + k * 1.2 * (0.0 if false else 1.0))
			k += 1


func entrance_done() -> bool:
	if _entrance_skip:
		return true
	return _entrance_t > maxf(7.0, entrance_min_time)


func skip_entrance() -> void:
	_entrance_skip = true


func _entrance_or_celebration(dt: float) -> void:
	if rules.state == "PRE_MATCH":
		_entrance_t += dt
		# fila: entram em campo e se alinham no meio para a foto
		for side: String in ["home", "away"]:
			var t: TeamAI = teams[side]
			var k: int = 0
			for p: Footballer in t.active_players():
				var x: float = (-2.0 - k * 1.4) if side == "home" else (2.0 + k * 1.4)
				p.brain.target = Vector3(x, 0, -4.0) if _entrance_t < 5.0 else p.brain.target
				p.brain.act(dt)
				if p.pos.distance_to(p.brain.target) < 0.6:
					p.face_target = Vector3(p.pos.x, 0, 20.0)
				k += 1
		if crowd and int(_entrance_t * 10.0) == 5:
			crowd.call("set_excitement", 0.8)
	elif rules.state == "GOAL_CELEBRATION" and not _celebration.is_empty():
		_step_celebration(dt)
	elif rules.state in MatchRules.RESTARTS or rules.state in ["HALF_TIME", "FULL_TIME", "EXTRA_TIME_BREAK", "PENALTY_SHOOTOUT"]:
		for p: Footballer in all_players:
			if p.brain.restart_hold and not is_human(p):
				p.brain.act(dt)


func _start_celebration(side: String, scorer: Footballer) -> void:
	var corner := Vector3(Consts.HALF_LENGTH * signf(ball.pos.x) * 0.92, 0, Consts.HALF_WIDTH * (1.0 if rng.randf() < 0.5 else -1.0) * 0.85)
	_celebration = {"side": side, "scorer": scorer, "t": 0.0, "spot": corner, "celebrated": false,
		"replay_started": false, "choice": ""}
	ball.dead = true
	for p: Footballer in all_players:
		p.reset_state()
		p.brain.restart_hold = true
		if p.side == side and scorer != null:
			p.brain.target = corner + (p.pos - corner).normalized() * 2.0
		else:
			var t: TeamAI = teams[p.side]
			var si: int = t.slot_of(p)
			p.brain.target = t.to_world(Vector2(minf(t.slots[si].x * 0.8, -2.0), t.slots[si].y)) if si >= 0 else p.pos
	if scorer != null:
		scorer.brain.target = corner


## Escolha da comemoração pelo usuário (HumanController) ou automática.
## Jogador em foco na comemoração (para a câmera); null fora dela.
func celebration_focus() -> Footballer:
	if rules.state != "GOAL_CELEBRATION" or _celebration.is_empty():
		return null
	var s: Variant = _celebration.get("scorer")
	if s is Footballer and is_instance_valid(s):
		return s
	return null


func choose_celebration(n: String) -> void:
	if _celebration.is_empty() or bool(_celebration["celebrated"]):
		return
	_celebration["choice"] = n


func _step_celebration(dt: float) -> void:
	var c: Dictionary = _celebration
	c["t"] = float(c["t"]) + dt
	var scorer: Footballer = c["scorer"]
	var t: float = c["t"]
	if scorer != null:
		var arrived: bool = scorer.pos.distance_to(c["spot"]) < 2.5 or t > 3.0
		var human_scorer: bool = is_human(scorer) and str(c["choice"]) == ""
		if arrived and not bool(c["celebrated"]) and (not human_scorer or t > 3.8 or str(c["choice"]) != ""):
			c["celebrated"] = true
			var choice: String = str(c["choice"])
			if choice == "":
				var favs: Array = scorer.data.get("celebrations", [])
				choice = str(favs[rng.randi() % favs.size()]) if favs.size() > 0 else Footballer.CELEBRATIONS[rng.randi() % Footballer.CELEBRATIONS.size()]
			scorer.request_action("celebrate:" + choice)
		for p: Footballer in all_players:
			if p.side == scorer.side and p != scorer and t > 1.0:
				p.brain.target = scorer.pos + (p.pos - scorer.pos).normalized() * 1.3
	for p: Footballer in all_players:
		if p.celebrating and p.act == Footballer.Act.CELEBRATE:
			p.set_move_intent(Vector3.ZERO, false)
			continue
		p.brain.act(dt)
		if p.side != c["side"] and p.pos.distance_to(p.brain.target) < 1.0:
			p.face_target = Vector3(0, 0, 0)


func celebration_done(state_t: float) -> bool:
	if not visuals or fast_steps > 1:
		return state_t > 0.5
	var base: float = 6.5
	if replays_enabled and replay != null:
		if state_t > base and not bool(_celebration.get("replay_started", false)):
			_celebration["replay_started"] = true
			replay.play_last(6.0)
			replay_started.emit()
		if bool(_celebration.get("replay_started", false)):
			return not replay.playing
		return false
	return state_t > base


func end_celebration() -> void:
	_celebration.clear()
	if replay and replay.playing:
		replay.stop()
	if crowd:
		crowd.call("set_excitement", 0.3)
	if visuals:
		AudioManager.set_crowd_intensity(0.5)


func on_replay_finished() -> void:
	replay_finished.emit()


# ============================================================================================ substituições / expulsão

## Pede uma substituição (UI/Treinador). Aplicada na próxima parada. Devolve false se inválida.
func request_substitution(side: String, out_id: String, in_id: String) -> bool:
	var t: TeamAI = teams[side]
	if t.subs_used + t.pending_subs.size() >= t.max_subs:
		return false
	# janelas de substituição (regra real: até 5 trocas em 3 paradas; o intervalo não conta) — Etapa 9C
	if not sub_window_open(side):
		return false
	if t.bench_data(in_id).is_empty() or t._already_pending_in(in_id) or t._already_pending(out_id):
		return false
	var found: bool = false
	for p: Footballer in t.active_players():
		if p.pid == out_id:
			found = true
	if not found:
		return false
	t.pending_subs.append({"out": out_id, "in": in_id})
	if rules.state in MatchRules.RESTARTS and not rules.restart_executed:
		apply_pending_subs()
	return true


## Ainda dá para pedir troca? Sem limite de janelas (max_windows = 0) sempre; senão, há janela livre, ou já existe
## troca pendente (entra na mesma parada), ou é intervalo (não conta como janela).
func sub_window_open(side: String) -> bool:
	var t: TeamAI = teams[side]
	if t.max_windows <= 0 or t.windows_used < t.max_windows or not t.pending_subs.is_empty():
		return true
	return rules.state in ["HALF_TIME", "EXTRA_TIME_BREAK"]


## Situação das substituições de um lado (painel do técnico, HUD): {used, pending, max, windows_used, max_windows, can}.
func sub_status(side: String) -> Dictionary:
	var t: TeamAI = teams[side]
	return {"used": t.subs_used, "pending": t.pending_subs.size(), "max": t.max_subs, "windows_used": t.windows_used,
		"max_windows": t.max_windows, "can": t.subs_used + t.pending_subs.size() < t.max_subs and sub_window_open(side)}


func apply_pending_subs() -> void:
	for side: String in ["home", "away"]:
		var t: TeamAI = teams[side]
		# lesionado do time do usuário: substituição automática se o usuário não fizer
		for p: Footballer in t.active_players():
			if p.injured and not t._already_pending(p.pid) and t.subs_used + t.pending_subs.size() < t.max_subs:
				var inc: Dictionary = t.best_bench_for(p.role, p.is_goalkeeper)
				if not inc.is_empty():
					t.pending_subs.append({"out": p.pid, "in": str(inc["id"])})
					if is_protected_user(p):
						warn_user_sub("lesão")
		var list: Array[Dictionary] = t.pending_subs.duplicate()
		t.pending_subs.clear()
		if not list.is_empty() and not rules.state in ["HALF_TIME", "EXTRA_TIME_BREAK", "PRE_MATCH"]:
			t.windows_used += 1
		for s: Dictionary in list:
			if t.subs_used >= t.max_subs:
				break
			_do_sub(t, str(s["out"]), str(s["in"]))


func _do_sub(t: TeamAI, out_id: String, in_id: String) -> void:
	var out_fb: Footballer = null
	for p: Footballer in t.active_players():
		if p.pid == out_id:
			out_fb = p
	var d: Dictionary = t.bench_data(in_id)
	if out_fb == null or d.is_empty():
		return
	var slot: int = t.slot_of(out_fb)
	var role: String = out_fb.role
	var m: float = rules.game_minute()
	out_fb.on_pitch = false
	out_fb.visible = false
	out_fb.minutes_off = m
	if _prev_pass_from == out_fb:
		_prev_pass_from = null
	if ball.last_touch == out_fb:
		ball.last_touch = null
	if ball.intended == out_fb:
		ball.intended = null
	if t.runner == out_fb:
		t.runner = null
	_icache.erase(out_fb)
	_encounter.erase(out_fb)
	if last_shot.get("player") == out_fb:
		last_shot.clear()
	stats.set_off(out_fb.pid, m)
	if ball.carrier == out_fb or ball.holder == out_fb:
		ball.carrier = null
		ball.holder = null
	var parent: Node = out_fb.get_parent()
	var fb: Footballer = _spawn_footballer(t.side, d, slot, role, parent)
	fb.minutes_on = m
	var entry := Vector3(0.0, 0, -Consts.HALF_WIDTH - 0.5)
	fb.place(entry, Vector3(0, 0, 1))
	fb.brain.restart_hold = true
	fb.brain.target = t.slot_target[slot] if slot >= 0 else Vector3.ZERO
	t.players[slot] = fb
	t.bench.erase(d)
	t.subs_used += 1
	stats.add_team(t.side, "subs", 1)
	_refresh_all_players()
	add_event("sub", t.side, in_id, {"out": out_id, "in": in_id})
	substitution_made.emit(t.side, out_id, in_id)
	notify("Substituição (%s): sai %s, entra %s" % [team_short(t.side), out_fb.display_name, fb.display_name])
	if benches:
		benches.on_substitution(t.side, in_id)
	# papéis recalculados já (nenhuma referência ao jogador que saiu)
	for s2: String in ["home", "away"]:
		(teams[s2] as TeamAI)._team_think()
	out_fb.queue_free()
	if human:
		human.on_substitution(t.side, out_fb, fb)
	if is_protected_user(out_fb):
		user_subbed_off = true
		var why: String = user_sub_pending_reason if user_sub_pending_reason != "" else "decisão do técnico"
		notify("Você foi substituído (%s). Assistir do banco ou simular até o fim?" % why)
		user_substituted.emit(why)
	if in_id == user_player_id and user_on_bench:
		user_on_bench = false
		if human:
			human.take_user_player(fb)
		if skipping:
			skipping = false
		set_sim_speed(1.0)


func send_off(fb: Footballer) -> void:
	var t: TeamAI = teams[fb.side]
	var slot: int = t.slot_of(fb)
	fb.on_pitch = false
	fb.sent_off = true
	fb.visible = false
	fb.minutes_off = rules.game_minute()
	stats.set_off(fb.pid, fb.minutes_off)
	if ball.carrier == fb or ball.holder == fb:
		ball.carrier = null
		ball.holder = null
	if slot >= 0:
		t.players[slot] = null
	_refresh_all_players()
	notify("Expulso: %s" % fb.display_name)
	if human:
		human.on_player_removed(fb)


# ============================================================================================ pênaltis (disputa)

func shootout_order(side: String) -> Array:
	var t: TeamAI = teams[side]
	var list: Array = t.active_players().filter(func(p: Footballer) -> bool: return not p.is_goalkeeper)
	list.sort_custom(func(a: Footballer, b: Footballer) -> bool: return a.a_pen + a.a_composure * 0.3 > b.a_pen + b.a_composure * 0.3)
	# usuário (carreira) entre os 5 primeiros
	var up: Footballer = human.active if human else null
	if up != null and up.side == side and list.has(up) and list.find(up) > 4:
		list.erase(up)
		list.insert(2, up)
	var gk: Footballer = t.goalkeeper()
	if gk != null:
		list.append(gk)
	return list


func on_shootout_start() -> void:
	notify("Disputa de pênaltis!")
	add_event("full_time", "", "", {"shootout": true})


func setup_shootout_kick(side: String, taker: Footballer) -> void:
	var spot: Vector3 = Consts.penalty_spot(1)
	for p: Footballer in all_players:
		p.reset_state()
		p.brain.restart_hold = true
		var k: int = all_players.find(p)
		var circle: Vector3 = Vector3(cos(k * 0.55) * 3.0, 0, sin(k * 0.55) * 3.0)
		p.place(circle, Vector3(1, 0, 0))
		p.brain.target = circle
	var def_gk: Footballer = (teams[other(side)] as TeamAI).goalkeeper()
	if def_gk != null:
		def_gk.place(Vector3(Consts.HALF_LENGTH - 0.3, 0, 0), Vector3(-1, 0, 0))
		def_gk.brain.target = def_gk.pos
	if taker != null:
		var tp: Vector3 = spot + Vector3(-1.4, 0, 0)
		taker.place(tp, Vector3(1, 0, 0))
		taker.brain.target = tp
	ball.reset_to(spot + Vector3(0, Ball.R, 0))
	if human:
		human.on_restart("PENALTY", side, taker)


func on_shootout_kick(side: String, taker: Footballer, scored: bool) -> void:
	add_event("penalty_scored" if scored else "penalty_missed", side, taker.pid if taker else "", {"shootout": true})
	notify(("Gol! " if scored else "Perdeu! ") + (taker.display_name if taker else ""))
	if crowd:
		crowd.call("set_excitement", 1.0 if scored else 0.6)


func on_shootout_end(h: int, a: int) -> void:
	home_pens = h
	away_pens = a


# ============================================================================================ fim

func on_finished() -> void:
	if finished:
		return
	finished = true
	Engine.time_scale = 1.0
	skipping = false
	add_event("full_time", "", "", {})
	result = build_result(false)
	GameState.finish_match(result)
	match_ended.emit(GameState.last_match_result)
	if hud:
		hud.show_result(GameState.last_match_result)


func build_result(abandoned: bool) -> Dictionary:
	var r: Dictionary = GameState.empty_match_result()
	r["abandoned"] = abandoned
	r["home_goals"] = home_goals
	r["away_goals"] = away_goals
	r["home_pens"] = home_pens
	r["away_pens"] = away_pens
	var final_min: float = maxf(rules.game_minute(), 90.0 if rules.period >= 2 else rules.game_minute())
	var evs: Array = []
	for e: Dictionary in stats.events:
		evs.append(e)
	r["events"] = evs
	var st: Dictionary = r["stats"]
	st["possession_home"] = snappedf(stats.possession_pct("home"), 0.1)
	st["possession_away"] = snappedf(stats.possession_pct("away"), 0.1)
	for side: String in ["home", "away"]:
		var ts: Dictionary = stats.team[side]
		for k: String in ts:
			st["%s_%s" % [k, side]] = ts[k]
	var ratings: Dictionary = {}
	var player_stats: Dictionary = {}
	for pid: String in stats.players:
		var d: Dictionary = stats.players[pid]
		var gf: int = home_goals if str(d["side"]) == "home" else away_goals
		var ga: int = away_goals if str(d["side"]) == "home" else home_goals
		ratings[pid] = stats.rating(pid, gf, ga, final_min)
		var ps: Dictionary = d.duplicate()
		ps["minutes"] = int(round(stats.minutes_played(pid, final_min)))
		ps["rating"] = ratings[pid]
		player_stats[pid] = ps
	r["ratings"] = ratings
	r["player_stats"] = player_stats
	r["minutes"] = int(final_min)
	r["lineups"] = {"home": _lineup_ids("home"), "away": _lineup_ids("away")}
	r["decided_by"] = "penalties" if home_pens + away_pens > 0 else ("extra_time" if rules.period > 2 else "regular")
	# resumos para a carreira (Etapa 9C): substituições, cartões e lesões em listas próprias (os eventos continuam lá)
	var subs: Array = []
	var cards: Array = []
	var injuries: Array = []
	for e2: Dictionary in stats.events:
		var et: String = str(e2.get("type", ""))
		var ex: Dictionary = e2.get("extra", {}) if e2.get("extra", {}) is Dictionary else {}
		if et == "sub":
			subs.append({"side": e2["team"], "minute": e2["minute"], "out": str(ex.get("out", "")), "in": str(ex.get("in", ""))})
		elif et == "yellow" or et == "red":
			cards.append({"side": e2["team"], "minute": e2["minute"], "player_id": e2["player_id"], "color": et})
		elif et == "injury":
			injuries.append({"side": e2["team"], "minute": e2["minute"], "player_id": e2["player_id"], "weeks": int(ex.get("weeks", 1))})
	r["substitutions"] = subs
	r["cards"] = cards
	r["injuries"] = injuries
	var up: Dictionary = r["user_player"]
	if user_player_id != "" and player_stats.has(user_player_id):
		var u: Dictionary = player_stats[user_player_id]
		up["minutes"] = u["minutes"]
		up["goals"] = u["goals"]
		up["assists"] = u["assists"]
		up["shots"] = u["shots"]
		up["passes"] = u["passes"]
		up["passes_completed"] = u["passes_completed"]
		up["tackles"] = u["tackles"]
		up["saves"] = u["saves"]
		up["rating"] = u["rating"]
		up["cards"] = int(u["yellow"]) + int(u["red"])
	elif user_player_id != "":
		up["minutes"] = 0
	return r


func _lineup_ids(side: String) -> Array:
	var out: Array = []
	for pid: String in stats.players:
		if str(stats.players[pid]["side"]) == side:
			out.append(pid)
	return out


## Sai da partida: abandoned=true quando o usuário desiste (resultado não conta).
func exit_match(abandoned: bool) -> void:
	if abandoned and not finished:
		finished = true
		GameState.finish_match(build_result(true))
	Engine.time_scale = 1.0
	get_tree().paused = false
	InputHub.gameplay_enabled = true
	InputHub.set_mouse_look(false)
	var target: String = GameState.return_scene if SceneRouter.scene_exists(GameState.return_scene) else GameState.MAIN_MENU
	SceneRouter.goto(target)


# ============================================================================================ espectador

func set_sim_speed(s: float) -> void:
	sim_speed = clampf(s, 0.25, 4.0)
	Engine.time_scale = sim_speed


func skip_to_end() -> void:
	skipping = true
	Engine.time_scale = 1.0


func _maybe_slowmo(shooter: Footballer) -> void:
	if not visuals or fast_steps > 1 or skipping:
		return
	if human == null or human.active == null or not human.active.is_goalkeeper or shooter.side == human.active.side:
		return
	if not human.gk_slowmo_enabled():
		return
	Engine.time_scale = 0.35 * sim_speed
	_shot_slowmo_t = 0.22


func _on_state_changed(s: String) -> void:
	state_changed.emit(s)
	if s == "HALF_TIME":
		add_event("half_time", "", "", {})
		notify("Intervalo")
	elif s == "FULL_TIME":
		notify("Fim de jogo")
	elif s == "EXTRA_TIME_BREAK":
		notify("Prorrogação")
	if human:
		human.on_state(s)


## Cenários de captura/teste (config.debug_scenario ou --scenario=): corner, penalty, free_kick, throw_in,
## goal_kick, offside, goal, cross, shootout.
func _run_debug_scenario(sc: String) -> void:
	var att: String = "home"
	var d: int = attack_dir(att)
	match sc:
		"corner":
			rules.begin_restart("CORNER", att, Vector3(d * (Consts.HALF_LENGTH - 0.4), Ball.R, Consts.HALF_WIDTH - 0.4))
		"penalty":
			rules.begin_restart("PENALTY", att, Consts.penalty_spot(d) + Vector3(0, Ball.R, 0))
		"free_kick":
			rules.begin_restart("FREE_KICK", att, Vector3(d * (Consts.HALF_LENGTH - 24.0), Ball.R, 6.0))
		"throw_in":
			rules.begin_restart("THROW_IN", att, Vector3(d * 20.0, Ball.R, Consts.HALF_WIDTH))
		"goal_kick":
			rules.begin_restart("GOAL_KICK", att, Vector3(-d * (Consts.HALF_LENGTH - 5.5), Ball.R, 4.5))
		"offside":
			rules.begin_restart("OFFSIDE", att, Vector3(d * 25.0, Ball.R, -10.0))
		"goal":
			var sc2: Footballer = most_advanced(att)
			if sc2 != null:
				sc2.place(Vector3(d * (Consts.HALF_LENGTH - 9.0), 0, -4.0), Vector3(d, 0, 0))
				ball.reset_to(sc2.pos + Vector3(d * 0.5, 0, 0))
				ball.carrier = sc2
				_set_possession(att)
				var ogk: Footballer = opponent_keeper(att)
				if ogk != null:
					ogk.place(Vector3(d * (Consts.HALF_LENGTH - 4.0), 0, -3.5), Vector3(-d, 0, 0))
				sc2.request_action("shoot", {"target": Vector3(d * Consts.HALF_LENGTH, 1.2, 2.4), "power": 0.8})
		"cross":
			var w: Footballer = most_advanced(att)
			if w != null:
				w.place(Vector3(d * 40.0, 0, 26.0), Vector3(d, 0, 0))
				ball.reset_to(w.pos + Vector3(d * 0.5, 0, 0))
				ball.carrier = w
				w.request_action("cross", {"target": Vector3(d * 46.0, 0, 0), "power": 0.75, "loft": 0.5})
		"handball":
			# cruzamento da direita na direção de um zagueiro visitante que abre o braço na área
			var w2: Footballer = most_advanced(att)
			var hb: Footballer = (teams[other(att)] as TeamAI).active_players()[2]
			if w2 != null and hb != null:
				w2.place(Vector3(d * 37.0, 0, 22.0), Vector3(d, 0, -0.5).normalized())
				hb.place(Vector3(d * 46.0, 0, 3.0), Vector3(-d, 0, 0.6).normalized())
				_debug_hb_spot = hb.pos
				# abre o caminho do cruzamento (ninguém perto do cruzador nem na trajetória além do zagueiro)
				var path_mid: Vector3 = (w2.pos + hb.pos) * 0.5
				for q: Footballer in all_players:
					if q == w2 or q == hb or q.is_goalkeeper:
						continue
					if q.pos.distance_to(w2.pos) < 8.0 or q.pos.distance_to(path_mid) < 7.0 or q.pos.distance_to(hb.pos) < 2.5:
						q.place(Vector3(d * 30.0 + q.slot * 0.7 * d, 0, -6.0 - q.slot * 1.3), Vector3(d, 0, 0))
				_set_possession(att)
				var from := Vector3(w2.pos.x + d * 0.6, Ball.R, w2.pos.z - 0.3)
				ball.reset_to(from)
				w2.play_anim("cross", {"contact_time": 0.05})
				var aim: Vector3 = hb.pos + Vector3(0, 1.75, 0) + (Vector3(-d, 0, 0.6).normalized()).cross(Vector3.UP) * 0.55
				ball.kick(KickSolver.air_to_point(from, aim, 1.15), Vector3.ZERO, w2, "cross")
				w2.no_touch_t = 0.6
				_debug_hb = hb
		"shootout":
			rules._begin_shootout()
		"shot", "save":
			# atacante visitante chuta de fora da área no gol do mandante
			var sh: Footballer = most_advanced("away")
			var gx: float = -Consts.HALF_LENGTH * attack_dir("away") * -1.0
			gx = Consts.HALF_LENGTH * attack_dir("away")
			if sh != null:
				sh.place(Vector3(gx - signf(gx) * 19.0, 0, 6.0), Vector3(signf(gx), 0, 0))
				ball.reset_to(sh.pos + Vector3(signf(gx) * 0.5, 0, 0))
				ball.carrier = sh
				_set_possession("away")
				sh.request_action("shoot", {"target": Vector3(gx, 0.6 if sc == "shot" else 1.2, -2.6), "power": 0.75})


## Cena "handball": quando o cruzamento chega perto, o zagueiro abre os braços (pulo de cabeceio) e o lance
## é marcado como mão intencional (o mesmo caminho do jogo: _on_handball → MatchRules.on_handball).
func _debug_handball_step() -> void:
	var hb: Footballer = _debug_hb
	if not is_instance_valid(hb) or rules.state != "PLAYING":
		_debug_hb = null
		return
	if ball.carrier != null or ball.last_kick_kind != "cross":
		return
	hb.pos = _debug_hb_spot            # fica na marca esperando o cruzamento
	hb.face_target = ball.pos
	var dh: float = Vector2(ball.pos.x - hb.pos.x, ball.pos.z - hb.pos.z).length()
	if dh < 4.5 and not _debug_hb_jump:
		_debug_hb_jump = true
		hb.play_anim("header_jump", {"contact_time": 0.3})
	if dh < 1.0:
		hb.arm_spread_override = 1.0
		hb.update_arms()
		_debug_hb = null
		_hb_key[hb] = ball.last_kick_time
		_on_handball(hb, 1)
		hb.arm_spread_override = -1.0


## Medição de desempenho (--perf): ms/quadro, FPS, pior quadro, custo da simulação e do render.
func _perf_measure(delta: float) -> void:
	_perf_t += delta
	if _perf_t < 4.0:
		_perf_sim_us = 0
		return
	_perf_frames += 1
	_perf_acc += delta
	_perf_worst = maxf(_perf_worst, delta)
	_perf_sim_acc += _perf_sim_us
	_perf_sim_us = 0
	_perf_cpu += Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	if _perf_frames % 60 == 0:
		print("PERF: %d quadros, %.2f ms/quadro, %.1f FPS, pior %.1f ms, simulação %.2f ms/quadro, CPU scripts+física %.2f ms/quadro, %d objetos, %d draw calls, %d tri, estado %s" % [
			_perf_frames, _perf_acc / _perf_frames * 1000.0, _perf_frames / _perf_acc, _perf_worst * 1000.0,
			float(_perf_sim_acc) / _perf_frames / 1000.0, _perf_cpu / _perf_frames * 1000.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), rules.state])
