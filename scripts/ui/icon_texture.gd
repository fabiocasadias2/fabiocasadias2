class_name IconTexture
extends Texture2D
## Textura VETORIAL de um ícone de `UIIcon` (desenha direto no CanvasItem pelo RenderingServer, sem imagem).
## Serve para `Button.icon`, `TextureRect` etc. Nítida em qualquer escala e sem custo de memória de textura.
##   var t := IconTexture.create("gear", 32)

var icon: String = "home"
var px: int = 32
var color: Color = Color.WHITE


static func create(icon_name: String, size_px: int = 32, c: Color = Color.WHITE) -> IconTexture:
	var t := IconTexture.new()
	t.icon = icon_name
	t.px = size_px
	t.color = c
	return t


func _get_width() -> int:
	return px


func _get_height() -> int:
	return px


func _has_alpha() -> bool:
	return true


func _is_pixel_opaque(_x: int, _y: int) -> bool:
	return true


func _draw(to_canvas_item: RID, pos: Vector2, modulate: Color, _transpose: bool) -> void:
	_paint(to_canvas_item, Rect2(pos, Vector2(px, px)), modulate)


func _draw_rect(to_canvas_item: RID, rect: Rect2, _tile: bool, modulate: Color, _transpose: bool) -> void:
	_paint(to_canvas_item, rect, modulate)


func _draw_rect_region(to_canvas_item: RID, rect: Rect2, _src_rect: Rect2, modulate: Color, _transpose: bool,
		_clip_uv: bool) -> void:
	_paint(to_canvas_item, rect, modulate)


func _paint(rid: RID, rect: Rect2, modulate: Color) -> void:
	var s: float = minf(rect.size.x, rect.size.y)
	var r := Rect2(rect.position + (rect.size - Vector2(s, s)) * 0.5, Vector2(s, s))
	UIIcon.draw_icon(RidCanvas.new(rid), icon, r, color * modulate)


## Adaptador com a mesma API de desenho de CanvasItem usada por UIIcon.draw_icon, gravando num RID.
class RidCanvas:
	extends RefCounted
	var rid: RID

	func _init(r: RID) -> void:
		rid = r

	func draw_colored_polygon(pts: PackedVector2Array, c: Color) -> void:
		RenderingServer.canvas_item_add_polygon(rid, pts, PackedColorArray([c]))

	func draw_rect(r: Rect2, c: Color, filled: bool = true, width: float = -1.0) -> void:
		if filled:
			RenderingServer.canvas_item_add_rect(rid, r, c)
		else:
			var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end,
				Vector2(r.position.x, r.end.y), r.position])
			RenderingServer.canvas_item_add_polyline(rid, pts, PackedColorArray([c]), width, true)

	func draw_circle(p: Vector2, radius: float, c: Color) -> void:
		RenderingServer.canvas_item_add_circle(rid, p, radius, c, true)

	func draw_line(a: Vector2, b: Vector2, c: Color, width: float = -1.0, aa: bool = false) -> void:
		RenderingServer.canvas_item_add_line(rid, a, b, c, width, aa)

	func draw_polyline(pts: PackedVector2Array, c: Color, width: float = -1.0, aa: bool = false) -> void:
		RenderingServer.canvas_item_add_polyline(rid, pts, PackedColorArray([c]), width, aa)

	func draw_arc(center: Vector2, radius: float, a0: float, a1: float, n: int, c: Color, width: float = -1.0,
			aa: bool = false) -> void:
		var pts := PackedVector2Array()
		for i: int in n + 1:
			var a: float = lerpf(a0, a1, float(i) / float(n))
			pts.append(center + Vector2(cos(a), sin(a)) * radius)
		RenderingServer.canvas_item_add_polyline(rid, pts, PackedColorArray([c]), width, aa)
