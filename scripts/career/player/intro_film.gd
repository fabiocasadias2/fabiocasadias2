extends CareerCine
## Intro "filme" da Carreira de Jogador: o menino jogando no campo de terra (CinematicLibrary.kid_intro, cenário
## "varzea" ao entardecer) e depois o OLHEIRO do clube local da nacionalidade chega e convida para a base
## (diálogo legendado, plano e contraplano). Tudo pulável (PULAR / B / Esc). No fim: flags.intro_seen → HUB.
## Payload: {"part": "scout"} começa direto no diálogo (capturas).

var kid: Node3D
var scout: Node3D
var club_name: String = "Clube"
var scout_name: String = "Olheiro"
var kid_name: String = "Menino"


func _stage() -> void:
	if not c.is_empty():
		club_name = CompetitionRunner.team_name(str(c.get("formation_club_id", c.get("club_id", ""))))
		scout_name = str(c.get("scout", "Olheiro"))
		kid_name = str(PlayerCareer.player(c).get("first_name", PlayerCareer.player_name(c)))
	stadium("varzea", "entardecer")
	kid = person(CharacterFactory.child({"skin_tone": 5, "hair_style": "cacheado_curto"}, "#f2c200", 0), Vector3(0, 0, 0),
		Vector3(0, 0, 1), "kid_kick")
	person(CharacterFactory.child({"skin_tone": 2, "hair_style": "raspado"}, "#2d7ad1", 0), Vector3(-3.0, 0, 5.0), Vector3(0.4, 0, -1),
		"kid_celebrate")
	person(CharacterFactory.child({"skin_tone": 8, "hair_style": "black_power"}, "#e8e8e8", 0), Vector3(3.5, 0, 6.5), Vector3(-0.5, 0, -1),
		"applaud")
	scout = person(CharacterFactory.scout({}, 0), Vector3(9.0, 0, 3.0), Vector3(-1, 0, 0), "applaud")
	var ball_mark := Node3D.new()
	kid.add_child(ball_mark)
	ball_mark.position = Vector3(0.1, 0.12, -0.35)
	var bm: Node3D = BallBuilder.build(0)
	stage.add_child(bm)
	bm.global_position = ball_mark.global_position - Vector3(0, 0.01, 0)
	cine.finished.connect(_on_cine_finished)
	if str(SceneRouter.payload.get("part", "")) == "scout":
		_scout_part()
	else:
		play_track(CinematicLibrary.kid_intro(kid, ball_mark, Vector3(0, 0, 4), Vector3(0, 0, 1), "Onde tudo começou..."))


func _on_cine_finished(_skipped: bool) -> void:
	if done or _line_i >= 0:
		return
	_scout_part()


## O olheiro se aproxima: plano dos dois + plano/contraplano durante as falas.
func _scout_part() -> void:
	scout.global_position = Vector3(1.35, 0, 0.35)
	scout.rotation.y = atan2(1.0, 0.0)          # olha para −X (o menino)
	kid.rotation.y = atan2(-1.0, 0.0)           # olha para +X (o olheiro)
	CareerCine.animate(kid, "kid_celebrate")
	CareerCine.animate(scout, "applaud")
	var kp: Vector3 = kid.global_position
	var sp: Vector3 = scout.global_position
	var mid: Vector3 = kp.lerp(sp, 0.5)
	var tr := CinematicTrack.new("olheiro")
	tr.shot(4.0).move(mid + Vector3(0, 1.4, 4.6), mid + Vector3(0.2, 1.25, 3.6)).look(mid + Vector3(0, 1.05, 0)).fov(42.0).bars(0.1).fades(0.6)
	tr.shot(4.0).move(sp + Vector3(0.9, 1.55, 0.6), sp + Vector3(0.75, 1.5, 0.55)).look(kp + Vector3(0, 1.0, 0)).fov(36.0).bars(0.1).with_blend(0.4)
	tr.shot(4.0).move(kp + Vector3(-0.8, 1.15, 0.55), kp + Vector3(-0.7, 1.12, 0.5)).look(sp + Vector3(0, 1.55, 0)).fov(36.0).bars(0.1).with_blend(0.4)
	tr.shot(4.0).move(sp + Vector3(0.9, 1.55, 0.6), sp + Vector3(0.75, 1.5, 0.55)).look(kp + Vector3(0, 1.0, 0)).fov(34.0).bars(0.1).with_blend(0.4)
	tr.shot(4.0).move(kp + Vector3(-0.8, 1.15, 0.55), kp + Vector3(-0.7, 1.12, 0.5)).look(sp + Vector3(0, 1.55, 0)).fov(32.0).bars(0.1).with_blend(0.4)
	tr.shot(4.6).move(mid + Vector3(0, 1.3, 3.6), mid + Vector3(-2.5, 4.5, 8.0)).look(mid + Vector3(0, 1.0, 0)).fov(44.0, 52.0).bars(0.1) \
		.with_blend(0.5).fades(0.0, 1.2).with_caption("RUMO AO ESTRELATO", club_name)
	play_track(tr)
	play_dialog([
		[scout_name, "Ei, garoto! Faz tempo que eu observo você jogando aqui no terrão."],
		[kid_name, "Sério? Eu jogo aqui todo dia depois da escola!"],
		[scout_name, "Sou olheiro do %s. Quero você na nossa base, começando no Sub-15." % club_name],
		[kid_name, "No %s?! É o meu sonho!" % club_name],
		[scout_name, "Então se prepare: é lá que começa o seu rumo ao estrelato."],
	], 4.0)
	dialog_finished.connect(func() -> void:
		await get_tree().create_timer(2.2).timeout
		finish(), CONNECT_ONE_SHOT)


func _on_line(i: int) -> void:
	if i == 2:
		CareerCine.animate(scout, "scout_contract")
	elif i == 3:
		CareerCine.animate(kid, "kid_celebrate")
	elif i == 4:
		CareerCine.animate(scout, "handshake")


func finish() -> void:
	if done:
		return
	super()
	if PlayerCareer.is_active(c):
		c["flags"]["intro_seen"] = true
		SaveSystem.autosave()
		SceneRouter.goto(PlayerCareer.ROUTES["hub"])
	else:
		SceneRouter.goto(GameState.MAIN_MENU)
