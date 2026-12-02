class_name MatchBot
extends Node
## "Jogador humano" automático para testes/capturas (Agente 5): dirige o jogador do usuário SOMENTE pelas
## entradas virtuais do InputHub (set_virtual_move/press_virtual/release_virtual), como o HUD de toque faria.
## Conduz para o gol, passa, dribla, chuta carregando a barra, desarma, troca de jogador e comemora.
## Ativado com `--bot` (DevTools) ou adicionando o nó como filho do MatchEngine.

var engine: MatchEngine = null
var _hold: Dictionary = {}       # ação -> segundos restantes pressionada
var _cool: Dictionary = {}       # ação -> espera depois de soltar (o InputHub precisa ver o "soltou")
var _t: float = 0.0
var _next_decision: float = 0.0
var rng := RandomNumberGenerator.new()
var actions_done: Dictionary = {}


func _ready() -> void:
	engine = get_parent() as MatchEngine
	rng.seed = 77
	process_physics_priority = -2000


func _press(a: String, secs: float) -> void:
	if _cool.has(a) or _hold.has(a):
		return
	InputHub.press_virtual(a)
	_hold[a] = secs
	actions_done[a] = int(actions_done.get(a, 0)) + 1


func _physics_process(dt: float) -> void:
	if engine == null or engine.human == null:
		return
	_t += dt
	for a: String in _cool.keys():
		_cool[a] = float(_cool[a]) - dt
		if float(_cool[a]) <= 0.0:
			_cool.erase(a)
	for a: String in _hold.keys():
		_hold[a] = float(_hold[a]) - dt
		if float(_hold[a]) <= 0.0:
			InputHub.release_virtual(a)
			_hold.erase(a)
			_cool[a] = 0.12
	var h: HumanController = engine.human
	var fb: Footballer = h.active
	if fb == null or not h.enabled:
		InputHub.set_virtual_move(Vector2.ZERO)
		return
	var st: String = engine.rules.state
	if st == "GOAL_CELEBRATION":
		if _t > _next_decision:
			_press(["pass", "shoot", "through_pass", "lob_pass"][rng.randi() % 4], 0.1)
			_next_decision = _t + 3.0
		return
	if st == "PRE_MATCH":
		_press("pass", 0.1)
		return
	var target: Vector3
	var ball: Ball = engine.ball
	if st in MatchRules.RESTARTS or st == "PENALTY_SHOOTOUT":
		if engine.rules.human_restart and engine.rules.restart_taker == fb and engine.rules.restart_ready_t > 0.6 and not _hold.has("pass") and not _hold.has("shoot"):
			if engine.rules.restart_kind in ["PENALTY", "SHOOTOUT_KICK", "FREE_KICK"] and h.aiming:
				_set_move_world(Vector3(0, 0, 1) if rng.randf() < 0.5 else Vector3(0, 0, -1), 0.6)
				_press("shoot", 0.55)
			else:
				_set_move_world(Vector3.ZERO, 0.0)
				_press("pass", 0.15)
		elif fb.is_goalkeeper and engine.rules.restart_kind in ["PENALTY", "SHOOTOUT_KICK"] and engine.rules.restart_executed:
			_press("gk_dive", 0.1)
		return
	var goal: Vector3 = Consts.goal_center(engine.attack_dir(fb.side))
	if fb.is_goalkeeper and not fb.has_ball:
		if fb.holding_ball and _t > _next_decision:
			_press("pass", 0.2)
			_next_decision = _t + 2.0
		elif engine.shot_incoming(fb.side) and not fb.busy():
			_press("gk_dive", 0.1)
		_set_move_world(Vector3(ball.pos.x - fb.pos.x, 0, ball.pos.z - fb.pos.z).normalized() * 0.2, 0.2)
		return
	if fb.has_ball:
		var d: float = fb.pos.distance_to(goal)
		target = goal - fb.pos
		_set_move_world(target, 1.0)
		if not _hold.has("sprint") and d > 25.0:
			_press("sprint", 0.8)
		if _t > _next_decision:
			var r: float = rng.randf()
			if d < 24.0:
				_press("shoot", 0.25 + rng.randf() * 0.5)
			elif r < 0.25:
				_press("pass", 0.15)
			elif r < 0.35:
				_press("through_pass", 0.2)
			elif r < 0.45 and engine.nearest_opponent_dist(fb) < 4.0:
				InputHub.set_skill_gesture(InputHub.SKILL_GESTURES[rng.randi() % InputHub.SKILL_GESTURES.size()])
				_press("skill", 0.1)
			elif r < 0.5:
				_press("lob_pass", 0.3)
			_next_decision = _t + 0.8 + rng.randf() * 1.2
		return
	# sem a bola: vai na bola / pressiona
	var tp: Vector3 = engine.intercept_point(fb)
	_set_move_world(tp - fb.pos, 1.0)
	var c: Footballer = ball.carrier as Footballer
	if c != null and c.side != fb.side and fb.pos.distance_to(c.pos) < 2.0 and _t > _next_decision:
		_press("tackle" if rng.randf() < 0.8 else "slide_tackle", 0.1)
		_next_decision = _t + 1.0
	if c != null and c.side == fb.side and _t > _next_decision and engine.control_mode == "single_player":
		_press("call_pass", 0.1)
		_next_decision = _t + 3.0
	if engine.control_mode == "team" and _t > _next_decision and c != null and c.side != fb.side and fb.pos.distance_to(c.pos) > 15.0:
		_press("switch_player", 0.1)
		_next_decision = _t + 1.5


## Converte uma direção do mundo para o eixo do analógico relativo à câmera.
func _set_move_world(w: Vector3, mag: float) -> void:
	w.y = 0.0
	if w.length() < 0.05 or mag <= 0.0:
		InputHub.set_virtual_move(Vector2.ZERO)
		return
	var b: Basis = engine.human._cam_basis()
	var fwd: Vector3 = -b.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP)
	var n: Vector3 = w.normalized()
	InputHub.set_virtual_move(Vector2(n.dot(right), n.dot(fwd)) * mag)


func _exit_tree() -> void:
	InputHub.release_all_virtual()
