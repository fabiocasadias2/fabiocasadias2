class_name PlayerAnimator
extends Node
## Animação procedural dos personagens (Animador). Um por PlayerAvatar (jogador, goleiro, árbitro, técnico...).
##
## USO
##   var anim := PlayerAnimator.new()
##   footballer.add_child(anim)
##   anim.setup(avatar)
##   # todo frame (velocidade no espaço LOCAL do avatar: x = direita, -z = frente, m/s do mundo):
##   anim.set_locomotion(avatar.global_basis.inverse() * velocity, sprinting, has_ball)
##   # ações (retorna a duração em segundos):
##   var dur := anim.play("shoot", {"foot": "D", "power": 0.8, "contact_time": 0.3, "ball_local": bola_local})
##   anim.contact.connect(_on_contact)       # momento do toque -> o motor aplica o impulso na bola
##   anim.finished.connect(_on_anim_done)
##   anim.look_at_target(bola.global_position)
##
## CAMADAS (avaliadas nesta ordem, sem alocação por frame)
##   1. Locomoção paramétrica: ciclo de passada por velocidade (parado/respiração, andar, trote, corrida, sprint),
##      direção qualquer (de costas, lateral com passo cruzado), pés por IK de 2 ossos seguindo uma trajetória
##      plantada no chão (a cadência e o comprimento do passo vêm da velocidade => sem pé deslizando), quadril
##      que sobe/desce pelo alcance das pernas, inclinação nas curvas, frenagem (corpo para trás), balanço de
##      braços, condução de bola (passos curtos, toques no pé preferido => sinal dribble_touch).
##   2. Ação (clip de AnimLibrary): corpo inteiro ou só membros superiores (mesclado com a locomoção), com
##      mistura de entrada/saída e crossfade entre ações, ajuste ao chão (ajoelhar/deitar), IK do pé para a bola
##      no contato (params.ball_local), força (params.power), direção (params.direction), pé (params.foot).
##   3. Olhar (cabeça/pescoço) para um alvo no mundo.
## LOD: set_update_rate(hz) e set_detail(0..2) (ou set_detail_for_distance(m)).

signal contact()                                   ## toque na bola (1 por contato do clip)
signal contact_at(index: int, bone: String)        ## idem, com índice do contato e osso (FootR, Head...)
signal finished(action: String)                    ## fim da ação (para laços: ao parar / após params.loops)
signal action_started(action: String)
signal dribble_touch(foot: String)                 ## toque de condução durante a locomoção com bola ("L"/"R")

const PARENTS: PackedInt32Array = [-1, 0, 1, 2, 3, 2, 5, 6, 7, 2, 9, 10, 11, 0, 13, 14, 0, 16, 17]
const HIPS := 0
const SPINE := 1
const CHEST := 2
const NECK := 3
const HEAD := 4
const SHOULDER_L := 5
const UARM_L := 6
const FARM_L := 7
const HAND_L := 8
const SHOULDER_R := 9
const UARM_R := 10
const FARM_R := 11
const HAND_R := 12
const THIGH_L := 13
const SHIN_L := 14
const FOOT_L := 15
const THIGH_R := 16
const SHIN_R := 17
const FOOT_R := 18

## Tabelas da passada por velocidade (m/s do mundo).
const SPEEDS: Array[float] = [0.0, 1.0, 1.6, 2.6, 4.0, 5.5, 7.0, 8.5, 10.0]
const CADENCE: Array[float] = [1.7, 1.8, 2.0, 2.45, 2.65, 2.8, 3.0, 3.25, 3.4]     # passos/s
const DUTY: Array[float] = [0.6, 0.6, 0.58, 0.38, 0.33, 0.28, 0.23, 0.2, 0.18]     # fração de apoio
const LIFT: Array[float] = [0.05, 0.07, 0.09, 0.2, 0.28, 0.34, 0.4, 0.46, 0.48]   # altura do pé no balanço
const DROP: Array[float] = [0.015, 0.012, 0.015, 0.06, 0.08, 0.09, 0.1, 0.105, 0.105]  # quadril abaixa
const BOB: Array[float] = [0.0, 0.012, 0.016, -0.02, -0.03, -0.035, -0.035, -0.035, -0.03]
const LEAN: Array[float] = [0.0, 0.03, 0.05, 0.12, 0.17, 0.22, 0.28, 0.34, 0.36]  # rad à frente
const ARM_AMP: Array[float] = [0.0, 0.22, 0.3, 0.48, 0.58, 0.68, 0.78, 0.85, 0.88]
const ELBOW: Array[float] = [0.2, 0.25, 0.3, 1.15, 1.35, 1.42, 1.48, 1.5, 1.5]
const PELVIS_YAW: Array[float] = [0.0, 0.07, 0.09, 0.11, 0.12, 0.13, 0.14, 0.15, 0.15]
const FOOT_X: Array[float] = [0.14, 0.11, 0.1, 0.085, 0.075, 0.07, 0.065, 0.06, 0.06]
const STANCE_BACK: Array[float] = [0.0, 0.0, 0.02, 0.06, 0.08, 0.1, 0.12, 0.13, 0.13]
const TOE_OFF: Array[float] = [0.0, 0.45, 0.55, 0.7, 0.8, 0.85, 0.9, 0.95, 0.95]

const FOOT_TOE := 0.13          # do tornozelo até a base dos dedos (m, esqueleto)

var avatar: PlayerAvatar
var skeleton: Skeleton3D
## true: quem chama faz advance(dt) (vitrine/testes); false: _process anima sozinho.
var manual_update: bool = false
## Pé preferido ("R"/"L") — usado quando params.foot não vem.
var preferred_foot: String = "R"
## Postura de marcação (jockey): mais baixo, braços abertos, passos curtos.
var jockey: bool = false
## true: o deslocamento horizontal das ações (mergulho, carrinho...) NÃO move o avatar; acumula para
## consume_root_motion() (o motor move o CharacterBody). false: aplicado no quadril (vitrine/cutscenes).
var extract_root_motion: bool = false
## Mostra objetos de apoio (bola na mão do goleiro/lateral) — o motor usa a bola real; a vitrine liga.
var show_ball_prop: bool = false

var update_hz: float = 0.0
var detail: int = 0
var _hz_explicit: bool = false
var _accum: float = 0.0
var _ready_ok: bool = false

# --- entrada de locomoção
var _vel_in: Vector3 = Vector3.ZERO
var _sprint_in: bool = false
var _ball_in: bool = false
# --- estado suavizado
var _vel: Vector3 = Vector3.ZERO
var _speed: float = 0.0
var _dir: Vector3 = Vector3(0, 0, -1)
var _phase: float = 0.0
var _cycle: int = 0
var _accel: float = 0.0
var _roll: float = 0.0
var _turn: float = 0.0
var _prev_yaw: float = 0.0
var _has_prev_yaw: bool = false
var _time: float = 0.0
var _sprint_w: float = 0.0
var _ball_w: float = 0.0
var _jockey_w: float = 0.0
var _touched_cycle: int = -1

# --- ação
var _clip: AnimLibrary.Clip = null
var _action: String = ""
var _ct: float = 0.0
var _elapsed: float = 0.0
var _rate1: float = 1.0
var _rate2: float = 1.0
var _next_contact: int = 0
var _act_w: float = 0.0
var _ending: bool = false
var _held: bool = false
var _finished_sent: bool = false
var _loops_left: int = 0
var _power_k: float = 1.0
var _aim: float = 0.0
var _height: float = 0.0
var _ball_sk: Vector3 = Vector3.INF
var _clip_ball: Vector3 = Vector3.INF
var _tmp: Array[Quaternion] = []
var _root_prev: Vector3 = Vector3.ZERO
var _root_accum: Vector3 = Vector3.ZERO
var _prop: Node3D = null
var _clip_blend_out_override: float = -1.0
var _props: Dictionary = {}

# --- crossfade
var _snap: Array[Quaternion] = []
var _snap_hips: Vector3 = Vector3.ZERO
var _snap_w: float = 0.0
var _snap_rate: float = 8.0

# --- olhar
var _look_world: Vector3 = Vector3.ZERO
var _look_on: bool = false
var _look_w: float = 0.0
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0

# --- buffers (pré-alocados)
var _loco: Array[Quaternion] = []
var _out: Array[Quaternion] = []
var _gq: Array[Quaternion] = []
var _gp: PackedVector3Array = PackedVector3Array()
var _rest: PackedVector3Array = PackedVector3Array()
var _loco_hips: Vector3 = Vector3.ZERO
var _out_hips: Vector3 = Vector3.ZERO
var _scale: float = 1.0
var _ankle_h: float = 0.1
var _ankle_z: float = 0.07
var _rest_key: Vector3 = Vector3.ZERO
var _bidx: PackedInt32Array = PackedInt32Array()
var _leg_a: PackedFloat32Array = PackedFloat32Array([0.4, 0.4])
var _leg_b: PackedFloat32Array = PackedFloat32Array([0.42, 0.42])
var _thigh_b0i: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _shin_b0i: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _ik_thigh_g: Quaternion = Quaternion.IDENTITY
var _ik_shin_g: Quaternion = Quaternion.IDENTITY
var _foot_t: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _foot_pitch: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])


func _init() -> void:
	for i: int in AnimLibrary.BONE_COUNT:
		_loco.append(Quaternion.IDENTITY)
		_out.append(Quaternion.IDENTITY)
		_gq.append(Quaternion.IDENTITY)
		_snap.append(Quaternion.IDENTITY)
		_tmp.append(Quaternion.IDENTITY)
	_gp.resize(AnimLibrary.BONE_COUNT)
	_rest.resize(AnimLibrary.BONE_COUNT)


# ================================================================================================ API

func setup(av: PlayerAvatar) -> void:
	if avatar and avatar.rebuilt.is_connected(_on_rebuilt):
		avatar.rebuilt.disconnect(_on_rebuilt)
	avatar = av
	if avatar == null:
		skeleton = null
		_ready_ok = false
		return
	avatar.rebuilt.connect(_on_rebuilt)
	_on_rebuilt()
	# escalona as atualizações com taxa reduzida entre personagens
	_accum = float(get_instance_id() % 97) / 97.0 * 0.05
	_phase = float(get_instance_id() % 31) / 31.0
	advance(0.0)


func _on_rebuilt() -> void:
	skeleton = avatar.skeleton if avatar else null
	_props.clear()
	_prop = null
	_ready_ok = skeleton != null
	if _ready_ok:
		# ossos resolvidos por NOME (contrato do rig), independente da ordem interna do Skeleton3D
		_bidx.resize(AnimLibrary.BONE_COUNT)
		for i: int in AnimLibrary.BONE_COUNT:
			_bidx[i] = skeleton.find_bone(AnimLibrary.BONES[i])
			if _bidx[i] < 0:
				push_warning("PlayerAnimator: osso '%s' ausente no esqueleto" % AnimLibrary.BONES[i])
				_ready_ok = false
	_rest_key = Vector3.INF
	if _ready_ok:
		_refresh_rest()


## velocity_local: velocidade no espaço local do avatar (m/s; -Z = frente). sprinting/has_ball: estado do motor.
func set_locomotion(velocity_local: Vector3, sprinting: bool, has_ball: bool) -> void:
	_vel_in = Vector3(velocity_local.x, 0.0, velocity_local.z)
	_sprint_in = sprinting
	_ball_in = has_ball


func set_preferred_foot(foot: String) -> void:
	preferred_foot = _foot_code(foot, "R")


## Executa uma ação. Retorna a duração (s). Parâmetros (todos opcionais):
##   foot: "D"/"E"/"R"/"L"/"direito"/"esquerdo" (padrão = preferred_foot) — espelha o clip;
##   side: "left"/"right"/"esquerda"/"direita" (alias de foot para gk_step_side, tackle etc.);
##   contact_time: s até o 1º toque (o clip acelera/desacelera a preparação para tocar nesse instante);
##   speed: escala de tempo (1); power: 0..1 (amplitude da preparação/finalização); direction: Vector3 local
##   (ou Vector2 x/frente, ou ângulo em rad, +esquerda) — gira tronco/perna; ball_local: posição da bola no
##   espaço local do avatar no contato (IK do pé); height: -1..1 (goleiro: mergulho mais baixo/alto);
##   loops: nº de repetições para ações em laço (0 = até stop()); color: "amarelo"/"vermelho" (cartão).
## Escreve de volta em params: duration, contact_times (PackedFloat32Array, s desde o início).
func play(action: String, params: Dictionary = {}) -> float:
	var n: String = AnimLibrary.resolve(action)
	if n.is_empty():
		push_warning("PlayerAnimator: ação desconhecida '%s'" % action)
		return 0.0
	var foot: String = _foot_code(str(params.get("foot", params.get("side", preferred_foot))), preferred_foot)
	var clip: AnimLibrary.Clip = AnimLibrary.get_clip(n, foot)
	if clip == null:
		return 0.0
	if _clip != null and _act_w > 0.01:
		for i: int in AnimLibrary.BONE_COUNT:
			_snap[i] = _out[i]
		_snap_hips = _out_hips
		_snap_w = 1.0
		_snap_rate = 1.0 / maxf(clip.blend_in, 0.05)
	if _clip != null and not _finished_sent:
		var old: String = _action
		_finished_sent = true
		finished.emit(old)
	_clip = clip
	_action = n
	_ct = 0.0
	_elapsed = 0.0
	_next_contact = 0
	_ending = false
	_held = false
	_finished_sent = false
	_act_w = 0.0 if _snap_w <= 0.0 else 1.0
	_root_prev = Vector3.ZERO
	var speed: float = maxf(float(params.get("speed", 1.0)), 0.05)
	_rate1 = speed
	_rate2 = speed
	var c0: float = clip.contacts[0] if clip.contacts.size() > 0 else -1.0
	var req: float = float(params.get("contact_time", -1.0))
	if c0 > 0.0 and req > 0.0:
		_rate1 = clampf(c0 / req, 0.35, 3.0)
	var power: float = clampf(float(params.get("power", 0.5)), 0.0, 1.0)
	_power_k = lerpf(0.86, 1.1, power)
	_aim = _parse_aim(params.get("direction", 0.0))
	_height = clampf(float(params.get("height", 0.0)), -1.0, 1.0)
	_loops_left = int(params.get("loops", 0))
	var bl: Variant = params.get("ball_local", null)
	_ball_sk = (bl as Vector3) / _scale if bl is Vector3 else Vector3.INF
	_clip_ball = Vector3.INF
	if _ball_sk != Vector3.INF and c0 >= 0.0 and _ready_ok:
		_clip_ball = clip.ball / _scale if clip.ball != Vector3.INF else expected_ball_position(clip) / _scale
	if n == "ref_card" and not params.has("color") and (action.contains("vermelho") or action.contains("red")):
		params["color"] = "vermelho"
	_set_prop(clip, params)
	var dur: float = clip.duration / _rate2
	var cts := PackedFloat32Array()
	if c0 > 0.0:
		dur = c0 / _rate1 + (clip.duration - c0) / _rate2
		for c: float in clip.contacts:
			cts.append(c / _rate1 if c <= c0 else c0 / _rate1 + (c - c0) / _rate2)
	params["duration"] = dur
	params["contact_times"] = cts
	action_started.emit(n)
	return dur


## Para a ação atual (laços/poses mantidas) com mistura de saída.
func stop(blend: float = -1.0) -> void:
	if _clip == null:
		return
	if blend >= 0.0:
		_clip_blend_out_override = maxf(blend, 0.01)
	_ending = true
	_held = false
	if not _finished_sent:
		_finished_sent = true
		finished.emit(_action)


func is_playing() -> bool:
	return _clip != null and not _ending


func current_action() -> String:
	return _action if _clip != null else ""


## Tempo do clip atual (s, tempo do clip).
func action_time() -> float:
	return _ct


## Duração natural (speed 1) de uma ação, sem tocá-la.
static func action_duration(action: String) -> float:
	var c: AnimLibrary.Clip = AnimLibrary.get_clip(action)
	return c.duration if c else 0.0


## Momentos de contato naturais (s) de uma ação.
static func action_contacts(action: String) -> PackedFloat32Array:
	var c: AnimLibrary.Clip = AnimLibrary.get_clip(action)
	return c.contacts.duplicate() if c else PackedFloat32Array()


func look_at_target(world_pos: Vector3) -> void:
	_look_world = world_pos
	_look_on = true


func clear_look() -> void:
	_look_on = false


## Taxa de atualização (Hz). 0 = todo frame. Sobrepõe a taxa padrão do nível de detalhe.
func set_update_rate(hz: float) -> void:
	update_hz = maxf(hz, 0.0)
	_hz_explicit = hz > 0.0


## 0 = completo; 1 = sem IK de contato/olhar/inclinação fina, 30 Hz; 2 = mínimo, 12 Hz.
func set_detail(level: int) -> void:
	detail = clampi(level, 0, 2)
	if not _hz_explicit:
		update_hz = [0.0, 30.0, 12.0][detail]


## Conveniência: detalhe pela distância à câmera (m) — < 15 completo, < 40 médio, além mínimo.
func set_detail_for_distance(dist: float) -> void:
	set_detail(0 if dist < 15.0 else (1 if dist < 40.0 else 2))


## Deslocamento horizontal acumulado das ações (espaço local do avatar, m) desde a última chamada,
## quando extract_root_motion = true.
func consume_root_motion() -> Vector3:
	var r: Vector3 = _root_accum * _scale
	_root_accum = Vector3.ZERO
	return r


## Pose atual (rotações locais por osso, ordem de AnimLibrary.BONES). Não modifique.
func get_pose() -> Array[Quaternion]:
	return _out


func get_hips_position() -> Vector3:
	return _out_hips


## Vai para o tempo t (s de clip) da ação atual e avalia já (vitrine/tira de quadros/testes).
func seek(t: float) -> void:
	if _clip == null:
		return
	_ct = clampf(t, 0.0, _clip.duration)
	_next_contact = 0
	while _next_contact < _clip.contacts.size() and _clip.contacts[_next_contact] <= _ct:
		_next_contact += 1
	_elapsed = 10.0
	_act_w = 1.0
	_snap_w = 0.0
	if _prop and _clip.prop_release:
		_prop.visible = _next_contact == 0
	_evaluate(0.0)


## Força a fase da passada (0..1) — vitrine/testes.
func set_phase(p: float) -> void:
	_phase = fposmod(p, 1.0)


## Ajusta direto o estado suavizado (sem rampa) — vitrine/testes.
func snap_locomotion() -> void:
	_vel = _vel_in / _scale
	_speed = _vel.length() * _scale
	if _speed > 0.05:
		_dir = _vel.normalized()
	_sprint_w = 1.0 if _sprint_in else 0.0
	_ball_w = 1.0 if _ball_in else 0.0
	_jockey_w = 1.0 if jockey else 0.0
	_accel = 0.0


# ================================================================================================ laço

func _process(delta: float) -> void:
	if manual_update or not _ready_ok:
		return
	advance(delta)


## Avança dt segundos: eventos (contato/fim) e fase sempre; a pose só é recalculada na taxa do LOD.
func advance(dt: float) -> void:
	if not _ready_ok:
		return
	_update_inputs(dt)
	_advance_action(dt)
	var eval_dt: float = dt
	if update_hz > 0.0 and dt > 0.0:
		_accum += dt
		var step: float = 1.0 / update_hz
		if _accum < step:
			return
		eval_dt = _accum
		_accum = fmod(_accum, step)
	if not is_equal_approx(skeleton.get_bone_rest(_bidx[0]).origin.y, _rest_key.y) or \
			not is_equal_approx(_rig_scale(), _scale):
		_refresh_rest()
	_evaluate(eval_dt)


func _refresh_rest() -> void:
	for i: int in AnimLibrary.BONE_COUNT:
		_rest[i] = skeleton.get_bone_rest(_bidx[i]).origin
	_rest_key = _rest[0]
	_scale = _rig_scale()
	_ankle_h = _rest[0].y + _rest[THIGH_R].y + _rest[SHIN_R].y + _rest[FOOT_R].y
	_ankle_z = _rest[0].z + _rest[THIGH_R].z + _rest[SHIN_R].z + _rest[FOOT_R].z
	for s: int in 2:
		var th: int = THIGH_L if s == 0 else THIGH_R
		var a_off: Vector3 = _rest[th + 1]
		var b_off: Vector3 = _rest[th + 2]
		_leg_a[s] = a_off.length()
		_leg_b[s] = b_off.length()
		_thigh_b0i[s] = _frame(a_off.normalized()).transposed()
		_shin_b0i[s] = _frame(b_off.normalized()).transposed()


## Escala uniforme entre o avatar e o esqueleto (altura do personagem). Só depende do esqueleto estar sob o avatar.
func _rig_scale() -> float:
	var s: float = skeleton.global_basis.get_scale().x / maxf(avatar.global_basis.get_scale().x, 0.0001) \
		if skeleton.is_inside_tree() and avatar.is_inside_tree() else 1.0
	return s if s > 0.01 else 1.0


static func _frame(u: Vector3) -> Basis:
	var x: Vector3 = (Vector3.RIGHT - u * u.x).normalized()
	return Basis(x, u, x.cross(u))


func _update_inputs(dt: float) -> void:
	if dt <= 0.0:
		return
	_time += dt
	var k: float = 1.0 - exp(-dt * 10.0)
	var target: Vector3 = _vel_in / _scale
	var old_speed: float = _speed
	var old_dir: Vector3 = _dir
	_vel = _vel.lerp(target, k)
	_speed = _vel.length() * _scale
	if _speed > 0.05:
		_dir = _vel / (_speed / _scale)
	var a: float = (_speed - old_speed) / dt
	_accel = lerpf(_accel, a, 1.0 - exp(-dt * 6.0))
	var ks: float = 1.0 - exp(-dt * 4.0)
	_sprint_w = lerpf(_sprint_w, 1.0 if _sprint_in else 0.0, ks)
	_ball_w = lerpf(_ball_w, 1.0 if _ball_in else 0.0, ks)
	_jockey_w = lerpf(_jockey_w, 1.0 if jockey else 0.0, ks)
	# taxa de giro: corpo (yaw global) + giro da direção da velocidade local
	var yaw: float = avatar.global_rotation.y if avatar.is_inside_tree() else 0.0
	var w_body: float = 0.0
	if _has_prev_yaw:
		w_body = wrapf(yaw - _prev_yaw, -PI, PI) / dt
	_prev_yaw = yaw
	_has_prev_yaw = true
	var w_dir: float = 0.0
	if _speed > 0.5 and old_speed > 0.5:
		w_dir = old_dir.signed_angle_to(_dir, Vector3.UP) / dt
	_turn = lerpf(_turn, clampf(w_body + w_dir, -8.0, 8.0), 1.0 - exp(-dt * 8.0))
	# fase da passada
	var cad: float = _cadence()
	var prev_phase: float = _phase
	_phase += dt * cad * 0.5
	if _phase >= 1.0:
		_phase -= floorf(_phase)
		_cycle += 1
	# toque de condução (pé preferido, perto do fim do balanço)
	if _ball_w > 0.5 and _speed > 0.4:
		var every: int = 1 if _speed < 6.0 else 2
		var foot_r: bool = preferred_foot == "R"
		var touch_ph: float = _touch_phase(foot_r)
		var crossed: bool = (prev_phase < touch_ph and _phase >= touch_ph) or \
			(prev_phase > _phase and (touch_ph >= prev_phase or touch_ph < _phase))
		if crossed and _cycle % every == 0 and _touched_cycle != _cycle:
			_touched_cycle = _cycle
			dribble_touch.emit(preferred_foot)


func _cadence() -> float:
	var lat: float = absf(_dir.x)
	return _table(CADENCE, _speed) * (1.0 + 0.08 * _ball_w + 0.15 * _jockey_w + 0.4 * lat * smoothstep(0.5, 2.0, _speed))


func _touch_phase(foot_r: bool) -> float:
	var duty: float = _table(DUTY, _speed)
	var p: float = duty + (1.0 - duty) * 0.85
	return fposmod(p + (0.0 if foot_r else 0.5), 1.0)


func _advance_action(dt: float) -> void:
	if _clip == null:
		_snap_w = maxf(0.0, _snap_w - dt * _snap_rate)
		return
	_snap_w = maxf(0.0, _snap_w - dt * _snap_rate)
	_elapsed += dt
	if _ending:
		var bo: float = _clip_blend_out_override if _clip_blend_out_override > 0.0 else _clip.blend_out
		_act_w -= dt / maxf(bo, 0.01)
		if _act_w <= 0.0:
			_act_w = 0.0
			_clip = null
			_action = ""
			_clip_blend_out_override = -1.0
			_set_prop(null, {})
		return
	if _held:
		_act_w = minf(1.0, _act_w + dt / maxf(_clip.blend_in, 0.01))
		if _speed > 1.3:
			stop()
		return
	_act_w = minf(1.0, _act_w + dt / maxf(_clip.blend_in, 0.01))
	var c0: float = _clip.contacts[0] if _clip.contacts.size() > 0 else -1.0
	var rate: float = _rate1 if (c0 > 0.0 and _ct < c0) else _rate2
	_ct += dt * rate
	_emit_contacts()
	if _ct >= _clip.duration:
		if _clip.loop and _loops_left != 1:
			if _loops_left > 1:
				_loops_left -= 1
			_ct = fmod(_ct, _clip.duration)
			_next_contact = 0
			_emit_contacts()
		else:
			_ct = _clip.duration
			_finished_sent = true
			var nm: String = _action
			if _clip.hold:
				_held = true
			else:
				_ending = true
			finished.emit(nm)


func _emit_contacts() -> void:
	while _clip != null and _next_contact < _clip.contacts.size() and _ct >= _clip.contacts[_next_contact]:
		var i: int = _next_contact
		_next_contact += 1
		if i == 0 and _clip.prop_release and _prop:
			_prop.visible = false
		contact.emit()
		contact_at.emit(i, _clip.contact_bones[i])


# ================================================================================================ avaliação

func _evaluate(dt: float) -> void:
	_compute_locomotion()
	for i: int in AnimLibrary.BONE_COUNT:
		_out[i] = _loco[i]
	_out_hips = _loco_hips
	if _clip != null and _act_w > 0.0:
		_apply_clip()
	if _snap_w > 0.0:
		var sw: float = _snap_w * _snap_w * (3.0 - 2.0 * _snap_w)
		for i: int in AnimLibrary.BONE_COUNT:
			_out[i] = _out[i].slerp(_snap[i], sw)
		_out_hips = _out_hips.lerp(_snap_hips, sw)
	_apply_look(dt)
	for i: int in AnimLibrary.BONE_COUNT:
		skeleton.set_bone_pose_rotation(_bidx[i], _out[i])
	skeleton.set_bone_pose_position(_bidx[0], _out_hips)


static func _table(tab: Array[float], v: float) -> float:
	if v <= SPEEDS[0]:
		return tab[0]
	var n: int = SPEEDS.size()
	if v >= SPEEDS[n - 1]:
		return tab[n - 1]
	var i: int = 0
	while v > SPEEDS[i + 1]:
		i += 1
	var w: float = (v - SPEEDS[i]) / (SPEEDS[i + 1] - SPEEDS[i])
	return lerpf(tab[i], tab[i + 1], w)


func _compute_locomotion() -> void:
	var v: float = _speed
	var dir: Vector3 = _dir
	var back: float = maxf(0.0, dir.z)                # andando de costas
	var lat: float = absf(dir.x)                      # lateral
	var move_w: float = smoothstep(0.05, 0.7, v)
	var cad: float = _cadence()
	var duty: float = _table(DUTY, v)
	var cycle_t: float = 2.0 / cad
	var stride: float = (v / _scale) * duty * cycle_t   # deslocamento do pé de apoio (sem deslizar)
	var lift: float = _table(LIFT, v) * smoothstep(0.05, 0.6, v) * (1.0 - 0.35 * back) * (1.0 - 0.4 * _ball_w) \
		* (1.0 - 0.3 * _jockey_w)
	var drop: float = _table(DROP, v) + 0.025 * _ball_w + 0.12 * _jockey_w
	var bob: float = _table(BOB, v)
	var lean: float = _table(LEAN, v) * (1.0 - 1.1 * back) * (1.0 - 0.5 * lat) + 0.05 * _sprint_w + 0.06 * _ball_w \
		+ 0.18 * _jockey_w
	lean += clampf(_accel * 0.035, -0.28, 0.1) * move_w      # arrancada (à frente) / frenagem (para trás)
	var arm: float = _table(ARM_AMP, v) * (1.0 + 0.12 * _sprint_w) * (1.0 - 0.45 * lat) * (1.0 - 0.6 * _jockey_w)
	var elbow: float = _table(ELBOW, v)
	var pyaw: float = _table(PELVIS_YAW, v) * (1.0 - 0.6 * lat)
	var fx: float = _table(FOOT_X, v) + 0.06 * _jockey_w + 0.05 * lat
	var sback: float = _table(STANCE_BACK, v) * (1.0 - back * 0.8)
	var toe: float = _table(TOE_OFF, v) * (1.0 - 0.5 * back)
	var run_w: float = smoothstep(1.8, 3.2, v)
	var ph: float = _phase
	var tau: float = TAU
	# --- inclinação nas curvas
	var roll_t: float = clampf(atan(v * _turn / 9.81) * 0.85, -0.42, 0.42) if detail < 2 else 0.0
	_roll = roll_t
	# --- quadril
	var hips_rest: Vector3 = _rest[0]
	var mid_ph: float = 2.0 * ph - duty
	var y_off: float = -drop + bob * cos(tau * mid_ph) * move_w
	var idle_w: float = 1.0 - move_w
	var breath: float = sin(_time * tau * 0.27)
	var sway: float = sin(_time * tau * 0.11) * 0.012 * idle_w
	var yaw_p: float = pyaw * cos(tau * ph) * move_w - dir.x * lat * 0.3 * smoothstep(1.0, 3.0, v)
	var roll_p: float = 0.035 * sin(tau * ph) * move_w * (1.0 - run_w * 0.4)
	var hips_q := Quaternion(Vector3.UP, yaw_p) * Quaternion(Vector3.RIGHT, -lean * 0.3) \
		* Quaternion(Vector3.BACK, _roll + roll_p + sway * 1.5)
	var hips_pos := Vector3(hips_rest.x + sway - sin(_roll) * 0.55, hips_rest.y + y_off / _scale, hips_rest.z)
	# --- alvos dos pés (tornozelo, esqueleto)
	for s: int in 2:
		var right: bool = s == 1
		var sgn: float = 1.0 if right else -1.0
		var fph: float = ph if right else fposmod(ph + 0.5, 1.0)
		var base := Vector3(sgn * fx / _scale, 0.0, _ankle_z) - dir * (sback / _scale)
		var flat: Vector3
		var h: float = 0.0
		var pitch: float = 0.0
		if fph < duty:
			var st: float = fph / duty
			flat = base + dir * ((0.5 - st) * stride)
			pitch = -toe * smoothstep(0.55, 1.0, st) * move_w
		else:
			var u: float = (fph - duty) / (1.0 - duty)
			var prog: float = lerpf(smoothstep(0.0, 1.0, u), smoothstep(0.12, 1.0, u), run_w)
			flat = base + dir * ((-0.5 + prog) * stride)
			var arc: float = sin(PI * pow(u, lerpf(1.0, 0.7, run_w)))
			h = lift * arc / _scale
			# passo cruzado: no lateral o pé de balanço passa pela frente do outro
			flat.z -= 0.2 * lat * sin(PI * u) * smoothstep(0.6, 1.6, v) / _scale
			# condução: o pé preferido estica à frente e baixo no toque
			if _ball_w > 0.01 and (right == (preferred_foot == "R")):
				var bump: float = smoothstep(0.55, 0.85, u) * (1.0 - smoothstep(0.88, 1.0, u))
				flat += dir * (0.12 * bump * _ball_w / _scale)
				h *= 1.0 - 0.5 * bump * _ball_w
			var land: float = lerpf(0.25, 0.08, run_w) * move_w
			pitch = lerpf(-toe * move_w, land, smoothstep(0.08, 0.9, u)) - 0.25 * run_w * sin(PI * u) * move_w
		var ankle: Vector3 = flat + Vector3(0.0, _ankle_h + h, 0.0)
		if pitch < 0.0:
			# calcanhar sobe girando na base dos dedos
			var sp: float = sin(-pitch)
			var cp: float = cos(-pitch)
			ankle.y += (_ankle_h * cp + FOOT_TOE * sp) - _ankle_h
			ankle.z += (-_ankle_h * sp + FOOT_TOE * cp) - FOOT_TOE
		_foot_t[s] = ankle
		_foot_pitch[s] = pitch
	# --- abaixa o quadril se algum pé ficaria fora de alcance
	for s: int in 2:
		var th: int = THIGH_L if s == 0 else THIGH_R
		var hip: Vector3 = hips_pos + hips_q * _rest[th]
		var reach: float = (_leg_a[s] + _leg_b[s]) * 0.985
		var t: Vector3 = _foot_t[s]
		var dxz: float = Vector2(t.x - hip.x, t.z - hip.z).length()
		if dxz < reach:
			var ymax: float = t.y + sqrt(reach * reach - dxz * dxz)
			if hip.y > ymax:
				hips_pos.y -= hip.y - ymax
	_loco_hips = hips_pos
	_loco[HIPS] = hips_q
	# --- pernas por IK
	for s: int in 2:
		var th: int = THIGH_L if s == 0 else THIGH_R
		var sgn2: float = -1.0 if s == 0 else 1.0
		var hip: Vector3 = hips_pos + hips_q * _rest[th]
		_solve_leg(s, hip, _foot_t[s], Vector3(sgn2 * 0.12, 0.0, -1.0))
		_loco[th] = hips_q.inverse() * _ik_thigh_g
		_loco[th + 1] = _ik_thigh_g.inverse() * _ik_shin_g
		var foot_g := Quaternion(Vector3.UP, -sgn2 * 0.07) * Quaternion(Vector3.RIGHT, _foot_pitch[s])
		_loco[th + 2] = _ik_shin_g.inverse() * foot_g
	# --- tronco
	var spine_x: float = -lean * 0.35 + 0.012 * breath * idle_w
	var chest_x: float = -lean * 0.35 + 0.02 * breath * idle_w
	_loco[SPINE] = Quaternion(Vector3.UP, -yaw_p * 0.6) * Quaternion(Vector3.RIGHT, spine_x) \
		* Quaternion(Vector3.BACK, -roll_p * 0.6)
	_loco[CHEST] = Quaternion(Vector3.UP, -yaw_p * 0.8) * Quaternion(Vector3.RIGHT, chest_x) \
		* Quaternion(Vector3.BACK, -_roll * 0.25)
	var head_x: float = lean * 0.85 - 0.05 - 0.32 * _ball_w + 0.12 * _jockey_w
	_loco[NECK] = Quaternion(Vector3.RIGHT, head_x * 0.4)
	_loco[HEAD] = Quaternion(Vector3.UP, yaw_p * 0.3) * Quaternion(Vector3.RIGHT, head_x * 0.6) \
		* Quaternion(Vector3.BACK, -_roll * 0.45)
	# --- braços (opostos às pernas)
	var c: float = cos(tau * ph) * move_w
	var swing_r: float = -arm * c
	var swing_l: float = arm * c
	var fwd_bias: float = 0.05 * run_w
	var add_in: float = lerpf(0.27, 0.2, run_w) - 0.25 * _jockey_w
	var idle_arm: float = 0.03 * breath * idle_w
	_loco[SHOULDER_L] = Quaternion(Vector3.UP, -0.06 * swing_l * run_w)
	_loco[SHOULDER_R] = Quaternion(Vector3.UP, 0.06 * swing_r * run_w)
	_loco[UARM_L] = Quaternion(Vector3.UP, 0.15 * run_w) * Quaternion(Vector3.RIGHT, swing_l + fwd_bias + idle_arm) \
		* Quaternion(Vector3.BACK, add_in + 0.12 * maxf(swing_l, 0.0) * run_w)
	_loco[UARM_R] = Quaternion(Vector3.UP, -0.15 * run_w) * Quaternion(Vector3.RIGHT, swing_r + fwd_bias + idle_arm) \
		* Quaternion(Vector3.BACK, -add_in - 0.12 * maxf(swing_r, 0.0) * run_w)
	var e_l: float = elbow + 0.15 * swing_l * run_w + 0.25 * _jockey_w
	var e_r: float = elbow + 0.15 * swing_r * run_w + 0.25 * _jockey_w
	_loco[FARM_L] = Quaternion(Vector3.RIGHT, maxf(e_l, 0.1))
	_loco[FARM_R] = Quaternion(Vector3.RIGHT, maxf(e_r, 0.1))
	_loco[HAND_L] = Quaternion(Vector3.BACK, 0.1 * run_w)
	_loco[HAND_R] = Quaternion(Vector3.BACK, -0.1 * run_w)


## IK analítica de 2 ossos (coxa/canela) com o joelho no plano do vetor polo. Escreve _ik_thigh_g/_ik_shin_g
## (rotações GLOBAIS no espaço do esqueleto).
func _solve_leg(s: int, hip: Vector3, target: Vector3, pole: Vector3) -> void:
	var a: float = _leg_a[s]
	var b: float = _leg_b[s]
	var d: Vector3 = target - hip
	var dist: float = d.length()
	var dn: Vector3 = d / dist if dist > 0.0001 else Vector3.DOWN
	dist = clampf(dist, absf(a - b) + 0.02, (a + b) * 0.9995)
	var p: Vector3 = pole - dn * pole.dot(dn)
	if p.length_squared() < 0.000001:
		p = Vector3(0, 0, -1) - dn * (-dn.z)
	p = p.normalized()
	var cos_a: float = clampf((a * a + dist * dist - b * b) / (2.0 * a * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var knee_dir: Vector3 = dn * cos_a + p * sin_a
	var ankle: Vector3 = hip + dn * dist
	var knee: Vector3 = hip + knee_dir * a
	var v1: Vector3 = (ankle - knee).normalized()
	var x1: Vector3 = dn.cross(p).normalized()
	var b1 := Basis(x1, knee_dir, x1.cross(knee_dir))
	_ik_thigh_g = (b1 * _thigh_b0i[s]).get_rotation_quaternion()
	var b2 := Basis(x1, v1, x1.cross(v1))
	_ik_shin_g = (b2 * _shin_b0i[s]).get_rotation_quaternion()


func _apply_clip() -> void:
	var clip: AnimLibrary.Clip = _clip
	var t: float = _ct
	var w: float = _act_w
	w = w * w * (3.0 - 2.0 * w)
	var k: float = _power_k
	for i: int in AnimLibrary.BONE_COUNT:
		var m: float = clip.mask[i] * w
		if m <= 0.0:
			continue
		var q: Quaternion = clip.sample_bone(i, t)
		if k != 1.0 and i != HIPS:
			q = Quaternion.IDENTITY.slerp(q, k)
		if _aim != 0.0:
			if i == SPINE or i == CHEST:
				q = Quaternion(Vector3.UP, _aim * 0.22) * q
			elif i == HIPS:
				q = Quaternion(Vector3.UP, _aim * 0.18) * q
			elif i == NECK:
				q = Quaternion(Vector3.UP, _aim * 0.15) * q
		if _height != 0.0 and clip.category == "goleiro":
			if i == UARM_L:
				q = Quaternion(Vector3.BACK, -_height * 0.45) * q
			elif i == UARM_R:
				q = Quaternion(Vector3.BACK, _height * 0.45) * q
			elif i == SPINE:
				q = Quaternion(Vector3.BACK, _height * 0.12 * (1.0 if clip.side == "R" else -1.0)) * q
		_out[i] = _out[i].slerp(q, m) if m < 1.0 else q
	if clip.upper:
		return
	var hp: Vector3 = clip.sample_hips(t)
	if _height != 0.0 and clip.category == "goleiro":
		hp.y *= 1.0 + 0.6 * _height
	var horiz := Vector3(hp.x, 0.0, hp.z)
	if extract_root_motion:
		var dlt: Vector3 = horiz - _root_prev
		if not _ending and not _held:
			_root_accum += dlt
		_root_prev = horiz
		horiz = Vector3.ZERO
	var rest: Vector3 = _rest[0]
	var act_hips := Vector3(rest.x + horiz.x / _scale, rest.y, rest.z + horiz.z / _scale)
	if clip.ground:
		_fk(_out, act_hips)
		act_hips.y -= _lowest_point()
	act_hips.y += hp.y / _scale
	_out_hips = _loco_hips.lerp(act_hips, w)
	# IK de contato: aproxima o pé (ou o corpo) da bola informada pelo motor
	if _ball_sk != Vector3.INF and _clip_ball != Vector3.INF and clip.contacts.size() > 0 and detail == 0:
		var c0: float = clip.contacts[0]
		var wi: float = smoothstep(c0 - 0.3, c0, t) * (1.0 - smoothstep(c0, c0 + 0.18, t)) * w
		if wi > 0.001:
			var delta: Vector3 = (_ball_sk - _clip_ball).limit_length(0.45 / _scale) * wi
			var cb: String = clip.contact_bones[0]
			if cb == "FootR" or cb == "FootL":
				var s: int = 1 if cb == "FootR" else 0
				var th: int = THIGH_L if s == 0 else THIGH_R
				_fk(_out, _out_hips)
				var foot_g: Quaternion = _gq[th + 2]
				var hip: Vector3 = _gp[th]
				var knee: Vector3 = _gp[th + 1]
				var ank: Vector3 = _gp[th + 2]
				var axis: Vector3 = (ank - hip).normalized()
				var pole: Vector3 = (knee - hip) - axis * (knee - hip).dot(axis)
				if pole.length_squared() < 0.0001:
					pole = Vector3(0, 0, -1)
				_solve_leg(s, hip, ank + delta, pole)
				_out[th] = _gq[HIPS].inverse() * _ik_thigh_g
				_out[th + 1] = _ik_thigh_g.inverse() * _ik_shin_g
				_out[th + 2] = _ik_shin_g.inverse() * foot_g
			else:
				_out_hips += Vector3(delta.x, delta.y * 0.5, delta.z) * 0.7


## FK: rotações globais (_gq) e posições das juntas (_gp) no espaço do esqueleto.
func _fk(rots: Array[Quaternion], hips_pos: Vector3) -> void:
	_gq[0] = rots[0]
	_gp[0] = hips_pos
	for i: int in range(1, AnimLibrary.BONE_COUNT):
		var p: int = PARENTS[i]
		_gq[i] = _gq[p] * rots[i]
		_gp[i] = _gp[p] + _gq[p] * _rest[i]


## Ponto mais baixo do corpo (y) na pose de _fk: solas (calcanhar/ponta), joelhos, quadril, tronco, cabeça, mãos.
func _lowest_point() -> float:
	var ah: float = _ankle_h
	var m: float = 1000.0
	for f: int in [FOOT_L, FOOT_R]:
		var q: Quaternion = _gq[f]
		var a: Vector3 = _gp[f]
		m = minf(m, (a + q * Vector3(0.0, -ah, 0.05)).y)
		m = minf(m, (a + q * Vector3(0.0, -ah + 0.02, -0.17)).y)
	m = minf(m, _gp[SHIN_L].y - 0.06)
	m = minf(m, _gp[SHIN_R].y - 0.06)
	m = minf(m, _gp[HIPS].y - 0.11)
	m = minf(m, (_gp[CHEST] + _gq[CHEST] * Vector3(0.0, 0.08, 0.0)).y - 0.13)
	m = minf(m, (_gp[HEAD] + _gq[HEAD] * Vector3(0.0, 0.1, 0.0)).y - 0.11)
	m = minf(m, (_gp[HAND_L] + _gq[HAND_L] * Vector3(0.0, -0.06, 0.0)).y - 0.025)
	m = minf(m, (_gp[HAND_R] + _gq[HAND_R] * Vector3(0.0, -0.06, 0.0)).y - 0.025)
	m = minf(m, _gp[FARM_L].y - 0.045)
	m = minf(m, _gp[FARM_R].y - 0.045)
	return m


func _apply_look(dt: float) -> void:
	var target_w: float = 1.0 if (_look_on and detail < 2) else 0.0
	if _clip != null and _act_w > 0.0:
		target_w *= lerpf(1.0, _clip.look, _act_w)
	var k: float = 1.0 - exp(-maxf(dt, 0.0) * 6.0) if dt > 0.0 else 1.0
	_look_w = lerpf(_look_w, target_w, k)
	if _look_w < 0.01 or not avatar.is_inside_tree():
		return
	var local: Vector3 = avatar.global_transform.affine_inverse() * _look_world / _scale
	var head_pos: Vector3 = _out_hips + Vector3(0.0, _rest[SPINE].y + _rest[CHEST].y + _rest[NECK].y + 0.1, 0.0)
	var d: Vector3 = local - head_pos
	var yaw_t: float = clampf(atan2(-d.x, -d.z), -1.4, 1.4)
	var pitch_t: float = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.7, 0.45)
	_look_yaw = lerpf(_look_yaw, yaw_t, k)
	_look_pitch = lerpf(_look_pitch, pitch_t, k)
	var y: float = _look_yaw * _look_w
	var p: float = _look_pitch * _look_w
	var extra: float = signf(y) * maxf(absf(y) - 1.0, 0.0)
	_out[CHEST] = Quaternion(Vector3.UP, extra * 0.6) * _out[CHEST]
	_out[NECK] = Quaternion(Vector3.UP, (y - extra * 0.6) * 0.4) * Quaternion(Vector3.RIGHT, p * 0.4) * _out[NECK]
	_out[HEAD] = Quaternion(Vector3.UP, (y - extra * 0.6) * 0.6) * Quaternion(Vector3.RIGHT, p * 0.6) * _out[HEAD]


## Onde a bola deveria estar (espaço LOCAL do avatar, m) no 1º contato do clip, para este personagem:
## ponto de contato do osso (peito do pé, testa, peito, mão) + raio da bola à frente. O motor pode usar para
## posicionar/conduzir a bola; o animador usa para a IK (diferença entre a bola real e esta).
func expected_ball_position(clip: AnimLibrary.Clip) -> Vector3:
	if clip == null or clip.contacts.size() == 0 or not _ready_ok:
		return Vector3.INF
	var c0: float = clip.contacts[0]
	for i: int in AnimLibrary.BONE_COUNT:
		_tmp[i] = clip.sample_bone(i, c0) if clip.mask[i] > 0.0 else _loco[i]
	var hp: Vector3 = clip.sample_hips(c0)
	var rest: Vector3 = _rest[0]
	var hips: Vector3 = _loco_hips if clip.upper else rest
	if not extract_root_motion and not clip.upper:
		hips += Vector3(hp.x, 0.0, hp.z) / _scale
	_fk(_tmp, hips)
	var dy: float = 0.0
	if clip.ground and not clip.upper:
		dy = -_lowest_point()
	dy += hp.y / _scale if not clip.upper else 0.0
	var bone: String = clip.contact_bones[0]
	var bi: int = AnimLibrary.bone_index(bone)
	var off := Vector3(0.0, -0.05, -0.09)
	var ball_off := Vector3(0.0, 0.04, -0.1)
	if bone == "Head":
		off = Vector3(0.0, 0.14, -0.08)
		ball_off = Vector3(0.0, 0.02, -0.11)
	elif bone == "Chest":
		off = Vector3(0.0, 0.12, -0.14)
		ball_off = Vector3(0.0, 0.0, -0.11)
	elif bone.begins_with("Hand"):
		off = Vector3(0.0, -0.09, -0.03)
		ball_off = Vector3(0.0, 0.0, -0.11)
	var p: Vector3 = _gp[bi] + _gq[bi] * off + Vector3(0.0, dy, 0.0)
	return (p + ball_off / _scale) * _scale


# ================================================================================================ util

static func _foot_code(f: String, fallback: String) -> String:
	var s: String = f.to_lower()
	if s in ["d", "r", "right", "direito", "direita", "dir"]:
		return "R"
	if s in ["e", "l", "left", "esquerdo", "esquerda", "esq"]:
		return "L"
	return fallback


static func _parse_aim(v: Variant) -> float:
	if v is Vector3:
		var d: Vector3 = v
		if Vector2(d.x, d.z).length() < 0.001:
			return 0.0
		return clampf(atan2(-d.x, -d.z), -1.2, 1.2)
	if v is Vector2:
		var d2: Vector2 = v
		if d2.length() < 0.001:
			return 0.0
		return clampf(atan2(-d2.x, d2.y), -1.2, 1.2)
	if v is float or v is int:
		return clampf(float(v), -1.2, 1.2)
	return 0.0


# --- objetos de apoio (cartão, apito, contrato, camisa, bola)

func _set_prop(clip: AnimLibrary.Clip, params: Dictionary) -> void:
	if _prop:
		_prop.visible = false
		_prop = null
	if clip == null or clip.prop_kind.is_empty() or avatar == null or not _ready_ok:
		return
	if (clip.prop_kind.begins_with("ball") and not show_ball_prop) or not bool(params.get("prop", true)):
		return
	var key: String = clip.prop_kind + ":" + clip.prop_bone
	var node: Node3D = _props.get(key, null)
	if node == null or not is_instance_valid(node):
		node = AnimProps.make(clip.prop_kind)
		avatar.get_pivot(clip.prop_bone).add_child(node)
		_props[key] = node
	AnimProps.configure(node, clip.prop_kind, clip.prop_bone, params)
	node.visible = true
	_prop = node
