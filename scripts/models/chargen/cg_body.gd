class_name CgBody
extends RefCounted
## Gerador do CORPO (Agente 3D): esqueleto do contrato (19 ossos), gaiola anatômica construída por anéis com
## perfis de seção (tronco, braços, mãos com 5 dedos, pernas, pés), costurada numa malha ÚNICA de quads
## (axilas, virilha, membranas dos dedos são topologia, não encaixe de primitivas) e suavizada por Catmull-Clark.
## A cabeça/pescoço (CgHead) continua a partir do anel de borda do pescoço.
##
## Coordenadas: +X direita do personagem, +Y cima, −Z frente, metros, pés em Y = 0 (adulto 1,80 m).
## Parâmetros (`p`, Dictionary de floats, todos opcionais): young (0 adulto .. 1 = 15 anos), bulk, slim,
## e os do rosto (CgHead). Densidade (`dens`): {tm: anel do tronco (24/12), fingers: bool}.

const BONES: PackedStringArray = ["Hips", "Spine", "Chest", "Neck", "Head",
	"ShoulderL", "UpperArmL", "ForearmL", "HandL", "ShoulderR", "UpperArmR", "ForearmR", "HandR",
	"ThighL", "ShinL", "FootL", "ThighR", "ShinR", "FootR"]
const PARENTS: PackedInt32Array = [-1, 0, 1, 2, 3, 2, 5, 6, 7, 2, 9, 10, 11, 0, 13, 14, 0, 16, 17]
enum {HIPS, SPINE, CHEST, NECK, HEAD, SHL, UAL, FAL, HDL, SHR, UAR, FAR, HDR, THL, SNL, FTL, THR, SNR, FTR}

## Rótulos de face da gaiola
enum {T_TORSO = 1, T_UPPERARM, T_FOREARM, T_HAND, T_THIGH, T_SHIN, T_FOOT, T_HEAD = 10, T_EAR, T_EYE, T_LID}

## Juntas do adulto atlético (1,80 m). L = −X.
const ADULT_JOINTS: Array[Vector3] = [
	Vector3(0, 1.00, 0.0), Vector3(0, 1.10, 0.005), Vector3(0, 1.27, 0.01), Vector3(0, 1.50, 0.03),
	Vector3(0, 1.605, 0.02),
	Vector3(-0.035, 1.455, -0.005), Vector3(-0.200, 1.425, 0.02), Vector3(-0.322, 1.150, 0.035),
	Vector3(-0.418, 0.912, 0.012),
	Vector3(0.035, 1.455, -0.005), Vector3(0.200, 1.425, 0.02), Vector3(0.322, 1.150, 0.035),
	Vector3(0.418, 0.912, 0.012),
	Vector3(-0.093, 0.935, 0.005), Vector3(-0.104, 0.505, -0.002), Vector3(-0.110, 0.088, 0.028),
	Vector3(0.093, 0.935, 0.005), Vector3(0.104, 0.505, -0.002), Vector3(0.110, 0.088, 0.028),
]

const DENS_HIGH: Dictionary = {"tm": 24, "fingers": true}
const DENS_MID: Dictionary = {"tm": 24, "fingers": false}   # LOD1: mesma gaiola, mão sem dedos separados
const DENS_LOW: Dictionary = {"tm": 12, "fingers": false}


# ------------------------------------------------------------------------------------------ parâmetros

static func f(p: Dictionary, k: String, d: float = 0.0) -> float:
	return float(p.get(k, d))


## Escalas derivadas dos parâmetros (idade/físico).
static func scales(p: Dictionary) -> Dictionary:
	var y: float = f(p, "young")
	var b: float = f(p, "bulk")
	var s: float = f(p, "slim")
	return {
		"hy": lerpf(1.0, 0.934, y),
		"sx": 1.0 - 0.10 * y + 0.055 * b - 0.05 * s,
		"girth": 1.0 - 0.15 * y + 0.13 * b - 0.10 * s,
		"chest": 1.0 - 0.11 * y + 0.10 * b - 0.07 * s,
		"waist": 1.0 - 0.05 * y + 0.035 * b - 0.075 * s,
		"hips": 1.0 - 0.05 * y + 0.01 * b - 0.03 * s,
		"mus": maxf(0.0, 1.0 - 0.55 * y + 0.7 * b - 0.35 * s),
		"neck": 1.0 - 0.13 * y + 0.13 * b - 0.06 * s,
		"head": lerpf(1.0, 0.99, y),   # a cabeça quase não cresce dos 15 aos 18: proporção cabeça/corpo maior
		"hand": 1.0 - 0.07 * y,
		"foot": 1.0 - 0.05 * y,
	}


static func joints(p: Dictionary) -> PackedVector3Array:
	var sc: Dictionary = scales(p)
	var out := PackedVector3Array()
	for i: int in ADULT_JOINTS.size():
		var j: Vector3 = ADULT_JOINTS[i]
		var xs: float = 1.0
		if i >= SHL and i <= HDR:
			xs = float(sc["sx"])
		elif i >= THL:
			xs = float(sc["hips"])
		out.append(Vector3(j.x * xs, j.y * float(sc["hy"]), j.z))
	return out


## Centro da cabeça (origem dos raios do CgHead) no espaço do corpo.
static func head_origin(p: Dictionary) -> Vector3:
	var j: PackedVector3Array = joints(p)
	return j[HEAD] + Vector3(0, 0.065, -0.02) * float(scales(p)["head"])


# ------------------------------------------------------------------------------------------ construção

var p: Dictionary
var sc: Dictionary
var J: PackedVector3Array
var P: CgPoly
var dens: Dictionary
var neck_ring: Array = []      # ids do anel de borda (pescoço), em ordem de ângulo crescente
var _tm: int


func _init(params: Dictionary = {}, density: Dictionary = DENS_HIGH) -> void:
	p = params
	sc = scales(p)
	J = joints(p)
	dens = density
	_tm = int(dens["tm"])


## Constrói a gaiola (CgPoly) com pesos e atributos.
func build_cage() -> CgPoly:
	P = CgPoly.new()
	var torso: Array = _build_torso()
	for side: int in [1, -1]:
		_build_arm(torso, side)
		_build_leg(torso, side)
	return P


# ------------------------------------------------------------------------------------------ tronco

## Linhas do tronco (adulto 1,80 m): y (no flanco), dy frente/costas, z do centro, meia largura, profundidade
## frente/trás, expoente da superellipse.
func _torso_rows() -> Array:
	var hy: float = sc["hy"]
	var sx: float = sc["sx"]
	var ch: float = sc["chest"]
	var wa: float = sc["waist"]
	var hp: float = sc["hips"]
	var ng: float = sc["neck"]
	var rows: Array = [
		# y,    dyF,   dyB,    z,     w,     dF,    dB,    e
		[0.862, 0.030, -0.040, 0.012, 0.150 * hp, 0.084 * hp, 0.100 * hp, 2.3],   # 0 virilha / prega glútea
		[0.940, 0.000, -0.005, 0.012, 0.158 * hp, 0.092 * hp, 0.116 * hp, 2.5],   # 1 quadril (trocânter, glúteo)
		[1.020, 0.000, 0.000, 0.008, 0.145 * lerpf(hp, wa, 0.5), 0.094 * wa, 0.104 * wa, 2.4],  # 2 crista ilíaca
		[1.100, 0.000, 0.000, 0.006, 0.142 * wa, 0.095 * wa, 0.094 * wa, 2.2],   # 3 cintura
		[1.180, 0.000, 0.000, 0.004, 0.152 * lerpf(wa, ch, 0.6), 0.104 * ch, 0.098 * ch, 2.3],  # 4 costelas
		[1.255, 0.000, 0.000, 0.004, 0.166 * ch * sx, 0.117 * ch, 0.104 * ch, 2.5],  # 5 base do peitoral
		[1.325, 0.000, 0.000, 0.006, 0.176 * ch * sx, 0.123 * ch, 0.108 * ch, 2.7],  # 6 axila
		[1.390, 0.000, 0.000, 0.008, 0.180 * sx, 0.116 * ch, 0.108 * ch, 2.7],   # 7 meio da cava
		[1.442, 0.000, 0.000, 0.012, 0.178 * sx, 0.098 * ch, 0.100 * ch, 2.4],   # 8 topo do ombro
		[1.480, -0.008, 0.004, 0.018, 0.132 * lerpf(sx, ng, 0.5), 0.074 * ng, 0.084 * ng, 2.4],  # 9 trapézio
		[1.522, -0.020, 0.012, 0.030, 0.058 * ng, 0.057 * ng, 0.058 * ng, 2.0],   # 10 base do pescoço (borda)
	]
	if _tm < 24:
		rows = [rows[0], rows[1], rows[3], rows[5], rows[6], rows[8], rows[9], rows[10]]
	var out: Array = []
	for r: Array in rows:
		out.append({"y": r[0] * hy, "dyf": r[1] * hy, "dyb": r[2] * hy, "z": r[3], "w": r[4], "df": r[5],
			"db": r[6], "e": r[7]})
	return out


func _hole_rows() -> Vector2i:
	# (linha da axila, nº de linhas da cava)
	return Vector2i(6, 2) if _tm >= 24 else Vector2i(4, 1)


static func _bump(x: float, c: float, s: float) -> float:
	var d: float = (x - c) / s
	return exp(-d * d)


static func _band(y: float, a: float, b: float, soft: float) -> float:
	return smoothstep(a - soft, a + soft, y) * (1.0 - smoothstep(b - soft, b + soft, y))


## Ponto do tronco na linha `r` e ângulo `a` (0 frente, +π/2 direita).
func _torso_pt(row: Dictionary, a: float) -> Vector3:
	var s: float = sin(a)
	var c: float = cos(a)
	var e: float = row["e"]
	var W: float = row["w"]
	var D: float = row["df"] if c > 0.0 else row["db"]
	var x: float = signf(s) * pow(absf(s), 2.0 / e) * W
	var z: float = -signf(c) * pow(absf(c), 2.0 / e) * D
	var y: float = float(row["y"]) + float(row["dyf"]) * maxf(c, 0.0) + float(row["dyb"]) * maxf(-c, 0.0)
	var hy: float = sc["hy"]
	var yn: float = y / hy   # altura normalizada (adulto)
	var mus: float = sc["mus"]
	var aa: float = absf(wrapf(a, -PI, PI))   # 0 frente .. π costas (simétrico)
	var r: float = 0.0
	# peitorais (bordo inferior marcado), sulco do esterno
	r += 0.020 * mus * _bump(aa, 0.55, 0.42) * _band(yn, 1.24, 1.40, 0.035) * float(c > 0.0)
	r -= 0.006 * _bump(aa, 0.0, 0.13) * _band(yn, 1.20, 1.43, 0.04)
	# abdômen: reto abdominal e linha alba
	r += 0.005 * mus * _bump(aa, 0.28, 0.2) * _band(yn, 1.04, 1.21, 0.03)
	r -= 0.003 * _bump(aa, 0.0, 0.08) * _band(yn, 1.03, 1.22, 0.03)
	# grande dorsal (V), escápulas, sulco da coluna, eretores
	r += 0.013 * mus * _bump(aa, 1.95, 0.32) * _band(yn, 1.18, 1.34, 0.04)
	r += 0.009 * mus * _bump(aa, 2.55, 0.28) * _band(yn, 1.31, 1.44, 0.03)
	r -= 0.008 * _bump(aa, PI, 0.14) * _band(yn, 0.98, 1.47, 0.04)
	r += 0.006 * mus * _bump(aa, PI - 0.32, 0.16) * _band(yn, 0.99, 1.22, 0.04)
	# glúteos e fenda glútea
	r += 0.018 * mus * _bump(aa, PI - 0.6, 0.45) * _band(yn, 0.84, 0.99, 0.04)
	r -= 0.012 * _bump(aa, PI, 0.1) * _band(yn, 0.80, 0.96, 0.03)
	# oblíquos/flanco
	r += 0.004 * mus * _bump(aa, 1.4, 0.3) * _band(yn, 1.0, 1.08, 0.03)
	var nrm := Vector2(x, z).normalized()
	return Vector3(x + nrm.x * r, y, z + nrm.y * r + float(row["z"]))


## Constrói o tronco; devolve T[linha][coluna] (ids; −1 = interior da cava).
func _build_torso() -> Array:
	var rows: Array = _torso_rows()
	var M: int = _tm
	var hr: Vector2i = _hole_rows()
	var ia: int = hr.x
	var nh: int = hr.y
	var hc: int = 2 if M >= 24 else 1
	var T: Array = []
	var removed: Dictionary = {}
	for side: int in [1, -1]:
		var cs: int = M / 4 if side > 0 else 3 * M / 4
		for rr: int in range(ia + 1, ia + nh):
			for k: int in range(-hc + 1, hc):
				removed[Vector2i(rr, (cs + k + M) % M)] = true
	for r: int in rows.size():
		var ring: Array = []
		for i: int in M:
			if removed.has(Vector2i(r, i)):
				ring.append(-1)
				continue
			var a: float = TAU * float(i) / float(M)
			var v: int = P.add_vertex(_torso_pt(rows[r], a))
			ring.append(v)
			_torso_attrs(v, a)
		T.append(ring)
	# faces (pulando a cava)
	var hole_q: Dictionary = {}
	for side: int in [1, -1]:
		var cs: int = M / 4 if side > 0 else 3 * M / 4
		for rr: int in range(ia, ia + nh):
			for k: int in range(-hc, hc):
				hole_q[Vector2i(rr, (cs + k + M) % M)] = true
	for r: int in rows.size() - 1:
		var yc: float = (float(rows[r]["y"]) + float(rows[r + 1]["y"])) * 0.5
		var zc: float = (float(rows[r]["z"]) + float(rows[r + 1]["z"])) * 0.5
		for i: int in M:
			if hole_q.has(Vector2i(r, i)):
				continue
			var j: int = (i + 1) % M
			P.add_face_out([T[r][i], T[r][j], T[r + 1][j], T[r + 1][i]], Vector3(0, yc, zc), T_TORSO)
	neck_ring = T[rows.size() - 1].duplicate()
	set_meta("torso_rows", rows)
	return T


func _torso_attrs(v: int, a: float) -> void:
	P.set_attr(v, CgPoly.A_ARM, -1.0)
	P.set_attr(v, CgPoly.A_LEG, -1.0)
	P.set_attr(v, CgPoly.A_TORSO, 1.0)
	P.set_attr(v, CgPoly.A_AROUND, fposmod(a / TAU, 1.0))
	P.set_attr(v, CgPoly.A_SIDE, signf(sin(a)))


## Pesos do tronco (depois que braços/pernas existem, para conhecer a raiz do braço).
func _torso_weights(v: int, roots: Array) -> void:
	var q: Vector3 = P.get_pos(v)
	var hy: float = sc["hy"]
	var y: float = q.y / hy
	var w: Dictionary = {}
	# coluna: Hips -> Spine -> Chest -> Neck
	var keys: Array = [[0.0, HIPS], [0.985, HIPS], [1.13, SPINE], [1.27, CHEST], [1.48, CHEST], [1.535, NECK]]
	for k: int in keys.size() - 1:
		var y0: float = keys[k][0]
		var y1: float = keys[k + 1][0]
		if y >= y0 and y <= y1:
			var t: float = smoothstep(y0, y1, y)
			w[keys[k][1]] = float(w.get(keys[k][1], 0.0)) + 1.0 - t
			w[keys[k + 1][1]] = float(w.get(keys[k + 1][1], 0.0)) + t
			break
	if y > 1.535:
		w = {NECK: 1.0}
	# braço: proximidade da raiz (elipse da cava)
	for rt: Dictionary in roots:
		var c: Vector3 = rt["c"]
		var rad: float = rt["r"]
		var d: float = q.distance_to(c) / rad
		var a: float = 1.0 - smoothstep(0.85, 1.9, d)
		if a <= 0.0:
			continue
		var side: int = rt["side"]
		var up: float = clampf((q.y - c.y) / rad, -1.0, 1.0)
		var ua: int = UAR if side > 0 else UAL
		var shb: int = SHR if side > 0 else SHL
		var arm_share: float = a * lerpf(0.55, 0.62, up)
		var sh_share: float = a * lerpf(0.05, 0.35, clampf(up, 0.0, 1.0))
		for k: Variant in w:
			w[k] = float(w[k]) * (1.0 - arm_share - sh_share)
		w[ua] = float(w.get(ua, 0.0)) + arm_share
		w[shb] = float(w.get(shb, 0.0)) + sh_share
	# trapézio/ombro: clavícula
	var side2: int = 1 if q.x > 0.0 else -1
	var tr: float = smoothstep(1.40, 1.46, y) * smoothstep(0.06, 0.13, absf(q.x)) * (1.0 - smoothstep(1.50, 1.53, y))
	if tr > 0.0:
		var shb2: int = SHR if side2 > 0 else SHL
		for k: Variant in w:
			w[k] = float(w[k]) * (1.0 - 0.5 * tr)
		w[shb2] = float(w.get(shb2, 0.0)) + 0.5 * tr
	# quadril/glúteo: coxa
	var thb: int = THR if side2 > 0 else THL
	var g: float = (1.0 - smoothstep(0.86, 0.99, y)) * smoothstep(0.02, 0.07, absf(q.x)) * 0.45
	if g > 0.0:
		for k: Variant in w:
			w[k] = float(w[k]) * (1.0 - g)
		w[thb] = float(w.get(thb, 0.0)) + g
	P.set_weights(v, w)


# ------------------------------------------------------------------------------------------ membros (loft)

## Ângulo de cada vértice de um anel no referencial (f, o) em torno de `c`.
func _ring_angles(ring: Array, c: Vector3, fv: Vector3, ov: Vector3) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for v: Variant in ring:
		var d: Vector3 = P.get_pos(int(v)) - c
		out.append(atan2(d.dot(ov), d.dot(fv)))
	return out


## Ângulos uniformes alinhados (mesmo sentido) aos ângulos dados.
static func _uniform_like(ang: PackedFloat32Array) -> PackedFloat32Array:
	var n: int = ang.size()
	# sentido
	var turn: float = 0.0
	for i: int in n:
		turn += wrapf(ang[(i + 1) % n] - ang[i], -PI, PI)
	var dir: float = 1.0 if turn > 0.0 else -1.0
	var sx: float = 0.0
	var sy: float = 0.0
	for i: int in n:
		var ph: float = ang[i] - dir * TAU * float(i) / float(n)
		sx += cos(ph)
		sy += sin(ph)
	var ph0: float = atan2(sy, sx)
	var out := PackedFloat32Array()
	for i: int in n:
		out.append(ph0 + dir * TAU * float(i) / float(n))
	return out


static func _blend_angles(a: PackedFloat32Array, b: PackedFloat32Array, t: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i: int in a.size():
		out.append(a[i] + wrapf(b[i] - a[i], -PI, PI) * t)
	return out


## Ponto de anel em quadrantes elípticos: r4 = (frente, lado o+, trás, lado o−).
static func _qpt(c: Vector3, fv: Vector3, ov: Vector3, g: float, r4: Vector4) -> Vector3:
	var cg: float = cos(g)
	var sg: float = sin(g)
	var rf: float = r4.x if cg > 0.0 else r4.z
	var ro: float = r4.y if sg > 0.0 else r4.w
	return c + fv * cg * rf + ov * sg * ro


func _new_ring(c: Vector3, fv: Vector3, ov: Vector3, ang: PackedFloat32Array, r4: Vector4, mod: Callable = Callable()) -> Array:
	var ring: Array = []
	for g: float in ang:
		var q: Vector3 = _qpt(c, fv, ov, g, r4)
		if mod.is_valid():
			var dr: float = mod.call(g)
			q += (q - c).normalized() * dr
		ring.append(P.add_vertex(q))
	return ring


static func _frame(axis: Vector3, front_hint: Vector3, lateral_hint: Vector3) -> Array:
	var d: Vector3 = axis.normalized()
	var fv: Vector3 = (front_hint - d * front_hint.dot(d)).normalized()
	var ov: Vector3 = d.cross(fv).normalized()
	if ov.dot(lateral_hint) < 0.0:
		ov = -ov
	return [d, fv, ov]


# ------------------------------------------------------------------------------------------ braço + mão

func _build_arm(T: Array, side: int) -> void:
	var M: int = _tm
	var hr: Vector2i = _hole_rows()
	var ia: int = hr.x
	var nh: int = hr.y
	var hc: int = 2 if M >= 24 else 1
	var cs: int = M / 4 if side > 0 else 3 * M / 4
	var cf: int = cs - side * hc
	var cb: int = cs + side * hc
	var hole: Array = []
	for rr: int in range(ia, ia + nh + 1):
		hole.append(T[rr][(cf + M) % M])
	for k: int in range(1, 2 * hc):
		hole.append(T[ia + nh][(cf + side * k + M) % M])
	for rr: int in range(ia + nh, ia - 1, -1):
		hole.append(T[rr][(cb + M) % M])
	for k: int in range(2 * hc - 1, 0, -1):
		hole.append(T[ia][(cf + side * k + M) % M])
	var na: int = hole.size()
	var sx: float = sc["sx"]
	var hy: float = sc["hy"]
	var gi: float = sc["girth"]
	var mus: float = sc["mus"]
	var ua: Vector3 = J[UAR if side > 0 else UAL]
	var fa: Vector3 = J[FAR if side > 0 else FAL]
	var hd: Vector3 = J[HDR if side > 0 else HDL]
	# anel da raiz (cava), elipse inclinada em volta da articulação
	var c_root := Vector3(0.175 * sx * side, 1.392 * hy, 0.006)
	var tilt: float = deg_to_rad(24.0)
	var up_t := Vector3(sin(tilt) * side, cos(tilt), 0.0)
	var fr := Vector3(0, 0, -1)
	var r_f: float = 0.064 * float(sc["chest"])
	var r_u: float = 0.077 * lerpf(1.0, gi, 0.5)
	var beta := PackedFloat32Array()
	for k: int in na:
		var b: float = (float(k) - float(nh) * 0.5) * TAU / float(na)
		beta.append(b)
		var q: Vector3 = c_root + fr * cos(b) * r_f + up_t * sin(b) * r_u
		# axila mais funda, topo do deltoide arredondado
		if sin(b) < 0.0:
			q += Vector3(-0.012 * side, 0.0, 0.0) * (-sin(b))
		P.set_pos(hole[k], q)
		P.set_attr(hole[k], CgPoly.A_ARM, 0.0)
	set_meta(("root_r" if side > 0 else "root_l"), {"c": c_root, "r": maxf(r_f, r_u), "side": side})
	# anéis do braço
	var L_u: float = ua.distance_to(fa)
	var L_f: float = fa.distance_to(hd)
	var du: Vector3 = (fa - ua) / L_u
	var dfo: Vector3 = (hd - fa) / L_f
	var lat := Vector3(side, 0.35, 0)
	var fu: Array = _frame(du, Vector3(0, 0, -1), lat)
	var ff: Array = _frame(dfo, Vector3(0, 0, -1), lat)
	# (s ao longo do úmero em fração de L_u, raios frente/lat/trás/med, deslocamento lateral)
	var up_rings: Array = [
		[0.08, Vector4(0.054, 0.062, 0.055, 0.044), 0.010],
		[0.25, Vector4(0.051, 0.058, 0.053, 0.042), 0.006],
		[0.43, Vector4(0.047, 0.050, 0.049, 0.041), 0.002],
		[0.60, Vector4(0.049 + 0.004 * (mus - 1.0), 0.043, 0.048, 0.042), 0.0],
		[0.77, Vector4(0.044, 0.040, 0.045, 0.041), 0.0],
		[0.92, Vector4(0.038, 0.038, 0.041, 0.041), 0.0],
		[1.0, Vector4(0.035, 0.038, 0.041, 0.042), 0.0],
	]
	var fo_rings: Array = [
		[0.11, Vector4(0.039, 0.045, 0.039, 0.041)],
		[0.29, Vector4(0.040, 0.046, 0.037, 0.040)],
		[0.50, Vector4(0.034, 0.038, 0.032, 0.034)],
		[0.73, Vector4(0.028, 0.030, 0.027, 0.027)],
		[0.90, Vector4(0.026, 0.023, 0.025, 0.022)],
		[1.0, Vector4(0.0265, 0.0185, 0.025, 0.0185)],
	]
	if M < 24:
		up_rings = [up_rings[1], up_rings[3], up_rings[6]]
		fo_rings = [fo_rings[1], fo_rings[3], fo_rings[5]]
	var prev: Array = hole
	var ang: PackedFloat32Array = beta
	var ring_list: Array = []
	var k_r: int = 0
	for rr: Array in up_rings:
		var t: float = rr[0]
		var c: Vector3 = ua + du * (L_u * t) + (fu[2] as Vector3) * float(rr[2])
		var r4: Vector4 = rr[1] * gi * 1.08
		if t < 0.5:
			r4.y *= lerpf(1.0, 1.0 + 0.08 * (mus - 1.0), 1.0)
		var axis: Vector3 = du
		var fvv: Vector3 = fu[1]
		var ovv: Vector3 = fu[2]
		var ring: Array = _new_ring(c, fvv, ovv, ang, r4)
		_bridge_tag(prev, ring, T_UPPERARM, c - axis * 0.05)
		for v: Variant in ring:
			_arm_vertex(int(v), side, L_u * t, L_u, L_f)
		prev = ring
		k_r += 1
		ring_list.append(ring)
	for rr: Array in fo_rings:
		var t: float = rr[0]
		var c: Vector3 = fa + dfo * (L_f * t)
		var r4: Vector4 = rr[1] * gi * (1.10 if t < 0.85 else 1.0)
		if t > 0.85:
			r4 = Vector4(r4.x / gi * lerpf(1.0, gi, 0.4), r4.y / gi * lerpf(1.0, gi, 0.4), r4.z / gi * lerpf(1.0, gi, 0.4),
				r4.w / gi * lerpf(1.0, gi, 0.4))
		var ring: Array = _new_ring(c, ff[1], ff[2], ang, r4)
		_bridge_tag(prev, ring, T_FOREARM, c - dfo * 0.05)
		for v: Variant in ring:
			_arm_vertex(int(v), side, L_u + L_f * t, L_u, L_f)
		prev = ring
	_build_hand(prev, ang, side, hd, dfo, ff[1], ff[2])


func _bridge_tag(ra: Array, rb: Array, tag: int, inside_hint: Vector3) -> void:
	var n: int = ra.size()
	for i: int in n:
		var j: int = (i + 1) % n
		var q: Array = [ra[i], ra[j], rb[j], rb[i]]
		var fc: Vector3 = (P.get_pos(ra[i]) + P.get_pos(ra[j]) + P.get_pos(rb[j]) + P.get_pos(rb[i])) * 0.25
		var ca := Vector3.ZERO
		var cb := Vector3.ZERO
		for k: int in n:
			ca += P.get_pos(ra[k])
			cb += P.get_pos(rb[k])
		ca /= float(n)
		cb /= float(n)
		var ax: Vector3 = cb - ca
		var tt: float = clampf((fc - ca).dot(ax) / maxf(ax.length_squared(), 1e-9), 0.0, 1.0)
		P.add_face_out(q, ca + ax * tt, tag)


func _arm_vertex(v: int, side: int, s: float, L_u: float, L_f: float) -> void:
	var ua: int = UAR if side > 0 else UAL
	var fab: int = FAR if side > 0 else FAL
	var hdb: int = HDR if side > 0 else HDL
	var shb: int = SHR if side > 0 else SHL
	var w: Dictionary = {}
	var e: float = smoothstep(L_u - 0.035, L_u + 0.035, s)
	var h: float = smoothstep(L_u + L_f * 0.70, L_u + L_f, s) * 0.35
	var sh: float = (1.0 - smoothstep(0.0, 0.06, s)) * 0.2
	w[shb] = sh
	w[ua] = (1.0 - e) * (1.0 - sh)
	w[fab] = e * (1.0 - h)
	w[hdb] = e * h
	P.set_weights(v, w)
	P.set_attr(v, CgPoly.A_ARM, s / (L_u + L_f))
	P.set_attr(v, CgPoly.A_LEG, -1.0)
	P.set_attr(v, CgPoly.A_SIDE, float(side))


func _hand_vertex(v: int, side: int, t: float) -> void:
	var fab: int = FAR if side > 0 else FAL
	var hdb: int = HDR if side > 0 else HDL
	var h: float = lerpf(0.75, 1.0, smoothstep(0.0, 0.35, t))
	P.set_weights(v, {hdb: h, fab: 1.0 - h})
	P.set_attr(v, CgPoly.A_ARM, 1.0 + t)
	P.set_attr(v, CgPoly.A_LEG, -1.0)
	P.set_attr(v, CgPoly.A_HAND, 1.0)
	P.set_attr(v, CgPoly.A_SIDE, float(side))


## Mão: palma em 3 linhas (12 vértices: dorso d0..d4, lado ulnar, palma p4..p0, lado radial), 4 dedos com anéis
## de 4 vértices saindo da linha dos nós e polegar saindo da parede rádio-palmar. `ang`: ângulos do anel do punho.
func _build_hand(wrist: Array, ang: PackedFloat32Array, side: int, hj: Vector3, dh0: Vector3, fv: Vector3, ov: Vector3) -> void:
	var hs: float = float(sc["hand"]) * lerpf(1.0, float(sc["girth"]), 0.3)
	# leve flexão do punho para a palma (−ov) e desvio ulnar
	var dh: Vector3 = (dh0 + (-ov) * 0.10 + (-fv) * 0.05).normalized()
	var fh: Vector3 = (fv - dh * fv.dot(dh)).normalized()   # lado do polegar
	var oh: Vector3 = dh.cross(fh).normalized()               # dorso
	if oh.dot(ov) < 0.0:
		oh = -oh
	var pt := func(L: float, W: float, N: float) -> Vector3:
		return hj + (dh * L + fh * W + oh * N) * hs
	if not bool(dens.get("fingers", true)):
		# mão simplificada (LOD baixo): palma + bloco dos dedos fechado
		var prev: Array = wrist
		var specs: Array = [[0.04, 0.030, 0.016], [0.09, 0.044, 0.014], [0.15, 0.040, 0.012], [0.18, 0.030, 0.010]]
		for s: Array in specs:
			var ring: Array = []
			for g: float in ang:
				var q: Vector3 = pt.call(float(s[0]) + 0.012 * cos(g), cos(g) * float(s[1]), sin(g) * float(s[2]))
				var v: int = P.add_vertex(q)
				_hand_vertex(v, side, float(s[0]) / 0.19)
				ring.append(v)
			_bridge_tag(prev, ring, T_HAND, P.get_pos(ring[0]) * 0.0 + pt.call(float(s[0]) - 0.03, 0.0, 0.0))
			prev = ring
		P.add_face_out(prev, pt.call(0.12, 0.0, 0.0), T_HAND)
		return
	# --- palma: ordem dos 12 = s_r, d0..d4, s_u, p4..p0 (mesma ordem angular do punho: 0 = lado do polegar)
	var rows_L: Array = [0.030, 0.063, 0.098]
	var Wd: Array = [[0.029, 0.015, 0.0, -0.014, -0.027], [0.037, 0.019, 0.0, -0.017, -0.034],
		[0.0435, 0.0225, 0.001, -0.0195, -0.0375]]
	var Nd: Array = [[0.013, 0.0165, 0.0175, 0.016, 0.012], [0.012, 0.0145, 0.015, 0.014, 0.011],
		[0.010, 0.0125, 0.0125, 0.0115, 0.009]]
	var Np: Array = [[-0.024, -0.020, -0.016, -0.016, -0.018], [-0.020, -0.016, -0.014, -0.015, -0.017],
		[-0.012, -0.0125, -0.0125, -0.012, -0.011]]
	var side_r: Array = [[0.036, -0.004], [0.043, -0.002], [0.047, -0.001]]
	var side_u: Array = [[-0.033, -0.002], [-0.039, -0.002], [-0.042, -0.001]]
	var knL: Array = [0.0, 0.0, 0.0, -0.004, -0.012]   # linha dos nós arqueada (mínimo mais curto)
	var palm: Array = []
	for r: int in 3:
		var L: float = rows_L[r]
		var ring: Array = []
		var ext: float = 1.0 if r == 2 else 0.0
		ring.append(P.add_vertex(pt.call(L + ext * -0.004, side_r[r][0], side_r[r][1])))
		for i: int in 5:
			ring.append(P.add_vertex(pt.call(L + ext * float(knL[i]), Wd[r][i], Nd[r][i])))
		ring.append(P.add_vertex(pt.call(L + ext * -0.014, side_u[r][0], side_u[r][1])))
		for i: int in range(4, -1, -1):
			ring.append(P.add_vertex(pt.call(L + ext * float(knL[i]) - 0.002 * ext, Wd[r][i], Np[r][i])))
		for v: Variant in ring:
			_hand_vertex(int(v), side, L / 0.19)
		palm.append(ring)
	# ordem do punho: ang[k] crescente a partir de 0 = frente (lado do polegar). Garante o mesmo sentido.
	var wr: Array = wrist
	var wa: PackedFloat32Array = _ring_angles(wrist, hj, fh, oh)
	var pa: PackedFloat32Array = _ring_angles(palm[0], hj + dh * 0.03 * hs, fh, oh)
	var shift: int = 0
	var best: float = 1e9
	for s: int in 12:
		var err: float = 0.0
		for k: int in 12:
			err += absf(wrapf(wa[(k + s) % 12] - pa[k], -PI, PI))
		if err < best:
			best = err
			shift = s
	var turn_w: float = wrapf(wa[1] - wa[0], -PI, PI)
	var turn_p: float = wrapf(pa[1] - pa[0], -PI, PI)
	if signf(turn_w) != signf(turn_p):
		# sentido oposto: inverte a palma
		for r: int in 3:
			var rv: Array = palm[r]
			var nr: Array = [rv[0]]
			for k: int in range(11, 0, -1):
				nr.append(rv[k])
			palm[r] = nr
		pa = _ring_angles(palm[0], hj + dh * 0.03 * hs, fh, oh)
		best = 1e9
		for s: int in 12:
			var err2: float = 0.0
			for k: int in 12:
				err2 += absf(wrapf(wa[(k + s) % 12] - pa[k], -PI, PI))
			if err2 < best:
				best = err2
				shift = s
	var wr2: Array = []
	for k: int in 12:
		wr2.append(wr[(k + shift) % 12])
	var inside0: Vector3 = hj + dh * 0.01
	_bridge_tag(wr2, palm[0], T_HAND, inside0)
	# M1 -> M2 (sem o quad do polegar: índices 11 (p0) e 0 (s_r))
	var pr: Array = palm[0]
	var pk: Array = palm[1]
	var thumb_q: Array = []
	for i: int in 12:
		var j: int = (i + 1) % 12
		if i == 11:
			thumb_q = [pr[11], pr[0], pk[0], pk[11]]
			continue
		P.add_face_out([pr[i], pr[j], pk[j], pk[i]], pt.call(0.045, 0.0, 0.0), T_HAND)
	_bridge_tag(palm[1], palm[2], T_HAND, pt.call(0.08, 0.0, 0.0))
	var K: Array = palm[2]
	# índices em K: 0 s_r, 1..5 d0..d4, 6 s_u, 7 p4, 8 p3, 9 p2, 10 p1, 11 p0
	var dk: Array = [K[1], K[2], K[3], K[4], K[5]]
	var pkk: Array = [K[11], K[10], K[9], K[8], K[7]]
	# tampas laterais na linha dos nós
	P.add_face_out([K[0], dk[0], pkk[0]], pt.call(0.09, 0.0, 0.0), T_HAND)
	P.add_face_out([K[6], pkk[4], dk[4]], pt.call(0.09, 0.0, 0.0), T_HAND)
	# dedos: índice, médio, anelar, mínimo
	var seg: Array = [[0.041, 0.025, 0.021], [0.046, 0.029, 0.022], [0.043, 0.027, 0.022], [0.034, 0.021, 0.019]]
	var rad: Array = [0.0098, 0.0102, 0.0095, 0.0084]
	var spread: Array = [0.07, 0.0, -0.06, -0.14]
	var curl: Array = [0.20, 0.42, 0.26]   # MCP, PIP, DIP (rad) — mão relaxada
	for fi: int in 4:
		var base: Array = [dk[fi], dk[fi + 1], pkk[fi + 1], pkk[fi]]
		var cbase := Vector3.ZERO
		for v: Variant in base:
			cbase += P.get_pos(int(v))
		cbase /= 4.0
		var dir: Vector3 = (dh + fh * float(spread[fi])).normalized()
		var bend_axis: Vector3 = fh.cross(dir).normalized()   # gira para a palma
		if bend_axis.dot(dh.cross(oh)) < 0.0:
			bend_axis = -bend_axis
		var curl_k: float = 1.0 + 0.25 * float(fi) / 3.0
		_finger(base, cbase, dir, oh, fh, seg[fi], float(rad[fi]) * hs, curl, curl_k, side, hs, bend_axis)
	# polegar
	var cth := Vector3.ZERO
	for v: Variant in thumb_q:
		cth += P.get_pos(int(v))
	cth /= 4.0
	var tdir: Vector3 = (fh * 0.50 + dh * 0.78 - oh * 0.42).normalized()
	_finger(thumb_q, cth, tdir, (oh * 0.6 + fh * 0.4).normalized(), -dh, [0.025, 0.023, 0.021], 0.0122 * hs,
		[0.12, 0.30, 0.22], 1.0, side, hs, Vector3.ZERO, true)


func _finger(base: Array, c0: Vector3, dir0: Vector3, up: Vector3, _wv: Vector3, seg: Array, r0: float,
		curl: Array, ck: float, side: int, hs: float, bend_axis: Vector3, thumb: bool = false) -> void:
	# anéis: meio de cada falange e articulações; ponta arredondada
	var c: Vector3 = c0
	var dir: Vector3 = dir0
	var ax: Vector3 = bend_axis
	if ax == Vector3.ZERO:
		ax = dir.cross(up).normalized()
		# polegar curva em direção à palma
		ax = -ax
	var prev: Array = base
	var fr: Array = _frame(dir, up, dir.cross(up))
	var pang: PackedFloat32Array = _ring_angles(base, c0, fr[1], fr[2])
	var uang: PackedFloat32Array = _uniform_like(pang)
	# os cantos do anel quadrado: alinha em ±45°/±135° em volta do "up"
	var steps: Array = []
	for si: int in 3:
		var L: float = float(seg[si]) * hs
		var rr: float = r0 * lerpf(1.0, 0.80, float(si) / 2.0)
		steps.append([0.5, rr * (1.02 if si == 0 else 0.98), si])
		steps.append([1.0, rr * (1.08 if si < 2 else 0.9), si])
	var t_total: float = 0.0
	for st: Array in steps:
		var si: int = st[2]
		var L2: float = float(seg[si]) * hs * 0.5
		if float(st[0]) == 0.5:
			dir = dir.rotated(ax, float(curl[si]) * ck * 0.5)
		c += dir * L2
		if float(st[0]) == 1.0 and si < 2:
			dir = dir.rotated(ax, float(curl[si]) * ck * 0.5)
		t_total += L2
		var f2: Array = _frame(dir, up, dir.cross(up))
		var rr: float = st[1]
		if si == 2 and float(st[0]) == 1.0:
			rr *= 0.62
			c -= dir * L2 * 0.25
		var ang2: PackedFloat32Array = _blend_angles(pang, uang, 1.0)
		# seção um pouco achatada (mais larga que alta)
		var r4 := Vector4(rr * 1.05, rr * 0.92, rr * 1.05, rr * 0.92)
		var ring: Array = _new_ring(c, f2[1], f2[2], ang2, r4)
		_bridge_tag(prev, ring, T_HAND, c - dir * 0.02)
		for v: Variant in ring:
			_hand_vertex(int(v), side, 0.55 + t_total / 0.19)
		prev = ring
	P.add_face_out(prev, c - dir * 0.01, T_HAND)


# ------------------------------------------------------------------------------------------ perna + pé

func _build_leg(T: Array, side: int) -> void:
	var M: int = _tm
	var P0: Array = T[0]
	var hip: Vector3 = J[THR if side > 0 else THL]
	var kn: Vector3 = J[SNR if side > 0 else SNL]
	var an: Vector3 = J[FTR if side > 0 else FTL]
	var hy: float = sc["hy"]
	var gi: float = sc["girth"]
	var mus: float = sc["mus"]
	# vértice da virilha (compartilhado pelas duas pernas)
	if not has_meta("crotch"):
		var rows: Array = get_meta("torso_rows")
		var cv: int = P.add_vertex(Vector3(0, float(rows[0]["y"]) - 0.040 * hy, 0.012))
		P.set_weights(cv, {HIPS: 0.6, THL: 0.2, THR: 0.2})
		P.set_attr(cv, CgPoly.A_ARM, -1.0)
		P.set_attr(cv, CgPoly.A_LEG, 0.0)
		P.set_attr(cv, CgPoly.A_TORSO, 1.0)
		set_meta("crotch", cv)
	var C: int = get_meta("crotch")
	var ring0: Array = []
	if side > 0:
		for i: int in range(0, M / 2 + 1):
			ring0.append(P0[i])
	else:
		for i: int in range(M / 2, M):
			ring0.append(P0[i])
		ring0.append(P0[0])
	ring0.append(C)
	var lat := Vector3(side, 0, 0)
	var d_th: Vector3 = (kn - hip).normalized()
	var d_sh: Vector3 = (an - kn).normalized()
	var fth: Array = _frame(d_th, Vector3(0, 0, -1), lat)
	var fsh: Array = _frame(d_sh, Vector3(0, 0, -1), lat)
	var c_first: Vector3 = hip + Vector3(0.012 * side, -0.115 * hy, 0.008)
	var a0: PackedFloat32Array = _ring_angles(ring0, c_first, fth[1], fth[2])
	var au: PackedFloat32Array = _uniform_like(a0)
	# anéis da perna: y (adulto), raios (frente, lateral, trás, medial), deslocamento lateral
	var vm: float = 0.004 * (mus - 1.0)
	var rings: Array = [
		[0.800, Vector4(0.072, 0.074, 0.080, 0.064), 0.010, 0.55],
		[0.730, Vector4(0.071, 0.072, 0.073, 0.062), 0.008, 0.85],
		[0.660, Vector4(0.067 + vm, 0.068, 0.066, 0.060), 0.004, 1.0],
		[0.595, Vector4(0.060, 0.058, 0.059, 0.058 + vm), 0.000, 1.0],
		[0.548, Vector4(0.052, 0.050, 0.052, 0.054), -0.002, 1.0],
		[0.508, Vector4(0.049, 0.047, 0.047, 0.050), -0.002, 1.0],
		[0.468, Vector4(0.045, 0.046, 0.049, 0.048), 0.0, 1.0],
		[0.420, Vector4(0.041, 0.050, 0.058 + vm, 0.053), 0.0, 1.0],
		[0.365, Vector4(0.037, 0.047, 0.056 + vm, 0.050), 0.0, 1.0],
		[0.305, Vector4(0.033, 0.039, 0.046, 0.040), 0.0, 1.0],
		[0.245, Vector4(0.029, 0.032, 0.037, 0.032), 0.0, 1.0],
		[0.185, Vector4(0.027, 0.029, 0.031, 0.029), 0.0, 1.0],
		[0.138, Vector4(0.027, 0.029, 0.029, 0.030), 0.0, 1.0],
	]
	if M < 24:
		rings = [rings[1], rings[3], rings[5], rings[7], rings[10], rings[12]]
		for rr: Array in rings:
			rr[3] = 1.0
	var prev: Array = ring0
	var ang: PackedFloat32Array = a0
	var knee_y: float = kn.y / hy
	for rr: Array in rings:
		var yn: float = rr[0]
		var y: float = yn * hy
		var on_thigh: bool = yn > knee_y
		var c: Vector3
		var fr: Array
		if on_thigh:
			var t: float = (hip.y - y) / (hip.y - kn.y)
			c = hip.lerp(kn, t)
			fr = fth
		else:
			var t2: float = (kn.y - y) / (kn.y - an.y)
			c = kn.lerp(an, t2)
			fr = fsh
		c += (fr[2] as Vector3) * float(rr[2])
		ang = _blend_angles(a0, au, float(rr[3]))
		var r4: Vector4 = rr[1] * gi * (1.19 if yn > 0.2 else 1.13)
		var mod := Callable()
		if absf(yn - 0.508) < 0.045:
			# patela
			var kk: float = 1.0 - absf(yn - 0.508) / 0.045
			mod = func(g: float) -> float: return 0.006 * kk * _bump(g, 0.0, 0.45)
		var ring: Array = _new_ring(c, fr[1], fr[2], ang, r4, mod)
		_bridge_tag(prev, ring, T_THIGH if on_thigh else T_SHIN, c + Vector3(0, 0.04, 0))
		for v: Variant in ring:
			_leg_vertex(int(v), side, y, hip, kn, an)
		prev = ring
	_build_foot(prev, ang, side, an, fsh)


func _leg_vertex(v: int, side: int, y: float, hip: Vector3, kn: Vector3, an: Vector3) -> void:
	var th: int = THR if side > 0 else THL
	var sn: int = SNR if side > 0 else SNL
	var ft: int = FTR if side > 0 else FTL
	var w: Dictionary = {}
	var k: float = 1.0 - smoothstep(kn.y - 0.045, kn.y + 0.045, y)
	var a: float = 1.0 - smoothstep(an.y + 0.015, an.y + 0.07, y)
	var h: float = smoothstep(hip.y - 0.16, hip.y - 0.06, y) * 0.3
	w[HIPS] = h
	w[th] = (1.0 - k) * (1.0 - h)
	w[sn] = k * (1.0 - a)
	w[ft] = k * a
	P.set_weights(v, w)
	P.set_attr(v, CgPoly.A_LEG, clampf((hip.y - y) / (hip.y - an.y), 0.0, 1.0))
	P.set_attr(v, CgPoly.A_ARM, -1.0)
	P.set_attr(v, CgPoly.A_SIDE, float(side))


func _foot_vertex(v: int, side: int, t: float) -> void:
	var ft: int = FTR if side > 0 else FTL
	P.set_weights(v, {ft: 1.0})
	P.set_attr(v, CgPoly.A_LEG, 1.0 + t)
	P.set_attr(v, CgPoly.A_ARM, -1.0)
	P.set_attr(v, CgPoly.A_SIDE, float(side))


## Pé: loft ao longo de um eixo que dobra do tornozelo para a frente; calcanhar e arco por perfis.
func _build_foot(ankle_ring: Array, ang: PackedFloat32Array, side: int, an: Vector3, fsh: Array) -> void:
	var fs: float = sc["foot"]
	var yaw: float = deg_to_rad(7.0) * side   # ponta para fora
	var basis := Basis(Vector3.UP, -yaw)
	var hy: float = sc["hy"]
	var A := Vector3(an.x, 0.0, an.z)
	var pts: Array = [
		# (pos rel. tornozelo no chão, eixo, meia-largura lat/med, cima, baixo)
		[Vector3(0.0, 0.088, 0.004), Vector3(0, -1, -0.08), 0.031, 0.029, 0.028, 0.031],
		[Vector3(0.0, 0.058, 0.012), Vector3(0, -0.72, -0.69), 0.034, 0.032, 0.036, 0.056],
		[Vector3(0.0, 0.040, -0.040), Vector3(0, -0.25, -0.97), 0.039, 0.036, 0.040, 0.040],
		[Vector3(0.002, 0.034, -0.095), Vector3(0, -0.12, -0.99), 0.045, 0.040, 0.034, 0.030],
		[Vector3(0.004, 0.028, -0.150), Vector3(0, -0.10, -0.99), 0.051, 0.044, 0.026, 0.028],
		[Vector3(0.002, 0.022, -0.183), Vector3(0, -0.12, -0.99), 0.046, 0.042, 0.018, 0.022],
		[Vector3(0.0, 0.018, -0.203), Vector3(0, -0.15, -0.99), 0.030, 0.032, 0.011, 0.014],
	]
	var prev: Array = ankle_ring
	# referencial do pé: "frente" do anel = dorso (cima) depois que o eixo deita
	var fv_prev: Vector3 = fsh[1]
	var nprev: int = 0
	for k: int in pts.size():
		var e: Array = pts[k]
		var rel: Vector3 = e[0]
		rel = Vector3(rel.x * side, rel.y, rel.z) * Vector3(fs, hy, fs)
		var c: Vector3 = A + basis * rel
		var axis: Vector3 = (basis * (e[1] as Vector3)).normalized()
		# frente do anel = projeção de (cima+frente) ⟂ eixo, contínua
		var up_hint: Vector3 = (Vector3(0, 0, -1) * 0.3 + Vector3.UP).normalized() if k > 0 else fv_prev
		var fr: Array = _frame(axis, up_hint if k > 1 else fv_prev.lerp(Vector3.UP, 0.5 * k), Vector3(side, 0, 0))
		var lat_r: float = e[2]
		var med_r: float = e[3]
		var top_r: float = e[4]
		var bot_r: float = e[5]
		var r4 := Vector4(top_r, lat_r, bot_r, med_r) * fs * 1.1
		# anel: usa os ângulos do tornozelo (projetados no novo plano) para manter a correspondência
		var pa: PackedFloat32Array = _ring_angles(prev, _ring_center(prev), fr[1], fr[2])
		var ua: PackedFloat32Array = _uniform_like(pa)
		var a2: PackedFloat32Array = _blend_angles(pa, ua, 0.6)
		var mod := Callable()
		if k >= 2 and k <= 4:
			# arco plantar (lado medial do solado sobe)
			mod = func(g: float) -> float: return -0.010 * _bump(g, -2.2, 0.5) if side > 0 else -0.010 * _bump(g, 2.2, 0.5)
		var ring: Array = _new_ring(c, fr[1], fr[2], a2, r4, mod)
		_bridge_tag(prev, ring, T_FOOT, c - axis * 0.03)
		for v: Variant in ring:
			_foot_vertex(int(v), side, float(k) / 6.0)
		prev = ring
		fv_prev = fr[1]
		nprev += 1
	var tip_c: Vector3 = _ring_center(prev)
	P.add_face_out(prev, tip_c + (basis * Vector3(0, 0, 0.02)), T_FOOT)


func _ring_center(ring: Array) -> Vector3:
	var c := Vector3.ZERO
	for v: Variant in ring:
		c += P.get_pos(int(v))
	return c / float(ring.size())


## Recalcula os pesos do tronco (precisa das raízes dos braços) — chamar depois de build_cage().
func finalize_weights(T_ids: Array = []) -> void:
	var roots: Array = []
	for side: int in [1, -1]:
		if has_meta(("root_r" if side > 0 else "root_l")):
			roots.append(get_meta(("root_r" if side > 0 else "root_l")))
	for v: int in P.vcount():
		if P.get_attr(v, CgPoly.A_TORSO) > 0.5 and P.get_attr(v, CgPoly.A_LEG) < -0.5:
			_torso_weights(v, roots)
		elif P.get_attr(v, CgPoly.A_TORSO) > 0.5:
			pass
