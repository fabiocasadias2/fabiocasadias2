class_name MatchOfficials
extends Node3D
## Árbitro + 2 assistentes (Agente 5). O árbitro acompanha o lance em diagonal (a ~15 m da bola), apita (via
## MatchEngine/AudioManager) e faz os gestos do Animador (ref_whistle, ref_card, ref_advantage, ref_corner,
## ref_penalty, ref_free_kick). Os assistentes correm na lateral acompanhando o penúltimo defensor da sua metade e
## levantam a bandeira (ref_corner = braço erguido) no impedimento. Visual opcional (CharacterFactory.referee).

class Official extends RefCounted:
	var node: Node3D
	var avatar: PlayerAvatar
	var anim: PlayerAnimator
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var target: Vector3 = Vector3.ZERO
	var face: Vector3 = Vector3(0, 0, 1)
	var max_speed: float = 6.5
	var gesture_t: float = 0.0


var engine: Node = null
var referee := Official.new()
var assistants: Array[Official] = []
var _card_target: Footballer = null
var _card_color: String = ""
var _card_t: float = -1.0


func setup(p_engine: Node, visual: bool) -> void:
	engine = p_engine
	name = "Officials"
	assistants = [Official.new(), Official.new()]
	assistants[0].max_speed = 7.0
	assistants[1].max_speed = 7.0
	referee.pos = Vector3(-6, 0, 8)
	assistants[0].pos = Vector3(-25, 0, Consts.HALF_WIDTH + 1.2)
	assistants[1].pos = Vector3(25, 0, -Consts.HALF_WIDTH - 1.2)
	for o: Official in [referee] + assistants:
		o.node = Node3D.new()
		add_child(o.node)
		o.target = o.pos
		if visual:
			o.avatar = CharacterFactory.referee(1)
			o.node.add_child(o.avatar)
			o.anim = PlayerAnimator.new()
			o.node.add_child(o.anim)
			o.anim.setup(o.avatar)
		o.node.global_position = o.pos


func reset_positions(kickoff: bool) -> void:
	if kickoff:
		referee.pos = Vector3(-4, 0, 6)
		referee.vel = Vector3.ZERO


func gesture(action: String, params: Dictionary = {}) -> void:
	if referee.anim:
		referee.anim.play(action, params)
	referee.gesture_t = PlayerAnimator.action_duration(action)


func flag_offside(at: Vector3) -> void:
	var a: Official = assistants[0] if at.z > 0.0 else assistants[1]
	if a.anim:
		a.anim.play("ref_corner", {})
	a.gesture_t = 1.8


func show_card(fb: Footballer, color: String) -> void:
	_card_target = fb
	_card_color = color
	_card_t = 0.0


func step(dt: float, ball_pos: Vector3, state: String) -> void:
	# árbitro: diagonal esquerda clássica, ~14 m da bola, longe do caminho da bola
	var tgt: Vector3 = ball_pos + Vector3(-9.0 * signf(ball_pos.x + 0.01), 0, 9.0 * (1.0 if ball_pos.z < 0.0 else -1.0)) * 0.9
	if _card_t >= 0.0 and _card_target != null:
		_card_t += dt
		tgt = _card_target.pos + (referee.pos - _card_target.pos).normalized() * 2.2
		if _card_t > 0.6 and _card_t - dt <= 0.6:
			gesture("ref_card", {"color": _card_color})
		if _card_t > 3.0:
			_card_t = -1.0
	if state == "PENALTY":
		tgt = ball_pos + Vector3(-signf(ball_pos.x) * 4.0, 0, 6.0)
	tgt.x = clampf(tgt.x, -Consts.HALF_LENGTH + 2.0, Consts.HALF_LENGTH - 2.0)
	tgt.z = clampf(tgt.z, -Consts.HALF_WIDTH + 1.0, Consts.HALF_WIDTH - 1.0)
	referee.target = tgt
	_move(referee, dt, ball_pos)
	# assistentes: um em cada metade, em lados opostos
	var line_r: float = engine.second_last_defender_x(1) if engine else 30.0
	var line_l: float = engine.second_last_defender_x(-1) if engine else -30.0
	assistants[0].target = Vector3(clampf(maxf(line_r, ball_pos.x), 0.0, Consts.HALF_LENGTH), 0, Consts.HALF_WIDTH + 1.2)
	assistants[1].target = Vector3(clampf(minf(line_l, ball_pos.x), -Consts.HALF_LENGTH, 0.0), 0, -Consts.HALF_WIDTH - 1.2)
	for a: Official in assistants:
		_move(a, dt, ball_pos)


func _move(o: Official, dt: float, look: Vector3) -> void:
	var d: Vector3 = o.target - o.pos
	d.y = 0.0
	var dist: float = d.length()
	var want: Vector3 = Vector3.ZERO
	if dist > 0.8:
		want = d / dist * minf(o.max_speed, dist * 1.2)
	o.vel = o.vel.move_toward(want, 5.0 * dt)
	o.pos += o.vel * dt
	var f: Vector3 = Vector3(look.x - o.pos.x, 0, look.z - o.pos.z)
	if f.length() > 0.5:
		o.face = o.face.slerp(f.normalized(), clampf(dt * 4.0, 0.0, 1.0)).normalized()
	o.node.global_position = o.pos
	o.node.rotation = Vector3(0, atan2(-o.face.x, -o.face.z), 0)
	if o.anim:
		o.anim.set_locomotion(o.node.global_basis.inverse() * o.vel, o.vel.length() > 5.5, false)
		o.anim.look_at_target(look)
	if o.gesture_t > 0.0:
		o.gesture_t -= dt


func set_lod_for_camera(cam_pos: Vector3) -> void:
	for o: Official in [referee] + assistants:
		if o.anim:
			o.anim.set_detail_for_distance(cam_pos.distance_to(o.pos))
