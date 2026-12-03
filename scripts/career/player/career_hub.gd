extends CareerScreen
## HUB da Carreira de Jogador (estilo tela_2): o jogador 3D (modelo do dono, uniforme do clube) no centro, à
## esquerda os cartões "Próximo jogo" (com a situação: titular / banco / fora e a confiança do técnico) e "Último
## jogo"; à direita a AÇÃO DA SEMANA (treinar → jogar → avançar) e os cartões Calendário, Upgrade, Mensagens,
## Contratos, Estatísticas e Seleção. Barra inferior: voltar, confiança, Simular semana.
## Ao abrir: aplica o resultado da partida 3D que voltou (PlayerCareer.resolve_returned_match), e abre a
## apresentação (contratação) / troféu / intro pendentes.

var stage: MenuStage3D
var primary_card: UIMenuCard
var tiles: Array[UIMenuCard] = []
var busy: bool = false


func _init() -> void:
	bg_style = "menu"


func _build_backdrop() -> void:
	var car: Dictionary = GameState.career
	if not PlayerCareer.is_active(car):
		return
	stage = MenuStage3D.new()
	stage.name = "Stage"
	add_child(stage)
	stage.setup({"scenery": "", "floor": false})
	stage.add_player(CareerScreen.user_model(car), CareerScreen.user_kit(car), Vector3(0, 0, 0), 0.0, "vitrine_bracos_tras")
	stage.aim_camera(Vector3(0, 1.2, 4.6), Vector3(0, 1.12, 0), 36.0, false)


func _build_career() -> void:
	if ghost:
		ghost.text = ""
	# pendências (cinemáticas) antes de montar a tela
	var report: Dictionary = PlayerCareer.resolve_returned_match(c)
	var flags: Dictionary = c.get("flags", {})
	if not bool(flags.get("intro_seen", false)):
		_go_deferred(PlayerCareer.ROUTES["intro"], {})
		return
	if str(flags.get("presentation", "")) != "":
		_go_deferred(PlayerCareer.ROUTES["presentation"], {"mode": "signing"})
		return
	if flags.get("trophy", {}) is Dictionary and not (flags.get("trophy", {}) as Dictionary).is_empty():
		_go_deferred(PlayerCareer.ROUTES["presentation"], {"mode": "trophy"})
		return
	if stage == null:
		_build_backdrop()
		if stage != null:
			move_child(stage, bg.get_index() + 1)
	_layout()
	if not report.is_empty():
		_show_reports.call_deferred([report], [])
	var msg: String = str(SceneRouter.payload.get("toast", ""))
	if msg != "":
		UIToast.show_toast(self, msg, "info")


func _go_deferred(path: String, pl: Dictionary) -> void:
	(func() -> void: SceneRouter.goto(path, pl)).call_deferred()


func _layout() -> void:
	for ch: Node in body.get_children():
		ch.queue_free()
	tiles.clear()
	var root: HBoxContainer = UIKit.hbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(root)
	# ---- esquerda ----
	var left: VBoxContainer = UIKit.vbox(14)
	left.custom_minimum_size = Vector2(400, 0)
	root.add_child(left)
	left.add_child(make_player_strip())
	left.add_child(_next_card())
	left.add_child(_last_card())
	left.add_child(UIKit.expand())
	# ---- centro ----
	var center: VBoxContainer = UIKit.vbox(8)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var top_icons: HBoxContainer = UIKit.hbox(12)
	top_icons.alignment = BoxContainer.ALIGNMENT_END
	center.add_child(top_icons)
	var save_b: Button = UIKit.icon_button("check", 60, "GhostButton")
	save_b.name = "SaveButton"
	save_b.tooltip_text = "Salvar"
	save_b.pressed.connect(_save_now)
	top_icons.add_child(save_b)
	var opt_b: Button = UIKit.icon_button("gear", 60, "GhostButton")
	opt_b.name = "OptionsButton"
	opt_b.pressed.connect(func() -> void: SceneRouter.goto(PlayerCareer.ROUTES["options"]))
	top_icons.add_child(opt_b)
	center.add_child(UIKit.expand())
	center.add_child(_week_status())
	var bar: HBoxContainer = UIKit.hbox(12)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(bar)
	var back: Button = UIKit.back_button()
	back.pressed.connect(on_back)
	bar.add_child(back)
	var sim: Button = UIKit.button("Simular semana", "DarkButton", "play", Vector2(280, 72))
	sim.name = "SimWeek"
	sim.pressed.connect(_simulate_week)
	bar.add_child(sim)
	# ---- direita ----
	var right: VBoxContainer = UIKit.vbox(12)
	right.custom_minimum_size = Vector2(400, 0)
	root.add_child(right)
	var act: Array = _primary_action()
	primary_card = UIMenuCard.create(str(act[0]), str(act[1]), act[2], str(act[3]))
	primary_card.name = "PrimaryAction"
	primary_card.custom_minimum_size = Vector2(400, 210)
	primary_card.pressed.connect(_on_primary)
	right.add_child(primary_card)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	right.add_child(grid)
	var p: Dictionary = PlayerCareer.player(c)
	var unread: int = CareerCoach.unread_count(c)
	var offers: int = CareerMarket.open_offers(c).size()
	var nat: Dictionary = c.get("national", {})
	var nat_badge: String = "Convocado" if bool(nat.get("senior_called", false)) or bool(nat.get("youth_called", false)) else ""
	for it: Array in [["Calendário", "calendar", UITheme.BLUE, "calendar", ""],
			["Upgrade", "up", UITheme.PURPLE.lightened(0.2), "upgrade", ("%d XP" % int(p.get("xp", 0))) if int(p.get("xp", 0)) >= 100 else ""],
			["Mensagens", "message", UITheme.LILAC_DARK.darkened(0.25), "messages", str(unread) if unread > 0 else ""],
			["Contratos", "handshake", UITheme.GOLD.darkened(0.45), "contracts", str(offers) if offers > 0 else ""],
			["Estatísticas", "chart", UITheme.BLUE_2.darkened(0.3), "stats", ""],
			["Seleção", "flag", UITheme.GREEN.darkened(0.45), "national", nat_badge]]:
		var t: UIMenuCard = UIMenuCard.create(str(it[0]), str(it[1]), it[2], "", str(it[4]))
		t.name = "Tile_" + str(it[3])
		t.custom_minimum_size = Vector2(194, 118)
		t.banner_color = Color(0, 0, 0, 0.35)
		t.pressed.connect(func() -> void: SceneRouter.goto(PlayerCareer.ROUTES[str(it[3])]))
		grid.add_child(t)
		tiles.append(t)
	right.add_child(UIKit.expand())


func preferred_focus() -> Control:
	return primary_card


## [título, ícone, cor, subtítulo] da ação principal da semana.
func _primary_action() -> Array:
	if not PlayerCareer.training_done(c):
		return ["Treino da semana", "whistle", UITheme.RED.darkened(0.15), "Minijogo no CT: nota S/A/B/C/D vira XP"]
	var pf: Array = PlayerCareer.pending_fixtures(c)
	if not pf.is_empty():
		var f: Dictionary = pf[0]
		return ["Dia de jogo", "ball", UITheme.RED.darkened(0.1), "%s x %s" % [str(f["home_name"]), str(f["away_name"])]]
	return ["Avançar semana", "right", UITheme.BLUE, "Simular o resto da rodada e ver as novidades"]


func _on_primary() -> void:
	if busy:
		return
	if not PlayerCareer.training_done(c):
		SceneRouter.goto(PlayerCareer.ROUTES["training"])
		return
	var pf: Array = PlayerCareer.pending_fixtures(c)
	if not pf.is_empty():
		_ask_match(pf[0])
		return
	_advance()


func _ask_match(fx: Dictionary) -> void:
	var st: Dictionary = PlayerCareer.status_for(c, fx)
	var situ: String = {"titular": "Você é TITULAR.", "reserva": "Você começa no BANCO e entra se o técnico chamar.",
		"fora": "Você NÃO foi relacionado."}.get(str(st["status"]), "")
	var txt: String = "%s\n%s · %s\n\n%s\n%s" % ["%s x %s" % [fx["home_name"], fx["away_name"]], str(fx["comp_name"]),
		str(fx.get("round_name", "")), situ, str(st.get("reason", ""))]
	var opts: Array = ["Jogar (3D)", "Simular", "Cancelar"] if str(st["status"]) != "fora" else ["Simular", "Cancelar"]
	var d: UIDialog = UIDialog.message(self, CareerCoach.coach_name(c), txt, opts, "ball")
	d.closed.connect(func(i: int) -> void:
		var choice: String = str(opts[i]) if i >= 0 and i < opts.size() else "Cancelar"
		if choice == "Jogar (3D)":
			PlayerCareer.prepare_match(c, fx)
			SceneRouter.goto(GameState.MATCH_SCENE)
		elif choice == "Simular":
			var rep: Dictionary = PlayerCareer.simulate_fixture(c, fx)
			_layout()
			_show_reports([rep], []))


func _advance() -> void:
	busy = true
	var out: Dictionary = PlayerCareer.finish_week(c)
	busy = false
	_after_week(out)


func _simulate_week() -> void:
	if busy:
		return
	busy = true
	var out: Dictionary = PlayerCareer.auto_week(c)
	busy = false
	_after_week(out)


func _after_week(out: Dictionary) -> void:
	if not PlayerCareer.is_active(c):
		SceneRouter.goto(PlayerCareer.ROUTES["stats"], {"retired": true})
		return
	var flags: Dictionary = c.get("flags", {})
	if str(flags.get("presentation", "")) != "" or not (flags.get("trophy", {}) as Dictionary).is_empty():
		SceneRouter.goto(PlayerCareer.ROUTES["hub"])
		return
	_layout()
	_show_reports(out.get("matches", []), out.get("events", []))


## Resumo: partidas do usuário + eventos (propostas, convocações, prêmios...).
func _show_reports(reports: Array, events: Array) -> void:
	if reports.is_empty() and events.is_empty():
		UIToast.show_toast(self, "Semana concluída · %s" % CompetitionRunner.date_label(GameData.world), "info")
		return
	var v: VBoxContainer = UIKit.vbox(10)
	v.custom_minimum_size = Vector2(760, 0)
	for r: Variant in reports:
		v.add_child(_report_row(r as Dictionary))
	for e: Variant in events:
		var ed: Dictionary = e
		var h: HBoxContainer = UIKit.hbox(10)
		var icon: String = {"offer": "handshake", "call_up": "flag", "trophy": "trophy", "award": "star", "aging": "stopwatch",
			"retired": "close", "free": "swap", "youth": "person"}.get(str(ed["kind"]), "info")
		h.add_child(UIIcon.make(icon, 34, UITheme.GOLD))
		var l: Label = UIKit.label(str(ed["text"]), "HeaderLabel")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		v.add_child(h)
	UIDialog.custom(self, "Resumo da semana", v, ["OK"])


func _report_row(r: Dictionary) -> Control:
	var fx: Dictionary = r.get("fixture", {})
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.panel(Color(1, 1, 1, 0.08), 4, Color(0, 0, 0, 0), 0, Vector4(14, 8, 14, 8)))
	var h: HBoxContainer = UIKit.hbox(12)
	p.add_child(h)
	var hc := TeamCrest.new()
	hc.custom_minimum_size = Vector2(44, 50)
	hc.set_team(str(fx.get("home", "")))
	h.add_child(hc)
	var mid: VBoxContainer = UIKit.vbox(0)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(mid)
	mid.add_child(UIKit.label("%s  %d x %d  %s" % [str(fx.get("home_name", "")), int(r["home_goals"]), int(r["away_goals"]),
		str(fx.get("away_name", ""))], "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var line: String
	if int(r["minutes"]) > 0:
		line = "Nota %.1f · %d min · %d gol(s) · %d assist. · +%d XP" % [float(r["rating"]), int(r["minutes"]), int(r["goals"]),
			int(r["assists"]), int(r["xp"])]
	else:
		line = "Ficou no banco" if str(r.get("status", "")) == "reserva" else "Não relacionado"
	mid.add_child(UIKit.label("%s · %s" % [str(fx.get("comp_name", "")), line], "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var ac := TeamCrest.new()
	ac.custom_minimum_size = Vector2(44, 50)
	ac.set_team(str(fx.get("away", "")))
	h.add_child(ac)
	return p


func _next_card() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "NextMatch"
	p.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.NAVY_2, 0.88), 4, Color(UITheme.BLUE_2, 0.8), 2,
		Vector4(16, 10, 16, 12)))
	var v: VBoxContainer = UIKit.vbox(6)
	p.add_child(v)
	var t: Label = section_title("Próximo jogo")
	t.add_theme_font_size_override("font_size", 24)
	v.add_child(t)
	var nf: Dictionary = PlayerCareer.next_fixture(c)
	if nf.is_empty():
		v.add_child(UIKit.label("Sem jogos marcados.", "", HORIZONTAL_ALIGNMENT_CENTER))
		return p
	var row: HBoxContainer = UIKit.hbox(10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	for side: String in ["home", "away"]:
		var cr := TeamCrest.new()
		cr.custom_minimum_size = Vector2(58, 66)
		cr.set_team(str(nf[side]))
		if GameData.get_team(str(nf[side])).is_empty() and not GameData.get_country(str(nf[side])).is_empty():
			var fl := FlagChip.new().set_country(str(nf[side]))
			row.add_child(fl)
		else:
			row.add_child(cr)
		if side == "home":
			row.add_child(UIKit.label("x", "TitleLabel"))
	v.add_child(UIKit.label("%s x %s" % [nf["home_name"], nf["away_name"]], "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UIKit.label("%s · %s" % [str(nf["comp_name"]), str(nf.get("date_label", ""))], "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var st: Dictionary = PlayerCareer.status_for(c, nf)
	var col: Color = {"titular": UITheme.GREEN, "reserva": UITheme.ORANGE, "fora": UITheme.RED}.get(str(st["status"]), UITheme.MUTED)
	var sh: HBoxContainer = UIKit.hbox(8)
	sh.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(sh)
	sh.add_child(chip({"titular": "TITULAR", "reserva": "BANCO", "fora": "FORA"}.get(str(st["status"]), "?"), col.darkened(0.2)))
	var why: Label = UIKit.label(str(st.get("reason", "")), "SmallLabel")
	sh.add_child(why)
	return p


func _last_card() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "LastMatch"
	p.add_theme_stylebox_override("panel", UITheme.panel(Color("#20622f"), 4, Color(UITheme.GOLD, 0.7), 2, Vector4(14, 8, 14, 10)))
	var v: VBoxContainer = UIKit.vbox(4)
	p.add_child(v)
	var t: Label = section_title("Último jogo")
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", UITheme.GOLD)
	v.add_child(t)
	var lm: Dictionary = c.get("last_match", {})
	if lm.is_empty():
		v.add_child(UIKit.label("Nenhuma partida ainda.", "", HORIZONTAL_ALIGNMENT_CENTER))
		return p
	var row: HBoxContainer = UIKit.hbox(10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var hc := TeamCrest.new()
	hc.custom_minimum_size = Vector2(48, 54)
	hc.set_team(str(lm["home"]))
	row.add_child(hc)
	row.add_child(UIKit.label("%d - %d" % [int(lm["home_goals"]), int(lm["away_goals"])], "TitleLabel"))
	var ac := TeamCrest.new()
	ac.custom_minimum_size = Vector2(48, 54)
	ac.set_team(str(lm["away"]))
	row.add_child(ac)
	var txt: String = ("Nota %.1f · %d min · %d G · %d A" % [float(lm["rating"]), int(lm["minutes"]), int(lm["goals"]),
		int(lm["assists"])]) if int(lm["minutes"]) > 0 else "Não entrou em campo"
	v.add_child(UIKit.label(txt, "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER))
	return p


## Barra da semana: confiança do técnico + passos treino/jogo.
func _week_status() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "WeekStatus"
	p.add_theme_stylebox_override("panel", UITheme.panel(Color(0, 0, 0, 0.5), 4, Color(0, 0, 0, 0), 0, Vector4(18, 8, 18, 8)))
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var h: HBoxContainer = UIKit.hbox(18)
	p.add_child(h)
	var tr: float = CareerCoach.trust(c)
	var tv: VBoxContainer = UIKit.vbox(2)
	h.add_child(tv)
	tv.add_child(UIKit.label("Confiança do técnico: %s" % CareerCoach.trust_label(tr), "SmallLabel"))
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(260, 14)
	bar.show_percentage = false
	bar.value = tr
	var fill: StyleBoxFlat = UITheme.panel(UITheme.GREEN if tr >= 60 else (UITheme.ORANGE if tr >= 35 else UITheme.RED), 3,
		Color(0, 0, 0, 0), 0, Vector4.ZERO)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", UITheme.panel(Color(1, 1, 1, 0.15), 3, Color(0, 0, 0, 0), 0, Vector4.ZERO))
	tv.add_child(bar)
	var trained: bool = PlayerCareer.training_done(c)
	var pend: int = PlayerCareer.pending_fixtures(c).size()
	var games: int = PlayerCareer.week_fixtures(c).size()
	for it: Array in [["Treino", trained, "whistle"], ["Jogo" if games > 0 else "Sem jogo", games > 0 and pend == 0, "ball"]]:
		var s: HBoxContainer = UIKit.hbox(6)
		s.add_child(UIIcon.make("check" if bool(it[1]) else str(it[2]), 28, UITheme.GREEN if bool(it[1]) else UITheme.MUTED))
		s.add_child(UIKit.label(str(it[0]), "HeaderLabel"))
		h.add_child(s)
	return p


func _save_now() -> void:
	var slot: int = SaveSystem.current_slot if SaveSystem.current_slot > 0 else SaveSystem.first_free_slot()
	if slot <= 0:
		slot = 1
	if PlayerCareer.save(slot):
		UIToast.show_toast(self, "Carreira salva no slot %d" % slot, "ok")
	else:
		UIToast.show_toast(self, "Não foi possível salvar", "erro")


func on_back() -> void:
	var d: UIDialog = UIDialog.confirm(self, "Sair da carreira", "Salvar e voltar ao menu principal?", "Salvar e sair", "Cancelar")
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			if SaveSystem.current_slot > 0 or SaveSystem.first_free_slot() > 0:
				PlayerCareer.save(SaveSystem.current_slot if SaveSystem.current_slot > 0 else SaveSystem.first_free_slot())
			SceneRouter.goto(GameState.MAIN_MENU))
