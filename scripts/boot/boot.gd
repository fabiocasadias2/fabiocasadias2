extends Control
## Splash inicial: emblema + "RUMO AO ESTRELATO" -> aplica Settings -> menu principal.
## Toque/clique/tecla pula a espera.

const NEXT_SCENE := "res://scenes/menus/main_menu.tscn"
const SPLASH_TIME := 2.4

var _backdrop: PitchBackdrop
var _logo: LogoEmblem
var _title: Label
var _subtitle: Label
var _hint: Label
var _content: Control
var _elapsed: float = 0.0
var _leaving: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Settings.apply_graphics()
	_build()
	_animate_in()


func _build() -> void:
	_backdrop = PitchBackdrop.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(box)
	_content = box

	_logo = LogoEmblem.new()
	_logo.custom_minimum_size = Vector2(220, 240)
	_logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_logo)

	_title = Label.new()
	_title.text = "RUMO AO ESTRELATO"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 64)
	_title.add_theme_color_override("font_color", Color("#ffd75e"))
	_title.add_theme_color_override("font_outline_color", Color("#0a2414"))
	_title.add_theme_constant_override("outline_size", 14)
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_title.add_theme_constant_override("shadow_offset_x", 0)
	_title.add_theme_constant_override("shadow_offset_y", 5)
	box.add_child(_title)

	_subtitle = Label.new()
	_subtitle.text = "Do campinho de terra ao topo do mundo"
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 22)
	_subtitle.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	box.add_child(_subtitle)

	_hint = Label.new()
	_hint.text = "Carregando..."
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_top = -48.0
	_hint.offset_bottom = -20.0
	add_child(_hint)


func _animate_in() -> void:
	_content.modulate.a = 0.0
	_logo.pivot_offset = _logo.custom_minimum_size * 0.5
	_logo.scale = Vector2(0.7, 0.7)
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(_content, "modulate:a", 1.0, 0.6)
	tw.tween_property(_logo, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_logo, "ball_rotation", TAU / 5.0, 1.6).set_trans(Tween.TRANS_SINE)


func _process(delta: float) -> void:
	_elapsed += delta
	_backdrop.scroll = fmod(_elapsed * 0.5, 2.0)
	_hint.modulate.a = 0.55 + 0.45 * sin(_elapsed * 4.0)
	if _elapsed >= SPLASH_TIME:
		_leave()


func _unhandled_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed()
	if pressed and _elapsed > 0.4:
		_leave()


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	_hint.text = ""
	SceneRouter.goto(NEXT_SCENE)
