class_name CameraRig
extends Node3D
## Câmera PROVISÓRIA da partida (Agente 5) — o Agente 6 substitui este arquivo mantendo a interface do contrato
## (ARQUITETURA seção 7): set_target(f: Footballer), set_mode(m), shake(intensity), play_cinematic(points, duration),
## + o que o motor usa: setup(engine), camera_position(), control_basis() (base horizontal usada para o controle
## relativo à câmera), get_camera().
## Modos: "tv" (transmissão lateral), "terceira_pessoa", "atras_do_jogador", "primeira_pessoa" (get_head_transform +
## guinada/arfagem pelo InputHub.look com olhar assistido para a bola), "aerea", "dinamica", "goleiro" (automático
## quando o usuário é goleiro: atrás do gol olhando a bola), "replay" e "cinematic".

const MODES: Array[String] = ["primeira_pessoa", "terceira_pessoa", "tv", "atras_do_jogador", "aerea", "dinamica"]

var engine: Node = null
var cam: Camera3D
var mode: String = "tv"
var target: Footballer = null
var _pos: Vector3 = Vector3(0, 20, 40)
var _look: Vector3 = Vector3.ZERO
var _yaw: float = 0.0
var _pitch: float = -0.08
var _look_idle: float = 0.0
var _shake: float = 0.0
var _cine_points: Array = []
var _cine_t: float = 0.0
var _cine_dur: float = 0.0
var _hidden_avatar: Node3D = null
var _head_y: float = 1.65


func setup(e: Node) -> void:
	engine = e
	name = "CameraRig"
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.near = 0.06
	cam.far = 900.0
	add_child(cam)
	cam.current = true
	set_mode(str(Settings.camera.get("mode", "tv")))
	Settings.changed.connect(_on_settings)
	process_priority = 100


func _on_settings(section: String, key: String) -> void:
	if section == "camera" and (key == "mode" or key == ""):
		set_mode(str(Settings.camera.get("mode", "tv")))


func get_camera() -> Camera3D:
	return cam


func set_target(f: Footballer) -> void:
	if target == f:
		return
	_restore_avatar()
	target = f
	if f != null:
		_yaw = atan2(-f.facing.x, -f.facing.z)
	_apply_visibility()


func set_mode(m: String) -> void:
	_restore_avatar()
	mode = m if m in MODES or m in ["goleiro", "replay", "cinematic"] else "tv"
	_apply_visibility()


func cycle_mode() -> void:
	var i: int = MODES.find(mode)
	set_mode(MODES[(i + 1) % MODES.size()])


func shake(intensity: float) -> void:
	_shake = maxf(_shake, clampf(intensity, 0.0, 1.0))


## points: Array de Vector3 (posições) ou de {pos, look}. A câmera percorre em `duration` s.
func play_cinematic(points: Array, duration: float) -> void:
	_cine_points = points
	_cine_t = 0.0
	_cine_dur = maxf(duration, 0.1)
	set_mode("cinematic")


func camera_position() -> Vector3:
	return cam.global_position if cam else _pos


## Base horizontal para o controle relativo à câmera (-Z = "para cima" no analógico).
func control_basis() -> Basis:
	var f: Vector3 = -cam.global_basis.z if cam else Vector3(0, 0, -1)
	f.y = 0.0
	if f.length() < 0.05:
		f = Vector3(0, 0, -1)
	f = f.normalized()
	return Basis(Vector3.UP, atan2(-f.x, -f.z))


func _apply_visibility() -> void:
	pass


func _restore_avatar() -> void:
	if _hidden_avatar != null and is_instance_valid(_hidden_avatar):
		_hidden_avatar.visible = true
	_hidden_avatar = null


func _process(delta: float) -> void:
	if engine == null or cam == null:
		return
	if InputHub.just_pressed("camera_toggle") and mode in MODES:
		cycle_mode()
	var ball: Ball = engine.get("ball")
	var bp: Vector3 = ball.pos if ball else Vector3.ZERO
	var fov: float = float(Settings.camera.get("fov", 75.0))
	var m: String = mode
	var replay_on: bool = engine.get("replay") != null and engine.replay.playing
	var celeb: Footballer = engine.celebration_focus() if engine.has_method("celebration_focus") else null
	if replay_on:
		m = "replay"
	elif celeb != null:
		m = "comemoracao"
	elif target != null and target.is_goalkeeper and target.on_pitch and mode != "tv" and mode != "aerea":
		m = "goleiro"
	elif target == null or not is_instance_valid(target) or not target.on_pitch:
		if m in ["primeira_pessoa", "terceira_pessoa", "atras_do_jogador"]:
			m = "tv"
	# esconde o corpo do alvo só enquanto a câmera está de fato na cabeça dele
	if m == "primeira_pessoa" and _hidden_avatar == null and target != null and target.avatar != null:
		target.avatar.visible = false
		_hidden_avatar = target.avatar
	elif m != "primeira_pessoa" and _hidden_avatar != null:
		_restore_avatar()
	var k: float = clampf(delta * 4.0, 0.0, 1.0)
	match m:
		"tv":
			var want := Vector3(clampf(bp.x * 0.7, -30.0, 30.0), 16.5, 42.5)
			_pos = _pos.lerp(want, clampf(delta * 2.0, 0.0, 1.0))
			_look = _look.lerp(Vector3(bp.x, 0.0, bp.z * 0.7), k)
			_place_cam(_pos, _look, minf(fov, 46.0))
		"dinamica":
			var want2 := Vector3(clampf(bp.x * 0.8, -40.0, 40.0), 12.0, clampf(bp.z * 0.5 + 26.0, 14.0, 38.0))
			_pos = _pos.lerp(want2, clampf(delta * 2.5, 0.0, 1.0))
			_look = _look.lerp(bp, k)
			_place_cam(_pos, _look, minf(fov, 55.0))
		"aerea":
			var want3 := Vector3(bp.x * 0.9, 55.0, bp.z * 0.7 + 18.0)
			_pos = _pos.lerp(want3, clampf(delta * 2.0, 0.0, 1.0))
			_look = _look.lerp(bp, k)
			_place_cam(_pos, _look, minf(fov, 55.0))
		"terceira_pessoa", "atras_do_jogador":
			_update_yaw(delta, m == "terceira_pessoa")
			var dist: float = float(Settings.camera.get("distance", 6.0))
			var h: float = 2.6 + float(Settings.camera.get("height_offset", 0.0))
			if m == "atras_do_jogador":
				dist *= 0.7
				h = 2.0
			var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
			var tp: Vector3 = target.pos
			var want4: Vector3 = tp - fwd * dist + Vector3(0, h, 0)
			_pos = _pos.lerp(want4, clampf(delta * 6.0, 0.0, 1.0))
			_look = _look.lerp(tp + fwd * 6.0 + Vector3(0, 1.0, 0), clampf(delta * 6.0, 0.0, 1.0))
			_place_cam(_pos, _look, fov)
		"primeira_pessoa":
			_update_yaw(delta, true)
			var ht: Transform3D = target.get_head_transform()
			var bob: float = float(Settings.camera.get("head_bob", 0.3))
			if bool(Settings.camera.get("anti_nausea", true)):
				bob *= 0.3
			_head_y = lerpf(_head_y, ht.origin.y, clampf(delta * (3.0 + bob * 20.0), 0.0, 1.0))
			var fwd2 := Vector3(-sin(_yaw), 0, -cos(_yaw))
			var p: Vector3 = Vector3(ht.origin.x, _head_y, ht.origin.z) + fwd2 * 0.12
			_pos = p
			var look_dir: Vector3 = fwd2 * cos(_pitch) + Vector3(0, sin(_pitch), 0)
			_place_cam(p, p + look_dir, fov)
		"goleiro":
			var gk: Footballer = target
			var goal_x: float = signf(gk.pos.x) * Consts.HALF_LENGTH
			var want5 := Vector3(goal_x + signf(goal_x) * 6.5, 4.2, gk.pos.z * 0.6 + bp.z * 0.1)
			_pos = _pos.lerp(want5, clampf(delta * 3.0, 0.0, 1.0))
			_look = _look.lerp(bp.lerp(gk.pos, 0.25) + Vector3(0, 0.6, 0), clampf(delta * 5.0, 0.0, 1.0))
			_place_cam(_pos, _look, fov)
		"comemoracao":
			var fwd3: Vector3 = Vector3(-celeb.pos.x, 0, -celeb.pos.z * 0.5)
			fwd3 = fwd3.normalized() if fwd3.length() > 0.1 else Vector3(0, 0, 1)
			var want7: Vector3 = celeb.pos + fwd3 * 6.5 + fwd3.cross(Vector3.UP) * 1.5 + Vector3(0, 2.3, 0)
			_pos = _pos.lerp(want7, clampf(delta * 2.5, 0.0, 1.0))
			_look = _look.lerp(celeb.pos + Vector3(0, 1.2, 0), clampf(delta * 5.0, 0.0, 1.0))
			_place_cam(_pos, _look, 50.0)
		"replay":
			var gx: float = signf(bp.x + 0.001) * (Consts.HALF_LENGTH + 4.0)
			var want6 := Vector3(gx * 0.85 + bp.x * 0.15, 3.5, bp.z * 0.5 + 14.0)
			_pos = _pos.lerp(want6, clampf(delta * 2.5, 0.0, 1.0))
			_look = _look.lerp(bp, clampf(delta * 5.0, 0.0, 1.0))
			_place_cam(_pos, _look, 40.0)
		"cinematic":
			_cine_t += delta
			if _cine_points.is_empty():
				set_mode("tv")
			else:
				var u: float = clampf(_cine_t / _cine_dur, 0.0, 1.0) * (_cine_points.size() - 1)
				var i: int = mini(int(u), _cine_points.size() - 2) if _cine_points.size() > 1 else 0
				var a: Variant = _cine_points[i]
				var b: Variant = _cine_points[mini(i + 1, _cine_points.size() - 1)]
				var pa: Vector3 = a["pos"] if a is Dictionary else a
				var pb: Vector3 = b["pos"] if b is Dictionary else b
				var la: Vector3 = a.get("look", bp) if a is Dictionary else bp
				var lb: Vector3 = b.get("look", bp) if b is Dictionary else bp
				var w: float = u - i
				_place_cam(pa.lerp(pb, w), la.lerp(lb, w), fov)
				if _cine_t >= _cine_dur:
					set_mode(str(Settings.camera.get("mode", "tv")))
	if _shake > 0.0:
		cam.global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.15
		_shake = maxf(0.0, _shake - delta * 2.5)


func _update_yaw(delta: float, free_look: bool) -> void:
	var l: Vector2 = InputHub.look
	if free_look and l.length() > 0.0001:
		_yaw -= l.x
		_pitch = clampf(_pitch + l.y, -0.9, 0.6)
		_look_idle = 0.0
		return
	_look_idle += delta
	if target == null:
		return
	# olhar assistido: gira devagar para a bola (ou para o movimento) quando o usuário não mexe
	var ball: Ball = engine.get("ball")
	var to: Vector3 = (ball.pos - target.pos) if ball else target.facing
	if to.length() < 2.0 or target.has_ball:
		to = target.facing if target.vel_h.length() < 1.0 else target.vel_h
	var want: float = atan2(-to.x, -to.z)
	var rate: float = 1.6 if _look_idle > 0.5 else 0.0
	if target.has_ball and target.vel_h.length() > 1.5:
		rate = 2.2
	_yaw = lerp_angle(_yaw, want, clampf(delta * rate, 0.0, 1.0))
	_pitch = lerpf(_pitch, -0.12, clampf(delta * 1.5, 0.0, 1.0))


func _place_cam(p: Vector3, look: Vector3, fov: float) -> void:
	cam.global_position = p
	if p.distance_squared_to(look) > 0.0001:
		cam.look_at(look, Vector3.UP)
	cam.fov = fov
