class_name LogoEmblem
extends Control
## Emblema do jogo desenhado em código (escudo dourado, estrela e bola).
## Reutilizável por qualquer tela: basta instanciar e definir o tamanho.

@export var gold_top: Color = Color("#ffe08a")
@export var gold_bottom: Color = Color("#d39b17")
@export var shield_top: Color = Color("#1f8a4c")
@export var shield_bottom: Color = Color("#0a3a20")
@export var ball_rotation: float = 0.0:
	set(v):
		ball_rotation = v
		queue_redraw()


func _ready() -> void:
	resized.connect(queue_redraw)


## Pontos do escudo normalizados (0..1): topo com bico central, laterais que curvam até a ponta.
func _shield_points(inset: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var steps: int = 16
	var top_y: float = 0.1 + inset * 0.9
	var left: float = 0.12 + inset
	var right: float = 0.88 - inset
	var bottom: float = 0.98 - inset * 1.3
	pts.append(Vector2(0.5, inset * 1.1 + 0.02))
	for i: int in range(0, steps + 1):
		var t: float = float(i) / steps
		pts.append(Vector2(lerpf(right, 0.5, pow(t, 2.2)), lerpf(top_y, bottom, t)))
	for i: int in range(steps - 1, -1, -1):
		var t: float = float(i) / steps
		pts.append(Vector2(lerpf(left, 0.5, pow(t, 2.2)), lerpf(top_y, bottom, t)))
	return pts


func _scaled(pts: PackedVector2Array, rect: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(rect.position + p * rect.size)
	return out


func _gradient_colors(pts: PackedVector2Array, rect: Rect2, top: Color, bottom: Color) -> PackedColorArray:
	var cols := PackedColorArray()
	for p: Vector2 in pts:
		var t: float = clampf((p.y - rect.position.y) / maxf(rect.size.y, 1.0), 0.0, 1.0)
		cols.append(top.lerp(bottom, t))
	return cols


func _star(center: Vector2, r_out: float, r_in: float, rot: float = -PI / 2.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i: int in 10:
		var r: float = r_out if i % 2 == 0 else r_in
		var a: float = rot + float(i) * PI / 5.0
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	return pts


func _pentagon(center: Vector2, r: float, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i: int in 5:
		pts.append(center + Vector2.from_angle(rot + float(i) * TAU / 5.0) * r)
	return pts


func _draw() -> void:
	var side: float = minf(size.x, size.y / 1.1)
	var rect := Rect2(Vector2((size.x - side) * 0.5, (size.y - side * 1.1) * 0.5), Vector2(side, side * 1.1))
	# Sombra
	var shadow: PackedVector2Array = _scaled(_shield_points(0.0), Rect2(rect.position + Vector2(0, side * 0.03), rect.size))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.35))
	# Borda dourada + interior verde
	var outer: PackedVector2Array = _scaled(_shield_points(0.0), rect)
	draw_polygon(outer, _gradient_colors(outer, rect, gold_top, gold_bottom))
	var inner: PackedVector2Array = _scaled(_shield_points(0.045), rect)
	draw_polygon(inner, _gradient_colors(inner, rect, shield_top, shield_bottom))
	# Estrela
	var star_c: Vector2 = rect.position + Vector2(0.5, 0.25) * rect.size
	draw_colored_polygon(_star(star_c + Vector2(0, side * 0.01), side * 0.13, side * 0.055), Color(0, 0, 0, 0.3))
	var star: PackedVector2Array = _star(star_c, side * 0.13, side * 0.055)
	draw_polygon(star, _gradient_colors(star, Rect2(star_c - Vector2.ONE * side * 0.13, Vector2.ONE * side * 0.26), gold_top, gold_bottom))
	# Bola
	var ball_c: Vector2 = rect.position + Vector2(0.5, 0.6) * rect.size
	var br: float = side * 0.19
	draw_circle(ball_c, br + side * 0.012, Color("#0b2716"))
	draw_circle(ball_c, br, Color.WHITE)
	var dark := Color("#0b2716")
	var circle := PackedVector2Array()
	for i: int in 40:
		circle.append(ball_c + Vector2.from_angle(TAU * i / 40.0) * br)
	# Pentágono central
	draw_colored_polygon(_pentagon(ball_c, br * 0.3, ball_rotation - PI / 2.0), dark)
	for i: int in 5:
		var a: float = ball_rotation - PI / 2.0 + float(i) * TAU / 5.0
		var dir := Vector2.from_angle(a)
		# Costura do vértice central até o pentágono da borda
		draw_line(ball_c + dir * br * 0.3, ball_c + dir * br * 0.72, dark, maxf(side * 0.014, 1.5), true)
		# Pentágonos da borda (recortados pelo círculo da bola)
		var outer_c: Vector2 = ball_c + dir * br * 0.98
		var piece: PackedVector2Array = _pentagon(outer_c, br * 0.27, a + PI / 5.0)
		for clipped: PackedVector2Array in Geometry2D.intersect_polygons(piece, circle):
			draw_colored_polygon(clipped, dark)
	draw_arc(ball_c, br, 0.0, TAU, 48, dark, maxf(side * 0.012, 1.0), true)
