extends Node3D
## Laboratório do gerador (Agente 3D): gera e mostra a malha em material de argila para conferir a geometria.
## xvfb-run ... /opt/godot47 --path . res://tests/dev/chargen_lab.tscn -- --shot=/tmp/x.png --shot-delay=1
##   --view=front|side|back|34|head|head34|headside|hands|feet|top --lod=0..2 --young=0..1 --pose=1 --wire=1

var args: Dictionary = {}
var cam: Camera3D


func _ready() -> void:
	args = DevTools.args if DevTools else {}
	var lod: int = int(args.get("lod", 0))
	var p: Dictionary = {}
	for k: String in ["young", "bulk", "slim", "jaw_wide", "nose_big", "mature", "aged"]:
		if args.has(k):
			p[k] = float(args[k])
	var t0: int = Time.get_ticks_msec()
	var res: Dictionary = CgBuild.run(p, lod)
	var arr: Array = CgBuild.surface_arrays(res)
	print("LAB: %d vértices, %d tri, %d ms" % [(arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(),
		(arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, Time.get_ticks_msec() - t0])
	var m := ArrayMesh.new()
	var a2: Array = arr.duplicate()
	a2[Mesh.ARRAY_BONES] = null
	a2[Mesh.ARRAY_WEIGHTS] = null
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2, [], {}, CgBuild.SURFACE_FLAGS)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.78, 0.62, 0.52)
	mat.roughness = 0.6
	if args.has("vcol"):
		mat.vertex_color_use_as_albedo = true
	mi.material_override = mat
	add_child(mi)
	if args.has("wire"):
		var mw := MeshInstance3D.new()
		mw.mesh = m
		var wm := StandardMaterial3D.new()
		wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wm.albedo_color = Color(0, 0, 0)
		wm.wireframe = true
		mw.material_override = wm
		add_child(mw)
	_env()
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	var v: String = str(args.get("view", "front"))
	var top: float = 1.8
	match v:
		"front":
			_aim(Vector3(0, 0.95, -4.6), Vector3(0, 0.92, 0), 26)
		"back":
			_aim(Vector3(0, 0.95, 4.6), Vector3(0, 0.92, 0), 26)
		"side":
			_aim(Vector3(4.6, 0.95, 0), Vector3(0, 0.92, 0), 26)
		"34":
			_aim(Vector3(2.6, 1.3, -3.8), Vector3(0, 0.92, 0), 26)
		"head":
			_aim(Vector3(0, 1.69, -0.75), Vector3(0, 1.66, 0), 24)
		"head34":
			_aim(Vector3(0.42, 1.70, -0.62), Vector3(0, 1.66, 0), 24)
		"headside":
			_aim(Vector3(0.75, 1.68, 0.0), Vector3(0, 1.66, 0), 24)
		"eye":
			_aim(Vector3(0.06, 1.70, -0.30), Vector3(0.03, 1.682, -0.07), 24)
		"mouth":
			_aim(Vector3(0.05, 1.62, -0.33), Vector3(0.0, 1.605, -0.08), 24)
		"noseside":
			_aim(Vector3(0.45, 1.63, -0.07), Vector3(0, 1.63, -0.07), 20)
		"torso":
			_aim(Vector3(0.6, 1.4, -1.6), Vector3(0, 1.25, 0), 30)
		"hands":
			_aim(Vector3(0.75, 0.9, -0.55), Vector3(0.42, 0.82, 0), 30)
		"feet":
			_aim(Vector3(0.6, 0.3, -0.6), Vector3(0.1, 0.06, -0.05), 32)
		"top":
			_aim(Vector3(0, 3.5, -0.01), Vector3(0, 1.0, 0), 30)


func _aim(pos: Vector3, tgt: Vector3, fov: float) -> void:
	cam.fov = fov
	cam.transform = Transform3D(Basis.looking_at(tgt - pos, Vector3.UP), pos)


func _env() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.16, 0.18, 0.24)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.62, 0.7)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = e
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, -35, 0)
	key.light_energy = 1.3
	key.shadow_enabled = true
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 150, 0)
	rim.light_energy = 0.7
	add_child(rim)
