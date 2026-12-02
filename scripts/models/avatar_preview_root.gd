class_name AvatarPreviewRoot
extends Node3D
## Cena de pré-visualização usada por AvatarCatalog.make_preview (criador de jogador): avatar, luz, câmera.
## `focus`: "body" (corpo inteiro), "head" (rosto/cabelo) ou "boots" (chuteiras).

var focus: String = "body"
var auto_rotate: bool = true
var age: float = 22.0
var avatar: PlayerAvatar
var camera: Camera3D
var _spin: float = 0.0


func setup(app: Dictionary, kit: Dictionary, age_years: float) -> void:
	age = age_years
	if camera == null:
		_build_stage()
	var a: Dictionary = app.duplicate()
	a["age"] = age_years
	avatar.build(a, kit, 0)
	_frame()


func _build_stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.58, 0.65)
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.6, -0.5, 0)
	key.light_energy = 1.25
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.3, 2.6, 0)
	rim.light_energy = 0.6
	rim.light_color = Color(0.8, 0.88, 1.0)
	add_child(rim)
	avatar = PlayerAvatar.new()
	avatar.name = "Avatar"
	add_child(avatar)
	camera = Camera3D.new()
	camera.fov = 30.0
	add_child(camera)
	camera.current = true


func _frame() -> void:
	var h: float = avatar.get_height()
	match focus:
		"head":
			_aim(Vector3(0, h - 0.12, -0.95), Vector3(0, h - 0.13, 0))
		"boots":
			_aim(Vector3(0.35, 0.35, -0.75), Vector3(0, 0.06, 0))
		_:
			_aim(Vector3(0, h * 0.55, -4.2), Vector3(0, h * 0.5, 0))


func _aim(pos: Vector3, target: Vector3) -> void:
	camera.transform = Transform3D(Basis.looking_at(target - pos, Vector3.UP), pos)


func _process(delta: float) -> void:
	if auto_rotate and avatar:
		_spin += delta * 0.5
		avatar.rotation.y = sin(_spin) * 0.6
