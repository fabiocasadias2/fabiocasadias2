class_name CgBoot
extends RefCounted
## Chuteiras e calçados com GEOMETRIA (Agente 3D). Cada pé: cabedal anatômico (loft de seções ao longo de um eixo
## que dobra do tornozelo para o bico, base achatada, bico alongado com leve "toe spring"), colarinho acolchoado
## com forro, língua com espessura, painéis de ilhoses em relevo, cadarços em tubos cruzados com laço, contraforte
## do calcanhar e painel lateral em relevo, costuras em relevo (pespontos), SOLADO separado (placa com borda
## arredondada) e TRAVAS individuais (redondas, lâminas, mistas, society). Tênis e sapato saem do mesmo gerador.
## Cores/padrões por instância no shader (regiões em CUSTOM0.x): 50 cabedal, 51 painel de detalhe, 52 solado,
## 53 travas, 54 cadarço, 55 língua, 56 costura, 57 forro/colarinho, 58 contraforte.
## Pesos: Foot (e Shin perto do colarinho, igual à pele) — segue o esqueleto do corpo.

const KINDS: Array[String] = ["boots_redondas", "boots_laminas", "boots_mistas", "boots_society", "shoes_tenis",
	"shoes_sapato"]

## Seções-chave (espaço do pé: x lateral, y cima, z para o bico; origem no chão sob o tornozelo):
## [centro, eixo, raio frente(dorso), lateral, trás(sola/calcanhar), medial]
const SECTIONS: Array = [
	[Vector3(0.0, 0.124, 0.004), Vector3(0, -1, 0.02), 0.047, 0.045, 0.050, 0.043],
	[Vector3(0.0, 0.094, 0.004), Vector3(0, -1, 0.10), 0.048, 0.047, 0.056, 0.045],
	[Vector3(0.0, 0.064, 0.012), Vector3(0, -0.74, 0.67), 0.046, 0.051, 0.066, 0.048],
	[Vector3(0.0, 0.050, 0.048), Vector3(0, -0.26, 0.97), 0.044, 0.053, 0.047, 0.049],
	[Vector3(0.003, 0.043, 0.098), Vector3(0, -0.12, 0.99), 0.037, 0.055, 0.040, 0.048],
	[Vector3(0.005, 0.039, 0.146), Vector3(0, -0.07, 1.0), 0.030, 0.057, 0.035, 0.049],
	[Vector3(0.004, 0.036, 0.186), Vector3(0, -0.03, 1.0), 0.024, 0.051, 0.031, 0.046],
	[Vector3(0.002, 0.034, 0.214), Vector3(0, 0.06, 1.0), 0.018, 0.038, 0.027, 0.036],
	[Vector3(0.0, 0.033, 0.230), Vector3(0, 0.18, 1.0), 0.011, 0.021, 0.020, 0.021],
]
const TIP := Vector3(0.0, 0.032, 0.240)

var kind: String
var lod: int
var opts: Dictionary
# malha local (um pé, lado direito)
var lp := PackedVector3Array()
var lreg := PackedFloat32Array()
var luv := PackedVector2Array()
var faces := PackedInt32Array()
# grade do cabedal
var _rings: Array = []      # [c, fv, ov, axis, r4] por anel
var _grid: Array = []       # ids por anel
var _nr: int = 0            # vértices por anel


func _init(kind_id: String, lod_level: int) -> void:
	kind = kind_id
	lod = lod_level
	opts = {
		"studs": kind.trim_prefix("boots_") if kind.begins_with("boots") else "",
		"shoe": kind.trim_prefix("shoes_") if kind.begins_with("shoes") else "",
	}


# ------------------------------------------------------------------------------------------ utilidades

func _v(p: Vector3, reg: float, uv: Vector2 = Vector2.ZERO) -> int:
	lp.append(p)
	lreg.append(reg)
	luv.append(uv)
	return lp.size() - 1


func _tri(a: int, b: int, c: int) -> void:
	faces.append(a)
	faces.append(b)
	faces.append(c)


func _quad(a: int, b: int, c: int, d: int) -> void:
	_tri(a, b, c)
	_tri(a, c, d)


## Faixa entre dois anéis (abertos ou fechados).
func _strip(ra: Array, rb: Array, closed: bool) -> void:
	var n: int = ra.size()
	var m: int = n if closed else n - 1
	for i: int in m:
		var j: int = (i + 1) % n
		_quad(ra[i], ra[j], rb[j], rb[i])


static func _sole_y(z: float, shoe: String) -> float:
	var base: float = 0.0105
	if shoe == "tenis":
		base = 0.024
	elif shoe == "sapato":
		base = 0.014 + 0.012 * (1.0 - smoothstep(-0.01, 0.05, z))
	return base + 0.0035 * (1.0 - smoothstep(-0.02, 0.06, z)) + 0.007 * smoothstep(0.17, 0.24, z)


# ------------------------------------------------------------------------------------------ cabedal

func _section_at(s: float) -> Array:
	var n: int = SECTIONS.size()
	var i: int = clampi(int(floor(s)), 0, n - 2)
	var t: float = s - float(i)
	var i0: int = maxi(i - 1, 0)
	var i3: int = mini(i + 2, n - 1)
	var c: Vector3 = (SECTIONS[i][0] as Vector3).cubic_interpolate(SECTIONS[i + 1][0], SECTIONS[i0][0], SECTIONS[i3][0], t)
	var ax: Vector3 = (SECTIONS[i][1] as Vector3).normalized().slerp((SECTIONS[i + 1][1] as Vector3).normalized(), t)
	var r := Vector4()
	for k: int in 4:
		r[k] = cubic_interpolate(float(SECTIONS[i][2 + k]), float(SECTIONS[i + 1][2 + k]), float(SECTIONS[i0][2 + k]),
			float(SECTIONS[i3][2 + k]), t)
	return [c, ax.normalized(), r]


func _ring_point(c: Vector3, fv: Vector3, ov: Vector3, r: Vector4, g: float, s: float) -> Vector3:
	var cg: float = cos(g)
	var sg: float = sin(g)
	# superelipse: dorso mais arredondado, base mais "quadrada"
	var e: float = 2.3 if cg > 0.0 else lerpf(2.3, 3.4, smoothstep(1.0, 2.5, s))
	var rf: float = r.x if cg > 0.0 else r.z
	var ro: float = r.y if sg > 0.0 else r.w
	var x: float = signf(cg) * pow(absf(cg), 2.0 / e) * rf
	var y: float = signf(sg) * pow(absf(sg), 2.0 / e) * ro
	var p: Vector3 = c + fv * x + ov * y
	# base achatada sobre o solado (soft-clamp)
	var ys: float = _sole_y(p.z, opts["shoe"])
	var k: float = 0.004
	var sdist: float = (p.y - ys) / k
	p.y = ys + k * (log(1.0 + exp(clampf(sdist, -30.0, 30.0))))
	return p


func _build_upper() -> void:
	var nseg: int = [34, 10, 5][lod]
	_nr = [48, 14, 6][lod]
	var smax: float = float(SECTIONS.size() - 1)
	var fv := Vector3(0, 0, 1)
	var prev_ax := Vector3(0, -1, 0)
	_rings.clear()
	_grid.clear()
	for k: int in nseg + 1:
		var s: float = smax * pow(float(k) / float(nseg), 0.92)
		var sec: Array = _section_at(s)
		var ax: Vector3 = sec[1]
		# transporte paralelo do referencial
		var rot := Quaternion(prev_ax, ax) if prev_ax.dot(ax) < 0.99999 else Quaternion.IDENTITY
		fv = (rot * fv)
		fv = (fv - ax * fv.dot(ax)).normalized()
		prev_ax = ax
		var ov: Vector3 = ax.cross(fv).normalized()
		if ov.x < 0.0:
			ov = -ov
		_rings.append([sec[0], fv, ov, ax, sec[2], s])
		var ring: Array = []
		for i: int in _nr:
			var g: float = TAU * float(i) / float(_nr)
			var p: Vector3 = _ring_point(sec[0], fv, ov, sec[2], g, s)
			ring.append(_v(p, _upper_region(s, g), Vector2(p.z / 0.3, p.y / 0.13)))
		_grid.append(ring)
	for k: int in nseg:
		_strip(_grid[k], _grid[k + 1], true)
	# bico: leque até a ponta
	var tip: int = _v(TIP, 50.0, Vector2(TIP.z / 0.3, TIP.y / 0.13))
	var last: Array = _grid[nseg]
	for i: int in _nr:
		_tri(last[i], last[(i + 1) % _nr], tip)
	# colarinho acolchoado + forro
	if lod < 2:
		var r0: Array = _grid[0]
		var c0: Vector3 = _rings[0][0]
		var rows: Array = [[0.0035, 0.004, 0.97], [0.0, 0.007, 0.90], [-0.012, 0.0, 0.88], [-0.035, 0.0, 0.86]]
		if lod == 1:
			rows = [[0.003, 0.006, 0.93], [-0.03, 0.0, 0.87]]
		var prev: Array = r0
		for rw: Array in rows:
			var ring2: Array = []
			for i: int in _nr:
				var p0: Vector3 = lp[r0[i]]
				var radial: Vector3 = Vector3(p0.x - c0.x, 0.0, p0.z - c0.z)
				var p: Vector3 = Vector3(c0.x, p0.y, c0.z) + radial * float(rw[2]) + Vector3(0, float(rw[0]), 0)
				ring2.append(_v(p, 57.0, luv[r0[i]]))
			_strip(ring2, prev, true)
			prev = ring2


## Região do cabedal por posição na grade (contraforte do calcanhar).
func _upper_region(s: float, g: float) -> float:
	var back: float = absf(wrapf(g - PI, -PI, PI))
	if s < 2.6 and back < 1.35 and s > 0.4:
		return 58.0
	return 50.0


## Ponto/normal da superfície do cabedal em coordenadas contínuas (s = anel, g = ângulo; 0 = dorso).
func _surf(s: float, g: float) -> Array:
	var nseg: int = _grid.size() - 1
	var u: float = clampf(s, 0.0, float(nseg) - 0.001)
	var k: int = int(floor(u))
	var t: float = u - float(k)
	var gi: float = fposmod(g, TAU) / TAU * float(_nr)
	var i: int = int(floor(gi)) % _nr
	var tg: float = gi - floor(gi)
	var i2: int = (i + 1) % _nr
	var p00: Vector3 = lp[_grid[k][i]]
	var p01: Vector3 = lp[_grid[k][i2]]
	var p10: Vector3 = lp[_grid[k + 1][i]]
	var p11: Vector3 = lp[_grid[k + 1][i2]]
	var p: Vector3 = p00.lerp(p01, tg).lerp(p10.lerp(p11, tg), t)
	var du: Vector3 = p10.lerp(p11, tg) - p00.lerp(p01, tg)
	var dg: Vector3 = p01.lerp(p11, t) - p00.lerp(p10, t)
	var n: Vector3 = dg.cross(du).normalized()
	var c: Vector3 = (_rings[k][0] as Vector3).lerp(_rings[k + 1][0], t)
	if n.dot(p - c) < 0.0:
		n = -n
	return [p, n, du.normalized(), dg.normalized()]


## Índice de anel (contínuo) para uma posição z (para o bico) ao longo do topo.
func _s_for_z(z: float) -> float:
	for k: int in _grid.size() - 1:
		var z0: float = lp[_grid[k][0]].z
		var z1: float = lp[_grid[k + 1][0]].z
		if z >= z0 and z <= z1:
			return float(k) + (z - z0) / maxf(z1 - z0, 1e-6)
	return float(_grid.size() - 2)


# ------------------------------------------------------------------------------------------ detalhes

## Remendo elevado sobre a superfície (painel/língua): grade (s0..s1) × (g0..g1) afastada `h`, com paredes.
func _raised_patch(s0: float, s1: float, g0: Callable, g1: Callable, ns: int, ng: int, h: float, reg: float) -> void:
	var top: Array = []
	var bot: Array = []
	for a: int in ns + 1:
		var s: float = lerpf(s0, s1, float(a) / float(ns))
		var rt: Array = []
		var rb: Array = []
		for b: int in ng + 1:
			var g: float = lerpf(float(g0.call(s)), float(g1.call(s)), float(b) / float(ng))
			var sf: Array = _surf(s, g)
			var p: Vector3 = sf[0]
			var n: Vector3 = sf[1]
			var edge: float = 1.0 - absf(float(b) / float(ng) * 2.0 - 1.0)
			var hh: float = h * (0.55 + 0.45 * smoothstep(0.0, 0.35, edge))
			rt.append(_v(p + n * hh, reg, Vector2(p.z / 0.3, p.y / 0.13)))
			rb.append(_v(p + n * 0.0004, reg, Vector2(p.z / 0.3, p.y / 0.13)))
		top.append(rt)
		bot.append(rb)
	for a: int in ns:
		_strip(top[a], top[a + 1], false)
	# paredes (bordas)
	_strip(bot[0], top[0], false)
	_strip(top[ns], bot[ns], false)
	var l0: Array = []
	var l1: Array = []
	var t0: Array = []
	var t1: Array = []
	for a: int in ns + 1:
		l0.append(bot[a][0])
		t0.append(top[a][0])
		l1.append(top[a][ng])
		t1.append(bot[a][ng])
	_strip(t0, l0, false)
	_strip(t1, l1, false)


## Tubo ao longo de uma curva (cadarço).
func _tube(pts: Array, r: float, sides: int, reg: float, cap: bool = true) -> void:
	var rings: Array = []
	var prev_b := Vector3.UP
	for i: int in pts.size():
		var p: Vector3 = pts[i]
		var tng: Vector3 = (pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)
		tng = tng.normalized()
		var b: Vector3 = (prev_b - tng * prev_b.dot(tng))
		if b.length() < 1e-4:
			b = Vector3.RIGHT - tng * tng.x
		b = b.normalized()
		prev_b = b
		var nn: Vector3 = tng.cross(b).normalized()
		var ring: Array = []
		for k: int in sides:
			var a: float = TAU * float(k) / float(sides)
			ring.append(_v(p + (b * cos(a) + nn * sin(a)) * r, reg, Vector2(float(i) / float(pts.size()), 0.0)))
		rings.append(ring)
	for i: int in rings.size() - 1:
		_strip(rings[i], rings[i + 1], true)
	if cap:
		var c0: int = _v(pts[0], reg)
		var c1: int = _v(pts[pts.size() - 1], reg)
		for k: int in sides:
			_tri(rings[0][(k + 1) % sides], rings[0][k], c0)
			_tri(rings[rings.size() - 1][k], rings[rings.size() - 1][(k + 1) % sides], c1)


func _tongue_and_laces() -> void:
	var s_a: float = _s_for_z(0.118)    # início da abertura do cadarço
	var s_b: float = 0.25               # colarinho (frente)
	var lat: float = 0.10               # cadarço levemente deslocado para o lado de fora
	var halfw: float = 0.36
	var gw := func(_s: float) -> float: return -halfw + lat
	var gw2 := func(_s: float) -> float: return halfw + lat
	if lod == 0:
		# língua (sobe acima do colarinho)
		_raised_patch(s_b - 0.25, s_a, func(_s: float) -> float: return -0.42 + lat, func(_s: float) -> float: return 0.42 + lat,
			14, 6, 0.0028, 55.0)
		var ext: Array = []
		for b: int in 7:
			var g: float = lerpf(-0.42 + lat, 0.42 + lat, float(b) / 6.0)
			var sf: Array = _surf(0.0, g)
			var p: Vector3 = sf[0] + (sf[1] as Vector3) * 0.0028
			ext.append([p, sf[1]])
		var r1: Array = []
		var r2: Array = []
		var r3: Array = []
		for e: Array in ext:
			var p: Vector3 = e[0]
			var n: Vector3 = e[1]
			r1.append(_v(p, 55.0))
			r2.append(_v(p + Vector3(0, 0.016, 0) + n * 0.004, 55.0))
			r3.append(_v(p + Vector3(0, 0.017, 0) - n * 0.0005, 55.0))
		_strip(r1, r2, false)
		_strip(r2, r3, false)
		# painéis dos ilhoses
		_raised_patch(s_b, s_a, func(_s: float) -> float: return -halfw - 0.20 + lat, gw, 12, 2, 0.0019, 51.0)
		_raised_patch(s_b, s_a, gw2, func(_s: float) -> float: return halfw + 0.20 + lat, 12, 2, 0.0019, 51.0)
	elif lod == 1:
		_raised_patch(s_b, s_a, func(_s: float) -> float: return -0.42 + lat, func(_s: float) -> float: return 0.42 + lat,
			4, 2, 0.0025, 55.0)
	if lod >= 1:
		return   # LOD1/2: cadarços só pintados (a 10+ m não se distinguem)
	# cadarços em X
	var rungs: int = 6 if lod == 0 else 4
	var sides: int = 6 if lod == 0 else 4
	var segs: int = 7 if lod == 0 else 3
	var rad: float = 0.0017
	var anchors: Array = []
	for i: int in rungs:
		var s: float = lerpf(s_a - 0.25, s_b + 0.35, float(i) / float(rungs - 1))
		anchors.append(s)
	for i: int in rungs - 1:
		for side: int in [-1, 1]:
			var pts: Array = []
			for k: int in segs + 1:
				var t: float = float(k) / float(segs)
				var s: float = lerpf(anchors[i], anchors[i + 1], t)
				var g: float = lerpf(float(side) * halfw, -float(side) * halfw, t) + lat
				var sf: Array = _surf(s, g)
				var lift: float = 0.0050 + 0.0018 * sin(t * PI) + (0.0008 if side > 0 else 0.0)
				pts.append((sf[0] as Vector3) + (sf[1] as Vector3) * lift)
			_tube(pts, rad, sides, 54.0, false)
	# barras horizontais nas pontas (primeira e última)
	for s: float in [anchors[0], anchors[rungs - 1]]:
		var pts2: Array = []
		for k: int in segs + 1:
			var g: float = lerpf(-halfw, halfw, float(k) / float(segs)) + lat
			var sf: Array = _surf(s, g)
			pts2.append((sf[0] as Vector3) + (sf[1] as Vector3) * 0.0048)
		_tube(pts2, rad, sides, 54.0, false)
	if lod == 0:
		# laço: duas alças e duas pontas
		var top_s: float = anchors[rungs - 1]
		var sf0: Array = _surf(top_s, lat)
		var c: Vector3 = (sf0[0] as Vector3) + (sf0[1] as Vector3) * 0.006
		var n0: Vector3 = sf0[1]
		var across: Vector3 = (sf0[3] as Vector3)
		var along: Vector3 = (sf0[2] as Vector3)
		for side: int in [-1, 1]:
			var loop: Array = []
			for k: int in 13:
				var a: float = PI * float(k) / 12.0
				var dirv: Vector3 = across * float(side)
				loop.append(c + dirv * (0.012 * sin(a) + 0.002) + along * (0.006 * cos(a)) + n0 * (0.003 * sin(a)))
			_tube(loop, rad, sides, 54.0, false)
			var tail: Array = []
			for k: int in 6:
				var t: float = float(k) / 5.0
				tail.append(c + across * float(side) * (0.004 + 0.01 * t) - along * (0.004 + 0.026 * t) + n0 * (0.002 - 0.004 * t * t))
			_tube(tail, rad * 0.95, sides, 54.0, true)


## Pespontos: traços elevados ao longo de caminhos (s, g) na superfície.
func _stitches(path: Array, reg: float = 56.0) -> void:
	var pts: Array = []
	var nrm: Array = []
	for e: Array in path:
		var sf: Array = _surf(e[0], e[1])
		pts.append(sf[0])
		nrm.append(sf[1])
	var dash: float = 0.0032
	var gap: float = 0.0022
	var acc: float = 0.0
	var on: bool = true
	var start := Vector3.ZERO
	var start_n := Vector3.UP
	for i: int in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var L: float = a.distance_to(b)
		var pos: float = 0.0
		while pos < L:
			var need: float = (dash if on else gap) - acc
			if pos + need <= L:
				pos += need
				var p: Vector3 = a.lerp(b, pos / L)
				var n: Vector3 = (nrm[i - 1] as Vector3).lerp(nrm[i], pos / L).normalized()
				if on:
					var tng: Vector3 = (p - start).normalized()
					var bn: Vector3 = n.cross(tng).normalized() * 0.00045
					var q0: int = _v(start + start_n * 0.0003 - bn, reg)
					var q1: int = _v(start + start_n * 0.0009, reg)
					var q2: int = _v(start + start_n * 0.0003 + bn, reg)
					var q3: int = _v(p + n * 0.0003 - bn, reg)
					var q4: int = _v(p + n * 0.0009, reg)
					var q5: int = _v(p + n * 0.0003 + bn, reg)
					_quad(q0, q3, q4, q1)
					_quad(q1, q4, q5, q2)
				else:
					start = p
					start_n = n
				on = not on
				acc = 0.0
			else:
				acc += L - pos
				pos = L


func _details() -> void:
	if lod >= 2:
		return
	if opts["shoe"] != "sapato":
		_tongue_and_laces()
	else:
		_tongue_and_laces()
	if lod == 1:
		return
	var nseg: float = float(_grid.size() - 1)
	# painel lateral em relevo (faixa ondulada no lado de fora) — chuteiras e tênis
	if opts["shoe"] != "sapato":
		var s0: float = _s_for_z(0.03)
		var s1: float = _s_for_z(0.165)
		_raised_patch(s0, s1, func(s: float) -> float: return 1.05 + 0.25 * sin((s - s0) / (s1 - s0) * PI),
			func(s: float) -> float: return 1.30 + 0.30 * sin((s - s0) / (s1 - s0) * PI) - 0.1 * (s - s0) / (s1 - s0), 10, 2, 0.0011, 51.0)
	# pespontos: vampa (atravessa o antepé), contraforte e colarinho
	var sv: float = _s_for_z(0.172)
	var p1: Array = []
	for k: int in 40:
		p1.append([sv + 0.15 * sin(float(k) / 39.0 * PI), lerpf(-1.75, 1.75, float(k) / 39.0)])
	_stitches(p1)
	var p2: Array = []
	for k: int in 40:
		var t: float = float(k) / 39.0
		p2.append([2.55 - 0.9 * sin(t * PI), PI + lerpf(-1.32, 1.32, t)])
	_stitches(p2)
	var p3: Array = []
	for k: int in 61:
		p3.append([0.35, TAU * float(k) / 60.0])
	_stitches(p3)
	# pesponto da sola (linha de costura junto ao solado), dos dois lados
	for sd: int in [-1, 1]:
		var p4: Array = []
		for k: int in 36:
			var s: float = lerpf(1.6, nseg - 0.6, float(k) / 35.0)
			p4.append([s, float(sd) * 2.05])
		_stitches(p4)


# ------------------------------------------------------------------------------------------ solado e travas

func _sole() -> void:
	var shoe: String = opts["shoe"]
	var nb: int = [64, 20, 10][lod]
	var c2 := Vector2(0.0, 0.085)
	var R := PackedFloat32Array()
	R.resize(nb)
	for i: int in lp.size():
		var p: Vector3 = lp[i]
		if lreg[i] >= 52.0 and lreg[i] != 58.0:
			continue
		if p.y > _sole_y(p.z, shoe) + 0.0045:
			continue
		var d := Vector2(p.x, p.z) - c2
		var a: float = atan2(d.x, d.y)
		var bi: int = int(fposmod(a / TAU, 1.0) * float(nb)) % nb
		R[bi] = maxf(R[bi], d.length())
	# preenche buracos e suaviza
	for _it: int in 3:
		var R2 := PackedFloat32Array(R)
		for i: int in nb:
			var a0: float = R[(i - 1 + nb) % nb]
			var a1: float = R[(i + 1) % nb]
			if R[i] < 0.01:
				R2[i] = maxf(a0, a1)
			else:
				R2[i] = (R[i] * 2.0 + a0 + a1) * 0.25
		R = R2
	var thick: float = 0.0085 if shoe == "" else (0.020 if shoe == "tenis" else 0.010)
	var out_off: float = 0.0022 if shoe == "" else 0.004
	var reg: float = 52.0
	var rings_r: Array = [0.0, 0.35, 0.7, 1.0]
	if lod > 0:
		rings_r = [0.0, 1.0]
	var top_rings: Array = []
	var bot_rings: Array = []
	for rr: float in rings_r:
		var rt: Array = []
		var rb: Array = []
		for i: int in nb:
			var a: float = TAU * (float(i) + 0.5) / float(nb)
			var d := Vector2(sin(a), cos(a)) * (R[i] + out_off) * rr
			var x: float = c2.x + d.x
			var z: float = c2.y + d.y
			var ys: float = _sole_y(z, shoe) + 0.0012
			rt.append(_v(Vector3(x, ys, z), reg, Vector2(z / 0.3, 0.0)))
			rb.append(_v(Vector3(x, ys - thick, z), reg, Vector2(z / 0.3, -1.0)))
			if rr == 0.0:
				break
		top_rings.append(rt)
		bot_rings.append(rb)
	# faces do topo e da base (o centro é um vértice único)
	for k: int in rings_r.size() - 1:
		var a: Array = top_rings[k]
		var b: Array = top_rings[k + 1]
		var a2: Array = bot_rings[k]
		var b2: Array = bot_rings[k + 1]
		for i: int in nb:
			var j: int = (i + 1) % nb
			if a.size() == 1:
				_tri(a[0], b[j], b[i])
				_tri(a2[0], b2[i], b2[j])
			else:
				_quad(a[i], b[i], b[j], a[j])
				_quad(a2[i], a2[j], b2[j], b2[i])
	# borda arredondada (3 anéis)
	var outer_t: Array = top_rings[rings_r.size() - 1]
	var outer_b: Array = bot_rings[rings_r.size() - 1]
	var mid: Array = []
	for i: int in nb:
		var pt: Vector3 = lp[outer_t[i]]
		var pb: Vector3 = lp[outer_b[i]]
		var radial := Vector3(pt.x - c2.x, 0, pt.z - c2.y).normalized()
		mid.append(_v((pt + pb) * 0.5 + radial * 0.0012, reg, Vector2(pt.z / 0.3, -0.5)))
	_strip(outer_t, mid, true)
	_strip(mid, outer_b, true)
	if shoe == "":
		_studs(c2, R, nb, thick)
	elif shoe == "tenis" and lod == 0:
		# sulcos de tração (relevo) na sola do tênis
		pass


func _studs(c2: Vector2, R: PackedFloat32Array, nb: int, thick: float) -> void:
	var st: String = opts["studs"]
	if lod >= 2:
		return   # LOD2 (30+ m): travas invisíveis
	var segs: int = [12, 4, 4][lod]
	var front: Array = [Vector2(-0.031, 0.128), Vector2(0.035, 0.122), Vector2(-0.030, 0.185), Vector2(0.031, 0.188),
		Vector2(0.002, 0.216), Vector2(0.004, 0.156)]
	var heel: Array = [Vector2(-0.024, -0.012), Vector2(0.026, -0.012), Vector2(-0.020, -0.042), Vector2(0.022, -0.042)]
	if lod >= 1:
		front = [front[0], front[1], front[3], front[4]]
		heel = [heel[0], heel[1]]
	var all: Array = []
	match st:
		"redondas":
			for p: Vector2 in front + heel:
				all.append(["round", p, 0.0])
		"laminas":
			for i: int in front.size():
				all.append(["blade", front[i], 0.35 * signf(front[i].x)])
			for p: Vector2 in heel:
				all.append(["blade", p, PI * 0.5])
		"mistas":
			for i: int in front.size():
				all.append(["round" if i % 2 == 0 else "blade", front[i], 0.35 * signf(front[i].x)])
			for p: Vector2 in heel:
				all.append(["round", p, 0.0])
		_:
			if lod >= 1:
				return
			var step: float = 0.024 if lod == 0 else 0.034
			for zi: int in 14:
				for xi: int in 5:
					var z: float = -0.055 + float(zi) * step
					var x: float = (float(xi) - 2.0) * 0.019 + (0.0095 if zi % 2 == 1 else 0.0)
					var d := Vector2(x, z) - c2
					var a: float = atan2(d.x, d.y)
					var bi: int = int(fposmod(a / TAU, 1.0) * float(nb)) % nb
					if d.length() < R[bi] - 0.010:
						all.append(["nub", Vector2(x, z), 0.0])
	for s: Array in all:
		var p: Vector2 = s[1]
		var y0: float = _sole_y(p.y, "") + 0.0012 - thick
		match str(s[0]):
			"round":
				_stud_round(Vector3(p.x, y0, p.y), 0.0078, 0.0056, 0.0115, segs)
			"blade":
				_stud_blade(Vector3(p.x, y0, p.y), float(s[2]), segs)
			"nub":
				_stud_round(Vector3(p.x, y0, p.y), 0.0042, 0.0036, 0.0045, maxi(segs - 4, 4))


func _stud_round(base: Vector3, r0: float, r1: float, h: float, segs: int) -> void:
	var profile: Array = [[r0 * 1.15, 0.0], [r0, -h * 0.18], [lerpf(r0, r1, 0.6), -h * 0.65], [r1, -h * 0.92], [r1 * 0.6, -h]]
	if segs <= 6:
		profile = [[r0, 0.0], [r1, -h * 0.9], [r1 * 0.5, -h]]
	var rings: Array = []
	for pr: Array in profile:
		var ring: Array = []
		for k: int in segs:
			var a: float = TAU * float(k) / float(segs)
			ring.append(_v(base + Vector3(cos(a) * float(pr[0]), float(pr[1]), sin(a) * float(pr[0])), 53.0))
		rings.append(ring)
	for i: int in rings.size() - 1:
		_strip(rings[i + 1], rings[i], true)
	var tip: int = _v(base + Vector3(0, -h, 0), 53.0)
	var last: Array = rings[rings.size() - 1]
	for k: int in segs:
		_tri(last[(k + 1) % segs], last[k], tip)


func _stud_blade(base: Vector3, yaw: float, segs: int) -> void:
	# lâmina: seção de retângulo arredondado, afinando para a ponta
	var n: int = maxi(segs, 6)
	var b := Basis(Vector3.UP, yaw)
	var rings: Array = []
	for pr: Array in [[1.15, 0.0], [1.0, -0.002], [0.85, -0.0085], [0.62, -0.0105]]:
		var ring: Array = []
		for k: int in n:
			var a: float = TAU * float(k) / float(n)
			var cx: float = cos(a)
			var sz: float = sin(a)
			var x: float = signf(cx) * pow(absf(cx), 0.45) * 0.0026
			var z: float = signf(sz) * pow(absf(sz), 0.45) * 0.0085
			ring.append(_v(base + b * Vector3(x * float(pr[0]), float(pr[1]), z * float(pr[0])), 53.0))
		rings.append(ring)
	for i: int in rings.size() - 1:
		_strip(rings[i + 1], rings[i], true)
	var tip: int = _v(base + Vector3(0, -0.011, 0), 53.0)
	var last: Array = rings[rings.size() - 1]
	for k: int in n:
		_tri(last[(k + 1) % n], last[k], tip)


# ------------------------------------------------------------------------------------------ montagem

func build_local() -> void:
	_build_upper()
	_details()
	_sole()


## Arrays do par (dois pés) no espaço do corpo para os parâmetros `p` (idade).
static func pair_arrays(kind_id: String, lod_level: int, p: Dictionary) -> Dictionary:
	var g := CgBoot.new(kind_id, lod_level)
	g.build_local()
	var sc: Dictionary = CgBody.scales(p)
	var j: PackedVector3Array = CgBody.joints(p)
	var fs: float = sc["foot"]
	var hy: float = sc["hy"]
	var pos := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cus := PackedFloat32Array()
	var idx := PackedInt32Array()
	var L: int = g.lp.size()
	for side: int in [1, -1]:
		var ft: int = CgBody.FTR if side > 0 else CgBody.FTL
		var sn: int = CgBody.SNR if side > 0 else CgBody.SNL
		var an: Vector3 = j[ft]
		var A := Vector3(an.x, 0.0, an.z)
		var basis := Basis(Vector3.UP, -deg_to_rad(7.0) * side)
		var off: int = pos.size()
		for i: int in L:
			var l: Vector3 = g.lp[i]
			var w: Vector3 = A + basis * Vector3(l.x * side * fs, l.y * hy, -l.z * fs)
			pos.append(w)
			var a: float = 1.0 - smoothstep(an.y + 0.015, an.y + 0.07, w.y)
			bones.append_array([ft, sn, 0, 0])
			weights.append_array([a, 1.0 - a, 0.0, 0.0])
			uv.append(g.luv[i])
			uv2.append(Vector2(l.x / 0.06, l.z / 0.24))
			cus.append_array([g.lreg[i], float(side), l.y, 0.0])
		for t: int in range(0, g.faces.size(), 3):
			# espelhado (lado esquerdo) inverte o sentido; Godot: horário = frente
			if side > 0:
				idx.append_array([off + g.faces[t], off + g.faces[t + 2], off + g.faces[t + 1]])
			else:
				idx.append_array([off + g.faces[t], off + g.faces[t + 1], off + g.faces[t + 2]])
	return {"pos": pos, "bones": bones, "weights": weights, "uv": uv, "uv2": uv2, "cus": cus, "idx": idx}


## Malha do par (ArrayMesh) com os blend shapes do corpo (young muda o tamanho do pé; bulk/slim não mudam).
static func pair_mesh(kind_id: String, lod_level: int) -> ArrayMesh:
	var b: Dictionary = pair_arrays(kind_id, lod_level, {})
	var y: Dictionary = pair_arrays(kind_id, lod_level, {"young": 1.0})
	var pos0: PackedVector3Array = b["pos"]
	var idx: PackedInt32Array = b["idx"]
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos0
	arr[Mesh.ARRAY_NORMAL] = _normals_cw(pos0, idx)
	arr[Mesh.ARRAY_TEX_UV] = b["uv"]
	arr[Mesh.ARRAY_TEX_UV2] = b["uv2"]
	arr[Mesh.ARRAY_CUSTOM0] = b["cus"]
	arr[Mesh.ARRAY_BONES] = b["bones"]
	arr[Mesh.ARRAY_WEIGHTS] = b["weights"]
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_RELATIVE
	var shapes: Array = []
	for nm: String in CgAssets.BODY_SHAPES:
		mesh.add_blend_shape(nm)
		var pp: PackedVector3Array = y["pos"] if nm == "young" else pos0
		var d := PackedVector3Array()
		d.resize(pp.size())
		for i: int in pp.size():
			d[i] = pp[i] - pos0[i]
		var sa: Array = []
		sa.resize(Mesh.ARRAY_MAX)
		sa[Mesh.ARRAY_VERTEX] = d
		sa[Mesh.ARRAY_NORMAL] = _normals_cw(pp, idx)
		shapes.append(sa)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, shapes, {}, CgBuild.SURFACE_FLAGS)
	mesh.resource_name = "%s_lod%d" % [kind_id, lod_level]
	return mesh


## Normais para índices no sentido do Godot (horário = frente).
static func _normals_cw(pos: PackedVector3Array, idx: PackedInt32Array) -> PackedVector3Array:
	var n := PackedVector3Array()
	n.resize(pos.size())
	for t: int in range(0, idx.size(), 3):
		var a: int = idx[t]
		var b: int = idx[t + 1]
		var c: int = idx[t + 2]
		var fn: Vector3 = (pos[c] - pos[a]).cross(pos[b] - pos[a])
		n[a] += fn
		n[b] += fn
		n[c] += fn
	for i: int in n.size():
		n[i] = n[i].normalized() if n[i].length_squared() > 1e-24 else Vector3.UP
	return n
