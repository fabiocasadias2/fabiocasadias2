class_name HUDGamepad
extends VBoxContainer
## Dicas de botões (controle ou teclado) no canto inferior direito, contextuais (ataque/defesa/goleiro).
## Os glifos vêm do InputMap (o que o jogador realmente aperta). Settings.controls.button_hints liga/desliga.
## Só reconstrói quando o contexto ou o esquema muda.

const CONTEXTS: Dictionary = {
	"attack": ["pass", "shoot", "through_pass", "lob_pass", "sprint", "skill"],
	"defense": ["tackle", "switch_player", "slide_tackle", "pressure", "sprint", "jockey"],
	"gk": ["gk_dive", "gk_rush", "switch_player", "sprint"],
}
const JOY_NAMES: Dictionary = {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_START: "☰", JOY_BUTTON_BACK: "⧉", JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_DPAD_UP: "↑", JOY_BUTTON_DPAD_DOWN: "↓", JOY_BUTTON_DPAD_LEFT: "←",
	JOY_BUTTON_DPAD_RIGHT: "→",
}
const JOY_COLORS: Dictionary = {"A": Color("#36b25a"), "B": Color("#e0353d"), "X": Color("#2f74e0"), "Y": Color("#e8b21b")}

var context: String = ""
var scheme: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	alignment = BoxContainer.ALIGNMENT_END


func set_context(c: String, p_scheme: String) -> void:
	if c == context and p_scheme == scheme:
		return
	context = c
	scheme = p_scheme
	for ch: Node in get_children():
		ch.queue_free()
	for a: String in CONTEXTS.get(c, []):
		var g: String = glyph(a, scheme)
		if g == "":
			continue
		var row: HBoxContainer = UIKit.hbox(10)
		row.alignment = BoxContainer.ALIGNMENT_END
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l: Label = UIKit.label(UIKit.tr_ui(str(HUDTouch.LABELS.get(a, a))), "HeaderLabel", HORIZONTAL_ALIGNMENT_RIGHT)
		l.add_theme_font_size_override("font_size", 20)
		l.add_theme_constant_override("outline_size", 6)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		row.add_child(l)
		row.add_child(_glyph_box(g))
		add_child(row)


static func _glyph_box(g: String) -> PanelContainer:
	var p := PanelContainer.new()
	var col: Color = JOY_COLORS.get(g, Color(0.08, 0.09, 0.2, 0.9))
	var round_: bool = JOY_COLORS.has(g)
	p.add_theme_stylebox_override("panel", UITheme.panel(col, 18 if round_ else 4, Color(1, 1, 1, 0.8), 2, Vector4(8, 2, 8, 2)))
	p.custom_minimum_size = Vector2(40, 36)
	var l: Label = UIKit.label(g, "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_font_size_override("font_size", 18)
	p.add_child(l)
	return p


## Texto do botão/tecla mapeado para `action` no esquema ("controle" | "teclado").
static func glyph(action: String, p_scheme: String) -> String:
	if not InputMap.has_action(action):
		return ""
	for ev: InputEvent in InputMap.action_get_events(action):
		if p_scheme == "controle":
			if ev is InputEventJoypadButton:
				var bi: int = (ev as InputEventJoypadButton).button_index
				return str(JOY_NAMES.get(bi, "B%d" % bi))
			if ev is InputEventJoypadMotion:
				var ax: int = (ev as InputEventJoypadMotion).axis
				if ax == JOY_AXIS_TRIGGER_LEFT:
					return "LT"
				if ax == JOY_AXIS_TRIGGER_RIGHT:
					return "RT"
		else:
			if ev is InputEventKey:
				var k: InputEventKey = ev
				var code: Key = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
				return OS.get_keycode_string(code).to_upper()
			if ev is InputEventMouseButton:
				return {MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB"}.get(
					(ev as InputEventMouseButton).button_index, "M")
	return ""
