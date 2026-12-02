class_name BallBuilder
extends RefCounted
## Bola de futebol low-poly com gomos (12 pentágonos + hexágonos de um icosaedro truncado) coloridos por vértice.
##   var ball: MeshInstance3D = BallBuilder.build(lod, {"primary": "#ffffff", "secondary": "#111111"})
## Raio = Consts.BALL_RADIUS se existir, senão 0,11 m. LOD 0/1/2 = 1280/320/80 triângulos.

const RADIUS := 0.11
static var _cache: Dictionary = {}


static func mesh(lod: int = 0, colors: Dictionary = {}) -> ArrayMesh:
	var c1: String = str(colors.get("primary", "#f4f4f4"))
	var c2: String = str(colors.get("secondary", "#151515"))
	var key: String = "%d|%s|%s" % [lod, c1, c2]
	if _cache.has(key):
		return _cache[key]
	var subdiv: int = [3, 2, 1][clampi(lod, 0, 2)]
	var t: float = (1.0 + sqrt(5.0)) / 2.0
	var ico: Array[Vector3] = []
	for p: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t),
			Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1),
			Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		ico.append(p.normalized())
	var faces: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2],
		[10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11],
		[6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var tris: Array = []
	for fc: Array in faces:
		tris.append([ico[fc[0]], ico[fc[1]], ico[fc[2]]])
	for _s: int in subdiv:
		var nt: Array = []
		for tr: Array in tris:
			var a: Vector3 = tr[0]
			var b: Vector3 = tr[1]
			var c: Vector3 = tr[2]
			var ab: Vector3 = (a + b).normalized()
			var bc: Vector3 = (b + c).normalized()
			var ca: Vector3 = (c + a).normalized()
			nt.append([a, ab, ca])
			nt.append([ab, b, bc])
			nt.append([ca, bc, c])
			nt.append([ab, bc, ca])
		tris = nt
	var d := MeshUtil.new_data(true)
	var col1 := Color(c1)
	var col2 := Color(c2)
	for tr: Array in tris:
		var cen: Vector3 = ((tr[0] as Vector3) + tr[1] + tr[2]).normalized()
		var best: float = -2.0
		for p: Vector3 in ico:
			best = maxf(best, cen.dot(p))
		# pentágono = perto de um vértice do icosaedro; costura escura entre gomos
		var col: Color = col2 if best > 0.945 else col1
		if best <= 0.945 and best > 0.93:
			col = col1.darkened(0.25)
		var i: int = d.verts.size()
		# a, c, b: anti-horário visto de fora (faces do icosaedro acima são horárias)
		d.add_vertex(tr[0] * RADIUS, col)
		d.add_vertex(tr[2] * RADIUS, col)
		d.add_vertex(tr[1] * RADIUS, col)
		d.tri(i, i + 1, i + 2)
	d.flat = false
	var m: ArrayMesh = _smooth_commit(d)
	m.resource_name = "ball_lod%d" % lod
	_cache[key] = m
	return m


## Normais de esfera (suaves) mantendo as cores por face.
static func _smooth_commit(d: MeshUtil.MeshData) -> ArrayMesh:
	var arr: Array = d.to_arrays()
	var n := PackedVector3Array()
	for v: Vector3 in d.verts:
		n.append(v.normalized())
	arr[Mesh.ARRAY_NORMAL] = n
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func build(lod: int = 0, colors: Dictionary = {}) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "BallMesh"
	mi.mesh = mesh(lod, colors)
	mi.material_override = MaterialCache.vertex_color(0.45)
	return mi
