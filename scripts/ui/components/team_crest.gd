class_name TeamCrest
extends Control
## Escudo genérico de time desenhado em vetor (sem marcas reais): forma de escudo com as cores do clube, padrão
## (liso/listras/faixa) e a sigla. Usado no menu (Momentos), Partida Rápida, placar, tabelas e cartões.
##   var c := TeamCrest.new(); c.set_team("BRA_RNC")     ou   c.set_colors(Color.RED, Color.BLACK, "RNC")

var primary: Color = UITheme.BLUE
var secondary: Color = UITheme.WHITE
var accent: Color = UITheme.NAVY
var short: String = ""
var pattern: String = "liso"
var show_text: bool = true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(64, 72)


func set_team(team_id: String, away: bool = false) -> TeamCrest:
	var t: Dictionary = GameData.get_team(team_id)
	if t.is_empty():
		set_colors(UITheme.DARK_2, UITheme.WHITE, "?")
		return self
	var c: Dictionary = t.get(("away_colors" if away else "colors"), t.get("colors", {}))
	primary = JsonUtil.color(c.get("primary", ""), UITheme.BLUE)
	secondary = JsonUtil.color(c.get("secondary", ""), UITheme.WHITE)
	accent = JsonUtil.color(c.get("accent", ""), UITheme.NAVY)
	short = str(t.get("short", str(t.get("name", "?")).substr(0, 3))).to_upper()
	pattern = str(t.get("kit_pattern", "liso"))
	queue_redraw()
	return self


func set_colors(p: Color, s: Color, p_short: String, p_pattern: String = "liso") -> TeamCrest:
	primary = p
	secondary = s
	accent = s.darkened(0.5)
	short = p_short
	pattern = p_pattern
	queue_redraw()
	return self


func _shield(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var x0: float = r.position.x
	var y0: float = r.position.y
	var w: float = r.size.x
	var h: float = r.size.y
	pts.append(Vector2(x0, y0 + h * 0.08))
	pts.append(Vector2(x0 + w * 0.5, y0))
	pts.append(Vector2(x0 + w, y0 + h * 0.08))
	pts.append(Vector2(x0 + w, y0 + h * 0.5))
	for i: int in range(1, 9):
		var t: float = float(i) / 9.0
		pts.append(Vector2(x0 + w - w * 0.5 * t, y0 + h * 0.5 + h * 0.5 * sin(t * PI * 0.5)))
	pts.append(Vector2(x0 + w * 0.5, y0 + h))
	for i: int in range(1, 9):
		var t: float = 1.0 - float(i) / 9.0
		pts.append(Vector2(x0 + w * 0.5 * t, y0 + h * 0.5 + h * 0.5 * sin(t * PI * 0.5)))
	pts.append(Vector2(x0, y0 + h * 0.5))
	return pts


func _draw() -> void:
	var s: float = minf(size.x, size.y / 1.12)
	var r := Rect2(Vector2((size.x - s) * 0.5, (size.y - s * 1.12) * 0.5), Vector2(s, s * 1.12))
	var outer: PackedVector2Array = _shield(r)
	draw_colored_polygon(outer, Color.WHITE)
	var inner_r: Rect2 = r.grow(-s * 0.07)
	var inner: PackedVector2Array = _shield(inner_r)
	draw_colored_polygon(inner, primary)
	# padrão recortado pelo escudo (aproximação: faixas dentro do retângulo interno, depois borda)
	var ix: float = inner_r.position.x
	var iw: float = inner_r.size.x
	var iy: float = inner_r.position.y
	var ih: float = inner_r.size.y
	if pattern.begins_with("listras_verticais"):
		for k: int in [1, 3]:
			_clip_fill(inner, Rect2(ix + iw * k / 5.0, iy, iw / 5.0, ih), secondary)
	elif pattern.begins_with("listras_horizontais") or pattern == "aros":
		_clip_fill(inner, Rect2(ix, iy + ih * 0.32, iw, ih * 0.18), secondary)
	elif pattern == "meio_a_meio":
		_clip_fill(inner, Rect2(ix + iw * 0.5, iy, iw * 0.5, ih), secondary)
	elif pattern.begins_with("faixa"):
		var band := PackedVector2Array([Vector2(ix, iy + ih * 0.05), Vector2(ix + iw * 0.2, iy), Vector2(ix + iw, iy + ih * 0.7),
			Vector2(ix + iw * 0.8, iy + ih * 0.85)])
		for poly: PackedVector2Array in Geometry2D.intersect_polygons(inner, band):
			draw_colored_polygon(poly, secondary)
	else:
		_clip_fill(inner, Rect2(ix, iy, iw, ih * 0.26), secondary)
	draw_polyline(outer + PackedVector2Array([outer[0]]), Color(0, 0, 0, 0.35), maxf(1.0, s * 0.02), true)
	if show_text and short != "":
		var f: Font = UITheme.font_title()
		var fs: int = int(maxf(8.0, s * (0.3 if short.length() <= 3 else 0.24)))
		var tw: float = f.get_string_size(short, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2(r.position.x + (r.size.x - tw) * 0.5, r.position.y + r.size.y * 0.6)
		draw_string_outline(f, pos, short, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, fs / 5), Color(0, 0, 0, 0.75))
		draw_string(f, pos, short, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


func _clip_fill(shape: PackedVector2Array, rect: Rect2, c: Color) -> void:
	var rp := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y)])
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(shape, rp):
		draw_colored_polygon(poly, c)
