extends Node3D
## Lookdev do jogador (Agente 3B): estúdio com luz de 3 pontos para conferir o modelo semi-realista.
## tools/screenshot.sh res://scenes/dev/player_lookdev.tscn /tmp/x.png 3 1600x900 --view=<vista>
## Vistas: frente (frente/3/4/perfil/costas), rosto (close frente e 3/4), idades (15/18/25/35), cabelos (16),
## rostos (12), uniformes (kits + goleiro), chuteiras, menu (pose de menu como a tela de UPGRADE),
## poses (debug_pose + ações do PlayerAnimator), lods (LOD0/1/2 lado a lado).
## Args: --age=N  --hair=id  --face=id  --skin=0..9  --lod=0..2  --anim=nome --t=segundos

const BG_TOP := Color(0.05, 0.07, 0.16)
const BG_BOT := Color(0.13, 0.16, 0.3)

var args: Dictionary = {}
var cam: Camera3D
var content: Node3D


func _ready() -> void:
	args = DevTools.args if DevTools else {}
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 30.0
	content = Node3D.new()
	add_child(content)
	_lights()
	var v: String = str(args.get("view", "frente"))
	call("_view_" + v) if has_method("_view_" + v) else _view_frente()


func _lights() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = BG_BOT
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.6, 0.75)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.05
	we.environment = e
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, -40, 0)
	key.light_energy = 1.7
	key.light_color = Color(1.0, 0.96, 0.9)
	key.shadow_enabled = true
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, 50, 0)
	fill.light_energy = 0.45
	fill.light_color = Color(0.75, 0.82, 1.0)
	add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 160, 0)
	rim.light_energy = 1.1
	rim.light_color = Color(0.75, 0.85, 1.0)
	add_child(rim)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.1, 0.12, 0.2)
	fm.roughness = 0.8
	floor_mi.material_override = fm
	add_child(floor_mi)


func _app(over: Dictionary = {}) -> Dictionary:
	var a: Dictionary = {"skin_tone": int(args.get("skin", 4)), "hair_style": str(args.get("hair", "militar")),
		"hair_color": "#2a1a10", "face": str(args.get("face", "oval")), "eye_color": "#5e3b1d", "brows": "media",
		"nose": "medio", "beard": "nenhuma", "body_build": "atletico", "boots": "laranja_fogo"}
	for k: Variant in over:
		a[k] = over[k]
	return a


func _kit(over: Dictionary = {}) -> Dictionary:
	var k: Dictionary = {"primary": "#f2c200", "secondary": "#111111", "accent": "#111111", "pattern": "liso",
		"number": 11, "name": "SILVA", "shorts": "#151515", "socks": "#151515"}
	for x: Variant in over:
		k[x] = over[x]
	return k


func _add(app: Dictionary, kit: Dictionary, pos: Vector3, yaw: float = 0.0, age: float = -1.0, lod: int = -1) -> PlayerAvatar:
	var av := PlayerAvatar.new()
	content.add_child(av)
	var a: Dictionary = app.duplicate()
	a["age"] = age if age > 0.0 else float(args.get("age", 17))
	av.build(a, kit, lod if lod >= 0 else int(args.get("lod", 0)))
	av.position = pos
	av.rotation.y = yaw + PI
	return av


func _look(from: Vector3, to: Vector3, fov: float = 30.0) -> void:
	cam.fov = fov
	cam.position = from
	cam.look_at(to)


func _view_frente() -> void:
	var yaws: Array = [0.0, -0.6, -PI / 2, PI]
	for i: int in 4:
		_add(_app(), _kit(), Vector3(-1.95 + i * 1.3, 0, 0), yaws[i])
	_look(Vector3(0, 1.0, 7.4), Vector3(0, 0.88, 0), 30.0)


func _view_rosto() -> void:
	var a: PlayerAvatar = _add(_app(), _kit(), Vector3(-0.17, 0, 0), 0.0)
	var b: PlayerAvatar = _add(_app(), _kit(), Vector3(0.17, 0, 0), -0.6)
	var h: float = a.get_head_transform().origin.y
	_look(Vector3(0, h - 0.02, 1.25), Vector3(0, h - 0.03, 0), 20.0)


func _view_idades() -> void:
	var ages: Array = [15.0, 18.0, 25.0, 35.0]
	for i: int in 4:
		var app: Dictionary = _app({"beard": "nenhuma" if i < 2 else ("barba_curta" if i == 3 else "rala")})
		_add(app, _kit(), Vector3(-1.5 + i * 1.0, 0, 0), -0.25, ages[i])
	_look(Vector3(0, 1.05, 6.6), Vector3(0, 0.92, 0), 30.0)


func _view_lods() -> void:
	for i: int in 3:
		_add(_app(), _kit(), Vector3(-0.9 + i * 0.9, 0, 0), -0.4, -1.0, i)
	_look(Vector3(0, 1.0, 5.0), Vector3(0, 0.88, 0), 30.0)


func _view_cabelos() -> void:
	var styles: Array = HairBuilder.STYLES
	var colors: Array = ["#1a120c", "#3b2416", "#6b4a2b", "#c9a15c", "#151515", "#8a3b1c", "#2a1a10", "#e8d6a0"]
	for i: int in styles.size():
		var x: float = -1.05 + float(i % 8) * 0.3
		var y: float = 0.0 if i < 8 else -0.36
		var av: PlayerAvatar = _add(_app({"hair_style": styles[i], "hair_color": colors[i % colors.size()],
			"skin_tone": (i * 3) % 10}), _kit(), Vector3(x, y, 0), -0.35 + 0.1 * float(i % 3), 24.0)
		av.scale = Vector3.ONE
	_look(Vector3(0, 1.3, 3.1), Vector3(0, 1.29, 0), 30.0)


func _view_rostos() -> void:
	var faces: Array = AvatarCatalog.ids("faces")
	var beards: Array = ["nenhuma", "rala", "cavanhaque", "bigode", "barba_curta", "barba_cheia", "nenhuma", "contorno",
		"nenhuma", "costeletas", "barba_lenhador", "nenhuma"]
	var noses: Array = AvatarCatalog.ids("noses")
	for i: int in faces.size():
		var x: float = -0.9 + float(i % 6) * 0.36
		var y: float = 0.0 if i < 6 else -0.42
		_add(_app({"face": faces[i], "skin_tone": (i * 7) % 10, "beard": beards[i % beards.size()],
			"nose": noses[i % noses.size()], "hair_style": ["militar", "raspado", "cacheado_curto", "topete"][i % 4],
			"brows": ["fina", "media", "grossa", "arqueada", "reta"][i % 5]}), _kit(), Vector3(x, y, 0), -0.3, 26.0)
	_look(Vector3(0, 1.22, 3.3), Vector3(0, 1.22, 0), 30.0)


func _view_uniformes() -> void:
	var kits: Array = [
		_kit({"primary": "#c8102e", "secondary": "#ffffff", "pattern": "listras_verticais", "shorts": "#ffffff", "socks": "#c8102e"}),
		_kit({"primary": "#1f5fd1", "secondary": "#ffffff", "pattern": "listras_horizontais", "shorts": "#1f5fd1", "socks": "#ffffff"}),
		_kit({"primary": "#ffffff", "secondary": "#111111", "accent": "#111111", "pattern": "faixa_diagonal", "shorts": "#111111", "socks": "#ffffff"}),
		_kit({"primary": "#0e7a3a", "secondary": "#f2c200", "pattern": "meio_a_meio", "shorts": "#ffffff", "socks": "#0e7a3a"}),
		_kit({"primary": "#111111", "secondary": "#e03a12", "accent": "#e03a12", "pattern": "aros", "shorts": "#111111", "socks": "#111111"}),
		AvatarCatalog.goalkeeper_kit(_kit()),
	]
	for i: int in kits.size():
		_add(_app({"skin_tone": (i * 3) % 10}), kits[i], Vector3(-2.1 + i * 0.84, 0, 0), -0.3 if i % 2 == 0 else 0.3, 24.0)
	_look(Vector3(0, 1.0, 7.8), Vector3(0, 0.88, 0), 30.0)


func _view_chuteiras() -> void:
	var boots: Array = AvatarCatalog.ids("boots")
	for i: int in boots.size():
		var av: PlayerAvatar = _add(_app({"boots": boots[i]}), _kit(), Vector3(-1.5 + float(i % 6) * 0.6, 0, -float(i / 6) * 0.9), -0.9, 24.0)
		av.set_bone_rotation("ThighR", Quaternion(Vector3.RIGHT, 0.2))
	_look(Vector3(0, 0.75, 3.6), Vector3(0, 0.05, -0.4), 30.0)


func _view_menu() -> void:
	var a: PlayerAvatar = _add(_app(), _kit(), Vector3.ZERO, -0.15, 19.0)
	# pose de menu: braços relaxados atrás/ao lado do corpo
	a.set_bone_rotation("UpperArmL", Quaternion(Vector3.BACK, 0.28) * Quaternion(Vector3.RIGHT, -0.12))
	a.set_bone_rotation("UpperArmR", Quaternion(Vector3.BACK, -0.28) * Quaternion(Vector3.RIGHT, -0.12))
	a.set_bone_rotation("ForearmL", Quaternion(Vector3.RIGHT, 0.25))
	a.set_bone_rotation("ForearmR", Quaternion(Vector3.RIGHT, 0.25))
	a.set_bone_rotation("ThighL", Quaternion(Vector3.BACK, 0.05))
	a.set_bone_rotation("ThighR", Quaternion(Vector3.BACK, -0.05))
	_look(Vector3(0, 1.0, 4.4), Vector3(0, 0.88, 0), 30.0)


func _view_poses() -> void:
	var names: Array = ["debug", "run", "shoot", "slide_tackle", "celebrate_ajoelhado_rezando"]
	if args.has("anim"):
		names = [str(args["anim"])]
	for i: int in names.size():
		var av: PlayerAvatar = _add(_app(), _kit(), Vector3(-2.0 + i * 1.0, 0, 0), -0.7, 22.0)
		if names[i] == "debug":
			av.debug_pose()
			continue
		var an := PlayerAnimator.new()
		av.add_child(an)
		an.setup(av)
		if names[i] == "run":
			an.set_locomotion(Vector3(0, 0, -6.0), false, false)
		else:
			an.play(names[i], {})
		an.set_meta("t", float(args.get("t", 0.45)))
	_look(Vector3(0, 1.0, 6.6), Vector3(0, 0.75, 0), 32.0)
	await get_tree().create_timer(0.05).timeout
	for av: Node in content.get_children():
		for c: Node in av.get_children():
			if c is PlayerAnimator:
				c.set_process(false)
				var t: float = float(c.get_meta("t"))
				var steps: int = int(t / (1.0 / 60.0))
				for s: int in steps:
					c._process(1.0 / 60.0)
