extends CareerCine
## "Vídeo" de apresentação ao assinar com um clube (Agente 6: CinematicLibrary.signing + player_to_coach): o jogador
## (modelo do dono, camisa do clube) posa com a camisa no estádio do clube ao lado do dirigente, flashes de foto, e
## depois o aperto de mão com o técnico no CT. Payload {"mode": "trophy"} toca a comemoração de título
## (CinematicLibrary.trophy). No fim limpa a pendência (flags.presentation / flags.trophy) e volta ao HUB.

var mode: String = "signing"
var club: String = ""
var player_node: Node3D
var coach_node: Node3D
var _part: int = 0
var _flash_t: float = 0.0
var flash: ColorRect


func _stage() -> void:
	mode = str(SceneRouter.payload.get("mode", "signing"))
	if not c.is_empty():
		club = str(c.get("flags", {}).get("presentation", "")) if mode == "signing" else ""
		if club == "":
			club = str(c.get("club_id", ""))
	flash = ColorRect.new()
	flash.color = Color(1, 1, 1, 0)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(flash)
	ui.move_child(flash, 0)
	cine.finished.connect(_on_cine_finished)
	if mode == "trophy":
		_trophy()
	else:
		_signing()


func _club_stadium() -> String:
	var t: Dictionary = GameData.get_team(club)
	var cap: int = int(t.get("stadium", {}).get("capacity", 30000)) if t.get("stadium", {}) is Dictionary else 30000
	return "arena_moderna" if cap >= 45000 else ("estadio_classico" if cap >= 18000 else "estadio_pequeno")


func _signing() -> void:
	stadium(_club_stadium(), "tarde")
	var kit: Dictionary = CareerScreen.user_kit(c, club) if not c.is_empty() else AvatarCatalog.default_kit()
	player_node = person(user_avatar(club), Vector3(0, 0, 0), Vector3(0, 0, 1), "hold_shirt", {"shirt_color": str(kit.get("primary", "#c8102e"))})
	var pres: Node3D = person(CharacterFactory.coach({"age": 58.0}, str(kit.get("primary", "#8a1020")), 0), Vector3(1.15, 0, 0.15),
		Vector3(-0.3, 0, 1), "applaud")
	var pname: String = PlayerCareer.player_name(c) if not c.is_empty() else "Jogador"
	var role: String = str(c.get("contract", {}).get("kind", "profissional")) if not c.is_empty() else ""
	var sub: String = {"emprestimo": "Chega por empréstimo", "profissional": "Primeiro contrato profissional"}.get(role, "Novo reforço")
	var tr: CinematicTrack = CinematicLibrary.signing(player_node, pres, Vector3(0, 0, 1), pname, CompetitionRunner.team_name(club))
	if tr.shots.size() > 1:
		tr.shots[1].with_caption(pname, sub)
	play_track(tr)
	_part = 1


func _coach_part() -> void:
	for ch: Node in stage.get_children():
		ch.queue_free()
	anims.clear()
	stadium("ct_treino", "manha")
	var kit: Dictionary = CareerScreen.user_kit(c, club) if not c.is_empty() else AvatarCatalog.default_kit()
	player_node = person(user_avatar(club), Vector3(-0.75, 0, 0), Vector3(1, 0, 0), "handshake")
	coach_node = person(CharacterFactory.coach({"age": 50.0}, str(kit.get("primary", "#2e7d32")), 0), Vector3(0.75, 0, 0),
		Vector3(-1, 0, 0), "handshake")
	var cname: String = CareerCoach.coach_name(c) if not c.is_empty() else "Técnico"
	play_track(CinematicLibrary.player_to_coach(player_node, coach_node, PlayerCareer.player_name(c) if not c.is_empty() else "",
		cname))
	_part = 2
	play_dialog([[cname, "Seja bem-vindo! Aqui quem treina bem, joga. Mostre seu futebol desde o primeiro dia."]], 5.0)


func _trophy() -> void:
	stadium("arena_moderna", "noite", 50000)
	var tinfo: Dictionary = c.get("flags", {}).get("trophy", {}) if not c.is_empty() else {}
	var tid: String = str(tinfo.get("team_id", club))
	var team_kit: Dictionary = AvatarCatalog.kit_from_team(GameData.get_team(tid)) if not GameData.get_team(tid).is_empty() else AvatarCatalog.default_kit()
	var acts: Array[String] = ["celebrate:salto_soco", "applaud", "celebrate:punho_cerrado", "celebrate:apontar_ceu", "applaud", "celebrate:salto_soco"]
	for i: int in 6:
		var k: Dictionary = team_kit.duplicate()
		k["number"] = i + 2
		var mates: PlayerAvatar = ModelosDono.build(ModelosDono.model_for_player("mate%d" % i, CareerScreen.user_model(c) if not c.is_empty() else 1), k, 1)
		person(mates, Vector3(-2.6 + (i % 3) * 2.6 + (1.3 if i >= 3 else 0.0), 0, -0.7 - (1.2 if i >= 3 else 0.0)), Vector3(0, 0, 1), acts[i])
	var cap: Node3D = person(user_avatar(tid if GameData.get_team(tid).size() > 0 else ""), Vector3(0, 0, 0.9), Vector3(0, 0, 1), "")
	var av: PlayerAvatar = cap.get_child(0) as PlayerAvatar
	av.set_bone_rotation("UpperArmL", Quaternion.from_euler(Vector3(deg_to_rad(-10), 0, deg_to_rad(165))))
	av.set_bone_rotation("UpperArmR", Quaternion.from_euler(Vector3(deg_to_rad(-10), 0, deg_to_rad(-165))))
	var tro: MeshInstance3D = load("res://scripts/dev/cinematic_showcase.gd").trophy_mesh()
	stage.add_child(tro)
	var head_y: float = av.get_bone_global_transform("Head").origin.y
	var hl: Vector3 = av.get_bone_global_transform("HandL").origin
	var hr: Vector3 = av.get_bone_global_transform("HandR").origin
	var tp: Vector3 = (hl + hr) * 0.5
	tp.y = maxf(tp.y - 0.08, head_y + 0.26)
	tro.global_position = tp
	play_track(CinematicLibrary.trophy(cap, tro, Vector3.ZERO, Vector3(0, 0, 1), "CAMPEÃO!", str(tinfo.get("name", ""))))
	_part = 3


func _process(delta: float) -> void:
	super(delta)
	# flashes dos fotógrafos durante a apresentação
	if _part == 1 and cine.playing:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash_t = randf_range(0.35, 1.1)
			flash.color.a = 0.55
		flash.color.a = maxf(flash.color.a - delta * 4.0, 0.0)
	elif flash != null:
		flash.color.a = 0.0


func _on_cine_finished(_skipped: bool) -> void:
	if done:
		return
	if _part == 1:
		_coach_part()
	elif _part >= 2:
		finish()


func skip_all() -> void:
	if _part == 1 and not done:
		cine.stop()
		_coach_part()
		return
	super()


func finish() -> void:
	if done:
		return
	super()
	if PlayerCareer.is_active(c):
		var flags: Dictionary = c.get("flags", {})
		if mode == "trophy":
			flags["trophy"] = {}
		else:
			flags["presentation"] = ""
		c["flags"] = flags
		SceneRouter.goto(PlayerCareer.ROUTES["hub"])
	else:
		SceneRouter.goto(GameState.MAIN_MENU)
