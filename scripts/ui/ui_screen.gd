class_name UIScreen
extends Control
## Base de todas as telas 2D (Agente 7). Monta: fundo (UIBackground), título gigante ao fundo ("GhostTitle",
## como SETTINGS/PLAYER nas referências), área segura (notch) com margens e um `body` onde a tela constrói o
## conteúdo. Cuida da navegação por controle:
##   - foco visível: ao usar controle/teclado, o 1º botão recebe foco (`focus_default`);
##   - B / Esc (ui_cancel) = voltar (`on_back`, padrão: menu principal);
##   - LB/RB (Q/E no teclado) = trocar de aba (`tabs`, se houver).
## Subclasses implementam `_build()` e, se quiserem, `on_back()` / `_on_tab(i)`.

signal back_requested

const BASE_MARGIN := Vector4(36, 22, 36, 18)

var ghost_title: String = ""
var bg_style: String = "menu"
var bg: UIBackground
var ghost: Label
var safe: MarginContainer
var body: Control
var tabs: UITabs = null
var back_route: String = ""
var _entered: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UITheme.get_theme()
	bg = UIBackground.new()
	bg.style = bg_style
	add_child(bg)
	_build_backdrop()
	if ghost_title != "":
		ghost = UIKit.label(UIKit.tr_ui(ghost_title).to_upper(), "GhostTitle")
		ghost.position = Vector2(34, -6)
		add_child(ghost)
	safe = MarginContainer.new()
	safe.name = "Safe"
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe)
	body = Control.new()
	body.name = "Body"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(body)
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	InputHub.set_mouse_look(false)
	InputHub.gameplay_enabled = true
	_build()
	if not InputHub.scheme_changed.is_connected(_on_scheme):
		InputHub.scheme_changed.connect(_on_scheme)
	_enter_animation()
	focus_default.call_deferred()


func _exit_tree() -> void:
	if InputHub.scheme_changed.is_connected(_on_scheme):
		InputHub.scheme_changed.disconnect(_on_scheme)


## Camada opcional entre o fundo e o conteúdo (ex.: palco 3D com jogadores). Subclasses sobrescrevem.
func _build_backdrop() -> void:
	pass


## Conteúdo da tela (sobrescrever).
func _build() -> void:
	pass


func _apply_safe_area() -> void:
	if safe == null:
		return
	var s: Vector4 = UIKit.safe_margins(self)
	safe.add_theme_constant_override("margin_left", int(BASE_MARGIN.x + s.x))
	safe.add_theme_constant_override("margin_top", int(BASE_MARGIN.y + s.y))
	safe.add_theme_constant_override("margin_right", int(BASE_MARGIN.z + s.z))
	safe.add_theme_constant_override("margin_bottom", int(BASE_MARGIN.w + s.w))


func _enter_animation() -> void:
	body.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.tween_property(body, "modulate:a", 1.0, 0.3)
	if ghost:
		ghost.modulate.a = 0.0
		var g0: Vector2 = ghost.position
		ghost.position = g0 + Vector2(-60, 0)
		var tw2: Tween = create_tween().set_parallel(true)
		tw2.tween_property(ghost, "modulate:a", 1.0, 0.5)
		tw2.tween_property(ghost, "position", g0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Dá foco ao primeiro elemento focável (navegação por controle). Só com controle/teclado ativo, ou `force`.
func focus_default(force: bool = false) -> void:
	if not is_inside_tree():
		return
	if not force and InputHub.active_scheme == "toque":
		return
	var owner_c: Control = get_viewport().gui_get_focus_owner()
	if owner_c != null and owner_c.is_visible_in_tree() and is_ancestor_of(owner_c):
		return
	var f: Control = preferred_focus()
	if f == null:
		var all: Array[Control] = UIKit.focusables(self)
		if not all.is_empty():
			f = all[0]
	if f:
		f.grab_focus()


## Elemento que deve receber o foco primeiro (sobrescrever).
func preferred_focus() -> Control:
	return null


func _on_scheme(scheme: String) -> void:
	if scheme != "toque":
		focus_default()


func _unhandled_input(event: InputEvent) -> void:
	if UIDialog.open_count() > 0 or not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		AudioManager.play_ui("ui_back")
		on_back()
		return
	var st: int = UIKit.tab_step(event)
	if st != 0 and tabs != null:
		get_viewport().set_input_as_handled()
		tabs.step(st)
		return
	# primeiro direcional sem foco: entra na navegação
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventKey) \
			and get_viewport().gui_get_focus_owner() == null and (event.is_action_pressed("ui_down")
			or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		focus_default(true)
		get_viewport().set_input_as_handled()


func on_back() -> void:
	back_requested.emit()
	SceneRouter.goto(back_route if back_route != "" else GameState.MAIN_MENU)


## Barra inferior padrão: [voltar] ... (itens à direita). Retorna o HBox para a tela acrescentar botões.
func make_bottom_bar(with_back: bool = true) -> HBoxContainer:
	var bar: HBoxContainer = UIKit.hbox(16)
	bar.name = "BottomBar"
	bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	if with_back:
		var b: Button = UIKit.back_button()
		b.pressed.connect(func() -> void: on_back())
		bar.add_child(b)
	bar.add_child(UIKit.expand())
	return bar


## Faixa de título inclinada (estilo "ESCOLHE O TEU JOGADOR").
static func make_banner(text: String, size_px: int = 34) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "BannerPanel"
	var l: Label = UIKit.label(UIKit.tr_ui(text).to_upper(), "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_font_override("font", UITheme.font_title())
	p.add_child(l)
	return p
