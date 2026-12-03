class_name HUDTouch
extends Control
## HUD de toque da partida (Agente 7). Tudo é tratado aqui, por índice de toque (multitoque real):
##   - analógico virtual FLUTUANTE: nasce onde o polegar toca na zona do analógico (metade do lado escolhido);
##   - botões CONTEXTUAIS em "slots": com a bola (ataque), sem a bola (defesa) e goleiro (quando o usuário é goleiro);
##     chute/passes carregam segurando (InputHub.charge); drible: tocar = drible atual, arrastar = escolhe o drible
##     pela direção (8 setores → InputHub.SKILL_GESTURES);
##   - área livre do lado dos botões: arrastar gira a câmera (InputHub.add_virtual_look) nas câmeras em 1ª/3ª pessoa;
##   - botão de pausa no topo.
## Layout editável (cena hud_editor): Settings.controls.touch_layout = {"slots": {"S0": [x, y], ...}, "stick": [x, y]}
## com posições em px lógicos medidos a partir do canto inferior do lado dos botões/analógico (x para dentro, y para
## cima). Opacidade/escala/lado: hud_opacity, hud_scale, joystick_side.
## Teste/automação: handle_touch(index, pos, pressed) e handle_drag(index, pos).

signal pause_requested

## Slots padrão: posição (x a partir da borda lateral, y a partir de baixo) e raio, em px lógicos (base 720 p).
const SLOTS: Dictionary = {
	"S0": [Vector2(150, 150), 70.0], "S1": [Vector2(300, 108), 56.0], "S2": [Vector2(140, 312), 54.0],
	"S3": [Vector2(282, 258), 52.0], "S4": [Vector2(438, 92), 48.0], "S5": [Vector2(424, 228), 46.0],
}
const STICK_DEFAULT := Vector2(190, 180)
const STICK_RADIUS := 92.0
## Ação de cada slot por contexto.
const CONTEXTS: Dictionary = {
	"attack": {"S0": "shoot", "S1": "pass", "S2": "through_pass", "S3": "lob_pass", "S4": "sprint", "S5": "skill"},
	"defense": {"S0": "tackle", "S1": "switch_player", "S2": "slide_tackle", "S3": "pressure", "S4": "sprint", "S5": "jockey"},
	"gk": {"S0": "gk_dive", "S1": "switch_player", "S2": "gk_rush", "S3": "pressure", "S4": "sprint", "S5": ""},
}
const LABELS: Dictionary = {
	"shoot": "Chute", "pass": "Passe", "through_pass": "Enfiada", "lob_pass": "Cruzar", "sprint": "Correr", "skill": "Drible",
	"tackle": "Desarme", "switch_player": "Trocar", "slide_tackle": "Carrinho", "pressure": "Pressão", "jockey": "Marcar",
	"gk_dive": "Defesa", "gk_rush": "Sair", "call_pass": "Pedir",
}
const ICONS: Dictionary = {
	"shoot": "ball", "pass": "right", "through_pass": "up", "lob_pass": "flag", "sprint": "bolt", "skill": "star",
	"tackle": "close", "switch_player": "swap", "slide_tackle": "down", "pressure": "team", "jockey": "shield",
	"gk_dive": "shield", "gk_rush": "up", "call_pass": "message",
}
const GESTURE_NAMES: Dictionary = {
	"pedalada": "Pedalada", "elastico": "Elástico", "chapeu": "Chapéu", "caneta": "Caneta", "roleta": "Roleta",
	"corte": "Corte", "arrancada": "Arrancada", "lambreta": "Lambreta", "finta_corpo": "Finta de corpo", "puxada": "Puxada",
}

var context: String = "attack"
var opacity: float = 0.75
var hud_scale: float = 1.0
var side: String = "left"          # lado do analógico
var editing: bool = false          # modo editor de layout (arrasta slots/analógico, não gera ações)
var slot_pos: Dictionary = {}      # slot -> Vector2 (px a partir do canto, sem escala)
var stick_home: Vector2 = STICK_DEFAULT
var gesture_label: String = ""
# estado de toque
var _stick_id: int = -1
var _stick_origin: Vector2 = Vector2.ZERO
var _stick_knob: Vector2 = Vector2.ZERO
var _look_id: int = -1
var _look_last: Vector2 = Vector2.ZERO
var _slot_touch: Dictionary = {}   # índice -> slot
var _down_slots: Dictionary = {}   # slot -> ação pressionada
var _skill_start: Dictionary = {}  # índice -> posição inicial (drible)
var _drag_slot: String = ""        # editor
var _drag_id: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	load_settings()
	Settings.changed.connect(func(section: String, _k: String) -> void:
		if section == "controls":
			load_settings())
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			reset())


func load_settings() -> void:
	opacity = clampf(float(Settings.get_value("controls", "hud_opacity", 0.75)), 0.15, 1.0)
	hud_scale = clampf(float(Settings.get_value("controls", "hud_scale", 1.0)), 0.6, 1.6)
	side = "right" if str(Settings.get_value("controls", "joystick_side", "left")) == "right" else "left"
	var lay: Variant = Settings.get_value("controls", "touch_layout", {})
	slot_pos.clear()
	for s: String in SLOTS:
		slot_pos[s] = SLOTS[s][0]
	stick_home = STICK_DEFAULT
	if lay is Dictionary:
		var sl: Variant = (lay as Dictionary).get("slots", {})
		if sl is Dictionary:
			for s: Variant in (sl as Dictionary).keys():
				var v: Variant = (sl as Dictionary)[s]
				if slot_pos.has(str(s)) and v is Array and (v as Array).size() >= 2:
					slot_pos[str(s)] = Vector2(float(v[0]), float(v[1]))
		var st: Variant = (lay as Dictionary).get("stick", null)
		if st is Array and (st as Array).size() >= 2:
			stick_home = Vector2(float(st[0]), float(st[1]))
	queue_redraw()


## Layout atual no formato salvo em Settings.controls.touch_layout.
func layout_dict() -> Dictionary:
	var sl: Dictionary = {}
	for s: String in slot_pos:
		sl[s] = [snappedf(slot_pos[s].x, 1.0), snappedf(slot_pos[s].y, 1.0)]
	return {"slots": sl, "stick": [snappedf(stick_home.x, 1.0), snappedf(stick_home.y, 1.0)]}


func set_context(c: String) -> void:
	if c == context or not CONTEXTS.has(c):
		return
	# soltar o que estava pressionado no contexto anterior
	for s: String in _down_slots.keys():
		InputHub.release_virtual(str(_down_slots[s]))
	_down_slots.clear()
	_slot_touch.clear()
	context = c
	queue_redraw()


func action_of(slot: String) -> String:
	return str((CONTEXTS[context] as Dictionary).get(slot, ""))


# ------------------------------------------------------------------ geometria

func _buttons_on_right() -> bool:
	return side == "left"


## Centro na tela de um slot.
func slot_center(slot: String) -> Vector2:
	var p: Vector2 = (slot_pos.get(slot, Vector2.ZERO) as Vector2) * hud_scale
	var x: float = size.x - p.x if _buttons_on_right() else p.x
	return Vector2(x, size.y - p.y)


func slot_radius(slot: String) -> float:
	return float(SLOTS[slot][1]) * hud_scale


func stick_center() -> Vector2:
	var p: Vector2 = stick_home * hud_scale
	return Vector2(p.x if _buttons_on_right() else size.x - p.x, size.y - p.y)


func pause_rect() -> Rect2:
	var s: float = 64.0
	return Rect2(Vector2(size.x * 0.5 - s * 0.5, 8), Vector2(s, s * 0.8))


func _in_stick_zone(p: Vector2) -> bool:
	var half: float = size.x * 0.42
	return (p.x < half) if _buttons_on_right() else (p.x > size.x - half)


func slot_at(p: Vector2) -> String:
	var best: String = ""
	var bd: float = 1e9
	for s: String in SLOTS:
		if action_of(s) == "" and not editing:
			continue
		var d: float = p.distance_to(slot_center(s))
		if d < slot_radius(s) * 1.22 and d < bd:
			bd = d
			best = s
	return best


# ------------------------------------------------------------------ entrada

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		if handle_touch(t.index, t.position, t.pressed):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d: InputEventScreenDrag = event
		if handle_drag(d.index, d.position):
			get_viewport().set_input_as_handled()
	elif editing and event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		# editor no PC: o mouse arrasta como um dedo
		if handle_touch(0, (event as InputEventMouseButton).position, event.pressed):
			get_viewport().set_input_as_handled()
	elif editing and event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _drag_id == 0:
		handle_drag(0, (event as InputEventMouseMotion).position)


## Converte posição da janela (eventos de toque) para coordenadas deste Control.
func _local(p: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * p


func handle_touch(index: int, screen_pos: Vector2, pressed: bool) -> bool:
	var p: Vector2 = _local(screen_pos)
	if editing:
		return _edit_touch(index, p, pressed)
	if pressed:
		if pause_rect().grow(10).has_point(p):
			pause_requested.emit()
			return true
		var s: String = slot_at(p)
		if s != "":
			var a: String = action_of(s)
			_slot_touch[index] = s
			_down_slots[s] = a
			if a == "skill":
				_skill_start[index] = p
			else:
				InputHub.press_virtual(a)
			queue_redraw()
			return true
		if _stick_id < 0 and _in_stick_zone(p):
			_stick_id = index
			_stick_origin = p
			_stick_knob = Vector2.ZERO
			InputHub.set_virtual_move(Vector2.ZERO)
			queue_redraw()
			return true
		if _look_id < 0:
			_look_id = index
			_look_last = p
			return true
		return false
	# soltou
	if _slot_touch.has(index):
		var s2: String = _slot_touch[index]
		_slot_touch.erase(index)
		var a2: String = str(_down_slots.get(s2, ""))
		_down_slots.erase(s2)
		if a2 == "skill":
			var st: Vector2 = _skill_start.get(index, p)
			_skill_start.erase(index)
			var dv: Vector2 = p - st
			if dv.length() > 36.0 * hud_scale:
				_pick_gesture(dv)
			InputHub.press_virtual("skill")      # toque curto: o InputHub "segura" até o jogo ler
			InputHub.release_virtual("skill")
		elif a2 != "":
			InputHub.release_virtual(a2)
		queue_redraw()
		return true
	if index == _stick_id:
		_stick_id = -1
		_stick_knob = Vector2.ZERO
		InputHub.set_virtual_move(Vector2.ZERO)
		queue_redraw()
		return true
	if index == _look_id:
		_look_id = -1
		return true
	return false


func handle_drag(index: int, screen_pos: Vector2) -> bool:
	var p: Vector2 = _local(screen_pos)
	if editing:
		if index == _drag_id and _drag_slot != "":
			_move_edit(p)
			return true
		return false
	if index == _stick_id:
		var r: float = STICK_RADIUS * hud_scale
		var v: Vector2 = (p - _stick_origin)
		if v.length() > r * 1.6:      # analógico "segue" o polegar
			_stick_origin = p - v.normalized() * r * 1.6
			v = p - _stick_origin
		_stick_knob = v.limit_length(r)
		var m: Vector2 = v / r
		InputHub.set_virtual_move(Vector2(m.x, -m.y).limit_length(1.0))
		queue_redraw()
		return true
	if index == _look_id:
		InputHub.add_virtual_look(p - _look_last)
		_look_last = p
		return true
	if _skill_start.has(index):
		var dv: Vector2 = p - (_skill_start[index] as Vector2)
		if dv.length() > 36.0 * hud_scale:
			_pick_gesture(dv)
		return true
	return _slot_touch.has(index)


func _pick_gesture(dv: Vector2) -> void:
	var ang: float = fposmod(Vector2(dv.x, -dv.y).angle(), TAU)
	var sector: int = int(round(ang / (TAU / 8.0))) % 8
	InputHub.set_skill_gesture(InputHub.SKILL_GESTURES[sector])
	gesture_label = str(GESTURE_NAMES.get(InputHub.skill_gesture, InputHub.skill_gesture))
	queue_redraw()


## Solta tudo (pausa, troca de tela, HUD escondido).
func reset() -> void:
	for s: String in _down_slots.keys():
		InputHub.release_virtual(str(_down_slots[s]))
	_down_slots.clear()
	_slot_touch.clear()
	_skill_start.clear()
	if _stick_id >= 0:
		InputHub.set_virtual_move(Vector2.ZERO)
	_stick_id = -1
	_look_id = -1
	_stick_knob = Vector2.ZERO
	queue_redraw()


# ------------------------------------------------------------------ editor

func _edit_touch(index: int, p: Vector2, pressed: bool) -> bool:
	if pressed:
		var s: String = slot_at(p)
		if s == "" and p.distance_to(stick_center()) < STICK_RADIUS * hud_scale:
			s = "stick"
		if s != "":
			_drag_slot = s
			_drag_id = index
			queue_redraw()
			return true
		return false
	if index == _drag_id:
		_drag_slot = ""
		_drag_id = -1
		queue_redraw()
		return true
	return false


func _move_edit(p: Vector2) -> void:
	var q: Vector2 = Vector2(size.x - p.x if _buttons_on_right() else p.x, size.y - p.y)
	if _drag_slot == "stick":
		q = Vector2(p.x if _buttons_on_right() else size.x - p.x, size.y - p.y)
	q = (q / hud_scale).clamp(Vector2(40, 40), Vector2(size.x / hud_scale - 40, size.y / hud_scale - 40))
	if _drag_slot == "stick":
		stick_home = q
	else:
		slot_pos[_drag_slot] = q
	queue_redraw()


## Editor: slot selecionado (controle: LB/RB escolhem, direcional move).
var selected_slot: String = "S0"


func select_next_slot(d: int) -> void:
	var keys: Array = SLOTS.keys()
	keys.append("stick")
	selected_slot = str(keys[posmod(keys.find(selected_slot) + d, keys.size())])
	queue_redraw()


func nudge_selected(delta_px: Vector2) -> void:
	var cur: Vector2 = stick_home if selected_slot == "stick" else (slot_pos[selected_slot] as Vector2)
	var dx: float = delta_px.x * (1.0 if (selected_slot == "stick") == _buttons_on_right() else -1.0)
	move_slot(selected_slot, (cur + Vector2(dx, -delta_px.y)).clamp(Vector2(40, 40), Vector2(1400, 680)))


## Editor: move um slot programaticamente (testes).
func move_slot(slot: String, from_corner: Vector2) -> void:
	if slot == "stick":
		stick_home = from_corner
	elif slot_pos.has(slot):
		slot_pos[slot] = from_corner
	queue_redraw()


# ------------------------------------------------------------------ desenho

func _draw() -> void:
	var a: float = opacity
	# analógico
	var sc: Vector2 = _stick_origin if _stick_id >= 0 else stick_center()
	var r: float = STICK_RADIUS * hud_scale
	draw_circle(sc, r, Color(0.04, 0.05, 0.15, 0.35 * a))
	draw_arc(sc, r, 0, TAU, 48, Color(1, 1, 1, 0.55 * a), 3.0, true)
	for k: int in 4:
		var ang: float = k * PI * 0.5
		var tip: Vector2 = sc + Vector2.from_angle(ang) * (r - 12)
		draw_colored_polygon(PackedVector2Array([tip, tip - Vector2.from_angle(ang) * 12 + Vector2.from_angle(ang + PI * 0.5) * 8,
			tip - Vector2.from_angle(ang) * 12 - Vector2.from_angle(ang + PI * 0.5) * 8]), Color(1, 1, 1, 0.4 * a))
	draw_circle(sc + _stick_knob, r * 0.42, Color(1, 1, 1, (0.85 if _stick_id >= 0 else 0.45) * a))
	if editing and (_drag_slot == "stick" or selected_slot == "stick"):
		draw_arc(sc, r + 6, 0, TAU, 48, UITheme.RED, 4.0, true)
	# botões
	var font: Font = UITheme.font_bold()
	for s: String in SLOTS:
		var act: String = action_of(s)
		if act == "" and not editing:
			continue
		var c: Vector2 = slot_center(s)
		var rr: float = slot_radius(s)
		var down: bool = _down_slots.has(s)
		var main: bool = s == "S0"
		var fill: Color = UITheme.RED if main else Color(0.06, 0.07, 0.2)
		if act == "sprint":
			fill = Color(UITheme.BLUE, 1.0)
		draw_circle(c, rr, Color(fill, (0.9 if down else 0.62) * a))
		draw_arc(c, rr, 0, TAU, 40, Color(1, 1, 1, (1.0 if down else 0.7) * a), 3.0 if not down else 5.0, true)
		if act != "":
			var isz: float = rr * 0.8
			UIIcon.draw_icon(self, str(ICONS.get(act, "ball")), Rect2(c - Vector2(isz * 0.5, isz * 0.72), Vector2(isz, isz)),
				Color(1, 1, 1, a), 0.11)
			var t: String = UIKit.tr_ui(str(LABELS.get(act, act))).to_upper()
			var fs: int = int(clampf(rr * 0.3, 12, 20))
			var tw: float = font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, c + Vector2(-tw * 0.5, rr * 0.62), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
			if act == "skill" and gesture_label != "":
				var gt: String = UIKit.tr_ui(gesture_label)
				var gw: float = font.get_string_size(gt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				draw_string(font, c + Vector2(-gw * 0.5, -rr - 8), gt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(UITheme.GOLD, a))
		if editing:
			var hl: bool = _drag_slot == s or selected_slot == s
			draw_arc(c, rr + 6, 0, TAU, 40, UITheme.RED if hl else Color(1, 1, 1, 0.4), 3.0, true)
	# pausa
	var pr: Rect2 = pause_rect()
	draw_rect(pr, Color(0.04, 0.05, 0.15, 0.55 * a))
	UIIcon.draw_icon(self, "pause", pr.grow(-10), Color(1, 1, 1, a), 0.12)
