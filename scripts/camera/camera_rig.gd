class_name CameraRig
extends Node3D
## Câmera da partida (Agente 6) — contrato da ARQUITETURA seção 7 + o que o motor usa:
##   setup(engine), set_target(f), set_mode(m), cycle_mode(), shake(i), play_cinematic(points, dur),
##   camera_position() (LOD), control_basis() (controle relativo à câmera), get_camera().
## Extensões: play_track(track, skippable) / stop_cinematic() / is_cinematic_playing() + sinal
##   cinematic_finished(name, skipped); effective_mode(); snap(); available_modes(); mode_display_name(m).
##
## Modos escolhidos pelo usuário (Settings camera/mode, menu, V/Back e pausa):
##   primeira_pessoa (padrão; cabeça do jogador controlado, também para o GOLEIRO), terceira_pessoa (órbita livre),
##   atras_do_jogador (3ª pessoa baixa e automática atrás do jogador), tv (transmissão lateral), dinamica,
##   aerea (alta/tática), treinador (área técnica, beira do campo), espectador (diretor automático de planos).
## Modos automáticos: banco (user_on_bench até o técnico colocar o jogador), entrada (cinemática dos times),
##   comemoracao, replay e cinematic (play_track/play_cinematic).
## Conforto (Settings camera/*): FOV, sensibilidade X/Y (InputHub), inverter Y, balanço da cabeça, assistência
##   de olhar para a bola (goleiro com assistência própria e mais forte), suavização, limite de velocidade angular,
##   vinheta dinâmica, horizonte estável, ponto central, transição suave na troca de jogador e de modo.
## Sem raycasts: limites analíticos do estádio em CameraBounds (nunca na arquibancada, nunca atrás da rede no goleiro).
## Sem alocação por quadro no caminho quente (estado em membros; a cabeça usa o offset do olho em cache).

signal cinematic_finished(cine_name: String, skipped: bool)
signal mode_changed(mode: String)

const MODES: Array[String] = ["primeira_pessoa", "terceira_pessoa", "tv", "atras_do_jogador", "aerea", "dinamica"]
## Todos os modos selecionáveis (MODES do contrato + extras do Agente 6).
const USER_MODES: Array[String] = ["primeira_pessoa", "terceira_pessoa", "atras_do_jogador", "tv", "dinamica", "aerea",
	"treinador", "espectador"]
const PLAYER_MODES: Array[String] = ["primeira_pessoa", "terceira_pessoa", "atras_do_jogador"]
const AUTO_MODES: Array[String] = ["banco", "entrada", "comemoracao", "replay", "cinematic", "goleiro"]
const MODE_NAMES: Dictionary = {
	"primeira_pessoa": "Primeira pessoa", "terceira_pessoa": "Terceira pessoa", "atras_do_jogador": "Atrás do jogador",
	"tv": "Transmissão (TV)", "dinamica": "Dinâmica", "aerea": "Alta / tática", "treinador": "Visão do treinador",
	"espectador": "Espectador (automática)", "banco": "Visão do banco", "entrada": "Entrada dos times",
	"comemoracao": "Comemoração", "replay": "Replay", "cinematic": "Cinemática",
}
## Camada de renderização usada para esconder o próprio corpo na 1ª pessoa (a sombra continua).
const HIDDEN_LAYER := 1 << 19
const EYE_FORWARD := 0.1
const ANTI_FOV_BOOST := 8.0

var engine: Node = null
var cam: Camera3D
var overlay: CameraOverlay
var cine: CinematicPlayer
var mode: String = "primeira_pessoa"
var target: Footballer = null
var auto_cinematics: bool = true

# ---- configurações em cache (Settings camera/*)
var s_fov: float = 80.0
var s_anti: bool = true
var s_bob: float = 0.3
var s_assist: float = 0.5
var s_gk_assist: float = 0.8
var s_smooth: float = 0.5
var s_dist: float = 6.0
var s_height: float = 0.0
var s_horizon: bool = true
var s_vig_sprint: bool = true
var s_vignette: float = 0.6
var s_center_dot: bool = false
var s_max_turn: float = deg_to_rad(200.0)
var s_transition: float = 0.6
var s_fx_low: bool = false            # preset gráfico "baixo"

# ---- estado de saída (câmera final)
var _cur_pos: Vector3 = Vector3(0, 20, 40)
var _cur_q: Quaternion = Quaternion.IDENTITY
var _cur_fov: float = 50.0
var _has_cur: bool = false
var _ang_speed: float = 0.0
# ---- desejo do modo atual
var _w_pos: Vector3 = Vector3(0, 20, 40)
var _w_look: Vector3 = Vector3.ZERO
var _w_fov: float = 50.0
var _w_roll: float = 0.0
var _w_limit: bool = true
# ---- blend entre modos / alvos
var _b_pos: Vector3
var _b_q: Quaternion
var _b_fov: float = 50.0
var _b_t: float = 1.0
var _b_dur: float = 0.0
var _b_arc: float = 0.0
var _snap: bool = true
# ---- 1ª/3ª pessoa
var _yaw: float = 0.0
var _pitch: float = -0.1
var _look_idle: float = 10.0
var _eye_y: float = 1.65
var _eye_local: Vector3 = Vector3(0, 0.08, -0.1)
var _head_bone_ok: bool = false
var _roll: float = 0.0
var _prev_yaw: float = 0.0
var _prev_vel: Vector3 = Vector3.ZERO
var _accel_f: float = 0.0
var _vig: float = 0.0
var _fov_kick: float = 0.0
var _smooth_pos: Vector3 = Vector3(0, 20, 40)
var _smooth_look: Vector3 = Vector3.ZERO
var _gk_wide: float = 0.0
# ---- efetivo / automáticos
var _eff: String = ""
var _prev_eff: String = ""
var _fresh: bool = true               # 1º quadro do modo efetivo (zera as suavizações)
var _cine_name: String = ""
var _cine_auto: String = ""            # "", "entrada", "comemoracao", "replay", "user"
var _entrance_played: bool = false
var _celebration_played: bool = false
var _ctrl_basis: Basis = Basis.IDENTITY
var _shake: float = 0.0
var _hidden: Dictionary = {}          # VisualInstance3D -> layers originais
var _hidden_owner: Node = null
# ---- diretor (espectador)
var _dir_shot: String = ""
var _dir_t: float = 0.0
var _dir_cycle: float = 0.0
var _orbit_a: float = 0.0
# ---- banco
var _bench_eye: Vector3 = Vector3.INF
var _bench_avatar: Node3D = null


func setup(e: Node) -> void:
	engine = e
	name = "CameraRig"
	process_priority = 100
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.near = 0.05
	cam.far = 900.0
	cam.cull_mask = 0xFFFFF & ~HIDDEN_LAYER
	add_child(cam)
	cam.current = true
	overlay = CameraOverlay.new()
	add_child(overlay)
	cine = CinematicPlayer.new()
	add_child(cine)
	cine.setup(cam, false, overlay)
	cine.manual = true
	_read_settings()
	var start_mode: String = str(Settings.camera.get("mode", "primeira_pessoa"))
	if engine != null and engine.get("config") is Dictionary and (engine.config as Dictionary).has("camera_mode"):
		start_mode = str(engine.config["camera_mode"])
	set_mode(start_mode)
	Settings.changed.connect(_on_settings)
	if engine != null:
		if engine.has_signal("replay_started"):
			engine.replay_started.connect(_on_replay_started)
		if engine.has_signal("replay_finished"):
			engine.replay_finished.connect(_on_replay_finished)


func _exit_tree() -> void:
	_unhide()
	if Settings.changed.is_connected(_on_settings):
		Settings.changed.disconnect(_on_settings)


func _on_settings(section: String, key: String) -> void:
	if section == "graphics":
		_read_settings()
		return
	if section != "camera":
		return
	_read_settings()
	if key == "mode" or key == "":
		set_mode(str(Settings.camera.get("mode", mode)))


func _read_settings() -> void:
	var c: Dictionary = Settings.camera
	s_fov = clampf(float(c.get("fov", 80.0)), 50.0, 110.0)
	s_anti = bool(c.get("anti_nausea", true))
	s_bob = clampf(float(c.get("head_bob", 0.3)), 0.0, 1.0)
	s_assist = clampf(float(c.get("ball_assist", 0.5)), 0.0, 1.0)
	s_gk_assist = clampf(float(c.get("gk_assist", 0.8)), 0.0, 1.0)
	s_smooth = clampf(float(c.get("smoothing", 0.5)), 0.0, 1.0)
	s_dist = clampf(float(c.get("distance", 6.0)), 2.5, 14.0)
	s_height = clampf(float(c.get("height_offset", 0.0)), -1.5, 6.0)
	s_horizon = bool(c.get("horizon_lock", true))
	s_vig_sprint = bool(c.get("vignette_on_sprint", true))
	s_vignette = clampf(float(c.get("vignette", 0.6)), 0.0, 1.0)
	s_center_dot = bool(c.get("center_dot", false))
	s_max_turn = deg_to_rad(clampf(float(c.get("max_turn_speed", 200.0)), 45.0, 1080.0))
	s_transition = clampf(float(c.get("transition_time", 0.6)), 0.0, 2.0)
	# preset gráfico "baixo": a vinheta só aparece como conforto do anti-enjoo (a do sprint é cosmética e custa
	# preenchimento de tela inteira) e o plano distante fica mais curto.
	var low: bool = str(Settings.graphics.get("preset", "medio")) == "baixo"
	s_fx_low = low
	if cam != null:
		cam.far = 450.0 if low else 900.0


# ============================================================================================ API do contrato

func get_camera() -> Camera3D:
	return cam


func set_target(f: Footballer) -> void:
	if target == f:
		return
	var had: bool = target != null
	target = f
	_bench_eye = Vector3.INF
	if f != null:
		_yaw = atan2(-f.facing.x, -f.facing.z)
		_pitch = -0.1
		_look_idle = 10.0
		_cache_eye()
		_eye_y = f.global_position.y + 1.6
		_prev_vel = f.vel_h
	if had or f != null:
		_start_blend(s_transition + (0.25 if s_anti else 0.0), true)


func set_mode(m: String) -> void:
	if m == "goleiro":
		m = "primeira_pessoa"
	if not (m in USER_MODES or m in ["replay", "cinematic"]):
		m = "tv"
	if m == mode:
		return
	mode = m
	_dir_shot = ""
	_start_blend(s_transition, false)
	mode_changed.emit(mode)


## Modos que fazem sentido agora (com jogador controlado ou só assistindo).
func available_modes() -> Array[String]:
	if target != null and is_instance_valid(target) and target.on_pitch:
		return ["primeira_pessoa", "terceira_pessoa", "atras_do_jogador", "tv", "dinamica", "aerea", "treinador"]
	return ["espectador", "tv", "dinamica", "aerea", "treinador"]


func cycle_mode() -> void:
	var list: Array[String] = available_modes()
	var cur: String = mode
	if not cur in list:
		cur = _resolve_user_mode()
	var i: int = list.find(cur)
	set_mode(list[(i + 1) % list.size()])


static func mode_display_name(m: String) -> String:
	return str(MODE_NAMES.get(m, Consts.CAMERA_MODE_NAMES.get(m, m)))


func shake(intensity: float) -> void:
	_shake = maxf(_shake, clampf(intensity, 0.0, 1.0))


## Formato antigo: points = Array de Vector3 ou {pos, look[, fov]}.
func play_cinematic(points: Array, duration: float) -> void:
	var bp: Vector3 = _ball_pos()
	play_track(CinematicLibrary.from_points(points, duration, bp, s_fov), true)


## Toca uma cinemática (CinematicTrack). Ao terminar, mescla de volta para a câmera de jogo e emite
## cinematic_finished(nome, pulou).
func play_track(track: CinematicTrack, skippable: bool = true) -> void:
	_play_cine(track, "user", skippable)


func stop_cinematic() -> void:
	if cine.playing:
		cine.stop()
		_end_cine(true)


func is_cinematic_playing() -> bool:
	return cine.playing


func camera_position() -> Vector3:
	return cam.global_position if cam else _cur_pos


## Base horizontal para o controle relativo à câmera (-Z = "para cima" no analógico).
func control_basis() -> Basis:
	return _ctrl_basis


## Modo realmente em uso no quadro (resolve automáticos: banco, goleiro, comemoração, replay...).
func effective_mode() -> String:
	return _eff


## Próximo quadro sem blend/suavização (corte seco).
func snap() -> void:
	_snap = true


# ============================================================================================ quadro

func _process(delta: float) -> void:
	if cam == null:
		return
	var rd: float = clampf(delta / maxf(Engine.time_scale, 0.05), 0.0, 0.1)
	if InputHub.just_pressed("camera_toggle") and not cine.playing:
		cycle_mode()
	_auto_cinematics()
	if cine.playing:
		if cine.skippable and _cine_auto == "user" and InputHub.just_pressed("pass"):
			cine.skip()
		_eff = "cinematic" if _cine_auto == "user" else _cine_auto
		_update_target_visibility(false)
		if cine.advance(delta):
			var tr: CinematicTrack = cine.track
			_w_pos = CameraBounds.constrain(tr.out_pos) if _in_match() else tr.out_pos
			_w_look = tr.out_look
			_w_fov = tr.out_fov
			_w_roll = tr.out_roll
			_output(rd, false, true)
		else:
			_end_cine(false)
		_post(rd)
		return
	_eff = _resolve_mode()
	_fresh = _eff != _prev_eff or not _has_cur
	if _fresh and _prev_eff != "" and not _snap:
		_start_blend(s_transition, false)
	_prev_eff = _eff
	_update_target_visibility(_eff == "primeira_pessoa" or _eff == "goleiro_1p")
	_w_limit = true
	_w_roll = 0.0
	match _eff:
		"primeira_pessoa":
			_first_person(rd, false)
		"goleiro_1p":
			_first_person(rd, true)
		"terceira_pessoa", "atras_do_jogador":
			_third_person(rd, _eff == "atras_do_jogador")
		"tv":
			_tv(rd, false)
		"dinamica":
			_dynamic(rd)
		"aerea":
			_aerial(rd)
		"treinador":
			_coach(rd)
		"banco":
			_bench(rd)
		"espectador":
			_director(rd)
		_:
			_tv(rd, false)
	_output(rd, _w_limit, false)
	_post(rd)


func _post(rd: float) -> void:
	if _shake > 0.0:
		cam.global_position += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-0.5, 0.5)) * _shake * 0.12
		_shake = maxf(0.0, _shake - rd * 2.5)
	_comfort_fx(rd)
	overlay.process_overlay(rd)


## Aplica o desejo do modo (com blend e, se `limit`, suavização + limite de velocidade angular).
func _output(rd: float, limit: bool, cinematic: bool) -> void:
	var want_q: Quaternion = CinematicPlayer.look_transform(_w_pos, _w_look, _w_roll).basis.get_rotation_quaternion()
	var p: Vector3 = _w_pos
	var f: float = _w_fov
	if _snap or not _has_cur:
		_snap = false
		_has_cur = true
		_b_t = 1.0
		_cur_pos = p
		_cur_q = want_q
		_cur_fov = f
		_ang_speed = 0.0
		_apply_cam()
		return
	if _b_t < 1.0:
		_b_t = minf(1.0, _b_t + rd / maxf(_b_dur, 0.01))
		var w: float = smoothstep(0.0, 1.0, _b_t)
		var arc: float = sin(w * PI) * _b_arc
		p = _b_pos.lerp(p, w) + Vector3(0, arc, 0)
		want_q = _b_q.slerp(want_q, w)
		f = lerpf(_b_fov, f, w)
		if cinematic:
			want_q = want_q.normalized()
	var q: Quaternion = want_q
	if limit:
		q = _limit_rotation(_cur_q, want_q, rd)
	var ang: float = _cur_q.angle_to(q)
	_ang_speed = lerpf(_ang_speed, ang / maxf(rd, 0.001), clampf(rd * 12.0, 0.0, 1.0))
	_cur_q = q
	_cur_pos = p
	_cur_fov = f
	_apply_cam()


## Suavização (Settings smoothing) + limite de velocidade angular (Settings max_turn_speed; mais rígido no anti-enjoo).
func _limit_rotation(cur: Quaternion, want: Quaternion, rd: float) -> Quaternion:
	var ang: float = cur.angle_to(want)
	if ang < 0.00001:
		return want
	var tau: float = s_smooth * 0.12 + (0.06 if s_anti else 0.0)
	var step: float = ang if tau <= 0.0001 else ang * (1.0 - exp(-rd / tau))
	var max_speed: float = s_max_turn if s_anti else maxf(s_max_turn * 3.0, deg_to_rad(720.0))
	step = minf(step, max_speed * rd)
	return cur.slerp(want, clampf(step / ang, 0.0, 1.0)).normalized()


func _apply_cam() -> void:
	var b := Basis(_cur_q)
	cam.global_transform = Transform3D(b, _cur_pos)
	cam.fov = clampf(_cur_fov, 10.0, 120.0)
	if not cine.playing:
		var fwd: Vector3 = -b.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.0025:
			_ctrl_basis = Basis(Vector3.UP, atan2(-fwd.x, -fwd.z))


func _start_blend(dur: float, arc: bool) -> void:
	if not _has_cur or dur <= 0.0:
		return
	_b_pos = _cur_pos
	_b_q = _cur_q
	_b_fov = _cur_fov
	_b_t = 0.0
	_b_dur = dur
	_b_arc = 0.0
	if arc and target != null:
		_b_arc = clampf(_cur_pos.distance_to(target.global_position) * 0.12, 0.0, 4.0)
		_b_dur = dur + clampf(_cur_pos.distance_to(target.global_position) * 0.012, 0.0, 0.6)


# ============================================================================================ resolução de modo

func _in_match() -> bool:
	return engine != null and engine.get("rules") != null


func _resolve_user_mode() -> String:
	var has_t: bool = target != null and is_instance_valid(target) and target.on_pitch
	if mode in PLAYER_MODES and not has_t:
		return "espectador"
	return mode


func _resolve_mode() -> String:
	if _in_match() and _user_on_bench():
		return "banco"
	var m: String = _resolve_user_mode()
	if target != null and is_instance_valid(target) and target.on_pitch and target.is_goalkeeper and m == "primeira_pessoa":
		return "goleiro_1p"
	return m


func _user_on_bench() -> bool:
	if not bool(engine.get("user_on_bench")):
		return false
	var h: HumanController = engine.get("human")
	return h == null or h.active == null


# ============================================================================================ cinemáticas automáticas

func _auto_cinematics() -> void:
	if not _in_match() or not auto_cinematics:
		return
	var rules: MatchRules = engine.rules
	# entrada dos times (só quando o motor anima a entrada)
	if not _entrance_played and rules.state == "PRE_MATCH":
		_entrance_played = true
		if not engine.entrance_done():
			var tr: CinematicTrack = CinematicLibrary.entrance(engine)
			if engine.get("entrance_min_time") != null:
				engine.entrance_min_time = tr.total_duration() + 0.2
			_play_cine(tr, "entrada", false)
	if _cine_auto == "entrada" and cine.playing and (rules.state != "PRE_MATCH" or engine.entrance_done() and engine.get("_entrance_skip")):
		cine.stop()
		_end_cine(true)
	# comemoração
	var celeb: Footballer = engine.celebration_focus() if engine.has_method("celebration_focus") else null
	var replay_on: bool = engine.get("replay") != null and engine.replay.playing
	if celeb != null and not replay_on and not _celebration_played and (not cine.playing or _cine_auto == "entrada"):
		_celebration_played = true
		var spot: Vector3 = celeb.global_position + Vector3(0, 0, 1)
		var cd: Variant = engine.get("_celebration")
		if cd is Dictionary and (cd as Dictionary).has("spot"):
			spot = cd["spot"]
		_play_cine(CinematicLibrary.celebration(celeb, spot), "comemoracao", false)
	if celeb == null and not replay_on:
		_celebration_played = false
		if _cine_auto == "comemoracao" and cine.playing:
			cine.stop()
			_end_cine(true)
	# pular replay com Passe
	if replay_on and _cine_auto == "replay" and InputHub.just_pressed("pass"):
		engine.replay.stop()


func _on_replay_started() -> void:
	if not auto_cinematics or engine.get("replay") == null:
		return
	var rp: MatchReplay = engine.replay
	var dur: float = maxf(float(rp.get("_play_len")) / 0.6, 1.0)
	var b: Ball = engine.ball
	var bp: Vector3 = b.global_position
	_play_cine(CinematicLibrary.goal_replay(b, signf(bp.x) if absf(bp.x) > 1.0 else 1.0, dur, bp), "replay", true)


func _on_replay_finished() -> void:
	if _cine_auto == "replay" and cine.playing:
		cine.stop()
		_end_cine(true)


func _play_cine(track: CinematicTrack, kind: String, skippable: bool) -> void:
	if track == null or track.is_empty():
		cinematic_finished.emit(track.name if track else "", false)
		return
	if cine.playing:
		cine.stop()
		cinematic_finished.emit(_cine_name, true)
	_cine_name = track.name
	_cine_auto = kind
	cine.play(track, skippable)
	_snap = kind != "comemoracao"
	if kind == "comemoracao":
		_start_blend(0.5, false)


func _end_cine(skipped: bool) -> void:
	var n: String = _cine_name
	_cine_name = ""
	_cine_auto = ""
	overlay.letterbox = 0.0
	overlay.fade = 0.0
	overlay.set_caption("")
	_prev_eff = ""
	_start_blend(maxf(s_transition, 0.8), false)
	cinematic_finished.emit(n, skipped)


# ============================================================================================ modos de jogo

func _ball_pos() -> Vector3:
	if engine == null:
		return Vector3.ZERO
	var b: Ball = engine.get("ball")
	if b == null:
		return Vector3.ZERO
	return b.global_position if b.frozen_visual else b.pos


func _ball() -> Ball:
	return engine.get("ball") if engine != null else null


func _cache_eye() -> void:
	_head_bone_ok = false
	if target == null or target.avatar == null:
		return
	var av: PlayerAvatar = target.avatar
	var ht: Transform3D = av.get_bone_global_transform("Head")
	var eye: Transform3D = av.get_head_transform()
	_eye_local = ht.affine_inverse() * eye.origin
	_head_bone_ok = av.get_bone_index("Head") >= 0
	if not av.rebuilt.is_connected(_cache_eye):
		av.rebuilt.connect(_cache_eye)


func _eye_position() -> Vector3:
	if _head_bone_ok and target.avatar != null:
		return target.avatar.get_bone_global_transform("Head") * _eye_local
	return target.global_position + Vector3(0, 1.66, 0)


func _own_goal_sign(f: Footballer) -> float:
	if engine != null and engine.has_method("attack_dir"):
		return -float(engine.attack_dir(f.side))
	return signf(f.pos.x)


func _free_look(rd: float, pitch_min: float, pitch_max: float) -> bool:
	var l: Vector2 = InputHub.look
	if l.length_squared() > 0.0000001:
		_yaw -= l.x
		_pitch = clampf(_pitch + l.y, pitch_min, pitch_max)
		_look_idle = 0.0
		return true
	_look_idle += rd
	return false


func _first_person(rd: float, gk: bool) -> void:
	var f: Footballer = target
	var ball: Ball = _ball()
	var bp: Vector3 = _ball_pos()
	var eye_raw: Vector3 = _eye_position()
	var looked: bool = _free_look(rd, -1.2, 0.95)
	# ---- assistência de olhar
	if not looked:
		var assist: float = s_gk_assist if gk else s_assist
		var delay: float = 0.25 if gk else 0.6
		if _look_idle > delay and assist > 0.0:
			var aim: Vector3 = bp
			var shot_in: bool = gk and engine.has_method("shot_incoming") and engine.shot_incoming(f.side)
			if shot_in and ball != null:
				var c: Vector4 = ball.cross_plane_x(f.pos.x)
				if c.w >= 0.0:
					aim = bp.lerp(Vector3(c.x, c.y, c.z), 0.35)
			var to: Vector3 = aim - eye_raw
			var want_yaw: float = _yaw
			var rate: float = 0.0
			var carrying: bool = f.has_ball or (ball != null and ball.carrier == f)
			var hc: Node = engine.get("human") if engine != null else null
			var taking: bool = hc != null and hc.get("active") == f and bool(hc.get("aiming"))
			if taking:
				# cobrança com mira (falta direta/pênalti): olhar para o ponto mirado no gol
				var to_aim: Vector3 = (hc.get("aim") as Vector3) - eye_raw
				want_yaw = atan2(-to_aim.x, -to_aim.z)
				rate = 4.0
			elif gk:
				want_yaw = atan2(-to.x, -to.z)
				rate = 1.5 + assist * 9.0
			elif not carrying and Vector2(to.x, to.z).length() <= 1.2 and f.vel_h.length() < 1.0:
				# parado com a bola nos pés (cobrança/saída): olhar para onde o jogador está virado
				want_yaw = atan2(-f.facing.x, -f.facing.z)
				rate = 0.8 + assist * 2.4
			elif carrying:
				if f.vel_h.length() > 1.5 and InputHub.move.y > 0.5:
					want_yaw = atan2(-f.vel_h.x, -f.vel_h.z)
					rate = 0.6 + assist * 2.2
			elif Vector2(to.x, to.z).length() > 1.2:
				want_yaw = atan2(-to.x, -to.z)
				rate = 0.4 + assist * 3.4
			if rate > 0.0:
				_yaw = lerp_angle(_yaw, want_yaw, 1.0 - exp(-rate * rd))
			var horiz: float = maxf(Vector2(to.x, to.z).length(), 0.5)
			var want_pitch: float
			if taking:
				want_pitch = -0.14
			elif carrying:
				want_pitch = -0.3
			else:
				# bola nos pés: não encarar o chão (a bola fica na borda de baixo e o campo continua à vista)
				want_pitch = clampf(atan2(to.y, horiz) * (0.9 if gk else 0.6) - 0.08, -0.62 if gk else -0.5, 0.6)
			_pitch = lerpf(_pitch, want_pitch, 1.0 - exp(-(1.0 + assist * (5.0 if gk else 2.0)) * rd))
	# ---- posição: horizontal presa à cabeça; vertical filtrada pelo balanço (anti-enjoo = estável)
	var bob: float = 0.0 if s_anti else s_bob
	var k: float = lerpf(3.5, 40.0, bob)
	if gk:
		k = maxf(k, 7.0)   # mergulho: acompanha a queda sem atraso exagerado
	_eye_y = lerpf(_eye_y, eye_raw.y, 1.0 - exp(-k * rd))
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var p := Vector3(eye_raw.x, _eye_y, eye_raw.z) + fwd * EYE_FORWARD
	p = CameraBounds.constrain_keeper(p, _own_goal_sign(f)) if gk else CameraBounds.constrain(p)
	var dir: Vector3 = fwd * cos(_pitch) + Vector3(0.0, sin(_pitch), 0.0)
	_w_pos = p
	_w_look = p + dir
	# ---- inclinação nas curvas (só sem anti-enjoo e sem horizonte travado)
	var yaw_rate: float = angle_difference(_prev_yaw, _yaw) / maxf(rd, 0.001)
	_prev_yaw = _yaw
	var want_roll: float = 0.0
	if not s_anti and not s_horizon:
		want_roll = clampf(-yaw_rate * 0.025 * s_bob, -0.08, 0.08)
	_roll = lerpf(_roll, want_roll, 1.0 - exp(-6.0 * rd))
	_w_roll = _roll
	# ---- FOV
	var sprinting: bool = f.want_sprint and f.vel_h.length() > 5.0
	_fov_kick = lerpf(_fov_kick, 4.0 if sprinting and not s_anti else 0.0, 1.0 - exp(-4.0 * rd))
	var shot_wide: bool = gk and engine.has_method("shot_incoming") and engine.shot_incoming(f.side)
	_gk_wide = lerpf(_gk_wide, 8.0 if shot_wide else 0.0, 1.0 - exp(-5.0 * rd))
	_w_fov = minf(s_fov + (ANTI_FOV_BOOST if s_anti else 0.0) + _fov_kick + _gk_wide, 115.0)
	# ---- aceleração (vinheta)
	var acc: float = (f.vel_h - _prev_vel).length() / maxf(rd, 0.001)
	_prev_vel = f.vel_h
	_accel_f = lerpf(_accel_f, acc, 1.0 - exp(-8.0 * rd))


func _third_person(rd: float, behind: bool) -> void:
	var f: Footballer = target
	var bp: Vector3 = _ball_pos()
	var looked: bool = false
	if not behind:
		looked = _free_look(rd, -0.6, 0.5)
	else:
		_look_idle += rd
	var gk: bool = f.is_goalkeeper
	if not looked:
		var to: Vector3 = bp - f.pos
		var want: float = _yaw
		var rate: float = 0.0
		if gk:
			want = atan2(-to.x, -to.z)
			rate = 1.5 + s_gk_assist * 6.0
		elif behind and f.vel_h.length() > 1.5:
			want = atan2(-f.vel_h.x, -f.vel_h.z)
			rate = 2.4
		elif f.has_ball or to.length() < 2.0:
			var mv: Vector3 = f.vel_h if f.vel_h.length() > 1.0 else f.facing
			want = atan2(-mv.x, -mv.z)
			rate = 1.8 if behind else (0.8 + s_assist * 1.6)
		else:
			want = atan2(-to.x, -to.z)
			rate = (2.0 if behind else 0.3 + s_assist * 2.2)
		if _look_idle > (0.0 if behind else 0.6):
			_yaw = lerp_angle(_yaw, want, 1.0 - exp(-rate * rd))
		_pitch = lerpf(_pitch, -0.1, 1.0 - exp(-1.5 * rd))
	var dist: float = s_dist * (0.7 if behind else 1.0)
	var h: float = (1.9 if behind else 2.6) + s_height - _pitch * dist * 0.6
	var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var tp: Vector3 = f.global_position
	var want_p: Vector3 = tp - fwd * dist + Vector3(0, h, 0)
	var look: Vector3 = tp + fwd * 6.0 + Vector3(0, 1.0, 0)
	if gk:
		# goleiro: câmera acima do travessão e à frente da linha (nunca com a rede na frente)
		want_p.y = maxf(want_p.y, 3.0 + s_height * 0.5)
		want_p = CameraBounds.constrain_keeper(want_p, _own_goal_sign(f))
		look = tp.lerp(bp, 0.6) + Vector3(0, 0.8, 0)
	else:
		want_p = CameraBounds.constrain(want_p)
	var kk: float = 1.0 - exp(-7.0 * rd)
	_smooth_pos = want_p if _fresh else _smooth_pos.lerp(want_p, kk)
	_smooth_look = look if _fresh else _smooth_look.lerp(look, kk)
	_w_pos = _smooth_pos
	_w_look = _smooth_look
	_w_fov = minf(s_fov - 8.0 + (ANTI_FOV_BOOST if s_anti else 0.0), 100.0)


func _follow(want_p: Vector3, look: Vector3, rd: float, kp: float, kl: float) -> void:
	want_p = CameraBounds.constrain(want_p)
	if _fresh or _smooth_pos.distance_to(want_p) > 60.0:
		_smooth_pos = want_p
		_smooth_look = look
	else:
		_smooth_pos = _smooth_pos.lerp(want_p, 1.0 - exp(-kp * rd))
		_smooth_look = _smooth_look.lerp(look, 1.0 - exp(-kl * rd))
	_w_pos = _smooth_pos
	_w_look = _smooth_look


func _tv(rd: float, close: bool) -> void:
	var bp: Vector3 = _ball_pos()
	var x: float = clampf(bp.x * 0.72, -32.0, 32.0)
	var want := Vector3(x, 12.5 if close else 16.5, Consts.HALF_WIDTH + (4.5 if close else 8.5))
	_follow(want, Vector3(bp.x, 0.0, bp.z * 0.75 - 1.5), rd, 1.8, 3.5)
	var d: float = _smooth_pos.distance_to(_smooth_look)
	_w_fov = clampf(rad_to_deg(2.0 * atan(18.0 / maxf(d, 1.0))), 30.0, 46.0) if not close else clampf(rad_to_deg(2.0 * atan(11.0 / maxf(d, 1.0))), 22.0, 36.0)


func _dynamic(rd: float) -> void:
	var bp: Vector3 = _ball_pos()
	var adir: float = 1.0
	var h: HumanController = engine.get("human") if engine != null else null
	if engine != null and engine.has_method("attack_dir"):
		var ps: String = str(engine.get("possession_side"))
		if ps == "" and h != null:
			ps = h.side
		if ps == "home" or ps == "away":
			adir = float(engine.attack_dir(ps))
	var want := Vector3(clampf(bp.x - adir * 9.0, -50.0, 50.0), 8.5, clampf(bp.z + 21.0, 10.0, Consts.HALF_WIDTH + 2.0))
	_follow(want, bp + Vector3(adir * 4.0, 0.3, 0), rd, 2.2, 4.0)
	_w_fov = 52.0


func _aerial(rd: float) -> void:
	var bp: Vector3 = _ball_pos()
	var want := Vector3(clampf(bp.x * 0.85, -36.0, 36.0), 40.0, clampf(bp.z * 0.5, -10.0, 10.0) + 29.0)
	# olhar no mesmo X da câmera: o campo fica sempre "reto" na tela (visão tática sem giro)
	_follow(want, Vector3(want.x, 0.0, want.z - 27.0), rd, 1.6, 2.5)
	_w_fov = 50.0


## Visão do treinador: na área técnica do time do usuário (ou mandante), à altura dos olhos.
func _coach(rd: float) -> void:
	var side: String = "home"
	var h: HumanController = engine.get("human") if engine != null else null
	if engine != null and str(engine.get("user_side")) in ["home", "away"]:
		side = str(engine.user_side)
	elif h != null and h.side in ["home", "away"]:
		side = h.side
	var base: Vector3 = BenchArea.bench_center(side) + Vector3(3.5 if side == "home" else -3.5, 0, 2.4)
	var benches: BenchArea = engine.get("benches") if engine != null else null
	if benches != null and benches.coaches.has(side):
		base = (benches.coaches[side] as Dictionary)["base"]
	var bp: Vector3 = _ball_pos()
	var to: Vector3 = bp - base
	to.y = 0.0
	# ao lado e um pouco atrás do técnico (ele aparece na borda, gesticulando), à frente do banco de reservas
	var cx: float = base.x
	if benches != null and benches.coaches.has(side):
		cx = ((benches.coaches[side] as Dictionary)["node"] as Node3D).global_position.x
	var toward_mid: float = 1.0 if side == "home" else -1.0
	var p := Vector3(cx + toward_mid * 0.85, 1.95, base.z - 0.75)
	_follow(p, Vector3(bp.x, clampf(bp.y, 0.0, 6.0) + 0.4, maxf(bp.z, -Consts.HALF_WIDTH + 2.0)), rd, 3.0, 2.2)
	_w_fov = clampf(62.0 - to.length() * 0.18, 42.0, 60.0)


## Visão do banco (user_on_bench): sentado no banco, olhando o jogo.
func _bench(rd: float) -> void:
	var side: String = str(engine.get("user_side")) if str(engine.get("user_side")) in ["home", "away"] else "home"
	if _bench_eye == Vector3.INF:
		_bench_eye = BenchArea.bench_center(side) + Vector3(2.8, 1.12, 1.05)
		var benches: BenchArea = engine.get("benches")
		if benches != null:
			var pid: String = str(engine.get("user_player_id"))
			for s: Dictionary in benches.seated.get(side, []):
				if str(s.get("pid", "")) == pid and s.get("avatar") is PlayerAvatar:
					var av: PlayerAvatar = s["avatar"]
					_bench_eye = av.get_head_transform().origin + Vector3(0, 0.0, 0.08)
					_bench_avatar = s["node"]
					break
	if _bench_avatar != null and _hidden_owner != _bench_avatar:
		_unhide()
		_hide_node(_bench_avatar)
	var bp: Vector3 = _ball_pos()
	_follow(_bench_eye, Vector3(bp.x * 0.9, clampf(bp.y, 0.0, 5.0) + 0.3, bp.z), rd, 20.0, 2.0)
	_w_pos = _bench_eye
	_w_fov = 58.0


# ============================================================================================ diretor (espectador)

func _director(rd: float) -> void:
	var rules: MatchRules = engine.rules if _in_match() else null
	var st: String = rules.state if rules else "PLAYING"
	var bp: Vector3 = _ball_pos()
	var want: String = "tv"
	match st:
		"CORNER":
			want = "escanteio"
		"PENALTY", "PENALTY_SHOOTOUT":
			want = "penalti"
		"FREE_KICK":
			want = "falta" if absf(bp.x) > Consts.HALF_LENGTH - 36.0 else "tv"
		"HALF_TIME", "FULL_TIME", "FINISHED", "EXTRA_TIME_BREAK", "PRE_MATCH":
			want = "geral"
		_:
			_dir_cycle += rd
			if absf(bp.x) > Consts.HALF_LENGTH - 22.0 and absf(bp.z) < 24.0:
				want = "fundo"
			elif fmod(_dir_cycle, 24.0) > 16.0:
				want = "tv_perto"
			else:
				want = "tv"
	_dir_t += rd
	var restart: bool = want in ["escanteio", "penalti", "falta", "geral"]
	if want != _dir_shot and (_dir_shot == "" or restart or _dir_t > 3.5 or _dir_shot in ["escanteio", "penalti", "falta", "geral"]):
		var soft: bool = (_dir_shot == "tv" and want == "tv_perto") or (_dir_shot == "tv_perto" and want == "tv")
		_dir_shot = want
		_dir_t = 0.0
		_fresh = true   # o _follow reposiciona direto (corte)
		if soft:
			_start_blend(1.2, false)
		else:
			_snap = true
	var eff_saved: String = _eff
	match _dir_shot:
		"tv":
			_eff = "tv"
			_tv(rd, false)
		"tv_perto":
			_eff = "tv"
			_tv(rd, true)
		"fundo":
			var g: float = signf(bp.x)
			_follow(Vector3(g * (Consts.HALF_LENGTH + 13.0), 13.0, clampf(bp.z * 0.35, -8.0, 8.0) + 6.0),
				bp + Vector3(-g * 6.0, 0, 0), rd, 1.5, 3.5)
			_w_fov = 44.0
		"escanteio":
			var t: Footballer = rules.restart_taker if rules else null
			var tp: Vector3 = t.global_position if t != null else bp
			var g2: float = signf(tp.x)
			var area := Vector3(g2 * (Consts.HALF_LENGTH - 9.0), 1.0, 0.0)
			var back: Vector3 = (tp - area)
			back.y = 0.0
			back = back.normalized()
			_follow(tp + back * 4.5 + Vector3(0, 2.8, 0) - back.cross(Vector3.UP) * 1.2, area, rd, 3.0, 3.0)
			_w_fov = 50.0
		"penalti":
			var g3: float = signf(bp.x) if absf(bp.x) > 1.0 else 1.0
			_follow(Vector3(g3 * (Consts.HALF_LENGTH - 19.0), 2.4, 1.2), Vector3(g3 * Consts.HALF_LENGTH, 1.1, 0.0), rd, 4.0, 4.0)
			_w_fov = 34.0
		"falta":
			var g4: float = signf(bp.x)
			var goal := Vector3(g4 * Consts.HALF_LENGTH, 1.0, 0.0)
			var d: Vector3 = (goal - bp)
			d.y = 0.0
			d = d.normalized()
			_follow(bp - d * 7.5 + Vector3(0, 2.6, 0), goal, rd, 3.0, 3.0)
			_w_fov = 46.0
		"geral":
			_orbit_a += rd * 0.06
			_follow(Vector3(sin(_orbit_a) * 62.0, 30.0, cos(_orbit_a) * 48.0), Vector3(0, 0, 0), rd, 4.0, 4.0)
			_w_fov = 55.0
	_eff = eff_saved


# ============================================================================================ conforto

func _comfort_fx(rd: float) -> void:
	var fp: bool = _eff == "primeira_pessoa" or _eff == "goleiro_1p"
	var want: float = 0.0
	if fp and target != null:
		if s_anti:
			var turn: float = clampf((_ang_speed - 0.9) / 2.6, 0.0, 1.0)
			var acc: float = clampf((_accel_f - 6.0) / 14.0, 0.0, 1.0)
			want = maxf(turn, acc * 0.8) * s_vignette
		if s_vig_sprint and not s_fx_low and target.want_sprint and target.vel_h.length() > 5.0:
			want = maxf(want, 0.28 * maxf(s_vignette, 0.4))
	_vig = lerpf(_vig, want, 1.0 - exp(-(8.0 if want > _vig else 3.0) * rd))
	if _vig < 0.004:
		_vig = 0.0
	overlay.vignette = _vig
	overlay.set_center_dot(fp and s_center_dot and not cine.playing)
	overlay.set_badge("REPLAY" if _cine_auto == "replay" else "")
	_update_gk_marker(fp)


## Indicador de trajetória do goleiro: se o anel 3D sair da tela na 1ª pessoa, mostra uma seta na borda.
func _update_gk_marker(fp: bool) -> void:
	var h: HumanController = engine.get("human") if engine != null else null
	if not fp or h == null or h.indicator == null or not h.indicator.visible or cine.playing:
		overlay.set_marker(false)
		return
	var wp: Vector3 = h.indicator.global_position
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var behind: bool = cam.is_position_behind(wp)
	var sp: Vector2 = cam.unproject_position(wp)
	var margin: float = 46.0
	var inside: bool = not behind and sp.x > margin and sp.x < vp.x - margin and sp.y > margin and sp.y < vp.y - margin
	if inside:
		overlay.set_marker(false)
		return
	if behind:
		sp = vp - sp
	var c: Vector2 = vp * 0.5
	var d: Vector2 = sp - c
	if d.length_squared() < 1.0:
		d = Vector2(1, 0)
	var sx: float = (vp.x * 0.5 - margin) / maxf(absf(d.x), 0.001)
	var sy: float = (vp.y * 0.5 - margin) / maxf(absf(d.y), 0.001)
	overlay.set_marker(true, c + d * minf(sx, sy), true)


# ============================================================================================ corpo escondido na 1ª pessoa

func _update_target_visibility(fp: bool) -> void:
	if fp and target != null and target.avatar != null:
		if _hidden_owner != target.avatar:
			_unhide()
			_hide_node(target.avatar)
	elif _hidden_owner != null and (_eff != "banco" or _hidden_owner != _bench_avatar):
		_unhide()


func _hide_node(n: Node) -> void:
	_hidden_owner = n
	_collect_hide(n)
	if n is PlayerAvatar and not (n as PlayerAvatar).rebuilt.is_connected(_on_hidden_rebuilt):
		(n as PlayerAvatar).rebuilt.connect(_on_hidden_rebuilt)


func _collect_hide(n: Node) -> void:
	if n is VisualInstance3D:
		var vi: VisualInstance3D = n
		if not _hidden.has(vi):
			_hidden[vi] = vi.layers
		vi.layers = HIDDEN_LAYER
	for c: Node in n.get_children():
		_collect_hide(c)


func _on_hidden_rebuilt() -> void:
	if _hidden_owner != null and is_instance_valid(_hidden_owner):
		_collect_hide(_hidden_owner)


func _unhide() -> void:
	for vi: Variant in _hidden:
		if is_instance_valid(vi):
			(vi as VisualInstance3D).layers = int(_hidden[vi])
	_hidden.clear()
	if _hidden_owner != null and is_instance_valid(_hidden_owner) and _hidden_owner is PlayerAvatar:
		var av: PlayerAvatar = _hidden_owner
		if av.rebuilt.is_connected(_on_hidden_rebuilt):
			av.rebuilt.disconnect(_on_hidden_rebuilt)
	_hidden_owner = null


## true se o corpo do nó está escondido da câmera (testes).
func is_hidden_from_camera(n: Node) -> bool:
	return _hidden_owner == n
