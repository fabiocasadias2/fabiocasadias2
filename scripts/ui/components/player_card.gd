class_name PlayerCard
extends PanelContainer
## Cartão de jogador (Carreira/Treinador/mercado): escudo de OVR, nome, bandeira, posição, idade e até 6
## atributos. Focável (controle) e clicável: sinal `pressed`. Destaque com `set_selected(true)`.
##   var c := PlayerCard.new(); c.setup({"name": "Zezinho", "position": "CA", "overall": 74, "country_id": "BRA",
##       "age": 19, "attrs": {"CHU": 78, "VEL": 81, "PAS": 66, "DRI": 75, "DEF": 31, "FÍS": 64}, "team_id": "BRA_RNC"})

signal pressed

var data: Dictionary = {}
var selected: bool = false
var _normal: StyleBoxFlat
var _focus: StyleBoxFlat


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(300, 190)
	_normal = UITheme.panel(Color("#ece6da"), 4, Color(0, 0, 0, 0), 0, Vector4(0, 0, 0, 12))
	_focus = UITheme.panel(Color("#f6f2ea"), 4, UITheme.RED, 4, Vector4(0, 0, 0, 12))
	add_theme_stylebox_override("panel", _normal)
	focus_entered.connect(_restyle)
	focus_exited.connect(_restyle)


func setup(d: Dictionary) -> PlayerCard:
	data = d
	for c: Node in get_children():
		c.queue_free()
	var v: VBoxContainer = UIKit.vbox(6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	# faixa superior: time + posição
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", UITheme.panel(UITheme.PURPLE.lightened(0.25), 0, Color(0, 0, 0, 0), 0,
		Vector4(12, 4, 12, 4)))
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var th: HBoxContainer = UIKit.hbox(8)
	top.add_child(th)
	if str(d.get("team_id", "")) != "":
		var cr := TeamCrest.new()
		cr.custom_minimum_size = Vector2(26, 30)
		cr.show_text = false
		cr.set_team(str(d["team_id"]))
		th.add_child(cr)
	var tl: Label = UIKit.label(str(GameData.get_team(str(d.get("team_id", ""))).get("short", d.get("team_label", ""))), "HeaderLabel")
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(tl)
	th.add_child(_chip(str(d.get("position", "?")), UITheme.BLUE_2))
	# meio: OVR + nome
	var mid: HBoxContainer = UIKit.hbox(12)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(mid)
	mid.add_child(UIKit.hsep(4))
	mid.add_child(_ovr_badge(int(d.get("overall", 0))))
	var nv: VBoxContainer = UIKit.vbox(2)
	nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(nv)
	var nm: Label = UIKit.label(str(d.get("name", "")), "InkLabel")
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nv.add_child(nm)
	var meta: HBoxContainer = UIKit.hbox(8)
	nv.add_child(meta)
	if str(d.get("country_id", "")) != "":
		meta.add_child(FlagChip.new().set_country(str(d["country_id"])))
	if d.has("age"):
		meta.add_child(UIKit.label("%d %s" % [int(d["age"]), UIKit.tr_ui("anos")], "InkSmall"))
	# atributos
	var attrs: Dictionary = d.get("attrs", {})
	if not attrs.is_empty():
		var g := GridContainer.new()
		g.columns = 3
		g.add_theme_constant_override("h_separation", 14)
		g.add_theme_constant_override("v_separation", 0)
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var gm := MarginContainer.new()
		gm.add_theme_constant_override("margin_left", 14)
		gm.add_theme_constant_override("margin_right", 14)
		gm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gm.add_child(g)
		v.add_child(gm)
		for k: Variant in attrs.keys():
			var ah: HBoxContainer = UIKit.hbox(6)
			var al: Label = UIKit.label(str(k), "InkSmall")
			al.custom_minimum_size = Vector2(40, 0)
			ah.add_child(al)
			var av: Label = UIKit.label(str(int(attrs[k])), "InkLabel")
			av.add_theme_color_override("font_color", _attr_color(int(attrs[k])))
			ah.add_child(av)
			g.add_child(ah)
	return self


static func _attr_color(v: int) -> Color:
	if v >= 80:
		return Color("#0f8a3c")
	if v >= 65:
		return Color("#5b8a0f")
	if v >= 50:
		return Color("#b07a0c")
	return Color("#b3261e")


func _chip(t: String, c: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.panel(c, 2, Color(0, 0, 0, 0), 0, Vector4(8, 0, 8, 0)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(UIKit.label(t, "HeaderLabel"))
	return p


func _ovr_badge(ovr: int) -> Control:
	var b := _OvrBadge.new()
	b.value = ovr
	return b


func set_selected(s: bool) -> void:
	selected = s
	_restyle()


func _restyle() -> void:
	add_theme_stylebox_override("panel", _focus if (has_focus() or selected) else _normal)


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or (event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
		AudioManager.play_ui("ui_click")
		pressed.emit()
		accept_event()


class _OvrBadge extends Control:
	var value: int = 0

	func _init() -> void:
		custom_minimum_size = Vector2(62, 72)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.78), Vector2(w * 0.5, h), Vector2(0, h * 0.78)])
		draw_colored_polygon(pts, Color.WHITE)
		pts.append(pts[0])
		draw_polyline(pts, Color(0, 0, 0, 0.25), 2.0, true)
		var f: Font = UITheme.font_title()
		var t: String = str(value)
		var tw: float = f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		draw_string(f, Vector2((w - tw) * 0.5, h * 0.48), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UITheme.INK)
		var f2: Font = UITheme.font_bold()
		var t2: String = "OVR"
		var tw2: float = f2.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(f2, Vector2((w - tw2) * 0.5, h * 0.72), t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UITheme.INK)
