class_name TacticalBoard
extends Control
## Prancheta tática 2D arrastável (Modo Treinador): campo vertical (ataque para cima), fichas com número/nome,
## formações prontas. Toque/mouse arrastam; controle: LB/RB (ou ←/→ com A) escolhe a ficha, direcional move.
## Sinal token_moved(id, pos) com pos normalizada (0..1, x = largura, y = 0 no gol de ataque).
##   var b := TacticalBoard.new(); b.setup(jogadores)  # [{"id", "number", "name"}...] (11)
##   b.apply_formation("4-3-3"); b.get_positions() -> {id: Vector2}

signal token_moved(id: String, pos: Vector2)
signal token_selected(id: String)

const FORMATIONS: Dictionary = {
	"4-3-3": [[0.5, 0.92], [0.15, 0.72], [0.38, 0.76], [0.62, 0.76], [0.85, 0.72], [0.3, 0.52], [0.5, 0.58], [0.7, 0.52],
		[0.18, 0.26], [0.5, 0.2], [0.82, 0.26]],
	"4-4-2": [[0.5, 0.92], [0.15, 0.72], [0.38, 0.76], [0.62, 0.76], [0.85, 0.72], [0.15, 0.48], [0.38, 0.52], [0.62, 0.52],
		[0.85, 0.48], [0.38, 0.24], [0.62, 0.24]],
	"3-5-2": [[0.5, 0.92], [0.25, 0.75], [0.5, 0.78], [0.75, 0.75], [0.1, 0.48], [0.32, 0.54], [0.5, 0.46], [0.68, 0.54],
		[0.9, 0.48], [0.38, 0.22], [0.62, 0.22]],
	"4-2-3-1": [[0.5, 0.92], [0.15, 0.72], [0.38, 0.76], [0.62, 0.76], [0.85, 0.72], [0.38, 0.58], [0.62, 0.58], [0.18, 0.36],
		[0.5, 0.38], [0.82, 0.36], [0.5, 0.18]],
}

var tokens: Array[Dictionary] = []    # {id, number, name, pos: Vector2}
var selected: int = -1
var team_color: Color = UITheme.RED
var _drag: int = -1
var _drag_touch: int = -1


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(420, 560)
	focus_entered.connect(func() -> void:
		if selected < 0 and not tokens.is_empty():
			select(0))
	focus_exited.connect(queue_redraw)


func setup(players: Array, formation: String = "4-3-3") -> TacticalBoard:
	tokens.clear()
	for p: Variant in players:
		var d: Dictionary = p
		tokens.append({"id": str(d.get("id", str(tokens.size()))), "number": int(d.get("number", tokens.size() + 1)),
			"name": str(d.get("name", "")), "pos": Vector2(0.5, 0.5)})
	apply_formation(formation)
	return self


func apply_formation(f: String) -> void:
	var pts: Array = FORMATIONS.get(f, FORMATIONS["4-3-3"])
	for i: int in tokens.size():
		if i < pts.size():
			tokens[i]["pos"] = Vector2(float(pts[i][0]), float(pts[i][1]))
	queue_redraw()


func get_positions() -> Dictionary:
	var out: Dictionary = {}
	for t: Dictionary in tokens:
		out[t["id"]] = t["pos"]
	return out


func _field() -> Rect2:
	var m: float = 14.0
	var w: float = size.x - m * 2
	var h: float = size.y - m * 2
	# proporção de campo vertical (68 x 105)
	var ratio: float = 68.0 / 105.0
	if w / h > ratio:
		w = h * ratio
	else:
		h = w / ratio
	return Rect2(Vector2((size.x - w) * 0.5, (size.y - h) * 0.5), Vector2(w, h))


func _to_screen(p: Vector2) -> Vector2:
	var f: Rect2 = _field()
	return f.position + p * f.size


func _to_norm(s: Vector2) -> Vector2:
	var f: Rect2 = _field()
	return ((s - f.position) / f.size).clamp(Vector2(0.03, 0.03), Vector2(0.97, 0.97))


func token_at(s: Vector2) -> int:
	var best: int = -1
	var bd: float = 40.0
	for i: int in tokens.size():
		var d: float = _to_screen(tokens[i]["pos"]).distance_to(s)
		if d < bd:
			bd = d
			best = i
	return best


func select(i: int) -> void:
	selected = clampi(i, -1, tokens.size() - 1)
	if selected >= 0:
		token_selected.emit(str(tokens[selected]["id"]))
	queue_redraw()


func move_token(i: int, norm: Vector2) -> void:
	if i < 0 or i >= tokens.size():
		return
	tokens[i]["pos"] = norm.clamp(Vector2(0.03, 0.03), Vector2(0.97, 0.97))
	token_moved.emit(str(tokens[i]["id"]), tokens[i]["pos"])
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb: InputEventMouseButton = event
		if mb.pressed:
			_drag = token_at(mb.position)
			if _drag >= 0:
				select(_drag)
				grab_focus()
				accept_event()
		else:
			_drag = -1
	elif event is InputEventMouseMotion and _drag >= 0:
		move_token(_drag, _to_norm((event as InputEventMouseMotion).position))
		accept_event()
	elif event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		if t.pressed and _drag_touch < 0:
			var i: int = token_at(t.position)
			if i >= 0:
				_drag_touch = t.index
				_drag = i
				select(i)
				accept_event()
		elif not t.pressed and t.index == _drag_touch:
			_drag_touch = -1
			_drag = -1
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _drag_touch and _drag >= 0:
		move_token(_drag, _to_norm((event as InputEventScreenDrag).position))
		accept_event()
	elif has_focus():
		var st: int = UIKit.tab_step(event)
		if st != 0:
			select(posmod(selected + st, tokens.size()))
			accept_event()
			return
		var d := Vector2.ZERO
		if event.is_action_pressed("ui_left", true):
			d = Vector2(-0.025, 0)
		elif event.is_action_pressed("ui_right", true):
			d = Vector2(0.025, 0)
		elif event.is_action_pressed("ui_up", true):
			d = Vector2(0, -0.025)
		elif event.is_action_pressed("ui_down", true):
			d = Vector2(0, 0.025)
		if d != Vector2.ZERO and selected >= 0:
			move_token(selected, tokens[selected]["pos"] + d)
			accept_event()


func _draw() -> void:
	var f: Rect2 = _field()
	# gramado com faixas
	for i: int in 10:
		var r := Rect2(f.position + Vector2(0, f.size.y * i / 10.0), Vector2(f.size.x, f.size.y / 10.0))
		draw_rect(r, Color("#1f7a3a") if i % 2 == 0 else Color("#23853f"))
	var lc := Color(1, 1, 1, 0.75)
	draw_rect(f, lc, false, 2.0)
	draw_line(f.position + Vector2(0, f.size.y * 0.5), f.position + Vector2(f.size.x, f.size.y * 0.5), lc, 2.0)
	draw_arc(f.get_center(), f.size.x * 9.15 / 68.0, 0, TAU, 40, lc, 2.0, true)
	var bw: float = f.size.x * 40.3 / 68.0
	var bh: float = f.size.y * 16.5 / 105.0
	draw_rect(Rect2(Vector2(f.get_center().x - bw * 0.5, f.position.y), Vector2(bw, bh)), lc, false, 2.0)
	draw_rect(Rect2(Vector2(f.get_center().x - bw * 0.5, f.end.y - bh), Vector2(bw, bh)), lc, false, 2.0)
	# fichas
	var font: Font = UITheme.font_bold()
	for i: int in tokens.size():
		var p: Vector2 = _to_screen(tokens[i]["pos"])
		var sel: bool = i == selected
		var r: float = 21.0 if sel else 18.0
		draw_circle(p + Vector2(2, 3), r, Color(0, 0, 0, 0.35))
		draw_circle(p, r, UITheme.GOLD if i == 0 else team_color)
		draw_arc(p, r, 0, TAU, 32, Color.WHITE if sel else Color(1, 1, 1, 0.8), 3.0 if sel else 2.0, true)
		var t: String = str(tokens[i]["number"])
		var tw: float = font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		draw_string(font, p + Vector2(-tw * 0.5, 6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UITheme.INK if i == 0 else Color.WHITE)
		var nm: String = str(tokens[i]["name"])
		if nm != "":
			var nw: float = font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			draw_rect(Rect2(p + Vector2(-nw * 0.5 - 4, r + 2), Vector2(nw + 8, 18)), Color(0, 0, 0, 0.55))
			draw_string(font, p + Vector2(-nw * 0.5, r + 16), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	if has_focus():
		draw_rect(Rect2(Vector2.ZERO, size), UITheme.FOCUS, false, 3.0)
