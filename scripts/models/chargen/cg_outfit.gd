class_name CgOutfit
extends RefCounted
## Roupa com GEOMETRIA (Agente 3D): camisa (gola redonda / V / polo, manga curta ou longa), calção, calça e
## meiões gerados a partir da superfície do corpo (mesma malha do LOD): a região coberta é recortada por um campo
## escalar (linha da gola, barra, manga…) com recorte exato por triângulo (bordas limpas em qualquer curva),
## afastada da pele pela espessura/caimento do tecido (folga na cintura, boca do calção aberta, dobras) e
## acabada com barras dobradas (espessura real), gola em ribana ou gola polo dobrada e costuras em relevo.
##
## Cada vértice da roupa é uma combinação FIXA de vértices do corpo (a, b, t) + afastamento d ao longo da normal:
## a topologia é calculada uma vez (corpo adulto) e as posições são refeitas para cada blend shape do corpo
## (young/bulk/slim) — a roupa acompanha idade e físico e é "skinned" com os mesmos pesos da pele (≤ 4 ossos),
## logo segue o esqueleto sem flutuar. A pele coberta recua 4 mm no shader (sem atravessar em poses extremas).
##
## Peças (ids): shirt_<redonda|v|polo>_<curta|longa>, shorts, pants, socks, socks_high (+ chuteiras/sapatos de
## CgBoot: boots_<travas>, shoes_<tenis|sapato>). Regiões (CUSTOM0.x) para o shader outfit.gdshader:
##   10 camisa, 11 manga, 12 gola/punho/barra de detalhe, 13 costura, 20 calção, 21 barra/cós do calção,
##   30 meião, 31 punho do meião, 40 calça, 41 barra da calça.

const SLEEVE_T := 0.36
const LONG_T := 0.962
const SHORTS_T := 0.355
const PANTS_T := 0.985
const SOCK_TOP := 0.565
const SOCK_TOP_HIGH := 0.43
const SOCK_BOTTOM := 1.0
const HEM_Y := 0.905
const WAIST_Y := 1.035
const COLLARS: Array[String] = ["redonda", "v", "polo"]
const PIECES_FIXED: Array[String] = ["shorts", "pants", "socks", "socks_high"]


static func shirt_id(collar: String, long_sleeve: bool) -> String:
	return "shirt_%s_%s" % [collar, "longa" if long_sleeve else "curta"]


static func all_pieces() -> Array[String]:
	var out: Array[String] = []
	for c: String in COLLARS:
		out.append(shirt_id(c, false))
		out.append(shirt_id(c, true))
	out.append_array(PIECES_FIXED)
	return out


static func has_long_sleeve(parts: Array) -> bool:
	for p: Variant in parts:
		if str(p).ends_with("_longa"):
			return true
	return false


# ------------------------------------------------------------------------------------------ contexto do corpo

## Dados do corpo de uma execução (CgBuild.run) necessários para a roupa.
static func body_ctx(res: Dictionary) -> Dictionary:
	var poly: CgPoly = res["poly"]
	var tris: PackedInt32Array = poly.triangles()
	var pos: PackedVector3Array = poly.positions()
	return {"poly": poly, "tris": tris, "pos": pos, "nrm": CgBuild.normals_of(pos, tris), "joints": res["joints"]}


# ------------------------------------------------------------------------------------------ receita (topologia)

## Campo de cobertura (≥ 0 dentro), em metros, para a peça no vértice v do corpo (adulto base).
static func _field(piece: String, ctx: Dictionary, v: int) -> float:
	var poly: CgPoly = ctx["poly"]
	var q: Vector3 = (ctx["pos"] as PackedVector3Array)[v]
	var region: float = poly.get_attr(v, CgPoly.A_REGION)
	if region > 0.5:
		return -1.0
	var arm_t: float = poly.get_attr(v, CgPoly.A_ARM)
	var leg_t: float = poly.get_attr(v, CgPoly.A_LEG)
	var torso: bool = poly.get_attr(v, CgPoly.A_TORSO) > 0.5
	if piece.begins_with("shirt"):
		var parts: PackedStringArray = piece.split("_")
		var collar: String = parts[1]
		var sl: float = LONG_T if parts[2] == "longa" else SLEEVE_T
		if leg_t > -0.5 and not torso:
			return -1.0
		var f: float = q.y - HEM_Y
		if arm_t > -0.5:
			f = minf(f + 1.0, (sl - arm_t) * 0.56)
		else:
			f = minf(f, _neck_line(collar, q) - q.y)
		return f
	if piece == "shorts" or piece == "pants":
		var lt: float = SHORTS_T if piece == "shorts" else PANTS_T
		if arm_t > -0.5:
			return -1.0
		var f2: float = WAIST_Y - q.y
		if leg_t > -0.5 and not torso:
			f2 = minf(f2, (lt - leg_t) * 0.85)
		elif not torso:
			return -1.0
		return f2
	if piece.begins_with("socks"):
		var top: float = SOCK_TOP_HIGH if piece == "socks_high" else SOCK_TOP
		if leg_t < -0.5 or torso:
			return -1.0
		return minf(leg_t - top, SOCK_BOTTOM - leg_t) * 0.85
	return -1.0


## Linha da gola (y) em volta do pescoço.
static func _neck_line(collar: String, q: Vector3) -> float:
	var ang: float = atan2(q.x, -(q.z - 0.02))
	var c: float = cos(ang)
	var y: float = 1.503 - 0.034 * pow(maxf(c, 0.0), 1.6) + 0.004 * maxf(-c, 0.0)
	if collar == "v":
		y -= 0.080 * pow(maxf(0.0, 1.0 - absf(ang) / 0.62), 1.15)
	elif collar == "polo":
		y = 1.508 - 0.022 * pow(maxf(c, 0.0), 1.6) + 0.004 * maxf(-c, 0.0)
	return y


## Ângulo em volta do membro (0..1) para dobras, pelo osso mais próximo.
static func _limb_around(ctx: Dictionary, v: int) -> float:
	var poly: CgPoly = ctx["poly"]
	var j: PackedVector3Array = ctx["joints"]
	var q: Vector3 = (ctx["pos"] as PackedVector3Array)[v]
	var side: float = signf(q.x) if absf(q.x) > 1e-4 else 1.0
	var a: Vector3
	var b: Vector3
	if poly.get_attr(v, CgPoly.A_ARM) > -0.5:
		var r: bool = side > 0
		a = j[CgBody.UAR if r else CgBody.UAL]
		b = j[CgBody.FAR if r else CgBody.FAL]
		if poly.get_attr(v, CgPoly.A_ARM) > 0.55:
			a = b
			b = j[CgBody.HDR if r else CgBody.HDL]
	elif poly.get_attr(v, CgPoly.A_LEG) > -0.5:
		var r2: bool = side > 0
		a = j[CgBody.THR if r2 else CgBody.THL]
		b = j[CgBody.SNR if r2 else CgBody.SNL]
		if poly.get_attr(v, CgPoly.A_LEG) > 0.5:
			a = b
			b = j[CgBody.FTR if r2 else CgBody.FTL]
	else:
		return fposmod(atan2(q.x, -q.z) / TAU, 1.0)
	var ax: Vector3 = (b - a).normalized()
	var d: Vector3 = q - a
	d -= ax * d.dot(ax)
	var fv: Vector3 = (Vector3(0, 0, -1) - ax * ax.z * -1.0).normalized()
	var ov: Vector3 = ax.cross(fv)
	return fposmod(atan2(d.dot(ov) * side, d.dot(fv)) / TAU, 1.0)


static func _lerp_wrap(a: float, b: float, t: float) -> float:
	return fposmod(a + (fposmod(b - a + 0.5, 1.0) - 0.5) * t, 1.0)


## Espessura/caimento (m) da peça no ponto (atributos interpolados do corpo, f = distância à borda).
static func _thickness(piece: String, y: float, arm_t: float, leg_t: float, around: float, f: float) -> float:
	var d: float = 0.0
	var band: float = 1.0 - smoothstep(0.010, 0.022, f)
	if piece.begins_with("shirt"):
		d = 0.0075
		if arm_t > -0.5:
			var sl: float = LONG_T if piece.ends_with("longa") else SLEEVE_T
			d += 0.004 * (1.0 - smoothstep(0.0, 0.08, arm_t))           # axila: o tecido não entra na concavidade
			d += 0.0028 * smoothstep(0.05, sl, arm_t) * (1.0 if sl < 0.5 else 0.3)  # boca da manga abre
			d += 0.0016 * sin(around * TAU * 3.0 + arm_t * 9.0) * smoothstep(0.1, sl, arm_t)
		else:
			var waist: float = smoothstep(1.30, 1.08, y) * smoothstep(0.88, 0.97, y)
			d += 0.0075 * waist
			d += 0.0022 * sin(y * TAU / 0.055 + sin(around * TAU * 2.0) * 1.5) * waist * smoothstep(0.15, 0.25, absf(fposmod(around + 0.25, 0.5) - 0.25) + 0.1)
		d += 0.0012 * band
	elif piece == "shorts" or piece == "pants":
		var lt: float = SHORTS_T if piece == "shorts" else PANTS_T
		d = 0.0085
		if leg_t > -0.5:
			if piece == "shorts":
				d += 0.011 * smoothstep(0.02, lt, leg_t)
				d += 0.0035 * sin(around * TAU * 5.0) * smoothstep(0.08, lt, leg_t)
			else:
				d += 0.008 + 0.006 * leg_t
				d += 0.003 * sin(leg_t * 70.0 + around * 3.0) * smoothstep(0.82, 0.97, leg_t)
				d += 0.002 * sin(around * TAU * 4.0) * (1.0 - absf(leg_t - 0.5) * 4.0) * float(absf(leg_t - 0.5) < 0.25)
		d += 0.0016 * band
	elif piece.begins_with("socks"):
		d = 0.0028
		d += 0.0012 * sin(leg_t * 140.0 + around * 2.0) * smoothstep(0.86, 0.95, leg_t)
		d += 0.0022 * (1.0 - smoothstep(0.022, 0.034, f)) * float(leg_t < 0.8)   # punho dobrado
	return d


## Recorta a superfície do corpo pelo campo da peça. Devolve a receita (topologia + regras de afastamento).
static func recipe(piece: String, ctx: Dictionary, lod: int) -> Dictionary:
	var poly: CgPoly = ctx["poly"]
	var tris: PackedInt32Array = ctx["tris"]
	var V: int = poly.vcount()
	var fv := PackedFloat32Array()
	fv.resize(V)
	for v: int in V:
		fv[v] = _field(piece, ctx, v)
	var gv: Array = []           # [a, b, t]
	var orig: Dictionary = {}    # vértice do corpo -> gv
	var cut: Dictionary = {}     # aresta -> gv
	var faces := PackedInt32Array()
	var get_orig := func(v: int) -> int:
		if not orig.has(v):
			orig[v] = gv.size()
			gv.append([v, v, 0.0])
		return orig[v]
	var get_cut := func(a: int, b: int) -> int:
		var k: int = CgPoly.ekey(a, b)
		if not cut.has(k):
			var t: float = fv[a] / (fv[a] - fv[b])
			t = clampf(t, 0.12, 0.88)
			cut[k] = gv.size()
			gv.append([a, b, t])
		return cut[k]
	for ti: int in range(0, tris.size(), 3):
		var tv: Array = [tris[ti], tris[ti + 1], tris[ti + 2]]
		var ins: int = 0
		for x: int in tv:
			if fv[x] >= 0.0:
				ins += 1
		if ins == 0:
			continue
		if ins == 3:
			faces.append(get_orig.call(tv[0]))
			faces.append(get_orig.call(tv[1]))
			faces.append(get_orig.call(tv[2]))
			continue
		var poly_out: Array = []
		for k: int in 3:
			var a: int = tv[k]
			var b: int = tv[(k + 1) % 3]
			if fv[a] >= 0.0:
				poly_out.append(get_orig.call(a))
			if (fv[a] >= 0.0) != (fv[b] >= 0.0):
				poly_out.append(get_cut.call(a, b))
		for k: int in range(1, poly_out.size() - 1):
			faces.append(poly_out[0])
			faces.append(poly_out[k])
			faces.append(poly_out[k + 1])
	# atributos por vértice da roupa
	var G: int = gv.size()
	var d := PackedFloat32Array()
	d.resize(G)
	var attrs: Array = []   # [y, x, arm_t, leg_t, around, f, side, region]
	var around_cache: Dictionary = {}
	for k: int in G:
		var e: Array = gv[k]
		var a: int = e[0]
		var b: int = e[1]
		var t: float = e[2]
		var pa: Vector3 = (ctx["pos"] as PackedVector3Array)[a]
		var pb: Vector3 = (ctx["pos"] as PackedVector3Array)[b]
		var p: Vector3 = pa.lerp(pb, t)
		var arm_t: float = lerpf(poly.get_attr(a, CgPoly.A_ARM), poly.get_attr(b, CgPoly.A_ARM), t)
		var leg_t: float = lerpf(poly.get_attr(a, CgPoly.A_LEG), poly.get_attr(b, CgPoly.A_LEG), t)
		if not around_cache.has(a):
			around_cache[a] = _limb_around(ctx, a)
		if not around_cache.has(b):
			around_cache[b] = _limb_around(ctx, b)
		var ar: float = _lerp_wrap(float(around_cache[a]), float(around_cache[b]), t)
		var f: float = maxf(0.0, lerpf(fv[a], fv[b], t)) if a != b else maxf(0.0, fv[a])
		d[k] = _thickness(piece, p.y, arm_t, leg_t, ar, f)
		var reg: float = 10.0
		if piece.begins_with("shirt"):
			reg = 11.0 if arm_t > 0.02 else 10.0
		elif piece == "shorts":
			reg = 20.0
		elif piece == "pants":
			reg = 40.0
		elif piece.begins_with("socks"):
			reg = 30.0 if f > 0.026 or leg_t > 0.8 else 31.0
		attrs.append([p.y, p.x, arm_t, leg_t, ar, f, signf(p.x), reg])
	var rec: Dictionary = {"piece": piece, "gv": gv, "d": d, "faces": faces, "attrs": attrs, "extra": [],
		"extra_faces": PackedInt32Array(), "seam_pts": []}
	if lod < 2:
		_add_trims(rec, ctx, lod)
	if lod == 0:
		_add_seams(rec, ctx)
	return rec


# ------------------------------------------------------------------------------------------ acabamentos

## Laços de borda (arestas usadas por um triângulo só), em ordem.
static func _boundary_loops(faces: PackedInt32Array) -> Array:
	var cnt: Dictionary = {}
	var dir: Dictionary = {}
	for i: int in range(0, faces.size(), 3):
		for k: int in 3:
			var a: int = faces[i + k]
			var b: int = faces[i + (k + 1) % 3]
			var key: int = CgPoly.ekey(a, b)
			cnt[key] = int(cnt.get(key, 0)) + 1
			dir[key] = [a, b]
	var nxt: Dictionary = {}
	for key: int in cnt:
		if int(cnt[key]) == 1:
			var ab: Array = dir[key]
			nxt[int(ab[0])] = int(ab[1])
	var loops: Array = []
	var used: Dictionary = {}
	for s: int in nxt:
		if used.has(s):
			continue
		var loop: Array = []
		var c: int = s
		var guard: int = 0
		while not used.has(c) and nxt.has(c) and guard < 100000:
			used[c] = true
			loop.append(c)
			c = nxt[c]
			guard += 1
		if loop.size() >= 3:
			loops.append(loop)
	return loops


## Barras/golas: anéis de vértices extras presos aos vértices da borda (deslocamentos em o = para fora da
## peça no plano da superfície, n = normal). Cada vértice extra: [âncora, anterior, seguinte, co, cn].
static func _add_trims(rec: Dictionary, ctx: Dictionary, lod: int) -> void:
	var piece: String = rec["piece"]
	var attrs: Array = rec["attrs"]
	var loops: Array = _boundary_loops(rec["faces"])
	var G: int = (rec["gv"] as Array).size()
	for loop: Array in loops:
		var my: float = 0.0
		var marm: float = 0.0
		var mleg: float = 0.0
		for k: Variant in loop:
			my += float(attrs[int(k)][0])
			marm += float(attrs[int(k)][2])
			mleg += float(attrs[int(k)][3])
		var n: float = float(loop.size())
		my /= n
		marm /= n
		mleg /= n
		var kind: String = "hem"
		var reg: float = 12.0
		if piece.begins_with("shirt"):
			if marm > 0.0:
				kind = "cuff"
			elif my > 1.38:
				kind = "polo" if piece.contains("polo") else "collar"
			else:
				reg = 10.0
		elif piece == "shorts":
			reg = 21.0
			kind = "waist" if my > 0.95 else "hem"
		elif piece == "pants":
			reg = 41.0
			kind = "waist" if my > 0.95 else "hem"
		elif piece.begins_with("socks"):
			if mleg > 0.8:
				continue   # dentro da chuteira
			reg = 31.0
		# perfil (co, cn) por linha; o primeiro anel é a própria borda
		var rows: Array = []
		match kind:
			"collar":
				rows = [[0.007, 0.0016], [0.0155, 0.0], [0.0165, -0.0042], [0.006, -0.0058], [-0.006, -0.0068]]
				if lod > 0:
					rows = [[0.0155, 0.0], [0.006, -0.0058]]
			"polo":
				rows = [[0.012, -0.0005], [0.022, 0.0035], [0.012, 0.0095], [-0.020, 0.0095], [-0.020, 0.0068]]
				if lod > 0:
					rows = [[0.020, 0.003], [-0.018, 0.009]]
			"cuff", "hem", "waist":
				rows = [[0.0018, -0.0022], [0.0006, -0.0052], [-0.012, -0.0060]]
				if lod > 0:
					rows = [[0.001, -0.0045]]
		var prev_ring: Array = loop
		for r: Array in rows:
			var ring: Array = []
			for i: int in loop.size():
				var anc: int = loop[i]
				var co: float = r[0]
				var cn: float = r[1]
				if kind == "polo" and co < 0.0:
					# pontas da gola polo na frente
					var ax: float = absf(float(attrs[anc][1]))
					co -= 0.016 * (1.0 - smoothstep(0.0, 0.045, ax)) * float(float(attrs[anc][0]) < 1.49)
				(rec["extra"] as Array).append([anc, loop[(i - 1 + loop.size()) % loop.size()], loop[(i + 1) % loop.size()], co, cn, reg])
				ring.append(G + (rec["extra"] as Array).size() - 1)
			var ef: PackedInt32Array = rec["extra_faces"]
			for i: int in loop.size():
				var j: int = (i + 1) % loop.size()
				# laço segue a orientação das faces (a borda vai a -> b): o quad fica a, b, b', a' invertido
				ef.append(prev_ring[i])
				ef.append(ring[i])
				ef.append(ring[j])
				ef.append(prev_ring[i])
				ef.append(ring[j])
				ef.append(prev_ring[j])
			rec["extra_faces"] = ef
			prev_ring = ring


## Costuras em relevo (cordão triangular) ao longo de curvas de nível de campos auxiliares na peça.
static func _add_seams(rec: Dictionary, ctx: Dictionary) -> void:
	var piece: String = rec["piece"]
	var attrs: Array = rec["attrs"]
	var fields: Array = []
	if piece.begins_with("shirt"):
		# laterais (volta = 0,25/0,75 no tronco), cava (braço/tronco) e ombro
		fields.append(func(a: Array) -> float: return cos(TAU * float(a[4])) if float(a[2]) < -0.5 and float(a[0]) < 1.33 else NAN)
		fields.append(func(a: Array) -> float: return float(a[2]) + 0.45)
	elif piece == "shorts" or piece == "pants":
		fields.append(func(a: Array) -> float: return cos(TAU * float(a[4])) if float(a[3]) > 0.04 and sin(TAU * float(a[4])) > -0.3 else NAN)
		fields.append(func(a: Array) -> float: return float(a[0]) - (WAIST_Y - 0.035) if float(a[3]) < 0.05 else NAN)
	if fields.is_empty():
		return
	var faces: PackedInt32Array = rec["faces"]
	for fld: Callable in fields:
		var val := PackedFloat32Array()
		val.resize(attrs.size())
		for k: int in attrs.size():
			val[k] = fld.call(attrs[k])
		# segmentos por triângulo
		var seg_pts: Dictionary = {}
		var adj: Dictionary = {}
		for i: int in range(0, faces.size(), 3):
			var pts: Array = []
			for k: int in 3:
				var a: int = faces[i + k]
				var b: int = faces[i + (k + 1) % 3]
				var va: float = val[a]
				var vb: float = val[b]
				if is_nan(va) or is_nan(vb):
					continue
				if (va >= 0.0) != (vb >= 0.0):
					var key: int = CgPoly.ekey(a, b)
					if not seg_pts.has(key):
						var lo: int = mini(a, b)
						var hi: int = maxi(a, b)
						var t: float = clampf(val[lo] / (val[lo] - val[hi]), 0.0, 1.0)
						seg_pts[key] = [lo, hi, t]
					pts.append(key)
			if pts.size() == 2:
				if not adj.has(pts[0]):
					adj[pts[0]] = []
				if not adj.has(pts[1]):
					adj[pts[1]] = []
				adj[pts[0]].append(pts[1])
				adj[pts[1]].append(pts[0])
		# encadeia em polilinhas
		var used: Dictionary = {}
		for s: Variant in adj:
			if used.has(s) or (adj[s] as Array).size() != 1:
				continue
			var chain: Array = [s]
			used[s] = true
			var c: Variant = s
			while true:
				var nx: Variant = null
				for o: Variant in adj[c]:
					if not used.has(o):
						nx = o
						break
				if nx == null:
					break
				used[nx] = true
				chain.append(nx)
				c = nx
			_seam_tube(rec, chain, seg_pts)
		for s: Variant in adj:
			if used.has(s):
				continue
			# laço fechado
			var chain2: Array = [s]
			used[s] = true
			var c2: Variant = s
			while true:
				var nx2: Variant = null
				for o: Variant in adj[c2]:
					if not used.has(o):
						nx2 = o
						break
				if nx2 == null:
					break
				used[nx2] = true
				chain2.append(nx2)
				c2 = nx2
			chain2.append(s)
			_seam_tube(rec, chain2, seg_pts)


static func _seam_tube(rec: Dictionary, chain: Array, seg_pts: Dictionary) -> void:
	if chain.size() < 3:
		return
	var sp: Array = rec["seam_pts"]
	var base: int = sp.size()
	for key: Variant in chain:
		sp.append(seg_pts[key])
	var G: int = (rec["gv"] as Array).size()
	var extra: Array = rec["extra"]
	var ef: PackedInt32Array = rec["extra_faces"]
	var ring_prev: Array = []
	for i: int in chain.size():
		var spi: int = base + i
		var pi_: int = base + maxi(i - 1, 0)
		var ni: int = base + mini(i + 1, chain.size() - 1)
		var ring: Array = []
		for prof: Array in [[0.0, 0.0017], [0.0011, 0.0003], [-0.0011, 0.0003]]:
			extra.append([-1 - spi, -1 - pi_, -1 - ni, prof[0], prof[1], 13.0])
			ring.append(G + extra.size() - 1)
		if not ring_prev.is_empty():
			for k: int in 3:
				var k2: int = (k + 1) % 3
				ef.append(ring_prev[k])
				ef.append(ring_prev[k2])
				ef.append(ring[k2])
				ef.append(ring_prev[k])
				ef.append(ring[k2])
				ef.append(ring[k])
		ring_prev = ring
	rec["extra_faces"] = ef


# ------------------------------------------------------------------------------------------ realização

## Posições da peça para uma execução do corpo (base ou blend shape).
static func realize(rec: Dictionary, ctx: Dictionary) -> PackedVector3Array:
	var pos: PackedVector3Array = ctx["pos"]
	var nrm: PackedVector3Array = ctx["nrm"]
	var gv: Array = rec["gv"]
	var d: PackedFloat32Array = rec["d"]
	var G: int = gv.size()
	var shell := PackedVector3Array()
	shell.resize(G)
	for k: int in G:
		var e: Array = gv[k]
		var a: int = e[0]
		var b: int = e[1]
		var t: float = e[2]
		var n: Vector3 = nrm[a].lerp(nrm[b], t).normalized()
		shell[k] = pos[a].lerp(pos[b], t) + n * d[k]
	var sn: PackedVector3Array = CgBuild.normals_of(shell, rec["faces"])
	var sp: Array = rec["seam_pts"]
	var spp := PackedVector3Array()
	var spn := PackedVector3Array()
	for s: Array in sp:
		spp.append(shell[int(s[0])].lerp(shell[int(s[1])], float(s[2])))
		spn.append(sn[int(s[0])].lerp(sn[int(s[1])], float(s[2])).normalized())
	var out := PackedVector3Array(shell)
	for x: Array in rec["extra"]:
		var anc: int = x[0]
		var p: Vector3
		var n: Vector3
		var tng: Vector3
		if anc >= 0:
			p = shell[anc]
			n = sn[anc]
			tng = shell[int(x[2])] - shell[int(x[1])]
			# o: no plano da superfície, para fora da peça (laço orientado pelas faces: n × tangente aponta para fora)
			var o: Vector3 = tng.cross(n).normalized()
			out.append(p + o * float(x[3]) + n * float(x[4]))
		else:
			var si: int = -1 - anc
			p = spp[si]
			n = spn[si]
			tng = spp[-1 - int(x[2])] - spp[-1 - int(x[1])]
			var bn: Vector3 = n.cross(tng).normalized()
			out.append(p + bn * float(x[3]) + n * float(x[4]))
	return out


static func _all_faces(rec: Dictionary) -> PackedInt32Array:
	var f: PackedInt32Array = (rec["faces"] as PackedInt32Array).duplicate()
	f.append_array(rec["extra_faces"])
	return f


## Arrays de superfície (formato Godot) da peça na execução base.
static func surface_arrays(rec: Dictionary, ctx: Dictionary) -> Array:
	var poly: CgPoly = ctx["poly"]
	var pos: PackedVector3Array = realize(rec, ctx)
	var tris: PackedInt32Array = _all_faces(rec)
	var nrm: PackedVector3Array = CgBuild.normals_of(pos, tris)
	var gv: Array = rec["gv"]
	var attrs: Array = rec["attrs"]
	var N: int = pos.size()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	bones.resize(N * 4)
	weights.resize(N * 4)
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cus := PackedFloat32Array()
	uv.resize(N)
	uv2.resize(N)
	cus.resize(N * 4)
	var src := PackedInt32Array()   # vértice da roupa que dá pesos/atributos a cada vértice
	src.resize(N)
	var G: int = gv.size()
	for k: int in G:
		src[k] = k
	var sp: Array = rec["seam_pts"]
	var regs := PackedFloat32Array()
	regs.resize(N)
	for k: int in G:
		regs[k] = float(attrs[k][7])
	var i: int = G
	for x: Array in rec["extra"]:
		var anc: int = x[0]
		src[i] = anc if anc >= 0 else int(sp[-1 - anc][0])
		regs[i] = float(x[5])
		i += 1
	for v: int in N:
		var k: int = src[v]
		var e: Array = gv[k]
		var a: int = e[0]
		var b: int = e[1]
		var t: float = e[2]
		var best: Array = []
		for bn: int in CgPoly.NB:
			var w: float = lerpf(poly.get_weight(a, bn), poly.get_weight(b, bn), t)
			if w > 0.0005:
				best.append([w, bn])
		best.sort_custom(func(x1: Array, y1: Array) -> bool: return x1[0] > y1[0])
		var tot: float = 0.0
		for q: int in mini(4, best.size()):
			tot += float(best[q][0])
		for q: int in 4:
			if q < best.size() and tot > 0.0:
				bones[v * 4 + q] = int(best[q][1])
				weights[v * 4 + q] = float(best[q][0]) / tot
			else:
				bones[v * 4 + q] = 0
				weights[v * 4 + q] = 0.0
		if best.is_empty():
			weights[v * 4] = 1.0
		var at: Array = attrs[k]
		uv[v] = Vector2(float(at[1]), float(at[0]))
		uv2[v] = Vector2(float(at[2]), float(at[3]))
		cus[v * 4] = regs[v]
		cus[v * 4 + 1] = float(at[4])
		cus[v * 4 + 2] = float(at[5])
		cus[v * 4 + 3] = float(at[6])
	var idx := PackedInt32Array()
	idx.resize(tris.size())
	for t2: int in range(0, tris.size(), 3):
		idx[t2] = tris[t2]
		idx[t2 + 1] = tris[t2 + 2]
		idx[t2 + 2] = tris[t2 + 1]
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = cus
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


## Gera a peça (ArrayMesh com os blend shapes do corpo) a partir das execuções {"": base, "young": ..., ...}.
static func piece_mesh(piece: String, runs: Dictionary, lod: int) -> ArrayMesh:
	var base_ctx: Dictionary = body_ctx(runs[""])
	var rec: Dictionary = recipe(piece, base_ctx, lod)
	var arr: Array = surface_arrays(rec, base_ctx)
	var pos0: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var shapes: Array = []
	for nm: String in CgAssets.BODY_SHAPES:
		mesh.add_blend_shape(nm)
		var pp: PackedVector3Array = realize(rec, body_ctx(runs[nm])) if runs.has(nm) else pos0
		shapes.append(CgAssets._shape_arrays(pp, pos0, idx, arr[Mesh.ARRAY_NORMAL]))
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, shapes, {}, CgBuild.SURFACE_FLAGS)
	mesh.resource_name = "%s_lod%d" % [piece, lod]
	return mesh
