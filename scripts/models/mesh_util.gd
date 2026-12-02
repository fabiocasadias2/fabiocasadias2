class_name MeshUtil
extends RefCounted
## Utilitários de geometria procedural (malhas indexadas com normais suaves, tubos, esferas, caixas, cilindros).
## Todas as funções acrescentam em um `MeshData` (arrays) que depois vira ArrayMesh com `commit()`.


class MeshData:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var flat := false   # true = sem normais suaves (cada triângulo com seus vértices)

	func add_vertex(p: Vector3, c: Color = Color.WHITE, uv: Vector2 = Vector2.ZERO) -> int:
		verts.append(p)
		colors.append(c)
		uvs.append(uv)
		return verts.size() - 1

	func tri(a: int, b: int, c: int) -> void:
		indices.append(a)
		indices.append(b)
		indices.append(c)

	func quad(a: int, b: int, c: int, d: int) -> void:
		# a-b-c-d em sentido anti-horário visto de fora
		tri(a, b, c)
		tri(a, c, d)

	func triangle_count() -> int:
		return indices.size() / 3

	func append(o: MeshData, xf: Transform3D = Transform3D.IDENTITY) -> void:
		var base: int = verts.size()
		for i: int in o.verts.size():
			verts.append(xf * o.verts[i])
			colors.append(o.colors[i])
			uvs.append(o.uvs[i])
		for i: int in o.indices:
			indices.append(base + i)

	func normals() -> PackedVector3Array:
		var n := PackedVector3Array()
		n.resize(verts.size())
		for t: int in range(0, indices.size(), 3):
			var a: int = indices[t]
			var b: int = indices[t + 1]
			var c: int = indices[t + 2]
			var fn: Vector3 = (verts[b] - verts[a]).cross(verts[c] - verts[a])
			n[a] += fn
			n[b] += fn
			n[c] += fn
		for i: int in n.size():
			n[i] = n[i].normalized() if n[i].length_squared() > 1e-14 else Vector3.UP
		return n

	## Godot considera horário = frente; aqui construímos anti-horário (convenção matemática) e invertemos.
	func to_arrays() -> Array:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = normals()
		arr[Mesh.ARRAY_COLOR] = colors
		arr[Mesh.ARRAY_TEX_UV] = uvs
		var idx := PackedInt32Array()
		idx.resize(indices.size())
		for t: int in range(0, indices.size(), 3):
			idx[t] = indices[t]
			idx[t + 1] = indices[t + 2]
			idx[t + 2] = indices[t + 1]
		arr[Mesh.ARRAY_INDEX] = idx
		return arr

	func commit(mat: Material = null, into: ArrayMesh = null) -> ArrayMesh:
		var m: ArrayMesh = into if into != null else ArrayMesh.new()
		if verts.is_empty():
			return m
		var src: MeshData = self
		if flat:
			src = _flattened()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.to_arrays())
		if mat != null:
			m.surface_set_material(m.get_surface_count() - 1, mat)
		return m

	func _flattened() -> MeshData:
		var o := MeshData.new()
		for t: int in range(0, indices.size(), 3):
			for k: int in 3:
				var i: int = indices[t + k]
				o.add_vertex(verts[i], colors[i], uvs[i])
			o.tri(t, t + 1, t + 2)
		return o


static func new_data(flat_shaded: bool = false) -> MeshData:
	var d := MeshData.new()
	d.flat = flat_shaded
	return d


## Caixa centrada em `c` com meia-extensão `h`.
static func box(d: MeshData, c: Vector3, h: Vector3, col: Color = Color.WHITE, xf: Basis = Basis.IDENTITY) -> void:
	var corners: Array[Vector3] = []
	for k: int in 8:
		var s := Vector3(1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1)
		corners.append(c + xf * (s * h))
	var faces: Array = [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]
	for fc: Array in faces:
		var b: int = d.verts.size()
		for k: int in 4:
			d.add_vertex(corners[fc[k]], col)
		d.quad(b, b + 1, b + 2, b + 3)


## Cilindro/cone entre a e b (raios ra, rb), `sides` lados, tampas opcionais.
static func cylinder(d: MeshData, a: Vector3, b: Vector3, ra: float, rb: float, sides: int, col: Color = Color.WHITE,
		caps: bool = true, col_b: Color = Color(-1, 0, 0)) -> void:
	var axis: Vector3 = b - a
	if axis.length_squared() < 1e-10:
		return
	var u: Vector3 = axis.normalized()
	var ref: Vector3 = Vector3.UP if absf(u.y) < 0.9 else Vector3.RIGHT
	var v1: Vector3 = u.cross(ref).normalized()
	var v2: Vector3 = u.cross(v1)
	var cb: Color = col if col_b.r < 0.0 else col_b
	var base: int = d.verts.size()
	for i: int in sides:
		var ang: float = TAU * float(i) / float(sides)
		var dir: Vector3 = v1 * cos(ang) + v2 * sin(ang)
		d.add_vertex(a + dir * ra, col)
		d.add_vertex(b + dir * rb, cb)
	for i: int in sides:
		var j: int = (i + 1) % sides
		d.quad(base + i * 2, base + j * 2, base + j * 2 + 1, base + i * 2 + 1)
	if caps:
		var ca: int = d.add_vertex(a, col)
		var cbi: int = d.add_vertex(b, cb)
		for i: int in sides:
			var j: int = (i + 1) % sides
			if ra > 0.0:
				d.tri(ca, base + j * 2, base + i * 2)
			if rb > 0.0:
				d.tri(cbi, base + i * 2 + 1, base + j * 2 + 1)


## Tubo suave por uma polilinha (raios por ponto). Ponta final fechada.
static func tube(d: MeshData, pts: Array, radii: Array, sides: int, col: Color = Color.WHITE, end_col: Color = Color(-1, 0, 0)) -> void:
	var n: int = pts.size()
	if n < 2:
		return
	var base: int = d.verts.size()
	var prev_v1 := Vector3.ZERO
	for k: int in n:
		var p: Vector3 = pts[k]
		var tg: Vector3
		if k == 0:
			tg = (pts[1] - pts[0]).normalized()
		elif k == n - 1:
			tg = (pts[k] - pts[k - 1]).normalized()
		else:
			tg = (pts[k + 1] - pts[k - 1]).normalized()
		var v1: Vector3
		if k == 0:
			var ref: Vector3 = Vector3.UP if absf(tg.y) < 0.9 else Vector3.RIGHT
			v1 = tg.cross(ref).normalized()
		else:
			v1 = (prev_v1 - tg * prev_v1.dot(tg)).normalized()
		prev_v1 = v1
		var v2: Vector3 = tg.cross(v1)
		var t: float = float(k) / float(n - 1)
		var c: Color = col if end_col.r < 0.0 else col.lerp(end_col, t)
		for i: int in sides:
			var ang: float = TAU * float(i) / float(sides)
			d.add_vertex(p + (v1 * cos(ang) + v2 * sin(ang)) * float(radii[k]), c)
	for k: int in n - 1:
		for i: int in sides:
			var j: int = (i + 1) % sides
			d.quad(base + k * sides + i, base + k * sides + j, base + (k + 1) * sides + j, base + (k + 1) * sides + i)
	var tip: int = d.add_vertex(pts[n - 1] + (pts[n - 1] - pts[n - 2]).normalized() * float(radii[n - 1]) * 0.6,
		col if end_col.r < 0.0 else end_col)
	for i: int in sides:
		var j: int = (i + 1) % sides
		d.tri(base + (n - 1) * sides + i, base + (n - 1) * sides + j, tip)


## Esfera UV (raios por eixo).
static func sphere(d: MeshData, c: Vector3, r: Vector3, seg: int, rings: int, col: Color = Color.WHITE) -> void:
	var base: int = d.verts.size()
	for j: int in rings + 1:
		var phi: float = PI * float(j) / float(rings)
		for i: int in seg:
			var th: float = TAU * float(i) / float(seg)
			var dir := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
			d.add_vertex(c + dir * r, col)
	for j: int in rings:
		for i: int in seg:
			var i2: int = (i + 1) % seg
			d.quad(base + j * seg + i, base + j * seg + i2, base + (j + 1) * seg + i2, base + (j + 1) * seg + i)


## Plano horizontal (XZ) subdividido, centrado em c.
static func plane(d: MeshData, c: Vector3, size: Vector2, col: Color = Color.WHITE, up: bool = true) -> void:
	var b: int = d.verts.size()
	var hx: float = size.x * 0.5
	var hz: float = size.y * 0.5
	d.add_vertex(c + Vector3(-hx, 0, -hz), col, Vector2(0, 0))
	d.add_vertex(c + Vector3(-hx, 0, hz), col, Vector2(0, 1))
	d.add_vertex(c + Vector3(hx, 0, hz), col, Vector2(1, 1))
	d.add_vertex(c + Vector3(hx, 0, -hz), col, Vector2(1, 0))
	if up:
		d.quad(b, b + 1, b + 2, b + 3)
	else:
		d.quad(b, b + 3, b + 2, b + 1)


## Quadrilátero arbitrário (4 cantos anti-horário vistos de frente).
static func quad4(d: MeshData, a: Vector3, b: Vector3, c: Vector3, e: Vector3, col: Color = Color.WHITE) -> void:
	var i: int = d.verts.size()
	d.add_vertex(a, col, Vector2(0, 1))
	d.add_vertex(b, col, Vector2(1, 1))
	d.add_vertex(c, col, Vector2(1, 0))
	d.add_vertex(e, col, Vector2(0, 0))
	d.quad(i, i + 1, i + 2, i + 3)


static func triangle_count(m: Mesh) -> int:
	if m == null:
		return 0
	var total: int = 0
	for s: int in m.get_surface_count():
		var arr: Array = m.surface_get_arrays(s)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.size() > 0:
			total += idx.size() / 3
		else:
			total += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total
