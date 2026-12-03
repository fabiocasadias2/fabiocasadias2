class_name UIKit
extends RefCounted
## Fábrica de elementos e utilitários de UI (Agente 7). Tudo usa o tema de `UITheme`.
##   UIKit.label("Texto", "HeaderLabel")      UIKit.button("Jogar", "PrimaryButton", "play")
##   UIKit.icon_button("gear", 64)           UIKit.back_button()
##   UIKit.safe_margins(control)             margens da área segura (notch) em unidades da viewport
##   UIKit.focusables(root)                  todos os Controls focáveis visíveis (navegação por controle)
##   UIKit.pop_in(control) / slide_in(control, dir)   animações de entrada (Tween, sem custo por quadro depois)
## Textos passam por tr() (CSV em assets/i18n/ui.csv) — use as frases em português como chave.

const JOY_LB := JOY_BUTTON_LEFT_SHOULDER
const JOY_RB := JOY_BUTTON_RIGHT_SHOULDER


static func label(text: String, variation: String = "", align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Botão grande (alvo de toque >= 64 px). `icon_name` desenha um ícone vetorial à esquerda.
static func button(text: String, variation: String = "", icon_name: String = "", min_size: Vector2 = Vector2(0, 64)) -> Button:
	var b := Button.new()
	b.text = text
	if variation != "":
		b.theme_type_variation = variation
	b.custom_minimum_size = Vector2(maxf(min_size.x, 0.0), maxf(min_size.y, UITheme.TOUCH_MIN))
	b.focus_mode = Control.FOCUS_ALL
	if icon_name != "":
		b.icon = icon_texture(icon_name, 32)
		b.expand_icon = false
	b.pressed.connect(func() -> void: _click())
	return b


static func _click() -> void:
	var am: Node = Engine.get_main_loop().root.get_node_or_null("AudioManager") if Engine.get_main_loop() else null
	if am and am.has_method("play_ui"):
		am.call("play_ui", "ui_click")


## Botão só com ícone (quadrado).
static func icon_button(icon_name: String, size: float = 64.0, variation: String = "GhostButton") -> Button:
	var b := Button.new()
	b.theme_type_variation = variation
	b.custom_minimum_size = Vector2(size, size)
	b.icon = icon_texture(icon_name, int(size * 0.55))
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.focus_mode = Control.FOCUS_ALL
	b.tooltip_text = icon_name
	b.pressed.connect(func() -> void: _click())
	return b


## Botão escuro "voltar" (canto inferior esquerdo, como nas referências).
static func back_button() -> Button:
	var b: Button = button("", "DarkButton", "", Vector2(230, 72))
	b.name = "BackButton"
	b.icon = icon_texture("back", 40)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.tooltip_text = tr_ui("Voltar")
	return b


static var _icon_cache: Dictionary = {}


## Textura de um ícone vetorial (UIIcon) rasterizada uma vez e guardada em cache.
static func icon_texture(icon_name: String, px: int = 32, c: Color = Color.WHITE) -> Texture2D:
	var key: String = "%s_%d_%s" % [icon_name, px, c.to_html()]
	if _icon_cache.has(key):
		return _icon_cache[key]
	var tex: Texture2D = IconTexture.create(icon_name, px, c)
	_icon_cache[key] = tex
	return tex


static func tr_ui(s: String) -> String:
	return TranslationServer.translate(s)


## Margens da área segura (notch/barras) convertidas para a viewport do canvas. Vector4(esq, topo, dir, baixo).
static func safe_margins(ctrl: Control) -> Vector4:
	if not ctrl.is_inside_tree() or DisplayServer.get_name() == "headless":
		return Vector4.ZERO
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var win: Vector2i = DisplayServer.window_get_size()
	if safe.size.x <= 0 or win.x <= 0:
		return Vector4.ZERO
	var screen: Vector2i = DisplayServer.screen_get_size()
	var win_pos: Vector2i = DisplayServer.window_get_position()
	var vp: Vector2 = ctrl.get_viewport_rect().size
	var k: Vector2 = vp / Vector2(win)
	var l: float = maxf(0.0, float(safe.position.x - win_pos.x)) * k.x
	var t: float = maxf(0.0, float(safe.position.y - win_pos.y)) * k.y
	var r: float = maxf(0.0, float(win_pos.x + win.x - (safe.position.x + safe.size.x))) * k.x
	var b: float = maxf(0.0, float(win_pos.y + win.y - (safe.position.y + safe.size.y))) * k.y
	if screen.x <= 0:
		return Vector4.ZERO
	return Vector4(minf(l, vp.x * 0.1), minf(t, vp.y * 0.1), minf(r, vp.x * 0.1), minf(b, vp.y * 0.1))


## Todos os Controls focáveis, visíveis e habilitados sob `root` (ordem da árvore).
static func focusables(root: Node) -> Array[Control]:
	var out: Array[Control] = []
	_collect_focus(root, out)
	return out


static func _collect_focus(n: Node, out: Array[Control]) -> void:
	if n is Control:
		var c: Control = n
		if not c.is_visible_in_tree():
			return
		if c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and (c as BaseButton).disabled):
			out.append(c)
	for ch: Node in n.get_children():
		_collect_focus(ch, out)


static func pop_in(c: Control, delay: float = 0.0, from_scale: float = 0.92) -> void:
	c.pivot_offset = c.size * 0.5
	c.modulate.a = 0.0
	c.scale = Vector2(from_scale, from_scale)
	var tw: Tween = c.create_tween().set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.25).set_delay(delay)
	tw.tween_property(c, "scale", Vector2.ONE, 0.32).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func slide_in(c: Control, offset: Vector2, delay: float = 0.0, dur: float = 0.35) -> void:
	c.modulate.a = 0.0
	var end: Vector2 = c.position
	c.position = end + offset
	var tw: Tween = c.create_tween().set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, dur * 0.8).set_delay(delay)
	tw.tween_property(c, "position", end, dur).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


static func hsep(px: float = 12.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px, 0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func vsep(px: float = 12.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func expand() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func hbox(sep: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep: int = 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func panel(variation: String = "CardPanel") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variation
	return p


## Evento de "aba anterior/próxima" (LB/RB no controle, Q/E no teclado). Retorna -1, +1 ou 0.
static func tab_step(event: InputEvent) -> int:
	if event is InputEventJoypadButton and event.pressed:
		var jb: InputEventJoypadButton = event
		if jb.button_index == JOY_LB:
			return -1
		if jb.button_index == JOY_RB:
			return 1
	elif event is InputEventKey and event.pressed and not event.echo:
		var k: InputEventKey = event
		if k.physical_keycode == KEY_Q or k.physical_keycode == KEY_PAGEUP:
			return -1
		if k.physical_keycode == KEY_E or k.physical_keycode == KEY_PAGEDOWN:
			return 1
	return 0


## Formata uma cor hex vinda dos dados com segurança.
static func color(hex: Variant, fallback: Color = Color.WHITE) -> Color:
	var s: String = str(hex)
	if s.is_valid_html_color():
		return Color(s)
	return fallback
