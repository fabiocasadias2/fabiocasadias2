class_name PlayerBrain
extends RefCounted
## Cérebro individual (Agente 5). `think()` a ~10 Hz (escalonado pelo TeamAI) escolhe o modo e, com a bola,
## a decisão (passe/profundidade/lançamento/cruzamento/chute/drible/condução/proteção/afastar);
## `act(dt)` todo passo converte o alvo em intenção de movimento (set_move_intent) — sem alocação.
## Goleiro: posicionamento no ângulo, defesa (mergulho), saída, cruzamentos, reposição.

enum Mode { POSITION, CHASE, PRESS, MARK, CARRY, SUPPORT, RUN, GK, HOLD, IDLE, SETPIECE }

var fb: Footballer
var team: TeamAI
var engine: Node
var ball: Ball
var mode: int = Mode.POSITION
var target: Vector3 = Vector3.ZERO
var sprint: bool = false
var carry_target: Vector3 = Vector3.ZERO
var decide_t: float = 0.0          # tempo até poder decidir de novo com a bola
var hold_since: float = 0.0        # há quanto tempo está com a bola
var reaction: float = 0.2
var gk_react_t: float = -1.0
var gk_shot_id: int = -1
var run_t: float = 0.0
var give_go_t: float = 0.0
var give_go_target: Vector3 = Vector3.ZERO
var restart_hold: bool = false     # parado esperando reinício (o MatchRules controla)
var header_cool: float = 0.0
var skill_cool: float = 0.0


func _init(p_fb: Footballer, p_team: TeamAI, p_engine: Node) -> void:
	fb = p_fb
	team = p_team
	engine = p_engine
	ball = p_fb.ball


func skill() -> float:
	return team.ai_skill


# ============================================================================================ think

func think() -> void:
	fb.shepherd = false
	if restart_hold or not engine.ai_can_act():
		return
	if header_cool > 0.0:
		header_cool -= 0.1
	if skill_cool > 0.0:
		skill_cool -= 0.1
	if fb.is_goalkeeper:
		_think_gk()
		return
	if fb.has_ball:
		mode = Mode.CARRY
		_think_with_ball()
		return
	hold_since = 0.0
	var carrier: Footballer = ball.carrier as Footballer
	if ball.is_free():
		if team.chaser == fb or team.chaser2 == fb or ball.intended == fb:
			mode = Mode.CHASE
			_think_chase()
			return
	elif carrier != null and carrier.side != fb.side and fb in team.pressers:
		mode = Mode.PRESS
		return
	if not team.in_possession and team.mark_of.has(fb):
		mode = Mode.MARK
		return
	if team.in_possession:
		_think_support()
		return
	mode = Mode.POSITION


# ------------------------------------------------------------------------------ sem bola, com posse do time

func _think_support() -> void:
	if give_go_t > 0.0:
		give_go_t -= 0.1
		mode = Mode.RUN
		target = give_go_target
		return
	if team.runner == fb and team.runner_t > 0.0:
		mode = Mode.RUN
		return
	mode = Mode.SUPPORT
	var carrier: Footballer = ball.carrier as Footballer
	if carrier == null or carrier.side != fb.side:
		return
	var f: Vector2 = team.to_frame(fb.pos)
	var cf: Vector2 = team.to_frame(carrier.pos)
	var line_x: float = team.offside_line_frame()
	var role_g: String = Ratings.position_group(fb.role)
	# infiltração: atacantes/meias ofensivos correm nas costas da defesa quando o condutor tem espaço
	var attacker: bool = role_g == "ATT" or fb.role in ["MEI", "PD", "PE", "SA", "CA", "MD", "ME"]
	if attacker and team.runner == null and cf.x > -15.0 and f.x > line_x - 12.0 and f.x <= line_x - 0.3:
		var free_ahead: bool = engine.count_opponents_near(carrier, 4.0) == 0
		var counter: float = 0.12 + maxf(team.style, 0.0) * 0.1 + (0.15 if team.possession_change_t < 5.0 else 0.0)
		if free_ahead and engine.rng.randf() < counter * (0.6 + skill() * 0.5):
			team.runner = fb
			team.runner_t = 2.4
			mode = Mode.RUN


# ------------------------------------------------------------------------------ bola solta

func _think_chase() -> void:
	# cabeceio / 1ª intenção se a bola vem pelo alto ou chega perto
	var t_hit: float = engine.intercept_time(fb)
	target = engine.intercept_point(fb)
	sprint = true
	# bola saindo depois de toque do adversário e nenhum adversário chega antes: deixa sair (lateral/tiro de meta
	# a favor), acompanhando sem tocar — Agente 5B
	var lt0: Footballer = ball.last_touch as Footballer
	if lt0 != null and lt0.side != fb.side:
		var te: float = engine.ball_exit_time()
		if te >= 0.0 and te < t_hit + 0.5:
			var rival_first: bool = false
			for o: Footballer in team.opp.active_players():
				if not o.is_goalkeeper and engine.intercept_time(o) < te - 0.1:
					rival_first = true
					break
			if not rival_first:
				fb.shepherd = true
				return
	if header_cool <= 0.0 and ball.pos.y > 1.0 and not fb.busy():
		for k: int in range(1, 12):
			var t: float = k * 0.05
			var bp: Vector3 = ball.predicted_at(t)
			var hp: Vector3 = fb.pos + fb.vel_h * t
			var dh: float = Vector2(bp.x - hp.x, bp.z - hp.z).length()
			if dh < 0.9 and bp.y > 1.3 and bp.y < 2.2 + 0.45 * fb.a_jump:
				_request_header(t)
				header_cool = 0.8
				return
	# 1ª intenção dentro da área adversária com a bola chegando rasteira
	var bf: Vector2 = team.to_frame(ball.pos)
	if bf.x > 33.0 and absf(bf.y) < 16.0 and t_hit < 0.45 and ball.pos.y < 0.9 and not fb.busy() \
			and ball.last_touch != null and (ball.last_touch as Footballer).side == fb.side and ball.speed() > 4.0:
		if engine.rng.randf() < 0.55 + 0.3 * fb.a_finish:
			var aim: Vector3 = _shot_aim()
			fb.request_action("shoot", {"target": aim, "power": 0.75, "kind": "volley" if ball.pos.y > 0.4 else "shoot"})


func _request_header(t: float) -> void:
	var bf: Vector2 = team.to_frame(ball.pos)
	var params: Dictionary = {"time": t, "jump": ball.pos.y > 1.7 or true, "power": 0.8}
	if bf.x > 36.0 and absf(bf.y) < 14.0:
		params["on_goal"] = true
		var aim: Vector3 = _shot_aim()
		aim.y = 0.4 if engine.rng.randf() < 0.6 else 1.6
		params["target"] = aim
	elif bf.x < -30.0:
		params["target"] = team.to_world(Vector2(bf.x + 30.0, bf.y * 1.6))
		# cabeceio defensivo de raspão/sob pressão em bola cruzada: sai pela linha de fundo ou lateral (Agente 5B)
		var lt: Footballer = ball.last_touch as Footballer
		var crossed: bool = lt != null and lt.side != fb.side and ball.last_kick_kind in ["cross", "lob", "long", "free_kick", "clear"]
		var rng: RandomNumberGenerator = engine.rng
		if crossed and rng.randf() < 0.4 + 0.3 * (1.0 - fb.a_head) + engine.count_opponents_near(fb, 2.0) * 0.1:
			var sz: float = signf(bf.y) if absf(bf.y) > 0.5 else (1.0 if rng.randf() < 0.5 else -1.0)
			if rng.randf() < 0.65:
				params["target"] = team.to_world(Vector2(-58.0, sz * rng.randf_range(15.0, 30.0)))
			else:
				params["target"] = team.to_world(Vector2(bf.x + rng.randf_range(5.0, 25.0), sz * 40.0))
	else:
		var mate: Footballer = _best_header_mate()
		if mate != null:
			params["target"] = mate.pos
			params["receiver"] = mate
		else:
			params["target"] = team.to_world(Vector2(bf.x + 15.0, bf.y))
	fb.request_action("header", params)


func _best_header_mate() -> Footballer:
	var best: Footballer = null
	var bs: float = -INF
	for m: Footballer in team.active_players():
		if m == fb or m.is_goalkeeper:
			continue
		var d: float = m.pos.distance_to(fb.pos)
		if d < 5.0 or d > 22.0:
			continue
		var s: float = team.to_frame(m.pos).x - team.to_frame(fb.pos).x - engine.nearest_opponent_dist(m) * -0.8
		if s > bs:
			bs = s
			best = m
	return best


# ------------------------------------------------------------------------------ com a bola

func _think_with_ball() -> void:
	hold_since += 0.1
	if decide_t > 0.0:
		decide_t -= 0.1
		_update_carry_target()
		return
	if fb.busy():
		return
	var f: Vector2 = team.to_frame(fb.pos)
	var goal: Vector3 = team.opp_goal()
	var dgoal: float = fb.pos.distance_to(goal)
	var press_n: int = engine.count_opponents_near(fb, 3.0)
	var nearest_d: float = engine.nearest_opponent_dist(fb)
	var ment: float = clampf(team.mentality + engine.score_mentality_shift(fb.side), -1.0, 1.0)
	var noise: float = (1.15 - skill()) * 0.35
	var rng: RandomNumberGenerator = engine.rng

	# --- chute
	var shot_score: float = -1.0
	if dgoal < 35.0 and f.x > 15.0:
		var ang: float = _goal_angle(fb.pos)
		var xg: float = clampf(ang * 1.6 - dgoal * 0.012, 0.0, 0.9)
		var blockers: int = engine.count_blockers(fb.pos, goal)
		xg *= pow(0.62, blockers)
		var long_k: float = fb.a_longshot if dgoal > 20.0 else fb.a_finish
		shot_score = xg * (1.6 + long_k) + ment * 0.04 + instr("shoot_more") * 0.15
		if dgoal < 11.0:
			shot_score += 0.25
		# arriscar de média distância com espaço (o jogo real tem ~25 finalizações) — Agente 5B
		elif dgoal < 28.0 and blockers <= 1 and press_n == 0:
			shot_score += 0.12 + (fb.a_longshot - 0.5) * 0.12
	# --- passes
	var best_pass: Dictionary = _best_pass(f)
	var pass_score: float = float(best_pass.get("score", -1.0))
	# --- cruzamento
	var cross_score: float = -1.0
	if f.x > 22.0 and absf(f.y) > 12.0:
		var in_box: int = engine.count_teammates_in_box(fb.side)
		cross_score = 0.18 + in_box * 0.14 + fb.a_cross * 0.25 + instr("cross_more") * 0.2
		# encurralado na ponta: cruza mesmo marcado (bola travada vira escanteio) — Agente 5B
		if press_n > 0 and absf(f.y) > 18.0:
			cross_score += 0.15 + press_n * 0.08
		if absf(f.y) > 24.0 and f.x > 38.0:
			cross_score += 0.15
	# --- condução / drible
	var space: float = engine.space_ahead(fb, team.opp_goal())
	var carry_score: float = clampf(space / 12.0, 0.0, 1.0) * (0.35 + 0.25 * fb.a_dribble) + 0.05
	carry_score += instr("dribble_more") * 0.15
	if f.x < -25.0 and press_n > 0:
		carry_score -= 0.25
	var skill_score: float = -1.0
	if nearest_d < 3.2 and skill_cool <= 0.0 and f.x > -10.0:
		skill_score = fb.a_dribble * 0.55 + fb.skill_moves * 0.05 - 0.3 + instr("dribble_more") * 0.2
	# --- afastar (sob pressão perto do próprio gol)
	var clear_score: float = -1.0
	if f.x < -26.0 and (press_n > 0 or nearest_d < 3.0):
		# chutão de alívio sob pressão (mais cedo e mais vezes para quem tem pouca compostura) — Agente 5B
		clear_score = 0.34 + press_n * 0.14 - fb.a_composure * 0.22 + (0.1 if f.x < -38.0 else 0.0) - maxf(-team.style, 0.0) * 0.06
	# --- bola para a lateral: pressionado perto da linha no próprio campo, "bota pra fora" e recompõe (Agente 5B)
	var touch_score: float = -1.0
	if f.x < 16.0 and absf(f.y) > 14.0 and (press_n > 0 or nearest_d < 3.0):
		touch_score = 0.4 + press_n * 0.2 + (absf(f.y) - 14.0) * 0.014 - fb.a_composure * 0.2 - (f.x + 52.0) * 0.002 \
			- maxf(-team.style, 0.0) * 0.08 + (0.1 if fb.stamina < 0.35 else 0.0)
	# --- tempo/ritmo: segurar a bola um pouco antes de passar (posse lenta) se não pressionado
	var min_hold: float = lerpf(1.1, 0.15, team.tempo)
	if press_n == 0 and hold_since < min_hold and space > 6.0:
		pass_score -= 0.25
	if engine.user_requested_ball(fb.side) and best_pass.get("to") != engine.user_footballer():
		var up: Dictionary = _pass_to(engine.user_footballer(), f, false)
		if float(up.get("safety", 0.0)) > 0.35:
			best_pass = up
			pass_score = maxf(pass_score, float(up["score"])) + 0.4

	shot_score += rng.randfn(0.0, noise * 0.3)
	pass_score += rng.randfn(0.0, noise * 0.3)
	carry_score += rng.randfn(0.0, noise * 0.3)
	touch_score += rng.randfn(0.0, noise * 0.3)
	# --- encurralado perto da própria linha de fundo: manda para escanteio em vez de arriscar (Agente 5B)
	if f.x < -38.0 and absf(f.y) > 6.0 and press_n > 0 and not fb.is_goalkeeper:
		var corner_score: float = 0.4 + press_n * 0.2 - fb.a_composure * 0.25 + (absf(f.y) - 6.0) * 0.01
		if corner_score > touch_score:
			touch_score = corner_score
			if touch_score > maxf(maxf(pass_score, carry_score), maxf(skill_score, clear_score)) and touch_score > 0.25:
				var sz2: float = signf(f.y)
				fb.request_action("clear", {"target": team.to_world(Vector2(-58.0, sz2 * rng.randf_range(maxf(absf(f.y), 12.0), 30.0))),
					"power": 0.7, "loft": 0.45})
				decide_t = 0.6
				return
	var best: float = maxf(maxf(shot_score, pass_score), maxf(maxf(cross_score, carry_score), maxf(skill_score, clear_score)))
	if touch_score > best and touch_score > 0.25:
		var sz: float = signf(f.y)
		fb.request_action("clear", {"target": team.to_world(Vector2(f.x + rng.randf_range(4.0, 22.0), sz * rng.randf_range(40.0, 46.0))),
			"power": 0.8, "loft": 0.55})
		decide_t = 0.6
		return
	if best == shot_score and shot_score > 0.18:
		var aim: Vector3 = _shot_aim()
		var placed: bool = dgoal < 18.0 and rng.randf() < 0.45 + fb.a_curve * 0.3
		var p: Dictionary = {"target": aim, "power": clampf(0.55 + dgoal / 40.0 + rng.randf() * 0.2, 0.4, 0.98)}
		if placed:
			p["curve"] = signf(aim.z - fb.pos.z) * signf(float(team.attack_dir)) * -0.6
			p["power"] = 0.55
		if dgoal < 14.0 and rng.randf() < 0.07 and engine.keeper_off_line(fb.side) > 4.0:
			p["target"] = Vector3(goal.x, 1.4, rng.randf_range(-1.5, 1.5))
			fb.request_action("chip", p)
		else:
			fb.request_action("shoot", p)
		decide_t = 0.6
		return
	if best == cross_score:
		var tgt: Vector3 = _cross_target()
		fb.request_action("cross", {"target": tgt, "power": 0.7, "loft": 0.45 + rng.randf() * 0.3})
		decide_t = 0.6
		return
	if best == clear_score:
		var ct: Vector3 = team.to_world(Vector2(f.x + 40.0, clampf(f.y * 1.6 + rng.randf_range(-10.0, 10.0), -40.0, 40.0)))
		if absf(f.y) > 16.0 or rng.randf() < 0.3:
			# para a lateral: tira o perigo e dá tempo para a defesa se recompor
			var sz: float = signf(f.y) if absf(f.y) > 1.0 else (1.0 if rng.randf() < 0.5 else -1.0)
			ct = team.to_world(Vector2(f.x + rng.randf_range(12.0, 35.0), sz * rng.randf_range(37.0, 44.0)))
		fb.request_action("clear", {"target": ct, "power": 0.9, "loft": 0.7})
		decide_t = 0.6
		return
	if best == skill_score:
		var opts: Array[String] = []
		for s: String in Footballer.SKILLS:
			if int(Footballer.SKILLS[s]["stars"]) <= fb.skill_moves:
				opts.append(s)
		if not opts.is_empty():
			var sk: String = opts[rng.randi() % opts.size()]
			var opp: Footballer = engine.nearest_opponent(fb, 5.0)
			var side_sign: float = 1.0
			if opp != null:
				var right: Vector3 = fb.facing.cross(Vector3.UP)
				side_sign = -signf(right.dot(opp.pos - fb.pos))
				if side_sign == 0.0:
					side_sign = 1.0
			fb.request_action("skill:" + sk, {"side": side_sign})
			skill_cool = 2.5
			decide_t = 0.5
			return
	if best == pass_score and pass_score > 0.12:
		_execute_pass(best_pass)
		decide_t = 0.5
		return
	# conduzir
	_update_carry_target()
	decide_t = 0.25 + (1.0 - skill()) * 0.2
	fb.protecting = press_n > 0 and space < 2.0 and fb.a_strength > 0.55


func instr(key: String) -> float:
	return team.instr(fb, key)


func _update_carry_target() -> void:
	var f: Vector2 = team.to_frame(fb.pos)
	var tgt := Vector2(f.x + 10.0, f.y)
	# atalho para o gol quando perto; senão avança pelo corredor e foge do adversário mais próximo
	if f.x > 25.0:
		tgt = Vector2(minf(f.x + 8.0, 46.0), lerpf(f.y, 0.0, 0.35 if absf(f.y) < 22.0 else 0.12))
	var opp: Footballer = engine.nearest_opponent(fb, 6.0)
	if opp != null:
		var of: Vector2 = team.to_frame(opp.pos)
		var away: Vector2 = (f - of)
		if away.length() > 0.01:
			tgt += away.normalized() * 5.0
	tgt.y = clampf(tgt.y, -32.5, 32.5)
	tgt.x = clampf(tgt.x, -50.0, 50.0)
	carry_target = team.to_world(tgt)


func _goal_angle(p: Vector3) -> float:
	var g: Vector3 = team.opp_goal()
	var a := Vector2(g.x - p.x, -Consts.GOAL_WIDTH * 0.5 - p.z)
	var b := Vector2(g.x - p.x, Consts.GOAL_WIDTH * 0.5 - p.z)
	return absf(a.angle_to(b))


## Ponto de mira no gol: canto mais longe do goleiro, altura variada.
func _shot_aim() -> Vector3:
	var g: Vector3 = team.opp_goal()
	var gk: Footballer = engine.opponent_keeper(fb.side)
	var z: float = 2.6 if engine.rng.randf() < 0.5 else -2.6
	if gk != null:
		z = -signf(gk.pos.z - fb.pos.z * 0.15) * 2.7
		if absf(gk.pos.z) < 0.2:
			z = 2.7 if engine.rng.randf() < 0.5 else -2.7
	var y: float = 0.3 if engine.rng.randf() < 0.55 else engine.rng.randf_range(0.9, 2.0)
	return Vector3(g.x, y, z)


func _cross_target() -> Vector3:
	var best: Footballer = null
	var bs: float = -INF
	for m: Footballer in team.active_players():
		if m == fb or m.is_goalkeeper:
			continue
		var mf: Vector2 = team.to_frame(m.pos)
		if mf.x < 34.0 or absf(mf.y) > 14.0:
			continue
		var s: float = m.a_head + engine.nearest_opponent_dist(m) * 0.08 + randf() * 0.1
		if s > bs:
			bs = s
			best = m
	if best != null:
		var mf2: Vector2 = team.to_frame(best.pos)
		return team.to_world(Vector2(clampf(mf2.x + 1.5, 40.0, 47.0), mf2.y * 0.8))
	return team.to_world(Vector2(engine.rng.randf_range(41.0, 46.0), engine.rng.randf_range(-5.0, 5.0)))


func _best_pass(f: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var bs: float = -INF
	for m: Footballer in team.active_players():
		if m == fb or not m.on_pitch or m.down_t > 0.0:
			continue
		var opt: Dictionary = _pass_to(m, f, true)
		var s: float = float(opt.get("score", -1.0))
		if s > bs:
			bs = s
			best = opt
	return best


## Avalia um passe para o companheiro m (rasteiro, em profundidade ou lançamento).
func _pass_to(m: Footballer, f: Vector2, allow_through: bool) -> Dictionary:
	var mf: Vector2 = team.to_frame(m.pos)
	var dist: float = fb.pos.distance_to(m.pos)
	var kind: String = "pass"
	var tgt: Vector3 = m.pos + m.vel_h * clampf(dist / 14.0, 0.2, 1.2)
	var line_x: float = team.offside_line_frame()
	# offside: não passa para quem está impedido
	if mf.x > line_x + 0.2 and mf.x > f.x and mf.x > 0.0:
		return {"score": -1.0, "to": m}
	if allow_through and (m == team.runner or m.vel_h.length() > 4.5) and mf.x > f.x - 5.0:
		var lead: Vector3 = team.to_world(Vector2(1.0, 0.0)) * (7.0 + 4.0 * fb.a_vision)
		tgt = m.pos + m.vel_h * 0.9 + lead
		tgt.x = clampf(tgt.x, -50.0, 50.0)
		tgt.z = clampf(tgt.z, -32.0, 32.0)
		kind = "through"
	if m.is_goalkeeper and f.x > -20.0:
		return {"score": -1.0, "to": m}
	var safety: float = engine.lane_safety(fb.pos, tgt, fb.side, kind == "lob")
	if dist > 32.0:
		kind = "lob"
		safety = engine.landing_safety(tgt, fb.side)
	var open_d: float = engine.nearest_opponent_dist(m)
	var openness: float = clampf(open_d / 7.0, 0.0, 1.0)
	var tf: Vector2 = team.to_frame(tgt)
	var progress: float = clampf((tf.x - f.x) / 30.0, -0.6, 1.0)
	var range_ok: float = clampf(1.0 - maxf(dist - (14.0 + 22.0 * (fb.a_short if kind != "lob" else fb.a_long)), 0.0) / 15.0, 0.0, 1.0)
	var prog_w: float = 0.45 + team.style * 0.25 + team.mentality * 0.1
	var score: float = safety * (0.35 + 0.65 * openness) * range_ok * (0.42 + progress * prog_w)
	if m.is_goalkeeper:
		score *= 0.4
	if kind == "through":
		score *= 1.05 + fb.a_vision * 0.25
	# progressão pelos lados no meio-campo (o jogo real usa muito as pontas) — Agente 5B
	if absf(tf.y) > 22.0 and f.x > -25.0 and f.x < 30.0:
		score += 0.05
	if tf.x > 36.0 and absf(tf.y) < 16.0:
		score += 0.08
	if progress < -0.2 and team.style > 0.3:
		score -= 0.1
	return {"score": score, "to": m, "target": tgt, "kind": kind, "safety": safety, "dist": dist}


func _execute_pass(opt: Dictionary) -> void:
	var m: Footballer = opt.get("to") as Footballer
	if m == null:
		return
	var kind: String = str(opt.get("kind", "pass"))
	var tgt: Vector3 = opt.get("target", m.pos)
	var dist: float = fb.pos.distance_to(tgt)
	var params: Dictionary = {"target": tgt, "receiver": m, "power": clampf(dist / 35.0, 0.2, 1.0)}
	match kind:
		"through":
			params["arrive"] = 3.0
			fb.request_action("through_pass", params)
		"lob":
			params["loft"] = 0.55
			fb.request_action("lob", params)
		_:
			params["arrive"] = clampf(3.5 + dist * 0.12, 4.0, 8.0)
			fb.request_action("pass", params)
	# tabela: quem passa infiltra por um instante
	var role_g: String = Ratings.position_group(fb.role)
	if role_g != "DEF" and dist < 20.0 and engine.rng.randf() < 0.35:
		give_go_t = 1.6
		give_go_target = fb.pos + team.to_world(Vector2(12.0, 0.0))


# ============================================================================================ act (todo passo)

func act(dt: float) -> void:
	if restart_hold:
		_steer(target, false, 0.5)
		return
	if not engine.ai_can_act():
		return
	fb.jockey = false
	fb.face_target = Vector3.INF
	match mode:
		Mode.CARRY:
			if fb.has_ball:
				var d: Vector3 = carry_target - fb.pos
				d.y = 0.0
				var sp: bool = engine.space_ahead(fb, team.opp_goal()) > 8.0 and fb.stamina > 0.3
				fb.set_move_intent(d.normalized() if d.length() > 0.3 else Vector3.ZERO, sp)
			else:
				mode = Mode.POSITION
		Mode.CHASE:
			target = engine.intercept_point(fb)
			_steer(target, true, 0.0)
		Mode.PRESS:
			_act_press()
		Mode.MARK:
			_act_mark()
		Mode.RUN:
			var rt: Vector3 = target
			if team.runner == fb:
				var lx: float = team.offside_line_frame()
				var f: Vector2 = team.to_frame(fb.pos)
				var ball_played: bool = ball.intended == fb
				var tx: float = (lx + 8.0) if ball_played else minf(lx - 0.4, f.x + 6.0)
				rt = team.to_world(Vector2(clampf(tx, -50.0, 48.0), f.y * 0.85))
			_steer(rt, true, 0.0)
		Mode.GK:
			_act_gk(dt)
		Mode.SUPPORT, Mode.POSITION, Mode.IDLE:
			var si: int = team.slot_of(fb)
			var t: Vector3 = team.slot_target[si] if si >= 0 else fb.pos
			if mode == Mode.SUPPORT:
				t = _support_adjust(t)
			else:
				t = _offside_clamp(t)
			_steer(t, fb.pos.distance_to(t) > 12.0, 0.5)
			if fb.pos.distance_to(t) < 2.0:
				fb.face_target = ball.pos
		_:
			pass


func _steer(t: Vector3, urgent: bool, slack: float) -> void:
	var d: Vector3 = t - fb.pos
	d.y = 0.0
	var dist: float = d.length()
	if dist < 0.35 + slack:
		fb.set_move_intent(Vector3.ZERO, false)
		return
	var k: float = clampf(dist / 3.0, 0.3, 1.0)
	fb.set_move_intent(d / dist * k, urgent and dist > 2.0 or dist > 9.0)


func _offside_clamp(t: Vector3) -> Vector3:
	if not team.in_possession:
		return t
	var lx: float = team.offside_line_frame()
	var tf: Vector2 = team.to_frame(t)
	var bf: Vector2 = team.to_frame(ball.pos)
	if tf.x > maxf(lx, bf.x) - 0.5 and tf.x > 0.0:
		tf.x = maxf(lx, bf.x) - 0.8
		return team.to_world(tf)
	return t


## Apoio: aproxima-se do condutor criando linha de passe (8–16 m), sem ficar impedido.
func _support_adjust(t: Vector3) -> Vector3:
	var carrier: Footballer = ball.carrier as Footballer
	if carrier != null and carrier.side == fb.side and carrier != fb:
		var d: float = fb.pos.distance_to(carrier.pos)
		var near_rank: bool = d < 22.0
		if near_rank:
			var to_c: Vector3 = carrier.pos - t
			to_c.y = 0.0
			var dl: float = to_c.length()
			if dl > 16.0:
				t += to_c / dl * (dl - 15.0) * 0.6
			# afasta da linha de um adversário que bloqueia o passe
			var blk: Footballer = engine.lane_blocker(carrier.pos, t, fb.side)
			if blk != null:
				var perp: Vector3 = (t - carrier.pos).cross(Vector3.UP).normalized()
				var sgn: float = signf(perp.dot(t - blk.pos))
				if sgn == 0.0:
					sgn = 1.0
				t += perp * sgn * 3.5
	return _offside_clamp(t)


func _act_press() -> void:
	var c: Footballer = ball.carrier as Footballer
	if c == null or c.side == fb.side:
		mode = Mode.POSITION
		return
	var goal: Vector3 = team.own_goal()
	var to_goal: Vector3 = (goal - c.pos)
	to_goal.y = 0.0
	to_goal = to_goal.normalized()
	var primary: bool = team.pressers.size() > 0 and team.pressers[0] == fb
	var dist: float = fb.pos.distance_to(c.pos)
	var contain: float = 1.6 if primary else 3.5
	var cf: Vector2 = team.to_frame(c.pos)
	var press_zone: float = lerpf(-30.0, 25.0, team.press)
	if primary and cf.x > -press_zone and team.press < 0.4:
		contain = 4.0
	var spot: Vector3 = c.pos + to_goal * contain + c.vel_h * 0.25
	fb.face_target = c.pos
	fb.jockey = dist < 5.0
	_steer(spot, dist > 4.0, 0.0)
	# desarme
	if primary and dist < 1.7 and fb.tackle_cool <= 0.0 and fb.stun_t <= 0.0 and not fb.busy():
		var front: float = (c.pos - fb.pos).normalized().dot(fb.facing)
		var chance: float = (0.05 + 0.12 * fb.a_tackle) * (0.55 + skill() * 0.6)
		if cf.x < -36.0 and absf(cf.y) < 20.0:
			chance *= 0.45   # na própria área: contém mais, dá menos bote
		elif absf(cf.y) > 26.0:
			chance *= 1.6    # ponta encurralado na lateral: o marcador dá o bote (bola para fora)
		if front > 0.3 and engine.rng.randf() < chance:
			# amarelado evita carrinho e dá menos bote (segundo amarelo era comum demais) — Agente 5B
			if fb.yellow_cards > 0 and engine.rng.randf() < 0.4:
				return
			if engine.rng.randf() < 0.1 + fb.a_slide * 0.1 and cf.x > -30.0 and fb.yellow_cards == 0:
				fb.request_action("slide", {"dir": (c.pos - fb.pos)})
			else:
				fb.request_action("tackle", {"target": c})
		elif engine.rng.randf() < 0.012 * fb.a_strength and absf(front) < 0.5:
			fb.request_action("shoulder", {"target": c})


func _act_mark() -> void:
	var o: Footballer = team.mark_of.get(fb, null) as Footballer
	if o == null or not o.on_pitch:
		mode = Mode.POSITION
		return
	var goal: Vector3 = team.own_goal()
	var dir: Vector3 = goal - o.pos
	dir.y = 0.0
	dir = dir.normalized()
	var tightness: float = lerpf(3.0, 1.4, fb.a_mark)
	var spot: Vector3 = o.pos + dir * tightness
	# mistura com a posição da linha (não se perde da formação)
	var si: int = team.slot_of(fb)
	if si >= 0:
		var anchor: Vector3 = team.slot_target[si]
		spot = spot.lerp(anchor, 0.25)
		# zagueiros mantêm a linha (armadilha de impedimento)
		if Ratings.position_group(fb.role) == "DEF":
			var sf: Vector2 = team.to_frame(spot)
			sf.x = maxf(sf.x, team.def_line_x - 1.0) if team.offside_trap else sf.x
			spot = team.to_world(sf)
	fb.face_target = ball.pos
	_steer(spot, fb.pos.distance_to(spot) > 5.0, 0.2)
	# interceptação de passe
	if ball.is_free() and ball.intended == o and fb.pos.distance_to(ball.pos) < 6.0:
		mode = Mode.CHASE


# ============================================================================================ goleiro

func _think_gk() -> void:
	mode = Mode.GK


func _act_gk(dt: float) -> void:
	var gk: Footballer = fb
	var goal: Vector3 = team.own_goal()
	var gsign: float = signf(goal.x)
	if gk.holding_ball:
		gk.hold_t += 0.0
		if gk.hold_t > 1.6 + (1.0 - team.tempo) * 1.0 and not gk.busy():
			_gk_distribute()
		else:
			var spot: Vector3 = goal + Vector3(-gsign * 9.0, 0, gk.pos.z * 0.5)
			_steer(spot, false, 0.5)
		return
	if gk.busy():
		return
	# --- defesa: bola indo para o gol
	var shot: bool = engine.shot_incoming(fb.side)
	if shot and ball.is_free():
		var plane: float = gk.pos.x
		var c: Vector4 = ball.cross_plane_x(plane)
		if c.w < 0.0:
			c = ball.cross_plane_x(goal.x)
		if c.w >= 0.0:
			if gk_react_t < 0.0 or gk_shot_id != engine.shot_id:
				gk_shot_id = engine.shot_id
				gk_react_t = engine.gk_reaction_time(gk)
			gk_react_t -= dt
			if gk_react_t <= 0.0:
				var tgt := Vector3(c.x, c.y, c.z)
				var lat: float = absf(tgt.z - gk.pos.z)
				if lat < 0.45 and tgt.y < 1.9:
					gk.request_action("gk_catch", {"time": c.w})
				else:
					gk.request_action("gk_dive", {"target": tgt, "time": c.w})
				gk_react_t = 99.0
			else:
				# acompanha a bola enquanto reage
				_steer(Vector3(gk.pos.x, 0, clampf(c.z, -3.0, 3.0)), false, 0.1)
			return
	gk_react_t = -1.0
	var bf: Vector2 = team.to_frame(ball.pos)
	# --- cruzamento: bola alta caindo na pequena/grande área
	if ball.is_free() and ball.pos.y > 1.5:
		var lp: Vector4 = ball.landing_point()
		var lf: Vector2 = team.to_frame(Vector3(lp.x, 0, lp.z))
		if lf.x < -41.0 and absf(lf.y) < 12.0 and lp.w > 0.35:
			var claim_t: float = gk.pos.distance_to(Vector3(lp.x, 0, lp.z)) / gk.max_speed()
			if claim_t < lp.w + 0.2:
				var meet: Vector3 = ball.predicted_at(maxf(lp.w - 0.25, 0.0))
				_steer(Vector3(meet.x, 0, meet.z), true, 0.0)
				var dh: float = Vector2(meet.x - gk.pos.x, meet.z - gk.pos.z).length()
				if dh < 1.2 and lp.w < 0.55:
					var crowded: int = engine.count_opponents_near(gk, 2.2)
					var punch: bool = crowded >= 2 or (crowded == 1 and engine.rng.randf() < 0.5 - gk.gk_handling * 0.3)
					gk.request_action("gk_punch" if punch else "gk_catch", {"time": maxf(lp.w - 0.25, 0.12)})
				return
	# --- bola solta perto: sai para pegar
	if ball.is_free() and team.chaser == gk:
		_steer(engine.intercept_point(gk), true, 0.0)
		return
	# --- saída do gol contra atacante sozinho
	var carrier: Footballer = ball.carrier as Footballer
	if carrier != null and carrier.side != fb.side:
		var cf: Vector2 = team.to_frame(carrier.pos)
		if cf.x < -36.0 and absf(cf.y) < 16.0:
			var rush: float = (0.4 + 0.4 * gk.gk_pos) * gk.trait_mod("gk_rush")
			var dgk: float = gk.pos.distance_to(carrier.pos)
			if engine.defenders_between(fb.side, carrier.pos) == 0 and rush > 0.3:
				_steer(carrier.pos + (goal - carrier.pos).normalized() * 1.2, true, 0.0)
				if dgk < 2.2 and not gk.busy() and engine.rng.randf() < 0.25:
					gk.request_action("gk_dive", {"target": ball.pos + Vector3(0, 0.2, 0), "time": 0.25})
				return
	# --- posicionamento no ângulo
	var bp := Vector3(ball.pos.x, 0, ball.pos.z)
	var to_ball: Vector3 = bp - goal
	var dball: float = to_ball.length()
	var depth: float = clampf(1.0 + dball * 0.06, 0.8, 4.5) * (0.7 + 0.5 * gk.gk_pos)
	if bf.x > 0.0:
		depth = clampf(depth + (bf.x) * 0.2 * team.line, 3.0, 14.0)
	var spot2: Vector3 = goal + to_ball.normalized() * depth if dball > 0.5 else goal + Vector3(-gsign * 1.0, 0, 0)
	spot2.z = clampf(spot2.z, -Consts.GOAL_WIDTH * 0.5 - 0.5, Consts.GOAL_WIDTH * 0.5 + 0.5) if depth < 5.0 else spot2.z
	fb.face_target = ball.pos
	_steer(spot2, false, 0.15)


func _gk_distribute() -> void:
	var gk: Footballer = fb
	var best: Footballer = null
	var bs: float = -INF
	var short_ok: bool = engine.rng.randf() < 0.55 - team.style * 0.25
	for m: Footballer in team.active_players():
		if m == gk:
			continue
		var d: float = gk.pos.distance_to(m.pos)
		var open_d: float = engine.nearest_opponent_dist(m)
		var s: float = open_d * 0.3 - absf(d - 20.0) * 0.05
		# reposição curta com a mão só às vezes: muitas vezes o goleiro chuta longo (disputa no meio) — Agente 5B
		if d < 32.0 and open_d > 7.0 and s > bs and team.style < 0.6 and short_ok:
			bs = s
			best = m
	if best != null:
		gk.request_action("gk_throw", {"target": best.pos + best.vel_h * 0.5, "receiver": best, "power": 0.6})
	else:
		var f: Vector2 = team.to_frame(gk.pos)
		var tgt: Vector3 = team.to_world(Vector2(f.x + 55.0 + engine.rng.randf() * 10.0, engine.rng.randf_range(-18.0, 18.0)))
		var fwd: Footballer = engine.most_advanced(fb.side)
		if fwd != null:
			tgt = fwd.pos + team.to_world(Vector2(4.0, 0.0))
		gk.request_action("gk_kick", {"target": tgt, "receiver": fwd, "power": 0.9, "loft": 0.65})
