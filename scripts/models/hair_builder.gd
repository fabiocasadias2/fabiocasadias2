class_name HairBuilder
extends RefCounted
## Cortes de cabelo procedurais (16 ids de AppearanceIds). Cada corte é uma "casca" sobre o crânio em espaço de
## ESFERA UNITÁRIA (o PlayerAvatar escala pelo elipsoide do crânio da idade atual) + extras (rabo, coque, dreads).
## Direção: frente = -Z, direita = +X. Ângulos: `a` azimute (0 = frente, +π/2 = direita), `e` elevação.
## 0,1 unidade ≈ 1 cm no adulto.
##
##   HairBuilder.build("topete", lod, recede) -> ArrayMesh (cache compartilhado; cor por instância no shader)
##   HairBuilder.scalp_paint("raspado") -> 0 (careca), 0.5 (raspado/laterais raspadas), 1 (base cheia)

const STYLES: Array[String] = ["careca", "raspado", "militar", "moicano", "topete", "black_power", "dreads",
	"trancas_nago", "rabo_cavalo", "coque_samurai", "cacheado_curto", "liso_longo", "franja", "undercut",
	"descolorido", "ondulado_medio"]

static var _cache: Dictionary = {}


static func has_mesh(style: String) -> bool:
	return style != "careca" and style != "raspado"


static func scalp_paint(style: String) -> float:
	match style:
		"careca":
			return 0.0
		"raspado", "moicano", "undercut", "coque_samurai":
			return 0.5
	return 1.0


## Pontas descoloridas (shader `tips`).
static func tips(style: String) -> float:
	return 1.0 if style == "descolorido" else 0.0


static func dir(a: float, e: float) -> Vector3:
	return Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e))


## Linha do cabelo (elevação) por azimute; `recede` (0..1) sobe a testa e as entradas (veterano).
static func hairline(a: float, recede: float) -> float:
	var aa: float = absf(a)
	var e: float
	if aa < 1.0:
		e = lerpf(0.6, 0.34, smoothstep(0.0, 1.0, aa))
		e += recede * (0.16 + 0.2 * sin(aa / 1.0 * PI))
	elif aa < 1.85:
		e = lerpf(0.34, 0.2, smoothstep(1.0, 1.4, aa))
	else:
		e = lerpf(0.2, -0.6, smoothstep(1.95, 2.75, aa))
	return e


static func _noise(a: float, e: float, k: float) -> float:
	return 0.5 + 0.25 * sin(a * k * 1.7 + e * 3.1) + 0.25 * sin(e * k * 2.3 - a * 1.3)


## Espessura (unidades do crânio) e extensão abaixo da linha do cabelo para cada corte.
static func _thickness(style: String, a: float, e: float, below: float) -> float:
	var aa: float = absf(a)
	var d: Vector3 = dir(a, e)
	var top: float = smoothstep(0.1, 1.2, e)
	match style:
		"militar":
			return 0.035 + 0.05 * top
		"moicano":
			var ridge: float = exp(-pow(d.x / 0.2, 2.0))
			if ridge < 0.3:
				return -0.04
			return 0.05 + 0.5 * ridge * smoothstep(-0.3, 0.3, e) * (0.75 + 0.35 * sin(d.z * 15.0))
		"topete":
			var ft: float = smoothstep(0.9, 0.0, aa) * smoothstep(0.25, 0.9, e)
			return 0.05 + 0.1 * top + 0.42 * ft * (0.9 + 0.1 * sin(a * 20.0))
		"black_power":
			return 0.5 + 0.2 * top + 0.08 * _noise(a, e, 7.0) - 0.28 * smoothstep(0.9, 0.0, aa) * smoothstep(0.8, 0.4, e)
		"dreads":
			return 0.08 + 0.03 * _noise(a, e, 9.0)
		"trancas_nago":
			return 0.035 + 0.02 * absf(sin(d.x * 30.0))
		"rabo_cavalo":
			return 0.06 + 0.03 * top
		"coque_samurai":
			if e < 0.38 and aa > 0.6:
				return -0.04
			return 0.07
		"cacheado_curto":
			return 0.15 + 0.09 * _noise(a, e, 11.0)
		"liso_longo":
			return 0.09 + 0.06 * top + 0.04 * below
		"franja":
			return 0.12 + 0.05 * top + 0.06 * below
		"undercut":
			if e < 0.42 and aa > 0.5:
				return -0.04
			return 0.2 + 0.06 * smoothstep(0.9, 0.0, aa)
		"descolorido":
			return 0.1 + 0.08 * _noise(a, e, 13.0)
		"ondulado_medio":
			return 0.19 + 0.05 * sin(a * 6.0 + e * 4.0) + 0.05 * below
	return 0.06


## Quanto a malha desce abaixo da linha do cabelo (radianos de elevação) por azimute.
static func _extension(style: String, a: float) -> float:
	var aa: float = absf(a)
	match style:
		"liso_longo":
			return 0.08 + 1.75 * smoothstep(0.95, 1.35, aa)
		"franja":
			return 0.34 * smoothstep(0.95, 0.5, aa)
		"ondulado_medio":
			return 0.12 + 0.3 * smoothstep(1.0, 1.6, aa)
		"black_power":
			return 0.08 + 0.22 * smoothstep(1.0, 1.6, aa)
		"dreads":
			return 0.04
	return 0.0


## Posição: acima de e=-0.55 segue o crânio; abaixo, cai na vertical (cabelo comprido).
static func _pos(a: float, e: float, th: float) -> Vector3:
	var lim: float = -0.55
	if e >= lim:
		return dir(a, e) * (1.0 + th)
	var b: Vector3 = dir(a, lim) * (1.0 + th)
	var s: float = lim - e
	b.y -= s * 1.6
	b.x *= 1.0 + 0.12 * s
	b.z *= 1.0 + 0.12 * s
	return b


static func _pole_thickness(style: String) -> float:
	var t: float = 0.0
	for k: int in 8:
		t += _thickness(style, -PI + TAU * float(k) / 8.0, 1.35, 0.0)
	return t / 8.0


static func build(style: String, lod: int = 0, recede: float = 0.0) -> ArrayMesh:
	var rq: float = snappedf(clampf(recede, 0.0, 1.0), 0.5)
	var key: String = "%s|%d|%.1f" % [style, lod, rq]
	if _cache.has(key):
		return _cache[key]
	var m := ArrayMesh.new()
	if has_mesh(style):
		var d: MeshUtil.MeshData = build_data(style, lod, rq)
		d.commit(null, m)
	m.resource_name = "hair_" + style
	_cache[key] = m
	return m


static func build_data(style: String, lod: int, recede: float) -> MeshUtil.MeshData:
	var d := MeshUtil.new_data()
	var na: int = [36, 22, 12][clampi(lod, 0, 2)]
	var nr: int = [11, 7, 4][clampi(lod, 0, 2)]
	var ext_rows: int = [6, 4, 2][clampi(lod, 0, 2)]
	var rows: int = nr + ext_rows + 1
	# grade: coluna i (azimute), linha j de baixo (j=0: borda recolhida) até o topo
	var grid: Array = []
	for i: int in na:
		var a: float = -PI + TAU * float(i) / float(na)
		# linha do cabelo levemente irregular (mechas)
		var eh: float = hairline(a, recede) + 0.025 * sin(a * 13.0) + 0.015 * sin(a * 31.0)
		var ext: float = _extension(style, a)
		var col: Array = []
		for j: int in rows:
			var e: float
			var below: float = 0.0
			if j <= ext_rows:
				# faixa abaixo da linha do cabelo (franja, cabelo comprido) — j=0 é a borda
				var s: float = float(j) / float(ext_rows)
				e = eh - ext * (1.0 - s)
				below = (1.0 - s) * (1.0 if ext > 0.01 else 0.0)
			else:
				var s2: float = float(j - ext_rows) / float(nr)
				e = eh + (PI * 0.5 - eh) * pow(s2, 0.85)
			var th: float = _thickness(style, a, e, below)
			# perto do polo todas as colunas convergem: usa a espessura média (evita "bico")
			var pole_w: float = smoothstep(1.05, 1.5, e)
			if pole_w > 0.0:
				th = lerpf(th, _pole_thickness(style), pole_w)
			if j == 0:
				th = minf(th, 0.0) - (0.03 if e > 0.0 else 0.09)     # borda recolhida para dentro da cabeça
			elif below <= 0.0:
				# afina perto da linha do cabelo (sem "aba de capacete")
				th *= lerpf(0.25, 1.0, smoothstep(eh, eh + 0.35, e))
			var p: Vector3 = _pos(a, e, th)
			var ao: float = clampf(0.55 + 0.45 * float(j) / float(rows - 1) + 0.25 * th, 0.4, 1.0)
			var strand: float = 0.5 + 0.5 * sin(a * 23.0 + e * 5.0) * cos(a * 7.0 - e * 11.0)
			if style == "trancas_nago":
				strand = 0.5 + 0.5 * cos(dir(a, e).x * 30.0)
				ao = 0.55 + 0.45 * strand
			col.append(d.add_vertex(p, Color(ao, 0.0, strand)))
		grid.append(col)
	for i: int in na:
		var i2: int = (i + 1) % na
		for j: int in rows - 1:
			# anti-horário visto de fora (azimute cresce para a direita, elevação para cima)
			d.quad(grid[i][j], grid[i][j + 1], grid[i2][j + 1], grid[i2][j])
	_extras(d, style, lod)
	return d


static func _extras(d: MeshUtil.MeshData, style: String, lod: int) -> void:
	var sides: int = [7, 5, 4][clampi(lod, 0, 2)]
	var c := Color(0.9, 0.0, 0.6)
	match style:
		"rabo_cavalo":
			var p0: Vector3 = dir(PI, 0.1) * 1.0
			var pts: Array = [p0, p0 + Vector3(0, -0.15, 0.35), p0 + Vector3(0, -0.75, 0.55), p0 + Vector3(0, -1.5, 0.5),
				p0 + Vector3(0, -2.1, 0.4)]
			MeshUtil.tube(d, pts, [0.26, 0.27, 0.22, 0.16, 0.06], sides + 2, Color(0.8, 0, 0.5), Color(1, 0, 0.9))
			MeshUtil.cylinder(d, p0 + Vector3(0, -0.06, 0.2), p0 + Vector3(0, -0.12, 0.33), 0.25, 0.26, sides + 2,
				Color(0.4, 1.0, 0.2))
		"coque_samurai":
			var cpos: Vector3 = dir(PI, 0.95) * 1.12
			MeshUtil.sphere(d, cpos, Vector3(0.34, 0.3, 0.34), sides + 3, maxi(3, sides - 1), Color(0.85, 0, 0.6))
		"dreads":
			var n: int = [22, 14, 8][clampi(lod, 0, 2)]
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			for k: int in n:
				var a: float = lerpf(0.55, PI, float(k % 11) / 10.0) * (1.0 if k % 2 == 0 else -1.0)
				a += rng.randf_range(-0.12, 0.12)
				var e: float = hairline(a, 0.0) + 0.12 + rng.randf_range(0.0, 0.5)
				var p0: Vector3 = dir(a, e) * 1.06
				var out: Vector3 = Vector3(p0.x, 0, p0.z).normalized()
				var length: float = rng.randf_range(1.3, 2.0)
				var p1: Vector3 = p0 + out * 0.25 + Vector3(0, -0.15, 0)
				var p2: Vector3 = p1 + out * 0.15 + Vector3(0, -length * 0.5, 0)
				var p3: Vector3 = p2 + out * 0.08 + Vector3(0, -length * 0.5, 0)
				MeshUtil.tube(d, [p0, p1, p2, p3], [0.075, 0.075, 0.07, 0.06], maxi(3, sides - 2), Color(0.85, 0, 0.3 + 0.4 * rng.randf()))
		"black_power":
			pass


## Faixa de cabelo (acessório "faixa"): anel em volta da cabeça, cor de detalhe (COLOR.g = 1).
static func headband(lod: int = 0) -> ArrayMesh:
	var key: String = "headband|%d" % lod
	if _cache.has(key):
		return _cache[key]
	var d := MeshUtil.new_data()
	var na: int = [32, 20, 12][clampi(lod, 0, 2)]
	var rows: Array[float] = [-0.09, 0.09]
	var idx: Array = []
	for i: int in na:
		var a: float = -PI + TAU * float(i) / float(na)
		var eh: float = hairline(a, 0.0)
		var e0: float = clampf(eh - 0.02, 0.05, 0.4) if absf(a) < 1.9 else 0.25
		var col: Array = []
		for r: float in rows:
			col.append(d.add_vertex(dir(a, e0 + r) * 1.22, Color(1, 1, 0.5)))
		idx.append(col)
	for i: int in na:
		var i2: int = (i + 1) % na
		d.quad(idx[i][0], idx[i][1], idx[i2][1], idx[i2][0])
	var m: ArrayMesh = d.commit()
	_cache[key] = m
	return m


static func clear_cache() -> void:
	_cache.clear()
