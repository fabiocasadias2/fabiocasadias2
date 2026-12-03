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
	if args.has("wire"):
		RenderingServer.set_debug_generate_wireframes(true)
		get_viewport().debug_draw = Viewport.DEBUG_DRAW_WIREFRAME
	if args.has("dbgnormal"):
		get_viewport().debug_draw = Viewport.DEBUG_DRAW_NORMAL_BUFFER
	if args.has("unshaded"):
		get_viewport().debug_draw = Viewport.DEBUG_DRAW_UNSHADED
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
	e.ambient_light_energy = 0.45
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.05
	we.environment = e
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, -40, 0)
	key.light_energy = 1.35
	key.light_color = Color(1.0, 0.96, 0.9)
	key.shadow_enabled = not args.has("noshadow")
	key.shadow_normal_bias = 2.5
	key.shadow_bias = 0.04
	key.directional_shadow_max_distance = 20.0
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
	if args.has("acc"):
		a["accessories"] = Array(str(args["acc"]).split(","))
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
	if args.has("hidebody"):
		av.body.visible = false
	if args.has("nohair") and av.hair:
		av.hair.visible = false
	if args.has("noshapes"):
		for mi: MeshInstance3D in [av.body, av.outfit]:
			for k: int in mi.get_blend_shape_count():
				mi.set_blend_shape_value(k, 0.0)
			if args.has("oneshape"):
				var si: int = mi.find_blend_shape_by_name(StringName(str(args["oneshape"])))
				if si >= 0:
					mi.set_blend_shape_value(si, 1.0)
	if args.has("coverz"):
		var cp: Vector4 = av.body.get_instance_shader_parameter("cover_params")
		cp.z = float(args["coverz"])
		av.body.set_instance_shader_parameter("cover_params", cp)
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


## Close de 3 vistas (frente, 3/4, perfil) para modelar o rosto: --age, --skin, --hair, --face.
func _view_close() -> void:
	var yaws: Array = [0.0, -0.65, -PI / 2]
	var h: float = 0.0
	for i: int in 3:
		var av: PlayerAvatar = _add(_app(), _kit(), Vector3(-0.3 + i * 0.3, 0, 0), yaws[i])
		h = av.get_head_transform().origin.y
	_look(Vector3(0, h - 0.02, 1.6), Vector3(0, h - 0.03, 0), 14.0)


## Uma cabeça bem de perto: --yaw=graus --fov=graus --dy=deslocamento vertical do alvo (m).
func _view_macro() -> void:
	var av: PlayerAvatar = _add(_app(), _kit(), Vector3.ZERO, deg_to_rad(float(args.get("yaw", 0.0))))
	var h: float = av.get_head_transform().origin.y + float(args.get("dy", 0.0))
	_look(Vector3(0, h, 1.2), Vector3(0, h, 0), float(args.get("fov", 9.0)))


func _view_idades() -> void:
	var ages: Array = [15.0, 18.0, 26.0, 38.0]
	for i: int in 4:
		var app: Dictionary = _app({"beard": "nenhuma" if i < 2 else ("barba_curta" if i == 3 else "rala")})
		_add(app, _kit(), Vector3(-1.5 + i * 1.0, 0, 0), -0.25, ages[i])
	_look(Vector3(0, 1.05, 6.6), Vector3(0, 0.92, 0), 30.0)


func _view_lods() -> void:
	for i: int in 3:
		_add(_app(), _kit(), Vector3(-0.9 + i * 0.9, 0, 0), -0.4, -1.0, i)
	_look(Vector3(0, 1.0, 5.0), Vector3(0, 0.88, 0), 30.0)


## Corte único em 8 cores/tons de pele (a última cabeça é o veterano: entradas e grisalho).
func _view_cabelos() -> void:
	var colors: Array = ["#16110d", "#3b2416", "#5c3a21", "#8a5a35", "#c9a25a", "#a4421f", "#efe9d8", "#3b2416"]
	for k: int in 8:
		_add(_app({"hair_style": "curto", "hair_color": colors[k], "skin_tone": (k * 3) % 10, "seed": 7}),
			_kit(), Vector3(-1.05 + float(k) * 0.3, 0, 0), -0.35 + 0.1 * float(k % 3), 40.0 if k == 7 else 22.0)
	_look(Vector3(0, 1.62, 2.9), Vector3(0, 1.58, 0), 28.0)


func _view_rostos() -> void:
	var faces: Array = AvatarCatalog.ids("faces")
	var beards: Array = ["nenhuma", "rala", "cavanhaque", "bigode", "barba_curta", "barba_cheia", "nenhuma", "contorno",
		"nenhuma", "costeletas", "barba_lenhador", "nenhuma"]
	var noses: Array = AvatarCatalog.ids("noses")
	var row: int = int(args.get("row", 0))
	for k: int in 6:
		var i: int = row * 6 + k
		var x: float = -0.9 + float(k) * 0.36
		var y: float = 0.0
		_add(_app({"face": faces[i], "skin_tone": (i * 7) % 10, "beard": beards[i % beards.size()],
			"nose": noses[i % noses.size()], "hair_style": ["militar", "raspado", "cacheado_curto", "topete"][i % 4],
			"brows": ["fina", "media", "grossa", "arqueada", "reta"][i % 5]}), _kit(), Vector3(x, y, 0), -0.3, 26.0)
	_look(Vector3(0, 1.62, 2.5), Vector3(0, 1.6, 0), 30.0)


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
		var av: PlayerAvatar = _add(_app({"boots": boots[i]}), _kit(), Vector3(-1.9 + float(i % 6) * 0.76, 0, -float(i / 6) * 1.1), -0.9, 24.0)
		av.set_bone_rotation("ThighR", Quaternion(Vector3.RIGHT, 0.2))
	_look(Vector3(0, 0.9, 4.6), Vector3(0, 0.12, -0.5), 30.0)


## Calçados de perto (sem o corpo): os 6 modelos de lado (--sola=0) ou a sola de frente para a câmera (--sola=1).
func _view_calcados() -> void:
	# chuteira única em 6 cores (decisão do dono: só a cor/pintura muda)
	var kinds: Array = [CgBoot.BOOT_KIND, CgBoot.BOOT_KIND, CgBoot.BOOT_KIND, CgBoot.BOOT_KIND, CgBoot.BOOT_KIND,
		CgBoot.BOOT_KIND]
	var cols: Array = [["#111111", "#f2c200"], ["#e8e8e8", "#c8102e"], ["#ff5a00", "#111111"], ["#1d3fbf", "#ffffff"],
		["#c9b8f0", "#f4f4f4"], ["#d7ff3a", "#111111"]]
	var sole: bool = int(args.get("sola", 0)) == 1
	for c: Node in get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is PlaneMesh:
			c.visible = not sole
	for i: int in kinds.size():
		var mi := MeshInstance3D.new()
		mi.mesh = CgAssets.piece(kinds[i], 0)
		mi.material_override = PlayerAvatar.outfit_material()
		mi.set_instance_shader_parameter("boots_color", Color(cols[i][0]))
		mi.set_instance_shader_parameter("boots2", Color(cols[i][1]))
		mi.set_instance_shader_parameter("sole_color", Color(cols[i][1]).lerp(Color.WHITE, 0.3))
		mi.set_instance_shader_parameter("kit_params", Vector4(0, [1, 0, 2, 5, 0, 0][i], 0, 0))
		content.add_child(mi)
		var col: int = i % 3
		var row: int = i / 3
		var x: float = -0.62 + float(col) * 0.62
		var y: float = 0.40 - float(row) * 0.28
		if sole:
			# só o pé esquerdo (x < 0) aparece: sola virada para a câmera
			mi.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(x + 0.1, y + 0.03, 0.0))
		else:
			mi.transform = Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(x - 0.02, y - 0.05, 0.0))
		var l := Label3D.new()
		l.text = "chuteira " + str(cols[i][0])
		l.font_size = 30
		l.pixel_size = 0.0009
		l.position = Vector3(x, y + 0.13, 0.05)
		content.add_child(l)
	_look(Vector3(0.05, 0.27, 1.7), Vector3(0.05, 0.25, 0), 36.0)


## Peças de roupa cruas (sem corpo/esqueleto), lado a lado: --pecas=shorts,socks,socks_high
func _view_pecas() -> void:
	var ids: Array = Array(str(args.get("pecas", "socks,socks_high")).split(","))
	for i: int in ids.size():
		var mi := MeshInstance3D.new()
		var body_part: bool = ids[i] == "body"
		mi.mesh = CgAssets.body(0) if body_part else CgAssets.piece(ids[i], 0)
		mi.material_override = PlayerAvatar.body_material() if body_part else PlayerAvatar.outfit_material()
		mi.set_instance_shader_parameter("socks_color", Color("#c8102e"))
		if body_part:
			mi.set_instance_shader_parameter("cover_params", Vector4(0.36, 0.29, float(args.get("coverz", 0.43)), 1.0))
		mi.position = Vector3(float(args.get("pecas_dx", 0.5)) * (float(i) - 0.5 * float(ids.size() - 1)), 0, 0)
		content.add_child(mi)
	_look(Vector3(0, 0.6, 3.0), Vector3(0, 0.4, 0), 30.0)


func _view_menu() -> void:
	var a: PlayerAvatar = _add(_app(), _kit(), Vector3.ZERO, -0.15, 19.0)
	# pose de menu: braços relaxados atrás/ao lado do corpo
	a.set_bone_rotation("UpperArmL", Quaternion(Vector3.BACK, 0.45) * Quaternion(Vector3.RIGHT, -0.12))
	a.set_bone_rotation("UpperArmR", Quaternion(Vector3.BACK, -0.45) * Quaternion(Vector3.RIGHT, -0.18))
	a.set_bone_rotation("ForearmL", Quaternion(Vector3.RIGHT, 0.25))
	a.set_bone_rotation("ForearmR", Quaternion(Vector3.RIGHT, 0.25))
	a.set_bone_rotation("ThighL", Quaternion(Vector3.BACK, 0.05))
	a.set_bone_rotation("ThighR", Quaternion(Vector3.BACK, -0.05))
	_look(Vector3(0, 1.0, 4.4), Vector3(0, 0.88, 0), 30.0)


## Comparação com o modelo-alvo do dono (referencias/telas/modelo_jogador_alvo.jpg): em pé, braços para trás,
## camisa amarela gola V com frisos pretos, calção e meiões pretos, chuteira lilás. --ax/--az ajustam os braços.
func _view_alvo() -> void:
	var kit: Dictionary = _kit({"primary": "#eab600", "secondary": "#111111", "accent": "#111111", "number": 11,
		"shorts": "#141414", "socks": "#141414", "collar": "v"})
	var a: PlayerAvatar = _add(_app({"boots": "roxa_galaxia", "boots_color": "#9d8fd6", "hair_color": "#1d1410",
		"skin_tone": int(args.get("skin", 3)), "brows": "grossa"}), kit, Vector3.ZERO, 0.0, float(args.get("age", 20)))
	var ax: float = float(args.get("ax", -0.35))
	var az: float = float(args.get("az", 0.86))
	a.set_bone_rotation("UpperArmL", Quaternion(Vector3.BACK, az) * Quaternion(Vector3.RIGHT, ax))
	a.set_bone_rotation("UpperArmR", Quaternion(Vector3.BACK, -az) * Quaternion(Vector3.RIGHT, ax))
	a.set_bone_rotation("ForearmL", Quaternion(Vector3.UP, float(args.get("fy", 0.9))) * Quaternion(Vector3.RIGHT, float(args.get("fx", -0.6))))
	a.set_bone_rotation("ForearmR", Quaternion(Vector3.UP, -float(args.get("fy", 0.9))) * Quaternion(Vector3.RIGHT, float(args.get("fx", -0.6))))
	var th: float = float(args.get("th", -0.11))
	a.set_bone_rotation("ThighL", Quaternion(Vector3.BACK, th))
	a.set_bone_rotation("ThighR", Quaternion(Vector3.BACK, -th))
	_look(Vector3(0, 1.2, 5.6), Vector3(0, 0.86, 0), 25.0)


func _view_poses() -> void:
	var names: Array = ["debug", "run", "shoot", "slide_tackle", "celebrate_ajoelhado_rezando"]
	if args.has("anim"):
		names = [str(args["anim"])]
	if args.has("anims"):
		names = Array(str(args["anims"]).split(","))
	for i: int in names.size():
		var av: PlayerAvatar = _add(_app(), _kit(), Vector3(-2.0 + i * 1.0, 0, 0), -0.7, 22.0)
		if names[i] == "debug":
			av.debug_pose()
			continue
		var an := PlayerAnimator.new()
		content.add_child(an)
		an.setup(av)
		if names[i] == "run":
			an.set_locomotion(Vector3(0, 0, -6.0), false, false)
		else:
			an.play(names[i], {})
		an.set_meta("t", float(args.get("t", 0.45)))
	_look(Vector3(0, 1.0, 6.6), Vector3(0, 0.75, 0), 32.0)
	await get_tree().create_timer(0.05).timeout
	for c: Node in content.get_children():
		if c is PlayerAnimator:
			c.set_process(false)
			var t: float = float(c.get_meta("t"))
			var steps: int = int(t / (1.0 / 60.0))
			for s: int in steps:
				c._process(1.0 / 60.0)
