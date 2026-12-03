class_name CgBuild
extends RefCounted
## Montagem do personagem (Agente 3D): roda CgBody (gaiola) + Catmull-Clark (LOD0) ou superfície-limite da
## gaiola (LOD1) / gaiola baixa (LOD2) + CgHead, e exporta ArrayMesh com skin (19 ossos, ≤ 4 influências),
## atributos de região e BLEND SHAPES (cada shape = o mesmo gerador com parâmetros alterados; topologia travada).

const FIT_ITERS := 2


## Uma execução do gerador. `lock` trava escolhas topológicas (fenda dos olhos, boca) entre a base e os shapes.
static func run(p: Dictionary, lod: int, lock: Dictionary = {}) -> Dictionary:
	var dens: Dictionary = [CgBody.DENS_HIGH, CgBody.DENS_MID, CgBody.DENS_LOW][clampi(lod, 0, 2)]
	var body := CgBody.new(p, dens)
	body.set_meta("lock", lock)
	var cage: CgPoly = body.build_cage()
	body.finalize_weights()
	var ring_cage: Array = body.neck_ring
	# ajuste: a superfície-limite passa pelos pontos desenhados
	var target: PackedVector3Array = cage.positions()
	var V: int = cage.vcount()
	for _it: int in FIT_ITERS:
		var s: CgPoly = cage.subdivide()
		var lim: PackedVector3Array = s.limit_positions()
		for v: int in V:
			cage.set_pos(v, cage.get_pos(v) + (target[v] - lim[v]))
	var poly: CgPoly
	var ring: Array = []
	if lod == 0:
		var emap: Dictionary = {}
		poly = cage.subdivide(emap)
		poly.apply_positions(poly.limit_positions())
		var n: int = ring_cage.size()
		for k: int in n:
			var a: int = ring_cage[k]
			var b: int = ring_cage[(k + 1) % n]
			ring.append(a)
			ring.append(emap[CgPoly.ekey(a, b)])
	else:
		var s2: CgPoly = cage.subdivide()
		var lim2: PackedVector3Array = s2.limit_positions()
		for v: int in V:
			cage.set_pos(v, lim2[v])
		poly = cage
		ring = ring_cage
	var nbody_verts: int = poly.vcount()
	var sc: Dictionary = CgBody.scales(p)
	var O: Vector3 = CgBody.head_origin(p)
	var rows: Array = body.get_meta("torso_rows")
	var top: Dictionary = rows[rows.size() - 1]
	var head := CgHead.new(p, O, float(sc["head"]), float(top["y"]), float(top["w"]))
	head.set_meta("lock", lock)
	var info: Dictionary = head.build(poly, ring, lod, CgBody.NECK, CgBody.HEAD, CgBody.CHEST)
	return {"poly": poly, "head": head, "body": body, "nbody": nbody_verts, "info": info,
		"joints": CgBody.joints(p), "origin": O}


# ------------------------------------------------------------------------------------------ exportação

static func normals_of(pos: PackedVector3Array, tris: PackedInt32Array) -> PackedVector3Array:
	var n := PackedVector3Array()
	n.resize(pos.size())
	for t: int in range(0, tris.size(), 3):
		var a: int = tris[t]
		var b: int = tris[t + 1]
		var c: int = tris[t + 2]
		var fn: Vector3 = (pos[b] - pos[a]).cross(pos[c] - pos[a])
		n[a] += fn
		n[b] += fn
		n[c] += fn
	for i: int in n.size():
		n[i] = n[i].normalized() if n[i].length_squared() > 1e-20 else Vector3.UP
	return n


## Normais da pele da cabeça/pescoço tiradas do GRADIENTE do SDF (suaves e exatas, sem faixas da grade nem
## costuras dos remendos dos olhos e da boca); as bordas esculpidas na malha (margem das pálpebras, linha da
## boca, orelhas, globos) e a emenda com o corpo mantêm a normal da malha.
static func head_normals(res: Dictionary, pos: PackedVector3Array, nrm: PackedVector3Array) -> PackedVector3Array:
	var poly: CgPoly = res["poly"]
	var head: CgHead = res["head"]
	var out: PackedVector3Array = nrm.duplicate()
	for v: int in pos.size():
		var reg: float = poly.get_attr(v, CgPoly.A_REGION)
		if reg < 0.5 or reg > 1.5 or poly.get_attr(v, CgPoly.A_SPARE) > 0.5:
			continue
		var q: Vector3 = head.to_local(pos[v])
		if absf(head.sdf(q)) > 0.0006:
			continue
		var g: Vector3 = head.grad(q)
		if g.dot(nrm[v]) < 0.2:
			continue
		# emenda do pescoço com o corpo: passa da normal da malha para a do SDF nos primeiros 3 cm
		var t: float = smoothstep(head.neck_base_y + 0.004, head.neck_base_y + 0.035, q.y)
		out[v] = nrm[v].slerp(g, t).normalized()
	return out


## Arrays de superfície (formato Godot) a partir da execução base.
static func surface_arrays(res: Dictionary) -> Array:
	var poly: CgPoly = res["poly"]
	var head: CgHead = res["head"]
	var V: int = poly.vcount()
	var tris: PackedInt32Array = poly.triangles()
	var pos: PackedVector3Array = poly.positions()
	var nrm: PackedVector3Array = head_normals(res, pos, normals_of(pos, tris))
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	bones.resize(V * 4)
	weights.resize(V * 4)
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var cus := PackedFloat32Array()
	uv.resize(V)
	uv2.resize(V)
	col.resize(V)
	cus.resize(V * 4)
	var eye_y: float = head.eye_c.y
	for v: int in V:
		# 4 maiores pesos
		var best: Array = []
		for b: int in CgPoly.NB:
			var w: float = poly.get_weight(v, b)
			if w > 0.0005:
				best.append([w, b])
		best.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
		var tot: float = 0.0
		for k: int in mini(4, best.size()):
			tot += float(best[k][0])
		for k: int in 4:
			if k < best.size() and tot > 0.0:
				bones[v * 4 + k] = int(best[k][1])
				weights[v * 4 + k] = float(best[k][0]) / tot
			else:
				bones[v * 4 + k] = 0
				weights[v * 4 + k] = 0.0
		if best.is_empty():
			weights[v * 4] = 1.0
		var region: float = poly.get_attr(v, CgPoly.A_REGION)
		var q: Vector3 = head.to_local(pos[v])
		var lips: float = 0.0
		var hl := Vector2(0.0, 0.0)
		var aoc: float = 1.0
		if region > 0.5:
			if region < 3.5:
				lips = head.lip_mask(q)
				var an: Vector2 = CgHead.angles_of(q)
				var h: Vector2 = CgHead.hairline(rad_to_deg(an.x))
				hl = Vector2(clampf(0.5 + (rad_to_deg(an.y) - h.x) / 60.0, 0.0, 1.0), h.y)
				aoc = head.ao(q, head.grad(q))
				if poly.get_attr(v, CgPoly.A_SPARE) > 1.5:
					aoc *= 0.45   # linha da boca: separação limpa e escura entre os lábios
			if region > 4.5:
				uv[v] = Vector2(poly.get_attr(v, CgPoly.A_AROUND), poly.get_attr(v, CgPoly.A_SPARE))
			else:
				uv[v] = Vector2(q.x, q.y - eye_y)
			if region > 3.5 and region < 4.5:
				aoc = lerpf(0.55, 1.0, poly.get_attr(v, CgPoly.A_SPARE))
		else:
			uv[v] = Vector2(poly.get_attr(v, CgPoly.A_AROUND), poly.get_attr(v, CgPoly.A_SIDE))
		uv2[v] = Vector2(poly.get_attr(v, CgPoly.A_ARM), poly.get_attr(v, CgPoly.A_LEG))
		col[v] = Color(lips, hl.x, hl.y, aoc)
		cus[v * 4] = region
		cus[v * 4 + 1] = poly.get_attr(v, CgPoly.A_HAND)
		cus[v * 4 + 2] = poly.get_attr(v, CgPoly.A_TORSO)
		cus[v * 4 + 3] = poly.get_attr(v, CgPoly.A_SIDE)
	# Godot: horário = frente
	var idx := PackedInt32Array()
	idx.resize(tris.size())
	for t: int in range(0, tris.size(), 3):
		idx[t] = tris[t]
		idx[t + 1] = tris[t + 2]
		idx[t + 2] = tris[t + 1]
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_CUSTOM0] = cus
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


const SURFACE_FLAGS := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT


## Malha completa com blend shapes. `shapes`: {nome: {param: valor, ...}} (somados aos parâmetros base).
static func body_mesh(base_p: Dictionary, lod: int, shapes: Dictionary, verbose: bool = false) -> ArrayMesh:
	var t0: int = Time.get_ticks_msec()
	var lock: Dictionary = {}
	var res: Dictionary = run(base_p, lod, lock)
	var arr: Array = surface_arrays(res)
	var pos0: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var shape_arrays: Array = []
	for nm: String in shapes:
		var ps: Dictionary = base_p.duplicate()
		for k: Variant in shapes[nm]:
			ps[k] = float(ps.get(k, 0.0)) + float(shapes[nm][k])
		var rs: Dictionary = run(ps, lod, lock)
		var pp: PackedVector3Array = (rs["poly"] as CgPoly).positions()
		if pp.size() != pos0.size():
			push_error("CgBuild: shape '%s' mudou a topologia (%d != %d)" % [nm, pp.size(), pos0.size()])
			continue
		mesh.add_blend_shape(nm)
		var sa: Array = CgAssets._shape_arrays(pp, pos0, idx)
		shape_arrays.append(sa)
		if verbose:
			print("  shape %s (%d ms)" % [nm, Time.get_ticks_msec() - t0])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, shape_arrays, {}, SURFACE_FLAGS)
	var head: CgHead = res["head"]
	var meta: Dictionary = {"joints": res["joints"], "origin": res["origin"], "eye_y": head.to_world(head.eye_c).y,
		"top": head.to_world(head.cast(Vector3.ZERO, Vector3.UP)).y, "tris": idx.size() / 3, "verts": pos0.size()}
	mesh.set_meta("rig", meta)
	if verbose:
		print("body lod%d: %d vértices, %d tri, %d shapes, %d ms" % [lod, pos0.size(), idx.size() / 3,
			mesh.get_blend_shape_count(), Time.get_ticks_msec() - t0])
	return mesh
