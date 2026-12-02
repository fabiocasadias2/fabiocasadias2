class_name PitchBuilder
extends RefCounted
## Campo de jogo. Centro na origem, X = comprimento (gols em ±52,5), Z = largura (laterais em ±34).
##   PitchBuilder.build({"kind": "grama"})     # gramado com listras de corte e linhas exatas (shader)
##   PitchBuilder.build({"kind": "varzea"})    # terra batida, marcação irregular, traves de madeira
##   PitchBuilder.build({"kind": "ct_treino"}) # gramado de treino com cones e minigols
## Opções: size (Vector2 comprimento x largura), margin (m), goals (bool, padrão true), flags (bool), quality.

static var _mats: Dictionary = {}


static func material(kind: String, quality: int = 1, size: Vector2 = Vector2(105, 68)) -> ShaderMaterial:
	var key: String = "%s|%d|%s" % [kind, quality, size]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/models/shaders/pitch.gdshader")
	m.set_shader_parameter("field_half", size * 0.5)
	var detail: float = clampf(float(Settings.graphics.get("grass_detail", 1)) / 2.0, 0.0, 1.0) if Settings else 0.5
	m.set_shader_parameter("detail", detail)
	match kind:
		"varzea":
			m.set_shader_parameter("dirt", 1.0)
			m.set_shader_parameter("wobble", 1.0)
			m.set_shader_parameter("line_alpha", 0.7)
			m.set_shader_parameter("line_w", 0.16)
			m.set_shader_parameter("grass_a", Color(0.3, 0.42, 0.18))
			m.set_shader_parameter("grass_b", Color(0.33, 0.45, 0.2))
			m.set_shader_parameter("line_color", Color(0.92, 0.9, 0.82))
		"ct_treino":
			m.set_shader_parameter("grass_a", Color(0.2, 0.46, 0.17))
			m.set_shader_parameter("grass_b", Color(0.23, 0.52, 0.2))
			m.set_shader_parameter("stripe_len", 4.0)
	_mats[key] = m
	return m


static func build(cfg: Dictionary = {}) -> Node3D:
	var kind: String = str(cfg.get("kind", "grama"))
	var size: Vector2 = cfg.get("size", Vector2(105, 68) if kind != "varzea" else Vector2(64, 40))
	var margin: float = float(cfg.get("margin", 9.0 if kind == "grama" else 12.0))
	var root := Node3D.new()
	root.name = "Pitch"
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var d := MeshUtil.new_data()
	# subdividido para a iluminação por vértice/sombra ficar estável em celulares
	var nx: int = 6
	var nz: int = 4
	var hx: float = size.x * 0.5 + margin
	var hz: float = size.y * 0.5 + margin
	for i: int in nx:
		for j: int in nz:
			var x0: float = lerpf(-hx, hx, float(i) / nx)
			var x1: float = lerpf(-hx, hx, float(i + 1) / nx)
			var z0: float = lerpf(-hz, hz, float(j) / nz)
			var z1: float = lerpf(-hz, hz, float(j + 1) / nz)
			MeshUtil.plane(d, Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5), Vector2(x1 - x0, z1 - z0))
	ground.mesh = d.commit()
	ground.material_override = material(kind, int(cfg.get("quality", 1)), size)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ground)
	if bool(cfg.get("flags", true)):
		root.add_child(_corner_flags(size, kind))
	if bool(cfg.get("goals", true)):
		var style: String = "madeira" if kind == "varzea" else "padrao"
		for s: float in [-1.0, 1.0]:
			var g: Node3D = GoalBuilder.build({"style": style})
			g.name = "GoalHome" if s < 0 else "GoalAway"
			g.position = Vector3(s * size.x * 0.5, 0, 0)
			g.rotation.y = 0.0 if s > 0 else PI
			root.add_child(g)
	if kind == "ct_treino":
		root.add_child(_training_props(size))
	return root


static func _corner_flags(size: Vector2, kind: String) -> MeshInstance3D:
	var d := MeshUtil.new_data()
	var pole := Color(0.95, 0.95, 0.95) if kind != "varzea" else Color(0.5, 0.36, 0.22)
	var flag := Color(0.98, 0.85, 0.1) if kind != "varzea" else Color(0.85, 0.15, 0.1)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var p := Vector3(sx * size.x * 0.5, 0, sz * size.y * 0.5)
			MeshUtil.cylinder(d, p, p + Vector3(0, 1.5, 0), 0.02, 0.02, 6, pole, true)
			var top: Vector3 = p + Vector3(0, 1.5, 0)
			var dir := Vector3(0, 0, -sz) * 0.38
			MeshUtil.quad4(d, top + Vector3(0, -0.28, 0), top + Vector3(0, -0.28, 0) + dir, top + dir, top, flag)
			MeshUtil.quad4(d, top, top + dir, top + Vector3(0, -0.28, 0) + dir, top + Vector3(0, -0.28, 0), flag)
	var mi := MeshInstance3D.new()
	mi.name = "CornerFlags"
	mi.mesh = d.commit()
	mi.material_override = MaterialCache.vertex_color(0.8)
	return mi


static func _training_props(size: Vector2) -> Node3D:
	var n := Node3D.new()
	n.name = "TrainingProps"
	var d := MeshUtil.new_data()
	var cone := Color(1.0, 0.45, 0.05)
	# fileira de cones para drible e escada de agilidade
	for i: int in 8:
		var p := Vector3(-20 + i * 2.2, 0, -12)
		MeshUtil.cylinder(d, p, p + Vector3(0, 0.3, 0), 0.12, 0.015, 8, cone, true)
	for i: int in 6:
		var p := Vector3(10 + i * 0.6, 0.01, 12)
		MeshUtil.box(d, p, Vector3(0.02, 0.01, 0.4), Color(0.95, 0.85, 0.1))
	# barreira de bonecos para cobrança de falta
	for i: int in 4:
		var p := Vector3(-30, 0, -6 + i * 0.6)
		MeshUtil.box(d, p + Vector3(0, 0.9, 0), Vector3(0.12, 0.9, 0.22), Color(0.1, 0.35, 0.9))
		MeshUtil.sphere(d, p + Vector3(0, 1.95, 0), Vector3(0.12, 0.14, 0.12), 8, 5, Color(0.1, 0.35, 0.9))
	var mi := MeshInstance3D.new()
	mi.mesh = d.commit()
	mi.material_override = MaterialCache.vertex_color(0.7)
	n.add_child(mi)
	for s: float in [-1.0, 1.0]:
		var g: Node3D = GoalBuilder.build({"style": "treino"})
		g.position = Vector3(s * 18.0, 0, 20.0)
		g.rotation.y = 0.0 if s > 0 else PI
		n.add_child(g)
	return n
