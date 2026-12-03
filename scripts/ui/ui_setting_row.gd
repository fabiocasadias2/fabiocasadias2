class_name UISettingRow
extends PanelContainer
## Linha de opção no estilo da tela_3 (lilás clara, rótulo à esquerda, controle à direita). A LINHA inteira é
## focável: no controle, ↑/↓ andam entre linhas e ←/→ mudam o valor; A alterna/aciona. No toque, as setas ‹ ›,
## o slider e o interruptor respondem direto.
##   UISettingRow.selector("Dificuldade", [["amador","Amador"], ...], "semi", func(v): ...)
##   UISettingRow.slider("Campo de visão", 50, 110, 1, 80.0, "%d°", func(v): ...)
##   UISettingRow.toggle("Radar", true, func(v): ...)
##   UISettingRow.action("Layout do HUD", "Editar", func(): ...)
## Sinal `value_changed(value)`. `set_value(v)` atualiza sem emitir. `step(d)` = ←/→.

signal value_changed(value: Variant)
signal activated

var kind: String = "selector"   # selector | slider | toggle | action
var value: Variant = null
var items: Array = []            # selector: [[valor, rótulo], ...]
var min_v: float = 0.0
var max_v: float = 1.0
var step_v: float = 0.1
var fmt: String = "%.1f"
var title_label: Label
var value_label: Label
var dots: HBoxContainer
var hslider: HSlider
var slider_value: Label
var toggle_off: Button
var toggle_on: Button
var action_button: Button
var _style_normal: StyleBoxFlat
var _style_focus: StyleBoxFlat
var _accent: ColorRect
var _cb: Callable


static func _base(title: String, cb: Callable) -> UISettingRow:
	var r := UISettingRow.new()
	r._cb = cb
	r.focus_mode = Control.FOCUS_ALL
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	r.custom_minimum_size = Vector2(0, 74)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r._style_normal = UITheme.panel(UITheme.LILAC, 0, Color(0, 0, 0, 0), 0, Vector4(30, 4, 18, 4))
	r._style_normal.border_color = UITheme.LILAC_2
	r._style_normal.border_width_bottom = 2
	r._style_focus = r._style_normal.duplicate()
	r._style_focus.bg_color = Color("#f6f5ff")
	r._style_focus.border_color = UITheme.RED
	r._style_focus.border_width_left = 8
	r._style_focus.content_margin_left = 22
	r.add_theme_stylebox_override("panel", r._style_normal)
	var h: HBoxContainer = UIKit.hbox(14)
	h.name = "Row"
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(h)
	r.title_label = UIKit.label(UIKit.tr_ui(title).to_upper(), "InkLabel")
	r.title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.title_label.clip_text = true
	r.title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(r.title_label)
	r.focus_entered.connect(func() -> void: r.add_theme_stylebox_override("panel", r._style_focus))
	r.focus_exited.connect(func() -> void: r.add_theme_stylebox_override("panel", r._style_normal))
	r.name = "Row_" + title.to_lower().replace(" ", "_")
	return r


func _row() -> HBoxContainer:
	return get_node("Row") as HBoxContainer


static func _arrow(icon_name: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = "RowArrow"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(76, 56)
	b.icon = UIKit.icon_texture(icon_name, 30)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return b


static func selector(title: String, p_items: Array, current: Variant, cb: Callable = Callable()) -> UISettingRow:
	var r: UISettingRow = _base(title, cb)
	r.kind = "selector"
	r.items = p_items
	var left: Button = _arrow("left")
	left.name = "Prev"
	left.pressed.connect(func() -> void: r.step(-1))
	r._row().add_child(left)
	var mid: VBoxContainer = UIKit.vbox(0)
	mid.custom_minimum_size = Vector2(250, 56)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mid_bg := PanelContainer.new()
	mid_bg.add_theme_stylebox_override("panel", UITheme.panel(UITheme.LILAC_2, 0, Color(0, 0, 0, 0), 0, Vector4(8, 2, 8, 4)))
	mid_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_bg.add_child(mid)
	r._row().add_child(mid_bg)
	r.value_label = UIKit.label("", "InkLabel", HORIZONTAL_ALIGNMENT_CENTER)
	r.value_label.clip_text = true
	r.value_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mid.add_child(r.value_label)
	r.dots = UIKit.hbox(5)
	r.dots.alignment = BoxContainer.ALIGNMENT_CENTER
	r.dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(r.dots)
	var right: Button = _arrow("right")
	right.name = "Next"
	right.pressed.connect(func() -> void: r.step(1))
	r._row().add_child(right)
	r.set_value(current)
	return r


static func slider(title: String, p_min: float, p_max: float, p_step: float, current: float, p_fmt: String = "%.1f",
		cb: Callable = Callable()) -> UISettingRow:
	var r: UISettingRow = _base(title, cb)
	r.kind = "slider"
	r.min_v = p_min
	r.max_v = p_max
	r.step_v = p_step
	r.fmt = p_fmt
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UITheme.panel(UITheme.LILAC_2, 0, Color(0, 0, 0, 0), 0, Vector4(18, 6, 18, 6)))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r._row().add_child(box)
	var h: HBoxContainer = UIKit.hbox(18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(h)
	r.slider_value = UIKit.label("", "InkLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	r.slider_value.custom_minimum_size = Vector2(86, 0)
	h.add_child(r.slider_value)
	r.hslider = HSlider.new()
	r.hslider.focus_mode = Control.FOCUS_NONE
	r.hslider.min_value = p_min
	r.hslider.max_value = p_max
	r.hslider.step = p_step
	r.hslider.custom_minimum_size = Vector2(300, 44)
	r.hslider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(r.hslider)
	r.set_value(current)
	r.hslider.value_changed.connect(func(v: float) -> void: r._commit(v))
	return r


static func toggle(title: String, current: bool, cb: Callable = Callable()) -> UISettingRow:
	var r: UISettingRow = _base(title, cb)
	r.kind = "toggle"
	var h: HBoxContainer = UIKit.hbox(0)
	r._row().add_child(h)
	r.toggle_off = Button.new()
	r.toggle_on = Button.new()
	for pair: Array in [[r.toggle_off, "DESLIGADO", false], [r.toggle_on, "LIGADO", true]]:
		var b: Button = pair[0]
		b.text = UIKit.tr_ui(str(pair[1]))
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(150, 56)
		b.add_theme_font_override("font", UITheme.font_bold())
		b.add_theme_font_size_override("font_size", 20)
		var val: bool = pair[2]
		b.pressed.connect(func() -> void: r._commit(val))
		h.add_child(b)
	r.set_value(current)
	return r


static func action(title: String, button_text: String, cb: Callable = Callable(), icon_name: String = "") -> UISettingRow:
	var r: UISettingRow = _base(title, Callable())
	r.kind = "action"
	r.action_button = UIKit.button(button_text, "DarkButton", icon_name, Vector2(240, 56))
	r.action_button.focus_mode = Control.FOCUS_NONE
	r.action_button.pressed.connect(func() -> void: r.activate())
	r._row().add_child(r.action_button)
	if cb.is_valid():
		r.activated.connect(cb)
	return r


func _toggle_styles() -> void:
	var on: bool = bool(value)
	var active: StyleBoxFlat = UITheme.panel(Color("#17171d"), 0, Color(0, 0, 0, 0), 0, Vector4(10, 4, 10, 4))
	var idle: StyleBoxFlat = UITheme.panel(UITheme.LILAC_2, 0, Color(0, 0, 0, 0), 0, Vector4(10, 4, 10, 4))
	for pair: Array in [[toggle_on, on], [toggle_off, not on]]:
		var b: Button = pair[0]
		var act: bool = pair[1]
		for s: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			b.add_theme_stylebox_override(s, active if act else idle)
		var fc: Color = Color.WHITE if act else Color(UITheme.INK, 0.45)
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, fc)


func _index_of(v: Variant) -> int:
	for i: int in items.size():
		var iv: Variant = items[i][0]
		if typeof(iv) == typeof(v) and iv == v:
			return i
		if typeof(iv) in [TYPE_INT, TYPE_FLOAT] and typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_equal_approx(float(iv), float(v)):
			return i
	return -1


## Troca a lista de um seletor (ex.: país → ligas → times) e mostra `current` (ou o 1º item). Não emite sinal.
func set_items(p_items: Array, current: Variant = null) -> void:
	items = p_items
	set_value(current if current != null else (items[0][0] if not items.is_empty() else null))


## Atualiza o valor exibido SEM emitir sinal.
func set_value(v: Variant) -> void:
	match kind:
		"selector":
			var i: int = _index_of(v)
			if i < 0 and not items.is_empty():
				i = 0
				v = items[0][0]
			value = v
			value_label.text = UIKit.tr_ui(str(items[i][1])) if i >= 0 else ""
			_refresh_dots(i)
		"slider":
			value = clampf(float(v), min_v, max_v)
			hslider.set_value_no_signal(float(value))
			if fmt == "pct":
				slider_value.text = "%d%%" % int(round(float(value) * 100.0))
			else:
				slider_value.text = fmt % float(value) if fmt.contains("%") else str(value)
		"toggle":
			value = bool(v)
			_toggle_styles()


func _refresh_dots(idx: int) -> void:
	for c: Node in dots.get_children():
		c.queue_free()
	if items.size() > 12 or items.size() < 2:
		return
	for i: int in items.size():
		var d := ColorRect.new()
		d.custom_minimum_size = Vector2(6, 6)
		d.color = UITheme.RED if i == idx else Color(UITheme.INK, 0.25)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dots.add_child(d)


func _commit(v: Variant) -> void:
	var before: Variant = value
	set_value(v)
	if before != value or kind == "toggle":
		value_changed.emit(value)
		if _cb.is_valid():
			_cb.call(value)


## ←/→ no controle, setas ‹ › no toque.
func step(d: int) -> void:
	match kind:
		"selector":
			if items.is_empty():
				return
			var i: int = _index_of(value)
			_commit(items[posmod(i + d, items.size())][0])
		"slider":
			_commit(clampf(float(value) + step_v * float(d) * (1.0 if (max_v - min_v) / step_v <= 40.0 else 5.0), min_v, max_v))
		"toggle":
			_commit(d > 0)
	AudioManager.play_ui("ui_click")


func activate() -> void:
	match kind:
		"toggle":
			_commit(not bool(value))
		"selector":
			step(1)
		"action":
			activated.emit()


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left", true):
		step(-1)
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		step(1)
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		activate()
		accept_event()
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		if kind == "toggle" or kind == "action":
			activate()
