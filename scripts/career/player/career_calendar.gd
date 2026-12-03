extends CareerScreen
## Calendário mensal da carreira (tela_4): CalendarMonth (Agente 7) com os jogos do usuário (escudo do adversário,
## placar em verde nos jogos disputados), treinos (apito) e janelas de transferência; ao lado, o detalhe do dia e
## os próximos compromissos. Fonte: PlayerCareer.agenda (world + base + seleção).

var cal: CalendarMonth
var detail: VBoxContainer
var items: Array = []


func _build_career() -> void:
	items = PlayerCareer.agenda(c)
	var ev: Dictionary = {}
	for it: Variant in items:
		var d: Dictionary = it
		var cur: Dictionary = ev.get(str(d["date"]), {})
		if cur.is_empty() or (str(cur.get("kind", "")) != "jogo" and str(d["kind"]) == "jogo"):
			ev[str(d["date"])] = {"kind": d["kind"], "team_id": d.get("team_id", ""), "result": d.get("result", ""),
				"label": d.get("comp_name", "")}
	var root: HBoxContainer = UIKit.hbox(18)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.add_child(root)
	var lv: VBoxContainer = UIKit.vbox(12)
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(lv)
	cal = CalendarMonth.new()
	cal.name = "Calendar"
	cal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(cal)
	var w: Dictionary = GameData.world
	var y: int = CompetitionRunner.current_year(w)
	var today: Dictionary = SeasonCalendar.date_of(y, CompetitionRunner.current_week(w), 0)
	cal.today = "%04d-%02d-%02d" % [int(today["year"]), int(today["month"]), int(today["day"])]
	cal.set_events(ev)
	cal.set_month(int(today["year"]), int(today["month"]))
	cal.day_selected.connect(func(ds: String, _e: Dictionary) -> void: _show_day(ds))
	lv.add_child(make_bottom_bar())
	var rv: VBoxContainer = UIKit.vbox(10)
	rv.custom_minimum_size = Vector2(500, 0)
	root.add_child(rv)
	rv.add_child(make_player_strip())
	var dp := PanelContainer.new()
	dp.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.NAVY_2, 0.9), 4, Color(UITheme.BLUE_2, 0.6), 2, Vector4(16, 12, 16, 12)))
	dp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(dp)
	detail = UIKit.vbox(8)
	dp.add_child(detail)
	_show_upcoming()


func preferred_focus() -> Control:
	return cal.cells[0] if cal != null else null


func _clear() -> void:
	for ch: Node in detail.get_children():
		ch.queue_free()


func _row(d: Dictionary) -> Control:
	var h: HBoxContainer = UIKit.hbox(10)
	if str(d["kind"]) == "jogo":
		var cr := TeamCrest.new()
		cr.custom_minimum_size = Vector2(40, 46)
		cr.set_team(str(d["team_id"]))
		h.add_child(cr)
	else:
		h.add_child(UIIcon.make("whistle" if str(d["kind"]) == "treino" else "swap", 36, UITheme.LILAC_DARK))
	var v: VBoxContainer = UIKit.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var date: String = "%s/%s" % [str(d["date"]).substr(8, 2), str(d["date"]).substr(5, 2)]
	if str(d["kind"]) == "jogo":
		var score: String = ("  %d x %d  " % [int(d["home_goals"]), int(d["away_goals"])]) if bool(d["played"]) else " x "
		v.add_child(UIKit.label("%s%s%s" % [str(d["home_name"]), score, str(d["away_name"])], "HeaderLabel"))
	else:
		v.add_child(UIKit.label(str(d["comp_name"]), "HeaderLabel"))
	v.add_child(UIKit.label("%s · %s" % [date, str(d["comp_name"]) if str(d["kind"]) == "jogo" else
		("feito" if bool(d["played"]) else "pendente")], "SmallLabel"))
	return h


func _show_upcoming() -> void:
	_clear()
	detail.add_child(section_title("Próximos compromissos"))
	var aw: int = int(GameData.world["abs_week"])
	var n: int = 0
	for it: Variant in items:
		var d: Dictionary = it
		if int(d["abs_week"]) < aw or (str(d["kind"]) == "jogo" and bool(d["played"])):
			continue
		detail.add_child(_row(d))
		n += 1
		if n >= 7:
			break
	if n == 0:
		detail.add_child(UIKit.label("Nada marcado.", "", HORIZONTAL_ALIGNMENT_CENTER))


func _show_day(ds: String) -> void:
	_clear()
	detail.add_child(section_title("Dia %s/%s" % [ds.substr(8, 2), ds.substr(5, 2)]))
	var n: int = 0
	for it: Variant in items:
		if str((it as Dictionary)["date"]) == ds:
			detail.add_child(_row(it as Dictionary))
			n += 1
	if n == 0:
		detail.add_child(UIKit.label("Folga.", "", HORIZONTAL_ALIGNMENT_CENTER))
	var b: Button = UIKit.button("Próximos compromissos", "GhostButton", "list", Vector2(0, 60))
	b.pressed.connect(_show_upcoming)
	detail.add_child(b)
