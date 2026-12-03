extends UIScreen
## Tela de Configurações (tela_3): título gigante ao fundo, abas no topo, linhas lilases com ‹ valor ›, sliders e
## interruptores. Salva ao sair e no botão "Aplicar e salvar". Payload opcional: {"tab": "camera", "return": "res://..."}.

const SCENE := "res://scenes/menus/settings_menu.tscn"
const HUD_EDITOR := "res://scenes/menus/hud_editor.tscn"

var panel: SettingsPanel


func _init() -> void:
	ghost_title = "Configurações"
	bg_style = "settings"


func _build() -> void:
	var v: VBoxContainer = UIKit.vbox(14)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.add_child(v)
	v.add_child(UIKit.vsep(58))
	var center: HBoxContainer = UIKit.hbox(0)
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(center)
	center.add_child(UIKit.hsep(110))
	panel = SettingsPanel.new()
	panel.name = "SettingsPanel"
	center.add_child(panel)
	center.add_child(UIKit.hsep(110))
	tabs = panel.tabs
	panel.hud_editor_requested.connect(_open_hud_editor)
	var bar: HBoxContainer = make_bottom_bar()
	v.add_child(bar)
	var save_b: Button = UIKit.button("Aplicar e salvar", "PrimaryButton", "check", Vector2(320, 72))
	save_b.name = "SaveButton"
	save_b.pressed.connect(func() -> void:
		panel.save()
		UIToast.show_toast(self, "Configurações salvas", "ok"))
	bar.add_child(save_b)
	var ver: Label = UIKit.label("v%s" % str(ProjectSettings.get_setting("application/config/version", "0.1")), "SmallLabel")
	body.add_child(ver)
	ver.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	var start: String = str(SceneRouter.payload.get("tab", ""))
	if start in SettingsPanel.TAB_IDS:
		panel.show_tab.call_deferred(SettingsPanel.TAB_IDS.find(start))


func preferred_focus() -> Control:
	return panel.first_row() if panel else null


func _open_hud_editor() -> void:
	panel.save()
	SceneRouter.goto(HUD_EDITOR, {"return": SCENE, "tab": "controls"})


func on_back() -> void:
	panel.save()
	var ret: String = str(SceneRouter.payload.get("return", ""))
	SceneRouter.goto(ret if SceneRouter.scene_exists(ret) and ret != SCENE else GameState.MAIN_MENU)
