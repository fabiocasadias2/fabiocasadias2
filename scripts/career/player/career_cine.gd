class_name CareerCine
extends Node3D
## Base das cenas 3D da Carreira de Jogador (intro do menino, apresentação, troféu): câmera + CinematicPlayer
## (Agente 6) + cenário (StadiumBuilder) + pessoas animadas (PlayerAnimator) + camada 2D de diálogo com legenda
## (nome de quem fala + texto) e botão PULAR. Subclasses montam o cenário em `_stage()` e chamam `play_track()`.

signal dialog_finished

var cam: Camera3D
var cine: CinematicPlayer
var stage: Node3D
var ui: CanvasLayer
var dialog_panel: PanelContainer
var dialog_who: Label
var dialog_text: Label
var skip_button: Button
var anims: Array[PlayerAnimator] = []
var c: Dictionary = {}
var _lines: Array = []
var _line_i: int = -1
var _line_t: float = 0.0
var _line_dur: float = 3.6
var done: bool = false


func _ready() -> void:
	var demo: String = str(SceneRouter.payload.get("demo", ""))
	if demo != "" and not PlayerCareer.is_active(GameState.career):
		CareerScreen.demo_career(demo)
	c = GameState.career
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.near = 0.05
	cam.far = 900.0
	add_child(cam)
	cam.current = true
	cine = CinematicPlayer.new()
	add_child(cine)
	cine.setup(cam, true)
	stage = Node3D.new()
	stage.name = "Stage"
	add_child(stage)
	_build_ui()
	_stage()


func _stage() -> void:
	pass


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 20
	add_child(ui)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UITheme.get_theme()
	ui.add_child(root)
	skip_button = UIKit.button("Pular", "DarkButton", "right", Vector2(200, 64))
	skip_button.name = "SkipButton"
	skip_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	skip_button.position += Vector2(-240, 30)
	skip_button.pressed.connect(skip_all)
	root.add_child(skip_button)
	dialog_panel = PanelContainer.new()
	dialog_panel.name = "Dialog"
	dialog_panel.add_theme_stylebox_override("panel", UITheme.panel(Color(0.02, 0.03, 0.1, 0.82), 6, Color(UITheme.GOLD, 0.8), 2,
		Vector4(28, 14, 28, 16)))
	dialog_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	dialog_panel.custom_minimum_size = Vector2(1100, 0)
	dialog_panel.size = Vector2(1100, 120)
	dialog_panel.visible = false
	root.add_child(dialog_panel)
	var v: VBoxContainer = UIKit.vbox(4)
	dialog_panel.add_child(v)
	dialog_who = UIKit.label("", "HeaderLabel")
	dialog_who.add_theme_color_override("font_color", UITheme.GOLD)
	v.add_child(dialog_who)
	dialog_text = UIKit.label("", "HeaderLabel")
	dialog_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog_text.add_theme_font_size_override("font_size", 30)
	dialog_text.custom_minimum_size = Vector2(1040, 0)
	v.add_child(dialog_text)


func stadium(type: String, tod: String, capacity: int = 30000) -> Node3D:
	var st: Node3D = StadiumBuilder.build({"type": type, "name": "Carreira", "capacity": capacity, "time_of_day": tod,
		"crowd_density": float(Settings.graphics.get("crowd_density", 0.6))}, clampi(int(Settings.graphics.get("shadows", 1)), 0, 2))
	stage.add_child(st)
	return st


func person(av: PlayerAvatar, pos: Vector3, face: Vector3, action: String = "", params: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	stage.add_child(root)
	root.add_child(av)
	root.global_position = pos
	root.rotation.y = atan2(-face.x, -face.z)
	var an := PlayerAnimator.new()
	root.add_child(an)
	an.setup(av)
	if action.begins_with("kid"):
		an.show_ball_prop = true
	if action != "":
		var p: Dictionary = {"loops": 0}
		p.merge(params, true)
		an.play(action, p)
	anims.append(an)
	root.set_meta("anim", an)
	return root


static func animate(n: Node3D, action: String, params: Dictionary = {}) -> void:
	var an: PlayerAnimator = n.get_meta("anim") if n.has_meta("anim") else null
	if an != null:
		var p: Dictionary = {"loops": 0}
		p.merge(params, true)
		an.play(action, p)


## O jogador do usuário (modelo do dono) com o uniforme do clube.
func user_avatar(team_id: String = "") -> PlayerAvatar:
	return ModelosDono.build(CareerScreen.user_model(c) if not c.is_empty() else 1, CareerScreen.user_kit(c, team_id) if not c.is_empty()
		else AvatarCatalog.default_kit())


func play_track(tr: CinematicTrack) -> void:
	cine.play(tr, false)


## Diálogo legendado: [[quem, texto], ...], avança sozinho (ou toque/A).
func play_dialog(lines: Array, seconds_per_line: float = 3.8) -> void:
	_lines = lines
	_line_dur = seconds_per_line
	_line_i = -1
	_next_line()


func _next_line() -> void:
	_line_i += 1
	_line_t = 0.0
	if _line_i >= _lines.size():
		dialog_panel.visible = false
		dialog_finished.emit()
		return
	var l: Array = _lines[_line_i]
	dialog_who.text = UIKit.tr_ui(str(l[0])).to_upper()
	dialog_text.text = str(l[1])
	dialog_panel.visible = true
	dialog_panel.reset_size()
	dialog_panel.position.x = (get_viewport().get_visible_rect().size.x - dialog_panel.size.x) * 0.5
	dialog_panel.position.y = get_viewport().get_visible_rect().size.y - dialog_panel.size.y - 60.0
	UIKit.pop_in(dialog_panel, 0.0, 0.96)
	_on_line(_line_i)


## Gancho: cada fala nova (subclasses animam quem fala).
func _on_line(_i: int) -> void:
	pass


func _process(delta: float) -> void:
	if _line_i >= 0 and _line_i < _lines.size():
		_line_t += delta
		if _line_t >= _line_dur:
			_next_line()


func _unhandled_input(ev: InputEvent) -> void:
	if done:
		return
	if ev.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		skip_all()
	elif _line_i >= 0 and _line_i < _lines.size() and (ev.is_action_pressed("ui_accept")
			or (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed)
			or (ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed)):
		get_viewport().set_input_as_handled()
		_next_line()


func skip_all() -> void:
	if done:
		return
	cine.stop()
	_lines = []
	_line_i = -1
	dialog_panel.visible = false
	finish()


## Fim da cena (subclasses navegam).
func finish() -> void:
	done = true
