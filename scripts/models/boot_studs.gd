class_name BootStuds
extends RefCounted
## Travas das chuteiras (malhas pequenas sob a sola, presas aos ossos FootL/FootR). Tipos: "redondas",
## "laminas", "mistas", "society". Coordenadas: origem na sola sob o tornozelo, -Z = bico.

static var _cache: Dictionary = {}


static func mesh(kind: String) -> ArrayMesh:
	if _cache.has(kind):
		return _cache[kind]
	var d := MeshUtil.new_data()
	var front: Array[Vector2] = [Vector2(-0.026, -0.19), Vector2(0.026, -0.18), Vector2(-0.03, -0.13),
		Vector2(0.03, -0.125), Vector2(0.0, -0.215), Vector2(0.0, -0.155)]
	var heel: Array[Vector2] = [Vector2(-0.022, 0.05), Vector2(0.022, 0.05), Vector2(-0.02, 0.085), Vector2(0.02, 0.085)]
	match kind:
		"redondas":
			for p: Vector2 in front + heel:
				MeshUtil.cylinder(d, Vector3(p.x, 0.0, p.y), Vector3(p.x, -0.012, p.y), 0.0075, 0.0055, 6)
		"laminas":
			for p: Vector2 in front:
				MeshUtil.box(d, Vector3(p.x, -0.006, p.y), Vector3(0.0035, 0.006, 0.012), Color.WHITE,
					Basis(Vector3.UP, 0.35 * signf(p.x)))
			for p: Vector2 in heel:
				MeshUtil.box(d, Vector3(p.x, -0.006, p.y), Vector3(0.012, 0.006, 0.0035))
		"mistas":
			for i: int in front.size():
				var p: Vector2 = front[i]
				if i % 2 == 0:
					MeshUtil.cylinder(d, Vector3(p.x, 0.0, p.y), Vector3(p.x, -0.012, p.y), 0.0075, 0.005, 6)
				else:
					MeshUtil.box(d, Vector3(p.x, -0.006, p.y), Vector3(0.0035, 0.006, 0.011))
			for p: Vector2 in heel:
				MeshUtil.cylinder(d, Vector3(p.x, 0.0, p.y), Vector3(p.x, -0.012, p.y), 0.0075, 0.0055, 6)
		_:
			for zi: int in 9:
				for xi: int in 3:
					var z: float = -0.21 + float(zi) * 0.036
					var x: float = (float(xi) - 1.0) * 0.022
					MeshUtil.cylinder(d, Vector3(x, 0.0, z), Vector3(x, -0.005, z), 0.0042, 0.0038, 5, Color.WHITE, true)
	var m: ArrayMesh = d.commit()
	m.resource_name = "studs_" + kind
	_cache[kind] = m
	return m
