class_name GoalBuilder
extends RefCounted
## Gol com traves cilíndricas e rede (shader de ondulação). Espaço local: boca do gol na origem, largura ao longo
## de Z (de -3,66 a +3,66), a rede se estende para +X (para fora do campo). Para o gol de x = +52,5 use
## rotação 0; para x = -52,5 gire 180° em Y.
##   var g := GoalBuilder.build({"style": "padrao"})    # ou "madeira" (várzea), "treino" (mini)
##   GoalBuilder.shake_net(g, ponto_local, 1.0)           # ondulação ao tomar gol

const WIDTH := 7.32
const HEIGHT := 2.44
const POST_R := 0.06
static var _net_mat: ShaderMaterial


static func net_material() -> ShaderMaterial:
	if _net_mat == null:
		_net_mat = ShaderMaterial.new()
		_net_mat.shader = preload("res://scripts/models/shaders/net.gdshader")
	return _net_mat


static func build(cfg: Dictionary = {}) -> Node3D:
	var style: String = str(cfg.get("style", "padrao"))
	var w: float = float(cfg.get("width", WIDTH if style != "treino" else 3.0))
	var h: float = float(cfg.get("height", HEIGHT if style != "treino" else 1.2))
	var depth: float = float(cfg.get("depth", 2.0 if style == "padrao" else 1.2))
	var root := Node3D.new()
	root.name = "Goal"
	var frame := MeshUtil.new_data()
	var wood: bool = style == "madeira"
	var r: float = POST_R if not wood else 0.07
	var post_col := Color(0.96, 0.96, 0.96) if not wood else Color(0.48, 0.33, 0.2)
	var hw: float = w * 0.5
	var sides: int = 10 if not wood else 6
	# traves e travessão (borda interna nas medidas oficiais)
	for s: float in [-1.0, 1.0]:
		var z: float = s * (hw + r)
		MeshUtil.cylinder(frame, Vector3(0, 0, z), Vector3(0, h + r, z), r, r, sides, post_col, true)
	MeshUtil.cylinder(frame, Vector3(0, h + r, -hw - 2 * r), Vector3(0, h + r, hw + 2 * r), r, r, sides, post_col, true)
	if wood:
		MeshUtil.cylinder(frame, Vector3(0, h + r, -hw - 2 * r), Vector3(0, h + r * 0.6, -hw - 2 * r), r, r, 6, post_col)
	# suportes de trás (finos, escuros)
	var sup := Color(0.75, 0.75, 0.78)
	if not wood:
		for s: float in [-1.0, 1.0]:
			var z: float = s * (hw + r)
			MeshUtil.cylinder(frame, Vector3(0, h + r, z), Vector3(depth * 0.45, h * 0.85, z), 0.025, 0.025, 6, sup)
			MeshUtil.cylinder(frame, Vector3(depth * 0.45, h * 0.85, z), Vector3(depth, 0.02, z), 0.025, 0.025, 6, sup)
			MeshUtil.cylinder(frame, Vector3(0, 0.02, z), Vector3(depth, 0.02, z), 0.025, 0.025, 6, sup)
		MeshUtil.cylinder(frame, Vector3(depth, 0.02, -hw), Vector3(depth, 0.02, hw), 0.025, 0.025, 6, sup)
	var fm := MeshInstance3D.new()
	fm.name = "Frame"
	fm.mesh = frame.commit()
	fm.material_override = MaterialCache.vertex_color(0.5)
	root.add_child(fm)
	if style != "madeira" or bool(cfg.get("net", false)):
		root.add_child(_net(w, h, depth, hw))
	return root


static func _net(w: float, h: float, depth: float, hw: float) -> MeshInstance3D:
	# rede: teto, fundo (inclinado), laterais. UV em metros; UV2.x = quanto o vértice pode se mover.
	var d := MeshUtil.new_data()
	var n_w: int = 14
	var n_h: int = 5
	var n_d: int = 4
	var top_d: float = depth * 0.45
	# perfil (x, y) do topo até o chão, na lateral
	var prof: Array[Vector2] = []
	for i: int in n_d + 1:
		prof.append(Vector2(lerpf(0.0, top_d, float(i) / n_d), h))
	for i: int in range(1, n_h + 1):
		var t: float = float(i) / n_h
		prof.append(Vector2(lerpf(top_d, depth, t), lerpf(h, 0.0, t)))
	var acc := PackedFloat32Array([0.0])
	for i: int in range(1, prof.size()):
		acc.append(acc[i - 1] + prof[i].distance_to(prof[i - 1]))
	var grid: Array = []
	for j: int in prof.size():
		var row: Array = []
		for i: int in n_w + 1:
			var z: float = lerpf(-hw, hw, float(i) / n_w)
			var edge: float = 0.0 if (j == 0 or j == prof.size() - 1 or i == 0 or i == n_w) else 1.0
			var vi: int = d.add_vertex(Vector3(prof[j].x, prof[j].y, z), Color.WHITE, Vector2(z, acc[j]))
			row.append(vi)
			d.uvs[vi] = Vector2(z + hw, acc[j])
			_set_uv2(d, vi, edge)
		grid.append(row)
	for j: int in prof.size() - 1:
		for i: int in n_w:
			d.quad(grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i])
	# laterais: triângulo/trapézio entre a trave e o fundo
	for s: float in [-1.0, 1.0]:
		var z: float = s * hw
		var base: int = d.verts.size()
		var cnt: int = 0
		for j: int in prof.size():
			for k: int in 4:
				var x: float = lerpf(0.0, prof[j].x, float(k) / 3.0)
				var y: float = prof[j].y if j > 0 else h
				var vi: int = d.add_vertex(Vector3(x, lerpf(y, prof[j].y, 1.0), z), Color.WHITE, Vector2(x, y))
				var edge: float = 0.0 if (k == 0 or k == 3) else 0.6
				_set_uv2(d, vi, edge)
				cnt += 1
		for j: int in prof.size() - 1:
			for k: int in 3:
				var a: int = base + j * 4 + k
				if s > 0:
					d.quad(a, a + 1, a + 5, a + 4)
				else:
					d.quad(a, a + 4, a + 5, a + 1)
	var mi := MeshInstance3D.new()
	mi.name = "Net"
	var arr: Array = d.to_arrays()
	arr[Mesh.ARRAY_TEX_UV2] = _uv2s
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_uv2s = PackedVector2Array()
	mi.mesh = m
	mi.material_override = net_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static var _uv2s := PackedVector2Array()


static func _set_uv2(d: MeshUtil.MeshData, vi: int, movable: float) -> void:
	while _uv2s.size() <= vi:
		_uv2s.append(Vector2.ZERO)
	_uv2s[vi] = Vector2(movable, 0)


## Faz a rede ondular a partir de um ponto (coordenadas locais do gol). `strength` 0..1.5.
static func shake_net(goal: Node3D, local_point: Vector3, strength: float = 1.0) -> void:
	var net: MeshInstance3D = goal.get_node_or_null("Net") as MeshInstance3D
	if net == null:
		return
	var t: float = fmod(float(Time.get_ticks_msec()) / 1000.0, float(ProjectSettings.get_setting("rendering/limits/time/time_rollover_secs", 3600.0)))
	net.set_instance_shader_parameter("impact", Vector4(local_point.x, local_point.y, local_point.z, t))
	net.set_instance_shader_parameter("strength", strength)
