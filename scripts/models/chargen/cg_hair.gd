class_name CgHair
extends RefCounted
## Cabelo com GEOMETRIA REAL (Agente 3D): mechas/tufos com seção própria (fita com espessura ou tubo), crescidas a
## partir de raízes espalhadas no couro cabeludo do CgHead (distribuição estratificada com jitter determinístico),
## penteadas por um campo de direção do estilo, com gravidade, ondas/cachos (hélice) e colisão com o SDF da
## cabeça (camadas: cada mecha fica um pouco mais afastada que as de baixo → volume natural). Uma casca fina
## escura por baixo esconde o couro entre os tufos. Nada de capacete: a silhueta sai das mechas.
## Estilos do motor: curto, undercut, topete, moicano, cacheado, crespo, afro, raspado, medio, ondulado, comprido,
## rabo, coque, trancas, dreads. Os 16 ids do catálogo mapeiam para eles (STYLE_MAP).
## Malha no espaço do osso Head (adulto). Atributos: UV = (através, ao longo 0 raiz..1 ponta), UV2.x = limiar de
## entradas (a mecha some quando recede > limiar), COLOR = (AO, acessório, variação, casca), CUSTOM0.xyz = direção
## do fio (brilho anisotrópico), CUSTOM0.w = aleatório por mecha.

const STYLE_MAP: Dictionary = {
	"careca": "", "raspado": "raspado", "militar": "curto", "moicano": "moicano", "topete": "topete",
	"black_power": "afro", "dreads": "dreads", "trancas_nago": "trancas", "rabo_cavalo": "rabo",
	"coque_samurai": "coque", "cacheado_curto": "cacheado", "liso_longo": "comprido", "franja": "medio",
	"undercut": "undercut", "descolorido": "crespo", "ondulado_medio": "ondulado",
}
const FORMAT := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT

var head: CgHead
var J: Vector3        # junta Head (adulto)
var lod: int
var rng := RandomNumberGenerator.new()
var pos := PackedVector3Array()
var nrm := PackedVector3Array()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var col := PackedColorArray()
var cus := PackedFloat32Array()
var idx := PackedInt32Array()


static func engine_style(id: String) -> String:
	return str(STYLE_MAP.get(id, "curto"))


static func has_mesh(id: String) -> bool:
	return engine_style(id) != ""


## Pintura do couro no shader da pele: 0 careca, 0,5 raspado/laterais raspadas, 1 base sob o cabelo.
static func scalp_paint(id: String) -> float:
	match id:
		"careca":
			return 0.0
		"raspado", "moicano", "undercut", "coque_samurai":
			return 0.5
	return 1.0


## Pontas descoloridas (shader `tips`).
static func tips(id: String) -> float:
	return 1.0 if id == "descolorido" else 0.0


func _init(lod_level: int) -> void:
	lod = lod_level
	var p: Dictionary = {}
	var body := CgBody.new(p, CgBody.DENS_HIGH)
	var rows: Array = body._torso_rows()
	var top: Dictionary = rows[rows.size() - 1]
	head = CgHead.new(p, CgBody.head_origin(p), float(CgBody.scales(p)["head"]), float(top["y"]), float(top["w"]))
	J = CgBody.joints(p)[CgBody.HEAD]


# ------------------------------------------------------------------------------------------ geometria básica

func _out(q: Vector3) -> Vector3:
	return head.to_world(q) - J


func _add(q: Vector3, n: Vector3, u: Vector2, rec: float, c: Color, dir: Vector3, rnd: float) -> int:
	pos.append(_out(q))
	nrm.append(n)
	uv.append(u)
	uv2.append(Vector2(rec, 0.0))
	col.append(c)
	cus.append_array([dir.x, dir.y, dir.z, rnd])
	return pos.size() - 1


func _tri(a: int, b: int, c: int) -> void:
	idx.append_array([a, c, b])   # Godot: horário = frente


## Ponto do couro cabeludo e normal na direção (θ, φ) a partir do centro da cabeça.
func _scalp(th: float, ph: float) -> Array:
	var q: Vector3 = head.cast(Vector3.ZERO, CgHead.dir_of(th, ph))
	return [q, head.grad(q)]


## Elevação (rad) da linha do cabelo no azimute θ e fator de entradas.
static func _hl(th: float) -> Vector2:
	var h: Vector2 = CgHead.hairline(rad_to_deg(th))
	return Vector2(deg_to_rad(h.x), h.y)


## Limiar de entradas de uma raiz (a mecha some quando recede > limiar).
static func _recede_thr(th: float, ph: float) -> float:
	var h: Vector2 = _hl(th)
	if h.y < 0.01:
		return 99.0
	return (rad_to_deg(ph - h.x)) / (18.0 * h.y)


# ------------------------------------------------------------------------------------------ casca

## Casca sobre o couro (θ completo, da linha do cabelo ao topo), afastada `off(t)` (t 0 linha .. 1 topo).
## `mask(th, ph)` (opcional) limita a região (ex.: só o topo).
func shell(off: Callable, cols: int, rows: int, cshell: float = 1.0, ph_min: Callable = Callable(),
		lower_back: float = 0.0) -> void:
	var grid: Array = []
	for r: int in rows + 1:
		var t: float = float(r) / float(rows)
		var row: Array = []
		for c: int in cols:
			var th: float = -PI + TAU * (float(c) + 0.5) / float(cols)
			var ph0: float = _hl(th).x if not ph_min.is_valid() else float(ph_min.call(th))
			ph0 -= lower_back * smoothstep(1.6, 2.8, absf(th))
			var ph: float = lerpf(ph0, deg_to_rad(89.0), pow(t, 0.85))
			var s: Array = _scalp(th, ph)
			var q: Vector3 = s[0]
			var n: Vector3 = s[1]
			var d: float = float(off.call(t, th))
			var o: Vector3 = q + n * d
			row.append(_add(o, n, Vector2(float(c) / float(cols), t), _recede_thr(th, ph) if t < 0.3 else 99.0,
				Color(0.55 + 0.45 * t, 0.0, 0.5, cshell), Vector3(0, -1, 0), 0.5))
		grid.append(row)
	for r: int in rows:
		for c: int in cols:
			var c2: int = (c + 1) % cols
			_tri(grid[r][c], grid[r][c2], grid[r + 1][c2])
			_tri(grid[r][c], grid[r + 1][c2], grid[r + 1][c])


# ------------------------------------------------------------------------------------------ mechas

## Raízes estratificadas na região do couro (θ, sinφ) com jitter; `mask(th, ph) -> bool`.
func roots(count: int, mask: Callable, ph_margin: float = 0.03) -> Array:
	var out: Array = []
	var n_th: int = maxi(4, int(sqrt(float(count) * 2.6)))
	var n_s: int = maxi(2, int(ceil(float(count) / float(n_th) * 1.6)))
	var cand: Array = []
	for i: int in n_th:
		for k: int in n_s:
			var th: float = -PI + TAU * (float(i) + rng.randf()) / float(n_th)
			var h: Vector2 = _hl(th)
			var s0: float = sin(h.x + ph_margin)
			var sv: float = lerpf(s0, 0.995, (float(k) + rng.randf()) / float(n_s))
			var ph: float = asin(sv)
			if mask.is_valid() and not bool(mask.call(th, ph)):
				continue
			cand.append([th, ph])
	# embaralha determinístico e corta
	for i: int in range(cand.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = cand[i]
		cand[i] = cand[j]
		cand[j] = tmp
	for i: int in mini(count, cand.size()):
		out.append(cand[i])
	return out


## Cresce uma mecha: devolve pontos (espaço local da cabeça). `spec`: len, segs, comb (Callable(q, n, th, ph) ->
## direção tangente), lift, gravity, off0, off_gain, curl_r, curl_turns, wave, target (Vector3 opcional: puxa para
## um ponto, ex. rabo/coque), body (colisão com pescoço/ombros).
func grow(th: float, ph: float, spec: Dictionary) -> Array:
	var s: Array = _scalp(th, ph)
	var q: Vector3 = s[0]
	var n: Vector3 = s[1]
	var L: float = float(spec["len"])
	var segs: int = int(spec["segs"])
	var step: float = L / float(segs)
	var d: Vector3 = (spec["comb"] as Callable).call(q, n, th, ph)
	d = (d + n * float(spec.get("lift", 0.3))).normalized()
	var pts: Array = [q + n * 0.0008]
	var p: Vector3 = pts[0]
	var off0: float = float(spec.get("off0", 0.002))
	var gain: float = float(spec.get("off_gain", 0.004))
	var grav: float = float(spec.get("gravity", 0.0))
	var target: Variant = spec.get("target", null)
	var curl_r: float = float(spec.get("curl_r", 0.0))
	var turns: float = float(spec.get("curl_turns", 0.0))
	var wave: float = float(spec.get("wave", 0.0))
	var follow: float = float(spec.get("follow", 0.0))
	var phase: float = rng.randf() * TAU
	var base_pts: Array = [p]
	for k: int in segs:
		var t: float = float(k + 1) / float(segs)
		d = (d + Vector3(0, -1, 0) * grav * step * 12.0).normalized()
		if follow > 0.0:
			# acompanha a curvatura do crânio (mecha deitada): tira parte da componente que se afasta da cabeça
			var gf: Vector3 = head.grad(p)
			var out_c: float = d.dot(gf)
			if out_c > 0.0:
				d = (d - gf * out_c * follow).normalized()
		if target != null:
			var to: Vector3 = (target as Vector3) - p
			if to.length() < step * 1.2:
				d = to.normalized()
			else:
				d = d.lerp(to.normalized(), 0.35 + 0.5 * t).normalized()
		p = p + d * step
		# colisão (camadas): distância mínima ao couro cresce ao longo da mecha
		var want: float = off0 + gain * t
		if target != null:
			want = off0 + gain * 0.3
		var sd: float = head.sdf(p)
		if sd < want:
			var g: Vector3 = head.grad(p)
			p += g * (want - sd)
			var dn: float = d.dot(g)
			if dn < 0.0:
				d = (d - g * dn).normalized()
		if bool(spec.get("body", false)):
			p = _body_push(p)
		base_pts.append(p)
	# cachos/ondas por deslocamento perpendicular (determinístico)
	var out: Array = []
	for k: int in base_pts.size():
		var t: float = float(k) / float(base_pts.size() - 1)
		var a: Vector3 = base_pts[k]
		var tng: Vector3 = ((base_pts[mini(k + 1, base_pts.size() - 1)] as Vector3) - (base_pts[maxi(k - 1, 0)] as Vector3)).normalized()
		var b1: Vector3 = tng.cross(Vector3.UP if absf(tng.y) < 0.9 else Vector3.RIGHT).normalized()
		var b2: Vector3 = tng.cross(b1).normalized()
		var w: float = smoothstep(0.0, 0.25, t)
		if curl_r > 0.0:
			var ang: float = phase + turns * TAU * t
			a += (b1 * cos(ang) + b2 * sin(ang)) * curl_r * w
		if wave > 0.0:
			a += b1 * sin(phase + t * TAU * 1.6) * wave * w
		out.append(a)
	return out


## Afasta do pescoço/ombros (cabelo comprido), no espaço local da cabeça (pose de repouso).
func _body_push(p: Vector3) -> Vector3:
	# pescoço: cilindro vertical; ombros/trapézio: elipsoide achatado
	var nk := Vector3(0, p.y, 0.035)
	var dxz := Vector2(p.x - nk.x, p.z - nk.z)
	var rn: float = 0.062
	if p.y < -0.06 and dxz.length() < rn:
		var v: Vector2 = dxz.normalized() * rn
		p.x = nk.x + v.x
		p.z = nk.z + v.y
	var sc := Vector3(0, -0.205, 0.03)
	var rr := Vector3(0.20, 0.075, 0.11)
	var e: Vector3 = (p - sc) / rr
	if e.length() < 1.0:
		p = sc + e.normalized() * rr
	return p


## Geometria de uma mecha: seção em losango (fita com espessura) ou tubo de `sides` lados, afinando na ponta.
func strand(pts: Array, width: float, thick: float, sides: int, th: float, ph: float, taper: float = 0.85,
		accent: float = 0.0, flat_up: Vector3 = Vector3.ZERO) -> void:
	var rec: float = _recede_thr(th, ph)
	var rnd: float = rng.randf()
	var rings: Array = []
	var nseg: int = pts.size()
	var prev_b := Vector3.ZERO
	for k: int in nseg:
		var t: float = float(k) / float(nseg - 1)
		var p: Vector3 = pts[k]
		var tng: Vector3 = ((pts[mini(k + 1, nseg - 1)] as Vector3) - (pts[maxi(k - 1, 0)] as Vector3)).normalized()
		var g: Vector3 = head.grad(p) if flat_up == Vector3.ZERO else flat_up
		var bw: Vector3 = tng.cross(g).normalized()     # largura: ao longo da superfície
		if bw.length() < 0.5:
			bw = prev_b if prev_b != Vector3.ZERO else Vector3.RIGHT
		if prev_b != Vector3.ZERO and bw.dot(prev_b) < 0.0:
			bw = -bw
		prev_b = bw
		var bn: Vector3 = bw.cross(tng).normalized()     # espessura: para fora
		var sz: float = 1.0 - taper * pow(t, 1.6)
		var w: float = width * sz * (0.75 + 0.25 * smoothstep(0.0, 0.15, t))
		var hh: float = thick * sz
		var ring: Array = []
		var ao: float = lerpf(0.35, 1.0, smoothstep(0.0, 0.6, t))
		for i: int in sides:
			var a: float = TAU * float(i) / float(sides)
			var off: Vector3 = bw * cos(a) * w * 0.5 + bn * sin(a) * hh * 0.5
			var nn: Vector3 = (bw * cos(a) / maxf(w, 1e-4) + bn * sin(a) / maxf(hh, 1e-4)).normalized()
			nn = (nn + bn * 0.8).normalized()   # normal "para fora" da camada (sombreamento suave de mecha)
			ring.append(_add(p + off, nn, Vector2(float(i) / float(sides), t), rec, Color(ao, accent, rnd, 0.0), tng, rnd))
		rings.append(ring)
	for k: int in nseg - 1:
		for i: int in sides:
			var j: int = (i + 1) % sides
			_tri(rings[k][i], rings[k][j], rings[k + 1][j])
			_tri(rings[k][i], rings[k + 1][j], rings[k + 1][i])


# ------------------------------------------------------------------------------------------ campos de penteado

## Tangente da esfera em q apontando para "dir" (projetada no plano tangente).
static func _tan(n: Vector3, dir: Vector3) -> Vector3:
	var t: Vector3 = dir - n * dir.dot(n)
	return t.normalized() if t.length() > 1e-5 else Vector3(0, -1, 0)


static func comb_back(q: Vector3, n: Vector3, _th: float, _ph: float) -> Vector3:
	return _tan(n, Vector3(q.x * 0.6, -0.3, 1.0).normalized())


static func comb_down(q: Vector3, n: Vector3, _th: float, _ph: float) -> Vector3:
	# a partir do topo, para baixo e para fora (risca no meio)
	return _tan(n, Vector3(signf(q.x) * 0.5 + q.x * 4.0, -1.0, q.z * 4.0 + 0.25).normalized())


static func comb_fringe(q: Vector3, n: Vector3, _th: float, _ph: float) -> Vector3:
	# franja: a frente cai para a testa; laterais e trás para baixo
	var front: float = smoothstep(0.0, -0.05, q.z)
	return _tan(n, Vector3(q.x * 3.0 + 0.15, -0.6, -1.0 * front + 1.2 * (1.0 - front)).normalized())


static func comb_up(q: Vector3, n: Vector3, _th: float, _ph: float) -> Vector3:
	return _tan(n, Vector3(0, 1, 0.35).normalized()) * 0.3 + n * 0.7


# ------------------------------------------------------------------------------------------ estilos

func _density(n0: int) -> int:
	return [n0, int(n0 * 0.38), int(n0 * 0.12)][lod]


func _segs(s0: int) -> int:
	return [s0, maxi(2, int(ceil(s0 * 0.5))), 2][lod]


func _sides(s0: int) -> int:
	return s0 if lod == 0 else 3


func _cap(off_top: float, cols: int = 36, rows: int = 10, ph_min: Callable = Callable(), lower_back: float = 0.0) -> void:
	var c: int = [cols, cols / 2, cols / 3][lod]
	var r: int = [rows, rows / 2, maxi(2, rows / 4)][lod]
	shell(func(t: float, _th: float) -> float: return lerpf(0.0004, off_top, smoothstep(0.0, 0.25, t)), c, r, 1.0,
		ph_min, lower_back)


func build_style(st: String) -> void:
	rng.seed = hash(st) & 0x7fffffff
	match st:
		"raspado":
			shell(func(t: float, _th: float) -> float: return lerpf(0.0002, 0.0011, smoothstep(0.0, 0.2, t)),
				[72, 30, 12][lod], [22, 8, 3][lod], 1.0)
		"curto":
			# corte militar: base densa (casca) + mechas curtas deitadas, sem espetar
			_cap(0.0032)
			_tufts(_density(270), 0.016, 0.028, 3, 0.0062, 0.0012, 3, func(th: float, ph: float) -> bool: return true,
				comb_back, 0.02, 0.0, 0.0024, 0.0008, {"side_short": 0.55, "taper": 0.45, "follow": 0.8})
		"undercut":
			var topmask := func(th: float, ph: float) -> bool: return ph > deg_to_rad(28.0) + 0.25 * absf(sin(th)) * 0.0 and absf(th) < 2.2 or ph > deg_to_rad(58.0)
			_cap(0.0014, 36, 10, func(th: float) -> float: return deg_to_rad(26.0) if absf(th) < 2.3 else deg_to_rad(50.0))
			_tufts(_density(110), 0.055, 0.085, 6, 0.016, 0.0028, 4, topmask, comb_back, 0.12, 0.3, 0.003, 0.006, {"taper": 0.5, "follow": 0.85})
		"topete":
			_cap(0.002)
			_tufts(_density(125), 0.020, 0.070, 5, 0.017, 0.003, 4, func(th: float, ph: float) -> bool: return true,
				func(q: Vector3, n: Vector3, th: float, ph: float) -> Vector3:
					var front: float = smoothstep(0.02, -0.06, q.z)
					return _tan(n, Vector3(q.x * 0.5, 0.25 + 0.9 * front, 1.0).normalized()),
				0.35, 0.0, 0.003, 0.013, {"front_long": true, "taper": 0.5, "follow": 0.4})
		"moicano":
			var strip := func(th: float, ph: float) -> bool: return absf(sin(th) * cos(ph)) < 0.20
			_cap(0.0015, 36, 10, func(th: float) -> float: return deg_to_rad(64.0) if absf(th) < 2.5 else deg_to_rad(10.0))
			_tufts(_density(150), 0.035, 0.065, 5, 0.013, 0.0032, 4, strip, comb_up, 0.7, 0.0, 0.003, 0.012, {"taper": 0.6})
		"cacheado":
			_cap(0.003)
			_tufts(_density(100), 0.030, 0.050, 6, 0.0085, 0.0065, 4, func(th: float, ph: float) -> bool: return true,
				comb_back, 0.5, 0.15, 0.004, 0.009, {"curl_r": 0.0055, "curl_turns": 1.6, "taper": 0.4})
		"crespo":
			_cap(0.0025)
			_tufts(_density(210), 0.012, 0.020, 4, 0.0066, 0.0050, 3, func(th: float, ph: float) -> bool: return true,
				comb_up, 0.9, 0.0, 0.003, 0.005, {"curl_r": 0.003, "curl_turns": 1.3})
		"afro":
			_afro()
		"medio":
			_cap(0.003, 36, 10, Callable(), 0.12)
			_tufts(_density(90), 0.075, 0.110, 7, 0.022, 0.0035, 4, func(th: float, ph: float) -> bool: return true,
				comb_fringe, 0.15, 0.75, 0.003, 0.008, {"body": true, "taper": 0.55, "fringe_cut": true, "follow": 0.5})
		"ondulado":
			_cap(0.003, 36, 10, Callable(), 0.12)
			_tufts(_density(80), 0.080, 0.120, 8, 0.022, 0.0035, 4, func(th: float, ph: float) -> bool: return true,
				comb_back, 0.18, 0.7, 0.003, 0.009, {"wave": 0.006, "body": true, "taper": 0.55, "follow": 0.6})
		"comprido":
			_cap(0.003, 36, 10, Callable(), 0.2)
			_tufts(_density(70), 0.20, 0.26, 9, 0.026, 0.0036, 4, func(th: float, ph: float) -> bool: return true,
				comb_down, 0.15, 0.9, 0.003, 0.010, {"body": true, "front_short": true, "taper": 0.6, "follow": 0.6})
		"rabo":
			_cap(0.0025)
			var tie := Vector3(0.0, 0.005, 0.112)
			_tufts(_density(80), 0.20, 0.20, 6, 0.019, 0.003, 4, func(th: float, ph: float) -> bool: return true,
				comb_back, 0.1, 0.0, 0.002, 0.004, {"target": tie})
			_tail(tie, Vector3(0, -0.7, 0.4).normalized(), 0.20, _density(16), 0.018)
			_band(tie, Vector3(0, -0.4, 1).normalized(), 0.010)
		"coque":
			var bun := Vector3(0.0, 0.085, 0.060)
			var topm := func(th: float, ph: float) -> bool: return ph > deg_to_rad(24.0) or absf(th) < 1.2
			_cap(0.0018, 36, 10, func(th: float) -> float: return deg_to_rad(22.0) if absf(th) < 2.3 else deg_to_rad(40.0))
			_tufts(_density(95), 0.16, 0.16, 5, 0.018, 0.003, 4, topm, comb_back, 0.1, 0.0, 0.002, 0.003, {"target": bun})
			_bun(bun, 0.026)
			_band(bun + Vector3(0, -0.012, 0.006), Vector3(0, 0.7, 0.7).normalized(), 0.011)
		"trancas":
			_cap(0.0012)
			_cornrows()
		"dreads":
			_cap(0.0025)
			_tufts(_density(46), 0.12, 0.19, 9, 0.0105, 0.0105, 6, func(th: float, ph: float) -> bool: return true,
				func(q: Vector3, n: Vector3, th: float, ph: float) -> Vector3: return comb_down(q, n, th, ph).lerp(comb_back(q, n, th, ph), 0.5).normalized(),
				0.3, 0.9, 0.006, 0.018, {"body": true, "round": true, "front_short": true})


## Família de tufos com comprimento aleatório.
func _tufts(count: int, lmin: float, lmax: float, segs: int, width: float, thick: float, sides: int, mask: Callable,
		comb: Callable, lift: float, gravity: float, off0: float, gain: float, extra: Dictionary = {}) -> void:
	var rs: Array = roots(count, mask)
	for r: Array in rs:
		var th: float = r[0]
		var ph: float = r[1]
		var L: float = lerpf(lmin, lmax, rng.randf())
		var top: float = smoothstep(deg_to_rad(20.0), deg_to_rad(70.0), ph)
		if extra.has("side_short"):
			L *= lerpf(float(extra["side_short"]), 1.0, top)
		if extra.has("front_long"):
			L *= lerpf(0.35, 1.0, smoothstep(0.6, 0.0, absf(th))) * lerpf(0.6, 1.0, top)
		if extra.has("front_short") and absf(th) < 0.9 and ph < deg_to_rad(60.0):
			L *= 0.55
		if extra.has("fringe_cut") and absf(th) < 1.1:
			L *= lerpf(0.45, 1.0, smoothstep(0.5, 1.1, absf(th)))   # franja acima das sobrancelhas
		var spec: Dictionary = {"len": L, "segs": _segs(segs), "comb": comb, "lift": lift, "gravity": gravity,
			"off0": off0, "off_gain": gain}
		for k: String in ["curl_r", "curl_turns", "wave", "target", "body", "follow"]:
			if extra.has(k):
				spec[k] = extra[k]
		var pts: Array = grow(th, ph, spec)
		var w: float = width * lerpf(0.8, 1.2, rng.randf())
		if bool(extra.get("round", false)):
			strand(pts, w, w, _sides(sides), th, ph, 0.25)
		else:
			strand(pts, w, thick, _sides(sides), th, ph, float(extra.get("taper", 0.8)))


## Black power: volume (casca grossa com "cachos" no relevo) + cachinhos na superfície.
func _afro() -> void:
	var cols: int = [48, 24, 14][lod]
	var rows: int = [16, 8, 4][lod]
	var vol := func(t: float, th: float) -> float:
		var top: float = 0.048
		var side: float = 0.040
		var a: float = absf(th)
		var base: float = lerpf(side, top, smoothstep(0.1, 0.8, t)) * (1.0 - 0.15 * smoothstep(2.4, 3.1, a))
		# volume irregular: tufos grandes + médios (silhueta fofa, não esfera)
		var n: float = sin(th * 7.0 + t * 6.0) * sin(t * 11.0 - th * 3.0) * 0.6 + sin(th * 17.0 - t * 19.0) * sin(t * 23.0 + th * 9.0) * 0.4
		return lerpf(0.0006, base + 0.0075 * n, smoothstep(0.0, 0.32, t))
	shell(vol, cols, rows, 1.0, Callable(), 0.0)
	if lod == 2:
		return
	# cachinhos espalhados na superfície do volume
	var n: int = [110, 40, 0][lod]
	var rs: Array = roots(n, func(th: float, ph: float) -> bool: return true, 0.12)
	for r: Array in rs:
		var th: float = r[0]
		var ph: float = r[1]
		var h: Vector2 = _hl(th)
		var t: float = clampf((ph - h.x) / (deg_to_rad(89.0) - h.x), 0.0, 1.0)
		t = pow(t, 1.0 / 0.85)
		var s: Array = _scalp(th, ph)
		var q: Vector3 = s[0]
		var nn: Vector3 = s[1]
		var base: Vector3 = q + nn * (float(vol.call(t, th)) - 0.002)
		var pts: Array = []
		var phase: float = rng.randf() * TAU
		var b1: Vector3 = nn.cross(Vector3.UP if absf(nn.y) < 0.9 else Vector3.RIGHT).normalized()
		var b2: Vector3 = nn.cross(b1)
		var segs: int = [5, 3, 2][lod]
		for k: int in segs + 1:
			var u: float = float(k) / float(segs)
			var a: float = phase + u * TAU * 1.4
			pts.append(base + nn * (0.007 * u) + (b1 * cos(a) + b2 * sin(a)) * 0.006 * (0.4 + 0.6 * u))
		strand(pts, 0.0075, 0.006, _sides(4), th, ph, 0.4)


## Rabo de cavalo: feixe de fitas saindo do prendedor.
func _tail(tie: Vector3, dir: Vector3, L: float, n: int, w: float) -> void:
	var segs: int = _segs(9)
	for i: int in maxi(n, 4):
		var a: float = TAU * float(i) / float(maxi(n, 4)) + rng.randf() * 0.3
		var spread := Vector3(cos(a), 0.0, sin(a)) * 0.006
		var pts: Array = []
		var d: Vector3 = (dir + spread * 20.0).normalized()
		var p: Vector3 = tie + spread
		var Li: float = L * lerpf(0.75, 1.05, rng.randf())
		for k: int in segs + 1:
			pts.append(p)
			d = (d + Vector3(0, -1, 0) * 0.25).normalized()
			p += d * Li / float(segs) + spread * 0.25 * float(k) / float(segs)
			p = _body_push(p)
			var sd: float = head.sdf(p)
			if sd < 0.004:
				p += head.grad(p) * (0.004 - sd)
		strand(pts, w, 0.004, _sides(4), 0.0, 1.5, 0.75)


## Coque: fitas enroladas em espiral formando a bola.
func _bun(c: Vector3, r: float) -> void:
	var loops: int = [9, 4, 2][lod]
	for i: int in loops:
		var pts: Array = []
		var tilt: float = PI * float(i) / float(loops)
		var ax := Vector3(cos(tilt), 0.3, sin(tilt)).normalized()
		var b1: Vector3 = ax.cross(Vector3.UP).normalized()
		var b2: Vector3 = ax.cross(b1)
		var segs: int = [14, 8, 6][lod]
		for k: int in segs + 1:
			var a: float = TAU * float(k) / float(segs)
			pts.append(c + (b1 * cos(a) + b2 * sin(a)) * r * lerpf(0.85, 1.0, rng.randf()))
		strand(pts, 0.016, 0.006, _sides(4), 0.0, 1.5, 0.0, 0.0, Vector3.ZERO)


## Prendedor (acento): anel.
func _band(c: Vector3, ax: Vector3, r: float) -> void:
	var pts: Array = []
	var b1: Vector3 = ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var b2: Vector3 = ax.cross(b1)
	var segs: int = [16, 8, 6][lod]
	for k: int in segs + 1:
		var a: float = TAU * float(k) / float(segs)
		pts.append(c + (b1 * cos(a) + b2 * sin(a)) * r)
	strand(pts, 0.006, 0.004, _sides(4), 0.0, 1.5, 0.0, 1.0, ax)


## Tranças nagô: fileiras da testa até a nuca; cada trança = tubo com gomos alternados.
func _cornrows() -> void:
	var rows: int = [11, 7, 5][lod]
	var segs: int = [36, 16, 8][lod]
	for i: int in rows:
		var th0: float = lerpf(-1.25, 1.25, (float(i) + 0.5) / float(rows))
		var ph: float = _hl(th0).x + 0.04
		var S: Vector3 = CgHead.dir_of(th0, ph)
		var E: Vector3 = CgHead.dir_of(PI - th0 * 0.75, deg_to_rad(-34.0) + 0.1 * absf(th0))
		var M: Vector3 = ((S + E) * 0.5 + Vector3.UP * 1.1).normalized()
		var pts: Array = []
		for k: int in segs + 1:
			var u: float = float(k) / float(segs)
			var dirv: Vector3 = (S * (1.0 - u) * (1.0 - u) + M * 2.0 * u * (1.0 - u) + E * u * u).normalized()
			var q: Vector3 = head.cast(Vector3.ZERO, dirv)
			pts.append(q + head.grad(q) * 0.0042)
		_braid(pts, 0.0055, th0, ph)


func _braid(pts: Array, r: float, th: float, ph: float) -> void:
	var sides: int = _sides(6)
	var rec: float = _recede_thr(th, ph)
	var rnd: float = rng.randf()
	var rings: Array = []
	var n: int = pts.size()
	var prev_b := Vector3.ZERO
	for k: int in n:
		var p: Vector3 = pts[k]
		var tng: Vector3 = ((pts[mini(k + 1, n - 1)] as Vector3) - (pts[maxi(k - 1, 0)] as Vector3)).normalized()
		var g: Vector3 = head.grad(p)
		var bw: Vector3 = tng.cross(g).normalized()
		if prev_b != Vector3.ZERO and bw.dot(prev_b) < 0.0:
			bw = -bw
		prev_b = bw
		var bn: Vector3 = bw.cross(tng).normalized()
		# gomos: raio pulsante e deslocamento lateral alternado (aparência de trançado)
		var lobe: float = 0.5 + 0.5 * cos(float(k) * PI * 0.5)
		var shift: float = (1.0 if (k / 2) % 2 == 0 else -1.0) * r * 0.28
		var rr: float = r * (0.78 + 0.22 * lobe)
		var ring: Array = []
		for i: int in sides:
			var a: float = TAU * float(i) / float(sides)
			var off: Vector3 = bw * (cos(a) * rr + shift) + bn * sin(a) * rr * 0.8
			ring.append(_add(p + off, (bw * cos(a) + bn * sin(a)).normalized(), Vector2(float(i) / float(sides), float(k) / float(n - 1)),
				rec, Color(lerpf(0.6, 1.0, lobe), 0.0, rnd, 0.0), tng, rnd))
		rings.append(ring)
	for k: int in n - 1:
		for i: int in sides:
			var j: int = (i + 1) % sides
			_tri(rings[k][i], rings[k][j], rings[k + 1][j])
			_tri(rings[k][i], rings[k + 1][j], rings[k + 1][i])


# ------------------------------------------------------------------------------------------ saída

func commit(name: String) -> ArrayMesh:
	if idx.is_empty():
		return null
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_CUSTOM0] = cus
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, FORMAT)
	m.resource_name = name
	return m


## Malha do estilo do motor (`st`) no LOD.
static func style_mesh(st: String, lod_level: int) -> ArrayMesh:
	if st == "":
		return null
	var g := CgHair.new(lod_level)
	g.build_style(st)
	return g.commit("hair_%s_lod%d" % [st, lod_level])


## Faixa de cabelo (acessório): anel acompanhando a testa/nuca, cor de acento (COLOR.g = 1).
static func headband_mesh(lod_level: int) -> ArrayMesh:
	var g := CgHair.new(lod_level)
	var n: int = [40, 24, 12][lod_level]
	var rows: Array = [[-0.10, 0.006], [-0.06, 0.009], [0.06, 0.009], [0.10, 0.006]]
	var grid: Array = []
	for rw: Array in rows:
		var ring: Array = []
		for i: int in n:
			var th: float = -PI + TAU * float(i) / float(n)
			var e: float = lerpf(deg_to_rad(38.0), deg_to_rad(-2.0), smoothstep(0.9, 2.6, absf(th))) + float(rw[0]) * 0.55
			var q: Vector3 = g.head.cast(Vector3.ZERO, CgHead.dir_of(th, e))
			var nn: Vector3 = g.head.grad(q)
			ring.append(g._add(q + nn * float(rw[1]), nn, Vector2(float(i) / float(n), float(rw[0])), 99.0,
				Color(1.0, 1.0, 0.5, 0.0), Vector3(1, 0, 0), 0.0))
		grid.append(ring)
	for r: int in rows.size() - 1:
		for i: int in n:
			var j: int = (i + 1) % n
			g._tri(grid[r][i], grid[r][j], grid[r + 1][j])
			g._tri(grid[r][i], grid[r + 1][j], grid[r + 1][i])
	return g.commit("headband_lod%d" % lod_level)
