extends Node3D
## Vitrine dos modelos (Modelador). Vistas: --view=<nome> (via tools/screenshot.sh ... --view=hair) ou teclas
## 1..0 / setas na janela. Vistas: referencias, idades, cabelos, rostos, barbas, chuteiras, uniformes, outros,
## rig, rosto, arena_moderna, estadio_classico, estadio_pequeno, varzea, ct_treino, noite, torcida.

const VIEWS: Array[String] = ["referencias", "idades", "cabelos", "rostos", "barbas", "chuteiras", "uniformes",
	"outros", "rig", "rosto", "arena_moderna", "estadio_classico", "estadio_pequeno", "varzea", "ct_treino", "noite",
	"torcida", "bola_gol"]

var view: String = "referencias"
var cam: Camera3D
var content: Node3D
var env_node: WorldEnvironment
var sun: DirectionalLight3D
var label: Label
var _crowd: CrowdBuilder.Crowd


func _ready() -> void:
	var args: Dictionary = DevTools.args if DevTools else {}
	view = str(args.get("view", SceneRouter.payload.get("view", "referencias") if SceneRouter.payload is Dictionary else "referencias"))
	cam = Camera3D.new()
	cam.name = "Camera"
	add_child(cam)
	cam.current = true
	var ui := CanvasLayer.new()
	add_child(ui)
	label = Label.new()
	label.position = Vector2(12, 8)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	ui.add_child(label)
	_show(view)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed:
		var i: int = VIEWS.find(view)
		if ev.keycode == KEY_RIGHT:
			_show(VIEWS[(i + 1) % VIEWS.size()])
		elif ev.keycode == KEY_LEFT:
			_show(VIEWS[(i - 1 + VIEWS.size()) % VIEWS.size()])
		elif ev.keycode == KEY_SPACE and _crowd:
			_crowd.set_excitement(1.0)


func _clear() -> void:
	for n: Node in [content, env_node, sun]:
		if n:
			n.queue_free()
	content = Node3D.new()
	content.name = "Content"
	add_child(content)
	_crowd = null


func _studio(night: bool = false) -> void:
	env_node = WorldEnvironment.new()
	env_node.environment = StadiumBuilder.make_environment("noite" if night else "dia", false)
	add_child(env_node)
	sun = StadiumBuilder.make_sun("noite" if night else "dia")
	add_child(sun)
	var floor_d := MeshUtil.new_data()
	MeshUtil.plane(floor_d, Vector3.ZERO, Vector2(40, 40), Color(0.28, 0.45, 0.25))
	var fl := MeshInstance3D.new()
	fl.mesh = floor_d.commit()
	fl.material_override = MaterialCache.vertex_color()
	content.add_child(fl)


func _avatar(app: Dictionary, kit: Dictionary, pos: Vector3, age: float = 24.0, yaw: float = 0.0, lod: int = 0) -> PlayerAvatar:
	var a := PlayerAvatar.new()
	content.add_child(a)
	var ap: Dictionary = app.duplicate()
	ap["age"] = age
	a.build(ap, kit, lod)
	a.position = pos
	a.rotation.y = yaw
	return a


func _label3d(text: String, pos: Vector3, size: int = 48) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.004
	l.outline_size = 10
	l.position = pos
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	content.add_child(l)


## Grade de cabeças (vista ortográfica): linhas de baixo ficam mais perto da câmera e escondem os corpos de cima.
func _grid_avatar(app: Dictionary, kit: Dictionary, i: int, cols: int, age: float, yaw: float) -> PlayerAvatar:
	var c: int = i % cols
	var r: int = i / cols
	var a := _avatar(app, kit, Vector3((float(cols - 1) * 0.5 - c) * 0.62, -r * 0.52, -r * 0.9), age, yaw)
	a.get_node("Rig/Skeleton/Body").set_instance_shader_parameter("kit_params", Vector4(0, 0.3, 0.24, 0.48))
	return a


func _grid_camera(cols: int, rows: int) -> void:
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(rows * 0.52, cols * 0.62 * 720.0 / 1280.0) + 0.25
	cam.position = Vector3(0, 1.62 - (rows - 1) * 0.26 + 0.05, -10)
	cam.rotation = Vector3.ZERO
	cam.rotation.y = PI


func _look(from: Vector3, to: Vector3, fov: float = 40.0) -> void:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.position = from
	cam.fov = fov
	cam.look_at(to, Vector3.UP)


func _show(v: String) -> void:
	view = v
	_clear()
	label.text = "Vitrine de modelos — %s   (←/→ troca a vista)" % v
	var base: Dictionary = AppearanceIds.default_appearance()
	var kit: Dictionary = AvatarCatalog.default_kit()
	match v:
		"referencias":
			_studio()
			var plain := {"primary": "#f2f2f2", "secondary": "#f2f2f2", "accent": "#9a9a9a", "pattern": "liso", "number": 10,
				"shorts": "#f2f2f2", "socks": "#f2f2f2"}
			var b2: Dictionary = base.duplicate()
			b2["hair_style"] = "topete"
			b2["boots"] = "controle_branca"
			b2["height_cm"] = 0
			_avatar(b2, plain, Vector3(0.5, 0, 0), 15.0)
			_avatar(b2, plain, Vector3(-0.5, 0, 0), 18.0)
			_label3d("15 anos", Vector3(0.5, 1.95, 0), 24)
			_label3d("18 anos", Vector3(-0.5, 1.95, 0), 24)
			_look(Vector3(0, 1.05, -4.6), Vector3(0, 0.95, 0), 38)
		"idades":
			_studio()
			var ages: Array[float] = [12.0, 15.0, 18.0, 25.0, 35.0, 40.0]
			for i: int in ages.size():
				var app: Dictionary = base.duplicate()
				app["beard"] = "barba_curta" if ages[i] >= 25 else "nenhuma"
				app["hair_style"] = "ondulado_medio"
				_avatar(app, kit, Vector3((i - 2.5) * 0.85, 0, 0), ages[i])
				_label3d("%d anos" % int(ages[i]), Vector3((i - 2.5) * 0.85, 2.05, 0), 32)
			_look(Vector3(0, 1.1, -6.2), Vector3(0, 0.95, 0), 40)
		"cabelos":
			_studio()
			var styles: Array = AvatarCatalog.ids("hair_styles")
			for i: int in styles.size():
				var app: Dictionary = base.duplicate()
				app["hair_style"] = styles[i]
				app["skin_tone"] = [1, 4, 7, 2, 8, 5, 9, 3][i % 8]
				app["hair_color"] = ["#16110d", "#3b2416", "#5c3a21", "#c9a25a", "#a4421f", "#16110d", "#efe9d8", "#8a5a35"][i % 8]
				var a := _grid_avatar(app, kit, i, 4, 22.0, 0.5 if i % 2 == 0 else -0.5)
				_label3d(AvatarCatalog.display_name("hair_styles", styles[i]), a.position + Vector3(0, 1.47, -0.3), 13)
			_grid_camera(4, 4)
		"rostos":
			_studio()
			var faces: Array = AvatarCatalog.ids("faces")
			var noses: Array = AvatarCatalog.ids("noses")
			var brows: Array = AvatarCatalog.ids("brows")
			for i: int in faces.size():
				var app: Dictionary = base.duplicate()
				app["face"] = faces[i]
				app["nose"] = noses[i % noses.size()]
				app["brows"] = brows[i % brows.size()]
				app["hair_style"] = "raspado"
				app["skin_tone"] = i % 10
				app["eye_color"] = AppearanceIds.EYE_COLORS[i % 6]["hex"]
				var a := _grid_avatar(app, kit, i, 4, 24.0, 0.35 if i % 2 == 0 else -0.35)
				_label3d("%s / nariz %s" % [AvatarCatalog.display_name("faces", faces[i]), AvatarCatalog.display_name("noses", app["nose"])],
					a.position + Vector3(0, 1.47, -0.3), 12)
			_grid_camera(4, 3)
		"barbas":
			_studio()
			var beards: Array = AvatarCatalog.ids("beards")
			for i: int in beards.size():
				var app: Dictionary = base.duplicate()
				app["beard"] = beards[i]
				app["hair_style"] = "militar"
				app["skin_tone"] = [2, 4, 6, 1, 8, 3, 5, 0, 7][i]
				var a := _grid_avatar(app, kit, i, 3, 28.0, 0.3 if i % 2 == 0 else -0.3)
				_label3d(AvatarCatalog.display_name("beards", beards[i]), a.position + Vector3(0, 1.47, -0.3), 13)
			_grid_camera(3, 3)
		"chuteiras":
			_studio()
			var boots: Array = AvatarCatalog.ids("boots")
			for i: int in boots.size():
				var app: Dictionary = base.duplicate()
				app["boots"] = boots[i]
				app["boots_color"] = AppearanceIds.boot_color(boots[i])
				var a := _avatar(app, kit, Vector3((i % 6 - 2.5) * 0.62, 0, (i / 6) * 1.1), 22.0, -PI * 0.3)
				_label3d(AvatarCatalog.display_name("boots", boots[i]), a.position + Vector3(0, 0.38, -0.25), 13)
			_look(Vector3(0.3, 1.1, -3.0), Vector3(0, 0.1, 0.5), 42)
		"uniformes":
			_studio()
			var pats: Array = ["liso", "listras_verticais", "listras_horizontais", "faixa_diagonal", "meio_a_meio", "aros"]
			var cols: Array = [["#c8102e", "#ffffff", "#111111"], ["#111111", "#ffffff", "#d4af37"], ["#1f5fd1", "#ffffff", "#0a1f44"],
				["#ffffff", "#111111", "#c8102e"], ["#0b7a3b", "#ffffff", "#111111"], ["#7b1d2b", "#1f5fd1", "#f2c200"]]
			for i: int in pats.size():
				var k := {"primary": cols[i][0], "secondary": cols[i][1], "accent": cols[i][2], "pattern": pats[i],
					"number": i + 5, "name": "Silva", "captain": i == 0}
				var a := _avatar(base, k, Vector3((i - 2.5) * 0.75, 0, 0), 24.0, 0.0 if i % 2 == 0 else PI)
				_label3d(AvatarCatalog.KIT_PATTERN_NAMES[pats[i]], a.position + Vector3(0, 2.02, 0), 20)
			var gk := AvatarCatalog.goalkeeper_kit({"primary": "#c8102e"})
			gk["number"] = 1
			_avatar(base, gk, Vector3(0, 0, 1.6), 27.0)
			_look(Vector3(0, 1.3, -6.0), Vector3(0, 0.95, 0.5), 40)
		"outros":
			_studio()
			var list: Array = CharacterFactory.showcase_set(content)
			for i: int in list.size():
				var n: Node3D = list[i]
				n.position = Vector3((i - (list.size() - 1) * 0.5) * 0.8, 0, 0)
			_look(Vector3(0, 1.1, -5.2), Vector3(0, 0.9, 0), 40)
		"rig":
			_studio()
			var a := _avatar(base, kit, Vector3(-0.6, 0, 0), 24.0, -0.15 * PI)
			a.debug_pose()
			var b := _avatar(base, kit, Vector3(0.6, 0, 0), 15.0, 0.2 * PI)
			b.debug_pose()
			_look(Vector3(0, 1.1, -3.6), Vector3(0, 0.9, 0), 40)
		"rosto":
			_studio()
			var app: Dictionary = base.duplicate()
			app["hair_style"] = str(DevTools.args.get("hair", "undercut"))
			_avatar(app, kit, Vector3(-0.17, 0, 0), float(DevTools.args.get("age1", 16)), 0.08 * PI)
			var app2: Dictionary = base.duplicate()
			app2["hair_style"] = str(DevTools.args.get("hair2", "topete"))
			app2["beard"] = "barba_curta"
			_avatar(app2, kit, Vector3(0.17, 0, 0), float(DevTools.args.get("age2", 26)), -0.08 * PI)
			_look(Vector3(0, 1.72, -1.1), Vector3(0, 1.64, 0), 30)
		"bola_gol":
			_studio()
			var g: Node3D = GoalBuilder.build({})
			g.position = Vector3(0, 0, 3)
			content.add_child(g)
			var ball: MeshInstance3D = BallBuilder.build(0)
			ball.position = Vector3(0, 0.11, -1.0)
			content.add_child(ball)
			_look(Vector3(1.5, 1.3, -3.5), Vector3(0, 0.9, 2.0), 50)
		"torcida":
			_stadium("arena_moderna", "dia", 1.0)
			_look(Vector3(0, 6, -20), Vector3(0, 10, 45), 55)
			_crowd.set_excitement(1.0)
		"noite":
			_stadium("arena_moderna", "noite", 0.8)
			_look(Vector3(-62, 26, -50), Vector3(0, 0, 0), 55)
		_:
			if v in StadiumBuilder.TYPES:
				_stadium(v, "dia", 0.7)
				if v == "varzea" or v == "ct_treino":
					_look(Vector3(-40, 9, -38), Vector3(0, 0, 0), 55)
				else:
					_look(Vector3(-62, 28, -52), Vector3(0, 0, 0), 55)


func _stadium(type: String, tod: String, density: float) -> void:
	var cfg := {"type": type, "name": "Vitrine", "capacity": 40000, "time_of_day": tod,
		"home_colors": ["#c8102e", "#ffffff"], "away_colors": ["#1f5fd1", "#ffffff"], "crowd_density": density}
	var st: Node3D = StadiumBuilder.build(cfg, 1)
	content.add_child(st)
	env_node = st.get_node_or_null("Environment") as WorldEnvironment
	sun = st.get_node_or_null("Sun") as DirectionalLight3D
	_crowd = st.get_node_or_null("Crowd") as CrowdBuilder.Crowd
	# alguns jogadores no gramado para escala
	var kit_h := {"primary": "#c8102e", "secondary": "#ffffff", "accent": "#111111", "pattern": "liso", "number": 9}
	var kit_a := {"primary": "#1f5fd1", "secondary": "#ffffff", "accent": "#0a1f44", "pattern": "listras_verticais", "number": 7}
	for i: int in 6:
		var app: Dictionary = AppearanceIds.default_appearance()
		app["skin_tone"] = (i * 3) % 10
		var a := _avatar(app, kit_h if i < 3 else kit_a, Vector3(-8 + i * 3.2, 0, -4 + (i % 2) * 5), 24.0, PI * 0.5 * (1 if i < 3 else -1), 1)
		a.name = "Jogador%d" % i
	var ball: MeshInstance3D = BallBuilder.build(1)
	ball.position = Vector3(0, 0.11, 0)
	content.add_child(ball)
