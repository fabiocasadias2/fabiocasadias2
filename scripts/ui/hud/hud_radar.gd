class_name HUDRadar
extends Control
## Radar/minimapa do campo: jogadores (cores dos times), jogador controlado destacado e bola. Redesenha a ~10 Hz.

var engine: MatchEngine
var home_c: Color = Color.RED
var away_c: Color = Color.BLUE
var _acc: float = 0.0


func setup(e: MatchEngine) -> void:
	engine = e
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(210, 136)
	home_c = UIKit.color(e.kit_for("home", {}, false).get("primary", "#ff0000"))
	away_c = UIKit.color(e.kit_for("away", {}, false).get("primary", "#0000ff"))
	if absf(home_c.v - away_c.v) < 0.1 and home_c.is_equal_approx(away_c):
		away_c = Color.WHITE


func _process(delta: float) -> void:
	_acc += delta
	if _acc >= 0.1:
		_acc = 0.0
		queue_redraw()


func _to_map(p: Vector3, r: Rect2) -> Vector2:
	return r.position + Vector2((p.x / Consts.PITCH_LENGTH + 0.5) * r.size.x, (p.z / Consts.PITCH_WIDTH + 0.5) * r.size.y)


func _draw() -> void:
	if engine == null:
		return
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.05, 0.2, 0.1, 0.55))
	var lc := Color(1, 1, 1, 0.45)
	draw_rect(r, lc, false, 1.5)
	draw_line(Vector2(r.size.x * 0.5, 0), Vector2(r.size.x * 0.5, r.size.y), lc, 1.0)
	draw_arc(r.size * 0.5, r.size.y * 0.13, 0, TAU, 24, lc, 1.0)
	var bw: float = r.size.x * 16.5 / Consts.PITCH_LENGTH
	var bh: float = r.size.y * 40.3 / Consts.PITCH_WIDTH
	draw_rect(Rect2(Vector2(0, (r.size.y - bh) * 0.5), Vector2(bw, bh)), lc, false, 1.0)
	draw_rect(Rect2(Vector2(r.size.x - bw, (r.size.y - bh) * 0.5), Vector2(bw, bh)), lc, false, 1.0)
	var act: Footballer = engine.human.active if engine.human else null
	for fb: Footballer in engine.all_players:
		if not is_instance_valid(fb) or fb.sent_off:
			continue
		var p: Vector2 = _to_map(fb.global_position, r)
		var c: Color = home_c if fb.side == "home" else away_c
		if fb == act:
			draw_circle(p, 6.0, Color.WHITE)
			draw_circle(p, 4.2, c)
		else:
			draw_circle(p, 3.6, Color(0, 0, 0, 0.6))
			draw_circle(p, 2.8, c)
	if engine.ball and is_instance_valid(engine.ball):
		draw_circle(_to_map(engine.ball.global_position, r), 2.6, Color(1, 1, 0.6))
