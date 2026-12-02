extends Node3D
## Partida — PLACEHOLDER SEGURO criado pelo Core. Os agentes de Gameplay/Modelador/Câmera/UI
## vão substituir este script mantendo o nó raiz "Match" e os sinais do contrato (seção 4).
##
## O que faz hoje: lê GameState.pending_match (ou monta um padrão), mostra um campo 105x68
## simples com câmera e luz, e ao sair preenche um MatchResult válido (GameState.finish_match)
## e volta para GameState.return_scene.

signal goal_scored(team_side: String, scorer_id: String)
signal state_changed(state: String)
signal whistle(kind: String)
signal foul_committed(info: Dictionary)
signal card_shown(player_id: String, color: String)
signal possession_changed(side: String)
signal clock_updated(minute_display: String, half: int)

var config: Dictionary = {}
var _camera: Camera3D
var _cam_angle: float = 0.0
var _finished: bool = false
var _info_label: Label


func _ready() -> void:
	config = GameState.pending_match
	if config.is_empty():
		config = _default_config()
		GameState.pending_match = config
	_build_world()
	_build_ui()
	AudioManager.set_crowd_intensity(0.4)
	AudioManager.play_sfx("whistle_short")
	state_changed.emit("PRE_MATCH")


func _default_config() -> Dictionary:
	var teams: Array[Dictionary] = GameData.all_teams()
	var home_id: String = str(teams[0]["id"]) if teams.size() > 0 else "casa"
	var away_id: String = str(teams[1]["id"]) if teams.size() > 1 else "visitante"
	return GameState.build_match_config(home_id, away_id)


func _team_name(id: String) -> String:
	var t: Dictionary = GameData.get_team(id)
	return str(t.get("name", id.capitalize()))


func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#3a6fb5")
	sky_mat.sky_horizon_color = Color("#a9c6e0")
	sky_mat.ground_horizon_color = Color("#a9c6e0")
	sky_mat.ground_bottom_color = Color("#2d4a2a")
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.8
	Settings.configure_environment(e)
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.light_energy = 1.1
	add_child(sun)
	Settings.configure_light(sun)

	# Gramado: base (com margem) + listras + linhas, tudo com MaterialCache.
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(Consts.PITCH_LENGTH + Consts.RUNOFF * 2.0, Consts.PITCH_WIDTH + Consts.RUNOFF * 2.0)
	ground.mesh = plane
	ground.material_override = MaterialCache.color(Color("#2f7d3a"))
	add_child(ground)
	var stripe_count: int = 12
	var stripe_w: float = Consts.PITCH_LENGTH / stripe_count
	var stripe_mesh := PlaneMesh.new()
	stripe_mesh.size = Vector2(stripe_w, Consts.PITCH_WIDTH)
	for i: int in stripe_count:
		if i % 2 == 0:
			continue
		var s := MeshInstance3D.new()
		s.mesh = stripe_mesh
		s.material_override = MaterialCache.color(Color("#3a8f45"))
		s.position = Vector3(-Consts.HALF_LENGTH + stripe_w * (i + 0.5), 0.005, 0.0)
		add_child(s)
	_add_lines()
	_add_goal(-1)
	_add_goal(1)

	_camera = Camera3D.new()
	_camera.fov = 55.0
	add_child(_camera)
	_update_camera(0.0)
	_camera.make_current()


func _line(center: Vector3, size: Vector2) -> void:
	var m := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = size
	m.mesh = p
	m.material_override = MaterialCache.unshaded(Color(0.95, 0.95, 0.95))
	m.position = center + Vector3(0, 0.01, 0)
	add_child(m)


func _add_lines() -> void:
	var lw: float = Consts.LINE_WIDTH * 2.0  # mais grossa no placeholder (câmera distante)
	var hl: float = Consts.HALF_LENGTH
	var hw: float = Consts.HALF_WIDTH
	_line(Vector3(0, 0, -hw), Vector2(Consts.PITCH_LENGTH, lw))
	_line(Vector3(0, 0, hw), Vector2(Consts.PITCH_LENGTH, lw))
	_line(Vector3(-hl, 0, 0), Vector2(lw, Consts.PITCH_WIDTH))
	_line(Vector3(hl, 0, 0), Vector2(lw, Consts.PITCH_WIDTH))
	_line(Vector3.ZERO, Vector2(lw, Consts.PITCH_WIDTH))
	for sgn: float in [-1.0, 1.0]:
		var d: float = Consts.PENALTY_AREA_DEPTH
		var w: float = Consts.PENALTY_AREA_WIDTH
		_line(Vector3(sgn * (hl - d), 0, 0), Vector2(lw, w))
		_line(Vector3(sgn * (hl - d * 0.5), 0, -w * 0.5), Vector2(d, lw))
		_line(Vector3(sgn * (hl - d * 0.5), 0, w * 0.5), Vector2(d, lw))
		var gd: float = Consts.GOAL_AREA_DEPTH
		var gw: float = Consts.GOAL_AREA_WIDTH
		_line(Vector3(sgn * (hl - gd), 0, 0), Vector2(lw, gw))
		_line(Vector3(sgn * (hl - gd * 0.5), 0, -gw * 0.5), Vector2(gd, lw))
		_line(Vector3(sgn * (hl - gd * 0.5), 0, gw * 0.5), Vector2(gd, lw))
	# Círculo central (segmentos)
	var seg: int = 40
	for i: int in seg:
		var a: float = TAU * (i + 0.5) / seg
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(TAU * Consts.CENTER_CIRCLE_RADIUS / seg + 0.02, 0.01, lw)
		m.mesh = b
		m.material_override = MaterialCache.unshaded(Color(0.95, 0.95, 0.95))
		m.position = Vector3(cos(a), 0.0, sin(a)) * Consts.CENTER_CIRCLE_RADIUS + Vector3(0, 0.01, 0)
		m.rotation.y = -a + PI / 2.0
		add_child(m)


func _add_goal(sgn: int) -> void:
	var white: StandardMaterial3D = MaterialCache.color(Color.WHITE, 0.4)
	var x: float = Consts.HALF_LENGTH * sgn
	for z: float in [-Consts.GOAL_WIDTH * 0.5, Consts.GOAL_WIDTH * 0.5]:
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = Consts.POST_RADIUS
		cyl.bottom_radius = Consts.POST_RADIUS
		cyl.height = Consts.GOAL_HEIGHT
		cyl.radial_segments = 8
		post.mesh = cyl
		post.material_override = white
		post.position = Vector3(x, Consts.GOAL_HEIGHT * 0.5, z)
		add_child(post)
	var bar := MeshInstance3D.new()
	var bar_mesh := CylinderMesh.new()
	bar_mesh.top_radius = Consts.POST_RADIUS
	bar_mesh.bottom_radius = Consts.POST_RADIUS
	bar_mesh.height = Consts.GOAL_WIDTH
	bar_mesh.radial_segments = 8
	bar.mesh = bar_mesh
	bar.material_override = white
	bar.rotation_degrees = Vector3(90, 0, 0)
	bar.position = Vector3(x, Consts.GOAL_HEIGHT, 0)
	add_child(bar)
	var net := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(Consts.GOAL_DEPTH, Consts.GOAL_HEIGHT, Consts.GOAL_WIDTH)
	net.mesh = box
	net.material_override = MaterialCache.transparent(Color(1, 1, 1, 0.25))
	net.position = Vector3(x + sgn * Consts.GOAL_DEPTH * 0.5, Consts.GOAL_HEIGHT * 0.5, 0)
	add_child(net)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.offset_left = -360
	box.offset_right = 360
	box.offset_top = 24
	box.add_theme_constant_override("separation", 8)
	layer.add_child(box)
	var panel_bg := StyleBoxFlat.new()
	panel_bg.bg_color = Color(0, 0, 0, 0.6)
	panel_bg.set_corner_radius_all(10)
	panel_bg.content_margin_left = 16
	panel_bg.content_margin_right = 16
	panel_bg.content_margin_top = 10
	panel_bg.content_margin_bottom = 10
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", panel_bg)
	box.add_child(panel)
	var inner := VBoxContainer.new()
	panel.add_child(inner)
	var title := Label.new()
	title.text = "Partida em construção"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color("#ffd75e"))
	inner.add_child(title)
	_info_label = Label.new()
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_label.add_theme_font_size_override("font_size", 20)
	_info_label.text = "%s  x  %s\n%s — %s" % [
		_team_name(str(config.get("home_team_id", ""))), _team_name(str(config.get("away_team_id", ""))),
		str(config.get("competition_name", "Amistoso")), str((config.get("stadium", {}) as Dictionary).get("name", "Estádio")),
	]
	inner.add_child(_info_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	var sim := Button.new()
	sim.text = "Simular resultado"
	sim.custom_minimum_size = Vector2(240, 54)
	sim.pressed.connect(func() -> void: _exit_match(false))
	buttons.add_child(sim)
	var back := Button.new()
	back.text = "Voltar (Esc)"
	back.custom_minimum_size = Vector2(200, 54)
	back.pressed.connect(func() -> void: _exit_match(true))
	buttons.add_child(back)
	sim.grab_focus.call_deferred()


func _process(delta: float) -> void:
	_update_camera(delta)
	if InputHub.just_pressed("pause"):
		_exit_match(true)


func _update_camera(delta: float) -> void:
	_cam_angle += delta * 0.08
	var r: float = 70.0
	_camera.position = Vector3(sin(_cam_angle) * r, 32.0, cos(_cam_angle) * r)
	_camera.look_at(Vector3.ZERO, Vector3.UP)


## Monta um MatchResult válido. abandoned=true => 0x0 sem estatísticas relevantes.
func build_result(abandoned: bool) -> Dictionary:
	var r: Dictionary = GameState.empty_match_result()
	r["abandoned"] = abandoned
	if abandoned:
		return r
	var home_id: String = str(config.get("home_team_id", ""))
	var away_id: String = str(config.get("away_team_id", ""))
	var rng: RandomNumberGenerator = RngUtil.make("%s-%s-%d" % [home_id, away_id, Time.get_ticks_msec()])
	var home_rating: float = float(GameData.get_team(home_id).get("rating", 70))
	var away_rating: float = float(GameData.get_team(away_id).get("rating", 70))
	var hg: int = RngUtil.normal_int(rng, 1.4 + (home_rating - away_rating) * 0.04, 1.1, 0, 6)
	var ag: int = RngUtil.normal_int(rng, 1.1 + (away_rating - home_rating) * 0.04, 1.0, 0, 6)
	r["home_goals"] = hg
	r["away_goals"] = ag
	var events: Array = []
	for i: int in hg:
		events.append({"minute": rng.randi_range(1, 90), "type": "goal", "team": "home", "player_id": "", "extra": {}})
	for i: int in ag:
		events.append({"minute": rng.randi_range(1, 90), "type": "goal", "team": "away", "player_id": "", "extra": {}})
	events.append({"minute": 45, "type": "half_time", "team": "", "player_id": "", "extra": {}})
	events.append({"minute": 90, "type": "full_time", "team": "", "player_id": "", "extra": {}})
	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["minute"]) < int(b["minute"]))
	r["events"] = events
	var stats: Dictionary = r["stats"]
	stats["possession_home"] = clampf(50.0 + (home_rating - away_rating) * 0.8 + rng.randf_range(-8, 8), 25.0, 75.0)
	stats["shots_home"] = hg + rng.randi_range(3, 10)
	stats["shots_away"] = ag + rng.randi_range(2, 9)
	stats["shots_on_target_home"] = hg + rng.randi_range(0, 4)
	stats["shots_on_target_away"] = ag + rng.randi_range(0, 4)
	if hg == ag and bool(config.get("penalties", false)) and str(config.get("stage_name", "")) != "":
		r["home_pens"] = rng.randi_range(3, 5)
		r["away_pens"] = int(r["home_pens"]) + (1 if rng.randf() < 0.5 else -1)
	var up: Dictionary = r["user_player"]
	up["minutes"] = 90
	up["rating"] = snappedf(rng.randf_range(5.5, 8.0), 0.1)
	return r


func _exit_match(abandoned: bool) -> void:
	if _finished:
		return
	_finished = true
	AudioManager.play_sfx("whistle_end")
	AudioManager.set_crowd_intensity(0.0)
	whistle.emit("full_time")
	state_changed.emit("FINISHED")
	GameState.finish_match(build_result(abandoned))
	var target: String = GameState.return_scene if SceneRouter.scene_exists(GameState.return_scene) else GameState.MAIN_MENU
	SceneRouter.goto(target)
