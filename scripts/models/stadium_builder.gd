class_name StadiumBuilder
extends RefCounted
## Estádios procedurais. `StadiumBuilder.build(stadium_cfg, quality)` devolve um Node3D "Stadium" com:
##   Environment (WorldEnvironment + céu procedural), Sun (DirectionalLight3D via Settings.configure_light),
##   Pitch (PitchBuilder: gramado, linhas, bandeirinhas, gols GoalHome/GoalAway), Stands (arquibancadas),
##   Roof, Floodlights, Scoreboard(s) (Label3D no grupo "scoreboard_label"), Benches, AdBoards, Tunnel, Crowd.
## stadium_cfg: {type, name, capacity, time_of_day ("manha"|"dia"|"tarde"|"entardecer"|"noite"), weather,
##               home_colors:[hex,hex], away_colors:[hex,hex], crowd_density (0..1, multiplica o Settings)}
## quality: 0 baixo, 1 médio, 2 alto (segmentos, torcida e detalhes).
## Tipos: "arena_moderna", "estadio_classico", "estadio_pequeno", "varzea", "ct_treino".
## Orçamento: ≤ 150 mil triângulos sem a torcida (medido em tests/test_models.gd); torcida = 2 tri/pessoa.

const TYPES: Array[String] = ["arena_moderna", "estadio_classico", "estadio_pequeno", "varzea", "ct_treino"]
const HALF := Vector2(52.5, 34.0)

static var _ads_mat: ShaderMaterial


static func build(cfg: Dictionary = {}, quality: int = 1) -> Node3D:
	var type: String = str(cfg.get("type", "estadio_pequeno"))
	if not type in TYPES:
		type = "estadio_pequeno"
	var tod: String = str(cfg.get("time_of_day", "tarde"))
	var root := Node3D.new()
	root.name = "Stadium"
	root.set_meta("type", type)
	var env := WorldEnvironment.new()
	env.name = "Environment"
	env.environment = make_environment(tod, type != "varzea" and type != "ct_treino", str(cfg.get("weather", "limpo")))
	root.add_child(env)
	var sun: DirectionalLight3D = make_sun(tod)
	sun.name = "Sun"
	root.add_child(sun)
	var kind: String = "grama"
	if type == "varzea":
		kind = "varzea"
	elif type == "ct_treino":
		kind = "ct_treino"
	var pitch: Node3D = PitchBuilder.build({"kind": kind, "quality": quality})
	root.add_child(pitch)
	if type in ["arena_moderna", "estadio_classico", "estadio_pequeno"]:
		# entorno (asfalto/grama) para não aparecer o "chão" do céu atrás das arquibancadas
		var g := MeshUtil.new_data()
		MeshUtil.plane(g, Vector3(0, -0.05, 0), Vector2(700, 700), Color(0.3, 0.33, 0.28))
		root.add_child(_mesh_node("Surroundings", g, MaterialCache.vertex_color(1.0), false))
	var ctx := {"quality": quality, "seats": PackedVector3Array(), "facings": PackedVector3Array(),
		"home": cfg.get("home_colors", ["#c8102e", "#ffffff"]), "away": cfg.get("away_colors", ["#1f5fd1", "#ffffff"]),
		"night": tod == "noite",
		"fill": clampf(float(cfg.get("crowd_density", 1.0)) * clampf(float(cfg.get("capacity", 30000)) / 50000.0, 0.35, 1.0), 0.0, 0.95)}
	match type:
		"arena_moderna":
			_arena(root, ctx)
		"estadio_classico":
			_classic(root, ctx)
		"estadio_pequeno":
			_small(root, ctx)
		"varzea":
			_varzea(root, ctx)
		"ct_treino":
			_training(root, ctx)
	if type in ["arena_moderna", "estadio_classico", "estadio_pequeno"]:
		root.add_child(_benches())
		root.add_child(_ad_boards(type == "arena_moderna"))
	var seats: PackedVector3Array = ctx["seats"]
	if seats.size() > 0:
		var cap: float = clampf(float(cfg.get("capacity", 30000)) / 60000.0, 0.25, 1.0)
		var away_x: float = 40.0 if type != "varzea" else 1000.0
		var crowd: CrowdBuilder.Crowd = CrowdBuilder.build(seats, ctx["facings"], {
			"quality": quality, "density": float(cfg.get("crowd_density", 1.0)) * (cap if type != "varzea" else 1.0),
			"home_colors": ctx["home"], "away_colors": ctx["away"], "seed": hash(str(cfg.get("name", type))),
			"away_sector": func(p: Vector3) -> bool: return p.x > away_x})
		root.add_child(crowd)
	return root


# --------------------------------------------------------------------------------------------- ambiente

static func make_environment(tod: String = "tarde", stadium: bool = true, weather: String = "limpo") -> Environment:
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	match tod:
		"noite":
			sm.sky_top_color = Color(0.01, 0.015, 0.04)
			sm.sky_horizon_color = Color(0.07, 0.09, 0.15)
			sm.ground_horizon_color = Color(0.05, 0.06, 0.08)
			sm.ground_bottom_color = Color(0.01, 0.01, 0.02)
			sm.sun_angle_max = 1.0
		"entardecer":
			sm.sky_top_color = Color(0.22, 0.3, 0.55)
			sm.sky_horizon_color = Color(0.98, 0.62, 0.38)
			sm.ground_horizon_color = Color(0.5, 0.38, 0.3)
		"manha":
			sm.sky_top_color = Color(0.3, 0.52, 0.85)
			sm.sky_horizon_color = Color(0.78, 0.84, 0.9)
		_:
			sm.sky_top_color = Color(0.22, 0.45, 0.82)
			sm.sky_horizon_color = Color(0.66, 0.78, 0.9)
	if weather == "nublado" or weather == "chuva":
		sm.sky_top_color = sm.sky_top_color.lerp(Color(0.45, 0.47, 0.5), 0.7)
		sm.sky_horizon_color = sm.sky_horizon_color.lerp(Color(0.6, 0.62, 0.64), 0.7)
		sm.sky_cover_modulate = Color(0.7, 0.7, 0.72)
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if tod != "noite" else Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.42, 0.42) if tod != "noite" else Color(0.3, 0.32, 0.38)
	e.ambient_light_energy = 0.8 if tod != "noite" else 0.55
	e.ambient_light_sky_contribution = 0.45
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_white = 6.0
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	if Settings:
		Settings.configure_environment(e)
	return e


static func make_sun(tod: String = "tarde") -> DirectionalLight3D:
	var s := DirectionalLight3D.new()
	s.name = "Sun"
	match tod:
		"noite":
			# luz dos refletores: alta, branca e fria
			s.rotation = Vector3(deg_to_rad(-72), deg_to_rad(20), 0)
			s.light_color = Color(0.92, 0.95, 1.0)
			s.light_energy = 1.05
		"entardecer":
			s.rotation = Vector3(deg_to_rad(-16), deg_to_rad(-60), 0)
			s.light_color = Color(1.0, 0.72, 0.5)
			s.light_energy = 1.0
		"manha":
			s.rotation = Vector3(deg_to_rad(-35), deg_to_rad(50), 0)
			s.light_color = Color(1.0, 0.95, 0.88)
			s.light_energy = 1.1
		_:
			s.rotation = Vector3(deg_to_rad(-52), deg_to_rad(-35), 0)
			s.light_color = Color(1.0, 0.96, 0.9)
			s.light_energy = 1.2
	if Settings:
		Settings.configure_light(s)
	return s


## Texto do placar/telão (ex.: "CASA 1 x 0 VIS  37'").
static func set_scoreboard_text(stadium: Node, text: String) -> void:
	for n: Node in stadium.find_children("*", "Label3D", true, false):
		if n.is_in_group("scoreboard_label"):
			(n as Label3D).text = text


# --------------------------------------------------------------------------------------------- arquibancadas

## Perfil (distância para fora, altura) de uma arquibancada em degraus. Retorna {pts, treads:[[d0,d1,h]...]}.
static func _profile(rows: int, depth: float, rise: float, base: float, tiers: Array = []) -> Dictionary:
	var pts: Array[Vector2] = [Vector2(0, 0), Vector2(0, base)]
	var treads: Array = []
	var d: float = 0.0
	var h: float = base
	var tier_rows: Array = [[rows, depth, rise]] + tiers
	for ti: int in tier_rows.size():
		var tr: Array = tier_rows[ti]
		if ti > 0:
			# circulação entre os anéis
			d += 2.5
			pts.append(Vector2(d, h))
			h += 2.6
			pts.append(Vector2(d, h))
		for r: int in int(tr[0]):
			treads.append([d, d + float(tr[1]), h])
			d += float(tr[1])
			pts.append(Vector2(d, h))
			h += float(tr[2])
			pts.append(Vector2(d, h))
	pts.append(Vector2(d + 0.6, h))
	pts.append(Vector2(d + 0.6, h + 1.4))
	return {"pts": pts, "treads": treads, "back": d + 0.6, "top": h + 1.4}


## Extruda o perfil ao longo de um caminho (borda frontal no chão). `closed` = anel.
static func _extrude(d: MeshUtil.MeshData, path: Array, closed: bool, prof: Dictionary, ctx: Dictionary,
		seat_cols: Array, concrete: Color, outward_fn: Callable = Callable()) -> void:
	var pts: Array = prof["pts"]
	var n: int = path.size()
	var outs: Array[Vector3] = []
	for i: int in n:
		var p: Vector3 = path[i]
		var tg: Vector3
		if closed:
			tg = (path[(i + 1) % n] as Vector3) - (path[(i - 1 + n) % n] as Vector3)
		elif i == 0:
			tg = (path[1] as Vector3) - p
		elif i == n - 1:
			tg = p - (path[i - 1] as Vector3)
		else:
			tg = (path[i + 1] as Vector3) - (path[i - 1] as Vector3)
		var o := Vector3(tg.z, 0, -tg.x).normalized()
		if outward_fn.is_valid():
			o = outward_fn.call(p)
		elif o.dot(Vector3(p.x, 0, p.z)) < 0.0:
			o = -o
		outs.append(o)
	var grid: Array = []
	for i: int in n:
		var row: Array = []
		for k: int in pts.size():
			var pr: Vector2 = pts[k]
			var c: Color = concrete
			# degraus (pisos) com a cor dos assentos
			if k > 1 and k < pts.size() - 2 and k % 2 == 0:
				var band: int = int(float(k) / 2.0)
				c = Color(str(seat_cols[(band / 6) % seat_cols.size()])).darkened(0.12)
				c.a = 0.0
			row.append(d.add_vertex((path[i] as Vector3) + outs[i] * pr.x + Vector3.UP * pr.y, c))
		grid.append(row)
	var segs: int = n if closed else n - 1
	for i: int in segs:
		var i2: int = (i + 1) % n
		for k: int in pts.size() - 1:
			var a: int = grid[i][k]
			var b: int = grid[i2][k]
			var c2: int = grid[i2][k + 1]
			var e: int = grid[i][k + 1]
			var nrm: Vector3 = (d.verts[b] - d.verts[a]).cross(d.verts[e] - d.verts[a])
			var want: Vector3 = (-outs[i] + Vector3.UP)
			if nrm.dot(want) >= 0.0:
				d.quad(a, b, c2, e)
			else:
				d.quad(a, e, c2, b)
	# fachada traseira (do topo até o chão)
	var back: float = prof["back"]
	var top: float = prof["top"]
	var fb: Array = []
	for i: int in n:
		var p: Vector3 = (path[i] as Vector3) + outs[i] * back
		fb.append([d.add_vertex(p, concrete.darkened(0.25)), d.add_vertex(p + Vector3.UP * top, concrete.darkened(0.1))])
	for i: int in segs:
		var i2: int = (i + 1) % n
		var a: int = fb[i][0]
		var b: int = fb[i2][0]
		var nrm: Vector3 = (d.verts[b] - d.verts[a]).cross(d.verts[fb[i][1]] - d.verts[a])
		if nrm.dot(outs[i]) >= 0.0:
			d.quad(a, b, fb[i2][1], fb[i][1])
		else:
			d.quad(a, fb[i][1], fb[i2][1], b)
	if not closed:
		for end: int in [0, n - 1]:
			_cap(d, path[end], outs[end], pts, back, concrete.darkened(0.15), end == 0, path[1 if end == 0 else n - 2])
	# assentos para a torcida
	var seats: PackedVector3Array = ctx["seats"]
	var facings: PackedVector3Array = ctx["facings"]
	for tr: Array in prof["treads"]:
		var dm: float = (float(tr[0]) + float(tr[1])) * 0.5
		for i: int in segs:
			var i2: int = (i + 1) % n
			var p0: Vector3 = (path[i] as Vector3) + outs[i] * dm
			var p1: Vector3 = (path[i2] as Vector3) + outs[i2] * dm
			var cnt: int = maxi(1, int(p0.distance_to(p1) / 0.6))
			for s: int in cnt:
				var t: float = (float(s) + 0.5) / float(cnt)
				var sp: Vector3 = p0.lerp(p1, t) + Vector3.UP * float(tr[2])
				seats.append(sp)
				facings.append(-(outs[i].lerp(outs[i2], t)).normalized())


static func _cap(d: MeshUtil.MeshData, p: Vector3, o: Vector3, pts: Array, back: float, col: Color, first: bool, other: Vector3) -> void:
	var anchor: int = d.add_vertex(p + o * back, col)
	var idx: Array[int] = []
	for pr: Vector2 in pts:
		idx.append(d.add_vertex(p + o * pr.x + Vector3.UP * pr.y, col))
	var want: Vector3 = (p - other).normalized()
	for k: int in idx.size() - 1:
		var a: int = anchor
		var b: int = idx[k]
		var c: int = idx[k + 1]
		var nrm: Vector3 = (d.verts[b] - d.verts[a]).cross(d.verts[c] - d.verts[a])
		if nrm.length_squared() < 1e-8:
			continue
		if nrm.dot(want) >= 0.0:
			d.tri(a, b, c)
		else:
			d.tri(a, c, b)


static func _rounded_rect(hx: float, hz: float, r: float, seg: int) -> Array:
	var out: Array = []
	var corners: Array = [Vector2(hx - r, hz - r), Vector2(-(hx - r), hz - r), Vector2(-(hx - r), -(hz - r)), Vector2(hx - r, -(hz - r))]
	var starts: Array[float] = [0.0, PI * 0.5, PI, PI * 1.5]
	for c: int in 4:
		var cc: Vector2 = corners[c]
		for s: int in seg + 1:
			var ang: float = starts[c] + PI * 0.5 * float(s) / float(seg)
			out.append(Vector3(cc.x + cos(ang) * r, 0, cc.y + sin(ang) * r))
	# subdivide as retas longas para os assentos/iluminação
	var fine: Array = []
	for i: int in out.size():
		var a: Vector3 = out[i]
		var b: Vector3 = out[(i + 1) % out.size()]
		fine.append(a)
		var L: float = a.distance_to(b)
		if L > 20.0:
			var k: int = int(L / 18.0)
			for j: int in range(1, k + 1):
				fine.append(a.lerp(b, float(j) / float(k + 1)))
	return fine


static func _mesh_node(name: String, d: MeshUtil.MeshData, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = d.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _arena(root: Node3D, ctx: Dictionary) -> void:
	var q: int = ctx["quality"]
	var d := MeshUtil.new_data()
	var path: Array = _rounded_rect(HALF.x + 8.0, HALF.y + 7.0, 16.0, [3, 5, 7][q])
	var prof: Dictionary = _profile(20, 0.85, 0.45, 1.4, [[16, 0.85, 0.6]])
	var seat_cols: Array = [ctx["home"][0], "#2a2d33", ctx["home"][0], "#3a3d44"]
	_extrude(d, path, true, prof, ctx, seat_cols, Color(0.62, 0.63, 0.66))
	root.add_child(_mesh_node("Stands", d, stands_material(ctx)))
	# cobertura em anel + faixa de refletores na borda interna
	var roof := MeshUtil.new_data()
	var lights := MeshUtil.new_data()
	var back: float = prof["back"]
	var top: float = prof["top"]
	var rp: Array = []
	for p: Vector3 in path:
		var o: Vector3 = _outward_rr(p, HALF.x + 8.0, HALF.y + 7.0, 16.0)
		var outer: Vector3 = p + o * (back + 1.0) + Vector3.UP * (top + 4.0)
		var inner: Vector3 = p + o * 2.0 + Vector3.UP * (top + 9.0)
		rp.append([roof.add_vertex(outer, Color(0.85, 0.86, 0.88)), roof.add_vertex(inner, Color(0.92, 0.93, 0.95)), o, inner])
	for i: int in rp.size():
		var j: int = (i + 1) % rp.size()
		roof.quad(rp[i][0], rp[j][0], rp[j][1], rp[i][1])
		var a: Vector3 = rp[i][3]
		var b: Vector3 = rp[j][3]
		MeshUtil.quad4(lights, a + Vector3.DOWN * 0.8, b + Vector3.DOWN * 0.8, b, a, Color.WHITE)
	var rmat: StandardMaterial3D = MaterialCache.from_params({"color": Color.WHITE, "vertex_color": true, "double_sided": true, "roughness": 0.6})
	root.add_child(_mesh_node("Roof", roof, rmat))
	var lmat: Material = MaterialCache.emissive(Color(1.0, 0.98, 0.9), 4.0 if ctx["night"] else 1.2)
	root.add_child(_mesh_node("Floodlights", lights, lmat, false))
	# colunas da cobertura (fachada) — anel externo
	var cols := MeshUtil.new_data()
	for i: int in range(0, path.size(), 2):
		var p: Vector3 = path[i]
		var o: Vector3 = _outward_rr(p, HALF.x + 8.0, HALF.y + 7.0, 16.0)
		var base: Vector3 = p + o * (back + 1.5)
		MeshUtil.cylinder(cols, base, base + Vector3.UP * (top + 4.0), 0.35, 0.3, 6, Color(0.9, 0.9, 0.92), false)
	root.add_child(_mesh_node("RoofColumns", cols, MaterialCache.vertex_color(0.5)))
	# telões nos fundos
	for s: float in [-1.0, 1.0]:
		root.add_child(_screen(Vector3(s * (HALF.x + 18.0), 22.0, 0), Vector3(-s, 0, 0), Vector2(16, 8), "telão"))
	root.add_child(_tunnel(Vector3(0, 0, -(HALF.y + 7.0)), true))


static func _outward_rr(p: Vector3, hx: float, hz: float, r: float) -> Vector3:
	var cx: float = clampf(p.x, -(hx - r), hx - r)
	var cz: float = clampf(p.z, -(hz - r), hz - r)
	var o := Vector3(p.x - cx, 0, p.z - cz)
	if o.length_squared() < 0.01:
		o = Vector3(signf(p.x), 0, 0) if absf(p.x) / hx > absf(p.z) / hz else Vector3(0, 0, signf(p.z))
	return o.normalized()


static func _classic(root: Node3D, ctx: Dictionary) -> void:
	var d := MeshUtil.new_data()
	var conc := Color(0.6, 0.58, 0.55)
	var seat_side: Array = [ctx["home"][0], ctx["home"][1 % ctx["home"].size()]]
	# laterais (longas) e fundos (curtos), separados nos cantos
	var side_prof: Dictionary = _profile(26, 0.8, 0.42, 1.2)
	var end_prof: Dictionary = _profile(20, 0.8, 0.48, 1.2)
	for s: float in [-1.0, 1.0]:
		var z: float = s * (HALF.y + 6.5)
		var path: Array = []
		for i: int in 7:
			path.append(Vector3(lerpf(-48.0, 48.0, float(i) / 6.0), 0, z))
		_extrude(d, path, false, side_prof, ctx, seat_side, conc, func(_p: Vector3) -> Vector3: return Vector3(0, 0, s))
		var x: float = s * (HALF.x + 7.5)
		var pe: Array = []
		for i: int in 5:
			pe.append(Vector3(x, 0, lerpf(-28.0, 28.0, float(i) / 4.0)))
		_extrude(d, pe, false, end_prof, ctx, ["#5a5f66", seat_side[0]], conc, func(_p: Vector3) -> Vector3: return Vector3(s, 0, 0))
	root.add_child(_mesh_node("Stands", d, stands_material(ctx)))
	# cobertura só nas laterais (com pilares)
	var roof := MeshUtil.new_data()
	var back: float = side_prof["back"]
	var top: float = side_prof["top"]
	for s: float in [-1.0, 1.0]:
		var z0: float = s * (HALF.y + 6.5 + back)
		var z1: float = s * (HALF.y + 6.5 + 4.0)
		var y0: float = top + 3.0
		var y1: float = top + 5.0
		var a := Vector3(-48, y0, z0)
		var b := Vector3(48, y0, z0)
		var c := Vector3(48, y1, z1)
		var e := Vector3(-48, y1, z1)
		MeshUtil.quad4(roof, a, b, c, e, Color(0.7, 0.72, 0.75))
		MeshUtil.quad4(roof, e, c, b, a, Color(0.55, 0.56, 0.6))
		for i: int in 7:
			var x: float = lerpf(-46.0, 46.0, float(i) / 6.0)
			MeshUtil.cylinder(roof, Vector3(x, 0, z0), Vector3(x, y0, z0), 0.3, 0.3, 6, Color(0.5, 0.5, 0.52), false)
	root.add_child(_mesh_node("Roof", roof, MaterialCache.vertex_color(0.7)))
	# quatro torres de refletores nos cantos
	root.add_child(_light_towers([Vector3(-68, 0, -52), Vector3(68, 0, -52), Vector3(-68, 0, 52), Vector3(68, 0, 52)], 42.0, ctx))
	root.add_child(_screen(Vector3(HALF.x + 7.5 + end_prof["back"] + 2.0, end_prof["top"] + 6.0, 0), Vector3(-1, 0, 0), Vector2(12, 5), "placar"))
	root.add_child(_tunnel(Vector3(0, 0, -(HALF.y + 6.5)), false))


static func _small(root: Node3D, ctx: Dictionary) -> void:
	var d := MeshUtil.new_data()
	var conc := Color(0.66, 0.64, 0.6)
	var cols: Array = [ctx["home"][0], ctx["home"][1 % ctx["home"].size()]]
	var main_prof: Dictionary = _profile(12, 0.8, 0.4, 1.0)
	var opp_prof: Dictionary = _profile(7, 0.8, 0.4, 0.8)
	var path: Array = []
	for i: int in 5:
		path.append(Vector3(lerpf(-36.0, 36.0, float(i) / 4.0), 0, -(HALF.y + 5.5)))
	_extrude(d, path, false, main_prof, ctx, cols, conc, func(_p: Vector3) -> Vector3: return Vector3(0, 0, -1))
	var path2: Array = []
	for i: int in 5:
		path2.append(Vector3(lerpf(-30.0, 30.0, float(i) / 4.0), 0, HALF.y + 5.5))
	_extrude(d, path2, false, opp_prof, ctx, ["#6a6f76", cols[0]], conc, func(_p: Vector3) -> Vector3: return Vector3(0, 0, 1))
	root.add_child(_mesh_node("Stands", d, stands_material(ctx)))
	# cobertura pequena sobre a tribuna principal
	var roof := MeshUtil.new_data()
	var back: float = main_prof["back"]
	var top: float = main_prof["top"]
	var z0: float = -(HALF.y + 5.5 + back)
	var z1: float = -(HALF.y + 5.5 + 3.0)
	MeshUtil.quad4(roof, Vector3(-20, top + 2.6, z0), Vector3(20, top + 2.6, z0), Vector3(20, top + 3.4, z1), Vector3(-20, top + 3.4, z1), Color(0.75, 0.2, 0.15))
	MeshUtil.quad4(roof, Vector3(-20, top + 3.4, z1), Vector3(20, top + 3.4, z1), Vector3(20, top + 2.6, z0), Vector3(-20, top + 2.6, z0), Color(0.5, 0.5, 0.5))
	for i: int in 5:
		var x: float = lerpf(-19.0, 19.0, float(i) / 4.0)
		MeshUtil.cylinder(roof, Vector3(x, 0, z0), Vector3(x, top + 2.6, z0), 0.2, 0.2, 6, Color(0.45, 0.45, 0.47), false)
	# alambrado nos fundos
	for s: float in [-1.0, 1.0]:
		for i: int in 12:
			var z: float = lerpf(-34.0, 34.0, float(i) / 11.0)
			MeshUtil.cylinder(roof, Vector3(s * (HALF.x + 7.0), 0, z), Vector3(s * (HALF.x + 7.0), 3.0, z), 0.05, 0.05, 5, Color(0.4, 0.42, 0.45), false)
	root.add_child(_mesh_node("Roof", roof, MaterialCache.from_params({"color": Color.WHITE, "vertex_color": true, "double_sided": true})))
	var fence := MeshUtil.new_data()
	for s: float in [-1.0, 1.0]:
		var x: float = s * (HALF.x + 7.0)
		MeshUtil.quad4(fence, Vector3(x, 0, -34), Vector3(x, 0, 34), Vector3(x, 3, 34), Vector3(x, 3, -34), Color(0.55, 0.6, 0.6, 0.35))
	var fm := _mesh_node("Fence", fence, MaterialCache.transparent(Color(0.55, 0.6, 0.62, 0.3)), false)
	root.add_child(fm)
	var poles: Array = []
	for sx: float in [-1.0, 0.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			poles.append(Vector3(sx * 45.0, 0, sz * (HALF.y + (14.0 if sz < 0 else 11.0))))
	root.add_child(_light_towers(poles, 24.0, ctx, 0.55))
	root.add_child(_screen(Vector3(-(HALF.x + 9.0), 7.0, 0), Vector3(1, 0, 0), Vector2(7, 3), "placar"))
	root.add_child(_tunnel(Vector3(0, 0, -(HALF.y + 5.5)), false))


static func _varzea(root: Node3D, ctx: Dictionary) -> void:
	var d := MeshUtil.new_data(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	# chão em volta (terra/grama alta) e casinhas de bairro ao fundo
	MeshUtil.plane(d, Vector3(0, -0.02, 0), Vector2(600, 600), Color(0.42, 0.36, 0.24))
	var wall_cols: Array[Color] = [Color(0.85, 0.75, 0.55), Color(0.75, 0.45, 0.35), Color(0.6, 0.7, 0.75),
		Color(0.9, 0.88, 0.8), Color(0.7, 0.6, 0.45), Color(0.55, 0.65, 0.5)]
	for i: int in 26:
		var side: int = i % 4
		var t: float = rng.randf_range(-1.0, 1.0)
		var p: Vector3
		match side:
			0:
				p = Vector3(t * 55.0, 0, -(34.0 + rng.randf_range(8, 16)))
			1:
				p = Vector3(t * 55.0, 0, 34.0 + rng.randf_range(8, 16))
			2:
				p = Vector3(-(46.0 + rng.randf_range(4, 12)), 0, t * 30.0)
			_:
				p = Vector3(46.0 + rng.randf_range(4, 12), 0, t * 30.0)
		var w: float = rng.randf_range(4, 8)
		var h: float = rng.randf_range(2.8, 6.5)
		var dd: float = rng.randf_range(4, 7)
		var c: Color = wall_cols[rng.randi_range(0, wall_cols.size() - 1)]
		MeshUtil.box(d, p + Vector3(0, h * 0.5, 0), Vector3(w * 0.5, h * 0.5, dd * 0.5), c, Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)))
		MeshUtil.box(d, p + Vector3(0, h + 0.25, 0), Vector3(w * 0.55, 0.25, dd * 0.55), Color(0.55, 0.25, 0.18))
		# janela
		MeshUtil.box(d, p + Vector3(0, h * 0.55, -dd * 0.5 - 0.02), Vector3(0.6, 0.5, 0.02), Color(0.15, 0.2, 0.25))
	# árvores
	for i: int in 14:
		var a: float = rng.randf() * TAU
		var p := Vector3(cos(a) * rng.randf_range(38, 48), 0, sin(a) * rng.randf_range(26, 32))
		MeshUtil.cylinder(d, p, p + Vector3(0, 2.4, 0), 0.22, 0.16, 5, Color(0.36, 0.25, 0.15), false)
		MeshUtil.sphere(d, p + Vector3(0, 3.6, 0), Vector3(1.8, 1.6, 1.8) * rng.randf_range(0.8, 1.3), 6, 4, Color(0.2, 0.42, 0.18).darkened(rng.randf() * 0.3))
	# alambrado baixo de madeira/arame
	for i: int in 24:
		var x: float = lerpf(-38.0, 38.0, float(i) / 23.0)
		for s: float in [-1.0, 1.0]:
			MeshUtil.cylinder(d, Vector3(x, 0, s * 25.0), Vector3(x, 1.3, s * 25.0), 0.06, 0.05, 4, Color(0.45, 0.33, 0.2), false)
	for s: float in [-1.0, 1.0]:
		MeshUtil.box(d, Vector3(0, 1.1, s * 25.0), Vector3(38, 0.04, 0.03), Color(0.45, 0.33, 0.2))
		MeshUtil.box(d, Vector3(0, 0.6, s * 25.0), Vector3(38, 0.04, 0.03), Color(0.45, 0.33, 0.2))
	# banco de madeira
	MeshUtil.box(d, Vector3(-8, 0.45, -27), Vector3(2.0, 0.05, 0.25), Color(0.5, 0.35, 0.2))
	for x: float in [-9.6, -6.4]:
		MeshUtil.box(d, Vector3(x, 0.22, -27), Vector3(0.06, 0.22, 0.2), Color(0.4, 0.28, 0.16))
	root.add_child(_mesh_node("Neighborhood", d, MaterialCache.vertex_color(0.95)))
	# torcida em pé: algumas pessoas na beira do campo
	var seats: PackedVector3Array = ctx["seats"]
	var facings: PackedVector3Array = ctx["facings"]
	for i: int in 70:
		var x: float = rng.randf_range(-36, 36)
		var s: float = -1.0 if i % 3 != 0 else 1.0
		var p := Vector3(x, 0, s * rng.randf_range(23.2, 24.6))
		seats.append(p)
		facings.append(Vector3(0, 0, -s))
	ctx["home"] = ["#e8e8e8", "#2d4a8a", "#c83a2a", "#f2c200"]


static func _training(root: Node3D, ctx: Dictionary) -> void:
	var d := MeshUtil.new_data(true)
	MeshUtil.plane(d, Vector3(0, -0.02, 0), Vector2(600, 600), Color(0.24, 0.42, 0.2))
	# prédio do CT (vestiários) e cobertura
	MeshUtil.box(d, Vector3(0, 3.0, -(HALF.y + 22.0)), Vector3(22, 3.0, 6), Color(0.88, 0.88, 0.86))
	MeshUtil.box(d, Vector3(0, 6.3, -(HALF.y + 22.0)), Vector3(23, 0.3, 7), Color(0.25, 0.3, 0.38))
	for i: int in 10:
		var x: float = -18.0 + i * 4.0
		MeshUtil.box(d, Vector3(x, 3.5, -(HALF.y + 15.95)), Vector3(1.2, 0.9, 0.05), Color(0.2, 0.3, 0.42))
	MeshUtil.box(d, Vector3(0, 1.3, -(HALF.y + 15.95)), Vector3(1.6, 1.3, 0.05), Color(0.3, 0.2, 0.12))
	# pequena arquibancada de metal (familiares/imprensa)
	var path: Array = [Vector3(-12, 0, -(HALF.y + 6.0)), Vector3(12, 0, -(HALF.y + 6.0))]
	var prof: Dictionary = _profile(4, 0.8, 0.4, 0.5)
	_extrude(d, path, false, prof, ctx, ["#9aa0a8"], Color(0.6, 0.62, 0.66), func(_p: Vector3) -> Vector3: return Vector3(0, 0, -1))
	# alambrado verde em volta
	for s: float in [-1.0, 1.0]:
		for i: int in 16:
			var x: float = lerpf(-62.0, 62.0, float(i) / 15.0)
			MeshUtil.cylinder(d, Vector3(x, 0, s * (HALF.y + 12.0)), Vector3(x, 4.0, s * (HALF.y + 12.0)), 0.05, 0.05, 4, Color(0.2, 0.35, 0.22), false)
	root.add_child(_mesh_node("TrainingCenter", d, MaterialCache.vertex_color(0.9)))
	var fence := MeshUtil.new_data()
	for s: float in [-1.0, 1.0]:
		var z: float = s * (HALF.y + 12.0)
		MeshUtil.quad4(fence, Vector3(-62, 0, z), Vector3(62, 0, z), Vector3(62, 4, z), Vector3(-62, 4, z), Color.WHITE)
	root.add_child(_mesh_node("Fence", fence, MaterialCache.transparent(Color(0.15, 0.35, 0.18, 0.35)), false))
	root.add_child(_light_towers([Vector3(-40, 0, -48), Vector3(40, 0, -48), Vector3(-40, 0, 48), Vector3(40, 0, 48)], 18.0, ctx, 0.45))
	root.add_child(_benches())
	ctx["seats"] = PackedVector3Array()
	ctx["facings"] = PackedVector3Array()


## Material das arquibancadas com torcida pintada (cores do mandante/visitante, ocupação).
static func stands_material(ctx: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/models/shaders/stands.gdshader")
	var h: Array = ctx["home"]
	var a: Array = ctx["away"]
	m.set_shader_parameter("home_a", Color(str(h[0])))
	m.set_shader_parameter("home_b", Color(str(h[1 % h.size()])))
	m.set_shader_parameter("away_a", Color(str(a[0])))
	m.set_shader_parameter("fill", float(ctx.get("fill", 0.75)))
	return m


# --------------------------------------------------------------------------------------------- detalhes

static func _light_towers(positions: Array, height: float, ctx: Dictionary, scale: float = 1.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Floodlights"
	var d := MeshUtil.new_data()
	var e := MeshUtil.new_data()
	for p: Vector3 in positions:
		var to_center := Vector3(-p.x, 0, -p.z).normalized()
		MeshUtil.cylinder(d, p, p + Vector3.UP * height, 0.9 * scale, 0.45 * scale, 6, Color(0.55, 0.56, 0.58), false)
		var head: Vector3 = p + Vector3.UP * (height + 2.5 * scale)
		var right: Vector3 = to_center.cross(Vector3.UP).normalized()
		var w: float = 4.0 * scale
		var h: float = 2.8 * scale
		var tilt: Vector3 = (to_center * 0.5 + Vector3.DOWN * 0.35).normalized() * 0.3
		MeshUtil.box(d, head - to_center * 0.3, Vector3(w + 0.2, h + 0.2, 0.25), Color(0.3, 0.3, 0.32),
			Basis.looking_at(to_center, Vector3.UP))
		# painel de lâmpadas (emissivo) voltado para o campo
		var c0: Vector3 = head + tilt
		MeshUtil.quad4(e, c0 - right * w + Vector3.DOWN * h, c0 + right * w + Vector3.DOWN * h, c0 + right * w + Vector3.UP * h,
			c0 - right * w + Vector3.UP * h, Color.WHITE)
	n.add_child(_mesh_node("Towers", d, MaterialCache.vertex_color(0.6)))
	var lit: Material = MaterialCache.emissive(Color(1.0, 0.98, 0.92), 5.0 if ctx.get("night", false) else 0.8)
	var em: MeshInstance3D = _mesh_node("Lamps", e, lit, false)
	n.add_child(em)
	return n


static func _screen(pos: Vector3, facing: Vector3, size: Vector2, kind: String) -> Node3D:
	var n := Node3D.new()
	n.name = "Scoreboard"
	n.position = pos
	n.basis = Basis.looking_at(-facing, Vector3.UP)
	var d := MeshUtil.new_data()
	MeshUtil.box(d, Vector3(0, 0, 0.35), Vector3(size.x * 0.5 + 0.4, size.y * 0.5 + 0.4, 0.3), Color(0.12, 0.12, 0.14))
	if kind == "placar":
		MeshUtil.cylinder(d, Vector3(-size.x * 0.3, -size.y * 0.5, 0.4), Vector3(-size.x * 0.3, -pos.y, 0.4), 0.3, 0.3, 6, Color(0.3, 0.3, 0.32))
		MeshUtil.cylinder(d, Vector3(size.x * 0.3, -size.y * 0.5, 0.4), Vector3(size.x * 0.3, -pos.y, 0.4), 0.3, 0.3, 6, Color(0.3, 0.3, 0.32))
	n.add_child(_mesh_node("Frame", d, MaterialCache.vertex_color(0.7)))
	var sd := MeshUtil.new_data()
	MeshUtil.quad4(sd, Vector3(-size.x * 0.5, -size.y * 0.5, 0.0), Vector3(size.x * 0.5, -size.y * 0.5, 0.0),
		Vector3(size.x * 0.5, size.y * 0.5, 0.0), Vector3(-size.x * 0.5, size.y * 0.5, 0.0), Color.WHITE)
	# a face do quad aponta para -Z local (= para o campo)
	var scr: MeshInstance3D = _mesh_node("Screen", sd, MaterialCache.emissive(Color(0.05, 0.12, 0.28), 1.2), false)
	scr.rotation.y = PI
	n.add_child(scr)
	var l := Label3D.new()
	l.name = "ScoreText"
	l.text = "RUMO AO ESTRELATO" if kind == "telão" else "CASA 0 x 0 VISITANTE"
	l.font_size = 128
	l.pixel_size = size.y * 0.0018
	l.outline_size = 0
	l.modulate = Color(1.0, 0.85, 0.3)
	l.position = Vector3(0, 0, -0.05)
	l.rotation.y = PI
	l.add_to_group("scoreboard_label")
	n.add_child(l)
	return n


static func _benches() -> Node3D:
	var n := Node3D.new()
	n.name = "Benches"
	var d := MeshUtil.new_data()
	var glass := MeshUtil.new_data()
	for s: float in [-1.0, 1.0]:
		var c := Vector3(s * 9.0, 0, -(HALF.y + 3.6))
		MeshUtil.box(d, c + Vector3(0, 0.05, 0.6), Vector3(3.2, 0.05, 0.8), Color(0.35, 0.36, 0.4))
		# parede do fundo e encostos ATRÁS dos reservas (eles sentam olhando para o campo, +Z) — ajuste do Agente 6:
		# antes a parede ficava entre o banco e o campo e a visão do banco (user_on_bench) via só a parede.
		MeshUtil.box(d, c + Vector3(0, 1.1, 0.3), Vector3(3.2, 1.1, 0.05), Color(0.2, 0.22, 0.26))
		for k: int in 9:
			var x: float = -2.8 + k * 0.7
			MeshUtil.box(d, c + Vector3(x, 0.45, 0.95), Vector3(0.28, 0.05, 0.25), Color(0.75, 0.1, 0.12) if s < 0 else Color(0.1, 0.25, 0.7))
			MeshUtil.box(d, c + Vector3(x, 0.8, 0.72), Vector3(0.28, 0.32, 0.05), Color(0.75, 0.1, 0.12) if s < 0 else Color(0.1, 0.25, 0.7))
		for x: float in [-3.15, 3.15]:
			MeshUtil.box(d, c + Vector3(x, 1.1, 0.85), Vector3(0.05, 1.1, 0.55), Color(0.3, 0.3, 0.33))
		MeshUtil.quad4(glass, c + Vector3(-3.2, 2.2, 0.3), c + Vector3(3.2, 2.2, 0.3), c + Vector3(3.2, 2.0, 1.9), c + Vector3(-3.2, 2.0, 1.9), Color.WHITE)
	n.add_child(_mesh_node("Dugouts", d, MaterialCache.vertex_color(0.7)))
	n.add_child(_mesh_node("DugoutRoof", glass, MaterialCache.transparent(Color(0.7, 0.85, 0.95, 0.35)), false))
	return n


static func ads_material(led: bool) -> ShaderMaterial:
	if _ads_mat == null:
		_ads_mat = ShaderMaterial.new()
		_ads_mat.shader = preload("res://scripts/models/shaders/ads.gdshader")
	var m: ShaderMaterial = _ads_mat if not led else _ads_mat.duplicate() as ShaderMaterial
	m.set_shader_parameter("scroll", 0.6 if led else 0.0)
	return m


static func _ad_boards(led: bool) -> MeshInstance3D:
	var d := MeshUtil.new_data()
	var h: float = 0.95
	var segs: Array = []
	for s: float in [-1.0, 1.0]:
		segs.append([Vector3(-50, 0, s * (HALF.y + 3.0)), Vector3(50, 0, s * (HALF.y + 3.0)), Vector3(0, 0, -s)])
		segs.append([Vector3(s * (HALF.x + 4.0), 0, -30), Vector3(s * (HALF.x + 4.0), 0, -6), Vector3(-s, 0, 0)])
		segs.append([Vector3(s * (HALF.x + 4.0), 0, 6), Vector3(s * (HALF.x + 4.0), 0, 30), Vector3(-s, 0, 0)])
	var u0: float = 0.0
	for sg: Array in segs:
		var a: Vector3 = sg[0]
		var b: Vector3 = sg[1]
		var f: Vector3 = sg[2]
		var L: float = a.distance_to(b)
		var i: int = d.verts.size()
		d.add_vertex(a, Color.WHITE, Vector2(u0, 1))
		d.add_vertex(b, Color.WHITE, Vector2(u0 + L, 1))
		d.add_vertex(b + Vector3.UP * h, Color.WHITE, Vector2(u0 + L, 0))
		d.add_vertex(a + Vector3.UP * h, Color.WHITE, Vector2(u0, 0))
		var nrm: Vector3 = (d.verts[i + 1] - d.verts[i]).cross(d.verts[i + 3] - d.verts[i])
		if nrm.dot(f) >= 0.0:
			d.quad(i, i + 1, i + 2, i + 3)
		else:
			d.quad(i, i + 3, i + 2, i + 1)
		# costas e topo da placa
		var he := Vector3(maxf(absf(b.x - a.x) * 0.5, 0.12), h * 0.5, maxf(absf(b.z - a.z) * 0.5, 0.12))
		MeshUtil.box(d, (a + b) * 0.5 + Vector3.UP * h * 0.5 - f * 0.16, he, Color(0.1, 0.1, 0.12))
		u0 += L
	var mi := _mesh_node("AdBoards", d, ads_material(led), false)
	return mi


static func _tunnel(front_center: Vector3, inflatable: bool) -> Node3D:
	var n := Node3D.new()
	n.name = "Tunnel"
	var d := MeshUtil.new_data()
	var dir: float = signf(front_center.z)
	var c: Vector3 = front_center
	# moldura e interior escuro
	MeshUtil.box(d, c + Vector3(-2.4, 1.6, 0), Vector3(0.3, 1.6, 0.4), Color(0.9, 0.9, 0.9))
	MeshUtil.box(d, c + Vector3(2.4, 1.6, 0), Vector3(0.3, 1.6, 0.4), Color(0.9, 0.9, 0.9))
	MeshUtil.box(d, c + Vector3(0, 3.35, 0), Vector3(2.7, 0.25, 0.4), Color(0.9, 0.9, 0.9))
	MeshUtil.box(d, c + Vector3(0, 1.6, dir * 0.55), Vector3(2.1, 1.6, 0.1), Color(0.03, 0.03, 0.04))
	if inflatable:
		var pts: Array = []
		for k: int in 9:
			var a: float = PI * float(k) / 8.0
			pts.append(Vector3(cos(a) * 2.2, sin(a) * 2.6, 0))
		for k: int in 8:
			var p0: Vector3 = c + pts[k]
			var p1: Vector3 = c + pts[k + 1]
			var off := Vector3(0, 0, -dir * 6.0)
			MeshUtil.quad4(d, p0, p1, p1 + off, p0 + off, Color(0.85, 0.85, 0.88))
			MeshUtil.quad4(d, p0 + off, p1 + off, p1, p0, Color(0.6, 0.6, 0.65))
	n.add_child(_mesh_node("TunnelMesh", d, MaterialCache.vertex_color(0.7)))
	return n


## Conta triângulos de todas as malhas (sem a torcida, que é contada à parte).
static func count_triangles(root: Node) -> Dictionary:
	var tri: int = 0
	var crowd: int = 0
	for n: Node in root.find_children("*", "", true, false):
		if n is MeshInstance3D:
			tri += MeshUtil.triangle_count((n as MeshInstance3D).mesh)
		elif n is MultiMeshInstance3D:
			var mm: MultiMesh = (n as MultiMeshInstance3D).multimesh
			crowd += mm.instance_count * MeshUtil.triangle_count(mm.mesh)
	return {"static": tri, "crowd": crowd}
