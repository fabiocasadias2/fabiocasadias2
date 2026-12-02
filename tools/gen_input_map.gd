extends SceneTree
## Gera/atualiza o InputMap do projeto (seção [input] do project.godot).
## Uso: /opt/godot47 --headless --path . -s res://tools/gen_input_map.gd
## É a FONTE DA VERDADE do mapeamento padrão (teclado + mouse + controle layout Xbox).
## Se precisar mudar teclas, edite a tabela abaixo e rode de novo.

const DEADZONE := 0.2

# Cada entrada: ação -> lista de eventos descritos como:
#  ["key", Key]            tecla física
#  ["mouse", MouseButton]  botão do mouse
#  ["joy", JoyButton]      botão do controle
#  ["axis", JoyAxis, sinal] eixo do controle (sinal -1 ou +1)
var ACTIONS: Dictionary = {
	# Movimento (LS / WASD / setas)
	"move_forward": [["key", KEY_W], ["key", KEY_UP], ["axis", JOY_AXIS_LEFT_Y, -1.0]],
	"move_back": [["key", KEY_S], ["key", KEY_DOWN], ["axis", JOY_AXIS_LEFT_Y, 1.0]],
	"move_left": [["key", KEY_A], ["key", KEY_LEFT], ["axis", JOY_AXIS_LEFT_X, -1.0]],
	"move_right": [["key", KEY_D], ["key", KEY_RIGHT], ["axis", JOY_AXIS_LEFT_X, 1.0]],
	# Câmera (RS). O mouse é tratado no InputHub (movimento relativo).
	"look_up": [["axis", JOY_AXIS_RIGHT_Y, -1.0]],
	"look_down": [["axis", JOY_AXIS_RIGHT_Y, 1.0]],
	"look_left": [["axis", JOY_AXIS_RIGHT_X, -1.0]],
	"look_right": [["axis", JOY_AXIS_RIGHT_X, 1.0]],
	# Ações de jogo
	"sprint": [["key", KEY_SHIFT], ["axis", JOY_AXIS_TRIGGER_RIGHT, 1.0]],
	"pass": [["key", KEY_SPACE], ["mouse", MOUSE_BUTTON_RIGHT], ["joy", JOY_BUTTON_A]],
	"through_pass": [["key", KEY_E], ["joy", JOY_BUTTON_Y]],
	"lob_pass": [["key", KEY_Q], ["joy", JOY_BUTTON_X]],
	"shoot": [["key", KEY_F], ["mouse", MOUSE_BUTTON_LEFT], ["joy", JOY_BUTTON_B]],
	"skill": [["key", KEY_R], ["joy", JOY_BUTTON_RIGHT_SHOULDER]],
	"switch_player": [["key", KEY_TAB], ["joy", JOY_BUTTON_LEFT_SHOULDER]],
	"tackle": [["key", KEY_X], ["joy", JOY_BUTTON_B]],
	"slide_tackle": [["key", KEY_C], ["joy", JOY_BUTTON_X]],
	"pressure": [["key", KEY_Z], ["joy", JOY_BUTTON_A]],
	"jockey": [["key", KEY_CTRL], ["axis", JOY_AXIS_TRIGGER_LEFT, 1.0]],
	"call_pass": [["key", KEY_T], ["joy", JOY_BUTTON_LEFT_SHOULDER]],
	"celebrate": [["key", KEY_G], ["joy", JOY_BUTTON_RIGHT_STICK]],
	"pause": [["key", KEY_ESCAPE], ["key", KEY_P], ["joy", JOY_BUTTON_START]],
	"camera_toggle": [["key", KEY_V], ["joy", JOY_BUTTON_BACK]],
	"gk_dive": [["key", KEY_F], ["joy", JOY_BUTTON_B]],
	"gk_rush": [["key", KEY_E], ["joy", JOY_BUTTON_Y]],
}


func _initialize() -> void:
	var order: int = 0
	for action: String in ACTIONS.keys():
		var events: Array = []
		for spec: Array in ACTIONS[action]:
			events.append(_make_event(spec))
		ProjectSettings.set_setting("input/" + action, {"deadzone": DEADZONE, "events": events})
		ProjectSettings.set_order("input/" + action, 1000 + order)
		order += 1
	var err: Error = ProjectSettings.save()
	_ensure_explicit_defaults()
	print("InputMap gerado: %d ações (erro=%d)" % [ACTIONS.size(), err])
	quit(0 if err == OK else 1)


## ProjectSettings.save() omite valores iguais ao padrão do engine. Reinsere alguns que queremos
## EXPLÍCITOS no arquivo (documentação/garantia caso o padrão do engine mude).
const EXPLICIT: Dictionary = {
	"display": ["window/vsync/vsync_mode=1"],
	"input_devices": ["pointing/emulate_mouse_from_touch=true"],
	"physics": ["common/physics_ticks_per_second=60", "common/max_physics_steps_per_frame=8"],
	"rendering": ["renderer/rendering_method.mobile=\"mobile\""],
}


func _ensure_explicit_defaults() -> void:
	var path: String = ProjectSettings.globalize_path("res://project.godot")
	var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
	for section: String in EXPLICIT.keys():
		var header: String = "[%s]" % section
		var idx: int = lines.find(header)
		if idx == -1:
			lines.append("")
			lines.append(header)
			lines.append("")
			idx = lines.size() - 2
		for entry: String in EXPLICIT[section]:
			var key: String = entry.split("=")[0] + "="
			var exists: bool = false
			for l: String in lines:
				if l.begins_with(key):
					exists = true
			if not exists:
				lines.insert(idx + 2, entry)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()


func _make_event(spec: Array) -> InputEvent:
	match spec[0]:
		"key":
			var k := InputEventKey.new()
			k.physical_keycode = spec[1]
			k.device = -1
			return k
		"mouse":
			var m := InputEventMouseButton.new()
			m.button_index = spec[1]
			m.device = -1
			return m
		"joy":
			var j := InputEventJoypadButton.new()
			j.button_index = spec[1]
			j.device = -1
			return j
		"axis":
			var a := InputEventJoypadMotion.new()
			a.axis = spec[1]
			a.axis_value = spec[2]
			a.device = -1
			return a
	return InputEventKey.new()
