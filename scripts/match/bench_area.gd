class_name BenchArea
extends Node3D
## Bancos de reservas e técnicos (Agente 5). Reservas sentados (bench_sit) no banco do StadiumBuilder
## (x = ∓9, z = −(34 + 3,6)), técnico de terno na área técnica com reações do Animador:
## gol a favor → bench_celebrate; gol contra → bench_lament; chance perdida → coach_gesture; falta/cartão →
## coach_point; substituição → applaud/handshake. Também expõe `react(side, kind)` para a Carreira de Técnico.

const MAX_SEATED := 7

var engine: Node = null
var coaches: Dictionary = {}           # side -> {avatar, anim, node, base, t}
var seated: Dictionary = {"home": [], "away": []}   # side -> Array[{node, avatar, anim, pid}]
var _cool: Dictionary = {"home": 0.0, "away": 0.0}


static func bench_center(side: String) -> Vector3:
	return Vector3(-9.0 if side == "home" else 9.0, 0.0, -(Consts.HALF_WIDTH + 3.6))


func setup(p_engine: Node, has_benches: bool) -> void:
	engine = p_engine
	name = "Benches"
	for side: String in ["home", "away"]:
		var team: Dictionary = GameData.get_team(str(engine.config.get(side + "_team_id", "")))
		var c: Dictionary = team.get("colors", {})
		var tie: String = str(c.get("primary", "#8a1020"))
		var app: Dictionary = AppearanceIds.default_appearance()
		var seed_rng: RandomNumberGenerator = RngUtil.make("coach-" + str(engine.config.get(side + "_team_id", side)))
		app["skin_tone"] = seed_rng.randi_range(0, 9)
		app["hair_style"] = ["careca", "raspado", "militar", "topete", "ondulado_medio"][seed_rng.randi_range(0, 4)]
		app["beard"] = ["nenhuma", "barba_curta", "rala", "contorno"][seed_rng.randi_range(0, 3)]
		app["age"] = float(seed_rng.randi_range(42, 62))
		var av: PlayerAvatar = CharacterFactory.coach(app, tie, 1)
		var node := Node3D.new()
		node.name = "Coach_" + side
		add_child(node)
		node.add_child(av)
		var an := PlayerAnimator.new()
		node.add_child(an)
		an.setup(av)
		var base: Vector3 = bench_center(side) + Vector3(0.0 if side == "home" else 0.0, 0, 2.4)
		base.x += 3.5 if side == "home" else -3.5
		node.global_position = base
		node.rotation.y = PI  # olha para +Z (campo)
		coaches[side] = {"node": node, "avatar": av, "anim": an, "base": base, "t": 0.0, "target": base}
		if has_benches:
			_seat_reserves(side)


func _seat_reserves(side: String) -> void:
	var team: TeamAI = engine.teams[side]
	var c: Vector3 = bench_center(side)
	var k: int = 0
	for d: Dictionary in team.bench:
		if k >= MAX_SEATED:
			break
		var av := PlayerAvatar.new()
		var kit: Dictionary = engine.kit_for(side, d, str(d.get("position", "")) == "GOL")
		var app: Dictionary = (d.get("appearance", {}) as Dictionary).duplicate()
		app["age"] = float(d.get("age", 24))
		av.build(app, kit, 2)
		var node := Node3D.new()
		add_child(node)
		node.add_child(av)
		var an := PlayerAnimator.new()
		node.add_child(an)
		an.setup(av)
		an.set_update_rate(6.0)
		an.play("bench_sit", {})
		# sentado parado não custa nada: o animador só roda durante as reações
		an.advance(0.6)
		an.manual_update = true
		node.global_position = c + Vector3(-2.8 + (k + 1) * 0.7, 0.0, 0.95)
		node.rotation.y = PI
		(seated[side] as Array).append({"node": node, "avatar": av, "anim": an, "pid": str(d.get("id", ""))})
		k += 1


## Remove do banco o reserva que entrou em campo (o outro jogador fica de pé ao lado do banco).
func on_substitution(side: String, in_pid: String) -> void:
	for e: Dictionary in seated.get(side, []):
		if str(e["pid"]) == in_pid:
			(e["node"] as Node3D).visible = false
	react(side, "sub")


## kind: goal_for, goal_against, chance, foul, card, sub, half_time
func react(side: String, kind: String) -> void:
	if not coaches.has(side):
		return
	var co: Dictionary = coaches[side]
	var an: PlayerAnimator = co["anim"]
	match kind:
		"goal_for":
			an.play("bench_celebrate", {})
			_seated_react(side, "bench_celebrate")
		"goal_against":
			an.play("bench_lament", {})
			_seated_react(side, "bench_lament")
		"chance":
			an.play("coach_gesture", {"loops": 1})
		"foul", "card":
			an.play("coach_point", {})
		"sub":
			an.play("applaud", {"loops": 3})
		"half_time":
			an.play("coach_gesture", {"loops": 2})
	_cool[side] = 3.0


func _seated_react(side: String, action: String) -> void:
	for e: Dictionary in seated.get(side, []):
		var a: PlayerAnimator = e["anim"]
		a.manual_update = false
		a.play(action, {})
		e["react_t"] = PlayerAnimator.action_duration(action) + 0.6


func step(dt: float, ball_pos: Vector3) -> void:
	for side2: String in seated:
		for e: Dictionary in seated[side2]:
			if float(e.get("react_t", 0.0)) > 0.0:
				e["react_t"] = float(e["react_t"]) - dt
				if float(e["react_t"]) <= 0.0:
					var a: PlayerAnimator = e["anim"]
					a.play("bench_sit", {})
					a.advance(0.6)
					a.manual_update = true
	for side: String in coaches:
		var co: Dictionary = coaches[side]
		var node: Node3D = co["node"]
		var an: PlayerAnimator = co["anim"]
		_cool[side] = float(_cool[side]) - dt
		# anda na área técnica acompanhando a bola
		var base: Vector3 = co["base"]
		var tgt := Vector3(clampf(base.x + ball_pos.x * 0.06, base.x - 2.5, base.x + 2.5), 0, base.z)
		var p: Vector3 = node.global_position
		var d: Vector3 = tgt - p
		var v := Vector3.ZERO
		if d.length() > 0.3 and not an.is_playing():
			v = d.normalized() * 1.1
		node.global_position = p + v * dt
		an.set_locomotion(node.global_basis.inverse() * v, false, false)
		an.look_at_target(ball_pos)
		# instrução de vez em quando
		if _cool[side] < -6.0 and absf(ball_pos.x) < 30.0:
			an.play("coach_point" if engine.rng.randf() < 0.5 else "coach_gesture", {"loops": 1})
			_cool[side] = 0.0
