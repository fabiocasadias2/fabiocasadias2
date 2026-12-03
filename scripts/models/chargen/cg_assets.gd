class_name CgAssets
extends RefCounted
## Recursos de personagem gerados (Agente 3D): carrega de `res://assets/characters/*.res` (gerados UMA vez por
## `tools/build_characters.gd`) ou, se faltarem, gera em memória (lento: só como plano B). Tudo é compartilhado
## por todos os jogadores (cache estático); a variação por jogador é feita com blend shapes + parâmetros de
## instância do shader.
##
##   CgAssets.body(lod)                    corpo + cabeça + olhos (ArrayMesh com blend shapes, meta "rig")
##   CgAssets.outfit(key_dict, lod)        roupa + chuteiras combinadas (ver CgOutfit.combine)
##   CgAssets.hair(style, lod)             cabelo (ArrayMesh no espaço do osso Head)
##
## Blend shapes do corpo (somados com pesos por instância):
##   young (15 anos), bulk, slim                 — corpo inteiro (a roupa e a chuteira têm as mesmas)
##   FACE_SHAPES                                  — rosto/crânio (só LOD0/LOD1)
##   beard_full, beard_chin, beard_mous, beard_side — volume da barba (só LOD0/LOD1)

const DIR := "res://assets/characters/"
const BODY_SHAPES: Array[String] = ["young", "bulk", "slim"]
const FACE_SHAPES: Array[String] = ["mature", "aged", "jaw_wide", "face_long", "face_narrow", "chin_point",
	"cheeks_full", "cheekbones", "brow_ridge", "nose_big", "nose_wide", "nose_hook", "nose_up", "nose_flat",
	"head_long", "head_wide", "forehead_high", "chin_long", "eyes_big", "eye_spacing", "eyes_deep", "eye_tilt",
	"lips_full", "mouth_wide", "ears_big"]
## Shapes do rosto que ficam no LOD1 (silhueta/volumes grandes); o resto só no LOD0.
const FACE_SHAPES_LOD1: Array[String] = ["mature", "aged", "jaw_wide", "face_long", "face_narrow", "chin_point",
	"cheeks_full", "cheekbones", "brow_ridge", "nose_big", "nose_wide", "nose_hook", "head_long", "head_wide",
	"forehead_high", "ears_big"]
const BEARD_SHAPES: Array[String] = ["beard_full", "beard_chin", "beard_mous", "beard_side"]
## Faixa útil dos shapes do rosto: o gerador roda com +1 (o PlayerAvatar usa pesos em −1,5..1,5).
const LOD_COUNT := 3

static var _cache: Dictionary = {}


## Margem (m) para a pele contar como coberta pelo uniforme mínimo (variante body_kit, LOD1/LOD2).
const KIT_COVER_MARGIN := 0.03


static func body_path(lod: int) -> String:
	return DIR + "body_lod%d.res" % lod


static func body(lod: int) -> ArrayMesh:
	lod = clampi(lod, 0, LOD_COUNT - 1)
	var key: String = "body%d" % lod
	if _cache.has(key):
		return _cache[key]
	var m: ArrayMesh = null
	if ResourceLoader.exists(body_path(lod)):
		m = load(body_path(lod)) as ArrayMesh
	if m == null:
		push_warning("CgAssets: %s ausente — gerando em memória (rode tools/build_characters.gd)" % body_path(lod))
		m = bake_body(lod, false)["mesh"]
	_cache[key] = m
	return m


## Corpo sem a pele que o uniforme de jogo sempre cobre (só LOD1/LOD2; no LOD0 devolve o corpo inteiro).
static func body_kit(lod: int) -> ArrayMesh:
	lod = clampi(lod, 0, LOD_COUNT - 1)
	if lod == 0:
		return body(0)
	var key: String = "body_kit%d" % lod
	if _cache.has(key):
		return _cache[key]
	var path: String = DIR + "body_kit_lod%d.res" % lod
	var m: ArrayMesh = null
	if ResourceLoader.exists(path):
		m = load(path) as ArrayMesh
	if m == null:
		push_warning("CgAssets: %s ausente — gerando em memória (rode tools/build_characters.gd)" % path)
		m = bake_body(lod, false)["kit_mesh"]
	_cache[key] = m
	return m


static func rig() -> Dictionary:
	return body(0).get_meta("rig", {})


static func shapes_for_lod(lod: int) -> Array[String]:
	var out: Array[String] = BODY_SHAPES.duplicate()
	if lod == 0:
		out.append_array(FACE_SHAPES)
	elif lod == 1:
		out.append_array(FACE_SHAPES_LOD1)
	return out


## Gera o corpo do LOD (e devolve também as execuções dos shapes do corpo, que a roupa reaproveita).
static func bake_body(lod: int, verbose: bool = true) -> Dictionary:
	var t0: int = Time.get_ticks_msec()
	var lock: Dictionary = {}
	var base: Dictionary = {}
	var res: Dictionary = CgBuild.run(base, lod, lock)
	var arr: Array = CgBuild.surface_arrays(res)
	var pos0: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm0: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var shape_arrays: Array = []
	var runs: Dictionary = {"": res}
	var fast: bool = OS.get_environment("CG_FAST") == "1"   # lookdev: só idade (sem identidade nem barba)
	for nm: String in shapes_for_lod(lod):
		if fast and nm in FACE_SHAPES and not nm in ["mature", "aged"]:
			continue
		var rs: Dictionary = CgBuild.run({nm: 1.0}, lod, lock)
		var pp: PackedVector3Array = (rs["poly"] as CgPoly).positions()
		if pp.size() != pos0.size():
			push_error("CgAssets: shape '%s' mudou a topologia (%d != %d)" % [nm, pp.size(), pos0.size()])
			continue
		if nm in BODY_SHAPES:
			runs[nm] = rs
		mesh.add_blend_shape(nm)
		var sa0: Array = _shape_arrays(pp, pos0, idx, nrm0)
		# pele da cabeça: normal exata do SDF do próprio shape (o resto segue a variação da malha)
		sa0[Mesh.ARRAY_NORMAL] = CgBuild.head_normals(rs, pp, sa0[Mesh.ARRAY_NORMAL])
		shape_arrays.append(sa0)
		if verbose:
			print("  lod%d shape %s (%d ms)" % [lod, nm, Time.get_ticks_msec() - t0])
	if lod < 2 and not fast:
		var head: CgHead = res["head"]
		for nm: String in BEARD_SHAPES:
			var pp2 := PackedVector3Array()
			pp2.resize(pos0.size())
			var poly: CgPoly = res["poly"]
			for v: int in pos0.size():
				var reg: float = poly.get_attr(v, CgPoly.A_REGION)
				var d: float = 0.0
				if reg > 0.5 and reg < 1.5:
					d = beard_thickness(nm, head, head.to_local(pos0[v])) * head.hs
				pp2[v] = pos0[v] + nrm0[v] * d
			mesh.add_blend_shape(nm)
			shape_arrays.append(_shape_arrays(pp2, pos0, idx, nrm0))
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, shape_arrays, {}, CgBuild.SURFACE_FLAGS)
	mesh.resource_name = "player_body_lod%d" % lod
	mesh.set_meta("rig", _rig_meta(res, runs.get("young", res)))
	if verbose:
		print("body lod%d: %d vértices, %d tri, %d shapes, %d ms" % [lod, pos0.size(), idx.size() / 3,
			mesh.get_blend_shape_count(), Time.get_ticks_msec() - t0])
	var out: Dictionary = {"mesh": mesh, "runs": runs}
	if lod >= 1:
		out["kit_mesh"] = _strip_covered(mesh, _kit_covered(res), lod)
		if verbose:
			print("body_kit lod%d: %d tri" % [lod, MeshUtil.triangle_count(out["kit_mesh"])])
	return out


## Pele sempre coberta pelo uniforme de jogo MÍNIMO (camisa de manga curta com a gola mais aberta, calção,
## meião baixo): no LOD1/LOD2 da partida esses triângulos nunca aparecem e são removidos (variante body_kit).
static func _kit_covered(res: Dictionary) -> PackedByteArray:
	var ctx: Dictionary = CgOutfit.body_ctx(res)
	var n: int = (ctx["pos"] as PackedVector3Array).size()
	var out := PackedByteArray()
	out.resize(n)
	for v: int in n:
		var fs: float = 1e9
		for c: String in CgOutfit.COLLARS:
			fs = minf(fs, CgOutfit._field(CgOutfit.shirt_id(c, false), ctx, v))
		var f: float = maxf(fs, maxf(CgOutfit._field("shorts", ctx, v), CgOutfit._field("socks", ctx, v)))
		# pé dentro da chuteira (o uniforme completo sempre tem calçado)
		var poly: CgPoly = ctx["poly"]
		if poly.get_attr(v, CgPoly.A_REGION) < 0.5 and poly.get_attr(v, CgPoly.A_LEG) > 1.05:
			f = 1.0
		out[v] = 1 if f > KIT_COVER_MARGIN else 0
	return out


## Cópia da malha sem os triângulos totalmente cobertos (e sem os vértices que sobram), com os mesmos blend shapes.
static func _strip_covered(mesh: ArrayMesh, covered: PackedByteArray, lod: int) -> ArrayMesh:
	var arr: Array = mesh.surface_get_arrays(0)
	var shapes: Array = mesh.surface_get_blend_shape_arrays(0)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var n: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var remap := PackedInt32Array()
	remap.resize(n)
	remap.fill(-1)
	var keep := PackedInt32Array()
	var nidx := PackedInt32Array()
	for t: int in range(0, idx.size(), 3):
		if covered[idx[t]] == 1 and covered[idx[t + 1]] == 1 and covered[idx[t + 2]] == 1:
			continue
		for k: int in 3:
			var v: int = idx[t + k]
			if remap[v] < 0:
				remap[v] = keep.size()
				keep.append(v)
			nidx.append(remap[v])
	var narr: Array = []
	narr.resize(Mesh.ARRAY_MAX)
	for a: int in Mesh.ARRAY_MAX:
		if a != Mesh.ARRAY_INDEX:
			narr[a] = _gather(arr[a], keep, n)
	narr[Mesh.ARRAY_INDEX] = nidx
	var nshapes: Array = []
	for sa: Array in shapes:
		var ns: Array = []
		ns.resize(Mesh.ARRAY_MAX)
		for a: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT]:
			ns[a] = _gather(sa[a], keep, n)
		nshapes.append(ns)
	var m := ArrayMesh.new()
	m.blend_shape_mode = mesh.blend_shape_mode
	for i: int in mesh.get_blend_shape_count():
		m.add_blend_shape(mesh.get_blend_shape_name(i))
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, narr, nshapes, {}, CgBuild.SURFACE_FLAGS)
	m.resource_name = "player_body_kit_lod%d" % lod
	for k: StringName in mesh.get_meta_list():
		m.set_meta(k, mesh.get_meta(k))
	return m


## Seleciona os vértices `keep` de um array de atributo (n vértices; k componentes por vértice, ex. ossos = 4).
static func _gather(src: Variant, keep: PackedInt32Array, n: int) -> Variant:
	if src == null or (src as Variant).size() == 0:
		return src
	var per: int = (src as Variant).size() / n
	var out: Variant = (src as Variant).duplicate()
	out.resize(keep.size() * per)
	for i: int in keep.size():
		for k: int in per:
			out[i * per + k] = src[keep[i] * per + k]
	return out


static func _shape_arrays(pp: PackedVector3Array, pos0: PackedVector3Array, idx: PackedInt32Array,
		nbase: PackedVector3Array = PackedVector3Array()) -> Array:
	# Modo NORMALIZED (o Godot faz base·(1−Σw) + Σ w·shape): posições e normais ABSOLUTAS. No modo relativo o
	# Godot SOMA w·normal do shape à normal base; com os pesos negativos do rosto a soma virava a normal da perna
	# e o recuo da pele sob a roupa empurrava a pele 4 mm para fora (o meião sumia). `pos0` fica na assinatura.
	var sa: Array = []
	sa.resize(Mesh.ARRAY_MAX)
	sa[Mesh.ARRAY_VERTEX] = pp
	var nn: PackedVector3Array = CgBuild.normals_of(pp, idx)
	if nbase.size() == pp.size():
		# mantém o "estilo" das normais da base (bordas duras, olhos): só soma a variação causada pelo shape
		var n0: PackedVector3Array = CgBuild.normals_of(pos0, idx)
		# `idx` pode vir no sentido do Godot (horário): aí as normais da malha saem invertidas e a VARIAÇÃO do
		# shape tem de ser invertida também (antes ela entrava com o sinal trocado)
		var agree: float = 0.0
		for i: int in mini(n0.size(), 4000):
			agree += n0[i].dot(nbase[i])
		if agree < 0.0:
			for i: int in nn.size():
				nn[i] = -nn[i]
				n0[i] = -n0[i]
		for i: int in nn.size():
			nn[i] = nbase[i] if pp[i] == pos0[i] else (nn[i] - n0[i] + nbase[i]).normalized()
	sa[Mesh.ARRAY_NORMAL] = nn
	return sa


## Dados do rig guardados na malha: juntas (adulto/15 anos), topo do crânio, olhos, costas (número).
static func _rig_meta(adult: Dictionary, young: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for pair: Array in [["adult", adult], ["young", young]]:
		var r: Dictionary = pair[1]
		var head: CgHead = r["head"]
		var poly: CgPoly = r["poly"]
		var top: Vector3 = head.to_world(head.cast(Vector3.ZERO, Vector3.UP))
		var eye: Vector3 = head.to_world(Vector3(0.0, head.eye_c.y, head.eye_c.z))
		var j: PackedVector3Array = r["joints"]
		# costas na altura do peito (para o número) e frente do peito
		var bz: float = 0.0
		var fz: float = 0.0
		for v: int in poly.vcount():
			var q: Vector3 = poly.get_pos(v)
			if absf(q.x) < 0.035 and q.y > j[2].y + 0.0 and q.y < j[2].y + 0.12 and poly.get_attr(v, CgPoly.A_TORSO) > 0.5:
				bz = maxf(bz, q.z)
				fz = minf(fz, q.z)
		out[pair[0]] = {"joints": j, "top": top.y, "eye": eye, "back_z": bz, "front_z": fz,
			"head_origin": head.O, "head_scale": head.hs, "skull_r": head.cr_r * head.hs}
	return out


## Espessura (unidades locais da cabeça) do volume da barba por região.
static func beard_thickness(nm: String, head: CgHead, q: Vector3) -> float:
	var ax: float = absf(q.x)
	var y: float = q.y
	var front: float = smoothstep(0.035, 0.0, q.z)
	var lip: float = head.lip_mask(q)
	var st: float = head.stomion_y
	var t: float = 0.0
	match nm:
		"beard_full":
			# bochecha baixa, mandíbula, queixo e por baixo do queixo até o pescoço
			var cheek_line: float = -0.040 - 0.014 * smoothstep(0.015, 0.05, ax)
			var m: float = smoothstep(cheek_line + 0.004, cheek_line - 0.006, y) * smoothstep(-0.16, -0.12, y)
			m *= 1.0 - smoothstep(0.070, 0.078, ax) * smoothstep(-0.02, 0.01, q.z)
			m *= smoothstep(0.06, 0.02, q.z)
			t = 0.0065 * m * (0.7 + 0.3 * smoothstep(-0.06, -0.10, y))
		"beard_chin":
			var m2: float = (1.0 - smoothstep(0.016, 0.024, ax)) * smoothstep(st - 0.010, st - 0.016, y) * smoothstep(-0.135, -0.115, y)
			t = 0.006 * m2 * front
		"beard_mous":
			var m3: float = (1.0 - smoothstep(0.022, 0.030, ax)) * smoothstep(st + 0.003, st + 0.007, y) * (1.0 - smoothstep(st + 0.016, st + 0.021, y))
			t = 0.0035 * m3 * front
		"beard_side":
			var m4: float = smoothstep(0.055, 0.062, ax) * smoothstep(-0.05, -0.035, y) * (1.0 - smoothstep(0.0, 0.012, y))
			m4 *= smoothstep(0.03, 0.015, q.z) * smoothstep(-0.03, -0.015, q.z)
			t = 0.003 * m4
	return t * (1.0 - lip)


# ------------------------------------------------------------------------------------------ roupa e chuteiras

static func piece_path(piece: String, lod: int) -> String:
	return DIR + "outfit/%s_lod%d.res" % [piece, lod]


## Peça (roupa ou calçado) do LOD: do disco ou gerada em memória.
static func piece(piece_id: String, lod: int) -> ArrayMesh:
	var key: String = "piece|%s|%d" % [piece_id, lod]
	if _cache.has(key):
		return _cache[key]
	var m: ArrayMesh = null
	var path: String = piece_path(piece_id, lod)
	if ResourceLoader.exists(path):
		m = load(path) as ArrayMesh
	if m == null:
		push_warning("CgAssets: %s ausente — gerando em memória" % path)
		if piece_id in CgBoot.KINDS:
			m = CgBoot.pair_mesh(piece_id, lod)
		else:
			m = CgOutfit.piece_mesh(piece_id, _runs_for(lod), lod)
	_cache[key] = m
	return m


static func _runs_for(lod: int) -> Dictionary:
	var key: String = "runs%d" % lod
	if not _cache.has(key):
		var runs: Dictionary = {}
		var lock: Dictionary = {}
		runs[""] = CgBuild.run({}, lod, lock)
		for nm: String in BODY_SHAPES:
			runs[nm] = CgBuild.run({nm: 1.0}, lod, lock)
		_cache[key] = runs
	return _cache[key]


## Roupa completa (uma malha, um material): junta as peças, com os mesmos blend shapes do corpo.
static func outfit(parts: Array, lod: int) -> ArrayMesh:
	lod = clampi(lod, 0, LOD_COUNT - 1)
	var key: String = "outfit|%s|%d" % [",".join(PackedStringArray(parts)), lod]
	if _cache.has(key):
		return _cache[key]
	var meshes: Array = []
	for p: Variant in parts:
		var m: ArrayMesh = piece(str(p), lod)
		if m:
			meshes.append(m)
	var out: ArrayMesh = merge(meshes)
	if out:
		out.resource_name = "outfit_lod%d" % lod
	_cache[key] = out
	return out


## Junta malhas de uma superfície (mesmo formato e mesmos blend shapes) em uma.
static func merge(meshes: Array) -> ArrayMesh:
	if meshes.is_empty():
		return null
	var first: ArrayMesh = meshes[0]
	var ns: int = first.get_blend_shape_count()
	var acc: Array = []
	acc.resize(Mesh.ARRAY_MAX)
	var sacc: Array = []
	for s: int in ns:
		sacc.append([PackedVector3Array(), PackedVector3Array()])
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cus := PackedFloat32Array()
	var bones := PackedInt32Array()
	var wts := PackedFloat32Array()
	var idx := PackedInt32Array()
	for m: ArrayMesh in meshes:
		var a: Array = m.surface_get_arrays(0)
		var off: int = pos.size()
		pos.append_array(a[Mesh.ARRAY_VERTEX])
		nrm.append_array(a[Mesh.ARRAY_NORMAL])
		uv.append_array(a[Mesh.ARRAY_TEX_UV])
		uv2.append_array(a[Mesh.ARRAY_TEX_UV2])
		cus.append_array(a[Mesh.ARRAY_CUSTOM0])
		bones.append_array(a[Mesh.ARRAY_BONES])
		wts.append_array(a[Mesh.ARRAY_WEIGHTS])
		for i: int in a[Mesh.ARRAY_INDEX]:
			idx.append(off + i)
		var bs: Array = m.surface_get_blend_shape_arrays(0)
		for s: int in ns:
			var sa: Array = bs[s] if s < bs.size() else []
			if sa.is_empty():
				sacc[s][0].append_array(a[Mesh.ARRAY_VERTEX])   # shape ausente = a própria base (modo NORMALIZED)
				sacc[s][1].append_array(a[Mesh.ARRAY_NORMAL])
			else:
				sacc[s][0].append_array(sa[Mesh.ARRAY_VERTEX])
				sacc[s][1].append_array(sa[Mesh.ARRAY_NORMAL])
	acc[Mesh.ARRAY_VERTEX] = pos
	acc[Mesh.ARRAY_NORMAL] = nrm
	acc[Mesh.ARRAY_TEX_UV] = uv
	acc[Mesh.ARRAY_TEX_UV2] = uv2
	acc[Mesh.ARRAY_CUSTOM0] = cus
	acc[Mesh.ARRAY_BONES] = bones
	acc[Mesh.ARRAY_WEIGHTS] = wts
	acc[Mesh.ARRAY_INDEX] = idx
	var shapes: Array = []
	var out := ArrayMesh.new()
	out.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for s: int in ns:
		out.add_blend_shape(first.get_blend_shape_name(s))
		var sa2: Array = []
		sa2.resize(Mesh.ARRAY_MAX)
		sa2[Mesh.ARRAY_VERTEX] = sacc[s][0]
		sa2[Mesh.ARRAY_NORMAL] = sacc[s][1]
		shapes.append(sa2)
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, acc, shapes, {}, CgBuild.SURFACE_FLAGS)
	return out


# ------------------------------------------------------------------------------------------ cabelo

static func hair_path(style: String, lod: int) -> String:
	return DIR + "hair/%s_lod%d.res" % [style, lod]


## Cabelo de um id do catálogo (null = careca).
static func hair(style_id: String, lod: int) -> ArrayMesh:
	var st: String = CgHair.engine_style(style_id)
	if st == "":
		return null
	lod = clampi(lod, 0, LOD_COUNT - 1)
	var key: String = "hair|%s|%d" % [st, lod]
	if _cache.has(key):
		return _cache[key]
	var m: ArrayMesh = null
	if ResourceLoader.exists(hair_path(st, lod)):
		m = load(hair_path(st, lod)) as ArrayMesh
	if m == null:
		push_warning("CgAssets: %s ausente — gerando em memória" % hair_path(st, lod))
		m = CgHair.style_mesh(st, lod)
	_cache[key] = m
	return m


static func headband(lod: int) -> ArrayMesh:
	var key: String = "headband|%d" % lod
	if not _cache.has(key):
		var path: String = hair_path("faixa", lod)
		_cache[key] = load(path) as ArrayMesh if ResourceLoader.exists(path) else CgHair.headband_mesh(lod)
	return _cache[key]


# ------------------------------------------------------------------------------------------ medições / bake

## Bytes aproximados de uma malha (vértices + índices + blend shapes).
static func mesh_bytes(m: ArrayMesh) -> int:
	if m == null:
		return 0
	var total: int = 0
	for s: int in m.get_surface_count():
		var v: int = m.surface_get_array_len(s)
		total += v * (12 + 12 + 8 + 8 + 16 + 16 + 16 + 16) + m.surface_get_array_index_len(s) * 4
		total += m.get_blend_shape_count() * v * 24
	return total


static func clear_cache() -> void:
	_cache.clear()


## Gera e grava TUDO (corpo 3 LODs, peças de roupa, calçados, cabelos, faixa). Chamado por tools/build_characters.gd.
static func bake_all(only: String = "") -> void:
	var t0: int = Time.get_ticks_msec()
	for sub: String in ["", "outfit", "hair"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR + sub))
	if only == "body0":
		# iteração rápida de lookdev: só o corpo/cabeça do LOD0 (a roupa e os outros LODs ficam como estão)
		_save(bake_body(0, true)["mesh"], body_path(0))
		print("CgAssets.bake_all(body0): %d ms" % (Time.get_ticks_msec() - t0))
		return
	for lod: int in LOD_COUNT:
		if only == "" or only == "body" or only == "outfit":
			var res: Dictionary = bake_body(lod, true)
			if only != "outfit":
				_save(res["mesh"], body_path(lod))
				if res.has("kit_mesh"):
					_save(res["kit_mesh"], DIR + "body_kit_lod%d.res" % lod)
			for pc: String in CgOutfit.all_pieces():
				var m: ArrayMesh = CgOutfit.piece_mesh(pc, res["runs"], lod)
				_save(m, piece_path(pc, lod))
				print("  %s lod%d: %d tri" % [pc, lod, MeshUtil.triangle_count(m)])
		if only == "" or only == "boots":
			for k: String in CgBoot.KINDS:
				var bm: ArrayMesh = CgBoot.pair_mesh(k, lod)
				_save(bm, piece_path(k, lod))
				print("  %s lod%d: %d tri" % [k, lod, MeshUtil.triangle_count(bm)])
		if only == "" or only == "hair":
			var styles: Array = []
			for id: String in CgHair.STYLE_MAP:
				var st: String = CgHair.engine_style(id)
				if st != "" and not st in styles:
					styles.append(st)
			for st: String in styles:
				var hm: ArrayMesh = CgHair.style_mesh(st, lod)
				_save(hm, hair_path(st, lod))
				print("  hair %s lod%d: %d tri" % [st, lod, MeshUtil.triangle_count(hm)])
			_save(CgHair.headband_mesh(lod), hair_path("faixa", lod))
	print("CgAssets.bake_all: %d ms" % (Time.get_ticks_msec() - t0))


static func _save(m: Resource, path: String) -> void:
	if m == null:
		return
	var err: int = ResourceSaver.save(m, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("CgAssets: falha ao gravar %s (%d)" % [path, err])
