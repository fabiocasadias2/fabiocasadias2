class_name FlagChip
extends Control
## Bandeira genérica do país (faixas com as cores de countries.json → flag_colors), sem desenhos oficiais.

var colors: PackedColorArray = PackedColorArray([Color.GRAY])
var vertical: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(36, 24)


func set_country(country_id: String) -> FlagChip:
	var c: Dictionary = GameData.get_country(country_id)
	colors = PackedColorArray()
	for h: Variant in c.get("flag_colors", ["#888888"]):
		colors.append(UIKit.color(h))
	vertical = int(country_id.hash()) % 2 == 0
	queue_redraw()
	return self


func _draw() -> void:
	var n: int = maxi(colors.size(), 1)
	for i: int in n:
		var r: Rect2 = Rect2(Vector2(size.x * i / n, 0), Vector2(size.x / n, size.y)) if vertical else \
			Rect2(Vector2(0, size.y * i / n), Vector2(size.x, size.y / n))
		draw_rect(r, colors[i])
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.8), false, 1.5)
