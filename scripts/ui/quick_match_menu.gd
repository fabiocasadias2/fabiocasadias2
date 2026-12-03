extends UIScreen
## Partida Rápida / Amistoso (Agente 7). Duas abas (LB/RB):
##   TIMES   — mandante e visitante lado a lado: país → liga → time e uniforme (principal/reserva), escudo e força;
##   PARTIDA — duração (ex.: 10 min = 5+5), dificuldade, estádio, horário, clima, câmera, modo de controle,
##             lado do usuário, prorrogação e pênaltis.
## "Jogar" monta o MatchConfig com GameState.build_match_config (+ "home_kit"/"away_kit") e abre a partida.
## A última escolha fica em GameState.session["quick_match"] (volta igual na próxima vez).

const SCENE := "res://scenes/menus/quick_match.tscn"
const HALF_MINUTES: Array[float] = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 15.0, 20.0, 45.0]
const CONTROL: Array = [["team", "Controlar o time"], ["single_player", "Só um jogador"], ["spectate", "Só assistir"]]
const SIDES: Array = [["home", "Mandante"], ["away", "Visitante"]]
const STADIUMS: Array = [["", "Do mandante"], ["arena_moderna", "Arena moderna"], ["estadio_classico", "Estádio clássico"],
	["estadio_pequeno", "Estádio pequeno"], ["ct_treino", "Campo do CT"]]
const TIMES: Array = [["manha", "Manhã"], ["tarde", "Tarde"], ["entardecer", "Entardecer"], ["noite", "Noite"]]
const WEATHER: Array = [["limpo", "Limpo"], ["nublado", "Nublado"], ["chuva", "Chuva"]]
const KITS: Array = [["auto", "Automático"], ["principal", "Principal"], ["reserva", "Reserva"]]

var pages: Array[Control] = []
var pickers: Dictionary = {}     # side -> {country, league, team, kit: UISettingRow, crest: TeamCrest, name: Label, info: Label}
var opts: Dictionary = {}        # chave -> UISettingRow
var play_button: Button


func _init() -> void:
	ghost_title = "Amistoso"
	bg_style = "menu"


func _build() -> void:
	GameState.mode = "quick_match"
	var last: Dictionary = GameState.session.get("quick_match", {})
	var v: VBoxContainer = UIKit.vbox(12)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.add_child(v)
	v.add_child(UIKit.vsep(50))
	var th: HBoxContainer = UIKit.hbox(0)
	v.add_child(th)
	tabs = UITabs.new()
	tabs.custom_minimum_size = Vector2(420, 0)
	th.add_child(tabs)
	tabs.setup(["Times", "Partida"], "top")
	tabs.tab_changed.connect(_show_page)
	th.add_child(UIKit.expand())
	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(stack)
	# --- página TIMES
	var teams: HBoxContainer = UIKit.hbox(18)
	teams.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.add_child(teams)
	pages.append(teams)
	teams.add_child(_team_panel("home", last))
	var vs: Label = UIKit.label("VS", "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	vs.add_theme_font_override("font", UITheme.font_title())
	vs.add_theme_font_size_override("font_size", 54)
	vs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	teams.add_child(vs)
	teams.add_child(_team_panel("away", last))
	# --- página PARTIDA
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.add_child(sc)
	pages.append(sc)
	var grid := GridContainer.new()
	grid.columns = 2 if get_viewport_rect().size.x >= 1500.0 else 1   # 20:9 → 2 colunas; 16:9 → 1 (rola)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 0)
	sc.add_child(grid)
	var ms: Dictionary = Settings.match_settings
	var dur: Array = []
	for m: float in HALF_MINUTES:
		dur.append([m, "%s min (%s+%s)" % [_n(m * 2.0), _n(m), _n(m)]])
	_opt(grid, "duration", UISettingRow.selector("Duração", dur, float(last.get("duration", ms.get("half_minutes", 5.0)))))
	_opt(grid, "difficulty", UISettingRow.selector("Dificuldade", Consts.DIFFICULTIES.map(func(d: String) -> Array:
		return [d, Consts.DIFFICULTY_NAMES[d]]), str(last.get("difficulty", ms.get("difficulty", "semi")))))
	_opt(grid, "stadium", UISettingRow.selector("Estádio", STADIUMS, str(last.get("stadium", ""))))
	_opt(grid, "time_of_day", UISettingRow.selector("Horário", TIMES, str(last.get("time_of_day", ms.get("time_of_day", "tarde")))))
	_opt(grid, "weather", UISettingRow.selector("Clima", WEATHER, str(last.get("weather", ms.get("weather", "limpo")))))
	var cams: Array = []
	for c: String in CameraRig.USER_MODES:
		cams.append([c, CameraRig.mode_display_name(c)])
	_opt(grid, "camera", UISettingRow.selector("Câmera", cams, str(Settings.camera.get("mode", "tv"))))
	_opt(grid, "control", UISettingRow.selector("Controle", CONTROL, str(last.get("control", "team"))))
	_opt(grid, "user_side", UISettingRow.selector("Seu time", SIDES, str(last.get("user_side", "home"))))
	_opt(grid, "extra_time", UISettingRow.toggle("Prorrogação", bool(last.get("extra_time", ms.get("extra_time", false)))))
	_opt(grid, "penalties", UISettingRow.toggle("Pênaltis no empate", bool(last.get("penalties", ms.get("penalties", true)))))
	# --- rodapé
	var bar: HBoxContainer = make_bottom_bar()
	v.add_child(bar)
	play_button = UIKit.button("Jogar", "PrimaryButton", "play", Vector2(300, 72))
	play_button.name = "PlayButton"
	play_button.pressed.connect(play)
	bar.add_child(play_button)
	var start: int = clampi(int(SceneRouter.payload.get("tab", 0)), 0, 1)   # payload opcional {"tab": 1}
	tabs.select(start, false)
	_show_page(start)


func _n(x: float) -> String:
	return str(int(x)) if is_equal_approx(x, roundf(x)) else str(x)


func _opt(grid: GridContainer, key: String, row: UISettingRow) -> void:
	row.custom_minimum_size = Vector2(0, 70)
	grid.add_child(row)
	opts[key] = row


func _team_panel(side: String, last: Dictionary) -> PanelContainer:
	var p: PanelContainer = UIKit.panel("CardPanel")
	p.name = "Team_" + side
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v: VBoxContainer = UIKit.vbox(0)
	p.add_child(v)
	var head: HBoxContainer = UIKit.hbox(16)
	v.add_child(head)
	var crest := TeamCrest.new()
	crest.custom_minimum_size = Vector2(96, 108)
	head.add_child(crest)
	var hv: VBoxContainer = UIKit.vbox(2)
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	var tag: Label = UIKit.label("Mandante" if side == "home" else "Visitante", "SmallLabel")
	tag.text = tag.text.to_upper()
	hv.add_child(tag)
	var nm: Label = UIKit.label("", "HeaderLabel")
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hv.add_child(nm)
	var info: Label = UIKit.label("", "SmallLabel")
	hv.add_child(info)
	v.add_child(UIKit.vsep(8))
	var countries: Array = []
	for c: Dictionary in GameData.countries_with_leagues():
		countries.append([str(c["id"]), str(c.get("name", c["id"]))])
	var lt: Dictionary = last.get(side, {})
	var c0: String = str(lt.get("country", countries[0][0] if not countries.is_empty() else ""))
	var country: UISettingRow = UISettingRow.selector("País", countries, c0)
	var league: UISettingRow = UISettingRow.selector("Liga", [], null)
	var team: UISettingRow = UISettingRow.selector("Time", [], null)
	var kit: UISettingRow = UISettingRow.selector("Uniforme", KITS, str(lt.get("kit", "auto")))
	for r: UISettingRow in [country, league, team, kit]:
		r.custom_minimum_size = Vector2(0, 64)
		# painel do time é estreito em 16:9: seletor mais curto para o título da linha caber
		(r.value_label.get_parent() as Control).custom_minimum_size.x = 150
		r.title_label.custom_minimum_size.x = 120
		for bn: String in ["Prev", "Next"]:
			var ab: Control = r.find_child(bn, true, false) as Control
			if ab:
				ab.custom_minimum_size.x = 56
		r.name = "%s_%s" % [side, r.name]
		v.add_child(r)
	pickers[side] = {"country": country, "league": league, "team": team, "kit": kit, "crest": crest, "name": nm, "info": info}
	country.value_changed.connect(func(_v: Variant) -> void: _fill_leagues(side, ""))
	league.value_changed.connect(func(_v: Variant) -> void: _fill_teams(side, ""))
	team.value_changed.connect(func(_v: Variant) -> void: _refresh_team(side))
	kit.value_changed.connect(func(_v: Variant) -> void: _refresh_team(side))
	_fill_leagues(side, str(lt.get("league", "")), str(lt.get("team", "")))
	if lt.is_empty() and side == "away":
		var items: Array = team.items
		if items.size() > 1:
			team.set_value(items[1][0])
			_refresh_team(side)
	return p


func _fill_leagues(side: String, league_id: String, team_id: String = "") -> void:
	var p: Dictionary = pickers[side]
	var items: Array = []
	for lg: Dictionary in GameData.leagues_in_country(str((p["country"] as UISettingRow).value)):
		items.append([str(lg["id"]), str(lg.get("name", lg["id"]))])
	(p["league"] as UISettingRow).set_items(items, league_id if league_id != "" else null)
	_fill_teams(side, team_id)


func _fill_teams(side: String, team_id: String) -> void:
	var p: Dictionary = pickers[side]
	var items: Array = []
	for t: Dictionary in GameData.teams_in_league(str((p["league"] as UISettingRow).value)):
		items.append([str(t["id"]), str(t.get("name", t["id"]))])
	(p["team"] as UISettingRow).set_items(items, team_id if team_id != "" else null)
	_refresh_team(side)


func _refresh_team(side: String) -> void:
	var p: Dictionary = pickers[side]
	var tid: String = team_id(side)
	var t: Dictionary = GameData.get_team(tid)
	(p["crest"] as TeamCrest).set_team(tid, str((p["kit"] as UISettingRow).value) == "reserva")
	(p["name"] as Label).text = str(t.get("name", "—")).to_upper()
	var lg: Dictionary = GameData.get_league(str(t.get("league_id", "")))
	(p["info"] as Label).text = "%s · %s %d" % [str(lg.get("name", "")), UIKit.tr_ui("Força"), int(t.get("rating", 0))] \
		if not t.is_empty() else ""


func team_id(side: String) -> String:
	var r: UISettingRow = pickers[side]["team"]
	return str(r.value) if r.value != null else ""


func _show_page(i: int) -> void:
	for k: int in pages.size():
		pages[k].visible = k == i
	if InputHub.active_scheme != "toque" and is_inside_tree():
		var first: Control = null
		var all: Array[Control] = UIKit.focusables(pages[i])
		if not all.is_empty():
			first = all[0]
		if first and get_viewport().gui_get_focus_owner() not in tabs.buttons:
			first.grab_focus()


func preferred_focus() -> Control:
	return play_button


func val(key: String) -> Variant:
	return (opts[key] as UISettingRow).value


## Monta o MatchConfig e abre a partida. Retorna o config (testes) ou {} se a escolha for inválida.
func build_config() -> Dictionary:
	var h: String = team_id("home")
	var a: String = team_id("away")
	if h == "" or a == "" or h == a:
		return {}
	var half: float = float(val("duration"))
	var control: String = str(val("control"))
	var ov: Dictionary = {"half_minutes": half, "extra_half_minutes": half * 0.5, "extra_time": bool(val("extra_time")),
		"penalties": bool(val("penalties")), "difficulty": str(val("difficulty")), "control_mode": control,
		"user_side": "none" if control == "spectate" else str(val("user_side")), "time_of_day": str(val("time_of_day")),
		"weather": str(val("weather")),
		"home_kit": str((pickers["home"]["kit"] as UISettingRow).value), "away_kit": str((pickers["away"]["kit"] as UISettingRow).value)}
	var st: String = str(val("stadium"))
	if st != "":
		var base: Dictionary = (GameData.get_team(h).get("stadium", {}) as Dictionary).duplicate()
		base["type"] = st
		if st == "ct_treino":
			base["name"] = "Campo do CT"
			base["capacity"] = 500
		ov["stadium"] = base
	return GameState.build_match_config(h, a, ov)


func play() -> void:
	var cfg: Dictionary = build_config()
	if cfg.is_empty():
		UIToast.show_toast(self, "Escolha dois times diferentes.", "aviso")
		tabs.select(0)
		return
	_remember()
	Settings.set_value("camera", "mode", str(val("camera")))
	Settings.save()
	GameState.return_scene = GameState.MAIN_MENU
	GameState.pending_match = cfg
	SceneRouter.goto(GameState.MATCH_SCENE)


func _remember() -> void:
	var d: Dictionary = {}
	for k: String in opts:
		d[k] = val(k)
	for side: String in ["home", "away"]:
		var p: Dictionary = pickers[side]
		d[side] = {"country": (p["country"] as UISettingRow).value, "league": (p["league"] as UISettingRow).value,
			"team": (p["team"] as UISettingRow).value, "kit": (p["kit"] as UISettingRow).value}
	GameState.session["quick_match"] = d


func on_back() -> void:
	_remember()
	SceneRouter.goto(GameState.MAIN_MENU)
