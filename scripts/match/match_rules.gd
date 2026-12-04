class_name MatchRules
extends Node
## Regras e máquina de estados da partida (Agente 5) — estados do contrato (seção 4):
## PRE_MATCH, KICKOFF, PLAYING, GOAL_CELEBRATION, THROW_IN, CORNER, GOAL_KICK, FREE_KICK, PENALTY, OFFSIDE,
## HALF_TIME, FULL_TIME, EXTRA_TIME_BREAK, PENALTY_SHOOTOUT, FINISHED.
## Relógio (half_minutes reais = 45 min de jogo; prorrogação extra_half_minutes = 15), acréscimos, troca de lado,
## saída, lateral, escanteio, tiro de meta, faltas com vantagem, cartões (2 amarelos = vermelho e expulsão),
## pênalti, barreira a 9,15 m, impedimento (bandeira do assistente), recuo ao goleiro (no MatchEngine),
## substituições em paradas (até 5), lesões leves, prorrogação e disputa de pênaltis.

signal state_changed(state: String)
signal restart_ready(kind: String, taker: Footballer)

const RESTARTS: Array[String] = ["KICKOFF", "THROW_IN", "CORNER", "GOAL_KICK", "FREE_KICK", "PENALTY", "OFFSIDE"]
const FOOT_PASS_KINDS: Array[String] = ["pass", "through", "lob", "cross", "long", "clear", "kickoff", "volley", "shoot", "power", "chip"]

var engine: Node = null
var ball: Ball = null
var state: String = "PRE_MATCH"
var state_t: float = 0.0
var period: int = 0                 # 1,2 = tempo normal; 3,4 = prorrogação
var period_t: float = 0.0           # segundos reais no período
var period_len: float = 300.0       # segundos reais do período
var period_game_len: float = 45.0   # minutos de jogo do período
var added: float = 0.0              # acréscimos (minutos de jogo) acumulados no período
var added_shown: int = 0
var kickoff_side_first: String = "home"
var restart_kind: String = ""
var restart_side: String = ""
var restart_spot: Vector3 = Vector3.ZERO
var restart_taker: Footballer = null
var restart_ready_t: float = -1.0
var restart_executed: bool = false
var restart_wall: Array[Footballer] = []
var restart_is_direct: bool = true
var human_restart: bool = false

# faltas / cartões
var pending_foul: Dictionary = {}
var advantage_t: float = -1.0
var pending_cards: Array[Dictionary] = []

# impedimento
var offside_set: Dictionary = {}    # Footballer -> posição do lance
var offside_team: String = ""

# pênaltis
var shootout: Dictionary = {}
var shootout_kick_t: float = -1.0
var penalty_kick_t: float = -1.0
var period_over_pending: bool = false
var finished: bool = false


func setup(p_engine: Node, p_ball: Ball) -> void:
	engine = p_engine
	ball = p_ball
	name = "MatchRules"


# ============================================================================================ relógio

func game_minute() -> float:
	var base: float = [0.0, 0.0, 45.0, 90.0, 105.0][clampi(period, 0, 4)]
	return base + minf(period_t / maxf(period_len, 1.0) * period_game_len, period_game_len + added + 0.99)


func minute_display() -> String:
	var base: float = [0.0, 0.0, 45.0, 90.0, 105.0][clampi(period, 0, 4)]
	var m: float = period_t / maxf(period_len, 1.0) * period_game_len
	if m >= period_game_len:
		var extra: int = int(m - period_game_len) + 1
		return "%d+%d'" % [int(base + period_game_len), extra]
	return "%d'" % int(base + m + 1.0) if period > 0 else "0'"


func half_index() -> int:
	return period


func add_stoppage(game_minutes: float) -> void:
	if state != "HALF_TIME" and period > 0:
		added += game_minutes


func _start_period(p: int) -> void:
	period = p
	period_t = 0.0
	added = 0.0
	added_shown = 0
	var cfg: Dictionary = engine.config
	if p <= 2:
		period_len = maxf(float(cfg.get("half_minutes", 5.0)), 0.05) * 60.0
		period_game_len = 45.0
	else:
		period_len = maxf(float(cfg.get("extra_half_minutes", float(cfg.get("half_minutes", 5.0)) * 0.5)), 0.05) * 60.0
		period_game_len = 15.0
	engine.on_period_start(p)
	var ks: String = kickoff_side_first if p % 2 == 1 else engine.other(kickoff_side_first)
	begin_restart("KICKOFF", ks, Vector3(0, Ball.R, 0), true)


# ============================================================================================ estados

func set_state(s: String) -> void:
	if s == state:
		return
	state = s
	state_t = 0.0
	state_changed.emit(s)


func start_match() -> void:
	set_state("PRE_MATCH")


## Chamado pelo MatchEngine a cada passo.
func step(dt: float) -> void:
	state_t += dt
	match state:
		"PRE_MATCH":
			if engine.entrance_done():
				_start_period(1)
		"PLAYING":
			_tick_clock(dt)
			# o fim do período pode ter acabado de mudar o estado: não processa bola fora/gol depois do apito
			if state == "PLAYING":
				_step_playing(dt)
		"GOAL_CELEBRATION":
			if engine.celebration_done(state_t):
				engine.end_celebration()
				begin_restart("KICKOFF", restart_side, Vector3(0, Ball.R, 0), true)
		"HALF_TIME", "EXTRA_TIME_BREAK":
			if state_t > engine.break_duration():
				_start_period(period + 1)
		"FULL_TIME":
			if state_t > engine.break_duration() * 0.6:
				finished = true
				set_state("FINISHED")
				engine.on_finished()
		"PENALTY_SHOOTOUT":
			_step_shootout(dt)
		"FINISHED":
			pass
		_:
			if state in RESTARTS:
				_tick_clock(dt)
				_step_restart(dt)


func _tick_clock(dt: float) -> void:
	period_t += dt
	var m: float = period_t / maxf(period_len, 1.0) * period_game_len
	if added_shown == 0 and m >= period_game_len - 1.0 and period > 0:
		added_shown = maxi(1, int(round(added + engine.rng.randf_range(0.5, 2.0))))
		added = float(added_shown)
		engine.on_added_time(added_shown)
	if m >= period_game_len + float(added_shown) and state == "PLAYING":
		# não encerra no meio de um ataque perigoso (bola perto de uma área)
		var danger: bool = absf(ball.pos.x) > 30.0 and m < period_game_len + added_shown + 1.5
		if not danger:
			_end_period()


func _end_period() -> void:
	engine.whistle_signal("end" if period >= 2 else "half_time")
	if period == 1 or period == 3:
		set_state("HALF_TIME" if period == 1 else "EXTRA_TIME_BREAK")
		engine.on_period_end(period)
		return
	engine.on_period_end(period)
	var tie: bool = engine.is_tied_for_decision()
	var cfg: Dictionary = engine.config
	if period == 2 and tie and bool(cfg.get("extra_time", false)):
		set_state("EXTRA_TIME_BREAK")
		return
	if tie and bool(cfg.get("penalties", false)):
		_begin_shootout()
		return
	set_state("FULL_TIME")


# ============================================================================================ jogo corrido

func _step_playing(dt: float) -> void:
	if not pending_foul.is_empty():
		advantage_t -= dt
		if advantage_t <= 0.0:
			_decide_advantage()
	# gol / bola fora
	var gs: int = Ball.goal_side(ball.pos)
	if gs != 0 and ball.holder == null:
		_on_goal(gs)
		return
	if ball.carrier == null and ball.holder == null:
		if absf(ball.pos.z) - Ball.R > Consts.HALF_WIDTH:
			_on_out_touchline()
			return
		if absf(ball.pos.x) - Ball.R > Consts.HALF_LENGTH:
			_on_out_goal_line()
			return
	elif ball.carrier != null:
		# condutor saiu com a bola
		if absf(ball.pos.z) > Consts.HALF_WIDTH + Ball.R:
			_on_out_touchline()
		elif absf(ball.pos.x) > Consts.HALF_LENGTH + Ball.R and Ball.goal_side(ball.pos) == 0:
			_on_out_goal_line()


func _on_goal(gs: int) -> void:
	var scoring: String = engine.side_attacking_goal(gs)
	var lt: Footballer = ball.last_touch as Footballer
	var own: bool = lt != null and lt.side != scoring
	engine.on_goal(scoring, lt, own)
	pending_foul.clear()
	offside_set.clear()
	restart_side = engine.other(scoring)
	set_state("GOAL_CELEBRATION")
	add_stoppage(0.5)


func _on_out_touchline() -> void:
	var lt: Footballer = ball.last_touch as Footballer
	engine.note_out("lateral", ball.last_kick_kind)
	var takers: String = engine.other(lt.side) if lt != null else "home"
	var spot := Vector3(clampf(ball.pos.x, -Consts.HALF_LENGTH + 1.0, Consts.HALF_LENGTH - 1.0), Ball.R,
		signf(ball.pos.z) * Consts.HALF_WIDTH)
	engine.whistle_signal("short")
	begin_restart("THROW_IN", takers, spot)


func _on_out_goal_line() -> void:
	var gsign: int = int(signf(ball.pos.x))
	var defending: String = engine.other(engine.side_attacking_goal(gsign))
	var lt: Footballer = ball.last_touch as Footballer
	var last_side: String = lt.side if lt != null else defending
	engine.note_out("escanteio" if last_side == defending else "tiro_de_meta", ball.last_kick_kind)
	engine.whistle_signal("short")
	if last_side == defending:
		var spot := Vector3(gsign * (Consts.HALF_LENGTH - 0.4), Ball.R, signf(ball.pos.z) * (Consts.HALF_WIDTH - 0.4))
		engine.stats.add_team(engine.other(defending), "corners", 1)
		engine.add_event("corner", engine.other(defending), "", {})
		begin_restart("CORNER", engine.other(defending), spot)
	else:
		var spot2 := Vector3(gsign * (Consts.HALF_LENGTH - Consts.GOAL_AREA_DEPTH), Ball.R, signf(ball.pos.z) * 4.5)
		engine.stats.add_team(defending, "goal_kicks", 1)
		begin_restart("GOAL_KICK", defending, spot2)


# ============================================================================================ toques / impedimento

## Toque de qualquer jogador (domínio, chute, cabeceio, desvio, defesa).
func on_touch(fb: Footballer) -> void:
	if state != "PLAYING":
		return
	if offside_set.is_empty():
		return
	if fb.side != offside_team:
		offside_set.clear()
		return
	if offside_set.has(fb):
		var spot: Vector3 = offside_set[fb]
		offside_set.clear()
		engine.on_offside(fb, spot)
		begin_restart("OFFSIDE", engine.other(fb.side), Vector3(spot.x, Ball.R, spot.z))
		return
	offside_set.clear()


## Chamado no contato de chute/passe/cabeceio (fotografa quem está impedido).
func on_pass_made(fb: Footballer, kind: String) -> void:
	if state == "PENALTY_SHOOTOUT":
		if not restart_executed:
			restart_executed = true
			ball.dead = false
		return
	if state in RESTARTS and not restart_executed:
		restart_executed = true
		var k: String = restart_kind
		_release_restart()
		if k == "THROW_IN" or k == "CORNER" or k == "GOAL_KICK":
			offside_set.clear()
			return
	if state != "PLAYING":
		return
	on_touch(fb)
	if state != "PLAYING":
		return
	offside_set.clear()
	offside_team = fb.side
	var team: TeamAI = engine.teams[fb.side]
	var bx: float = team.to_frame(ball.pos).x
	var line_x: float = team.offside_line_frame_now()
	for m: Footballer in team.active_players():
		if m == fb:
			continue
		var mx: float = team.to_frame(m.pos).x
		if mx > 0.0 and mx > bx + 0.05 and mx > line_x + 0.25:
			offside_set[m] = m.pos


# ============================================================================================ faltas e cartões

## info: {fouler, victim, severity (0..1+), pos, from_behind, slide, last_man}
func on_foul(info: Dictionary) -> void:
	if state != "PLAYING" or not pending_foul.is_empty():
		return
	var fouler: Footballer = info["fouler"]
	var victim: Footballer = info["victim"]
	victim.fall(0.8 + float(info.get("severity", 0.5)) * 0.6)
	engine.stats.add_team(fouler.side, "fouls", 1)
	engine.stats.add_player(fouler, "fouls", 1)
	engine.on_foul_committed(info)
	_card_for(info)
	# lesão leve
	var inj: float = float(info.get("severity", 0.3)) * 0.035 * victim.trait_mod("injury_risk")
	if engine.rng.randf() < inj:
		victim.injured = true
		# semanas de recuperação (lidas por CompetitionRunner._apply_stats na carreira) — Etapa 9C
		engine.add_event("injury", victim.side, victim.pid, {"weeks": 1 + int(float(info.get("severity", 0.3)) * 3.0 + engine.rng.randf() * 1.5)})
		add_stoppage(0.5)
	var p: Vector3 = info.get("pos", victim.pos)
	var gsign: int = engine.attack_dir(victim.side)
	if Consts.in_penalty_area(p, gsign):
		pending_foul = info
		pending_foul["penalty"] = true
		advantage_t = 0.0
		_decide_advantage()
		return
	pending_foul = info
	advantage_t = 0.5


## Mão na bola com intenção (Agente 5B): falta direta para o adversário ou pênalti se foi dentro da própria área;
## cartão `color` ("" | "amarelo" | "vermelho"). Sem vantagem (o lance para na hora).
func on_handball(fb: Footballer, at: Vector3, color: String) -> void:
	if state != "PLAYING":
		return
	pending_foul = {}
	engine.stats.add_team(fb.side, "fouls", 1)
	engine.stats.add_player(fb, "fouls", 1)
	engine.on_handball_committed(fb, at)
	if color != "":
		pending_cards.append({"player": fb, "color": color})
	var opp: String = engine.other(fb.side)
	engine.whistle_signal("foul")
	if Consts.in_penalty_area(fb.pos, -engine.attack_dir(fb.side)) or Consts.in_penalty_area(at, -engine.attack_dir(fb.side)):
		engine.add_event("penalty_awarded", opp, "", {"handball": true})
		_apply_cards()
		begin_restart("PENALTY", opp, Consts.penalty_spot(engine.attack_dir(opp)) + Vector3(0, Ball.R, 0))
		return
	_apply_cards()
	engine.add_event("free_kick", opp, "", {"handball": true})
	var sp := Vector3(clampf(at.x, -Consts.HALF_LENGTH + 0.5, Consts.HALF_LENGTH - 0.5), Ball.R,
		clampf(at.z, -Consts.HALF_WIDTH + 0.5, Consts.HALF_WIDTH - 0.5))
	begin_restart("FREE_KICK", opp, sp)


func _decide_advantage() -> void:
	var info: Dictionary = pending_foul
	pending_foul = {}
	var victim: Footballer = info["victim"]
	var p: Vector3 = info.get("pos", victim.pos)
	if bool(info.get("penalty", false)):
		engine.whistle_signal("foul")
		engine.add_event("penalty_awarded", victim.side, victim.pid, {})
		_apply_cards()
		begin_restart("PENALTY", victim.side, Consts.penalty_spot(engine.attack_dir(victim.side)) + Vector3(0, Ball.R, 0))
		return
	var team: TeamAI = engine.teams[victim.side]
	var keeps: bool = engine.possession_side == victim.side and ball.carrier != null and ball.carrier != victim
	if keeps and team.to_frame(ball.pos).x > -5.0:
		engine.referee_gesture("ref_advantage")
		engine.notify("Vantagem!")
		return
	engine.whistle_signal("foul")
	_apply_cards()
	engine.add_event("free_kick", victim.side, victim.pid, {})
	begin_restart("FREE_KICK", victim.side, Vector3(p.x, Ball.R, p.z))


func _card_for(info: Dictionary) -> void:
	var sev: float = float(info.get("severity", 0.3))
	var fouler: Footballer = info["fouler"]
	var color: String = ""
	if bool(info.get("last_man", false)) and sev > 0.85:
		color = "vermelho"
	elif sev > 1.12:
		color = "vermelho"
	elif sev > 0.8:
		color = "amarelo"
	if color != "":
		pending_cards.append({"player": fouler, "color": color})


func _apply_cards() -> void:
	for c: Dictionary in pending_cards:
		var o: Object = c["player"]
		if is_instance_valid(o):
			show_card(o as Footballer, str(c["color"]))
	pending_cards.clear()


func show_card(fb: Footballer, color: String) -> void:
	if fb == null or not fb.on_pitch:
		return
	if color == "amarelo":
		fb.yellow_cards += 1
		engine.add_event("yellow", fb.side, fb.pid, {})
		engine.stats.add_player(fb, "yellow", 1)
		engine.card_signal(fb, "amarelo")
		if fb.yellow_cards >= 2:
			engine.add_event("red", fb.side, fb.pid, {"second_yellow": true})
			engine.stats.add_player(fb, "red", 1)
			engine.card_signal(fb, "vermelho")
			engine.send_off(fb)
	else:
		engine.add_event("red", fb.side, fb.pid, {})
		engine.stats.add_player(fb, "red", 1)
		engine.card_signal(fb, "vermelho")
		engine.send_off(fb)
	add_stoppage(0.4)


# ============================================================================================ reinícios

func begin_restart(kind: String, side: String, spot: Vector3, teleport: bool = false) -> void:
	# reinícios "com corte de câmera" posicionam todos direto (como nas transmissões)
	if kind in ["CORNER", "PENALTY", "GOAL_KICK"]:
		teleport = true
	elif kind == "FREE_KICK" and spot.distance_to(Consts.goal_center(engine.attack_dir(side))) < 36.0:
		teleport = true
	restart_kind = kind
	restart_side = side
	restart_spot = spot
	restart_executed = false
	restart_ready_t = -1.0
	restart_wall.clear()
	restart_is_direct = kind != "OFFSIDE"
	offside_set.clear()
	if kind != "KICKOFF":
		add_stoppage(0.25)
	if kind == "OFFSIDE":
		engine.stats.add_team(engine.other(side), "offsides", 1)
	set_state(kind)
	ball.dead = true
	ball.reset_to(spot)
	engine.apply_pending_subs()
	restart_taker = engine.choose_taker(kind, side, spot)
	engine.setup_restart(kind, side, spot, restart_taker, teleport)
	human_restart = engine.is_human(restart_taker)


func _step_restart(_dt: float) -> void:
	if restart_executed:
		return
	var t: Footballer = restart_taker
	if t == null or not t.on_pitch:
		restart_taker = engine.choose_taker(restart_kind, restart_side, restart_spot)
		return
	var min_wait: float = engine.restart_min_wait(restart_kind)
	if restart_ready_t < 0.0:
		var ready_dist: float = t.pos.distance_to(Vector3(restart_spot.x, 0, restart_spot.z))
		if (ready_dist < 1.3 and state_t > min_wait * 0.5) or state_t > min_wait + 3.0:
			restart_ready_t = 0.0
			engine.on_restart_ready(restart_kind, t)
			restart_ready.emit(restart_kind, t)
		return
	restart_ready_t += _dt
	# o humano não cobrou em 12 s: a IA cobra (evita travar a partida)
	if human_restart and restart_ready_t > 12.0:
		human_restart = false
	if not human_restart and restart_ready_t > engine.restart_ai_delay(restart_kind):
		engine.ai_execute_restart(restart_kind, t)
		restart_ready_t = -99999.0


func _release_restart() -> void:
	ball.dead = false
	engine.release_restart(restart_kind)
	set_state("PLAYING")
	if restart_kind == "PENALTY":
		penalty_kick_t = 0.0


# ============================================================================================ pênaltis

func _begin_shootout() -> void:
	shootout = {"home": [], "away": [], "order_home": engine.shootout_order("home"),
		"order_away": engine.shootout_order("away"), "turn": "home", "idx": {"home": 0, "away": 0},
		"kicking": false, "result_t": -1.0, "first": "home" if engine.rng.randf() < 0.5 else "away"}
	shootout["turn"] = shootout["first"]
	set_state("PENALTY_SHOOTOUT")
	engine.on_shootout_start()


func shootout_score(side: String) -> int:
	var n: int = 0
	for v: Variant in shootout.get(side, []):
		if bool(v):
			n += 1
	return n


func _step_shootout(_dt: float) -> void:
	if not bool(shootout["kicking"]):
		if state_t < 1.0:
			return
		if _shootout_decided():
			engine.on_shootout_end(shootout_score("home"), shootout_score("away"))
			set_state("FULL_TIME")
			return
		var s: String = shootout["turn"]
		var order: Array = shootout["order_" + s]
		var idx: int = int(shootout["idx"][s]) % maxi(order.size(), 1)
		var taker: Footballer = order[idx] if order.size() > 0 else null
		shootout["idx"][s] = int(shootout["idx"][s]) + 1
		shootout["kicking"] = true
		shootout["result_t"] = -1.0
		shootout["taker"] = taker
		restart_kind = "SHOOTOUT_KICK"
		restart_side = s
		restart_spot = Consts.penalty_spot(1) + Vector3(0, Ball.R, 0)
		restart_taker = taker
		restart_executed = false
		restart_ready_t = -1.0
		ball.dead = true
		ball.reset_to(restart_spot)
		engine.setup_shootout_kick(s, taker)
		human_restart = engine.is_human(taker)
		shootout_kick_t = -1.0
		return
	# cobrança em andamento
	var taker2: Footballer = shootout.get("taker") as Footballer
	if not restart_executed:
		if restart_ready_t < 0.0:
			if taker2 == null or taker2.pos.distance_to(Vector3(restart_spot.x, 0, restart_spot.z)) < 1.5 or state_t > 2.5:
				restart_ready_t = 0.0
				engine.on_restart_ready("PENALTY", taker2)
			return
		restart_ready_t += _dt
		if not human_restart and restart_ready_t > 1.2:
			engine.ai_execute_restart("PENALTY", taker2)
			restart_ready_t = -99999.0
		return
	if shootout_kick_t < 0.0:
		shootout_kick_t = 0.0
	shootout_kick_t += _dt
	var gs: int = Ball.goal_side(ball.pos)
	var resolved: int = 0
	if gs != 0:
		resolved = 1
	elif ball.holder != null or absf(ball.pos.x) > Consts.HALF_LENGTH + 1.0 or absf(ball.pos.z) > Consts.HALF_WIDTH \
			or (shootout_kick_t > 0.6 and ball.vel.x < 0.5) or shootout_kick_t > 3.5:
		resolved = -1
	if resolved != 0:
		var s2: String = shootout["turn"]
		(shootout[s2] as Array).append(resolved > 0)
		engine.on_shootout_kick(s2, taker2, resolved > 0)
		shootout["kicking"] = false
		shootout["turn"] = engine.other(s2)
		state_t = 0.0


func _shootout_decided() -> bool:
	var h: Array = shootout["home"]
	var a: Array = shootout["away"]
	var hs: int = shootout_score("home")
	var as_: int = shootout_score("away")
	if h.size() <= 5 and a.size() <= 5:
		var h_left: int = 5 - h.size()
		var a_left: int = 5 - a.size()
		if hs + h_left < as_ or as_ + a_left < hs:
			return true
		if h.size() == 5 and a.size() == 5:
			return hs != as_
		return false
	return h.size() == a.size() and hs != as_


## Usado pelo MatchEngine durante pênalti normal: encerra o "lance" se a bola parou/foi defendida.
func penalty_running() -> bool:
	return penalty_kick_t >= 0.0
