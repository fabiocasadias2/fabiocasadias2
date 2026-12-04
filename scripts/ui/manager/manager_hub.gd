extends ManagerScreen
## HUB do técnico (estilo tela_2): à esquerda o cartão do PRÓXIMO JOGO, a situação (liga, diretoria, torcida, caixa) e
## as PENDÊNCIAS (caixa de entrada da fachada); à direita a AÇÃO da semana (Dia de jogo → pré-jogo | Avançar semana) e
## os cartões Elenco, Tática, Mercado, Treinos, Finanças, Diretoria, Notícias, Calendário, Competições, Base e Perfil.
## "Avançar" roda `ManagerCareer.finish_week` numa THREAD com spinner (a virada anual pode levar ~1 s no celular);
## nada da tela lê o world enquanto ela roda. No fim: autosave, resumo da semana e, se demitido, a tela da diretoria
## (modo demissão). Ao abrir, aplica a partida 3D que voltou (`resolve_returned_match`).

const TILES: Array = [
	["Elenco", "team", "squad"], ["Tática", "field", "tactics"], ["Mercado", "handshake", "market"],
	["Treinos", "whistle", "training"], ["Finanças", "money", "finance"], ["Diretoria", "shield", "board"],
	["Notícias", "news", "news"], ["Calendário", "calendar", "calendar"], ["Competições", "trophy", "competitions"],
	["Base", "star", "youth"], ["Perfil", "person", "profile"], ["Opções", "gear", "options"],
]

var primary_card: UIMenuCard
var tiles: Array[UIMenuCard] = []
var busy: bool = false
var overlay: Control
var _thread: Thread
var last_week: Dictionary = {}


func _init() -> void:
	ghost_title = ""


func needs_club() -> bool:
	return false


func _build_manager() -> void:
	back_route = GameState.MAIN_MENU
	if GameState.session.has("manager_fixture"):
		var rep: Dictionary = ManagerCareer.resolve_returned_match(c)
		if not rep.is_empty():
			_save()
			_show_match_report.call_deferred(rep)
	_layout()


func _layout() -> void:
	tiles.clear()
	var root: HBoxContainer = UIKit.hbox(16)
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(root)
	var dash: Dictionary = ManagerCareer.dashboard(c)
	# ---------------- esquerda
	var left: VBoxContainer = UIKit.vbox(10)
	left.name = "Left"
	left.custom_minimum_size = Vector2(440, 0)
	root.add_child(left)
	left.add_child(_manager_strip(dash))
	left.add_child(_next_card(dash))
	left.add_child(_status_card(dash))
	left.add_child(_inbox_card())
	var bar: HBoxContainer = make_bottom_bar()
	bar.name = "BottomBar"
	left.add_child(bar)
	var save_b: Button = UIKit.icon_button("check", 72, "DarkButton")
	save_b.name = "SaveButton"
	save_b.tooltip_text = "Salvar"
	save_b.pressed.connect(func() -> void:
		UIToast.show_toast(self, "Carreira salva." if _save() else "Sem espaço de salvamento.", "ok"))
	bar.add_child(save_b)
	# ---------------- direita
	var right: VBoxContainer = UIKit.vbox(10)
	right.name = "Right"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(right)
	var act: Array = _primary_action(dash)
	primary_card = UIMenuCard.create(str(act[0]), str(act[1]), act[2])
	primary_card.tooltip_text = str(act[3])
	primary_card.name = "PrimaryAction"
	primary_card.custom_minimum_size = Vector2(0, 160)
	primary_card.pressed.connect(_on_primary)
	right.add_child(primary_card)
	var grid := GridContainer.new()
	grid.name = "Tiles"
	grid.columns = 4
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	right.add_child(grid)
	var badges: Dictionary = _badges(dash)
	var accents: Array = [UITheme.BLUE, UITheme.PURPLE.lightened(0.2), UITheme.GOLD.darkened(0.45), UITheme.GREEN.darkened(0.45),
		UITheme.BLUE_2.darkened(0.3), UITheme.LILAC_DARK.darkened(0.35), UITheme.RED.darkened(0.35), UITheme.BLUE.darkened(0.2),
		UITheme.GOLD.darkened(0.3), UITheme.GREEN.darkened(0.3), UITheme.PURPLE.lightened(0.05), UITheme.DARK_2]
	var employed: bool = ManagerCareer.employed(c)
	for i: int in TILES.size():
		var it: Array = TILES[i]
		var route: String = str(it[2])
		if not employed and not route in ["news", "profile", "board", "options"]:
			continue
		var t: UIMenuCard = UIMenuCard.create(str(it[0]), str(it[1]), accents[i], "", str(badges.get(route, "")))
		t.name = "Tile_" + route
		t.custom_minimum_size = Vector2(140, 118)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.size_flags_vertical = Control.SIZE_EXPAND_FILL
		t.banner_color = Color(0, 0, 0, 0.35)
		if route == "options":
			t.pressed.connect(func() -> void: ManagerScreen.go("profile", {"tab": 3}))
		else:
			t.pressed.connect(func() -> void: ManagerScreen.go(route))
		grid.add_child(t)
		tiles.append(t)
	var sim: Button = UIKit.button("Simular semana", "DarkButton", "play", Vector2(0, 72))
	sim.clip_text = true
	sim.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sim.name = "SimWeek"
	sim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sim.pressed.connect(func() -> void: advance_week())
	bar.add_child(sim)


func preferred_focus() -> Control:
	return primary_card


func _manager_strip(dash: Dictionary) -> PanelContainer:
	var strip := PanelContainer.new()
	strip.name = "ManagerStrip"
	strip.add_theme_stylebox_override("panel", UITheme.panel(Color(0, 0, 0, 0.55), 2, Color(0, 0, 0, 0), 0, Vector4(12, 6, 16, 6)))
	var h: HBoxContainer = UIKit.hbox(12)
	strip.add_child(h)
	if ManagerCareer.employed(c):
		h.add_child(ManagerUI.crest(ManagerCareer.club_id(c), Vector2(48, 56)))
	var v: VBoxContainer = UIKit.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var cl: Label = UIKit.label(str(dash["club"]), "HeaderLabel")
	cl.clip_text = true
	cl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(cl)
	v.add_child(UIKit.label("%s · nível %d" % [str(dash["manager"]), int(dash["level"])], "SmallLabel"))
	v.add_child(UIKit.label(str(dash["date"]), "SmallLabel"))
	var lv: VBoxContainer = UIKit.vbox(0)
	h.add_child(lv)
	lv.add_child(ManagerUI.chip("Janela aberta" if bool(dash["window_open"]) else "Janela fechada",
		UITheme.GREEN.darkened(0.3) if bool(dash["window_open"]) else UITheme.DARK_2))
	return strip


func _next_card(dash: Dictionary) -> PanelContainer:
	var sec: Array = ManagerUI.section("Próximo jogo", Vector2.ZERO, UITheme.BLUE_2)
	(sec[0] as Control).name = "NextMatch"
	var v: VBoxContainer = sec[1]
	var fx: Dictionary = dash.get("next_fixture", {})
	if fx.is_empty():
		v.add_child(ManagerUI.para("Sem jogos marcados." if ManagerCareer.employed(c) else "Sem clube: aguarde propostas de emprego."))
		return sec[0]
	v.add_child(ManagerUI.fixture_line(fx, true))
	var this_week: bool = not (dash.get("week_fixtures", []) as Array).is_empty()
	var sub: Label = UIKit.label("%s · %s · %s%s" % [str(fx["comp_name"]), str(fx["round_name"]), str(fx["date_label"]),
		"  (ESTA SEMANA)" if this_week else ""], "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sub)
	return sec[0]


func _status_card(dash: Dictionary) -> PanelContainer:
	var sec: Array = ManagerUI.section("", Vector2.ZERO, UITheme.LILAC_DARK)
	(sec[0] as Control).name = "Status"
	var v: VBoxContainer = sec[1]
	var lg: Dictionary = dash.get("league", {})
	var fin: Dictionary = dash.get("finance", {})
	var line: String = ""
	if not lg.is_empty():
		line = "%dº de %d · %d pts em %d jogos" % [int(lg["pos"]), int(lg["teams"]), int(lg["points"]), int(lg["played"])]
	if not fin.is_empty():
		line += ("   ·   " if line != "" else "") + "Caixa %s" % ManagerUI.money(fin["balance"])
	if line != "":
		v.add_child(UIKit.label(line, "HeaderLabel"))
	var h: HBoxContainer = UIKit.hbox(14)
	v.add_child(h)
	var m1: VBoxContainer = ManagerUI.meter("Diretoria", float(dash["board_confidence"]), 100.0, ManagerUI.level_color(float(dash["board_confidence"])))
	m1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(m1)
	var m2: VBoxContainer = ManagerUI.meter("Torcida", float(dash["fans"]), 100.0, ManagerUI.level_color(float(dash["fans"])))
	m2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(m2)
	if bool(dash.get("ultimatum", false)):
		var w: Label = UIKit.label("ULTIMATO DA DIRETORIA: melhore os resultados!", "HeaderLabel")
		w.add_theme_color_override("font_color", UITheme.RED_2)
		v.add_child(w)
	return sec[0]


func _inbox_card() -> PanelContainer:
	var sec: Array = ManagerUI.section("Pendências", Vector2.ZERO, UITheme.GOLD)
	(sec[0] as Control).name = "Inbox"
	(sec[0] as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v: VBoxContainer = sec[1]
	var sl: Array = ManagerUI.scroll_list(4)
	v.add_child(sl[0])
	var items: Array = ManagerCareer.inbox(c)
	if items.is_empty():
		var news: Array = ManagerCareer.news(c, 3)
		if news.is_empty():
			(sl[1] as VBoxContainer).add_child(ManagerUI.para("Nada pendente."))
		for n: Variant in news:
			(sl[1] as VBoxContainer).add_child(ManagerUI.para("• " + str((n as Dictionary)["headline"])))
		return sec[0]
	var icons: Dictionary = {"proposta": "handshake", "contraproposta": "swap", "renovacao": "edit", "emprego": "shield",
		"coletiva": "message", "pedido_saida": "info", "contrato": "list"}
	var routes: Dictionary = {"proposta": ["market", {"tab": 2}], "contraproposta": ["market", {"tab": 2}],
		"renovacao": ["board", {}], "emprego": ["profile", {}], "coletiva": ["news", {"tab": 1}],
		"pedido_saida": ["squad", {"player": ""}], "contrato": ["squad", {"player": ""}]}
	for it: Variant in items.slice(0, 8):
		var d: Dictionary = it
		var b: Button = ManagerUI.row_button(str(d["title"]), str(d["text"]), str(icons.get(str(d["kind"]), "info")), 54)
		b.name = "Inbox_%s_%s" % [str(d["kind"]), str(d["ref"]).replace("-", "_")]
		var r: Array = routes.get(str(d["kind"]), ["news", {}])
		var pl: Dictionary = (r[1] as Dictionary).duplicate()
		if pl.has("player"):
			pl["player"] = str(d["ref"])
		b.pressed.connect(func() -> void: ManagerScreen.go(str(r[0]), pl))
		(sl[1] as VBoxContainer).add_child(b)
	return sec[0]


func _badges(dash: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var deals: int = 0
	var unhappy: int = 0
	for it: Variant in ManagerCareer.inbox(c):
		var k: String = str((it as Dictionary)["kind"])
		if k in ["proposta", "contraproposta"]:
			deals += 1
		elif k in ["pedido_saida", "contrato"]:
			unhappy += 1
	if deals > 0:
		out["market"] = str(deals)
	if unhappy > 0:
		out["squad"] = str(unhappy)
	var press: int = ManagerCareer.press_pending(c).size()
	if press > 0:
		out["news"] = "Coletiva"
	if int(dash.get("skill_points", 0)) > 0:
		out["profile"] = "%d pt" % int(dash["skill_points"])
	if not (c.get("job_offers", []) as Array).is_empty():
		out["profile"] = "Propostas"
	if bool(dash.get("ultimatum", false)):
		out["board"] = "Ultimato"
	if not bool(c.get("week", {}).get("trained", false)) and ManagerCareer.employed(c):
		out["training"] = "Semana"
	return out


## [título, ícone, cor, subtítulo] da ação principal.
func _primary_action(dash: Dictionary) -> Array:
	if not ManagerCareer.employed(c):
		return ["Avançar semana", "right", UITheme.BLUE, "Sem clube: avance e aguarde propostas de emprego"]
	var wf: Array = dash.get("week_fixtures", [])
	if not wf.is_empty():
		var f: Dictionary = wf[0]
		return ["Dia de jogo", "ball", UITheme.RED.darkened(0.1), "%s x %s · escalação, tática e partida" % [f["home_name"], f["away_name"]]]
	return ["Avançar semana", "right", UITheme.BLUE, "Treino, jogos do mundo, mercado, diretoria e notícias"]


func _on_primary() -> void:
	if busy:
		return
	var wf: Array = ManagerCareer.week_fixtures(c)
	if ManagerCareer.employed(c) and not wf.is_empty():
		ManagerScreen.go("prematch", {"ref": str((wf[0] as Dictionary)["ref"])})
		return
	advance_week()


# ============================================================================================ avançar semana

## Fecha a semana. sync = true roda na mesma thread (testes); senão numa Thread com spinner.
func advance_week(sync: bool = false) -> void:
	if busy:
		return
	busy = true
	_show_overlay()
	if sync or OS.get_processor_count() < 2:
		_week_done(ManagerCareer.finish_week(c))
		return
	_thread = Thread.new()
	var car: Dictionary = c
	if _thread.start(func() -> Dictionary: return ManagerCareer.finish_week(car)) != OK:
		_thread = null
		_week_done(ManagerCareer.finish_week(c))


func _process(_delta: float) -> void:
	if _thread != null and not _thread.is_alive():
		var out: Dictionary = _thread.wait_to_finish()
		_thread = null
		_week_done(out)


func _show_overlay() -> void:
	overlay = Control.new()
	overlay.name = "Busy"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.08, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var p := PanelContainer.new()
	p.theme_type_variation = "GlassPanel"
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	overlay.add_child(p)
	var v: VBoxContainer = UIKit.vbox(10)
	p.add_child(v)
	var sp := UISpinner.new()
	sp.custom_minimum_size = Vector2(64, 64)
	sp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(sp)
	v.add_child(UIKit.label("Simulando a semana...", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	(func() -> void: p.position = (size - p.size) * 0.5).call_deferred()


func _week_done(out: Dictionary) -> void:
	last_week = out
	busy = false
	if overlay != null:
		overlay.queue_free()
		overlay = null
	if bool(c.get("options", {}).get("autosave", true)):
		_save()
	if bool(out.get("sacked", false)):
		ManagerScreen.go("board", {"sacked": true})
		return
	rebuild()
	_show_week_summary(out)


func _save() -> bool:
	var slot: int = SaveSystem.current_slot if SaveSystem.current_slot > 0 else SaveSystem.first_free_slot()
	if slot <= 0:
		return false
	return ManagerCareer.save(slot)


func _show_week_summary(out: Dictionary) -> void:
	var v: VBoxContainer = UIKit.vbox(8)
	v.custom_minimum_size = Vector2(820, 0)
	for info: Variant in out.get("results", []):
		v.add_child(ManagerUI.fixture_line(info as Dictionary))
	var tr: Dictionary = out.get("training", {})
	if not tr.is_empty():
		v.add_child(ManagerUI.para("Treino (%s): %d jogador(es) evoluíram, %d lesão(ões), condição média %d." % [
			str((TrainingPlan.FOCI.get(str(tr.get("focus", "")), {}) as Dictionary).get("name", "")),
			(tr.get("gains", {}) as Dictionary).size(), (tr.get("injuries", []) as Array).size(), roundi(float(tr.get("fitness_avg", 0)))]))
	var fin: Dictionary = out.get("finance", {})
	if not fin.is_empty():
		v.add_child(ManagerUI.para("Finanças da semana: receitas %s · despesas %s · saldo %s" % [ManagerUI.money(fin["income"]),
			ManagerUI.money(fin["expense"]), ManagerUI.money(int(fin["income"]) - int(fin["expense"]))]))
	var news: Array = out.get("news", [])
	for n: Variant in news.slice(0, 5):
		v.add_child(ManagerUI.para("• " + str((n as Dictionary)["headline"])))
	if v.get_child_count() == 0:
		v.add_child(ManagerUI.para("Semana tranquila."))
	UIDialog.custom(self, "Semana concluída · %s" % CompetitionRunner.date_label(GameData.world), v, ["OK"])


func _show_match_report(rep: Dictionary) -> void:
	var v: VBoxContainer = UIKit.vbox(8)
	v.custom_minimum_size = Vector2(760, 0)
	v.add_child(ManagerUI.fixture_line(rep["info"], true))
	var o: String = {"V": "Vitória!", "E": "Empate.", "D": "Derrota."}.get(str(rep.get("outcome", "")), "")
	v.add_child(UIKit.label(o, "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	UIDialog.custom(self, "Resultado registrado", v, ["OK"])


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
		_save()
	super()
