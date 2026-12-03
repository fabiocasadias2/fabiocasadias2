class_name UITabs
extends HBoxContainer
## Barra de abas. style "top" (abas retangulares, ativa azul — tela_3) ou "bottom" (barra inferior com ícone,
## ativa vermelha — tela_2). LB/RB (ou Q/E) trocam a aba quando a tela chama `step(±1)`.
##   var t := UITabs.new(); t.setup(["Partida", "Controles"], "top"); t.tab_changed.connect(_on_tab)
##   t.setup_icons(["home", "team"])   (opcional, estilo bottom)

signal tab_changed(index: int)

var style: String = "top"
var current: int = 0
var buttons: Array[Button] = []
var _group := ButtonGroup.new()


func setup(titles: Array, p_style: String = "top", icons: Array = []) -> void:
	style = p_style
	add_theme_constant_override("separation", 0 if style == "top" else 2)
	for c: Node in get_children():
		c.queue_free()
	buttons.clear()
	for i: int in titles.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = _group
		b.text = UIKit.tr_ui(str(titles[i])).to_upper()
		b.focus_mode = Control.FOCUS_ALL
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.name = "Tab%d" % i
		if style == "bottom":
			b.theme_type_variation = "BottomTab"
			b.custom_minimum_size = Vector2(150, 84)
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			if i < icons.size():
				b.icon = UIKit.icon_texture(str(icons[i]), 34)
			_style_bottom(b)
		else:
			b.theme_type_variation = "TabButton"
			b.custom_minimum_size = Vector2(120, 66)
			b.clip_text = true
		b.pressed.connect(_on_pressed.bind(i))
		add_child(b)
		buttons.append(b)
	if not buttons.is_empty():
		buttons[clampi(current, 0, buttons.size() - 1)].button_pressed = true


func _style_bottom(b: Button) -> void:
	var n: StyleBoxFlat = UITheme.panel(Color(0.12, 0.13, 0.2, 0.82), 0, Color(0, 0, 0, 0), 0, Vector4(8, 8, 8, 6))
	var a: StyleBoxFlat = UITheme.panel(UITheme.RED, 0, Color(0, 0, 0, 0), 0, Vector4(8, 8, 8, 6))
	var h: StyleBoxFlat = UITheme.panel(Color(0.2, 0.2, 0.32, 0.9), 0, Color(0, 0, 0, 0), 0, Vector4(8, 8, 8, 6))
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", a)
	b.add_theme_stylebox_override("hover_pressed", a)
	b.add_theme_stylebox_override("focus", UITheme.focus_box(0))
	b.add_theme_font_override("font", UITheme.font_bold())
	b.add_theme_font_size_override("font_size", 17)


func _on_pressed(i: int) -> void:
	select(i)


func select(i: int, emit: bool = true) -> void:
	if buttons.is_empty():
		return
	i = clampi(i, 0, buttons.size() - 1)
	for k: int in buttons.size():
		buttons[k].set_pressed_no_signal(k == i)   # sem sinal o ButtonGroup não desmarca os outros
	if i == current and not emit:
		return
	var changed: bool = i != current
	current = i
	if emit and changed:
		tab_changed.emit(i)


func step(d: int) -> void:
	if buttons.is_empty():
		return
	var n: int = posmod(current + d, buttons.size())
	select(n)
	buttons[n].grab_focus()
