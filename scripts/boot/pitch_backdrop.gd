class_name PitchBackdrop
extends Control
## Fundo desenhado em código: céu noturno em degradê, brilho de refletores e um gramado listrado
## em perspectiva. Usado no splash e no menu principal provisório.

@export var sky_top: Color = Color("#020806")
@export var sky_bottom: Color = Color("#0d2a1a")
@export var grass_a: Color = Color("#1d6b35")
@export var grass_b: Color = Color("#175a2c")
@export var horizon: float = 0.62
## Deslocamento animado das listras (0..1).
@export var scroll: float = 0.0:
	set(v):
		scroll = v
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	var hy: float = h * horizon
	# Céu
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, hy), Vector2(0, hy)]),
		PackedColorArray([sky_top, sky_top, sky_bottom, sky_bottom]))
	# Brilho dos refletores
	for fx: float in [0.12, 0.88]:
		var c := Vector2(w * fx, h * 0.12)
		for i: int in range(6, 0, -1):
			draw_circle(c, h * 0.05 * i, Color(1.0, 0.95, 0.75, 0.025))
		draw_circle(c, h * 0.012, Color(1, 1, 0.9, 0.9))
	# Arquibancada (silhueta)
	var stand := PackedVector2Array([Vector2(0, hy - h * 0.12), Vector2(w, hy - h * 0.12), Vector2(w, hy), Vector2(0, hy)])
	draw_colored_polygon(stand, Color(0.02, 0.05, 0.04, 0.9))
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i: int in 220:
		var p := Vector2(rng.randf() * w, hy - rng.randf() * h * 0.11)
		var col: Color = [Color("#c8102e"), Color("#ffffff"), Color("#f2c94c"), Color("#2a64c8")][rng.randi() % 4]
		col.a = 0.18
		draw_rect(Rect2(p, Vector2(3, 3)), col)
	# Gramado em perspectiva com listras
	var stripes: int = 14
	draw_colored_polygon(PackedVector2Array([Vector2(0, hy), Vector2(w, hy), Vector2(w, h), Vector2(0, h)]), grass_b)
	for i: int in stripes:
		var u0: float = fposmod(float(i) / stripes + scroll / stripes, 1.0)
		var u1: float = minf(u0 + 1.0 / stripes, 1.0)
		var y0: float = lerpf(hy, h, pow(u0, 1.6))
		var y1: float = lerpf(hy, h, pow(u1, 1.6))
		var col: Color = grass_a if i % 2 == 0 else grass_b
		draw_colored_polygon(PackedVector2Array([Vector2(0, y0), Vector2(w, y0), Vector2(w, y1), Vector2(0, y1)]), col)
	# Linha do meio-campo e círculo central em perspectiva
	var line_col := Color(1, 1, 1, 0.35)
	draw_line(Vector2(w * 0.5, hy), Vector2(w * 0.5, h), line_col, 3.0, true)
	var cy: float = lerpf(hy, h, 0.55)
	var pts := PackedVector2Array()
	for i: int in 65:
		var a: float = TAU * float(i) / 64.0
		pts.append(Vector2(w * 0.5 + cos(a) * w * 0.16, cy + sin(a) * (h - hy) * 0.22))
	draw_polyline(pts, line_col, 3.0, true)
	draw_line(Vector2(0, hy), Vector2(w, hy), Color(1, 1, 1, 0.25), 2.0)
	# Vinheta
	draw_polygon(PackedVector2Array([Vector2(0, h * 0.75), Vector2(w, h * 0.75), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.55)]))
