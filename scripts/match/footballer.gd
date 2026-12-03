class_name Footballer
extends CharacterBody3D
## Jogador em campo (Agente 5). Contrato (ARQUITETURA seção 4):
##   data (PlayerData), side ("home"/"away"), role (sigla), is_user, get_head_transform(),
##   set_move_intent(dir: Vector3, sprint: bool), request_action(action, params) -> bool, has_ball, stamina,
##   sinal action_started(name).
## Ações: "pass", "through_pass", "lob" (=cross/long_pass), "cross", "shoot", "chip", "header", "tackle", "slide",
##   "skill:<drible>", "gk_dive", "gk_catch", "gk_punch", "gk_throw", "gk_kick", "throw_in", "shoulder",
##   "celebrate:<nome>", "protect" (params.on = bool).
## Movimento por atributos (velocidade, aceleração, agilidade, equilíbrio) × Traits.modifier, fôlego, sprint,
## virada limitada, proteção de bola, pé preferido/pé fraco. A lógica NÃO depende do visual: o motor agenda o
## contato com a bola pelos tempos do clip (PlayerAnimator.action_contacts) e o animador recebe o mesmo
## contact_time, então o pé toca a bola no instante em que a física a lança. Visual só pela API pública de
## PlayerAvatar/PlayerAnimator (o modelo pode ser trocado).

signal action_started(action_name: String)
signal ball_contact(kind: String)

enum Act { NONE, KICK, HEADER, TACKLE, SLIDE, SKILL, DIVE, GK_CATCH, CELEBRATE, FALL, GET_UP, THROW_IN, SHOULDER, MISC }

const SKILLS: Dictionary = {
	# contatos: [lateral(x=+lado), alto(y), frente(z)] m/s em relação ao jogador; body: velocidade do corpo após o 1º contato
	"pedalada": {"stars": 2, "balls": [Vector3(2.6, 0, 3.6)], "body": Vector3(1.6, 0, 3.0)},
	"elastico": {"stars": 4, "balls": [Vector3(1.0, 0, 0.6), Vector3(-3.2, 0, 3.4)], "body": Vector3(-2.4, 0, 3.0)},
	"chapeu": {"stars": 4, "balls": [Vector3(0, 2.6, 0.4), Vector3(0, 4.2, 4.6)], "body": Vector3(0, 0, 4.2)},
	"caneta": {"stars": 3, "balls": [Vector3(0, 0, 7.0)], "body": Vector3(0, 0, 4.0)},
	"roleta": {"stars": 3, "balls": [Vector3(-0.4, 0, -0.5), Vector3(3.2, 0, 2.4)], "body": Vector3(2.4, 0, 1.8)},
	"corte": {"stars": 1, "balls": [Vector3(4.2, 0, 0.8)], "body": Vector3(3.0, 0, 0.4)},
	"arrancada": {"stars": 1, "balls": [Vector3(0, 0, 8.6)], "body": Vector3(0, 0, 7.5)},
	"lambreta": {"stars": 5, "balls": [Vector3(0, 1.6, 0.3), Vector3(0, 6.2, 4.2)], "body": Vector3(0, 0, 4.0)},
	"finta_corpo": {"stars": 1, "balls": [Vector3(-3.0, 0, 3.0)], "body": Vector3(-2.2, 0, 2.6)},
	"puxada": {"stars": 2, "balls": [Vector3(1.2, 0, -2.4)], "body": Vector3(0.8, 0, -1.2)},
}
const CELEBRATIONS: Array[String] = ["corrida_bracos_abertos", "joelhada", "dancinha", "aviaozinho", "mao_no_ouvido",
	"beijo_no_escudo", "salto_soco", "cambalhota", "silencio", "coracao", "ajoelhado_rezando", "robo", "apontar_ceu",
	"punho_cerrado"]
const KICK_CLIPS: Dictionary = {"pass": "pass", "through": "through_pass", "lob": "long_pass", "cross": "cross",
	"long": "long_pass", "shoot": "shoot", "power": "shoot_power", "chip": "chip", "clear": "long_pass",
	"volley": "volley", "penalty": "shoot", "free_kick": "shoot", "gk_kick": "gk_kick", "gk_throw": "gk_throw",
	"throw_in": "throw_in", "bicycle": "bicycle", "goal_kick": "long_pass", "corner": "cross", "kickoff": "pass"}

# ------------------------------------------------------------------------------ contrato
var data: Dictionary = {}
var side: String = "home"
var role: String = "MC"
var is_user: bool = false
## Modelo do dono usado no visual (1..5; 0 = sem visual / aparência dos dados).
var model_id: int = 0
var stamina: float = 1.0
var has_ball: bool:
	get:
		return ball != null and ball.carrier == self
var holding_ball: bool:
	get:
		return ball != null and ball.holder == self

# ------------------------------------------------------------------------------ ligações
var engine: Node = null          # MatchEngine
var ball: Ball = null
var team: Node = null            # TeamAI
var brain: PlayerBrain = null
var avatar: PlayerAvatar = null
var anim: PlayerAnimator = null
var slot: int = 0
var number: int = 0
var pid: String = ""
var display_name: String = ""
var is_goalkeeper: bool = false
var on_pitch: bool = true
var sent_off: bool = false
var injured: bool = false
var yellow_cards: int = 0
var minutes_on: float = 0.0       # minuto de jogo em que entrou
var minutes_off: float = -1.0     # minuto em que saiu (-1 = ainda em campo)
var ai_enabled: bool = true       # false = humano controla (intenções vêm do HumanController)
var shepherd: bool = false        # deixando a bola sair (lateral/tiro de meta a favor): não toca nela (Agente 5B)
var rng: RandomNumberGenerator

# ------------------------------------------------------------------------------ atributos (0..1)
var a_speed: float = 0.6
var a_accel: float = 0.6
var a_agility: float = 0.6
var a_balance: float = 0.6
var a_strength: float = 0.6
var a_stamina: float = 0.6
var a_jump: float = 0.6
var a_reaction: float = 0.6
var a_control: float = 0.6
var a_dribble: float = 0.6
var a_short: float = 0.6
var a_long: float = 0.6
var a_cross: float = 0.6
var a_vision: float = 0.6
var a_finish: float = 0.6
var a_power: float = 0.6
var a_longshot: float = 0.6
var a_curve: float = 0.6
var a_fk: float = 0.6
var a_pen: float = 0.6
var a_head: float = 0.6
var a_mark: float = 0.6
var a_tackle: float = 0.6
var a_slide: float = 0.6
var a_intercept: float = 0.6
var a_position: float = 0.6
var a_composure: float = 0.6
var a_aggression: float = 0.5
var gk_reflex: float = 0.3
var gk_dive: float = 0.3
var gk_handling: float = 0.3
var gk_pos: float = 0.3
var gk_kick: float = 0.3
var foot: String = "D"
var weak_foot: int = 3
var skill_moves: int = 3
var overall: int = 60
var tm: Dictionary = {}           # efeitos de traits {efeito: multiplicador}

# ------------------------------------------------------------------------------ movimento
var pos: Vector3 = Vector3.ZERO
var vel_h: Vector3 = Vector3.ZERO
var facing: Vector3 = Vector3(0, 0, -1)
var move_dir: Vector3 = Vector3.ZERO
var want_sprint: bool = false
var face_target: Vector3 = Vector3.INF     # se definido, o corpo gira para este ponto (marcação/recepção)
var jockey: bool = false
var protecting: bool = false
var sprinting: bool = false
var speed_now: float = 0.0
var max_speed_cache: float = 7.0

# ------------------------------------------------------------------------------ ação atual
var act: int = Act.NONE
var act_name: String = ""
var act_t: float = 0.0
var act_dur: float = 0.0
var act_params: Dictionary = {}
var contact_times: PackedFloat32Array = PackedFloat32Array()
var contact_idx: int = 0
var lock_t: float = 0.0            # sem controle de movimento
var lock_scale: float = 0.3
var down_t: float = 0.0            # caído
var stun_t: float = 0.0            # enganado por drible (reação lenta)
var no_touch_t: float = 0.0        # não pode dominar (logo após chutar)
var tackle_cool: float = 0.0
var body_vel: Vector3 = Vector3.ZERO   # deslocamento forçado (mergulho, carrinho, drible)
var body_t: float = 0.0
var dive_dir: Vector3 = Vector3.ZERO
var dive_height: float = 0.0
var boost_t: float = 0.0
var celebrating: bool = false
var last_touch_time: float = -10.0
var hold_t: float = 0.0            # goleiro segurando a bola

# condução
var _touch_push: float = 0.0
var _touch_timer: float = 0.0
var _carry_side: float = 0.12

# visual
var lod_level: int = -1
var _lod_check: float = 0.0
var visual: bool = false


# ============================================================================================ montagem

func setup(p_data: Dictionary, p_side: String, p_role: String, p_engine: Node, p_ball: Ball, p_rng: RandomNumberGenerator) -> void:
	data = p_data
	side = p_side
	role = p_role
	engine = p_engine
	ball = p_ball
	rng = p_rng
	pid = str(data.get("id", ""))
	display_name = str(data.get("display_name", data.get("last_name", "Jogador")))
	number = int(data.get("number", 0))
	is_goalkeeper = role == "GOL"
	name = "%s_%d" % [side, number]
	var at: Dictionary = data.get("attributes", {})
	a_speed = _a(at, "velocidade")
	a_accel = _a(at, "aceleracao")
	a_agility = _a(at, "agilidade")
	a_balance = _a(at, "equilibrio")
	a_strength = _a(at, "forca")
	a_stamina = _a(at, "folego")
	a_jump = _a(at, "impulsao")
	a_reaction = _a(at, "reacao")
	a_control = _a(at, "controle_bola")
	a_dribble = _a(at, "drible")
	a_short = _a(at, "passe_curto")
	a_long = _a(at, "passe_longo")
	a_cross = _a(at, "cruzamento")
	a_vision = _a(at, "visao")
	a_finish = _a(at, "finalizacao")
	a_power = _a(at, "forca_chute")
	a_longshot = _a(at, "chute_longe")
	a_curve = _a(at, "curva")
	a_fk = _a(at, "cobranca_falta")
	a_pen = _a(at, "penalti")
	a_head = _a(at, "cabeceio")
	a_mark = _a(at, "marcacao")
	a_tackle = _a(at, "desarme")
	a_slide = _a(at, "carrinho")
	a_intercept = _a(at, "interceptacao")
	a_position = _a(at, "posicionamento")
	a_composure = _a(at, "compostura")
	a_aggression = _a(at, "agressividade")
	gk_reflex = _a(at, "gol_reflexo")
	gk_dive = _a(at, "gol_mergulho")
	gk_handling = _a(at, "gol_manejo")
	gk_pos = _a(at, "gol_posicionamento")
	gk_kick = _a(at, "gol_reposicao")
	foot = "E" if str(data.get("preferred_foot", "D")) == "E" else "D"
	weak_foot = clampi(int(data.get("weak_foot", 3)), 1, 5)
	skill_moves = clampi(int(data.get("skill_moves", 3)), 1, 5)
	overall = int(data.get("overall", 60))
	tm = Traits.effects_for(data)
	_carry_side = 0.12 if foot == "D" else -0.12
	collision_layer = 0
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = Consts.PLAYER_RADIUS
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0, 0.9, 0)
	add_child(shape)


static func _a(at: Dictionary, key: String) -> float:
	return clampf(float(at.get(key, 55)) / 99.0, 0.05, 1.0)


func trait_mod(key: String) -> float:
	return float(tm.get(key, 1.0))


## Cria avatar + animador (opcional: testes headless rodam sem visual). `p_model_id` (1..5) = um dos 5 modelos do
## dono (ModelosDono; o motor decide por MatchEngine.model_id_for); 0 = aparência dos dados (compatibilidade).
func build_visual(kit: Dictionary, lod: int, p_model_id: int = 0) -> void:
	visual = true
	model_id = p_model_id
	if p_model_id >= 1:
		avatar = ModelosDono.build(p_model_id, kit, lod, float(data.get("age", 24)))
	else:
		avatar = PlayerAvatar.new()
		var app: Dictionary = (data.get("appearance", {}) as Dictionary).duplicate()
		app["age"] = float(data.get("age", 24))
		avatar.build(app, kit, lod)
	avatar.name = "Avatar"
	add_child(avatar)
	avatar.set_age(float(data.get("age", 24)))
	lod_level = lod
	anim = PlayerAnimator.new()
	anim.name = "Animator"
	add_child(anim)
	anim.setup(avatar)
	anim.set_preferred_foot(foot)
	anim.dribble_touch.connect(_on_dribble_touch)


func set_lod_for_distance(d: float) -> void:
	if avatar == null:
		return
	var want: int = lod_level
	# histerese de 2 m
	if lod_level == 0 and d > 14.0:
		want = 1
	elif lod_level == 1 and d < 10.0:
		want = 0
	elif lod_level == 1 and d > 38.0:
		want = 2
	elif lod_level == 2 and d < 32.0:
		want = 1
	elif lod_level < 0:
		want = 0 if d < 12.0 else (1 if d < 35.0 else 2)
	if want != lod_level:
		lod_level = want
		avatar.set_lod(want)
	anim.set_detail_for_distance(d)


# ============================================================================================ API do contrato

func get_head_transform() -> Transform3D:
	if avatar != null:
		return avatar.get_head_transform()
	return Transform3D(global_basis, pos + Vector3(0, 1.68, 0))


## dir: direção no mundo (XZ), módulo 0..1 = intensidade. sprint: correr no máximo.
func set_move_intent(dir: Vector3, sprint: bool) -> void:
	move_dir = Vector3(dir.x, 0.0, dir.z).limit_length(1.0)
	want_sprint = sprint


func place(p: Vector3, face: Vector3) -> void:
	pos = Vector3(p.x, 0.0, p.z)
	vel_h = Vector3.ZERO
	if face.length_squared() > 0.001:
		facing = Vector3(face.x, 0, face.z).normalized()
	move_dir = Vector3.ZERO
	global_position = pos
	_apply_rotation()


func reset_state() -> void:
	act = Act.NONE
	act_name = ""
	lock_t = 0.0
	down_t = 0.0
	stun_t = 0.0
	body_t = 0.0
	body_vel = Vector3.ZERO
	celebrating = false
	jockey = false
	protecting = false
	face_target = Vector3.INF
	contact_times.resize(0)
	if anim:
		anim.stop(0.1)


func busy() -> bool:
	return act != Act.NONE and act != Act.CELEBRATE or down_t > 0.0


func can_play_ball() -> bool:
	return on_pitch and down_t <= 0.0 and no_touch_t <= 0.0 and act != Act.DIVE and act != Act.SLIDE \
		and act != Act.FALL and act != Act.GET_UP


## Executa uma ação. Devolve false se não for possível agora.
func request_action(action: String, params: Dictionary = {}) -> bool:
	if not on_pitch:
		return false
	if action.begins_with("celebrate"):
		return _start_celebration(action.trim_prefix("celebrate:").trim_prefix("celebrate_"))
	if down_t > 0.0 or act in [Act.DIVE, Act.SLIDE, Act.FALL, Act.GET_UP]:
		return false
	if action.begins_with("skill:"):
		return _start_skill(action.substr(6), params)
	match action:
		"pass":
			return _start_kick("pass", params)
		"through_pass":
			return _start_kick("through", params)
		"lob", "long_pass":
			return _start_kick("lob", params)
		"cross":
			return _start_kick("cross", params)
		"shoot":
			return _start_kick(str(params.get("kind", "shoot")), params)
		"chip":
			return _start_kick("chip", params)
		"clear":
			return _start_kick("clear", params)
		"header":
			return _start_header(params)
		"tackle":
			return _start_tackle(params)
		"slide":
			return _start_slide(params)
		"shoulder":
			return _start_shoulder(params)
		"gk_dive":
			return _start_dive(params)
		"gk_catch", "gk_punch":
			return _start_gk_claim(action, params)
		"gk_throw":
			return _start_kick("gk_throw", params)
		"gk_kick":
			return _start_kick("gk_kick", params)
		"throw_in":
			return _start_kick("throw_in", params)
		"protect":
			protecting = bool(params.get("on", true))
			return true
	return false


# ============================================================================================ passo

func sim_step(dt: float) -> void:
	if not on_pitch:
		return
	if no_touch_t > 0.0:
		no_touch_t -= dt
	if stun_t > 0.0:
		stun_t -= dt
	if tackle_cool > 0.0:
		tackle_cool -= dt
	if boost_t > 0.0:
		boost_t -= dt
	_step_action(dt)
	_step_motion(dt)
	_step_stamina(dt)
	if has_ball:
		_carry_ball(dt)
	elif holding_ball:
		_hold_ball(dt)
	global_position = pos
	_apply_rotation()
	if anim != null:
		var lv: Vector3 = global_basis.inverse() * vel_h
		anim.set_locomotion(lv, sprinting, has_ball)
		anim.jockey = jockey


func _step_motion(dt: float) -> void:
	if down_t > 0.0:
		down_t -= dt
		vel_h = vel_h.move_toward(Vector3.ZERO, 9.0 * dt)
		pos += vel_h * dt
		if down_t <= 0.0:
			_get_up()
		_clamp_bounds()
		return
	if body_t > 0.0:
		body_t -= dt
		vel_h = body_vel
		pos += vel_h * dt
		speed_now = vel_h.length()
		_clamp_bounds()
		return
	var top: float = max_speed()
	max_speed_cache = top
	var desired: Vector3 = move_dir * top
	var mlen: float = move_dir.length()
	sprinting = want_sprint and mlen > 0.5 and stamina > 0.05
	if not sprinting:
		desired = move_dir * top * 0.74
	if jockey:
		desired *= 0.55
	if protecting:
		desired *= 0.5
	if lock_t > 0.0:
		desired *= lock_scale
	if stun_t > 0.0:
		desired *= 0.25
	if boost_t > 0.0 and mlen > 0.1:
		desired = desired.normalized() * maxf(desired.length(), top * 1.04)
	var accel: float = (3.8 + 3.4 * a_accel) * trait_mod("acceleration")
	var decel: float = 7.0 + 3.0 * a_agility
	var dv: Vector3 = desired - vel_h
	var rate: float = accel if desired.dot(vel_h) > 0.0 and desired.length() >= vel_h.length() else decel
	vel_h += dv.limit_length(rate * dt)
	pos += vel_h * dt
	speed_now = vel_h.length()
	_clamp_bounds()
	# orientação
	var tgt: Vector3 = Vector3.ZERO
	if face_target != Vector3.INF:
		tgt = Vector3(face_target.x - pos.x, 0.0, face_target.z - pos.z)
	elif speed_now > 0.4:
		tgt = vel_h
	elif mlen > 0.1:
		tgt = move_dir
	if tgt.length_squared() > 0.0004 and act != Act.SKILL:
		var turn: float = (5.0 + 7.0 * a_agility) * trait_mod("agility_turn")
		turn *= lerpf(1.0, 0.45, clampf(speed_now / maxf(top, 1.0), 0.0, 1.0))
		if has_ball:
			turn *= 0.8 + 0.25 * a_dribble
		facing = _rotate_toward(facing, tgt.normalized(), turn * dt)


func _clamp_bounds() -> void:
	pos.x = clampf(pos.x, -Consts.HALF_LENGTH - 5.0, Consts.HALF_LENGTH + 5.0)
	pos.z = clampf(pos.z, -Consts.HALF_WIDTH - 3.5, Consts.HALF_WIDTH + 3.5)
	pos.y = 0.0


static func _rotate_toward(from: Vector3, to: Vector3, max_ang: float) -> Vector3:
	var a0: float = atan2(from.x, from.z)
	var a1: float = atan2(to.x, to.z)
	var d: float = wrapf(a1 - a0, -PI, PI)
	var a: float = a0 + clampf(d, -max_ang, max_ang)
	return Vector3(sin(a), 0.0, cos(a))


func _apply_rotation() -> void:
	rotation = Vector3(0.0, atan2(-facing.x, -facing.z), 0.0)


## Velocidade máxima (sprint) atual em m/s.
func max_speed() -> float:
	var s: float = (6.3 + 2.7 * a_speed) * trait_mod("sprint_speed")
	s *= lerpf(0.84, 1.0, clampf(stamina / 0.45, 0.0, 1.0))
	if has_ball:
		s *= (0.86 + 0.09 * a_dribble) * trait_mod("dribble_speed")
	if injured:
		s *= 0.82
	if is_goalkeeper:
		s *= 0.92
	return s


func _step_stamina(dt: float) -> void:
	var drain: float = 0.0
	if sprinting:
		drain = 0.0105 * (1.45 - a_stamina) * trait_mod("stamina_drain")
	elif speed_now > 4.0:
		drain = 0.0016 * (1.45 - a_stamina) * trait_mod("stamina_drain")
	else:
		drain = -0.006 * (0.6 + a_stamina) * trait_mod("sprint_recovery")
	# cansaço geral ao longo do jogo: o fôlego máximo cai devagar com os minutos (fatigue_cap)
	var cap: float = 1.0
	var sc: float = 1.0
	if engine != null:
		cap = engine.fatigue_cap(self)
		sc = engine.stamina_scale
	stamina = clampf(stamina - drain * dt * sc, 0.0, cap)


# ============================================================================================ condução

func _on_dribble_touch(_f: String) -> void:
	if has_ball and act == Act.NONE:
		_touch()


func _touch() -> void:
	_touch_push = clampf(0.25 + speed_now * 0.11 * (1.25 - a_control * 0.5), 0.15, 1.2)
	_touch_timer = 0.0


func _carry_ball(dt: float) -> void:
	_touch_timer += dt
	var period: float = 0.62 - clampf(speed_now / 9.0, 0.0, 1.0) * 0.24
	if (anim == null or lod_level >= 1 or speed_now < 1.0) and _touch_timer > period:
		_touch()
	_touch_push = maxf(0.0, _touch_push - dt * (1.6 + speed_now * 0.15))
	var fwd: float = 0.42 + _touch_push
	if act == Act.KICK or act == Act.SKILL:
		fwd = 0.36
	var right: Vector3 = facing.cross(Vector3.UP)
	var off: Vector3 = facing * fwd + right * _carry_side
	if protecting:
		var opp: Footballer = engine.nearest_opponent(self, 4.0) if engine else null
		if opp != null:
			var away: Vector3 = (pos - opp.pos)
			away.y = 0.0
			if away.length_squared() > 0.01:
				off = away.normalized() * 0.55
	var target: Vector3 = pos + off
	# suaviza para não teleportar
	var cur := Vector3(ball.pos.x, 0, ball.pos.z)
	var np: Vector3 = cur.lerp(Vector3(target.x, 0, target.z), clampf(dt * 18.0, 0.0, 1.0))
	ball.set_carried(np, vel_h)


func _hold_ball(dt: float) -> void:
	hold_t += dt
	var hp: Vector3 = pos + facing * 0.32 + Vector3(0, 1.05, 0)
	ball.set_held(hp)


# ============================================================================================ ações

func _begin(kind: int, n: String, dur: float, params: Dictionary) -> void:
	act = kind
	act_name = n
	act_t = 0.0
	act_dur = dur
	act_params = params
	contact_idx = 0
	action_started.emit(n)


## Replay com ações (Agente 5B): avisa o MatchReplay (se houver) de cada clip disparado.
func _note_replay(clip: String, params: Dictionary) -> void:
	if engine != null and engine.replay != null:
		engine.replay.note_action(self, clip, params)


func _play(clip: String, params: Dictionary) -> float:
	_note_replay(clip, params)
	var d: float = 0.0
	if anim != null:
		d = anim.play(clip, params)
		var ct: Variant = params.get("contact_times", null)
		if ct is PackedFloat32Array:
			contact_times = ct
			return d
	# sem visual: mesmo cálculo do animador (reescala da preparação até o 1º contato)
	var c: PackedFloat32Array = PlayerAnimator.action_contacts(clip)
	var nat: float = PlayerAnimator.action_duration(clip)
	var speed: float = maxf(float(params.get("speed", 1.0)), 0.05)
	var r1: float = speed
	var req: float = float(params.get("contact_time", -1.0))
	contact_times = PackedFloat32Array()
	if c.size() > 0 and req > 0.0:
		r1 = clampf(c[0] / req, 0.35, 3.0)
	if c.size() > 0:
		for v: float in c:
			contact_times.append(v / r1 if v <= c[0] else c[0] / r1 + (v - c[0]) / speed)
		d = c[0] / r1 + (nat - c[0]) / speed
	else:
		d = nat / speed
	return d


func _step_action(dt: float) -> void:
	if act == Act.NONE:
		if lock_t > 0.0:
			lock_t -= dt
		return
	act_t += dt
	if lock_t > 0.0:
		lock_t -= dt
	while contact_idx < contact_times.size() and act_t >= contact_times[contact_idx]:
		var i: int = contact_idx
		contact_idx += 1
		_on_contact(i)
		if act == Act.NONE:
			return
	if act == Act.DIVE or act == Act.SLIDE:
		if act_t >= act_dur * 0.55 and down_t <= 0.0 and body_t <= 0.0:
			down_t = 0.55 if act == Act.DIVE else 0.35
	if act_t >= act_dur:
		_end_action()


func _end_action() -> void:
	var was: int = act
	act = Act.NONE
	act_name = ""
	contact_times.resize(0)
	if was == Act.CELEBRATE:
		celebrating = false


func _get_up() -> void:
	if act == Act.DIVE:
		if anim:
			play_anim("gk_get_up", {"speed": 1.6})
	elif act == Act.FALL or act == Act.SLIDE:
		if anim:
			play_anim("get_up", {"speed": 1.4})
	act = Act.NONE
	lock_t = 0.35
	lock_scale = 0.2


## Ponto do pé que chuta (mundo), para checar alcance.
func foot_point() -> Vector3:
	return pos + facing * 0.45 + Vector3(0, Ball.R, 0)


func _ball_reachable(max_d: float) -> bool:
	if has_ball:
		return true
	if not ball.is_free():
		return false
	var d: Vector3 = ball.pos - foot_point()
	return Vector2(d.x, d.z).length() < max_d and ball.pos.y < 1.0


func _start_kick(kind: String, params: Dictionary) -> bool:
	var gk_hands: bool = kind == "gk_throw" or kind == "throw_in" or (kind == "gk_kick" and holding_ball)
	if gk_hands:
		if not holding_ball:
			return false
	elif not _ball_reachable(1.35):
		return false
	var ct: float = float(params.get("contact_time", -1.0))
	if ct <= 0.0:
		ct = {"pass": 0.15, "through": 0.15, "lob": 0.24, "cross": 0.26, "long": 0.24, "shoot": 0.2, "power": 0.3,
			"chip": 0.2, "clear": 0.2, "penalty": 0.45, "free_kick": 0.5, "volley": 0.2}.get(kind, 0.3)
		if not has_ball and not gk_hands:
			# 1ª intenção: bate quando a bola chegar
			var rel: Vector3 = ball.pos - foot_point()
			rel.y = 0.0
			var closing: float = maxf(-ball.vel.dot(rel.normalized()) if rel.length() > 0.05 else 0.0, 1.0)
			ct = clampf(rel.length() / closing, 0.07, 0.3)
	var clip: String = str(KICK_CLIPS.get(kind, "pass"))
	if kind == "shoot" and float(params.get("power", 0.5)) > 0.8:
		clip = "shoot_power"
	if kind == "power":
		clip = "shoot_power"
	if kind == "shoot" and not has_ball and ball.pos.y > 0.45:
		clip = "volley"
	var tgt: Vector3 = params.get("target", pos + facing * 10.0)
	var dir_w: Vector3 = Vector3(tgt.x - pos.x, 0, tgt.z - pos.z)
	var use_foot: String = foot
	if dir_w.length() > 0.1 and not gk_hands:
		var lat: float = facing.cross(Vector3.UP).dot(dir_w.normalized())
		# alvo muito para o lado do pé fraco => usa o pé fraco (se tiver qualidade)
		if (foot == "D" and lat < -0.55 and weak_foot >= 3) or (foot == "E" and lat > 0.55 and weak_foot >= 3):
			use_foot = "E" if foot == "D" else "D"
	var ap: Dictionary = {"foot": use_foot, "power": float(params.get("power", 0.5)), "contact_time": ct}
	if dir_w.length() > 0.1:
		var local: Vector3 = global_basis.inverse() * dir_w.normalized()
		ap["direction"] = local
	if not gk_hands:
		ap["ball_local"] = global_basis.inverse() * (ball.pos - pos)
	var dur: float = _play(clip, ap)
	if contact_times.is_empty():
		contact_times = PackedFloat32Array([ct])
	params["kind"] = kind
	params["foot_used"] = use_foot
	_begin(Act.KICK if kind != "throw_in" else Act.THROW_IN, kind, maxf(dur, contact_times[0] + 0.1), params)
	lock_t = contact_times[0] + 0.12
	lock_scale = 0.35 if not gk_hands else 0.1
	if dir_w.length() > 0.1:
		face_target = Vector3.INF
		facing = _rotate_toward(facing, dir_w.normalized(), 0.9)
	return true


func _on_contact(i: int) -> void:
	match act:
		Act.KICK, Act.THROW_IN:
			if i == 0:
				_do_kick()
		Act.HEADER:
			_do_header()
		Act.TACKLE:
			_do_tackle()
		Act.SHOULDER:
			_do_shoulder()
		Act.SKILL:
			_do_skill_contact(i)
		Act.GK_CATCH:
			pass_through_claim()


func pass_through_claim() -> void:
	# o salto/agarrada do goleiro é resolvido continuamente pelo motor (gk_save_check)
	lock_t = 0.2


## Fator de pressão (adversários próximos) aplicado à imprecisão.
func pressure_factor() -> float:
	if engine == null:
		return 1.0
	var n: int = engine.count_opponents_near(self, 2.6)
	var comp: float = a_composure * trait_mod("pressure_resistance")
	return 1.0 + n * 0.32 * (1.15 - comp * 0.7)


## Cansaço → imprecisão (Agente 5B): abaixo de 75 % de fôlego o erro cresce até +60 %.
func fatigue_factor() -> float:
	return 1.0 + clampf(0.75 - stamina, 0.0, 0.75) * 0.8


## Batida "torta" (canela/raspão): sob pressão, cansado, de pé fraco ou com pouca técnica a bola sai bem
## desviada e com a força errada — fonte realista de laterais, tiros de meta e sobras (Agente 5B).
func _maybe_mishit(v: Vector3, kind: String, press: float, fat: float, wf: float) -> Vector3:
	var tech: float = a_short
	if kind in ["cross", "corner"]:
		tech = a_cross
	elif kind in ["lob", "long", "clear", "goal_kick", "gk_kick"]:
		tech = a_long
	elif kind in ["shoot", "power", "volley", "chip", "free_kick", "bicycle"]:
		tech = a_finish
	var p: float = 0.012 + (press - 1.0) * 0.1 + (fat - 1.0) * 0.12 + (1.0 - tech) * 0.07 + (wf - 1.0) * 0.08
	if kind == "volley" or kind == "bicycle":
		p += 0.08
	if kind == "clear":
		p += 0.06
	if engine != null:
		p *= clampf(engine.accuracy_mult(self), 0.7, 1.4)
	if rng.randf() >= clampf(p, 0.005, 0.32):
		return v
	var sg: float = 1.0 if rng.randf() < 0.5 else -1.0
	var out: Vector3 = KickSolver.rotate_y(v, sg * rng.randf_range(0.25, 0.75)) * rng.randf_range(0.7, 1.3)
	out.y = v.y * rng.randf_range(0.6, 1.6) + rng.randf_range(0.0, 2.0)
	if engine != null:
		engine.note_out("mishit", kind)
	return out


func _do_kick() -> void:
	var kind: String = act_name
	var p: Dictionary = act_params
	var gk_hands: bool = kind == "gk_throw" or kind == "throw_in" or (kind == "gk_kick" and holding_ball)
	if gk_hands:
		if not holding_ball:
			return
	elif not _ball_reachable(1.2):
		# errou o tempo da bola
		if engine != null:
			engine.on_whiff(self)
		return
	var from: Vector3 = ball.pos
	if gk_hands:
		from = pos + facing * 0.5 + Vector3(0, 1.6 if kind != "gk_kick" else 0.5, 0)
		if kind == "throw_in":
			from = pos + Vector3(0, 2.0, 0) + facing * 0.2
			from.z = clampf(from.z, -Consts.HALF_WIDTH + 0.2, Consts.HALF_WIDTH - 0.2)
			from.x = clampf(from.x, -Consts.HALF_LENGTH + 0.3, Consts.HALF_LENGTH - 0.3)
	var target: Vector3 = p.get("target", pos + facing * 15.0)
	var power: float = clampf(float(p.get("power", 0.5)), 0.0, 1.0)
	var acc: float = engine.accuracy_mult(self) if engine else 1.0
	var weak: bool = str(p.get("foot_used", foot)) != foot
	var wf: float = 1.0 if not weak else lerpf(2.2, 1.05, (weak_foot - 1) / 4.0)
	var press: float = pressure_factor() if not gk_hands else 1.0
	var fat: float = fatigue_factor() if not gk_hands else 1.0
	var spin_amt: float = float(p.get("curve", 0.0))
	var v: Vector3
	var spin := Vector3.ZERO
	var flat := Vector3(target.x - from.x, 0, target.z - from.z)
	var dist: float = flat.length()
	match kind:
		"pass", "through", "kickoff":
			var skill: float = a_short * trait_mod("pass_accuracy")
			if kind == "through":
				skill = (a_short * 0.5 + a_vision * 0.5) * trait_mod("through_pass_accuracy")
			var sig: float = (0.016 + 0.085 * (1.08 - skill)) * press * wf * acc * fat
			sig *= 1.0 + dist / 40.0
			var arrive: float = float(p.get("arrive", lerpf(3.2, 7.5, power)))
			v = KickSolver.ground_pass(from, target, arrive)
			v = KickSolver.rotate_y(v, rng.randfn(0.0, sig))
			# força errada (passe longo demais/curto) — sob pressão e cansado erra mais (Agente 5B)
			v *= 1.0 + rng.randfn(0.0, sig * 1.8)
		"lob", "cross", "long", "clear", "gk_kick", "gk_throw", "throw_in", "goal_kick", "corner":
			var sk: float = a_long * trait_mod("long_pass_accuracy")
			if kind == "cross" or kind == "corner":
				sk = a_cross * trait_mod("cross_accuracy")
			elif kind == "gk_kick" or kind == "gk_throw" or kind == "goal_kick":
				sk = gk_kick if is_goalkeeper else a_long
			elif kind == "throw_in":
				sk = 0.5 + a_short * 0.5
			var loft: float = float(p.get("loft", 0.55 if kind != "gk_throw" and kind != "throw_in" else 0.15))
			# erro de alcance: cruzamentos e chutões erram bem mais que lançamentos curtos (Agente 5B)
			var base_e: float = 0.018 + 0.07 * (1.08 - sk)
			if kind == "cross" or kind == "corner":
				base_e = 0.03 + 0.11 * (1.08 - sk)
			elif kind == "clear":
				base_e = 0.07 + 0.12 * (1.08 - sk)
			elif kind == "lob" or kind == "long":
				base_e = 0.024 + 0.085 * (1.08 - sk)
			var err_r: float = dist * base_e * press * wf * acc * fat
			var t2: Vector3 = target + Vector3(rng.randfn(0.0, err_r), 0.0, rng.randfn(0.0, err_r))
			t2.y = float(p.get("target_height", Ball.R))
			var ft: float = float(p.get("flight", KickSolver.lob_flight_time(dist, loft)))
			if kind == "gk_throw" and dist < 25.0:
				v = KickSolver.ground_pass(from, t2, 4.0)
				v.y = 0.0
			else:
				if spin_amt != 0.0:
					spin = Vector3(0, -spin_amt * 9.0, 0)
				v = KickSolver.air_to_point(from, t2, ft, spin)
		"header":
			v = Vector3.ZERO
		_:
			# chutes: shoot, power, chip, volley, penalty, free_kick, bicycle
			var fin: float = a_finish * trait_mod("shot_accuracy")
			var dgoal: float = dist
			if dgoal > 20.0:
				fin = lerpf(fin, a_longshot * trait_mod("long_shot_accuracy"), 0.6)
			elif dgoal < 12.0:
				fin *= trait_mod("box_finishing")
			if kind == "penalty":
				fin = a_pen * trait_mod("penalty_accuracy") * (0.8 + 0.2 * a_composure * trait_mod("penalty_composure"))
			elif kind == "free_kick":
				fin = a_fk * trait_mod("free_kick_accuracy")
			var spd: float = lerpf(14.0, 22.0 + 12.0 * a_power, power) * trait_mod("shot_power")
			if kind == "chip":
				spd = lerpf(9.0, 15.0, power)
			var sig2: float = (0.04 + 0.11 * (1.08 - fin)) * (0.6 + power * 0.8) * press * wf * acc * fat
			if kind == "volley":
				sig2 *= 1.5
			var aim: Vector3 = target
			# o erro cresce mais que linearmente com a distância (de longe quase nunca no ângulo) — Agente 5B
			var dk: float = dgoal * (1.0 + dgoal / 26.0) if kind != "penalty" else dgoal
			# + erro mínimo absoluto (de perto também se erra: pressa, bola quicando, goleiro saindo)
			var e0: float = 0.0 if kind == "penalty" or kind == "free_kick" else 0.7 * press * fat
			aim.z += rng.randfn(0.0, sig2 * dk + e0)
			aim.y = maxf(0.1, aim.y + rng.randfn(0.0, sig2 * dk * 0.8 + e0 * 0.6) + maxf(0.0, power - 0.85) * 1.6)
			if spin_amt != 0.0:
				var cmul: float = a_curve * (trait_mod("free_kick_curve") if kind == "free_kick" else 1.0)
				spin = Vector3(0, -spin_amt * (6.0 + 10.0 * cmul), 0)
			if kind == "chip":
				var ft2: float = clampf(dgoal / spd * 1.9, 0.7, 1.8)
				aim.y = 1.2
				spin = Vector3.ZERO
				v = KickSolver.air_to_point(from, aim, ft2, spin)
			else:
				v = KickSolver.shot(from, aim, spd, spin)
	if v.length() < 0.01:
		return
	if not gk_hands and kind != "penalty":
		v = _maybe_mishit(v, kind, press, fat, wf)
	if holding_ball:
		ball.holder = null
	if gk_hands:
		# a bola sai das mãos no ponto de lançamento (dentro do campo): no lateral, segurada de costas para o campo
		# ela ficava além da linha e saía de novo no mesmo passo (laterais em laço) — Agente 5B
		ball.pos = from
	ball.kick(v, spin, self, kind)
	no_touch_t = 0.28
	last_touch_time = ball.time
	var recv: Variant = p.get("receiver", null)
	ball.intended = recv if recv is Footballer else null
	ball_contact.emit(kind)
	if engine:
		engine.on_kick(self, kind, p)


# ------------------------------------------------------------------------------ cabeceio

func _start_header(params: Dictionary) -> bool:
	var t: float = float(params.get("time", 0.25))
	var jump: bool = bool(params.get("jump", true))
	var clip: String = "header_jump" if jump else "header"
	var ap: Dictionary = {"contact_time": clampf(t, 0.12, 0.6)}
	var dur: float = _play(clip, ap)
	if contact_times.is_empty():
		contact_times = PackedFloat32Array([t])
	_begin(Act.HEADER, "header", dur, params)
	lock_t = contact_times[0] + 0.15
	lock_scale = 0.6
	return true


func head_point() -> Vector3:
	var jump: float = 0.0
	if act == Act.HEADER and act_t > 0.05:
		jump = (0.25 + 0.45 * a_jump * trait_mod("jump_height")) * sin(clampf(act_t / maxf(contact_times[0] if contact_times.size() > 0 else 0.4, 0.1), 0.0, 1.0) * PI * 0.5)
	return pos + Vector3(0, 1.72 + jump, 0) + facing * 0.12


func _do_header() -> void:
	if not ball.is_free():
		return
	var hp: Vector3 = head_point()
	if hp.distance_to(ball.pos) > 0.75 + 0.15 * a_jump:
		return
	var target: Vector3 = act_params.get("target", pos + facing * 12.0)
	var to_goal: bool = bool(act_params.get("on_goal", false))
	var hs: float = a_head * trait_mod("header_accuracy")
	var acc: float = engine.accuracy_mult(self) if engine else 1.0
	var sig: float = (0.03 + 0.12 * (1.08 - hs)) * pressure_factor() * acc * fatigue_factor()
	var spd: float = lerpf(8.0, 15.0 + 5.0 * a_strength, float(act_params.get("power", 0.7))) * trait_mod("header_power")
	var aim: Vector3 = target
	var d: float = ball.pos.distance_to(target)
	aim.z += rng.randfn(0.0, sig * d)
	if to_goal:
		aim.y = clampf(aim.y + rng.randfn(0.0, sig * d * 0.6), 0.1, 2.6)
		var v: Vector3 = KickSolver.shot(ball.pos, aim, spd)
		ball.kick(v, Vector3.ZERO, self, "header_shot")
	else:
		aim.y = Ball.R
		var ft: float = clampf(d / spd * 1.3, 0.4, 2.0)
		ball.kick(KickSolver.air_to_point(ball.pos, aim, ft), Vector3.ZERO, self, "header")
	no_touch_t = 0.3
	ball.intended = act_params.get("receiver", null) as Footballer
	ball_contact.emit("header")
	if engine:
		engine.on_kick(self, "header_shot" if to_goal else "header", act_params)


# ------------------------------------------------------------------------------ desarme / carrinho / ombro

func _start_tackle(params: Dictionary) -> bool:
	if tackle_cool > 0.0 or has_ball:
		return false
	var dur: float = _play("tackle", {"contact_time": 0.13})
	if contact_times.is_empty():
		contact_times = PackedFloat32Array([0.13])
	_begin(Act.TACKLE, "tackle", dur, params)
	lock_t = 0.45
	lock_scale = 0.5
	tackle_cool = 0.9
	return true


func _do_tackle() -> void:
	if engine:
		engine.resolve_tackle(self, false)


func _start_slide(params: Dictionary) -> bool:
	if tackle_cool > 0.0 or has_ball:
		return false
	var dir: Vector3 = params.get("dir", facing)
	dir.y = 0.0
	if dir.length_squared() < 0.01:
		dir = facing
	dir = dir.normalized()
	facing = dir
	var dur: float = _play("slide_tackle", {"contact_time": 0.28})
	_begin(Act.SLIDE, "slide", dur, params)
	body_vel = dir * maxf(speed_now + 1.5, 6.0)
	body_t = 0.55
	tackle_cool = 1.6
	return true


func _start_shoulder(params: Dictionary) -> bool:
	if tackle_cool > 0.0:
		return false
	var dur: float = _play("shoulder_charge", {"contact_time": 0.2})
	if contact_times.is_empty():
		contact_times = PackedFloat32Array([0.2])
	_begin(Act.SHOULDER, "shoulder", dur, params)
	tackle_cool = 1.2
	return true


func _do_shoulder() -> void:
	if engine:
		engine.resolve_shoulder(self)


## Cai (falta sofrida, carrinho). dur = tempo no chão.
func fall(dur: float = 1.0) -> void:
	if not on_pitch:
		return
	if has_ball:
		ball.carrier = null
	_play("fall", {})
	_begin(Act.FALL, "fall", dur + 0.6, {})
	down_t = dur
	body_t = 0.0


# ------------------------------------------------------------------------------ dribles

func _start_skill(skill: String, params: Dictionary) -> bool:
	skill = AnimLibrary.strip_accents(skill)
	if not SKILLS.has(skill) or not has_ball:
		return false
	var sd: Dictionary = SKILLS[skill]
	var side_sign: float = float(params.get("side", 1.0 if rng.randf() < 0.5 else -1.0))
	params["side"] = side_sign
	var dur: float = _play(skill, {"foot": "D" if side_sign > 0 else "E"})
	if contact_times.is_empty():
		contact_times = PackedFloat32Array([0.3])
	_begin(Act.SKILL, skill, dur, params)
	lock_t = dur * 0.85
	lock_scale = 0.4
	# chance de falhar o drible acima do nível de estrelas
	var stars: int = int(sd["stars"])
	var success: float = 0.94 * trait_mod("skill_move_success")
	if stars > skill_moves:
		success -= 0.22 * (stars - skill_moves)
	act_params["ok"] = rng.randf() < success
	if engine:
		engine.on_skill_started(self, skill, side_sign)
	return true


func _do_skill_contact(i: int) -> void:
	var sd: Dictionary = SKILLS.get(act_name, {})
	var balls: Array = sd.get("balls", [])
	if i >= balls.size():
		return
	if not has_ball and not _ball_reachable(1.2):
		return
	var side_sign: float = float(act_params.get("side", 1.0))
	var lv: Vector3 = balls[i]
	var right: Vector3 = facing.cross(Vector3.UP)
	var v: Vector3 = right * (lv.x * side_sign) + Vector3.UP * lv.y + facing * lv.z
	if not bool(act_params.get("ok", true)) and i == balls.size() - 1:
		v = KickSolver.rotate_y(v, rng.randf_range(-1.2, 1.2)) * rng.randf_range(0.6, 1.6)
	v *= 0.92 + 0.12 * a_dribble
	ball.kick(v + vel_h * 0.3, Vector3.ZERO, self, "skill")
	no_touch_t = 0.12 if i < balls.size() - 1 else 0.22
	if i == balls.size() - 1:
		var bv: Vector3 = sd.get("body", Vector3.ZERO)
		body_vel = right * (bv.x * side_sign) + facing * bv.z
		body_t = clampf(act_dur - act_t, 0.15, 0.4)
		if act_name == "arrancada":
			boost_t = 1.4
		if engine:
			engine.on_skill_contact(self, act_name)


# ------------------------------------------------------------------------------ goleiro

## params: target (Vector3 ponto de interceptação no mundo), time (s até a bola chegar).
func _start_dive(params: Dictionary) -> bool:
	var target: Vector3 = params.get("target", pos + facing.cross(Vector3.UP) * 2.0 + Vector3(0, 0.6, 0))
	var t: float = clampf(float(params.get("time", 0.4)), 0.12, 1.0)
	var rel: Vector3 = target - pos
	var right: Vector3 = facing.cross(Vector3.UP)
	var lat: float = rel.dot(right)
	var h: float = target.y
	var clip: String
	if absf(lat) < 0.7 and h > 1.75:
		clip = "gk_dive_high"
	elif absf(lat) < 0.6 and h < 0.6:
		clip = "gk_save_low"
	elif absf(lat) < 0.5:
		clip = "gk_catch"
	elif h < 0.45:
		clip = "gk_dive_low"
		params["side"] = "right" if lat > 0 else "left"
	else:
		clip = "gk_dive_right" if lat > 0 else "gk_dive_left"
	dive_height = clampf((h - 0.9) / 1.3, -1.0, 1.0)
	var ap: Dictionary = {"contact_time": t, "height": dive_height}
	if params.has("side"):
		ap["side"] = params["side"]
	var dur: float = _play(clip, ap)
	var reach_speed: float = (3.6 + 2.6 * gk_dive) * trait_mod("gk_dive_speed") * trait_mod("gk_reach")
	var hor := Vector3(rel.x, 0, rel.z)
	# o corpo vai até onde as mãos alcançam o ponto (mãos ~0,8 m além do centro)
	var need: float = maxf(hor.length() - 0.75, 0.0)
	var sp: float = minf(need / maxf(t, 0.15), reach_speed)
	dive_dir = hor.normalized() if hor.length() > 0.05 else Vector3.ZERO
	if clip == "gk_catch" or clip == "gk_save_low" or clip == "gk_dive_high":
		_begin(Act.GK_CATCH if clip == "gk_catch" else Act.DIVE, clip, dur, params)
		body_vel = dive_dir * minf(sp, 2.5)
		body_t = minf(t, 0.35)
		if clip == "gk_dive_high":
			down_t = 0.0
	else:
		_begin(Act.DIVE, clip, dur, params)
		body_vel = dive_dir * sp
		body_t = clampf(t + 0.15, 0.25, 0.7)
	lock_t = dur * 0.6
	return true


func _start_gk_claim(action: String, params: Dictionary) -> bool:
	var clip: String = "gk_catch" if action == "gk_catch" else "gk_punch"
	var t: float = clampf(float(params.get("time", 0.3)), 0.12, 0.8)
	var dur: float = _play(clip, {"contact_time": t})
	_begin(Act.GK_CATCH, clip, dur, params)
	lock_t = t
	lock_scale = 0.8
	return true


# ------------------------------------------------------------------------------ braços (mão na bola — Agente 5B)

## Pontos dos braços no mundo: [ombroE, cotoveloE, mãoE, ombroD, cotoveloD, mãoD] (update_arms()).
var arm_pts: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
## Abertura dos braços 0..1 por lado (0 = junto ao corpo, 1 = aberto/acima do ombro) — usado para a intenção.
var arm_spread: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
## >= 0 força a abertura dos braços na aproximação (testes/cenários); -1 = pela pose.
var arm_spread_override: float = -1.0


## Atualiza arm_pts/arm_spread: pelos ossos UpperArm/Forearm/Hand do esqueleto quando há avatar (pose real
## animada); sem avatar (simulação headless) por uma aproximação da pose a partir da ação atual.
func update_arms() -> void:
	var right: Vector3 = facing.cross(Vector3.UP).normalized()
	var sk: Skeleton3D = avatar.skeleton if avatar != null and arm_spread_override < 0.0 else null
	if sk != null and sk.get_bone_count() >= 13:
		var gt: Transform3D = sk.global_transform
		for s: int in 2:
			var b0: int = 6 if s == 0 else 10    # UpperArmL / UpperArmR (ordem fixa do rig, AnimLibrary.BONES)
			var sh: Vector3 = gt * sk.get_bone_global_pose(b0).origin
			var el: Vector3 = gt * sk.get_bone_global_pose(b0 + 1).origin
			var wr: Vector3 = gt * sk.get_bone_global_pose(b0 + 2).origin
			var hand: Vector3 = wr + (wr - el).normalized() * 0.09
			arm_pts[s * 3] = sh
			arm_pts[s * 3 + 1] = el
			arm_pts[s * 3 + 2] = hand
			arm_spread[s] = _spread_of(sh, hand)
		return
	var sp: float = arm_spread_override if arm_spread_override >= 0.0 else _pose_spread()
	for s: int in 2:
		var sg: float = -1.0 if s == 0 else 1.0
		var sh2: Vector3 = pos + Vector3(0, 1.42 if act != Act.SLIDE else 0.55, 0) + right * sg * 0.2
		var dir: Vector3 = right * sg * sp + Vector3.DOWN * (1.0 - sp) + Vector3.UP * maxf(sp - 0.6, 0.0) * 2.0
		dir = dir.normalized()
		arm_pts[s * 3] = sh2
		arm_pts[s * 3 + 1] = sh2 + dir * 0.3
		arm_pts[s * 3 + 2] = sh2 + dir * 0.62
		arm_spread[s] = sp


## Abertura medida: mão longe do eixo do tronco (na horizontal) ou acima do ombro.
func _spread_of(shoulder: Vector3, hand: Vector3) -> float:
	var lat: float = Vector2(hand.x - pos.x, hand.z - pos.z).length()
	var s: float = clampf((lat - 0.32) / 0.38, 0.0, 1.0)
	if hand.y > shoulder.y + 0.05:
		s = maxf(s, clampf(0.6 + (hand.y - shoulder.y) * 1.5, 0.0, 1.0))
	return s


## Abertura aproximada pela ação (sem esqueleto): impulsão de cabeceio e carrinho abrem os braços.
func _pose_spread() -> float:
	match act:
		Act.HEADER:
			return 0.36 + 0.18 * a_aggression    # jogador agressivo abre mais os braços na impulsão
		Act.SLIDE:
			return 0.5
		Act.SHOULDER:
			return 0.4
		Act.KICK, Act.TACKLE:
			return 0.32
		Act.SKILL:
			return 0.3
	if jockey:
		return 0.38
	return 0.22 if sprinting else 0.12


## Segmento das mãos/corpo do goleiro para defesa (mundo). Devolve [a, b, raio] via membros temporários.
var save_a: Vector3
var save_b: Vector3
var save_r: float


func update_save_volume() -> void:
	if act == Act.DIVE and act_t < act_dur * 0.85:
		var hh: float = 0.55 + (dive_height + 1.0) * 0.55
		save_a = pos + Vector3(0, 0.35, 0)
		save_b = pos + dive_dir * 0.95 + Vector3(0, hh, 0)
		if act_name == "gk_dive_high":
			save_b = pos + Vector3(0, 2.25 + 0.35 * a_jump, 0) + dive_dir * 0.3
		save_r = 0.4 * trait_mod("gk_reach")
	elif act == Act.GK_CATCH:
		save_a = pos + Vector3(0, 0.3, 0)
		save_b = pos + Vector3(0, 2.3 + 0.3 * a_jump, 0) + facing * 0.3
		save_r = 0.45
	else:
		save_a = pos + Vector3(0, 0.15, 0)
		save_b = pos + Vector3(0, 1.95, 0)
		save_r = 0.45


# ------------------------------------------------------------------------------ comemorações

func _start_celebration(n: String) -> bool:
	n = AnimLibrary.strip_accents(n)
	if not n in CELEBRATIONS:
		n = CELEBRATIONS[rng.randi() % CELEBRATIONS.size()]
	var dur: float = _play("celebrate_" + n, {"loops": 2})
	_begin(Act.CELEBRATE, "celebrate_" + n, maxf(dur, 1.5), {})
	celebrating = true
	return true


func play_anim(n: String, params: Dictionary = {}) -> float:
	_note_replay(n, params)
	if anim != null:
		return anim.play(n, params)
	return PlayerAnimator.action_duration(n)


func stop_anim() -> void:
	if anim != null:
		anim.stop(0.15)
