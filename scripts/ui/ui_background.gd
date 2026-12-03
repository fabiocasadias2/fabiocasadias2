class_name UIBackground
extends Control
## Fundo padrão das telas (tela_2/tela_3): gradiente azul-escuro → roxo, faixas diagonais de luz, brilho radial e
## faixas vermelhas/lilases nas bordas. Desenhado com poucos polígonos; anima devagar (redesenho a ~20 Hz).
##   style: "menu" (padrão), "settings" (mais escuro), "splash" (bloco diagonal azul vivo), "pitch" (gramado ao fundo)

@export var style: String = "menu":
	set(v):
		style = v
		queue_redraw()
@export var animate: bool = true

var _t: float = 0.0
var _acc: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(animate)


func _process(delta: float) -> void:
	_t += delta
	_acc += delta
	if _acc >= 0.05:
		_acc = 0.0
		queue_redraw()


func _quad_grad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color) -> void:
	# a,b em cima (cor ca), c,d embaixo (cor cb)
	draw_polygon(PackedVector2Array([a, b, c, d]), PackedColorArray([ca, ca, cb, cb]))


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if style == "splash_overlay":
		_draw_splash_block(w, h)
		return
	var top: Color = UITheme.NAVY
	var bot: Color = UITheme.PURPLE.darkened(0.25)
	if style == "settings":
		top = Color("#080b22")
		bot = Color("#1d1850")
	elif style == "pitch":
		top = Color("#0b1d3e")
		bot = Color("#0c3a28")
	_quad_grad(Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h), top, bot)
	# brilho radial central (anéis concêntricos translúcidos)
	var c := Vector2(w * 0.5, h * 0.46)
	for i: int in 6:
		var rr: float = h * (0.22 + i * 0.13)
		draw_circle(c, rr, Color(UITheme.BLUE, 0.05))
	# faixas diagonais de luz (deslizam devagar)
	var off: float = fmod(_t * 18.0, w * 0.5)
	for i: int in 7:
		var x0: float = -w * 0.3 + i * w * 0.24 + off
		var k: float = 0.035 + 0.02 * float(i % 3)
		var wid: float = w * (0.03 + 0.02 * float(i % 2))
		draw_colored_polygon(PackedVector2Array([Vector2(x0, h), Vector2(x0 + wid, h), Vector2(x0 + wid + h * 0.6, 0),
			Vector2(x0 + h * 0.6, 0)]), Color(UITheme.BLUE_2, k))
	if style == "splash":
		_draw_splash_block(w, h)
	else:
		# filetes vermelho e lilás nas bordas (dinamismo, tela_2)
		draw_colored_polygon(PackedVector2Array([Vector2(0, h * 0.62), Vector2(w * 0.07, h * 0.34), Vector2(w * 0.085, h * 0.34),
			Vector2(w * 0.015, h * 0.62)]), Color(UITheme.RED, 0.55))
		draw_colored_polygon(PackedVector2Array([Vector2(w, h * 0.2), Vector2(w * 0.95, h * 0.55), Vector2(w * 0.935, h * 0.55),
			Vector2(w * 0.985, h * 0.2)]), Color(UITheme.LILAC_DARK, 0.45))
		draw_colored_polygon(PackedVector2Array([Vector2(w * 0.9, h), Vector2(w, h * 0.72), Vector2(w, h * 0.78),
			Vector2(w * 0.93, h)]), Color(UITheme.RED, 0.35))
	# vinheta inferior
	_quad_grad(Vector2(0, h * 0.7), Vector2(w, h * 0.7), Vector2(w, h), Vector2(0, h), Color(0, 0, 0, 0), Color(0, 0, 0, 0.45))


## Bloco diagonal azul vivo à direita (tela_1). "splash_overlay" desenha só ele (sobre o palco 3D).
func _draw_splash_block(w: float, h: float) -> void:
	var x1: float = w * 0.5
	draw_colored_polygon(PackedVector2Array([Vector2(x1, 0), Vector2(w, 0), Vector2(w, h), Vector2(x1 + w * 0.12, h),
		Vector2(x1 - w * 0.02, h * 0.42)]), UITheme.BLUE)
	draw_colored_polygon(PackedVector2Array([Vector2(x1 - w * 0.02, h * 0.42), Vector2(x1 + w * 0.12, h),
		Vector2(x1 + w * 0.07, h)]), Color(UITheme.BLUE_2, 0.9))
	draw_colored_polygon(PackedVector2Array([Vector2(w * 0.78, 0), Vector2(w, 0), Vector2(w, h * 0.7)]),
		Color(UITheme.BLUE_2, 0.55))
	for i: int in 5:
		var y: float = h * (0.15 + 0.18 * i) + fmod(_t * 6.0, h * 0.18)
		draw_line(Vector2(w * 0.86, y), Vector2(w, y - h * 0.12), Color(1, 1, 1, 0.08), 2.0, true)
