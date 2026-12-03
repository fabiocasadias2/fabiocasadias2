class_name RadarChart
extends Control
## Gráfico de radar de atributos (tela_6): polígono de N eixos (ex.: CHU, VEL, PAS, DRI, DEF, FÍS) com grade,
## rótulos e valores 0..max. Opcional: segunda série (comparação / potencial) em contorno.
##   var r := RadarChart.new(); r.set_values(["CHU","VEL","PAS","DRI","DEF","FÍS"], [66,63,64,71,38,55])

var labels: Array = []
var values: Array = []
var compare: Array = []
var max_value: float = 100.0
var fill_color: Color = Color("#3d8bff")
var compare_color: Color = UITheme.GOLD
var show_numbers: bool = true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(300, 280)


func set_values(p_labels: Array, p_values: Array, p_compare: Array = [], p_max: float = 100.0) -> RadarChart:
	labels = p_labels
	values = p_values
	compare = p_compare
	max_value = p_max
	queue_redraw()
	return self


func _pt(i: int, n: int, k: float, c: Vector2, r: float) -> Vector2:
	var ang: float = -PI * 0.5 + TAU * float(i) / float(n)
	return c + Vector2.from_angle(ang) * r * k


func _draw() -> void:
	var n: int = labels.size()
	if n < 3:
		return
	var font: Font = UITheme.font_bold()
	var fs: int = 17
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.5 - fs * 2.2
	# fundo + grade
	var outer := PackedVector2Array()
	for i: int in n:
		outer.append(_pt(i, n, 1.0, c, r))
	draw_colored_polygon(outer, Color(0.02, 0.03, 0.1, 0.75))
	for ring: float in [0.25, 0.5, 0.75, 1.0]:
		var pts := PackedVector2Array()
		for i: int in n + 1:
			pts.append(_pt(i % n, n, ring, c, r))
		draw_polyline(pts, Color(1, 1, 1, 0.14 if ring < 1.0 else 0.3), 1.5, true)
	for i: int in n:
		draw_line(c, _pt(i, n, 1.0, c, r), Color(1, 1, 1, 0.14), 1.0, true)
	# séries
	if compare.size() == n:
		var cp := PackedVector2Array()
		for i: int in n + 1:
			cp.append(_pt(i % n, n, clampf(float(compare[i % n]) / max_value, 0.02, 1.0), c, r))
		draw_polyline(cp, compare_color, 2.0, true)
	if values.size() == n:
		var vp := PackedVector2Array()
		for i: int in n:
			vp.append(_pt(i, n, clampf(float(values[i]) / max_value, 0.02, 1.0), c, r))
		draw_colored_polygon(vp, Color(fill_color, 0.85))
		vp.append(vp[0])
		draw_polyline(vp, fill_color.lightened(0.4), 2.0, true)
	# rótulos
	for i: int in n:
		var p: Vector2 = _pt(i, n, 1.0, c, r + fs * 1.3)
		var t: String = UIKit.tr_ui(str(labels[i])).to_upper()
		if show_numbers and values.size() == n:
			t += " %d" % int(values[i])
		var w: float = font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, p + Vector2(-w * 0.5, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.WHITE)
