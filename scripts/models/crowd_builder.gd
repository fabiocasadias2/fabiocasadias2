class_name CrowdBuilder
extends RefCounted
## Torcida com MultiMeshInstance3D (1 quad por torcedor, silhueta no shader). Barato: 2 triângulos/pessoa.
##   var crowd := CrowdBuilder.build(seats, facings, {"home_colors": [...], "away_colors": [...],
##                                    "density": 0.7, "quality": 1, "away_sector": func(pos) -> bool})
##   crowd.set_excitement(1.0)   # gol! (volta sozinho para o nível base em ~6 s; use hold=true para manter)
## A densidade final = density * Settings.graphics.crowd_density; teto por qualidade: 5000/10000/18000 pessoas.

const MAX_BY_QUALITY: Array[int] = [5000, 10000, 18000]
const PERSON_SIZE := Vector2(0.6, 1.0)
static var _quad: QuadMesh


class Crowd extends MultiMeshInstance3D:
	var material: ShaderMaterial
	var base_excitement: float = 0.0
	var excitement: float = 0.0
	var hold: bool = false

	## 0 = calma, 1 = explosão de gol. Decai para `base_excitement` se `hold_level` for false.
	func set_excitement(v: float, hold_level: bool = false) -> void:
		excitement = clampf(v, 0.0, 1.0)
		hold = hold_level
		if material:
			material.set_shader_parameter("excitement", excitement)

	## Aplausos (0..1), independente dos pulos.
	func set_clap(v: float) -> void:
		if material:
			material.set_shader_parameter("clap", clampf(v, 0.0, 1.0))

	func person_count() -> int:
		return multimesh.instance_count if multimesh else 0

	func _process(delta: float) -> void:
		if hold or excitement <= base_excitement:
			return
		excitement = maxf(base_excitement, excitement - delta / 6.0)
		if material:
			material.set_shader_parameter("excitement", excitement)


static func quad() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = PERSON_SIZE
		_quad.center_offset = Vector3(0, PERSON_SIZE.y * 0.5, 0)
	return _quad


static func build(seats: PackedVector3Array, facings: PackedVector3Array, opts: Dictionary = {}) -> Crowd:
	var crowd := Crowd.new()
	crowd.name = "Crowd"
	var quality: int = clampi(int(opts.get("quality", 1)), 0, 2)
	var dens: float = float(opts.get("density", 1.0))
	if Settings:
		dens *= float(Settings.graphics.get("crowd_density", 0.6))
	var max_n: int = mini(int(MAX_BY_QUALITY[quality] * clampf(dens, 0.0, 1.0)), seats.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = int(opts.get("seed", 1234))
	# escolhe assentos uniformemente
	var idx: Array[int] = []
	for i: int in seats.size():
		idx.append(i)
	for i: int in range(idx.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: int = idx[i]
		idx[i] = idx[j]
		idx[j] = t
	idx.resize(max_n)
	idx.sort()
	var home: Array = opts.get("home_colors", ["#c8102e", "#ffffff"])
	var away: Array = opts.get("away_colors", ["#1f5fd1", "#ffffff"])
	var away_fn: Callable = opts.get("away_sector", Callable())
	var civil: Array[Color] = [Color(0.92, 0.92, 0.92), Color(0.12, 0.12, 0.13), Color(0.35, 0.36, 0.4), Color(0.2, 0.25, 0.4)]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad()
	mm.instance_count = idx.size()
	for k: int in idx.size():
		var i: int = idx[k]
		var p: Vector3 = seats[i]
		var f: Vector3 = facings[i] if i < facings.size() else -p.normalized()
		f.y = 0.0
		f = f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD
		var basis := Basis.looking_at(-f, Vector3.UP)
		var s: float = rng.randf_range(0.9, 1.08)
		mm.set_instance_transform(k, Transform3D(basis.scaled(Vector3(s, s, s)), p + Vector3(rng.randf_range(-0.08, 0.08), 0, 0)))
		var is_away: bool = away_fn.is_valid() and bool(away_fn.call(p))
		var pal: Array = away if is_away else home
		var c: Color
		var r: float = rng.randf()
		if r < 0.62:
			c = Color(str(pal[0]))
		elif r < 0.8:
			c = Color(str(pal[1 % pal.size()]))
		else:
			c = civil[rng.randi_range(0, civil.size() - 1)]
		c = c.darkened(rng.randf_range(0.0, 0.18))
		mm.set_instance_color(k, c)
		mm.set_instance_custom_data(k, Color(rng.randf(), rng.randf(), rng.randf(), 1.0 if not is_away else 0.35))
	crowd.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/models/shaders/crowd.gdshader")
	crowd.material_override = mat
	crowd.material = mat
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return crowd
