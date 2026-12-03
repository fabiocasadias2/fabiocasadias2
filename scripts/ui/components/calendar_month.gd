class_name CalendarMonth
extends VBoxContainer
## Calendário mensal (tela_4): cabeçalho azul com ‹ MÊS ANO ›, dias da semana e grade 6×7 de células lilases.
## Cada dia pode ter um evento: {"kind": "jogo"|"treino"|"transferencia"|"folga", "team_id": "...", "result": "2-0",
## "label": "..."}. Hoje destacado; dias de jogo com faixa azul à esquerda. Células focáveis (controle) e
## clicáveis — sinal day_selected("AAAA-MM-DD", evento). LB/RB trocam o mês.
##   var c := CalendarMonth.new(); c.set_events({"2027-06-02": {"kind": "jogo", "team_id": "BRA_RNC", "result": "2-0"}})
##   c.set_month(2027, 6)

signal day_selected(date: String, event: Dictionary)
signal month_changed(year: int, month: int)

const MONTHS: Array[String] = ["Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho", "Julho", "Agosto", "Setembro",
	"Outubro", "Novembro", "Dezembro"]
const WEEKDAYS: Array[String] = ["Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb"]

var year: int = 2027
var month: int = 1
var today: String = ""
var events: Dictionary = {}
var grid: GridContainer
var title: Label
var cells: Array[Button] = []


func _init() -> void:
	add_theme_constant_override("separation", 0)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", UITheme.panel(Color("#1450d8"), 0, Color(0, 0, 0, 0), 0, Vector4(16, 6, 16, 6)))
	add_child(head)
	var hh: HBoxContainer = UIKit.hbox(8)
	head.add_child(hh)
	hh.add_child(UIKit.expand())
	var prev: Button = UIKit.icon_button("left", 48, "GhostButton")
	prev.name = "PrevMonth"
	prev.focus_mode = Control.FOCUS_NONE
	prev.pressed.connect(func() -> void: step_month(-1))
	hh.add_child(prev)
	title = UIKit.label("", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	title.custom_minimum_size = Vector2(240, 0)
	hh.add_child(title)
	var nxt: Button = UIKit.icon_button("right", 48, "GhostButton")
	nxt.name = "NextMonth"
	nxt.focus_mode = Control.FOCUS_NONE
	nxt.pressed.connect(func() -> void: step_month(1))
	hh.add_child(nxt)
	var wd := GridContainer.new()
	wd.columns = 7
	wd.add_theme_constant_override("h_separation", 0)
	add_child(wd)
	for w: String in WEEKDAYS:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UITheme.panel(Color("#6c92f5"), 0, Color(0, 0, 0, 0), 0, Vector4(0, 4, 0, 4)))
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_child(UIKit.label(UIKit.tr_ui(w).to_upper(), "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
		wd.add_child(p)
	grid = GridContainer.new()
	grid.columns = 7
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	add_child(grid)
	for i: int in 42:
		var b := Button.new()
		b.name = "Day%d" % i
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(80, 46)
		b.focus_mode = Control.FOCUS_ALL
		var k: int = i
		b.pressed.connect(func() -> void: _on_cell(k))
		b.draw.connect(_draw_cell.bind(b, k))
		grid.add_child(b)
		cells.append(b)
	var d: Dictionary = Time.get_date_dict_from_system()
	set_month(int(d["year"]), int(d["month"]))


func set_events(ev: Dictionary) -> void:
	events = ev
	_refresh()


func set_month(y: int, m: int) -> void:
	year = y
	month = m
	title.text = "%s %d" % [UIKit.tr_ui(MONTHS[month - 1]).to_upper(), year]
	_refresh()


func step_month(d: int) -> void:
	var m: int = month + d
	var y: int = year
	while m < 1:
		m += 12
		y -= 1
	while m > 12:
		m -= 12
		y += 1
	set_month(y, m)
	month_changed.emit(year, month)


static func days_in(y: int, m: int) -> int:
	if m == 2:
		return 29 if (y % 4 == 0 and (y % 100 != 0 or y % 400 == 0)) else 28
	return 30 if m in [4, 6, 9, 11] else 31


func _first_weekday() -> int:
	var unix: int = Time.get_unix_time_from_datetime_dict({"year": year, "month": month, "day": 1, "hour": 12})
	return int(Time.get_datetime_dict_from_unix_time(unix)["weekday"])   # 0 = domingo


func date_of(cell: int) -> String:
	var day: int = cell - _first_weekday() + 1
	if day < 1 or day > days_in(year, month):
		return ""
	return "%04d-%02d-%02d" % [year, month, day]


func _refresh() -> void:
	for i: int in cells.size():
		var ds: String = date_of(i)
		var b: Button = cells[i]
		b.disabled = ds == ""
		b.focus_mode = Control.FOCUS_NONE if ds == "" else Control.FOCUS_ALL
		var base: Color = UITheme.LILAC if ds != "" else UITheme.LILAC_2
		if ds == today:
			base = Color("#c9d6ff")
		var n: StyleBoxFlat = UITheme.panel(base, 0, Color(0, 0, 0, 0), 0, Vector4.ZERO)
		var ev: Dictionary = events.get(ds, {})
		if str(ev.get("kind", "")) == "jogo":
			n.border_width_left = 6
			n.border_color = UITheme.BLUE
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("disabled", n)
		b.add_theme_stylebox_override("hover", UITheme.panel(base.lightened(0.4), 0, Color(0, 0, 0, 0), 0, Vector4.ZERO))
		b.add_theme_stylebox_override("pressed", n)
		var f: StyleBoxFlat = UITheme.panel(Color(0, 0, 0, 0), 0, UITheme.RED, 4, Vector4.ZERO)
		b.add_theme_stylebox_override("focus", f)
		b.queue_redraw()


func _draw_cell(b: Button, i: int) -> void:
	var ds: String = date_of(i)
	if ds == "":
		return
	var font: Font = UITheme.font_bold()
	var day: String = str(int(ds.substr(8, 2)))
	b.draw_string(font, Vector2(12, 26), day, HORIZONTAL_ALIGNMENT_LEFT, -1, 22,
		UITheme.INK if ds == today else Color(UITheme.LILAC_DARK, 1.0))
	var ev: Dictionary = events.get(ds, {})
	if ev.is_empty():
		return
	var kind: String = str(ev.get("kind", ""))
	var s: Vector2 = b.size
	var icon_r := Rect2(Vector2(s.x * 0.55, s.y * 0.18), Vector2(minf(s.y * 0.55, 40), minf(s.y * 0.55, 40)))
	match kind:
		"jogo":
			if str(ev.get("team_id", "")) != "":
				var t: Dictionary = GameData.get_team(str(ev["team_id"]))
				var c: Dictionary = t.get("colors", {})
				var pts := PackedVector2Array()
				var r: Rect2 = icon_r
				pts.append_array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.position.y + r.size.y * 0.55),
					Vector2(r.get_center().x, r.end.y), Vector2(r.position.x, r.position.y + r.size.y * 0.55)])
				b.draw_colored_polygon(pts, UIKit.color(c.get("primary", "#3b33e6")))
				pts.append(pts[0])
				b.draw_polyline(pts, UIKit.color(c.get("secondary", "#ffffff")), 2.5, true)
			if str(ev.get("result", "")) != "":
				var res: String = str(ev["result"])
				var rw: float = font.get_string_size(res, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 16
				b.draw_colored_polygon(PackedVector2Array([Vector2(10, s.y - 30), Vector2(10 + rw + 8, s.y - 30),
					Vector2(10 + rw, s.y - 8), Vector2(10, s.y - 8)]), UITheme.GREEN)
				b.draw_string(font, Vector2(18, s.y - 13), res, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UITheme.INK)
			else:
				UIIcon.draw_icon(b, "ball", Rect2(Vector2(10, s.y - 34), Vector2(26, 26)), UITheme.INK, 0.1)
		"treino":
			UIIcon.draw_icon(b, "whistle", icon_r, UITheme.BLUE, 0.1)
		"transferencia":
			UIIcon.draw_icon(b, "swap", icon_r, UITheme.BLUE_2, 0.1)
		_:
			UIIcon.draw_icon(b, "star", icon_r, UITheme.LILAC_DARK, 0.1)


func _on_cell(i: int) -> void:
	var ds: String = date_of(i)
	if ds != "":
		day_selected.emit(ds, events.get(ds, {}))


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var owner_c: Control = get_viewport().gui_get_focus_owner()
	if owner_c == null or not is_ancestor_of(owner_c):
		return
	var st: int = UIKit.tab_step(event)
	if st != 0:
		step_month(st)
		get_viewport().set_input_as_handled()
