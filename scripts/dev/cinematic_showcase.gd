extends Node3D
## Vitrine das cinemáticas da Carreira (Agente 6): monta um cenário simples e toca a cinemática em laço.
## Uso: tools/screenshot.sh res://scenes/dev/cinematic_showcase.tscn /tmp/c.png 1 "" --cine=trofeu --shot-frames=8 --shot-interval=1.6
##   ou, pelo RELÓGIO DA CINEMÁTICA (independe da velocidade do render): --cine=trofeu --cine-shot=/tmp/c --cine-n=8
##   (salva /tmp/c_000.png ... distribuídas ao longo da cinemática e sai).
## Cinemáticas: trofeu, contratacao, jogador_tecnico, intro_menino, escalacao (teclas 1–5 trocam na janela).
## Serve também de EXEMPLO para a Carreira: o cenário é responsabilidade de quem chama; a câmera só precisa de
## CinematicPlayer.setup(camera) + play(CinematicLibrary.<nome>(...)).

const CINES: Array[String] = ["trofeu", "contratacao", "jogador_tecnico", "intro_menino", "escalacao"]

var cine_name: String = "trofeu"
var cam: Camera3D
var player: CinematicPlayer
var stage: Node3D
var _anims: Array[PlayerAnimator] = []
var _shot_prefix: String = ""
var _shot_n: int = 0
var _shot_i: int = 0


func _ready() -> void:
	var args: Dictionary = DevTools.args if DevTools else {}
	var pl: Variant = SceneRouter.payload
	cine_name = str(args.get("cine", (pl as Dictionary).get("cine", "trofeu") if pl is Dictionary else "trofeu"))
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.near = 0.05
	cam.far = 900.0
	add_child(cam)
	cam.current = true
	player = CinematicPlayer.new()
	add_child(player)
	player.setup(cam, true)
	player.skippable = false
	player.finished.connect(func(_s: bool) -> void:
		if _shot_prefix == "":
			_show(cine_name))
	_shot_prefix = str(args.get("cine-shot", ""))
	_shot_n = maxi(int(args.get("cine-n", 8)), 1)
	_show(cine_name)


func _process(_delta: float) -> void:
	if _shot_prefix == "" or _shot_i >= _shot_n:
		return
	var dur: float = player.duration()
	var at: float = dur * (float(_shot_i) + 0.5) / float(_shot_n)
	if player.time >= at or not player.playing:
		DevTools.save_screenshot("%s_%03d.png" % [_shot_prefix, _shot_i])
		_shot_i += 1
		if _shot_i >= _shot_n:
			SceneRouter.quit_game(0)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed:
		var k: int = (ev as InputEventKey).keycode - KEY_1
		if k >= 0 and k < CINES.size():
			_show(CINES[k])


func _show(n: String) -> void:
	cine_name = n if n in CINES else "trofeu"
	if stage != null:
		stage.queue_free()
	_anims.clear()
	stage = Node3D.new()
	stage.name = "Stage"
	add_child(stage)
	var tr: CinematicTrack
	match cine_name:
		"trofeu":
			tr = _stage_trophy()
		"contratacao":
			tr = _stage_signing()
		"jogador_tecnico":
			tr = _stage_coach()
		"intro_menino":
			tr = _stage_kid()
		_:
			tr = _stage_lineup()
	player.play(tr, false)


# --------------------------------------------------------------------------------------------- cenários

func _stadium(type: String, tod: String) -> void:
	var st: Node3D = StadiumBuilder.build({"type": type, "name": "Vitrine", "capacity": 45000, "time_of_day": tod,
		"crowd_density": float(Settings.graphics.get("crowd_density", 0.6))}, clampi(int(Settings.graphics.get("shadows", 1)), 0, 2))
	stage.add_child(st)
	var crowd: Node = st.get_node_or_null("Crowd")
	if crowd:
		crowd.call("set_excitement", 0.9)


func _person(av: PlayerAvatar, pos: Vector3, face: Vector3, action: String, params: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	stage.add_child(root)
	root.add_child(av)
	root.global_position = pos
	root.rotation.y = atan2(-face.x, -face.z)
	var an := PlayerAnimator.new()
	root.add_child(an)
	an.setup(av)
	if action.begins_with("kid"):
		an.show_ball_prop = true
	if action != "":
		var p: Dictionary = {"loops": 0}
		p.merge(params, true)
		an.play(action, p)
	_anims.append(an)
	return root


func _footballer(num: int, nm: String, app_idx: int, kit_over: Dictionary = {}) -> PlayerAvatar:
	var av := PlayerAvatar.new()
	var app: Dictionary = {"skin_tone": [2, 5, 7, 3, 8, 1, 4, 6, 0][app_idx % 9], "hair_style": ["topete", "militar",
		"cacheado_curto", "moicano", "coque_samurai", "black_power", "raspado", "ondulado_medio", "careca"][app_idx % 9],
		"age": 25.0}
	var kit: Dictionary = {"primary": "#c8102e", "secondary": "#111111", "accent": "#f2d000", "pattern": "listras",
		"number": num, "name": nm, "is_goalkeeper": false}
	kit.merge(kit_over, true)
	av.build(app, kit, 0)
	return av


static func trophy_mesh() -> MeshInstance3D:
	var d := MeshUtil.new_data()
	var gold := Color(0.95, 0.76, 0.22)
	MeshUtil.cylinder(d, Vector3(0, 0, 0), Vector3(0, 0.12, 0), 0.1, 0.09, 16, Color(0.15, 0.12, 0.1))
	MeshUtil.cylinder(d, Vector3(0, 0.12, 0), Vector3(0, 0.3, 0), 0.04, 0.03, 12, gold)
	MeshUtil.cylinder(d, Vector3(0, 0.3, 0), Vector3(0, 0.52, 0), 0.05, 0.16, 16, gold)
	MeshUtil.sphere(d, Vector3(0, 0.56, 0), Vector3(0.09, 0.07, 0.09), 12, 8, gold)
	for s: float in [-1.0, 1.0]:
		MeshUtil.cylinder(d, Vector3(s * 0.12, 0.47, 0), Vector3(s * 0.2, 0.38, 0), 0.015, 0.015, 6, gold)
		MeshUtil.cylinder(d, Vector3(s * 0.2, 0.38, 0), Vector3(s * 0.12, 0.33, 0), 0.015, 0.015, 6, gold)
	var mi := MeshInstance3D.new()
	mi.name = "Trophy"
	mi.mesh = d.commit()
	mi.material_override = MaterialCache.from_params({"color": Color.WHITE, "vertex_color": true, "metallic": 0.85, "roughness": 0.25})
	return mi


func _stage_trophy() -> CinematicTrack:
	_stadium("arena_moderna", "noite")
	var names: Array[String] = ["SALAZAR", "NOGUEIRA", "BARBOSA", "TONINHO", "JUNINHO", "CUESTA", "LULA", "NINO", "CAIO"]
	var acts: Array[String] = ["celebrate:salto_soco", "applaud", "celebrate:punho_cerrado", "celebrate:apontar_ceu",
		"applaud", "celebrate:salto_soco", "celebrate:punho_cerrado", "applaud"]
	for i: int in 8:
		var row: float = 0.0 if i < 4 else 1.3
		var x: float = (-2.4 + (i % 4) * 1.6) + (0.8 if i >= 4 else 0.0)
		_person(_footballer(i + 2, names[i], i), Vector3(x, 0, -row - 0.6), Vector3(0, 0, 1), acts[i])
	var cap_av: PlayerAvatar = _footballer(10, "CAIO", 8, {"captain": true})
	var cap: Node3D = Node3D.new()
	stage.add_child(cap)
	cap.add_child(cap_av)
	cap.global_position = Vector3(0, 0, 0.9)
	cap.rotation.y = PI
	# capitão erguendo a taça (pose fixa, braços para cima)
	cap_av.set_bone_rotation("UpperArmL", Quaternion.from_euler(Vector3(deg_to_rad(-10), 0, deg_to_rad(165))))
	cap_av.set_bone_rotation("UpperArmR", Quaternion.from_euler(Vector3(deg_to_rad(-10), 0, deg_to_rad(-165))))
	cap_av.set_bone_rotation("ForearmL", Quaternion.from_euler(Vector3(0, 0, deg_to_rad(4))))
	cap_av.set_bone_rotation("ForearmR", Quaternion.from_euler(Vector3(0, 0, deg_to_rad(-4))))
	var tro := trophy_mesh()
	stage.add_child(tro)
	var hl: Vector3 = cap_av.get_bone_global_transform("HandL").origin
	var hr: Vector3 = cap_av.get_bone_global_transform("HandR").origin
	# taça ACIMA da cabeça (entre as mãos ela tampava o rosto do capitão nos closes)
	var head_y: float = cap_av.get_bone_global_transform("Head").origin.y
	var tp: Vector3 = (hl + hr) * 0.5
	tp.y = maxf(tp.y - 0.08, head_y + 0.26)
	tro.global_position = tp
	return CinematicLibrary.trophy(cap, tro, Vector3(0, 0, 0), Vector3(0, 0, 1), "CAMPEÃO!", "Liga Nacional 2027")


func _stage_signing() -> CinematicTrack:
	_stadium("estadio_classico", "tarde")
	var p: Node3D = _person(_footballer(9, "CAIO", 4, {"primary": "#1f5fd1", "secondary": "#ffffff", "pattern": "faixa"}),
		Vector3(0, 0, 0), Vector3(0, 0, 1), "hold_shirt", {"shirt_color": "#1f5fd1"})
	var pres: Node3D = _person(CharacterFactory.coach({"age": 58.0}, "#1f5fd1", 0), Vector3(1.15, 0, 0.15), Vector3(-0.3, 0, 1), "applaud")
	return CinematicLibrary.signing(p, pres, Vector3(0, 0, 1), "Caio Ferreira", "Azulão FC")


func _stage_coach() -> CinematicTrack:
	_stadium("ct_treino", "manha")
	var p: Node3D = _person(_footballer(19, "CAIO", 2, {"primary": "#2e7d32", "secondary": "#ffffff", "pattern": "liso"}),
		Vector3(-0.75, 0, 0), Vector3(1, 0, 0), "handshake", {"loops": 0})
	var c: Node3D = _person(CharacterFactory.coach({"age": 50.0}, "#2e7d32", 0), Vector3(0.75, 0, 0), Vector3(-1, 0, 0), "handshake")
	return CinematicLibrary.player_to_coach(p, c, "Caio Ferreira", "Professor Almeida")


func _stage_kid() -> CinematicTrack:
	_stadium("varzea", "entardecer")
	var kid: Node3D = _person(CharacterFactory.child({"skin_tone": 5, "hair_style": "cacheado_curto"}, "#f2c200", 0),
		Vector3(0, 0, 0), Vector3(0, 0, 1), "kid_kick")
	_person(CharacterFactory.child({"skin_tone": 2, "hair_style": "raspado"}, "#2d7ad1", 0), Vector3(-3.0, 0, 5.0), Vector3(0.4, 0, -1), "kid_celebrate")
	_person(CharacterFactory.child({"skin_tone": 8, "hair_style": "black_power"}, "#e8e8e8", 0), Vector3(3.5, 0, 6.5), Vector3(-0.5, 0, -1), "applaud")
	var ball_mark := Node3D.new()
	kid.add_child(ball_mark)
	ball_mark.position = Vector3(0.1, 0.12, -0.35)
	# bola de verdade no plano dos pés (a Carreira usa a própria bola/animação)
	var bm: Node3D = BallBuilder.build(0)
	stage.add_child(bm)
	bm.global_position = ball_mark.global_position - Vector3(0, 0.01, 0)
	return CinematicLibrary.kid_intro(kid, ball_mark, Vector3(0, 0, 4), Vector3(0, 0, 1), "Onde tudo começou...")


func _stage_lineup() -> CinematicTrack:
	_stadium("arena_moderna", "tarde")
	var row: Array = []
	var names: Array[String] = ["SALAZAR", "NOGUEIRA", "BARBOSA", "TONINHO", "JUNINHO", "CAIO"]
	for i: int in 6:
		var kit: Dictionary = {} if i > 0 else {"is_goalkeeper": true, "primary": "#2e9e3a", "pattern": "liso"}
		row.append(_person(_footballer([1, 3, 4, 14, 6, 9][i], names[i], i, kit), Vector3(-4.0 + i * 1.4, 0, -4.0), Vector3(0, 0, 1), ""))
	return CinematicLibrary.lineup(row, "RUBRO-NEGRO", "Escalação inicial · 4-3-3")
