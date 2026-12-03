extends Control
## Menu principal PROVISÓRIO (Core). O agente de UI vai refazer com o tema definitivo.
## Botões que levam a cenas ainda inexistentes mostram "Em desenvolvimento" (ResourceLoader.exists).
## Rotas esperadas (os agentes responsáveis devem criar essas cenas ou ajustar ROUTES):

const ROUTES: Dictionary = {
	"career_player": "res://scenes/menus/player_creation.tscn",
	"career_manager": "res://scenes/menus/manager_setup.tscn",
	"quick_match": "res://scenes/menus/quick_match.tscn",
	"training": "res://scenes/training/training_menu.tscn",
	"settings": "res://scenes/menus/settings_menu.tscn",
}
const BUTTONS: Array = [
	["career_player", "Carreira Jogador"],
	["career_manager", "Carreira Técnico"],
	["quick_match", "Partida Rápida"],
	["training", "Treino"],
	["settings", "Configurações"],
	["quit", "Sair"],
]

var _toast: PanelContainer
var _toast_label: Label
var _toast_tween: Tween
var _buttons: Array[Button] = []
var _backdrop: PitchBackdrop
var _time: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = _make_theme()
	_build()
	InputHub.set_mouse_look(false)
	GameState.mode = "none"
	if not _buttons.is_empty():
		_buttons[0].grab_focus.call_deferred()


func _make_theme() -> Theme:
	var t := Theme.new()
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.04, 0.16, 0.09, 0.88)
	normal.border_color = Color("#d9a21b")
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(10)
	normal.content_margin_left = 24
	normal.content_margin_right = 24
	normal.content_margin_top = 10
	normal.content_margin_bottom = 10
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(0.09, 0.32, 0.17, 0.95)
	hover.border_color = Color("#ffe08a")
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color("#d9a21b")
	var focus: StyleBoxFlat = hover.duplicate()
	focus.set_border_width_all(3)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("focus", "Button", focus)
	t.set_color("font_color", "Button", Color("#f5f1e0"))
	t.set_color("font_hover_color", "Button", Color("#ffe08a"))
	t.set_color("font_focus_color", "Button", Color("#ffe08a"))
	t.set_color("font_pressed_color", "Button", Color("#0a2414"))
	t.set_font_size("font_size", "Button", 26)
	t.set_font_size("font_size", "Label", 18)
	return t


func _build() -> void:
	_backdrop = PitchBackdrop.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)

	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.3)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 48)
	margin.add_child(row)

	# Coluna esquerda: emblema + título
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(left)
	var logo := LogoEmblem.new()
	logo.custom_minimum_size = Vector2(180, 196)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	left.add_child(logo)
	var title := Label.new()
	title.text = "RUMO AO\nESTRELATO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color("#ffd75e"))
	title.add_theme_color_override("font_outline_color", Color("#0a2414"))
	title.add_theme_constant_override("outline_size", 12)
	left.add_child(title)
	var ver := Label.new()
	ver.text = "versão %s" % str(ProjectSettings.get_setting("application/config/version", "0.1"))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	ver.add_theme_font_size_override("font_size", 14)
	left.add_child(ver)

	# Coluna direita: botões
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 14)
	row.add_child(right)
	for entry: Array in BUTTONS:
		var b := Button.new()
		b.text = entry[1]
		b.name = "Btn_" + str(entry[0])
		b.custom_minimum_size = Vector2(400, 64)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(_on_button.bind(str(entry[0])))
		b.focus_entered.connect(func() -> void: AudioManager.play_ui("ui_click"))
		right.add_child(b)
		_buttons.append(b)

	# Aviso flutuante
	_toast = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.05, 0.92)
	sb.border_color = Color("#d9a21b")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_toast.add_theme_stylebox_override("panel", sb)
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 1.0
	_toast.anchor_bottom = 1.0
	_toast.offset_left = -240
	_toast.offset_right = 240
	_toast.offset_top = -100
	_toast.offset_bottom = -50
	_toast.modulate.a = 0.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)
	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_color_override("font_color", Color("#ffe08a"))
	_toast.add_child(_toast_label)


func _process(delta: float) -> void:
	_time += delta
	_backdrop.scroll = fmod(_time * 0.15, 2.0)


func show_toast(text: String) -> void:
	_toast_label.text = text
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.8)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)


func _on_button(id: String) -> void:
	AudioManager.play_ui("ui_confirm")
	if id == "quit":
		SceneRouter.quit_game()
		return
	var path: String = ROUTES.get(id, "")
	if SceneRouter.scene_exists(path):
		if id in ["career_player", "career_manager", "quick_match", "training"]:
			GameState.mode = id
		SceneRouter.goto(path)
		return
	if id == "quick_match":
		_start_fallback_quick_match()
		return
	show_toast("Em desenvolvimento")


## Enquanto a tela de Partida Rápida não existe: joga com os dois primeiros times de uma liga.
func _start_fallback_quick_match() -> void:
	var teams: Array[Dictionary] = GameData.all_teams()
	if teams.size() < 2:
		show_toast("Em desenvolvimento")
		return
	GameState.mode = "quick_match"
	GameState.return_scene = GameState.MAIN_MENU
	GameState.pending_match = GameState.build_match_config(str(teams[0]["id"]), str(teams[1]["id"]))
	SceneRouter.goto(GameState.MATCH_SCENE)
