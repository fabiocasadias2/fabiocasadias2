class_name UIIcon
extends Control
## Ícones vetoriais PRÓPRIOS desenhados em código (sem fontes/ícones de terceiros). Escalam sem perder nitidez.
##   var i := UIIcon.make("trophy", 40)      # ou UIIcon.new(); i.icon = "gear"
## Ícones: home, gear, trophy, back, left, right, up, down, play, pause, ball, shirt, whistle, person, team, globe,
## calendar, chart, check, close, star, camera, gamepad, touch, volume, language, monitor, info, swap, bolt, shield,
## handshake, stopwatch, flag, lock, edit, reset, list, field, message, money, news

const NAMES: Array[String] = ["home", "gear", "trophy", "back", "left", "right", "up", "down", "play", "pause", "ball",
	"shirt", "whistle", "person", "team", "globe", "calendar", "chart", "check", "close", "star", "camera", "gamepad",
	"touch", "volume", "language", "monitor", "info", "swap", "bolt", "shield", "handshake", "stopwatch", "flag", "lock",
	"edit", "reset", "list", "field", "message", "money", "news"]

@export var icon: String = "home":
	set(v):
		icon = v
		queue_redraw()
@export var color: Color = Color.WHITE:
	set(v):
		color = v
		queue_redraw()
@export var line_width: float = 0.09   # fração do tamanho


static func make(name_: String, size: float = 32.0, c: Color = Color.WHITE) -> UIIcon:
	var i := UIIcon.new()
	i.icon = name_
	i.color = c
	i.custom_minimum_size = Vector2(size, size)
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i


func _draw() -> void:
	var s: float = minf(size.x, size.y)
	var o: Vector2 = (size - Vector2(s, s)) * 0.5
	UIIcon.draw_icon(self, icon, Rect2(o, Vector2(s, s)), color, line_width)


## Desenha um ícone em qualquer CanvasItem (usado também por botões e HUD).
static func draw_icon(ci, name_: String, r: Rect2, c: Color, lw_frac: float = 0.09) -> void:
	var s: float = r.size.x
	var lw: float = maxf(1.5, s * lw_frac)
	var p := func(x: float, y: float) -> Vector2: return r.position + Vector2(x, y) * s
	match name_:
		"home":
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.5, 0.1), p.call(0.92, 0.48), p.call(0.8, 0.48),
				p.call(0.8, 0.9), p.call(0.6, 0.9), p.call(0.6, 0.65), p.call(0.4, 0.65), p.call(0.4, 0.9),
				p.call(0.2, 0.9), p.call(0.2, 0.48), p.call(0.08, 0.48)]), c)
		"gear":
			var pts := PackedVector2Array()
			for i: int in 32:
				var a: float = TAU * float(i) / 32.0
				var rr: float = 0.46 if (i % 4) < 2 else 0.34
				pts.append(p.call(0.5 + cos(a) * rr, 0.5 + sin(a) * rr))
			ci.draw_colored_polygon(pts, c)
			ci.draw_arc(p.call(0.5, 0.5), s * 0.12, 0, TAU, 20, Color(0.08, 0.09, 0.2), s * 0.1, true)
		"trophy":
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.25, 0.12), p.call(0.75, 0.12), p.call(0.72, 0.42),
				p.call(0.6, 0.56), p.call(0.4, 0.56), p.call(0.28, 0.42)]), c)
			ci.draw_arc(p.call(0.24, 0.3), s * 0.12, PI * 0.5, PI * 1.5, 12, c, lw * 0.8, true)
			ci.draw_arc(p.call(0.76, 0.3), s * 0.12, -PI * 0.5, PI * 0.5, 12, c, lw * 0.8, true)
			ci.draw_rect(Rect2(p.call(0.45, 0.55), Vector2(0.1, 0.18) * s), c)
			ci.draw_rect(Rect2(p.call(0.3, 0.73), Vector2(0.4, 0.13) * s), c)
		"back", "left":
			ci.draw_polyline(PackedVector2Array([p.call(0.64, 0.15), p.call(0.3, 0.5), p.call(0.64, 0.85)]), c, lw * 1.4, true)
		"right":
			ci.draw_polyline(PackedVector2Array([p.call(0.36, 0.15), p.call(0.7, 0.5), p.call(0.36, 0.85)]), c, lw * 1.4, true)
		"up":
			ci.draw_polyline(PackedVector2Array([p.call(0.15, 0.66), p.call(0.5, 0.3), p.call(0.85, 0.66)]), c, lw * 1.4, true)
		"down":
			ci.draw_polyline(PackedVector2Array([p.call(0.15, 0.34), p.call(0.5, 0.7), p.call(0.85, 0.34)]), c, lw * 1.4, true)
		"play":
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.28, 0.15), p.call(0.85, 0.5), p.call(0.28, 0.85)]), c)
		"pause":
			ci.draw_rect(Rect2(p.call(0.25, 0.18), Vector2(0.17, 0.64) * s), c)
			ci.draw_rect(Rect2(p.call(0.58, 0.18), Vector2(0.17, 0.64) * s), c)
		"ball":
			ci.draw_arc(p.call(0.5, 0.5), s * 0.4, 0, TAU, 32, c, lw, true)
			var pent := PackedVector2Array()
			for i: int in 5:
				var a: float = -PI * 0.5 + TAU * float(i) / 5.0
				pent.append(p.call(0.5 + cos(a) * 0.14, 0.5 + sin(a) * 0.14))
			ci.draw_colored_polygon(pent, c)
			for i: int in 5:
				var a2: float = -PI * 0.5 + TAU * float(i) / 5.0
				ci.draw_line(p.call(0.5 + cos(a2) * 0.14, 0.5 + sin(a2) * 0.14), p.call(0.5 + cos(a2) * 0.38, 0.5 + sin(a2) * 0.38), c, lw * 0.8, true)
		"shirt":
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.36, 0.12), p.call(0.5, 0.2), p.call(0.64, 0.12),
				p.call(0.92, 0.3), p.call(0.8, 0.46), p.call(0.72, 0.4), p.call(0.72, 0.9), p.call(0.28, 0.9),
				p.call(0.28, 0.4), p.call(0.2, 0.46), p.call(0.08, 0.3)]), c)
		"whistle":
			ci.draw_circle(p.call(0.42, 0.6), s * 0.25, c)
			ci.draw_rect(Rect2(p.call(0.42, 0.35), Vector2(0.48, 0.18) * s), c)
			ci.draw_circle(p.call(0.42, 0.6), s * 0.08, Color(0.08, 0.09, 0.2))
		"person":
			ci.draw_circle(p.call(0.5, 0.28), s * 0.16, c)
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.2, 0.9), p.call(0.26, 0.6), p.call(0.4, 0.5),
				p.call(0.6, 0.5), p.call(0.74, 0.6), p.call(0.8, 0.9)]), c)
		"team":
			for dx: float in [-0.2, 0.2]:
				ci.draw_circle(p.call(0.5 + dx, 0.32), s * 0.11, Color(c, 0.7))
				ci.draw_colored_polygon(PackedVector2Array([p.call(0.3 + dx, 0.82), p.call(0.36 + dx, 0.56),
					p.call(0.64 + dx, 0.56), p.call(0.7 + dx, 0.82)]), Color(c, 0.7))
			ci.draw_circle(p.call(0.5, 0.36), s * 0.14, c)
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.24, 0.92), p.call(0.3, 0.62), p.call(0.7, 0.62),
				p.call(0.76, 0.92)]), c)
		"globe":
			ci.draw_arc(p.call(0.5, 0.5), s * 0.4, 0, TAU, 32, c, lw, true)
			ci.draw_line(p.call(0.1, 0.5), p.call(0.9, 0.5), c, lw * 0.7, true)
			ci.draw_line(p.call(0.5, 0.1), p.call(0.5, 0.9), c, lw * 0.7, true)
			ci.draw_arc(p.call(0.5, 0.5), s * 0.2, -PI * 0.5, PI * 0.5, 16, c, lw * 0.7, true)
			ci.draw_arc(p.call(0.5, 0.5), s * 0.2, PI * 0.5, PI * 1.5, 16, c, lw * 0.7, true)
		"calendar":
			ci.draw_rect(Rect2(p.call(0.12, 0.2), Vector2(0.76, 0.68) * s), c, false, lw)
			ci.draw_rect(Rect2(p.call(0.12, 0.2), Vector2(0.76, 0.18) * s), c)
			for i: int in 3:
				for j: int in 2:
					ci.draw_rect(Rect2(p.call(0.22 + i * 0.2, 0.48 + j * 0.18), Vector2(0.12, 0.1) * s), c)
		"chart":
			for i: int in 4:
				var hgt: float = [0.3, 0.55, 0.42, 0.72][i]
				ci.draw_rect(Rect2(p.call(0.14 + i * 0.19, 0.88 - hgt), Vector2(0.13, hgt) * s), c)
		"check":
			ci.draw_polyline(PackedVector2Array([p.call(0.15, 0.52), p.call(0.4, 0.76), p.call(0.86, 0.26)]), c, lw * 1.5, true)
		"close":
			ci.draw_line(p.call(0.2, 0.2), p.call(0.8, 0.8), c, lw * 1.4, true)
			ci.draw_line(p.call(0.8, 0.2), p.call(0.2, 0.8), c, lw * 1.4, true)
		"star":
			var st := PackedVector2Array()
			for i: int in 10:
				var a: float = -PI * 0.5 + TAU * float(i) / 10.0
				var rr: float = 0.45 if i % 2 == 0 else 0.19
				st.append(p.call(0.5 + cos(a) * rr, 0.53 + sin(a) * rr))
			ci.draw_colored_polygon(st, c)
		"camera":
			ci.draw_rect(Rect2(p.call(0.08, 0.3), Vector2(0.84, 0.55) * s), c)
			ci.draw_rect(Rect2(p.call(0.32, 0.18), Vector2(0.3, 0.14) * s), c)
			ci.draw_circle(p.call(0.5, 0.57), s * 0.17, Color(0.08, 0.09, 0.2))
			ci.draw_circle(p.call(0.5, 0.57), s * 0.1, c)
		"gamepad":
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.2, 0.3), p.call(0.8, 0.3), p.call(0.95, 0.72),
				p.call(0.82, 0.82), p.call(0.66, 0.66), p.call(0.34, 0.66), p.call(0.18, 0.82), p.call(0.05, 0.72)]), c)
			var dk := Color(0.08, 0.09, 0.2)
			ci.draw_rect(Rect2(p.call(0.22, 0.44), Vector2(0.16, 0.05) * s), dk)
			ci.draw_rect(Rect2(p.call(0.275, 0.385), Vector2(0.05, 0.16) * s), dk)
			ci.draw_circle(p.call(0.7, 0.42), s * 0.04, dk)
			ci.draw_circle(p.call(0.78, 0.5), s * 0.04, dk)
		"touch":
			ci.draw_arc(p.call(0.45, 0.3), s * 0.16, PI, TAU, 14, c, lw * 0.7, true)
			ci.draw_rect(Rect2(p.call(0.39, 0.28), Vector2(0.12, 0.42) * s), c)
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.36, 0.55), p.call(0.78, 0.5), p.call(0.8, 0.9),
				p.call(0.42, 0.92), p.call(0.28, 0.66)]), c)
		"volume":
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.1, 0.38), p.call(0.28, 0.38), p.call(0.52, 0.16),
				p.call(0.52, 0.84), p.call(0.28, 0.62), p.call(0.1, 0.62)]), c)
			ci.draw_arc(p.call(0.52, 0.5), s * 0.18, -0.8, 0.8, 10, c, lw * 0.8, true)
			ci.draw_arc(p.call(0.52, 0.5), s * 0.33, -0.8, 0.8, 12, c, lw * 0.8, true)
		"language", "message":
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.1, 0.18), p.call(0.9, 0.18), p.call(0.9, 0.68),
				p.call(0.5, 0.68), p.call(0.28, 0.88), p.call(0.3, 0.68), p.call(0.1, 0.68)]), c)
			var dk2 := Color(0.08, 0.09, 0.2)
			if name_ == "message":
				for i: int in 3:
					ci.draw_circle(p.call(0.3 + i * 0.2, 0.43), s * 0.05, dk2)
			else:
				ci.draw_line(p.call(0.25, 0.35), p.call(0.75, 0.35), dk2, lw * 0.7)
				ci.draw_line(p.call(0.25, 0.52), p.call(0.6, 0.52), dk2, lw * 0.7)
		"monitor":
			ci.draw_rect(Rect2(p.call(0.08, 0.16), Vector2(0.84, 0.54) * s), c, false, lw)
			ci.draw_rect(Rect2(p.call(0.44, 0.7), Vector2(0.12, 0.12) * s), c)
			ci.draw_rect(Rect2(p.call(0.28, 0.82), Vector2(0.44, 0.07) * s), c)
		"info":
			ci.draw_arc(p.call(0.5, 0.5), s * 0.42, 0, TAU, 32, c, lw, true)
			ci.draw_circle(p.call(0.5, 0.3), s * 0.06, c)
			ci.draw_rect(Rect2(p.call(0.45, 0.42), Vector2(0.1, 0.34) * s), c)
		"swap":
			ci.draw_polyline(PackedVector2Array([p.call(0.15, 0.36), p.call(0.82, 0.36), p.call(0.66, 0.2)]), c, lw * 1.2, true)
			ci.draw_polyline(PackedVector2Array([p.call(0.85, 0.64), p.call(0.18, 0.64), p.call(0.34, 0.8)]), c, lw * 1.2, true)
		"bolt":
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.58, 0.06), p.call(0.2, 0.56), p.call(0.46, 0.56),
				p.call(0.38, 0.94), p.call(0.8, 0.4), p.call(0.54, 0.4)]), c)
		"shield":
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.5, 0.06), p.call(0.88, 0.2), p.call(0.84, 0.56),
				p.call(0.5, 0.94), p.call(0.16, 0.56), p.call(0.12, 0.2)]), c)
		"handshake":
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.05, 0.4), p.call(0.3, 0.3), p.call(0.55, 0.42),
				p.call(0.42, 0.52), p.call(0.6, 0.66), p.call(0.45, 0.76), p.call(0.15, 0.6)]), c)
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.95, 0.4), p.call(0.7, 0.3), p.call(0.45, 0.4),
				p.call(0.66, 0.56), p.call(0.72, 0.7), p.call(0.85, 0.6)]), Color(c, 0.75))
		"stopwatch":
			ci.draw_arc(p.call(0.5, 0.56), s * 0.36, 0, TAU, 32, c, lw, true)
			ci.draw_rect(Rect2(p.call(0.42, 0.06), Vector2(0.16, 0.1) * s), c)
			ci.draw_line(p.call(0.5, 0.56), p.call(0.5, 0.34), c, lw, true)
			ci.draw_line(p.call(0.5, 0.56), p.call(0.66, 0.62), c, lw, true)
		"flag":
			ci.draw_rect(Rect2(p.call(0.18, 0.1), Vector2(0.07, 0.82) * s), c)
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.25, 0.12), p.call(0.85, 0.24), p.call(0.25, 0.48)]), c)
		"lock":
			ci.draw_arc(p.call(0.5, 0.42), s * 0.2, PI, TAU, 14, c, lw, true)
			ci.draw_rect(Rect2(p.call(0.2, 0.42), Vector2(0.6, 0.46) * s), c)
		"edit":
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.66, 0.1), p.call(0.9, 0.34), p.call(0.36, 0.88),
				p.call(0.1, 0.9), p.call(0.12, 0.64)]), c)
		"reset":
			ci.draw_arc(p.call(0.5, 0.52), s * 0.32, -PI * 0.35, PI * 1.45, 24, c, lw * 1.2, true)
			ci.draw_colored_polygon(PackedVector2Array([p.call(0.62, 0.08), p.call(0.86, 0.26), p.call(0.58, 0.36)]), c)
		"list":
			for i: int in 3:
				ci.draw_circle(p.call(0.16, 0.25 + i * 0.25), s * 0.06, c)
				ci.draw_rect(Rect2(p.call(0.3, 0.21 + i * 0.25), Vector2(0.58, 0.08) * s), c)
		"field":
			ci.draw_rect(Rect2(p.call(0.08, 0.18), Vector2(0.84, 0.64) * s), c, false, lw * 0.8)
			ci.draw_line(p.call(0.5, 0.18), p.call(0.5, 0.82), c, lw * 0.7)
			ci.draw_arc(p.call(0.5, 0.5), s * 0.12, 0, TAU, 20, c, lw * 0.7, true)
		"money":
			ci.draw_arc(p.call(0.5, 0.5), s * 0.4, 0, TAU, 32, c, lw, true)
			ci.draw_rect(Rect2(p.call(0.46, 0.2), Vector2(0.08, 0.6) * s), c)
			ci.draw_arc(p.call(0.5, 0.4), s * 0.13, PI * 0.15, PI * 1.5, 12, c, lw, true)
			ci.draw_arc(p.call(0.5, 0.6), s * 0.13, PI * 1.15, PI * 2.5, 12, c, lw, true)
		"news":
			ci.draw_rect(Rect2(p.call(0.1, 0.16), Vector2(0.8, 0.68) * s), c, false, lw)
			ci.draw_rect(Rect2(p.call(0.2, 0.26), Vector2(0.28, 0.24) * s), c)
			for i: int in 3:
				ci.draw_rect(Rect2(p.call(0.56, 0.27 + i * 0.1), Vector2(0.24, 0.05) * s), c)
			ci.draw_rect(Rect2(p.call(0.2, 0.6), Vector2(0.6, 0.05) * s), c)
			ci.draw_rect(Rect2(p.call(0.2, 0.7), Vector2(0.6, 0.05) * s), c)
		_:
			ci.draw_circle(r.get_center(), s * 0.3, c)
