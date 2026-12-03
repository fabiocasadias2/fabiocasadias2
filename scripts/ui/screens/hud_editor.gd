extends UIScreen
## Editor do layout do HUD de toque: arraste os botões e o analógico (dedo ou mouse); no controle, LB/RB escolhem o
## elemento e o direcional move. Opacidade e tamanho ao vivo. "Salvar" grava Settings.controls.touch_layout,
## hud_opacity e hud_scale. Payload opcional: {"return": cena, "tab": "controls"} (volta às Configurações).

const SCENE := "res://scenes/menus/hud_editor.tscn"

var touch: HUDTouch
var ctx_row: UISettingRow


func _init() -> void:
	bg_style = "pitch"


func _build() -> void:
	touch = HUDTouch.new()
	touch.name = "Touch"
	touch.editing = true
	body.add_child(touch)
	var top: HBoxContainer = UIKit.hbox(12)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 70
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(top)
	top.add_child(UIScreen.make_banner("Editar HUD de toque", 28))
	var panel := PanelContainer.new()
	panel.theme_type_variation = "GlassPanel"
	body.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.offset_top = 150
	panel.custom_minimum_size = Vector2(640, 0)
	var v: VBoxContainer = UIKit.vbox(0)
	panel.add_child(v)
	var op: UISettingRow = UISettingRow.slider("Opacidade", 0.2, 1.0, 0.05, touch.opacity, "pct", func(x: Variant) -> void:
		touch.opacity = float(x)
		touch.queue_redraw())
	op.name = "Opacity"
	v.add_child(op)
	var sc: UISettingRow = UISettingRow.slider("Tamanho", 0.7, 1.4, 0.05, touch.hud_scale, "pct", func(x: Variant) -> void:
		touch.hud_scale = float(x)
		touch.queue_redraw())
	sc.name = "Scale"
	v.add_child(sc)
	ctx_row = UISettingRow.selector("Contexto", [["attack", "Ataque"], ["defense", "Defesa"], ["gk", "Goleiro"]], "attack",
		func(x: Variant) -> void: touch.set_context(str(x)))
	v.add_child(ctx_row)
	var hint: Label = UIKit.label("Arraste os botões. Controle: LB/RB escolhem, direcional move.", "SmallLabel",
		HORIZONTAL_ALIGNMENT_CENTER)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)
	# barra no TOPO (embaixo ficam os botões do HUD sendo editados)
	var bar: HBoxContainer = make_bottom_bar()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 64
	body.add_child(bar)
	var reset: Button = UIKit.button("Restaurar", "DarkButton", "reset", Vector2(220, 64))
	reset.name = "ResetButton"
	reset.pressed.connect(func() -> void:
		touch.slot_pos.clear()
		for s: String in HUDTouch.SLOTS:
			touch.slot_pos[s] = HUDTouch.SLOTS[s][0]
		touch.stick_home = HUDTouch.STICK_DEFAULT
		touch.queue_redraw())
	bar.add_child(reset)
	var save_b: Button = UIKit.button("Salvar", "PrimaryButton", "check", Vector2(240, 64))
	save_b.name = "SaveButton"
	save_b.pressed.connect(save)
	bar.add_child(save_b)


func preferred_focus() -> Control:
	return body.find_child("SaveButton", true, false) as Control


func save() -> void:
	Settings.set_value("controls", "touch_layout", touch.layout_dict())
	Settings.set_value("controls", "hud_opacity", snappedf(touch.opacity, 0.01))
	Settings.set_value("controls", "hud_scale", snappedf(touch.hud_scale, 0.01))
	Settings.save()
	UIToast.show_toast(self, "Layout salvo", "ok")


func _input(event: InputEvent) -> void:
	if UIDialog.open_count() > 0:
		return
	var st: int = UIKit.tab_step(event)
	if st != 0:
		touch.select_next_slot(st)
		get_viewport().set_input_as_handled()
		return
	# direcional do controle move o elemento selecionado (o teclado continua navegando pelos botões)
	if event is InputEventJoypadButton and event.pressed:
		var d := Vector2.ZERO
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_DPAD_LEFT: d = Vector2(-12, 0)
			JOY_BUTTON_DPAD_RIGHT: d = Vector2(12, 0)
			JOY_BUTTON_DPAD_UP: d = Vector2(0, -12)
			JOY_BUTTON_DPAD_DOWN: d = Vector2(0, 12)
		if d != Vector2.ZERO:
			touch.nudge_selected(d)
			get_viewport().set_input_as_handled()


func on_back() -> void:
	var ret: String = str(SceneRouter.payload.get("return", "res://scenes/menus/settings_menu.tscn"))
	SceneRouter.goto(ret if SceneRouter.scene_exists(ret) else GameState.MAIN_MENU, {"tab": str(SceneRouter.payload.get("tab", "controls"))})
