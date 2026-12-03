extends CareerScreen
## Contratos (tela_5): à esquerda RENOVAÇÃO (proposta de renovação do clube atual, ou o contrato vigente), à
## direita CONTRATOS — grade 2×2 com as propostas abertas (profissional, transferência, empréstimo), cada uma com
## escudo, força do clube, liga, tipo e salário; vagas vazias com o escudo "?". Tocar num cartão abre a negociação:
## Aceitar / Contraproposta (+15%) / Recusar. Barra: Pedir transferência e Contratar agente.
## Assinar com clube novo dispara a apresentação (flags.presentation → HUB → presentation.tscn).

var first: Control = null


func _init() -> void:
	ghost_title = "Contratos"


func _build_career() -> void:
	var v: VBoxContainer = UIKit.vbox(14)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 70
	body.add_child(v)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.NAVY_2, 0.92), 0, Color(0, 0, 0, 0), 0, Vector4(28, 16, 28, 24)))
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(frame)
	var row: HBoxContainer = UIKit.hbox(18)
	frame.add_child(row)
	var left: VBoxContainer = UIKit.vbox(14)
	left.custom_minimum_size = Vector2(400, 0)
	row.add_child(left)
	left.add_child(section_title("Renovação"))
	var ren: Dictionary = {}
	var others: Array = []
	for o: Variant in CareerMarket.open_offers(c):
		if str((o as Dictionary)["kind"]) == "renovacao":
			ren = o
		else:
			others.append(o)
	left.add_child(UIKit.expand())
	if not ren.is_empty():
		left.add_child(_offer_card(ren))
	else:
		left.add_child(_current_card())
	left.add_child(UIKit.expand())
	var sep := ColorRect.new()
	sep.color = Color(1, 1, 1, 0.12)
	sep.custom_minimum_size = Vector2(4, 0)
	row.add_child(sep)
	var right: VBoxContainer = UIKit.vbox(14)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	right.add_child(section_title("Contratos"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(grid)
	for i: int in 4:
		if i < others.size():
			grid.add_child(_offer_card(others[i]))
		else:
			grid.add_child(_empty_card())
	var bar: HBoxContainer = make_bottom_bar()
	v.add_child(bar)
	var info: Label = UIKit.label(_window_text(), "SmallLabel")
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.custom_minimum_size = Vector2(200, 0)
	bar.add_child(info)
	bar.move_child(info, 1)
	if str(c["phase"]) == "pro":
		var tb: Button = UIKit.button("Pedir transferência", "DarkButton", "swap", Vector2(250, 64))
		tb.name = "RequestTransfer"
		tb.disabled = bool(c.get("transfer_requested", false))
		tb.pressed.connect(_request)
		bar.add_child(tb)
	var ag: Dictionary = c.get("agent", {})
	var ab: Button = UIKit.button("Agente: %s" % str(ag.get("name", "")) if bool(ag.get("hired", false)) else "Contratar agente",
		"DarkButton", "handshake", Vector2(250, 64))
	ab.name = "Agent"
	ab.disabled = bool(ag.get("hired", false))
	ab.pressed.connect(func() -> void:
		CareerMarket.hire_agent(c)
		UIToast.show_toast(self, "Agente contratado: %s (5%% dos salários). Propostas melhores!" % str(c["agent"]["name"]), "ok", 3.5)
		SceneRouter.goto(PlayerCareer.ROUTES["contracts"]))
	bar.add_child(ab)


func preferred_focus() -> Control:
	return first


func _window_text() -> String:
	var ct: Dictionary = c.get("contract", {})
	var aw: int = int(GameData.world["abs_week"])
	var win: String = "Janela de transferências ABERTA" if CareerMarket.in_window(aw) else "Janela fechada (abre em janeiro e julho)"
	return "%s · Contrato até %d · %s/sem · %s" % [win, int(ct.get("until", 0)), Ratings.format_money(int(ct.get("wage", 0))),
		CareerMarket.ROLE_NAMES.get(str(ct.get("role", "")), "")]


func _card_frame(bg_col: Color) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(380, 200)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for s: String in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(s, UITheme.panel(bg_col if s != "hover" else bg_col.lightened(0.06), 0, Color(0, 0, 0, 0), 0, Vector4.ZERO))
	b.add_theme_stylebox_override("focus", UITheme.panel(Color(0, 0, 0, 0), 0, UITheme.RED, 5, Vector4.ZERO))
	return b


func _empty_card() -> Control:
	var b := _card_frame(UITheme.BLUE.darkened(0.3))
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = true
	var ic := UIIcon.make("shield", 110, Color(UITheme.NAVY_2, 0.55))
	ic.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	var q: Label = UIKit.label("?", "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	q.add_theme_color_override("font_color", Color(UITheme.NAVY_2, 0.7))
	q.add_theme_font_size_override("font_size", 70)
	q.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	b.add_child(q)
	return b


func _card_body(b: Button, tid: String, kind_text: String, value_text: String, sub: String) -> void:
	var v: VBoxContainer = UIKit.vbox(0)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var head := PanelContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_stylebox_override("panel", UITheme.panel(UITheme.PURPLE.lightened(0.3), 0, Color(0, 0, 0, 0), 0, Vector4(14, 6, 14, 6)))
	v.add_child(head)
	var hh: HBoxContainer = UIKit.hbox(10)
	hh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(hh)
	var lg: Dictionary = GameData.get_league(str(GameData.get_team(tid).get("league_id", "")))
	hh.add_child(FlagChip.new().set_country(str(GameData.get_team(tid).get("country_id", ""))))
	var ll: Label = UIKit.label(str(lg.get("short", lg.get("name", ""))).to_upper(), "HeaderLabel")
	ll.clip_text = true
	ll.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ll.custom_minimum_size = Vector2(60, 0)
	hh.add_child(ll)
	var mid: HBoxContainer = UIKit.hbox(18)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(mid)
	var cv: VBoxContainer = UIKit.vbox(4)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_child(cv)
	var cr := TeamCrest.new()
	cr.custom_minimum_size = Vector2(80, 90)
	cr.set_team(tid)
	cr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cv.add_child(cr)
	var tn: Label = UIKit.label(CompetitionRunner.team_name(tid), "InkSmall", HORIZONTAL_ALIGNMENT_CENTER)
	cv.add_child(tn)
	var ovr := PanelContainer.new()
	ovr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ovr.add_theme_stylebox_override("panel", UITheme.panel(UITheme.WHITE, 3, Color(UITheme.INK, 0.2), 1, Vector4(8, 0, 8, 2)))
	ovr.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var ov: VBoxContainer = UIKit.vbox(0)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ovr.add_child(ov)
	var rating: int = int(GameData.world["teams"].get(tid, {}).get("rating", GameData.get_team(tid).get("rating", 60)))
	ov.add_child(UIKit.label(str(rating), "InkLabel", HORIZONTAL_ALIGNMENT_CENTER))
	ov.add_child(UIKit.label("OVR", "InkSmall", HORIZONTAL_ALIGNMENT_CENTER))
	mid.add_child(ovr)
	var rv: VBoxContainer = UIKit.vbox(8)
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_child(rv)
	var kl: Label = UIKit.label(kind_text.to_upper(), "InkLabel")
	kl.add_theme_font_override("font", UITheme.font_title())
	kl.add_theme_font_size_override("font_size", 24)
	rv.add_child(kl)
	var val := PanelContainer.new()
	val.mouse_filter = Control.MOUSE_FILTER_IGNORE
	val.add_theme_stylebox_override("panel", UITheme.panel(Color("#ddd5c4"), 0, Color(0, 0, 0, 0), 0, Vector4(18, 6, 26, 6)))
	rv.add_child(val)
	var vl: Label = UIKit.label(value_text, "InkLabel")
	vl.add_theme_font_size_override("font_size", 28)
	val.add_child(vl)
	var sl: Label = UIKit.label(sub.replace(" · multa", "\nmulta"), "InkSmall")
	rv.add_child(sl)


func _offer_card(o: Dictionary) -> Control:
	var b := _card_frame(Color("#ece6da"))
	b.name = "Offer_" + str(o["id"])
	var sub: String = CareerMarket.ROLE_NAMES.get(str(o["role"]), "")
	if str(o["kind"]) == "emprestimo":
		sub += " · %d semanas" % int(o.get("loan_weeks", 26))
	else:
		sub += " · %d ano(s)" % int(o["years"])
	if int(o.get("fee", 0)) > 0:
		sub += " · multa %s" % Ratings.format_money(int(o["fee"]))
	_card_body(b, str(o["team_id"]), CareerMarket.KIND_NAMES.get(str(o["kind"]), "Proposta"), "%s/sem" % Ratings.format_money(int(o["wage"])), sub)
	b.pressed.connect(_negotiate.bind(str(o["id"])))
	if first == null:
		first = b
	return b


func _current_card() -> Control:
	var ct: Dictionary = c.get("contract", {})
	var b := _card_frame(Color("#ece6da"))
	b.name = "CurrentContract"
	b.focus_mode = Control.FOCUS_NONE
	_card_body(b, str(c.get("club_id", "")), "Contrato atual", "%s/sem" % Ratings.format_money(int(ct.get("wage", 0))),
		"Até %d · %s" % [int(ct.get("until", 0)), CareerMarket.ROLE_NAMES.get(str(ct.get("role", "")), "")])
	return b


func _negotiate(oid: String) -> void:
	var o: Dictionary = CareerMarket.find_offer(c, oid)
	if o.is_empty():
		return
	var txt: String = "%s\n%s\n\nSalário: %s por semana\n%s\nPapel no elenco: %s" % [CompetitionRunner.team_name(str(o["team_id"])),
		CareerMarket.KIND_NAMES.get(str(o["kind"]), ""), Ratings.format_money(int(o["wage"])),
		("Duração: %d ano(s)" % int(o["years"])) if str(o["kind"]) != "emprestimo" else ("Empréstimo de %d semanas" % int(o.get("loan_weeks", 26))),
		CareerMarket.ROLE_NAMES.get(str(o["role"]), "")]
	if str(o["kind"]) in ["transferencia", "emprestimo"] and not CareerMarket.in_window(int(GameData.world["abs_week"])):
		txt += "\n\n(Fora da janela: a mudança vale assim que você aceitar — acordo fechado.)"
	var opts: Array = ["Aceitar", "Contraproposta (+15%)", "Recusar", "Voltar"]
	var d: UIDialog = UIDialog.message(self, "Negociação", txt, opts, "handshake")
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			var r: Dictionary = CareerMarket.accept(c, GameData.world, oid)
			if bool(r["ok"]):
				SaveSystem.autosave()
				SceneRouter.goto(PlayerCareer.ROUTES["hub"])
			else:
				UIToast.show_toast(self, str(r["reason"]), "aviso")
		elif i == 1:
			var res: Dictionary = CareerMarket.counter(c, oid, roundi(float(o["wage"]) * 1.15), int(o["years"]) + 1)
			var msg: String = "Contraproposta aceita!" if bool(res["accepted"]) else "O clube recusou a contraproposta."
			SceneRouter.goto(PlayerCareer.ROUTES["contracts"], {"toast": msg})
		elif i == 2:
			CareerMarket.reject(c, oid)
			SceneRouter.goto(PlayerCareer.ROUTES["contracts"]))


func _request() -> void:
	var d: UIDialog = UIDialog.confirm(self, "Pedir transferência", "O técnico não vai gostar (confiança cai), mas outros clubes ficam sabendo. Pedir?",
		"Pedir", "Cancelar")
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			CareerMarket.request_transfer(c)
			SceneRouter.goto(PlayerCareer.ROUTES["contracts"], {"toast": "Pedido de transferência feito."}))
