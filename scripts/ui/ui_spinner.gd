class_name UISpinner
extends Control
## Indicador de carregamento (arco girando, tela_1). Leve: só redesenha o arco.

@export var color: Color = Color(1, 1, 1, 0.85)
@export var thickness: float = 5.0
var _a: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(64, 64)


func _process(delta: float) -> void:
	_a = fmod(_a + delta * 5.0, TAU)
	queue_redraw()


func _draw() -> void:
	var r: float = minf(size.x, size.y) * 0.5 - thickness
	var c: Vector2 = size * 0.5
	draw_arc(c, r, 0.0, TAU, 48, Color(color, 0.15), thickness, true)
	var span: float = PI * (0.9 + 0.4 * sin(_a * 0.7))
	draw_arc(c, r, _a, _a + span, 32, color, thickness, true)
