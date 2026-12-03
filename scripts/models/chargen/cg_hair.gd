class_name CgHair
extends RefCounted
## Cabelo com GEOMETRIA REAL (Agente 3D): mechas/tufos com seção própria (fita com espessura ou tubo), crescidas a
## partir de raízes espalhadas no couro cabeludo do CgHead (distribuição estratificada com jitter determinístico),
## penteadas por um campo de direção do estilo, com gravidade, ondas/cachos (hélice) e colisão com o SDF da
## cabeça (camadas: cada mecha fica um pouco mais afastada que as de baixo → volume natural). Uma casca fina
## escura por baixo esconde o couro entre os tufos. Nada de capacete: a silhueta sai das mechas.
## Decisão do dono: UM único corte — "curto" (curto texturizado de jogador: volume e franja curta em cima, laterais
## e nuca curtas, linha do cabelo irregular com densidade suave). Todos os ids de corte (atuais e antigos) mapeiam
## para ele; a variação é só de cor, grisalho e entradas (veterano).
const STYLE := "curto"
const STYLE_MAP: Dictionary = {
	"curto": STYLE, "careca": STYLE, "raspado": STYLE, "militar": STYLE, "moicano": STYLE, "topete": STYLE,
	"black_power": STYLE, "dreads": STYLE, "trancas_nago": STYLE, "rabo_cavalo": STYLE, "coque_samurai": STYLE,
	"cacheado_curto": STYLE, "liso_longo": STYLE, "franja": STYLE, "undercut": STYLE, "descolorido": STYLE,
	"ondulado_medio": STYLE,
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


static func engine_style(_id: String) -> String:
	return STYLE


static func has_mesh(id: String) -> bool:
	return engine_style(id) != ""


## Pintura do couro no shader da pele: 1 = base escura sob o cabelo (o corte único sempre tem cabelo).
static func scalp_paint(_id: String) -> float:
	return 1.0


## Pontas descoloridas (shader `tips`): o corte único não tem; cabelo descolorido é só cor.
static func tips(_id: String) -> float:
	return 0.0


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
			# direção do fio na casca (brilho anisotrópico): laterais para trás/baixo, topo para a frente
			var dv: Vector3 = _tan(n, Vector3(q.x * 0.4, -0.75, 1.0).normalized()).lerp(
				_tan(n, Vector3(0.3, 0.0, -1.0).normalized()), smoothstep(0.45, 0.8, t)).normalized()
			row.append(_add(o, n, Vector2(float(c) / float(cols), t), _recede_thr(th, ph) if t < 0.3 else 99.0,
				Color(0.55 + 0.45 * t, 0.0, 0.5, cshell), dv, 0.5))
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
		if sides == 2:
			# fita (card) de uma face só: o shader é de dupla face
			_tri(rings[k][0], rings[k][1], rings[k + 1][1])
			_tri(rings[k][0], rings[k + 1][1], rings[k + 1][0])
			continue
		for i: int in sides:
			var j: int = (i + 1) % sides
			_tri(rings[k][i], rings[k][j], rings[k + 1][j])
			_tri(rings[k][i], rings[k + 1][j], rings[k + 1][i])


# ------------------------------------------------------------------------------------------ campos de penteado

## Tangente da esfera em q apontando para "dir" (projetada no plano tangente).
static func _tan(n: Vector3, dir: Vector3) -> Vector3:
	var t: Vector3 = dir - n * dir.dot(n)
	return t.normalized() if t.length() > 1e-5 else Vector3(0, -1, 0)


# ------------------------------------------------------------------------------------------ estilos

func _density(n0: int) -> int:
	return [n0, int(n0 * 0.33), int(n0 * 0.12)][lod]


func _segs(s0: int) -> int:
	return [s0, maxi(2, int(ceil(s0 * 0.5))), 2][lod]


func _sides(s0: int) -> int:
	return s0 if lod == 0 or s0 == 2 else 3


func build_style(st: String) -> void:
	rng.seed = hash(st) & 0x7fffffff
	_curto()


## Corte único: casca com volume (fina na linha do cabelo, cheia em cima), laterais/nuca com mechas curtas
## deitadas, topo com mechas texturizadas em camadas penteadas para a frente e um pouco de lado (franja curta
## acima das sobrancelhas) e fiozinhos na linha do cabelo para a borda não ficar dura.
func _curto() -> void:
	var cols: int = [44, 24, 12][lod]
	var rows: int = [11, 6, 3][lod]
	shell(func(t: float, th: float) -> float:
		var top: float = smoothstep(0.30, 0.85, t) * (1.0 - 0.35 * smoothstep(2.2, 3.0, absf(th)))
		return 0.0003 + smoothstep(0.0, 0.30, t) * (0.0020 + 0.0095 * top), cols, rows, 1.0)
	var top_ph: float = deg_to_rad(44.0)
	# laterais e nuca: fitas curtas deitadas, penteadas para trás e para baixo
	var sides := func(th: float, ph: float) -> bool: return ph < top_ph + 0.08 * cos(th) and absf(th) > 0.55
	_tufts(_density(330), 0.009, 0.015, 2, 0.0050, 0.0009, 2, sides,
		func(q: Vector3, n: Vector3, _th: float, _ph: float) -> Vector3:
			return _tan(n, Vector3(q.x * 0.4, -0.75, 1.0).normalized()),
		0.0, 0.0, 0.0012, 0.0008, {"taper": 0.95, "follow": 1.0})
	# topo: fitas mais longas, texturizadas, em camadas, para a frente e levemente para o lado
	var fringe := func(th: float, ph: float) -> bool: return absf(th) < 1.0 and ph < _hl(th).x + 0.30
	var top := func(th: float, ph: float) -> bool:
		return (ph >= top_ph + 0.08 * cos(th) - 0.06 or absf(th) <= 0.55) and not fringe.call(th, ph)
	# franja curta: da linha do cabelo para a frente e para baixo, deitada na testa (para acima das sobrancelhas)
	_tufts(_density(130), 0.020, 0.032, 4, 0.0078, 0.0014, 2, fringe,
		func(q: Vector3, n: Vector3, _th: float, _ph: float) -> Vector3:
			return _tan(n, Vector3(0.35 + q.x * 2.0, -0.55, -1.0).normalized()),
		0.10, 0.25, 0.0030, 0.0040, {"taper": 0.8, "follow": 0.9, "wave": 0.0015})
	_tufts(_density(260), 0.040, 0.066, 5, 0.0105, 0.0018, 2, top,
		func(q: Vector3, n: Vector3, _th: float, _ph: float) -> Vector3:
			var back: float = smoothstep(-0.01, 0.06, q.z)
			return _tan(n, Vector3(0.28 + q.x * 2.5, 0.15 - 0.6 * back, -1.0 + 1.6 * back).normalized()),
		0.30, 0.10, 0.0045, 0.0090, {"taper": 0.95, "follow": 0.42, "wave": 0.0026, "fringe_cut": true})
	# fiozinhos da linha do cabelo (densidade suave na borda)
	if lod == 0:
		var edge := func(th: float, ph: float) -> bool: return ph < _hl(th).x + 0.09 and absf(th) < 2.7
		_tufts(110, 0.005, 0.010, 2, 0.0035, 0.0006, 2, edge,
			func(q: Vector3, n: Vector3, _th: float, _ph: float) -> Vector3:
				var front: float = smoothstep(0.0, -0.05, q.z)
				return _tan(n, Vector3(q.x * 0.5, 0.6 * front - 0.6 * (1.0 - front), 1.0 - 1.6 * front).normalized()),
			0.0, 0.0, 0.0005, 0.0004, {"taper": 0.9, "follow": 1.0}, 0.0)


## Família de tufos com comprimento aleatório.
func _tufts(count: int, lmin: float, lmax: float, segs: int, width: float, thick: float, sides: int, mask: Callable,
		comb: Callable, lift: float, gravity: float, off0: float, gain: float, extra: Dictionary = {},
		ph_margin: float = 0.03) -> void:
	var rs: Array = roots(count, mask, ph_margin)
	for r: Array in rs:
		var th: float = r[0]
		var ph: float = r[1]
		var L: float = lerpf(lmin, lmax, rng.randf())
		if extra.has("fringe_cut") and absf(th) < 1.1:
			# franja curta acima das sobrancelhas: as mechas da frente encurtam perto da testa
			var near: float = 1.0 - smoothstep(_hl(th).x + 0.05, _hl(th).x + 0.45, ph)
			L *= lerpf(1.0, 0.45, near * (1.0 - smoothstep(0.6, 1.1, absf(th))))
		var spec: Dictionary = {"len": L, "segs": _segs(segs), "comb": comb, "lift": lift, "gravity": gravity,
			"off0": off0, "off_gain": gain}
		for k: String in ["curl_r", "curl_turns", "wave", "target", "body", "follow"]:
			if extra.has(k):
				spec[k] = extra[k]
		var pts: Array = grow(th, ph, spec)
		var w: float = width * lerpf(0.75, 1.25, rng.randf())
		strand(pts, w, thick, _sides(sides), th, ph, float(extra.get("taper", 0.8)))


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
