extends Control
## Partida Rápida PROVISÓRIA (Agente 5) — o Agente 7 (UI) refaz com o tema definitivo.
## Escolhe 2 times quaisquer (país → liga → time), duração, prorrogação, pênaltis, dificuldade, modo de controle,
## estádio, horário e câmera; monta o MatchConfig com GameState.build_match_config e abre a partida.

const DURATIONS: Array[float] = [1.0, 2.0, 3.0, 5.0, 8.0, 10.0, 15.0, 20.0, 45.0]
const CONTROL: Array = [["team", "Controlar o time"], ["single_player", "Só um jogador (atacante)"], ["spectate", "Só assistir"]]
const STADIUMS: Array = [["", "Do mandante"], ["arena_moderna", "Arena moderna"], ["estadio_classico", "Estádio clássico"],
	["estadio_pequeno", "Estádio pequeno"]]
const TIMES: Array = [["tarde", "Tarde"], ["entardecer", "Entardecer"], ["noite", "Noite"], ["manha", "Manhã"]]

var _pickers: Dictionary = {}    # side -> {country, league, team}
var _opts: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameState.mode = "quick_match"
	InputHub.set_mouse_look(false)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.12, 0.07)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for s: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + s, 32)
	add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	margin.add_child(v)
	var title := Label.new()
	title.text = "PARTIDA RÁPIDA"
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("#ffd75e"))
	v.add_child(title)
	var teams_row := HBoxContainer.new()
	teams_row.add_theme_constant_override("separation", 40)
	v.add_child(teams_row)
	for side: String in ["home", "away"]:
		teams_row.add_child(_team_picker(side))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	var ms: Dictionary = Settings.match_settings
	var dur_items: Array = []
	for d: float in DURATIONS:
		dur_items.append([d, "%s min por tempo" % (str(int(d)) if d == int(d) else str(d))])
	_add_option(grid, "duration", "Duração", dur_items, float(ms.get("half_minutes", 5.0)))
	_add_option(grid, "difficulty", "Dificuldade", Consts.DIFFICULTIES.map(func(d: String) -> Array: return [d, Consts.DIFFICULTY_NAMES[d]]), str(ms.get("difficulty", "semi")))
	_add_option(grid, "extra_time", "Prorrogação", [[false, "Não"], [true, "Sim"]], bool(ms.get("extra_time", false)))
	_add_option(grid, "penalties", "Pênaltis no empate", [[true, "Sim"], [false, "Não"]], bool(ms.get("penalties", true)))
	_add_option(grid, "control", "Controle", CONTROL, "team")
	_add_option(grid, "stadium", "Estádio", STADIUMS, "")
	_add_option(grid, "time_of_day", "Horário", TIMES, str(ms.get("time_of_day", "tarde")))
	_add_option(grid, "camera", "Câmera", Consts.CAMERA_MODES.map(func(c: String) -> Array: return [c, Consts.CAMERA_MODE_NAMES[c]]), str(Settings.camera.get("mode", "tv")))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 20)
	v.add_child(buttons)
	var play := Button.new()
	play.text = "Jogar"
	play.custom_minimum_size = Vector2(240, 60)
	play.pressed.connect(_on_play)
	buttons.add_child(play)
	var back := Button.new()
	back.text = "Voltar"
	back.custom_minimum_size = Vector2(200, 60)
	back.pressed.connect(func() -> void: SceneRouter.goto(GameState.MAIN_MENU))
	buttons.add_child(back)
	play.grab_focus.call_deferred()


func _team_picker(side: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l := Label.new()
	l.text = "Mandante" if side == "home" else "Visitante"
	l.add_theme_font_size_override("font_size", 24)
	box.add_child(l)
	var country := OptionButton.new()
	var league := OptionButton.new()
	var team := OptionButton.new()
	for ob: OptionButton in [country, league, team]:
		ob.custom_minimum_size = Vector2(420, 44)
		box.add_child(ob)
	_pickers[side] = {"country": country, "league": league, "team": team}
	var cs: Array = GameData.countries_with_leagues() if GameData.has_method("countries_with_leagues") else GameData.countries()
	for c: Dictionary in cs:
		country.add_item(str(c.get("name", c.get("id", ""))))
		country.set_item_metadata(country.item_count - 1, str(c["id"]))
	country.item_selected.connect(func(_i: int) -> void: _fill_leagues(side))
	league.item_selected.connect(func(_i: int) -> void: _fill_teams(side))
	_fill_leagues(side)
	if side == "away" and team.item_count > 1:
		team.select(1)
	return box


func _fill_leagues(side: String) -> void:
	var p: Dictionary = _pickers[side]
	var country: OptionButton = p["country"]
	var league: OptionButton = p["league"]
	league.clear()
	if country.item_count == 0:
		return
	var cid: String = str(country.get_item_metadata(maxi(country.selected, 0)))
	for lg: Dictionary in GameData.leagues_in_country(cid):
		league.add_item(str(lg.get("name", lg["id"])))
		league.set_item_metadata(league.item_count - 1, str(lg["id"]))
	_fill_teams(side)


func _fill_teams(side: String) -> void:
	var p: Dictionary = _pickers[side]
	var league: OptionButton = p["league"]
	var team: OptionButton = p["team"]
	team.clear()
	if league.item_count == 0:
		return
	var lid: String = str(league.get_item_metadata(maxi(league.selected, 0)))
	for t: Dictionary in GameData.teams_in_league(lid):
		team.add_item("%s (%d)" % [str(t.get("name", t["id"])), int(t.get("rating", 0))])
		team.set_item_metadata(team.item_count - 1, str(t["id"]))


func _add_option(grid: GridContainer, key: String, label: String, items: Array, current: Variant) -> void:
	var l := Label.new()
	l.text = label
	grid.add_child(l)
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(300, 40)
	for it: Array in items:
		ob.add_item(str(it[1]))
		ob.set_item_metadata(ob.item_count - 1, it[0])
		if it[0] == current:
			ob.select(ob.item_count - 1)
	grid.add_child(ob)
	_opts[key] = ob


func _val(key: String) -> Variant:
	var ob: OptionButton = _opts[key]
	return ob.get_item_metadata(maxi(ob.selected, 0))


func _team_id(side: String) -> String:
	var team: OptionButton = _pickers[side]["team"]
	if team.item_count == 0:
		return ""
	return str(team.get_item_metadata(maxi(team.selected, 0)))


func _on_play() -> void:
	var h: String = _team_id("home")
	var a: String = _team_id("away")
	if h == "" or a == "" or h == a:
		return
	var half: float = float(_val("duration"))
	var ov: Dictionary = {"half_minutes": half, "extra_half_minutes": half * 0.5, "extra_time": bool(_val("extra_time")),
		"penalties": bool(_val("penalties")), "difficulty": str(_val("difficulty")), "control_mode": str(_val("control")),
		"user_side": "none" if str(_val("control")) == "spectate" else "home", "time_of_day": str(_val("time_of_day"))}
	var st: String = str(_val("stadium"))
	if st != "":
		var base: Dictionary = (GameData.get_team(h).get("stadium", {}) as Dictionary).duplicate()
		base["type"] = st
		ov["stadium"] = base
	Settings.set_value("camera", "mode", str(_val("camera")))
	GameState.return_scene = GameState.MAIN_MENU
	GameState.pending_match = GameState.build_match_config(h, a, ov)
	SceneRouter.goto(GameState.MATCH_SCENE)
