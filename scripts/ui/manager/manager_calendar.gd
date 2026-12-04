extends ManagerScreen
## CALENDÁRIO mensal (tela_4): CalendarMonth do Agente 7 com os jogos do clube (escudo do adversário, placar em verde
## nos disputados), o dia de treino da semana (com o foco do plano) e a abertura das janelas de transferência; ao
## lado, o detalhe do dia ou os próximos compromissos. Fonte: `ManagerCareer.agenda(c)`.

var cal: CalendarMonth
var detail: VBoxContainer
var items: Array = []


func _init() -> void:
	ghost_title = "Calendário"


func _build_manager() -> void:
	items = ManagerCareer.agenda(c)
	var ev: Dictionary = {}
	for it: Variant in items:
		var d: Dictionary = it
		var cur: Dictionary = ev.get(str(d["date"]), {})
		if cur.is_empty() or (str(cur.get("kind", "")) != "jogo" and str(d["kind"]) == "jogo"):
			ev[str(d["date"])] = {"kind": d["kind"], "team_id": d.get("team_id", ""), "result": d.get("result", ""),
				"label": d.get("comp_name", "")}
	var v: VBoxContainer = frame("Calendário")
	var root: HBoxContainer = UIKit.hbox(14)
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(root)
	cal = CalendarMonth.new()
	cal.name = "Calendar"
	cal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(cal)
	var w: Dictionary = GameData.world
	var today: Dictionary = SeasonCalendar.date_of(CompetitionRunner.current_year(w), CompetitionRunner.current_week(w), 0)
	cal.today = "%04d-%02d-%02d" % [int(today["year"]), int(today["month"]), int(today["day"])]
	cal.set_events(ev)
	cal.set_month(int(today["year"]), int(today["month"]))
	cal.day_selected.connect(func(ds: String, _e: Dictionary) -> void: show_day(ds))
	var s: Array = ManagerUI.section("", Vector2(470, 0), UITheme.BLUE_2)
	root.add_child(s[0])
	var sl: Array = ManagerUI.scroll_list(8)
	(s[1] as VBoxContainer).add_child(sl[0])
	detail = sl[1]
	show_upcoming()


func preferred_focus() -> Control:
	if cal == null:
		return null
	var first: Control = null
	for i: int in cal.cells.size():
		if cal.cells[i].focus_mode == Control.FOCUS_NONE:
			continue
		if first == null:
			first = cal.cells[i]
		if cal.date_of(i) == cal.today:
			return cal.cells[i]
	return first


func _clear() -> void:
	for ch: Node in detail.get_children():
		detail.remove_child(ch)
		ch.queue_free()


func _row(d: Dictionary) -> Control:
	var h: HBoxContainer = UIKit.hbox(10)
	if str(d["kind"]) == "jogo":
		h.add_child(ManagerUI.crest(str(d["team_id"]), Vector2(40, 46)))
	else:
		h.add_child(UIIcon.make("whistle" if str(d["kind"]) == "treino" else "swap", 36, UITheme.LILAC_DARK))
	var v: VBoxContainer = UIKit.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var date: String = "%s/%s" % [str(d["date"]).substr(8, 2), str(d["date"]).substr(5, 2)]
	if str(d["kind"]) == "jogo":
		var score: String = ("  %d x %d  " % [int(d["home_goals"]), int(d["away_goals"])]) if bool(d["played"]) else " x "
		var l: Label = UIKit.label("%s%s%s" % [str(d["home_name"]), score, str(d["away_name"])], "HeaderLabel")
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(l)
		v.add_child(UIKit.label("%s · %s · %s" % [date, str(d["comp_name"]), str(d.get("round_name", ""))], "SmallLabel"))
	else:
		v.add_child(UIKit.label(str(d["comp_name"]), "HeaderLabel"))
		v.add_child(UIKit.label("%s · %s" % [date, "feito" if bool(d["played"]) else "pendente"], "SmallLabel"))
	return h


func show_upcoming() -> void:
	_clear()
	detail.add_child(UIKit.label(UIKit.tr_ui("Próximos compromissos").to_upper(), "HeaderLabel"))
	var aw: int = int(GameData.world["abs_week"])
	var n: int = 0
	for it: Variant in items:
		var d: Dictionary = it
		if int(d["abs_week"]) < aw or bool(d["played"]):
			continue
		detail.add_child(_row(d))
		n += 1
		if n >= 8:
			break
	if n == 0:
		detail.add_child(ManagerUI.para("Nada marcado."))
	var last: Array = []
	for it2: Variant in items:
		if str((it2 as Dictionary)["kind"]) == "jogo" and bool((it2 as Dictionary)["played"]):
			last.append(it2)
	if not last.is_empty():
		detail.add_child(UIKit.label(UIKit.tr_ui("Últimos resultados").to_upper(), "HeaderLabel"))
		for d2: Variant in last.slice(maxi(last.size() - 3, 0)):
			detail.add_child(_row(d2 as Dictionary))


func show_day(ds: String) -> void:
	_clear()
	detail.add_child(UIKit.label("DIA %s/%s" % [ds.substr(8, 2), ds.substr(5, 2)], "HeaderLabel"))
	var n: int = 0
	for it: Variant in items:
		var d: Dictionary = it
		if str(d["date"]) != ds:
			continue
		detail.add_child(_row(d))
		n += 1
		if str(d["kind"]) == "jogo" and not bool(d["played"]) and int(d["abs_week"]) == int(GameData.world["abs_week"]):
			var b: Button = UIKit.button("Ir para o pré-jogo", "PrimaryButton", "ball", Vector2(0, 60))
			b.name = "GoPrematch"
			var ref: String = str(d["ref"])
			b.pressed.connect(func() -> void: ManagerScreen.go("prematch", {"ref": ref}))
			detail.add_child(b)
	if n == 0:
		detail.add_child(ManagerUI.para("Folga."))
	var b2: Button = UIKit.button("Próximos compromissos", "GhostButton", "list", Vector2(0, 60))
	b2.name = "Upcoming"
	b2.pressed.connect(show_upcoming)
	detail.add_child(b2)
