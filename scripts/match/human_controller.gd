class_name HumanController
extends Node
## Controle humano (Agente 5) — lê SOMENTE o InputHub (nunca Input direto).
## Movimento relativo à câmera (CameraRig.control_basis), sprint, passe com direção assistida
## (Settings.controls.assisted_pass) e força carregada, profundidade, cruzamento/lançamento, chute com barra de força
## e mira pelo analógico, chute colocado (segurar `jockey` ao chutar) e cavadinha (segurar `skill` ao chutar),
## 10 dribles (InputHub.skill_gesture), proteção (`jockey` com bola), marcação (`jockey` sem bola), pressão
## (`pressure`), desarme (`tackle`), carrinho (`slide_tackle`), troca de jogador (`switch_player` + auto_switch),
## pedir a bola (`call_pass`), cabeceio/1ª intenção, comemorações (botões → 14 comemorações), cobranças (mira, curva,
## força) e GOLEIRO humano (posicionamento, mergulho por direção + botão, saída, reposição com mão/pé, câmera lenta
## curta no chute adversário e indicador de trajetória conforme a dificuldade).

const CELEBRATION_BUTTONS: Dictionary = {"pass": "corrida_bracos_abertos", "shoot": "salto_soco",
	"through_pass": "joelhada", "lob_pass": "aviaozinho", "sprint": "mao_no_ouvido", "jockey": "silencio",
	"celebrate": "coracao", "tackle": "salto_soco", "slide_tackle": "cambalhota"}
const GESTURE_CELEBRATIONS: Dictionary = {"pedalada": "dancinha", "elastico": "robo", "chapeu": "cambalhota",
	"caneta": "beijo_no_escudo", "roleta": "apontar_ceu", "corte": "punho_cerrado", "arrancada": "corrida_bracos_abertos",
	"lambreta": "ajoelhado_rezando", "finta_corpo": "coracao", "puxada": "mao_no_ouvido"}

var engine: MatchEngine = null
var enabled: bool = false
var active: Footballer = null
var career_player: Footballer = null
var mode: String = "team"
var side: String = "home"
var idle_t: float = 0.0
var switch_cool: float = 0.0
var aim: Vector3 = Vector3.ZERO           # mira da cobrança (no plano do gol)
var curve: float = 0.0
var aiming: bool = false
var gk_pre_dive: Vector2 = Vector2.INF
var _last_kick_seen: float = -10.0
var indicator: MeshInstance3D = null
var _rush: bool = false


func setup(e: MatchEngine) -> void:
	engine = e
	name = "HumanController"
	mode = e.control_mode
	side = e.user_side


func assign_initial() -> void:
	enabled = false
	if mode == "spectate" or side == "none":
		return
	var t: TeamAI = engine.teams.get(side)
	if t == null:
		return
	if mode == "single_player":
		for p: Footballer in t.active_players():
			if p.pid == engine.user_player_id:
				take_user_player(p)
				return
		# sem id (partida rápida): escolhe pela posição pedida (config.user_role, padrão CA); no banco: assiste até entrar
		if engine.user_player_id == "" and t.active_players().size() > 0:
			var want: String = str(engine.config.get("user_role", "CA"))
			var pick: Footballer = t.active_players()[mini(9, t.active_players().size() - 1)]
			for p2: Footballer in t.active_players():
				if p2.role == want:
					pick = p2
					break
			take_user_player(pick)
		return
	enabled = true
	var fwd: Footballer = engine.most_advanced(side)
	set_active(fwd if fwd != null else t.active_players()[0])


func take_user_player(fb: Footballer) -> void:
	career_player = fb
	enabled = true
	if engine.user_player_id == "":
		engine.user_player_id = fb.pid
	set_active(fb)


func set_active(fb: Footballer) -> void:
	if fb == active:
		return
	if active != null:
		active.ai_enabled = true
		active.is_user = false
		active.jockey = false
		active.protecting = false
	active = fb
	if fb != null:
		fb.shepherd = false
		fb.ai_enabled = false
		fb.is_user = true
		fb.set_move_intent(Vector3.ZERO, false)
	idle_t = 0.0
	engine.user_player_changed.emit(fb)
	if engine.camera_rig:
		engine.camera_rig.set_target(fb)


func gk_slowmo_enabled() -> bool:
	return str(engine.config.get("gk_slowmo", "auto")) != "off" and engine.difficulty in ["amador", "semi", "profissional"]


func gk_indicator_enabled() -> bool:
	var v: Variant = engine.config.get("gk_indicator", "auto")
	if v is bool:
		return v
	return engine.difficulty in ["amador", "semi", "profissional"]


# ============================================================================================ eventos do motor

func on_possession_changed(s: String) -> void:
	if not enabled or mode != "team" or not bool(Settings.controls.get("auto_switch", true)):
		return
	if s == side and engine.ball.carrier is Footballer and (engine.ball.carrier as Footballer).side == side:
		set_active(engine.ball.carrier as Footballer)
	elif s == side and engine.ball.holder is Footballer and (engine.ball.holder as Footballer).side == side:
		set_active(engine.ball.holder as Footballer)


func on_restart(kind: String, s: String, taker: Footballer) -> void:
	aiming = false
	gk_pre_dive = Vector2.INF
	if not enabled:
		return
	if s == side and taker != null and mode == "team":
		set_active(taker)
	if mode == "team" and s != side and kind == "PENALTY":
		var gk: Footballer = (engine.teams[side] as TeamAI).goalkeeper()
		if gk != null:
			set_active(gk)
	if active != null and (active == taker) and kind in ["FREE_KICK", "PENALTY"]:
		aiming = kind == "PENALTY" or taker.pos.distance_to(Consts.goal_center(engine.attack_dir(s))) < 35.0
		var g: Vector3 = Consts.goal_center(engine.attack_dir(s))
		aim = Vector3(g.x, 1.0, 0.0)
		curve = 0.0


func on_restart_released() -> void:
	aiming = false


func on_state(_s: String) -> void:
	pass


func on_substitution(s: String, out_fb: Footballer, in_fb: Footballer) -> void:
	if s != side:
		return
	if active == out_fb:
		if mode == "single_player":
			enabled = false
			active = null
			engine.user_player_changed.emit(null)
			if engine.camera_rig:
				engine.camera_rig.set_target(null)
		else:
			set_active(in_fb)


func on_player_removed(fb: Footballer) -> void:
	if fb != active:
		return
	if mode == "single_player":
		enabled = false
		active = null
		engine.user_player_changed.emit(null)
	else:
		active = null
		_switch_to_best()


# ============================================================================================ passo

func sim_step(dt: float) -> void:
	_update_indicator()
	if not enabled or active == null or not active.on_pitch:
		return
	switch_cool -= dt
	var st: String = engine.rules.state
	if st == "PRE_MATCH":
		if InputHub.just_pressed("pass") or InputHub.just_pressed("shoot"):
			engine.skip_entrance()
		return
	if st == "GOAL_CELEBRATION":
		_celebration_input()
		return
	if st in ["HALF_TIME", "FULL_TIME", "EXTRA_TIME_BREAK", "FINISHED"]:
		active.set_move_intent(Vector3.ZERO, false)
		return
	if st in MatchRules.RESTARTS or st == "PENALTY_SHOOTOUT":
		_restart_input(dt)
		return
	if st != "PLAYING":
		return
	if InputHub.just_pressed("call_pass") and mode == "single_player":
		engine.request_ball_for_user()
		engine.notify("Pedindo a bola!")
	if mode == "team":
		_auto_switch()
		if InputHub.just_pressed("switch_player") and switch_cool <= 0.0:
			_switch_to_best()
	if active.is_goalkeeper and (active.holding_ball or not active.has_ball):
		_goalkeeper_input(dt)
		return
	_outfield_input(dt)


func _cam_basis() -> Basis:
	if engine.camera_rig:
		return engine.camera_rig.control_basis()
	var d: int = engine.attack_dir(side)
	return Basis(Vector3.UP, -PI * 0.5 * d)


## Direção do analógico no mundo (XZ).
func stick_world() -> Vector3:
	var m: Vector2 = InputHub.move
	if m.length() < 0.05:
		return Vector3.ZERO
	var b: Basis = _cam_basis()
	var fwd: Vector3 = -b.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP)
	return (right * m.x + fwd * m.y).limit_length(1.0)


func _outfield_input(dt: float) -> void:
	var fb: Footballer = active
	var dir: Vector3 = stick_world()
	var sprint: bool = InputHub.is_pressed("sprint")
	var team: TeamAI = engine.teams[side]
	if dir.length() > 0.05:
		idle_t = 0.0
	else:
		idle_t += dt
	fb.jockey = false
	fb.face_target = Vector3.INF
	fb.protecting = fb.has_ball and InputHub.is_pressed("jockey") and not InputHub.is_pressed("shoot")
	var ball: Ball = engine.ball
	if fb.has_ball:
		fb.set_move_intent(dir, sprint)
		_with_ball_actions(dir)
		return
	# sem a bola
	var carrier: Footballer = ball.carrier as Footballer
	var defending: bool = carrier != null and carrier.side != side
	if InputHub.is_pressed("jockey") and defending:
		fb.jockey = true
		fb.face_target = carrier.pos
	var press: bool = InputHub.is_pressed("pressure") and not engine.possession_side == side
	if press and carrier != null and carrier.side != side:
		var to_goal: Vector3 = (team.own_goal() - carrier.pos).normalized()
		var spot: Vector3 = carrier.pos + to_goal * 1.4
		var d: Vector3 = spot - fb.pos
		d.y = 0.0
		fb.set_move_intent(d.normalized() if d.length() > 0.3 else Vector3.ZERO, sprint or d.length() > 5.0)
		fb.face_target = carrier.pos
	elif dir.length() < 0.05 and mode == "single_player" and idle_t > 1.2 and fb.brain != null:
		# assistência de posicionamento: parado no controle, o jogador segue o posicionamento tático
		fb.brain.mode = PlayerBrain.Mode.SUPPORT if engine.possession_side == side else PlayerBrain.Mode.POSITION
		fb.brain.act(dt)
	else:
		fb.set_move_intent(dir, sprint)
	# ações sem bola
	var near_ball: bool = ball.is_free() and fb.pos.distance_to(ball.pos) < 2.6
	if near_ball and ball.pos.y > 1.1 and (InputHub.just_pressed("shoot") or InputHub.just_pressed("pass") or InputHub.just_pressed("lob_pass")):
		_header(dir, InputHub.just_pressed("shoot"))
		return
	if near_ball and ball.pos.y <= 1.1:
		if InputHub.just_released("shoot"):
			_shoot(InputHub.charge("shoot"), dir)
			return
		if InputHub.just_released("pass") and engine.possession_side != side or InputHub.just_released("pass") and ball.is_free():
			_pass("pass", dir, InputHub.charge("pass"))
			return
	if defending or ball.is_free():
		if InputHub.just_pressed("tackle") or (InputHub.just_pressed("shoot") and defending):
			fb.request_action("tackle", {})
		elif InputHub.just_pressed("slide_tackle") or (InputHub.just_pressed("lob_pass") and defending):
			var to_b: Vector3 = ball.pos - fb.pos
			to_b.y = 0.0
			fb.request_action("slide", {"dir": to_b if dir.length() < 0.1 else dir})


func _with_ball_actions(dir: Vector3) -> void:
	var fb: Footballer = active
	if InputHub.just_pressed("skill"):
		var right: Vector3 = fb.facing.cross(Vector3.UP)
		var s: float = signf(right.dot(dir)) if dir.length() > 0.2 else (1.0 if engine.rng.randf() < 0.5 else -1.0)
		if s == 0.0:
			s = 1.0
		fb.request_action("skill:" + InputHub.skill_gesture, {"side": s})
		return
	if InputHub.just_released("shoot"):
		_shoot(InputHub.charge("shoot"), dir)
	elif InputHub.just_released("pass"):
		_pass("pass", dir, InputHub.charge("pass"))
	elif InputHub.just_released("through_pass"):
		_pass("through", dir, InputHub.charge("through_pass"))
	elif InputHub.just_released("lob_pass"):
		_pass("lob", dir, InputHub.charge("lob_pass"))


## Escolhe o companheiro na direção (passe assistido) — ângulo, distância, linha livre.
func pick_receiver(dir: Vector3, kind: String) -> Footballer:
	var fb: Footballer = active
	var d: Vector3 = dir if dir.length() > 0.2 else fb.facing
	d = d.normalized()
	var best: Footballer = null
	var bs: float = -INF
	var team: TeamAI = engine.teams[side]
	for m: Footballer in team.active_players():
		if m == fb:
			continue
		var rel: Vector3 = m.pos - fb.pos
		rel.y = 0.0
		var dist: float = rel.length()
		if dist < 2.0:
			continue
		var cosang: float = rel.normalized().dot(d)
		if cosang < 0.35:
			continue
		var s: float = cosang * 3.0 - dist * 0.03
		if kind == "through":
			s += team.to_frame(m.pos).x * 0.02 + m.vel_h.length() * 0.05
		elif kind == "lob":
			s += clampf(dist / 30.0, 0.0, 1.0) * 0.5
		s += engine.lane_safety(fb.pos, m.pos, side, kind == "lob") * 0.8
		if s > bs:
			bs = s
			best = m
	return best


func _pass(kind: String, dir: Vector3, charge: float) -> void:
	var fb: Footballer = active
	var assisted: bool = bool(Settings.controls.get("assisted_pass", true))
	var team: TeamAI = engine.teams[side]
	var d: Vector3 = dir if dir.length() > 0.2 else fb.facing
	d.y = 0.0
	d = d.normalized()
	var f: Vector2 = team.to_frame(fb.pos)
	# cruzamento automático quando na ponta do ataque
	if kind == "lob" and f.x > 28.0 and absf(f.y) > 12.0:
		fb.request_action("cross", {"target": fb.brain._cross_target(), "power": clampf(0.5 + charge * 0.5, 0.4, 1.0),
			"loft": 0.4 + charge * 0.4})
		return
	var recv: Footballer = pick_receiver(d, kind) if assisted else null
	var params: Dictionary = {"power": charge}
	var tgt: Vector3
	if recv != null:
		var dist: float = fb.pos.distance_to(recv.pos)
		tgt = recv.pos + recv.vel_h * clampf(dist / 14.0, 0.2, 1.2)
		if kind == "through":
			tgt = recv.pos + recv.vel_h * 0.8 + team.to_world(Vector2(1, 0)) * (6.0 + charge * 8.0)
			params["arrive"] = 3.0
		else:
			params["arrive"] = clampf(3.5 + dist * 0.12 + charge * 3.0, 4.0, 10.0)
		params["receiver"] = recv
	else:
		var length: float = (8.0 + charge * 30.0) if kind != "lob" else (20.0 + charge * 35.0)
		tgt = fb.pos + d * length
		params["arrive"] = 3.5
	params["target"] = tgt
	match kind:
		"through":
			fb.request_action("through_pass", params)
		"lob":
			params["loft"] = 0.5 + charge * 0.3
			fb.request_action("lob", params)
		_:
			fb.request_action("pass", params)


## Mira do chute: direção do analógico projetada no gol; sem analógico, canto longe do goleiro (assistido).
func shot_target(dir: Vector3, power: float) -> Vector3:
	var fb: Footballer = active
	var g: Vector3 = Consts.goal_center(engine.attack_dir(side))
	var to_goal: Vector3 = g - fb.pos
	to_goal.y = 0.0
	var z: float = 0.0
	if dir.length() > 0.25:
		var right: Vector3 = to_goal.normalized().cross(Vector3.UP)
		var lat: float = dir.normalized().dot(right)
		z = clampf(g.z + lat * 3.3 * signf(right.z if absf(right.z) > 0.01 else 1.0), -3.4, 3.4)
	else:
		var gk: Footballer = engine.opponent_keeper(side)
		z = -signf(gk.pos.z) * 2.5 if gk != null and absf(gk.pos.z) > 0.25 else (2.4 if engine.rng.randf() < 0.5 else -2.4)
	var y: float = 0.35 + power * 1.1
	if InputHub.move.y < -0.5 and dir.length() > 0.25:
		y = 0.25
	return Vector3(g.x, y, z)


func _shoot(charge: float, dir: Vector3) -> void:
	var fb: Footballer = active
	var power: float = clampf(charge, 0.15, 1.0)
	var tgt: Vector3 = shot_target(dir, power)
	if InputHub.is_pressed("skill"):
		tgt.y = 1.3
		fb.request_action("chip", {"target": tgt, "power": power})
		return
	var params: Dictionary = {"target": tgt, "power": power}
	if InputHub.is_pressed("jockey"):
		# chute colocado: curva para dentro, menos força
		params["curve"] = -signf(tgt.z - fb.pos.z) * float(engine.attack_dir(side)) * 0.7
		params["power"] = minf(power, 0.7)
	fb.request_action("shoot", params)


func _header(dir: Vector3, on_goal: bool) -> void:
	var fb: Footballer = active
	var ball: Ball = engine.ball
	var t: float = 0.2
	for k: int in range(1, 12):
		var bp: Vector3 = ball.predicted_at(k * 0.05)
		if Vector2(bp.x - fb.pos.x, bp.z - fb.pos.z).length() < 0.9 and bp.y < 2.6:
			t = k * 0.05
			break
	var params: Dictionary = {"time": t, "jump": true, "power": 0.8}
	if on_goal:
		params["on_goal"] = true
		params["target"] = shot_target(dir, 0.4)
	else:
		var r: Footballer = pick_receiver(dir if dir.length() > 0.2 else fb.facing, "pass")
		params["target"] = r.pos if r != null else fb.pos + (dir if dir.length() > 0.2 else fb.facing) * 12.0
		params["receiver"] = r
	fb.request_action("header", params)


# ============================================================================================ troca de jogador

func _switch_to_best() -> void:
	var team: TeamAI = engine.teams[side]
	var ball: Ball = engine.ball
	var best: Footballer = null
	var bs: float = INF
	for p: Footballer in team.active_players():
		if p == active or p.is_goalkeeper:
			continue
		var d: float = p.pos.distance_to(ball.predicted_at(0.4))
		# prefere quem está entre a bola e o próprio gol
		if team.to_frame(p.pos).x < team.to_frame(ball.pos).x:
			d -= 2.0
		if d < bs:
			bs = d
			best = p
	if best != null:
		set_active(best)
		switch_cool = 0.25


func _auto_switch() -> void:
	if not bool(Settings.controls.get("auto_switch", true)):
		return
	var ball: Ball = engine.ball
	if ball.carrier is Footballer and (ball.carrier as Footballer).side == side and ball.carrier != active:
		set_active(ball.carrier as Footballer)
		return
	if ball.is_free() and ball.intended is Footballer and (ball.intended as Footballer).side == side and ball.intended != active:
		set_active(ball.intended as Footballer)
		return
	if active.has_ball or active.busy() or switch_cool > 0.0:
		return
	# defendendo/bola solta: troca se outro está bem mais perto e o usuário não está mexendo
	if idle_t > 0.35 or active.pos.distance_to(ball.pos) > 22.0:
		var team: TeamAI = engine.teams[side]
		var my_d: float = active.pos.distance_to(ball.pos)
		for p: Footballer in team.active_players():
			if p == active or p.is_goalkeeper:
				continue
			if p.pos.distance_to(ball.pos) + 7.0 < my_d:
				_switch_to_best()
				switch_cool = 1.0
				return


# ============================================================================================ goleiro humano

func _goalkeeper_input(dt: float) -> void:
	var gk: Footballer = active
	var ball: Ball = engine.ball
	var dir: Vector3 = stick_world()
	var team: TeamAI = engine.teams[side]
	if gk.holding_ball:
		gk.set_move_intent(dir * 0.6, false)
		if InputHub.just_released("pass") or InputHub.just_released("through_pass"):
			var r: Footballer = pick_receiver(dir if dir.length() > 0.2 else gk.facing, "pass")
			var tgt: Vector3 = r.pos if r != null else gk.pos + gk.facing * 20.0
			gk.request_action("gk_throw", {"target": tgt, "receiver": r, "power": 0.6})
		elif InputHub.just_released("shoot") or InputHub.just_released("lob_pass"):
			var d2: Vector3 = dir if dir.length() > 0.2 else team.to_world(Vector2(1, 0))
			var fwd: Footballer = pick_receiver(d2, "lob")
			var tgt2: Vector3 = fwd.pos if fwd != null else gk.pos + d2.normalized() * (35.0 + InputHub.charge("shoot") * 25.0)
			gk.request_action("gk_kick", {"target": tgt2, "receiver": fwd, "power": 0.9, "loft": 0.65})
		return
	if gk.has_ball:
		_outfield_input(dt)
		return
	gk.face_target = ball.pos
	_rush = InputHub.is_pressed("gk_rush")
	if _rush:
		var ip: Vector3 = engine.intercept_point(gk)
		var dd: Vector3 = ip - gk.pos
		dd.y = 0.0
		gk.set_move_intent(dd.normalized() if dd.length() > 0.3 else Vector3.ZERO, true)
	else:
		gk.set_move_intent(dir, InputHub.is_pressed("sprint"))
	if InputHub.just_pressed("gk_dive"):
		_gk_dive_now()


## Mergulho na direção do analógico (relativo à câmera); sem direção = encaixe/agarrar.
func _gk_dive_now() -> void:
	var gk: Footballer = active
	var ball: Ball = engine.ball
	var m: Vector2 = InputHub.move
	var t: float = 0.35
	var plane_hit: Vector4 = ball.cross_plane_x(gk.pos.x)
	if plane_hit.w >= 0.0 and plane_hit.w < 1.2:
		t = plane_hit.w
	if m.length() < 0.3:
		if ball.pos.y > 1.4 or plane_hit.y > 1.7:
			gk.request_action("gk_dive", {"target": gk.pos + Vector3(0, 2.2, 0), "time": t})
		else:
			gk.request_action("gk_catch", {"time": t})
		return
	var b: Basis = _cam_basis()
	var fwd: Vector3 = -b.z
	fwd.y = 0.0
	var right: Vector3 = fwd.normalized().cross(Vector3.UP)
	var lat: float = m.x * (2.2 + 0.8 * gk.gk_dive)
	var h: float = clampf(0.9 + m.y * 1.1, 0.15, 2.3)
	var tgt: Vector3 = gk.pos + right * lat + Vector3(0, h, 0)
	gk.request_action("gk_dive", {"target": tgt, "time": t})


func _update_indicator() -> void:
	if engine.camera_rig == null:
		return
	var show: bool = enabled and active != null and active.is_goalkeeper and gk_indicator_enabled() \
		and (engine.shot_incoming(side) or engine.rules.state == "PENALTY_SHOOTOUT" and engine.ball.is_free() and engine.ball.speed() > 5.0)
	if indicator == null:
		if not show:
			return
		indicator = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.18
		tm.outer_radius = 0.26
		indicator.mesh = tm
		indicator.material_override = MaterialCache.unshaded(Color(1.0, 0.85, 0.1))
		indicator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		engine.add_child(indicator)
	if not show:
		indicator.visible = false
		return
	var gx: float = active.pos.x
	var c: Vector4 = engine.ball.cross_plane_x(gx)
	if c.w < 0.0:
		indicator.visible = false
		return
	indicator.visible = true
	indicator.global_position = Vector3(c.x, maxf(c.y, 0.1), c.z)
	indicator.rotation = Vector3(0, 0, PI * 0.5)


# ============================================================================================ cobranças

func _restart_input(dt: float) -> void:
	var rules: MatchRules = engine.rules
	var fb: Footballer = active
	var is_taker: bool = rules.restart_taker == fb and rules.human_restart
	var st: String = rules.state
	# goleiro humano no pênalti adversário
	if fb.is_goalkeeper and (rules.restart_kind == "PENALTY" or rules.restart_kind == "SHOOTOUT_KICK") and rules.restart_side != side:
		if not rules.restart_executed:
			if InputHub.just_pressed("gk_dive"):
				gk_pre_dive = InputHub.move
			var m: Vector2 = InputHub.move
			fb.set_move_intent(Vector3(0, 0, 0), false)
			fb.pos.z = clampf(fb.pos.z + m.x * dt * 1.5 * -float(engine.attack_dir(side)), -2.5, 2.5)
		else:
			_penalty_keeper_after_kick()
		return
	if not is_taker:
		if st == "PENALTY_SHOOTOUT" or rules.restart_executed:
			return
		var dir: Vector3 = stick_world()
		if dir.length() > 0.05 and not fb.brain.restart_hold:
			fb.set_move_intent(dir, InputHub.is_pressed("sprint"))
		elif fb.brain != null:
			fb.brain.act(dt)
		return
	if rules.restart_ready_t < 0.0 or rules.restart_executed:
		return
	fb.set_move_intent(Vector3.ZERO, false)
	var dir2: Vector3 = stick_world()
	if aiming:
		var m2: Vector2 = InputHub.move
		var g: Vector3 = Consts.goal_center(engine.attack_dir(side))
		var right: Vector3 = (g - fb.pos).normalized().cross(Vector3.UP)
		aim.z = clampf(aim.z + right.z * m2.x * dt * 3.0 + right.x * 0.0, -3.5, 3.5)
		aim.y = clampf(aim.y + m2.y * dt * 2.0, 0.15, 2.35)
		aim.x = g.x
		if InputHub.just_pressed("through_pass"):
			curve = clampf(curve - 0.25, -1.0, 1.0)
		if InputHub.just_pressed("lob_pass") and rules.restart_kind == "PENALTY":
			curve = clampf(curve + 0.25, -1.0, 1.0)
		curve = clampf(curve + InputHub.look.x * 0.6, -1.0, 1.0)
		if InputHub.just_released("shoot"):
			var kind: String = "penalty" if rules.restart_kind in ["PENALTY", "SHOOTOUT_KICK"] or st == "PENALTY_SHOOTOUT" else "free_kick"
			fb.request_action("shoot", {"target": aim, "power": clampf(InputHub.charge("shoot"), 0.2, 1.0),
				"curve": curve, "kind": kind})
			aiming = false
			return
		if rules.restart_kind == "FREE_KICK":
			if InputHub.just_released("pass"):
				_pass("pass", dir2, InputHub.charge("pass"))
			elif InputHub.just_released("lob_pass") and InputHub.charge("lob_pass") > 0.0:
				_pass("lob", dir2, InputHub.charge("lob_pass"))
		return
	if rules.restart_kind == "THROW_IN":
		if InputHub.just_released("pass") or InputHub.just_released("lob_pass") or InputHub.just_released("through_pass"):
			var r: Footballer = pick_receiver(dir2 if dir2.length() > 0.2 else fb.facing, "pass")
			var tgt: Vector3 = r.pos if r != null else fb.pos + (dir2 if dir2.length() > 0.2 else Vector3(0, 0, -signf(fb.pos.z))) * 12.0
			fb.request_action("throw_in", {"target": tgt, "receiver": r, "power": 0.5, "loft": 0.2})
		return
	if rules.restart_kind == "GOAL_KICK" and fb.is_goalkeeper:
		if InputHub.just_released("pass"):
			_pass("pass", dir2, InputHub.charge("pass"))
		elif InputHub.just_released("shoot") or InputHub.just_released("lob_pass"):
			_pass("lob", dir2, maxf(InputHub.charge("shoot"), InputHub.charge("lob_pass")))
		return
	if rules.restart_kind == "CORNER":
		if InputHub.just_released("lob_pass") or InputHub.just_released("shoot"):
			fb.request_action("cross", {"target": fb.brain._cross_target(), "power": 0.75, "loft": 0.5,
				"kind": "corner", "curve": (-1.0 if dir2.length() < 0.2 else signf(dir2.x)) * 0.4})
		elif InputHub.just_released("pass"):
			_pass("pass", dir2, InputHub.charge("pass"))
		return
	# saída, tiro livre indireto/impedimento
	if InputHub.just_released("pass"):
		_pass("pass", dir2, InputHub.charge("pass"))
	elif InputHub.just_released("through_pass"):
		_pass("through", dir2, InputHub.charge("through_pass"))
	elif InputHub.just_released("lob_pass"):
		_pass("lob", dir2, InputHub.charge("lob_pass"))
	elif InputHub.just_released("shoot"):
		_shoot(InputHub.charge("shoot"), dir2)


func _penalty_keeper_after_kick() -> void:
	var gk: Footballer = active
	if gk.busy():
		return
	var m: Vector2 = gk_pre_dive
	if m == Vector2.INF:
		if not InputHub.just_pressed("gk_dive"):
			return
		m = InputHub.move
	gk_pre_dive = Vector2.INF
	var c: Vector4 = engine.ball.cross_plane_x(gk.pos.x)
	var t: float = c.w if c.w >= 0.0 else 0.4
	var b: Basis = _cam_basis()
	var fwd: Vector3 = -b.z
	fwd.y = 0.0
	var right: Vector3 = fwd.normalized().cross(Vector3.UP)
	var tgt: Vector3 = gk.pos + right * (m.x * 2.8) + Vector3(0, clampf(0.9 + m.y * 1.0, 0.2, 2.2), 0)
	gk.request_action("gk_dive" if absf(m.x) > 0.25 or m.y > 0.6 else "gk_catch", {"target": tgt, "time": t})


func _celebration_input() -> void:
	if active == null:
		return
	for a: String in CELEBRATION_BUTTONS:
		if InputHub.just_pressed(a):
			engine.choose_celebration(CELEBRATION_BUTTONS[a])
			return
	if InputHub.just_pressed("skill"):
		engine.choose_celebration(str(GESTURE_CELEBRATIONS.get(InputHub.skill_gesture, "dancinha")))
