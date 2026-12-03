class_name Ball
extends Node3D
## Bola da partida (Agente 5) — física PRÓPRIA e determinística (passo fixo, sem RigidBody):
## gravidade, arrasto quadrático, efeito Magnus (curva), quique com restituição e atrito, rolamento na grama
## (resistência constante + proporcional), colisão com traves/travessão (cilindros), rede (caixa amortecida),
## condução (bola presa ao pé do condutor com toques) e bola nas mãos do goleiro.
##
## Estado público: pos, vel, spin (rad/s, mundo), carrier (Footballer conduzindo), holder (goleiro segurando),
## last_touch (último a tocar), last_kick_kind. O Match chama step(dt) a cada passo de física.
## Previsão: predict(max_t) preenche pred_pos (passo PRED_DT) — usado pela IA e pelo indicador do goleiro;
## predicted_at(t), cross_plane_x(x) e landing_point().

signal kicked(by: Node, kind: String)
signal bounced(speed: float)
signal hit_frame(world_pos: Vector3, speed: float)
signal net_hit(goal_sign: int, world_pos: Vector3, speed: float)

const R := Consts.BALL_RADIUS
const G := Consts.GRAVITY
## Arrasto: a = -DRAG_K |v| v   (0,5·ρ·Cd·A/m com Cd ≈ 0,25)
const DRAG_K := 0.0135
## Magnus: a = MAGNUS_K · (spin × v)
const MAGNUS_K := 0.010
const SPIN_DECAY := 0.55
const GROUND_E := 0.58          # restituição vertical no gramado
const GROUND_FRICTION := 0.12   # perda horizontal por quique (fração por m/s de impacto, limitada)
const ROLL_CONST := 0.55        # m/s² (resistência ao rolamento)
const ROLL_LIN := 0.26          # 1/s (arrasto da grama)
const POST_E := 0.62
const NET_E := 0.12
const PRED_DT := 0.05
const PRED_STEPS := 80          # 4 s

const GOAL_HALF_W := Consts.GOAL_WIDTH * 0.5
const GOAL_H := Consts.GOAL_HEIGHT
const GOAL_D := Consts.GOAL_DEPTH
const POST_R := Consts.POST_RADIUS

var pos: Vector3 = Vector3(0, R, 0)
var vel: Vector3 = Vector3.ZERO
var spin: Vector3 = Vector3.ZERO
var carrier: Node = null
var holder: Node = null
var last_touch: Node = null
var last_kick_kind: String = ""
var last_kick_time: float = -10.0
## Jogador a quem o último passe se destinava (IA de recepção).
var intended: Node = null
var time: float = 0.0
var on_ground: bool = true
## true enquanto a bola está "morta" (fora de jogo, sendo reposta).
var dead: bool = false
## true durante o replay (o MatchReplay move o nó; a física fica parada).
var frozen_visual: bool = false

var pred_pos: PackedVector3Array = PackedVector3Array()
var pred_valid_until: float = -1.0
var pred_count: int = 0

var mesh: MeshInstance3D
var shadow_blob: MeshInstance3D

# temporários do integrador (sem alocação)
var _p: Vector3
var _v: Vector3
var _s: Vector3
var _bounce_speed: float = 0.0
var _frame_speed: float = 0.0
var _net_speed: float = 0.0
var _net_sign: int = 0
var _event_pos: Vector3


func _init() -> void:
	pred_pos.resize(PRED_STEPS + 1)


static var _blob_mat: StandardMaterial3D = null


## Sombra redonda e suave (o quadrado sólido aparecia de perto na câmera em 1ª pessoa — ajuste do Agente 6).
static func _blob_material() -> StandardMaterial3D:
	if _blob_mat != null:
		return _blob_mat
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.42))
	g.set_color(1, Color(0, 0, 0, 0.0))
	g.add_point(0.55, Color(0, 0, 0, 0.3))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_blob_mat = m
	return m


## Cria a malha (opcional: testes headless rodam sem visual).
func build_visual(lod: int = 0) -> void:
	mesh = BallBuilder.build(lod)
	add_child(mesh)
	shadow_blob = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.44, 0.44)
	q.orientation = PlaneMesh.FACE_Y
	shadow_blob.mesh = q
	shadow_blob.material_override = _blob_material()
	shadow_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow_blob)
	shadow_blob.top_level = true


func reset_to(p: Vector3) -> void:
	pos = Vector3(p.x, maxf(p.y, R), p.z)
	vel = Vector3.ZERO
	spin = Vector3.ZERO
	carrier = null
	holder = null
	intended = null
	on_ground = pos.y <= R + 0.001
	pred_valid_until = -1.0
	_sync_node(0.0)


## Chute: define velocidade/efeito e solta a bola.
func kick(v: Vector3, s: Vector3, by: Node, kind: String) -> void:
	vel = v
	spin = s
	carrier = null
	holder = null
	last_touch = by
	last_kick_kind = kind
	last_kick_time = time
	if pos.y < R:
		pos.y = R
	on_ground = pos.y <= R + 0.001 and v.y <= 0.01
	pred_valid_until = -1.0
	kicked.emit(by, kind)


## Condução: o Footballer posiciona a bola junto ao pé a cada passo.
func set_carried(p: Vector3, v: Vector3) -> void:
	pos = Vector3(p.x, R, p.z)
	vel = Vector3(v.x, 0.0, v.z)
	spin = Vector3.ZERO
	on_ground = true
	pred_valid_until = -1.0


func set_held(p: Vector3) -> void:
	pos = p
	vel = Vector3.ZERO
	spin = Vector3.ZERO
	on_ground = false
	pred_valid_until = -1.0


func is_free() -> bool:
	return carrier == null and holder == null


func speed() -> float:
	return vel.length()


# ============================================================================================ passo

func step(dt: float) -> void:
	time += dt
	if carrier != null or holder != null:
		return
	var sp: float = vel.length()
	var n: int = clampi(int(ceil(sp * dt / 0.09)), 1, 8)
	var h: float = dt / n
	_p = pos
	_v = vel
	_s = spin
	_bounce_speed = 0.0
	_frame_speed = 0.0
	_net_speed = 0.0
	for i: int in n:
		_integrate(h, true)
	pos = _p
	vel = _v
	spin = _s
	on_ground = pos.y <= R + 0.002 and absf(vel.y) < 0.05
	if _bounce_speed > 1.2:
		bounced.emit(_bounce_speed)
	if _frame_speed > 0.5:
		hit_frame.emit(_event_pos, _frame_speed)
	if _net_speed > 0.5:
		net_hit.emit(_net_sign, _event_pos, _net_speed)


## Integra _p/_v/_s por h segundos. collide=false na previsão (só chão).
func _integrate(h: float, collide: bool) -> void:
	var airborne: bool = _p.y > R + 0.002 or _v.y > 0.05
	if airborne:
		var sp: float = _v.length()
		var acc: Vector3 = Vector3(0.0, -G, 0.0) - _v * (DRAG_K * sp) + _s.cross(_v) * MAGNUS_K
		_v += acc * h
		_p += _v * h
		_s *= maxf(0.0, 1.0 - SPIN_DECAY * h)
		if _p.y < R:
			_p.y = R
			var vy: float = -_v.y
			if vy > 0.55:
				_v.y = vy * GROUND_E
				var k: float = clampf(1.0 - GROUND_FRICTION * vy * 0.25, 0.6, 0.97)
				_v.x *= k
				_v.z *= k
				# efeito de rotação no quique (topspin acelera, backspin freia)
				var spin_h := Vector3(_s.z, 0.0, -_s.x) * R
				_v.x += spin_h.x * 0.25
				_v.z += spin_h.z * 0.25
				_s *= 0.6
				if collide:
					_bounce_speed = maxf(_bounce_speed, vy)
			else:
				_v.y = 0.0
	else:
		_p.y = R
		_v.y = 0.0
		var hs: float = Vector2(_v.x, _v.z).length()
		if hs > 0.0001:
			var dec: float = (ROLL_CONST + ROLL_LIN * hs) * h
			var f: float = maxf(0.0, hs - dec) / hs
			_v.x *= f
			_v.z *= f
		_p.x += _v.x * h
		_p.z += _v.z * h
		# efeito lateral perde força rápido no chão
		_s *= maxf(0.0, 1.0 - 3.0 * h)
	if collide:
		_collide_goals()


# ============================================================================================ traves / rede

func _collide_goals() -> void:
	if absf(_p.x) < Consts.HALF_LENGTH - 1.0 or absf(_p.z) > GOAL_HALF_W + 3.0:
		return
	var sgn: float = signf(_p.x)
	var gx: float = sgn * Consts.HALF_LENGTH
	# traves (cilindros verticais) — centro da trave fora da linha interna do gol
	for zs: float in [-1.0, 1.0]:
		var pz: float = zs * (GOAL_HALF_W + POST_R)
		if _p.y < GOAL_H + POST_R + R:
			_collide_point_2d(Vector2(gx, pz), Vector2(_p.x, _p.z), POST_R + R, true)
	# travessão (cilindro ao longo de Z)
	if absf(_p.z) < GOAL_HALF_W + POST_R:
		var c := Vector2(gx, GOAL_H + POST_R)
		var q := Vector2(_p.x, _p.y)
		var d: Vector2 = q - c
		var dist: float = d.length()
		if dist < POST_R + R and dist > 0.0001:
			var nrm: Vector2 = d / dist
			var vn: float = _v.x * nrm.x + _v.y * nrm.y
			if vn < 0.0:
				_v.x -= (1.0 + POST_E) * vn * nrm.x
				_v.y -= (1.0 + POST_E) * vn * nrm.y
				_frame_speed = maxf(_frame_speed, -vn)
				_event_pos = _p
				_s *= 0.5
			_p.x = c.x + nrm.x * (POST_R + R)
			_p.y = c.y + nrm.y * (POST_R + R)
	_collide_net(sgn)


func _collide_point_2d(c: Vector2, q: Vector2, rad: float, vertical: bool) -> void:
	var d: Vector2 = q - c
	var dist: float = d.length()
	if dist >= rad or dist < 0.0001:
		return
	var nrm: Vector2 = d / dist
	var vn: float = _v.x * nrm.x + _v.z * nrm.y
	if vn < 0.0:
		_v.x -= (1.0 + POST_E) * vn * nrm.x
		_v.z -= (1.0 + POST_E) * vn * nrm.y
		_frame_speed = maxf(_frame_speed, -vn)
		_event_pos = _p
		_s *= 0.5
	if vertical:
		_p.x = c.x + nrm.x * rad
		_p.z = c.y + nrm.y * rad


## Rede: caixa atrás da linha (fundo, laterais, teto). Por dentro absorve; por fora rebate amortecido.
func _collide_net(sgn: float) -> void:
	var dx: float = _p.x * sgn - Consts.HALF_LENGTH     # profundidade além da linha (>0 = dentro da área do gol)
	if dx < -R or dx > GOAL_D + R:
		return
	var az: float = absf(_p.z)
	var inside_z: bool = az < GOAL_HALF_W
	var below: bool = _p.y < GOAL_H
	if dx > 0.0 and inside_z and below:
		# dentro do gol: fundo / laterais / teto
		if dx > GOAL_D - R:
			_net_absorb(Vector3(-sgn, 0, 0), sgn)
			_p.x = sgn * (Consts.HALF_LENGTH + GOAL_D - R)
		if az > GOAL_HALF_W - R:
			_net_absorb(Vector3(0, 0, -signf(_p.z)), sgn)
			_p.z = signf(_p.z) * (GOAL_HALF_W - R)
		if _p.y > GOAL_H - R:
			_net_absorb(Vector3(0, -1, 0), sgn)
			_p.y = GOAL_H - R
	elif dx > 0.0:
		# por fora: rede lateral e teto
		if az >= GOAL_HALF_W and az < GOAL_HALF_W + R and below:
			var o: float = signf(_p.z)
			if _v.z * o < 0.0:
				_net_absorb(Vector3(0, 0, o), sgn)
			_p.z = o * (GOAL_HALF_W + R)
		elif inside_z and _p.y >= GOAL_H and _p.y < GOAL_H + R:
			if _v.y < 0.0:
				_net_absorb(Vector3(0, 1, 0), sgn)
			_p.y = GOAL_H + R
		elif dx > GOAL_D and dx < GOAL_D + R and inside_z and below:
			if _v.x * sgn < 0.0:
				_net_absorb(Vector3(sgn, 0, 0), sgn)
			_p.x = sgn * (Consts.HALF_LENGTH + GOAL_D + R)


func _net_absorb(nrm: Vector3, sgn: float) -> void:
	var vn: float = _v.dot(nrm)
	if vn >= 0.0:
		return
	_net_speed = maxf(_net_speed, -vn)
	_net_sign = int(sgn)
	_event_pos = _p
	_v -= nrm * vn * (1.0 + NET_E)
	_v *= 0.45
	_s *= 0.3


# ============================================================================================ previsão

## Preenche pred_pos[0..PRED_STEPS] (passo PRED_DT) a partir do estado atual (só gravidade/arrasto/chão).
## Recalcula no máximo 1× por passo de simulação.
func predict() -> void:
	if pred_valid_until >= time:
		return
	pred_valid_until = time
	_p = pos
	_v = vel
	_s = spin
	pred_pos[0] = _p
	pred_count = PRED_STEPS + 1
	for i: int in PRED_STEPS:
		_integrate(PRED_DT * 0.5, false)
		_integrate(PRED_DT * 0.5, false)
		pred_pos[i + 1] = _p


## Posição prevista daqui a t segundos (interpolada).
func predicted_at(t: float) -> Vector3:
	if carrier != null or holder != null:
		return pos
	predict()
	var f: float = clampf(t / PRED_DT, 0.0, float(PRED_STEPS))
	var i: int = mini(int(f), PRED_STEPS - 1)
	return pred_pos[i].lerp(pred_pos[i + 1], f - i)


## Quando/onde a bola cruza o plano x = plane_x (indo na direção dele). Vector4(x, y, z, t); t < 0 = não cruza em 4 s.
func cross_plane_x(plane_x: float) -> Vector4:
	predict()
	var prev: Vector3 = pred_pos[0]
	for i: int in range(1, pred_count):
		var cur: Vector3 = pred_pos[i]
		if (prev.x - plane_x) * (cur.x - plane_x) <= 0.0 and absf(cur.x - prev.x) > 0.00001:
			var u: float = (plane_x - prev.x) / (cur.x - prev.x)
			var p: Vector3 = prev.lerp(cur, u)
			return Vector4(p.x, p.y, p.z, (i - 1 + u) * PRED_DT)
		prev = cur
	return Vector4(0, 0, 0, -1.0)


## Primeiro ponto em que a bola toca o chão (ou para). Vector4(x, y, z, t).
func landing_point() -> Vector4:
	predict()
	if pos.y <= R + 0.01 and vel.y <= 0.0:
		return Vector4(pos.x, R, pos.z, 0.0)
	for i: int in range(1, pred_count):
		if pred_pos[i].y <= R + 0.01:
			return Vector4(pred_pos[i].x, R, pred_pos[i].z, i * PRED_DT)
	var l: Vector3 = pred_pos[pred_count - 1]
	return Vector4(l.x, l.y, l.z, (pred_count - 1) * PRED_DT)


# ============================================================================================ utilidades estáticas

## Simula só o voo (sem chão/colisões) por t segundos e devolve a posição final (usado pelo KickSolver).
static func simulate_air(p: Vector3, v: Vector3, s: Vector3, t: float) -> Vector3:
	var h: float = 1.0 / 120.0
	var n: int = int(ceil(t / h))
	h = t / maxi(n, 1)
	for i: int in n:
		var sp: float = v.length()
		v += (Vector3(0.0, -G, 0.0) - v * (DRAG_K * sp) + s.cross(v) * MAGNUS_K) * h
		p += v * h
		s *= maxf(0.0, 1.0 - SPIN_DECAY * h)
	return p


## Velocidade inicial de um passe rasteiro para percorrer `dist` m chegando com `v_end` m/s.
static func ground_speed_for(dist: float, v_end: float) -> float:
	var a: float = ROLL_CONST
	var b: float = ROLL_LIN
	var lo: float = v_end
	var hi: float = 45.0
	for i: int in 22:
		var mid: float = (lo + hi) * 0.5
		var x: float = ((mid - v_end) - (a / b) * log((a + b * mid) / (a + b * v_end))) / b
		if x < dist:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


## Distância que um passe rasteiro com velocidade v0 percorre até parar.
static func ground_range(v0: float) -> float:
	var a: float = ROLL_CONST
	var b: float = ROLL_LIN
	return (v0 - (a / b) * log((a + b * v0) / a)) / b


## Bola sobre o gol (inteira além da linha, entre as traves e sob o travessão): devolve +1/-1 (lado do gol) ou 0.
static func goal_side(p: Vector3) -> int:
	if absf(p.x) - R > Consts.HALF_LENGTH and absf(p.z) < GOAL_HALF_W and p.y < GOAL_H:
		return int(signf(p.x))
	return 0


# ============================================================================================ visual

func _process(delta: float) -> void:
	if frozen_visual:
		return
	_sync_node(delta)


func _sync_node(delta: float) -> void:
	if not is_inside_tree():
		return
	global_position = pos
	if mesh == null:
		return
	var hv := Vector3(vel.x, 0.0, vel.z)
	var w: Vector3 = spin
	if on_ground or carrier != null:
		var hs: float = hv.length()
		if hs > 0.01:
			w = Vector3.UP.cross(hv / hs) * (hs / R)
	var wl: float = w.length()
	if wl > 0.01 and delta > 0.0:
		mesh.basis = Basis(w / wl, wl * delta) * mesh.basis
		mesh.basis = mesh.basis.orthonormalized()
	if shadow_blob:
		shadow_blob.global_position = Vector3(pos.x, 0.015, pos.z)
		var s: float = clampf(1.0 - (pos.y - R) * 0.12, 0.35, 1.0)
		shadow_blob.scale = Vector3(s, 1.0, s)
