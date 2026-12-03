class_name HUDScoreboard
extends PanelContainer
## Placar compacto (topo-esquerda): faixa da cor do time + sigla, placar, relógio e período.
##   sb.setup(engine) ; sb.refresh()  (barato: só troca textos quando mudam; chamar a ~10 Hz)

var engine: MatchEngine
var home_l: Label
var away_l: Label
var score_l: Label
var clock_l: Label
var period_l: Label
var home_bar: ColorRect
var away_bar: ColorRect


func setup(e: MatchEngine) -> void:
	engine = e
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UITheme.panel(Color(0.04, 0.05, 0.16, 0.86), 2, Color(0, 0, 0, 0), 0, Vector4(0, 0, 0, 0)))
	var h: HBoxContainer = UIKit.hbox(0)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(h)
	home_bar = _bar(e, "home")
	h.add_child(home_bar)
	home_l = _team_label()
	h.add_child(home_l)
	var sp := PanelContainer.new()
	sp.add_theme_stylebox_override("panel", UITheme.panel(UITheme.WHITE, 0, Color(0, 0, 0, 0), 0, Vector4(12, 0, 12, 0)))
	h.add_child(sp)
	score_l = UIKit.label("0 - 0", "InkLabel", HORIZONTAL_ALIGNMENT_CENTER)
	score_l.add_theme_font_override("font", UITheme.font_title())
	score_l.add_theme_font_size_override("font_size", 26)
	score_l.custom_minimum_size = Vector2(70, 40)
	score_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sp.add_child(score_l)
	away_l = _team_label()
	h.add_child(away_l)
	away_bar = _bar(e, "away")
	h.add_child(away_bar)
	var cp := PanelContainer.new()
	cp.add_theme_stylebox_override("panel", UITheme.panel(UITheme.RED, 0, Color(0, 0, 0, 0), 0, Vector4(12, 0, 12, 0)))
	h.add_child(cp)
	var cv: VBoxContainer = UIKit.vbox(0)
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cp.add_child(cv)
	clock_l = UIKit.label("0'", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	clock_l.add_theme_font_size_override("font_size", 22)
	clock_l.custom_minimum_size = Vector2(64, 0)
	cv.add_child(clock_l)
	period_l = UIKit.label("", "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
	period_l.add_theme_font_size_override("font_size", 12)
	period_l.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	cv.add_child(period_l)
	refresh()


func _bar(e: MatchEngine, side: String) -> ColorRect:
	var c := ColorRect.new()
	c.custom_minimum_size = Vector2(8, 44)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k: Dictionary = e.kit_for(side, {}, false)
	c.color = UIKit.color(k.get("primary", "#ffffff"))
	return c


func _team_label() -> Label:
	var l: Label = UIKit.label("", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_font_size_override("font_size", 22)
	l.custom_minimum_size = Vector2(72, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _put(l: Label, t: String) -> void:
	if l.text != t:
		l.text = t


func refresh() -> void:
	if engine == null:
		return
	_put(home_l, engine.team_short("home"))
	_put(away_l, engine.team_short("away"))
	var s: String = "%d - %d" % [engine.home_goals, engine.away_goals]
	if engine.rules.state == "PENALTY_SHOOTOUT":
		s += " (%d-%d)" % [engine.rules.shootout_score("home"), engine.rules.shootout_score("away")]
	_put(score_l, s)
	_put(clock_l, engine.rules.minute_display())
	var per: String = ""
	match engine.rules.state:
		"HALF_TIME": per = "INTERVALO"
		"PENALTY_SHOOTOUT": per = "PÊNALTIS"
		"FULL_TIME", "FINISHED": per = "FIM"
		_:
			per = ["1º T", "2º T", "PRORR. 1", "PRORR. 2"][clampi(engine.rules.period - 1, 0, 3)] if engine.rules.period >= 1 else ""
	_put(period_l, UIKit.tr_ui(per))
